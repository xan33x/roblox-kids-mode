"""Walrus — Ледяная впадина, Rare. Морж-добряк: пышные усы-подушки, ледяные бивни, складочки на боках.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/walrus/build.py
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
kit = fishkit.Kit("walrus", {"Main": "#A9775C", "Light": "#FFE8D0", "Iris": "#4FA0D8", "Tusk": "#EAF9FF"}, OUT, 5000)
sh.trunk(kit, -0.7, 0.8, 0.2, 0.36, 0.7, 1.05, 0, 0.22)
kit.tube([((0, -0.36, 0.1), 0.42), ((0, -0.62, 0.3), 0.37)])
kit.blob((0, -0.7, 0.38), (0.36, 0.33, 0.33))
for s in (-1, 1):
    kit.blob((s * 0.14, -0.98, 0.26), (0.18, 0.14, 0.145))
    kit.blob((s * 0.24, -0.76, 0.24), (0.16, 0.17, 0.16))
    kit.fin([((s * (0.38 + 0.36 * t), -0.3 + 0.12 * t, -0.16 - 0.2 * t), 0.14 + 0.0 * t) for t in [k / 6 for k in range(7)]], 0.06, 2)
    kit.fin([((s * (0.08 + 0.26 * t), 0.76 + 0.26 * t, -0.02), 0.12 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.05, 2)
kit.blob((0, -1.02, 0.38), (0.09, 0.07, 0.06))
body = kit.fuse("Body", tris=3800, voxel=0.0215)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.46), {s: (s * 0.68, -0.72, 0.14) for s in (-1, 1)}, (0.1, 0.115, 0.05))
for s in (-1, 1):
    kit.tube([((s * 0.13, -1.0, 0.18), 0.06), ((s * 0.15, -1.03, -0.06), 0.05), ((s * 0.13, -0.98, -0.26), 0.02)], "Tusk")
kit.rigid(kit.fuse("Tusk", tris=420, voxel=0.015, smooth_iterations=1, group="Tusk", mat="Tusk"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    color = mix(color, rgb("#7A4F40"), step(0.05, 0.6, z + noise(p * 3, 2) * 0.12) * 0.7)
    color = mix(color, rgb("#D9A88A"), step(-0.05, -0.3, z) * 0.7)
    fold = pk.glowline(np.sin(y * 17 + np.cos(x * 5) * 0.8), 0.22) * step(-0.38, -0.26, y) * step(0.8, 0.65, y)
    color = mix(color, rgb("#6B4236"), fold * 0.45)
    height -= fold * 0.012
    pad = step(1.05, 0.9, np.sqrt(((ax - 0.14) / 0.18) ** 2 + ((y + 0.98) / 0.15) ** 2 + ((z - 0.26) / 0.145) ** 2))
    color = mix(color, rgb(colors["Light"]), pad)
    dots = pk.glowline(np.hypot(np.mod(x * 20, 1) - 0.5, np.mod(z * 20, 1) - 0.5), 0.2) * pad * step(-1.0, -1.05, y)
    color = mix(color, rgb("#8A5A48"), dots)
    nose = pk.near(p, (0, -1.07, 0.39), (0.08, 0.07, 0.05))
    color = mix(color, rgb("#3A2430"), step(0.35, 0.5, nose))
    color = mix(color, rgb("#8A5A48"), np.clip(step(0.55, 0.7, ax) + step(0.85, 1.0, y), 0, 1) * 0.8)
    color = mix(color, rgb("#F4FCFF"), step(0.55, 0.85, n[:, 2]) * step(0.0, 0.35, noise(p * 5, 6)) * step(-0.3, -0.1, y) * 0.9)  # снежок
    color = pk.blush(color, p, (0.33, -0.84, 0.27), 0.1, 0.8)
    t = which["Tusk"]
    tone = mix(np.tile(rgb("#F2FCFF"), (len(p), 1)), rgb("#7FD0FF"), step(0.0, -0.24, z))
    color[t], height[t], rough[t] = tone[t], 0, 0.08
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.1), sh.bend(0.2, 0.85), paint, body)
