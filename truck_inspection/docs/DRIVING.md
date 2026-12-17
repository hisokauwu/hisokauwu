# Driving mode (`scenes/driving.tscn`)

The driving truck is the **"Scania Truck+Interior"** model by jsa201077 (Sketchfab, CC BY 4.0, see
`docs/CREDITS.md`), with its driver's cab (dashboard, turning steering wheel, seats, doors), fitted
at run time to the physical wheels (`truck_model.gd`); the cabin camera sits on the driver's eye
worked out from the model's seat. Backups (`VehicleConfig.visual_model`): `"scania_s730"` ("Scania
S730 2-Axle 2016" by Asadawut.Kaewma, CC BY 4.0) and `"tractor_unit"` (the original generic tractor
unit by vinish.dev, CC BY 4.0, kept hidden in the scene). The engine sounds and all
vehicle numbers below (mass, torque curve, gear ratios) are generic values for a 4x2 tractor unit,
not Scania manufacturer data; the wheel geometry is measured on the model.

![Driving interface](screenshots/71_ui_driving.jpg)

## Getting there

Run the project (main scene = inspection) → **Drive** (bottom right). Leave with ☰ or pause →
**BACK TO INSPECTION**. The Android **back** button (or Esc) opens the pause menu, and closes it
again.

## Interface and controls

Neutral black / dark grey / silver / white controls around a clear centre, drawn as vector
shapes (no image files). Lamp colours (green, amber, red) are used only for warning lamps.

| Control | Where | What it does | Keyboard |
|---|---|---|---|
| Pause | top left | pauses the game (physics, sound, input) and opens the menu | Esc |
| Camera | top left | chase → cabin → wheel view | C |
| Screenshot | top left | saves a PNG without the interface (Pictures/TruckDrive, else the app's own storage) | F12 |
| Panel tab ‹ › | left edge | hides / shows the left panel | – |
| Horn | left panel | sounds while held | H |
| Headlights | left panel | two spot lights **without shadows** light the road; lamp lenses glow; tail lamps | L |
| ← → turn signals | left panel | blink on the truck and on the dashboard; cancel themselves after the turn | [ / ] |
| Hazard | left panel | all four indicators blink together | K |
| Steering wheel (mode A) | bottom left | turn it like a real wheel (±270° = full lock at 100 % sensitivity, ±270° / sensitivity otherwise); springs back. 20 % larger than the first layout | A / D |
| ◀ ▶ (mode B) | beside the wheel's place | shown only in mode B; hold to steer progressively (a tap is a small correction, ~1 s to full lock), back to centre on release. 20 % larger | ← / → |
| Steering mode | above the wheel | mode A (wheel only) ⇄ mode B (◀ ▶ only); also in Menu → CONTROLS…; saved | – |
| Reset truck | top right | asks first, then puts the truck back at the start | – |
| Wipers | top right | **pending**: greyed out; the model's wipers are part of the cab mesh and cannot move | – |
| Seatbelt | top right | fastens / unfastens; red dashboard lamp while unfastened with the engine running | B |
| Menu ☰ | top right | menu (paused): resume, edit control layout, CONTROLS… (steering mode A / B, steering sensitivity slider 50–150 %, 5 % steps, saved), frame cap 30/60, language (Español (Latinoamérica) – default – / English, saved), reset truck, back to inspection | – |
| Gear selector | lower right, above the brake | top cell: automatic ⇄ manual; P / R / N / D. R can be selected while rolling forward (and D while rolling back): the gearbox goes to neutral, the brakes are applied gradually (with ABS) until the truck nearly stops, then the gear engages and the truck moves the new way. P only at standstill | T, P / R / N / F |
| + / − | left of the selector (lower right) | manual shift up / down (switches to manual) | X / Z |
| Cruise control | right | holds the current speed (D, ≥ 15 km/h); brake, parking brake or leaving D cancels | O |
| Hill-hold | right | on by default: after stopping with the brake, holds the truck up to 2 s or until the accelerator | J |
| Parking brake (P) | right | toggle; also released by pressing the accelerator in D / R | Space |
| ENGINE START/STOP | right | start / stop; LED green = running, amber = cranking | E |
| Brake / accelerator | brake bottom right; accelerator higher up on the right edge | sliding pedals: the value follows the finger's height (bottom 6 % = 0, top 14 % = full), sliding down eases off, lifting the finger = 0. Partly transparent while held, with a fill bar (green / red) showing how far it is pressed. 20 % larger than the first layout | S / W |
| Instrument cluster | bottom centre | rev counter (×100 rpm), speedometer, speed, gear (A9 auto / M9 manual / N / R / P), turn lamps, fuel gauge (display only); ◀ ▶ page the strip: lamps / camera + FPS / trip | – |
| Look around / zoom | empty screen | drag (finger up = look up, right = look right, in every view); pinch in chase view | mouse |

Every control handles its own fingers, so any combination can be held at once (tested with five:
wheel, accelerator, brake, + and a camera drag). A control that is hidden (steering mode switched)
or an app sent to the background lets go of its finger, so no throttle, brake or steering stays
stuck.

### Steering sensitivity

Menu → CONTROLS… → slider, 50–150 % (default 100 %), saved with the control preferences
(`user://controls_layout.cfg` `[prefs] steer_sensitivity`). It changes how much finger movement
gives how much steering, **not** the truck's maximum road-wheel angle:
- wheel: full lock at 270° / sensitivity of wheel rotation (540° at 50 %, 180° at 150 %); the drawn
  wheel always shows the rotation of the current input;
- ◀ ▶ and keys: the ramp is faster or slower by the same factor;
- a new value is eased in (1 unit per second) so the steering never jumps;
- above 100 % the extra is reduced between 60 and 100 km/h to 30 % of itself (150 % acts as
  ~115 % on the highway), so the truck stays calm at speed. Below 100 % always applies.

### Language

Latin American Spanish by default; Menu → **IDIOMA / LANGUAGE** switches to English and back. The
choice is saved in `user://settings.cfg` and also applies to the inspection viewer. Texts live in
`scripts/driving/i18n.gd` (English keys → Spanish).

### Layout editor

Menu → **EDIT CONTROL LAYOUT** (the game stays paused). Every control – each button, the wheel,
both pedals, the selector, the instrument cluster – can be moved and resized:
drag it to move; drag the white corner square, pinch with two fingers, or use − / + to resize.
**RESET CONTROL**, **RESET ALL**, **CANCEL**, **SAVE**. The layout is saved in
`user://controls_layout.cfg`, one per screen shape; the steering mode and the panel state are
remembered too. Positions are anchored to the nearest screen corner/edge and scaled by the shorter
screen side, so a layout adapts to other screens; controls always stay on screen and clear of
the camera cut-out (safe area).

## How it works

| File | Role |
|---|---|
| `scripts/driving/driving_main.gd` | builds UI, sound, input; pause, menu, reset, screenshot; frame cap (30 FPS default), back button, physics interpolation on only in this scene |
| `vehicle_config.gd` | `VehicleConfig` resource: every tuning number, editable in the inspector on `Truck` |
| `truck_vehicle.gd` | `RigidBody3D`: ray-cast suspension, anti-roll bars, tyre solver, steering, brakes, ABS, ASR, aero |
| `truck_wheel.gd` | per-wheel state and visual transform (steer, spin, compression) |
| `truck_drivetrain.gd` | engine (torque curve, idle governor, starter, stall), automatic clutch, 12+R gearbox, auto/manual shifting, limiters |
| `vehicle_input.gd` | touch actions + keyboard → vehicle, drivetrain, lights, assists |
| `driver_assists.gd` | cruise control and hill-hold – they only shape the accelerator/brake commands, physics unchanged |
| `truck_lights.gd` | headlights (shadowless spot lights), tail lamps, turn signals and hazard (blink, self-cancel) |
| `driving_camera.gd` | chase / cabin / wheel cameras |
| `engine_audio.gd` | rpm/load-driven cross-fade of the two steady engine loops; start, stop, turbo, air brake, horn, reverse beeper |
| `ui/driving_controls.gd` | builds the interface, default layout, state display (10 Hz), layout editor entry |
| `ui/ui_element.gd` + `ui_button`, `ui_gear_selector`, `ui_steering_wheel`, `ui_pedal`, `ui_dashboard` | multi-touch controls |
| `ui/ui_layout.gd`, `ui_layout_editor.gd` | responsive anchored layout, save/load, editor overlay |
| `ui/ui_menu.gd` | pause menu and confirmation dialog |
| `ui/ui_geom.gd`, `ui_theme.gd`, `ui_icons.gd` | batched vector drawing, palette, icons |
| `test_track.gd` | flat ground, 1 km road, 8 % hill, speed bumps, cone slalom, skid-pad ring (procedural, no assets) |

Physics: custom, not `VehicleBody3D`. Jolt, 60 Hz. Each tick: suspension springs (preloaded to
the static axle load, so the truck rests at the model's ride height) → drive and brake torques →
a whole-body sequential-impulse tyre solve (6 iterations; exact brake-hold so the truck parks on
the 8 % hill; slipping clutch solved as a torque-limited link; lateral force capped by a simple
Pacejka curve inside a friction circle; combined grip keeps up to 60 % of a tyre's grip for its
side force while it drives or brakes – `lateral_reserve` – so a braked or driven rear axle no
longer lets go). ABS also caps each wheel's brake torque at what its tyre can pass on after the
side force it is using in a turn (friction circle). Brakes balanced for the unladen tractor (front
10,500 / rear 5,000 N·m per wheel). Steering is Ackermann and rate-limited (30 °/s up to 20 km/h,
easing to 10 °/s at 80 km/h); the maximum angle shrinks with speed to keep below ~0.66 g lateral,
and while braking that limit does not open above 30 km/h (a held wheel keeps its angle). The input
is progressive: at low speed an exponential curve (centre gain 0.5, full lock unchanged for
parking), at speed a linear share of the allowed angle (a 3.5 m lane change at 80–90 km/h takes
about 100° of the touch wheel; full input ≈ 0.6 g). Wheel geometry (from the Scania model at the
0.52 m tyre radius): wheelbase 3.642 m, front track 2.049 m, rear 1.794 m (twin-tyre centres).
Engine peak 1,800 N·m (~240 kW), automated gearbox with 0.7 s shifts, pulling away in 1st. A transmission retarder
(2,500 N·m on the gearbox output) holds the speed limit downhill with the accelerator released.

Measured in the tests (generic values, flat road, unladen tractor, phase F4): 0–80 km/h ≈ 20 s;
limiter ≈ 89 km/h; 7 % downhill without pedals ≤ 91 km/h (retarder); emergency stop 80 → 0 km/h
≈ 38 m (6.4 m/s², no lock); hard braking in a R 250 m curve at 80 km/h ≈ 2.7° side slip, no spin;
parked on 8 % moves < 2 cm. `-- --drivetest --measure` prints all handling measurements.
Rollover: hard steering on the flat stays on its wheels (the steering limit keeps it below the
tipping point); sliding sideways into a kerb at 50 km/h tips the truck over.

### Phase F: vehicle dynamics (15 Dec 2026)

Measured with `-- --physftest` (own flat floor, a 6 cm hump and a 7 % slope; 26 checks; `--physfmeasure`
prints the same numbers and never fails). Before → after:

* The 3D front wheels show the physics steering angle (`visual_steer_gain` 2.0 → 1.0; before, above
  70 km/h they showed twice the real angle, up to 4.3° more). The cabin steering wheel follows the
  same physics angle × steering ratio.
* Steering by speed (full input / half input): 30 km/h 19.5° / 6.3°, 50 km/h 7.6° / 3.1°,
  70 km/h 4.2° / 2.0°, 80 km/h 3.4° / 1.7°, 90 km/h 2.8° / 1.4° (unchanged: already progressive).
* Anti-roll bars 90,000 / 70,000 → 30,000 / 20,000 N/m: roll 2.7 → 3.9 °/g (about 2.4° at the grip
  limit), a heavier, more visible lean; steering and stability unchanged in the checks.
* Brakes: the retarder now comes in with the brake pedal (`retarder_brake_blend` 0.3: full retarder at
  30 % pedal, from 8 km/h, fading out below 25 → 5 km/h, cut while ABS works on a driven wheel or the
  rear tyres slide sideways more than 2°, like a stability control; ABS
  subtracts it from what the brake may add). Full stop 80 → 0: 38.3 → 37.0 m (0.68 → 0.70 g),
  90 → 0: 47.8 → 46.3 m, no wheel locked, straight. Light pedal (15 %): 1.26 → 1.91 m/s².
* Tyres: a braked tyre that locks loses grip progressively past 25 % slip, down to 85 % of its peak
  at 80 % slip (`grip_slide_factor`, `slide_slip_start`, `slide_slip_full`). With ABS on this never
  happens; with ABS off the wheels lock and the truck slews round (test). Driven wheels keep their
  grip (traction control holds the spin).
* Not changed: mass 8,200 kg, centre of mass, 60 % front axle load, springs, dampers (1.6 / 1.5 Hz,
  damping 0.38), steering limits, brake torques, engines and gearboxes.
* Cabin movement is the body's own pitch and roll (the cabin camera rides on the body). A separate
  cab suspension would need `driving_camera.gd` (protected) and was not done. No trailer or load:
  only the unladen tractor exists.

### Phase F correction round: steering, size, night (15 Dec 2026)

* **Steering cause.** Full input was capped at the angle for 0.66 g plus an understeer term
  (`steer_normal_max`). On the map's tight bends that cap is below the curve's own geometric angle:
  a measured R 59 m bend at 80 km/h needs 3.51° (atan(wheelbase / R)) and full input gave 3.38°,
  held for 5 s, and the truck left the lane by 6.1 m. Not the touch wheel (it reaches 1.0), not the
  3D wheels (they show the physics angle), not Ackermann.
* **Fix.** The last 30 % of the touch wheel (`steer_overlimit_from` 0.7) adds up to
  `steer_overlimit_deg` 8° above that cap (never past 35°), eased in (k²). Below 70 % of the wheel
  nothing changed. 8° is about the front tyres' peak slip angle (~9.6°), so full input uses all the
  grip and beyond it the truck understeers (runs wide) instead of stopping turning.
* **Measured on the map's real bends** (`--curvetest` / `--curvemeasure`, bends found from the road
  heading every 5 m, clean run-up). Same speeds and driver, before → after: R 59 m at 80 km/h wheels
  3.38° → 4.79°, full input 5.0 → 0 s, off the lane 6.1 → 1.8 m; R 100 m at 120 km/h wheels 2.07° →
  3.55°; R 150 m at 120 km/h 1.78° → 4.37°. Full input in the steady test (`--physftest`):
  50 km/h 7.6° → 15.9°, 70 km/h 4.2° → 12.4°, 90 km/h 2.8° → 10.9°, lateral up to 0.79 g, body slip
  under 1.5°. Rollover steps and fishhooks 50–90 km/h: roll ≤ 3.2°, lowest wheel load ≥ 5.4 kN.
* **Map census** (bends of 10 m or longer on open roads of 700 m or more): many bends need more than
  0.45 g at the speed limit (highway 79 of 366, main 150 of 551, secondary 200 of 3,377, rural 4 of
  31). Those must be taken slower, as with a real truck.
* **Truck size** (`--sizemeasure`): the model is already real scale (fitted to the 0.52 m tyre):
  length 6.18 m, height 4.05 m, body width 2.43–2.50 m (3.12 m with mirrors), wheelbase 3.642 m.
  Chase view 8 m, FOV 60° (not changed). Enlarging it needs the protected `scenes/driving.tscn`
  (collision boxes) and breaks the pit above +7 % (guide kerbs 2.60 m apart, front tyres 2.43 m outer).
  Not changed; see the report.
* **Night** (`scripts/world/headlight_beams.gd`, `time_of_day.gd`, `road.gdshader`): low beam
  85 m / 33° / energy 12 aimed down, high beam 190 m / 24° / 26 aimed level (the lights button cycles
  off → low → high → off); night ambient 0.35 → 0.55 mixed 60 % towards a moonlit blue-grey; moon
  0.22 → 0.30; road markings glow back in the beam (retroreflection, emission only inside the beam
  and range, no extra light); a dim cabin light (omni 1.6 m, no shadow). No shadows added, one new
  small light. The truck body stays dark at night because its default paint is fully metallic
  (reflects only the dark sky): not changed (proposal in the report).

### Phase F second correction round: braking, cornering, night (15 Dec 2026)

* **Braking cause.** Fixed brake torques per axle (front 10,500, rear 5,000 N·m) plus the retarder
  on the rear axle put about half the braking on the light rear axle of the unladen tractor (front
  share 47–56 % in normal and progressive stops; the rear carries ~40 % of the weight and loses
  some under braking). On the map's −9.7 % downhill a progressive stop from 82–91 km/h ran the
  tyres at 8–9 % slip with the rear stepping out (rear slip angle 1.2–1.3°, body slip 0.7–0.8°).
* **Fix (no extra brake force).** Load-sensing distribution (EBS / ALB valve, `ebs_load_sensing`):
  each wheel's brake is capped at `ebs_grip_use` 0.8 of the grip its own (smoothed, 0.12 s) load
  gives; `brake_torque_front` / `_rear` stay the maximum. The retarder may use at most
  `retarder_grip_share` 0.35 of the rear budget and the service brake gives only what the pedal asks
  beyond the retarder (blending; only torque against the way the wheel rolls counts, none below
  ~4 km/h). The distribution fades in over 3–6 km/h like ABS/EBS: at walking pace and at a stop the
  brake holds with its full torque (pulling away kept its jerk at 24.7 m/s³; with the cap at all
  speeds it was 26.7). ABS unchanged. An ESC was tried and removed (no measured benefit,
  false triggers in tight turns).
* **Measured** (`--brakemeasure`, real map sites: flat, −9.7 % downhill, uphill, an R 180–450 m bend
  and braking into it; 30/50/80/90 km/h; normal 35 % pedal, progressive 0 → 70 % in 2 s, emergency
  100 %). Before → after: checks 174/179 → 179/179; front share 47–67 % → 63–73 %; downhill
  progressive rear slip angle 1.27° → 0.02°, slip 9 % → 3 %; emergency flat 0.64–0.70 g → 0.60–0.65 g
  (90 km/h 45.1 → 48.6 m), still inside UN R13; normal stop 2.9–3.6 → 2.4–2.5 m/s² (the retarder no
  longer adds unlimited rear braking); no lock, ABS never needed, in lane (≤ 0.13 m), no creep after
  the stop (pedal held 1 cm, released 0).
* **Steering while braking.** The hold that stops a held wheel from turning further as the truck
  slows opened at 0.5 °/s: braking from 90 km/h, input 0.5 gave 1.7° at 30 km/h (6.3° unbraked) and
  full input only 12.8° (27.3° unbraked). Now full input always reaches the full angle of the current
  speed (`steer_full_while_braking`) and part inputs open at `steer_open_rate_braking_deg` 3 °/s
  (input 0.5: 4.1° at 30 km/h). The highway angles are unchanged (`--curvetest` 35/35 before and
  after, R 59–330 m, 30–120 km/h, differences ≤ 0.15°).
* **Night environment** (`time_of_day.gd`): moonlight 0.3 → 0.65, night ambient 0.55 → 1.1, night
  sky top (0.035, 0.05, 0.1) / horizon (0.11, 0.145, 0.22), sky energy 0.25 → 0.4; the distance haze
  follows the horizon colour. No material, headlight or dashboard change, no new light. Measured
  (`--nightshots`, mean luminance, low beam): chase verge 0.138 → 0.190, far land 0.103 → 0.149,
  mountains/sky band 0.028 → 0.074; cabin verge 0.057 → 0.092, far land 0.018 → 0.054; truck body
  0.000 → 0.002 (it does not glow); no burnt-out pixels.
* **Size**: not changed (see the first correction round).

### Phase F third correction round: cornering and steering capability (15 Dec 2026)

* **Measured cause** (`--physfmeasure --physfonly=corner`: each speed 30/50/70/80/90/120 km/h held
  7 s at inputs 0.25/0.5/0.7/0.85/1.0, per-axle slip, grip used, load share, tyre force in the body
  frame; plus 0 → 1 ramps):
  1. *The suspension pushed the truck outward.* Each wheel's spring load was applied along the
     body's up axis; in a turn the body rolls outward, so part of that load (about 0.05 g at 0.8 g)
     pushed the truck to the outside of the curve. The tyres made 0.84 g but the path only 0.79 g.
     The same effect pushed the truck forward while the nose dived under braking.
  2. *Weak input mapping.* At 90 km/h inputs 0.25/0.5/0.7 gave only 0.18/0.34/0.46 g (the old
     0.66 g "normal" limit minus understeer), then 0.7 → 0.9 jumped to the grip limit and the last
     10 % drove the front tyres to 11° slip, past their peak (~9.5°): extra lock, no extra turn.
  3. *Grip ceiling (physical, not changed).* Full input saturates the front axle (100 % of its grip)
     while the rear uses ~75 %: a front-heavy tractor (60 % on the front axle) understeers at the
     limit. Grip, tyre curve, weight, CoM, wheelbase and Ackermann were checked and left as they are.
* **Fix.** `load_along_ground_normal` (true): the suspension load acts along the road's normal (a
  road holds the tyre up, perpendicular to its surface). `max_lateral_g` 0.66 → 0.8 (the base range
  of the wheel now reaches the grip the tyres really give), `steer_overlimit_from` 0.7 → 0.8,
  `steer_overlimit_deg` 8 → 4 (the last 20 % reaches the tyre peak instead of passing it). No side
  force added, no grip added.
* **Before → after** (steady, `corner_before/after`): 90 km/h inputs 0.25/0.5/0.7/0.85/1.0:
  0.18/0.34/0.46/0.74/0.79 g → 0.24/0.47/0.61/0.72/0.84 g; full input R 74 → 71 m, front slip
  11.2° → 8.2°, understeer 8.1° → 5.0°; 50 km/h full: 0.78 → 0.83 g, R 24 → 23 m; 30 km/h full
  0.73 → 0.77 g. Rear grip used ≤ 76 %, body slip ≤ 2.1° at speed, 3D wheels = physics (0.00°).
  Map curves (`--curvetest`, 35/35 both): less input for the same curve (R 100 m at 90 km/h
  0.77 → 0.64, now stays in its lane: 1.06 → 0.95 m off; R 59 m at 90 km/h 7.2 → 5.9 m off, still
  too fast for that bend). Lane change ±22 % at 80 km/h: 3.65 → 5.0 m sideways, still settles.
  Braking: 90 → 0 km/h 49.9 → 49.1 m (load along the road instead of the diving body).

### Mercedes 6x4 tractor (17 Dec 2026)

The driving truck is now the Mercedes 6x4 tractor supplied by the project owner (`MercedesModel`,
`scripts/driving/mercedes_model.gd`, model in `assets/models/mercedes_actros/`, built by
`tools/mercedes/build_mercedes.py`). The Scania models stay in the project (VehicleConfig
`visual_model`: `scania_interior`, `scania_s730`) and give exactly the old 4x2 truck
(`VehicleConfig.use_scania_geometry()`).

* Outside the Mercedes body, inside the Scania cab interior (dashboard, live instrument cluster, GPS,
  steering wheel, seats) fitted in the Mercedes cab; the Mercedes' own dashboard, steering wheel and
  seats are hidden. Headlamp spots and lamp faces moved onto the Mercedes lamps.
* Physics with three axles (order FL, FR, RL, RR, RL2, RR2): wheelbase 3.977 m to the middle of the
  tandem, tandem spacing 1.290 m, tracks 2.109 / 1.795 m, mass 9 000 kg (61 % on the front axle),
  both rear axles driven (6x4), rear load and rear anti-roll split over the rear axles.
* Tandem: a rigid tandem scrubs in a tight turn (the two axles point along different radii). Two
  measured effects: `tandem_scrub` 0.3 (the side force acts at a point 70 % of the way toward the
  tandem middle: tyre and suspension compliance) and `tandem_equalise` (per side the two rear axles
  share their load equally, as a walking-beam / leaf-spring tandem does).
* Tests: rear slip is measured at the tandem middle (`rear_slip_deg`), per-axle slip reported;
  a 6x4 steering reference table; the ASR check ignores wheels on the curved face of a speed bump.
* Workshop: the Mercedes offers only what it can show: cab paint (the carpaint body), rim colour
  (chrome parts of the wheels), window tint, headlamp tone and the interior (dashboard, seats, trim
  = the Mercedes inner cab shell, steering wheel, screens, cab light). No livery, accessories, chassis
  paint, grille or visor (those parts exist only on the Scania); empty categories are hidden.
* Drawing cost (the original has 534 644 triangles, the Scania 4x2 about 126 000 in view): the
  build tool simplifies the mesh (2 mm error, 360 246 triangles) and merges the pieces of one
  material per node; the parts behind the cab (`*_rear`, the 4 rear wheels) are not drawn in the
  cab camera (`MercedesModel.set_cab_view`, from `driving_main`); the shadow is drawn from coarse
  shadow-only copies (14 744 triangles), the detailed meshes cast none. Measured on the PC
  (triangles of the truck per frame, picture / shadow): chase 232k/232k → 197k/8k, cab
  353k/354k → 77k/11k. Not measured on the phone.

## Performance (target: stable 30 FPS on the Infinix GT30 Pro)

* Frame rate capped at 30 FPS by default (the menu switches to 60); physics stays at 60 Hz with
  interpolation, so motion is smooth at 30 FPS.
* Vehicle script ≈ 0.1 ms per physics tick (desktop CPU, 2.3 GHz Xeon; `--drivetest` measures it).
* Interface ≈ 40 draw calls for all 27 controls: each control's shapes are one cached triangle
  batch plus its text (a first version drew each shape separately: ≈ 290 draw calls). Controls
  redraw only when their state changes; the instrument cluster's needles and lamps at 15 Hz, its
  dial face only on resize; the steering wheel turns by transform without rebuilding.
* Whole frame ≈ 60–70 draw calls in the chase view (≈ 190k primitives, mostly the truck + shadow).
* One shadowed sun (orthogonal, 35 m), no SSAO/SSR/glow/volumetrics. Headlights: 2 spot lights,
  shadows off, only when switched on.
* If the phone falls short: lower the shadow distance or turn shadows off on `Sun`, lower MSAA,
  then reduce physics to 50 Hz in Project Settings.

## Tests

```
# physics, drivetrain, audio logic, CPU cost (57 checks)
godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
# cameras, every control, multitouch, pause, hill-hold, cruise, layout editor, screen sizes,
# real-time audio, exit (71 checks; needs a display, e.g. xvfb-run)
godot --path truck_inspection --rendering-method mobile --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=/abs/dir
```

Exit code 0 = pass. Details and results in [`TESTING.md`](TESTING.md).

## Limitations / not verified

* Not run on a real phone: frame rate, heat, touch feel and the safe-area layout are untested.
* Sounds not checked by ear; the recordings' real engine speeds are unknown, so the reference rpm
  for pitch (idle 600, running 1,100) are assumptions (`EngineAudio.idle_ref_rpm`, `running_ref_rpm`).
* No trailer, no damage, no traffic, no clutch pedal (by design), no gyroscope steering yet.
* Wipers are pending (no separate wiper parts in the model). The fuel gauge is display only.
  No indicator ticking sound (no such recording was supplied).
* Screenshots: on Android they go to Pictures/TruckDrive when the system allows it, otherwise to
  the app's private storage (path shown on screen) – not checked on the phone.
* Collision shapes are two boxes (cab, frame) – a simplified collision, no damage model.

## Scania cab model, phase 2 (2026-12-05)
* Visual model `"scania_interior"`: "Scania Truck+Interior" (jsa201077, CC BY 4.0), regrouped from the
  untouched original by `tools/cabina/build_scania_interior.py` (same triangles / UVs / textures).
  The physics is unchanged: wheel positions, collision, suspension, drivetrain and the F4 settings
  come from `VehicleConfig`; the model is fitted to them (scale 0.0746 from the tyre radius; its
  own wheelbase is 7.5 cm longer, so its rear wheels are drawn 7.5 cm forward of their arches).
* Cab: 11 interior parts (`INT_*`, phase-1 templates in `docs/cabina_scania_interior/`) with the
  original atlas texture and UVs, non-metallic; headliner and floor in plain colours; the steering
  wheel (`VolanteCabina`) turns with the road wheels (18:1); column and stalks stay still.
* Cabin camera: on the model's driver's eye (seat cushion + 0.79 m sitting eye height, 0.17 m in front
  of the backrest): (0.62, 2.67, 1.28) m in the truck frame, 22 cm higher and 18 cm further forward
  than before, pitch −12° (was −19.5°). The S730 / tractor keep the old camera.
* `CabFillLight` (`scripts/driving/cab_fill_light.gd`): one soft, shadowless light in the cab that only
  lights the interior parts (render layer 11) and follows the scene's sun (off at night): without
  global illumination the interior was almost black.
* Not yet (phase 3): working GPS screen, dashboard buttons, instruments, mirror reflections.

## Scania cab, textures V2 (2026-12-05)
* `VehicleConfig.cabin_textures`: `"v2"` (default) or `"original"` (phase-2 look). Switchable at run
  time (`TruckModel.set_cabin_textures`); the original files are untouched (tests check their MD5).
* V2 interior atlas on the 11 `INT_*` parts only (copies of their materials, original UVs); the exterior
  keeps the original atlas.
* Three new dashboard panels (built by `tools/cabina/build_scania_interior.py`, own 0..1 UVs, laid on
  the dashboard face, projected from the driver's eye, 4 mm in front of it):
  `PANEL_cuadro` (instrument cluster, centred on the sight line through the top opening of the steering
  wheel, 27×15 cm), `PANEL_gps` (GPS screen shell, centred on the model's baked screen, 19×13 cm),
  `PANEL_mandos` (control panel, below the GPS screen, 18×11 cm). Their images are put on by
  `TruckModel` (referencing them from the glTF hung the Mobile renderer). The two screens are unshaded
  (backlit: the artwork as it is, ×0.9); the control panel is lit by the cab light.
* Live instrument cluster (`CabInstrumentCluster`, 768×384 viewport at 20 Hz): the V2 artwork plus the
  needles (0–3000 rpm, 0–120 km/h, 270° dials measured on the artwork), speed and gear. Display only.
* Steering wheel: pivot on the rim centre (circle fit, 0.1 mm), turning about the column axis; it was
  ~5 cm off and wobbled. Ratio 20:1 (3.9 turns lock to lock); a critically damped follower
  (`steering_wheel_smooth_s` 0.05 s) smooths it; steady state exact, centres with the road wheels.
  Wheel and column tilted 7° down (the wheel 2.8 cm lower) so the cluster is seen through the wheel.
* Cabin camera: eye on the steering column (was 3.4 cm to the side) and 0.80 m above the seat's
  sitting surface (phase 2 measured from the top of the cushion: 2 cm higher): (0.59, 2.65, 1.28) m.
* Not yet: GPS map/route (the screen shows the static shell), buttons do nothing (artwork only), warning
  lamps / fuel / air gauges of the cluster, mirror reflections.
