# Loop — video loop PWA

A minimal, vertical (9:16) Progressive Web App that plays one video on an endless loop
and keeps it saved on the device.

- **First launch:** one centered **Import Video** button.
- **Next launches:** the saved video starts at once, full screen, on loop.
- **Tap** to show the controls (sound, play/pause, seek bar, **Change**). They hide after about 3 s.
- **Double-tap** switches between *fit* (whole frame) and *fill* (crop to the screen).

## Files

| File | Purpose |
|---|---|
| `index.html` | All the HTML, CSS and JS |
| `manifest.json` | Install metadata (fullscreen, portrait, icons) |
| `sw.js` | Service worker: caches the app shell so it opens offline |
| `icons/` | App icons (SVG source and PNG renders) |

## How it handles long videos

- **Storage:** the video is streamed in chunks into the browser's **Origin Private File System**
  (OPFS), with a progress ring. Browsers without OPFS writes (older Safari) fall back to
  **IndexedDB**. In both cases the browser keeps the data on disk. The app also asks for
  `navigator.storage.persist()` so the browser doesn't evict it.
- **Memory:** playback uses a `blob:` URL that points at the stored file on disk, so the
  browser reads the video in pieces as it plays. A 1 GB import kept the JS heap at about 10 MB
  in testing. When you change videos, the old source is released and its file deleted.
- **Loop:** native `<video loop playsinline>`, with a fallback restart if a browser ever fires `ended`.
- **Screen stays on** while playing (Wake Lock API, where supported).
- **Autoplay:** if the browser blocks autoplay with sound, the video starts muted and a small
  "Tap for sound" pill appears.

## Run it locally

Service workers need `https://` or `localhost`:

```bash
cd video-loop-pwa
python3 -m http.server 8080
# open http://localhost:8080
```

## Install on a phone

The phone has to load the app over **HTTPS**. Pick one:

- **GitHub Pages / Netlify / Vercel / Cloudflare Pages:** upload this folder as a static site.
  With Netlify Drop, you just drag the folder onto app.netlify.com/drop.
- **Testing from your computer:** run the local server above, then expose it with an HTTPS
  tunnel such as `npx localtunnel --port 8080` or `cloudflared tunnel --url http://localhost:8080`.

Then:

- **Android (Chrome):** open the URL, then ⋮ menu, then **Install app** (or *Add to Home screen*).
- **iPhone (Safari):** open the URL, then Share, then **Add to Home Screen**.
  Open it from the home-screen icon: that copy of the app gets long-lived storage, while
  Safari tabs can have site data cleared after 7 days of non-use.

## Notes

- Storage space depends on the browser's quota (usually a large share of free disk space).
  If the video doesn't fit, the app says so and keeps the previous video.
- The format must be one the phone can play (MP4/H.264 and WebM work almost everywhere;
  HEVC `.mov` only on Apple devices and some Androids).
- iOS may compress a video from the Photos picker before handing it over. To keep the
  original, pick it from the **Files** app instead.
