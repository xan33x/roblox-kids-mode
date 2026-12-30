"""Triton Guard — Затонувший город, Legendary. Страж ворот: толстенькая рыба в золотых латах, шлем с гребнем, щит и рог-раковина.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/triton_guard/build.py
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
kit = fishkit.Kit("triton_guard", {"Main": "#22B468", "Light": "#FFE9C0", "Iris": "#FF8A2A", "Gold": "#FFAE22", "Crest": "#FF4F5E", "Conch": "#FFE6CC", "Gem": "#22E6CC", "Shield": "#1450B8"}, OUT, 15000)
kit.blob((0, 0.02, -0.1), (0.5, 0.42, 0.52))
kit.blob((0, 0.0, 0.4), (0.47, 0.42, 0.42))
kit.blob((0, -0.34, 0.24), (0.25, 0.14, 0.1))  # губы
sh.cheeks(kit, 0.24, -0.27, 0.32, 0.17)
for s in (-1, 1):
    kit.tube([((s * 0.42, 0.0, 0.08), 0.15), ((s * 0.68, -0.1, -0.06), 0.13), ((s * 0.72, -0.34, 0.0), 0.12)])
    if s < 0:  # правая рука обхватывает рог
        kit.tube([((-0.72, -0.34, 0.0), 0.12), ((-0.88, -0.52, -0.1), 0.12)])
        kit.blob((-0.93, -0.6, -0.12), (0.17, 0.17, 0.13))
    else:
        kit.blob((0.72, -0.44, 0.02), (0.14, 0.14, 0.14))
    kit.tube([((s * 0.24, 0.02, -0.48), 0.17), ((s * 0.27, 0.0, -0.72), 0.14)])
    for k in (-1, 0, 1):  # ласты
        kit.fin([((s * 0.27 + 0.13 * k * t, -0.02 - 0.32 * t, -0.8), 0.1 - 0.01 * t) for t in (0, 0.33, 0.66, 1)], 0.065, 2)
    for k in (-1, 0, 1):  # плавники-ушки
        kit.fin([((s * (0.42 + 0.3 * t), 0.06 + 0.1 * t, 0.42 + 0.2 * k * t), 0.075) for t in (0, 0.33, 0.66, 1)], 0.045, 1)
for z, L in ((-0.3, 0.42), (-0.52, 0.5), (-0.7, 0.42)):  # хвост сзади — третья опора
    kit.fin([((0, 0.32 + L * t, -0.34 + (z + 0.34) * t), 0.13 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.05, 0)
body = kit.fuse("Body", tris=4700, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.0, 0.44), {s: (s * 0.52, -0.86, 0.05) for s in (-1, 1)}, (0.16, 0.18, 0.06))
kit.smile(skin, sh.grin(0.16, 0.225, 1.0), 0.018)
# Латы: кираса, юбка из пластин, наплечники, поножи, шлем
kit.blob((0, 0.02, -0.12), (0.545, 0.465, 0.34), None, "Gold")
for k in range(9):
    a = k / 9 * TAU
    kit.fin([((math.cos(a) * (0.46 + 0.1 * t), 0.02 + math.sin(a) * (0.39 + 0.1 * t), -0.36 - 0.2 * t), 0.12) for t in (0, 0.5, 1)], 0.09, 1, "Gold")
for s in (-1, 1):
    kit.blob((s * 0.5, 0.0, 0.13), (0.22, 0.22, 0.16), None, "Gold")
    kit.tube([((s * 0.7, -0.16, -0.05), 0.155), ((s * 0.72, -0.26, -0.02), 0.155)], "Gold")
    kit.blob((s * 0.27, 0.0, -0.68), (0.18, 0.18, 0.1), None, "Gold")
    kit.fin([((s * 0.44, -0.1 - 0.05 * t, 0.62 - 0.26 * t), 0.1 - 0.02 * t) for t in (0, 0.5, 1)], 0.07, 0, "Gold")  # щёчники
for k in range(14):  # шлем — купол над глазами
    a = k / 14 * TAU
    kit.blob((math.cos(a) * 0.36, 0.03 + math.sin(a) * 0.33, 0.68), (0.14, 0.13, 0.1), None, "Gold")
kit.blob((0, 0.03, 0.74), (0.42, 0.38, 0.2), None, "Gold")
kit.tube([((0, -0.38, 0.72), 0.075), ((0, -0.47, 0.56), 0.06), ((0, -0.47, 0.44), 0.045)], "Gold")
kit.rigid(kit.fuse("Gold", tris=3300, voxel=0.021, smooth_iterations=2, group="Gold", mat="Gold"), "Body")
for k in range(11):  # гребень щёткой
    a = 2.75 - k / 10 * 2.75
    c, q = math.cos(a), math.sin(a)
    kit.fin([((0, 0.06 - c * (0.34 + 0.24 * t), 0.72 + q * (0.18 + 0.32 * t)), 0.085) for t in (0, 0.5, 1)], 0.085, 0, "Crest")
kit.rigid(kit.fuse("Crest", tris=800, voxel=0.021, smooth_iterations=1, group="Crest", mat="Crest"), "Body")
# Рог-раковина в правой руке, щит в левой
HORN = sh.spline([(-0.5, -0.62, -0.3), (-0.74, -0.62, -0.36), (-0.98, -0.6, -0.16), (-1.06, -0.64, 0.14), (-0.98, -0.78, 0.4)], 15)
kit.tube([(q, 0.05 + 0.13 * (i / 14) ** 1.3) for i, q in enumerate(HORN)], "Conch")
FACE = (HORN[-1] - HORN[-2]).normalized()
BELL = HORN[-1] + FACE * 0.08
for k in range(16):  # раструб
    q = fishkit.basis(FACE, fishkit.Z) @ Vector((math.cos(k / 16 * TAU), math.sin(k / 16 * TAU), 0))
    kit.tube([(HORN[-2] + q * 0.12, 0.07), (BELL + q * 0.23, 0.065)], "Conch")
for i in (6, 8, 10):  # шипы по внешнему краю
    d = (HORN[i] - Vector((-0.55, -0.62, 0.1))).normalized()
    r = 0.05 + 0.16 * (i / 14) ** 1.3
    kit.tube([(HORN[i] + d * r * 0.8, 0.07), (HORN[i] + d * (r + 0.1), 0.035)], "Conch")
kit.rigid(kit.fuse("Conch", tris=900, voxel=0.019, smooth_iterations=1, group="Conch", mat="Conch"), "Body")
kit.rigid(kit.ellipsoid("Gem", (0, -0.45, -0.06), (0.14, 0.09, 0.14), "Gem", None, 16, 8), "Body")
C = Vector((0.74, -0.6, -0.08))
kit.rigid(kit.ellipsoid("Shield", C, (0.36, 0.09, 0.36), "Shield", None, 28, 12), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    color = mix(color, rgb("#128060"), step(0.0, 0.25, y) * 0.8)
    face = pk.near(p, (0, -0.45, 0.26), (0.4, 0.3, 0.17))
    color = mix(color, rgb(colors["Light"]), step(0.3, 0.42, face))
    spots = pk.freckles(p, 0.24, 3, 0.5) * step(-0.2, -0.05, y)
    color = mix(color, rgb("#7DF5B8"), spots * 0.8)
    fins = np.clip(step(0.5, 0.58, ax) * step(0.24, 0.3, z) + step(0.46, 0.56, y) + step(-0.74, -0.78, z) * step(-0.12, -0.2, y), 0, 1)
    color = mix(color, rgb("#FFC24A"), fins)
    color = pk.blush(color, p, (0.36, -0.38, 0.3), 0.08, 0.85, "#FF7F8F")
    gold = np.tile(rgb(colors["Gold"]), (len(p), 1))
    seam = np.clip(pk.glowline(x, 0.022) * step(0.1, 0.0, z) * step(-0.36, -0.3, z) + pk.glowline(z + 0.36, 0.028) * step(0.62, 0.56, ax), 0, 1)
    gold = mix(gold, rgb("#B8581A"), step(0.3, 0.7, seam))
    gold = mix(gold, rgb("#B8581A"), step(0.4, 0.8, np.cos(np.arctan2(y, x) * 9)) * step(-0.4, -0.44, z) * step(-0.62, -0.58, z))
    gold = mix(gold, rgb("#FFF0A8"), pk.glowline(z - 0.62, 0.035) * step(0.1, -0.05, y))
    sh.tint(gold, which, "Gold", color, height, rough, 0.12)
    sh.tint(mix(sh.flat(p, colors["Crest"]), rgb("#C81F4F"), step(0.3, 0.7, np.sin(np.arctan2(z - 0.72, y - 0.06) * 18))), which, "Crest", color, height, rough, 0.5)
    t = np.argmin(((p[:, None] - np.array([tuple(q) for q in HORN], np.float32)[None]) ** 2).sum(2), axis=1)
    conch = mix(sh.flat(p, colors["Conch"]), rgb("#FF8A5E"), (t % 4 < 2) * (t < 13))
    q = p - np.array(tuple(BELL), np.float32)
    deep = q @ np.array(tuple(FACE), np.float32)
    conch = mix(conch, rgb("#B8204F"), step(0.2, 0.17, np.linalg.norm(q - deep[:, None] * np.array(tuple(FACE)), axis=1)) * step(-0.12, -0.08, deep))
    sh.tint(conch, which, "Conch", color, height, rough, 0.2)
    sh.tint(sh.flat(p, colors["Gem"]), which, "Gem", color, height, rough, 0.05)
    u, v = x - C.x, z - C.z
    r = np.hypot(u, v)
    fork = np.minimum(np.maximum(np.abs(u) - 0.034, np.abs(v) - 0.22), np.abs(np.hypot(u, v - 0.1) - 0.13) - 0.034 + 9 * step(0.1, 0.12, v))
    fork = np.minimum(fork, np.maximum(np.abs(np.abs(u) - 0.13) - 0.034, np.abs(v - 0.16) - 0.07))
    shield = mix(sh.flat(p, colors["Shield"]), rgb("#FFF3D0"), step(0.01, -0.01, fork))
    shield = mix(shield, rgb(colors["Gold"]), step(0.265, 0.29, r))
    sh.tint(shield, which, "Shield", color, height, rough, 0.15)
    return color, height, rough


kit.finish(sh.stand(-0.7, 0.8), sh.still, paint, body)
