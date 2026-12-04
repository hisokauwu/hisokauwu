# Truck inspection scene (Godot 4, Android / Mobile renderer)

Inspection scene for the supplied **generic tractor unit** model. This is **not** an authentic
Scania S 770 V8 model and is not presented as one: no Scania branding, name or licence is used.
It keeps its original identity ("Tractor Unit" by vinish.dev, CC BY 4.0) until a properly
licensed Scania model is obtained.

**Driving mode:** press **Drive** (bottom right) to drive the same generic truck on a test track
– custom physics, automatic/manual gearbox, chase/cabin/wheel cameras, an Android touch interface
with a layout editor, lights and turn signals, and engine sound from the supplied recordings. See [`docs/DRIVING.md`](docs/DRIVING.md).

![3/4 view](docs/screenshots/50_clean_3-4_front.jpg)

## Open it

1. Install **Godot 4.5** or later (tested only with 4.5.1 stable).
2. Godot Project Manager → **Import** → select `truck_inspection/project.godot`.
3. The first open imports the assets (model, 31 textures, 17 sounds) – wait for it to finish.
4. Press **F5** (Run). The main scene is `scenes/inspection.tscn`.

Android: `export_presets.cfg` has an **Android** preset (arm64-v8a, debug-signable, package
`com.truckinspection.drive`, no keystore paths – those come from *Editor Settings → Export →
Android*). Needs the 4.5.1 export templates, an Android SDK (platform-tools + build-tools with
`apksigner`) and a JDK. Command line:
`godot --headless --path truck_inspection --export-debug Android ../build/android/truck_drive_debug.apk`

## Controls

| Action | Touch | Mouse |
|---|---|---|
| Orbit | 1-finger drag | left drag |
| Zoom | pinch | wheel / *Zoom ± buttons* |
| Pan | 2-finger drag | right or middle drag |

Left panel: camera views (3/4, front, sides, rear, top, **cabin (driver)**, **steering wheel**,
**front wheel**, **rear wheels**). Right panel tabs:

* **Materials** – Original GLB vs Enhanced PBR; pick a material to highlight it (orange pulse),
  read its properties, *Focus camera* on it.
* **Wheels** – steering angle (front wheels + steering wheel, 18:1) and wheel-rolling preview.
* **Audio** – engine start → loop → stop, rev, plus every clip by category.
* **Info** – model statistics, credits, licences.

*Hide UI* (bottom right) for clean views. **Drive** (bottom right) opens the driving mode – its
controls are listed in [`docs/DRIVING.md`](docs/DRIVING.md#controls).

## Folder layout

```
truck_inspection/
  project.godot
  scenes/inspection.tscn          inspection scene (main scene)
  scenes/driving.tscn             driving mode
  scripts/driving/                vehicle physics, drivetrain, cameras, HUD, touch controls, audio, tests
  materials/driving/              ground and road shaders
  scripts/                        inspection_main, truck_inspector, material_library, orbit_camera, audio_bank
  materials/enhanced/             PBR resources using the supplied textures, glass, highlight shader
  materials/floor_grid.gdshader   neutral floor with 1 m grid
  assets/models/tractor-unit.glb  ORIGINAL model (byte-identical) + textures Godot extracted from it
  assets/textures/                derived, Android-sized textures (made by tools/prepare_textures.py)
  assets/audio/<category>/        ORIGINAL audio files (byte-identical), sorted by category
  source_originals/               ORIGINAL textures + original project files (ignored by Godot: .gdignore)
  tools/                          prepare_textures.py, configure_imports.py
  docs/                           inventory, materials, audio, testing, changes, credits, screenshots, SHA256SUMS
```

## Documentation

* [`docs/HANDOFF.md`](docs/HANDOFF.md) – **start here**: state, decisions, tests, next steps
* [`docs/DRIVING.md`](docs/DRIVING.md) – driving mode: controls, architecture, tuning, performance, limits
* [`docs/ASSET_INVENTORY.md`](docs/ASSET_INVENTORY.md) – what is in each archive, real contents, problems found
* [`docs/MATERIALS.md`](docs/MATERIALS.md) – which texture goes where and why, Android memory
* [`docs/AUDIO.md`](docs/AUDIO.md) – audio classification and loop setup
* [`docs/TESTING.md`](docs/TESTING.md) – what was run, results, what is **not** verified
* [`docs/CHANGES.md`](docs/CHANGES.md) – change log
* [`docs/CREDITS.md`](docs/CREDITS.md) – attribution and licence status
