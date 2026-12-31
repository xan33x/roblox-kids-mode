"""Gargoyle Ray — The Underworld, Legendary. Каменный скат-горгулья: рога, крылья с трещинами, в трещинах тлеет огонь.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/gargoyle_ray/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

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

kit = fishkit.Kit("gargoyle_ray", {"Main": "#8A86A8", "Horn": "#3A3358", "Iris": "#FF8A1E"}, OUT, 15000)
for i in range(23):
    t = i / 22 * 2 - 1
    ax = abs(t)
    kit.blob((t * 1.14, -0.06 + 0.24 * ax, 0.0 + 0.42 * ax**1.6), (0.1, 0.58 * (1 - ax**1.8) + 0.09, 0.2 * (1 - ax) ** 0.8 + 0.055))
for s in (-1, 1):  # пальцы крыльев
    for y, r in ((-0.2, 1.0), (0.14, 0.9), (0.4, 0.7)):
        kit.tube([((s * 0.2, y * 0.4, 0.12), 0.08), ((s * 0.62 * r, y * 0.8, 0.22), 0.065), ((s * 1.12 * r, y + 0.1, 0.44 * r), 0.045)])
kit.blob((0, 0.06, 0.05), (0.36, 0.6, 0.25))
kit.blob((0, -0.56, 0.14), (0.36, 0.34, 0.32))
kit.blob((0, -0.8, 0.02), (0.26, 0.18, 0.16))
sh.cheeks(kit, 0.2, -0.74, 0.02, 0.15)
for s in (-1, 1):
    sh.fin(kit, (s * 0.28, -0.46, 0.28), (s * 0.56, -0.36, 0.44), 0.11, 0.045, 0.055, 1, 6)  # уши
TAIL = sh.spline([(0, 0.56, 0.04), (0.06, 0.9, 0.1), (-0.06, 1.2, 0.04), (0, 1.5, 0.2)], 14)
kit.tube([(q, 0.13 - 0.07 * i / 13) for i, q in enumerate(TAIL)])
kit.fin([(TAIL[-1] + Vector((0, 0.05 * k, 0.02 * k)), 0.15 - 0.035 * k) for k in range(4)], 0.055, 0)
body = kit.fuse("Body", tris=8000, voxel=0.0235, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.18), {s: (s * 0.68, -0.72, 0.1) for s in (-1, 1)}, (0.13, 0.135, 0.056))
kit.smile(skin, sh.grin(0.13, -0.02, 1.4), 0.022)
sh.teeth(kit, skin, [(-0.11, -0.06), (0.11, -0.06)], (0.034, 0.03, 0.06))
for s in (-1, 1):
    pts = sh.spline([(s * 0.16, -0.5, 0.42), (s * 0.26, -0.42, 0.62), (s * 0.22, -0.52, 0.82), (s * 0.1, -0.62, 0.9)], 10)
    kit.tube([(q, 0.09 * (1 - i / 9) ** 0.8 + 0.025) for i, q in enumerate(pts)], "Horn")
for k in range(5):
    kit.tube([((0, -0.24 + 0.2 * k, 0.26 - 0.02 * k), 0.07), ((0, -0.18 + 0.2 * k, 0.42 - 0.03 * k), 0.022)], "Horn")
kit.rigid(kit.fuse("Horn", tris=1500, voxel=0.019, smooth_iterations=1, group="Horn", mat="Horn"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.85)
    color = mix(color, rgb("#625C86"), step(-0.1, 0.5, noise(p * 4, 3)))
    color = mix(color, rgb("#B9B6D0"), step(0.25, 0.6, noise(p * 7, 8)) * 0.7)
    w = p + 0.06 * np.stack([noise(p * 4, 21), noise(p * 4, 22), noise(p * 4, 23)], 1)
    crack = np.minimum(np.abs(np.sin(w[:, 0] * 7 + w[:, 1] * 3)), np.abs(np.sin(w[:, 1] * 8 - w[:, 0] * 4)))
    crack = step(0.12, 0.05, crack) * step(-0.36, -0.26, y) * step(0.0, 0.3, n[:, 2])
    color = mix(color, rgb("#FF7A1E"), crack)
    height -= crack * 0.01
    moss = step(0.2, 0.45, noise(p * 5, 12)) * step(0.4, 0.8, n[:, 2]) * step(0.1, 0.0, crack)
    color = mix(color, rgb("#6A9A6E"), moss * 0.9)
    color = mix(color, rgb("#FF7A1E"), step(1.52, 1.6, y))
    ear = step(0.4, 0.46, ax) * step(-0.3, -0.38, y) * step(0.32, 0.36, z)
    color = mix(color, rgb("#C07AA8"), ear)
    sh.white(which, "Teeth", color, height, "#F6EBD2")
    horn = mix(sh.flat(p, colors["Horn"]), rgb("#8E7AD8"), step(0.72, 0.86, z))
    sh.tint(horn, which, "Horn", color, height, rough, 0.5)
    return pk.blush(color, p, (0.3, -0.8, 0.06), 0.085, 0.8, "#E0709A"), height, rough


kit.finish(sh.bones(-0.6, 0.4, 1.4), sh.bend(0.5, 1.2), paint, body)
