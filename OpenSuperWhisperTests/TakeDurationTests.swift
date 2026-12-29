import AVFoundation
import XCTest
@testable import OpenSuperWhisper

/// macOS can end a recording on its own; the take must be judged by what was captured.
final class TakeDurationTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    private func writeAudio(seconds: Double) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM), AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let frames = AVAudioFrameCount(seconds * 16000)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
        buffer.frameLength = frames
        try file.write(from: buffer)
    }

    private func isDiscarded(reportedTime: TimeInterval?, wasRecording: Bool) -> Bool {
        AudioRecorder.shouldDiscardRecording(duration: AudioRecorder.takeDuration(
            reportedTime: reportedTime, wasRecording: wasRecording, fileURL: url))
    }

    func testTakeEndedByTheSystemIsKept() throws {
        try writeAudio(seconds: 3)
        XCTAssertFalse(isDiscarded(reportedTime: 0, wasRecording: false))
    }

    func testShortOrEmptyTakeEndedByTheSystemIsDropped() throws {
        XCTAssertTrue(isDiscarded(reportedTime: 0, wasRecording: false), "no file")
        try writeAudio(seconds: 0.5)
        XCTAssertTrue(isDiscarded(reportedTime: 0, wasRecording: false))
        try Data(count: 4096).write(to: url)
        XCTAssertTrue(isDiscarded(reportedTime: 0, wasRecording: false), "header only")
    }

    func testUnfinishedFileIsJudgedByItsBytes() throws {
        try Data(count: 4096 + 3 * 16000 * 4).write(to: url)
        XCTAssertFalse(isDiscarded(reportedTime: 0, wasRecording: false))
    }

    func testRunningRecorderIsTrustedOverTheFile() throws {
        try writeAudio(seconds: 3)
        XCTAssertTrue(isDiscarded(reportedTime: 0.4, wasRecording: true))
        XCTAssertFalse(isDiscarded(reportedTime: 1.2, wasRecording: true))
    }
}
