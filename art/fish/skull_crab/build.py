"""Skull Crab — The Underworld, Common. Крабик живёт в черепке с сердечком на лбу; из глазниц светится бирюза.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/skull_crab/build.py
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

kit = fishkit.Kit("skull_crab", {"Main": "#8E4CE0", "Bone": "#F6EBD2", "Iris": "#FFB52E"}, OUT, 5000)
kit.blob((0, -0.08, -0.12), (0.5, 0.42, 0.24))
kit.blob((0, -0.34, -0.06), (0.36, 0.24, 0.2))
for s in (-1, 1):
    for j in range(3):  # ножки
        y = -0.12 + j * 0.2
        kit.tube([((s * 0.36, y, -0.16), 0.09), ((s * 0.72, y + 0.06 * (j - 1), -0.06), 0.075), ((s * 0.86, y + 0.1 * (j - 1), -0.42), 0.045)])
    kit.tube([((s * 0.36, -0.34, -0.12), 0.1), ((s * 0.66, -0.56, -0.02), 0.09)])
    kit.blob((s * 0.72, -0.72, 0.06), (0.15, 0.2, 0.17))
    kit.tube([((s * 0.64, -0.82, 0.12), 0.08), ((s * 0.6, -1.0, 0.18), 0.04)])
    kit.tube([((s * 0.82, -0.82, 0.12), 0.08), ((s * 0.86, -1.02, 0.16), 0.04)])
    kit.tube([((s * 0.17, -0.42, 0.06), 0.09), ((s * 0.19, -0.5, 0.2), 0.13)])
body = kit.fuse("Body", tris=2500, voxel=0.021, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.19, -0.5, 0.2), (s * 0.25, -0.95, 0.05)) for s in (-1, 1)}, (0.12, 0.13, 0.05))
kit.smile(skin, sh.grin(0.09, -0.1, 2.2), 0.019)
kit.blob((0, 0.12, 0.4), (0.5, 0.5, 0.42), None, "Bone")
kit.blob((0, -0.12, 0.14), (0.36, 0.3, 0.16), None, "Bone")
for s in (-1, 1):
    kit.blob((s * 0.3, -0.1, 0.24), (0.16, 0.18, 0.13), None, "Bone")
kit.rigid(kit.fuse("Bone", tris=1300, voxel=0.024, smooth_iterations=3, group="Bone", mat="Bone"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.25)
    color = mix(color, rgb("#5A2AA8"), step(-0.1, -0.34, z))
    color = mix(color, rgb("#FFB6F0"), step(-0.86, -0.98, y))
    color = pk.blush(color, p, (0.24, -0.55, -0.06), 0.08, 0.9, "#FF6FB8")
    bone = mix(sh.flat(p, colors["Bone"]), rgb("#CDB48C"), step(0.24, 0.06, z))
    hole = pk.both(p, (0.2, -0.36, 0.42), (0.15, 0.4, 0.16))
    bone = mix(bone, rgb("#2B1248"), step(0.42, 0.55, hole))
    bone = mix(bone, rgb("#4CF5D8"), step(0.8, 0.9, hole))
    nose = pk.near(p, (0, -0.38, 0.24), (0.06, 0.4, 0.07))
    bone = mix(bone, rgb("#2B1248"), step(0.45, 0.6, nose))
    u, v = ax / 0.1, (z - 0.66) / 0.1
    heart = step(1.0, 0.8, (u * u + (v - 0.6 * np.sqrt(u + 1e-6)) ** 2)) * step(0.05, -0.1, y)
    bone = mix(bone, rgb("#FF5FA8"), heart)
    sh.tint(bone, which, "Bone", color, height, rough, 0.6)
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.6), sh.still, paint, body)
