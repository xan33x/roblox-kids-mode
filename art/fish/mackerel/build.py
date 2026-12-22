"""Mackerel — Глубокая синева, Common. Скумбрия-тигр: изумрудная спина с чёрными волнами и быстрый хвост.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mackerel/build.py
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
kit = fishkit.Kit("mackerel", {"Main": "#2FC0A0", "Light": "#F8FFFC", "Iris": "#FFD23A"}, OUT, 5000)
sh.trunk(kit, -1.06, 0.86, 0.09, 0.22, 0.55, 0.92, 0, 0.12)
kit.tube([((0, -0.94, 0.0), 0.14), ((0, -1.12, 0.0), 0.05)])
sh.cheeks(kit, 0.15, -0.68, -0.06, 0.14)
sh.fin(kit, (0, -0.32, 0.24), (0, -0.14, 0.48), 0.1, 0.035)
sh.fin(kit, (0, 0.16, 0.22), (0, 0.32, 0.4), 0.09, 0.035)
sh.fin(kit, (0, 0.18, -0.22), (0, 0.34, -0.38), 0.09, 0.035)
for k in range(5):
    y = 0.42 + 0.085 * k
    for s in (1, -1):
        kit.tube([((0, y, s * (0.15 - 0.016 * k)), 0.05), ((0, y + 0.06, s * (0.225 - 0.018 * k)), 0.02)])
sh.pair(kit, (0.2, -0.4, -0.06), (0.4, -0.18, -0.12), 0.065, 0.045)
sh.forked(kit, 0.84, 0.36, 0.46, 0.11, 0.05, power=1.5)
body = kit.fuse("Body", tris=4100, voxel=0.017, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.7, 0.06), {s: (s * 0.84, -0.52, 0.1) for s in (-1, 1)}, (0.12, 0.135, 0.052))
kit.smile(skin, sh.grin(0.09, -0.06, 1.7), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    rel = z + noise(p * 4, 2) * 0.02
    color = mix(color, rgb("#1F7FB8"), step(-0.3, 0.6, y) * 0.55)
    color = mix(color, rgb(colors["Light"]), step(0.03, -0.05, rel))
    wavy = np.sin(y * 34 + 1.5 * np.sin(z * 24 + y * 5))
    bars = step(0.1, 0.5, wavy) * step(0.02, 0.08, rel) * step(-0.62, -0.5, y) * step(0.84, 0.76, y)
    color = mix(color, rgb("#0F2A3F"), bars * 0.92)
    color = mix(color, rgb("#A8FFE0"), pk.glowline(rel - 0.02, 0.022) * step(-0.6, -0.48, y) * 0.8)
    height += bars * 0.003
    fins = np.clip(step(0.25, 0.3, np.abs(z) + 0.05 * y) * step(-0.36, -0.28, y) * step(0.84, 0.7, y) + step(0.86, 0.94, y) + step(0.21, 0.26, np.abs(x)), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 66, "#1F6F8F", "#8FF0E0")
    return pk.blush(color, p, (0.2, -0.8, -0.06), 0.075, 0.8), height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.2), sh.bend(0.05, 0.75), paint, body)
