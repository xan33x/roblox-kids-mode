"""Cerberus Shark — The Underworld, Legendary. Акула о трёх головах: у каждой свой ошейник и своё настроение, хвост горит фиолетовым.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cerberus_shark/build.py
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
kit = fishkit.Kit("cerberus_shark", {"Main": "#7A66C8", "Gold": "#FFB52E", "Iris": "#FFC21F"}, OUT, 15000)
sh.trunk(kit, -0.5, 0.66, 0.2, 0.32, 0.72, 0.95, 0.04, 0.3, 0.8)
HEADS = {0: Vector((0, -0.98, 0.26)), -1: Vector((-0.6, -0.78, 0.04)), 1: Vector((0.6, -0.78, 0.04))}
for s, h in HEADS.items():
    kit.tube([((s * 0.16, -0.32, 0.06), 0.28), (tuple(h + Vector((0, 0.18, 0))), 0.24)])
    kit.blob(h, (0.28, 0.31, 0.26))
    kit.blob(h + Vector((s * 0.06, -0.26, -0.03)), (0.19, 0.2, 0.15))
    for q in (-1, 1):  # уши
        sh.fin(kit, h + Vector((q * 0.15, 0.04, 0.2)), h + Vector((q * 0.23, 0.1, 0.42)), 0.1, 0.045, 0.055, 1, 5)
kit.tube([((0, 0.5, 0.02), 0.18), ((0, 0.86, 0.04), 0.1)])
sh.pair(kit, (0.34, -0.1, -0.12), (0.9, 0.22, -0.32), 0.17, 0.09, 0.055, 2, 8)
kit.fin([((0, 0.06 + 0.32 * t, 0.4 + 0.42 * t), 0.21 - 0.14 * t) for t in [k / 7 for k in range(8)]], 0.058, 0)
kit.fin([((0, 0.86 + 0.4 * t, 0.06 + 0.52 * t), 0.15 - 0.07 * t) for t in [k / 7 for k in range(8)]], 0.055, 0)
kit.fin([((0, 0.86 + 0.24 * t, 0.02 - 0.32 * t), 0.13 - 0.06 * t) for t in [k / 6 for k in range(7)]], 0.055, 0)
body = kit.fuse("Body", tris=8000, voxel=0.0225, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {f"{s}{q}": (tuple(h + Vector((0, 0, 0.05))), (q * 0.75 + s * 0.12, -0.66, 0.12)) for s, h in HEADS.items() for q in (-1, 1)}, (0.115, 0.13, 0.05), far=0.6)
row = []
for s, h in HEADS.items():  # улыбки зубками
    for k in (-1, 1):
        row.append((h + Vector((s * 0.08 + k * 0.09, -0.41, -0.12)), (0, -0.15, -1), 0.1))
kit.rigid(sh.spikes(kit, row, 0.035), "Body")
for s, h in HEADS.items():  # ошейники
    c = h + Vector((-s * 0.1, 0.24, -0.01))
    d = (h - Vector((s * 0.16, -0.32, 0.06))).normalized()
    a, b = d.cross(Vector((0, 0, 1))).normalized(), Vector((0, 0, 1))
    b = a.cross(d)
    kit.tube([(c + (a * math.cos(q) + b * math.sin(q)) * 0.27, 0.05) for q in [k / 20 * TAU for k in range(21)]], "Gold")
    kit.blob(c - b * 0.33, (0.075, 0.05, 0.075), None, "Gold")
kit.rigid(kit.fuse("Gold", tris=1700, voxel=0.021, smooth_iterations=1, group="Gold", mat="Gold"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.25)
    color = mix(color, rgb("#4A3A90"), step(0.12, 0.4, z + noise(p * 3, 4) * 0.06))
    color = mix(color, rgb("#E9DEFF"), step(-0.05, -0.14, z - 0.05 * step(0.4, 0.3, ax) * step(-0.6, -0.7, y) * 4) * step(0.66, 0.5, y) * step(0.62, 0.5, ax - np.clip(-y - 0.4, 0, 1) * 1.2))
    for s, h in HEADS.items():  # пламя на лбу
        color = mix(color, rgb("#C04DFF"), step(0.5, 0.66, pk.near(p, (h.x, h.y + 0.06, h.z + 0.28), (0.07, 0.17, 0.1))))
        color = mix(color, rgb("#FF8FC0"), step(0.4, 0.8, pk.both(p - np.array((h.x, 0, 0), np.float32), (0.2, h.y - 0.26, h.z - 0.05), 0.06)) * 0.85)
        color = mix(color, rgb("#1B1530"), step(0.5, 0.7, pk.near(p, (h.x + s * 0.09, h.y - 0.46, h.z + 0.04), (0.07, 0.07, 0.045))))
    flame = np.clip(step(0.86, 1.04, y) + step(0.62, 0.74, z) * step(-0.2, 0.0, y) + step(0.66, 0.8, ax) * step(-0.3, -0.1, y), 0, 1)
    color = mix(color, rgb("#C04DFF"), flame)
    slash = step(0.75, 0.9, np.cos((y - z * 0.6) * 24)) * step(0.05, 0.2, y) * step(0.8, 0.7, y) * step(-0.08, 0.0, z)
    color = mix(color, rgb("#C04DFF"), slash)
    sh.white(which, "Teeth", color, height)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.2), sh.bend(0.2, 0.9), paint, body)
