"""Hermit Crab — Причал, Common. Рак-отшельник: выглядывает из раковины-спирали, одна клешня больше другой.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/hermit_crab/build.py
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
kit = fishkit.Kit("hermit_crab", {"Main": "#F07A4A", "Light": "#FFE8D0", "Iris": "#4FB86B", "Shell": "#FFD9A8"}, OUT, 5000)
kit.blob((0, -0.3, -0.16), (0.36, 0.38, 0.26))
kit.blob((0, -0.02, -0.08), (0.3, 0.3, 0.26))
for s, k in ((-1, 1.0), (1, 0.72)):
    kit.tube([((s * 0.26, -0.44, -0.2), 0.1), ((s * 0.48, -0.62, -0.18), 0.09), ((s * 0.46, -0.76, -0.1), 0.11 * k)])
    c = Vector((s * 0.44, -0.86, 0.0))
    kit.blob(c, (0.19 * k, 0.18 * k, 0.22 * k))
    for dx, up in ((-0.09, 0.3), (0.09, 0.28)):
        kit.tube([(c + Vector((dx, -0.05, 0.13)) * k, 0.095 * k), (c + Vector((dx * 1.4, -0.1, up)) * k, 0.06 * k), (c + Vector((dx * 0.7, -0.13, up + 0.1)) * k, 0.028)])
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.48, 0.0), 0.06), ((s * 0.16, -0.54, 0.2), 0.055)])
    kit.blob((s * 0.16, -0.56, 0.3), (0.14, 0.12, 0.14))
    for y in (-0.36, -0.14):
        kit.tube([((s * 0.28, y, -0.22), 0.075), ((s * 0.52, y - 0.04, -0.12), 0.062), ((s * 0.62, y - 0.08, -0.42), 0.028)])
body = kit.fuse("Body", tris=2850, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.2, 0.3), {s: (s * 0.42, -0.9, 0.02) for s in (-1, 1)}, (0.1, 0.115, 0.045))
kit.smile(skin, sh.grin(0.12, -0.16, 1.4), 0.015)
PATH = sh.coil(kit, (0, 0.3, 0.2), 0.86, 2.2, wide=1.12, flip=-1, start=2.2, cone=0.0)
kit.rigid(kit.fuse("Shell", tris=1350, voxel=0.026, smooth_iterations=3, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.36)
    color = mix(color, rgb("#C9402F"), step(0.0, 0.3, z + noise(p * 5, 2) * 0.08) * 0.5)
    color = mix(color, rgb(colors["Light"]), step(-0.24, -0.36, z) * step(0.34, 0.26, np.abs(x)))
    color = mix(color, rgb("#FFF0DC"), step(-0.92, -0.99, y) * step(0.1, 0.24, z))
    dots = pk.freckles(p, 0.09, 4, 0.6) * step(-0.62, -0.72, y)
    color = mix(color, rgb("#FFC98A"), dots * 0.8)
    color = pk.blush(color, p, (0.22, -0.58, -0.14), 0.08, 0.85)
    t, d = sh.on_path(p, PATH)
    band = 0.5 + 0.5 * np.cos(t * 62)
    tone = mix(np.tile(rgb("#FFE2B8"), (len(p), 1)), rgb("#D9824F"), step(0.45, 0.8, band))
    tone = mix(tone, rgb("#FF8FA8"), step(0.35, 0.0, t) * 0.8)
    tone = mix(tone, rgb("#8A4A3A"), pk.glowline(d - 1.12, 0.09) * 0.6)
    sh.tint(tone, which, "Shell", color, height, rough, 0.3, (0.012 * band).astype(np.float32))
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.4), sh.still, paint, body)
