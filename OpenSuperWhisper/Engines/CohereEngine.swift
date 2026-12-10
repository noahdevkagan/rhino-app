import Foundation
import FluidAudio

/// Where Cohere Transcribe 2.0 Nano lives on disk and how it gets there.
///
/// Opt-in only: nothing here runs unless the user clicks Download in Settings → Models
/// (an explicit, user-initiated model download — the one kind of network call Rhino
/// allows besides Sparkle). `CohereEngine.initialize` refuses to load when the files
/// are missing instead of fetching them, so selecting Nano can never start a download.
///
/// Only Nano is offered. The full 2.0 checkpoint is FP16-only (3.7 GB encoder),
/// too big and slow for hold-to-talk (decisions.md 2026-12-08).
enum CohereModelStore {
    static let model: CohereAsrConfig.Model = .transcribe2Nano

    /// `~/Library/Application Support/FluidAudio/Models` — the same base the Parakeet
    /// models use; `ModelHub.download` appends `repo.folderName`.
    static var modelsBase: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FluidAudio/Models", isDirectory: true)
    }

    static var directory: URL {
        modelsBase.appendingPathComponent(model.repo.folderName, isDirectory: true)
    }

    /// Encoder, 256-slot v3 decoder and vocabulary all present *and ready to load*.
    static func isInstalled() -> Bool {
        isReadyToLoad(at: directory)
    }

    /// A real ready-to-load check, not a bare "the paths exist". `ModelHub.download` creates the
    /// `.mlmodelc` folders before the weights land (they stream into `weights/weight.bin.partial`),
    /// so a cancelled or failed download leaves every required path in place, and `MLModel.load`
    /// on such a bundle fails or segfaults (FluidAudio #1147). Mirrors FluidAudio 0.18.6's
    /// `ModelCache.isCacheComplete` (internal, so reimplemented): every compiled bundle has
    /// `coremldata.bin`, a complete `model.mil` (it ends with the closing `}`), non-empty files
    /// for every `@model_path/` it references (`weights/weight.bin`), and no `*.partial`
    /// staging file anywhere under it; plain files (`vocab.json`) exist and aren't empty.
    /// When FluidAudio renames the files (#1243) this reads as not installed, and dictation
    /// falls back to Parakeet (`TranscriptionService.engineToLoad`).
    static func isReadyToLoad(
        at directory: URL, requiredFiles: Set<String> = ModelNames.CohereTranscribe.requiredModels
    ) -> Bool {
        requiredFiles.allSatisfy { file in
            let path = directory.appendingPathComponent(file)
            return file.hasSuffix(".mlmodelc") ? isCompiledBundleReady(path) : isNonEmptyFile(path)
        }
    }

    static func isCompiledBundleReady(_ bundle: URL) -> Bool {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: bundle.path, isDirectory: &isDirectory), isDirectory.boolValue,
              fm.fileExists(atPath: bundle.appendingPathComponent("coremldata.bin").path),
              let mil = try? Data(contentsOf: bundle.appendingPathComponent("model.mil"), options: .alwaysMapped),
              endsWithClosingBrace(mil)
        else { return false }
        guard modelPathReferences(in: mil).allSatisfy({ isNonEmptyFile(bundle.appendingPathComponent($0)) })
        else { return false }
        // No interrupted-download staging file left anywhere in the bundle.
        if let walker = fm.enumerator(at: bundle, includingPropertiesForKeys: nil) {
            for case let item as URL in walker where item.pathExtension == "partial" { return false }
        }
        return true
    }

    private static func isNonEmptyFile(_ url: URL) -> Bool {
        let resolved = url.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return false }
        let size = (try? FileManager.default.attributesOfItem(atPath: resolved.path))?[.size] as? Int
        return (size ?? 0) > 0
    }

    private static func endsWithClosingBrace(_ mil: Data) -> Bool {
        let whitespace: Set<UInt8> = [0x09, 0x0A, 0x0D, 0x20]
        guard let last = mil.lastIndex(where: { !whitespace.contains($0) }) else { return false }
        return mil[last] == UInt8(ascii: "}")
    }

    /// Bundle-relative paths a `model.mil` loads through `@model_path/` (`weights/weight.bin`).
    private static func modelPathReferences(in mil: Data) -> Set<String> {
        let marker = Data("@model_path/".utf8)
        let quote = UInt8(ascii: "\"")
        var references: Set<String> = []
        var searchStart = mil.startIndex
        while let match = mil.range(of: marker, in: searchStart..<mil.endIndex) {
            guard let end = mil[match.upperBound...].firstIndex(of: quote) else { break }
            if let reference = String(data: mil[match.upperBound..<end], encoding: .utf8), !reference.isEmpty {
                references.insert(reference)
            }
            searchStart = end
        }
        return references
    }

    /// Download only (no Core ML compile, no load). `ModelHub.download` reports the download as
    /// 0–0.5 because its repo loads reserve 0.5–1.0 for compiling, which this path never does;
    /// `progress` gets it rescaled to 0–1 (`downloadFraction`).
    static func download(progress: ProgressHandler? = nil) async throws {
        try await ModelHub.download(model.repo, to: modelsBase, progressHandler: progress.map { handler in
            { p in handler(DownloadProgress(fractionCompleted: downloadFraction(p.fractionCompleted), phase: p.phase)) }
        })
        guard isInstalled() else {
            throw CohereAsrError.modelNotFound("Cohere Nano download finished without all model files")
        }
    }

    /// `ModelHub.download`'s 0–0.5 download share as 0–1.
    static func downloadFraction(_ reported: Double) -> Double {
        min(1, max(0, reported / 0.5))
    }

    /// CPU + GPU, not the Neural Engine. The files FluidAudio 0.18.6 downloads square with an
    /// fp16 `pow` that returns garbage on some Neural Engines (FluidAudio #1242; reproduced on
    /// an M4 / macOS 15.8: every clip decoded as a 251-token run of dots). The re-exported
    /// files that fix it are loaded only from FluidAudio > 0.18.6 (#1243); on the ANE they were
    /// ~30% faster here, so switch once that release ships. decisions.md 2026-12-08.
    static func load() async throws -> CoherePipeline.LoadedModels {
        try await CoherePipeline.loadModels(
            encoderDir: directory, decoderDir: directory, vocabDir: directory, model: model,
            computeUnits: .cpuAndGPU)
    }
}

/// Cohere Transcribe 2.0 Nano through FluidAudio's `CoherePipeline` (engine id "cohere").
///
/// Transcript mode is verbatim: Rhino's own post-processing (filler toggle, dictionary,
/// LLM cleanup with its fidelity guard, spoken edits) expects what was actually said.
/// Nano's clean mode drops fillers and repetitions inside the decoder, which would
/// override the user's "Remove filler words" choice and erase the self-corrections the
/// cleanup step resolves. See decisions.md 2026-12-08.
final class CohereEngine: TranscriptionEngine {
    var engineName: String { "Cohere" }

    private var models: CoherePipeline.LoadedModels?
    private var pipeline: CoherePipeline?
    private var isCancelled = false

    /// Stage breakdown of the most recent transcription (see `TranscriptionStageTimings`).
    private(set) var lastStageTimings: TranscriptionStageTimings?

    var onProgressUpdate: ((Float) -> Void)?

    var isModelLoaded: Bool { models != nil }

    func initialize() async throws {
        guard CohereModelStore.isInstalled() else {
            throw CohereAsrError.modelNotFound("Cohere Nano isn't downloaded. Download it in Settings → Models.")
        }
        let loaded = try await CohereModelStore.load()
        let pipeline = CoherePipeline()
        self.models = loaded
        self.pipeline = pipeline

        // Same reason as FluidAudioEngine: the first Core ML prediction pays one-time ANE
        // setup. Pay it during preload / model switch, not on the first dictation.
        let warmupStart = CFAbsoluteTimeGetCurrent()
        _ = try? await pipeline.transcribe(
            audio: [Float](repeating: 0, count: 8000), models: loaded, language: .english)
        print(String(format: "CohereEngine: warm-up inference took %.0fms",
                     (CFAbsoluteTimeGetCurrent() - warmupStart) * 1000))
    }

    func transcribeAudio(url: URL, settings: Settings) async throws -> String {
        guard let models, let pipeline else {
            throw TranscriptionError.contextInitializationFailed
        }
        isCancelled = false
        onProgressUpdate?(0.02)

        let loadStart = CFAbsoluteTimeGetCurrent()
        let samples = try LocalAudioReader.samples(at: url)
        let loadConvertMs = (CFAbsoluteTimeGetCurrent() - loadStart) * 1000

        // No VAD front-end here either; a dead-mic clip can make an encoder-decoder
        // model invent a sentence. Same digital-silence bail as Whisper and Parakeet.
        if WhisperEngine.isNearSilence(samples) {
            let timings = TranscriptionStageTimings(
                path: "cohere-silence",
                audioSeconds: Double(samples.count) / 16000.0,
                loadConvertMs: loadConvertMs, inferenceMs: 0, postProcessMs: 0)
            lastStageTimings = timings
            print("ASR stages: \(timings.logLine)")
            onProgressUpdate?(1.0)
            return TranscriptionResult.noSpeech
        }

        onProgressUpdate?(0.1)
        let inferStart = CFAbsoluteTimeGetCurrent()
        // transcribeLong is a single window for anything up to 35 s (every normal dictation)
        // and slides 35 s windows over longer imports.
        let result = try await pipeline.transcribeLong(
            audio: samples, models: models,
            language: Self.languageHint(for: settings.selectedLanguage),
            transcriptMode: .verbatim)
        let inferenceMs = (CFAbsoluteTimeGetCurrent() - inferStart) * 1000

        guard !isCancelled else { throw CancellationError() }
        onProgressUpdate?(0.95)

        let postStart = CFAbsoluteTimeGetCurrent()
        let text = settings.applyCustomDictionary(result.text.trimmingCharacters(in: .whitespacesAndNewlines))
        let postProcessMs = (CFAbsoluteTimeGetCurrent() - postStart) * 1000

        let timings = TranscriptionStageTimings(
            path: "cohere-offline",
            audioSeconds: Double(samples.count) / 16000.0,
            loadConvertMs: loadConvertMs, inferenceMs: inferenceMs, postProcessMs: postProcessMs)
        lastStageTimings = timings
        print("ASR stages: \(timings.logLine)")
        onProgressUpdate?(1.0)

        return text.isEmpty ? TranscriptionResult.noSpeech : text
    }

    func cancelTranscription() {
        isCancelled = true
    }

    func getSupportedLanguages() -> [String] {
        EngineCapabilities.supportedLanguages(engine: "cohere", fluidAudioModelVersion: "")
    }

    /// The selected dictation language as a Cohere prompt token; "auto" (and anything Nano
    /// doesn't cover) is nil, which makes 2.0 detect the language (`<|unklang|>`).
    static func languageHint(for selectedLanguage: String) -> CohereAsrConfig.Language? {
        CohereAsrConfig.Language(rawValue: selectedLanguage)
    }
}
