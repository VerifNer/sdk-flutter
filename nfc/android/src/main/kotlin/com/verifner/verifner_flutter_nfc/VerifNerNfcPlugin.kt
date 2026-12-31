package com.verifner.verifner_flutter_nfc

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * The NFC chip reader of verifner_flutter, in its own package so that only
 * the apps that read chips carry JMRTD, BouncyCastle and the NFC permission.
 * It answers the channels verifner_flutter's `ChipReader` calls; without this
 * package nobody answers them and `availability()` says unavailable.
 */
class VerifNerNfcPlugin : FlutterPlugin, ActivityAware {
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var nfc: VerifNerNfc? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val reader = VerifNerNfc(binding.applicationContext)
        nfc = reader
        methods = MethodChannel(binding.binaryMessenger, "com.verifner.flutter/nfc").apply { setMethodCallHandler(reader) }
        events = EventChannel(binding.binaryMessenger, "com.verifner.flutter/nfc/progress").apply { setStreamHandler(reader) }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        nfc?.activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        nfc?.activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        nfc?.activity = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods?.setMethodCallHandler(null)
        methods = null
        events?.setStreamHandler(null)
        events = null
        nfc?.dispose()
        nfc = null
    }
}
