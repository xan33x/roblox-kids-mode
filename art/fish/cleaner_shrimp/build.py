"""Cleaner Shrimp — Риф, Common. Креветка-чистильщица: алая спинка с белой полосой и щёточки вместо клешней.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cleaner_shrimp/build.py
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
kit = fishkit.Kit("cleaner_shrimp", {"Main": "#F0392F", "Light": "#FFF6E8", "Iris": "#3FC8E8"}, OUT, 5000)
AXIS = sh.spline([(0, -0.6, 0.06), (0, -0.3, 0.2), (0, 0.04, 0.24), (0, 0.36, 0.12), (0, 0.6, -0.08)], 12)
for i, q in enumerate(AXIS):
    r = 0.27 - 0.13 * (i / 11) ** 1.2
    kit.blob(q, (r * 0.92, 0.12, r))
kit.blob((0, -0.62, 0.08), (0.27, 0.27, 0.25))
sh.cheeks(kit, 0.15, -0.74, 0.0, 0.13)
kit.tube([((0, -0.78, 0.24), 0.07), ((0, -0.98, 0.34), 0.026)])
for s in (-1, 1):
    kit.tube([((s * 0.12, -0.74, 0.22), 0.05), ((s * 0.26, -0.92, 0.46), 0.036), ((s * 0.42, -0.86, 0.68), 0.026)])
    kit.tube([((s * 0.18, -0.56, -0.1), 0.065), ((s * 0.36, -0.8, -0.14), 0.055), ((s * 0.36, -0.98, 0.02), 0.06)])  # лапка со щёточкой
    for k in range(3):
        kit.tube([((s * 0.36, -0.98, 0.04), 0.05), ((s * (0.28 + 0.08 * k), -1.06, 0.2), 0.026)])
    for k in range(4):
        y = -0.42 + 0.2 * k
        kit.tube([((s * 0.13, y, 0.0), 0.06), ((s * 0.3, y - 0.05, -0.16), 0.048), ((s * 0.32, y - 0.1, -0.34), 0.024)])
for a in (-0.8, -0.27, 0.27, 0.8):
    d = Vector((math.sin(a), math.cos(a) * 0.86, -0.42 * math.cos(a)))
    kit.fin([(AXIS[-1] + d * 0.32 * t, 0.075 + 0.035 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.04, 2)
body = kit.fuse("Body", tris=4200, voxel=0.0165, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.14), {s: (s * 0.82, -0.56, 0.14) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.smile(skin, sh.grin(0.1, -0.02, 1.5), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    a = np.array([tuple(q) for q in AXIS], np.float32)
    k = np.argmin(((p[:, None, 1:] - a[None, :, 1:]) ** 2).sum(2), axis=1)
    up = z - a[k, 2]
    trunk = step(0.32, 0.28, np.abs(x)) * step(-0.24, -0.16, up)
    side = mix(np.tile(rgb("#FFB84A"), (len(p), 1)), rgb(colors["Light"]), step(-0.02, -0.14, up))
    f = trunk * step(0.12, 0.04, up)
    color = color * (1 - f[:, None]) + side * f[:, None]
    stripe = pk.glowline(x, 0.04) * step(0.05, 0.14, up) * step(-0.72, -0.62, y)
    color = mix(color, rgb("#FFFFFF"), np.clip(stripe * 1.6, 0, 1))
    seam = pk.glowline(np.mod(y * 5.4 + 0.2, 1) - 0.5, 0.07) * trunk * step(-0.42, -0.34, y)
    height -= seam * 0.012
    color = mix(color, rgb("#8F1A20"), seam * 0.45)
    limbs = np.clip(step(-0.12, -0.2, up) + step(0.3, 0.36, np.abs(x)) + step(-0.84, -0.92, y), 0, 1)
    color = mix(color, rgb("#FFFFFF"), limbs * step(0.0, 0.4, np.sin((z + np.abs(x)) * 34)) * 0.9)
    fan = step(0.62, 0.72, y)
    color = mix(color, rgb("#FFFFFF"), fan * pk.freckles(p, 0.1, 3, 0.9) * 0.9)
    return pk.blush(color, p, (0.22, -0.78, 0.02), 0.075, 0.8, "#FF8FA0"), height, rough


kit.finish(sh.bones(-0.6, 0.05, 0.9), sh.bend(0.0, 0.6), paint, body)
