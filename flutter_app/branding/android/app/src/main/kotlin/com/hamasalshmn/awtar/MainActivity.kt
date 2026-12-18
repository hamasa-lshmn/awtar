package com.hamasalshmn.awtar

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The platform decoder behind a method channel: `awtar/decode`.
 *
 * decodePcm(path, targetRate) -> FloatArray (mono PCM) or an error
 * describe(path)             -> mime, sample rate, channels, duration
 */
class MainActivity : FlutterActivity() {
    private val channelName = "awtar/decode"
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decodePcm" -> {
                        val path = call.argument<String>("path")
                        val rate = call.argument<Int>("targetRate") ?: 22050
                        if (path == null) {
                            result.error("no_path", "no file path given", null)
                            return@setMethodCallHandler
                        }
                        worker.execute {
                            try {
                                val pcm = AudioDecoder.decodeToMono(path, rate)
                                main.post { result.success(pcm) }
                            } catch (e: Exception) {
                                main.post { result.error("decode_failed", e.message ?: "decode failed", null) }
                            }
                        }
                    }
                    "describe" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("no_path", "no file path given", null)
                            return@setMethodCallHandler
                        }
                        worker.execute {
                            try {
                                val info = AudioDecoder.describe(path)
                                main.post { result.success(info) }
                            } catch (e: Exception) {
                                main.post { result.error("describe_failed", e.message ?: "describe failed", null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
