package app.loopvideo.data

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

private val Context.dataStore by preferencesDataStore(name = "loop")

class NotEnoughSpaceException(val needed: Long, val available: Long) : IOException("Not enough space")

/**
 * Keeps exactly one video in the app's private storage (filesDir/videos) and remembers its
 * path in DataStore. The copy is independent of the picker URI, so it survives the source
 * being moved or deleted and needs no long-lived storage permission.
 */
class VideoStore(private val context: Context) {

    private val dir = File(context.filesDir, "videos").apply { mkdirs() }

    private object Keys {
        val PATH = stringPreferencesKey("video_path")
        val MUTED = booleanPreferencesKey("muted")
        val FILL = booleanPreferencesKey("fill")
    }

    /** The saved video, or null if none (or if it has gone missing). */
    suspend fun savedVideo(): File? {
        val path = context.dataStore.data.first()[Keys.PATH] ?: return null
        return File(path).takeIf { it.isFile && it.length() > 0 }
    }

    /** Deletes the saved video and forgets it. */
    suspend fun clear() = withContext(Dispatchers.IO) {
        context.dataStore.edit { it.remove(Keys.PATH) }
        dir.listFiles()?.forEach { it.delete() }
    }

    /** Removes half-written copies left behind if the app was killed during an import. */
    suspend fun removeStalePartials() = withContext(Dispatchers.IO) {
        dir.listFiles { f -> f.name.endsWith(PART_SUFFIX) }?.forEach { it.delete() }
    }

    /**
     * Streams [uri] into private storage in 1 MiB chunks: only one buffer is ever in memory,
     * whatever the video's size. Reports progress roughly every 100 ms (total is -1 if the
     * provider doesn't report a size). On success the new file becomes the saved video and
     * every other file is deleted. On failure or cancellation the partial copy is deleted.
     */
    suspend fun import(uri: Uri, onProgress: (copied: Long, total: Long) -> Unit): File =
        withContext(Dispatchers.IO) {
            val resolver = context.contentResolver
            val total = querySize(uri)
            val current = savedVideo()

            if (total > 0) {
                val free = dir.usableSpace
                val reclaimable = current?.length() ?: 0L
                if (total + RESERVE > free + reclaimable) {
                    throw NotEnoughSpaceException(total, (free + reclaimable - RESERVE).coerceAtLeast(0))
                }
                // Not room for both: the old video has to go first.
                if (total + RESERVE > free && current != null) clear()
            }

            val stamp = System.currentTimeMillis()
            val part = File(dir, "import-$stamp$PART_SUFFIX")
            try {
                val input = resolver.openInputStream(uri) ?: throw IOException("Cannot open the selected file")
                input.use { src ->
                    FileOutputStream(part).use { out ->
                        val buffer = ByteArray(1 shl 20)
                        var copied = 0L
                        var lastReport = 0L
                        while (true) {
                            ensureActive() // cancellable mid-copy
                            val n = src.read(buffer)
                            if (n < 0) break
                            out.write(buffer, 0, n)
                            copied += n
                            val now = SystemClock.elapsedRealtime()
                            if (now - lastReport >= 100) {
                                lastReport = now
                                onProgress(copied, total)
                            }
                        }
                        out.fd.sync()
                        onProgress(copied, total)
                    }
                }
                if (part.length() == 0L) throw IOException("The selected file is empty")

                val target = File(dir, "video-$stamp.${extensionOf(uri)}")
                if (!part.renameTo(target)) throw IOException("Could not finalise the copy")
                context.dataStore.edit { it[Keys.PATH] = target.absolutePath }
                dir.listFiles()?.filter { it != target }?.forEach { it.delete() } // drop the old video
                target
            } catch (t: Throwable) {
                part.delete()
                if (t is IOException && t.message?.contains("ENOSPC") == true) {
                    throw NotEnoughSpaceException(total, dir.usableSpace)
                }
                throw t
            }
        }

    suspend fun isMuted() = context.dataStore.data.first()[Keys.MUTED] ?: false
    suspend fun setMuted(value: Boolean) { context.dataStore.edit { it[Keys.MUTED] = value } }
    suspend fun isFill() = context.dataStore.data.first()[Keys.FILL] ?: true // fill the screen by default
    suspend fun setFill(value: Boolean) { context.dataStore.edit { it[Keys.FILL] = value } }

    private fun querySize(uri: Uri): Long {
        val resolver = context.contentResolver
        runCatching {
            resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
                if (c.moveToFirst() && !c.isNull(0)) return c.getLong(0)
            }
        }
        return runCatching {
            resolver.openAssetFileDescriptor(uri, "r")?.use { it.length }
        }.getOrNull() ?: -1L
    }

    private fun extensionOf(uri: Uri): String {
        val fromMime = context.contentResolver.getType(uri)
            ?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
        if (!fromMime.isNullOrBlank()) return fromMime
        val name = runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        }.getOrNull()
        return name?.substringAfterLast('.', "")?.takeIf { it.isNotBlank() && it.length <= 5 } ?: "mp4"
    }

    private companion object {
        const val PART_SUFFIX = ".part"
        const val RESERVE = 50L * 1024 * 1024 // keep some headroom for the system
    }
}
