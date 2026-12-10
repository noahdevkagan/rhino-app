import AppKit
import Combine
import KeyboardShortcuts
import SwiftUI

/// What still holds a new bubble back from appearing. The bubble is laid out hidden and
/// revealed once nothing is pending: the caret lookup (cursor placement), and the chord settle
/// (a modifier trigger such as Fn, where a key landing soon after the press — Fn+↑ is Page Up —
/// means a shortcut, not dictation, and the take is discarded). Waits overlap; they don't add.
/// The mic never waits on either.
struct BubbleRevealGate: Equatable {
    private(set) var pending = false
    private(set) var awaitingCaret = false
    private(set) var awaitingSettle = false

    /// A new bubble. Returns whether it can be revealed right away.
    mutating func begin(waitForCaret: Bool, settle: Bool) -> Bool {
        pending = true
        awaitingCaret = waitForCaret
        awaitingSettle = settle
        return isReady
    }

    /// The caret lookup finished, or timed out. Returns whether to reveal now.
    mutating func caretResolved() -> Bool {
        awaitingCaret = false
        return isReady
    }

    /// The chord window passed with no chord, or the trigger was released (no chord can land
    /// after a release). Returns whether to reveal now.
    mutating func settled() -> Bool {
        awaitingSettle = false
        return isReady
    }

    /// The take ended (discard, stop, Esc) or a new bubble replaced it: never reveal this one.
    /// Returns whether a reveal was still pending.
    @discardableResult
    mutating func cancel() -> Bool {
        defer { self = BubbleRevealGate() }
        return pending
    }

    /// The bubble was revealed.
    mutating func revealed() { self = BubbleRevealGate() }

    var isReady: Bool { pending && !awaitingCaret && !awaitingSettle }

    /// How long one extra wait lasts when a key went down during the press but no chord has
    /// reached Rhino yet, and how many such waits a reveal may take.
    static let chordCatchUpDelay: TimeInterval = 0.03
    static let maxChordCatchUps = 3

    /// Whether a reveal that is otherwise due should wait a little longer. The chord tap is
    /// serviced on main, so after a main-thread stall (take start can block it for hundreds of
    /// milliseconds) a ↑ pressed 60 ms into the hold can still be sitting in the tap's port
    /// when the settle timer runs, and revealing first would flash the bubble. The window
    /// server's own key-down clock doesn't depend on main: if it shows a key down since the
    /// press, give the tap a few short hops to deliver the chord (whose discard cancels the
    /// reveal). Capped, because that key may not be a chord at all (Esc, autorepeat, a Globe
    /// key-down sent with Fn), in which case the bubble is only a little late.
    static func shouldAwaitChord(secondsSinceLastKeyDown: TimeInterval,
                                 secondsSincePress: TimeInterval,
                                 catchUpsSoFar: Int) -> Bool {
        catchUpsSoFar < maxChordCatchUps && secondsSinceLastKeyDown <= secondsSincePress
    }
}

@MainActor
class IndicatorWindowManager: IndicatorViewDelegate {
    static let shared = IndicatorWindowManager()

    /// The indicator window is sized manually (see `resizeToContent`) — NEVER via NSHostingView's
    /// `.preferredContentSize` auto-resize. That auto-resize animates the window frame on macOS 26
    /// (`NSHostingView.updateAnimatedWindowSize`) and recurses into layout until the main-thread
    /// stack overflows (#11/#15/#19). Must stay empty; `IndicatorLayoutRecursionTests` guards it.
    nonisolated static let hostingSizingOptions: NSHostingSizingOptions = []

    var window: NSWindow?
    var viewModel: IndicatorViewModel?

    // The window auto-sizes to its content (so the live caption pill grows with the text).
    // We keep the bottom edge anchored near the caret so it grows upward, not over the caret.
    private var anchorBottomY: CGFloat = 0
    private var anchorCenterX: CGFloat = 0
    // Notch mode anchors the *top* edge instead (the pill hangs from the screen top, growing down).
    private var anchorFromTop = false
    private var anchorTopY: CGFloat = 0
    private var resizeObserver: NSObjectProtocol?
    private var drainObserver: AnyCancellable?

    // Lay out offscreen, then reveal once at the chosen anchor. Cursor mode gives the
    // background AX query a short head start, never delaying the microphone. Once the
    // bubble is visible, a late AX reply must not teleport it away from the mouse.
    static let caretPresentationDelay: Duration = .milliseconds(100)
    private var presentationTask: Task<Void, Never>?
    private var settleTask: Task<Void, Never>?
    /// When the trigger press behind the pending reveal went down, and how many short catch-up
    /// waits that reveal has taken (see `BubbleRevealGate.shouldAwaitChord`).
    private var settlePressedAt: Date?
    private var chordCatchUps = 0
    private var reveal = BubbleRevealGate()
    /// The trigger press of a recording bubble not yet revealed (see `BubbleDelays`).
    private var recordingPressedAt: Date?
    private var preparePresentation: (() -> Void)?

    /// In the `.decoding` state the bubble's only exit is the pipeline draining — and
    /// `DictationPipeline` awaits the engine with no timeout, so a hung (non-throwing)
    /// transcription used to strand the bubble on screen until the app was quit
    /// (customer report, 2026-09-11). After this long the bubble hides itself; the
    /// pipeline keeps working and the text still lands if the engine ever returns.
    /// Generous on purpose: a long clip on a slow Whisper model can legitimately take
    /// a minute or two, and hiding early is only cosmetic.
    static let decodeWatchdogTimeout: TimeInterval = 120
    private var decodeWatchdog: Task<Void, Never>?

    private init() {}
    
    /// `chordSettle`: hold the bubble hidden this long after `pressedAt` (see
    /// `BubbleRevealGate`); `settleChord` reveals it sooner, and `hide`/a new `show` cancel it.
    /// `pressedAt`: when the trigger went down, as the chord logic counts it (backdated at most
    /// `pressBackdateLimit`). `delayMeasuredFrom`: the same press for the press-to-bubble tally
    /// (`BubbleDelays`), backdated further so a long stall before the handler still shows;
    /// only a caller that knows the press passes it, and only then is the take tallied.
    func show(nearPoint point: NSPoint? = nil,
              initialState: RecordingState = .recording,
              waitForCaret: Bool = false,
              chordSettle: TimeInterval = 0,
              pressedAt: Date? = nil,
              delayMeasuredFrom: Date? = nil) -> IndicatorViewModel {
        ShareRhino.shared.dismissForRecording()

        cancelPendingReveal()
        preparePresentation = nil
        recordingPressedAt = initialState == .recording ? delayMeasuredFrom : nil
        // While the new bubble settles hidden, a bubble already on screen (the previous take
        // decoding, a notice) stays up where it is until the reveal swaps the content in, rather
        // than blinking off for the settle. A chord or a hide takes it down as usual.
        let keepPreviousUp = chordSettle > 0 && window?.isVisible == true
        if !keepPreviousUp { window?.orderOut(nil) }

        KeyboardShortcuts.enable(.escape)

        // A recording started while the previous one was still transcribing: the bubble belongs
        // to the new take now, so stop waiting to hide it on the old one's behalf.
        drainObserver?.cancel()
        drainObserver = nil
        decodeWatchdog?.cancel()
        decodeWatchdog = nil

        // Create new view model
        let newViewModel = IndicatorViewModel()
        // Hosting can perform its first layout before show() returns. Starting at
        // .idle exposed a blank 200pt pill, then animated it down to the recording size.
        newViewModel.state = initialState
        newViewModel.delegate = self
        // A notice's hide timer on the old bubble would otherwise hide or re-state this one.
        viewModel?.detach()
        viewModel = newViewModel
        
        if window == nil {
            // Create window if it doesn't exist - using NSPanel for full-screen compatibility
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 120),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            
            panel.isFloatingPanel = true
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            // Fully click-through by default, matching the my-monkeys baseline: the
            // indicator never intercepts clicks meant for the app underneath. When the
            // opt-in on-bubble Stop/Cancel buttons are enabled, this is flipped per
            // show() below so they're tappable.
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            // Belt-and-suspenders: the window is sized manually + non-animated via
            // `resizeToContent` (#19), and this also stops AppKit from animating the frame on
            // its own. Size changes should snap, never animate (macOS 26 recursion guard).
            panel.animationBehavior = .none

            self.window = panel
        }
        
        // Accept clicks only when the stored layout shows an on-bubble button (so it's
        // tappable); otherwise stay fully click-through (baseline). Re-evaluated each show().
        window?.ignoresMouseEvents = IndicatorLayout
            .load(from: AppPreferences.shared.indicatorLayout).trailing.isEmpty

        // Position window - use the screen containing the point, or main screen as fallback
        let targetScreen = point.flatMap { FocusUtils.screenContaining(point: $0) } ?? NSScreen.main
        if let window = window, let screen = targetScreen {
            let screenFrame = screen.frame

            anchorFromTop = false
            switch AppPreferences.shared.indicatorPosition {
            case "notch":
                // Hang from the very top-center, growing downward — sitting in/around the notch
                // on notched Macs, or as a faux-notch pill on Macs without one.
                anchorFromTop = true
                anchorCenterX = screenFrame.midX
                anchorTopY = screenFrame.maxY
            case "top":
                anchorCenterX = screenFrame.midX
                anchorBottomY = screenFrame.maxY - 140
            case "center":
                anchorCenterX = screenFrame.midX
                anchorBottomY = screenFrame.midY
            case "bottom":
                anchorCenterX = screenFrame.midX
                anchorBottomY = screenFrame.minY + 120
            default: // "cursor": sit just above the caret, falling back to a band near the top
                if let point = point {
                    anchorBottomY = point.y + 20
                    anchorCenterX = point.x
                } else {
                    anchorBottomY = screenFrame.maxY - 260
                    anchorCenterX = screenFrame.midX
                }
            }

            // A kept-up previous bubble stays put; the reveal's resize repositions.
            if !keepPreviousUp { reposition(window: window, screen: screen) }

            // Keep the bottom edge anchored as the content (and window) grows upward.
            if resizeObserver == nil {
                resizeObserver = NotificationCenter.default.addObserver(
                    forName: NSWindow.didResizeNotification, object: window, queue: .main
                ) { [weak self, weak window] _ in
                    guard let self, let window, let screen = window.screen ?? NSScreen.main else { return }
                    self.reposition(window: window, screen: screen)
                }
            }
        }

        // The indicator must draw over the menu bar AND over apps in a native full-screen space
        // (dictating into a full-screen app). `.fullScreenAuxiliary` + `.canJoinAllSpaces` let the
        // panel join the full-screen space, but that's not enough on its own: a `.statusBar`/
        // `.mainMenu`-level window (25) is occluded by the full-screen app's system-elevated window,
        // so the pill goes invisible there (#notch-fullscreen). `.screenSaver` (1000) is the level
        // dedicated overlay/notch apps (Lunar, boring.notch) use to sit above full-screen content;
        // it's also comfortably above the menu bar, so the notch pill still clears it.
        window?.level = .screenSaver
        window?.collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]

        // Build the host at reveal time: the mic may enter Connecting (or an error)
        // while AX is outstanding. A prebuilt host can cache the old state's size,
        // even when asked for sizeThatFits immediately after that state changes.
        preparePresentation = { [weak self, weak newViewModel] in
            guard let self, let newViewModel, self.viewModel === newViewModel else { return }
            let hostingController = NSHostingController(
                rootView: IndicatorWindow(viewModel: newViewModel) { [weak self, weak newViewModel] size in
                    guard let self, let newViewModel, self.viewModel === newViewModel else { return }
                    self.resizeToContent(size)
                }
                // Read once per presentation, so a settings change cannot resize a live pill (#80).
                .environment(\.appTextScale, AppPreferences.shared.textScale)
            )
            // NEVER use .preferredContentSize: its animated auto-resize recurses into
            // layout on macOS 26 and overflows the stack (#11/#15/#19).
            hostingController.sizingOptions = Self.hostingSizingOptions
            self.window?.contentViewController = hostingController
            // Empty sizingOptions can leave a new host at 0×0 on macOS 15/26.
            // Seed a nonzero canvas, still hidden, so the content can lay out.
            self.window?.setContentSize(NSSize(width: 380, height: 120))
            // Hidden hosts need not publish geometry updates (macOS 15). Explicit
            // measurement sizes the first frame; geometry observation handles later updates.
            self.resizeToContent(hostingController.sizeThatFits(in: NSSize(width: 380, height: 120)))
            hostingController.view.layoutSubtreeIfNeeded()
        }
        if reveal.begin(waitForCaret: waitForCaret, settle: chordSettle > 0) {
            present()
        }
        if waitForCaret {
            presentationTask = Task { [weak self, weak newViewModel] in
                try? await Task.sleep(for: Self.caretPresentationDelay)
                guard !Task.isCancelled, let self, let newViewModel,
                      self.viewModel === newViewModel else { return }
                if self.reveal.caretResolved() { self.present() }
            }
        }
        if chordSettle > 0 {
            settlePressedAt = pressedAt ?? Date()
            settleTask = Task { [weak self, weak newViewModel] in
                try? await Task.sleep(for: .seconds(chordSettle))
                guard !Task.isCancelled, let self, let newViewModel else { return }
                self.settleChord(for: newViewModel)
            }
        }
        return newViewModel
    }

    /// The chord window is over for this take's bubble (it elapsed, or the trigger came up):
    /// reveal it if nothing else is pending. A no-op for any other or already-revealed bubble.
    func settleChord(for recording: IndicatorViewModel) {
        guard viewModel === recording, reveal.awaitingSettle else { return }
        settleTask?.cancel()
        settleTask = nil
        if let pressedAt = settlePressedAt,
           BubbleRevealGate.shouldAwaitChord(
               secondsSinceLastKeyDown: CGEventSource.secondsSinceLastEventType(
                   .hidSystemState, eventType: .keyDown),
               secondsSincePress: Date().timeIntervalSince(pressedAt),
               catchUpsSoFar: chordCatchUps) {
            chordCatchUps += 1
            Diag.mark("indicator reveal waits for a possible chord (\(chordCatchUps))")
            settleTask = Task { [weak self, weak recording] in
                try? await Task.sleep(for: .seconds(BubbleRevealGate.chordCatchUpDelay))
                guard !Task.isCancelled, let self, let recording else { return }
                self.settleChord(for: recording)
            }
            return
        }
        settlePressedAt = nil
        if reveal.settled() { present() }
    }

    private func cancelPendingReveal() {
        presentationTask?.cancel()
        presentationTask = nil
        settleTask?.cancel()
        settleTask = nil
        settlePressedAt = nil
        chordCatchUps = 0
        if reveal.cancel() { Diag.mark("indicator reveal cancelled (never shown)") }
    }

    private func present() {
        guard reveal.isReady, let window, let viewModel else { return }
        reveal.revealed()
        settleTask?.cancel()
        settleTask = nil
        preparePresentation?()
        preparePresentation = nil
        // Fn is normally pressed while another app owns the key window. The
        // conditional orderFront can leave this deferred presentation behind it;
        // orderFrontRegardless raises only the panel, without taking keyboard focus.
        window.orderFrontRegardless()
        viewModel.isVisible = true
        if let pressedAt = recordingPressedAt {
            BubbleDelays.record(ms: Int(Date().timeIntervalSince(pressedAt) * 1000))
            recordingPressedAt = nil
        }
        Diag.mark("indicator presented (appActive=\(NSApp.isActive), visible=\(window.isVisible), frame=\(window.frame))")
    }

    /// Sizes the indicator window to its SwiftUI content, *non-animated*. This replaces
    /// NSHostingView's `.preferredContentSize` auto-resize, whose animated variant recurses into
    /// layout and overflows the main-thread stack on macOS 26 (#11/#15/#19). `setContentSize`
    /// snaps in a single pass, so no SwiftUI animation can ever drive a window resize.
    private func resizeToContent(_ size: CGSize) {
        guard let window, size.width > 1, size.height > 1 else { return }
        let newSize = NSSize(width: ceil(size.width), height: ceil(size.height))
        let current = window.contentRect(forFrameRect: window.frame).size
        if abs(current.width - newSize.width) > 0.5 || abs(current.height - newSize.height) > 0.5 {
            window.setContentSize(newSize)
        }
        if let screen = window.screen ?? NSScreen.main {
            reposition(window: window, screen: screen)
        }
    }

    /// Finish the startup lookup, including a failed lookup (use the mouse fallback).
    /// A delayed AX reply must never move a visible, replacement or stopped bubble.
    func updateCaretAnchor(_ caret: CGRect?, for recording: IndicatorViewModel) {
        guard viewModel === recording,
              reveal.pending, reveal.awaitingCaret,
              recording.state == .recording || recording.state == .connecting,
              let window else { return }
        let screens = NSScreen.screens
        if AppPreferences.shared.indicatorPosition == "cursor", let caret,
           let primaryScreen = screens.first,
           let point = FocusUtils.validatedCaretPoint(
               caret, primaryScreenMaxY: primaryScreen.frame.maxY,
               screenFrames: screens.map(\.frame)),
           let screen = screens.first(where: { $0.frame.contains(point) }) {
            anchorCenterX = point.x
            anchorBottomY = point.y + 20
            reposition(window: window, screen: screen)
        }
        presentationTask?.cancel()
        presentationTask = nil
        if reveal.caretResolved() { present() }
    }

    private func reposition(window: NSWindow, screen: NSScreen) {
        let w = window.frame.width
        let h = window.frame.height
        let screenFrame = screen.frame
        let x = max(screenFrame.minX, min(anchorCenterX - w / 2, screenFrame.maxX - w))
        // Notch mode pins the top edge (grows down); everything else pins the bottom (grows up).
        let y = anchorFromTop
            ? max(screenFrame.minY, anchorTopY - h)
            : max(screenFrame.minY, min(anchorBottomY, screenFrame.maxY - h))
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// Briefly shows the indicator at the configured position (without recording) so the user
    /// can see where it will appear. Used by the position picker's "Preview" button.
    func preview() {
        guard viewModel == nil else { return } // don't interfere with a live recording
        let vm = show(nearPoint: FocusUtils.getCurrentCursorPosition())
        vm.state = .recording
        vm.isBlinking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.hide()
        }
    }

    /// Briefly show a status message (error / info) WITHOUT recording. Used by the background
    /// `DictationPipeline` to surface a failure, "no speech", or the "copied — press ⌘V" notice now
    /// that transcription no longer runs in a live indicator. Skipped while a recording is in
    /// progress so it never interrupts the live recording bubble. The message auto-hides via the
    /// view model's own timer (showError/showInfo). (parallel-recording #3)
    func flash(_ state: RecordingState) {
        if let current = viewModel, current.state == .recording || current.state == .connecting {
            return
        }
        let vm = show(nearPoint: FocusUtils.getCurrentCursorPosition(), initialState: state)
        switch state {
        case .error(let message): vm.showError(message)
        case .info(let message): vm.showInfo(message)
        default: vm.showBusyMessage()
        }
    }

    /// "Learned AppSumo · Undo" after `DictionaryAutoLearn` adds a word. Clickable while it
    /// shows (the bubble is otherwise click-through; the next show() resets that).
    func flashLearned(_ word: String, undo: @escaping () -> Void) {
        guard canFlash else { return }
        let vm = show(nearPoint: FocusUtils.getCurrentCursorPosition(), initialState: .learned(word))
        window?.ignoresMouseEvents = false
        // The user is typing in their own app: Esc belongs to it, not to this notice.
        KeyboardShortcuts.disable(.escape)
        vm.showLearned(word, undo: undo)
    }

    /// False while a recording owns the bubble; notices wait rather than interrupt it.
    var canFlash: Bool {
        guard let current = viewModel else { return true }
        return current.state != .recording && current.state != .connecting
    }

    /// `discard` ends the take without transcribing it (see `AudioRecorder.stopRecording`).
    func stopRecording(discard: Bool = false) {
        viewModel?.startDecoding(discard: discard)
    }

    func stopForce() {
        viewModel?.cancelRecording()
        viewModel?.cleanup()
        hide()
    }

    /// An Esc-cancel request. Returns `true` when the recording was actually
    /// discarded; `false` when a long recording is now waiting for a confirming
    /// second Esc (see `IndicatorViewModel.handleCancelRequest`).
    @discardableResult
    func requestCancel() -> Bool {
        guard let viewModel else { return false }
        guard viewModel.handleCancelRequest() else { return false }
        stopForce()
        return true
    }

    /// Global-Esc entry point while the bubble is up (the `.escape` shortcut is enabled
    /// from `show()` to `hide()`). Recording keeps the cancel flow (with the long-recording
    /// confirmation); every later state — decoding, busy, a flash — just dismisses the
    /// bubble, and the pipeline keeps transcribing in the background. Esc used to work only
    /// while recording, so a bubble stuck in `.decoding` swallowed Esc system-wide while
    /// offering no way out short of quitting the app (customer report, 2026-09-11).
    /// Returns `true` when a live recording was actually discarded.
    @discardableResult
    func handleEscape() -> Bool {
        guard let viewModel else {
            // No live take, but the panel may still be on screen (orphaned) — clear it.
            hide()
            return false
        }
        switch viewModel.state {
        case .recording, .connecting:
            return requestCancel()
        default:
            hide()
            return false
        }
    }

    func hide() {
        cancelPendingReveal()
        recordingPressedAt = nil
        preparePresentation = nil
        KeyboardShortcuts.disable(.escape)
        drainObserver?.cancel()
        drainObserver = nil
        decodeWatchdog?.cancel()
        decodeWatchdog = nil

        let hidingViewModel = viewModel
        Task {
            guard self.viewModel === hidingViewModel else { return }
            if let viewModel = hidingViewModel {
                await viewModel.hideWithAnimation()
                viewModel.cleanup()

                // A new recording may have started during the hide animation (rapid re-record now
                // that recording is decoupled from transcription). If show() has since installed a
                // different view model, this teardown belongs to the *previous* recording — don't
                // clear the window/content out from under the new one, or reset the hotkey state.
                // (parallel-recording)
                guard self.viewModel === viewModel else { return }
            }
            // No `else return`: with no view model at all (never true in the normal flow) the
            // panel is an orphan, and tearing it down is exactly what's needed.

            self.window?.orderOut(nil)
            self.window?.contentViewController = nil
            self.viewModel = nil

            NotificationCenter.default.post(name: .indicatorWindowDidHide, object: nil)
        }
    }
    
    func didFinishDecoding() {
        // The clip has gone to the background pipeline and the bubble is free for the next
        // recording. It used to vanish here, which left nothing on screen between the moment
        // you stop talking and the moment the text lands: on a slow model that reads as the
        // dictation having been dropped. It stays instead, showing that work is still running.
        guard DictationPipeline.shared.isProcessing else {
            hide()
            return
        }

        viewModel?.state = .decoding
        // Whatever is revealed from here on is not a recording bubble: don't tally it.
        recordingPressedAt = nil
        // A take ended before its bubble was revealed (a chord during the settle, or a quick
        // stop): the previous take's decoding bubble was on screen until this take's show()
        // took it down, so put it back now rather than after the settle or caret wait.
        if reveal.pending {
            presentationTask?.cancel()
            presentationTask = nil
            settleTask?.cancel()
            settleTask = nil
            _ = reveal.caretResolved()
            if reveal.settled() { present() }
        }
        watchPipelineDrain()
        armDecodeWatchdog()
    }

    /// Backstop for `watchPipelineDrain`: hides the bubble if the pipeline never drains
    /// (see `decodeWatchdogTimeout`). Cancelled by `show()` and `hide()`; a fired watchdog
    /// double-checks it still watches the current view model in its still-`.decoding` state.
    private func armDecodeWatchdog() {
        decodeWatchdog?.cancel()
        let watched = viewModel
        decodeWatchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.decodeWatchdogTimeout * 1_000_000_000))
            guard !Task.isCancelled, let self,
                  self.viewModel === watched, self.viewModel?.state == .decoding else { return }
            Diag.log.error("decode watchdog fired: pipeline still busy after \(Int(Self.decodeWatchdogTimeout))s — hiding the indicator")
            self.hide()
        }
    }

    /// Hides the bubble once the queue empties.
    ///
    /// Nothing is torn down if a new recording arrives first: `show()` hands out a fresh view
    /// model, and this only ever hides while the one it is watching is still the current one and
    /// still decoding.
    private func watchPipelineDrain() {
        drainObserver?.cancel()
        let watched = viewModel
        drainObserver = DictationPipeline.shared.$isProcessing
            .removeDuplicates()
            .filter { !$0 }
            .sink { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.viewModel === watched, self.viewModel?.state == .decoding
                    else { return }
                    self.hide()
                }
            }
    }
}
