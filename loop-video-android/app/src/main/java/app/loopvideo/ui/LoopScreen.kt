package app.loopvideo.ui

import android.graphics.Color as AndroidColor
import android.view.ViewGroup
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import app.loopvideo.LoopViewModel
import app.loopvideo.UiState
import app.loopvideo.formatBytes
import kotlinx.coroutines.delay

private val Bg = Color(0xFF09090B)
private val Accent = Color(0xFFA855F7)
private val Muted = Color(0xFFA1A1AA)
private val Glass = Color(0x8C09090B)
private val ErrorText = Color(0xFFF87171)

@Composable
fun LoopScreen(vm: LoopViewModel, onPickVideo: () -> Unit) {
    val state by vm.state.collectAsStateWithLifecycle()

    Box(Modifier.fillMaxSize().background(Bg)) {
        when (val s = state) {
            UiState.Loading -> Centered { Spinner(null) }
            is UiState.Empty -> EmptyScreen(s.error, onPickVideo)
            is UiState.Importing -> ImportingScreen(s)
            UiState.Playing -> PlayerScreen(vm, onPickVideo)
        }
        MessagePill(vm)
    }
}

/* ------------------------------ empty ------------------------------ */

@Composable
private fun EmptyScreen(error: String?, onPickVideo: () -> Unit) {
    Centered {
        Row(
            Modifier
                .shadow(20.dp, CircleShape, ambientColor = Accent, spotColor = Accent)
                .background(Color(0xFF1A1124), CircleShape)
                .border(1.dp, Accent.copy(alpha = .6f), CircleShape)
                .clickable(onClick = onPickVideo)
                .padding(horizontal = 26.dp, vertical = 15.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Glyph(LoopIcons.Import, Accent, 20)
            Spacer(Modifier.width(10.dp))
            Label("Import Video", Color.White, 16.sp, weight = FontWeight.SemiBold)
        }
        Spacer(Modifier.height(16.dp))
        Label(
            error ?: "Plays on loop · Saved on this device",
            if (error != null) ErrorText else Muted, 13.sp,
            modifier = Modifier.padding(horizontal = 32.dp),
        )
    }
}

/* ------------------------------ importing ------------------------------ */

@Composable
private fun ImportingScreen(s: UiState.Importing) {
    val fraction = if (s.total > 0) (s.copied.toFloat() / s.total).coerceIn(0f, 1f) else null
    Centered {
        Spinner(fraction)
        Spacer(Modifier.height(16.dp))
        Label(if (fraction != null) "Saving… ${(fraction * 100).toInt()}%" else "Saving…", Color.White, 14.sp)
        Spacer(Modifier.height(4.dp))
        Label(
            if (s.total > 0) "${formatBytes(s.copied)} of ${formatBytes(s.total)}" else formatBytes(s.copied),
            Muted, 12.sp,
        )
    }
}

/** Ring: determinate when [progress] is known, spinning otherwise. */
@Composable
private fun Spinner(progress: Float?) {
    val spin = rememberInfiniteTransition(label = "spin")
        .animateFloat(0f, 360f, infiniteRepeatable(tween(1000, easing = LinearEasing)), label = "angle")
    Canvas(Modifier.size(64.dp)) {
        val stroke = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round)
        val inset = stroke.width / 2
        val arcSize = Size(size.width - stroke.width, size.height - stroke.width)
        val topLeft = Offset(inset, inset)
        drawArc(Accent.copy(alpha = .15f), 0f, 360f, false, topLeft, arcSize, style = stroke)
        if (progress == null) {
            rotate(spin.value) { drawArc(Accent, -90f, 90f, false, topLeft, arcSize, style = stroke) }
        } else {
            drawArc(Accent, -90f, 360f * progress, false, topLeft, arcSize, style = stroke)
        }
    }
}

/* ------------------------------ playback ------------------------------ */

@androidx.annotation.OptIn(UnstableApi::class)
@Composable
private fun PlayerScreen(vm: LoopViewModel, onPickVideo: () -> Unit) {
    val isPlaying by vm.isPlaying.collectAsStateWithLifecycle()
    val muted by vm.muted.collectAsStateWithLifecycle()
    val fill by vm.fill.collectAsStateWithLifecycle()
    val locked by vm.locked.collectAsStateWithLifecycle()
    val player by vm.playerFlow.collectAsStateWithLifecycle()

    var controlsVisible by remember { mutableStateOf(false) }
    var lockHint by remember { mutableStateOf<String?>(null) }
    var lockHintKey by remember { mutableIntStateOf(0) } // re-shows the same hint
    var poke by remember { mutableIntStateOf(0) }      // bumps the auto-hide timer
    var dragging by remember { mutableStateOf(false) }

    // Auto-hide after 3 s, except while paused or scrubbing.
    LaunchedEffect(controlsVisible, poke, isPlaying, dragging) {
        if (controlsVisible && isPlaying && !dragging) {
            delay(3000)
            controlsVisible = false
        }
    }

    fun hint(text: String) { lockHint = text; lockHintKey++ }

    // While locked, Back does nothing either (it only reminds how to unlock).
    BackHandler(enabled = locked) { hint(LOCKED_HINT) }

    Box(Modifier.fillMaxSize()) {
        // SurfaceView-backed PlayerView: the most efficient video path. Built-in controller off.
        AndroidView(
            // Frames are reframed to exactly this size on the GPU.
            modifier = Modifier.fillMaxSize().onSizeChanged { vm.setScreenSize(it.width, it.height) },
            factory = { ctx ->
                PlayerView(ctx).apply {
                    layoutParams = ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
                    )
                    useController = false
                    setShutterBackgroundColor(AndroidColor.BLACK)
                    setKeepContentOnPlayerReset(true)
                }
            },
            update = {
                it.player = player
                it.resizeMode = if (fill) AspectRatioFrameLayout.RESIZE_MODE_ZOOM
                else AspectRatioFrameLayout.RESIZE_MODE_FIT
            },
            onRelease = { it.player = null },
        )

        // Gestures. Unlocked: tap shows/hides controls, double-tap switches fill ↔ fit.
        // Locked: this layer swallows every touch (taps, drags, long presses); only a
        // double-tap unlocks.
        Box(
            Modifier
                .fillMaxSize()
                .pointerInput(locked) {
                    if (locked) {
                        detectTapGestures(
                            onTap = { hint(LOCKED_HINT) },
                            onDoubleTap = { vm.unlock(); hint("Unlocked") },
                        )
                    } else {
                        detectTapGestures(
                            onTap = { controlsVisible = !controlsVisible; poke++ },
                            onDoubleTap = { vm.toggleFill() },
                        )
                    }
                },
        )

        AnimatedVisibility(visible = controlsVisible && !locked, enter = fadeIn(), exit = fadeOut()) {
            Controls(
                vm = vm,
                isPlaying = isPlaying,
                muted = muted,
                onInteract = { poke++ },
                onDragChange = { dragging = it },
                onChange = { controlsVisible = false; onPickVideo() },
                onLock = { controlsVisible = false; vm.lock(); hint(LOCKED_HINT) },
            )
        }

        LockHint(lockHint, lockHintKey)
    }
}

private const val LOCKED_HINT = "Screen locked · double-tap to unlock"

/** Brief, centred pill that confirms lock state; never blocks touches. */
@Composable
private fun LockHint(text: String?, key: Int) {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(key) {
        if (text == null) return@LaunchedEffect
        visible = true
        delay(1600)
        visible = false
    }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        AnimatedVisibility(visible = visible, enter = fadeIn(), exit = fadeOut()) {
            Row(
                Modifier
                    .background(Glass, CircleShape)
                    .border(1.dp, Accent.copy(alpha = .45f), CircleShape)
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Glyph(if (text == "Unlocked") LoopIcons.Unlock else LoopIcons.Lock, Accent, 16)
                Spacer(Modifier.width(8.dp))
                Label(text.orEmpty(), Color.White, 13.sp)
            }
        }
    }
}

@Composable
private fun Controls(
    vm: LoopViewModel,
    isPlaying: Boolean,
    muted: Boolean,
    onInteract: () -> Unit,
    onDragChange: (Boolean) -> Unit,
    onChange: () -> Unit,
    onLock: () -> Unit,
) {
    var position by remember { mutableLongStateOf(vm.player.currentPosition) }
    var duration by remember { mutableLongStateOf(vm.player.duration.coerceAtLeast(0L)) }
    var dragging by remember { mutableStateOf(false) }
    var dragValue by remember { mutableFloatStateOf(0f) }

    // Poll the position only while the controls are on screen.
    LaunchedEffect(Unit) {
        while (true) {
            if (!dragging) position = vm.player.currentPosition
            duration = vm.player.duration.coerceAtLeast(0L)
            delay(250)
        }
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    0f to Color.Black.copy(alpha = .45f), .22f to Color.Transparent,
                    .75f to Color.Transparent, 1f to Color.Black.copy(alpha = .55f),
                ),
            )
            .windowInsetsPadding(WindowInsets.displayCutout)
            .padding(16.dp),
    ) {
        Row(Modifier.align(Alignment.TopStart), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Fab(Modifier, if (muted) LoopIcons.SoundOff else LoopIcons.SoundOn) {
                vm.toggleMute(); onInteract()
            }
            Fab(Modifier, LoopIcons.Lock, onClick = onLock)
        }
        Fab(Modifier.align(Alignment.TopEnd), LoopIcons.Change, label = "Change", onClick = onChange)

        Box(
            Modifier
                .align(Alignment.Center)
                .size(72.dp)
                .shadow(22.dp, CircleShape, ambientColor = Accent, spotColor = Accent)
                .background(Glass, CircleShape)
                .border(1.dp, Accent.copy(alpha = .6f), CircleShape)
                .clickable { vm.togglePlay(); onInteract() },
            contentAlignment = Alignment.Center,
        ) {
            Glyph(if (isPlaying) LoopIcons.Pause else LoopIcons.Play, Color.White, 28)
        }

        Row(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val fraction = when {
                dragging -> dragValue
                duration > 0 -> (position.toFloat() / duration).coerceIn(0f, 1f)
                else -> 0f
            }
            Label(formatTime(if (dragging) (dragValue * duration).toLong() else position), Muted, 12.sp)
            SeekBar(
                fraction = fraction,
                modifier = Modifier.weight(1f),
                onScrub = { dragging = true; dragValue = it; onDragChange(true) },
                onCommit = {
                    val target = (it * duration).toLong()
                    vm.seekTo(target)
                    position = target
                    dragging = false
                    onDragChange(false)
                    onInteract()
                },
            )
            Label(formatTime(duration), Muted, 12.sp)
        }
    }
}

/** Thin neon seek bar: tap to jump, drag to scrub (seeks once, on release). */
@Composable
private fun SeekBar(
    fraction: Float,
    modifier: Modifier,
    onScrub: (Float) -> Unit,
    onCommit: (Float) -> Unit,
) {
    var last by remember { mutableFloatStateOf(0f) }
    val scrub by rememberUpdatedState(onScrub)
    val commit by rememberUpdatedState(onCommit)
    Canvas(
        modifier
            .height(32.dp)
            .pointerInput(Unit) {
                detectTapGestures { commit((it.x / size.width).coerceIn(0f, 1f)) }
            }
            .pointerInput(Unit) {
                detectHorizontalDragGestures(
                    onDragStart = { last = (it.x / size.width).coerceIn(0f, 1f); scrub(last) },
                    onHorizontalDrag = { change, _ ->
                        last = (change.position.x / size.width).coerceIn(0f, 1f); scrub(last)
                    },
                    onDragEnd = { commit(last) },
                    onDragCancel = { commit(last) },
                )
            },
    ) {
        val y = size.height / 2
        val track = 3.dp.toPx()
        val x = size.width * fraction
        drawLine(Color.White.copy(alpha = .2f), Offset(0f, y), Offset(size.width, y), track, StrokeCap.Round)
        drawLine(Accent, Offset(0f, y), Offset(x, y), track, StrokeCap.Round)
        drawCircle(Accent.copy(alpha = .35f), 11.dp.toPx(), Offset(x, y)) // glow
        drawCircle(Accent, 7.dp.toPx(), Offset(x, y))
    }
}

@Composable
private fun Fab(modifier: Modifier, icon: ImageVector, label: String? = null, onClick: () -> Unit) {
    Row(
        modifier
            .height(42.dp)
            .background(Glass, CircleShape)
            .border(1.dp, Accent.copy(alpha = .45f), CircleShape)
            .clickable(onClick = onClick)
            .padding(horizontal = if (label == null) 11.dp else 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Glyph(icon, Color.White, 19)
        if (label != null) {
            Spacer(Modifier.width(8.dp))
            Label(label, Color.White, 13.sp)
        }
    }
}

private fun formatTime(ms: Long): String {
    val s = ms / 1000
    val h = s / 3600
    val m = (s / 60) % 60
    val sec = s % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
}

/* ------------------------------ helpers ------------------------------ */

@Composable
private fun Label(
    text: String,
    color: Color,
    size: TextUnit,
    modifier: Modifier = Modifier,
    weight: FontWeight = FontWeight.Normal,
) = BasicText(
    text, modifier,
    style = TextStyle(color = color, fontSize = size, fontWeight = weight, textAlign = TextAlign.Center),
)

@Composable
private fun Glyph(icon: ImageVector, tint: Color, sizeDp: Int) =
    Image(icon, contentDescription = null, modifier = Modifier.size(sizeDp.dp), colorFilter = ColorFilter.tint(tint))

@Composable
private fun Centered(content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) { content() }
}

/** Short-lived notice, e.g. "not enough storage" while the old video keeps playing. */
@Composable
private fun MessagePill(vm: LoopViewModel) {
    var text by remember { mutableStateOf("") }
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        vm.messages.collect { text = it; visible = true; delay(4000); visible = false }
    }
    Box(
        Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.displayCutout)
            .padding(top = 72.dp, start = 16.dp, end = 16.dp),
    ) {
        AnimatedVisibility(
            visible = visible, enter = fadeIn(), exit = fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter),
        ) {
            Label(
                text, Color(0xFFFECACA), 13.sp,
                modifier = Modifier
                    .background(Glass, RoundedCornerShape(12.dp))
                    .border(1.dp, ErrorText.copy(alpha = .4f), RoundedCornerShape(12.dp))
                    .padding(horizontal = 14.dp, vertical = 10.dp),
            )
        }
    }
}
