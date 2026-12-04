package app.loopvideo.data

import android.content.Context
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import kotlin.random.Random

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class VideoStoreTest {

    private val context: Context = ApplicationProvider.getApplicationContext()
    private val videosDir get() = File(context.filesDir, "videos")

    private fun source(name: String, size: Int): Pair<Uri, ByteArray> {
        val bytes = Random(size).nextBytes(size)
        val f = File(context.cacheDir, name).apply { writeBytes(bytes) }
        return Uri.fromFile(f) to bytes
    }

    @Test
    fun importCopiesIntoPrivateStorageAndPersistsAcrossInstances() = runBlocking {
        val (uri, bytes) = source("clip.mp4", 5 * 1024 * 1024 + 123)
        val progress = mutableListOf<Long>()

        val saved = VideoStore(context).import(uri) { copied, _ -> progress += copied }

        assertTrue(saved.path.startsWith(videosDir.path))
        assertArrayEquals(bytes, saved.readBytes())
        assertEquals(bytes.size.toLong(), progress.last())
        // Original can disappear: the private copy is what's played.
        File(uri.path!!).delete()
        // A fresh instance (as after an app restart) finds the same file.
        assertEquals(saved, VideoStore(context).savedVideo())
    }

    @Test
    fun importingANewVideoDeletesTheOldOne() = runBlocking {
        val store = VideoStore(context)
        val first = store.import(source("a.mp4", 300_000).first) { _, _ -> }
        val (uri2, bytes2) = source("b.webm", 400_000)
        val second = store.import(uri2) { _, _ -> }

        assertNotEquals(first, second)
        assertTrue(!first.exists())
        assertArrayEquals(bytes2, second.readBytes())
        assertEquals(listOf(second.name), videosDir.list()!!.toList())
        assertEquals(second, store.savedVideo())
    }

    @Test
    fun cancelledImportLeavesNoPartialFileAndKeepsOldVideo() = runBlocking {
        val store = VideoStore(context)
        val old = store.import(source("old.mp4", 200_000).first) { _, _ -> }

        val (bigUri, _) = source("big.mp4", 64 * 1024 * 1024)
        val job = async {
            try { store.import(bigUri) { _, _ -> } } catch (e: CancellationException) { null }
        }
        while (videosDir.listFiles()!!.none { it.name.endsWith(".part") }) yield()
        job.cancelAndJoin()

        assertTrue(videosDir.listFiles()!!.none { it.name.endsWith(".part") })
        assertEquals(old, store.savedVideo())
    }

    @Test
    fun missingFileIsReportedAsNoVideoAndClearRemovesEverything() = runBlocking {
        val store = VideoStore(context)
        val saved = store.import(source("x.mp4", 10_000).first) { _, _ -> }
        saved.delete()
        assertNull(store.savedVideo())

        val again = store.import(source("y.mp4", 10_000).first) { _, _ -> }
        store.clear()
        assertNull(store.savedVideo())
        assertTrue(!again.exists())
    }

    @Test
    fun stalePartialsFromAKilledImportAreRemoved() = runBlocking {
        videosDir.mkdirs()
        val stale = File(videosDir, "import-1.part").apply { writeText("half") }
        VideoStore(context).removeStalePartials()
        assertTrue(!stale.exists())
    }
}
