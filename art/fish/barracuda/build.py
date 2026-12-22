"""Barracuda — Глубокая синева, Uncommon. Барракуда-торпеда: длинная челюсть, частокол зубов и хитрый взгляд.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/barracuda/build.py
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
kit = fishkit.Kit("barracuda", {"Main": "#8FB0C8", "Light": "#FFFFFF", "Iris": "#FFE03A"}, OUT, 5000)
sh.trunk(kit, -0.72, 0.98, 0.13, 0.11, 0.4, 0.86, 0, 0.3)
kit.blob((0, -0.62, 0.03), (0.21, 0.28, 0.19))
for k in range(8):
    t = k / 7
    kit.blob((0, -0.78 - 0.44 * t, 0.045), (0.155 - 0.085 * t, 0.085, 0.085 - 0.03 * t))
    kit.blob((0, -0.76 - 0.52 * t, -0.075 + 0.0 * t), (0.14 - 0.075 * t, 0.085, 0.055 - 0.012 * t))
sh.cheeks(kit, 0.13, -0.62, -0.05, 0.12)
sh.fin(kit, (0, -0.02, 0.16), (0, 0.14, 0.36), 0.09, 0.035)
sh.fin(kit, (0, 0.52, 0.12), (0, 0.68, 0.32), 0.1, 0.035)
sh.fin(kit, (0, 0.52, -0.12), (0, 0.68, -0.32), 0.1, 0.035)
sh.pair(kit, (0.16, -0.34, -0.05), (0.34, -0.12, -0.1), 0.06, 0.045)
sh.forked(kit, 0.96, 0.34, 0.4, 0.11, 0.05)
body = kit.fuse("Body", tris=3800, voxel=0.0165, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.09), {s: (s * 0.84, -0.5, 0.18) for s in (-1, 1)}, (0.115, 0.12, 0.05))
made = []
for s in (-1, 1):
    for k in range(6):
        t = k / 5
        made.append(kit.ellipsoid("_tooth", (s * (0.125 - 0.075 * t), -0.82 - 0.38 * t, -0.012 - 0.018 * (k % 2)), (0.017, 0.018, 0.045), "Shine", None, 7, 4))
kit.rigid(kit.join(made, "Teeth"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    rel = z + noise(p * 4, 2) * 0.02
    color = sh.shade(color, rel, "#2F4F78", colors["Light"], (0.03, 0.13), (-0.03, -0.1))
    vee = np.mod((y - 0.9 * np.abs(z - 0.02)) / 0.15, 1)
    chev = step(0.42, 0.3, np.abs(vee - 0.5)) * step(-0.05, 0.02, rel) * step(-0.4, -0.3, y) * step(0.96, 0.88, y)
    color = mix(color, rgb("#1F3355"), chev * 0.7)
    spots = pk.freckles(p, 0.09, 6, 0.4) * step(0.0, -0.06, rel) * step(-0.14, -0.1, rel) * step(-0.3, -0.2, y)
    color = mix(color, rgb("#1F2A3F"), spots * 0.85)
    mouth = step(0.042, 0.02, np.abs(z + 0.022)) * step(-0.72, -0.8, y)
    color = mix(color, rgb("#C8405F"), mouth * 0.9)
    fins = np.clip(step(0.19, 0.25, np.abs(z)) * step(0.0, 0.06, y) + step(1.0, 1.07, y) + step(0.17, 0.22, np.abs(x)), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 62, "#3F6F9F", "#D8F0FF")
    color = mix(color, rgb("#FFFFFF"), step(1.22, 1.3, y + 0.0 * z))
    color = pk.blush(color, p, (0.18, -0.68, -0.05), 0.07, 0.75)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.3, 1.3), sh.bend(0.1, 0.85), paint, body)
