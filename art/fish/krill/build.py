"""Krill — Ледяная впадина, Common. Криль-огонёк: полупрозрачный, со светящимися бусинками на животе.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/krill/build.py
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
kit = fishkit.Kit("krill", {"Main": "#FFB0B8", "Light": "#FFFFFF", "Iris": "#2F3F6F"}, OUT, 5000)
AXIS = sh.spline([(0, -0.56, 0.1), (0, -0.2, 0.16), (0, 0.18, 0.1), (0, 0.5, -0.06), (0, 0.76, -0.26)], 11)
for i, q in enumerate(AXIS):
    r = 0.26 - 0.15 * (i / 10)
    kit.blob(q, (r * 0.82, 0.11, r))
kit.blob((0, -0.56, 0.1), (0.25, 0.28, 0.25))
sh.cheeks(kit, 0.13, -0.68, 0.02, 0.12)
kit.tube([((0, -0.7, 0.26), 0.055), ((0, -0.86, 0.32), 0.022)])
for s in (-1, 1):
    kit.tube([((s * 0.1, -0.68, 0.22), 0.045), ((s * 0.24, -0.86, 0.38), 0.034), ((s * 0.36, -0.8, 0.54), 0.026)])
    for k in range(6):  # ножки-реснички
        y = -0.42 + 0.17 * k
        kit.tube([((s * 0.11, y, -0.06 - 0.02 * k), 0.05), ((s * 0.2, y - 0.09, -0.26 - 0.02 * k), 0.04), ((s * 0.16, y - 0.17, -0.38 - 0.02 * k), 0.024)])
for a in (-0.7, 0, 0.7):
    d = Vector((math.sin(a), 0.66 * math.cos(a), -0.6 * math.cos(a)))
    kit.fin([(AXIS[-1] + d * 0.26 * t, 0.07 + 0.02 * math.sin(math.pi * t)) for t in [k / 4 for k in range(5)]], 0.036, 2)
body = kit.fuse("Body", tris=4150, voxel=0.0165, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.54, 0.16), {s: (s * 0.82, -0.56, 0.12) for s in (-1, 1)}, (0.13, 0.15, 0.055))
kit.smile(skin, sh.grin(0.08, 0.0, 1.8), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.06)
    a = np.array([tuple(q) for q in AXIS], np.float32)
    k = np.argmin(((p[:, None, 1:] - a[None, :, 1:]) ** 2).sum(2), axis=1)
    up = z - a[k, 2]
    trunk = step(0.28, 0.24, np.abs(x)) * step(-0.22, -0.14, up)
    color = mix(color, rgb("#FF6F7F"), step(0.02, 0.2, up) * 0.75)
    color = mix(color, rgb("#FFF0EE"), step(0.0, -0.14, up) * trunk * 0.7)
    seam = pk.glowline(np.mod(y * 6.6, 1) - 0.5, 0.08) * trunk * step(-0.36, -0.28, y)
    color = mix(color, rgb("#D83F5F"), seam * 0.45)
    height -= seam * 0.011
    gut = pk.glowline(up - 0.0, 0.03) * trunk
    color = mix(color, rgb("#FF3F4F"), gut * 0.6)
    bead = pk.glowline(np.hypot(np.mod(y / 0.13, 1) - 0.5, (up + 0.1) / 0.13), 0.24) * trunk * step(-0.44, -0.36, y)
    color = mix(color, rgb("#4FF0FF"), np.clip(bead * 1.5, 0, 1))
    height += bead * 0.01
    limbs = step(-0.18, -0.26, up)
    color = mix(color, rgb("#FFD8DC"), limbs * 0.7)
    return pk.blush(color, p, (0.2, -0.7, 0.04), 0.07, 0.8, "#FF4F7F"), height, rough


kit.finish(sh.bones(-0.5, 0.05, 0.9), sh.bend(0.0, 0.6), paint, body)
