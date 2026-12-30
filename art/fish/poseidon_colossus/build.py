"""Poseidon Colossus — Затонувший город, Monster. Ожившая статуя морского царя: мрамор в светящихся трещинах, золотая корона, борода-волна, трезубец и рыбий хвост.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/poseidon_colossus/build.py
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
kit = fishkit.Kit("poseidon_colossus", {"Main": "#FFF4E0", "Light": "#FFFFFF", "Iris": "#12A8E8", "Gold": "#FFAE22", "Wave": "#22B8E0", "Pearl": "#22E6CC"}, OUT, 15000)
kit.blob((0, 0.02, 0.34), (0.56, 0.4, 0.38))
kit.blob((0, 0.03, 0.0), (0.42, 0.35, 0.34))
for s in (-1, 1):
    kit.blob((s * 0.24, -0.2, 0.42), (0.27, 0.22, 0.22))  # грудь
    kit.fin([((s * (0.3 + 0.24 * t), -0.04 + 0.1 * t, 1.0 + 0.12 * t), 0.13 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.05, 1)  # уши-плавники
kit.blob((0, -0.12, 0.96), (0.42, 0.38, 0.38))
kit.blob((0, -0.5, 0.92), (0.08, 0.08, 0.08))
kit.tube([((-0.62, 0.02, 0.5), 0.23), ((-0.94, -0.08, 0.2), 0.2), ((-0.96, -0.36, 0.12), 0.2)])  # рука с трезубцем
kit.blob((-0.96, -0.5, 0.12), (0.2, 0.19, 0.2))
kit.tube([((0.62, 0.02, 0.5), 0.23), ((0.94, -0.06, 0.16), 0.2), ((0.88, -0.42, 0.04), 0.2)])  # рука с жемчужиной
kit.blob((0.84, -0.58, 0.04), (0.25, 0.24, 0.11))
for k in range(4):
    kit.blob((0.68 + 0.11 * k, -0.79 + 0.025 * (k - 1.5) ** 2, 0.09), (0.062, 0.07, 0.09))
TAIL = sh.spline([(0, 0.05, -0.14), (0, 0.1, -0.5), (0.02, 0.12, -0.82), (0.26, 0.08, -1.04), (0.62, -0.12, -1.04), (0.78, -0.46, -0.94)], 20)
kit.tube([(q, 0.4 - 0.27 * (i / 19) ** 1.4) for i, q in enumerate(TAIL)])
kit.blob((-0.05, 0.1, -0.96), (0.46, 0.4, 0.2))
for a in (-0.75, -0.25, 0.25, 0.75):  # хвостовой веер
    kit.fin([((0.8 + 0.34 * math.sin(a) * t, -0.5 - 0.1 * t, -0.92 + 0.42 * math.cos(a) * t), 0.1 + 0.02 * t) for t in [k / 5 for k in range(6)]], 0.05, 1)
for k in range(5):  # спинной парус
    z = 0.72 - 0.26 * k
    kit.fin([((0, 0.3 + (0.36 - 0.05 * k) * t, z + 0.16 * t), 0.13 - 0.05 * t) for t in (0, 0.33, 0.66, 1)], 0.05, 0)
body = kit.fuse("Body", tris=6600, voxel=0.0245, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.1, 1.02), {s: (s * 0.6, -0.8, 0.03) for s in (-1, 1)}, (0.15, 0.165, 0.06))
# Золото: корона, наплечники-ракушки, пояс, браслеты, трезубец
crown = Vector((0, -0.08, 1.27))
kit.tube([(crown + Vector((math.cos(a) * 0.36, math.sin(a) * 0.33, 0)), 0.065) for a in [k / 20 * TAU for k in range(21)]], "Gold")
for k in range(7):
    a = k / 7 * TAU - TAU / 4
    q = Vector((math.cos(a) * 0.36, math.sin(a) * 0.33, 0))
    kit.tube([(crown + q, 0.075), (crown + q * 1.22 + Vector((0, 0, 0.4 if k == 0 else 0.28)), 0.04)], "Gold")
for s in (-1, 1):
    kit.blob((s * 0.68, 0.02, 0.6), (0.31, 0.31, 0.22), None, "Gold")  # наплечник-ракушка с рёбрами
    for k in range(5):
        a = (k - 2) * 0.55
        pts = [(s * (0.44 + 0.62 * t), 0.02 + 0.36 * math.sin(a) * t, 0.68 + 0.2 * math.sin(math.pi * (0.25 + 0.75 * t)) - 0.16 * t) for t in (0, 0.33, 0.66, 1)]
        kit.tube([(q, 0.055) for q in pts], "Gold")
    kit.tube([((s * 0.94, -0.14 - 0.02 * s, 0.16), 0.235), ((s * 0.94, -0.22, 0.13), 0.24)], "Gold")
kit.tube([((math.cos(a) * 0.43, 0.04 + math.sin(a) * 0.38, -0.2 - 0.04 * abs(math.sin(a))), 0.085) for a in [k / 22 * TAU for k in range(23)]], "Gold")
kit.blob((0, -0.36, -0.24), (0.17, 0.09, 0.17), None, "Gold")
X, Y = -0.98, -0.64
kit.tube([((X, Y, -1.08), 0.05), ((X, Y, 1.06), 0.05)], "Gold")
kit.blob((X, Y, -1.08), (0.08, 0.08, 0.08), None, "Gold")
kit.tube([(q, 0.055) for q in sh.spline([(X - 0.24, Y, 1.42), (X - 0.25, Y, 1.16), (X, Y, 0.96), (X + 0.25, Y, 1.16), (X + 0.24, Y, 1.42)], 13)], "Gold")
kit.tube([((X, Y, 1.0), 0.055), ((X, Y, 1.5), 0.055)], "Gold")
for x, z in ((-0.24, 1.42), (0, 1.52), (0.24, 1.42)):
    kit.tube([((X + x, Y, z - 0.03), 0.09), ((X + x, Y, z + 0.17), 0.02)], "Gold")
kit.rigid(kit.fuse("Gold", tris=3900, voxel=0.0215, smooth_iterations=2, group="Gold", mat="Gold"), "Body")
# Борода-волна, усы и брови
for x, z, L in ((0, 0.7, 0.66), (-0.17, 0.72, 0.5), (0.17, 0.72, 0.5), (-0.33, 0.78, 0.34), (0.33, 0.78, 0.34)):
    s = -1 if x < 0 else 1
    kit.tube([(q, 0.105 - 0.05 * i / 9) for i, q in enumerate(sh.spline([(x, -0.38 + 0.35 * abs(x), z), (x * 1.25, -0.55 + 0.3 * abs(x), z - L * 0.45), (x * 1.2 + 0.03 * s, -0.55, z - L * 0.85), (x * 1.2 + 0.14 * s, -0.62, z - L + 0.02)], 10))], "Wave")
for s in (-1, 1):
    kit.tube([(q, 0.075 - 0.035 * i / 7) for i, q in enumerate(sh.spline([(s * 0.03, -0.55, 0.81), (s * 0.2, -0.54, 0.76), (s * 0.4, -0.42, 0.76), (s * 0.5, -0.36, 0.9)], 8))], "Wave")
    kit.tube([((s * 0.12, -0.48, 1.2), 0.045), ((s * 0.32, -0.4, 1.19), 0.035)], "Wave")
kit.rigid(kit.fuse("Wave", tris=1900, voxel=0.0215, smooth_iterations=2, group="Wave", mat="Wave"), "Body")
gems = [kit.ellipsoid("_p", (0.84, -0.6, 0.3), (0.17, 0.17, 0.17), "Pearl", None, 16, 10),  # жемчужина моря в ладони
        kit.ellipsoid("_p", crown + Vector((0, -0.4, 0.03)), (0.08, 0.05, 0.09), "Pearl", None, 12, 6),
        kit.ellipsoid("_p", (0, -0.44, -0.24), (0.1, 0.05, 0.1), "Pearl", None, 12, 6)]
kit.rigid(kit.join(gems, "Pearl"), "Body")


def weights(co):
    k = fishkit.smooth(0.3, 0.75, co.x) * fishkit.smooth(-0.35, -0.6, co.z) if co.z < -0.3 else 0.0
    return {"Body": 1 - k, "Tail": k}


CRACKS = [  # точки (x, z) на груди и руках
    [(-0.5, 0.42), (-0.3, 0.46), (-0.36, 0.24), (-0.14, 0.14), (-0.2, -0.12)],
    [(-0.36, 0.24), (-0.5, 0.12)],
    [(0.26, 0.6), (0.4, 0.36), (0.24, 0.24), (0.32, 0.02), (0.18, -0.12)],
    [(0.36, 1.12), (0.27, 0.98), (0.36, 0.86)],
]


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    crack = pk.glowline(noise(p * 2.3, 12), 0.075) * step(-0.15, 0.0, y)  # сзади и сбоку — вразброс, спереди — молниями
    q = np.stack([x, z], 1)
    for line in CRACKS:
        for a, b in zip(line, line[1:]):
            a, ab = np.array(a), np.array(b) - np.array(a)
            k = np.clip((q - a) @ ab / (ab @ ab), 0, 1)
            crack = np.maximum(crack, pk.glowline(np.linalg.norm(q - a - k[:, None] * ab, axis=1), 0.062) * step(0.0, -0.1, y))
    crack *= step(-0.2, -0.1, z) * (1 - step(0.72, 0.78, z) * step(0.25, 0.22, ax) * step(0.1, -0.1, y))
    color = mix(color, rgb("#1E9CB8"), step(0.2, 0.4, crack))
    color = mix(color, rgb("#22E6CC"), step(0.45, 0.65, crack))
    height -= crack * 0.016
    fish = step(-0.22, -0.26, z) * (1 - step(0.55, 0.62, ax) * step(-0.3, -0.36, y) * step(-0.12, -0.08, z))
    d = sh.scales(np.arctan2(y - 0.1, x) * 0.4, z, 0.24)
    scale = mix(sh.flat(p, "#1450A8"), rgb("#1FB878"), step(0.42, 0.34, d))
    color = np.where(fish[:, None] > 0.5, scale, color)
    fluke = step(0.5, 0.56, x) * step(-0.46, -0.5, y) * step(-0.8, -0.74, z) * step(-0.2, -0.24, z)
    color = mix(color, rgb("#2F7BF0"), fluke)
    fins = np.clip(step(0.42, 0.48, y) * step(-0.3, -0.24, z) + step(0.36, 0.4, ax) * step(0.86, 0.9, z) * step(-0.12, -0.06, y), 0, 1)
    ray = step(0.2, 0.7, np.sin(np.arctan2(z - 0.2, np.maximum(y, ax)) * 30))
    color = color * (1 - fins[:, None]) + mix(sh.flat(p, "#1A50C8"), rgb("#2F7BF0"), ray) * fins[:, None]
    color = pk.blush(color, p, (0.27, -0.38, 0.86), 0.075, 0.8, "#FF8F8F")
    prongs = step(1.36, 1.4, z) * step(-0.62, -0.66, x)  # зубцы трезубца светятся
    sh.tint(mix(sh.flat(p, colors["Gold"]), rgb("#22E6CC"), prongs), which, "Gold", color, height, rough, 0.1)
    lock = np.round(x / 0.205)  # пряди бороды через одну: синяя, пенная
    foam = (np.mod(lock, 2) == 1) + step(0.24, 0.2, z) + step(0.73, 0.75, z)
    wave = sh.flat(p, "#2260E8")
    sh.tint(mix(wave, rgb("#F0FAFF"), np.clip(foam, 0, 1)), which, "Wave", color, height, rough, 0.3)
    sh.tint(mix(sh.flat(p, "#22E6CC"), rgb("#C8FFF4"), step(0.6, 0.95, n[:, 2])), which, "Pearl", color, height, rough, 0.03)
    return color, height, rough


kit.finish({"Root": (None, (0, 0, -1.0), (0, 0, -0.7)), "Body": ("Root", (0, 0, -0.7), (0, 0, 0.9)), "Tail": ("Body", (0.3, 0.05, -1.0), (0.8, -0.5, -0.9))}, weights, paint, body)
