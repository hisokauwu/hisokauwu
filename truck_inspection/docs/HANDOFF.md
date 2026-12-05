# HANDOFF – Truck inspection scene (Godot 4, Android)

Status on 2026-12-04. Read this file first in a new session. Everything described here is
committed on branch **`ccr-85171d99-9os5ux`** of `hisokauwu/hisokauwu`:

* `57a2391` – adds the inspection project
* `ab918e5` – adds the real-input test

The working tree was clean at handoff.

---

## 0. Ground rules from the owner (still in force)

1. The 3D model is a **generic tractor unit** by vinish.dev, licensed CC BY 4.0.
   **It is not a Scania S 770 V8.** Do not rename it or present it as one until a properly
   licensed Scania model exists.
2. The audio is **generic truck and diesel sound**. Never call it authentic Scania S 770 audio.
3. Don't invent missing assets, and don't silently replace supplied ones.
4. Never modify the original archives or source files. Derived files must be documented.
5. **Ask before obtaining or adding any external asset.**
6. Preserve licences and attribution.
7. Don't claim something works unless it was tested. Work incrementally and report problems first.
8. No driving simulation yet: this is an inspection scene only.

---

## 1. Where things are

The repository root holds an older, unrelated WIP Godot migration of the game: `scripts/`,
`shaders/` and the Spanish `README.md`. That migration has **no `project.godot`**. Our work does
not touch it, except for a two-line pointer added to the root `README.md`.

The inspection project is self-contained in **`truck_inspection/`**:

```
truck_inspection/
  project.godot                 Mobile renderer, ETC2/ASTC, MSAA 2x, 2048 dir. shadow, no positional shadow atlas, sensor landscape
  .gitignore                    .godot/
  README.md                     how to open, controls, layout
  scenes/inspection.tscn        main scene (see §3)
  scripts/
    inspection_main.gd   (629)  views, UI (built in code), focus logic, --autotest, --inputtest, debug switches
    truck_inspector.gd   (224)  class TruckInspector: material catalogue, Original/Enhanced, highlight, wheels/steering
    material_library.gd  (132)  class MaterialLibrary: enhanced PBR rules (TUNING, SUPPLIED_TEXTURE_MATERIALS, CATEGORY)
    orbit_camera.gd      (133)  class OrbitCamera: orbit/zoom/pan, touch + mouse, eased set_view()
    audio_bank.gd        (165)  class AudioBank: categories, gain trims, engine start→loop→stop state machine
  materials/
    floor_grid.gdshader         neutral floor with a 1 m grid that fades out
    enhanced/*.tres             seat_insert_fabric049, alu_tank_metal055a, chrome_metal059a,
                                tread_drive_rubber_block, glass_clear, glass_dark
    enhanced/highlight_pass.gdshader   additive orange pulse (next_pass) for material inspection
  assets/
    models/tractor-unit.glb     ORIGINAL, byte-identical
    models/tractor-unit_*.jpg|png   21 images Godot extracted from the GLB (derived)
    textures/<set>/             10 derived Android textures (from tools/prepare_textures.py)
    audio/{engine,turbo,brakes,horn,environment,effects}/   17 ORIGINAL sounds, byte-identical, names unchanged
  source_originals/             .gdignore → Godot does not import it
    textures/ón/…               19 supplied textures exactly as delivered (folder names included)
    original_project/…          README_ES.txt, MODEL_AUDIT.txt, Main.tscn, orbit_camera.gd, project.godot.original
  tools/
    prepare_textures.py         originals → assets/textures (resize, 16→8-bit normals, ORM packing)
    configure_imports.py        writes .import settings (texture compression, audio loops, GLB suffix fix)
  docs/
    HANDOFF.md (this file), ASSET_INVENTORY.md, MATERIALS.md, AUDIO.md, TESTING.md, CHANGES.md,
    CREDITS.md, SHA256SUMS.txt, autotest_log.txt, screenshots/*.jpg (24)
```

Size: about 51 MB without `.godot/`. The largest file is a 10.9 MB original normal map in
`source_originals`.

---

## 2. Asset inventory (summary; full detail in ASSET_INVENTORY.md)

All three ZIPs passed `unzip -t`. Nothing is corrupted and there are no duplicates. The checksums
in `docs/SHA256SUMS.txt` prove the copies are identical to the archives.

### Model: `tractor-unit.glb`

* glTF 2.0 binary, generator glTF-Transform 4.5.1, extension `KHR_materials_clearcoat`.
* Nodes, with triangle counts:

  | Node | Triangles |
  |---|---|
  | `Body` | 64,148 (54 surfaces, includes the full cab interior) |
  | `Steering_Wheel` | 1,588 (at (0.66, 1.74, 1.57), tilted 32° about X) |
  | `Wheel_1_Left` / `Wheel_1_Right` (front, single) | 7,910 each |
  | `Wheel_2_Left` / `Wheel_2_Right` (rear, dual) | 13,808 each |
  | **Total** | **109,172 triangles, 88 surfaces, 63 materials, 21 embedded images** |

* Units are metres, +Y is up, and the truck **faces +Z**. **+X is the truck's left.** It is a
  left-hand-drive cab.
* Bounds are 3.12 × 3.69 × 5.98 m. Wheel centre height and tyre radius are both 0.52 m.
* **Only 14 materials have UV0:** Plastic, Step, Chequer, Mesh, Plate, Trim, Skin, Seat,
  Seat_Insert, Screens, Tyre, Tread_Steer, Tread_Drive and Sidewall.
  Paint, glass, chrome, aluminium and steel have **no UVs**.
* Tread UVs: u runs 0..8 around the circumference, v runs 0..1 across the tyre.
* Seat geometry, measured, for driver-side x 0.35–0.9:
  * Backrest: z 0.8–1.1, up to y 2.57.
  * Cushion top: y 1.83 at z 1.1–1.5.
  * Steering wheel: z 1.57.

### Textures (`S770_02`)

The top folder is named `ón`, which looks like a truncated name.

| Folder | Real content | Status |
|---|---|---|
| `cuero` ("leather") | Fabric049, 1K: **quilted fabric, not leather** | **used:** Seat_Insert |
| `aluminio` | Metal055A, 1K: rough aluminium; normal map flat | **used:** Alu, triplanar |
| `Metal059A_2K-PNG` | Polished metal (roughness ≈ 0.06), nearly uniform; normal map flat | **used:** Chrome, triplanar |
| `caucho/…` | Rubber block tread, 2K. The ORM's R channel is blank; real AO is in the separate `_AO` file | **used:** Tread_Drive |
| `glaas` ("glass") | Fingerprints007: **a smudge overlay, not glass** | **not used** |

### Audio (`S770_03`)

17 files, identified by waveform and spectrum analysis. **Nobody has listened to them yet.**

* **engine**
  * Loops:
    * `Idling Truck 02.wav` – loop 0.050–5.414 s
    * `Motor de camión funcionando.wav` – loop 0.301–7.671 s
    * `Motor V8.wav` – loop 0.001–1.946 s; nothing proves it is a V8
  * One-shots:
    * `Engine Start Truck 08.wav`
    * `Engine Shutdown Truck 07.wav`
    * `Motor acelerando.wav`
    * `Aceleración de motor diésel.wav` – an Iveco **van**, CC0
    * `Motor_diesel_funcionando_y_acelerando.ogg` – 178 s, about −46 dBFS, so it gets a +18 dB playback trim
* **turbo:** `Turbo Blow Off.mp3`
* **brakes:** `Air Brake Truck 01.wav`
* **horn:** `Horn Blast Truck 10.wav`
* **environment:** `Passing Truck 03.wav`, `Gravel Road Truck 09.wav` (fades in and out, so it is not loop-ready)
* **effects:** `Cargo Door Truck 05.wav`, `Dump Bed Truck 06.wav`, `Windshield Wiper.mp3`,
  `download.wav` – a **reverse beeper**, about 2.9 kHz.
  `download.wav` has the same size as Engine Start but is not a duplicate.

---

## 3. Completed work and key technical decisions

### Import

* **GLB:** `nodes/use_node_type_suffixes=false`. Without it, Godot turns `Steering_Wheel` into a
  `VehicleWheel3D` named "Steering". Keep this setting whenever the GLB is replaced.
* **Textures** (all 31): `compress/mode=2` (VRAM), mipmaps on, `compress/normal_map=1` for
  `*normal*`, `size_limit=1024`, `detect_3d/compress_to=0`.
  * The originals take 29.4 MB; the derived textures take 1.7 MB.
  * Derived textures pack AO, roughness and metallic into one ORM texture (R/G/B).
* **Audio:** WAV files use QOA compression. Only the three steady engine clips loop (forward).
  * Loop points sit at upward zero crossings with matching slope, before the fade-out.
  * The "steady" criterion: 50 ms RMS stays within 1.5 dB of the clip's median.
  * MP3 and OGG files have `loop=false`.
* **Regenerating the import settings:**
  1. `godot --headless --path . --import`
  2. `python3 tools/configure_imports.py`
  3. `godot --headless --path . --import`

### Materials

* There are two modes:
  * **Original:** the GLB materials untouched.
  * **Enhanced:** the default.
* `MaterialLibrary.enhanced_for()` builds the Enhanced set:
  * It duplicates the original material and applies `TUNING`, or
  * it loads a `.tres` from `SUPPLIED_TEXTURE_MATERIALS`.
* Originals are never mutated. They are applied through `set_surface_override_material`.
* **Paint:** keeps the original colour; metallic 0.35, roughness 0.32, clearcoat 1.0 / 0.08.
* **Glass:** alpha 0.16, roughness 0.03, double-sided. **Glass_Dark:** alpha 0.72.
  The GLB's own glass (alpha 0.44) hid the interior.
* **Rubber:** roughness 0.75–0.92, specular 0.3–0.35. **Plastics:** roughness 0.45–0.7.
  **Seat (leather):** keeps the GLB leather texture, roughness 0.55.
* **Metal ORM `.tres` files** (Alu, Chrome) set `metallic = 1.0`.
  It is unverified whether Godot multiplies the ORM's blue channel by this value; 1.0 is correct
  either way.
* **Uniform scales:**
  * Fabric: `uv1_scale 0.25`
  * Alu: triplanar 1.5
  * Chrome: triplanar 1.0
  * Tread: 1.0
* **Grille `Mesh`** (alpha scissor): Enhanced mode sets **`cull_mode = BACK`**. See §5, error 2.

### Scene (`inspection.tscn`)

* **WorldEnvironment:** procedural grey sky, radiance 64, ambient from sky ×0.9, filmic tonemap.
* **Lights** (orientation set in code):
  * KeyLight: (−52°, 38°), energy 1.6, orthogonal shadow, 22 m range.
  * FillLight: (−25°, −145°), energy 0.45, no shadow.
* **Floor:** 60 m plane with grid, plus a 5.2 m turntable disc. Neither casts shadows.
* **Truck:** Node3D with `TruckInspector` at y = 0.02, instancing the GLB. A UI CanvasLayer
  holds the interface.
* **Camera views** are defined in `_define_views()` as:
  `[target, yaw, pitch, distance, min_d, max_d, min_pitch, max_pitch]`.
  * Yaw 0 means the camera sits on +Z and looks at the truck's front.
  * Cabin (driver): eye (0.62, 2.5, 1.12), yaw π, pitch 0.42, distance 0.06.
  * Steering wheel: yaw π + 0.25, pitch 0.75, distance 0.6.
* **Focus camera** (`focus_material`):
  * If the cab box (−1.1..1.1, 1.2..3.5, 0.25..2.1), grown by 0.12, encloses the material's
    bounds, it frames from a free point inside the cab.
  * Otherwise it frames from outside the truck's box, on the side the part is on. Parts near the
    centre line are seen from the front, or from above and behind if they sit behind the cab.
* **Steering and wheels:**
  * Steering ratio 18:1, maximum ±35°.
  * Positive steer is a left turn: rotation about +Y.
  * The steering wheel rotates about its local Z by −steer × ratio.
  * Positive spin is forward roll: rotation about +X.
* **Input:**
  * Touch events are handled directly.
  * Mouse events with `device == DEVICE_ID_EMULATION` are ignored, so a touch never counts twice.
* **Attribution:** the CC BY credit line is always on screen, bottom left.

---

## 4. Test results (details in TESTING.md, raw log in autotest_log.txt)

The environment was Godot 4.5.1 official, **Mobile renderer**, on Mesa llvmpipe/lavapipe
(software Vulkan) under Xvfb. There was no GPU and no sound card; audio ran on the dummy driver.

| Test | Result |
|---|---|
| Headless import | OK, no import errors |
| Scripts | No parse or runtime errors |
| `-- --autotest --shots=DIR` | DONE: 25 screenshots; 17/17 audio loop flags OK; engine sequence off→starting→running (loop playing)→off |
| `-- --inputtest` | **PASS 6/6**: mouse drag, wheel zoom, single-count touch drag, pinch, UI button click, spin slider |
| Draw calls (3/4 view) | 72 with UI, **14 without UI**. Primitives about 180k, including the shadow pass |
| Video memory | About 79 MB, as reported on the software driver |

The frame rate here (5–15 FPS) is meaningless because rendering ran on the CPU.

The only error in the logs is ALSA "cannot open", expected because the container has no sound card.

**Debug switches** (add after `--`):

* `--only=<view name | material name>`
* `--original`
* `--noshadow`
* `--nomsaa`
* `--near=<m>`

### Testing from a fresh container

1. Get Godot 4.5.1 (it is not installed in the container):
   ```
   curl -sSL -o g.zip https://github.com/godotengine/godot/releases/download/4.5.1-stable/Godot_v4.5.1-stable_linux.x86_64.zip && unzip g.zip
   ```
2. Install the software Vulkan driver:
   ```
   apt-get install -y mesa-vulkan-drivers
   ```
3. Run the tests:
   ```
   xvfb-run -a -s "-screen 0 1280x720x24" ./Godot_v4.5.1-stable_linux.x86_64 --path truck_inspection --rendering-method mobile --resolution 1280x720 res://scenes/inspection.tscn -- --autotest --shots=/abs/dir
   ```
   * The full autotest takes about 10–25 minutes on llvmpipe; run it in the background.
   * The input test takes about 30 s.

---

## 5. Errors encountered (all resolved or documented)

1. **Steering wheel imported as `VehicleWheel3D`** – fixed with the suffix setting (§3).
2. **Mobile renderer froze on llvmpipe in interior views.**
   * Bisected material by material: only the grille `Mesh` triggers it (alpha scissor,
     double-sided, mipmapped), and only when its back faces are in view or are right in front of
     the camera.
   * Forward+ and Compatibility render the same view fine.
   * Most likely a software-driver bug.
   * Fix: Enhanced mode culls the grille's back faces. Screenshots 22 and 23 show no visible change.
   * **Original mode still uses the double-sided grille**; if a phone freezes in that mode, this
     is the cause.
3. **Focus camera ended inside the bumper** – fixed with new placement logic.
4. **Interior cameras started inside the seat** – moved, using the measured seat geometry.
5. **`42_steer_front_axle` screenshot didn't show the steered wheels** because the bumper hides
   them. It was left out of `docs/screenshots`; the code still produces it, so improve the camera
   there or delete it.

---

## 6. Licences

| Asset | Licence | Action |
|---|---|---|
| tractor-unit.glb | CC BY 4.0, vinish.dev (embedded in the GLB, shown in the UI and in CREDITS.md) | Keep the attribution |
| Metal055A, Metal059A, Fabric049, Fingerprints007 | Unverified. The names follow ambientCG, which is CC0, but no licence file was supplied | **Get proof of source** |
| Rubber tread block pattern | Unknown | **Get the licence or replace it** |
| `Aceleración de motor diésel.wav` | CC0, BigSoundBank #1147 (from file metadata) | OK |
| 16 other audio files | **No information** | **Get the licence or replace them before any public release** |

---

## 7. Pending tasks and exact next steps

**Needs the owner (ask; don't act alone):**

1. Supply or confirm the licences for the textures and the 16 audio files listed in §6.
2. Decide whether to source a properly licensed Scania model or audio. That means adding
   external assets, which needs permission first.
3. Listen to the sounds on the phone, especially the loop seams, and confirm the categories.

**Needs a device:**

4. Android export:
   * Install the Android export templates for 4.5.1.
   * Set the SDK, JDK and debug keystore in Editor Settings.
   * Go to Project → Export → Android and export.
   * No `export_presets.cfg` is committed, on purpose: it holds machine-specific paths and keystore data.
   * The README mentions an Infinix GT30 Pro as the target phone.
5. Measure on the phone with Debug → Monitors. Target at least 30 FPS in the 3/4 and cabin views.
   If it falls short, in this order:
   * Lower MSAA.
   * Reduce the shadow map to 1024.
   * Turn off shadows on the fill light (already off) and on the turntable.
   * Use the GLB's auto-generated LODs (on by default).
   * Make the UI panels lighter (the UI costs about 58 draw calls).
6. Check whether the **Original** mode grille freezes on the phone (§5, error 2).

**Development (can start in a fresh session):**

7. Optional: fix or remove the `42_steer_front_axle` autotest shot. Use a low front camera at
   about y 0.6, z 4, pitch about 0.05.
8. Optional: use Fingerprints007 as a subtle triplanar roughness layer on `Glass`, only if the
   owner wants it.
9. Next phase, per the owner: the driving simulation. Reuse:
   * `TruckInspector._update_wheels()` for steering and roll;
   * `AudioBank` for the engine, adding pitch or volume driven by RPM to the steady loop.

   The older WIP game scripts in the repository root (`scripts/truck.gd`, `audio.gd` and others)
   are a separate, unfinished migration. Decide with the owner whether to merge into it or keep
   the projects separate.
10. If the GLB is ever replaced:
    * Rerun `tools/configure_imports.py`.
    * Re-check the UV analysis.
    * The material names used in `material_library.gd` must still exist.

**Never:** rename the model or audio to "Scania S 770"; edit the files in `assets/models`,
`assets/audio` or `source_originals`; or add external assets without asking.

---

## 8. Driving phase (M0–M7, December 2026)

Added on the development branch `ccr-201d76c6-mt7407` (not merged). Full detail in
[`DRIVING.md`](DRIVING.md); log per milestone in [`CHANGES.md`](CHANGES.md).

* **What exists:** `scenes/driving.tscn`, opened from the inspection scene's **Drive** button.
  Custom `RigidBody3D` physics (not `VehicleBody3D`), automatic gearbox with manual +/−, no
  clutch pedal, chase/cabin/wheel cameras, Android touch controls (steering wheel, pedals,
  buttons; multi-touch), HUD, engine audio from the supplied recordings only, procedural test
  track. 30 FPS cap by default.
* **Existing files changed:** only `inspection_main.gd` (Drive button), `project.godot` (Jolt,
  60 Hz physics) and these docs. `truck_inspector.gd`, `audio_bank.gd`, `orbit_camera.gd`,
  the assets and `source_originals` are unchanged. The old project in the repository root was
  not touched.
* **Still a generic truck:** no Scania name, model or sound is used; the vehicle numbers are
  generic. The CC BY credit is shown on screen in both scenes.
* **Interface (after M7):** reference-based control interface with a layout editor, headlights,
  turn signals, hazard, cruise control, hill-hold, pause menu, screenshot (DRIVING.md → Interface).
  Wipers are pending; the fuel gauge is display only.
* **Android:** `export_presets.cfg` has a debug-ready Android preset (arm64-v8a).
* **Tests:** `--drivetest` 57/57, `--viewtest` 71/71, inspection `--inputtest` 6/6 (see TESTING.md).
* **Next steps:**
  1. Export to the Infinix GT30 Pro and check 30 FPS in chase and cabin views, touch feel,
     safe-area layout and heat (fallbacks in DRIVING.md → Performance).
  2. Listen to the engine sound; tune `EngineAudio.idle_ref_rpm` / `running_ref_rpm`.
  3. Tune feel in `VehicleConfig` (inspector on the `Truck` node) after driving on the phone.
  4. Optional, approved for later: gyroscope steering; animated wipers need a model with separate
     wiper parts (owner's permission needed for new assets).
  5. Merging into the default branch needs the owner's approval.

## 9. World phase (December 2026, branch `ccr-1eff2db8-f8t7ff`)

Full detail in [`WORLD.md`](WORLD.md); Spanish session reports in [`informes/`](informes/).

* **Start-up scene:** `scenes/world_drive.tscn` builds a region, then loads the unchanged
  `driving.tscn` into it. Default region **Valle Grande** (5.6 km; tunnels, bridges, viaduct,
  roundabout, village, industrial park, truck stop, mirador hairpins, river, lake, waterfall,
  ~66,000 trees). The first region, Valle Alto, still loads with `-- --region=valle_alto`.
* **Driving files changed:** `truck_vehicle.gd` (rollover fix requested by the owner) and, on
  5 Dec 2026, the touch controls (owner's request: steering sensitivity, steering modes A/B,
  larger wheel / arrows / pedals, progressive sliding pedals): `vehicle_input.gd`,
  `driving_main.gd`, `i18n.gd`, `ui/driving_controls.gd`, `ui/ui_element.gd`, `ui/ui_menu.gd`,
  `ui/ui_pedal.gd`, `ui/ui_steering_wheel.gd`, the two test files, and a new `ui/ui_slider.gd`.
  The owner approved adding them to the CI guard's allowed list
  (`.github/workflows/godot-android-debug.yml`); everything else stays protected.
* **Minimap and full map:** feathered edge; full map from the region data (`world_full_map.gd`).
* **Wheel dust:** `wheel_dust.gd`.
* **Minimap:** circular GPS map at the top right with routing (`world_minimap.gd`,
  `route_planner.gd`).
* **Terrain cache:** `tools/bake_region.gd` writes `data/regions/*_natural.res` (not in git; CI
  bakes it before the tests and the export). Re-bake after changing a region's landscape.
* **Road classes (5 Dec 2026):** the Autopista del Valle is 2+2 lanes (3.65 m) with a 1.2 m median
  and a concrete barrier (open at junctions) and 3 m shoulders; Ruta Central uses `main_road()`
  (the old highway section); access, industrial and roundabout use the wider `secondary()`
  (3.5 m lanes); village, river and mirador roads use `rural()` (the old secondary). Place
  vehicles with `profile.lane_offset(lane, dir)` / `drive_lane(dir)`, never `lane_width * 0.5`.
  No AI traffic yet. Details in WORLD.md, report `informes/2026-12-05_carreteras_ampliadas.md`.
* **Tests:** `--worldtest` 113/113, `--drivetest` 150/150, `--viewtest` 79/79 locally (5 Dec 2026); the CI guard allows the approved control files.
* **Not measured yet:** frame rate, heat and memory on the Infinix GT30 Pro. Use the clock HUD
  (tap it twice) to read FPS, draw calls and triangles on the phone.
