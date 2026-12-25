"""Abyss Angel — награда за Кракена, Secret. Морской ангел: светлое тело, оперённые крылья, нимб и золотое сердце внутри.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/abyss_angel/build.py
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
kit = fishkit.Kit("abyss_angel", {"Main": "#E6F8FF", "Light": "#FFFFFF", "Iris": "#FFAE1F", "Halo": "#FFD23F", "Heart": "#FF8A2E", "Wing": "#FFFFFF"}, OUT, 15000)
kit.blob((0, 0, 0.62), (0.4, 0.37, 0.36))
sh.cheeks(kit, 0.2, -0.22, 0.5, 0.17)
for k in range(17):  # тело каплей, хвостик вперёд
    t = k / 16
    r = 0.05 + 0.26 * math.sin(math.pi * min(1, 0.32 + 0.68 * t)) ** 0.9
    kit.blob((0, 0.02 + 0.1 * math.sin(t * math.pi) - 0.16 * t**4, 0.3 - 1.22 * t), (r, r * 0.92, 0.12))
for s in (-1, 1):
    kit.tube([((s * 0.17, -0.02, 0.88), 0.095), ((s * 0.26, -0.03, 1.02), 0.065), ((s * 0.33, -0.04, 1.14), 0.036)])  # рожки-ушки
    kit.tube([((s * 0.22, -0.08, 0.22), 0.085), ((s * 0.27, -0.24, 0.08), 0.07), ((s * 0.14, -0.33, 0.06), 0.06)])  # ладошки
sh.fin(kit, (0, -0.14, -0.86), (0, -0.2, -1.1), 0.1, 0.05, 0.036, 1, 5)
body = kit.fuse("Body", tris=6000, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0, 0.62), {s: (s * 0.5, -0.86, 0.0) for s in (-1, 1)}, (0.145, 0.165, 0.06))
kit.smile(skin, sh.grin(0.075, 0.455, 2.6), 0.014)
ROOT = {s: Vector((s * 0.2, 0.14, 0.2)) for s in (-1, 1)}
for s in (-1, 1):  # перья в три ряда
    for rows, long, back in ((8, 1.12, 0.03), (6, 0.74, -0.03), (5, 0.42, -0.08)):
        for i in range(rows):
            a = 1.12 - 1.72 * i / (rows - 1)
            L = long * (1 - 0.36 * (i / (rows - 1)) ** 1.4)
            pts = []
            for k in range(9):
                t = k / 8
                b = a + 0.3 * math.sin(t * math.pi * 0.5) * (1 if i < rows / 2 else -0.2)
                pts.append((ROOT[s] + Vector((s * math.cos(b) * L * t, back + 0.16 * t, math.sin(b) * L * t)), 0.05 + 0.075 * math.sin(math.pi * (0.12 + 0.76 * t))))
            kit.fin(pts, 0.036, 1, "Wing")
kit.rigid(kit.fuse("Wing", tris=6200, voxel=0.0205, smooth_iterations=1, group="Wing", mat="Wing"), "Body")
verts, faces, R, r = [], [], 0.29, 0.036  # нимб
for i in range(28):
    a = i / 28 * TAU
    for j in range(8):
        b = j / 8 * TAU
        q = Vector(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b)))
        verts.append(Vector((0, 0.06, 1.26)) + fishkit.Matrix.Rotation(-0.22, 3, "X") @ q)
        faces.append((i * 8 + j, i * 8 + (j + 1) % 8, (i + 1) % 28 * 8 + (j + 1) % 8, (i + 1) % 28 * 8 + j))
kit.rigid(kit.make("Halo", verts, faces, "Halo"), "Body")
for s in (-1, 1):  # сердце в ладошках
    kit.tube([((s * 0.055, -0.39, 0.13), 0.075), ((0, -0.39, -0.03), 0.03)], "Heart")
kit.rigid(kit.fuse("Heart", tris=420, voxel=0.018, smooth_iterations=2, group="Heart", mat="Heart"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    color = mix(color, rgb("#8FDCFF"), step(0.2, -0.5, z) * 0.75)
    color = mix(color, rgb("#A88FFF"), step(-0.45, -1.0, z) * 0.9)
    color = mix(color, rgb("#FFFFFF"), step(0.35, 0.7, z) * 0.6)
    glow = np.exp(-(((z + 0.02) / 0.3) ** 2) - (x / 0.17) ** 2) * step(0.1, -0.1, y)  # свет сердца сквозь тело
    color = mix(color, rgb("#FFC25A"), glow * 0.8)
    stars = pk.freckles(p, 0.1, 4, 0.35) * step(-0.05, -0.2, z)
    color = mix(color, rgb("#FFFFFF"), stars * 0.95)
    color = mix(color, rgb("#FFB84F"), step(0.98, 1.1, z))
    mark = step(0.05, 0.04, np.abs(ax) + np.abs(z - 0.82) * 0.55) * step(-0.2, -0.28, y)  # искра на лбу
    color = mix(color, rgb("#FFC93A"), mark)
    color = pk.blush(color, p, (0.27, -0.3, 0.5), 0.085, 0.9, "#FF9FC0")
    far = np.zeros(len(p), np.float32)
    turn = np.zeros(len(p), np.float32)
    for s, root in ROOT.items():
        q = p - np.array(tuple(root), np.float32)
        mine = x * s > 0
        far = np.where(mine, np.hypot(q[:, 0], q[:, 2]), far)
        turn = np.where(mine, np.arctan2(q[:, 2], s * q[:, 0]), turn)
    tone = mix(sh.flat(p, "#FFFFFF"), rgb("#A8E6FF"), step(0.3, 0.75, far))
    tone = mix(tone, rgb("#9F7BFF"), step(0.7, 1.05, far))
    tone = mix(tone, rgb("#FF9FE0"), step(0.98, 1.16, far) * 0.9)
    tone = mix(tone, rgb("#FFD77A"), pk.glowline(np.mod(turn * 4.1, 1) - 0.5, 0.05) * step(0.2, 0.35, far) * 0.55)
    height[which["Wing"]] = 0
    sh.tint(tone, which, "Wing", color, height, rough, 0.3)
    tone = mix(sh.flat(p, "#FFC22E"), rgb("#FFF6B8"), step(0.0, 0.9, n[:, 2]) * 0.85)
    sh.tint(tone, which, "Halo", color, height, rough, 0.06)
    tone = mix(sh.flat(p, "#FF6A2E"), rgb("#FFF0A0"), pk.near(p, (-0.03, -0.47, 0.12), (0.1, 0.1, 0.08)))
    sh.tint(tone, which, "Heart", color, height, rough, 0.05)
    return color, height, rough


def weights(co):
    k = (1 - fishkit.smooth(-0.75, 0.05, co.z)) * 0.8
    return {"Body": 1 - k, "Tail": k}


kit.finish({"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.0), (0, 0, 0.8)), "Tail": ("Body", (0, 0, 0.0), (0, 0, -1.1))}, weights, paint, body)
