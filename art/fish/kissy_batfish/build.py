"""Kissy Batfish — награда за Кракена, Rare. Ходит по дну на плавниках и тянется поцеловать: алые губы, ресницы, рожок.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/kissy_batfish/build.py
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
kit = fishkit.Kit("kissy_batfish", {"Main": "#D59A5F", "Light": "#FFF0D8", "Iris": "#35B8E8", "Lips": "#FF2448", "Lash": "#2A1730"}, OUT, 5000)
kit.blob((0, 0.06, 0.0), (0.6, 0.58, 0.19))
kit.blob((0, -0.34, 0.1), (0.42, 0.38, 0.28))
kit.tube([((0, -0.56, 0.34), 0.08), ((0, -0.68, 0.48), 0.05), ((0, -0.72, 0.6), 0.036)])  # рожок
kit.blob((0, -0.73, 0.64), (0.07, 0.07, 0.07))
for s in (-1, 1):
    kit.blob((s * 0.5, 0.18, -0.01), (0.27, 0.36, 0.13))
    kit.blob((s * 0.22, -0.44, 0.3), (0.18, 0.17, 0.18))  # бугорки глаз
    kit.tube([((s * 0.6, 0.18, -0.04), 0.13), ((s * 0.92, 0.1, -0.08), 0.1), ((s * 0.98, 0.0, -0.4), 0.075)])  # локти
    kit.fin([((s * (0.98 + 0.03 * k), -0.05 - 0.07 * k, -0.46), 0.11 - 0.014 * k) for k in range(4)], 0.045, 2)
    kit.tube([((s * 0.24, -0.2, -0.1), 0.1), ((s * 0.32, -0.32, -0.3), 0.07), ((s * 0.33, -0.36, -0.44), 0.06)])
    kit.fin([((s * 0.33, -0.4 - 0.06 * k, -0.47), 0.08 - 0.01 * k) for k in range(3)], 0.04, 2)
kit.tube([((0, 0.5, 0.0), 0.2), ((0, 0.82, 0.02), 0.12), ((0, 1.04, 0.05), 0.07)])
sh.fan(kit, 1.02, 0.24, 0.17, 0.07, 0.1, 0.06, 0.036)
body = kit.fuse("Body", tris=3200, voxel=0.0195, smooth_iterations=3)
skin = fishkit.bvh(body)
for s in (-1, 1):  # губы бантиком
    kit.tube([((0, -0.76, 0.06), 0.05), ((s * 0.09, -0.79, 0.1), 0.075), ((s * 0.19, -0.73, 0.03), 0.055), ((s * 0.25, -0.65, -0.02), 0.03)], "Lips")
    kit.tube([((0, -0.79, -0.06), 0.085), ((s * 0.12, -0.75, -0.055), 0.07), ((s * 0.25, -0.65, -0.02), 0.03)], "Lips")
kit.rigid(kit.fuse("Lips", tris=900, voxel=0.015, smooth_iterations=2, group="Lips", mat="Lips"), "Body")
kit.many_eyes(skin, {s: ((s * 0.22, -0.42, 0.31), (s * 0.42, -0.86, 0.22)) for s in (-1, 1)}, (0.13, 0.145, 0.052), far=0.6)
sh.lashes(kit, (-1, 1), 0.13, 0.018)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.45)
    color = mix(color, rgb("#8F4F3A"), step(-0.1, 0.5, noise(p * 4, 3)) * step(0.0, 0.12, z) * 0.7)
    knobs = pk.freckles(p, 0.1, 5, 0.65) * step(0.02, 0.1, z) * step(-0.42, -0.3, y)
    color = mix(color, rgb("#FFE0A0"), knobs * 0.85)
    height += knobs * 0.012
    color = mix(color, rgb(colors["Light"]), step(-0.02, -0.09, z) * step(0.8, 0.7, ax))
    color = mix(color, rgb(colors["Light"]), pk.near(p, (0, -0.74, -0.02), (0.42, 0.24, 0.18)) * 0.75)
    limbs = np.clip(step(0.78, 0.88, ax) + step(-0.2, -0.3, z) + step(0.98, 1.06, y), 0, 1)
    color = mix(color, rgb("#E8683F"), limbs * 0.9)
    tips = step(-0.42, -0.45, z) + step(1.16, 1.24, y)
    color = mix(color, rgb("#FFC46B"), np.clip(tips, 0, 1) * 0.7)
    color = mix(color, rgb("#E8683F"), step(0.42, 0.52, z) * step(-0.58, -0.64, y))
    color = mix(color, rgb("#FFF3B0"), step(0.57, 0.6, z) * step(-0.62, -0.68, y))
    color = pk.blush(color, p, (0.4, -0.6, 0.1), 0.1, 0.9, "#FF5F7A")
    tone = mix(sh.flat(p, colors["Lips"]), rgb("#FF8FA0"), step(0.35, 0.95, n[:, 2]) * 0.55)
    tone = mix(tone, rgb("#B80F35"), pk.glowline(z + 0.012 + 0.6 * x * x, 0.016) * 0.9)
    sh.tint(tone, which, "Lips", color, height, rough, 0.07)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.35, 1.2), sh.bend(0.5, 1.0), paint, body)
