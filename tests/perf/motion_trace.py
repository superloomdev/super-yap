"""Record with `screencapture -x -v -V 3 -R<x>,<y>,<w>,<h> out.mov`,
then pass `0 0 <w> <h> 2` — the recording is already cropped; needs
numpy, Pillow and ffmpeg in a local venv.

Motion trace for the pill's quiet line (docs/performance.md "Motion smoothness").

usage: python3 vt-motion.py <recording.mov> <x> <y> <w> <h> [scale]

x y w h: the pill's frame in points, top-left origin (from /tmp/sy-capture.json
or by inspection); scale: backing scale (default 2). Crops a band around the
pill's axis (the vertical centre), limited to the tail zone (x 36..150 pt),
and cross-correlates each frame's band against the previous one along x.
Reports the median shift per frame, its standard deviation, and the number of
hitches (frames whose shift differs from the median by more than 0.5 px).
Ideal at 60 Hz for a 33.3 pt/s scroll on a 2x display: ~1.1 px/frame.
"""
import subprocess
import sys
import tempfile
import os
import numpy as np
from PIL import Image

path, x, y, w, h = sys.argv[1], *map(float, sys.argv[2:6])
scale = float(sys.argv[6]) if len(sys.argv) > 6 else 2.0

tmp = tempfile.mkdtemp()
subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, f"{tmp}/f%05d.png"], check=True)
frames = sorted(os.listdir(tmp))

# Band: tail zone x 36..150 pt, 6 pt tall around the axis.
left, right = int((x + 36) * scale), int((x + 150) * scale)
top, bottom = int((y + h / 2 - 3) * scale), int((y + h / 2 + 3) * scale)


def band(name):
    img = Image.open(f"{tmp}/{name}").convert("L")
    arr = np.asarray(img, dtype=np.float64)[top:bottom, left:right]
    return arr.mean(axis=0) - arr.mean()


def shift(a, b, span=6, sub=0.05):
    # Sub-pixel shift of b relative to a by maximising normalised correlation
    # over interpolated offsets.
    best, best_s = -2, 0.0
    xs = np.arange(len(a))
    for s in np.arange(-span, span + sub, sub):
        bi = np.interp(xs + s, xs, b, left=0, right=0)
        c = np.dot(a, bi) / (np.linalg.norm(a) * np.linalg.norm(bi) + 1e-9)
        if c > best:
            best, best_s = c, s
    return best_s


prev = band(frames[0])
shifts = []
for name in frames[1:]:
    cur = band(name)
    shifts.append(shift(prev, cur))
    prev = cur
shifts = np.array(shifts)
median = np.median(shifts)
hitches = int(np.sum(np.abs(shifts - median) > 0.5))
print(f"frames {len(frames)}  median shift {median:.2f} px/frame  "
      f"mean {shifts.mean():.2f}  sigma {shifts.std():.2f}  hitches {hitches}  "
      f"frames with no motion {int(np.sum(np.abs(shifts) <= 0.01))}")
print("per-frame:", " ".join(f"{s:.1f}" for s in shifts))
