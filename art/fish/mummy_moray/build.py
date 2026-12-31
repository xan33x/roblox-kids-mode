"""Mummy Moray — The Underworld, Rare. Мурена-мумия: бинты сбились набок, из-под них светятся зелёные полоски.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mummy_moray/build.py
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
from fishkit import mix, rgb, step  # noqa: E402

kit = fishkit.Kit("mummy_moray", {"Main": "#EFE2C4", "Iris": "#6BF26A"}, OUT, 5000)
AXIS = sh.spline([(0, -0.62, 0.2), (0.0, -0.28, 0.04), (0.16, 0.08, -0.12), (-0.12, 0.46, -0.06), (0.1, 0.84, 0.04), (0, 1.16, 0.1)], 26)
RAD = [0.29 - 0.15 * (i / 25) ** 0.9 for i in range(26)]
kit.tube(list(zip(AXIS, RAD)))
kit.blob((0, -0.66, 0.2), (0.32, 0.34, 0.33))
sh.cheeks(kit, 0.16, -0.82, 0.06, 0.14)
for i in range(2, 25, 2):  # валики бинтов
    kit.blob(AXIS[i], (RAD[i] * 1.12, 0.05, RAD[i] * 1.12))
for i in range(5, 21):  # гребень идёт по спине
    kit.fin([(AXIS[i] + fishkit.Z * RAD[i] * 1.05, 0.12 - 0.003 * i)], 0.05, 0)
kit.tube([((0.2, -0.5, 0.42), 0.05), ((0.36, -0.36, 0.56), 0.045), ((0.34, -0.16, 0.68), 0.04), ((0.46, 0.0, 0.62), 0.035)])  # хвостик бинта
kit.tube([((-0.1, 0.98, 0.1), 0.045), ((-0.24, 1.14, 0.24), 0.04), ((-0.2, 1.32, 0.32), 0.03)])
body = kit.fuse("Body", tris=4250, voxel=0.0195, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.24), {s: (s * 0.66, -0.75, 0.06) for s in (-1, 1)}, (0.12, 0.14, 0.055))
kit.smile(skin, sh.grin(0.09, 0.04, 2.0), 0.02)


def paint(which, p, n, colors):
    x, y, z = p.T
    s = sh.Spine(p, AXIS, RAD)
    color, height, rough = pk.base(p, colors["Main"], 0.8)
    q = s.along * 1.0 + 0.9 * np.sin(s.lift * 2.0 + s.side)
    gap = step(0.86, 0.96, np.cos(q * math.pi / 2))
    color = mix(color, rgb("#C2A873"), step(0.35, 0.75, np.cos(q * math.pi / 2)) * 0.8)
    color = mix(color, rgb("#2E1A4E"), gap * step(-0.52, -0.44, y))
    slit = step(0.95, 0.99, np.cos(q * math.pi / 2)) * step(-0.44, -0.36, y)
    color = mix(color, rgb("#6BF26A"), slit)
    color = mix(color, rgb("#7A45C8"), step(1.16, 1.3, s.dist) * step(0.8, 1.1, s.lift) * step(-0.36, -0.3, y))
    color = mix(color, rgb("#7A45C8"), step(-0.8, -0.9, y) * step(0.2, 0.12, z) * 0.35)
    return pk.blush(color, p, (0.24, -0.86, 0.08), 0.085, 0.9, "#FF7F8F"), height, rough


kit.finish(sh.bones(-0.6, 0.1, 1.15), sh.bend(0.0, 0.8), paint, body)
