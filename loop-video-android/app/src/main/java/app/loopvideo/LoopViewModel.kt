package app.loopvideo

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import app.loopvideo.data.NotEnoughSpaceException
import app.loopvideo.data.VideoStore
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

class LoopViewModel(app: Application) : AndroidViewModel(app) {

    private val store = VideoStore(app)

    /** ExoPlayer reads the local file in small chunks as it plays, so RAM use stays flat for multi-GB videos. */
    val player: ExoPlayer = ExoPlayer.Builder(app)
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
        }

    private val _state = MutableStateFlow<UiState>(UiState.Loading)
    val state: StateFlow<UiState> = _state.asStateFlow()

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying.asStateFlow()

    private val _muted = MutableStateFlow(false)
    val muted: StateFlow<Boolean> = _muted.asStateFlow()

    private val _fill = MutableStateFlow(false)
    val fill: StateFlow<Boolean> = _fill.asStateFlow()

    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 4)
    val messages: SharedFlow<String> = _messages.asSharedFlow()

    private var importJob: Job? = null
    private var readyOnce = false      // has the current file ever played?
    private var recoveredOnce = false  // one automatic retry after a later error
    private var resumeOnStart = false

    init {
        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                _isPlaying.value = isPlaying
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_READY) readyOnce = true
            }

            override fun onPlayerError(error: PlaybackException) = handlePlayerError()
        })

        viewModelScope.launch {
            _muted.value = store.isMuted()
            _fill.value = store.isFill()
            player.volume = if (_muted.value) 0f else 1f
            store.removeStalePartials()
            val saved = store.savedVideo()
            if (saved != null) play(saved) else _state.value = UiState.Empty()
        }
    }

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

    private fun play(file: File) {
        readyOnce = false
        recoveredOnce = false
        player.setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
        player.prepare()
        player.play()
        _state.value = UiState.Playing
    }

    private fun handlePlayerError() {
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
        viewModelScope.launch { store.setFill(f) }
    }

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
