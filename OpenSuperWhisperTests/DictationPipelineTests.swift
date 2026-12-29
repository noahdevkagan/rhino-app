//
//  DictationPipelineTests.swift
//  OpenSuperWhisperTests
//
//  Covers the parallel-recording pipeline: the shared engine gate serializes transcriptions
//  (so the non-thread-safe whisper context is never hit twice at once), and the DictationPipeline
//  drains clips in recording-start order while tracking how many are still pending.
//

import AppKit
import XCTest
@testable import OpenSuperWhisper

final class AsyncSemaphoreTests: XCTestCase {

    /// A 1-permit semaphore must never let two holders through at once — the core of the
    /// serialization fix. A naive actor (relying on reentrancy) would fail this.
    func testOnePermitAllowsOnlyOneHolderAtATime() async {
        let sem = AsyncSemaphore(1)

        actor Tracker {
            private(set) var maxActive = 0
            private var active = 0
            func enter() { active += 1; maxActive = max(maxActive, active) }
            func leave() { active -= 1 }
        }
        let tracker = Tracker()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    await sem.wait()
                    await tracker.enter()
                    try? await Task.sleep(nanoseconds: 5_000_000)
                    await tracker.leave()
                    await sem.signal()
                }
            }
        }

        let maxActive = await tracker.maxActive
        XCTAssertEqual(maxActive, 1, "the 1-permit semaphore must serialize to a single holder")
    }

    /// Two permits should allow up to two concurrent holders (sanity check that it's a real
    /// counting semaphore, not an accidental hard mutex).
    func testTwoPermitsAllowTwoConcurrentHolders() async {
        let sem = AsyncSemaphore(2)

        actor Tracker {
            private(set) var maxActive = 0
            private var active = 0
            func enter() { active += 1; maxActive = max(maxActive, active) }
            func leave() { active -= 1 }
        }
        let tracker = Tracker()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<6 {
                group.addTask {
                    await sem.wait()
                    await tracker.enter()
                    try? await Task.sleep(nanoseconds: 10_000_000)
                    await tracker.leave()
                    await sem.signal()
                }
            }
        }

        let maxActive = await tracker.maxActive
        XCTAssertEqual(maxActive, 2, "two permits should allow exactly two concurrent holders")
    }
}

@MainActor
final class DictationPipelineTests: XCTestCase {

    private final class OrderBox { var order: [String] = [] }

    /// Enqueued clips are transcribed strictly in recording-start (FIFO) order, and `pendingCount`
    /// reflects the backlog: full right after enqueue, zero once drained.
    func testProcessesInRecordingStartOrderAndTracksPendingCount() async {
        let prefs = AppPreferences.shared
        let savedHistory = prefs.saveTranscriptionHistory
        let savedPaste = prefs.autoPasteTranscription
        let savedCopy = prefs.autoCopyToClipboard
        let savedAI = prefs.aiPostProcessingEnabled
        // Keep process() side-effect-free: no DB write, no synthetic paste, no LLM network call.
        prefs.saveTranscriptionHistory = false
        prefs.autoPasteTranscription = false
        prefs.autoCopyToClipboard = false
        prefs.aiPostProcessingEnabled = false
        // Auto-paste off now always stashes the text on the clipboard: keep that off the real one.
        let testBoard = NSPasteboard(name: NSPasteboard.Name("OpenSuperWhisperTests." + UUID().uuidString))
        let savedBoard = TranscriptInserter.pasteboard
        TranscriptInserter.pasteboard = testBoard
        defer {
            TranscriptInserter.pasteboard = savedBoard
            testBoard.releaseGlobally()
            prefs.saveTranscriptionHistory = savedHistory
            prefs.autoPasteTranscription = savedPaste
            prefs.autoCopyToClipboard = savedCopy
            prefs.aiPostProcessingEnabled = savedAI
        }

        let pipeline = DictationPipeline.shared
        let box = OrderBox()
        pipeline.transcribeOverride = { url, _ in
            box.order.append(url.lastPathComponent)
            return "text for \(url.lastPathComponent)"
        }
        defer { pipeline.transcribeOverride = nil }

        for i in 0..<3 {
            pipeline.enqueue(
                tempURL: URL(fileURLWithPath: "/tmp/osw-pipeline-test-\(i).wav"),
                startedAt: Date(),
                streamedFallback: "",
                context: DictationPipeline.ContextSnapshot(),
                modelOption: nil)
        }
        // enqueue is synchronous and the drain loop only runs once we await below, so the whole
        // backlog is visible here.
        XCTAssertEqual(pipeline.pendingCount, 3)

        var waited = 0
        while pipeline.isProcessing && waited < 500 {
            try? await Task.sleep(nanoseconds: 10_000_000)
            waited += 1
        }

        XCTAssertFalse(pipeline.isProcessing, "pipeline should finish draining the queue")
        XCTAssertEqual(box.order,
                       ["osw-pipeline-test-0.wav", "osw-pipeline-test-1.wav", "osw-pipeline-test-2.wav"],
                       "clips must be transcribed in recording-start order")
        XCTAssertEqual(pipeline.pendingCount, 0, "pendingCount returns to zero once drained")
    }

    func testDiscardDuringCleanupDoesNotPasteOrDiscardNextTake() async throws {
        let prefs = AppPreferences.shared
        let (history, paste) = (prefs.saveTranscriptionHistory, prefs.autoPasteTranscription)
        prefs.saveTranscriptionHistory = false
        prefs.autoPasteTranscription = false
        let board = NSPasteboard(name: .init(UUID().uuidString))
        let original = TranscriptInserter.pasteboard
        TranscriptInserter.pasteboard = board
        let pipeline = DictationPipeline.shared
        defer {
            pipeline.transcribeOverride = nil
            pipeline.cleanupOverride = nil
            prefs.saveTranscriptionHistory = history
            prefs.autoPasteTranscription = paste
            TranscriptInserter.pasteboard = original
            board.releaseGlobally()
        }
        func enqueue() throws -> URL {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data([1]).write(to: url)
            pipeline.enqueue(tempURL: url, startedAt: Date(), streamedFallback: "", context: .init(), modelOption: nil)
            return url
        }
        var seen: [URL] = []
        pipeline.transcribeOverride = { url, _ in
            seen.append(url)
            XCTAssertNil(board.string(forType: .string), "Discarded text reached the clipboard")
            return seen.count == 1 ? "Discard me" : "Keep me"
        }
        var resume: CheckedContinuation<Void, Never>?
        pipeline.cleanupOverride = { text in
            if text == "Discard me" {
                await withCheckedContinuation { resume = $0 }
            }
            return text
        }
        let first = try enqueue()
        let queued = try enqueue()
        for _ in 0..<500 where resume == nil { try await Task.sleep(nanoseconds: 2_000_000) }
        let continuation = try XCTUnwrap(resume)
        XCTAssertEqual(pipeline.pendingCount, 2)
        pipeline.discardEverything()
        let next = try enqueue()
        continuation.resume()
        for _ in 0..<500 where pipeline.isProcessing { try await Task.sleep(nanoseconds: 2_000_000) }
        XCTAssertEqual(seen, [first, next])
        XCTAssertEqual(pipeline.pendingCount, 0)
        XCTAssertTrue(board.string(forType: .string)?.contains("Keep me") == true)
        for url in [first, queued, next] { XCTAssertFalse(FileManager.default.fileExists(atPath: url.path)) }
    }

    func testSubmitRequiresSameProcessAndFieldAndUncancelledTake() async throws {
        typealias Target = DictationPipeline.SubmitTarget
        let a = Target(processID: 1, field: FocusToken(ref: "field" as NSString))
        let hidden = Target(processID: 1, field: nil)
        var returns = 0
        for target in [a, Target(processID: 2, field: a.field),
                       Target(processID: 1, field: FocusToken(ref: "other" as NSString)), nil] {
            try await DictationPipeline.submitIfUnchanged(a, current: { target }, pressReturn: { returns += 1 })
        }
        XCTAssertEqual(returns, 1, "Only the same app and field submits")
        // An app that hides its focused element (Messages, Electron) still submits,
        // and so does a take with no reading at insert time.
        for (target, now) in [(hidden, hidden), (hidden, a), (nil, a)] as [(Target?, Target?)] {
            try await DictationPipeline.submitIfUnchanged(target, current: { now }, pressReturn: { returns += 1 })
        }
        XCTAssertEqual(returns, 4)
        try await DictationPipeline.submitIfUnchanged(hidden, current: { Target(processID: 2, field: nil) },
                                                      pressReturn: { returns += 1 })
        XCTAssertEqual(returns, 4, "Another app took focus")
        let pending = Task {
            try await DictationPipeline.submitIfUnchanged(a, current: { a }, pressReturn: { returns += 1 })
        }
        await Task.yield()
        pending.cancel()
        do {
            try await pending.value
            XCTFail("A cancelled submit should throw")
        } catch is CancellationError {}
        XCTAssertEqual(returns, 4)
    }

    /// A Command Mode take hands its transcript to the rewrite as the instruction, with the
    /// captured selection, and never reaches dictation insertion or history.
    func testCommandTakeRoutesTranscriptToRewrite() async {
        let prefs = AppPreferences.shared
        let savedHistory = prefs.saveTranscriptionHistory
        prefs.saveTranscriptionHistory = false
        defer { prefs.saveTranscriptionHistory = savedHistory }

        let pipeline = DictationPipeline.shared
        pipeline.transcribeOverride = { _, _ in "make this shorter" }
        var seen: [(String, String)] = []
        // A failure, so nothing is pasted anywhere during the test.
        pipeline.commandRewriteOverride = { selection, instruction in
            seen.append((selection, instruction))
            return .failure(.unchanged)
        }
        defer {
            pipeline.transcribeOverride = nil
            pipeline.commandRewriteOverride = nil
        }

        pipeline.enqueue(
            tempURL: URL(fileURLWithPath: "/tmp/osw-command-test.wav"),
            startedAt: Date(), streamedFallback: "",
            context: DictationPipeline.ContextSnapshot(), modelOption: nil,
            command: CommandSelection(text: "a long selected sentence", method: .copy, processID: nil))

        var waited = 0
        while pipeline.isProcessing && waited < 500 {
            try? await Task.sleep(nanoseconds: 10_000_000)
            waited += 1
        }
        XCTAssertEqual(seen.count, 1)
        XCTAssertEqual(seen.first?.0, "a long selected sentence")
        XCTAssertEqual(seen.first?.1, "make this shorter")
    }
}
