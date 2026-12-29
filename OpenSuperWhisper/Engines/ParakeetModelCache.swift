import Foundation
import FluidAudio

/// Process-wide cache of one loaded Parakeet CoreML model set.
///
/// Only onboarding and Settings may fetch files. A missing, partial or broken
/// model must fail locally even on launch, live preview and one-off reruns.
/// Share the expensive Core ML models, not per-dictation decoder state.
///
/// Loads are deduplicated: concurrent callers for the same version await one
/// task. Failures are not cached. At most one version stays resident — asking
/// for the other one (the v2/v3 picker, a one-off rerun) drops the previous
/// set instead of pinning both. `evictAll()` frees it entirely when the user
/// switches away from the Parakeet engine, matching the old memory behavior.
/// Either way a set already handed to a running manager lives until that
/// manager is released; only the cache's own reference goes away.
actor ParakeetModelCache {
    static let shared = ParakeetModelCache()

    private var loads: [AsrModelVersion: Task<AsrModels, Error>] = [:]

    /// Unlike downloadAndLoad and load, loadLocal cannot retry a failed Core ML
    /// load by purging and downloading the cache. Validate before touching Core ML.
    static func loadInstalled(version: AsrModelVersion, directory: URL) throws -> AsrModels {
        guard AsrModels.modelsExist(at: directory, version: version) else {
            throw AsrModelsError.loadingFailed(
                "Parakeet is missing or incomplete. Download it in Settings → Models.")
        }
        return try AsrModels.loadLocal(from: directory, version: version)
    }

    func models(for version: AsrModelVersion) async throws -> AsrModels {
        // Keep at most one version resident: switching v2↔v3 would otherwise pin both
        // full CoreML sets (~460MB each) for the life of the process, since the engine
        // stays "fluidaudio" and nothing calls evictAll().
        loads = loads.filter { $0.key == version }
        if let inFlight = loads[version] {
            return try await inFlight.value
        }
        let load = Task.detached(priority: .userInitiated) {
            try Self.loadInstalled(version: version, directory: AsrModels.defaultCacheDirectory(for: version))
        }
        loads[version] = load
        do {
            return try await load.value
        } catch {
            loads[version] = nil
            throw error
        }
    }

    func evictAll() {
        loads.removeAll()
    }
}
