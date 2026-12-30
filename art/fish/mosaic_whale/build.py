"""Mosaic Whale — Затонувший город, Legendary. Кит в светящейся мозаике, на спине — развалины города: храм, колонны, арка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mosaic_whale/build.py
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
kit = fishkit.Kit("mosaic_whale", {"Main": "#12808E", "Light": "#FFF3D8", "Iris": "#FFB43A", "Marble": "#F4F0E4"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.72, 0.2, 0.36, 0.7, 1.12, 0.0, 0.24, 0.75)
kit.blob((0, -0.68, -0.02), (0.5, 0.38, 0.44))
kit.blob((0, -0.88, -0.16), (0.4, 0.24, 0.22))
for s in (-1, 1):
    kit.blob((s * 0.32, -0.7, -0.13), (0.2, 0.22, 0.2))
    kit.fin([((s * (0.4 + 0.5 * t), -0.26 + 0.34 * t, -0.24 - 0.14 * t), 0.17 - 0.06 * t) for t in [k / 7 for k in range(8)]], 0.055, 2)
    kit.fin([((s * 0.62 * t, 0.78 + 0.3 * t - 0.1 * t * t, 0.1 + 0.2 * t), 0.18 - 0.07 * t) for t in [k / 9 for k in range(10)]], 0.055, 2)
kit.tube([((0, 0.5, 0.0), 0.2), ((0, 0.8, 0.09), 0.13)])
body = kit.fuse("Body", tris=6200, voxel=0.0225)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.64, 0.0), {s: (s * 0.88, -0.46, 0.0) for s in (-1, 1)}, (0.135, 0.15, 0.056))
kit.smile(skin, sh.grin(0.24, -0.17, 0.8), 0.02)
city = []


def stone(center, half, rot=None):
    o = sh.box(kit, center, half, rot, "Stone")
    o.data.materials[0] = kit.mats["Marble"]
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    city.append(o)


def column(x, y, z, h, r=0.055, cap=True):
    for at, k in ((0, 1.5), (h, 1.5 if cap else 0.9)):
        stone((x, y, z + at), (r * k, r * k, 0.03))
    verts = [Vector((x + math.cos(i / 8 * TAU) * r, y + math.sin(i / 8 * TAU) * r, z + q * h)) for q in (0, 1) for i in range(8)]
    city.append(kit.make("_col", verts, [(i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i) for i in range(8)], "Marble"))


stone((0, 0.0, 0.36), (0.36, 0.5, 0.075))  # площадь и ступени
stone((0, -0.2, 0.45), (0.3, 0.27, 0.035))
for s in (-1, 1):  # храм
    for y in (-0.4, 0.0):
        column(s * 0.21, y, 0.5, 0.34, 0.06)
stone((0, -0.2, 0.9), (0.31, 0.3, 0.05))
roof = [Vector((s * 0.36, y, 0.95)) for y in (-0.55, 0.15) for s in (-1, 1)] + [Vector((0, y, 1.2)) for y in (-0.55, 0.15)]
city.append(kit.make("_roof", roof, [(0, 1, 4), (3, 2, 5), (0, 4, 5, 2), (1, 3, 5, 4), (0, 2, 3, 1)], "Marble"))
city[-1].data.polygons.foreach_set("use_smooth", [False] * 5)
column(-0.16, 0.32, 0.42, 0.3, 0.13)  # башня с куполом
city.append(kit.ellipsoid("_dome", (-0.16, 0.32, 0.76), (0.2, 0.2, 0.19), "Marble", None, 16, 10))
column(0.22, 0.36, 0.42, 0.28, 0.065, cap=False)  # обломок колонны
kit.rigid(kit.join(city, "City"), "Body")
CELL = 0.212  # четыре кубика: три на плитку, один на шов


def weights(co):
    k = fishkit.smooth(0.35, 0.9, co.y) if abs(co.x) < 0.5 or co.y > 0.7 else 0.0
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.15)
    a = np.where(np.abs(n[:, 2]) > 0.72, ax + 0.1, z + 0.02)  # плитки: сверху — вдоль ширины, по бокам — вдоль высоты
    u, v = np.where(n[:, 1] < -0.72, ax + 0.1, y) / CELL, a / CELL
    iu, iv = np.floor(u), np.floor(v)
    kind = np.mod(np.abs(np.mod(iu, 6) - 3) + iv, 4)  # узор зигзагом
    tone = np.tile(rgb("#1C78C8"), (len(p), 1))
    tone[(kind == 0) | (kind == 3)] = rgb("#22E6CC")
    tone[kind == 2] = rgb("#FFC02A")
    seam = np.maximum(np.abs(u - iu - 0.5), np.abs(v - iv - 0.5))
    tone = mix(tone, rgb("#0C2C64"), step(0.37, 0.4, seam))
    color = tone
    height -= step(0.37, 0.4, seam) * 0.01
    belly = step(-0.14, -0.2, z + 0.12 * np.clip(y, 0, 1)) * step(0.62, 0.5, y) * step(0.54, 0.48, ax)
    color = mix(color, rgb(colors["Light"]), belly)
    groove = step(0.5, 0.9, np.cos(x * TAU / 0.16)) * belly * step(-0.3, -0.36, z)
    color = mix(color, rgb("#E8B878"), groove * 0.9)
    color = pk.blush(color, p, (0.48, -0.78, -0.12), 0.09, 0.85, "#FF7F8F")
    stone_tone = mix(sh.flat(p, colors["Marble"]), rgb("#9FE0D0"), step(0.42, 0.7, noise(p * 5, 3)))
    stone_tone = mix(stone_tone, rgb("#F0503C"), step(0.955, 0.965, z))
    dome = step(0.76, 0.78, z) * step(0.23, 0.22, np.hypot(x + 0.16, y - 0.32)) * (y > 0.16)
    stone_tone = mix(stone_tone, rgb("#1B6FD0"), dome)
    sh.tint(stone_tone, which, "City", color, height, rough, 0.5)
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.25, 1.15), weights, paint, body)
