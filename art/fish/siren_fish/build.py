"""Siren Fish — Затонувший город, Epic. Рыба-певица: плавники-ленты, корона-ракушка, жабры золотыми арфами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/siren_fish/build.py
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
kit = fishkit.Kit("siren_fish", {"Main": "#FF7CC4", "Light": "#FFE9F4", "Iris": "#28D8C4", "Gold": "#FFAE22", "Shell": "#FFE2B8", "Gem": "#22E6CC", "Lash": "#3A1A66"}, OUT, 15000)
sh.trunk(kit, -0.9, 0.5, 0.13, 0.25, 0.5, 0.8, 0.02, 0.16)
kit.blob((0, -0.62, 0.03), (0.29, 0.3, 0.29))
kit.blob((0, -0.86, -0.06), (0.14, 0.12, 0.1))
sh.cheeks(kit, 0.17, -0.64, -0.08, 0.16)
for z, L, drop in ((0.62, 0.78, 0.1), (0.3, 0.92, 0.16), (-0.1, 0.98, 0.2), (-0.46, 0.82, 0.22)):  # хвост-вуаль из лент
    pts = sh.spline([(0, 0.42, 0.12 * z), (0.03, 0.42 + L * 0.35, 0.75 * z + 0.08), (-0.05, 0.42 + L * 0.7, z), (0.05, 0.42 + L, z - drop)], 12)
    kit.fin([(q, 0.075 + 0.075 * math.sin(math.pi * min(1, i / 11 * 0.9))) for i, q in enumerate(pts)], 0.04, 0)
for k in range(9):  # парус на спине, концы стелются назад
    t = k / 8
    pts = sh.spline([(0, -0.3 + 0.55 * t, 0.26), (0, -0.16 + 0.68 * t, 0.56 - 0.1 * t), (0, 0.1 + 0.74 * t, 0.74 - 0.24 * t)], 7)
    kit.fin([(q, 0.085) for q in pts], 0.038, 0)
for s in (-1, 1):  # грудные и брюшные ленты
    pts = sh.spline([(s * 0.24, -0.34, -0.12), (s * 0.5, -0.16, -0.3), (s * 0.66, 0.18, -0.36), (s * 0.72, 0.52, -0.24)], 11)
    kit.fin([(q, 0.075 + 0.07 * math.sin(math.pi * i / 10)) for i, q in enumerate(pts)], 0.04, 2)
    pts = sh.spline([(s * 0.1, -0.02, -0.24), (s * 0.18, 0.2, -0.46), (s * 0.2, 0.5, -0.58)], 8)
    kit.fin([(q, 0.075) for q in pts], 0.04, 0)
body = kit.fuse("Body", tris=6400, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.08), {s: (s * 0.86, -0.5, 0.08) for s in (-1, 1)}, (0.135, 0.155, 0.058))
kit.smile(skin, sh.grin(0.1, -0.08, 2.0), 0.016)
sh.lashes(kit, (-1, 1), 0.13, 0.026)
for s in (-1, 1):  # арфа: золотая рама и струны
    frame = sh.spline([(s * 0.2, -0.38, 0.3), (s * 0.44, -0.24, 0.42), (s * 0.62, -0.12, 0.2), (s * 0.56, -0.14, -0.08), (s * 0.26, -0.34, -0.2)], 16)
    kit.tube([(q, 0.05) for q in frame], "Gold")
    kit.blob(frame[4], (0.075, 0.075, 0.075), None, "Gold")
    for z in (0.3, 0.17, 0.04, -0.09):
        far = min((q for q in frame if abs(q.x) > 0.36), key=lambda q: abs(q.z - z))
        kit.tube([((s * 0.2, -0.36, z * 0.9), 0.022), (far, 0.022)], "Gem")
crown = Vector((0, -0.56, 0.26))
for k in range(5):  # корона: гребешок веером
    a = (k - 2) * 0.52
    d = Vector((math.sin(a), 0.22, math.cos(a)))
    L = 0.34 - 0.03 * abs(k - 2)
    kit.tube([(crown, 0.06), (crown + d * L * 0.6, 0.075), (crown + d * L, 0.088)], "Shell")
kit.tube([(crown + Vector((x, -0.05, 0.02 - 0.5 * x * x)), 0.055) for x in (-0.2, -0.1, 0, 0.1, 0.2)], "Gold")
kit.rigid(kit.fuse("Gold", tris=1300, voxel=0.017, smooth_iterations=2, group="Gold", mat="Gold"), "Body")
kit.rigid(kit.fuse("Shell", tris=1200, voxel=0.016, smooth_iterations=2, group="Shell", mat="Shell"), "Body")
kit.blob(crown + Vector((0, -0.1, 0.06)), (0.075, 0.06, 0.085), None, "Gem")
kit.rigid(kit.fuse("Gem", tris=900, voxel=0.013, smooth_iterations=0, group="Gem", mat="Gem"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = sh.shade(color, z + noise(p * 3, 4) * 0.05, "#A24BF0", colors["Light"], (0.08, 0.26), (-0.06, -0.18))
    d = sh.scales(y, z, 0.13)
    flank = step(-0.34, -0.24, y) * step(0.46, 0.36, y) * step(0.3, 0.24, np.abs(z)) * step(0.3, 0.26, ax)
    color = mix(color, rgb("#FFC4EA"), step(0.36, 0.2, d) * flank * 0.8)
    height -= step(0.42, 0.55, d) * flank * 0.008
    veil = np.clip(step(0.46, 0.56, y) + step(0.32, 0.38, z) * step(-0.36, -0.26, y) + step(0.3, 0.38, ax) * step(-0.36, -0.28, y) + step(-0.27, -0.34, z), 0, 1)
    far = np.clip((np.linalg.norm(p - np.array((0, 0.05, 0), np.float32), axis=1) - 0.4) / 0.95, 0, 1)
    tone = mix(np.tile(rgb("#FF4FB4"), (len(p), 1)), rgb("#9A3FF2"), step(0.2, 0.5, far))
    tone = mix(tone, rgb("#5B2FD8"), step(0.5, 0.75, far))
    tone = mix(tone, rgb("#FFB4F0"), step(0.8, 0.94, far))
    color = color * (1 - veil[:, None]) + tone * veil[:, None]
    ray = pk.glowline(np.sin(np.arctan2(z, y + 0.3) * 26), 0.4) * veil
    color = mix(color, rgb("#FF8AE0"), ray * 0.55)
    height += ray * 0.006
    color = pk.blush(color, p, (0.26, -0.72, -0.07), 0.085, 0.85, "#FF4F8F")
    lips = step(-0.93, -0.96, y) * step(0.02, -0.03, z)
    color = mix(color, rgb("#FF3F86"), lips)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.12)
    ridge = pk.glowline(np.sin(np.arctan2(x, z - 0.2) * 6), 0.35) * step(0.36, 0.42, z)
    shell = mix(sh.flat(p, "#FFF0D8"), rgb("#FF9A78"), np.clip(step(0.62, 0.5, z) * step(-0.44, -0.5, y), 0, 1) * 0.9)
    sh.tint(mix(shell, rgb("#FFFFFF"), ridge * 0.4), which, "Shell", color, height, rough, 0.2)
    sh.tint(sh.flat(p, "#22E6CC"), which, "Gem", color, height, rough, 0.05)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.1, 1.2), sh.bend(0.1, 0.85), paint, body)
