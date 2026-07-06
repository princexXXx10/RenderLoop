import Flutter
import AVFoundation
import Accelerate

/**
 * Native iOS audio analyzer using AVAudioEngine + vDSP FFT.
 *
 * Installs a tap on AVAudioEngine's main mixer node to read PCM buffers,
 * runs a real FFT using the Accelerate framework (vDSP), groups bins into
 * Bass/Mids/Treble bands, and streams normalized data to Dart.
 */
class AudioAnalyzer: NSObject, FlutterStreamHandler {

    private var eventSink: FlutterEventSink?
    private var audioEngine: AVAudioEngine?
    private var fftSetup: vDSP_DFT_Setup?

    // Smoothing state
    private var smoothBass: Double = 0.0
    private var smoothMids: Double = 0.0
    private var smoothTreble: Double = 0.0
    private var smoothEnergy: Double = 0.0
    private let smoothingFactor: Double = 0.35

    // Adaptive peak normalization
    private var peakBass: Double = 1.0
    private var peakMids: Double = 1.0
    private var peakTreble: Double = 1.0
    private let peakDecay: Double = 0.998

    private let fftSize: Int = 256

    override init() {
        self.eventSink = nil
        self.audioEngine = nil
        self.fftSetup = nil
        super.init()
        // Pre-create the FFT setup (reusable)
        self.fftSetup = vDSP_DFT_zop_CreateSetup(
            nil,
            vDSP_Length(fftSize),
            .FORWARD
        )
    }

    // MARK: - FlutterStreamHandler

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        stopAnalyzer()
        return nil
    }

    // MARK: - MethodChannel handler

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "start":
            startAnalyzer()
            result(true)
        case "stop":
            stopAnalyzer()
            result(true)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Analyzer lifecycle

    private func startAnalyzer() {
        stopAnalyzer()

        // Configure audio session for playback + measurement
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            DispatchQueue.main.async {
                self.eventSink?(FlutterError(
                    code: "SESSION_ERROR",
                    message: error.localizedDescription,
                    details: nil
                ))
            }
            return
        }

        audioEngine = AVAudioEngine()
        guard let engine = audioEngine else { return }

        let mainMixer = engine.mainMixerNode
        let format = mainMixer.outputFormat(forBus: 0)

        // Install tap to capture PCM audio buffers
        mainMixer.installTap(
            onBus: 0,
            bufferSize: AVAudioFrameCount(fftSize),
            format: format
        ) { [weak self] buffer, _ in
            self?.processBuffer(buffer)
        }

        do {
            try engine.start()
        } catch {
            DispatchQueue.main.async {
                self.eventSink?(FlutterError(
                    code: "ENGINE_ERROR",
                    message: error.localizedDescription,
                    details: nil
                ))
            }
        }
    }

    private func stopAnalyzer() {
        audioEngine?.mainMixerNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil

        smoothBass = 0.0
        smoothMids = 0.0
        smoothTreble = 0.0
        smoothEnergy = 0.0
    }

    // MARK: - FFT Processing

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameCount = Int(buffer.frameLength)
        let samplesToProcess = min(frameCount, fftSize)

        // Copy samples into aligned arrays for vDSP
        var realPart = [Float](repeating: 0, count: fftSize)
        var imagPart = [Float](repeating: 0, count: fftSize)

        // Copy channel 0 data
        for i in 0..<samplesToProcess {
            realPart[i] = channelData[0][i]
        }

        // Apply Hann window to reduce spectral leakage
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        vDSP_vmul(realPart, 1, window, 1, &realPart, 1, vDSP_Length(fftSize))

        // Run FFT
        var realOut = [Float](repeating: 0, count: fftSize)
        var imagOut = [Float](repeating: 0, count: fftSize)

        guard let setup = fftSetup else { return }
        vDSP_DFT_Execute(setup, realPart, imagPart, &realOut, &imagOut)

        // Calculate magnitudes for first half (Nyquist)
        let halfN = fftSize / 2
        var magnitudes = [Float](repeating: 0, count: halfN)
        for i in 0..<halfN {
            magnitudes[i] = sqrtf(realOut[i] * realOut[i] + imagOut[i] * imagOut[i])
        }

        // Group into bands
        // Typical sample rate = 44100, fftSize = 256
        // Bin resolution = 44100 / 256 ≈ 172 Hz
        let bassEnd = min(7, halfN)
        let midsEnd = min(31, halfN)

        let rawBass = average(magnitudes, from: 1, to: bassEnd)
        let rawMids = average(magnitudes, from: bassEnd, to: midsEnd)
        let rawTreble = average(magnitudes, from: midsEnd, to: halfN)

        // Adaptive peak normalization
        peakBass = max(peakBass * peakDecay, Double(rawBass))
        peakMids = max(peakMids * peakDecay, Double(rawMids))
        peakTreble = max(peakTreble * peakDecay, Double(rawTreble))

        let normBass = peakBass > 0 ? min(Double(rawBass) / peakBass, 1.0) : 0.0
        let normMids = peakMids > 0 ? min(Double(rawMids) / peakMids, 1.0) : 0.0
        let normTreble = peakTreble > 0 ? min(Double(rawTreble) / peakTreble, 1.0) : 0.0
        let normEnergy = min(normBass * 0.5 + normMids * 0.3 + normTreble * 0.2, 1.0)

        // Smooth
        smoothBass = lerp(smoothBass, normBass, 1.0 - smoothingFactor)
        smoothMids = lerp(smoothMids, normMids, 1.0 - smoothingFactor)
        smoothTreble = lerp(smoothTreble, normTreble, 1.0 - smoothingFactor)
        smoothEnergy = lerp(smoothEnergy, normEnergy, 1.0 - smoothingFactor)

        let data: [String: Double] = [
            "bass": smoothBass,
            "mids": smoothMids,
            "treble": smoothTreble,
            "energy": smoothEnergy
        ]

        DispatchQueue.main.async { [weak self] in
            self?.eventSink?(data)
        }
    }

    // MARK: - Helpers

    private func average(_ array: [Float], from start: Int, to end: Int) -> Float {
        guard end > start else { return 0 }
        var sum: Float = 0
        for i in start..<end {
            sum += array[i]
        }
        return sum / Float(end - start)
    }

    private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        return a + (b - a) * t
    }

    func dispose() {
        stopAnalyzer()
        if let setup = fftSetup {
            vDSP_DFT_DestroySetup(setup)
        }
        fftSetup = nil
        eventSink = nil
    }
}
