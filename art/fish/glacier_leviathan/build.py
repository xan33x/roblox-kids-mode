"""Glacier Leviathan — Ледяная впадина, Monster. Хранитель ледника: панцирь из льдин, борода из сосулек, сердце-самоцвет.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/glacier_leviathan/build.py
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
kit = fishkit.Kit("glacier_leviathan", {"Main": "#3F78B8", "Light": "#E8FAFF", "Iris": "#3FFFF0", "Ice": "#D8F6FF"}, OUT, 15000)
kit.blob((0, 0.12, 0.0), (0.62, 0.62, 0.5))
kit.blob((0, 0.0, 0.3), (0.52, 0.46, 0.4))
kit.blob((0, -0.3, 0.56), (0.42, 0.38, 0.35))
kit.blob((0, -0.6, 0.46), (0.3, 0.24, 0.19))
kit.blob((0, -0.54, 0.32), (0.27, 0.24, 0.12))
for s in (-1, 1):
    kit.blob((s * 0.24, -0.42, 0.42), (0.2, 0.2, 0.18))
    kit.blob((s * 0.12, -0.8, 0.52), (0.06, 0.05, 0.05))
    kit.fin([((s * (0.12 + 0.055 * k), -0.6 + 0.02 * k, 0.79 + 0.024 * k), 0.058) for k in range(5)], 0.05, 1)
    kit.tube([((s * 0.5, -0.12, 0.06), 0.24), ((s * 0.78, -0.26, -0.16), 0.19), ((s * 0.84, -0.42, -0.42), 0.2)])
    kit.blob((s * 0.84, -0.52, -0.52), (0.23, 0.27, 0.14))
    kit.tube([((s * 0.4, 0.46, -0.16), 0.24), ((s * 0.56, 0.56, -0.44), 0.19)])
    kit.blob((s * 0.58, 0.5, -0.54), (0.21, 0.26, 0.13))
kit.tube([((0, 0.6, -0.02), 0.34), ((0.05, 0.98, -0.1), 0.23), ((0.0, 1.3, 0.02), 0.14), ((-0.05, 1.5, 0.2), 0.07)])
body = kit.fuse("Body", tris=8000, voxel=0.0235, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.28, 0.62), {s: (s * 0.6, -0.78, 0.1) for s in (-1, 1)}, (0.125, 0.13, 0.055))
kit.smile(skin, sh.grin(0.19, 0.39, 0.7), 0.02)


def crystal(at, d, length, r):
    d = Vector(d).normalized()
    side = d.cross(Vector((0.3, 1, 0.2))).normalized()
    up = side.cross(d)
    verts = []
    for along, k in ((-0.15, 0.85), (0.5, 1.0)):
        for i in range(6):
            a = i / 6 * TAU
            verts.append(Vector(at) + d * length * along + (side * math.cos(a) + up * math.sin(a)) * r * k)
    verts.append(Vector(at) + d * length)
    faces = [tuple(range(6))] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(6 + i, 6 + (i + 1) % 6, 12) for i in range(6)]
    o = kit.make("_ice", verts, faces, "Ice")
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    return o


ice = []
rnd = np.random.default_rng(12)
for i in range(26):  # панцирь из льдин на спине и плечах
    a, t = rnd.random() * TAU, math.sqrt(rnd.random())
    o = Vector((math.cos(a) * t * 0.56, 0.26 + math.sin(a) * t * 0.5, 3))
    hit = skin.ray_cast(o, Vector((0, 0, -1)))[0]
    if hit is None or hit.y < -0.12:
        continue
    size = (1 - 0.5 * t) * (0.8 + 0.4 * rnd.random())
    ice.append(crystal(hit, (hit.x * 0.9, (hit.y - 0.1) * 0.8 + 0.25, 1), 0.42 * size, 0.115 * (0.6 + 0.4 * size)))
for s in (-1, 1):  # рога
    ice.append(crystal((s * 0.24, -0.16, 0.84), (s * 0.5, 0.5, 1), 0.5, 0.085))
    ice.append(crystal((s * 0.34, -0.08, 0.72), (s * 0.9, 0.5, 0.7), 0.3, 0.065))
for k in range(7):  # борода из сосулек
    x = -0.21 + 0.07 * k
    ice.append(crystal((x, -0.62 + 1.4 * x * x, 0.27), (x * 0.4, 0.05, -1), 0.24 - 1.6 * x * x + 0.05 * (k % 2), 0.036))
for y, z, L in ((0.86, 0.2, 0.26), (1.08, 0.12, 0.2), (1.28, 0.16, 0.15)):
    ice.append(crystal((0.02, y, z), (0, 0.4, 1), L, 0.055))
kit.rigid(kit.join(ice, "Ice"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    grain = noise(p * 4, 1) * 0.6 + noise(p * 10, 2) * 0.4
    color = mix(color, rgb("#1F4684"), step(0.0, 0.5, grain) * 0.8)
    color = mix(color, rgb("#8FD0F2"), step(-0.05, -0.5, grain) * 0.6)
    height += grain * 0.01
    snow = step(0.35, 0.75, n[:, 2]) * step(-0.4, 0.1, noise(p * 4, 7))
    color = mix(color, rgb("#FFFFFF"), snow)
    rough = np.where(snow > 0.5, 0.8, rough)
    crack = pk.glowline(noise(p * 3, 12), 0.032) * step(-0.75, -0.55, z)
    color = mix(color, rgb("#4FFFF0"), np.clip(crack * 1.2, 0, 1) * (1 - snow))
    height -= crack * 0.012
    belly = step(-0.3, -0.7, n[:, 1]) * step(0.32, 0.2, np.abs(x)) * step(0.3, 0.15, z)
    color = mix(color, rgb("#BFEAF8"), belly * 0.8)
    gem = np.abs(x) * 1.2 + np.abs(z - 0.02)  # сердце-самоцвет
    front = step(-0.2, -0.32, y)
    color = mix(color, rgb("#1F4684"), step(0.19, 0.17, gem) * front)
    color = mix(color, rgb("#3FFFF0"), step(0.155, 0.13, gem) * front)
    color = mix(color, rgb("#F2FFFF"), step(0.07, 0.03, gem) * front)
    claws = step(-0.58, -0.62, z) * step(-0.6, -0.68, y) + step(-0.6, -0.64, z)
    color = mix(color, rgb("#E8FAFF"), np.clip(claws, 0, 1) * 0.8)
    color = pk.blush(color, p, (0.38, -0.5, 0.42), 0.09, 0.75, "#FF8FC0")
    m = which["Ice"]
    tone = mix(np.tile(rgb("#7FD4FF"), (len(p), 1)), rgb("#FFFFFF"), step(0.0, 0.5, noise(p * 3, 3) + n[:, 2] * 0.5))
    tone = mix(tone, rgb("#B8B0FF"), step(0.2, 0.8, n[:, 0]) * 0.45)
    color[m], height[m], rough[m] = tone[m], 0, 0.06
    return color, height, rough


kit.finish(sh.bones(-0.3, 0.6, 1.5), sh.bend(0.65, 1.2), paint, body)
