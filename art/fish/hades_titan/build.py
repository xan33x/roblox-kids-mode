"""Hades Titan — The Underworld, Monster. Владыка подземного мира: плащ из ночи, корона из фиолетового огня, двузубец и черепок-питомец на плече.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/hades_titan/build.py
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
kit = fishkit.Kit("hades_titan", {"Main": "#6FA8D8", "Robe": "#2A1A58", "Fire": "#C04DFF", "Gold": "#FFB52E", "Bone": "#F6EBD2", "Soul": "#5CFFE0", "Iris": "#C04DFF"}, OUT, 15000)
kit.blob((0, 0, 0.0), (0.5, 0.36, 0.44))
kit.blob((0, 0.0, 0.32), (0.62, 0.36, 0.28))
kit.blob((0, -0.06, 0.78), (0.33, 0.31, 0.33))
kit.blob((0, -0.2, 0.62), (0.26, 0.2, 0.17))
for s in (-1, 1):
    kit.blob((s * 0.6, 0.0, 0.32), (0.25, 0.25, 0.25))
    kit.tube([((s * 0.66, -0.02, 0.26), 0.19), ((s * 0.9, -0.16, -0.06), 0.18), ((s * 0.92, -0.42, -0.02), 0.17)])
    kit.blob((s * 0.92, -0.52, 0.0), (0.2, 0.19, 0.2))
for k in range(9):  # борода-щупальца
    x = (k / 8 - 0.5) * 0.44
    kit.tube([((x, -0.28 + 0.4 * x * x, 0.6), 0.075), ((x * 1.2, -0.4 + 0.5 * x * x, 0.36), 0.065), ((x * 1.1, -0.42, 0.12 + 0.6 * abs(x)), 0.04)])
body = kit.fuse("Body", tris=5000, voxel=0.0245, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((0, -0.06, 0.82), (s * 0.5, -0.86, 0.04)) for s in (-1, 1)}, (0.105, 0.115, 0.05), far=0.9)


def robe(u, v):
    """Мантия: спереди запахнута, книзу расходится рваными языками."""
    a = u * TAU
    r = 0.44 + 0.34 * v + 0.05 * math.sin(a * 7) * v
    return Vector((math.cos(a) * r * 1.05, math.sin(a) * r * 0.86, 0.12 - 1.02 * v - 0.13 * abs(math.sin(a * 3.5)) * v))


sh.sheet(kit, robe, 60, 22, 0.055, "Robe")
for s in (-1, 1):  # наплечники
    kit.blob((s * 0.62, 0.02, 0.44), (0.31, 0.32, 0.17), None, "Robe")
    kit.tube([((s * 0.74, 0.02, 0.54), 0.09), ((s * 0.9, 0.04, 0.76), 0.03)], "Robe")
kit.blob((0, 0.2, 0.52), (0.42, 0.14, 0.34), None, "Robe")  # высокий ворот
kit.rigid(kit.fuse("Robe", tris=3200, voxel=0.0265, smooth_iterations=2, group="Robe", mat="Robe"), "Body")
for k in range(9):  # корона из огня
    a = k / 9 * TAU + math.pi / 2
    h = 0.42 if k % 2 == 0 else 0.26
    c, d = math.cos(a) * 0.26, -0.04 + math.sin(a) * 0.25
    kit.tube([((c, d, 1.06), 0.085), ((c * 1.18, d * 1.1, 1.06 + h * 0.55), 0.07), ((c * 1.05, d, 1.06 + h), 0.02)], "Fire")
kit.blob((0, -0.5, -0.36), (0.13, 0.1, 0.16), None, "Fire")
kit.rigid(kit.fuse("Fire", tris=1300, voxel=0.0215, smooth_iterations=1, group="Fire", mat="Fire"), "Body")
kit.tube([((math.cos(a) * 0.29, -0.05 + math.sin(a) * 0.28, 1.02), 0.05) for a in [k / 20 * TAU for k in range(21)]], "Gold")
kit.tube([((0.94, -0.62, -1.0), 0.05), ((0.94, -0.62, 1.0), 0.05)], "Gold")  # двузубец
for s in (-1, 1):
    kit.tube([(q, 0.05 - 0.002 * i) for i, q in enumerate(sh.spline([(0.94, -0.62, 0.98), (0.94 + s * 0.2, -0.62, 1.08), (0.94 + s * 0.22, -0.62, 1.34), (0.94 + s * 0.14, -0.62, 1.56)], 10))], "Gold")
kit.tube([((math.cos(a) * 0.52, math.sin(a) * 0.42, 0.0), 0.055) for a in [k / 24 * TAU for k in range(25)]], "Gold")
kit.rigid(kit.fuse("Gold", tris=1700, voxel=0.0205, smooth_iterations=1, group="Gold", mat="Gold"), "Body")
B = Vector((-0.7, -0.06, 0.78))
kit.blob(B, (0.17, 0.17, 0.15), None, "Bone")
kit.blob(B + Vector((0, -0.08, -0.12)), (0.11, 0.1, 0.07), None, "Bone")
kit.rigid(kit.fuse("Bone", tris=500, voxel=0.021, smooth_iterations=1, group="Bone", mat="Bone"), "Body")
kit.blob((-0.92, -0.56, 0.32), (0.13, 0.13, 0.14), None, "Soul")  # душа в ладони
kit.tube([((-0.92, -0.56, 0.4), 0.09), ((-0.88, -0.54, 0.58), 0.025)], "Soul")
kit.rigid(kit.fuse("Soul", tris=350, voxel=0.021, smooth_iterations=1, group="Soul", mat="Soul"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.35)
    color = mix(color, rgb("#3F6FB0"), step(0.0, 0.5, noise(p * 4, 3)) * 0.6)
    beard = step(0.64, 0.58, z) * step(-0.24, -0.3, y) * step(0.36, 0.3, ax)
    color = mix(color, rgb("#EDE6FF"), beard)
    color = mix(color, rgb("#8E5CE0"), beard * step(0.3, 0.1, z))
    brow = step(0.5, 0.65, pk.both(p, (0.13, -0.36, 0.97), (0.11, 0.12, 0.035)))
    color = mix(color, rgb("#EDE6FF"), brow)
    color = mix(color, rgb("#FFB52E"), step(0.04, 0.03, np.abs(np.hypot(ax - 0.92, z + 0.02) - 0.2)) * step(-0.24, -0.3, y) * step(-0.44, -0.38, y))
    robe_c = mix(sh.flat(p, colors["Robe"]), rgb("#180E3A"), step(0.0, 0.5, noise(p * 3, 5)))
    robe_c = mix(robe_c, rgb("#E9D8FF"), pk.freckles(p, 0.2, 13, 0.3) * step(0.2, 0.1, z))
    a = np.arctan2(y, x)
    hem = step(-0.72, -0.8, z + 0.13 * np.abs(np.sin(a * 3.5)))
    robe_c = mix(robe_c, rgb("#C04DFF"), hem)
    seam = step(0.05, 0.035, ax) * step(-0.2, -0.3, y) * step(0.1, 0.0, z)
    robe_c = mix(robe_c, rgb("#FFB52E"), np.clip(seam + step(0.5, 0.54, z) * step(0.34, 0.4, ax) * step(0.62, 0.58, z), 0, 1))
    sh.tint(robe_c, which, "Robe", color, height, rough, 0.8)
    fire = mix(sh.flat(p, colors["Fire"]), rgb("#FFD2FF"), step(1.22, 1.08, z) * step(0.9, 1.0, z))
    sh.tint(fire, which, "Fire", color, height, rough, 0.1)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    bone = sh.flat(p, colors["Bone"])
    for s in (-1, 1):
        bone = mix(bone, rgb("#2B1248"), step(0.5, 0.65, pk.near(p, (B.x + s * 0.07, B.y - 0.15, B.z), (0.04, 0.08, 0.05))))
    sh.tint(bone, which, "Bone", color, height, rough, 0.6)
    soul = sh.flat(p, colors["Soul"])
    for s in (-1, 1):
        soul = mix(soul, rgb("#1A1050"), step(0.5, 0.65, pk.near(p, (-0.92 + s * 0.05, -0.69, 0.33), (0.027, 0.05, 0.04))))
    sh.tint(soul, which, "Soul", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.stand(-0.8, 0.9), sh.still, paint, body)
