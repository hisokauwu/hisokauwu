# Testing

## How it was run

* Godot **4.5.1 stable** (official Linux build), **Mobile** renderer (Forward Mobile, Vulkan).
* No GPU and no sound card in the build container: rendering used Mesa's software Vulkan driver
  (llvmpipe/lavapipe) under a virtual X display; audio used Godot's dummy driver.
* Automated test built into the scene:

  ```
  godot --path truck_inspection res://scenes/inspection.tscn -- --autotest --shots=/absolute/output/dir
  ```

  It prints the model/material statistics and the audio loop check, visits every camera view,
  compares Original vs Enhanced materials, highlights and frames 5 materials, steers the front
  axle 30°, runs the engine start → loop → stop sequence, saves screenshots and quits.
  A second mode sends real input events (mouse, touch, pinch, button click) and checks the result:
  `godot --path truck_inspection res://scenes/inspection.tscn -- --inputtest` (exit code 0 = pass).
  Extra switches for debugging: `--only=<view or material>`, `--original`, `--noshadow`,
  `--nomsaa`, `--near=<m>`.

## Results

| Check | Result |
|---|---|
| Import (`godot --headless --import`) | OK – no import errors after the fixes below |
| Script parse / run | OK – no script errors |
| Missing resources | None (all 17 sounds, 10 derived textures, 21 GLB textures, 6 material resources load) |
| Model statistics | 109,172 triangles, 88 surfaces, 63 materials, 6 nodes as authored |
| Camera views (10) | All render (`docs/screenshots/01…10`; all shots are JPEG in that folder) |
| Original ↔ Enhanced | Switches; enhanced glass shows the interior (`20`, `21`) |
| Grille culling | Original and Enhanced identical from the front (`22`, `23`) |
| Material inspection | Highlight + info + focus for Glass, Seat_Insert, Alu, Tread_Drive, Chrome (`31…35`) |
| Steering / wheels | Front wheels and steering wheel turn together (`40`, `41`); spin slider rolls all four wheels (input test) |
| Audio loop flags | 3 steady engine clips `loop=true`, the other 14 `loop=false` |
| Engine sequence | `off → starting → running (loop playing) → off` |
| Draw calls / primitives (Godot monitors) | ≈ 72 draw calls with UI, 14 without UI (3/4 view); ≈ 180k primitives incl. shadow pass |
| Real input events (`-- --inputtest`) | PASS 6/6: mouse drag orbits, mouse wheel zooms, one-finger drag orbits exactly once (emulated mouse events ignored), pinch zooms by the finger-distance ratio, clicking the *Front* button sets the view without orbiting, spin slider rolls the wheels |
| Video memory | ≈ 79 MB reported on the software driver |

Frame rate in the container (5–15 FPS) is **meaningless**: it is a CPU rasteriser.

## Thermal protection (thermal round, 15 Dec 2026)

* `--mtonly=thermal_check` (world test, headless): the thermal protection (`ThermalGovernor`)
  with simulated Android readings and simulated time: nothing changes on a computer; SEVERE
  raises it one step at a time (far simulated shadows → far part of the sun shadow → far
  pictures → 3D resolution 95/90/85 % → shadow map 1024); the sun shadow moves ≤ 1 m/s and keeps its near split;
  no tree removed, near trees / density / distance / 60 Hz physics untouched; the FPS limit drops
  (60 → 45 → 30) only at SEVERE with every step taken; cooling gives everything back after 60 s,
  one step every 45 s; switched OFF it does nothing; FPS limits are whole screen refreshes.
* `-- --soak[=minutes] [--benchmark-quit] [--thermalsim=ramp:<s>]`: the thermal test (pause menu
  → PERFORMANCE TEST… → THERMAL TEST 4×15 MIN): open road, dense forest, mixed (longest road),
  night (22:00, headlights), one line per minute. On a computer only the logic, CPU and memory
  can be checked; heat and GPU time only on the phone.

### Thermal round 2 (16 Dec 2026)

* `thermal_check` now expects the reordered ladder: step 2 the 3D resolution 95 %, step 3 the sun
  shadow, the shadow map only at step 8; the last step is the same as before.
* `--mtonly=thermal_trend_check` (headless): the battery trend (least squares, 4 min) asks for
  steps before Android reports heat (first step before 40 °C at +0.4 °C/min), keeps them while the
  battery holds warm, gives them back once it cools 0.5 °C; a steady battery asks for nothing;
  CURRENT_NOW read in µA or mA; the TimeOfDay light set 10 times a second, not every frame.
* `--mtonly=fps_retry_check` (headless, 4 h simulated): an FPS limit that is not reached is tried
  again after 5, 10, 20, 30, 30 … min (was every 5 min), a failed try ends within 8 s, no try while
  the phone is warm, a try that holds 2 min clears the failures, a menu change starts over.
* `--mtonly=water_cost` (headless): the river patch's mask byte-identical to before; the sectors'
  water made on the worker thread; main-thread cost per patch printed.
* `--mtonly=terrain_tier_shots` (xvfb, `TIER_DIR=<dir>`): four fixed views of the ground (road,
  forest, high ahead, high side) for before/after pixel comparison of the terrain shader.
* `--mtonly=energy_audit` (xvfb, `ENERGY_FRAMES`): render time with each shader group, the sun
  shadow and MSAA hidden in turn (PC, llvmpipe: very noisy, a guide only).
* The thermal test (soak) lines now also show the GPU and CPU load (% of the frame), the power
  drawn from the battery (W, when the phone gives its current and is not charging), the battery's
  trend (°C/min) and the number of FPS retries; each round ends with its mean power.

## Vehicle dynamics (phase F, 15 Dec 2026)

See `docs/DRIVING.md` → Phase F.

- `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --physftest`:
  26 checks, `PHYSF: PASS|FAIL` (`--physfmeasure`: the same measurements, never fails the exit code;
  `PHYSF: SUMMARY {json}` at the end). Steering at 30/50/70/80/90 km/h and the 3D wheel angle, steering
  response, lane changes at 80/90, steady curve, full braking from 50/80/90 (UN R13 distance limit,
  dive, locked wheels), brake pedal steps, emergency stop with a swerve, ABS off, engine braking,
  retarder downhill and with the brake, smooth road, drop test, 6 cm hump at 30/60, squat, grip
  limit, traction control on low grip.


### Correction round (15 Dec 2026)

- `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --curvetest --curveradii=60,100,150,250 --save-path=<abs>/savegame.cfg`:
  real map bends near each radius at 30/50/70/80/90/120 km/h plus braking in from 90; `CURVE: PASS|FAIL`.
  `--curvemeasure` never fails; `--curveset=steer_overlimit_deg=0` reproduces the steering before the
  round; `--curvespeeds=`, `--curvetrace` for one case.
- `... world_drive.tscn -- --sizemeasure [--sizeshot=<abs png>]` (xvfb for the screen share): model and
  collision dimensions, chase view share of the screen.
- `xvfb-run ... world_drive.tscn -- --nightshots=<abs dir> [--nightlegacy]`: night pictures, low/high
  beam, chase/cabin, brightness of the road ahead; `--nightlegacy` = the night before the round.

### Second correction round (15 Dec 2026)

- `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --braketest --save-path=<abs>/savegame.cfg`:
  braking on real map sites (flat, downhill, uphill, a bend, braking into the bend) from 30/50/80/90 km/h,
  normal / progressive / emergency; 179 checks (lane, lock, body and rear slip, tyre slip above 10 km/h,
  creep after the stop, UN R13 and 0.5–0.8 g for emergency, 1.5–4 m/s² for normal); `BRAKE: PASS|FAIL`.
  `--brakemeasure` never fails; `--brakeset=ebs_load_sensing=false,steer_full_while_braking=false,steer_open_rate_braking_deg=0.5`
  reproduces the brakes and steering before the round; `--brakespeeds=`, `--brakemodes=`.
- `--physftest` adds "full steering while braking from 90 km/h" (input 0.5 and 1.0 at 70/50/30 km/h vs
  unbraked); `--physfonly=brakesteer`, `--physfset=<name=value,...>`, `--physftrace` for one case.
- `--physfmeasure --physfonly=corner` (third correction round): steady cornering at `--cornerspeeds=`
  (default 30,50,70,80,90,120) and `--cornerinputs=` (default 0.25,0.5,0.7,0.85,1.0), 7 s each,
  `CORNER:` lines with wheel angle, geometric angle, understeer, lateral g, radius, front/rear slip,
  grip used per axle, front load share, minimum wheel load and 3D sync; then 0 → 1 ramps over 8 s at
  `--cornerramps=` (default 70,90; empty for none). Before the round:
  `--physfset=load_along_ground_normal=false,max_lateral_g=0.66,steer_overlimit_from=0.7,steer_overlimit_deg=8`
  (the same values work with `--curveset=`).
- `--nightshots=<abs dir> --nightround1`: the night of the first correction round; the log adds the
  brightness of the verge, far land, mountains/sky band and truck body.

See `docs/WORLD.md` → Truck workshop.

- Inspection pit prototype (flat test floor, the real pit and kerbs): `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --pittest`
  (add `--shots=<abs dir>` under xvfb for pictures): 10 checks, `PITTEST: PASS|FAIL`. Perfect line,
  0.30 / 0.60 / −0.60 m off, steering back, reverse, 10 km/h, 10 km/h 0.30 m off, stopped over the pit.
- In the world: `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --workshoptest= --save-path=<abs dir>/savegame.cfg`
  (or under xvfb with `--rendering-method mobile --resolution 1280x720 --fixed-fps 30` and
  `--workshoptest=<shots dir>` for pictures; a new, empty save folder): 36 checks,
  `WORKSHOPTEST: PASS|FAIL`. Location and road connection, scale, driving in from the A1 through the
  gate and the east door onto the pit (inputs only), the button, opening the Phase D screen, a
  purchase, closing, driving out of the west door, and every service position condition.

## Workshop and money on screen tests (phase D, 15 Dec 2026)

See `docs/GARAGE.md`.

- `xvfb-run -a -s "-screen 0 1280x720x24" godot --path truck_inspection --rendering-method mobile --resolution 1280x720 --fixed-fps 30 res://scenes/world_drive.tscn -- --garagetest=<shots dir> --save-path=<abs dir>/savegame.cfg`
  (a new, empty save folder): 77 checks, prints `GARAGETEST: OK|FAIL …` and `GARAGETEST: PASS|FAIL`.
- The world restart test also checks the looks (red cab, one beacon) and the money on screen
  before and after the restart.

## Engine, gearbox and speed limiter tests (phase C, 14 Dec 2026)

See `docs/POWERTRAIN.md`.

- `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --drivetest --powertest`
  (about 15 minutes) runs every engine and gearbox of the catalogue in the real truck physics:
  curves (power and torque against the catalogue), acceleration of every engine, 7 % uphill,
  automatic shifting of every gearbox, manual +/−, reverse and neutral, the limiter (120, 80,
  off, manual), engine braking, the retarder (built-in, bought, none) and the top speed against
  the calculation (± 3 %). Prints `POWERTEST: OK|FAIL …` and `POWERTEST: PASS|FAIL`.
- `game_save_test.gd` (below) has the phase-C checks too: purchase charged once, owned parts
  fitted free, applied to the truck, engine/gearbox/limiter saved and loaded, old saves.
- The world restart test (below) also buys an engine and a gearbox, sets the limiter and checks
  them after the restart, then drives off.

## Economy and saved game tests (phase B, 14 Dec 2026)

See `docs/SAVEGAME.md`.

- `godot --headless --path truck_inspection --script res://scripts/game/game_save_test.gd`
  runs 84 checks:
  - catalogue: generic names, prices, existing chassis and cab only;
  - new game = 50 000;
  - preview, cancel, confirm, no double charge, not enough money;
  - colours already paid;
  - restart keeps the balance and the parts;
  - saves every 2 minutes, on exit and when the game goes to the background;
  - truck position;
  - damaged, edited and missing files, the `.bak` and the `.tmp`;
  - newer save versions.

  It writes only to `user://savetest_unit/`.
- The restart in the real world runs twice on the same file:
  `world_drive.tscn -- --savetest=write --save-path=<file>`, then `--savetest=check`.
- The world, drive and view tests never create or touch `user://savegame.cfg`.

## Driving mode tests

```
godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
xvfb-run -a -s "-screen 0 1280x720x24" godot --path truck_inspection --rendering-method mobile \
  --resolution 1280x720 --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=/abs/dir
```

`--fixed-fps` makes the runs deterministic. Exit code 0 = pass.

| Test | Result | Covers |
|---|---|---|
| `--drivetest` | **PASS 68/68** | rest height, coast-down, 0–50 km/h ≈ 7.6 s, braking 50→0 ≈ 14.5 m, ABS, parking on 8 % (moves 0.014 m), hill start, steering/turning radius, 80 km/h lane change stays stable, tyre grip (no sliding at full lock, braking or full throttle in a turn), all four wheels roll forwards and in reverse / rear-wheel drive both ways / front steering, braking pitch, speed bumps, auto shifting up/down, manual +/− with over-rev refusal, reverse + reverse limiter, 90 km/h limiter, engine off = no drive, engine start, launch rpm, ASR, audio logic (12 checks), vehicle script cost ≈ 0.13 ms/tick |
| `--viewtest` | **PASS 72/72** | cameras (drag up looks up in all three views); interface layout (27 controls on screen, no overlaps, clear centre, ≥ 28 px, credit visible); every control by touch (engine + LED, P/R/N/D, auto/manual, + / −, parking brake, headlights with shadowless spots, turn signals blinking on truck and dashboard, hazard in sync, seatbelt lamp, wipers marked pending, horn, camera, screenshot PNG, steering mode + ◀ ▶, panel tab, dashboard pages, hill-hold, menu + frame cap, reset with confirmation); five simultaneous fingers; turn-signal self-cancel; cruise control holds ±2 km/h; pause freezes the truck (0 m in 30 frames); hill-hold on 8 %; layout editor (move, corner resize, pinch, every control moved and resized, save, reload, cancel, reset all); layouts for 16:9, 16:10, 4:3, 19.5:9, GT30 Pro 2436×1080, 21:9 and with a camera cut-out; real window resizes; real-time audio; exit |
| inspection `--inputtest` | PASS 6/6 | unchanged after adding the Drive button |

Screenshots: `docs/screenshots/60…64_driving_*.jpg` (first interface), `70…76_ui_*.jpg` (current interface). Driving problems found and fixed are listed
per milestone in [`CHANGES.md`](CHANGES.md).

## Problems found while testing (fixed)

1. `Steering_Wheel` imported as `VehicleWheel3D "Steering"` → node-type suffixes disabled.
2. Interior views froze the Mobile renderer on lavapipe. Bisected material by material: only the
   grille material `Mesh` (alpha scissor, double-sided, mipmapped) triggers it, and only when its
   back faces are in view. Forward+ and Compatibility renderers on the same driver do not freeze.
   Most likely a software-driver bug, but Enhanced mode now culls the grille's back faces (no
   visual change, less overdraw). **Original mode still uses the GLB's double-sided setting** – if
   that mode ever freezes on a real phone, this is the cause.
3. Focus camera could end inside the bumper → now frames from outside / from inside the cab.
4. Interior cameras were inside the seat → moved using the measured seat geometry.

## NOT verified (needs a real device / a person)

* Performance and thermal behaviour on an Android phone (no device here). Suggested check:
  enable *Debug → Monitors*, target ≥ 30 FPS in the 3/4 and cabin views.
* Android export/build (no SDK/templates in this container).
* **Listening**: loop seams, levels and the subjective classification of the sounds.
* Driving mode on the phone: 30 FPS stability, heat, touch feel and control sizes, safe-area
  layout, screenshot folder, and the engine sounds by ear (the pitch reference rpm are assumptions).
* Input was tested with synthetic events injected into the viewport (`--inputtest`), not with
  fingers on a real touchscreen; two-finger pan was not tested separately.
