package com.renderloop.render_loop

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.sqrt
import kotlin.math.max
import kotlin.math.min

/**
 * Native Android audio analyzer using the Visualizer API.
 *
 * Captures FFT data from a playing audio session, groups frequency bins
 * into Bass/Mids/Treble bands, normalizes to 0.0–1.0, and streams
 * results to Dart via EventChannel.
 *
 * Frequency bin layout (for captureSize = 256):
 *   - 128 complex pairs → magnitudes for bins 0..127
 *   - Sample rate typically 44100 Hz → each bin ≈ 172 Hz
 *   - Bass:   bins 1–6    (~172–1034 Hz, captures kick/bass fundamentals)
 *   - Mids:   bins 7–30   (~1034–5160 Hz, vocals/guitars/snare)
 *   - Treble: bins 31–127 (~5160–22050 Hz, hi-hats/cymbals/air)
 */
class AudioAnalyzer : EventChannel.StreamHandler, MethodChannel.MethodCallHandler {

    private var visualizer: Visualizer? = null
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // Smoothing: lerp between previous and current values
    private var smoothBass = 0.0
    private var smoothMids = 0.0
    private var smoothTreble = 0.0
    private var smoothEnergy = 0.0
    private val smoothingFactor = 0.35 // 0 = no smoothing, 1 = frozen

    // Peak tracking for adaptive normalization
    private var peakBass = 1.0
    private var peakMids = 1.0
    private var peakTreble = 1.0
    private val peakDecay = 0.998 // Slowly decrease peaks over time

    // ── EventChannel.StreamHandler ──────────────────────────────────

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        stopAnalyzer()
    }

    // ── MethodChannel handler ───────────────────────────────────────

    override fun onMethodCall(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val audioSessionId = call.argument<Int>("audioSessionId")
                if (audioSessionId != null) {
                    startAnalyzer(audioSessionId)
                    result.success(true)
                } else {
                    result.error("INVALID_ARG", "audioSessionId is required", null)
                }
            }
            "stop" -> {
                stopAnalyzer()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    // ── Core Visualizer logic ───────────────────────────────────────

    private fun startAnalyzer(audioSessionId: Int) {
        // Clean up any existing visualizer
        stopAnalyzer()

        try {
            visualizer = Visualizer(audioSessionId).apply {
                // Use smallest capture size for lowest latency
                captureSize = Visualizer.getCaptureSizeRange()[0].coerceAtLeast(256)

                // Set data capture listener at max rate (~20 FPS from Visualizer,
                // but we interpolate on the Dart side for smoother 60 FPS)
                setDataCaptureListener(
                    object : Visualizer.OnDataCaptureListener {
                        override fun onWaveFormDataCapture(
                            visualizer: Visualizer?,
                            waveform: ByteArray?,
                            samplingRate: Int
                        ) {
                            // We only need FFT, not raw waveform
                        }

                        override fun onFftDataCapture(
                            visualizer: Visualizer?,
                            fft: ByteArray?,
                            samplingRate: Int
                        ) {
                            if (fft != null && fft.size >= 4) {
                                processFFTData(fft, samplingRate)
                            }
                        }
                    },
                    Visualizer.getMaxCaptureRate(),
                    false, // waveform
                    true   // fft
                )

                enabled = true
            }
        } catch (e: Exception) {
            mainHandler.post {
                eventSink?.error("VISUALIZER_ERROR", e.message, null)
            }
        }
    }

    private fun stopAnalyzer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Exception) { }
        visualizer = null

        // Reset smoothing
        smoothBass = 0.0
        smoothMids = 0.0
        smoothTreble = 0.0
        smoothEnergy = 0.0
    }

    /**
     * Process raw FFT bytes from the Visualizer API.
     *
     * The FFT data format from Android Visualizer:
     *   - Byte pairs: [real, imaginary] for each frequency bin
     *   - fft[0] = DC component (real), fft[1] = Nyquist (real)
     *   - fft[2i], fft[2i+1] = real, imaginary for bin i (i >= 1)
     *   - Values are signed bytes (-128 to 127)
     */
    private fun processFFTData(fft: ByteArray, samplingRate: Int) {
        val n = fft.size / 2 // Number of frequency bins

        // Calculate magnitudes for each bin (skip DC at index 0)
        val magnitudes = DoubleArray(n)
        for (i in 1 until n) {
            val real = fft[2 * i].toDouble()
            val imag = fft[2 * i + 1].toDouble()
            magnitudes[i] = sqrt(real * real + imag * imag)
        }

        // Group into frequency bands
        // With captureSize=256 and sampleRate=44100:
        //   Each bin = sampleRate / captureSize ≈ 172 Hz
        //   Bass:   bins 1-6    → ~172-1034 Hz
        //   Mids:   bins 7-30   → ~1034-5160 Hz
        //   Treble: bins 31-end → ~5160-22050 Hz
        val bassEnd = min(7, n)
        val midsEnd = min(31, n)

        var bassSum = 0.0
        var bassCount = 0
        for (i in 1 until bassEnd) {
            bassSum += magnitudes[i]
            bassCount++
        }

        var midsSum = 0.0
        var midsCount = 0
        for (i in bassEnd until midsEnd) {
            midsSum += magnitudes[i]
            midsCount++
        }

        var trebleSum = 0.0
        var trebleCount = 0
        for (i in midsEnd until n) {
            trebleSum += magnitudes[i]
            trebleCount++
        }

        // Average each band
        val rawBass = if (bassCount > 0) bassSum / bassCount else 0.0
        val rawMids = if (midsCount > 0) midsSum / midsCount else 0.0
        val rawTreble = if (trebleCount > 0) trebleSum / trebleCount else 0.0

        // Adaptive peak normalization
        peakBass = max(peakBass * peakDecay, rawBass)
        peakMids = max(peakMids * peakDecay, rawMids)
        peakTreble = max(peakTreble * peakDecay, rawTreble)

        val normBass = if (peakBass > 0) (rawBass / peakBass).coerceIn(0.0, 1.0) else 0.0
        val normMids = if (peakMids > 0) (rawMids / peakMids).coerceIn(0.0, 1.0) else 0.0
        val normTreble = if (peakTreble > 0) (rawTreble / peakTreble).coerceIn(0.0, 1.0) else 0.0
        val normEnergy = (normBass * 0.5 + normMids * 0.3 + normTreble * 0.2).coerceIn(0.0, 1.0)

        // Apply smoothing
        smoothBass = lerp(smoothBass, normBass, 1.0 - smoothingFactor)
        smoothMids = lerp(smoothMids, normMids, 1.0 - smoothingFactor)
        smoothTreble = lerp(smoothTreble, normTreble, 1.0 - smoothingFactor)
        smoothEnergy = lerp(smoothEnergy, normEnergy, 1.0 - smoothingFactor)

        // Send to Dart on the main thread
        val data = mapOf(
            "bass" to smoothBass,
            "mids" to smoothMids,
            "treble" to smoothTreble,
            "energy" to smoothEnergy
        )

        mainHandler.post {
            eventSink?.success(data)
        }
    }

    private fun lerp(a: Double, b: Double, t: Double): Double {
        return a + (b - a) * t
    }

    fun dispose() {
        stopAnalyzer()
        eventSink = null
    }
}
