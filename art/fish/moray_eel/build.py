"""Moray Eel — Риф, Rare. Мурена-леопард: высоко поднятая голова, ворчливая пасть с зубками, пятнистая шкура.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/moray_eel/build.py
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
kit = fishkit.Kit("moray_eel", {"Main": "#FFC93A", "Light": "#FFF3C8", "Iris": "#3FD0A8"}, OUT, 5000)
AXIS = sh.spline([(0, -0.56, 0.5), (0, -0.44, 0.16), (0.02, -0.16, -0.16), (0.2, 0.16, -0.24), (0.1, 0.5, -0.24), (-0.14, 0.76, -0.2), (-0.06, 1.02, -0.1)], 25)
RAD = [0.2 + 0.05 * math.sin(math.pi * min(1, i / 24 * 1.7)) - 0.15 * (i / 24) ** 1.8 for i in range(25)]
kit.tube(list(zip(AXIS, RAD)))
head = Vector((0, -0.66, 0.6))
kit.blob(head, (0.26, 0.3, 0.24))
kit.blob(head + Vector((0, -0.28, 0.0)), (0.18, 0.22, 0.12))
kit.blob(head + Vector((0, -0.24, -0.2)), (0.16, 0.22, 0.07))
sh.cheeks(kit, 0.17, head.y - 0.02, head.z - 0.12, 0.13)
for s in (-1, 1):
    kit.tube([(head + Vector((s * 0.07, -0.46, 0.06)), 0.045), (head + Vector((s * 0.09, -0.54, 0.13)), 0.024)])
for i in range(1, 25):  # спинной плавник-лента
    d = (AXIS[min(i + 1, 24)] - AXIS[i - 1]).normalized()
    up = (Vector((0, 0, 1)) - d * d.z)
    up = (up if i > 9 else up + Vector((0, 0.9, 0.0))).normalized()
    kit.fin([(AXIS[i] + up * (RAD[i] * 0.7 + 0.15 * q), 0.085 - 0.02 * q) for q in (0, 0.5, 1)], 0.032, 0)
body = kit.fuse("Body", tris=3950, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0.0, 0.05))), {s: (s * 0.8, -0.58, 0.16) for s in (-1, 1)}, (0.115, 0.125, 0.05))
made = []
for s in (-1, 1):
    for k in range(4):
        made.append(kit.ellipsoid("_tooth", head + Vector((s * (0.13 - 0.02 * k), -0.18 - 0.075 * k, -0.105)), (0.02, 0.022, 0.045), "Shine", None, 7, 4))
kit.rigid(kit.join(made, "Teeth"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    a = sh.Spine(p, AXIS, RAD)
    color = mix(color, rgb("#F08F1F"), step(0.0, 0.9, a.lift) * 0.5)
    big = pk.freckles(p, 0.17, 3, 0.95)
    color = mix(color, rgb("#5A2F1F"), big)
    small = pk.freckles(p, 0.085, 8, 0.5) * (1 - big)
    color = mix(color, rgb("#8A4A26"), small * 0.85)
    height -= big * 0.004
    crest = step(1.1, 1.3, a.dist) * step(-0.46, -0.38, y)
    color = mix(color, rgb("#2FC8B8"), crest)
    color = mix(color, rgb("#C8FFF0"), crest * (0.5 + 0.5 * np.cos(a.along * TAU)) * 0.6)
    h = np.array(tuple(head), np.float32)
    mouth = step(0.075, 0.045, np.abs(z - h[2] + 0.115)) * step(h[1] - 0.05, h[1] - 0.12, y)
    color = mix(color, rgb("#E84F6A"), mouth)
    color = pk.blush(color, p, (0.25, h[1] - 0.1, h[2] - 0.12), 0.08, 0.8, "#FF6F6A")
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.1, 1.1, -0.2), sh.bend(0.05, 0.75), paint, body)
