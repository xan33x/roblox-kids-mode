"""Ice Angler — Ледяная впадина, Epic. Ледяной удильщик: фонарь-снежинка, хрустальные зубы и морозные иглы.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ice_angler/build.py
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
kit = fishkit.Kit("ice_angler", {"Main": "#3F5FB8", "Light": "#DFF6FF", "Iris": "#6FFFF0", "Ice": "#D8F6FF"}, OUT, 15000)
kit.blob((0, 0.02, 0.0), (0.54, 0.58, 0.52))
kit.blob((0, -0.32, -0.2), (0.54, 0.42, 0.28))
kit.blob((0, -0.38, 0.14), (0.42, 0.34, 0.3))
kit.blob((0, -0.66, -0.3), (0.42, 0.2, 0.1))
kit.blob((0, 0.48, 0.0), (0.26, 0.36, 0.28))
sh.cheeks(kit, 0.36, -0.4, -0.12, 0.2)
sh.fan(kit, 0.74, 0.36, 0.28, 0.1, 0.13, thick=0.04, rows=4)
for s in (-1, 1):
    for dz in (0.14, 0, -0.14):
        sh.fin(kit, (s * 0.46, 0.04, -0.1), (s * 0.8, 0.2, -0.1 + 1.4 * dz), 0.075, 0.06, 0.038, 1, 6)
STALK = sh.spline([(0, -0.1, 0.46), (0, -0.14, 0.84), (0, -0.44, 1.06), (0, -0.8, 0.98)], 10)
kit.tube([(q, 0.058 - 0.002 * i) for i, q in enumerate(STALK)])
body = kit.fuse("Body", tris=7200, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.32, 0.18), {s: (s * 0.78, -0.62, 0.18) for s in (-1, 1)}, (0.145, 0.16, 0.062))
ice = []
for k in range(9):  # хрустальные зубы снизу
    x = -0.32 + 0.08 * k
    at = fishkit.project(skin, Vector((x, 0, -0.21 + 0.5 * x * x)), fishkit.FRONT, 3)
    ice.append(sh.crystal(kit, at + Vector((0, 0.01, 0)), (0, -0.25, 1), 0.17 if k % 2 else 0.12, 0.032))
for x, y, L, r in ((0, 0.14, 0.42, 0.085), (0.12, 0.3, 0.32, 0.07), (-0.12, 0.26, 0.34, 0.07), (0, 0.44, 0.26, 0.06), (0.24, 0.1, 0.28, 0.06), (-0.25, 0.06, 0.28, 0.06)):
    hit = skin.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))[0]
    ice.append(sh.crystal(kit, hit, (x * 2, 0.5, 1), L, r))
tip = STALK[-1] + Vector((0, -0.06, -0.12))
for k in range(6):  # фонарь-снежинка
    a = k / 6 * TAU + TAU / 12
    d = Vector((math.cos(a), 0, math.sin(a)))
    ice.append(sh.crystal(kit, tip + d * 0.03, d, 0.24, 0.036))
    ice.append(sh.crystal(kit, tip + d * 0.13, Vector((math.cos(a + 0.9), 0, math.sin(a + 0.9))), 0.09, 0.02))
    ice.append(sh.crystal(kit, tip + d * 0.13, Vector((math.cos(a - 0.9), 0, math.sin(a - 0.9))), 0.09, 0.02))
kit.rigid(kit.join(ice, "Ice"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    color = mix(color, rgb("#1F2F7A"), step(-0.05, 0.5, z + noise(p * 3, 4) * 0.14) * 0.9)
    color = mix(color, rgb("#8FC8F0"), step(-0.16, -0.42, z) * 0.9)
    frost = step(0.1, 0.5, noise(p * 6, 6) + 0.5 * step(0.2, 0.5, z) - 0.1) * step(0.0, 0.5, n[:, 2])
    color = mix(color, rgb("#F0FCFF"), frost * 0.75)
    glow = pk.freckles(p, 0.12, 5, 0.5) * step(-0.2, -0.05, y) * step(-0.28, -0.15, z) * (1 - frost)
    color = mix(color, rgb("#5FFFF4"), glow * 0.95)
    height += glow * 0.01
    mouth = pk.glowline(z + 0.2 - 0.5 * x * x, 0.035) * step(-0.55, -0.68, y) * step(0.42, 0.36, np.abs(x))
    color = mix(color, rgb("#141B4A"), mouth * 0.95)
    fins = np.clip(step(0.5, 0.57, np.abs(x)) * step(-0.12, 0.0, y) + step(0.8, 0.88, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 52, "#5F8FF0", "#E8FAFF")
    stalk = step(0.54, 0.62, z) * step(0.0, -0.06, y)
    color = mix(color, rgb("#8FC8F0"), stalk * (0.5 + 0.5 * np.cos((z - y) * 60)))
    color = pk.blush(color, p, (0.46, -0.54, -0.08), 0.1, 0.8, "#FF8FD0")
    tone = mix(np.tile(rgb("#8FDCFF"), (len(p), 1)), rgb("#FFFFFF"), step(-0.3, 0.6, n[:, 2] + 0.4 * n[:, 0]))
    lamp = step(0.36, 0.28, np.linalg.norm(p - np.array(tuple(tip), np.float32), axis=1))
    tone = mix(tone, rgb("#EFFFFF"), lamp * 0.8)
    sh.tint(tone, which, "Ice", color, height, rough, 0.04)
    return color, height, rough


kit.finish(sh.bones(-0.4, 0.3, 1.1), sh.bend(0.35, 0.8), paint, body)
