"""Stingray — Причал, Rare. Скат-блинчик: круглый, в солнечных пятнах, с хвостиком-шнурком.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/stingray/build.py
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
kit = fishkit.Kit("stingray", {"Main": "#7F92E8", "Light": "#FFFFFF", "Iris": "#FF8F3C"}, OUT, 5000)
for k in range(17):  # круглый диск с волной по краю
    a = k / 17 * TAU
    kit.blob((math.cos(a) * 0.42, -0.1 + math.sin(a) * 0.4, 0.0), (0.27, 0.26, 0.1))
    kit.blob((math.cos(a) * 0.66, -0.1 + math.sin(a) * 0.6, 0.035 * math.sin(a * 5)), (0.15, 0.15, 0.045))
kit.blob((0, -0.1, 0.02), (0.5, 0.52, 0.15))
kit.blob((0, -0.24, 0.09), (0.26, 0.32, 0.13))
for s in (-1, 1):
    kit.blob((s * 0.16, -0.36, 0.17), (0.13, 0.14, 0.12))
    sh.fin(kit, (s * 0.1, 0.46, 0.0), (s * 0.26, 0.66, 0.0), 0.1, 0.075, 0.036, 2, 5)
kit.tube([((0, 0.42, 0.02), 0.09), ((0, 0.8, 0.04), 0.05), ((0, 1.12, 0.08), 0.036), ((0, 1.24, 0.12), 0.05)])
body = kit.fuse("Body", tris=4100, voxel=0.019)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.16, -0.36, 0.17), (s * 0.4, -0.74, 0.5)) for s in (-1, 1)}, (0.115, 0.13, 0.05), far=0.7)
kit.smile(skin, sh.grin(0.17, 0.0, 0.7), 0.017)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    r = np.hypot(x, y + 0.1)
    top = step(-0.25, 0.1, n[:, 2])
    color = mix(color, rgb("#5A5FD0"), step(0.5, 0.0, r) * 0.7)
    color = mix(color, rgb("#8FE0FF"), step(0.55, 0.78, r) * step(0.62, 0.5, y) * 0.8)
    spots = pk.freckles(p * np.array((1, 1, 0.3), np.float32), 0.15, 5, 0.75) * top * step(-0.55, -0.42, y)
    color = mix(color, rgb("#FFD84A"), spots * 0.95)
    height += spots * 0.007
    color = mix(color, rgb(colors["Light"]), (1 - top) * step(0.62, 0.5, y))
    tail = step(0.55, 0.66, y)
    color = mix(color, rgb("#FFD84A"), tail * step(0.2, 0.6, np.sin(y * 34)))
    return pk.blush(color, p, (0.24, -0.56, 0.05), 0.085, 0.85), height, rough


kit.finish(sh.bones(-0.4, 0.35, 1.2), sh.bend(0.4, 0.8), paint, body)
