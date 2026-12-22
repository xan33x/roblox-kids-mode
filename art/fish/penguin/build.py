"""Penguin — Ледяная впадина, Uncommon. Пингвинёнок-ныряльщик: золотые щёки, хохолок, лапки в разные стороны.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/penguin/build.py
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
kit = fishkit.Kit("penguin", {"Main": "#26345A", "Light": "#FFFFFF", "Iris": "#3FA8FF"}, OUT, 5000)
kit.blob((0, 0.04, -0.2), (0.48, 0.42, 0.56))
kit.blob((0, 0.0, 0.16), (0.42, 0.38, 0.4))
kit.blob((0, -0.03, 0.5), (0.41, 0.38, 0.37))
for s in (-1, 1):
    kit.blob((s * 0.17, -0.24, 0.42), (0.18, 0.15, 0.16))
    kit.fin([((s * (0.4 + 0.34 * t), 0.02 + 0.06 * t, 0.12 - 0.02 * t + 0.16 * t * t), 0.15 - 0.075 * t) for t in [k / 7 for k in range(8)]], 0.05, 1)
    kit.blob((s * 0.2, -0.14, -0.76), (0.15, 0.24, 0.065))
    for k in (-1, 0, 1):
        kit.blob((s * 0.2 + k * 0.085, -0.34, -0.77), (0.055, 0.09, 0.05))
kit.tube([((0, -0.34, 0.42), 0.095), ((0, -0.52, 0.38), 0.05), ((0, -0.58, 0.36), 0.025)])
for k in (-1, 0, 1):
    kit.tube([((0.05 * k, 0.0, 0.82), 0.06), ((0.11 * k, 0.05, 0.98 - 0.03 * abs(k)), 0.024)])
kit.blob((0, 0.44, -0.5), (0.14, 0.18, 0.08))
body = kit.fuse("Body", tris=4150, voxel=0.0205)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.05, 0.54), {s: (s * 0.5, -0.86, 0.08) for s in (-1, 1)}, (0.115, 0.135, 0.055))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    color = mix(color, rgb("#3F5C9A"), step(0.0, 0.6, n[:, 2]) * 0.5)
    belly = step(1.0, 0.92, np.hypot(x / 0.34, (z + 0.2) / 0.52)) * step(-0.05, -0.15, y)
    face = np.maximum(step(1.0, 0.92, np.hypot((ax - 0.15) / 0.19, (z - 0.5) / 0.22)), step(1.0, 0.92, np.hypot(x / 0.24, (z - 0.32) / 0.15))) * step(-0.05, -0.15, y)
    color = mix(color, rgb(colors["Light"]), np.maximum(belly, face))
    gold = pk.glowline(np.hypot((ax - 0.34) / 0.1, (z - 0.36) / 0.17), 0.7) * step(0.15, -0.05, y)
    color = mix(color, rgb("#FFC23B"), np.clip(gold * 1.3, 0, 1) * 0.95)
    color = mix(color, rgb("#FFE9A8"), step(0.32, 0.12, z) * belly * step(-0.02, 0.18, z) * 0.6)
    beak = step(-0.37, -0.42, y) * step(0.1, 0.2, z) * step(0.12, 0.09, ax)
    feet = step(-0.66, -0.7, z) * step(1.12, 1.0, np.hypot((ax - 0.2) / 0.17, (y + 0.2) / 0.27))
    color = mix(color, rgb("#FF9A2E"), np.maximum(beak, feet))
    tuft = step(0.86, 0.9, z)
    color = mix(color, rgb("#FFC23B"), tuft)
    height += noise(p * 26, 1) * 0.003 * (1 - np.maximum(beak, feet))
    tips = step(0.6, 0.76, ax)
    color = mix(color, rgb("#8FC8FF"), tips * 0.8)
    return pk.blush(color, p, (0.27, -0.3, 0.38), 0.08, 0.75), height, rough


kit.finish({"Root": (None, (0, 0, -0.5), (0, 0, -0.2)), "Body": ("Root", (0, 0, -0.2), (0, 0, 0.7))}, sh.still, paint, body)
