"""Tuna — Глубокая синева, Common. Крепкий тунец-торпеда: стальной блеск, жёлтые плавнички, хвост-полумесяц.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/tuna/build.py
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
kit = fishkit.Kit("tuna", {"Main": "#3E7FC4", "Light": "#F6FBFF", "Iris": "#2FA8E8"}, OUT, 5000)
sh.trunk(kit, -1.0, 0.82, 0.12, 0.34, 0.5, 0.78, 0, 0.06)
for s in (-1, 1):
    kit.blob((s * 0.18, -0.62, -0.08), (0.17, 0.2, 0.18))
kit.blob((0, -0.96, -0.05), (0.13, 0.09, 0.08))
sh.fin(kit, (0, -0.3, 0.38), (0, 0.0, 0.68), 0.14, 0.05)
sh.fin(kit, (0, 0.14, 0.32), (0, 0.34, 0.56), 0.1, 0.035)
sh.fin(kit, (0, 0.18, -0.3), (0, 0.38, -0.54), 0.09, 0.035)
sh.pair(kit, (0.26, -0.36, -0.06), (0.56, 0.0, -0.14), 0.09, 0.04)
for k in range(4):
    y = 0.46 + 0.09 * k
    for z in (1, -1):
        kit.fin([((0, y, z * (0.19 - 0.025 * k)), 0.05), ((0, y + 0.05, z * (0.25 - 0.025 * k)), 0.026)], 0.03, 0)
for z in (1, -1):
    kit.fin([((0, 0.8 + 0.34 * t**1.6, z * 0.5 * t), 0.14 - 0.075 * t) for t in [k / 8 for k in range(9)]], 0.036, 0)
body = kit.fuse("Body", tris=4100, voxel=0.019)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.1), {s: (s * 0.82, -0.56, 0.1) for s in (-1, 1)}, (0.13, 0.15, 0.06))
kit.smile(skin, sh.grin(0.11, -0.09, 1.4), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    rel = z + noise(p * 4, 2) * 0.03
    color = sh.shade(color, rel, "#17335F", colors["Light"], (0.04, 0.2), (0.0, -0.14))
    color = mix(color, rgb("#7FE0FF"), pk.glowline(rel - 0.04, 0.035) * step(0.85, 0.7, y) * 0.8)
    wave = pk.glowline(np.sin(y * 26 + z * 14), 0.35) * step(0.12, 0.2, rel) * step(-0.45, -0.3, y) * step(0.7, 0.6, y)
    color = mix(color, rgb("#0D2244"), wave * 0.6)
    fins = np.clip(step(0.42, 0.48, np.abs(z)) + step(0.27, 0.33, np.abs(x)) * step(-0.42, -0.34, y), 0, 1)
    small = step(0.44, 0.48, y) * step(0.2, 0.235, np.abs(z) + 0.27 * (y - 0.46)) * step(0.8, 0.77, y)
    tail = step(0.84, 0.92, y)
    color = mix(color, rgb("#2A5A94"), np.clip(fins + tail, 0, 1))
    color = mix(color, rgb("#FFD23B"), np.clip(small + step(0.5, 0.62, np.abs(z)) * step(0.7, 0.6, y), 0, 1))
    height += tail * (0.5 + 0.5 * np.cos(z * 70)) * 0.004
    return pk.blush(color, p, (0.25, -0.68, -0.1), 0.09, 0.8), height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.1), sh.bend(0.1, 0.75), paint, body)
