# Loop — native Android video looper

A minimal portrait app in Kotlin + Jetpack Compose that plays one saved video on an endless loop.

- **First launch:** one centered **Import Video** button.
- **Next launches:** the saved video starts immediately, full screen, looping.
- **Horizontal videos fill the vertical screen**: each frame is centre-cropped to the screen's
  shape and upscaled on the GPU with bicubic filtering and adaptive sharpening (see *Enhancement*).
- **Tap** to show the controls (sound, 🔒 lock, play/pause, seek bar, **Change**). They hide after 3 s.
- **Double-tap** switches between *fill* (default: crop + enhance) and *fit* (whole frame).
- **Lock:** tap 🔒 and the screen ignores every touch (taps, drags, Back). **Double-tap** to unlock.
- Status and navigation bars are hidden (immersive mode). Swipe from an edge to peek at them.

## Project layout

```
app/src/main/java/app/loopvideo/
├── MainActivity.kt      immersive window, keep-screen-on, picker, lifecycle pause/resume
├── LoopViewModel.kt     owns the ExoPlayer; state machine Loading → Empty / Importing / Playing
├── data/VideoStore.kt   streams the picked video into filesDir/videos, path saved in DataStore
├── video/ReframeEnhanceEffect.kt   Media3 GL effect: crop-to-screen + upscale + sharpen
└── ui/
    ├── LoopScreen.kt    the Compose UI (import button, progress ring, player and overlay)
    └── Icons.kt         the six icons, drawn from path data
app/src/test/.../VideoStoreTest.kt   Robolectric tests for import, replacement, cancellation and persistence
```

Stack: AGP 9.5 (built-in Kotlin) · Kotlin 2.4 · Gradle 9.9 · compileSdk 37.1 · targetSdk 36 · minSdk 26 ·
Compose (foundation only, no Material) · Media3 ExoPlayer 1.11 · DataStore.

## How it handles a 1-hour (multi-GB) video

| Concern | What the app does |
|---|---|
| Import without freezing | The copy runs on `Dispatchers.IO` in 1 MiB chunks, so only one buffer is ever in RAM. A progress ring shows the percentage and MB copied. The copy can be cancelled, and a cancelled or failed copy deletes its partial file. |
| Survives restarts and lost URIs | The video is copied into `filesDir/videos/`, and its path is kept in DataStore. It doesn't depend on the picker URI, so it still works after the original is moved or deleted. No storage permission is needed. |
| Storage hygiene | After a successful import, every other file is deleted. If the new video only fits once the old one is gone, the old one is removed first. If it can't fit at all, you get a message and the current video keeps playing. Partial copies left by a killed process are removed on the next launch. The video is excluded from cloud backup. |
| Playback memory | ExoPlayer reads the local file progressively, buffering about 50 s ahead, so RAM use is the same for a 3-minute or a 3-hour video. It renders through a `SurfaceView` (`PlayerView`), the most efficient path. |
| Loop | `Player.REPEAT_MODE_ONE`: a gapless restart of the same media item. |
| Screen | `FLAG_KEEP_SCREEN_ON` is set while the video is playing and cleared when it's paused. |
| Bad files | If a file never plays (unsupported codec), it's deleted and you're asked to pick another. A video that has played before gets one automatic retry after an error. |

## Enhancement (horizontal → vertical)

In *fill* mode every frame goes through one GPU pass (`res/raw/enhance_fragment_es2.glsl`):

1. **Reframe:** centre-crop to the exact shape of the screen. A 16:9 video on a 9:20 phone keeps
   its middle quarter, which is then shown about 2.2× larger.
2. **Upscale:** Catmull-Rom bicubic instead of the GPU's default bilinear filtering.
3. **Sharpen:** contrast-adaptive sharpening that is stronger the more the image is enlarged, and
   clamped to each pixel's neighbourhood so it doesn't create halos.

In a test (sharp artwork shrunk to what a 1080p landscape frame holds, then zoomed back up to
1080×2400), this was 1.9 dB closer to the original (PSNR) than a plain zoom. It is a classic
image-processing filter, not a neural network: running an AI super-resolution model on every frame of
a full-screen video in real time is beyond phone GPUs today. If a device's GPU can't run the effects
pipeline, the app rebuilds the player without it and falls back to an ordinary zoom.

## Build and run

Requirements: **Android Studio** (latest stable) or the command-line SDK with **JDK 17+**.

**Android Studio:** *File → Open* the `loop-video-android` folder, let Gradle sync, then press **Run** with a
phone connected (USB debugging on).

**Command line:**
```bash
cd loop-video-android
echo "sdk.dir=$HOME/Android/Sdk" > local.properties     # or export ANDROID_HOME
./gradlew assembleRelease          # small, optimised APK: app/build/outputs/apk/release/app-release.apk (~1.9 MB)
./gradlew installRelease           # install it on the connected phone
./gradlew testDebugUnitTest        # storage tests
```
The release build is signed with the debug key so you can sideload it straight away. Set up your own
signing config before publishing.

## Testing with a large video

1. Get a long video onto the phone, either one you already have or a generated one:
   ```bash
   # ~1 h, 720×1280 portrait, ~1.3 GB
   ffmpeg -f lavfi -i testsrc2=size=720x1280:rate=30 -f lavfi -i sine=frequency=440 \
          -t 3600 -c:v libx264 -preset veryfast -b:v 3M -c:a aac -pix_fmt yuv420p long.mp4
   adb push long.mp4 /sdcard/Download/
   ```
2. Open **Loop**, tap **Import Video**, and pick `long.mp4` from *Downloads*. Watch the progress ring.
3. When it starts playing, check that the UI stays smooth. Memory stays flat in Android Studio's
   *Profiler*, or with `adb shell dumpsys meminfo app.loopvideo`.
4. To check the loop quickly, tap the screen and drag the seek bar to the last few seconds. It should
   restart from 0:00 without a gap.
5. Swipe the app away, reopen it, and the video starts immediately. Delete `long.mp4` from Downloads and
   reopen: it still plays, because it plays the private copy.
6. Import a different video, then check that the old copy is gone:
   `adb shell run-as app.loopvideo ls -l files/videos` (debug build) shows a single file.

## Notes

- Portrait lock: `android:screenOrientation="portrait"`. Since Android 16, large screens
  (tablets, unfolded foldables) may ignore orientation locks. Phones always stay portrait.
- The phone must have a decoder for the video's codec. H.264/H.265 MP4 and VP9 WebM are universal on modern devices.
