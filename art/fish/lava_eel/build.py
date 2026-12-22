"""Lava Eel — Вулканический разлом, Common. Лавовый угорь: чёрная корка, под ней огонь, пламенный гребень.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/lava_eel/build.py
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
kit = fishkit.Kit("lava_eel", {"Main": "#3A2A30", "Light": "#FF9A2E", "Iris": "#FFC22E"}, OUT, 5000)
AXIS = [Vector((0.28 * math.sin(i / 24 * 6.6) * min(1, i / 6), -0.74 + 1.72 * i / 24, 0.0)) for i in range(25)]
RAD = [0.24 - 0.14 * (i / 24) ** 1.4 for i in range(25)]
kit.tube(list(zip(AXIS, RAD)))
head = AXIS[0]
kit.blob(head + Vector((0, -0.08, 0.02)), (0.31, 0.33, 0.27))
kit.blob(head + Vector((0, -0.3, -0.07)), (0.23, 0.16, 0.14))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.17, -0.18, -0.09)), (0.15, 0.16, 0.13))
    sh.fin(kit, AXIS[4] + Vector((s * 0.18, 0, -0.05)), AXIS[4] + Vector((s * 0.42, 0.14, -0.1)), 0.075, 0.05, 0.034, 2, 5)
for i in range(3, 25, 2):  # язычки пламени
    h = 0.15 + 0.06 * (i % 4 == 1)
    base = AXIS[i] + Vector((0, 0, RAD[i] * 0.75))
    kit.fin([(base + Vector((0, 0.1 * q * q, h * q)), 0.085 - 0.06 * q) for q in (0, 0.33, 0.66, 1)], 0.034, 0)
end = AXIS[-1]
for a in (-0.6, 0, 0.6):
    kit.fin([(end + Vector((0, math.cos(a), math.sin(a))) * 0.28 * t, 0.075 - 0.045 * t) for t in [k / 4 for k in range(5)]], 0.034, 0)
body = kit.fuse("Body", tris=4100, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, -0.08, 0.06))), {s: (s * 0.8, -0.58, 0.12) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.14, -0.1, 1.0), 0.016)


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.55)
    a = sh.Spine(p, AXIS, RAD)
    color = mix(color, rgb("#1F161C"), step(0.0, 0.5, noise(p * 6, 2)) * 0.7)
    k = lava(p, 4.6, 0.075, 7) * step(1.2, 1.05, a.dist)
    belly = step(-0.45, -0.8, a.lift)
    k = np.maximum(k, belly * (0.75 + 0.25 * np.cos(a.along * TAU)))
    color = heat(color, k)
    height -= k * 0.012
    rough = np.where(k > 0.4, 0.2, rough)
    flame = step(1.08, 1.25, a.dist) * step(-0.55, -0.45, y)
    tone = mix(np.tile(rgb("#FFE04A"), (len(p), 1)), rgb("#FF5A1F"), step(1.2, 1.9, a.dist))
    color = color * (1 - flame[:, None]) + tone * flame[:, None]
    return pk.blush(color, p, (0.29, float(head.y) - 0.24, -0.08), 0.09, 0.75, "#FF5F4A"), height, rough


kit.finish(sh.bones(-0.7, 0.15, 1.2), sh.bend(0.0, 0.7), paint, body)
