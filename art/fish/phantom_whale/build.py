"""Phantom Whale — The Underworld, Secret. Кит-призрак: на спине стоит светящийся город мёртвых с башнями, из дыхала бьют души.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/phantom_whale/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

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

kit = fishkit.Kit("phantom_whale", {"Main": "#3B2A8C", "Town": "#8C84C8", "Soul": "#5CFFE0", "Iris": "#5CFFE0"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.66, 0.26, 0.36, 0.74, 1.02, 0.02, 0.4, 0.75)
kit.blob((0, -0.6, 0.02), (0.6, 0.56, 0.52))
kit.blob((0, -0.86, -0.1), (0.5, 0.34, 0.34))
kit.tube([((0, 0.48, 0.0), 0.24), ((0, 0.9, 0.14), 0.12)])
for s in (-1, 1):
    kit.fin([((s * 0.56 * t, 0.92 + 0.34 * t * t, 0.16 + 0.12 * t), 0.17 - 0.06 * t) for t in [k / 8 for k in range(9)]], 0.065, 2)
    kit.fin([((s * (0.5 + 0.56 * t), -0.34 + 0.5 * t, -0.2 - 0.16 * t), 0.18 - 0.07 * t) for t in [k / 8 for k in range(9)]], 0.065, 2)
body = kit.fuse("Body", tris=5600, voxel=0.0255, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.72, 0.02), {s: (s * 0.84, -0.54, 0.02) for s in (-1, 1)}, (0.13, 0.15, 0.06))
kit.smile(skin, sh.grin(0.2, -0.2, 0.9), 0.024)
WINDOWS = []
for x, y, w, h in ((0, -0.06, 0.15, 0.62), (0.24, -0.16, 0.1, 0.34), (-0.25, -0.02, 0.11, 0.42), (0.18, 0.18, 0.1, 0.46), (-0.16, 0.26, 0.09, 0.28), (0.04, 0.38, 0.08, 0.22)):  # башни
    top = 0.42 + h
    sh.box(kit, (x, y, 0.34 + h / 2), (w * 0.8, w * 0.8, h / 2 + 0.1), None, "Town")
    for k in range(5):  # остроконечная крыша
        kit.blob((x, y, top + 0.02 + 0.06 * k), (w * (1.15 - 0.23 * k), w * (1.15 - 0.23 * k), 0.05), None, "Town")
    WINDOWS.append((x, y, w, top))
kit.rigid(kit.fuse("Town", tris=3600, voxel=0.0205, smooth_iterations=1, group="Town", mat="Town"), "Body")
SOULS = [Vector((0.0, -0.62, 0.82)), Vector((-0.26, -0.6, 1.06)), Vector((0.26, -0.56, 1.16))]
kit.tube([((0, -0.62, 0.5), 0.07), ((0, -0.62, 0.72), 0.06)], "Soul")
for q in SOULS:
    kit.blob(q, (0.115, 0.11, 0.12), None, "Soul")
    kit.tube([(q, 0.09), (q + Vector((-q.x * 0.3, 0.1, -0.16)), 0.03)], "Soul")
kit.rigid(kit.fuse("Soul", tris=1100, voxel=0.021, smooth_iterations=1, group="Soul", mat="Soul"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#241660"), step(0.1, 0.4, z + 0.06 * noise(p * 3, 4)))
    belly = step(-0.12, -0.2, z) * step(0.5, 0.36, y) * step(0.66, 0.6, ax)
    color = mix(color, rgb("#C9BDFF"), belly)
    color = mix(color, rgb("#7A68D0"), belly * step(0.6, 0.85, np.cos(x * 48)))
    r, a = np.hypot(y - 0.1, z + 0.02), np.arctan2(z + 0.02, y - 0.1)
    rune = np.maximum(step(0.03, 0.02, np.abs(r - 0.24)), step(0.8, 0.92, np.cos(a * 3)) * step(0.24, 0.22, r)) * step(0.36, 0.42, ax) * step(0.7, 0.6, ax)
    color = mix(color, rgb("#5CFFE0"), rune)
    tips = np.clip(step(1.08, 1.22, y) + step(0.86, 0.98, ax), 0, 1)
    color = mix(color, rgb("#5CFFE0"), tips)
    town = mix(sh.flat(p, colors["Town"]), rgb("#5E56A0"), step(0.7, 0.9, np.cos(z * 60)))
    for cx, cy, w, top in WINDOWS:
        mine = (np.abs(x - cx) < w * 1.25) & (np.abs(y - cy) < w * 1.25)
        roof = mine & (z > top - 0.03)
        town[roof] = rgb("#6A2FC8")
        u = np.where(np.abs(n[:, 0]) > np.abs(n[:, 1]), y - cy, x - cx)
        lit = mine & (z < top - 0.06) & (np.abs(u) < w * 0.34) & (np.mod(z - top + 0.2, 0.17) < 0.1) & (np.abs(n[:, 2]) < 0.5) & (z > 0.5)
        town[lit] = rgb("#5CFFE0")
    sh.tint(town, which, "Town", color, height, rough, 0.7)
    soul = sh.flat(p, colors["Soul"])
    for q in SOULS:
        for s in (-1, 1):
            soul = mix(soul, rgb("#1A1050"), step(0.5, 0.65, pk.near(p, (q.x + s * 0.045, q.y - 0.11, q.z + 0.02), (0.025, 0.05, 0.035))))
    sh.tint(soul, which, "Soul", color, height, rough, 0.1)
    return pk.blush(color, p, (0.44, -1.0, -0.12), 0.1, 0.85, "#FF7FC8"), height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.2), sh.bend(0.3, 1.0), paint, body)
