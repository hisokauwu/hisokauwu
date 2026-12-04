# Asset inventory – supplied archives

Inspected on 2026-12-04. All three ZIPs passed `unzip -t` (no CRC errors). Checksums: `docs/SHA256SUMS.txt`.
The archives themselves were not modified; files were extracted to a scratch folder and copied.

**Identity:** the 3D model is a *generic tractor unit* by vinish.dev (CC BY 4.0). It is **not** an
authentic Scania S 770 V8 and is not presented as one. The archive/folder names (`SCANIA_S770_TEST`,
`S770_0x`) are only working names.

## 1. `S770_01_PROYECTO_MODELO.zip` (2.0 MB, 6 files)

| File | Real content | Notes |
|---|---|---|
| `models/tractor-unit.glb` (4,502,268 B) | glTF 2.0 binary, generator glTF-Transform 4.5.1 | 6 nodes, 6 meshes, 88 primitives, 63 materials, 21 embedded images (JPEG/PNG), 1 sampler, no animations/skins. Extension used: `KHR_materials_clearcoat`. Copyright field: *"Tractor Unit" by vinish.dev, CC BY 4.0*. |
| `project.godot` | Godot 4 project (Mobile renderer) "Truck Asset Preview" | Kept as `source_originals/original_project/project.godot.original` (renamed so Godot does not treat it as a nested project). |
| `Main.tscn`, `scripts/orbit_camera.gd` | Simple preview scene + orbit camera | Kept for reference; the new camera script is based on it. |
| `README_ES.txt`, `documentation/MODEL_AUDIT.txt` | Spanish notes / earlier audit | Kept verbatim. Their statements were re-checked (see below). |

### Model inspection

| Node | Mesh surfaces | Triangles | Notes |
|---|---|---|---|
| `Body` | 54 | 64,148 | Cab, chassis, tanks, fifth wheel, lights, **full interior** (seats, dashboard, screens, pedals, headliner, carpet, belts) and air hoses |
| `Steering_Wheel` | 2 (Chrome, Trim) | 1,588 | Separate node at (0.66, 1.74, 1.57), tilted 32° about X – left-hand-drive cab |
| `Wheel_1_Left/Right` | 8 each | 7,910 each | Front single wheels, centre height 0.52 m, tread radius 0.52 m |
| `Wheel_2_Left/Right` | 8 each | 13,808 each | Rear dual wheels |
| **Total** | **88** | **109,172** | |

* **Scale / orientation:** metres, +Y up, front of the truck faces **+Z**. Bounds ≈ 3.12 (W, incl. mirrors) × 3.69 (H) × 5.98 (L) m – realistic for a 4×2 tractor unit. No correction needed.
* **UVs:** only 14 of the 63 materials have `TEXCOORD_0` (Plastic, Step, Chequer, Mesh, Plate, Trim, Skin, Seat, Seat_Insert, Screens, Tyre, Tread_Steer, Tread_Drive, Sidewall). Paint, glass, chrome, aluminium, steel etc. have **no UVs** – a texture can only be put on them with a triplanar projection.
* **Interior:** present and complete enough for a cabin view (verified in the `Cabin (driver)` and `Steering wheel` screenshots).
* **Embedded textures (21):** plastic, chequer plate, rubber, steer/drive tread, tyre sidewall (with size lettering), grille mesh (alpha), licence plates atlas, trim, leather, perforated leather, dashboard screens + their normal maps. All 256–1024 px. Godot extracts them to `assets/models/tractor-unit_*.jpg/png` on import (derived files; the GLB is unchanged).
* **Import problem found and fixed:** with Godot's default *node type suffixes* the node `Steering_Wheel` was imported as a `VehicleWheel3D` renamed `Steering` (the `_wheel` suffix rule). Disabled in `tractor-unit.glb.import` (`nodes/use_node_type_suffixes=false`).
* No missing dependencies: all images are embedded; no external URIs.

## 2. `S770_02_TEXTURAS.zip` (29 MB, 19 files)

All files open correctly. The top folder is named **`ón`** – it looks like a truncated name (probably from "…camión"); kept as delivered in `source_originals/textures/ón/`.

| Folder | Files | Real content (checked visually + statistics) | Problems |
|---|---|---|---|
| `cuero` (= "leather") | Fabric049 1K: Color, NormalGL (16-bit), Roughness, AmbientOcclusion | **Quilted fabric**, square stitched pattern | **Mislabelled**: it is fabric, not leather. No licence file. |
| `aluminio` | Metal055A 1K: Color, NormalGL (16-bit), Roughness, Metalness | Rough, scratched/brushed aluminium | Normal map practically flat. No licence file. |
| `Metal059A_2K-PNG` | Metal059A 2K: Color (palette PNG), NormalGL (16-bit, 10.9 MB), Roughness, Metalness | Polished metal (roughness ≈ 0.06), almost uniform colour | Normal map practically flat; 2K is far more than needed. No licence file. |
| `glaas` (= "glass") | Fingerprints007 1K JPG: Color, NormalGL, Roughness | **Fingerprint/smudge overlay**, not a glass material | Not a base glass texture; no transparency/opacity map. No licence file. |
| `caucho/…/Textures` | rubber-tire-tread-block-pattern 2K: BaseColor, Normal, ORM, AO | Block tread pattern | BaseColor is a flat dark grey; **the ORM's R (AO) channel is 255 everywhere** – real AO is only in the separate `_AO` map. Normal convention not stated (looks OpenGL / Y+). Source and licence unknown. |

* Names Metal055A / Metal059A / Fabric049 / Fingerprints007 follow ambientCG's naming (ambientCG publishes under CC0), but **no licence or source file was supplied**, so this is unverified.
* No duplicates. Nothing corrupted. Missing: licence files; any paint, glass-base or plastic textures (none were supplied – the GLB's own materials are used for those).

## 3. `S770_03_AUDIO.zip` (14.6 MB, 17 files)

Content was identified by analysis (duration, loudness envelope, spectral centroid, spectrogram, metadata) – a human listening pass on a phone is still recommended.

| File | Format | Dur. | Identified content | Category / use |
|---|---|---|---|---|
| `Idling Truck 02.wav` | PCM 16 st 44.1k | 5.63 s | Steady diesel idle, constant level | engine – **loop** (0.050–5.414 s) |
| `Motor de camión funcionando.wav` | PCM 16 st 44.1k | 7.99 s | Steady running engine, fade-out at end | engine – **loop** (0.301–7.671 s) |
| `Motor V8.wav` | PCM **24** mono 44.1k | 2.00 s | Steady low engine drone, no fades. Metadata title only "Engine" – nothing proves it is a V8, let alone a Scania V8 | engine – **loop** (full) |
| `Engine Start Truck 08.wav` | PCM 16 st 44.1k | 4.00 s | Starter crank + catch, then runs | engine – one-shot (not looped) |
| `Engine Shutdown Truck 07.wav` | PCM 16 st 44.1k | 2.89 s | Engine run-down to stop | engine – one-shot |
| `Motor acelerando.wav` | PCM 16 st 44.1k | 7.52 s | Rev up and down | engine – one-shot |
| `Aceleración de motor diésel.wav` | PCM 16 mono 48k | 22.27 s | Repeated revs. Metadata: BigSoundBank #1147, **CC0**, keywords "iveco, camionnette (van)" → a **van** diesel, not a truck | engine – one-shot / reference |
| `Motor_diesel_funcionando_y_acelerando.ogg` | Vorbis st 48k | 178.6 s | Long diesel running + several revs; **very quiet** (RMS −46 dBFS) | engine – reference, +18 dB playback trim |
| `Turbo Blow Off.mp3` | MP3 128k | 1.27 s | High-frequency pneumatic/turbo blow-off hiss | turbo – one-shot |
| `Air Brake Truck 01.wav` | PCM 16 st | 2.59 s | Two short compressed-air hiss bursts (brake release) | brakes – one-shot |
| `Horn Blast Truck 10.wav` | PCM 16 st | 1.48 s | Harmonic air-horn blast | horn – one-shot |
| `Passing Truck 03.wav` | PCM 16 st | 5.64 s | Pass-by (rises and falls) | environment – one-shot |
| `Gravel Road Truck 09.wav` | PCM 16 st | 8.61 s | Truck rolling on gravel, fades in/out | environment – one-shot (fades: not loop-ready) |
| `Cargo Door Truck 05.wav` | PCM 16 st | 2.95 s | Metallic door impacts | effects |
| `Dump Bed Truck 06.wav` | PCM 16 st | 6.19 s | Hydraulic whine + clunks | effects |
| `Windshield Wiper.mp3` | MP3 128k | 2.40 s | Wiper motor sweeps | effects |
| `download.wav` | PCM 16 st 44.1k | 4.00 s | **Reverse/back-up beeper**: 8 tone pulses at ≈ 2.9 kHz over engine noise. Filename says nothing about the content. | effects |

* `download.wav` and `Engine Start Truck 08.wav` have the same size (705,678 B) and length but **different content** (different hashes and spectra) – not duplicates. No duplicate audio files.
* **No recording is an authentic Scania S 770 V8 recording.** They are generic truck/diesel sounds.
* Licence: only `Aceleración de motor diésel.wav` carries licence metadata (CC0, BigSoundBank). **All other clips have no source or licence information** – must be cleared before any public release.
