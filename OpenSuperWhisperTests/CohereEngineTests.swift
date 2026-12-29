import FluidAudio
import XCTest

@testable import OpenSuperWhisper

/// Cohere Transcribe 2.0 Nano is an opt-in third engine ("cohere"). These tests pin the
/// language mapping (nil = Nano auto-detects), the language list the picker offers, and
/// that the model is never treated as installed (or offered in the menu) without its files.
final class CohereEngineTests: XCTestCase {

    func testSelectedLanguageMapsToCohereLanguage() {
        XCTAssertEqual(CohereEngine.languageHint(for: "en"), .english)
        XCTAssertEqual(CohereEngine.languageHint(for: "de"), .german)
        XCTAssertEqual(CohereEngine.languageHint(for: "ja"), .japanese)
        XCTAssertEqual(CohereEngine.languageHint(for: "ko"), .korean)
    }

    func testAutoAndUncoveredLanguagesAutoDetect() {
        XCTAssertNil(CohereEngine.languageHint(for: "auto"))
        for code in ["ru", "tr", "uk", "ca"] {
            XCTAssertNil(CohereEngine.languageHint(for: code), code)
        }
    }

    func testPickerOffersNanosFourteenLanguagesPlusAuto() {
        let langs = EngineCapabilities.supportedLanguages(engine: "cohere", fluidAudioModelVersion: "")
        XCTAssertEqual(langs.first, "auto")
        XCTAssertEqual(Set(langs.dropFirst()).count, 14)
        // Every offered code must map to a real Cohere language, never silently to auto.
        for code in langs.dropFirst() {
            XCTAssertNotNil(CohereEngine.languageHint(for: code), code)
        }
    }

    func testOnlyNanoIsOffered() {
        XCTAssertEqual(CohereModelStore.model, .transcribe2Nano)
        XCTAssertEqual(SettingsFluidAudioModels.cohereModels.map(\.version), ["nano"])
        XCTAssertEqual(SettingsFluidAudioModels.cohereModels.first?.engine, "cohere")
    }

    func testCatalogOffersNanoOnlyWhenInstalled() {
        XCTAssertEqual(ModelCatalog.cohereModels().isEmpty, !CohereModelStore.isInstalled())
    }

    // MARK: - Ready-to-load check (a half-downloaded model must not count as installed)

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CohereEngineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    /// Writes a compiled bundle the way a finished download leaves it.
    private func writeBundle(_ name: String, in dir: URL) throws {
        let bundle = dir.appendingPathComponent(name, isDirectory: true)
        let weights = bundle.appendingPathComponent("weights", isDirectory: true)
        try FileManager.default.createDirectory(at: weights, withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: bundle.appendingPathComponent("coremldata.bin"))
        try Data("program(1.0)\n{\n  w = const(\"@model_path/weights/weight.bin\");\n}\n".utf8)
            .write(to: bundle.appendingPathComponent("model.mil"))
        try Data(repeating: 7, count: 64).write(to: weights.appendingPathComponent("weight.bin"))
    }

    private func writeCompleteInstall(in dir: URL) throws {
        try writeBundle(ModelNames.CohereTranscribe.encoderCompiledFile, in: dir)
        try writeBundle(ModelNames.CohereTranscribe.decoderCacheExternalV3CompiledFile, in: dir)
        try Data("{}".utf8).write(to: dir.appendingPathComponent(ModelNames.CohereTranscribe.vocab))
    }

    func testRuntimeParakeetLoadFailsLocallyForMissingAndPartialCaches() throws {
        let root = try makeTempDir()
        for version in [AsrModelVersion.v2, .v3] {
            let directory = root.appendingPathComponent(AsrModels.defaultCacheDirectory(for: version).lastPathComponent)
            func assertUnavailable() {
                XCTAssertThrowsError(try ParakeetModelCache.loadInstalled(version: version, directory: directory)) {
                    XCTAssertTrue($0.localizedDescription.contains("Settings"))
                }
            }
            assertUnavailable()
            XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
            for name in ["Encoder", "Decoder", "Preprocessor", version == .v2 ? "JointDecision" : "JointDecisionv3"] {
                try writeBundle(name + ".mlmodelc", in: directory)
            }
            try Data("{}".utf8).write(to: directory.appendingPathComponent("parakeet_vocab.json"))
            let partial = directory.appendingPathComponent("Encoder.mlmodelc/weights/weight.bin.partial")
            try Data([1]).write(to: partial)
            assertUnavailable()
            XCTAssertTrue(FileManager.default.fileExists(atPath: partial.path))
        }
    }

    func testCompleteInstallIsReady() throws {
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        XCTAssertTrue(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testInterruptedDownloadIsNotReady() throws {
        // What ModelHub.download leaves after a cancel: every required path exists, but the
        // weights are still a .partial staging file and coremldata.bin hasn't landed.
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        let encoder = dir.appendingPathComponent(ModelNames.CohereTranscribe.encoderCompiledFile)
        let weights = encoder.appendingPathComponent("weights")
        try FileManager.default.moveItem(at: weights.appendingPathComponent("weight.bin"),
                                         to: weights.appendingPathComponent("weight.bin.partial"))
        XCTAssertFalse(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testLeftoverPartialFileIsNotReady() throws {
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        let decoder = dir.appendingPathComponent(ModelNames.CohereTranscribe.decoderCacheExternalV3CompiledFile)
        try Data([0]).write(to: decoder.appendingPathComponent("weights/extra.bin.partial"))
        XCTAssertFalse(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testMissingCoreMLDataIsNotReady() throws {
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        let encoder = dir.appendingPathComponent(ModelNames.CohereTranscribe.encoderCompiledFile)
        try FileManager.default.removeItem(at: encoder.appendingPathComponent("coremldata.bin"))
        XCTAssertFalse(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testTruncatedProgramIsNotReady() throws {
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        let encoder = dir.appendingPathComponent(ModelNames.CohereTranscribe.encoderCompiledFile)
        try Data("program(1.0)\n{\n  w = const(".utf8).write(to: encoder.appendingPathComponent("model.mil"))
        XCTAssertFalse(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testEmptyWeightsAreNotReady() throws {
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        let encoder = dir.appendingPathComponent(ModelNames.CohereTranscribe.encoderCompiledFile)
        try Data().write(to: encoder.appendingPathComponent("weights/weight.bin"))
        XCTAssertFalse(CohereModelStore.isReadyToLoad(at: dir))
    }

    func testRenamedUpstreamFilesAreNotReady() throws {
        // FluidAudio #1243 renames the bundles (cohere_encoder_v3, ..._v4): an old install
        // must read as not installed, so dictation falls back and Settings offers Download.
        let dir = try makeTempDir()
        try writeCompleteInstall(in: dir)
        XCTAssertFalse(CohereModelStore.isReadyToLoad(
            at: dir, requiredFiles: ["cohere_encoder_v3.mlmodelc", "cohere_decoder_cache_external_v4.mlmodelc", "vocab.json"]))
    }

    // MARK: - Download progress, fallback, idle release

    func testDownloadProgressReachesOneHundredPercent() {
        XCTAssertEqual(CohereModelStore.downloadFraction(0), 0)
        XCTAssertEqual(CohereModelStore.downloadFraction(0.25), 0.5, accuracy: 1e-9)
        XCTAssertEqual(CohereModelStore.downloadFraction(0.5), 1)
        XCTAssertEqual(CohereModelStore.downloadFraction(0.8), 1)
    }

    func testUnloadableCohereFallsBackToInstalledParakeet() {
        XCTAssertEqual(TranscriptionService.engineToLoad(selected: "cohere", cohereReady: false, parakeetInstalled: true), "fluidaudio")
        XCTAssertEqual(TranscriptionService.engineToLoad(selected: "cohere", cohereReady: true, parakeetInstalled: true), "cohere")
        // No Parakeet on disk: loading it would download, so keep the (failing) Cohere selection.
        XCTAssertEqual(TranscriptionService.engineToLoad(selected: "cohere", cohereReady: false, parakeetInstalled: false), "cohere")
        XCTAssertEqual(TranscriptionService.engineToLoad(selected: "whisper", cohereReady: false, parakeetInstalled: true), "whisper")
    }

    func testCohereAndWhisperAreReleasedWhenIdleButParakeetIsNot() {
        XCTAssertTrue(TranscriptionService.releasesWhenIdle("whisper"))
        XCTAssertTrue(TranscriptionService.releasesWhenIdle("cohere"))
        XCTAssertFalse(TranscriptionService.releasesWhenIdle("fluidaudio"))
    }
}
