"""Cobweb Ray — The Underworld, Uncommon. Скат-паутинка: на крыльях светится паутина, на хвосте висит паучок.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cobweb_ray/build.py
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
from fishkit import mix, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

kit = fishkit.Kit("cobweb_ray", {"Main": "#3C2470", "Spider": "#FF7AC8", "Iris": "#4CF5D8"}, OUT, 5000)
for i in range(15):  # плоское тело с крыльями
    t = i / 14 * 2 - 1
    ax = abs(t)
    kit.blob((t * 0.86, -0.05 + 0.16 * ax, 0.02 + 0.12 * ax * ax), (0.1, 0.56 * (1 - ax**1.7) + 0.07, 0.17 * (1 - ax) ** 0.8 + 0.045))
kit.blob((0, -0.34, 0.04), (0.33, 0.34, 0.2))
kit.blob((0, 0.05, 0.03), (0.3, 0.5, 0.17))
for s in (-1, 1):
    kit.blob((s * 0.17, -0.48, 0.17), (0.12, 0.13, 0.12))
    kit.tube([((s * 0.16, -0.62, 0.0), 0.07), ((s * 0.22, -0.82, 0.02), 0.05)])
TAIL = sh.spline([(0, 0.45, 0.02), (0, 0.8, 0.08), (0, 1.1, 0.02), (0, 1.36, 0.18)], 12)
kit.tube([(q, 0.09 - 0.055 * i / 11) for i, q in enumerate(TAIL)])
body = kit.fuse("Body", tris=3500, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.17, -0.48, 0.17), (s * 0.4, -0.84, 0.36)) for s in (-1, 1)}, (0.12, 0.135, 0.05))
kit.smile(skin, sh.grin(0.09, -0.02, 2.0), 0.018)
at = Vector((0, 1.38, 0.0))
kit.blob(at, (0.11, 0.12, 0.1), None, "Spider")
kit.blob(at + Vector((0, -0.12, -0.02)), (0.075, 0.075, 0.07), None, "Spider")
for s in (-1, 1):
    for j in range(3):
        kit.tube([(at + Vector((s * 0.08, -0.06 + 0.07 * j, 0)), 0.026), (at + Vector((s * 0.2, -0.1 + 0.11 * j, 0.06)), 0.024), (at + Vector((s * 0.24, -0.12 + 0.13 * j, -0.1)), 0.022)], "Spider")
kit.tube([(at + Vector((0, 0, 0.08)), 0.026), (TAIL[-1], 0.03)], "Spider")
spider = kit.fuse("Spider", tris=700, voxel=0.018, smooth_iterations=1, group="Spider", mat="Spider")
kit.rigid(spider, "Tail")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.25)
    color = mix(color, rgb("#6A3FC0"), step(0.5, 0.9, ax))
    color = mix(color, rgb("#CDB0FF"), step(-0.1, -0.5, n[:, 2]))
    u, v = ax, y + 0.12
    r, a = np.hypot(u, v), np.arctan2(v, u + 1e-4)
    spoke = step(0.8, 0.93, np.cos(a * 8))
    ring = step(0.7, 0.9, np.cos((r + 0.035 * np.cos(a * 8)) * 42))
    web = np.clip(spoke + ring, 0, 1) * step(0.24, 0.3, r) * step(0.05, 0.2, n[:, 2]) * step(-0.34, -0.26, y) * step(0.5, 0.44, y)
    color = mix(color, rgb("#6BFFE4"), web)
    height += web * 0.008
    color = mix(color, rgb("#FF7AC8"), step(0.62, 0.7, y) * step(0.5, 0.8, np.cos(y * 34)))
    sh.tint(mix(sh.flat(p, colors["Spider"]), rgb("#FFE46B"), pk.near(p, (0, 1.42, 0.06), 0.06)), which, "Spider", color, height, rough, 0.3)
    return pk.blush(color, p, (0.3, -0.58, 0.06), 0.085, 0.9, "#FF6FB8"), height, rough


kit.finish(sh.bones(-0.5, 0.4, 1.35), sh.bend(0.45, 1.0), paint, body)
