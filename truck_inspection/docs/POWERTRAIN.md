# Engines, gearboxes and the speed limiter (phase C, 14 Dec 2026)

Code: `scripts/game/powertrain.gd` (data and `Powertrain.apply`), `scripts/game/limiter_menu.gd`
(pause menu page), `GameState` (applies the fitted parts and keeps the limiter in the save),
`TruckDrivetrain` (torque converter, gearbox change, no shift hunting), `VehicleConfig` (stock
curve, torque converter values). Tests: `scripts/game/powertrain_test.gd` (`--powertest`).

Not changed: steering, suspension, brakes, tyres, mass, weight transfer, camera, controls, map,
model, catalogue (names, prices, ratios, torque limits), protected files, CI, `export_presets.cfg`.

## How it works

`Powertrain.apply(config, setup, limiter_on, limiter_kmh)` writes into the truck's
`VehicleConfig` the values the drivetrain reads every physics tick. Nothing is applied when the
engine is stronger than the gearbox allows or a retarder is added to a gearbox that has one.
Called when the world attaches the truck and after every confirmed order.

### Engine curves (generic, built the same way for every engine)

From the catalogue power (hp, metric) and peak torque:

1. rising torque from 500 rpm to the plateau (the family's shape);
2. full torque until torque × speed = rated power;
3. constant power up to 1 900 rpm (rated speed);
4. governor: the torque falls to 0 at 2 250 rpm (L6) / 2 200 rpm (V8); the throttle is cut at
   `max_rpm` (L6 2 100, V8 2 050). No power past the cut-off.

Engine braking (`engine_friction` + `engine_friction_per_rpm` × rpm) and the engine inertia grow
with √(torque / 2 200): exactly the project values for the stock engine. All values are
**estimates for a game**, not the data of any real engine.

| Engine | hp | N·m | full torque | peak power | cut-off | engine braking (N·m) |
|---|---|---|---|---|---|---|
| L6 420 | 420 | 2 100 | 1 100–1 405 rpm | 309 kW at 1 450 rpm | 2 100 | 87.9 + 0.0879/rpm |
| L6 450 (stock) | 450 | 2 200 | 1 100–1 437 | 331 kW at 1 550 | 2 100 | 90.0 + 0.0900/rpm |
| L6 475 | 475 | 2 300 | 1 100–1 450 | 350 kW | 2 100 | 92.0 + 0.0920/rpm |
| L6 510 | 510 | 2 500 | 1 100–1 433 | 375 kW | 2 100 | 95.9 + 0.0959/rpm |
| L6 520 | 520 | 2 600 | 1 100–1 405 | 383 kW | 2 100 | 97.8 + 0.0978/rpm |
| L6 580 | 580 | 2 800 | 1 100–1 455 | 427 kW | 2 100 | 101.5 + 0.1015/rpm |
| V8 625 | 625 | 3 000 | 950–1 463 | 460 kW | 2 050 | 105.1 + 0.1051/rpm |
| V8 750 Custom | 750 | 3 600 | 950–1 463 | 552 kW | 2 050 | 115.1 + 0.1151/rpm |
| V8 750 Open Exhaust | 750 | 3 550 | 950–1 484 | 552 kW | 2 050 | 114.3 + 0.1143/rpm |
| V8 770 Custom | 770 | 3 700 | 950–1 462 | 567 kW | 2 050 | 116.7 + 0.1167/rpm |

The complete curve points of every engine are printed by the test (`POWERTEST: info engine …`).
The stock engine's curve is also the `VehicleConfig` default (the stand-alone driving scene and
its tests). Before phase C the default curve peaked at 325 kW (441 hp) at 1 525 rpm.

### Gearboxes

Ratios and torque limits from the catalogue; the axle (2.85) is the same for every gearbox (it is
not a catalogue part).

| Gearbox | gears | ratios | reverse | max input | shift | other |
|---|---|---|---|---|---|---|
| 12-speed direct (stock) | 12 | 14.93 … 1.00 (project values) | 13.0 | 2 800 N·m | 0.7 s | retarder built in (2 500 N·m) |
| 12-speed overdrive | 12 | 11.64 … 0.77 (estimated) | 10.1 (est.) | 3 300 N·m | 0.7 s | retarder optional |
| 6-speed automatic | 6 | 4.70, 2.21, 1.53, 1.00, 0.76, 0.67 (estimated) | 4.8 (est.) | 2 400 N·m | 0.25 s | torque converter ×1.9 at stall, ×1 at 85 % speed ratio, lock-up; downshift point 800 rpm |
| 16-speed overdrive | 16 | 11.72 … 0.69 (estimated) | 10.2 (est.) | 3 800 N·m | 0.6 s | retarder optional |

Every gearbox works in automatic (D) and manual (+/−). The automatic shifting no longer
downshifts into a gear it would leave at once (needed by the 6-speed's big steps; the other
gearboxes' shift points are unchanged by this rule).

### Speed limiter

Pause menu → SPEED LIMITER…: ON / OFF, −5 / +5 km/h (40–180). Default 120 km/h, saved in the
game (`[settings]`). Off = `speed_limit_kmh` is infinite: no cap at all, the engine, the gears
and the air drag give the top speed. The reverse limit (12 km/h) and the retarder's downhill
speed (90 km/h, its own setting) stay.

## Known limits

- The cab and HUD speedometers and the V8 sound are in protected files
  (`ui_dashboard.gd`, `cab_instrument_cluster.gd`, `engine_audio.gd`) and were not changed: the
  dials may not show speeds above their scale with the limiter off, and every engine sounds like
  the current one.
- The workshop screen (buying in the game) is phase D: until then purchases happen only in code
  (tests).
- Not tested on a phone.
