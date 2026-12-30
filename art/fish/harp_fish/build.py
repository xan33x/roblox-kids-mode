"""Harp Fish — Затонувший город, Uncommon. Рыба-арфа: спинной плавник и хвост срослись в золотую раму, между ними — светящиеся струны.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/harp_fish/build.py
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

TAU = math.tau
kit = fishkit.Kit("harp_fish", {"Main": "#0B7F8E", "Light": "#FFE4CC", "Iris": "#FFA41F", "Harp": "#FFA41F", "String": "#2FF5D8"}, OUT, 5000)
sh.trunk(kit, -1.0, 0.5, 0.14, 0.26, 0.45, 0.86, 0, 0.16)
kit.blob((0, -0.7, 0.0), (0.31, 0.3, 0.3))
sh.cheeks(kit, 0.18, -0.82, -0.08, 0.15)
kit.tube([((0, 0.42, 0.0), 0.16), ((0, 0.7, 0.03), 0.12), ((0, 0.92, 0.14), 0.1)])
sh.pair(kit, (0.22, -0.46, -0.12), (0.56, -0.16, -0.26), 0.08, 0.125, 0.045, 2, 7, 0.02)
sh.fin(kit, (0, -0.02, -0.24), (0, 0.22, -0.46), 0.09, 0.09, 0.045, 0, 5)
body = kit.fuse("Body", tris=2450, voxel=0.0195, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.08), {s: (s * 0.84, -0.56, 0.1) for s in (-1, 1)}, (0.14, 0.155, 0.06))
kit.smile(skin, sh.grin(0.11, -0.135, 1.6), 0.026)

# --- Арфа: стойка с завитком, волнистая шейка, дека по спине ---
NECK = sh.spline([(0, -0.34, 0.92), (0, -0.12, 0.98), (0, 0.14, 0.86), (0, 0.44, 0.84), (0, 0.74, 0.94), (0, 0.98, 0.84), (0, 1.08, 0.56), (0, 0.98, 0.24)], 26)
kit.tube([(q, 0.082) for q in NECK], "Harp")
sh.curve(kit, [(0, -0.24, 0.18), (0, -0.4, 0.5), (0, -0.34, 0.92)], 0.1, 0.082, 8, "Harp")
for i in range(12):  # завиток-улитка наверху
    t = i / 11
    a, r = 0.4 + t * TAU * 1.0, 0.17 * (1 - 0.75 * t)
    kit.blob((0, -0.44 + math.cos(a) * r, 0.98 + math.sin(a) * r), (0.07, 0.062, 0.062), None, "Harp")
for z, L in ((0.34, 0.36), (0.06, 0.44), (-0.24, 0.36)):  # перья хвоста
    sh.fin(kit, (0, 0.94, 0.2 + z * 0.15), (0, 0.98 + L, 0.24 + z), 0.08, 0.1, 0.05, 0, 6, 0.03, "Harp")
harp = kit.fuse("Harp", tris=1250, voxel=0.0195, smooth_iterations=2, group="Harp", mat="Harp")
WEIGHTS = sh.bend(0.1, 1.0)
sh.follow(kit, harp, WEIGHTS)
STRINGS = [-0.2 + 0.145 * k for k in range(8)]
for y in STRINGS:
    top = min(NECK[2:-4], key=lambda q: abs(q.y - y)).z
    low = 0.1 if y < 0.6 else 0.14
    sh.box(kit, (0, y, (top + low) / 2), (0.02, 0.02, (top - low) / 2), None, "string")
strings = kit.join([o for o in kit.scene.objects if o.name.startswith("_string")], "String")
strings.data.materials.clear()
strings.data.materials.append(kit.mats["String"])
sh.follow(kit, strings, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    rel = z + noise(p * 3, 4) * 0.03 - 0.07 * step(-0.6, -0.76, y)  # мордочка светлее: видна улыбка
    color = sh.shade(color, rel, "#0A5F80", colors["Light"], (0.12, 0.2), (-0.09, -0.13))
    d = sh.scales(y, z, 0.19)
    flank = step(-0.5, -0.42, y) * step(0.6, 0.5, y) * step(-0.06, -0.02, rel)
    color = mix(color, rgb("#45E6CB"), step(0.36, 0.3, d) * flank)
    height += step(0.45, 0.2, d) * flank * 0.008
    fins = np.clip(step(0.27, 0.32, np.abs(x)) * step(-0.52, -0.46, y) + step(-0.24, -0.29, z) * step(-0.12, -0.05, y), 0, 1)
    a = np.where(np.abs(x) > 0.25, np.arctan2(y + 0.5, np.abs(x)), np.arctan2(z, y + 0.2))
    color = mix(color, rgb("#FFA41F"), fins)
    color = mix(color, rgb("#FFCB6B"), fins * step(0.2, 0.7, np.cos(a * 22)) * 0.9)
    color = pk.blush(color, p, (0.27, -0.86, -0.08), 0.085, 0.95, "#FF7F86")
    gold = np.tile(rgb("#FFA41F"), (len(p), 1))
    plume = step(1.1, 1.16, y)
    gold = mix(gold, rgb("#FFBE3C"), np.maximum(plume * step(0.0, 0.5, np.cos(np.arctan2(z - 0.2, y - 0.9) * 22)), step(0.2, 0.7, n[:, 2]) * (1 - plume) * 0.8))
    gold = mix(gold, rgb("#E8472F"), step(0.075, 0.055, np.hypot(y + 0.44, z - 0.98)))
    sh.tint(gold, which, "Harp", color, height, rough, 0.08)
    sh.white(which, "String", color, height, "#2FF5D8")
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.2), WEIGHTS, paint, body)
