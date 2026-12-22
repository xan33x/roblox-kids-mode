"""Magma Crab — Вулканический разлом, Uncommon. Магмовый краб: панцирь-вулканчик с кратером, раскалённые клешни.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/magma_crab/build.py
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
kit = fishkit.Kit("magma_crab", {"Main": "#4A3236", "Light": "#FFB23E", "Iris": "#FF7A1F"}, OUT, 5000)
kit.blob((0, 0, 0.0), (0.66, 0.46, 0.27))
for k in range(7):  # вулкан на спине
    t = k / 6
    r = 0.5 - 0.27 * t
    kit.blob((0, 0.1, 0.1 + 0.4 * t), (r, r * 0.82, 0.09))
for i in range(7):
    a = i / 7 * TAU
    kit.blob((math.cos(a) * 0.19, 0.1 + math.sin(a) * 0.16, 0.56), (0.085, 0.08, 0.06 + 0.02 * (i % 2)))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.3, -0.01), (0.2, 0.17, 0.16))
    kit.tube([((s * 0.2, -0.28, 0.16), 0.08), ((s * 0.24, -0.42, 0.4), 0.07)])
    kit.blob((s * 0.24, -0.45, 0.5), (0.16, 0.14, 0.16))
    kit.tube([((s * 0.52, -0.2, 0.0), 0.11), ((s * 0.8, -0.36, -0.02), 0.1), ((s * 0.9, -0.56, 0.06), 0.13)])
    kit.blob((s * 0.92, -0.72, 0.16), (0.24, 0.22, 0.25))
    kit.tube([((s * 0.82, -0.84, 0.33), 0.12), ((s * 0.76, -0.92, 0.52), 0.085), ((s * 0.82, -0.94, 0.64), 0.035)])
    kit.tube([((s * 1.04, -0.78, 0.33), 0.11), ((s * 1.1, -0.82, 0.5), 0.08), ((s * 1.01, -0.88, 0.62), 0.035)])
    for k in range(3):
        y = -0.02 + k * 0.17
        kit.tube([((s * 0.5, y, -0.08), 0.08), ((s * (0.84 - k * 0.03), y + 0.06 + k * 0.05, 0.02), 0.07), ((s * (0.98 - k * 0.05), y + 0.1 + k * 0.08, -0.32), 0.03)])
body = kit.fuse("Body", tris=4150, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 0.5), {s: (s * 0.43, -0.9, 0.02) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.smile(skin, sh.grin(0.15, -0.05, 1.2), 0.016)


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.65)
    color = mix(color, rgb("#2A1D24"), step(0.0, 0.5, noise(p * 5, 3)) * 0.8)
    r = np.hypot(x, (y - 0.1) * 1.15)
    a = np.arctan2(y - 0.1, x)
    drip = step(0.12, 0.42, np.cos(a * 5 + 0.6) * 0.5 + 0.5 - (0.55 - z) * 1.6) * step(0.12, 0.2, z) * step(0.5, 0.42, r) * step(-0.36, -0.28, y)
    crater = step(0.2, 0.16, r) * step(0.4, 0.46, z)
    k = np.maximum(np.maximum(lava(p, 4.2, 0.06, 5), drip * 0.85), crater)
    k = k * np.where(ax > 0.62, 0.8, 1.0)
    claws = step(0.72, 0.82, ax) * step(-0.52, -0.62, y)
    k = np.maximum(k, claws * step(0.34, 0.6, z))
    color = heat(color, k)
    height -= lava(p, 4.2, 0.06, 5) * 0.012
    height += drip * 0.012
    rough = np.where(k > 0.4, 0.18, rough)
    legs = step(0.72, 0.9, ax) * step(-0.14, -0.04, y) * step(-0.1, -0.28, z)
    color = heat(color, np.where(legs > 0.3, legs * 0.8, 0))
    return pk.blush(color, p, (0.36, -0.42, -0.02), 0.1, 0.8, "#FF5F4A"), height, rough


kit.finish({"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.4, 0), (0, 0.4, 0))}, sh.still, paint, body)
