"""Jellyfish — Причал, Legendary. Купол с кружевным краем и светящимися узорами, волнистые щупальца.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/jellyfish/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#C77BFF", "Light": "#FFE3FF", "Iris": "#FF5FA8"}
kit = fishkit.Kit("jellyfish", COLORS, OUT, 15000)

for k in range(9):  # купол
    t = k / 8
    r = 0.72 * math.sin(math.pi * (0.16 + 0.36 * t))
    kit.blob((0, 0, 0.62 - 0.5 * t), (r, r, 0.2))
kit.blob((0, 0, 0.55), (0.46, 0.46, 0.3))
for k in range(12):  # кружево по краю
    a = (k + 0.5) / 12 * TAU
    kit.blob((math.cos(a) * 0.66, math.sin(a) * 0.66, 0.0), (0.17, 0.17, 0.13))
for k in range(8):  # тонкие щупальца
    a = (k + 0.5) / 8 * TAU
    c, s = math.cos(a), math.sin(a)
    kit.tube([((c * (0.52 + 0.09 * math.sin(i * 0.95 + k * 1.7)) - s * 0.09 * math.cos(i * 0.9 + k), s * (0.52 + 0.09 * math.sin(i * 0.95 + k * 1.7)) + c * 0.09 * math.cos(i * 0.9 + k),
                -0.02 - i * (0.135 + 0.012 * (k % 3))), 0.062 - 0.0042 * i) for i in range(10)])
for k in range(4):  # пышные ленты в середине
    a = k / 4 * TAU
    c, s = math.cos(a), math.sin(a)
    for i in range(12):
        w = math.sin(i * 1.15 + k * 1.3)
        r = 0.115 - 0.006 * i
        kit.blob((c * 0.2 + w * 0.075, s * 0.2 + math.cos(i * 1.15 + k) * 0.075, -0.02 - i * 0.075), (r, r, 0.07))
body = kit.fuse("Body", tris=9600, voxel=0.019, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0, 0.3), {s: (s * 0.4, -0.92, 0.04) for s in (-1, 1)}, (0.13, 0.155, 0.055))
kit.smile(skin, [(x, 0.17 + 2.2 * x * x) for x in (-0.09, -0.06, -0.03, 0, 0.03, 0.06, 0.09)], 0.014)

BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.2)),
    "Body": ("Root", (0, 0, 0.0), (0, 0, 0.8)),
    "Tail": ("Body", (0, 0, 0.0), (0, 0, -1.2)),
}


def weights(co):
    k = (1 - fishkit.smooth(-1.1, -0.1, co.z)) * 0.85
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    a, r = np.arctan2(y, x), np.hypot(x, y)
    dome = step(-0.06, 0.02, z)
    color = mix(color, rgb("#7B5CFF"), step(0.35, 0.85, z))
    color = mix(color, rgb("#FF8FE0"), step(0.24, 0.02, z) * dome * 0.8)
    rib = np.exp(-((np.abs(np.sin(a * 6)) * r / 0.05) ** 2)) * dome * step(0.86, 0.6, z)
    color = mix(color, rgb("#FFF0A8"), rib * 0.55)
    height -= rib * 0.006
    petal = np.abs(r - 0.3 - 0.07 * np.cos(a * 4)) / 0.03
    color = mix(color, rgb("#9CFBFF"), np.exp(-petal**2) * step(0.55, 0.66, z) * 0.95)
    glow = pk.freckles(p, 0.12, 5, 0.5) * dome * step(0.2, 0.28, z) * step(0.7, 0.6, z)
    color = mix(color, rgb("#B8FFF4"), glow * 0.85)
    edge = pk.glowline(z - 0.02, 0.05) * step(0.6, 0.68, r)
    color = mix(color, rgb("#FFF3C4"), edge * 0.8)
    arms = (1 - dome) * step(0.42, 0.34, r)
    thin = (1 - dome) * (1 - step(0.42, 0.34, r))
    color = mix(color, rgb("#FFB3EC"), arms)
    color = mix(color, rgb("#FFF0FF"), arms * (0.5 + 0.5 * np.cos(z * 80)) * 0.6)
    color = mix(color, mix(np.tile(rgb("#B06BFF"), (len(p), 1)), rgb("#6BE9FF"), step(-0.2, -1.1, z)), thin)
    color = mix(color, rgb("#F4FFFF"), thin * pk.glowline(np.mod(z, 0.16) - 0.08, 0.02) * 0.8)
    color = pk.blush(color, p, (0.42, -0.55, 0.2), 0.1, 0.8, "#FF6FA8")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
