package app.loopvideo.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/** The handful of icons the app needs, drawn from 24×24 path data (avoids the large icon library). */
object LoopIcons {
    val Play = icon("M8 5.5v13l11-6.5z", filled = true)
    val Pause = icon("M7 5h3.5v14H7zM13.5 5H17v14h-3.5z", filled = true)
    val SoundOn = icon("M11 5 6 9H3v6h3l5 4zM15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13")
    val SoundOff = icon("M11 5 6 9H3v6h3l5 4zM22 9l-6 6M16 9l6 6")
    val Change = icon("M3 12a9 9 0 0 1 15.5-6.2L21 8M21 3v5h-5M21 12a9 9 0 0 1-15.5 6.2L3 16M3 21v-5h5")
    val Import = icon("M12 16V4M6 10l6-6 6 6M4 20h16")
    val Lock = icon("M6 11h12v10H6zM8 11V7a4 4 0 0 1 8 0v4")
    val Unlock = icon("M6 11h12v10H6zM8 11V7a4 4 0 0 1 7.75-1.4")

    private fun icon(path: String, filled: Boolean = false): ImageVector =
        ImageVector.Builder(
            defaultWidth = 24.dp, defaultHeight = 24.dp,
            viewportWidth = 24f, viewportHeight = 24f,
        ).addPath(
            pathData = addPathNodes(path),
            fill = if (filled) SolidColor(Color.White) else null,
            stroke = if (filled) null else SolidColor(Color.White),
            strokeLineWidth = 2f,
            strokeLineCap = StrokeCap.Round,
            strokeLineJoin = StrokeJoin.Round,
        ).build()
}
