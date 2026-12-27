package com.hamasalshmn.awtar

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Decode any audio file the platform can read into mono float PCM at a target rate.
 *
 * Uses MediaExtractor + MediaCodec, so there is no bundled decoder: whatever Android can play
 * (m4a/aac, mp3, ogg/opus, wav, flac on newer devices) it can decode here too. Downsampling runs
 * through a 2nd-order Butterworth anti-aliasing low-pass filter and streams directly into a single
 * growing output buffer so long files do not multiply peak JVM heap.
 */
object AudioDecoder {
    private const val MAX_STALL_POLLS = 500
    private const val MAX_EOS_STALL_POLLS = 50
    private const val MAX_DECODE_NANOS = 120_000_000_000L // 2 minutes wall-clock cap
    private const val MAX_OUTPUT_SECONDS = 7200 // 2 hours cap against corrupt streams

    private class ButterworthLowPass(sampleRate: Int, cutoffHz: Double) {
        private val b0: Double
        private val b1: Double
        private val b2: Double
        private val a1: Double
        private val a2: Double
        private var z1 = 0.0
        private var z2 = 0.0

        init {
            val nyquist = sampleRate * 0.5
            val fc = cutoffHz.coerceIn(20.0, nyquist * 0.98)
            val w0 = 2.0 * PI * fc / sampleRate
            val cosW0 = cos(w0)
            val alpha = sin(w0) / sqrt(2.0) // Butterworth Q = 1 / sqrt(2)
            val a0 = 1.0 + alpha
            b0 = ((1.0 - cosW0) * 0.5) / a0
            b1 = (1.0 - cosW0) / a0
            b2 = b0
            a1 = (-2.0 * cosW0) / a0
            a2 = (1.0 - alpha) / a0
        }

        fun process(input: Float): Float {
            val x = input.toDouble()
            val y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y.toFloat()
        }
    }

    fun decodeToMono(path: String, targetRate: Int = 22050): FloatArray {
        require(targetRate > 0) { "targetRate must be positive" }
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var track = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    track = i
                    format = f
                    break
                }
            }
            require(track >= 0) { "no audio track in this file" }
            extractor.selectTrack(track)
            val fmt = format!!
            val mime = fmt.getString(MediaFormat.KEY_MIME)!!
            var sampleRate = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(1)
            var channels = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
            var pcmEncoding = if (fmt.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                fmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
            } else {
                AudioFormat.ENCODING_PCM_16BIT
            }
            val durationUs = if (fmt.containsKey(MediaFormat.KEY_DURATION)) {
                fmt.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(fmt, null, null, 0)
            codec.start()

            val maxSamples = targetRate * MAX_OUTPUT_SECONDS
            val estimatedSamples = if (durationUs > 0L) {
                ((durationUs / 1_000_000.0) * targetRate).toInt()
                    .coerceIn(targetRate * 2, targetRate * 600)
            } else {
                targetRate * 10
            }
            var out = FloatArray(estimatedSamples)
            var outCount = 0

            fun appendOut(value: Float) {
                if (outCount >= maxSamples) return
                if (outCount == out.size) {
                    val grown = (out.size.toLong() + (out.size / 2).coerceAtLeast(targetRate))
                        .coerceAtMost(maxSamples.toLong()).toInt()
                    if (grown <= out.size) return
                    out = out.copyOf(grown)
                }
                out[outCount++] = value
            }

            var lowPass: ButterworthLowPass? =
                if (sampleRate > targetRate) ButterworthLowPass(sampleRate, targetRate * 0.45) else null
            var step = sampleRate.toDouble() / targetRate.toDouble()
            var srcIndex = 0L
            var prevSample = 0f
            var nextOutPos = 0.0

            fun pushMonoSample(raw: Float) {
                val filtered = lowPass?.process(raw) ?: raw
                if (sampleRate == targetRate && srcIndex.toDouble() == nextOutPos) {
                    appendOut(filtered)
                    prevSample = filtered
                    srcIndex++
                    nextOutPos = srcIndex.toDouble()
                    return
                }
                if (srcIndex == 0L) {
                    while (nextOutPos <= 0.0) {
                        appendOut(filtered)
                        nextOutPos += step
                    }
                } else {
                    val prevIdx = (srcIndex - 1L).toDouble()
                    val curIdx = srcIndex.toDouble()
                    while (nextOutPos <= curIdx) {
                        val frac = ((nextOutPos - prevIdx).coerceIn(0.0, 1.0)).toFloat()
                        appendOut(prevSample * (1f - frac) + filtered * frac)
                        nextOutPos += step
                    }
                }
                prevSample = filtered
                srcIndex++
            }

            val info = MediaCodec.BufferInfo()
            var sawInputEos = false
            var sawOutputEos = false
            var stallCount = 0
            val startNanos = System.nanoTime()

            while (!sawOutputEos) {
                if (System.nanoTime() - startNanos > MAX_DECODE_NANOS) {
                    throw IllegalStateException("audio decode timed out")
                }
                var madeProgress = false

                if (!sawInputEos) {
                    val inIndex = codec.dequeueInputBuffer(10_000)
                    if (inIndex >= 0) {
                        madeProgress = true
                        val buf: ByteBuffer = codec.getInputBuffer(inIndex)!!
                        val size = extractor.readSampleData(buf, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(
                                inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM
                            )
                            sawInputEos = true
                        } else {
                            codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }

                val outIndex = codec.dequeueOutputBuffer(info, 10_000)
                if (outIndex >= 0) {
                    madeProgress = true
                    try {
                        val outBuf: ByteBuffer? = codec.getOutputBuffer(outIndex)
                        if (outBuf != null && info.size > 0) {
                            val end = (info.offset + info.size).coerceAtMost(outBuf.capacity())
                            if (info.offset >= 0 && info.offset < end) {
                                outBuf.position(info.offset)
                                outBuf.limit(end)
                                outBuf.order(ByteOrder.nativeOrder())
                                val bytesAvailable = end - info.offset
                                when (pcmEncoding) {
                                    AudioFormat.ENCODING_PCM_FLOAT -> {
                                        val frames = bytesAvailable / (4 * channels)
                                        for (i in 0 until frames) {
                                            var sum = 0f
                                            for (c in 0 until channels) {
                                                sum += outBuf.float
                                            }
                                            pushMonoSample(sum / channels)
                                        }
                                    }
                                    AudioFormat.ENCODING_PCM_8BIT -> {
                                        val frames = bytesAvailable / channels
                                        for (i in 0 until frames) {
                                            var sum = 0f
                                            for (c in 0 until channels) {
                                                sum += ((outBuf.get().toInt() and 0xFF) - 128) / 128f
                                            }
                                            pushMonoSample(sum / channels)
                                        }
                                    }
                                    else -> {
                                        // ENCODING_PCM_16BIT
                                        val frames = bytesAvailable / (2 * channels)
                                        for (i in 0 until frames) {
                                            var sum = 0f
                                            for (c in 0 until channels) {
                                                sum += outBuf.short / 32768f
                                            }
                                            pushMonoSample(sum / channels)
                                        }
                                    }
                                }
                            }
                        }
                    } finally {
                        codec.releaseOutputBuffer(outIndex, false)
                    }
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                        sawOutputEos = true
                    }
                } else if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    madeProgress = true
                    val outFmt = codec.outputFormat
                    if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                        sampleRate = outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(1)
                    }
                    if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                        channels = outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
                    }
                    if (outFmt.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                        pcmEncoding = outFmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                    }
                    step = sampleRate.toDouble() / targetRate.toDouble()
                    lowPass = if (sampleRate > targetRate) {
                        ButterworthLowPass(sampleRate, targetRate * 0.45)
                    } else {
                        null
                    }
                }

                if (madeProgress) {
                    stallCount = 0
                } else {
                    stallCount++
                    if (sawInputEos && outCount > 0 && stallCount >= MAX_EOS_STALL_POLLS) {
                        break
                    }
                    if (stallCount >= MAX_STALL_POLLS) {
                        throw IllegalStateException("audio decoder stalled")
                    }
                }
            }

            return if (outCount == out.size) out else out.copyOf(outCount)
        } finally {
            try {
                codec?.stop()
            } catch (_: Exception) {
            }
            try {
                codec?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }

    fun describe(path: String): Map<String, Any> {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    return mapOf(
                        "mime" to mime,
                        "sampleRate" to f.getInteger(MediaFormat.KEY_SAMPLE_RATE),
                        "channels" to f.getInteger(MediaFormat.KEY_CHANNEL_COUNT),
                        "durationUs" to (if (f.containsKey(MediaFormat.KEY_DURATION)) f.getLong(MediaFormat.KEY_DURATION) else 0L),
                    )
                }
            }
            return mapOf("mime" to "none")
        } finally {
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }
}
