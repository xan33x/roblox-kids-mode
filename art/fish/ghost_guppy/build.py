"""Ghost Guppy — The Underworld, Common. Гуппи-привидение: простыня с волнистым краем, румяные щёки и светящийся хвост.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ghost_guppy/build.py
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

TAU = math.tau
kit = fishkit.Kit("ghost_guppy", {"Main": "#EDE6FF", "Light": "#FFFFFF", "Iris": "#8A4DFF"}, OUT, 5000)
sh.trunk(kit, -0.72, 0.5, 0.2, 0.26, 0.5, 0.86, 0.05, 0.3, 0.8)
kit.blob((0, -0.4, 0.08), (0.4, 0.4, 0.42))
sh.cheeks(kit, 0.2, -0.6, -0.08, 0.16)
for z, r in ((-0.1, 0.38), (-0.22, 0.4), (-0.34, 0.42)):  # простыня
    kit.blob((0, -0.2, z), (r, r * 1.25, 0.16))
for k in range(10):  # волнистый край
    a = (k + 0.5) / 10 * TAU
    kit.blob((math.cos(a) * 0.38, -0.2 + math.sin(a) * 0.48, -0.5), (0.13, 0.13, 0.15))
kit.tube([((0, 0.4, 0.05), 0.17), ((0, 0.78, 0.12), 0.1), ((0, 1.0, 0.3), 0.06)])
for s in (-1, 1):
    sh.fin(kit, (0, 0.84, 0.16), (0, 1.16, 0.2 + s * 0.3), 0.09, 0.13, 0.05, 0, 6)
sh.pair(kit, (0.32, -0.3, -0.02), (0.62, -0.38, 0.16), 0.1, 0.085, 0.07, 1, 6)
sh.fin(kit, (0, -0.2, 0.42), (0, 0.2, 0.62), 0.1, 0.1, 0.05, 0, 6)
body = kit.fuse("Body", tris=4200, voxel=0.02, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.14), {s: (s * 0.6, -0.8, 0.05) for s in (-1, 1)}, (0.14, 0.17, 0.06))
kit.smile(skin, sh.grin(0.09, -0.1, 2.4), 0.02)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    color = mix(color, rgb("#FFFFFF"), step(0.1, 0.4, z))
    low = step(-0.2, -0.5, z)
    color = mix(color, rgb("#B08CFF"), low * 0.9)
    tail = step(0.55, 0.85, y)
    color = mix(color, rgb("#9B5CFF"), tail)
    color = mix(color, rgb("#5CFFE0"), step(0.95, 1.12, y))
    color = mix(color, rgb("#5CFFE0"), step(-0.54, -0.6, z))
    spot = pk.freckles(p, 0.24, 3, 0.35) * step(-0.3, -0.1, y) * step(-0.2, 0.0, z)
    color = mix(color, rgb("#D9C8FF"), spot)
    return pk.blush(color, p, (0.3, -0.66, -0.02), 0.1, 0.9, "#FF7FC8"), height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.2), sh.bend(0.25, 0.95), paint, body)
