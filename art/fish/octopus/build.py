"""Octopus — Причал, Rare. Осьминожка-шарик: круглая голова, короткие завитки, бантик из морской звезды.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/octopus/build.py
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
kit = fishkit.Kit("octopus", {"Main": "#FF7A3F", "Light": "#FFE3D0", "Iris": "#3F8FFF", "Star": "#FFE14A"}, OUT, 5000)
kit.blob((0, 0.06, 0.62), (0.52, 0.5, 0.5))
kit.blob((0, 0.0, 0.26), (0.4, 0.38, 0.26))
sh.cheeks(kit, 0.26, -0.3, 0.42, 0.16)
ARMS = sh.tentacles(kit, 8, 0.14, 0.52, 0.36, 0.15, curl=0.36, tip=0.045, sway=0.07)
body = kit.fuse("Body", tris=3800, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 0.6), {s: (s * 0.5, -0.86, 0.02) for s in (-1, 1)}, (0.15, 0.17, 0.065))
kit.smile(skin, sh.grin(0.09, 0.37, 2.4), 0.017)
at = Vector((0.24, -0.02, 1.02))
for k in range(5):
    a = k / 5 * TAU
    kit.tube([(at, 0.07), (at + Vector((math.cos(a) * 0.15, math.sin(a) * 0.14, -0.05 * math.cos(a) + 0.02)), 0.04)], "Star")
kit.rigid(kit.fuse("Star", tris=420, voxel=0.014, smooth_iterations=2, group="Star", mat="Star"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    color = mix(color, rgb("#E8452F"), step(0.5, 1.05, z + noise(p * 4, 2) * 0.12) * 0.7)
    rings = pk.freckles(p, 0.2, 7, 0.6) * step(0.2, 0.35, z) * step(-0.35, -0.15, y)
    inner = pk.freckles(p, 0.2, 7, 0.6)
    color = mix(color, rgb("#3FB8FF"), rings)
    color = mix(color, rgb("#FFC24A"), pk.freckles(p, 0.11, 3, 0.4) * step(0.3, 0.45, z) * (1 - inner) * 0.8)
    arms = step(0.22, 0.05, z) * step(0.3, 0.4, np.hypot(x, y))
    color, height = sh.suckers(p, n, ARMS, color, height, arms, colors["Light"], "#FFFFFF", "#FF8FA0", 0.11)
    color = pk.blush(color, p, (0.36, -0.42, 0.43), 0.1, 0.85)
    tone = mix(np.tile(rgb("#FFE14A"), (len(p), 1)), rgb("#FFF8D0"), pk.freckles(p, 0.05, 2, 0.8))
    sh.tint(tone, which, "Star", color, height, rough, 0.4)
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, sh.octo_bones(), sh.octo_weights), paint, body)
