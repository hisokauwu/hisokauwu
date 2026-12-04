package app.loopvideo.video

import android.content.Context
import android.opengl.GLES20
import androidx.media3.common.VideoFrameProcessingException
import androidx.media3.common.util.GlProgram
import androidx.media3.common.util.GlUtil
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BaseGlShaderProgram
import androidx.media3.effect.GlEffect
import androidx.media3.effect.GlShaderProgram
import app.loopvideo.R
import kotlin.math.max
import kotlin.math.roundToInt

/** Result of fitting a video frame onto the screen by cropping (no letterboxing). */
data class Reframe(
    /** Crop rectangle in normalised texture units: origin and size. */
    val cropX: Float, val cropY: Float, val cropW: Float, val cropH: Float,
    /** Size of the processed frame, in pixels. */
    val outWidth: Int, val outHeight: Int,
    /** How many output pixels each source pixel becomes (>1 means upscaling). */
    val upscale: Float,
    /** Sharpening strength for the shader, 0..1. */
    val sharpness: Float,
)

/**
 * Centre-crops an [inputWidth]×[inputHeight] frame to the aspect ratio of the
 * [targetWidth]×[targetHeight] screen, then scales it to the screen size (capped at
 * [maxLongSide] so very high-resolution panels don't overload the GPU).
 * A 1920×1080 landscape frame on a 1080×2400 phone keeps the central 486×1080 strip and
 * upscales it ≈2.2×.
 */
fun computeReframe(
    inputWidth: Int, inputHeight: Int,
    targetWidth: Int, targetHeight: Int,
    maxLongSide: Int = 2400,
): Reframe {
    val inAspect = inputWidth.toFloat() / inputHeight
    val outAspect = targetWidth.toFloat() / targetHeight
    val (cropW, cropH) = if (inAspect > outAspect) (outAspect / inAspect) to 1f else 1f to (inAspect / outAspect)

    val shrink = minOf(1f, maxLongSide.toFloat() / max(targetWidth, targetHeight))
    val outW = (targetWidth * shrink).roundToInt().coerceAtLeast(2) and 1.inv() // even dimensions
    val outH = (targetHeight * shrink).roundToInt().coerceAtLeast(2) and 1.inv()

    val upscale = outH / (inputHeight * cropH)
    // Upscaled footage gets more sharpening; downscaled (e.g. 4K) footage only a touch.
    val sharpness = if (upscale > 1f) (0.35f + 0.25f * (upscale - 1f)).coerceAtMost(0.9f) else 0.2f

    return Reframe((1f - cropW) / 2f, (1f - cropH) / 2f, cropW, cropH, outW, outH, upscale, sharpness)
}

/**
 * Media3 video effect: fills a portrait screen with any video (a horizontal one is cropped to
 * its centre and zoomed), upscaling with bicubic filtering and adaptive sharpening on the GPU.
 * See res/raw/enhance_fragment_es2.glsl.
 */
@UnstableApi
class ReframeEnhanceEffect(private val targetWidth: Int, private val targetHeight: Int) : GlEffect {

    override fun toGlShaderProgram(context: Context, useHdr: Boolean): GlShaderProgram =
        Program(context, useHdr)

    private inner class Program(context: Context, private val useHdr: Boolean) :
        BaseGlShaderProgram(/* useHighPrecisionColorComponents = */ useHdr, /* texturePoolCapacity = */ 1) {

        private val glProgram: GlProgram = try {
            GlProgram(context, R.raw.enhance_vertex_es2, R.raw.enhance_fragment_es2)
        } catch (e: Exception) {
            throw VideoFrameProcessingException(e)
        }

        init {
            glProgram.setBufferAttribute(
                "aFramePosition",
                GlUtil.getNormalizedCoordinateBounds(),
                GlUtil.HOMOGENEOUS_COORDINATE_VECTOR_SIZE,
            )
            val identity = GlUtil.create4x4IdentityMatrix()
            glProgram.setFloatsUniform("uTransformationMatrix", identity)
            glProgram.setFloatsUniform("uTexTransformationMatrix", identity)
        }

        override fun configure(inputWidth: Int, inputHeight: Int): Size {
            val r = computeReframe(inputWidth, inputHeight, targetWidth, targetHeight)
            glProgram.setFloatsUniform("uInputSize", floatArrayOf(inputWidth.toFloat(), inputHeight.toFloat()))
            glProgram.setFloatsUniform("uCrop", floatArrayOf(r.cropX, r.cropY, r.cropW, r.cropH))
            // HDR frames are not in 0..1, so the SDR sharpening maths doesn't apply: crop/scale only.
            glProgram.setFloatUniform("uSharpness", if (useHdr) 0f else r.sharpness)
            return Size(r.outWidth, r.outHeight)
        }

        override fun drawFrame(inputTexId: Int, presentationTimeUs: Long) {
            try {
                glProgram.use()
                glProgram.setSamplerTexIdUniform("uTexSampler", inputTexId, /* texUnitIndex = */ 0)
                glProgram.bindAttributesAndUniforms()
                GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            } catch (e: GlUtil.GlException) {
                throw VideoFrameProcessingException(e, presentationTimeUs)
            }
        }

        override fun release() {
            super.release()
            try {
                glProgram.delete()
            } catch (e: GlUtil.GlException) {
                throw VideoFrameProcessingException(e)
            }
        }
    }
}
