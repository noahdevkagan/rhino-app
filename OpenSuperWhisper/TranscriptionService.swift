import Foundation

@MainActor
class TranscriptionService: ObservableObject {
    static let shared = TranscriptionService()

    /// One-permit gate serializing every transcription across the whole app. See the note in
    /// `transcribeAudio` — the engines share one non-thread-safe context. (parallel-recording #2)
    private static let engineGate = AsyncSemaphore(1)

    @Published private(set) var isTranscribing = false
    @Published private(set) var transcribedText = ""
    @Published private(set) var currentSegment = ""
    @Published private(set) var isLoading = false
    @Published private(set) var progress: Float = 0.0
    @Published private(set) var isConverting = false
    @Published private(set) var conversionProgress: Float = 0.0
    @Published private(set) var engineError: String?
    /// Set while Cohere Nano is selected but dictation runs on Parakeet because Nano can't
    /// load (half-downloaded, files renamed by a FluidAudio update, or the load failed).
    /// Shown in the main window and Settings → Models; nil otherwise.
    @Published private(set) var engineNotice: String?

    var isEngineReady: Bool {
        currentEngine != nil && !isLoading
    }

    /// Release a Whisper engine (690 MB measured on large-v3-turbo-q5_0, 2.7 s to reload) after
    /// this long with no dictation. Same window as the cleanup model's idle release: Rhino sits
    /// idle most of the day, and a burst of dictations still shares one load. Parakeet stays
    /// loaded: its footprint barely moved when released. `var` so tests can shorten it.
    static var idleReleaseDelay: TimeInterval = 5 * 60

    private var currentEngine: TranscriptionEngine?
    private var loadedEngineKind: String?
    /// The load in flight, shared so a recording-start warm-up and the transcription that
    /// follows it can't each build a model. `engineGeneration` bumps on invalidation, so a load
    /// that finishes after the selection changed is dropped rather than installed.
    private var engineLoad: (kind: String, task: Task<Void, Never>)?
    private var engineGeneration = 0
    private(set) var engineLoadsStarted = 0
    private var idleReleaseTask: Task<Void, Never>?

    /// The model that actually produced the most recent transcription. Read by the
    /// recording-save paths so history shows the real model. Set on the main actor per
    /// run. `lastUsedFallback` is always false now that all engines are on-device; it
    /// survives only because history rows persist a usedLocalFallback column.
    private(set) var lastUsedModel: DictationModelOption?
    private(set) var lastUsedFallback = false
    /// Stage breakdown of the most recent transcription (FluidAudio engine only for now).
    /// Same read-right-after-return contract as `lastUsedModel`.
    private(set) var lastStageTimings: TranscriptionStageTimings?
    private var activeRun: UUID?

    /// Runtime loads only use installed files. Only Nano needs a fallback check.
    private func ensureEngineLoaded() async {
        let selected = AppPreferences.shared.selectedEngine
        let selectedEngine = selected == "cohere" ? Self.engineToLoad(
            selected: selected, cohereReady: CohereModelStore.isInstalled(),
            parakeetInstalled: Self.parakeetInstalled()) : selected
        if currentEngine != nil, loadedEngineKind == selectedEngine { return }

        let generation = engineGeneration
        let load: Task<Void, Never>
        if let inFlight = engineLoad, inFlight.kind == selectedEngine {
            load = inFlight.task
        } else {
            load = Task { await loadEngine(selectedEngine, generation: generation) }
            engineLoad = (selectedEngine, load)
        }
        await load.value
        // Invalidated while waiting (model switch, one-off model): load what's selected now.
        if generation != engineGeneration { await ensureEngineLoaded() }
    }

    static let cohereFallbackNotice =
        "Cohere Nano can't load, so Rhino is using Parakeet. Download Nano again in Settings → Models."

    /// The engine to load for the selected one. Cohere selected but not ready to load (a partial
    /// download, or file names a FluidAudio update changed, upstream #1243) falls back to
    /// Parakeet instead of failing every dictation, but only when a Parakeet model is already on
    /// disk. A missing fallback would hide the more useful Nano load error.
    nonisolated static func engineToLoad(selected: String, cohereReady: Bool, parakeetInstalled: Bool) -> String {
        if selected == "cohere", !cohereReady, parakeetInstalled { return "fluidaudio" }
        return selected
    }

    /// The selected Parakeet version is on disk (what FluidAudioEngine would load).
    nonisolated private static func parakeetInstalled() -> Bool {
        let version = AppPreferences.shared.fluidAudioModelVersion
        return ModelCatalog.parakeetModels().contains { $0.identifier == version }
    }

    private func loadEngine(_ selectedEngine: String, generation: Int) async {
        engineLoadsStarted += 1
        isLoading = true
        engineError = nil
        print("Loading engine: \(selectedEngine)")
        let loadStart = CFAbsoluteTimeGetCurrent()

        let result = await Task.detached(priority: .userInitiated) { () -> Result<TranscriptionEngine?, Error> in
            let engine: TranscriptionEngine?

            if selectedEngine == "fluidaudio" {
                engine = FluidAudioEngine()
            } else if selectedEngine == "cohere" {
                engine = CohereEngine()
            } else {
                engine = WhisperEngine()
            }

            do {
                try await engine?.initialize()
                return .success(engine)
            } catch {
                // Nano passed the ready-to-load check but Core ML still refused it: dictate on
                // Parakeet (if it's on disk) rather than fail every time. The engine stays
                // recorded as "cohere", so the next idle release or model switch retries Nano.
                guard selectedEngine == "cohere", Self.parakeetInstalled(),
                      !(error is CancellationError) else { return .failure(error) }
                print("Cohere load failed (\(error)); falling back to Parakeet")
                let fallback = FluidAudioEngine()
                do {
                    try await fallback.initialize()
                    return .success(fallback)
                } catch {
                    return .failure(error)
                }
            }
        }.value

        // Invalidated mid-load: drop this engine. Whoever invalidated owns the state now,
        // including `isLoading` and `engineLoad` for any newer load.
        guard generation == engineGeneration else { return }

        switch result {
        case .success(let engine):
            currentEngine = engine
            loadedEngineKind = (engine != nil) ? selectedEngine : nil
            let cohereSelected = AppPreferences.shared.selectedEngine == "cohere"
            engineNotice = cohereSelected && engine is FluidAudioEngine ? Self.cohereFallbackNotice : nil
            if engineNotice != nil { print("Engine: Cohere Nano selected but not loadable; using Parakeet") }
            // Switching away from Parakeet frees its cached CoreML models, matching
            // the pre-cache memory behavior (the cache otherwise keeps one set per
            // version resident for reuse by dictations and live preview).
            if !(engine is FluidAudioEngine) {
                await ParakeetModelCache.shared.evictAll()
            }
            print(String(format: "Engine loaded: \(selectedEngine) in %.0fms",
                         (CFAbsoluteTimeGetCurrent() - loadStart) * 1000))
            scheduleIdleRelease()
        case .failure(let error):
            currentEngine = nil
            loadedEngineKind = nil
            engineError = "Failed to load engine: \(error.localizedDescription)"
            print("Failed to load engine: \(error)")
        }
        engineLoad = nil
        isLoading = false
    }

    /// (Re)arms the idle release.
    private func scheduleIdleRelease() {
        idleReleaseTask?.cancel()
        idleReleaseTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.idleReleaseDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.releaseEngineIfIdle()
        }
    }

    /// Frees the engine unless work arrived meanwhile. Holds the transcription gate, so it can
    /// never land mid-transcription: starting one cancels this task, and finishing one re-arms
    /// (cancelling a release still queued on the gate) before giving the gate up.
    private func releaseEngineIfIdle() async {
        await Self.engineGate.wait()
        defer { Task { await Self.engineGate.signal() } }
        guard !Task.isCancelled else { return }
        // A recording longer than the window is about to need the engine.
        if AudioRecorder.shared.isRecording {
            scheduleIdleRelease()
            return
        }
        // Whisper and Cohere are freed when idle. Parakeet stays: its weights live on the ANE and
        // live preview shares them. Nano runs on CPU+GPU, so it would sit in app memory all session.
        guard currentEngine != nil, let kind = loadedEngineKind, Self.releasesWhenIdle(kind) else { return }
        reloadEngine()
        print("Engine released after idle")
    }

    nonisolated static func releasesWhenIdle(_ engineKind: String) -> Bool {
        engineKind == "whisper" || engineKind == "cohere"
    }

    /// Load the selected engine now instead of on the first dictation, so the first
    /// hotkey press of the day is as fast as the tenth. Called at launch, only after
    /// onboarding. A missing installation fails locally. No-op if already loaded.
    func preloadEngine() {
        guard AppPreferences.shared.hasCompletedOnboarding else { return }
        Task { await ensureEngineLoaded() }
    }

    /// Warms the engine while the user is still dictating: reloads it if the idle release
    /// dropped it, so at stop the model is ready or nearly so. Fire-and-forget, and joined by
    /// the transcription if it's still loading. Skipped when the selected model isn't installed:
    /// avoid attempting a load that would fail before the take is complete.
    func prewarmEngine() {
        scheduleIdleRelease()
        guard currentEngine == nil, AppPreferences.shared.hasCompletedOnboarding,
              ModelCatalog.activeModelIsInstalled() else { return }
        Task { await ensureEngineLoaded() }
    }

    /// Load the configured engine and report why it can't, or nil on success. Used by
    /// onboarding to prove the chosen model actually loads BEFORE setup completes — a
    /// truncated download or unloadable model otherwise surfaces as a failed first
    /// dictation, the worst possible first impression. Loading is idempotent, so on the
    /// happy path this doubles as the preload.
    func verifyEngineLoads() async -> String? {
        await ensureEngineLoaded()
        guard currentEngine == nil else { return nil }
        return engineError ?? "The speech model failed to load."
    }

    /// Invalidate the active engine so the next transcription re-initializes it
    /// (used when the engine selection or model changes). Intentionally does NOT
    /// load anything until the next use. Clears any stale
    /// load error, since the invalidated engine gets a fresh attempt next time.
    func reloadEngine() {
        engineGeneration &+= 1
        engineLoad = nil
        isLoading = false
        currentEngine = nil
        loadedEngineKind = nil
        engineError = nil
    }
    
    func reloadModel(with path: String) {
        if AppPreferences.shared.selectedEngine == "whisper" {
            AppPreferences.shared.selectedWhisperModelPath = path
            reloadEngine()
        }
    }

    /// Temporarily switch to `option` for one transcription and return a closure that restores the
    /// previous engine/model. No-op (returns an empty closure) when `option` is nil or already the
    /// active model. Called from inside `transcribeAudio`'s serialization gate so the swap can't
    /// leak to a concurrent caller — every one-off model (dictation clip AND the rerun dropdown,
    /// which now passes its option through `transcribeAudio(modelOverride:)`) runs through here.
    private func applyOneOffModel(_ option: DictationModelOption?) -> () -> Void {
        guard let option else { return {} }
        let current = ModelCatalog.activeOption()
        if current?.engine == option.engine && current?.identifier == option.identifier { return {} }

        let prefs = AppPreferences.shared
        let previousEngine = prefs.selectedEngine
        let previousWhisper = prefs.selectedWhisperModelPath
        let previousFluid = prefs.fluidAudioModelVersion

        prefs.selectedEngine = option.engine
        switch option.engine {
        case "whisper": prefs.selectedWhisperModelPath = option.identifier
        case "fluidaudio": prefs.fluidAudioModelVersion = option.identifier
        default: break  // "cohere" has one model (Nano); the engine id is the whole selection
        }
        reloadEngine()

        return {
            prefs.selectedEngine = previousEngine
            prefs.selectedWhisperModelPath = previousWhisper
            prefs.fluidAudioModelVersion = previousFluid
            self.reloadEngine()
        }
    }
    
    func transcribeAudio(url: URL, settings: Settings, modelOverride: DictationModelOption? = nil) async throws -> String {
        idleReleaseTask?.cancel()
        // Serialize every transcription across the app (dictation pipeline, file-drop queue,
        // reruns, CLI): the engines share one non-thread-safe context (e.g. whisper.cpp) and this
        // object's per-run state (isTranscribing/progress/lastUsedModel). Two overlapping calls
        // would crash or corrupt output. (parallel-recording #2)
        await Self.engineGate.wait()
        defer {
            scheduleIdleRelease()
            Task { await Self.engineGate.signal() }
        }
        // Cancelling a waiter must never stop the current holder or load its own model.
        try Task.checkCancellation()
        let restoreModel = applyOneOffModel(modelOverride)
        defer { restoreModel() }

        progress = 0
        conversionProgress = 0
        isConverting = true
        isTranscribing = true
        transcribedText = ""
        currentSegment = ""
        lastStageTimings = nil
        defer {
            isTranscribing = false
            isConverting = false
            currentSegment = ""
            if !Task.isCancelled { progress = 1 }
        }

        await ensureEngineLoaded()
        try Task.checkCancellation()
        guard let engine = currentEngine else { throw TranscriptionError.contextInitializationFailed }
        lastUsedModel = ModelCatalog.activeOption()
        lastUsedFallback = false

        let raw = try await runOnEngine(engine, url: url, settings: settings)
        let prefs = AppPreferences.shared
        let formatted = await Self.formatTranscript(raw, timestamps: settings.showTimestamps,
                                                    style: prefs.numberFormattingStyle,
                                                    britishExceptions: prefs.britishSpellingExceptions)
        try Task.checkCancellation()
        return formatted
    }

    /// Run on the cooperative executor, including for large untimestamped imports.
    /// Capture the formatting preferences once, before leaving the main actor.
    nonisolated static func formatTranscript(_ raw: String, timestamps: Bool, style: NumberFormattingStyle,
                                             britishExceptions: Set<String>?) async -> String {
        func format(_ text: String) -> String {
            let compacted = NumberCompaction.apply(text, style: style)
            guard let britishExceptions else { return compacted }
            return BritishSpelling.apply(compacted, keep: britishExceptions)
        }
        return timestamps ? TimestampedTranscript.mapText(raw, transform: format) : format(raw)
    }

    /// Only the task holding the permit can install an engine cancellation handler.
    /// Async engines inherit its cancellation. Whisper additionally needs to interrupt
    /// a blocking C call using its thread-safe abort flag.
    private func runOnEngine(_ engine: TranscriptionEngine, url: URL, settings: Settings) async throws -> String {
        let run = UUID()
        activeRun = run
        defer { activeRun = nil }
        let onProgress: (Float) -> Void = { [weak self] value in
            Task { @MainActor in
                guard let self, self.activeRun == run else { return }
                self.progress = value
            }
        }
        (engine as? WhisperEngine)?.onProgressUpdate = onProgress
        (engine as? FluidAudioEngine)?.onProgressUpdate = onProgress
        (engine as? CohereEngine)?.onProgressUpdate = onProgress

        let result = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await engine.transcribeAudio(url: url, settings: settings)
        } onCancel: { [weak self] in
            Task { @MainActor in
                guard self?.activeRun == run, let whisper = engine as? WhisperEngine else { return }
                whisper.cancelTranscription()
            }
        }
        try Task.checkCancellation()
        transcribedText = result
        progress = 1
        lastStageTimings = (engine as? FluidAudioEngine)?.lastStageTimings
            ?? (engine as? CohereEngine)?.lastStageTimings
        return result
    }

}

enum TranscriptionError: LocalizedError {
    case contextInitializationFailed
    case audioConversionFailed
    case processingFailed

    // Without these, alerts render the useless bridged form
    // "(OpenSuperWhisper.TranscriptionError error 0.)".
    var errorDescription: String? {
        switch self {
        case .contextInitializationFailed:
            return "The speech model could not be loaded."
        case .audioConversionFailed:
            return "The recorded audio could not be converted for transcription."
        case .processingFailed:
            return "Transcription stopped before it finished."
        }
    }
}

/// Minimal async counting semaphore. Used as a 1-permit mutex to serialize transcriptions across
/// the app (see `TranscriptionService.transcribeAudio`). Correct under actor reentrancy: `signal`
/// hands the permit directly to the first waiter instead of bumping the count, so a waiter resumed
/// by `signal` stays mutually exclusive with everyone else.
actor AsyncSemaphore {
    private var permits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(_ permits: Int = 1) { self.permits = permits }

    func wait() async {
        if permits > 0 {
            permits -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func signal() {
        if !waiters.isEmpty {
            waiters.removeFirst().resume()   // hand the held permit straight to the next waiter
        } else {
            permits += 1
        }
    }
}
