# Change log – truck inspection integration (2026-12-04)

New, self-contained Godot 4 project in `truck_inspection/`. The game work-in-progress in the
repository root (`scripts/`, `shaders/`) is untouched.

## 2026-12-21 – The map rebuilt from the owner's second picture
* New reference picture `source_originals/alpine_map/mapa_alpino_v2.png` (the first picture and the
  marked copies are kept). Everything read from it by hand in `tools/alpine_map/picture_v2.py`:
  overlays, water zones, peaks, 6 towns, 14 fuel stations, 4 garages, 6 quarries, 2 dams, about
  70 junctions and 38 roads (A1–A8, main, secondary, rural ways), 5 tunnels.
* Builder: the roads follow the picture's grey asphalt (colour mask), junctions snap onto it;
  network clean-up passes `cross_cut` (a road crossing the main road just before its junction meets
  it there) and `defold` (folds near nodes); tunnel extents only on the stretch holding both
  portals; water zones along the rivers' course.
* Tunnels through the mountains with road on both sides (Westtunnel 14.1 km, Bergtunnel 9.4 km,
  Nordtunnel 2.0 km, Osttunnel 4.7 km, Kurventunnel 4.1 km); every quarry reached by a dirt road
  that ends in its pit; no road ends anywhere else.
* `tools/alpine_map/check_network.py`: the owner's road rules checked on the data.
* Game: save scene id "alpine_map_v2" (an older saved place is not used); world test adapted
  (12 places, 4 garages, 6 quarries, every big lake at its level) and new drives through a tunnel and
  into a quarry; workshop test for 4 garages. The road-surface check tells a ray through an exact
  corner of the collision mesh (four rays 3 cm around it meet the road) from a hole.
* Long tunnels are cut into road pieces at the sector borders (bridges stay whole; portal blocks
  only at the real portals): built as one piece, owned by the sector at its middle, the 14.1 km
  Westtunnel had no road and no walls from its portals to km 5, so a truck entering it fell
  (the Bergtunnel's entrance too). New world check inside every tunnel, every km and at both ends:
  road under the truck and walls beside it once its sectors load (fails without the fix: 42/42 now).
* Junction side: read from the branch's first point at 30, 60, 100 or 150 m that lies over 8 m to
  one side of the main road (only the 150 m point before: the M10 leaves the A1 to the left, curves
  back and was joined on the right, crossing the A1's lanes 0.55 m above them; found by the CI's
  surface check). New world check over every junction of the map, loaded or not: a branch's mouth
  never lies more than 0.35 m above its main road's asphalt.
* Tunnel ceiling lamps in 400 m blocks (each drawn within 900 m of its centre): one block per piece
  left the middle of a 2.5 km piece unlit.
* Dams: built at a real size (data 420 / 520 m, not the picture's 5-6 km symbol width) and in the
  game under the crest road itself, section by section, so the climbing road never runs through
  the wall (a straight, level wall had M9 running up to 8.5 m under its crest). New world check
  "no road runs inside a dam wall"; the landmarks check counts the wall's height above the ground.
* Junction fillets search the main road near the branch only (`RoadPath.nearest_near`): 5.7 s to
  0.1 s on PC. Roadside-row pines keep off the water's edge.

## 2026-12-19 – Road network, water and bridges from the owner's drawings
* Three marked copies of the map picture (`source_originals/alpine_map/marcas_*.jpg`) read by
  `tools/alpine_map/drawing.py`: red = paved roads, green = dirt roads, blue = water, yellow =
  bridges and elevated roads. 66 roads, about 666 km. See `ALPINE_MAP.md`.
* New road type "dirt" (profile, `materials/world/dirt_road.gdshader`, minimap and full-map colour).
* Raised crossings (`overpasses`): in the yellow zones and wherever a highway crosses a road;
  `world_region.gd` lifts the upper road 8 m above the ground there.
* No tunnels now (none drawn); fuel_01 and fuel_02 left out (no drawn road near them).
* Junction nodes placed off the drawing's meeting point moved to where the roads part
  (`relocate_tips`, 17 nodes; `detach_parallel` for 3 more): no road runs inside another, no
  highway U-turn at a node.
* Workshops: a drivable strip under each door threshold (a wheel ray on the seam of the yard's and
  the floor's boxes lost the ground for a tick).
* Curve test: the rear-wheel slip is not counted once the truck has overturned off the road.
* Workshop access junctions kept 250 m from map junctions; spawn on a straight, level highway.
* Tests: world test adapted (dirt roads, dead ends only at construction zones, bridges over water,
  drive tests to Edelbach and Matterfeld).

## 2026-12-17 b – Swiss Alpine Map replaces the Swiss Alps map
* New world from the owner's picture "Swiss Alpine Map – Truck Simulator"
  (`source_originals/alpine_map/`): 70 × 60 km, built by `tools/alpine_map/build_alpine_map.py` into
  `data/alpine_map/` (roads traced on the picture, 6 towns, 13 fuel stations, 8 garages, 5
  construction zones, 2 dams, 4 tunnels, 2 lakes and their rivers). See `ALPINE_MAP.md`.
* Old map removed: `data/swiss_map/`, `tools/swiss_map/`, `docs/swiss_map/` (its reference images
  stay in `source_originals/swiss_map/`).
* Pines only (`VegLibrary.PINES_ONLY`), without the dense pine woods' extra draws.
* A working workshop at every garage (`WorkshopSite` / `WorkshopBuilder` / `WorkshopBay` for many
  sites); fuel stations at the picture's symbols; construction zones (`ConstructionSites`); two dams.
* The save keeps the truck's place under "alpine_map" (an old map place is not used).
* Tests adapted: world test (new map facts, pines only, construction zones, dams), workshop test
  (every garage). CI: the APK content check names the new data files.

## 2026-12-17 – Mercedes 6x4 tractor replaces the Scania as the driving truck
* `assets/models/mercedes_actros/` from the supplied "Mercedes Truck" (3dexport, licence not
  verified, see `CREDITS.md`), original kept in `source_originals/mercedes_truck/`;
  `tools/mercedes/build_mercedes.py` (6 wheel nodes, cab inside split, transparent glass, metallic chrome).
* `MercedesModel` (extends TruckModel, the protected `truck_model.gd` unchanged): fit, Scania cab
  interior inside, lamps. Three-axle physics in `truck_vehicle.gd` / `vehicle_config.gd` (tandem
  compliance and load sharing); the Scania models keep the exact old 4x2 geometry.
* Drawing cost: mesh simplified to 2 mm (360 246 of 534 644 triangles), parts behind the cab not
  drawn in the cab camera, shadow from coarse shadow-only copies.
* Workshop looks for the Mercedes (`truck_looks.gd`), empty categories hidden (`garage_ui.gd`).
* Tests updated: drive test (6x4 references, tandem-middle rear slip, Mercedes model checks, ASR
  flat-ground filter), physics F (rear slip at the tandem middle, 90 km/h upper bound = tyre grip),
  garage test and save test (Mercedes looks), view test (cab views also for the Mercedes).

## 2026-12-06 b – Vegetation flicker, distances, streaming; median barrier openings
* Vegetation: dithered cross-fade between levels (`veg_dither.gdshaderinc`), longer bands (pines
  90 / 260 m, leafy 22 / 90 m, pictures to 2.4 km dissolving out before the sector loading edge),
  dissolving instead of popping thin-out of far pictures, crown lighting of tree leaves (models and
  pictures the same colour), mip-aware leaf alpha, mirrored / varied pictures, 4 quadrant
  MultiMeshes per species and level (culled behind the camera), ring cutting on a worker thread,
  sectors loaded further ahead in the direction of travel.
* Median barrier: U-turn crossovers on long highway stretches (straight, flat, away from bridges and
  tunnels), sloped barrier ends at every opening; no barrier on non-highway roads (unchanged).
* Tests: `test_median_barrier`, `test_vegetation_lod`; `--medianshots=<dir>`.

## 2026-12-06 – Master map: buildings removed, vegetation from the user's models
* Removed every building of the master map (city, towns, farms, airport buildings), the three
  building packs, `building_models.gd`, `building_kit.gd`, `building_set.gd`, `facade.gdshader`
  and `tools/building_showcase.*`. Kept: town streets, access roads, all roads, bridges, tunnels,
  water, terrain and the airport's runway, aprons, markings, lights, aircraft and car parks.
* `assets/models/vegetation/`: the three supplied packs (CC BY 4.0, credits in `docs/CREDITS.md`).
* `tools/build_vegetation.gd` → `data/vegetation/`: 16 species, lighter copies, far pictures.
* `veg_library.gd`, `veg_sector.gd`, `master_vegetation.gd`, foliage / impostor shaders: pine,
  leafy and mixed forests, riverside, parks, roadside hedgerows, open land, grass near the truck;
  MultiMesh per species and level, distance bands in the shaders, streamed with the sectors.
* `town_layout.gd` replaces `building_set.gd` (streets and access roads only).
* Tests: no buildings, streets and access kept, vegetation (models, variety, regions, clearances,
  junction sight lines, trunk collision, cost); `--vegshots=<dir>` screenshots.

## 2026-12-05 – Master map: buildings from the user's models, access roads, complete airport
* `assets/models/buildings/`: the three supplied packs (CC BY 4.0, byte-identical, credits in
  `docs/CREDITS.md`); textures imported with VRAM compression.
* The models are the main source of the city's buildings (towers, brick building, brick block), with
  scale, turn and tint variation; the other types (houses, farms, warehouses, shops, offices, blocks)
  come from `BuildingKit` with realistic palettes per type; pavements in the city; denser centres.
* Town streets: a 128 m grid of 7 m streets in the urban zones (stops at the map roads, visual only).
* Access roads: buildings joined to the roads or the town streets (draped asphalt strips, visual only).
* Complete airport (`master_airport.gd`) and its landside road from the end of S9.
* Facade shader: fine patterns fade with distance (no moiré).
* Tests: buildings (models, types, nothing on roads/areas, trees, collision, access roads), airport
  (parts, aircraft, cars, landside road) and a drive on the landside road.
* Not done (next phase, after review): road edge lines (A) and median barrier openings (B).

## 2026-12-05 – Scania cab textures V2
* V2 interior atlas on the 11 interior parts only (exterior keeps the original atlas); original files
  unchanged (MD5 checked by the tests); `VehicleConfig.cabin_textures` switches back to "original".
* New dashboard panels: instrument cluster (live needles, speed, gear; seen through the top opening of
  the steering wheel), GPS screen shell (on the model's baked screen), control panel (below it). The two
  screens are unshaded (backlit look); an emissive version washed them out and was dropped.
* Steering wheel: pivot fixed (was ~5 cm below the rim centre), ratio 18 → 20:1, smoothing, column tilt 7°.
* Cabin camera on the steering column, 0.80 m above the seat surface.
* Problem found and fixed: panel images referenced from the glTF hung the first frame on the Mobile
  renderer (worker-thread deadlock); the game now puts them on at run time.
* Not done: GPS map, button functions, cluster warning lamps/gauges, mirror reflections, device test.

## Added (original files, unchanged)
* `assets/models/tractor-unit.glb` – byte-identical to the archive.
* `assets/audio/<category>/…` – the 17 audio files, byte-identical, sorted into engine / turbo /
  brakes / horn / environment / effects. Filenames kept as delivered.
* `source_originals/textures/ón/…` – the 19 supplied textures exactly as delivered (folder names
  included). `.gdignore` keeps Godot from importing the 29 MB of originals.
* `source_originals/original_project/…` – README_ES.txt, MODEL_AUDIT.txt, Main.tscn,
  orbit_camera.gd and project.godot (renamed `project.godot.original`) from archive 01.
* `docs/SHA256SUMS.txt` – checksums proving the copies are identical.

## Added (derived / new)
* `assets/textures/…` – 10 Android-sized textures generated by `tools/prepare_textures.py`
  (resize, 16→8-bit normals, AO/roughness/metal packed into ORM).
* `assets/models/tractor-unit_*.jpg|png` – the GLB's 21 embedded images, extracted by Godot's
  importer so they can be VRAM-compressed (the GLB is not modified).
* `*.import` – import settings written by `tools/configure_imports.py`:
  VRAM compression + mipmaps + normal-map flag for all textures; loop points for the three steady
  engine clips; one-shot for the rest; QOA compression for WAV.
* `project.godot` – Mobile renderer, ETC2/ASTC, MSAA 2×, 2048 directional shadow map,
  no positional shadow atlas, landscape (sensor).
* `scenes/inspection.tscn` – neutral environment (procedural grey sky for reflections, ambient from
  sky, filmic tonemap), key light with one orthogonal shadow (22 m range) + unshadowed fill light,
  floor with 1 m grid and turntable disc, the truck, orbit camera rig, audio bank, UI layer.
* `scripts/` – `inspection_main.gd` (views, UI, autotest), `truck_inspector.gd` (material catalogue,
  Original/Enhanced switching, highlight, wheels/steering preview), `material_library.gd`
  (enhanced PBR set), `orbit_camera.gd` (touch + mouse orbit/zoom/pan; rewrite of the delivered
  script), `audio_bank.gd` (categories, engine start→loop→stop state machine).
* `materials/enhanced/*.tres` – Seat_Insert (Fabric049), Alu (Metal055A triplanar), Chrome
  (Metal059A triplanar), Tread_Drive (rubber block), clear and dark glass; `highlight_pass.gdshader`.
* `materials/floor_grid.gdshader`.

## Problems found and fixed
1. **Steering wheel imported as the wrong node type** – Godot's node-type suffix rule turned
   `Steering_Wheel` into a `VehicleWheel3D` named `Steering`. Fixed with
   `nodes/use_node_type_suffixes=false` on the GLB import.
2. **Interior views hung the Mobile renderer on Mesa's software Vulkan driver** – traced to the
   GLB's grille material `Mesh` (alpha scissor + double-sided + mipmaps) when its back faces are in
   view. Enhanced mode culls the grille's back faces (never visible from outside; verified
   identical in `22_grille_original` vs `23_grille_enhanced`), which also halves its overdraw.
   Original mode keeps the GLB setting. See `docs/TESTING.md`.
3. **"Focus camera" could put the camera inside the bodywork** – focus now frames cab-interior
   parts from a free point inside the cab and all other parts from outside the truck's bounds.
4. **Interior camera positions** – first placed inside the seat backrest; moved after measuring
   the seat geometry from the GLB.
5. **Mislabelled / unusable supplied data**, documented rather than "fixed": `cuero` contains
   fabric, `glaas` contains a fingerprint overlay, the rubber ORM has an empty AO channel (rebuilt
   from the separate AO map), `download.wav` is a reverse beeper, the `.ogg` is ≈ 30 dB quieter
   than the rest (playback trim), `Aceleración de motor diésel.wav` is a van engine.

## Not done (needs a decision or a device)
* Driving simulation (out of scope for this step).
* Licences for 2 texture sets and 16 sounds are missing – see `docs/CREDITS.md`.
* No authentic Scania S 770 model or audio was sourced (would require external, licensed assets –
  ask first).
* Performance on a real Android phone not measured (no device here).

---

# Driving phase (started 2026-12-04, branch `ccr-201d76c6-mt7407`)

## M0 – baseline
* Re-ran the inspection tests on Godot 4.5.1 + llvmpipe: headless import clean, `--inputtest`
  PASS 6/6, `--autotest` DONE (25 screenshots, 17/17 audio loop flags OK). Only error: ALSA (no
  sound card in the container).
* Added `docs/.gdignore`: the import step was creating `.import` files for the documentation
  screenshots, which would also have shipped ~2 MB of screenshots inside the Android build.

## M1 – driving scene, ground, body and suspension
* New `scenes/driving.tscn` + `scripts/driving/`: `driving_main.gd` (scene controller),
  `truck_vehicle.gd` (RigidBody3D, custom ray-cast suspension, anti-roll bars), `truck_wheel.gd`,
  `vehicle_config.gd` (all tuning, generic values), `test_track.gd` (ground, test road, 8 % hill,
  speed bumps, cone slalom, skid-pad ring – all built from primitives, no external assets),
  `drive_test.gd` (`--drivetest`).
* New shaders `materials/driving/ground.gdshader`, `road.gdshader` (no textures).
* The GLB is reused unchanged inside the truck body, with `TruckInspector` for the materials.
  Wheel positions come from the GLB's wheel nodes (front z 0.95, rear z −2.65, track 2.19 m).
* `project.godot`: Jolt Physics, 60 Hz physics, max 4 physics steps per frame. Physics
  interpolation is switched on only while the driving scene is open.
* `inspection_main.gd`: one addition – a **Drive** button (bottom right) that opens the driving scene.
* Fixed during testing: physics interpolation was enabled after the track was built, so the
  track was drawn at the origin. It is now enabled in `_enter_tree()`.
* Tests: `--drivetest` 6/6 (rest, ride height, level, no drift, 0.5 m drop settles without
  bottoming); Drive button opens the scene; inspection `--inputtest` still 6/6.

## M2 – tyres, steering, wheel rotation
* Tyre model in `truck_vehicle.gd`: longitudinal forces from a small sequential-impulse solve
  (brake ↔ wheel ↔ ground; stable at standstill and when a wheel locks), lateral forces from a
  simplified Pacejka curve capped by the force that cancels the sideways speed (no low-speed
  jitter), friction circle, rolling resistance, aerodynamic drag. Twin rear tyres get ×1.15 grip.
* Steering: rate-limited (40°/s at the road wheels), Ackermann geometry, and full input limited by
  speed to the angle that gives 0.6 g – a full-lock swipe at 80 km/h no longer spins the truck.
* Wheels roll at their own speed (visible wheelspin/locking), move with the suspension and steer;
  the steering wheel turns at 18:1 (same convention as `TruckInspector`).
* Fixed during testing: Godot's default damping (0.1/s) acted as a brake (1.2 m/s² coast-down);
  the truck now uses no engine damping.
* Tests: `--drivetest` 21/21 – coast straight 73 m with 0.000° drift, coast-down 0.145 m/s²,
  wheel speed = ground speed, full lock 35° (Ackermann 41.7° / 30.0°), steering wheel 18:1, turn
  radius within 3 % of geometry, 80 km/h full-input lane change (max roll 1.1°, recovers), speed bumps.

## M3 – engine, transmission, acceleration, braking
* New `scripts/driving/truck_drivetrain.gd`: generic diesel torque curve (peak 2,500 N·m
  1,000–1,400 rpm, governor 2,100 rpm), idle governor, engine braking, starter (1.1 s cranking),
  automatic clutch (launch slip, creep at idle in D, opens when braking near idle so the engine
  never stalls), 12-speed gearbox + reverse, final drive 2.85, 0.45 s shifts with rev matching.
  Automatic mode (throttle-dependent shift points, no hunting) and manual mode (+/−; pressing
  +/− switches to manual; over-revving downshifts are refused). Selector P/R/N/D; R/D/P are
  refused while rolling the other way. Speed limiter 90 km/h, reverse 12 km/h.
* Brakes: air-brake pressure lag (0.18 s), front/rear torques, ABS per wheel, parking brake on the
  rear axle (on by default when the scene opens).
* Tyre solver rewritten (found in testing): the per-wheel solve converged too slowly and only held
  each wheel's share of the mass – a parked truck crept down the 8 % hill at 0.13 m/s. Tyres are
  now solved together for the whole body (sequential impulses with the true effective mass at
  each contact, exact brake-hold/brake-slip case per wheel).
* Tests: `--drivetest` 43/43 – parking and service brake hold on 8 % (≤ 0.014 m), creep 2.9 km/h,
  stop with engine idling, 0–50 km/h 7.4 s, upshifts 2→11 in order, limiter 89.2 km/h, braking
  50→0 in 14.5 m straight with no locked wheels, reverse 11.1 km/h, hill start without roll-back,
  manual +/−, no drive with engine off, start → idle.

## M4 – cameras
* New `scripts/driving/driving_camera.gd` (replaces the temporary M1 camera):
  * **Chase** – follows behind on a lagging boom, never below road level near the truck,
    pinch / mouse-wheel zoom 6–22 m.
  * **Cabin** – driver's eye (0.62, 2.45, 1.10) in truck coordinates, FOV 80°, looking 19° down so
    the road, dashboard and steering wheel are all in view; a few cm of head sway from acceleration.
  * **Wheel** – low view by the front-left wheel.
  * One-finger / mouse drag looks around (cabin ±110°), the view eases back 1.5 s after release.
    Uses the truck's interpolated transform (smooth at any frame rate).
* New `scripts/driving/drive_view_test.gd` (`--viewtest --shots=DIR`, needs a display).
* Tuned during testing: the first cabin eye (taken from the inspection view) showed no dashboard
  or steering wheel when looking at the road; three settings were rendered and compared.
* Tests: `--viewtest` 7/7 (chase stays behind after a 90° turn, touch-drag look + ease back, cabin
  eye inside the cab and looking forward, camera cycling); `--drivetest` still 43/43.
  Draw calls on llvmpipe: chase 17–25, cabin 7–9, wheel 26.

## M5 – Android touch controls, keyboard, HUD
* New multi-touch widgets in `scripts/driving/ui/`: `touch_steering_wheel.gd` (turn it like a
  real wheel, ±450° = full lock, springs back), `touch_pedal.gd` (GAS / BRAKE, the higher the
  finger the harder, slide to modulate), `touch_button.gd`, and `touch_controls.gd` (layout:
  wheel, ENGINE, PARK, HORN on the left; pedals, P/R/N/D, +/−, AUTO/MAN on the right; CAMERA and
  INSPECT top right). Godot's Button only reacts to the first finger, so every control handles
  all touch indices itself – steer, accelerate and shift at the same time.
* `scripts/driving/vehicle_input.gd`: touch + keyboard → vehicle inputs and actions; drive-away
  assist (GAS in D/R releases the parking brake); messages for refused actions. Keyboard actions
  are registered at run time (no change to `project.godot`).
* `scripts/driving/driving_hud.gd`: speed, gear (shows shifts), AUTO/MANUAL, rpm bar with green
  band, lamps (PARK, ENGINE OFF, STARTING, ABS, LIMIT), camera name, FPS, messages; one `_draw`,
  refreshed at 10 Hz. The CC BY credit stays on screen (bottom centre).
* Fixed during testing: the controls' container had zero size (anchors set after entering the
  tree), so every right/bottom-anchored control was off screen – the input checks still passed
  because simulated touches can land off screen. Added on-screen and no-overlap checks.
* Tests: `--viewtest` 25/25 (adds: all 15 controls on screen and not overlapping, ENGINE, D,
  three fingers at once – wheel + GAS + "+", wheel springs back, AUTO/MAN, BRAKE, empty-screen
  drag moves only the camera, CAMERA, PARK, keyboard, INSPECT returns to the inspection scene with
  physics interpolation off); `--drivetest` 43/43.

## M6 – engine audio (existing sounds only)
* New `scripts/driving/engine_audio.gd`. Uses only the supplied recordings, through AudioBank's
  file list and gain trims (`audio_bank.gd` unchanged); none is an authentic Scania S 770 V8 sound.
  * START plays `Engine Start Truck 08.wav`; the steady loops fade in as it ends.
  * `Idling Truck 02.wav` and `Motor de camión funcionando.wav` are cross-faded by rpm
    (750–1150 rpm) and pitched by rpm; the running loop gets ±4 dB with load; −4 dB in the cabin.
  * STOP plays `Engine Shutdown Truck 07.wav` and fades the loops out.
  * Turbo blow-off when the load drops after > 1 s of high load above 1,300 rpm (lift-off or
    upshift); air brake when the parking brake is applied/released; horn; reverse beeper
    (`download.wav`) repeating while in R.
  * The recordings' own engine speeds are unknown: the reference rpm (idle 600, running 1,100)
    are assumptions, exported for tuning on the phone.
* Starter time shortened to 0.45 s: waveform analysis of the start recording shows cranking for
  ~0.4 s, then the engine fires.
* Problems found and fixed while testing M6:
  * A full-throttle launch reached 2,400 rpm (governor 2,100): the unladen tractor's light rear
    wheels spun up through a fully engaged slipping clutch (3,500 N·m), and the clutch then
    "locked" at the spinning-wheel speed. Fixes: **ASR** (anti-slip regulation: engine torque cut
    while a driven wheel spins; HUD lamp "ASR"); a **launch controller** for the automatic clutch
    (engages as the engine passes a launch speed, 1,200 rpm at full throttle); the clutch only
    locks when engine and gearbox speeds match; and the slipping clutch is now a torque-limited
    link solved together with the tyres (an explicit clutch torque on a light wheel overshot and
    oscillated – the 8 % hill start rolled back 12 m in one intermediate version).
  * The tests quit while sounds were still playing ("resources still in use at exit");
    `EngineAudio` now stops its players when it leaves the tree.
* Tests: `--drivetest` 56/56 (adds 12 audio checks + ASR / launch rpm), `--viewtest` 27/27 (adds
  the real-time beeper repeat), inspection `--inputtest` 6/6.

## M7 – Android polish, performance, documentation
* Frame rate capped at 30 FPS in the driving scene (stable target for the phone; physics stays
  60 Hz with interpolation). A **30 FPS / 60 FPS** button toggles the cap; the inspection scene's
  setting is restored when leaving.
* Android **back** button returns to the inspection scene (`quit_on_go_back` off while driving,
  restored afterwards).
* Touch controls keep clear of the display cut-out / rounded corners (safe-area margins).
* `--drivetest` measures the vehicle script cost: ≈ 0.13 ms per physics tick on the desktop CPU.
* New `docs/DRIVING.md`; README, TESTING and HANDOFF (§8) updated; driving screenshots
  `docs/screenshots/60…64_driving_*.jpg`.
* Tests: `--drivetest` 57/57, `--viewtest` 30/30, inspection `--inputtest` 6/6.

## Android debug build
* Added `export_presets.cfg` (preset "Android": arm64-v8a, immersive, landscape from the project
  setting, docs/tools/source_originals excluded, no keystore data stored). Exported a debug APK
  (≈ 41 MB) with Godot 4.5.1; signature (v2+v3) and manifest verified with apksigner/aapt.
  Not installed on a device from here (no device/emulator in the build container).

## Driving interface (reference-based controls)
* New on-screen interface built from individual vector-drawn controls in a neutral black / dark
  grey / silver / white style, laid out after the owner's reference image (`scripts/driving/ui/`):
  pause, camera, screenshot; collapsible left panel (horn, headlights, turn signals, hazard);
  steering wheel with ◀ ▶ buttons and a steering-mode switch; reset truck (with confirmation),
  wipers (marked pending), seatbelt, menu; gear selector with auto/manual cell, + / −, cruise
  control, hill-hold, parking brake, engine start/stop; brake and accelerator pedals; instrument
  cluster (rev counter, speedometer, speed, gear, turn lamps, warning-lamp / info / trip pages,
  fuel gauge – display only). Replaces `touch_controls/touch_button/touch_pedal/
  touch_steering_wheel.gd` and `driving_hud.gd`.
* Layout editor (menu → EDIT CONTROL LAYOUT): move and resize every control (drag, corner handle,
  pinch, − / +), reset one / all, save per screen shape in `user://controls_layout.cfg`.
  Anchored, shorter-side-scaled layout with safe-area margins.
* Pause / menu pause the whole scene (vehicle physics, audio, input). Android back / Esc opens and
  closes the menu; "Back to inspection" moved into the menu.
* New `truck_lights.gd`: headlights (two shadowless spot lights, glowing lamp lenses, tail lamps),
  turn signals and hazard blinking on the truck and the dashboard, self-cancelling signals.
* New `driver_assists.gd`: cruise control and hill-hold, on the input side only – physics,
  drivetrain, cameras and audio code unchanged.
* Performance: every control's shapes are one cached triangle batch (`ui_geom.gd`): the interface
  costs ≈ 40 draw calls (≈ 290 in the first version of this interface).
* Tests: `--viewtest` 71/71 (rewritten for the new interface), `--drivetest` 57/57, inspection
  `--inputtest` 6/6. Screenshots `docs/screenshots/70…76_ui_*.jpg`.

## Fixes: dashboard size, tyre grip, camera direction
* Instrument cluster default size 510 × 122 → 383 × 98 (width −25 %, height −20 %), same bottom
  edge, still centred. The drawing keeps its proportions (scaled by the smaller factor, centred).
  A layout already saved with the layout editor keeps its own size: RESET ALL restores the new one.
* Excessive sliding fixed. Cause: in the tyre solver a tyre at its drive or brake limit got
  **no** side force at all, so the light rear axle of the unladen tractor swung out when braking or
  accelerating in a turn (braking at 50 km/h in a turn spun the truck: 79° rear slip angle).
  * Combined grip: each tyre keeps its side force of the last tick, up to `lateral_reserve`
    (0.6) of its grip, out of reach of the drive/brake force (new setting in `VehicleConfig`).
  * ABS: releases fully when needed (it stopped at 30 % brake pressure, too much for a lightly
    loaded rear wheel) and caps each wheel's brake torque at what its tyre can transmit.
  * Measured: brake in a 50 km/h turn 79° → 3.5° rear slip angle; full throttle at full lock
    11° → 4.4°; 40 km/h full lock 2.2°; braking distance 50→0 unchanged (14.6 m).
* Vertical camera drag was inverted in the chase view (finger up swung the camera overhead and the
  view tilted down). Now finger up = look up in chase, cabin and wheel views.
* New checks: `--drivetest` grip (5) and wheels (3: all four wheels roll with the road, only the
  rear axle is driven, front wheels and their models steer while the rear stay straight);
  `--viewtest` drag-up-looks-up in all three views.
* Tests: `--drivetest` 65/65, `--viewtest` 72/72 (interface, multitouch with five fingers,
  layout editor, all screen shapes), inspection `--inputtest` pass. Screenshot
  `docs/screenshots/77_ui_smaller_dashboard.jpg`.
* Performance (container, software renderer – not a phone): vehicle script ≈ 0.14 ms per physics
  tick (was 0.12), interface ≈ 40 draw calls, whole frame 47–71 draw calls. Not measured on an
  Android device (none available here).
* Debug APK re-exported as version 0.8.0 (code 2), arm64-v8a, signature v2+v3 verified.

## Follow-up checks (no physics or interface change)
* Dashboard kept at the 0.8.0 size (owner confirmed).
* New `--drivetest` checks: in reverse all four wheels turn backwards at road speed with their
  models; the rear axle pulls backwards while the front axle gets no torque; braking from
  50 km/h dives the cab 1.2° (suspension and weight transfer work, no bottoming).
  `--drivetest` 68/68.
* Performance settings reviewed: one sun shadow (35 m), MSAA 2x, depth fog, no glow / SSAO /
  SSR / volumetrics, track casts no shadows – already minimal, left unchanged.
* Still not verified (no Android device or emulator here): installing and launching the APK,
  frame rate, temperature and touch feel on the Infinix GT30 Pro.

## Steering at speed (after real-device test on an Infinix GT30 Pro)
* Problem: above ~50 km/h the front wheels hardly turned and the truck felt unresponsive. The
  speed limit scaled the whole input range linearly, and the touch wheel locks at 450°, so a
  quarter turn of it gave 0.40° of road-wheel angle at 90 km/h (≈ 600 m radius). Full lock reached
  only 0.51 g of the intended 0.6 g, because the limit ignored the tyres' slip angles.
* `truck_vehicle.gd` `_update_steering`: the speed limit now adds the understeer angle the tyre
  curve needs for `max_lateral_g` (front minus rear slip angle), and while the limit is active part
  inputs follow a progressive curve (`high_speed_response`, new in `vehicle_config.gd`). Low-speed
  steering, full lock, Ackermann, the 18:1 steering wheel, tyres, suspension, drivetrain, brakes,
  ABS/ASR and the touch controls are unchanged. The speed-dependent reduction is kept.
* `drive_test.gd`: steering at 20 / 50 / 90 km/h (full and quarter-turn input), visual-vs-physics
  front-wheel angle in every tick, stability, and the input path from the touch wheel and ◀ ▶ /
  keyboard through `VehicleInput` to the road wheels at 10 / 50 / 90 km/h.
* The GitHub Actions workflow runs the full drive test suite before exporting the APK.
* Second device feedback (wheels still barely visible at speed): `max_lateral_g` 0.6 → 0.66 with
  the understeer allowance (`high_speed_response` 2.5). Tried 0.7 g plus the full front slip angle
  (6.6° at 75 km/h): 0.82 g, rear slip 5–7°, the lane-change, braking-in-a-turn and 60 km/h
  stability tests failed. Tests add 70 km/h, a small correction at 90 km/h, a lateral-g ceiling
  and no wheel lift. (A mis-indented line in the new test briefly measured the front tyres as
  "rear slip" during the first 0.5 s; fixed.)
* Third device feedback (wheels imperceptible above 70 km/h). Root cause: not a visual bug – the 3D
  wheels showed exactly the physical angle, pivot/hierarchy are correct, no double reduction. The
  angle at speed is small by physics (lateral g = v² · δ / wheelbase): 2.7–4° at 70–90 km/h full
  lock at 0.66 g. Chosen fix (display + touch only, physics unchanged):
  * `truck_wheel.gd` / `truck_vehicle.gd`: the 3D front wheels show `visual_steer` = physical angle
    × `visual_steer_gain(speed)`: 1 up to 50 km/h, smoothstep to 2.0 at 70 km/h (`vehicle_config.gd`
    "Visual steering"), hard cap 2.5. Tyre forces, Ackermann and the cabin steering wheel keep the
    physical angle.
  * `ui_steering_wheel.gd`: touch wheel full lock 450° → 270°, spring-back 720 → 432 °/s (same
    1.6 of full input per second).
  * Tests: physical angle and yaw rate of every steering case identical to commit bafeb03; visual
    gain 1 up to 50 km/h, smooth, 2.0 from 70 km/h, ≤ 2.5 even if configured higher; cabin wheel
    follows the physical angle; touch wheel full at 270°, smooth spring-back; quarter turn of the
    270° wheel at 90 km/h < 0.5 g. `drive_view_test.gd`: quarter-turn range updated for 270°.

## Language, control layout, reverse while rolling

* Language: `scripts/driving/i18n.gd` registers a Latin American Spanish table (default) with
  Godot's TranslationServer; English stays available. Pause menu → IDIOMA / LANGUAGE, saved in
  `user://settings.cfg`. Menus, buttons, the layout editor, HUD/dashboard labels, control names and
  messages of the driving scene, and the inspection viewer's labels follow the choice (custom-drawn
  texts translate in `UiGeom`; formatted texts translate their format string).
* Control layout (`ui/driving_controls.gd`, defaults only – a layout saved with the editor is kept):
  accelerator moved up to the right edge (above the brake's level, below ENGINE START/STOP); gear
  selector moved from the upper right to just above the brake, + / − beside it. Steering wheel,
  brake and other controls unchanged; all still movable/resizable in the layout editor.
* Reverse while rolling (`truck_drivetrain.gd`, `truck_vehicle.gd`, `vehicle_config.gd`): R is no
  longer refused while moving forward (nor D while rolling back). The gearbox goes to neutral at
  once (no gear against the wheels), the pedal is ignored meanwhile, and a service-brake demand
  (0.3, up to 0.45 with the accelerator held; ramped at 1/s, eased near the stop) goes through the
  normal air-brake lag and ABS. Below 2 km/h the new gear engages, then the demand fades and the
  truck drives the new way. N or D during the transition cancels it. P is still refused while
  rolling. Engine, clutch, tyres, suspension, ABS/ASR unchanged.
* Tests (`drive_test.gd`): R at 30 km/h (accelerator held) and at 80 km/h, D while rolling back,
  cancelling; deceleration, jerk, no reverse torque while rolling forward, no wheel lock, heading,
  release of the brakes. Layout on 7 screen shapes and with a camera cut-out, new positions,
  multitouch of the moved controls. Language: default, translations complete, menu switch, saved.

## Progressive minimap route (F1) and physics measurements (F2)

* Minimap (`scripts/world/world_minimap.gd`): the red route is drawn only from the truck's
  projection on it to the destination, so the driven part disappears as the truck advances
  (projection at 20 Hz, searched 300 m ahead of the last progress, never backwards; the remaining
  distance is the remaining route length). The destination flag stays. More than 30 m off the
  route nothing is erased; the 2 s check recomputes the route from the truck's current position.
  The full map uses the same route layer, so both show the same remaining route.
* Tests (`world_test.gd`, `test_route_progress`): 3 routes followed 4 m at a time (truck stop →
  industrial park, highway → viewpoint through the hairpins, and the other way): the drawn route
  only shortens (≤ 7 m per step; at sharp junction corners the geometric bound 4 + 6·tan(θ/2) m),
  starts within 3.6 m of the truck, ends at the destination and equals the distance to go; off the
  route nothing is erased and the route is recomputed from the truck; minimap and full map match.
* Physics measurements (`drive_test.gd`, `-- --drivetest --measure`, optional
  `--whatif=name=value,...` to measure a proposal in memory): acceleration, top speed with and
  without the limiter, 7 % downhill, straight braking, steering steps, braking with steering and
  braking in an R 250 m curve. They print values only; no pass/fail, the 150 drive checks are
  unchanged. No physics value was changed.

## Truck handling (F4)

Approved by the owner: `vehicle_config.gd`, `truck_drivetrain.gd`, `truck_vehicle.gd` (CI allowlist
extended with the first two; the guard is unchanged otherwise). `truck_wheel.gd` and
`driver_assists.gd` untouched.

* Brakes: rear 13,000 → 5,000 N·m per wheel, front 11,000 → 10,500 (balance for the unladen
  tractor; the rear tyres no longer use all their grip to brake). ABS caps each wheel's brake torque
  at the grip left after its side force (friction circle; `abs_grip_factor` 1.05 as before).
* Steering: road-wheel rate 40 °/s up to 20 km/h, easing to 10 °/s at 80 km/h
  (`steer_rate_high_deg`); while braking, the speed limit on the steering angle opens at most
  0.5 °/s above 30 km/h (`steer_open_rate_braking_deg`), so a held wheel keeps its angle instead of
  turning in as the speed falls. Steady-state angles at speed unchanged (`max_lateral_g` 0.66).
* Engine and gearbox: torque curve peak 2,500 → 1,800 N·m (cut mostly above 1,400 rpm), shift time
  0.45 → 0.7 s, automatic start gear 2 → 1 (2nd lugged and hunted 2-1-2 with the lower torque),
  clutch capacity 3,500 → 2,500 N·m (still ~1.4 × the engine peak; keeps pulling away in 1st
  within the 25 m/s³ jerk limit).
* Retarder (`truck_drivetrain.gd`): 2,500 N·m on the gearbox output, automatic with the accelerator
  released from speed limit + 0.5 km/h, full 2.5 km/h higher, 0.6 s response; `retarder` (0..1).
* Measured (`--measure`, before → after): 0–80 km/h 12.9 → 20.4 s; 7 % downhill coast 121 →
  91 km/h; straight stop 6.93 → 6.39 m/s²; R 250 m curve braking 52° (spin) → 2.7° side slip;
  full brake + steering at 80 km/h 37° → 2.0° side slip above 30 km/h; steering rate at 80 km/h
  40 → 10 °/s. Unchanged: limiter (≈ 89 km/h), brake pressure build-up (0.40 s), steady cornering,
  rollover (kerb trip at 50 km/h tips the truck over before and after).
* Tests (`drive_test.gd`): `test_handling` – 12 new checks on these targets; `test_wheels` samples
  the drive torque on every tick for 3 s (one sample fell inside the longer gear change); three
  reference steering values of `test_steering_speeds` updated (0.02–0.04° lower at full lock,
  same tolerance). Measurement mode: steering rates, rollover manoeuvres, side slopes, kerb trip;
  `--dtonly=` runs single checks, `--whatif=` works with the checks too.
  `drive_view_test.gd`: before the cruise and pause checks the truck is put back on the straight
  road at its current speed (with the slower acceleration it reached the side of the test-track hill
  block there); the pause and hill-hold checks print more state on failure. Same limits.

## Scania S730 model and progressive steering (2026-12-05)

Owner's request: replace the truck's visual model with "Scania S730 2-Axle 2016" (Asadawut.Kaewma,
CC BY 4.0) and fix the steering (too quick at low speed, not progressive at medium speed, hard to
place at 80–90 km/h). The previous model stays as the backup.

**Added**
- `assets/models/scania_s730/` – `scene.gltf`, `scene.bin`, `textures/carpaint_metallicRoughness.png`,
  `license.txt`, byte-identical to the ZIP (plus Godot's `.import` files).
- `scripts/driving/truck_model.gd` – loads the chosen model under `Truck/Visual`, scales it so its
  tyres have the physical 0.52 m radius (× 1.2287), puts its front axle on the physical one, and
  moves the four wheel nodes onto the physical wheel centres (front 0.2 mm, rear 7 mm correction).
  The tractor unit stays in `scenes/driving.tscn` (unchanged), hidden.

**Changed (all in the CI allow-list)**
- `vehicle_config.gd` – new group Geometry: the physical wheels no longer come from the 3D model
  (front_axle_z 0.95, wheelbase 3.642, front_track 2.049, rear_track 1.794 measured on the Scania;
  were 3.60 / 2.19 / 2.19 read from the tractor unit's nodes) and `visual_model`. Steering:
  `high_speed_response` 2.5 → 1.0 (linear at speed), new `steer_expo_low` 0.5 / `steer_expo_high`
  0.0 (progressive centre at low speed), `steer_rate_deg` 40 → 30 °/s.
- `truck_vehicle.gd` – wheels from the config, the model from TruckModel; progressive input curve.
- `driving_main.gd` – on-screen CC BY credit of the model in use.
- `drive_test.gd` – new `test_scania_model` (9 checks) and `test_steering_progressive` (7 checks),
  steering study `--dtonly=measure_steering`; steering references and three bands updated (reasons
  in the code); the cabin steering-wheel checks confirm instead that the Scania has no separate
  steering-wheel node; the turbo blow-off check waits for the sound's 4 s cooldown (it failed on its
  own at the previous commit too when run alone: gearshift timing).
- `drive_view_test.gd` – rendering cost of the model (triangles / draw calls, Scania vs backup):
  886,536 triangles / 411 draw calls vs 193,726 / 61 (mesh LOD bias 0.3 and no shadows from parts
  under 0.4 m, set by truck_model.gd; 1.21 M triangles without them).
- `scripts/world/world_test.gd` – the route driver inverts the new input curve and steers against
  the steering limit held while braking (F4); without that it ran 1.33 m wide in a braked hairpin.
- `docs/CREDITS.md`, `docs/DRIVING.md`.

**Not changed**: map, roads, terrain, camera, interface, controls, weather, other vehicles,
`truck_wheel.gd`, `driver_assists.gd`, brakes / ABS / gearbox / clutch / retarder / limiter /
suspension / mass / centre of mass values.

## Scania cab model in the game – phase 2 (2026-12-05)
* Added `assets/models/scania_interior/` (game copy of "Scania Truck+Interior", jsa201077, CC BY 4.0:
  scene.gltf/bin, the 8 original textures, license.txt), `tools/cabina/build_scania_interior.py`
  (builds it from the untouched original in `source_originals/`), `scripts/driving/cab_fill_light.gd`.
* `truck_model.gd`: model `"scania_interior"` (default), driver's eye, cab light, interior parts.
  `vehicle_config.gd`: `visual_model` default `"scania_interior"` (S730 and tractor stay as backups).
  `driving_main.gd`: credit line of the model; cabin camera on the model's driver's eye.
* Tests: drive test checks the new model (files, materials, 11 interior parts, size, wheel fit,
  steering wheel, eye, cab light, S730 backup); view test: cab screenshots, cockpit brightness,
  steering wheel turning direction.

## Master world map V2.0 – phases 1–3, data only (2026-12-05)
* Added the source image (`source_originals/master_map_v2/`), the tracing tool
  (`tools/master_map/trace_master_map.py`), the traced data (`data/master_map/master_map_v2.json`),
  `scripts/world/master_map/` (`MasterWorld`, `MasterRoadGraph`, `master_map_test.gd`, 23 checks),
  `docs/MASTER_MAP.md` and `docs/master_map/` images.
* CI: new step "Master world map V2.0 data tests" (after the world tests). Guard unchanged.
* **Not changed**: the current playable world, truck, cab, physics, controls, UI, audio, weather.
  No existing file was modified except the CI workflow (one added step) and this changelog.

## Master world map V2.1 + phases 4–5: terrain model and first 3D test sector (2026-12-05)
* Refit without stretching: the image is fitted at 78.125 m/px in X and Z (Z 15–95 km of the
  120 × 110 km world). X unchanged, Z = 15 000 + 0.7273 · Z_old. Same 15 places (same pixels), same road
  graph (69 nodes, 82 segments, tested identical). Traced total now 1 038.3 km (V2.0: 1 189.3; legend
  1 226). V2.0 data kept in `source_originals/master_map_v2/backup_v2.0_stretched/`.
* Terrain model: `tools/master_map/build_master_terrain.py` → `data/master_map/master_terrain_v2.json`
  (heights, snow, sea, reservoir, cliffs, road valleys, `road_dist`), `MasterTerrainModel` in GDScript.
* Test sector Ciudad Central – Aeropuerto – Puerto Comercial (38 × 36 km) in
  `scripts/world/master_sector/`: streamed 2 × 2 km sectors, 180.7 km of 3D roads on the graph,
  9 junctions, 10 bridges, A4 tunnel, airport, port, dam, barriers where roads leave the zone.
  `master_sector_test.gd` (21 checks); screenshots in `docs/screenshots/master_sector/`.
* `road_builder.gd`: cache of batter runs per row (same result, faster; world tests unchanged).
  `world_full_map.gd`: `add_switch_button()`. `world_drive.gd`: button "Probar sector del mapa maestro".
* CI: new step "Master map test sector 3D" after the master map data step; the APK check also looks
  for `master_sector_drive`. Guard unchanged. `main_scene` unchanged (current world).
* **Not changed**: current playable world, truck, cab, physics, controls, UI, audio.
* Not done: Android device test, the other sectors of the map, interchanges, thin rivers.
