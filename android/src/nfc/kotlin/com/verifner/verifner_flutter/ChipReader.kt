package com.verifner.verifner_flutter

import android.nfc.Tag
import android.nfc.TagLostException
import android.nfc.tech.IsoDep
import net.sf.scuba.smartcards.CardService
import net.sf.scuba.smartcards.CardServiceException
import org.bouncycastle.jce.provider.BouncyCastleProvider
import org.jmrtd.AccessDeniedException
import org.jmrtd.BACKey
import org.jmrtd.PassportService
import org.jmrtd.lds.CardAccessFile
import org.jmrtd.lds.PACEInfo
import java.io.ByteArrayOutputStream
import java.security.Security

/**
 * Reads EF.SOD, EF.DG1 and (optionally) EF.DG2 from an ICAO 9303 chip.
 * PACE when the chip offers it (EF.CardAccess), else BAC, both with the MRZ
 * key; everything after that runs under secure messaging. Blocking: call it
 * off the main thread.
 */
internal object ChipReader {
    const val AVAILABLE = true

    /** DG2 is 15–30 KB and takes several seconds; a short IsoDep timeout loses the tag. */
    private const val TIMEOUT_MS = 10_000

    fun read(
        tag: Tag,
        documentNumber: String,
        dateOfBirth: String,
        dateOfExpiry: String,
        readPortrait: Boolean,
        progress: (step: String, fraction: Double) -> Unit,
    ): ChipFiles {
        ensureBouncyCastle()
        val isoDep = IsoDep.get(tag) ?: throw ChipReadException("notADocumentChip", "This is not a passport or ID card chip")
        isoDep.timeout = TIMEOUT_MS
        val card = CardService.getInstance(isoDep)
        try {
            card.open()
            val service = PassportService(card, PassportService.NORMAL_MAX_TRANCEIVE_LENGTH, PassportService.DEFAULT_MAX_BLOCKSIZE, false, false)
            service.open()
            progress("access", 0.0)
            val protocol = openSecureChannel(service, BACKey(documentNumber, dateOfBirth, dateOfExpiry))
            progress("access", 1.0)
            val sod = readFile(service, PassportService.EF_SOD) { progress("sod", it) }
            val dg1 = readFile(service, PassportService.EF_DG1) { progress("dg1", it) }
            val dg2 = if (readPortrait) readFile(service, PassportService.EF_DG2) { progress("dg2", it) } else null
            progress("done", 1.0)
            return ChipFiles(sod, dg1, dg2, protocol)
        } catch (e: ChipReadException) {
            throw e
        } catch (e: Exception) {
            throw classify(e)
        } finally {
            runCatching { card.close() }
        }
    }

    private fun openSecureChannel(service: PassportService, key: BACKey): String {
        // PACE first: newer documents may refuse BAC. A chip without EF.CardAccess,
        // or whose PACE fails, falls back to BAC on the applet.
        var pace = false
        try {
            val access = CardAccessFile(service.getInputStream(PassportService.EF_CARD_ACCESS, PassportService.DEFAULT_MAX_BLOCKSIZE))
            for (info in access.securityInfos) {
                if (info is PACEInfo) {
                    service.doPACE(key, info.objectIdentifier, PACEInfo.toParameterSpec(info.parameterId), info.parameterId)
                    pace = true
                    break
                }
            }
        } catch (e: Exception) {
            if (e.hasCause<TagLostException>()) throw ChipReadException("tagLost", "The chip was lost; hold the phone still on the document", e)
            pace = false
        }
        try {
            service.sendSelectApplet(pace)
        } catch (e: CardServiceException) {
            // 6A82: application not found. Not a travel document.
            if (e.sw == 0x6A82) throw ChipReadException("notADocumentChip", "This is not a passport or ID card chip", e)
            throw e
        }
        if (!pace) service.doBAC(key)
        return if (pace) "PACE" else "BAC"
    }

    private fun readFile(service: PassportService, fid: Short, onFraction: (Double) -> Unit): ByteArray {
        val input = service.getInputStream(fid, PassportService.DEFAULT_MAX_BLOCKSIZE)
        val total = runCatching { input.length }.getOrDefault(0)
        return input.use {
            val out = ByteArrayOutputStream(if (total > 0) total else 4096)
            val buf = ByteArray(1024)
            while (true) {
                val n = it.read(buf)
                if (n < 0) break
                out.write(buf, 0, n)
                if (total > 0) onFraction((out.size().toDouble() / total).coerceAtMost(1.0))
            }
            onFraction(1.0)
            out.toByteArray()
        }
    }

    private fun classify(e: Exception): ChipReadException = when {
        e.hasCause<TagLostException>() -> ChipReadException("tagLost", "The chip was lost; hold the phone still on the document", e)
        // 6982 security status not satisfied, 6300 authentication failed: the MRZ key is wrong.
        e is AccessDeniedException || e.hasCause<AccessDeniedException>() ||
            (e is CardServiceException && (e.sw == 0x6982 || e.sw == 0x6300)) ->
            ChipReadException("accessDenied", "The chip refused the access key; check the document number and dates", e)
        else -> ChipReadException("failed", e.message ?: e.javaClass.simpleName, e)
    }

    private inline fun <reified T : Throwable> Throwable.hasCause(): Boolean {
        var c: Throwable? = this
        while (c != null) {
            if (c is T) return true
            c = c.cause
        }
        return false
    }

    /** Android ships a cut-down "BC" provider without the curves PACE uses; put the full one first. */
    @Synchronized
    private fun ensureBouncyCastle() {
        if (Security.getProvider(BouncyCastleProvider.PROVIDER_NAME) is BouncyCastleProvider) return
        Security.removeProvider(BouncyCastleProvider.PROVIDER_NAME)
        Security.insertProviderAt(BouncyCastleProvider(), 1)
    }
}
