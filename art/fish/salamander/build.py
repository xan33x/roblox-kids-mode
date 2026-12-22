"""Salamander — Вулканический разлом, Rare. Огненная саламандра: чёрный лак, солнечные кляксы и язычок пламени на хвосте.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/salamander/build.py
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
kit = fishkit.Kit("salamander", {"Main": "#241A24", "Light": "#FFC22E", "Iris": "#FF4F3A", "Flame": "#FFB02E"}, OUT, 5000)
AXIS = sh.spline([(0, -0.52, 0.06), (0.03, -0.16, 0.02), (-0.06, 0.24, 0.0), (0.06, 0.6, 0.0), (0.14, 0.88, 0.14), (0.02, 1.04, 0.36)], 22)
RAD = [0.23 + 0.03 * math.sin(math.pi * min(1, i / 21 * 1.8)) - 0.16 * (i / 21) ** 1.2 for i in range(22)]
kit.tube(list(zip(AXIS, RAD)))
kit.blob((0, -0.64, 0.12), (0.34, 0.35, 0.24))
kit.blob((0, -0.84, 0.06), (0.28, 0.2, 0.16))
sh.cheeks(kit, 0.22, -0.74, 0.02, 0.14)
for s in (-1, 1):
    for y, f in ((-0.28, -0.16), (0.34, 0.12)):
        kit.tube([((s * 0.18, y, -0.03), 0.12), ((s * 0.44, y + f * 0.4, -0.06), 0.095), ((s * 0.48, y + f, -0.26), 0.08)])
        for k in (-1, 0, 1):
            e = Vector((s * 0.48 + 0.09 * k, y + f - 0.12, -0.3))
            kit.tube([((s * 0.48, y + f, -0.28), 0.06), (e, 0.045)])
            kit.blob(e, (0.05, 0.05, 0.035))
body = kit.fuse("Body", tris=3650, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.18), {s: (s * 0.68, -0.68, 0.2) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.18, 0.02, 1.0), 0.017)
tip = AXIS[-1]
for r, dz in ((0.095, 0.0), (0.11, 0.08), (0.085, 0.17), (0.055, 0.26), (0.026, 0.34)):
    kit.blob(tip + Vector((0.02 * math.sin(dz * 18), 0.02, dz)), (r, r, r * 1.1), None, "Flame")
for a in range(3):
    q = Vector((math.cos(a * TAU / 3) * 0.075, math.sin(a * TAU / 3) * 0.075, 0.05))
    kit.tube([(tip + q, 0.045), (tip + q * 1.6 + Vector((0, 0, 0.14)), 0.014)], "Flame")
flame = kit.fuse("Flame", tris=520, voxel=0.0145, smooth_iterations=2, group="Flame", mat="Flame")
WEIGHTS = sh.bend(0.15, 0.75)
sh.follow(kit, flame, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    blot = noise(p * np.array((5.5, 4.2, 5.5), np.float32), 4) + 0.35 * noise(p * 11, 6)
    patch = step(0.1, 0.16, blot) * step(-0.35, -0.05, n[:, 2])
    color = mix(color, rgb("#FF7A1F"), step(0.04, 0.1, blot) * step(-0.35, -0.05, n[:, 2]))
    color = mix(color, rgb(colors["Light"]), patch)
    height += patch * 0.005
    color = mix(color, rgb("#5A3440"), step(-0.3, -0.75, n[:, 2]) * 0.8)
    feet = step(-0.2, -0.27, z) * step(0.34, 0.4, np.abs(x))
    color = mix(color, rgb("#FF7A1F"), feet)
    color = pk.blush(color, p, (0.3, -0.84, 0.02), 0.085, 0.95, "#FF5F5A")
    t = (z - tip.z) / 0.32
    tone = mix(mix(np.tile(rgb("#FFFBD0"), (len(p), 1)), rgb("#FFC22E"), step(0.0, 0.4, t)), rgb("#FF4F1F"), step(0.45, 1.0, t))
    sh.tint(tone, which, "Flame", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.15, 1.0), WEIGHTS, paint, body)
