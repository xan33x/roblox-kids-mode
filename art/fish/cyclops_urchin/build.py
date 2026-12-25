"""Cyclops Urchin — награда за Кракена, Legendary. Морской ёж с одним огромным глазом: видит всё и немного этим гордится.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cyclops_urchin/build.py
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
kit = fishkit.Kit("cyclops_urchin", {"Main": "#5A2FC0", "Light": "#FFD0EC", "Iris": "#FF3F9A", "Spike": "#2A1660"}, OUT, 15000)
kit.blob((0, 0, 0), (0.58, 0.56, 0.56))
kit.blob((0, -0.34, -0.3), (0.34, 0.22, 0.17))
kit.tube([((0.4 * math.cos(a), -0.4 - 0.1 * math.sin(a), 0.1 + 0.4 * math.sin(a)), 0.075) for a in [0.15 + 0.225 * k for k in range(13)]])  # веко
sh.cheeks(kit, 0.32, -0.4, -0.2, 0.15)
LEGS = []
for k in range(6):
    a = (k + 0.5) / 6 * TAU
    c, s = math.cos(a), math.sin(a)
    pts = [(q, 0.11 - 0.006 * i) for i, q in enumerate(sh.spline([(c * 0.3, s * 0.28, -0.4), (c * 0.4, s * 0.38, -0.64), (c * 0.56, s * 0.54, -0.72), (c * 0.66, s * 0.64, -0.6)], 9))]
    kit.tube(pts)
    LEGS.append((a, pts))
body = kit.fuse("Body", tris=6400, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {0: ((0, 0, 0.08), (0, -1, 0.05))}, (0.335, 0.34, 0.13), far=1.4)
kit.smile(skin, sh.grin(0.17, -0.355, 1.4), 0.018)
row = []
for x in (-0.07, 0.07):
    at = fishkit.project(skin, Vector((x, -1, -0.35)), fishkit.FRONT)
    row.append((at + Vector((0, -0.01, 0)), (0, -0.1, -1), 0.085))
kit.rigid(sh.spikes(kit, row, 0.03), "Body")
row, count = [], 118
for i in range(count):  # иглы ровной спиралью по шару, кроме лица и ног
    h = 1 - 2 * (i + 0.5) / count
    a = i * 2.39996
    d = Vector((math.cos(a) * math.sqrt(1 - h * h), math.sin(a) * math.sqrt(1 - h * h), h))
    if d.y < -0.5 or d.z < -0.6 or (d.y < -0.2 and abs(d.x) < 0.75 and d.z < 0.75):
        continue
    long = 0.62 if i % 5 == 0 else 0.42 + 0.06 * (i % 3)
    row.append((Vector((d.x * 0.56, d.y * 0.54, d.z * 0.54)), d, long))
kit.rigid(sh.spikes(kit, row, 0.05, "Spike", "Spike", 7), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    color = mix(color, rgb("#351A8A"), step(-0.1, 0.5, noise(p * 3.6, 3)) * 0.8)
    color = mix(color, rgb("#A04FF0"), step(0.1, 0.6, z) * 0.45)
    dots = pk.freckles(p, 0.11, 6, 0.6) * step(-0.38, -0.25, y)
    color = mix(color, rgb("#5FF0E8"), dots * 0.9)
    height += dots * 0.008
    face = pk.near(p, (0, -0.52, -0.3), (0.34, 0.25, 0.16))
    color = mix(color, rgb(colors["Light"]), np.clip(face * 1.2, 0, 1) * 0.85)
    lid = step(0.125, 0.1, np.abs(np.hypot(x, z - 0.1) - 0.4)) * step(-0.24, -0.31, y) * step(0.06, 0.12, z)
    color = mix(color, rgb("#FF4FA8"), lid * 0.95)
    legs = step(-0.42, -0.56, z)
    color = mix(color, rgb("#FF6FC0"), legs * 0.8)
    color, height = sh.suckers(p, n, LEGS, color, height, legs, "#FFC9EC", "#FFF4FB", "#E0509A", 0.09)
    color = pk.blush(color, p, (0.36, -0.52, -0.2), 0.08, 0.9, "#FF4F8F")
    r = np.linalg.norm(p, axis=1)
    tone = mix(sh.flat(p, "#2A1660"), rgb("#7A3FE0"), step(0.6, 0.8, r))
    tone = mix(tone, rgb("#FF4FB0"), step(0.76, 0.94, r))
    tone = mix(tone, rgb("#FFE9A0"), step(0.96, 1.12, r))
    sh.tint(tone, which, "Spike", color, height, rough, 0.15)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.stand(-0.5, 0.5), sh.still, paint, body)
