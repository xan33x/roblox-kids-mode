"""Snow Crab — Ледяная впадина, Uncommon. Снежный краб: длинные ноги-ходули и сугроб вместо шапки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/snow_crab/build.py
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
kit = fishkit.Kit("snow_crab", {"Main": "#FFC0A0", "Light": "#FFFFFF", "Iris": "#3FA8E8", "Snow": "#FFFFFF"}, OUT, 5000)
kit.blob((0, 0, 0.18), (0.46, 0.4, 0.22))
kit.blob((0, -0.04, 0.12), (0.4, 0.38, 0.2))
sh.cheeks(kit, 0.24, -0.26, 0.1, 0.14)
for s in (-1, 1):
    for k in range(4):  # ходули
        a = -0.5 + 0.42 * k
        out = Vector((s * math.cos(a), math.sin(a) * 0.95, 0))
        kit.tube([(out * 0.38 + Vector((0, 0, 0.12)), 0.075), (out * 0.8 + Vector((0, 0, 0.42 - 0.03 * k)), 0.062), (out * 1.02 + Vector((0, 0, 0.0)), 0.048), (out * 1.08 + Vector((0, 0, -0.46)), 0.024)])
    kit.tube([((s * 0.3, -0.28, 0.08), 0.08), ((s * 0.56, -0.46, -0.04), 0.072), ((s * 0.6, -0.64, -0.08), 0.08)])
    kit.blob((s * 0.61, -0.76, -0.04), (0.12, 0.13, 0.14))
    kit.tube([((s * 0.55, -0.84, 0.04), 0.068), ((s * 0.53, -0.92, 0.19), 0.024)])
    kit.tube([((s * 0.67, -0.84, 0.04), 0.063), ((s * 0.69, -0.91, 0.18), 0.022)])
body = kit.fuse("Body", tris=3700, voxel=0.0185, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.06, 0.2), {s: (s * 0.46, -0.86, 0.22) for s in (-1, 1)}, (0.105, 0.12, 0.048))
kit.smile(skin, sh.grin(0.1, 0.07, 1.8), 0.015)
for x, y, z, r in ((0, 0.06, 0.36, 0.26), (0.18, 0.1, 0.34, 0.18), (-0.19, 0.08, 0.34, 0.18), (0.02, 0.22, 0.34, 0.18), (0.04, 0.04, 0.5, 0.17), (0.0, 0.05, 0.62, 0.09)):
    kit.blob((x, y, z), (r, r, r * 0.66), None, "Snow")
kit.rigid(kit.fuse("Snow", tris=550, voxel=0.0215, smooth_iterations=3, group="Snow", mat="Snow"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    r = np.hypot(x, y)
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    color = mix(color, rgb("#FF8F6F"), step(0.0, 0.5, noise(p * 6, 3)) * 0.55)
    color = mix(color, rgb("#FFF4EC"), step(-0.2, -0.7, n[:, 2]) * 0.85)
    leg = step(0.46, 0.56, r) * step(-0.5, -0.4, y)
    bands = step(0.1, 0.6, np.sin(r * 20 + z * 12))
    color = mix(color, rgb("#FFFFFF"), leg * bands * 0.8)
    color = mix(color, rgb("#8FD0F0"), leg * step(-0.2, -0.4, z))
    warts = pk.freckles(p, 0.075, 6, 0.6) * step(0.5, 0.44, r) * step(0.0, 0.3, n[:, 2])
    color = mix(color, rgb("#FFE8D8"), warts * 0.8)
    height += warts * 0.009
    color = mix(color, rgb("#8FD0F0"), step(0.06, 0.15, z) * step(-0.82, -0.87, y))
    color = pk.blush(color, p, (0.3, -0.36, 0.1), 0.085, 0.9)
    tone = mix(np.tile(rgb("#FFFFFF"), (len(p), 1)), rgb("#B8DCF8"), step(0.2, -0.5, n[:, 2]))
    sh.tint(tone, which, "Snow", color, height, rough, 0.9, (noise(p * 30, 1) * 0.004).astype(np.float32))
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.4), sh.still, paint, body)
