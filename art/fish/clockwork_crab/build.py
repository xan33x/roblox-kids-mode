"""Clockwork Crab — Затонувший город, Epic. Заводной краб из бронзы: шестерёнки, большой ключ на спине, бирюзовое ядро.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/clockwork_crab/build.py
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
kit = fishkit.Kit("clockwork_crab", {"Main": "#9C541E", "Light": "#FFD86B", "Iris": "#25D9C8", "Gear": "#FFAE22", "Key": "#FFAE22", "Core": "#35FFE0", "Dark": "#4A2B3A"}, OUT, 15000)
backs = []  # тёмные подложки и оси: на них видны зубья


def gear(at, d, r, teeth, thick, mat="Gear"):
    """Шестерёнка: диск с крупными зубьями, d — куда смотрит."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0.1, 0.2, 1))).normalized()
    up = side.cross(d)
    ring = []
    for i in range(teeth * 4):
        a = i / (teeth * 4) * TAU
        k = r if i % 4 in (0, 1) else r * 0.7
        ring.append((side * math.cos(a) + up * math.sin(a)) * k)
    m = len(ring)
    verts = [Vector(at) + q - d * thick for q in ring] + [Vector(at) + q + d * thick for q in ring]
    faces = [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)] + [tuple(range(m)), tuple(range(m, 2 * m))]
    o = kit.make("_gearpart", verts, faces, mat)
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    back = kit.make("_gearback", [Vector(at) + q.normalized() * r * 0.98 - d * thick * (2.4 - j) for j in (0, 1) for q in ring], faces, "Dark")
    pin = kit.ellipsoid("_gearback", Vector(at) + d * thick * 1.6, (r * 0.3, r * 0.3, thick * 1.4), "Dark", fishkit.basis(d, up), 12, 6)
    backs.extend([back, pin])
    return [o]


kit.blob((0, 0.02, 0.0), (0.68, 0.5, 0.36))
kit.blob((0, 0.08, 0.14), (0.58, 0.46, 0.38))
for s in (-1, 1):
    kit.tube([((s * 0.22, -0.26, 0.3), 0.09), ((s * 0.25, -0.32, 0.52), 0.085)])
    kit.blob((s * 0.26, -0.33, 0.64), (0.2, 0.17, 0.2))
    kit.tube([((s * 0.56, -0.2, 0.0), 0.12), ((s * 0.88, -0.32, -0.1), 0.115), ((s * 1.02, -0.5, -0.06), 0.13)])
    kit.blob((s * 1.06, -0.62, 0.04), (0.25, 0.21, 0.26))
    kit.tube([((s * 0.95, -0.7, 0.2), 0.13), ((s * 0.83, -0.76, 0.4), 0.105), ((s * 0.92, -0.78, 0.58), 0.05)])
    kit.tube([((s * 1.18, -0.64, 0.2), 0.12), ((s * 1.3, -0.68, 0.38), 0.1), ((s * 1.2, -0.74, 0.56), 0.05)])
    for k in range(3):
        y = 0.0 + k * 0.18
        kit.tube([((s * 0.52, y, -0.08), 0.085), ((s * (0.88 - k * 0.03), y + 0.06 + k * 0.05, 0.06), 0.085),
                  ((s * (1.0 - k * 0.05), y + 0.1 + k * 0.08, -0.36), 0.05)])
body = kit.fuse("Body", tris=5600, voxel=0.02, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.1, 0.65), {s: (s * 0.43, -0.9, 0.02) for s in (-1, 1)}, (0.14, 0.155, 0.055))
kit.smile(skin, sh.grin(0.13, 0.14, 1.4), 0.018)
gears = []
for s in (-1, 1):
    gears += gear((s * 0.6, 0.06, 0.4), (s * 0.85, -0.3, 0.45), 0.38, 7, 0.06)
    gears += gear((s * 1.06, -0.85, 0.03), (0, -1, 0.05), 0.2, 6, 0.05)
gears += gear((0, 0.3, 0.52), (0, 0.35, 1), 0.3, 8, 0.05)
kit.rigid(kit.join(gears, "Gear"), "Body")
kit.tube([((0, 0.22, 0.5), 0.07), ((0, 0.24, 0.8), 0.07)], "Key")  # заводной ключ: ножка и два ушка
for s in (-1, 1):
    ear = [(s * (0.25 + 0.19 * math.cos(a)), 0.24, 1.02 + 0.21 * math.sin(a)) for a in [k / 14 * TAU for k in range(15)]]
    kit.tube([(q, 0.062) for q in ear], "Key")
kit.rigid(kit.fuse("Key", tris=900, voxel=0.018, smooth_iterations=2, group="Key", mat="Key"), "Body")
core = fishkit.project(skin, Vector((0, -2, -0.1)), fishkit.FRONT, 0.4)
kit.rigid(kit.join(backs + [kit.ellipsoid("_rim", core + Vector((0, 0.015, 0)), (0.24, 0.07, 0.19), "Dark", None, 18, 8)], "Dark"), "Body")
kit.rigid(kit.ellipsoid("Core", core + Vector((0, -0.045, 0)), (0.175, 0.06, 0.135), "Core", None, 16, 8), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#6A3320"), step(-0.02, -0.16, z) * step(0.7, 0.6, ax))
    band = pk.glowline(z - 0.02 - 0.05 * np.cos(x * 3), 0.05) * step(0.74, 0.68, ax) * step(-0.62, -0.5, y)  # пояс с заклёпками
    color = mix(color, rgb("#FFAE22"), step(0.35, 0.6, band))
    color = mix(color, rgb("#7A2F1A"), step(0.55, 0.8, np.cos(np.arctan2(y, x) * 14)) * step(0.7, 0.9, band))
    height += band * 0.012
    claws = step(0.74, 0.82, ax) * step(-0.46, -0.54, y)
    color = mix(color, rgb("#BE6A28"), claws * 0.8)
    color = mix(color, rgb("#FFE08A"), claws * step(0.56, 0.68, z))
    legs = step(0.7, 0.78, ax) * step(-0.1, 0.0, y)
    color = mix(color, rgb("#FFAE22"), legs * step(0.0, 0.06, z))
    color = mix(color, rgb("#4A2B3A"), legs * step(-0.16, -0.24, z))
    stalk = step(0.38, 0.32, ax) * step(0.38, 0.46, z) * step(-0.05, -0.15, y)
    color = mix(color, rgb("#FFAE22"), stalk * step(0.56, 0.52, z))
    patina = step(0.25, 0.5, noise(p * 3.6, 5)) * step(0.0, 0.3, n[:, 2]) * step(-0.3, -0.15, y) * step(0.66, 0.6, ax)
    color = mix(color, rgb("#3FBFA0"), patina * 0.85)
    tone = mix(np.tile(rgb("#FFAE22"), (len(p), 1)), rgb("#FFF0A8"), step(0.3, 0.9, n[:, 2]) * 0.5)
    sh.tint(tone, which, "Gear", color, height, rough, 0.12)
    sh.tint(tone, which, "Key", color, height, rough, 0.12)
    sh.tint(sh.flat(p, "#4A2B3A"), which, "Dark", color, height, rough, 0.3)
    glow = np.hypot(x / 0.175, (z - core.z) / 0.135)
    sh.tint(mix(sh.flat(p, "#20E8CC"), rgb("#D8FFF6"), step(0.5, 0.2, glow)), which, "Core", color, height, rough, 0.05)
    return color, height, rough


kit.finish(sh.stand(), sh.still, paint, body)
