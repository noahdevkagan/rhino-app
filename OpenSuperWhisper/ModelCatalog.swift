import FluidAudio
import Foundation

/// One selectable dictation model across all engines. Used by the menu-bar model picker.
struct DictationModelOption: Codable, Equatable, Hashable {
    /// "whisper" | "fluidaudio" | "cohere" — matches AppPreferences.selectedEngine.
    let engine: String
    /// whisper: model file path; fluidaudio: version ("v2"/"v3"); cohere: "nano".
    let identifier: String
    let displayName: String
}

/// Single source of truth for which models are actually usable right now
/// (downloaded locally) and for applying a selection.
enum ModelCatalog {
    /// Downloaded whisper.cpp model files.
    static func whisperModels() -> [DictationModelOption] {
        WhisperModelManager.shared.getAvailableModels().map { url in
            DictationModelOption(
                engine: "whisper",
                identifier: url.path,
                displayName: url.deletingPathExtension().lastPathComponent
            )
        }
    }

    /// Downloaded Parakeet (FluidAudio) model versions only — hide ones that
    /// aren't on disk, since the menu must never trigger a download.
    static func parakeetModels() -> [DictationModelOption] {
        SettingsFluidAudioModels.availableModels.compactMap { model in
            let version: AsrModelVersion = model.version == "v2" ? .v2 : .v3
            let cache = AsrModels.defaultCacheDirectory(for: version)
            guard AsrModels.modelsExist(at: cache, version: version) else { return nil }
            return DictationModelOption(
                engine: "fluidaudio",
                identifier: model.version,
                displayName: model.name
            )
        }
    }

    /// Cohere Transcribe 2.0 Nano, only once downloaded (opt-in from Settings → Models).
    static func cohereModels() -> [DictationModelOption] {
        guard CohereModelStore.isInstalled() else { return [] }
        return [DictationModelOption(engine: "cohere", identifier: "nano", displayName: "Cohere Nano")]
    }

    /// Every usable model across engines. Used to decide whether switching is
    /// even meaningful (one model → nothing to choose).
    static func allAvailable() -> [DictationModelOption] {
        whisperModels() + parakeetModels() + cohereModels()
    }

    /// The model currently in effect (active engine + its selected model).
    static func activeOption() -> DictationModelOption? {
        let prefs = AppPreferences.shared
        switch prefs.selectedEngine {
        case "whisper":
            guard let path = prefs.selectedWhisperModelPath else { return nil }
            return DictationModelOption(
                engine: "whisper",
                identifier: path,
                displayName: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            )
        case "fluidaudio":
            return DictationModelOption(
                engine: "fluidaudio",
                identifier: prefs.fluidAudioModelVersion,
                displayName: prefs.fluidAudioModelVersion
            )
        case "cohere":
            return DictationModelOption(engine: "cohere", identifier: "nano", displayName: "Cohere Nano")
        default:
            return nil
        }
    }

    /// Whether the active model is on disk, so loading it can't start a download.
    static func activeModelIsInstalled() -> Bool {
        guard let active = activeOption() else { return false }
        if active.engine == "whisper" {
            return FileManager.default.fileExists(atPath: active.identifier)
        }
        if active.engine == "cohere" {
            return CohereModelStore.isInstalled()
        }
        return parakeetModels().contains { $0.identifier == active.identifier }
    }

    /// Switch the active engine + model, then invalidate the engine so the next
    /// recording re-initializes with the new choice. Mirrors the Settings UI.
    static func activate(_ option: DictationModelOption) {
        let prefs = AppPreferences.shared
        prefs.selectedEngine = option.engine
        switch option.engine {
        case "whisper":
            prefs.selectedWhisperModelPath = option.identifier
        case "fluidaudio":
            prefs.fluidAudioModelVersion = option.identifier
        default:
            break
        }
        // reloadEngine() is @MainActor-isolated on TranscriptionService.
        Task { @MainActor in
            TranscriptionService.shared.reloadEngine()
        }
        // AppPreferences is the source of truth for the active model; tell any open
        // Settings window to reflect this change (it caches its own @Published copies).
        NotificationCenter.default.post(name: .modelSelectionDidChange, object: nil)
    }
}
