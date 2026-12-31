"""Key Eel — The Underworld, Common. Угорь-ключ: на хвосте золотая бородка, на голове кольцо с сердечком.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/key_eel/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, rgb, step  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("key_eel", {"Main": "#FFB42E", "Light": "#FFEBA6", "Iris": "#8A4DFF"}, OUT, 5000)
AXIS = sh.spline([(0, -0.6, 0.12), (0, -0.24, -0.06), (0, 0.1, -0.1), (0, 0.42, 0.12), (0, 0.74, 0.16), (0, 1.1, 0.0)], 22)
RAD = [0.27 - 0.13 * min(1, i / 9) for i in range(22)]
kit.tube(list(zip(AXIS, RAD)))
kit.blob((0, -0.64, 0.12), (0.31, 0.32, 0.31))
sh.cheeks(kit, 0.15, -0.78, 0.0, 0.13)
RING = [(0.3 * math.sin(a), -0.4 + 0.12 * math.cos(a), 0.62 - 0.26 * math.cos(a)) for a in [k / 20 * TAU for k in range(21)]]
kit.tube([(q, 0.075) for q in RING])
for y, d in ((0.72, 0.34), (0.9, 0.24), (1.08, 0.36)):  # бородка ключа
    kit.tube([((0, y, 0.1), 0.08), ((0, y, 0.1 - d), 0.08)])
sh.pair(kit, (0.22, -0.4, 0.0), (0.46, -0.24, -0.1), 0.09, 0.08, 0.05, 2, 5)
body = kit.fuse("Body", tris=4300, voxel=0.0195, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.64, 0.16), {s: (s * 0.66, -0.76, 0.06) for s in (-1, 1)}, (0.12, 0.14, 0.055))
kit.smile(skin, sh.grin(0.085, -0.02, 2.4), 0.019)


def paint(which, p, n, colors):
    x, y, z = p.T
    s = sh.Spine(p, AXIS, RAD)
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    color = mix(color, rgb("#D9780F"), step(-0.1, -0.7, s.lift))
    color = mix(color, rgb(colors["Light"]), step(0.45, 0.85, s.lift) * step(0.4, 0.34, z))
    band = step(0.6, 0.9, np.cos(s.along * 1.05)) * step(-0.42, -0.34, y) * step(0.72, 0.66, y)
    color = mix(color, rgb("#7A35D8"), band)
    ring = step(0.4, 0.46, z) * step(-0.1, -0.2, y)
    color = mix(color, rgb("#FFC94A"), ring)
    gem = pk.near(p, (0, -0.42, 0.9), (0.12, 0.2, 0.11))
    color = mix(color, rgb("#4CF5D8"), step(0.35, 0.5, gem))
    color = mix(color, rgb("#4CF5D8"), step(-0.16, -0.2, z) * step(0.62, 0.68, y))
    return pk.blush(color, p, (0.23, -0.82, 0.02), 0.08, 0.9, "#FF6F6A"), height, rough


kit.finish(sh.bones(-0.6, 0.1, 1.15), sh.bend(0.05, 0.7), paint, body)
