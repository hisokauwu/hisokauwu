package app.loopvideo

import android.app.Application
import android.net.Uri
import androidx.annotation.OptIn
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import app.loopvideo.data.NotEnoughSpaceException
import app.loopvideo.data.VideoStore
import app.loopvideo.video.ReframeEnhanceEffect
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.io.File

sealed interface UiState {
    data object Loading : UiState
    data class Empty(val error: String? = null) : UiState
    data class Importing(val copied: Long, val total: Long) : UiState
    data object Playing : UiState
}

@OptIn(UnstableApi::class)
class LoopViewModel(app: Application) : AndroidViewModel(app) {

    private val store = VideoStore(app)

    private val listener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            _isPlaying.value = isPlaying
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_READY) readyOnce = true
        }

        override fun onPlayerError(error: PlaybackException) = handlePlayerError(error)
    }

    private val _state = MutableStateFlow<UiState>(UiState.Loading)
    val state: StateFlow<UiState> = _state.asStateFlow()

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying.asStateFlow()

    private val _muted = MutableStateFlow(false)
    val muted: StateFlow<Boolean> = _muted.asStateFlow()

    /** Fill the screen (crop + zoom, horizontal videos become vertical) or fit the whole frame. */
    private val _fill = MutableStateFlow(true)
    val fill: StateFlow<Boolean> = _fill.asStateFlow()

    /** Touch lock: while on, every touch is ignored except a double-tap, which unlocks. */
    private val _locked = MutableStateFlow(false)
    val locked: StateFlow<Boolean> = _locked.asStateFlow()

    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 4)
    val messages: SharedFlow<String> = _messages.asSharedFlow()

    /**
     * The player. It's a flow because it's rebuilt (once) if this device's GPU can't run the
     * enhancement pipeline. ExoPlayer reads the local file in small chunks as it plays, so RAM
     * use stays flat for multi-GB videos.
     */
    private val _player = MutableStateFlow(buildPlayer())
    val playerFlow: StateFlow<ExoPlayer> = _player.asStateFlow()
    val player: ExoPlayer get() = _player.value

    private var importJob: Job? = null
    private var currentFile: File? = null
    private var readyOnce = false      // has the current file ever played?
    private var recoveredOnce = false  // one automatic retry after a later error
    private var resumeOnStart = false

    // GPU reframe/enhance pipeline. Turned off for good if the device can't run it.
    private var enhanceAvailable = true
    private var screenWidth = app.resources.displayMetrics.widthPixels
    private var screenHeight = app.resources.displayMetrics.heightPixels

    init {
        viewModelScope.launch {
            _muted.value = store.isMuted()
            _fill.value = store.isFill()
            player.volume = if (_muted.value) 0f else 1f
            store.removeStalePartials()
            val saved = store.savedVideo()
            if (saved != null) play(saved) else _state.value = UiState.Empty()
        }
    }

    private fun buildPlayer(): ExoPlayer = ExoPlayer.Builder(getApplication())
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                .build(),
            /* handleAudioFocus = */ true,
        )
        .setHandleAudioBecomingNoisy(true) // pause when headphones are unplugged
        .build()
        .apply {
            repeatMode = Player.REPEAT_MODE_ONE // seamless endless loop
            playWhenReady = true
            volume = if (_muted.value) 0f else 1f
            addListener(listener)
        }

    /* ---------------------------- video effects ---------------------------- */

    /** Whether frames go through the GPU reframe + enhance pass right now. */
    val enhancing: Boolean get() = enhanceAvailable && _fill.value

    private fun currentEffects(): List<Effect> =
        if (enhancing) listOf(ReframeEnhanceEffect(screenWidth, screenHeight)) else emptyList()

    private fun applyEffects() {
        if (enhanceAvailable && _state.value == UiState.Playing) player.setVideoEffects(currentEffects())
    }

    /** The real size of the video surface, so frames are produced at exactly that shape. */
    fun setScreenSize(width: Int, height: Int) {
        if (width <= 0 || height <= 0 || (width == screenWidth && height == screenHeight)) return
        screenWidth = width
        screenHeight = height
        if (enhancing) applyEffects()
    }

    /* ---------------------------- import / play ---------------------------- */

    fun import(uri: Uri) {
        if (importJob?.isActive == true) return
        val hadVideo = _state.value == UiState.Playing
        // Release the current file before touching storage.
        player.stop()
        player.clearMediaItems()
        _state.value = UiState.Importing(0, -1)

        importJob = viewModelScope.launch {
            try {
                val file = store.import(uri) { copied, total ->
                    _state.value = UiState.Importing(copied, total)
                }
                play(file)
            } catch (e: CancellationException) {
                throw e
            } catch (e: NotEnoughSpaceException) {
                val msg = "Not enough storage: needs ${formatBytes(e.needed)}, " +
                    "${formatBytes(e.available)} available."
                fallBack(hadVideo, msg)
            } catch (e: Exception) {
                fallBack(hadVideo, "Couldn't import this video.")
            }
        }
    }

    /** After a failed import, go back to the previous video if it is still there. */
    private suspend fun fallBack(hadVideo: Boolean, message: String) {
        val saved = if (hadVideo) store.savedVideo() else null
        if (saved != null) {
            _messages.tryEmit(message)
            play(saved)
        } else {
            _state.value = UiState.Empty(message)
        }
    }

    private fun play(file: File, startPositionMs: Long = 0L) {
        currentFile = file
        readyOnce = false
        recoveredOnce = false
        // Must be set before prepare() to create the effects pipeline; later calls just swap effects.
        if (enhanceAvailable) player.setVideoEffects(currentEffects())
        player.setMediaItem(MediaItem.fromUri(Uri.fromFile(file)), startPositionMs)
        player.prepare()
        player.play()
        _state.value = UiState.Playing
    }

    private fun handlePlayerError(error: PlaybackException) {
        val pipelineFailed = error.errorCode == PlaybackException.ERROR_CODE_VIDEO_FRAME_PROCESSOR_INIT_FAILED ||
            error.errorCode == PlaybackException.ERROR_CODE_VIDEO_FRAME_PROCESSING_FAILED
        if (pipelineFailed && enhanceAvailable) {
            disableEnhancement()
            return
        }
        if (readyOnce && !recoveredOnce) {
            // It played before, so it's a transient problem (e.g. decoder reclaimed): retry once.
            recoveredOnce = true
            player.prepare()
            player.play()
            return
        }
        viewModelScope.launch {
            player.stop()
            player.clearMediaItems()
            if (!readyOnce) {
                // Never played: unsupported format. Don't keep a possibly huge, useless file.
                store.clear()
                _state.value = UiState.Empty("This video format can't be played on this device.")
            } else {
                _state.value = UiState.Empty("Playback failed. Import the video again.")
            }
        }
    }

    /**
     * This GPU can't run the effects pipeline: rebuild a plain player (without a pipeline) and
     * continue where we were. Fill mode then uses the view's ordinary crop-zoom.
     */
    private fun disableEnhancement() {
        enhanceAvailable = false
        val position = player.currentPosition
        val old = player
        _player.value = buildPlayer()
        old.release()
        currentFile?.let { play(it, position) }
        _messages.tryEmit("Enhancement isn't supported on this device. Using standard zoom.")
    }

    /* ------------------------------- controls ------------------------------- */

    fun togglePlay() {
        if (player.isPlaying) player.pause() else {
            if (player.playbackState == Player.STATE_IDLE) player.prepare()
            player.play()
        }
    }

    fun toggleMute() {
        val m = !_muted.value
        _muted.value = m
        player.volume = if (m) 0f else 1f
        viewModelScope.launch { store.setMuted(m) }
    }

    fun toggleFill() {
        val f = !_fill.value
        _fill.value = f
        applyEffects()
        viewModelScope.launch { store.setFill(f) }
    }

    fun lock() { _locked.value = true }
    fun unlock() { _locked.value = false }

    fun seekTo(positionMs: Long) = player.seekTo(positionMs)

    /** Activity went to the background: pause, and remember whether to resume. */
    fun onBackground() {
        resumeOnStart = player.playWhenReady
        player.pause()
    }

    fun onForeground() {
        if (resumeOnStart && _state.value == UiState.Playing) player.play()
    }

    override fun onCleared() {
        player.release()
    }
}

fun formatBytes(bytes: Long): String = when {
    bytes < 0 -> "?"
    bytes >= 1_000_000_000L -> "%.1f GB".format(bytes / 1e9)
    else -> "%d MB".format((bytes / 1e6).toLong())
}
