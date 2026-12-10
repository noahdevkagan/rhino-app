import Accelerate
import AVFoundation
import Combine
import Foundation

/// Live spectrum of the microphone, driving the indicator's visualiser.
///
/// Runs its own `AVAudioEngine` tap alongside `AVAudioRecorder`, the same arrangement the
/// Parakeet live transcription already uses: reading the mic in two places is fine, and it
/// keeps analysis away from the file the recorder is writing.
@MainActor
final class SpectrumAnalyzer: ObservableObject {
    static let shared = SpectrumAnalyzer()

    /// Per-band levels, 0...1, oldest-to-highest frequency. All zeros while stopped.
    @Published private(set) var bands: [Float] = Array(repeating: 0, count: SpectrumBands.count)

    /// The audio engine lives off the main thread (`MeterTap`). Main keeps only "is the meter
    /// wanted", which also drops samples that arrive after a stop.
    private let tap = MeterTap()
    private var isRunning = false
    /// Bumped per start, so a buffer from the previous take's engine is not drawn in this one.
    private var generation = 0

    private let fftSize = 1024
    private let log2n: vDSP_Length
    private var fftSetup: FFTSetup?
    private var window: [Float]
    /// Ring of the newest samples, so a short tap buffer still produces a full transform.
    private var sampleBuffer: [Float] = []

    private init() {
        log2n = vDSP_Length(log2(Float(fftSize)))
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    /// Returns at once. Building and starting an `AVAudioEngine` can take hundreds of
    /// milliseconds (seconds on a Bluetooth or slow USB input), and the bubble's reveal and the
    /// hotkey taps are serviced on main, so that work must not run here.
    func start() {
        guard !isRunning, fftSetup != nil else { return }
        isRunning = true
        generation += 1
        let started = generation
        tap.start(fftSize: fftSize) { [weak self] samples, ranges in
            Task { @MainActor in self?.consume(samples, ranges: ranges, generation: started) }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        tap.stop()
        sampleBuffer.removeAll(keepingCapacity: true)
        bands = Array(repeating: 0, count: SpectrumBands.count)
    }

    private func consume(_ samples: [Float], ranges: [Range<Int>], generation: Int) {
        // A buffer already hopping to main when the take stopped: the bars stay flat.
        guard isRunning, generation == self.generation else { return }
        sampleBuffer.append(contentsOf: samples)
        guard sampleBuffer.count >= fftSize else { return }
        // Keep only the newest window; older audio has already been drawn.
        sampleBuffer.removeFirst(sampleBuffer.count - fftSize)

        let magnitudes = transform(sampleBuffer)
        guard !magnitudes.isEmpty else { return }

        bands = ranges.enumerated().map { index, range in
            let slice = magnitudes[range.clamped(to: 0..<magnitudes.count)]
            guard !slice.isEmpty else { return 0 }
            let peak = slice.max() ?? 0
            let target = SpectrumBands.normalize(magnitude: peak)
            let previous = index < bands.count ? bands[index] : 0
            return SpectrumBands.smooth(previous: previous, next: target)
        }
    }

    /// Windowed real FFT of one frame, returning bin magnitudes.
    private func transform(_ frame: [Float]) -> [Float] {
        guard let fftSetup, frame.count == fftSize else { return [] }
        let half = fftSize / 2

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(frame, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)

        real.withUnsafeMutableBufferPointer { realPtr in
            imaginary.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                windowed.withUnsafeBufferPointer { windowPtr in
                    windowPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        // vDSP's real FFT returns twice the true amplitude, and the window removed energy.
        var scale = Float(1) / Float(fftSize)
        vDSP_vsmul(magnitudes, 1, &scale, &magnitudes, 1, vDSP_Length(half))
        return magnitudes
    }
}

/// The meter's microphone tap. Every engine call runs on one serial queue, so a start and the
/// stop that follows it stay in order without the main thread waiting on CoreAudio.
private final class MeterTap: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.noahkagan.rhino.meter-tap", qos: .userInitiated)
    /// Only touched on `queue`. Fresh per start(): a long-lived engine stays bound to the device
    /// it first saw and reads a stale format after AirPods reconnect (see
    /// StreamingTranscriptionController).
    private var engine: AVAudioEngine?

    func start(fftSize: Int, onSamples: @escaping @Sendable ([Float], [Range<Int>]) -> Void) {
        queue.async { [self] in
            guard engine == nil else { return }
            let newEngine = AVAudioEngine()
            let input = newEngine.inputNode
            let format = input.inputFormat(forBus: 0)
            guard MicTap.isUsable(format) else { return }
            let ranges = SpectrumBands.binRanges(sampleRate: Float(format.sampleRate), fftSize: fftSize)

            do {
                try MicTap.install(on: input, bufferSize: 1024, label: "SpectrumAnalyzer") { buffer, _ in
                    guard let channel = buffer.floatChannelData?[0] else { return }
                    onSamples(Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), ranges)
                }
            } catch {
                // The meter is cosmetic: log and leave the bars flat rather than fail the dictation.
                print("SpectrumAnalyzer: couldn't tap the microphone: \(error)")
                return
            }

            newEngine.prepare()
            do {
                try newEngine.start()
                engine = newEngine
            } catch {
                input.removeTap(onBus: 0)
                print("SpectrumAnalyzer: couldn't start the audio engine: \(error)")
            }
        }
    }

    func stop() {
        queue.async { [self] in
            guard let engine else { return }
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            self.engine = nil
        }
    }
}
