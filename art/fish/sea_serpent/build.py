"""Sea Serpent — Глубокая синева, Mythic. Морской змей: дуги над водой, веерные уши, жемчужные чешуи.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sea_serpent/build.py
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
kit = fishkit.Kit("sea_serpent", {"Main": "#2F8FD8", "Light": "#FFF0C8", "Iris": "#FFCF3B"}, OUT, 15000)
AXIS = sh.spline([(0, -0.62, 0.56), (0, -0.5, 0.16), (0, -0.3, -0.26), (0, -0.02, -0.3), (0, 0.22, 0.06), (0, 0.46, 0.12), (0, 0.66, -0.22), (0, 0.88, -0.34), (0, 1.1, -0.1), (0, 1.2, 0.18)], 34)
RAD = [0.2 + 0.05 * math.sin(math.pi * min(1, i / 33 * 1.6)) - 0.16 * (i / 33) ** 1.8 for i in range(34)]
kit.tube(list(zip(AXIS, RAD)))
head = Vector((0, -0.72, 0.66))
kit.blob(head, (0.29, 0.3, 0.26))
kit.blob(head + Vector((0, -0.28, -0.06)), (0.21, 0.22, 0.15))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.16, -0.12, -0.1)), (0.15, 0.16, 0.12))
    kit.blob(head + Vector((s * 0.08, -0.46, 0.0)), (0.05, 0.05, 0.045))
    kit.tube([(head + Vector((s * 0.12, 0.04, 0.2)), 0.065), (head + Vector((s * 0.2, 0.16, 0.4)), 0.045), (head + Vector((s * 0.16, 0.34, 0.5)), 0.02)])
    for k in range(4):  # веер-ухо
        d = Vector((s * 0.72, 0.6, 0.45 - 0.32 * k)).normalized()
        kit.fin([(head + Vector((s * 0.2, 0.06, 0.0)) + d * 0.36 * q, 0.05 + 0.04 * q) for q in [j / 5 for j in range(6)]], 0.03, 0 if k in (0, 3) else 1)
for i in range(3, 32, 2):  # гребень
    d = (AXIS[i + 1] - AXIS[i - 1]).normalized()
    up = Vector((0, -d.z, d.y))
    base = AXIS[i] + up * RAD[i] * 0.7
    size = 0.2 * (1 - 0.5 * i / 33)
    kit.fin([(base + (up + d * 0.45) * size * q, 0.075 - 0.045 * q) for q in (0, 0.33, 0.66, 1)], 0.03, 0)
for a in (-0.75, 0, 0.75):
    q = Vector((0, math.sin(a), math.cos(a)))
    kit.fin([(AXIS[-1] + q * 0.3 * t, 0.05 + 0.045 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.032, 0)
body = kit.fuse("Body", tris=9800, voxel=0.0175, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0.02, 0.05))), {s: (s * 0.82, -0.56, 0.14) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.14, head.z - 0.11, 0.9), 0.016)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    a = sh.Spine(p, AXIS, RAD)
    body_mask = step(1.35, 1.1, a.dist) * step(0.2, 0.3, np.linalg.norm(p - np.array(tuple(head), np.float32), axis=1))
    color = mix(color, rgb("#7A4FE0"), step(0.2, 0.9, a.k / 33.0) * 0.8)
    color = mix(color, rgb("#163E8F"), step(0.2, 0.9, a.lift) * body_mask * 0.7)
    belly = step(-0.35, -0.62, a.lift) * body_mask
    u, v = a.along * 0.9, np.arctan2(a.side, a.lift) * 2.6 + (np.floor(a.along * 0.9) % 2) * 0.5
    scale = np.hypot(np.mod(u, 1) - 0.5, np.mod(v, 1) - 0.5)
    flank = body_mask * (1 - belly)
    color = mix(color, rgb("#A8F0FF"), step(0.26, 0.05, scale) * flank * 0.75)
    height -= step(0.38, 0.5, scale) * flank * 0.007
    color = mix(color, rgb(colors["Light"]), belly)
    plate = pk.glowline(np.mod(a.along, 1) - 0.5, 0.12) * belly
    color = mix(color, rgb("#E0A860"), plate * 0.7)
    height -= plate * 0.009
    h = np.array(tuple(head), np.float32)
    crest = step(1.15, 1.4, a.dist) * step(-0.45, -0.35, y) * step(0.35, 0.22, np.abs(x))
    ear = step(0.27, 0.34, np.abs(x)) * step(-0.72, -0.66, y)
    color = sh.stripes(color, height, np.clip(crest + ear, 0, 1), (y * 0.7 + z) * 60, "#FF6FA8", "#FFE08A")
    horn = step(0.2, 0.27, z - h[2]) * step(0.27, 0.22, np.abs(x)) * step(-0.72, -0.66, y) * step(-0.2, -0.28, y)
    color = mix(color, rgb("#FFF6DC"), horn)
    return pk.blush(color, p, (0.27, h[1] - 0.17, h[2] - 0.1), 0.09, 0.8), height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.3), sh.bend(-0.05, 0.8), paint, body)
