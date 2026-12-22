"""Crystal Seahorse — Ледяная впадина, Legendary. Хрустальный конёк: крылья из льдинок, грива-сосульки, внутри радуга.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/crystal_seahorse/build.py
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
kit = fishkit.Kit("crystal_seahorse", {"Main": "#9FD8FF", "Light": "#FFFFFF", "Iris": "#FF6FC0", "Ice": "#E6F8FF"}, OUT, 15000)
kit.tube([((0, 0.0, 0.8), 0.23), ((0, 0.14, 0.56), 0.18), ((0, 0.14, 0.34), 0.2), ((0, 0.02, 0.06), 0.27), ((0, -0.02, -0.18), 0.27),
          ((0, 0.06, -0.44), 0.2), ((0, 0.16, -0.68), 0.14), ((0, 0.14, -0.9), 0.11)])
c = Vector((0, 0.36, -0.92))
kit.tube([(c + Vector((0, -math.cos(a) * r, math.sin(a) * r)), 0.1 - 0.06 * t) for t, a, r in [(i / 15, -0.1 - i / 15 * TAU * 1.2, 0.225 * (1 - 0.72 * i / 15)) for i in range(16)]])  # хвост завит назад
kit.blob((0, -0.08, 0.84), (0.26, 0.29, 0.26))
sh.cheeks(kit, 0.13, -0.2, 0.76, 0.135)
kit.tube([((0, -0.28, 0.76), 0.125), ((0, -0.5, 0.68), 0.085), ((0, -0.62, 0.65), 0.1)])
body = kit.fuse("Body", tris=6400, voxel=0.0175, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.12, 0.88), {s: (s * 0.86, -0.6, 0.08) for s in (-1, 1)}, (0.125, 0.145, 0.055))
ice = []
for k, (y, L) in enumerate(((-0.2, 0.2), (-0.08, 0.34), (0.06, 0.4), (0.18, 0.28))):  # корона
    ice.append(sh.crystal(kit, (0, y, 1.04 - 0.35 * y * y), (0, 0.25 + y, 1), L, 0.06))
for k in range(8):  # грива по спине
    t = k / 7
    hit = skin.ray_cast(Vector((0, 3, 0.7 - 1.15 * t)), Vector((0, -1, 0)))[0]
    ice.append(sh.crystal(kit, hit, (0, 1, 0.45 - 0.5 * t), 0.24 + 0.08 * math.sin(math.pi * t), 0.05))
for s in (-1, 1):  # крылья из льдинок
    for k in range(6):
        a = 1.15 - 0.36 * k
        d = Vector((s * math.cos(a) * 0.95, 0.5, math.sin(a)))
        ice.append(sh.crystal(kit, (s * 0.2, 0.12, 0.2 - 0.03 * k), d, 0.72 - 0.075 * k, 0.062 - 0.004 * k))
kit.rigid(kit.join(ice, "Ice"), "Body")


def weights(co):
    k = 1 - fishkit.smooth(-0.8, -0.3, co.z)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.05)
    hue = np.mod(z * 0.7 + 0.1 * np.sin(y * 6), 1.0)
    for lo, tintc in ((0.0, "#FFB0E0"), (0.25, "#C8B0FF"), (0.5, "#9FE0FF"), (0.75, "#B8FFE8")):
        color = mix(color, rgb(tintc), np.clip(1 - np.abs(np.mod(hue - lo + 0.5, 1) - 0.5) / 0.22, 0, 1) * 0.85)
    ring = 0.5 + 0.5 * np.cos(z * 56)
    trunk = step(0.62, 0.54, z) * step(-1.24, -0.76, z)
    height += ring**2 * trunk * 0.015
    color = mix(color, rgb("#5F8FE0"), (1 - ring) ** 3 * trunk * 0.5)
    belly = step(-0.1, -0.22, y) * step(0.52, 0.4, z) * step(-0.56, -0.42, z)
    color = mix(color, rgb("#FFFFFF"), belly * 0.75)
    spark = pk.freckles(p, 0.085, 4, 0.4) * (1 - belly)
    color = mix(color, rgb("#FFFFFF"), spark * 0.9)
    color = pk.blush(color, p, (0.22, -0.28, 0.73), 0.08, 0.85, "#FF7FC0")
    tone = mix(np.tile(rgb("#7FC8FF"), (len(p), 1)), rgb("#FFFFFF"), step(-0.4, 0.7, n[:, 2] + 0.5 * n[:, 0]))
    tone = mix(tone, rgb("#FFB8F0"), step(0.1, 0.9, -n[:, 0]) * 0.5)
    sh.tint(tone, which, "Ice", color, height, rough, 0.03)
    return color, height, rough


kit.finish({"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0.1, 0.1), (0, 0.0, 0.9)), "Tail": ("Body", (0, 0.05, -0.35), (0, 0.1, -1.1))}, weights, paint, body)
