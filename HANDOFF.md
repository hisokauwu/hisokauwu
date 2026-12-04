# HANDOFF – World and road system (phase W1)

Updated 2026-12-04. **Read this file first in the next session.**
The full architecture is in `truck_inspection/docs/WORLD.md`.

## 1. Where the project is

| | |
|---|---|
| Repository | `hisokauwu/hisokauwu` |
| Godot project | `truck_inspection/` (Godot **4.5.1**, Mobile renderer, Jolt physics) |
| Working branch | **`ccr-1eff2db8-f8t7ff`**. It starts from `6dda37d`, the last driving-only commit. |
| Startup scene | `res://scenes/world_drive.tscn` (region "Valle Alto" with the existing truck and controls) |
| Test device | Infinix GT30 Pro, Android 16, 12 GB RAM |
| CI | `.github/workflows/godot-android-debug.yml`. It runs on pushes to this branch and builds `truck_drive_debug-arm64-<sha>` |

### Status
The world phase is implemented and tested in the Linux container:
- `WORLDTEST: PASS (24 checks, 0 failed)`
- `DRIVETEST: PASS (140 checks, 0 failed)`

**Not done yet: measuring performance on the phone.**

## 2. What is protected

- `driving.tscn`, `scripts/driving/*`, the assets and `export_presets.cfg` are **not modified**
  since `6dda37d`. CI checks this: the step "Existing driving game is untouched" fails on any
  modified, renamed or deleted protected file.
  - The only addition there is `scripts/driving/i18n.gd.uid`, which Godot generated.
- `project.godot`: the only change is `run/main_scene`.
- The world wraps the driving scene. It removes `TestTrack` before the scene enters the tree,
  adds the region and moves the truck to the spawn. Physics, steering, the 270° wheel, controls,
  gearbox, language and reverse while rolling are the same code as before.
- The old Kotlin project and the root `scripts/` and `shaders/` folders are **not used**.

## 3. Commits of this phase

| Commit | Content |
|---|---|
| `772d0af` | Road, terrain, vegetation, structures, region framework (untested), first handoff |
| `b42a2d0` | Entry scene `world_drive`; typed-loop fixes; the region builds headless without errors |
| `4df1212` | Screenshot pass |
| `e89b940` | World checks; terrain kept below bridge decks; lamp-post colliders |
| `e238aeb` | Startup scene = world; lighter vegetation; CI runs the world tests |
| later | `docs/WORLD.md`, screenshots in `docs/screenshots/world/`, this handoff |

## 4. Measurements (Linux container, NOT the phone)

- **World build time** (GDScript, single thread):
  - about 2.6 s headless;
  - about 3.6 s under xvfb (vegetation about 1.1 s, natural terrain about 0.6 s).
  - On the phone it will be different: measure it there.
- **Content:**
  - roads 60.6k triangles in 110 chunks;
  - 4 bridges; 6.9 km of guardrail;
  - 22k trees, 8.1k bushes, 19k rocks, 63k grass clumps, 1,653 MultiMeshes;
  - 9 buildings, 207 signs.
- **Per frame, driving-camera views at 1280×720** (software Vulkan under xvfb):
  - draw calls 139–293;
  - primitives about 0.37–0.56 M.
  - Breakdown on the highway view: vegetation 205k, terrain 60k, roads 19k, structures 15k. The
    remaining ~190k is the existing truck model, the UI and the sky, not the world.
- The "30 FPS" in the screenshots is the `--fixed-fps 30` setting under software rendering. **It
  is not a performance measurement.**

## 5. Next steps

1. **On the phone:**
   - Install the CI APK and tap the clock to open the performance readout.
   - Note FPS, worst frame time, draw calls, triangles and RAM in three places: the rest area,
     the forest on the climb, and the long viaduct.
   - Note the loading time.
2. Tuning levers if the phone needs them:
   - `vegetation_builder.gd`: `NEAR_END` (480), `FAR_END` (2000), `GRASS_END` (150) and densities;
   - `world_terrain.gd`: `NEAR_RANGE` (900);
   - the camera far plane (4000, set in `world_drive.gd`);
   - tree shadows (`cast_shadow` in `vegetation_builder.gd`).
3. Visual items to look at:
   - the rest-area buildings are plain boxes;
   - text on the blue/green boards is small;
   - the overview has no sky colour.
4. Later phases, not started (by the owner's rule): traffic AI, cargo, companies, multiplayer.

## 6. Suggested first message for the next session

> Continue from HANDOFF.md on branch `ccr-1eff2db8-f8t7ff`. These are my measurements on the GT30 Pro
> (FPS / frame time / triangles / RAM at the rest area, forest and viaduct, loading time): ...
> Tune performance without changing the driving systems, and keep WORLDTEST and DRIVETEST passing.
