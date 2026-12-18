package com.hamasalshmn.awtar

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt

/**
 * Decode any audio file the platform can read into mono float PCM at a target rate.
 *
 * Uses MediaExtractor + MediaCodec, so there is no bundled decoder: whatever Android can play
 * (m4a/aac, mp3, ogg/opus, wav, flac on newer devices) it can decode here too. Resampling is a
 * simple linear interpolation, which is enough for chroma and beat tracking.
 */
object AudioDecoder {
    fun decodeToMono(path: String, targetRate: Int = 22050): FloatArray {
        val extractor = MediaExtractor()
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
        val sampleRate = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val channels = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)

        val codec = MediaCodec.createDecoderByType(mime)
        codec.configure(fmt, null, null, 0)
        codec.start()

        val chunks = ArrayList<FloatArray>()
        var totalSamples = 0
        val info = MediaCodec.BufferInfo()
        var sawInputEos = false
        var sawOutputEos = false

        while (!sawOutputEos) {
            if (!sawInputEos) {
                val inIndex = codec.dequeueInputBuffer(10_000)
                if (inIndex >= 0) {
                    val buf: ByteBuffer = codec.getInputBuffer(inIndex)!!
                    val size = extractor.readSampleData(buf, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        sawInputEos = true
                    } else {
                        codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }
            val outIndex = codec.dequeueOutputBuffer(info, 10_000)
            if (outIndex >= 0) {
                val outBuf: ByteBuffer = codec.getOutputBuffer(outIndex)!!
                outBuf.order(ByteOrder.nativeOrder())
                val shorts = outBuf.asShortBuffer()
                val frames = info.size / 2 / channels
                if (frames > 0) {
                    val mono = FloatArray(frames)
                    for (i in 0 until frames) {
                        var sum = 0f
                        for (c in 0 until channels) {
                            sum += shorts.get(i * channels + c) / 32768f
                        }
                        mono[i] = sum / channels
                    }
                    chunks.add(mono)
                    totalSamples += frames
                }
                codec.releaseOutputBuffer(outIndex, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) sawOutputEos = true
            } else if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                // channel count can change after the first buffer; keep going with what we have
            }
        }
        codec.stop()
        codec.release()
        extractor.release()

        val all = FloatArray(totalSamples)
        var pos = 0
        for (c in chunks) {
            System.arraycopy(c, 0, all, pos, c.size)
            pos += c.size
        }
        if (sampleRate == targetRate || all.isEmpty()) return all

        val ratio = targetRate.toDouble() / sampleRate
        val outLen = (all.size * ratio).roundToInt()
        val out = FloatArray(outLen)
        for (i in 0 until outLen) {
            val src = i / ratio
            val i0 = src.toInt().coerceIn(0, all.size - 1)
            val i1 = (i0 + 1).coerceAtMost(all.size - 1)
            val frac = (src - i0).toFloat()
            out[i] = all[i0] * (1 - frac) + all[i1] * frac
        }
        return out
    }

    fun describe(path: String): Map<String, Any> {
        val extractor = MediaExtractor()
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
    }
}
