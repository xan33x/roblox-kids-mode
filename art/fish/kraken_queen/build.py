"""Kraken Queen — награда за Кракена, Monster. Королева: платье из щупалец, корона, трезубец и жемчужина в руке.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/kraken_queen/build.py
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
kit = fishkit.Kit("kraken_queen", {"Main": "#6E2FC8", "Light": "#FFBDE8", "Iris": "#2FE6E0", "Gold": "#FFC93A", "Lash": "#1E0B30", "Pearl": "#FFF6FF"}, OUT, 15000)
kit.blob((0, 0.0, 1.0), (0.42, 0.39, 0.38))
kit.blob((0, 0.17, 1.26), (0.36, 0.37, 0.32))
kit.blob((0, 0.36, 1.5), (0.25, 0.27, 0.23))
kit.blob((0, 0.52, 1.66), (0.13, 0.15, 0.12))
sh.cheeks(kit, 0.21, -0.23, 0.86, 0.165)
kit.tube([((0, 0.02, 0.72), 0.15), ((0, 0.03, 0.56), 0.15)])
kit.blob((0, 0.03, 0.46), (0.3, 0.21, 0.16))
kit.tube([((0, 0.03, 0.4), 0.21), ((0, 0.03, 0.16), 0.19), ((0, 0.03, -0.02), 0.27)])
for s in (-1, 1):
    kit.fin([((s * (0.36 + 0.34 * t), 0.08 + 0.06 * t, 1.0 + 0.3 * t), 0.17 - 0.09 * t + 0.02 * math.sin(t * 9)) for t in [k / 8 for k in range(9)]], 0.045, 1)  # уши-плавники
    sh.curve(kit, [(s * 0.26, 0.02, 0.48), (s * 0.56, -0.08, 0.3), (s * 0.8, -0.26, 0.46), (s * 0.8, -0.32, 0.6)], 0.1, 0.06, 10)
ARMS = sh.tentacles(kit, 8, 0.0, 0.86, 0.86, 0.19, 0.4, center=(0, 0.03), start=0.5, sway=0.09, tip=0.036)


def lace(u, v):
    a = u * TAU
    r = 0.2 + 0.42 * v**0.9 + 0.035 * math.cos(16 * a) * v
    return Vector((math.cos(a) * r, 0.03 + math.sin(a) * r, 0.14 - 0.3 * v**1.4 - 0.05 * math.cos(8 * a) * v))


sh.sheet(kit, lace, 72, 9, 0.034)
body = kit.fuse("Body", tris=9500, voxel=0.0235, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 1.02), {s: (s * 0.5, -0.86, 0.0) for s in (-1, 1)}, (0.145, 0.16, 0.06))
sh.lashes(kit, (-1, 1), 0.12, 0.017)
kit.smile(skin, sh.grin(0.085, 0.83, 2.2, 0.004), 0.016)
row, tips = [], []
UP = fishkit.Matrix.Rotation(-0.3, 3, "X")
MID = Vector((0, 0.05, 1.28))
for k in range(9):  # корона
    a = k / 9 * TAU - math.pi / 2
    out = UP @ Vector((math.cos(a), math.sin(a), 0))
    at = MID + out * 0.36
    long = 0.4 if k == 0 else 0.3 if k % 2 else 0.24
    d = (UP @ Vector((0, 0, 1)) + out * 0.45).normalized()
    row.append((at, d, long))
    tips.append(at + d * long)
kit.tube([(MID + UP @ Vector((math.cos(a) * 0.37, math.sin(a) * 0.37, 0)), 0.045) for a in [k / 24 * TAU for k in range(25)]], "Gold")
kit.tube([((0.83, -0.36, -0.52), 0.026), ((0.83, -0.36, 1.3), 0.03)], "Gold")  # трезубец
sh.curve(kit, [(0.83, -0.36, 1.12), (0.68, -0.36, 1.2), (0.66, -0.36, 1.36), (0.68, -0.36, 1.5)], 0.034, 0.022, 9, "Gold")
sh.curve(kit, [(0.83, -0.36, 1.12), (0.98, -0.36, 1.2), (1.0, -0.36, 1.36), (0.98, -0.36, 1.5)], 0.034, 0.022, 9, "Gold")
gold = kit.fuse("Metal", tris=2100, voxel=0.0165, smooth_iterations=1, group="Gold", mat="Gold")
crown = sh.spikes(kit, row + [((0.83, -0.36, 1.26), (0, 0, 1), 0.38), ((0.68, -0.36, 1.46), (0, 0, 1), 0.14), ((0.98, -0.36, 1.46), (0, 0, 1), 0.14)], 0.05, "Crown", "Gold", 6)
kit.rigid(kit.join([gold, crown], "Gold"), "Body")
pearls = [kit.ellipsoid("_pearl", q, (0.045, 0.045, 0.045), "Pearl", None, 8, 5) for q in tips]
pearls += [kit.ellipsoid("_pearl", (math.cos(a) * 0.185, 0.02 + math.sin(a) * 0.17, 0.62), (0.042, 0.042, 0.042), "Pearl", None, 8, 5) for a in [k / 11 * TAU for k in range(11)]]
pearls.append(kit.ellipsoid("_pearl", (-0.8, -0.36, 0.74), (0.14, 0.14, 0.14), "Pearl", None, 18, 11))
kit.rigid(kit.join(pearls, "Pearl"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    r = np.hypot(x, y - 0.03)
    color, height, rough = pk.base(p, colors["Main"], 0.15)
    color = mix(color, rgb("#3F1A90"), step(-0.05, 0.5, noise(p * 3.2, 1)) * 0.75)
    color = mix(color, rgb("#E04FC8"), step(1.15, 1.6, z) * 0.75)
    rings = pk.freckles(p, 0.15, 5, 0.5) * np.clip(step(1.1, 1.25, z) + step(0.0, -0.15, z), 0, 1)
    color = mix(color, rgb("#38E8E8"), rings * 0.9)
    height += rings * 0.004
    face = pk.near(p, (0, -0.42, 0.94), (0.4, 0.3, 0.27))
    color = mix(color, rgb("#C98FFF"), np.clip(face * 1.25, 0, 1) * 0.85)
    shadow = pk.both(p, (0.24, -0.34, 1.16), (0.14, 0.1, 0.05))  # тени на веках
    color = mix(color, rgb("#2FE6E0"), shadow * 0.8)
    ears = step(0.42, 0.5, ax) * step(0.86, 0.94, z)
    ray = 0.5 + 0.5 * np.cos(np.arctan2(z - 0.95, ax - 0.3) * 22)
    color = mix(color, rgb("#FF6FD0"), ears * (0.5 + 0.4 * ray))
    bodice = step(0.56, 0.52, z) * step(-0.02, 0.04, z) * step(0.32, 0.28, ax)
    color = mix(color, rgb("#2A1070"), bodice * 0.9)
    color = mix(color, rgb("#FFC93A"), bodice * pk.glowline(np.abs(x) - 0.07 - 0.25 * np.abs(z - 0.26), 0.012) * step(0.0, -0.1, y))
    arms = step(0.02, -0.14, z) * step(0.3, 0.42, r)
    color, height = sh.suckers(p, n, ARMS, color, height, arms, colors["Light"], "#FFF4FB", "#E0509A", 0.12)
    a, v = np.arctan2(y - 0.03, x), np.clip((r - 0.2) / (0.42 + 0.035 * np.cos(16 * np.arctan2(y - 0.03, x))), 0, 1.2) ** 1.11
    lie = 0.14 - 0.3 * v**1.4 - 0.05 * np.cos(8 * a) * v  # где лежит кружево на этом расстоянии
    skirt = step(0.075, 0.05, np.abs(z - lie)) * step(1.14, 1.08, v)
    color = mix(color, rgb("#FF8FDC"), skirt * 0.92)
    hem = step(0.8, 0.86, v) * skirt
    color = mix(color, rgb("#FFC93A"), hem)
    dots = pk.freckles(p, 0.075, 4, 0.4) * skirt * (1 - hem)
    color = mix(color, rgb("#FFFFFF"), dots * 0.9)
    color = pk.blush(color, p, (0.29, -0.33, 0.86), 0.08, 0.9, "#FF4F9A")
    tone = mix(sh.flat(p, "#FFC22E"), rgb("#FFF3A8"), step(0.1, 0.9, n[:, 2] * 0.6 - n[:, 1] * 0.5) * 0.75)
    tone = mix(tone, rgb("#D8862A"), step(0.1, 0.6, noise(p * 9, 2)) * 0.4)
    sh.tint(tone, which, "Gold", color, height, rough, 0.1)
    tone = mix(sh.flat(p, "#FFF6FF"), rgb("#BFEFFF"), step(0.2, -0.6, n[:, 2]) * 0.8)
    tone = mix(tone, rgb("#FFC0EC"), step(0.2, 0.9, n[:, 0]) * 0.6)
    sh.tint(tone, which, "Pearl", color, height, rough, 0.05)
    return color, height, rough


def weights(co):
    r = math.hypot(co.x, co.y)
    k = fishkit.smooth(0.3, 1.0, r) * (1 - fishkit.smooth(-0.2, 0.05, co.z)) * 0.5
    return {"Body": 1 - k, "Tail": k}


kit.finish(*sh.arm_rig(ARMS, {"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.1), (0, 0.2, 1.4)), "Tail": ("Body", (0, 0, 0.1), (0, 0, -0.9))}, weights), paint, body)
