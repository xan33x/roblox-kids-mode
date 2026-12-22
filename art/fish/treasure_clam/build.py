"""Treasure Clam — Причал, Mythic. Моллюск-сокровищница: из раковины смотрят глаза, внутри жемчужина и золото.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/treasure_clam/build.py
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
kit = fishkit.Kit("treasure_clam", {"Main": "#B06BE8", "Light": "#FFE0F2", "Iris": "#FFB52E", "Meat": "#FF8FB8", "Gold": "#FFC93A", "Pearl": "#FFFFFF"}, OUT, 15000)


def valve(tilt, sign, hinge):
    """Створка с рёбрами-волнами, открыта к зрителю."""
    c, s = math.cos(tilt), math.sin(tilt)
    for i in range(13):
        a = (i / 12 - 0.5) * 2.5
        for j in range(8):
            t = j / 7
            r = 0.14 + 0.8 * t
            wav = 1 + 0.055 * (i % 2)
            x, y = math.sin(a) * r * 0.98 * wav, -math.cos(a) * r * wav
            h = sign * (0.34 * math.sin(math.pi * min(1, 0.06 + 0.94 * t)) ** 0.7 + 0.02)
            q = Vector((x, y * c - h * s, y * s + h * c)) + Vector(hinge)
            kit.blob(q, (0.15, 0.15, 0.08))


valve(0.16, -1, (0, 0.5, -0.12))
valve(-0.62, 1, (0, 0.5, -0.04))
kit.blob((0, 0.46, -0.08), (0.36, 0.16, 0.14))
body = kit.fuse("Body", tris=6000, voxel=0.0235, smooth_iterations=3)
kit.blob((0, 0.08, -0.2), (0.6, 0.46, 0.26), None, "Meat")
for i in range(11):  # мантия волнами
    a = (i / 10 - 0.5) * 2.5
    kit.blob((math.sin(a) * 0.66, 0.44 - math.cos(a) * 0.68, -0.08 + 0.05 * (i % 2)), (0.13, 0.13, 0.09), None, "Meat")
for s in (-1, 1):
    kit.blob((s * 0.24, 0.0, 0.08), (0.19, 0.18, 0.19), None, "Meat")
meat = kit.fuse("Meat", tris=2400, voxel=0.0215, smooth_iterations=4, group="Meat", mat="Meat")
skin = fishkit.bvh(meat)
kit.rigid(meat, "Body")
kit.many_eyes(skin, {s: ((s * 0.24, 0.0, 0.1), (s * 0.2, -0.95, 0.16)) for s in (-1, 1)}, (0.13, 0.145, 0.055), far=0.8)
kit.smile(skin, sh.grin(0.1, -0.03, 2.0), 0.016)
kit.rigid(kit.ellipsoid("Pearl", (0, -0.36, 0.0), (0.14, 0.14, 0.14), "Pearl", None, 20, 12), "Body")
coins = []
for x, y, z, tx, ty in ((-0.5, -0.14, 0.03, 0.3, 0.4), (-0.36, -0.33, 0.02, -0.4, 0.2), (0.5, -0.16, 0.03, -0.3, -0.4), (0.34, -0.34, 0.02, 0.5, 0.1), (-0.58, 0.06, 0.05, 0.6, 0.5), (0.58, 0.08, 0.05, -0.5, -0.5)):
    up = Vector((ty, tx, 1)).normalized()
    side = up.cross(Vector((0, 1, 0))).normalized()
    fwd = side.cross(up)
    verts = [Vector((x, y, z)) + up * h + (side * math.cos(k / 14 * TAU) + fwd * math.sin(k / 14 * TAU)) * r for h, r in ((-0.022, 0.1), (0.022, 0.1), (0.022, 0.078), (0.012, 0.074)) for k in range(14)]
    faces = [tuple(range(14)), tuple(range(42, 56))] + [(14 * j + k, 14 * j + (k + 1) % 14, 14 * j + 14 + (k + 1) % 14, 14 * j + 14 + k) for j in range(3) for k in range(14)]
    coins.append(kit.make("_coin", verts, faces, "Gold"))
kit.rigid(kit.join(coins, "Coins"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    r = np.linalg.norm(p - np.array((0, 0.5, -0.07), np.float32), axis=1)
    a = np.arctan2(x, 0.5 - y)
    color = mix(color, rgb("#5F3FC8"), step(0.8, 0.2, r) * 0.8)
    color = mix(color, rgb("#FF9AD8"), step(0.72, 1.0, r) * 0.8)
    rib = np.abs(np.sin(a * 7.5))
    color = mix(color, rgb("#3F2A9A"), step(0.3, 0.0, rib) * 0.55)
    growth = pk.glowline(np.sin(r * 34), 0.3)
    color = mix(color, rgb("#FFD2F4"), growth * 0.4)
    height += rib * 0.012 - growth * 0.004
    inside = np.where(z > 0.05, step(0.1, -0.4, n[:, 2] - 0.5 * n[:, 1]), step(-0.1, 0.4, n[:, 2]))  # перламутр
    pearl = mix(mix(np.tile(rgb("#FFE6F6"), (len(p), 1)), rgb("#BFF3FF"), 0.5 + 0.5 * np.sin(a * 3 + r * 9)), rgb("#FFF6D0"), 0.5 + 0.5 * np.sin(r * 14))
    color = color * (1 - inside[:, None]) + pearl * inside[:, None]
    tone = mix(np.tile(rgb("#FF8FB8"), (len(p), 1)), rgb("#FF5F98"), step(0.0, 0.5, noise(p * 6, 3)) * 0.6)
    tone = mix(tone, rgb("#7FE8FF"), pk.freckles(p, 0.09, 4, 0.5) * step(-0.05, -0.14, y) * 0.8)
    tone = pk.blush(tone, p, (0.36, -0.12, 0.02), 0.08, 0.8, "#FF3F7F")
    sh.tint(tone, which, "Meat", color, height, rough, 0.2)
    tone = mix(np.tile(rgb("#FFFFFF"), (len(p), 1)), rgb("#FFD0EC"), step(0.1, -0.7, n[:, 2]))
    tone = mix(tone, rgb("#D0F4FF"), step(0.1, 0.9, n[:, 0]) * 0.6)
    sh.tint(tone, which, "Pearl", color, height, rough, 0.05)
    tone = mix(np.tile(rgb("#FFC93A"), (len(p), 1)), rgb("#FFF3A8"), step(0.3, 0.9, n[:, 2]) * 0.6)
    sh.tint(tone, which, "Coins", color, height, rough, 0.12)
    return color, height, rough


kit.finish(sh.stand(-0.4, 0.5), sh.still, paint, body)
