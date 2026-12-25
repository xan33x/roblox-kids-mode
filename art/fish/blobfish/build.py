"""Grumpy Blobfish — награда за Кракена, Rare. Капля, которой всё не нравится: нос-груша, обвисшие щёки, уголки рта вниз.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/blobfish/build.py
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
kit = fishkit.Kit("blobfish", {"Main": "#F59DB2", "Light": "#FFE6DC", "Iris": "#6E5BE0"}, OUT, 5000)
kit.blob((0, -0.08, 0.06), (0.62, 0.6, 0.5))
kit.blob((0, 0.04, -0.2), (0.7, 0.66, 0.3))  # осевший низ
kit.tube([((0, -0.56, 0.22), 0.1), ((0, -0.74, 0.12), 0.15), ((0, -0.84, -0.03), 0.2)])  # нос каплей
kit.blob((0, -0.52, -0.34), (0.4, 0.2, 0.1))  # нижняя губа
for s in (-1, 1):
    kit.blob((s * 0.42, -0.44, -0.2), (0.27, 0.26, 0.21))
    kit.tube([((s * 0.14, -0.62, 0.45), 0.055), ((s * 0.32, -0.6, 0.41), 0.075), ((s * 0.5, -0.44, 0.27), 0.055)])  # грустные веки
    kit.fin([((s * (0.62 + 0.36 * t), 0.02 + 0.16 * t, -0.2 - 0.1 * t), 0.17 - 0.03 * t) for t in [k / 6 for k in range(7)]], 0.045, 2)
kit.tube([((0, 0.4, -0.02), 0.34), ((0, 0.74, -0.02), 0.2), ((0, 0.98, 0.03), 0.1)])
sh.fan(kit, 0.96, 0.3, 0.2, 0.09, 0.14, 0.03, 0.036)
kit.fin([((0, 0.04 + 0.15 * k, 0.5 - 0.07 * k), 0.12 - 0.012 * k) for k in range(5)], 0.04, 0)
body = kit.fuse("Body", tris=4200, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.16, 0.2), {s: (s * 0.62, -0.78, 0.1) for s in (-1, 1)}, (0.12, 0.125, 0.05))
kit.smile(skin, sh.grin(0.27, -0.28, -1.5), 0.02)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    soft = noise(p * 3, 2) * 0.08
    color = mix(color, rgb("#C96BA6"), step(0.12, 0.6, z + soft) * 0.75)
    color = mix(color, rgb(colors["Light"]), step(-0.12, -0.42, z + soft) * 0.9)
    color = mix(color, rgb("#FF6A8C"), pk.near(p, (0, -0.9, -0.05), (0.24, 0.2, 0.22)) * 0.85)
    spots = pk.freckles(p, 0.13, 5, 0.6) * step(0.05, 0.25, z) * step(-0.6, -0.45, y)
    color = mix(color, rgb("#9C4F9A"), spots * 0.6)
    height += spots * 0.004
    fold = pk.glowline(np.mod(z * 7 + np.abs(x) * 1.6, 1) - 0.5, 0.1) * step(0.3, 0.42, z) * step(0.3, 0.2, np.abs(x)) * step(-0.2, -0.35, y)
    color = mix(color, rgb("#A8508F"), fold * 0.5)  # морщинки на лбу
    height -= fold * 0.006
    fins = np.clip(step(0.7, 0.78, np.abs(x)) + step(0.96, 1.04, y), 0, 1)
    color = sh.stripes(color, height, fins, np.where(y > 0.9, np.arctan2(z, y - 0.8) * 26, y * 46), "#D977B8", "#FFC3DA")
    color = mix(color, rgb("#FFFFFF"), pk.both(p, (0.2, -0.5, 0.5), (0.08, 0.1, 0.03)) * 0.5)
    return pk.blush(color, p, (0.46, -0.62, -0.12), 0.11, 0.8, "#FF5F8C"), height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.1), sh.bend(0.4, 0.95), paint, body)
