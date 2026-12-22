"""Blaze Barracuda — Вулканический разлом, Epic. Огненная барракуда: стальная челюсть, вдоль спины бежит пламя.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/blaze_barracuda/build.py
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
kit = fishkit.Kit("blaze_barracuda", {"Main": "#5A2436", "Light": "#FFC86B", "Iris": "#6FFFE0", "Flame": "#FF9A2E", "Jaw": "#8F98A8"}, OUT, 15000)
sh.trunk(kit, -0.7, 0.98, 0.14, 0.13, 0.42, 0.88, 0, 0.3)
kit.blob((0, -0.6, 0.04), (0.23, 0.29, 0.21))
for k in range(8):
    t = k / 7
    kit.blob((0, -0.78 - 0.5 * t, 0.06), (0.165 - 0.08 * t, 0.09, 0.09 - 0.03 * t))
sh.cheeks(kit, 0.14, -0.6, -0.05, 0.13)
sh.pair(kit, (0.17, -0.32, -0.06), (0.42, -0.04, -0.14), 0.075, 0.045)
sh.pair(kit, (0.08, 0.3, -0.13), (0.18, 0.48, -0.26), 0.065, 0.035, 0.032, 0)
sh.forked(kit, 0.96, 0.36, 0.46, 0.12, 0.05, thick=0.04)
body = kit.fuse("Body", tris=5000, voxel=0.0175, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.1), {s: (s * 0.84, -0.5, 0.2) for s in (-1, 1)}, (0.13, 0.135, 0.055))
for k in range(9):  # железная челюсть
    t = k / 8
    kit.blob((0, -0.66 - 0.66 * t, -0.105 + 0.015 * t * t), (0.17 - 0.085 * t, 0.095, 0.062 - 0.012 * t), None, "Jaw")
for s in (-1, 1):
    for t in (0.12, 0.42, 0.72):
        kit.blob((s * (0.165 - 0.08 * t), -0.66 - 0.66 * t, -0.1), (0.026, 0.026, 0.026), None, "Jaw")
kit.rigid(kit.fuse("Jaw", tris=1000, voxel=0.0135, smooth_iterations=1, group="Jaw", mat="Jaw"), "Body")
made = []
for s in (-1, 1):
    for k in range(7):
        t = k / 6
        made.append(kit.ellipsoid("_tooth", (s * (0.135 - 0.075 * t), -0.8 - 0.46 * t, -0.03 + 0.012 * (k % 2)), (0.018, 0.02, 0.055), "Shine", None, 7, 4))
kit.rigid(kit.join(made, "Teeth"), "Body")
for k in range(15):  # пламя вдоль спины
    t = k / 14
    y = -0.44 + 1.32 * t
    L = 0.24 + 0.13 * math.sin(k * 2.3) + 0.1 * math.sin(math.pi * t)
    base = Vector((0, y, 0.2 - 0.09 * t))
    pts = sh.spline([base, base + Vector((0.03 * math.sin(k * 1.7), 0.09, L * 0.5)), base + Vector((0.05 * math.sin(k * 2.9), 0.22, L))], 6)
    kit.tube([(q, 0.085 * (1 - i / 6) + 0.014) for i, q in enumerate(pts)], "Flame")
flame = kit.fuse("Flame", tris=2300, voxel=0.0165, smooth_iterations=2, group="Flame", mat="Flame")
WEIGHTS = sh.bend(0.1, 0.85)
sh.follow(kit, flame, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    rel = z + noise(p * 4, 2) * 0.02
    color = sh.shade(color, rel, "#2A1226", colors["Light"], (0.03, 0.16), (-0.03, -0.12))
    vee = np.mod((y - 0.9 * np.abs(z)) / 0.16, 1)
    chev = pk.glowline(vee - 0.5, 0.12) * step(-0.1, -0.03, rel) * step(-0.4, -0.3, y) * step(0.96, 0.88, y)
    color = mix(color, rgb("#FF5A1F"), step(0.1, 0.5, chev))
    color = mix(color, rgb("#FFE06B"), step(0.6, 1.0, chev))
    fins = np.clip(step(1.0, 1.08, y) + step(0.19, 0.25, np.abs(x)) + step(-0.17, -0.22, z) * step(0.2, 0.26, y), 0, 1)
    tone = mix(np.tile(rgb("#FF4F1F"), (len(p), 1)), rgb("#FFE36B"), step(0.2, 0.42, np.maximum(np.abs(x) - 0.05, np.abs(z))))
    color = color * (1 - fins[:, None]) + tone * fins[:, None]
    color = pk.blush(color, p, (0.19, -0.66, -0.04), 0.07, 0.8, "#FF6F6F")
    t = (z - 0.14) / 0.42
    tone = mix(np.tile(rgb("#FFF9C0"), (len(p), 1)), rgb("#FFC22E"), step(0.05, 0.35, t))
    tone = mix(tone, rgb("#FF4F1F"), step(0.4, 0.95, t))
    sh.tint(tone, which, "Flame", color, height, rough, 0.12)
    tone = mix(np.tile(rgb("#9AA4B4"), (len(p), 1)), rgb("#4A4F60"), step(-0.1, 0.5, noise(p * 9, 3)) * 0.6)
    tone = mix(tone, rgb("#FFB03C"), pk.glowline(noise(p * 6, 5), 0.04) * 0.7)
    sh.tint(tone, which, "Jaw", color, height, rough, 0.18)
    sh.white(which, "Teeth", color, height, "#FFF8E0")
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.3, 1.3), WEIGHTS, paint, body)
