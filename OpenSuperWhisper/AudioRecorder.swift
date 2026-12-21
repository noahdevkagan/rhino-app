import AVFoundation
import Foundation
import SwiftUI
import AppKit
import CoreAudio

class AudioRecorder: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var isPlaying = false
    @Published var currentlyPlayingURL: URL?
    @Published var canRecord = false
    @Published var isConnecting = false
    
    // All capture state lives on `stateQueue` — start used to run on a detached task while
    // stop ran on main, racing on these ARC references (orphaned hot mic on a fast
    // press-release, and UB from unsynchronized retain/release). `startRecording()` enqueues
    // async so the hotkey path never blocks (#freeze); `stopRecording()`/`cancelRecording()`
    // run queue-sync so a stop is always ordered after the start it belongs to.
    private let stateQueue = DispatchQueue(label: "com.noahkagan.rhino.audio-recorder", qos: .userInitiated)
    private var audioRecorder: AVAudioRecorder?
    private var currentRecordingURL: URL?
    private var connectionCheckTimer: DispatchSourceTimer?
    private var recordingDeviceID: AudioDeviceID?
    // Keeps audio hardware warm so the first word is never cut off
    private var primedRecorder: AVAudioRecorder?

    // Playback state — main-thread only (driven by the history list UI).
    private var audioPlayer: AVAudioPlayer?
    private var notificationSound: NSSound?
    private var lastChimeAt: Date?
    private let temporaryDirectory: URL
    private var notificationObserver: Any?
    private var microphoneChangeObserver: Any?

    // MARK: - Singleton Instance

    static let shared = AudioRecorder()
    
    override private init() {
        let tempDir = FileManager.default.temporaryDirectory
        temporaryDirectory = tempDir.appendingPathComponent("temp_recordings")
        
        super.init()
        createTemporaryDirectoryIfNeeded()
        setup()
    }
    
    deinit {
        if let observer = notificationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = microphoneChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    
    private func setup() {
        updateCanRecordStatus()
        stateQueue.async { [weak self] in self?.primeAudioHardware() }

        notificationObserver = NotificationCenter.default.addObserver(
            forName: .AVCaptureDeviceWasConnected,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateCanRecordStatus()
        }
        
        NotificationCenter.default.addObserver(
            forName: .AVCaptureDeviceWasDisconnected,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateCanRecordStatus()
        }
        
        microphoneChangeObserver = NotificationCenter.default.addObserver(
            forName: .microphoneDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateCanRecordStatus()
        }
    }
    
    private func updateCanRecordStatus() {
        canRecord = MicrophoneService.shared.getActiveMicrophone() != nil
    }

    /// Pre-warms the audio hardware by creating a prepared (but not recording) AVAudioRecorder.
    /// Keeping `primedRecorder` alive holds the audio engine in an initialized state,
    /// eliminating the cold-start delay when the user triggers the first real recording.
    /// Runs on `stateQueue`.
    private func primeAudioHardware() {
        let primedURL = temporaryDirectory.appendingPathComponent("primed.wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true
        ]
        primedRecorder = try? AVAudioRecorder(url: primedURL, settings: settings)
        primedRecorder?.prepareToRecord()
    }
    
    /// A UUID suffix keeps each recording's temp file unique. Without it, two recordings
    /// started in the same wall-clock second share a path — and starting the next recording
    /// would truncate the previous clip's file while the background pipeline is still reading
    /// it to transcribe. (parallel-recording)
    static func makeRecordingFilename() -> String {
        let timestamp = Int(Date().timeIntervalSince1970)
        return "rec-\(timestamp)-\(UUID().uuidString.prefix(8)).wav"
    }

    private func createTemporaryDirectoryIfNeeded() {
        do {
            try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        } catch {
            print("Failed to create temporary recordings directory: \(error)")
        }
    }
    
    /// A fresh chime cuts off one already playing (`notificationSound` is the only strong
    /// reference), so a tap burst — hands-free double/triple taps restart the recording per
    /// tap — turns the chime into an audible stutter. One chime per burst is the feedback the
    /// user needs; within this window later requests are dropped. Longer than the 0.35s
    /// double-tap window so a triple tap still chimes once, and well under the gap to any
    /// deliberate next dictation.
    static let chimeDebounceInterval: TimeInterval = 0.75

    static func chimeShouldPlay(at now: Date, lastPlayedAt: Date?) -> Bool {
        guard let last = lastPlayedAt else { return true }
        return now.timeIntervalSince(last) >= chimeDebounceInterval
    }

    /// The short chime used to confirm a recording state change. Main thread only
    /// (`notificationSound` is main-confined alongside the playback state).
    func playNotificationSound() {
        let now = Date()
        guard Self.chimeShouldPlay(at: now, lastPlayedAt: lastChimeAt) else { return }
        lastChimeAt = now

        // Try to play using NSSound first
        guard let soundURL = Bundle.main.url(forResource: "notification", withExtension: "mp3") else {
            print("Failed to find notification sound file")
            // Fall back to system sound if notification.mp3 is not found
            NSSound.beep()
            return
        }
        
        if let sound = NSSound(contentsOf: soundURL, byReference: false) {
            // Set maximum volume to ensure it's audible
            sound.volume = 0.3
            sound.play()
            notificationSound = sound
        } else {
            print("Failed to create NSSound from URL, falling back to system beep")
            // Fall back to system beep if NSSound creation fails
            NSSound.beep()
        }
    }
    
    /// Safe to call from any thread; returns immediately. The real work runs on `stateQueue`
    /// so the hotkey tap on the main thread never waits on AVFoundation/CoreAudio (#freeze).
    func startRecording() {
        let cues = startCuesEpoch()
        stateQueue.async { [weak self] in self?.performStartRecording(cues: cues) }
    }

    /// The start chime and media pause wait `ShortcutManager.chordSettleDelay`, and are
    /// dropped if the take is stopped or discarded first, so a chord (Fn+↑) never plays the
    /// chime or pauses music. Each start takes the current epoch; every stop bumps it.
    private let cuesLock = NSLock()
    private var cuesEpoch = 0

    private func startCuesEpoch() -> Int {
        cuesLock.lock(); defer { cuesLock.unlock() }
        return cuesEpoch
    }

    private func cancelStartCues() {
        cuesLock.lock(); defer { cuesLock.unlock() }
        cuesEpoch += 1
    }

    private func performStartRecording(cues: Int) {
        // Ground truth for "mic available" is CoreAudio, not the cached device (nor the
        // @Published `canRecord`, which is written on main for the UI — reading it here
        // would race). After a headset drops off (AirPods into their case), the cache can
        // still hold the dead device until the disconnect notifications land; trusting it
        // used to point the system default input at a ghost and leave every subsequent
        // dictation stuck "connecting" until the app was restarted.
        let cachedMic = MicrophoneService.shared.getActiveMicrophone()
        var activeMic = cachedMic
        #if os(macOS)
        var activeDeviceID = cachedMic.flatMap { MicrophoneService.shared.getCoreAudioDeviceID(for: $0) }
        if cachedMic != nil, activeDeviceID == nil {
            print("Cached microphone is no longer present; falling back to the system default input")
            activeMic = nil
            // Recompute the published device state so the picker and canRecord recover too.
            DispatchQueue.main.async { MicrophoneService.shared.handleDevicesChanged() }
        }
        if activeMic == nil {
            activeDeviceID = MicrophoneService.shared.getCurrentSystemDefaultInputDevice()
                ?? MicrophoneService.shared.builtInInputDeviceID()
        }
        let micAvailable = activeDeviceID != nil
        #else
        let micAvailable = activeMic != nil
        #endif
        Diag.mark("recorder.startRecording (canRecord=\(micAvailable))")
        guard micAvailable else {
            print("Cannot start recording - no audio input available")
            return
        }

        if audioRecorder != nil || connectionCheckTimer != nil {
            print("stop recording while recording")
            _ = performStopRecording()
        }

        let pauseMedia = AppPreferences.shared.pauseMediaOnRecord
        let playSound = AppPreferences.shared.playSoundOnRecordStart
        if pauseMedia || playSound {
            DispatchQueue.main.asyncAfter(deadline: .now() + ShortcutManager.chordSettleDelay) {
                guard self.startCuesEpoch() == cues else { return }
                if pauseMedia { MediaPlaybackController.shared.pauseMedia() }
                if playSound { self.playNotificationSound() }
            }
        }

        let fileURL = temporaryDirectory.appendingPathComponent(Self.makeRecordingFilename())
        currentRecordingURL = fileURL

        print("start record file to \(fileURL)")

        #if os(macOS)
        if let activeMic {
            Diag.measure("setAsSystemDefaultInput") {
                _ = MicrophoneService.shared.setAsSystemDefaultInput(activeMic)
            }
            print("Set system default input to: \(activeMic.displayName)")
        }
        recordingDeviceID = activeDeviceID
        #endif

        // When the cached device was stale, the fallback is the live system input — asking
        // "does the active microphone require connection?" would describe the dead device
        // and send us into the bluetooth warm-up path for a mic that no longer exists.
        let requiresConnection: Bool
        if activeMic != nil {
            requiresConnection = Diag.measure("isActiveMicrophoneRequiresConnection") {
                MicrophoneService.shared.isActiveMicrophoneRequiresConnection()
            }
        } else {
            requiresConnection = false
        }
        updateRecordingState(isRecording: false, isConnecting: requiresConnection)
        startRecordingWithRecorder(fileURL: fileURL, monitorConnection: requiresConnection)
    }

    /// Runs on `stateQueue`.
    private func startRecordingWithRecorder(fileURL: URL, monitorConnection: Bool) {
        // Channel count comes from the device we validated in performStartRecording, not
        // from the cached AudioDevice (which can describe a mic that just disconnected).
        var channelCount = 1
        #if os(macOS)
        if let deviceID = recordingDeviceID {
            channelCount = max(MicrophoneService.shared.inputChannelCount(deviceID: deviceID), 1)
            print("Recording with \(channelCount) input channel(s)")
        }
        #endif

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true
        ]

        do {
            primedRecorder = nil  // release primed recorder just before starting; hardware stays warm
            let started = try Diag.measure("AVAudioRecorder init+record") { () -> Bool in
                audioRecorder = try AVAudioRecorder(url: fileURL, settings: settings)
                audioRecorder?.delegate = self
                audioRecorder?.isMeteringEnabled = monitorConnection
                return audioRecorder?.record() ?? false
            }
            guard started else {
                print("Failed to start recording: record() returned false")
                audioRecorder = nil
                try? FileManager.default.removeItem(at: fileURL)
                currentRecordingURL = nil
                updateRecordingState(isRecording: false, isConnecting: false)
                return
            }
            Task { @MainActor in SpectrumAnalyzer.shared.start() }
            if monitorConnection {
                startConnectionMonitoring()
            } else {
                updateRecordingState(isRecording: true, isConnecting: false)
            }
            print("Recording started successfully")
        } catch {
            print("Failed to start recording: \(error)")
            audioRecorder = nil
            currentRecordingURL = nil
            updateRecordingState(isRecording: false, isConnecting: false)
        }
    }
    
    /// Blocks briefly: runs after any in-flight start on `stateQueue`, so a fast press-release
    /// can never leave the recorder started with nobody to stop it (orphaned hot mic).
    /// `discard` drops the take whatever its length: for a stop already judged too short
    /// earlier, so the extra time it waited can't push it over the keep threshold.
    func stopRecording(discard: Bool = false) -> URL? {
        cancelStartCues()
        return stateQueue.sync { performStopRecording(discard: discard) }
    }

    /// Discards the take without blocking the caller: queued behind any in-flight start, so
    /// the mic still can't be orphaned, but main never waits on CoreAudio for it.
    func discardRecording() {
        cancelStartCues()
        stateQueue.async { [weak self] in _ = self?.performStopRecording(discard: true) }
    }

    private func performStopRecording(discard: Bool = false) -> URL? {
        // Capture the elapsed time BEFORE stop() (currentTime only reports while recording):
        // it's the clip duration, without re-opening the just-written file to ask.
        let reportedTime = audioRecorder?.currentTime
        let wasRecording = audioRecorder?.isRecording ?? false
        audioRecorder?.stop()
        audioRecorder = nil
        updateRecordingState(isRecording: false, isConnecting: false)
        Task { @MainActor in SpectrumAnalyzer.shared.stop() }
        stopConnectionMonitoring()
        stateQueue.async { [weak self] in
            self?.primeAudioHardware()  // re-prime so the next recording starts instantly too
        }

        DispatchQueue.main.async {
            MediaPlaybackController.shared.resumeMedia(allowResume: AppPreferences.shared.pauseMediaOnRecord)
        }

        if let url = currentRecordingURL,
           discard || Self.shouldDiscardRecording(duration: Self.takeDuration(
               reportedTime: reportedTime, wasRecording: wasRecording, fileURL: url))
        {
            try? FileManager.default.removeItem(at: url)
            currentRecordingURL = nil
            return nil
        }
        
        let url = currentRecordingURL
        currentRecordingURL = nil
        return url
    }

    /// Takes shorter than this are thrown away on stop. The hotkey uses the same number:
    /// a press that would stop a take this young locks it instead (see ShortcutManager).
    static let minimumKeptDuration: TimeInterval = 1.0

    /// How long the take is. macOS can end a recording on its own (input device lost, disk
    /// full); `currentTime` is then 0 whatever was captured, so the file has the answer.
    static func takeDuration(reportedTime: TimeInterval?, wasRecording: Bool, fileURL: URL) -> TimeInterval? {
        if wasRecording, let reportedTime, reportedTime.isFinite { return reportedTime }
        return fileDuration(at: fileURL)
    }

    /// The header can say "empty" when the recorder died before finishing the file, so a
    /// zero length falls back to the bytes written: 16 kHz 32-bit samples (counted as mono,
    /// which can only overstate it) after AVAudioRecorder's 4 KB header.
    private static func fileDuration(at url: URL) -> TimeInterval? {
        if let file = try? AVAudioFile(forReading: url), file.length > 0, file.fileFormat.sampleRate > 0 {
            return Double(file.length) / file.fileFormat.sampleRate
        }
        guard let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64 else {
            return nil
        }
        return Double(max(size - 4096, 0)) / (16000 * 4)
    }

    /// A missing or non-finite recorder duration cannot describe usable audio. Zero is a real
    /// sub-second duration too — do not send an empty header-only WAV through transcription.
    static func shouldDiscardRecording(duration: TimeInterval?) -> Bool {
        guard let duration, duration.isFinite else { return true }
        return duration < minimumKeptDuration
    }
    
    /// Queue-sync like `stopRecording()` for the same reason: a cancel must always land
    /// after the start it is cancelling.
    func cancelRecording() {
        cancelStartCues()
        stateQueue.sync { performCancelRecording() }
    }

    private func performCancelRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        updateRecordingState(isRecording: false, isConnecting: false)
        Task { @MainActor in SpectrumAnalyzer.shared.stop() }
        stopConnectionMonitoring()

        DispatchQueue.main.async {
            MediaPlaybackController.shared.resumeMedia(allowResume: AppPreferences.shared.pauseMediaOnRecord)
        }

        if let url = currentRecordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        currentRecordingURL = nil
    }
    
    
    func moveTemporaryRecording(from tempURL: URL, to finalURL: URL) throws {

        let directory = finalURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        if FileManager.default.fileExists(atPath: finalURL.path) {
            try FileManager.default.removeItem(at: finalURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: finalURL)
    }
    
    func playRecording(url: URL) {
        // Stop current playback if any
        stopPlaying()
        
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.play()
            isPlaying = true
            currentlyPlayingURL = url
        } catch {
            print("Failed to play recording: \(error), url: \(url)")
            isPlaying = false
            currentlyPlayingURL = nil
        }
    }
    
    func stopPlaying() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
        currentlyPlayingURL = nil
    }
    
    private func updateRecordingState(isRecording: Bool, isConnecting: Bool) {
        DispatchQueue.main.async {
            self.isRecording = isRecording
            self.isConnecting = isConnecting
        }
    }
    
    /// How long the bluetooth/continuity warm-up may sit with no audio before the input is
    /// declared dead (50ms ticks). A live AirPods link starts delivering in well under 2s;
    /// without this bound a mic that disconnected between dictations left the app stuck in
    /// "connecting" until it was restarted.
    private static let connectionTimeoutTicks = 80  // 4 seconds

    private func startConnectionMonitoring() {
        stopConnectionMonitoring()

        // The handler reads `audioRecorder`/`currentRecordingURL`, so it must share their queue.
        let timer = DispatchSource.makeTimerSource(queue: stateQueue)
        timer.schedule(deadline: .now() + 0.05, repeating: 0.05)
        let initialFileSize: Int64 = 4096
        var growthCount = 0
        var elapsedTicks = 0

        timer.setEventHandler { [weak self] in
            guard let self = self, let _ = self.audioRecorder, let url = self.currentRecordingURL else { return }

            let currentFileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
            let totalGrowth = currentFileSize - initialFileSize

            if totalGrowth > 8000 {
                growthCount += 1
            }

            if growthCount >= 2 {
                self.stopConnectionMonitoring()
                self.updateRecordingState(isRecording: true, isConnecting: false)
                return
            }

            elapsedTicks += 1
            if elapsedTicks >= Self.connectionTimeoutTicks {
                self.stopConnectionMonitoring()
                #if os(macOS)
                self.recoverFromDeadInput(deadFileURL: url)
                #else
                self.updateRecordingState(isRecording: false, isConnecting: false)
                #endif
            }
        }
        connectionCheckTimer = timer
        timer.resume()
    }

    #if os(macOS)
    /// Pure decision for recovering from an input that delivered no audio: which device to
    /// re-record from, and whether the system default input must be repointed at it first
    /// (AVAudioRecorder always captures from the system default, and the app itself may
    /// have pointed that default at the now-dead device). nil = nothing live to fall back to.
    static func fallbackInput(systemDefault: AudioDeviceID?, builtIn: AudioDeviceID?, failed: AudioDeviceID?)
        -> (deviceID: AudioDeviceID, mustSetSystemDefault: Bool)?
    {
        if let systemDefault, systemDefault != failed {
            return (systemDefault, false)
        }
        if let builtIn, builtIn != failed {
            return (builtIn, true)
        }
        return nil
    }

    /// Runs on `stateQueue`. The chosen input produced no audio for the whole connection
    /// window — typical when a bluetooth mic dropped off between dictations and the cache
    /// (or the system default input) still pointed at it. Tear the dead recorder down and
    /// restart on a live input instead of sitting in "connecting" until an app restart.
    private func recoverFromDeadInput(deadFileURL: URL) {
        print("No audio from input after \(Self.connectionTimeoutTicks / 20)s; falling back to a live input")
        audioRecorder?.stop()
        audioRecorder = nil
        try? FileManager.default.removeItem(at: deadFileURL)
        currentRecordingURL = nil

        // Recompute the published device state so the picker and canRecord recover too.
        DispatchQueue.main.async { MicrophoneService.shared.handleDevicesChanged() }

        let fallback = Self.fallbackInput(
            systemDefault: MicrophoneService.shared.getCurrentSystemDefaultInputDevice(),
            builtIn: MicrophoneService.shared.builtInInputDeviceID(),
            failed: recordingDeviceID
        )
        guard let fallback else {
            print("No live audio input to fall back to")
            updateRecordingState(isRecording: false, isConnecting: false)
            return
        }
        if fallback.mustSetSystemDefault {
            _ = MicrophoneService.shared.setSystemDefaultInput(deviceID: fallback.deviceID)
        }
        recordingDeviceID = fallback.deviceID

        // Fresh file, and no connection monitoring: the fallback is the live system input,
        // so a second silent run here means recording genuinely can't proceed.
        let fileURL = temporaryDirectory.appendingPathComponent(Self.makeRecordingFilename())
        currentRecordingURL = fileURL
        startRecordingWithRecorder(fileURL: fileURL, monitorConnection: false)
    }
    #endif
    
    private func stopConnectionMonitoring() {
        connectionCheckTimer?.cancel()
        connectionCheckTimer = nil
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        // Delivered on AVFoundation's own thread. A normal stop has already cleared
        // `audioRecorder`; still being current means macOS ended the take itself. Keep its
        // file even when `flag` is false: stop measures it and saves whatever was captured.
        stateQueue.async { [weak self] in
            guard let self, recorder === self.audioRecorder else { return }
            Diag.mark("recorder ended by the system (success=\(flag))")
        }
    }
}

extension AudioRecorder: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
        currentlyPlayingURL = nil
    }
}
