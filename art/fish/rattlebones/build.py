"""Rattlebones — награда за Кракена, Epic. Рыба-скелет: улыбается до ушей, а между рёбрами горит бирюзовая душа.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/rattlebones/build.py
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
kit = fishkit.Kit("rattlebones", {"Main": "#F6EBD0", "Light": "#FFFFFF", "Iris": "#2FFFD0", "Soul": "#4FFFD8"}, OUT, 15000)
kit.blob((0, -0.5, 0.18), (0.41, 0.42, 0.37))  # череп
kit.blob((0, -0.24, 0.12), (0.3, 0.26, 0.26))
kit.blob((0, -0.82, 0.0), (0.27, 0.16, 0.13))
for s in (-1, 1):
    kit.blob((s * 0.29, -0.6, -0.01), (0.14, 0.2, 0.11))
    for j in range(3):  # плавник из косточек
        a, b = Vector((s * 0.26, -0.12 + 0.05 * j, 0.0)), Vector((s * (0.84 - 0.08 * j), 0.0 + 0.2 * j, -0.12 - 0.1 * j))
        kit.tube([(a, 0.05), (a.lerp(b, 0.5), 0.034), (b, 0.05)])
        kit.blob(b, (0.062, 0.062, 0.062))
jaw = sh.spline([(-0.32, -0.26, -0.06), (-0.33, -0.56, -0.24), (0, -0.92, -0.27), (0.33, -0.56, -0.24), (0.32, -0.26, -0.06)], 19)
kit.tube([(q, 0.085) for q in jaw])
kit.blob((0, -0.66, -0.29), (0.26, 0.24, 0.05))
for k in range(10):  # позвонки, отростки и рёбра
    y, z, r = -0.04 + 0.125 * k, 0.17 + 0.05 * math.sin(k * 0.5), 0.1 - 0.0055 * k
    kit.blob((0, y, z), (r, 0.055, r))
    kit.tube([((0, y - 0.06, z), 0.042), ((0, y + 0.07, z), 0.042)])
    if k < 9:
        L = 0.34 * math.sin(math.pi * (k + 1.4) / 10.5)
        kit.tube([((0, y, z + 0.05), 0.045), ((0, y + 0.1, z + 0.08 + L), 0.02)])
    if 0 < k < 7:
        R = 0.4 - 0.042 * k
        for s in (-1, 1):
            sh.curve(kit, [(0, y, z - 0.02), (s * R * 0.85, y + 0.01, z - 0.04), (s * R, y + 0.05, z - 0.27), (s * R * 0.42, y + 0.08, z - 0.5 + 0.03 * k)], 0.05, 0.03, 9)
for j in range(-2, 3):  # хвост-грабли
    tip = Vector((0, 1.52 - 0.05 * abs(j), 0.16 + 0.2 * j))
    kit.tube([((0, 1.08, 0.16), 0.055), (Vector((0, 1.28, 0.16 + 0.12 * j)), 0.036), (tip, 0.05)])
    kit.blob(tip, (0.055, 0.062, 0.062))
body = kit.fuse("Body", tris=11600, voxel=0.0185, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.46, 0.2), {s: (s * 0.6, -0.8, 0.04) for s in (-1, 1)}, (0.155, 0.17, 0.05))
row = []
for i in range(-4, 5):
    x = i * 0.062
    y = -0.94 + 1.6 * x * x
    row.append(((x, y, -0.08), (0, 0, -1), 0.085))
    row.append(((x, y + 0.02, -0.2), (0, 0, 1), 0.075))
kit.rigid(sh.spikes(kit, row, 0.034), "Body")
soul = [kit.ellipsoid("_soul", (0, 0.24, -0.1), (0.17, 0.2, 0.17), "Soul", None, 18, 10)]
for k, (y, z, r) in enumerate(((0.44, -0.06, 0.12), (0.6, -0.01, 0.08), (0.73, 0.03, 0.045))):
    soul.append(kit.ellipsoid("_soul", (0.02 * (-1) ** k, y, z), (r, r * 1.25, r), "Soul", None, 12, 8))
kit.rigid(kit.join(soul, "Soul"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    color = mix(color, rgb("#D9BE96"), step(-0.1, 0.5, noise(p * 4, 3)) * 0.6)
    crack = pk.glowline(noise(p * 3.2, 9), 0.035) * step(-0.1, 0.1, noise(p * 2, 4))
    color = mix(color, rgb("#8F6F5C"), crack * 0.65)
    height -= crack * 0.008
    socket = np.zeros(len(p), np.float32)  # глазницы
    for at, look, rx, ry in kit.eyes_info.values():
        d = np.linalg.norm((p - np.array(at, np.float32)) / np.array((rx, rx, ry), np.float32), axis=1)
        socket = np.maximum(socket, step(1.55, 1.3, d))
    color = mix(color, rgb("#2B1B47"), socket * 0.96)
    nose = np.maximum(pk.near(p, (0.04, -0.97, 0.07), (0.032, 0.1, 0.05)), pk.near(p, (-0.04, -0.97, 0.07), (0.032, 0.1, 0.05)))
    color = mix(color, rgb("#2B1B47"), step(0.35, 0.6, nose))
    gap = step(-0.09, -0.12, z) * step(-0.25, -0.2, z) * step(-0.3, -0.4, y) * step(0.3, 0.25, ax)
    color = mix(color, rgb("#4A2E52"), gap * 0.7)
    lit = np.exp(-(((p - np.array((0, 0.3, -0.08), np.float32)) ** 2).sum(1)) / 0.085)  # свет души на рёбрах
    color = mix(color, rgb("#4FFFD8"), np.clip(lit * 1.15, 0, 1) * step(-0.25, 0.0, y) * 0.75)
    tips = np.clip(step(1.36, 1.5, y) + step(0.62, 0.8, ax) + step(0.4, 0.56, z) * step(-0.05, 0.05, y), 0, 1)
    color = mix(color, rgb("#8F7BFF"), tips * 0.75)
    color = pk.blush(color, p, (0.37, -0.72, 0.0), 0.075, 0.6, "#FFB08F")
    sh.white(which, "Teeth", color, height, "#FFFFFF")
    tone = mix(sh.flat(p, "#25E0C0"), rgb("#F2FFFB"), pk.near(p, (0, 0.2, -0.06), (0.13, 0.15, 0.13)))
    tone = mix(tone, rgb("#38B0FF"), step(0.4, 0.75, y) * 0.8)
    sh.tint(tone, which, "Soul", color, height, rough, 0.06)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.4), sh.bend(0.45, 1.25), paint, body)
