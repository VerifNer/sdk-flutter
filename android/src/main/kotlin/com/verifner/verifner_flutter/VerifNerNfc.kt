package com.verifner.verifner_flutter

import android.app.Activity
import android.content.Context
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.IsoDep
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The Android side of `ChipReader` (lib/src/nfc/chip_reader.dart), the same
 * as the React Native SDK's VerifNerNfcModule. Waits for the document in
 * reader mode, so the system's own NFC handling (its sound and "new tag"
 * screen) stays out of the way, then reads the chip on a background thread.
 * The reader itself is [ChipReader]: the real one, or a stub when the app did
 * not turn NFC on. Never logs the key or the files.
 */
class VerifNerNfc(private val context: Context) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var sink: EventChannel.EventSink? = null

    /** The screen reader mode attaches to; set while the plugin has one. */
    var activity: Activity? = null
        set(value) {
            if (value == null) finish { it.error("cancelled", "The screen was closed", null) }
            field = value
        }

    /** The `read` call waiting for a document, answered exactly once. Main thread only. */
    private var pending: MethodChannel.Result? = null

    private fun adapter(): NfcAdapter? = if (ChipReader.AVAILABLE) NfcAdapter.getDefaultAdapter(context) else null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "availability" -> {
                val adapter = adapter()
                result.success(if (adapter == null) "unavailable" else if (adapter.isEnabled) "ready" else "disabled")
            }
            "read" -> read(call, result)
            "cancel" -> {
                finish { it.error("cancelled", "The reading was cancelled", null) }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        finish { it.error("cancelled", "The app was closed", null) }
        worker.shutdownNow()
    }

    private fun read(call: MethodCall, result: MethodChannel.Result) {
        val activity = this.activity
        val adapter = adapter()
        if (activity == null || adapter == null || !adapter.isEnabled) {
            return result.error(
                "unavailable",
                if (adapter == null) "NFC is not available" else if (activity == null) "No screen to read from" else "NFC is turned off",
                null,
            )
        }
        if (pending != null) return result.error("busy", "A reading is already in progress", null)
        val number = call.argument<String>("documentNumber")
        val birth = call.argument<String>("dateOfBirth")
        val expiry = call.argument<String>("dateOfExpiry")
        if (number == null || birth == null || expiry == null) {
            return result.error("failed", "documentNumber, dateOfBirth and dateOfExpiry are required", null)
        }
        val portrait = call.argument<Boolean>("readPortrait") ?: true
        pending = result
        progress("waiting", 0.0)

        // Tags arrive on a binder thread.
        val started = AtomicBoolean(false)
        val callback = NfcAdapter.ReaderCallback { tag: Tag ->
            // Only IsoDep (ISO 14443-4) chips can be travel documents; anything else is ignored and the wait goes on.
            if (!tag.techList.contains(IsoDep::class.java.name) || !started.compareAndSet(false, true)) return@ReaderCallback
            worker.execute {
                try {
                    val chip = ChipReader.read(tag, number, birth, expiry, portrait, ::progress)
                    finish {
                        it.success(
                            mapOf("sod" to chip.sod, "dg1" to chip.dg1, "dg2" to chip.dg2, "accessProtocol" to chip.accessProtocol),
                        )
                    }
                } catch (e: ChipReadException) {
                    finish { it.error(e.code, e.message, null) }
                } catch (e: Exception) {
                    finish { it.error("failed", e.message ?: e.javaClass.simpleName, null) }
                }
            }
        }
        val extras = Bundle().apply { putInt(NfcAdapter.EXTRA_READER_PRESENCE_CHECK_DELAY, 250) }
        val flags = NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK
        adapter.enableReaderMode(activity, callback, flags, extras)
    }

    private fun progress(step: String, fraction: Double) {
        main.post { sink?.success(mapOf("step" to step, "fraction" to fraction)) }
    }

    /** Answers the pending `read` once, on the main thread, and stops listening for tags. */
    private fun finish(answer: (MethodChannel.Result) -> Unit) {
        main.post {
            val result = pending ?: return@post
            pending = null
            activity?.let { a -> runCatching { NfcAdapter.getDefaultAdapter(a)?.disableReaderMode(a) } }
            answer(result)
        }
    }
}
