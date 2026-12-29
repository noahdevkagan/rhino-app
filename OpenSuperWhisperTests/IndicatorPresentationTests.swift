import AppKit
import Combine
import XCTest
@testable import OpenSuperWhisper

/// Exercise the real hosting/panel lifecycle without starting the microphone.
@MainActor
final class IndicatorPresentationTests: XCTestCase {
    private let manager = IndicatorWindowManager.shared
    private var savedPosition = ""
    private var savedLayout = ""
    private var savedScale = 1.0
    private var savedEngine = ""
    private var savedLive = false

    override func setUp() {
        super.setUp()
        let prefs = AppPreferences.shared
        savedPosition = prefs.indicatorPosition
        savedLayout = prefs.indicatorLayout
        savedScale = prefs.textScale
        savedEngine = prefs.selectedEngine
        savedLive = prefs.liveTranscriptionEnabled
        prefs.selectedEngine = "fluidaudio"
        prefs.liveTranscriptionEnabled = true
        StreamingTranscriptionController.shared.updateCaption(confirmed: "", volatile: "")
        prefs.indicatorPosition = "cursor"
        prefs.indicatorLayout = IndicatorLayout.default.json
        prefs.textScale = 1
    }

    override func tearDown() async throws {
        manager.hide()
        await waitUntil { self.manager.viewModel == nil }
        let prefs = AppPreferences.shared
        prefs.indicatorPosition = savedPosition
        prefs.indicatorLayout = savedLayout
        prefs.textScale = savedScale
        prefs.selectedEngine = savedEngine
        prefs.liveTranscriptionEnabled = savedLive
        StreamingTranscriptionController.shared.updateCaption(confirmed: "", volatile: "")
        try await super.tearDown()
    }

    func testFirstVisibleFrameIsTheMeasuredRecordingPill() async throws {
        // Hold presentation so we can observe the very first visible frame.
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        XCTAssertEqual(vm.state, .recording)
        XCTAssertFalse(try XCTUnwrap(manager.window).isVisible)
        var firstFrame: NSRect?
        let observer = vm.$isVisible.filter { $0 }.prefix(1).sink { _ in
            firstFrame = self.manager.window?.frame
        }
        defer { observer.cancel() }

        manager.updateCaretAnchor(nil, for: vm)
        await waitUntil { firstFrame != nil }
        let frame = try XCTUnwrap(firstFrame)
        XCTAssertGreaterThan(frame.width, 64)
        XCTAssertLessThan(frame.width, 150, "Never expose the 200pt idle pill or 380pt seed canvas")
        XCTAssertLessThan(frame.height, 80)
        XCTAssertEqual(frame.midX, anchor.x, accuracy: 1)
        XCTAssertEqual(frame.minY, anchor.y + 20, accuracy: 1)

        try? await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(manager.window?.frame, frame, "Entrance animation must not resize or move the panel")
        try saveSnapshot(named: "recording-pill")
    }

    func testQuickCaretReplyChoosesTheInitialPosition() async throws {
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        let caret = caretRect
        manager.updateCaretAnchor(caret, for: vm)
        await waitUntil { vm.isVisible }
        let frame = try XCTUnwrap(manager.window).frame
        let point = FocusUtils.convertAXPointToCocoa(caret.origin)
        XCTAssertEqual(frame.midX, point.x, accuracy: 1)
        XCTAssertEqual(frame.minY, point.y + 20, accuracy: 1)
    }

    func testInvalidCaretKeepsMouseFallback() async throws {
        let invalidCarets = [
            CGRect.zero,
            CGRect(x: 0, y: NSScreen.screens[0].frame.maxY, width: 0, height: 0),
            CGRect(x: -1_000_000, y: 1_000_000, width: 1, height: 18),
        ]
        for caret in invalidCarets {
            let vm = manager.show(nearPoint: anchor, waitForCaret: true)
            manager.updateCaretAnchor(caret, for: vm)
            await waitUntil { vm.isVisible }
            let frame = try XCTUnwrap(manager.window).frame
            XCTAssertEqual(frame.midX, anchor.x, accuracy: 1)
            XCTAssertEqual(frame.minY, anchor.y + 20, accuracy: 1)
        }
    }

    func testStateChangedDuringCaretLookupIsMeasuredBeforeReveal() async throws {
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        vm.state = .connecting
        var firstFrame: NSRect?
        let observer = vm.$isVisible.filter { $0 }.prefix(1).sink { _ in
            firstFrame = self.manager.window?.frame
        }
        defer { observer.cancel() }
        manager.updateCaretAnchor(nil, for: vm)
        await waitUntil { firstFrame != nil }
        XCTAssertEqual(try XCTUnwrap(firstFrame).width, 200, accuracy: 1)
    }

    func testSlowCaretReplyKeepsTheMouseFallback() async throws {
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        await waitUntil { vm.isVisible }
        let frame = try XCTUnwrap(manager.window).frame
        XCTAssertEqual(frame.midX, anchor.x, accuracy: 1)
        manager.updateCaretAnchor(caretRect, for: vm)
        XCTAssertEqual(manager.window?.frame, frame, "Late AX must not teleport a visible bubble")
    }

    func testPresentationWhileRhinoIsInactiveDoesNotStealFocus() async throws {
        // macOS reports every window as occluded while the display sleeps or the screen is
        // locked, so the drawn-on-top check can't be made then (it failed the push gate on an
        // idle Mac, 2026-11-11). Skip rather than fail; the rest of the suite still runs.
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0
            || (session?["CGSSessionScreenIsLocked"] as? Bool) == true {
            throw XCTSkip("Display asleep or screen locked: occlusion can't be checked")
        }
        NSApp.deactivate()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        await waitUntil {
            !NSApp.isActive && NSWorkspace.shared.frontmostApplication?.processIdentifier != ownPID
        }
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        await waitUntil { vm.isVisible }
        try? await Task.sleep(for: .milliseconds(250))
        let panel = try XCTUnwrap(manager.window as? NSPanel)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.occlusionState.contains(.visible), "The bubble must draw over the active app")
        XCTAssertEqual(panel.level, .screenSaver)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertFalse(panel.isKeyWindow)
        XCTAssertFalse(NSApp.isActive)
        XCTAssertNotEqual(NSWorkspace.shared.frontmostApplication?.processIdentifier, ownPID)
        try saveSnapshot(named: "inactive-app-pill")
    }

    func testReplacementRejectsThePreviousCaretAndHide() async throws {
        let old = manager.show(nearPoint: anchor, waitForCaret: true)
        manager.hide()
        let current = manager.show(nearPoint: anchor, waitForCaret: true)
        manager.updateCaretAnchor(caretRect, for: old)
        XCTAssertFalse(current.isVisible)
        manager.updateCaretAnchor(nil, for: current)
        await waitUntil { current.isVisible }
        try? await Task.sleep(for: .milliseconds(350))
        XCTAssertTrue(manager.viewModel === current)
        XCTAssertTrue(try XCTUnwrap(manager.window).isVisible)
        XCTAssertEqual(manager.window?.frame.midX ?? 0, anchor.x, accuracy: 1)
    }

    func testHideBeforeCaretTimeoutDoesNotResurrectThePanel() async throws {
        let vm = manager.show(nearPoint: anchor, waitForCaret: true)
        manager.hide()
        await waitUntil { self.manager.viewModel == nil }
        try? await Task.sleep(for: .milliseconds(150))
        manager.updateCaretAnchor(caretRect, for: vm)
        XCTAssertNil(manager.viewModel)
        XCTAssertFalse(try XCTUnwrap(manager.window).isVisible)
    }

    func testRepeatedPresentationAfterWideMessageStartsCompact() async throws {
        let message = manager.show(nearPoint: anchor, initialState: .info("Copied — press ⌘V"))
        await waitUntil { message.isVisible }
        XCTAssertEqual(try XCTUnwrap(manager.window).frame.width, 200, accuracy: 1)
        let recording = manager.show(nearPoint: anchor)
        await waitUntil { recording.isVisible }
        XCTAssertLessThan(try XCTUnwrap(manager.window).frame.width, 150)
        XCTAssertEqual(recording.state, .recording)
    }

    func testNotchAndScaledControlsStillMeasureBeforeShowing() async throws {
        AppPreferences.shared.indicatorPosition = "notch"
        let notch = manager.show(nearPoint: anchor)
        await waitUntil { notch.isVisible }
        let notchWindow = try XCTUnwrap(manager.window)
        XCTAssertEqual(notchWindow.frame.maxY, try XCTUnwrap(notchWindow.screen).frame.maxY, accuracy: 1)

        AppPreferences.shared.indicatorPosition = "bottom"
        AppPreferences.shared.textScale = 1.6
        var layout = IndicatorLayout.default
        layout.setVisible(true, for: .stopButton)
        layout.setVisible(true, for: .cancelButton)
        AppPreferences.shared.indicatorLayout = layout.json
        let scaled = manager.show(nearPoint: anchor)
        await waitUntil { scaled.isVisible }
        let window = try XCTUnwrap(manager.window)
        XCTAssertFalse(window.ignoresMouseEvents)
        XCTAssertGreaterThan(window.frame.width, 150)
        XCTAssertLessThan(window.frame.width, 380)
        XCTAssertGreaterThan(window.frame.height, 40)
        try? await Task.sleep(for: .milliseconds(250))
        try saveSnapshot(named: "scaled-pill-with-controls")
    }

    func testLiveCaptionExpandsTheCompactPanelAndGrowsVertically() async throws {
        let vm = manager.show(nearPoint: anchor)
        await waitUntil { vm.isVisible }
        let window = try XCTUnwrap(manager.window)
        XCTAssertLessThan(window.frame.width, 150)
        let compactFrame = window.frame
        let streaming = StreamingTranscriptionController.shared
        streaming.updateCaption(confirmed: "", volatile: "Takie słowa pojawiają się podczas dyktowania.")
        await waitUntil { abs(window.frame.width - 380) <= 1 }
        XCTAssertEqual(window.frame.width, 380, accuracy: 1)
        XCTAssertGreaterThanOrEqual(window.frame.height, 30, "A single caption line may be shorter than the waveform")
        try saveSnapshot(named: "live-caption-first")
        let firstHeight = window.frame.height
        streaming.updateCaption(confirmed: String(repeating: "To jest dłuższy tekst podczas dyktowania. ", count: 5),
                                volatile: "Kolejne słowa pojawiają się na ekranie.")
        await waitUntil { window.frame.height > firstHeight }
        XCTAssertEqual(window.frame.width, 380, accuracy: 1)
        XCTAssertGreaterThan(window.frame.height, firstHeight)
        XCTAssertEqual(window.frame.midX, anchor.x, accuracy: 1)
        XCTAssertEqual(window.frame.minY, anchor.y + 20, accuracy: 1)
        try saveSnapshot(named: "live-caption-long")
        streaming.updateCaption(confirmed: "", volatile: "")
        await waitUntil { abs(window.frame.width - compactFrame.width) <= 1 }
        XCTAssertEqual(window.frame.width, compactFrame.width, accuracy: 1)
        XCTAssertEqual(window.frame.height, compactFrame.height, accuracy: 1)
    }

    /// The first Esc on a long recording swaps the compact meter for a longer sentence. The
    /// panel has to grow for it: it used to keep the meter's width and show "ess Esc to canc".
    func testCancelConfirmationWidensTheCompactPanel() async throws {
        let vm = manager.show(nearPoint: anchor)
        await waitUntil { vm.isVisible }
        let window = try XCTUnwrap(manager.window)
        let compactWidth = window.frame.width
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let textWidth = ("Press Esc to cancel" as NSString).size(withAttributes: [.font: font]).width
        XCTAssertLessThan(compactWidth, textWidth, "The compact pill must start narrower than the sentence")

        vm.isConfirmingCancel = true
        await waitUntil { window.frame.width >= textWidth + 20 }
        XCTAssertLessThan(window.frame.width, 200, "The pill hugs the sentence")
        XCTAssertEqual(window.frame.midX, anchor.x, accuracy: 1)
        try? await Task.sleep(for: .milliseconds(250))
        try saveSnapshot(named: "cancel-confirmation")

        vm.isConfirmingCancel = false
        await waitUntil { abs(window.frame.width - compactWidth) <= 1 }
    }

    func testLiveCaptionWithScaledControlsAndNotch() async throws {
        let prefs = AppPreferences.shared
        prefs.textScale = 1.6
        var layout = IndicatorLayout.default
        layout.setVisible(true, for: .stopButton)
        layout.setVisible(true, for: .cancelButton)
        prefs.indicatorLayout = layout.json
        for position in ["bottom", "notch"] {
            prefs.indicatorPosition = position
            StreamingTranscriptionController.shared.updateCaption(confirmed: "", volatile: "")
            let vm = manager.show(nearPoint: anchor)
            await waitUntil { vm.isVisible }
            let window = try XCTUnwrap(manager.window)
            let initialHeight = window.frame.height
            StreamingTranscriptionController.shared.updateCaption(
                confirmed: "Takie słowa pojawiają się podczas dyktowania. To jest dłuższy tekst.",
                volatile: "Kolejne słowa pojawiają się na ekranie.")
            await waitUntil { window.frame.height > initialHeight }
            XCTAssertGreaterThanOrEqual(window.frame.width, 444)
            XCTAssertGreaterThan(window.frame.height, initialHeight)
            XCTAssertFalse(window.ignoresMouseEvents)
            if position == "notch" {
                XCTAssertEqual(window.frame.maxY, try XCTUnwrap(window.screen).frame.maxY, accuracy: 1)
            }
            try saveSnapshot(named: "live-caption-scaled-\(position)")
            manager.hide()
            await waitUntil { self.manager.viewModel == nil }
        }
    }

    private var anchor: NSPoint {
        let frame = NSScreen.main!.frame
        return NSPoint(x: frame.midX, y: frame.midY)
    }

    private var caretRect: CGRect {
        let point = NSPoint(x: anchor.x + 180, y: anchor.y - 120)
        return CGRect(x: point.x, y: NSScreen.screens[0].frame.maxY - point.y, width: 1, height: 18)
    }

    private func waitUntil(_ predicate: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<100 {
            if predicate() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Indicator lifecycle did not settle within one second", file: file, line: line)
    }

    private func saveSnapshot(named name: String) throws {
        let host = try XCTUnwrap(manager.window?.contentView)
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
