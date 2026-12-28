package com.verifner.verifner_flutter

import android.nfc.Tag

/** The build without the NFC reader (verifnerNfcEnabled is not set): nothing to read with. */
internal object ChipReader {
    const val AVAILABLE = false

    @Suppress("UNUSED_PARAMETER")
    fun read(
        tag: Tag,
        documentNumber: String,
        dateOfBirth: String,
        dateOfExpiry: String,
        readPortrait: Boolean,
        progress: (step: String, fraction: Double) -> Unit,
    ): ChipFiles = throw ChipReadException("unavailable", "The NFC reader is not part of this build")
}
