"""Crayfish — Джунгли водорослей, Uncommon. Синий рак-рыцарь: латы, тяжёлые клешни и хвост-веер.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/crayfish/build.py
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
kit = fishkit.Kit("crayfish", {"Main": "#2F6FE0", "Light": "#CFE8FF", "Iris": "#FFB52E"}, OUT, 5000)
kit.blob((0, -0.28, 0.02), (0.29, 0.44, 0.27))
kit.blob((0, -0.56, 0.04), (0.24, 0.24, 0.22))
kit.tube([((0, -0.68, 0.14), 0.1), ((0, -0.9, 0.18), 0.03)])
for k in range(6):  # сегменты брюшка
    y = 0.12 + 0.14 * k
    r = 0.25 - 0.022 * k
    kit.blob((0, y, 0.02 - 0.02 * k), (r, 0.095, r * 0.82))
for a in (-0.9, -0.45, 0, 0.45, 0.9):
    d = Vector((math.sin(a), math.cos(a), -0.12))
    kit.fin([(Vector((0, 0.9, -0.09)) + d * 0.32 * t, 0.085 + 0.03 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.04, 2)
for s in (-1, 1):
    kit.tube([((s * 0.18, -0.6, 0.12), 0.06), ((s * 0.22, -0.68, 0.24), 0.06)])
    kit.blob((s * 0.23, -0.7, 0.32), (0.125, 0.115, 0.125))
    kit.tube([((s * 0.2, -0.46, -0.06), 0.09), ((s * 0.42, -0.62, -0.04), 0.085), ((s * 0.46, -0.82, -0.02), 0.1)])
    kit.blob((s * 0.48, -1.0, 0.0), (0.15, 0.22, 0.12))
    kit.tube([((s * 0.41, -1.14, 0.0), 0.095), ((s * 0.38, -1.32, 0.01), 0.07), ((s * 0.43, -1.45, 0.02), 0.028)])
    kit.tube([((s * 0.56, -1.12, 0.0), 0.085), ((s * 0.61, -1.28, 0.01), 0.06), ((s * 0.53, -1.42, 0.02), 0.026)])
    for k in range(3):
        y = -0.36 + 0.18 * k
        kit.tube([((s * 0.22, y, -0.08), 0.06), ((s * 0.46, y + 0.02 + 0.05 * k, -0.04), 0.05), ((s * 0.56, y + 0.04 + 0.08 * k, -0.3), 0.024)])
body = kit.fuse("Body", tris=4100, voxel=0.0175, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.32), {s: (s * 0.6, -0.8, 0.06) for s in (-1, 1)}, (0.09, 0.1, 0.042))
kit.smile(skin, sh.grin(0.09, -0.04, 1.8), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = mix(color, rgb("#1A3A9A"), step(0.0, 0.5, noise(p * 5, 3)) * 0.7)
    color = mix(color, rgb(colors["Light"]), step(-0.3, -0.8, n[:, 2]) * step(0.28, 0.2, ax) * 0.85)
    seam = pk.glowline(np.mod((y - 0.05) / 0.14, 1) - 0.5, 0.12) * step(0.03, 0.09, y) * step(0.88, 0.82, y)
    color = mix(color, rgb("#0F2468"), seam * 0.8)
    height -= seam * 0.012
    trim = pk.glowline(np.hypot(ax, (y + 0.02) * 0.9) - 0.27, 0.02) * step(-0.12, -0.04, y) * step(0.12, 0.06, y)
    color = mix(color, rgb("#FFC93A"), trim)
    bump = pk.freckles(p, 0.075, 6, 0.7) * (step(-0.78, -0.86, y) + step(-0.02, -0.1, y) * step(0.05, 0.12, z))
    color = mix(color, rgb("#8FD0FF"), np.clip(bump, 0, 1) * 0.8)
    height += np.clip(bump, 0, 1) * 0.008
    tips = step(-1.2, -1.36, y)
    color = mix(color, rgb("#FFC93A"), tips)
    joint = pk.glowline(y + 0.82, 0.05) * step(0.3, 0.38, ax)
    color = mix(color, rgb("#FFC93A"), joint * 0.85)
    fan = step(0.94, 1.02, y)
    color = mix(color, rgb("#7FB8FF"), fan * 0.6)
    color = mix(color, rgb("#FFC93A"), step(1.17, 1.24, np.hypot(ax, y - 0.0)) * step(0.9, 1.0, y))
    return pk.blush(color, p, (0.2, -0.7, 0.0), 0.07, 0.8), height, rough


kit.finish(sh.bones(-0.5, 0.1, 1.1), sh.bend(0.05, 0.75), paint, body)
