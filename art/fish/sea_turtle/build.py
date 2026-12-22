"""Sea Turtle — Риф, Rare. Черепашка с панцирем из шестиугольников, широкие ласты, румяные щёки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sea_turtle/build.py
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

COLORS = {"Main": "#6FC36B", "Light": "#FFF0C2", "Iris": "#B8651F"}
kit = fishkit.Kit("sea_turtle", COLORS, OUT, 5000)

kit.blob((0, 0.08, 0.02), (0.6, 0.7, 0.2))
kit.blob((0, 0.08, 0.12), (0.52, 0.61, 0.3))
kit.blob((0, 0.08, -0.08), (0.48, 0.58, 0.16))
kit.tube([((0, -0.55, 0.04), 0.16), ((0, -0.8, 0.14), 0.18)])
kit.blob((0, -0.92, 0.2), (0.27, 0.29, 0.26))
for s in (-1, 1):
    kit.blob((s * 0.13, -1.05, 0.1), (0.14, 0.13, 0.12))
    kit.fin([((s * (0.42 + 0.72 * t), -0.36 - 0.1 * math.sin(math.pi * t) + 0.36 * t * t, -0.02 + 0.1 * t), 0.17 - 0.095 * t) for t in [k / 8 for k in range(9)]], 0.055, 2)
    kit.fin([((s * (0.34 + 0.26 * t), 0.58 + 0.24 * t, -0.04), 0.12 - 0.035 * t) for t in [k / 5 for k in range(6)]], 0.048, 2)
kit.tube([((0, 0.7, -0.02), 0.08), ((0, 0.94, -0.03), 0.03)])
body = kit.fuse("Body", tris=4100, voxel=0.021)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.9, 0.24), {s: (s * 0.78, -0.62, 0.12) for s in (-1, 1)}, (0.11, 0.13, 0.05))
kit.smile(skin, [(x, 0.09 + 1.6 * x * x) for x in (-0.11, -0.07, -0.03, 0, 0.03, 0.07, 0.11)], 0.014)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.7, 0), (0, 0.4, 0)), "Tail": ("Body", (0, 0.4, 0), (0, 1.0, 0))}


def weights(co):
    k = fishkit.smooth(0.45, 0.8, co.y) * 0.7
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    oval = np.sqrt((x / 0.6) ** 2 + ((y - 0.08) / 0.7) ** 2)
    shell = step(1.03, 0.98, oval) * step(0.0, 0.05, z)
    # Шестиугольники: расстояние до границы ячейки.
    s = 0.33
    q = np.stack([x / s, (y - 0.08) / s], 1)
    g1 = np.stack([np.round(q[:, 0]), np.round(q[:, 1] / 1.732) * 1.732], 1)
    g2 = np.stack([np.floor(q[:, 0]) + 0.5, (np.floor(q[:, 1] / 1.732) + 0.5) * 1.732], 1)
    d1, d2 = ((q - g1) ** 2).sum(1), ((q - g2) ** 2).sum(1)
    c = np.where((d1 < d2)[:, None], g1, g2)
    o = np.abs(q - c)
    hexa = np.maximum(o[:, 0], o[:, 0] * 0.5 + o[:, 1] * 0.866) * 2
    color = mix(color, rgb("#2E8F86"), shell)
    color = mix(color, rgb("#57D6B0"), shell * step(0.75, 0.2, hexa) * 0.9)
    edge = step(0.82, 0.9, hexa) * shell
    color = mix(color, rgb("#FFE9A6"), edge)
    height += shell * step(0.95, 0.7, hexa) * 0.018
    rim = step(0.9, 0.94, oval) * step(1.08, 1.03, oval) * step(-0.08, -0.03, z)
    color = mix(color, rgb("#FFC867"), rim)
    color = mix(color, rgb(colors["Light"]), step(-0.05, -0.12, z) * step(1.0, 0.95, oval))
    limbs = step(1.04, 1.1, oval)
    patch = pk.freckles(p, 0.13, 4, 0.75) * limbs * step(0.2, 0.5, n[:, 2]) * (step(-0.7, -0.62, y) + step(0.3, 0.36, z))
    color = mix(color, rgb("#2F8A55"), np.clip(patch, 0, 1) * 0.8)
    color = pk.blush(color, p, (0.2, -1.1, 0.1), 0.08, 0.85)
    return color, height, rough


kit.finish(BONES, weights, paint, body)
