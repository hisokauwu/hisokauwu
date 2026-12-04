package app.loopvideo.video

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReframeTest {

    private val eps = 1e-3f

    @Test
    fun landscapeVideoOnPortraitPhoneKeepsCentreStripAndUpscales() {
        val r = computeReframe(1920, 1080, 1080, 2400)
        // 9:20 screen out of a 16:9 frame: the middle 25.3 % of the width, full height.
        assertEquals(0.253f, r.cropW, eps)
        assertEquals(1f, r.cropH, eps)
        assertEquals((1f - r.cropW) / 2f, r.cropX, eps)
        assertEquals(0f, r.cropY, eps)
        assertEquals(1080, r.outWidth)
        assertEquals(2400, r.outHeight)
        assertEquals(2.222f, r.upscale, eps)
        assertTrue(r.sharpness in 0.6f..0.9f)
    }

    @Test
    fun portraitVideoOnTallerPhoneOnlyTrimsTheSides() {
        // 9:16 video on a 9:20 screen: the screen is taller, so 10 % comes off each side.
        val r = computeReframe(1080, 1920, 1080, 2400)
        assertEquals(0.8f, r.cropW, eps)
        assertEquals(1f, r.cropH, eps)
        assertEquals(0.1f, r.cropX, eps)
        assertEquals(1.25f, r.upscale, eps)       // 2400 / 1920
    }

    @Test
    fun hugeScreensAreCappedAndSizesStayEven() {
        val r = computeReframe(3840, 2160, 1441, 3201)
        assertTrue(r.outHeight <= 2400)
        assertEquals(0, r.outWidth % 2)
        assertEquals(0, r.outHeight % 2)
    }

    @Test
    fun downscaledFootageGetsOnlyLightSharpening() {
        val r = computeReframe(2160, 3840, 1080, 1920)
        assertTrue(r.upscale < 1f)
        assertEquals(0.2f, r.sharpness, eps)
    }
}
