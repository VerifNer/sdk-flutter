package com.verifner.verifner_flutter

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * The package's native side: the photo work of [VerifNerImage], off the main
 * thread, the NFC chip reader ([VerifNerNfc]), a stub unless the app turned
 * it on, and the settings and links the screens open ([VerifNerSystem]).
 */
class VerifNerPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var nfcMethods: MethodChannel? = null
    private var nfcEvents: EventChannel? = null
    private var nfc: VerifNerNfc? = null
    private var systemChannel: MethodChannel? = null
    private var system: VerifNerSystem? = null
    private var image: VerifNerImage? = null
    // One at a time, in order: the clean-up below runs before any crop.
    private var worker: ExecutorService? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val img = VerifNerImage(binding.applicationContext)
        image = img
        worker = Executors.newSingleThreadExecutor().apply { execute { img.clear() } }
        channel = MethodChannel(binding.binaryMessenger, "com.verifner.flutter/image").apply {
            setMethodCallHandler(this@VerifNerPlugin)
        }
        val reader = VerifNerNfc(binding.applicationContext)
        nfc = reader
        nfcMethods = MethodChannel(binding.binaryMessenger, "com.verifner.flutter/nfc").apply { setMethodCallHandler(reader) }
        nfcEvents = EventChannel(binding.binaryMessenger, "com.verifner.flutter/nfc/progress").apply { setStreamHandler(reader) }
        val sys = VerifNerSystem(binding.applicationContext)
        system = sys
        systemChannel = MethodChannel(binding.binaryMessenger, "com.verifner.flutter/system").apply { setMethodCallHandler(sys) }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        nfc?.activity = binding.activity
        system?.activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        nfc?.activity = null
        system?.activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        nfc?.activity = null
        system?.activity = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        nfcMethods?.setMethodCallHandler(null)
        nfcMethods = null
        nfcEvents?.setStreamHandler(null)
        nfcEvents = null
        nfc?.dispose()
        nfc = null
        systemChannel?.setMethodCallHandler(null)
        systemChannel = null
        system = null
        worker?.shutdown()
        worker = null
        image = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val img = image
        val w = worker
        if (img == null || w == null) return result.error("unavailable", "detached", null)
        val work: () -> Any = when (call.method) {
            "crop" -> {
                {
                    img.crop(
                        call.argument<String>("path")!!,
                        call.argument<Number>("x")!!.toDouble(),
                        call.argument<Number>("y")!!.toDouble(),
                        call.argument<Number>("width")!!.toDouble(),
                        call.argument<Number>("height")!!.toDouble(),
                        call.argument<Number>("outWidth")!!.toInt(),
                        call.argument<Number>("outHeight")!!.toInt(),
                        call.argument<Number>("quality")!!.toDouble(),
                    )
                }
            }
            "size" -> { { img.size(call.argument<String>("path")!!) } }
            "encodeJpeg" -> {
                {
                    img.encodeJpeg(
                        call.argument<ByteArray>("rgba")!!,
                        call.argument<Number>("width")!!.toInt(),
                        call.argument<Number>("height")!!.toInt(),
                        call.argument<Number>("quality")!!.toDouble(),
                    )
                }
            }
            "clear" -> { { img.clear(); true } }
            else -> return result.notImplemented()
        }
        w.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Throwable) {
                // Never the path or the picture: only what went wrong.
                main.post { result.error("image_failed", e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }
}
