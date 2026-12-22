"""Herring — Глубокая синева, Common. Селёдка-зеркальце: пузатенькая, с лунным блеском и розовой полосой.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/herring/build.py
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
kit = fishkit.Kit("herring", {"Main": "#C8D8F0", "Light": "#FFFFFF", "Iris": "#FF6FA8"}, OUT, 5000)
sh.trunk(kit, -0.98, 0.72, 0.12, 0.26, 0.5, 0.58, -0.05, 0.1)
sh.cheeks(kit, 0.12, -0.66, -0.06, 0.14)
kit.blob((0, -0.94, 0.0), (0.12, 0.1, 0.1))
for k in range(9):  # пилка на брюшке
    y = -0.34 + 0.11 * k
    kit.tube([((0, y, -0.34 + 0.26 * abs(k / 8 - 0.4) ** 1.6), 0.05), ((0, y + 0.05, -0.43 + 0.26 * abs(k / 8 - 0.4) ** 1.6), 0.02)])
sh.fin(kit, (0, -0.04, 0.26), (0, 0.16, 0.5), 0.12, 0.05)
sh.pair(kit, (0.16, -0.38, -0.12), (0.36, -0.14, -0.2), 0.07, 0.05)
sh.fin(kit, (0, 0.42, -0.2), (0, 0.6, -0.3), 0.08, 0.045)
sh.forked(kit, 0.7, 0.42, 0.38, 0.12, 0.055)
body = kit.fuse("Body", tris=4150, voxel=0.0175, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.08), {s: (s * 0.88, -0.46, 0.06) for s in (-1, 1)}, (0.135, 0.155, 0.055))
kit.smile(skin, sh.grin(0.07, -0.05, 2.4), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    rel = z + noise(p * 4, 2) * 0.02
    color = sh.shade(color, rel, "#3A5FB8", colors["Light"], (0.1, 0.24), (-0.1, -0.24))
    color = mix(color, rgb("#FF9FC8"), pk.glowline(rel - 0.05, 0.05) * step(-0.56, -0.44, y) * 0.75)
    d = sh.scales(y, z, 0.11)
    flank = step(-0.5, -0.4, y) * step(0.7, 0.62, y)
    moon = step(0.42, 0.2, d) * flank
    color = mix(color, rgb("#FFFFFF"), moon * 0.65)
    color = mix(color, rgb("#7F9AD0"), step(0.42, 0.54, d) * flank * 0.6)
    height -= step(0.4, 0.55, d) * flank * 0.009
    fins = np.clip(step(0.3, 0.36, z) + step(0.18, 0.23, np.abs(x)) * step(-0.42, -0.34, y) + step(0.74, 0.82, y) + step(-0.36, -0.4, z), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 60, "#6F9AF0", "#E8F2FF")
    return pk.blush(color, p, (0.18, -0.76, -0.07), 0.08, 0.85), height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.1), sh.bend(0.1, 0.7), paint, body)
