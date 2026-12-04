# Driving mode (`scenes/driving.tscn`)

The driving mode uses the same **generic tractor unit** model ("Tractor Unit" by vinish.dev,
CC BY 4.0) and the supplied generic engine recordings. It is **not** an authentic Scania S 770 V8:
the model, the engine sounds and all vehicle numbers below (mass, torque curve, gear ratios) are
generic values for a 4x2 tractor unit, not manufacturer data.

![Chase view](screenshots/63_driving_chase_moving.jpg)
![Cabin view](screenshots/61_driving_cabin.jpg)

## Getting there

Run the project (main scene = inspection) → **Drive** (bottom right). **INSPECT** (top right),
**Esc** or the Android **back** button return to the inspection scene.

## Controls

| Action | Touch | Keyboard |
|---|---|---|
| Steer | on-screen steering wheel (bottom left, ±450° = full lock; releases back to centre) | A / D |
| Accelerate / brake | GAS / BRAKE pedals (bottom right; pressure = how far up the pedal you touch) | W / S |
| Parking brake | PARK (toggle) | Space |
| Engine start / stop | ENGINE | E |
| Selector | P / R / N / D | P / R / N / F |
| Manual shift | + / − (switches to manual) | X / Z |
| Auto / manual | AUTO / MANUAL | T |
| Horn | HORN (hold) | H |
| Camera | CAMERA: chase → cabin → wheel | C |
| Look around / zoom | drag on empty screen; pinch in chase view | mouse drag / wheel |
| Frame-rate cap | 30 FPS / 60 FPS button (top left) | – |

All controls are multi-touch: steering, both pedals and a camera drag work at the same time.
Pressing GAS in D or R with the parking brake on releases it (drive-away assist).

## How it works

| File | Role |
|---|---|
| `scripts/driving/driving_main.gd` | builds UI, sound, input; frame cap (30 FPS default), back button, physics interpolation on only in this scene |
| `vehicle_config.gd` | `VehicleConfig` resource: every tuning number, editable in the inspector on `Truck` |
| `truck_vehicle.gd` | `RigidBody3D`: ray-cast suspension, anti-roll bars, tyre solver, steering, brakes, ABS, ASR, aero |
| `truck_wheel.gd` | per-wheel state and visual transform (steer, spin, compression) |
| `truck_drivetrain.gd` | engine (torque curve, idle governor, starter, stall), automatic clutch, 12+R gearbox, auto/manual shifting, limiters |
| `vehicle_input.gd` | touch actions + keyboard → vehicle and drivetrain |
| `driving_camera.gd` | chase / cabin / wheel cameras |
| `driving_hud.gd` | speed, gear, rpm bar, lamps (PARK, ENGINE OFF, STARTING, ABS, ASR, LIMIT) – redrawn at 10 Hz |
| `engine_audio.gd` | rpm/load-driven cross-fade of the two steady engine loops; start, stop, turbo, air brake, horn, reverse beeper |
| `ui/touch_*.gd` | steering wheel, pedals, buttons, layout (safe-area margins on phones) |
| `test_track.gd` | flat ground, 1 km road, 8 % hill, speed bumps, cone slalom, skid-pad ring (procedural, no assets) |

Physics: custom, not `VehicleBody3D`. Jolt, 60 Hz. Each tick: suspension springs (preloaded to
the static axle load, so the truck rests at the model's ride height) → drive and brake torques →
a whole-body sequential-impulse tyre solve (6 iterations; exact brake-hold so the truck parks on
the 8 % hill; slipping clutch solved as a torque-limited link; lateral force capped by a simple
Pacejka curve inside a friction circle). Steering is Ackermann and rate-limited; the maximum
angle shrinks with speed to keep below ~0.6 g lateral.

Measured in the tests (generic values, flat road, unladen tractor): 0–50 km/h ≈ 7.6 s; braking
from 50 km/h ≈ 14.5 m; limiter holds ≈ 89 km/h; parked on 8 % moves < 2 cm.

## Performance (target: stable 30 FPS on the Infinix GT30 Pro)

* Frame rate capped at 30 FPS by default (the button toggles 60); physics stays at 60 Hz with
  interpolation, so motion is smooth at 30 FPS.
* Vehicle script ≈ 0.13 ms per physics tick (desktop CPU, 2.3 GHz Xeon; `--drivetest` measures it).
* ≈ 60–76 draw calls with the UI; ≈ 185k primitives in chase view (mostly the truck + shadow).
* One shadowed sun (orthogonal, 35 m), no SSAO/SSR/glow/volumetrics; ground and road are shaders,
  the cones a single MultiMesh. The HUD redraws at 10 Hz.
* If the phone falls short: lower the shadow distance or turn shadows off on `Sun`, lower MSAA,
  then reduce physics to 50 Hz in Project Settings.

## Tests

```
# physics, drivetrain, audio logic, CPU cost (57 checks)
godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
# cameras, touch controls, real-time audio, exit (30 checks; needs a display, e.g. xvfb-run)
godot --path truck_inspection --rendering-method mobile --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=/abs/dir
```

Exit code 0 = pass. Details and results in [`TESTING.md`](TESTING.md).

## Limitations / not verified

* Not run on a real phone: frame rate, heat, touch feel and the safe-area layout are untested.
* Sounds not checked by ear; the recordings' real engine speeds are unknown, so the reference rpm
  for pitch (idle 600, running 1,100) are assumptions (`EngineAudio.idle_ref_rpm`, `running_ref_rpm`).
* No trailer, no damage, no traffic, no clutch pedal (by design), no gyroscope steering yet.
* Collision shapes are two boxes (cab, frame) – a simplified collision, no damage model.
