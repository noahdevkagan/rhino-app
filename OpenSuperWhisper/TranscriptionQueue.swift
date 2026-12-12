import Foundation
import AVFoundation
import AppKit
import Combine

@MainActor
class TranscriptionQueue: ObservableObject {
    static let shared = TranscriptionQueue()

    @Published private(set) var isProcessing = false
    @Published private(set) var currentRecordingId: UUID?
    // When the current recording began processing, for the row's elapsed-time readout.
    // Useful on long dropped files, especially with engines that don't report granular
    // progress (Apple Speech, SenseVoice) where the percentage bar can't move (#87).
    @Published private(set) var processingStartedAt: Date?

    private let transcriptionService: TranscriptionService
    private let recordingStore: RecordingStore
    private var processingTask: Task<Void, Never>?
    private var currentTranscriptionTask: Task<Void, Never>?
    private var cancelledRecordingIds: Set<UUID> = []
    private var progressCancellable: AnyCancellable?
    // One-off model for a specific rerun (keyed by recording id). Applied for
    // that transcription only, then the system default is restored. (F3)
    private var modelOverrides: [UUID: DictationModelOption] = [:]

    private init() {
        self.transcriptionService = TranscriptionService.shared
        self.recordingStore = RecordingStore.shared
        setupProgressObserver()
    }
    
    private func setupProgressObserver() {
        progressCancellable = transcriptionService.$progress
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newProgress in
                guard let self = self,
                      let recordingId = self.currentRecordingId,
                      newProgress > 0,
                      newProgress < 1.0 else { return }
                
                Task {
                    await self.recordingStore.updateRecordingStatusOnly(
                        recordingId,
                        progress: newProgress,
                        status: .transcribing
                    )
                }
            }
    }

    func cancelRecording(_ recordingId: UUID) {
        cancelledRecordingIds.insert(recordingId)

        if currentRecordingId == recordingId {
            transcriptionService.cancelTranscription()
            currentTranscriptionTask?.cancel()
        }
    }

    private func isRecordingCancelled(_ recordingId: UUID) -> Bool {
        return cancelledRecordingIds.contains(recordingId)
    }

    private func clearCancellation(_ recordingId: UUID) {
        cancelledRecordingIds.remove(recordingId)
    }

    func startProcessingQueue() {
        guard !isProcessing else { return }

        isProcessing = true

        processingTask = Task {
            await cleanupMissingFiles()
            await processQueue()
            isProcessing = false
            processingTask = nil
        }
    }

    private func cleanupMissingFiles() async {
        let pendingRecordings = recordingStore.getPendingRecordings()

        let recordingsToDelete = await Task.detached(priority: .utility) {
            var toDelete: [Recording] = []
            for recording in pendingRecordings {
                guard let sourceURLString = recording.sourceFileURL,
                      !sourceURLString.isEmpty else {
                    toDelete.append(recording)
                    continue
                }

                let sourceURL = Self.transcriptionSource(for: recording, original: URL(fileURLWithPath: sourceURLString))
                if !FileManager.default.fileExists(atPath: sourceURL.path) {
                    toDelete.append(recording)
                }
            }
            return toDelete
        }.value
        
        for recording in recordingsToDelete {
            recordingStore.deleteRecording(recording)
        }
    }

    func addFileToQueue(url: URL) async {
        if !AppPreferences.shared.saveTranscriptionHistory {
            let alert = NSAlert()
            alert.messageText = "Transcription History Disabled"
            alert.informativeText = "Transcription saving is currently disabled. Would you like to enable it so this recording can be saved?"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Enable & Save")
            alert.addButton(withTitle: "Cancel")

            let response = alert.runModal()
            guard response == .alertFirstButtonReturn else {
                return
            }
            AppPreferences.shared.saveTranscriptionHistory = true
        }

        do {
            let durationInSeconds = await (try? Task.detached(priority: .userInitiated) {
                let asset = AVAsset(url: url)
                let duration = try await asset.load(.duration)
                return CMTimeGetSeconds(duration)
            }.value) ?? 0.0

            let timestamp = Date()
            let id = UUID()
            let fileName = "\(id.uuidString).wav"

            let recording = Recording(
                id: id,
                timestamp: timestamp,
                fileName: fileName,
                transcription: "",
                duration: durationInSeconds,
                status: .pending,
                progress: 0.0,
                sourceFileURL: url.path
            )

            try await recordingStore.addRecordingSync(recording)

            startProcessingQueue()
        } catch {
            print("Failed to add file to queue: \(error)")
        }
    }

    func requeueRecording(_ recording: Recording, model: DictationModelOption? = nil) async {
        if let model {
            modelOverrides[recording.id] = model
        }
        let sourceURL: URL? = await Task.detached(priority: .userInitiated) {
            if let existingSource = recording.sourceFileURL,
               !existingSource.isEmpty,
               FileManager.default.fileExists(atPath: Self.transcriptionSource(
                   for: recording, original: URL(fileURLWithPath: existingSource)).path) {
                return URL(fileURLWithPath: existingSource)
            } else if FileManager.default.fileExists(atPath: recording.url.path) {
                return recording.url
            }
            return nil
        }.value
        
        guard let sourceURL = sourceURL else {
            // No audio (a row restored by Sync, or audio removed). A row that
            // already has text keeps it: overwriting it with the error would
            // lose the dictation, and Sync would then stop tracking it.
            if !recording.transcription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               recording.status == .completed {
                modelOverrides[recording.id] = nil
                Diag.log.info("Regenerate skipped: no audio for \(recording.id.uuidString, privacy: .public)")
                return
            }
            await recordingStore.updateRecordingProgressOnlySync(
                recording.id,
                transcription: "Cannot regenerate: audio file not found",
                progress: 0.0,
                status: .failed,
                failureDetail: "audio missing at \(recording.url.path)"
                    + (recording.sourceFileURL.map { " and source \($0)" } ?? "")
            )
            return
        }

        await recordingStore.updateRecordingStatusOnly(
            recording.id,
            progress: 0.0,
            status: .pending,
            isRegeneration: true
        )

        do {
            try await recordingStore.updateSourceFileURL(recording.id, sourceURL: sourceURL.path)
        } catch {
            print("Failed to update source URL: \(error)")
        }

        startProcessingQueue()
    }

    private func processQueue() async {
        while let recording = recordingStore.getNextPendingRecording() {
            currentRecordingId = recording.id
            processingStartedAt = Date()
            do {
                try await processRecording(recording)
            } catch {
                // Without a durable in-progress marker a crash would leave this
                // job pending and auto-retry it at launch. Stop if saving fails.
                Diag.log.error("Could not start queued transcription: \(error.localizedDescription, privacy: .public)")
                currentRecordingId = nil
                processingStartedAt = nil
                break
            }
            currentRecordingId = nil
            processingStartedAt = nil
            // Enforce the retention limit after each recording finishes so the
            // count is held as a fixed-size buffer. In-progress recordings stay
            // excluded; they get pruned as soon as they finish on a later pass.
            await recordingStore.enforceRetentionPolicy()
        }
    }

    /// Preserve the original filename for the history label, but use retained
    /// audio for MP4 reruns and imports whose original file was moved or deleted.
    nonisolated static func transcriptionSource(for recording: Recording, original: URL) -> URL {
        if (VideoAudioExtractor.isVideo(original) || !FileManager.default.fileExists(atPath: original.path)),
           FileManager.default.fileExists(atPath: recording.url.path) {
            return recording.url
        }
        return original
    }

    private func processRecording(_ recording: Recording) async throws {
        if isRecordingCancelled(recording.id) {
            clearCancellation(recording.id)
            return
        }

        guard let sourceURLString = recording.sourceFileURL,
              !sourceURLString.isEmpty else {
            await recordingStore.updateRecordingProgressOnlySync(
                recording.id,
                transcription: "Source file not found",
                progress: 0.0,
                status: .failed,
                failureDetail: "recording has no sourceFileURL"
            )
            return
        }

        let sourceURL = Self.transcriptionSource(for: recording, original: URL(fileURLWithPath: sourceURLString))

        let sourceExists = await Task.detached(priority: .userInitiated) {
            FileManager.default.fileExists(atPath: sourceURL.path)
        }.value
        
        guard sourceExists else {
            await recordingStore.updateRecordingProgressOnlySync(
                recording.id,
                transcription: "Source file not found",
                progress: 0.0,
                status: .failed,
                failureDetail: "source missing at \(sourceURL.path)"
            )
            return
        }

        let isRegeneration = !recording.transcription.isEmpty && 
            recording.transcription != "In queue..." && 
            recording.transcription != "Starting transcription..."

        var started = recording
        started.status = .converting
        started.progress = 0
        if !isRegeneration { started.transcription = "" }
        try await recordingStore.updateRecordingSync(started)

        // Pull this rerun's one-off model (from the rerun dropdown) and hand it to
        // transcribeAudio, which swaps + restores the engine *inside* the shared engine gate.
        // The old applyModelOverride path called reloadEngine() out here, before acquiring the
        // gate — tearing the engine down under an in-flight (dictation) transcription that still
        // held it. Routing it through the parameter keeps the swap serialized with everything
        // else. `applyOneOffModel` treats nil / already-active as a no-op, so a plain rerun is
        // unchanged. (parallel-recording review)
        let overrideOption = modelOverrides.removeValue(forKey: recording.id)

        currentTranscriptionTask = Task {
            do {
                if isRecordingCancelled(recording.id) {
                    return
                }

                if isRecordingCancelled(recording.id) || Task.isCancelled {
                    return
                }

                // Normalize MP4 to audio once, before either engine sees it. Keep only
                // that audio in history, never a copy of the original video.
                let extractedURL: URL?
                if VideoAudioExtractor.isVideo(sourceURL) {
                    extractedURL = try await VideoAudioExtractor.extract(from: sourceURL)
                } else {
                    extractedURL = nil
                }
                defer {
                    if let extractedURL { try? FileManager.default.removeItem(at: extractedURL) }
                }
                try Task.checkCancellation()
                let audioURL = extractedURL ?? sourceURL
                let settings = Settings(forImportedFile: recording.isImportedFile)
                let text = try await transcriptionService.transcribeAudio(url: audioURL, settings: settings, modelOverride: overrideOption)

                if isRecordingCancelled(recording.id) || Task.isCancelled {
                    return
                }

                let finalURL = recording.url
                try await Task.detached(priority: .userInitiated) {
                    try? FileManager.default.createDirectory(
                        at: Recording.recordingsDirectory,
                        withIntermediateDirectories: true
                    )

                    if audioURL.path != finalURL.path {
                        if FileManager.default.fileExists(atPath: finalURL.path) {
                            try? FileManager.default.removeItem(at: finalURL)
                        }
                        try FileManager.default.copyItem(at: audioURL, to: finalURL)
                    }
                }.value

                // The model that actually produced the text — the local fallback, not the
                // configured/override model, when a remote rerun fell back to local.
                let (modelUsed, wasFallback) = await MainActor.run {
                    (TranscriptionService.shared.lastUsedModel?.displayName,
                     TranscriptionService.shared.lastUsedFallback)
                }
                await recordingStore.updateRecordingProgressOnlySync(
                    recording.id,
                    transcription: text,
                    progress: 1.0,
                    status: .completed,
                    isRegeneration: false,
                    modelUsed: modelUsed,
                    wasFallback: wasFallback
                )

            } catch {
                if !isRecordingCancelled(recording.id) && !Task.isCancelled {
                    let detail = DictationPipeline.failureDetail(
                        for: error,
                        engineError: transcriptionService.engineError,
                        attemptedModel: overrideOption?.displayName ?? ModelCatalog.activeOption()?.displayName)
                    Diag.log.error("queue transcription failed: \(detail, privacy: .public)")
                    await recordingStore.updateRecordingProgressOnlySync(
                        recording.id,
                        transcription: "Failed to transcribe: \(error.localizedDescription)",
                        progress: 0.0,
                        status: .failed,
                        isRegeneration: false,
                        failureDetail: detail
                    )
                }
            }
        }

        await currentTranscriptionTask?.value
        currentTranscriptionTask = nil
        clearCancellation(recording.id)
    }

}
