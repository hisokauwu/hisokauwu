#!/usr/bin/env python3
"""Write the Android-oriented import settings into Godot's .import files.

Run AFTER Godot has generated the .import files once (godot --headless --import),
then run the import again so the new settings take effect.

  * Textures (assets/textures and the textures Godot extracted from the GLB):
      VRAM compressed (ETC2/ASTC on Android, BPTC/S3TC on desktop), mipmaps on,
      normal maps flagged as normal maps (RG compression), max size 1024.
  * Audio: WAV stays QOA-compressed (Godot default, ~1/5 of PCM size).
      Steady engine clips loop forward; loop points are chosen inside the steady part
      (before the fade-out at the end of the recordings) at matching zero crossings,
      so the seam does not click. All other clips are one-shots (loop disabled).
  * GLB: node-type name suffixes disabled (see comment in main()).
Source files are never touched; only the *.import sidecar files are edited.
"""
import glob
import os
import re
import subprocess

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# file -> (search start for loop_begin [s], search centre for loop_end [s])
LOOPS = {
    "assets/audio/engine/Idling Truck 02.wav": (0.05, 5.45),
    "assets/audio/engine/Motor de camión funcionando.wav": (0.30, 7.70),
    "assets/audio/engine/Motor V8.wav": (0.0, 1.98),
}


def set_params(path, values):
    text = open(path, encoding="utf-8").read()
    for k, v in values.items():
        pat = re.compile(r"^" + re.escape(k) + r"=.*$", re.M)
        line = f"{k}={v}"
        text = pat.sub(line, text) if pat.search(text) else text.rstrip("\n") + "\n" + line + "\n"
    open(path, "w", encoding="utf-8").write(text)


def pcm(path):
    sr = int(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=sample_rate",
                             "-of", "csv=p=0", path], capture_output=True, text=True).stdout.split()[0])
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-f", "f32le", "-"],
                         capture_output=True).stdout
    return np.frombuffer(raw, np.float32), sr


def loop_points(path, begin_s, end_s):
    x, sr = pcm(path)
    b0 = int(begin_s * sr)
    # begin: first upward zero crossing after b0
    b = b0 + int(np.argmax((x[b0:-1] <= 0) & (x[b0 + 1:] > 0)))
    # end: upward zero crossing near end_s whose slope best matches the slope at b
    lo, hi = int((end_s - 0.06) * sr), min(int((end_s + 0.02) * sr), len(x) - 2)
    cand = np.where((x[lo:hi] <= 0) & (x[lo + 1:hi + 1] > 0))[0] + lo
    slope_b = x[b + 1] - x[b]
    e = int(cand[np.argmin(np.abs((x[cand + 1] - x[cand]) - slope_b))]) + 1
    return b, e, abs(float(x[e] - x[b])), sr


def main():
    os.chdir(ROOT)
    tex = glob.glob("assets/textures/**/*.png.import", recursive=True) + \
        glob.glob("assets/models/*.jpg.import") + glob.glob("assets/models/*.png.import")
    for f in tex:
        is_normal = "normal" in os.path.basename(f).lower()
        set_params(f, {
            "compress/mode": 2,
            "compress/normal_map": 1 if is_normal else 0,
            "mipmaps/generate": "true",
            "process/size_limit": 1024,
            "detect_3d/compress_to": 0,
        })
        print("texture", f, "normal" if is_normal else "")
    # GLB: Godot's node-type suffix rule turns the node "Steering_Wheel" into a VehicleWheel3D
    # renamed "Steering" (suffix "_wheel"). Disable it so the GLB hierarchy is imported as authored.
    set_params("assets/models/tractor-unit.glb.import", {"nodes/use_node_type_suffixes": "false"})
    print("model assets/models/tractor-unit.glb: node type suffixes disabled")
    for f in glob.glob("assets/audio/**/*.import", recursive=True):
        src = f[:-len(".import")]
        if src.endswith(".wav"):
            if src in LOOPS:
                b, e, jump, sr = loop_points(src, *LOOPS[src])
                set_params(f, {"edit/loop_mode": 2, "edit/loop_begin": b, "edit/loop_end": e, "compress/mode": 2})
                print(f"loop  {src}: {b / sr:.3f}s -> {e / sr:.3f}s (seam step {jump:.4f})")
            else:
                set_params(f, {"edit/loop_mode": 1, "compress/mode": 2})
                print("once ", src)
        else:  # ogg / mp3
            set_params(f, {"loop": "false"})
            print("once ", src)


if __name__ == "__main__":
    main()
