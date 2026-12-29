import AppKit
import Combine
import Foundation

/// Runs hotkey dictations (transcribe → save → paste) on a background, serial queue so the user is
/// never blocked from starting the next recording while a previous one is still being transcribed.
/// Items are processed strictly in recording-start order, so their pasted text lands in the same
/// order the clips were recorded — recording is decoupled from transcription, but output order is
/// preserved.
///
/// Concurrency: the pipeline drains its own queue serially, and `TranscriptionService.transcribeAudio`
/// additionally serializes against every other transcription source (file-drop queue, reruns) via a
/// shared gate — the engines share one non-thread-safe context. Because no other transcription can
/// interleave a given item's run, reading `lastUsedModel`/`lastUsedFallback` right after it is safe.
@MainActor
final class DictationPipeline: ObservableObject {
    static let shared = DictationPipeline()

    /// Frontmost-app context captured at record time, carried per dictation so the history row
    /// shows where THIS clip was dictated — not wherever focus moved to by the time it's processed.
    struct ContextSnapshot {
        var appName: String? = nil
        var bundleID: String? = nil
        var windowTitle: String? = nil
        var fullURL: String? = nil
    }

    private struct PendingDictation {
        let id: UUID
        let seq: Int
        let startedAt: Date
        /// When the user stopped this recording. `stoppedAt - startedAt` is the clip length
        /// used by the long-recording hold — cheaper than probing the audio file, which the
        /// #latency note below keeps off the path between the engine finishing and the paste.
        let stoppedAt: Date
        let tempURL: URL
        let streamedFallback: String
        let context: ContextSnapshot
        /// Model that was active when this clip was recorded. Applied for this clip's transcription
        /// even if a later recording has since switched the global model. (#model-snapshot)
        let modelOption: DictationModelOption?
        /// This take was started by the submit mouse button, so press Return after inserting (#50).
        let submitAfterInsert: Bool
        /// A Command Mode take: the transcript is an instruction for rewriting this selection,
        /// not text to insert.
        let command: CommandSelection?
    }

    /// Dictations waiting in the queue plus the one currently being processed. Drives optional
    /// UI (the indicator shows the count while recording) and diagnostics.
    @Published private(set) var pendingCount = 0
    /// True while the background loop is draining the queue.
    @Published private(set) var isProcessing = false

    /// Cancelling one take must not poison the next take queued while it unwinds.
    private var activeTake: Task<Void, Never>?

    /// Test seam: when set, used instead of the real engine so unit tests can exercise queue
    /// ordering / pendingCount / no-speech / failure paths without a model. nil in production.
    var transcribeOverride: ((URL, Settings) async throws -> String)?

    var cleanupOverride: ((String) async -> String)?

    /// Throws away everything queued and in flight: nothing is inserted, saved, or pasted.
    ///
    /// The clip being transcribed cannot be un-transcribed, so the engine is asked to stop and
    /// whatever it returns is dropped on the floor. Anything still queued never starts.
    func discardEverything() {
        guard isProcessing || !queue.isEmpty else { return }

        activeTake?.cancel()
        for item in queue {
            try? FileManager.default.removeItem(at: item.tempURL)
        }
        queue.removeAll()
        refreshPendingCount()
    }

    private var queue: [PendingDictation] = []
    private var seqCounter = 0
    private var loopTask: Task<Void, Never>?

    private let transcriptionService = TranscriptionService.shared
    private let recordingStore = RecordingStore.shared
    private let recorder = AudioRecorder.shared

    private init() {}

    /// Enqueue a finished recording for background transcription + paste. Returns immediately; the
    /// work drains on the serial loop. Called on the main actor from the indicator's stop handler.
    /// `seq` is monotonic and assigned here, so append order == recording-start order.
    func enqueue(tempURL: URL, startedAt: Date, streamedFallback: String,
                 context: ContextSnapshot, modelOption: DictationModelOption?,
                 submitAfterInsert: Bool = false, command: CommandSelection? = nil,
                 stoppedAt: Date = Date()) {
        seqCounter += 1
        queue.append(PendingDictation(
            id: UUID(),
            seq: seqCounter,
            startedAt: startedAt,
            stoppedAt: stoppedAt,
            tempURL: tempURL,
            streamedFallback: streamedFallback,
            context: context,
            modelOption: modelOption,
            submitAfterInsert: submitAfterInsert,
            command: command))
        refreshPendingCount()
        startLoopIfNeeded()
    }

    private func startLoopIfNeeded() {
        guard loopTask == nil else { return }
        isProcessing = true
        loopTask = Task { [weak self] in
            guard let self else { return }
            while let next = self.dequeue() {
                let take = Task { await self.process(next) }
                self.activeTake = take
                await take.value
                self.activeTake = nil
                self.refreshPendingCount()
            }
            self.isProcessing = false
            self.loopTask = nil
            self.refreshPendingCount()
        }
    }

    /// Pop the earliest-recorded pending dictation. FIFO == start order (seq is monotonic and the
    /// queue is only appended to on the main actor), so no explicit sort is needed. There is no
    /// `await` between a failing `dequeue()` and the loop clearing `loopTask`, so — on the main
    /// actor — a concurrent `enqueue` can never strand an item.
    private func dequeue() -> PendingDictation? {
        guard !queue.isEmpty else { return nil }
        // Moving from pending to active does not change the total.
        return queue.removeFirst()
    }

    private func refreshPendingCount() {
        pendingCount = queue.count + (activeTake == nil ? 0 : 1)
    }

    private func process(_ item: PendingDictation) async {
        do {
            try Task.checkCancellation()
            let settings = Settings()
            let rawText: String
            if let transcribeOverride {
                rawText = try await transcribeOverride(item.tempURL, settings)
            } else {
                rawText = try await transcriptionService.transcribeAudio(
                    url: item.tempURL, settings: settings, modelOverride: item.modelOption)
            }
            try Task.checkCancellation()
            // Snapshot before any further await lets a rerun overwrite the model.
            let modelUsed = transcriptionService.lastUsedModel?.displayName ?? ModelCatalog.activeOption()?.displayName
            let wasFallback = transcriptionService.lastUsedFallback
            var text = AppPreferences.shared.cleanTranscription(rawText)

            // File pass found nothing. Fall back to the live preview if it caught the words (short
            // clip); only with neither is it genuinely "no speech" — then drop it (no empty
            // recording) and surface a brief notice. (#short-dictation)
            if text == TranscriptionResult.noSpeech
                || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let fallback = AppPreferences.shared
                    .cleanTranscription(item.streamedFallback)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !fallback.isEmpty else {
                    try? FileManager.default.removeItem(at: item.tempURL)
                    IndicatorWindowManager.shared.flash(.info("No speech detected"))
                    return
                }
                // The preview bypasses TranscriptionService's number formatter.
                text = NumberCompaction.apply(fallback, style: AppPreferences.shared.numberFormattingStyle)
            }

            // Command Mode: the transcript is the instruction. Rewrite the selection and paste
            // over it; nothing is saved to history (the instruction alone isn't a dictation).
            if let command = item.command {
                try? FileManager.default.removeItem(at: item.tempURL)
                await runCommand(command, instruction: text)
                return
            }

            // Snippets: the whole dictation is a saved trigger ("my calendar link"), so insert
            // its text exactly. It skips everything below that rewrites words (cleanup, spoken
            // punctuation, British spelling, the dictionary, greetings) and, at insertion, the
            // spacing and caret fitting: a URL or an address must land as the user typed it.
            // Triggers go through the same transforms the transcript did, so they compare alike.
            let snippet = AppPreferences.shared.matchingSnippet(text) {
                AppPreferences.shared.snippetTriggerTranscriptForm($0, settings: settings)
            }
            let spokenTrailingMark: Bool
            var spokenSubmit = false
            if let snippet {
                text = snippet.expansion
                spokenTrailingMark = false
            } else {
                // Optional LLM cleanup (no-op when disabled; returns the raw text on failure). The
                // app-aware formatting rules are keyed off the app that was frontmost when the clip was
                // RECORDED — the app the user was dictating into — not whatever is frontmost now that
                // the background queue got to it. (parallel-recording)
                CleanupOffer.noteDictation(text)
                // Did the user say the closing "period"/"comma"? Spoken punctuation turns it into the
                // mark inside cleanup; insertion must then keep it even where it would drop an
                // engine-added one (ContextCasing).
                let prefs = AppPreferences.shared
                let formatting = prefs.cleanupMode == .formatOnly
                    || (prefs.aiPostProcessingEnabled && prefs.smartFormattingEnabled)
                spokenTrailingMark = formatting && ContextCasing.endsWithSpokenMark(
                    text, language: prefs.whisperLanguage)
                if let cleanupOverride {
                    text = await cleanupOverride(text)
                } else {
                    text = await LLMPostProcessor.process(text, bundleID: item.context.bundleID)
                }
                try Task.checkCancellation()
                // Again after cleanup, which tends to American spellings. (A no-op when off.)
                text = prefs.applyBritishSpelling(text)
                // The cleanup model doesn't know the user's spellings and can undo them, so the
                // dictionary gets the last word. (A no-op pass when cleanup is off.)
                text = settings.applyCustomDictionary(text, afterCleanup: true)
                // Brit mode: "Hi, Steve" → "Hi Steve". After cleanup, which can add the comma back.
                text = prefs.applyBritGreetings(text)

                // Trailing "press enter" voice command (opt-in): strip it and remember to press
                // Return after insertion, submitting the message/prompt.
                let stripped = prefs.stripSubmitCommand(text)
                text = stripped.text
                spokenSubmit = stripped.submit
            }
            // Either route asks for the same thing: send Return once the text is in.
            let shouldSubmit = spokenSubmit || item.submitAfterInsert
            let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            // A very long clip is held instead of pasted: at that length it's far more likely
            // a mic left running (hands-free lock forgotten during a movie) than a deliberate
            // dictation, and by now the "transcript" is minutes of whatever the mic overheard
            // landing wherever the cursor is. Clipboard + notice keeps the text one ⌘V away
            // when it WAS deliberate; the history row below keeps it recoverable either way.
            let holdLongClip = hasText && AppPreferences.shared.reviewLongRecordings
                && Self.isLongClip(duration: item.stoppedAt.timeIntervalSince(item.startedAt))

            // Insert BEFORE the history save: the user is watching the cursor, not the history
            // list, so the file move + duration probe below must not sit between the engine
            // finishing and the text landing. (#latency)
            let submitTarget = shouldSubmit && hasText && !holdLongClip ? SubmitTarget.current() : nil
            let outcome: TranscriptInserter.Outcome
            if holdLongClip {
                ClipboardUtil.copyToClipboard(text)
                outcome = .skipped
            } else {
                outcome = hasText
                    ? insertText(text, spokenTrailingMark: spokenTrailingMark, verbatim: snippet != nil)
                    : .skipped
            }

            // Submit only when auto-paste actually inserted text somewhere. A short settle delay lets
            // the pasted text land in the field before Return reaches it.
            // A discard from here on only skips Return: the text is already in the field, so
            // history and the word count must still record it.
            if shouldSubmit && outcome == .inserted {
                try? await Self.submitIfUnchanged(submitTarget)
            }

            // Watch for the user retyping a word we got wrong. Not after a submit: the text has
            // left the field. Not after a snippet: its text was typed by the user, not heard, so
            // an edit to it says nothing about what Rhino mishears.
            if outcome == .inserted && !shouldSubmit && snippet == nil {
                DictionaryAutoLearn.shared.watch(inserted: IndicatorViewModel.applyPostProcessing(text))
            }

            if holdLongClip {
                IndicatorWindowManager.shared.flash(.info("Long recording — copied, press ⌘V to paste"))
            }

            // The text could not be inserted but is on the clipboard — tell the user what happened
            // and what to do, instead of letting the dictation appear to vanish.
            switch outcome {
            case .noTarget:
                IndicatorWindowManager.shared.flash(.info("Copied — press ⌘V to paste"))
            case .noPermission:
                IndicatorWindowManager.shared.flash(.error(
                    "Couldn't paste — re-add Rhino in System Settings → Accessibility. Copied — press ⌘V"))
            case .inserted, .skipped:
                break
            }

            // A snippet is saved text, not dictation: it counts no words toward the free
            // weekly limit. (History below still records it like any dictation.)
            if hasText && snippet == nil {
                UnlockRhino.shared.record(text: text)
            }

            if hasText && AppPreferences.shared.saveTranscriptionHistory {
                // Use the record-start time as the row timestamp (when the user actually dictated),
                // not the later processing time. The id suffix keeps two clips that finish within
                // the same second from colliding on one on-disk file.
                let timestamp = item.startedAt
                let recordingId = item.id
                let fileName = "\(Int(timestamp.timeIntervalSince1970))-\(recordingId.uuidString.prefix(8)).wav"
                let finalURL = Recording(
                    id: recordingId,
                    timestamp: timestamp,
                    fileName: fileName,
                    transcription: text,
                    duration: 0,
                    status: .completed,
                    progress: 1.0,
                    sourceFileURL: nil
                ).url

                do {
                    try recorder.moveTemporaryRecording(from: item.tempURL, to: finalURL)
                    await storeRecording(
                        id: recordingId, timestamp: timestamp, fileName: fileName,
                        finalURL: finalURL, transcription: text,
                        status: .completed, progress: 1.0, context: item.context,
                        modelUsed: modelUsed, wasFallback: wasFallback, discardIfCancelled: false)
                } catch {
                    // The text already reached the user, so a failed history save must not surface
                    // as a failed dictation. Drop the audio and keep the successful insertion.
                    print("Failed to save dictation to history: \(error)")
                    try? FileManager.default.removeItem(at: item.tempURL)
                }
            } else {
                try? FileManager.default.removeItem(at: item.tempURL)
            }
        } catch {
            // Engine cancellation can arrive as a library error. Never turn a
            // discarded take into a retryable failure or a history entry.
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: item.tempURL)
                return
            }
            let reason = Self.failureReason(for: error)
            let detail = Self.failureDetail(
                for: error,
                engineError: transcriptionService.engineError,
                attemptedModel: item.modelOption?.displayName ?? ModelCatalog.activeOption()?.displayName)
            print("Dictation transcription failed: \(detail)")
            // Unconditionally into the unified log (not gated on Diag.isEnabled): failures are
            // rare, and when history is off this line is the only durable record of what broke.
            Diag.log.error("dictation failed: \(detail, privacy: .public)")
            // Don't lose the audio on failure. When history is on, keep the recording with a .failed
            // status + retry message so it shows in the log and can be re-run with the regenerate (↻)
            // button. Otherwise discard. Either way, surface the failure — silent loss is worse.
            if AppPreferences.shared.saveTranscriptionHistory,
               let saved = persistFailedRecording(timestamp: item.startedAt, tempURL: item.tempURL) {
                await storeRecording(
                    id: saved.id, timestamp: saved.timestamp, fileName: saved.fileName,
                    finalURL: saved.url, transcription: "\(reason) — click ↻ to try again.",
                    status: .failed, progress: 0, context: item.context,
                    modelUsed: nil, wasFallback: false, failureDetail: detail)
            } else {
                try? FileManager.default.removeItem(at: item.tempURL)
            }
            if !Task.isCancelled { IndicatorWindowManager.shared.flash(.error(reason)) }
        }
    }

    struct SubmitTarget: Equatable {
        let processID: pid_t
        /// nil where the app hides its focused element (Messages, Electron). Paste still
        /// lands there, so only the app is compared.
        let field: FocusToken?

        @MainActor static func current() -> SubmitTarget? {
            let env = LiveSelectionCaptureEnvironment()
            guard let pid = env.frontmostProcessID() else { return nil }
            return SubmitTarget(processID: pid, field: env.focusedElement())
        }

        /// Same app, and the same field whenever both readings can see one.
        func stillFocused(in now: SubmitTarget?) -> Bool {
            guard let now, now.processID == processID else { return false }
            if let field, let current = now.field { return field == current }
            return true
        }
    }

    /// Paste is asynchronous. Only send Return if the same field still has focus. With no
    /// reading at insert time there is nothing to compare, so Return goes as it used to.
    static func submitIfUnchanged(_ target: SubmitTarget?,
                                  current: @MainActor () -> SubmitTarget? = { SubmitTarget.current() },
                                  pressReturn: () -> Void = { TextInserter.pressReturn() }) async throws {
        try await Task.sleep(nanoseconds: 120_000_000)
        try Task.checkCancellation()
        if let target, !target.stillFocused(in: current()) { return }
        pressReturn()
    }

    /// Command Mode's second half: rewrite, re-check the selection is still the one captured,
    /// then paste over it. Any failure leaves the user's text and clipboard as they were and
    /// says why on the indicator.
    private func runCommand(_ command: CommandSelection, instruction: String) async {
        // The rewrite is the model's edit, not the user's: a field change from it must not be
        // read as a correction of the previous dictation.
        DictionaryAutoLearn.shared.stop(reason: "Command Mode take started")
        // Command presses wait until this take's rewrite, re-copy and paste are done, plus a
        // beat for the ⌘V to be serviced: a new capture's ⌘C would otherwise snapshot this
        // take's selection or borrowed text as "the user's clipboard".
        SelectionCapture.beginOperation()
        defer {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(ClipboardUtil.userPasteGrace * 1_000_000_000))
                SelectionCapture.endOperation()
            }
        }
        let start = CFAbsoluteTimeGetCurrent()
        let result: Result<String, CommandMode.Failure>
        if let commandRewriteOverride {
            result = await commandRewriteOverride(command.text, instruction)
        } else {
            result = await CommandMode.rewrite(selection: command.text, instruction: instruction)
        }
        print(String(format: "Command Mode: rewrite %.0fms", (CFAbsoluteTimeGetCurrent() - start) * 1000))
        if Task.isCancelled { return }

        let failure: CommandMode.Failure?
        switch result {
        case .failure(let reason):
            failure = reason
        case .success(let rewrite):
            let reason = await SelectionCapture.verifyBeforeReplace(
                command, in: LiveSelectionCaptureEnvironment())
            guard !Task.isCancelled else { return }
            if let reason {
                failure = reason
            } else if TranscriptInserter.replaceSelection(with: rewrite) == .noPermission {
                failure = .noPermission
            } else {
                failure = nil
            }
        }
        if let failure {
            Diag.log.notice("command mode: \(String(describing: failure), privacy: .public)")
            IndicatorWindowManager.shared.flash(failure.isInfo ? .info(failure.message)
                                                               : .error(failure.message))
        }
    }

    /// Test seam for Command Mode's model call. nil in production.
    var commandRewriteOverride: ((String, String) async -> Result<String, CommandMode.Failure>)?

    /// A dictation this long stops being pasted automatically (see the hold in `process`).
    /// 5 minutes: deliberate dictations — even Noah's long emails — finish well under it,
    /// while an accidental hands-free recording (the movie case) sails past.
    nonisolated static let longClipHoldThreshold: TimeInterval = 300

    /// Whether a clip of `duration` should be held on the clipboard instead of pasted.
    /// Internal (not private) so tests can pin the boundary.
    nonisolated static func isLongClip(duration: TimeInterval) -> Bool {
        duration >= longClipHoldThreshold
    }

    /// The one thing the user can act on, not a stack trace. The generic labels stay short so
    /// they fit the indicator flash; the raw error goes into the row's failureDetail instead.
    /// Internal (not private) so tests can pin the mapping.
    nonisolated static func failureReason(for error: Error) -> String {
        switch error {
        case TranscriptionError.contextInitializationFailed:
            return "Model not loaded — check Settings → Models"
        case TranscriptionError.audioConversionFailed:
            return "Couldn't read the recording's audio"
        default:
            return "Transcription failed"
        }
    }

    /// Verbatim technical detail persisted alongside a failed recording: the raw error, the
    /// engine loader's message when there is one (missing model file, corrupt download, …), and
    /// the model that was attempted. This is what a later debug pass reads — the empty-modelUsed
    /// failed rows in the field were undiagnosable precisely because none of it was kept.
    nonisolated static func failureDetail(for error: Error, engineError: String?, attemptedModel: String?) -> String {
        var parts = [String(describing: error)]
        if let engineError, !engineError.isEmpty {
            parts.append(engineError)
        }
        if let attemptedModel, !attemptedModel.isEmpty {
            parts.append("model: \(attemptedModel)")
        }
        return parts.joined(separator: " · ")
    }

    /// Insert a recording (already at its final URL) into the store with the measured audio duration
    /// and the captured source context (app / window / URL / model used). Moved here from the
    /// indicator view model so the save path is shared and can't drift.
    private func storeRecording(id: UUID, timestamp: Date, fileName: String, finalURL: URL,
                                transcription: String, status: RecordingStatus, progress: Float,
                                context: ContextSnapshot,
                                modelUsed: String?, wasFallback: Bool,
                                failureDetail: String? = nil, discardIfCancelled: Bool = true) async {
        // `modelUsed`/`wasFallback` are captured by the caller right after `transcribeAudio`
        // returns — NOT read here, because the `await` below can suspend long enough for another
        // transcription to overwrite them on the shared service. (parallel-recording review)
        let realDuration = await IndicatorViewModel.audioDuration(of: finalURL)
        if discardIfCancelled && Task.isCancelled {
            try? FileManager.default.removeItem(at: finalURL)
            return
        }
        recordingStore.addRecording(Recording(
            id: id,
            timestamp: timestamp,
            fileName: fileName,
            transcription: transcription,
            duration: realDuration,
            status: status,
            progress: progress,
            sourceFileURL: nil,
            sourceAppName: context.appName,
            sourceWindowTitle: context.windowTitle,
            sourceURL: context.fullURL,
            modelUsed: modelUsed,
            wasFallback: wasFallback,
            failureDetail: failureDetail))
    }

    /// Move a temp recording to its permanent location after a FAILED transcription so the audio
    /// survives and can be re-run from the history list. Returns the saved identity, or nil if the
    /// move failed (then the temp is discarded).
    private func persistFailedRecording(timestamp: Date, tempURL: URL) -> (id: UUID, timestamp: Date, fileName: String, url: URL)? {
        let id = UUID()
        let fileName = "\(Int(timestamp.timeIntervalSince1970))-\(id.uuidString.prefix(8)).wav"
        let finalURL = Recording(
            id: id,
            timestamp: timestamp,
            fileName: fileName,
            transcription: "",
            duration: 0,
            status: .failed,
            progress: 0,
            sourceFileURL: nil
        ).url
        do {
            try recorder.moveTemporaryRecording(from: tempURL, to: finalURL)
            return (id, timestamp, fileName, finalURL)
        } catch {
            print("Failed to persist failed recording: \(error)")
            return nil
        }
    }

    /// Runs the shared insertion policy (`TranscriptInserter`, shared with the re-paste shortcut)
    /// and reports what happened, so the caller can flash the right notice when the text ended up
    /// on the clipboard instead of in the focused app.
    @discardableResult
    private func insertText(_ text: String, spokenTrailingMark: Bool,
                            verbatim: Bool = false) -> TranscriptInserter.Outcome {
        // `verbatim` (a snippet): the text goes in exactly as stored, with no sentence spacing
        // and no casing or period fitted to the caret. A multi-line one is pasted even in
        // typing mode: typed newlines are Return keystrokes, which send a Slack or Messages
        // message halfway through the address.
        TranscriptInserter.insert(verbatim ? text : IndicatorViewModel.applyPostProcessing(text),
                                  honorAutoPastePreference: true,
                                  fitToContext: !verbatim,
                                  spokenTrailingMark: spokenTrailingMark,
                                  forcePaste: verbatim && Self.isMultiline(text))
    }

    /// Internal so tests can pin it.
    nonisolated static func isMultiline(_ text: String) -> Bool {
        text.contains(where: \.isNewline)
    }
}
