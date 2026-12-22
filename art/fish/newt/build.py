"""Newt — Джунгли водорослей, Uncommon. Тритон-дракончик: волнистый гребень, четыре лапки, огненное пузико.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/newt/build.py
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
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("newt", {"Main": "#3F8FA0", "Light": "#FF9A3C", "Iris": "#FFE04A"}, OUT, 5000)
AXIS = sh.spline([(0, -0.62, 0.1), (0, -0.3, 0.04), (0.02, 0.06, 0.02), (0.12, 0.42, 0.0), (0.04, 0.78, 0.02), (-0.12, 1.1, 0.06)], 21)
RAD = [0.2 + 0.05 * math.sin(math.pi * min(1, i / 20 * 2.0)) - 0.17 * (i / 20) ** 1.3 for i in range(21)]
kit.tube(list(zip(AXIS, RAD)))
kit.blob((0, -0.72, 0.14), (0.31, 0.32, 0.24))
kit.blob((0, -0.92, 0.07), (0.23, 0.17, 0.14))
sh.cheeks(kit, 0.18, -0.82, 0.03, 0.13)
for s in (-1, 1):
    for y, f in ((-0.36, -0.16), (0.24, 0.12)):
        kit.tube([((s * 0.17, y, -0.02), 0.1), ((s * 0.42, y + f * 0.4, -0.05), 0.075), ((s * 0.46, y + f, -0.26), 0.065)])
        for k in (-1, 0, 1):
            kit.tube([((s * 0.46, y + f, -0.27), 0.05), ((s * (0.48 + 0.06 * abs(k)), y + f - 0.13 + 0.02 * abs(k), -0.29), 0.026)]) if k == 0 else kit.tube([((s * 0.46, y + f, -0.27), 0.05), ((s * 0.46 + 0.09 * k, y + f - 0.1, -0.29), 0.026)])
for i in range(1, 21):  # гребень
    h = (0.17 if i < 12 else 0.13) + 0.05 * math.sin(i * 1.9)
    kit.fin([(AXIS[i] + Vector((0, 0.03 * q, RAD[i] * 0.7 + h * q)), 0.075 - 0.025 * q) for q in (0, 0.5, 1)], 0.03, 0)
    if i > 11:
        kit.fin([(AXIS[i] - Vector((0, -0.03 * q, RAD[i] * 0.6 + 0.1 * q)), 0.07 - 0.02 * q) for q in (0, 0.5, 1)], 0.03, 0)
body = kit.fuse("Body", tris=4100, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.18), {s: (s * 0.74, -0.62, 0.2) for s in (-1, 1)}, (0.125, 0.14, 0.055))
kit.smile(skin, sh.grin(0.15, 0.03, 1.1), 0.016)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    a = sh.Spine(p, AXIS, RAD)
    color = mix(color, rgb("#245F78"), step(0.0, 0.5, noise(p * 6, 3)) * 0.6)
    belly = step(-0.2, -0.55, n[:, 2]) * step(0.32, 0.24, np.abs(x - 0.03))
    color = mix(color, rgb(colors["Light"]), belly)
    spots = pk.freckles(p, 0.1, 5, 0.7) * step(1.35, 1.15, a.dist)
    color = mix(color, rgb("#123A50"), spots * 0.85)
    line = pk.glowline(a.lift + 0.22, 0.16) * step(1.3, 1.1, a.dist) * step(-0.56, -0.46, y)
    color = mix(color, rgb("#7FF0FF"), line * 0.8 * (1 - belly))
    crest = step(1.1, 1.3, a.dist) * step(0.12, 0.08, np.abs(x - np.interp(y, [q.y for q in AXIS], [q.x for q in AXIS]))) * step(-0.6, -0.5, y) * step(0.14, 0.2, np.abs(a.lift) / 5)
    color = mix(color, rgb("#FF6F3C"), crest)
    color = mix(color, rgb("#FFD86B"), crest * (0.5 + 0.5 * np.cos(a.along * TAU)) * 0.6)
    feet = step(0.36, 0.44, np.abs(x)) * step(-0.14, -0.22, z)
    color = mix(color, rgb("#FFB03C"), feet)
    return pk.blush(color, p, (0.27, -0.84, 0.03), 0.08, 0.85, "#FF7F7A"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.1), sh.bend(0.25, 0.85), paint, body)
