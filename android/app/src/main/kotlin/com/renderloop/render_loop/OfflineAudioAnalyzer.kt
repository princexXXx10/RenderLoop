package com.renderloop.render_loop

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.ShortBuffer
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Offline audio analyzer: decodes an audio file to PCM and computes
 * per-frame FFT frequency data (bass/mids/treble/energy).
 *
 * This avoids the need for the real-time Visualizer API and produces
 * deterministic, frame-accurate frequency data for video export.
 *
 * Called from Dart via MethodChannel:
 *   analyzeAudio({audioPath, fps, durationMs, startPositionMs})
 *   → List<Map<String, Double>> with one entry per video frame
 */
class OfflineAudioAnalyzer : MethodChannel.MethodCallHandler {

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "analyzeAudio" -> {
                val audioPath = call.argument<String>("audioPath")
                val fps = call.argument<Number>("fps")?.toInt() ?: 30
                val durationMs = call.argument<Number>("durationMs")?.toLong()
                val startPositionMs = call.argument<Number>("startPositionMs")?.toLong() ?: 0L

                if (audioPath == null) {
                    result.error("INVALID_ARG", "audioPath is required", null)
                    return
                }

                Thread {
                    try {
                        val frames = analyze(audioPath, fps, durationMs, startPositionMs)
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.success(frames)
                        }
                    } catch (e: Exception) {
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.error("ANALYZE_FAILED", e.message, e.stackTraceToString())
                        }
                    }
                }.start()
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Decode the audio file to PCM samples, then compute FFT-based
     * frequency data for each video frame timestamp.
     */
    private fun analyze(
        audioPath: String,
        fps: Int,
        durationMs: Long?,
        startPositionMs: Long
    ): List<Map<String, Double>> {
        // ── Step 1: Decode audio to PCM ──────────────────────────
        val extractor = MediaExtractor()
        extractor.setDataSource(audioPath)

        var audioTrackIndex = -1
        var audioFormat: MediaFormat? = null

        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                audioTrackIndex = i
                audioFormat = format
                break
            }
        }

        if (audioTrackIndex < 0 || audioFormat == null) {
            extractor.release()
            throw IllegalArgumentException("No audio track found in $audioPath")
        }

        extractor.selectTrack(audioTrackIndex)

        val sampleRate = audioFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val channelCount = audioFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val mime = audioFormat.getString(MediaFormat.KEY_MIME)!!

        // Seek to start position if needed
        if (startPositionMs > 0) {
            extractor.seekTo(startPositionMs * 1000L, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
        }

        // Decode all PCM samples
        val decoder = MediaCodec.createDecoderByType(mime)
        decoder.configure(audioFormat, null, null, 0)
        decoder.start()

        val pcmSamples = mutableListOf<Short>()
        val bufferInfo = MediaCodec.BufferInfo()
        var inputDone = false
        var outputDone = false
        val maxDurationUs = if (durationMs != null) {
            (startPositionMs + durationMs) * 1000L
        } else {
            Long.MAX_VALUE
        }

        while (!outputDone) {
            // Feed decoder
            if (!inputDone) {
                val inIdx = decoder.dequeueInputBuffer(10_000L)
                if (inIdx >= 0) {
                    val inputBuffer = decoder.getInputBuffer(inIdx)!!
                    val sampleSize = extractor.readSampleData(inputBuffer, 0)
                    if (sampleSize < 0 || extractor.sampleTime > maxDurationUs) {
                        decoder.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        decoder.queueInputBuffer(inIdx, 0, sampleSize, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }

            // Drain decoder
            val outIdx = decoder.dequeueOutputBuffer(bufferInfo, 10_000L)
            if (outIdx >= 0) {
                if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                    outputDone = true
                } else {
                    val outputBuffer = decoder.getOutputBuffer(outIdx)!!
                    outputBuffer.position(bufferInfo.offset)
                    outputBuffer.limit(bufferInfo.offset + bufferInfo.size)

                    // Convert bytes to shorts (16-bit PCM)
                    val shortBuffer = outputBuffer.order(ByteOrder.nativeOrder()).asShortBuffer()
                    val samples = ShortArray(shortBuffer.remaining())
                    shortBuffer.get(samples)
                    for (s in samples) {
                        pcmSamples.add(s)
                    }
                }
                decoder.releaseOutputBuffer(outIdx, false)
            }
        }

        decoder.stop()
        decoder.release()
        extractor.release()

        // ── Step 2: Mix to mono if stereo ────────────────────────
        val monoSamples: FloatArray
        if (channelCount > 1) {
            val monoLen = pcmSamples.size / channelCount
            monoSamples = FloatArray(monoLen)
            for (i in 0 until monoLen) {
                var sum = 0.0f
                for (ch in 0 until channelCount) {
                    sum += pcmSamples[i * channelCount + ch].toFloat()
                }
                monoSamples[i] = sum / channelCount
            }
        } else {
            monoSamples = FloatArray(pcmSamples.size) { pcmSamples[it].toFloat() }
        }

        // ── Step 3: Compute per-frame FFT ────────────────────────
        val fftSize = 1024  // Larger than real-time (256) for better frequency resolution
        val frameDurationSamples = sampleRate / fps
        val totalFrames = if (durationMs != null) {
            (durationMs.toDouble() / 1000.0 * fps).toInt()
        } else {
            (monoSamples.size.toDouble() / frameDurationSamples).toInt()
        }

        val hannWindow = FloatArray(fftSize) { i ->
            (0.5 * (1.0 - cos(2.0 * PI * i / (fftSize - 1)))).toFloat()
        }

        // Peak tracking for adaptive normalization (matches AudioAnalyzer.kt)
        var peakBass = 1.0
        var peakMids = 1.0
        var peakTreble = 1.0
        val peakDecay = 0.995

        // Smoothing (matches AudioAnalyzer.kt)
        var smoothBass = 0.0
        var smoothMids = 0.0
        var smoothTreble = 0.0
        var smoothEnergy = 0.0
        val smoothingFactor = 0.35

        val results = mutableListOf<Map<String, Double>>()

        for (frame in 0 until totalFrames) {
            val centerSample = frame * frameDurationSamples
            val startSample = centerSample - fftSize / 2

            // Extract windowed samples for FFT
            val windowedSamples = FloatArray(fftSize)
            for (i in 0 until fftSize) {
                val sampleIdx = startSample + i
                val sample = if (sampleIdx in monoSamples.indices) monoSamples[sampleIdx] else 0.0f
                windowedSamples[i] = sample * hannWindow[i]
            }

            // Compute FFT magnitudes
            val magnitudes = computeFFTMagnitudes(windowedSamples)

            // Group into frequency bands
            // With fftSize=1024 and sampleRate=44100:
            //   Each bin = sampleRate / fftSize ≈ 43 Hz
            //   Bass:   bins 1-24   → ~43-1034 Hz   (matches real-time range)
            //   Mids:   bins 25-120 → ~1034-5160 Hz  (matches real-time range)
            //   Treble: bins 121+   → ~5160+ Hz       (matches real-time range)
            val binWidth = sampleRate.toDouble() / fftSize
            val bassEnd = min((1034.0 / binWidth).toInt() + 1, magnitudes.size)
            val midsEnd = min((5160.0 / binWidth).toInt() + 1, magnitudes.size)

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
            for (i in midsEnd until magnitudes.size) {
                trebleSum += magnitudes[i]
                trebleCount++
            }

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

            results.add(mapOf(
                "bass" to smoothBass,
                "mids" to smoothMids,
                "treble" to smoothTreble,
                "energy" to smoothEnergy
            ))
        }

        return results
    }

    /**
     * Simple radix-2 Cooley-Tukey FFT, returning magnitudes for each bin.
     * Input must be power-of-2 length.
     */
    private fun computeFFTMagnitudes(samples: FloatArray): DoubleArray {
        val n = samples.size
        // Bit-reversal permutation
        val real = DoubleArray(n) { samples[it].toDouble() }
        val imag = DoubleArray(n)

        var j = 0
        for (i in 0 until n) {
            if (i < j) {
                val tempR = real[i]; real[i] = real[j]; real[j] = tempR
                val tempI = imag[i]; imag[i] = imag[j]; imag[j] = tempI
            }
            var m = n / 2
            while (m >= 1 && j >= m) {
                j -= m
                m /= 2
            }
            j += m
        }

        // FFT butterfly
        var step = 1
        while (step < n) {
            val halfStep = step
            step *= 2
            val angleStep = -PI / halfStep
            for (k in 0 until halfStep) {
                val angle = k * angleStep
                val wr = cos(angle)
                val wi = kotlin.math.sin(angle)
                var i = k
                while (i < n) {
                    val jIdx = i + halfStep
                    val tr = wr * real[jIdx] - wi * imag[jIdx]
                    val ti = wr * imag[jIdx] + wi * real[jIdx]
                    real[jIdx] = real[i] - tr
                    imag[jIdx] = imag[i] - ti
                    real[i] += tr
                    imag[i] += ti
                    i += step
                }
            }
        }

        // Compute magnitudes (only first half — Nyquist)
        val halfN = n / 2
        val magnitudes = DoubleArray(halfN)
        for (i in 0 until halfN) {
            magnitudes[i] = sqrt(real[i] * real[i] + imag[i] * imag[i])
        }
        return magnitudes
    }

    private fun lerp(a: Double, b: Double, t: Double): Double {
        return a + (b - a) * t
    }
}
