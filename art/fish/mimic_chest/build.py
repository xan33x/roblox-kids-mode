"""Mimic Chest — награда за Кракена, Epic. Сундук со дна, который сам ловит рыбаков: зубы, язык и ноги-щупальца.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mimic_chest/build.py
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
kit = fishkit.Kit("mimic_chest", {"Main": "#9A5630", "Light": "#FFE9C0", "Iris": "#FFD02E", "Gold": "#FFC93A", "Meat": "#6A2FB8", "Tongue": "#FF5F8F"}, OUT, 15000)
TILT, HINGE, HALF, DEEP, TALL = -0.72, Vector((0, 0.38, 0.1)), 0.62, 0.8, 0.34
CT, ST = math.cos(TILT), math.sin(TILT)


def lid(x, y, z):
    """Из крышки в мир: y — от петель (0) к замку (−DEEP), z — вверх."""
    return HINGE + Vector((x, y * CT - z * ST, y * ST + z * CT))


def barrel(x0, x1, grow, group):
    ring = [(-DEEP / 2 + (DEEP / 2 + grow) * math.cos(a), (TALL + grow) * math.sin(a) - (grow if a in (0, math.pi) else 0)) for a in [math.pi * i / 12 for i in range(13)]]
    verts = [lid(x, y, z) for x in (x0, x1) for y, z in ring]
    faces = [tuple(range(13)), tuple(range(13, 26))] + [(i, (i + 1) % 13, 13 + (i + 1) % 13, 13 + i) for i in range(13)]
    kit.make("_" + group, verts, faces, "Main")


sh.box(kit, (0, 0, -0.2), (HALF, 0.4, 0.27))
barrel(-HALF, HALF, 0.0, "Body")
kit.tube([((-0.5, 0.38, 0.08), 0.07), ((0.5, 0.38, 0.08), 0.07)])
LEGS = []
for sx in (-1, 1):
    for sy in (-1, 1):
        pts = sh.spline([(sx * 0.4, sy * 0.24, -0.38), (sx * 0.64, sy * 0.4, -0.6), (sx * 0.92, sy * 0.5, -0.58), (sx * 1.02, sy * 0.46, -0.38), (sx * 0.9, sy * 0.42, -0.3)], 12)
        leg = [(q, 0.03 + 0.13 * (1 - i / 11) ** 0.8) for i, q in enumerate(pts)]
        kit.tube(leg)
        LEGS.append((math.atan2(sy * 0.3, sx), leg))
body = kit.fuse("Body", tris=6300, voxel=0.0225, smooth_iterations=2)
kit.blob((0, 0.1, 0.16), (0.52, 0.27, 0.24), None, "Meat")
for s in (-1, 1):
    kit.blob((s * 0.22, 0.0, 0.32), (0.2, 0.19, 0.2), None, "Meat")
meat = kit.fuse("Meat", tris=1500, voxel=0.0235, smooth_iterations=3, group="Meat", mat="Meat")
skin = fishkit.bvh(meat)
kit.rigid(meat, "Body")
kit.many_eyes(skin, {s: ((s * 0.22, 0.0, 0.33), (s * 0.18, -0.97, 0.02)) for s in (-1, 1)}, (0.155, 0.165, 0.06), far=0.6)
for s in (-1, 1):  # золотые полосы
    sh.box(kit, (s * 0.44, 0, -0.2), (0.065, 0.43, 0.3), None, "Gold")
    barrel(s * 0.44 - 0.065, s * 0.44 + 0.065, 0.035, "Gold")
sh.box(kit, (0, -0.4, 0.03), (HALF + 0.02, 0.035, 0.045), None, "Gold")
sh.box(kit, (0, -0.42, -0.14), (0.13, 0.035, 0.13), None, "Gold")
tilt = fishkit.Matrix.Rotation(TILT, 3, "X")
sh.box(kit, lid(0, -DEEP - 0.005, 0.03), (HALF + 0.02, 0.035, 0.05), tilt, "Gold")
sh.box(kit, lid(0, -DEEP + 0.0, 0.1), (0.1, 0.05, 0.1), tilt, "Gold")
kit.rigid(kit.fuse("Gold", tris=3300, voxel=0.019, smooth_iterations=1, group="Gold", mat="Gold"), "Body")
row = []
for i in range(-4, 5):
    x = i * 0.125
    if abs(i) > 1:  # середину занимает язык
        row.append(((x, -0.38, 0.06), (0, -0.12, 1), 0.2 if i % 2 else 0.14))
    row.append((lid(x, -DEEP + 0.05, 0.0), lid(0, -0.1, -1) - lid(0, 0, 0), 0.14 if i % 2 else 0.2))
kit.rigid(sh.spikes(kit, row, 0.05), "Body")
for i, q in enumerate(sh.spline([(0, -0.1, 0.12), (0.0, -0.36, 0.14), (0.03, -0.5, 0.02), (0.07, -0.54, -0.22), (0.1, -0.66, -0.42)], 13)):
    kit.blob(q, (0.15 - 0.004 * i, 0.07, 0.07), None, "Tongue")
kit.rigid(kit.fuse("Tongue", tris=1000, voxel=0.02, smooth_iterations=3, group="Tongue", mat="Tongue"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.55)
    q = p - np.array(tuple(HINGE), np.float32)  # крышка в своих координатах
    ly, lz = q[:, 1] * CT + q[:, 2] * ST, -q[:, 1] * ST + q[:, 2] * CT
    nz = -n[:, 1] * ST + n[:, 2] * CT
    top = (lz > -0.03) & (z > 0.1)
    turn = np.where(top, np.arctan2(lz / TALL, (ly + DEEP / 2) / (DEEP / 2)) * 2.4, z * 5.4)
    grain = noise(np.stack([x * 2.2, turn * 9, y * 3], 1), 3)
    color = mix(color, rgb("#6A3420"), step(-0.1, 0.6, grain) * 0.7)
    color = mix(color, rgb("#D08A4F"), step(-0.1, -0.6, grain) * 0.55)
    plank = pk.glowline(np.mod(turn, 1) - 0.5, 0.05)
    color = mix(color, rgb("#3A1A18"), plank * 0.85)
    height += grain * 0.006 - plank * 0.012
    inside = np.where(top, step(-0.5, -0.8, nz), step(0.6, 0.85, n[:, 2]) * step(-0.02, 0.03, z)) * step(0.62, 0.57, ax)
    color = mix(color, rgb("#2E1150"), inside)
    height *= 1 - inside
    feet = np.clip(step(-0.47, -0.52, z) + step(0.64, 0.7, ax) * step(-0.1, -0.2, z), 0, 1)
    tone = mix(sh.flat(p, "#7A3FD0"), rgb("#4A2399"), step(0.0, 0.5, noise(p * 6, 5)) * 0.7)
    tone = mix(tone, rgb("#5FE8E0"), pk.freckles(p, 0.09, 4, 0.5) * 0.85)
    color = color * (1 - feet[:, None]) + tone * feet[:, None]
    weed = step(0.25, 0.6, noise(p * 3, 8)) * step(0.3, 0.8, n[:, 2]) * (1 - inside) * (1 - feet)
    color = mix(color, rgb("#5FAE4F"), weed * 0.8)
    tone = mix(sh.flat(p, "#6A2FB8"), rgb("#A85FF0"), step(0.0, 0.45, z))
    tone = mix(tone, rgb("#FF8FD8"), pk.freckles(p, 0.1, 4, 0.4) * 0.6)
    tone = pk.blush(tone, p, (0.4, -0.1, 0.2), 0.08, 0.7)
    sh.tint(tone, which, "Meat", color, height, rough, 0.2)
    tone = mix(sh.flat(p, "#FFC93A"), rgb("#FFF3A8"), step(0.3, 0.95, n[:, 2]) * 0.6)
    tone = mix(tone, rgb("#C9781F"), step(0.1, 0.6, noise(p * 7, 2)) * 0.5)
    hole = np.maximum(step(0.045, 0.035, np.hypot(x, z + 0.11)), step(0.022, 0.014, ax) * step(-0.24, -0.22, z) * step(-0.1, -0.12, z)) * step(-0.42, -0.44, y)
    tone = mix(tone, rgb("#3A1A18"), hole)
    sh.tint(tone, which, "Gold", color, height, rough, 0.14)
    sh.white(which, "Teeth", color, height, "#FFF6DC")
    tone = mix(sh.flat(p, "#FF5F8F"), rgb("#C92F6A"), pk.glowline(x - 0.02 + 0.13 * np.clip(z, -1, 0), 0.02) * 0.8)
    sh.tint(tone, which, "Tongue", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.stand(-0.5, 0.6), sh.still, paint, body)
