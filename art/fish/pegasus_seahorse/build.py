"""Pegasus Seahorse — Затонувший город, Secret. Белый крылатый конёк: крылья из перьев-плавников, золотые копытца, звезда во лбу.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/pegasus_seahorse/build.py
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
from fishkit import mix, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("pegasus_seahorse", {"Main": "#FFFFFF", "Light": "#FFE7B8", "Iris": "#2F7BFF", "Mane": "#22D8C4", "Gold": "#FFAE22", "Wing": "#FFFFFF"}, OUT, 15000)
kit.tube([((0, -0.1, 0.78), 0.2), ((0, 0.08, 0.56), 0.18), ((0, 0.12, 0.34), 0.21), ((0, 0.03, 0.06), 0.27), ((0, 0.0, -0.18), 0.27),
          ((0, 0.08, -0.44), 0.2), ((0, 0.17, -0.68), 0.15), ((0, 0.14, -0.9), 0.12)])
c = Vector((0, -0.09, -0.94))
kit.tube([(c + Vector((0, math.cos(a) * r, math.sin(a) * r)), 0.115 - 0.055 * t) for t, a, r in [(i / 15, 0.1 - i / 15 * TAU * 1.05, 0.235 * (1 - 0.7 * i / 15)) for i in range(16)]])  # хвост завит вперёд
kit.blob((0, -0.18, 0.88), (0.29, 0.31, 0.28))
sh.cheeks(kit, 0.14, -0.29, 0.77, 0.15)
kit.tube([((0, -0.36, 0.77), 0.15), ((0, -0.58, 0.68), 0.115), ((0, -0.68, 0.65), 0.13)])
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.06, 1.04), 0.07), ((s * 0.17, -0.02, 1.18), 0.055), ((s * 0.17, -0.04, 1.27), 0.025)])
    lift = 0.12 if s > 0 else 0.0  # ножки гарцуют
    kit.tube([((s * 0.16, -0.12, 0.02), 0.13), ((s * 0.2, -0.46, 0.04 + lift), 0.1), ((s * 0.2, -0.54, -0.16 + lift), 0.08)])
    kit.tube([((s * 0.2, -0.54, -0.18 + lift), 0.09), ((s * 0.2, -0.56, -0.3 + lift), 0.125)], "Gold")
body = kit.fuse("Body", tris=4700, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.2, 0.9), {s: (s * 0.87, -0.5, 0.08) for s in (-1, 1)}, (0.15, 0.17, 0.06))
kit.smile(skin, sh.grin(0.08, 0.6, 1.8), 0.015)
for i, q in enumerate(((-0.18, 1.12, 0.2), (-0.02, 1.08, 0.3), (0.12, 0.9, 0.32), (0.22, 0.66, 0.3), (0.28, 0.42, 0.26))):  # грива волнами
    a = 1.4 - 0.36 * i
    d, up = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
    at = Vector((0, q[0], q[1])) - d * 0.05
    kit.tube([(at, 0.115), (at + d * q[2] * 0.6, 0.095), (at + d * q[2] + up * 0.07, 0.065), (at + d * q[2] * 0.85 + up * 0.17, 0.04)], "Mane")
kit.rigid(kit.fuse("Mane", tris=1000, voxel=0.0185, smooth_iterations=2, group="Mane", mat="Mane"), "Body")
FEATHERS = []
for s in (-1, 1):  # крылья: плечо и два ряда перьев
    arm = sh.spline([(s * 0.16, 0.16, 0.24), (s * 0.46, 0.3, 0.52), (s * 0.84, 0.36, 0.78), (s * 1.06, 0.38, 1.02)], 12)
    kit.tube([(q, 0.1 - 0.035 * i / 11) for i, q in enumerate(arm)], "Wing")
    for row, (count, long, back) in enumerate(((8, 0.78, 0.05), (6, 0.42, -0.02))):
        for k in range(count):
            t = k / (count - 1)
            root = arm[round(1 + 10 * t)]
            a = -1.35 + 1.75 * t  # нижние перья смотрят вниз, верхние — в сторону
            d = Vector((s * math.cos(a), 0.12, math.sin(a)))
            L = long * (0.62 + 0.38 * math.sin(math.pi * min(1, 0.25 + t * 0.75)))
            kit.fin([(root + d * L * q + Vector((0, back, 0)), 0.072 + 0.03 * math.sin(math.pi * q)) for q in [j / 6 for j in range(7)]], 0.04 if row == 0 else 0.05, 1, "Wing")
    FEATHERS.append(arm)
kit.rigid(kit.fuse("Wing", tris=5200, voxel=0.0205, smooth_iterations=1, group="Wing", mat="Wing"), "Body")


def star(at, d, r):
    """Пятилучевая звёздочка, d — куда смотрит."""
    rot = fishkit.basis(Vector(d), fishkit.Z)
    kit.blob(at, (r * 0.4, r * 0.25, r * 0.4), None, "Gold")
    for k in range(5):
        a = k / 5 * TAU + TAU / 4
        kit.tube([(Vector(at), r * 0.28), (Vector(at) + rot @ Vector((math.cos(a) * r, math.sin(a) * r, 0)), r * 0.16)], "Gold")


star((0, -0.36, 1.13), (0, -0.7, 0.7), 0.15)
star((0, -0.25, 0.2), (0, -1, 0.15), 0.16)
kit.rigid(kit.fuse("Gold", tris=1500, voxel=0.0165, smooth_iterations=1, group="Gold", mat="Gold"), "Body")


def weights(co):
    k = 1 - fishkit.smooth(-0.8, -0.3, co.z)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    t = step(-0.3, -1.0, z)
    color = mix(color, rgb("#5FE0E8"), t)
    color = mix(color, rgb("#2F8FF0"), step(-0.85, -1.05, z))
    height += (0.5 + 0.5 * np.cos(z * TAU / 0.12)) * step(0.5, 0.4, z) * step(-0.95, -0.85, z) * 0.012
    belly = step(-0.02, -0.12, y) * step(0.5, 0.4, z) * step(-0.6, -0.45, z) * step(0.2, 0.15, ax)
    color = mix(color, rgb(colors["Light"]), belly * 0.95)
    color = mix(color, rgb("#FFC9B8"), step(-0.6, -0.66, y) * step(0.5, 0.55, z))
    color = mix(color, rgb("#FFA8B0"), step(-0.4, -0.75, n[:, 1]) * step(1.08, 1.12, z) * step(1.25, 1.2, z))
    color = pk.blush(color, p, (0.2, -0.4, 0.75), 0.075, 0.9, "#FF7FA8")
    far = np.sqrt((x) ** 2 + (y + 0.02) ** 2 + (np.clip(z - 0.75, 0, 1)) ** 2)
    mane = mix(sh.flat(p, "#1FC8D8"), rgb("#2F7BFF"), step(0.52, 0.6, far))
    sh.tint(mane, which, "Mane", color, height, rough, 0.3)
    arm = np.array([tuple(q) for q in FEATHERS[1]], np.float32)
    q = np.stack([ax, y, z], 1)
    off = np.sqrt(((q[:, None] - arm[None]) ** 2).sum(2)).min(1)
    wing = mix(sh.flat(p, "#FFFFFF"), rgb("#8FE8FF"), step(0.4, 0.46, off))
    wing = mix(wing, rgb("#28B4F0"), step(0.54, 0.6, off))
    wing = mix(wing, rgb("#FFB43A"), step(0.68, 0.72, off))
    wing = mix(wing, rgb("#FFD27A"), step(0.12, 0.08, off))
    sh.tint(wing, which, "Wing", color, height, rough, 0.35)
    sh.tint(sh.flat(p, "#FFB422"), which, "Gold", color, height, rough, 0.08)
    return color, height, rough


kit.finish({"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0.1, 0.1), (0, 0.0, 0.9)), "Tail": ("Body", (0, 0.05, -0.35), (0, 0.05, -1.1))}, weights, paint, body)
