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

    /// Encoder, 256-slot v3 decoder and vocabulary all present.
    static func isInstalled() -> Bool {
        ModelNames.CohereTranscribe.requiredModels.allSatisfy {
            FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
    }

    static func download(progress: ProgressHandler? = nil) async throws {
        try await ModelHub.download(model.repo, to: modelsBase, progressHandler: progress)
        guard isInstalled() else {
            throw CohereAsrError.modelNotFound("Cohere Nano download finished without all model files")
        }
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
