"""Triggerfish — Риф, Rare. Спинорог: ромб с крупными белыми горошинами, жёлтые губки-помада, шип на спине.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/triggerfish/build.py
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
kit = fishkit.Kit("triggerfish", {"Main": "#23305F", "Light": "#FFFFFF", "Iris": "#FF9A2E"}, OUT, 5000)
for k in range(17):
    t = k / 16
    h = 0.14 + 0.4 * (1 - abs(2 * min(1, t * 0.96 + 0.05) - 1) ** 1.5)
    kit.blob((0, -0.78 + 1.3 * t, 0.0), (0.1 + 0.15 * math.sin(math.pi * min(1, t + 0.06)), 0.14, h))
kit.blob((0, -0.8, -0.02), (0.14, 0.13, 0.11))
sh.cheeks(kit, 0.15, -0.5, -0.08, 0.16)
kit.tube([((0, -0.16, 0.46), 0.075), ((0, -0.08, 0.68), 0.05), ((0, -0.02, 0.84), 0.022)])
sh.fin(kit, (0, -0.04, 0.46), (0, 0.06, 0.66), 0.075, 0.05)
for s in (1, -1):
    for k in range(5):
        t = k / 4
        kit.fin([((0, 0.12 + 0.34 * t + 0.09 * q, s * (0.44 - 0.2 * t + (0.24 - 0.06 * t) * q)), 0.085) for q in (0, 0.5, 1)], 0.034, 0)
sh.pair(kit, (0.2, -0.26, -0.03), (0.38, -0.1, -0.07), 0.08, 0.07)
sh.fan(kit, 0.52, 0.32, 0.26, 0.09, 0.1, rows=4)
body = kit.fuse("Body", tris=4150, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.38, 0.17), {s: (s * 0.9, -0.42, 0.08) for s in (-1, 1)}, (0.125, 0.14, 0.055))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    color = mix(color, rgb("#3F5FC8"), step(0.1, 0.5, z) * 0.5)
    belly = step(-0.02, -0.1, z + 0.28 * y) * step(-0.62, -0.5, y) * step(0.5, 0.4, y)
    d = np.hypot(np.mod(y / 0.21 + 0.5 * (np.floor(z / 0.18) % 2), 1) - 0.5, np.mod(z / 0.18, 1) - 0.5)
    polka = step(0.4, 0.33, d) * belly
    color = mix(color, rgb("#FFFFFF"), polka)
    saddle = step(0.18, 0.28, z) * step(-0.24, -0.14, y) * step(0.36, 0.26, y)
    color = mix(color, rgb("#FFD23A"), saddle * (1 - pk.freckles(p, 0.09, 4, 0.8)))
    lips = step(-0.78, -0.85, y)
    color = mix(color, rgb("#FFC22E"), lips)
    ring = pk.glowline(y + 0.7, 0.022)
    color = mix(color, rgb("#FFFFFF"), ring * 0.95)
    stripe = pk.glowline(z - 0.02 + 0.55 * (y + 0.5), 0.02) * step(-0.64, -0.56, y) * step(-0.2, -0.3, y)
    color = mix(color, rgb("#4FE0FF"), stripe)
    fins = np.clip(step(0.46, 0.53, np.abs(z) + 0.55 * np.clip(y - 0.1, 0, 1)) * step(0.06, 0.12, y) + step(0.54, 0.62, y) + step(0.23, 0.28, np.abs(x)), 0, 1)
    color = sh.stripes(color, height, fins, (y + np.abs(z)) * 58, "#2FB8E8", "#E8FFFF")
    return pk.blush(color, p, (0.24, -0.56, -0.06), 0.08, 0.85, "#FF7F98"), height, rough


kit.finish(sh.bones(-0.4, 0.15, 0.95), sh.bend(0.2, 0.65), paint, body)
