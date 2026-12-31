"""Persephone Jelly — The Underworld, Secret. Королева душ: платье-медуза из лепестков, гранатовая корона, вокруг кружат светящиеся зёрнышки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/persephone_jelly/build.py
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
from fishkit import mix, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("persephone_jelly", {"Main": "#FFE4F2", "Dress": "#C8184E", "Hair": "#3A1C78", "Gold": "#FFB52E", "Seed": "#FF6FE8", "Iris": "#A65CFF"}, OUT, 15000)
kit.blob((0, 0, 0.66), (0.33, 0.31, 0.33))
sh.cheeks(kit, 0.17, -0.18, 0.54, 0.14)
kit.tube([((0, 0, 0.4), 0.12), ((0, 0.02, 0.16), 0.17), ((0, 0.02, -0.06), 0.15)])
for s in (-1, 1):
    kit.tube([((s * 0.16, 0.0, 0.24), 0.07), ((s * 0.4, -0.16, 0.12), 0.06), ((s * 0.5, -0.36, 0.28), 0.055)])
    kit.blob((s * 0.51, -0.4, 0.32), (0.075, 0.07, 0.075))
for k in range(8):  # щупальца из-под платья
    a = (k + 0.5) / 8 * TAU
    c, d = math.cos(a), math.sin(a)
    kit.tube([(q, 0.075 - 0.045 * i / 11) for i, q in enumerate(sh.spline([(c * 0.34, d * 0.34, -0.3), (c * 0.46, d * 0.46, -0.66), (c * 0.34, d * 0.34, -0.96), (c * 0.52, d * 0.52, -1.24)], 12))])
body = kit.fuse("Body", tris=5600, voxel=0.021, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0, 0.64), {s: (s * 0.62, -0.78, 0.0) for s in (-1, 1)}, (0.095, 0.125, 0.05))
kit.smile(skin, sh.grin(0.07, 0.47, 2.6), 0.018)


def dress(u, v):
    """Юбка-купол: восемь лепестков с волнистым краем."""
    a = u * TAU
    r = 0.13 + 0.55 * math.sin(v * 1.62) * (1 + 0.1 * abs(math.sin(a * 4)) * v)
    return Vector((math.cos(a) * r, 0.02 + math.sin(a) * r, 0.06 - 0.46 * v**1.5 - 0.09 * abs(math.sin(a * 4)) * v**3))


sh.sheet(kit, dress, 56, 16, 0.042, "Dress")
kit.blob((0, 0.02, 0.14), (0.185, 0.17, 0.13), None, "Dress")
kit.rigid(kit.fuse("Dress", tris=2600, voxel=0.021, smooth_iterations=1, group="Dress", mat="Dress"), "Body")
kit.blob((0, 0.12, 0.76), (0.38, 0.31, 0.33), None, "Hair")  # волосы
for k in range(5):
    a = (k / 4 - 0.5) * 2.5
    kit.tube([(q, 0.11 - 0.07 * i / 9) for i, q in enumerate(sh.spline([(math.sin(a) * 0.3, 0.1 + math.cos(a) * 0.2, 0.7), (math.sin(a) * 0.46, 0.2 + math.cos(a) * 0.24, 0.36), (math.sin(a) * 0.4, 0.24 + math.cos(a) * 0.28, 0.02), (math.sin(a) * 0.56, 0.3 + math.cos(a) * 0.3, -0.12)], 10))], "Hair")
kit.rigid(kit.fuse("Hair", tris=1700, voxel=0.0225, smooth_iterations=2, group="Hair", mat="Hair"), "Body")
for k in range(7):  # корона-гранат
    a = k / 7 * TAU - math.pi / 2
    kit.tube([((math.cos(a) * 0.2, 0.04 + math.sin(a) * 0.2, 1.02), 0.045), ((math.cos(a) * 0.29, 0.04 + math.sin(a) * 0.29, 1.25), 0.028)], "Gold")
kit.tube([((math.cos(a) * 0.21, 0.04 + math.sin(a) * 0.21, 1.02), 0.05) for a in [k / 20 * TAU for k in range(21)]], "Gold")
kit.rigid(kit.fuse("Gold", tris=900, voxel=0.0185, smooth_iterations=1, group="Gold", mat="Gold"), "Body")
kit.blob((0, 0.04, 1.14), (0.12, 0.12, 0.13), None, "Seed")
for k in range(10):  # зёрнышки летают по спирали
    a = k / 10 * TAU
    kit.blob((math.cos(a) * 0.86, math.sin(a) * 0.86, -0.1 + 0.34 * math.sin(a * 2)), (0.055, 0.055, 0.075), None, "Seed")
kit.rigid(kit.fuse("Seed", tris=800, voxel=0.019, smooth_iterations=1, group="Seed", mat="Seed"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    a = np.arctan2(y - 0.02, x)
    color, height, rough = pk.base(p, colors["Main"], 0.25)
    arms = step(-0.2, -0.36, z)
    color = mix(color, rgb("#8E3CE8"), arms)
    color = mix(color, rgb("#FF8FD0"), arms * step(-0.9, -1.1, z))
    color = mix(color, rgb("#C8184E"), step(0.36, 0.3, z) * step(-0.12, 0.0, z) * step(0.22, 0.2, np.abs(x)))
    petal = np.abs(np.sin(a * 4))
    d = mix(sh.flat(p, colors["Dress"]), rgb("#7A0F48"), step(0.35, 0.1, petal) * step(0.0, -0.12, z))
    edge = step(-0.33, -0.36, z + 0.09 * petal)
    d = mix(d, rgb("#FFB52E"), edge)
    d = mix(d, rgb("#FF7FA8"), step(0.9, 0.97, petal) * step(-0.05, -0.12, z) * (1 - edge))
    sh.tint(d, which, "Dress", color, height, rough, 0.4)
    hair = mix(sh.flat(p, colors["Hair"]), rgb("#6A45C8"), step(0.6, 0.9, np.cos(a * 9 + z * 8)))
    hair = mix(hair, rgb("#B45CFF"), step(0.05, -0.08, z))
    sh.tint(hair, which, "Hair", color, height, rough, 0.4)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    sh.tint(sh.flat(p, colors["Seed"]), which, "Seed", color, height, rough, 0.05)
    return pk.blush(color, p, (0.22, -0.24, 0.56), 0.075, 0.9, "#FF6F9A"), height, rough


def weights(co):
    k = fishkit.smooth(-0.35, -1.0, co.z) * 0.8
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.octo_bones(), weights, paint, body)
