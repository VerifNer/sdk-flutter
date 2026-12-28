package com.verifner.verifner_flutter

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * What React Native's `Linking` gives its SDK: the app's settings page (the
 * camera was refused), Android's NFC settings (NFC is off) and an https link
 * (an organisation's privacy policy). Answers true when a screen opened.
 */
class VerifNerSystem(private val context: Context) : MethodChannel.MethodCallHandler {
    /** Set while the plugin has a screen; without one, a new task is started. */
    var activity: Activity? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val intent = when (call.method) {
            "openAppSettings" ->
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
            "openNfcSettings" -> Intent(Settings.ACTION_NFC_SETTINGS)
            "openUrl" -> {
                val url = call.argument<String>("url")
                // Only https: the link comes from the network, and another scheme could open another app.
                if (url == null || !url.startsWith("https://", ignoreCase = true)) return result.success(false)
                Intent(Intent.ACTION_VIEW, Uri.parse(url))
            }
            else -> return result.notImplemented()
        }
        result.success(start(intent) || (call.method == "openNfcSettings" && start(Intent(Settings.ACTION_SETTINGS))))
    }

    private fun start(intent: Intent): Boolean {
        val from = activity
        return try {
            if (from != null) {
                from.startActivity(intent)
            } else {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }
}
