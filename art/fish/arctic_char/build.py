"""Arctic Char — Ледяная впадина, Common. Арктический голец: закат на брюшке, белая кайма плавников.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/arctic_char/build.py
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
kit = fishkit.Kit("arctic_char", {"Main": "#4F7F9F", "Light": "#FF7A3C", "Iris": "#FFE06B"}, OUT, 5000)
sh.trunk(kit, -1.0, 0.76, 0.12, 0.24, 0.5, 0.8, 0, 0.16)
sh.cheeks(kit, 0.16, -0.66, -0.08, 0.15)
kit.tube([((0, -0.9, -0.1), 0.1), ((0, -1.03, -0.07), 0.07)])  # упрямая нижняя губа
for k in range(6):
    t = k / 5
    kit.fin([((0, -0.12 + 0.28 * t + 0.08 * q, 0.28 - 0.02 * t + (0.27 - 0.1 * t) * q), 0.08) for q in (0, 0.5, 1)], 0.032, 0)
sh.fin(kit, (0, 0.52, 0.16), (0, 0.62, 0.28), 0.055, 0.045)
sh.pair(kit, (0.2, -0.4, -0.12), (0.44, -0.14, -0.22), 0.08, 0.06)
sh.pair(kit, (0.09, 0.04, -0.26), (0.18, 0.22, -0.4), 0.075, 0.05, 0.032, 0)
sh.fin(kit, (0, 0.36, -0.2), (0, 0.52, -0.36), 0.09, 0.055)
sh.fan(kit, 0.74, 0.32, 0.27, 0.1, 0.11)
body = kit.fuse("Body", tris=4150, voxel=0.0175)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.08), {s: (s * 0.84, -0.52, 0.1) for s in (-1, 1)}, (0.12, 0.138, 0.055))
kit.smile(skin, sh.grin(0.11, -0.05, 1.2), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    rel = z + noise(p * 4, 2) * 0.03
    color = mix(color, rgb("#24405F"), step(0.06, 0.24, rel) * 0.9)
    color = mix(color, rgb("#FF9F6F"), step(0.0, -0.09, rel))
    color = mix(color, rgb("#FF4F2F"), step(-0.08, -0.2, rel))
    dots = pk.freckles(p, 0.09, 6, 0.6) * step(-0.05, 0.02, rel) * step(-0.55, -0.42, y) * step(0.7, 0.6, y)
    color = mix(color, rgb("#FFD8C0"), dots * 0.9)
    fins = np.clip(step(0.3, 0.36, z + 0.05 * y) * step(-0.24, -0.16, y) + step(-0.28, -0.34, z) + step(0.21, 0.27, np.abs(x)) * step(-0.44, -0.36, y) + step(0.78, 0.86, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 56, "#E8502F", "#FF9F6F")
    edge = np.clip(step(-0.4, -0.45, z) + step(0.42, 0.48, np.abs(x)) + step(1.08, 1.13, y) + step(0.52, 0.57, z), 0, 1)
    color = mix(color, rgb("#FFFFFF"), edge)
    return pk.blush(color, p, (0.24, -0.76, -0.08), 0.08, 0.8, "#FFA0A0"), height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.05), sh.bend(0.05, 0.7), paint, body)
