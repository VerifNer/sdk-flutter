package com.verifner.verifner_flutter

import kotlin.test.Test
import kotlin.test.assertEquals

/** The displayed-to-stored mapping, for a 4×2 stored file, every EXIF orientation. */
class VerifNerImageTest {
    private fun stored(x: Double, y: Double, o: Int) = VerifNerImage.toStored(x, y, 4, 2, o)

    @Test
    fun uprightFilesMapToThemselves() {
        assertEquals(Pair(1.0, 1.0), stored(1.0, 1.0, 1))
        assertEquals(Pair(1.0, 1.0), stored(1.0, 1.0, 0))
    }

    @Test
    fun flipsAndHalfTurnStayInTheSameAxes() {
        assertEquals(Pair(3.0, 1.0), stored(1.0, 1.0, 2))
        assertEquals(Pair(3.0, 1.0), stored(1.0, 1.0, 3))
        assertEquals(Pair(1.0, 1.0), stored(1.0, 1.0, 4))
    }

    @Test
    fun quarterTurnsSwapTheAxes() {
        // Displayed 2×4 (a portrait of the stored 4×2): its top-left corner.
        assertEquals(Pair(0.0, 0.0), stored(0.0, 0.0, 5))
        assertEquals(Pair(0.0, 2.0), stored(0.0, 0.0, 6))
        assertEquals(Pair(4.0, 2.0), stored(0.0, 0.0, 7))
        assertEquals(Pair(4.0, 0.0), stored(0.0, 0.0, 8))
    }
}
