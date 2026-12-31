"""Cauldron Octopus — The Underworld, Epic. Осьминог в ведьмином котле: зелье кипит, одно щупальце держит ложку.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cauldron_octopus/build.py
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
kit = fishkit.Kit("cauldron_octopus", {"Main": "#B44DE8", "Pot": "#2C2A48", "Brew": "#7CF25A", "Spoon": "#C98A4A", "Gold": "#FFB52E", "Iris": "#7CF25A"}, OUT, 15000)
kit.blob((0, 0.0, 0.72), (0.4, 0.4, 0.42))
kit.blob((0, -0.02, 0.42), (0.34, 0.33, 0.24))
sh.cheeks(kit, 0.2, -0.27, 0.52, 0.14)
for k, a in enumerate((-2.5, -0.7, 0.35, 1.2, 1.95, 2.8)):  # щупальца свисают через край
    c, d = math.cos(a), math.sin(a)
    pts = sh.spline([(c * 0.2, d * 0.2, 0.36), (c * 0.52, d * 0.52, 0.4), (c * 0.76, d * 0.76, 0.2), (c * 0.8, d * 0.8, -0.1), (c * 0.98, d * 0.98, -0.24), (c * 1.06, d * 1.06, -0.08)], 14)
    kit.tube([(q, 0.115 * (1 - i / 13) ** 0.7 + 0.035) for i, q in enumerate(pts)])
pts = sh.spline([(0.26, -0.16, 0.4), (0.56, -0.3, 0.52), (0.72, -0.36, 0.82), (0.6, -0.4, 1.04)], 12)
kit.tube([(q, 0.1 * (1 - i / 11) ** 0.7 + 0.045) for i, q in enumerate(pts)])
body = kit.fuse("Body", tris=6500, voxel=0.021, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 0.7), {s: (s * 0.6, -0.8, 0.03) for s in (-1, 1)}, (0.135, 0.16, 0.058))
kit.smile(skin, sh.grin(0.09, 0.47, 2.2), 0.019)
kit.blob((0, 0, -0.14), (0.64, 0.64, 0.5), None, "Pot")
kit.blob((0, 0, 0.18), (0.56, 0.56, 0.14), None, "Pot")
for k in range(26):
    a = k / 26 * TAU
    kit.blob((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.29), (0.1, 0.1, 0.075), None, "Pot")
for k in range(3):
    a = k / 3 * TAU - math.pi / 2 + 0.5
    kit.tube([((math.cos(a) * 0.38, math.sin(a) * 0.38, -0.5), 0.1), ((math.cos(a) * 0.46, math.sin(a) * 0.46, -0.72), 0.075)], "Pot")
kit.rigid(kit.fuse("Pot", tris=2600, voxel=0.024, smooth_iterations=2, group="Pot", mat="Pot"), "Body")
for k in range(9):  # пена и пузыри
    a = k / 9 * TAU
    kit.blob((math.cos(a) * 0.42, math.sin(a) * 0.42, 0.33 + 0.03 * (k % 3)), (0.13, 0.13, 0.09 + 0.02 * (k % 2)), None, "Brew")
for at, r in (((-0.5, -0.3, 0.56), 0.075), ((-0.58, -0.1, 0.78), 0.055), ((0.3, 0.44, 0.68), 0.075), ((-0.36, 0.4, 0.9), 0.055)):
    kit.blob(at, (r, r, r), None, "Brew")
kit.tube([((-0.62, -0.18, 0.28), 0.07), ((-0.66, -0.2, 0.02), 0.055)], "Brew")
kit.rigid(kit.fuse("Brew", tris=1400, voxel=0.023, smooth_iterations=2, group="Brew", mat="Brew"), "Body")
kit.tube([((0.46, -0.44, 0.72), 0.036), ((0.66, -0.42, 1.18), 0.036)], "Spoon")
kit.blob((0.71, -0.42, 1.3), (0.1, 0.07, 0.13), None, "Spoon")
kit.rigid(kit.fuse("Spoon", tris=450, voxel=0.019, smooth_iterations=1, group="Spoon", mat="Spoon"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    r = np.hypot(x, y)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#7A28C0"), step(0.9, 1.1, z) * step(0.44, 0.4, r))
    color = mix(color, rgb("#FFC2F2"), pk.freckles(p, 0.2, 4, 0.4) * step(0.84, 0.92, z) * step(0.44, 0.4, r))
    color = mix(color, rgb("#FFC2F2"), step(0.0, -0.5, n[:, 2]) * step(0.5, 0.6, r) * 0.9)
    pot = mix(sh.flat(p, colors["Pot"]), rgb("#46436E"), step(0.2, 0.6, noise(p * 5, 3)))
    a = np.arctan2(x, -y)
    u, v = a / 0.36, (z + 0.12) / 0.2
    skull = np.maximum(step(1, 0.9, np.hypot(u, v - 0.15)), step(0.55, 0.5, np.abs(u)) * step(-1.15, -1.1, v) * step(0, -0.1, v))
    skull *= 1 - np.clip(step(0.3, 0.26, np.hypot(np.abs(u) - 0.42, v - 0.1)) + step(0.12, 0.1, np.abs(u)) * step(0.16, 0.12, np.abs(v + 0.4)), 0, 1)
    pot = mix(pot, rgb(colors["Gold"]), skull)
    pot = mix(pot, rgb("#6A66A0"), step(0.22, 0.26, z))
    sh.tint(pot, which, "Pot", color, height, rough, 0.3)
    sh.tint(mix(sh.flat(p, colors["Brew"]), rgb("#D8FF7A"), pk.freckles(p, 0.15, 9, 0.5)), which, "Brew", color, height, rough, 0.1)
    sh.tint(sh.flat(p, colors["Spoon"]), which, "Spoon", color, height, rough, 0.7)
    return pk.blush(color, p, (0.26, -0.34, 0.54), 0.085, 0.9, "#FF6FA8"), height, rough


kit.finish(sh.octo_bones(), sh.still, paint, body)
