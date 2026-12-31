"""Soul Dolphin — The Underworld, Epic. Дельфин из света: тело тает в огоньки, на лбу спираль, вокруг летают две души.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/soul_dolphin/build.py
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
from mathutils import Vector  # noqa: E402

kit = fishkit.Kit("soul_dolphin", {"Main": "#35D6C4", "Soul": "#EFFFFA", "Iris": "#8A4DFF"}, OUT, 15000)
AXIS = sh.spline([(0, -0.74, 0.0), (0, -0.4, 0.2), (0, 0.0, 0.26), (0, 0.4, 0.12), (0, 0.76, -0.1), (0, 1.02, -0.14)], 22)
RAD = [0.34 * math.sin(math.pi * min(1, (i / 21 + 0.34) / 1.12)) ** 0.8 + 0.05 for i in range(22)]
kit.tube(list(zip(AXIS, RAD)))
kit.blob((0, -0.68, 0.08), (0.34, 0.33, 0.33))
kit.tube([((0, -0.92, -0.04), 0.15), ((0, -1.16, -0.06), 0.11)])
sh.cheeks(kit, 0.17, -0.82, -0.04, 0.14)
kit.fin([((0, 0.02 + 0.3 * t, 0.46 + 0.36 * t), 0.18 - 0.12 * t) for t in [k / 7 for k in range(8)]], 0.055, 0)
sh.pair(kit, (0.26, -0.3, 0.02), (0.66, 0.02, -0.18), 0.13, 0.08, 0.055, 2, 8)
for s in (-1, 1):
    kit.fin([((s * 0.42 * t, 1.0 + 0.26 * t * t, -0.14 + 0.06 * t), 0.13 - 0.05 * t) for t in [k / 7 for k in range(8)]], 0.055, 2)
body = kit.fuse("Body", tris=6500, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.1), {s: (s * 0.78, -0.62, 0.06) for s in (-1, 1)}, (0.13, 0.15, 0.056))
kit.smile(skin, sh.grin(0.1, -0.12, 1.5), 0.019)
souls = []
for k, (at, s) in enumerate((((-0.72, -0.24, 0.5), 1.0), ((0.74, 0.36, 0.56), 0.9), ((0.66, -0.56, -0.44), 0.75))):  # души
    at = Vector(at)
    kit.blob(at, (0.13 * s, 0.13 * s, 0.14 * s), None, "Soul")
    kit.tube([(at + Vector((0, 0.05, 0.02)), 0.11 * s), (at + Vector((0.03, 0.2, 0.08)), 0.07 * s), (at + Vector((0, 0.34, 0.05)), 0.03 * s)], "Soul")
    souls.append(at)
kit.rigid(kit.fuse("Soul", tris=1300, voxel=0.022, smooth_iterations=2, group="Soul", mat="Soul"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    s = sh.Spine(p, AXIS, RAD)
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    color = mix(color, rgb("#1D7FC8"), step(0.2, 0.8, s.lift))
    color = mix(color, rgb("#5B2FB8"), step(0.74, 1.05, s.lift))
    color = mix(color, rgb("#E9FFF8"), step(-0.2, -0.55, s.lift) * step(0.7, 0.5, y))
    r, a = np.hypot(y - 0.0, z - 0.2), np.arctan2(z - 0.2, y)
    wave = step(0.7, 0.92, np.cos(a - r * 26)) * step(0.3, 0.24, r) * step(0.12, 0.18, np.abs(x))
    color = mix(color, rgb("#7BFFE8"), wave)
    color = mix(color, rgb("#7BFFE8"), np.clip(step(0.84, 1.0, y) + step(0.68, 0.76, z) + step(0.48, 0.58, np.abs(x)), 0, 1))
    soul = sh.flat(p, colors["Soul"])
    for at in souls:
        for q in (-1, 1):
            soul = mix(soul, rgb("#3A1C78"), step(0.5, 0.65, pk.near(p, (at.x + q * 0.05, at.y - 0.12, at.z + 0.02), (0.03, 0.06, 0.045))))
        soul = mix(soul, rgb("#6BFFE4"), step(at.y + 0.1, at.y + 0.24, y) * (np.abs(x - at.x) < 0.25) * (np.abs(y - at.y) < 0.45))
    sh.tint(soul, which, "Soul", color, height, rough, 0.2)
    return pk.blush(color, p, (0.27, -0.86, -0.02), 0.085, 0.9, "#FF7FC8"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.15), sh.bend(0.2, 0.9), paint, body)
