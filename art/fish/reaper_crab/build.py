"""Reaper Crab — The Underworld, Epic. Краб-жнец: тёмный капюшон, вместо клешней светящиеся косы, а сам добряк.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/reaper_crab/build.py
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

kit = fishkit.Kit("reaper_crab", {"Main": "#EADFFF", "Cloak": "#33205E", "Wood": "#8A5A34", "Blade": "#5CFFE0", "Iris": "#B45CFF"}, OUT, 15000)
kit.blob((0, -0.12, 0.0), (0.5, 0.44, 0.38))
kit.blob((0, -0.42, 0.06), (0.36, 0.24, 0.27))
sh.cheeks(kit, 0.22, -0.56, -0.04, 0.14)
for s in (-1, 1):
    for j in range(3):
        y = -0.1 + j * 0.24
        kit.tube([((s * 0.36, y, -0.16), 0.1), ((s * 0.72, y + 0.05 * (j - 1), -0.02), 0.085), ((s * 0.9, y + 0.1 * (j - 1), -0.42), 0.05)])
    kit.tube([((s * 0.38, -0.36, -0.04), 0.1), ((s * 0.72, -0.56, -0.02), 0.1)])
    kit.blob((s * 0.8, -0.62, 0.02), (0.15, 0.16, 0.15))
body = kit.fuse("Body", tris=4800, voxel=0.022, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.1), {s: (s * 0.78, -0.7, 0.08) for s in (-1, 1)}, (0.13, 0.15, 0.055))
kit.smile(skin, sh.grin(0.1, -0.08, 2.0), 0.02)


def cloak(u, v):
    """Капюшон: открыт спереди, сверху острый колпак, сзади рваный подол."""
    a = (u - 0.5) * (4.5 - 0.3 * v)
    phi = 0.05 + 1.75 * v
    r = 0.62 * math.sin(phi)
    drop = 0.06 * math.sin(u * 30) * max(0, v - 0.75) * 4
    return Vector((math.sin(a) * r, -0.06 + math.cos(a) * r, 0.02 + 0.6 * math.cos(phi) + drop + 0.2 * max(0, 1 - v * 4)))


sh.sheet(kit, cloak, 40, 24, 0.055, "Cloak")
kit.tube([((0, 0.02, 0.72), 0.12), ((0, 0.16, 0.92), 0.075), ((0, 0.34, 0.98), 0.03)], "Cloak")
kit.rigid(kit.fuse("Cloak", tris=3200, voxel=0.0225, smooth_iterations=2, group="Cloak", mat="Cloak"), "Body")
for s in (-1, 1):  # косы
    kit.tube([((s * 0.84, -0.66, -0.36), 0.05), ((s * 0.88, -0.66, 0.4), 0.048), ((s * 0.86, -0.66, 0.98), 0.048)], "Wood")
    pts = sh.spline([(s * 0.86, -0.66, 0.94), (s * 0.62, -0.7, 1.08), (s * 0.32, -0.74, 1.02), (s * 0.12, -0.78, 0.82)], 14)
    kit.fin([(q, 0.12 * (1 - i / 13) + 0.03) for i, q in enumerate(pts)], 0.035, 1, "Blade")
kit.rigid(kit.fuse("Wood", tris=900, voxel=0.021, smooth_iterations=1, group="Wood", mat="Wood"), "Body")
kit.rigid(kit.fuse("Blade", tris=1200, voxel=0.018, smooth_iterations=1, group="Blade", mat="Blade"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.35)
    color = mix(color, rgb("#A98BE8"), step(-0.08, -0.34, z))
    color = mix(color, rgb("#6B49C0"), step(0.5, 0.62, ax) * step(0.3, 0.7, np.cos(ax * 24)) * step(-0.36, -0.28, y))
    r = np.hypot(x, z)
    cloth = mix(sh.flat(p, colors["Cloak"]), rgb("#1E1140"), step(0.0, 0.5, noise(p * 4, 3)))
    hem = step(-0.1, -0.16, z + 0.03 * np.sin(x * 20))
    cloth = mix(cloth, rgb("#7A45D8"), hem)
    star = pk.freckles(p, 0.19, 7, 0.22)
    cloth = mix(cloth, rgb("#D6B0FF"), star)
    cloth = mix(cloth, rgb("#FFB52E"), step(0.5, 0.65, pk.near(p, (0, -0.3, 0.62), (0.1, 0.16, 0.1))))
    sh.tint(cloth, which, "Cloak", color, height, rough, 0.8)
    sh.tint(mix(sh.flat(p, colors["Wood"]), rgb("#5E3A20"), step(0.3, 0.7, np.cos(z * 40))), which, "Wood", color, height, rough, 0.7)
    sh.tint(sh.flat(p, colors["Blade"]), which, "Blade", color, height, rough, 0.05)
    return pk.blush(color, p, (0.27, -0.66, 0.0), 0.085, 0.9, "#FF7FB8"), height, rough


kit.finish(sh.stand(-0.3, 0.7), sh.still, paint, body)
