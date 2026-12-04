# Audio

**None of these recordings is an authentic Scania S 770 V8 recording.** They are generic truck /
diesel sounds; one (`Aceleración de motor diésel.wav`) is tagged as an Iveco *van* engine. The UI
says so in the Audio tab.

Files are byte-identical copies of the archive (`docs/SHA256SUMS.txt`), organised by category:

```
assets/audio/
  engine/       Idling Truck 02.wav            loop   0.050 – 5.414 s
                Motor de camión funcionando.wav loop  0.301 – 7.671 s
                Motor V8.wav                   loop   0.001 – 1.946 s  (name unverified: not proven V8)
                Engine Start Truck 08.wav      one-shot
                Engine Shutdown Truck 07.wav   one-shot
                Motor acelerando.wav           one-shot (rev)
                Aceleración de motor diésel.wav one-shot (22 s, van)
                Motor_diesel_funcionando_y_acelerando.ogg  one-shot reference (3 min, very quiet, +18 dB trim)
  turbo/        Turbo Blow Off.mp3             one-shot
  brakes/       Air Brake Truck 01.wav         one-shot
  horn/         Horn Blast Truck 10.wav        one-shot
  environment/  Passing Truck 03.wav, Gravel Road Truck 09.wav   one-shots (both fade in/out)
  effects/      Cargo Door Truck 05.wav, Dump Bed Truck 06.wav,
                Windshield Wiper.mp3, download.wav (= reverse beeper ≈ 2.9 kHz)
```

## Looping rules

* Only the three clips measured as **steady** (level within 1.5 dB of the median across the clip)
  loop. Loop points sit before each clip's fade-out, at upward zero crossings with matching slope,
  so the seam does not click (`tools/configure_imports.py`). Verified at runtime: the autotest
  prints `loop=true` only for those three and `loop=false` for the other 14.
* The **start** clip is never looped: *Start* plays `Engine Start Truck 08.wav` once, and when it
  ends the selected steady loop starts (state machine in `scripts/audio_bank.gd`). *Stop* fades the
  loop out in 0.4 s and plays the shutdown clip.
* Rev clips, turbo, brake, horn, environment and effects are one-shots.

## Import / Android

* WAV: imported with Godot's QOA compression (≈ 1/5 of PCM size, cheap to decode); MP3/OGG as-is.
* Gain trims are applied by the players (`GAIN_DB` in `audio_bank.gd`), never to the files.
* Playback uses plain `AudioStreamPlayer`s (no 3D positioning yet; that belongs to the driving phase).

## Not verified here

The container has no sound card, so playback was tested logically (streams load, loop flags,
engine state machine *off → starting → running → stopping → off*) but nobody **listened** to the
result. Please listen on the phone, especially to the loop seams.
