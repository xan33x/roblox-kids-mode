"""Crab — Причал, Uncommon. Пухлый краб с большими клешнями, глаза на стебельках.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/crab/build.py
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

COLORS = {"Main": "#F0583A", "Light": "#FFE3C2", "Iris": "#2FB58C"}
kit = fishkit.Kit("crab", COLORS, OUT, 5000)

kit.blob((0, 0, 0.0), (0.66, 0.44, 0.3))
kit.blob((0, 0.05, 0.1), (0.54, 0.38, 0.32))
for s in (-1, 1):
    kit.blob((s * 0.34, -0.24, -0.02), (0.22, 0.2, 0.18))  # щёчки
    kit.tube([((s * 0.18, -0.24, 0.3), 0.075), ((s * 0.2, -0.3, 0.52), 0.07)])
    kit.blob((s * 0.2, -0.32, 0.62), (0.17, 0.15, 0.17))
    kit.tube([((s * 0.52, -0.2, 0.02), 0.11), ((s * 0.82, -0.36, 0.0), 0.1), ((s * 0.9, -0.56, 0.1), 0.12)])
    kit.blob((s * 0.92, -0.72, 0.22), (0.2, 0.2, 0.25))
    kit.tube([((s * 0.84, -0.82, 0.38), 0.11), ((s * 0.78, -0.9, 0.58), 0.08), ((s * 0.82, -0.92, 0.7), 0.035)])
    kit.tube([((s * 1.02, -0.76, 0.38), 0.1), ((s * 1.08, -0.8, 0.56), 0.075), ((s * 1.0, -0.86, 0.68), 0.035)])
    for k in range(3):
        y = -0.02 + k * 0.17
        kit.tube([((s * 0.5, y, -0.08), 0.075), ((s * (0.84 - k * 0.03), y + 0.06 + k * 0.05, 0.03), 0.065),
                  ((s * (0.98 - k * 0.05), y + 0.1 + k * 0.08, -0.34), 0.03)])
body = kit.fuse("Body", tris=4150, voxel=0.02)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.1, 0.62), {s: (s * 0.43, -0.9, 0.02) for s in (-1, 1)}, (0.12, 0.135, 0.05))
kit.smile(skin, [(x, -0.03 + 1.3 * x * x) for x in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)], 0.016)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.4, 0), (0, 0.4, 0))}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    ax = np.abs(x)
    color = mix(color, rgb("#C93A2C"), step(0.1, 0.42, z + noise(p * 4, 3) * 0.05) * step(0.7, 0.5, ax) * 0.55)
    dots = pk.freckles(p, 0.17, 4, 0.75) * step(0.02, 0.14, z) * step(0.62, 0.5, ax) * step(-0.2, -0.1, y)
    color = mix(color, rgb("#FFB56B"), dots * 0.9)
    height += dots * 0.012
    color = mix(color, rgb(colors["Light"]), step(-0.06, -0.2, z) * step(0.62, 0.48, ax))
    claws = step(0.7, 0.8, ax) * step(-0.5, -0.6, y)
    color = mix(color, rgb("#FF7A4D"), claws * 0.6)
    color = mix(color, rgb("#FFE9CF"), claws * step(0.5, 0.66, z))
    legs = step(0.72, 0.9, ax) * step(-0.12, -0.02, y)
    color = mix(color, rgb("#FFC08A"), legs * step(-0.1, -0.28, z))
    color = pk.blush(color, p, (0.4, -0.42, -0.02), 0.1, 0.8, "#FF9FB0")
    return color, height, rough


kit.finish(BONES, lambda co: {"Body": 1.0}, paint, body)
