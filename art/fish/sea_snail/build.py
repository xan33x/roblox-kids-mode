"""Sea Snail — Причал, Uncommon. Морская улитка: бирюзовая раковина-башенка, рожки с глазами, медленная и счастливая.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sea_snail/build.py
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
kit = fishkit.Kit("sea_snail", {"Main": "#FFB6C8", "Light": "#FFF2F4", "Iris": "#7F5BFF", "Shell": "#5FD0D8"}, OUT, 5000)
for k in range(12):  # подошва
    t = k / 11
    w = 0.14 + 0.2 * math.sin(math.pi * min(1, t * 0.9 + 0.12))
    kit.blob((0, -0.72 + 1.5 * t, -0.42 + 0.03 * math.sin(t * 3)), (w, 0.13, 0.12 + 0.05 * math.sin(math.pi * t)))
kit.tube([((0, -0.5, -0.36), 0.22), ((0, -0.66, -0.12), 0.21), ((0, -0.72, 0.04), 0.22)])
kit.blob((0, -0.74, 0.06), (0.27, 0.26, 0.24))
sh.cheeks(kit, 0.15, -0.86, -0.02, 0.12)
for s in (-1, 1):
    kit.tube([((s * 0.12, -0.74, 0.22), 0.06), ((s * 0.17, -0.8, 0.44), 0.05)])
    kit.blob((s * 0.18, -0.82, 0.54), (0.14, 0.13, 0.14))
    kit.tube([((s * 0.08, -0.94, -0.06), 0.045), ((s * 0.13, -1.06, -0.1), 0.05)])
body = kit.fuse("Body", tris=2700, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.45, 0.54), {s: (s * 0.42, -0.9, 0.02) for s in (-1, 1)}, (0.1, 0.115, 0.045))
kit.smile(skin, sh.grin(0.11, -0.03, 1.4), 0.015)
PATH = []
for i in range(46):  # раковина-башенка: витки поднимаются к вершине
    t = i / 45
    a, r = -t * 3.4 * TAU + 1.0, 0.36 * t**0.85 + 0.015
    PATH.append((Vector((math.sin(a) * r, 0.42 - 0.24 * t + math.cos(a) * r * 0.92, 0.76 - 0.8 * t**0.9)), 0.05 + 0.24 * t, t))
for at, r, _ in PATH:
    kit.blob(at, (r, r, r * 0.92), None, "Shell")
kit.rigid(kit.fuse("Shell", tris=1500, voxel=0.0235, smooth_iterations=2, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    color = mix(color, rgb("#FF7FA0"), step(-0.1, 0.5, noise(p * 5, 3)) * 0.45)
    color = mix(color, rgb(colors["Light"]), step(-0.47, -0.53, z))
    dots = pk.freckles(p, 0.09, 5, 0.55) * step(-0.44, -0.38, z)
    color = mix(color, rgb("#FFF0F4"), dots * 0.85)
    skirt = pk.glowline(z + 0.45, 0.03) * step(0.8, 0.7, np.abs(y))
    color = mix(color, rgb("#FF6F98"), skirt * 0.8)
    color = pk.blush(color, p, (0.2, -0.92, 0.0), 0.075, 0.85, "#FF5F8A")
    t, d = sh.on_path(p, PATH)
    tone = mix(np.tile(rgb("#FFF0B8"), (len(p), 1)), rgb("#4FD0D0"), step(0.05, 0.4, t))
    tone = mix(tone, rgb("#3F78E0"), step(0.55, 1.0, t) * 0.8)
    wave = 0.5 + 0.5 * np.cos(np.arctan2(x, y - 0.3) * 9 + t * 30)
    tone = mix(tone, rgb("#FFFFFF"), step(0.7, 0.9, wave) * 0.75)
    seam = pk.glowline(d - 1.05, 0.08)
    tone = mix(tone, rgb("#1F4F96"), seam * 0.6)
    sh.tint(tone, which, "Shell", color, height, rough, 0.18, (-seam * 0.014).astype(np.float32))
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.35, 0.9, -0.4), sh.bend(0.4, 0.8), paint, body)
