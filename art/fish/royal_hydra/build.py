"""Royal Hydra — Затонувший город, Mythic. Королевская гидра: три головы, у каждой своя корона, уши-веера и общая мантия.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/royal_hydra/build.py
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
kit = fishkit.Kit("royal_hydra", {"Main": "#1DB274", "Light": "#FFF0CC", "Iris": "#FFB43A", "Gold": "#FFAE22", "Gem": "#FF3F8F", "Cape": "#B81F4F"}, OUT, 15000)
kit.blob((0, 0.2, -0.36), (0.5, 0.56, 0.36))
kit.blob((0, 0.0, -0.22), (0.44, 0.4, 0.36))
HEADS = []
for x, z, y in ((0, 0.72, -0.4), (-0.7, 0.36, -0.36), (0.7, 0.36, -0.36)):
    base, h = Vector((x * 0.34, -0.02, -0.08)), Vector((x, y, z))
    mid = base.lerp(h, 0.55) + Vector((x * 0.18, 0.22, 0.02))
    kit.tube([(base * (1 - t) ** 2 + mid * 2 * t * (1 - t) + h * t * t, 0.21 - 0.05 * t) for t in [i / 8 for i in range(9)]])
    kit.blob(h, (0.28, 0.28, 0.25))
    kit.blob(h + Vector((0, -0.23, -0.07)), (0.2, 0.17, 0.13))
    for s in (-1, 1):
        kit.blob(h + Vector((s * 0.14, -0.11, -0.09)), (0.14, 0.14, 0.12))
        for k in (-1, 0, 1):  # уши-веера
            kit.fin([(h + Vector((s * (0.2 + (0.24 - 0.04 * k * k) * t), 0.06 + 0.08 * t, 0.15 * k * t)), 0.085) for t in (0, 0.5, 1)], 0.05, 1)
    HEADS.append(h)
for s in (-1, 1):
    for y in (-0.16, 0.5):
        kit.fin([((s * (0.4 + 0.34 * t), y + 0.1 * t, -0.54 - 0.1 * t), 0.15 - 0.03 * t) for t in [k / 5 for k in range(6)]], 0.06, 2)
kit.tube([((0, 0.64, -0.4), 0.25), ((0, 0.92, -0.38), 0.17), ((0.02, 1.12, -0.24), 0.12), ((0, 1.2, -0.02), 0.08)])
for s in (-1, 1):
    kit.fin([((s * 0.24 * t, 1.2 + 0.05 * t, 0.02 + 0.24 * t), 0.12) for t in (0, 0.33, 0.66, 1)], 0.05, 1)
body = kit.fuse("Body", tris=7000, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
places = {}
for i, h in enumerate(HEADS):
    for s in (-1, 1):
        places[i * 2 + (s > 0)] = (h + Vector((0, 0, 0.03)), (s * 0.6, -0.8, 0.1))
kit.many_eyes(skin, places, (0.115, 0.13, 0.05), far=0.45)
for h, arch, tilt in zip(HEADS, (1.6, 0.3, 1.0), (0.0, 0.3, -0.1)):  # улыбка, ухмылка, хитринка
    kit.smile(skin, [(h.x + q, h.z - 0.105 + arch * q * q + tilt * q) for q in (-0.1, -0.066, -0.033, 0, 0.033, 0.066, 0.1)], 0.014)
mouths = [o for o, _ in kit.extra_parts if o.name.startswith("Mouth")]
kit.extra_parts = [(o, b) for o, b in kit.extra_parts if o not in mouths]
kit.rigid(kit.join(mouths, "Mouth"), "Body")
gems = []
for i, h in enumerate(HEADS):  # короны: зубцы, у средней — выше всех
    R, tall = (0.19, 0.24) if i == 0 else (0.165, 0.17)
    top = h + Vector((0, 0.04, 0.23))
    kit.tube([(top + Vector((math.cos(a) * R, math.sin(a) * R, 0)), 0.045) for a in [k / 14 * TAU for k in range(15)]], "Gold")
    for k in range(5):
        a = k / 5 * TAU - TAU / 4
        q = Vector((math.cos(a), math.sin(a), 0))
        kit.tube([(top + q * R, 0.05), (top + q * (R + 0.05) + Vector((0, 0, tall)), 0.042)], "Gold")
    gems.append(kit.ellipsoid("_gem", top + Vector((0, -R - 0.05, 0.03)), (0.05, 0.035, 0.055), "Gem", None, 10, 6))
kit.tube([((math.cos(a) * 0.42, -0.02 + math.sin(a) * 0.36, -0.2 + 0.12 * math.sin(a)), 0.075) for a in [k / 20 * TAU for k in range(21)]], "Gold")  # цепь
kit.blob((0, -0.44, -0.36), (0.13, 0.07, 0.13), None, "Gold")
gems.append(kit.ellipsoid("_gem", (0, -0.51, -0.36), (0.085, 0.05, 0.085), "Gem", None, 12, 8))
kit.rigid(kit.join(gems, "Gem"), "Body")
kit.rigid(kit.fuse("Gold", tris=2700, voxel=0.018, smooth_iterations=2, group="Gold", mat="Gold"), "Body")


def cloak(u, v):
    """Мантия: ложится на спину и расходится к хвосту."""
    a = (u - 0.5) * 2.5
    w = 0.42 + 0.2 * v
    y = 0.16 + 0.72 * v
    return Vector((math.sin(a) * w, y, -0.36 - 0.04 * v + math.cos(a) * (0.44 - 0.1 * v) + 0.025 * math.sin(u * 22) * v))


sh.sheet(kit, cloak, 22, 12, 0.055, "Cape")
WEIGHTS = sh.bend(0.6, 1.05)
cape = kit.fuse("Cape", tris=1500, voxel=0.022, smooth_iterations=2, group="Cape", mat="Cape")
sh.follow(kit, cape, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    spots = np.array([tuple(h) for h in HEADS], np.float32)
    near = np.argmin(((p[:, None] - spots[None]) ** 2).sum(2), axis=1)
    for i, tone in enumerate(("#1DB274", "#2A7FE8", "#8A4BE8")):  # у каждой головы свой цвет
        color = mix(color, rgb(tone), step(-0.12, 0.12, z) * (near == i))
    front = step(-0.25, -0.6, n[:, 1]) * step(-0.62, -0.5, z) * step(0.32, 0.26, np.abs(x)) * step(0.3, 0.15, z)
    color = mix(color, rgb(colors["Light"]), front)
    height -= front * pk.glowline(np.mod(z * 9, 1) - 0.5, 0.12) * 0.008
    q = p - spots[near]
    jaw = pk.near(q, (0, -0.32, -0.12), (0.2, 0.16, 0.1)) * step(0.0, 0.1, z)
    color = mix(color, rgb(colors["Light"]), step(0.4, 0.55, jaw))
    ears = step(0.27, 0.31, np.abs(q[:, 0])) * step(0.3, 0.2, np.abs(q[:, 2])) * step(-0.03, 0.02, q[:, 1]) * step(0.0, 0.1, z)
    flips = np.clip(step(0.54, 0.62, np.abs(x)) * step(-0.36, -0.42, z) + step(1.12, 1.18, y) * step(0.0, 0.06, z), 0, 1)
    color = mix(color, rgb("#FF5A66"), np.clip(ears + flips, 0, 1))
    dots = pk.freckles(p, 0.17, 5, 0.6) * step(-0.05, 0.1, y) * step(0.1, -0.05, z) * (1 - flips)
    color = mix(color, rgb("#7DF5D0"), dots * 0.9)
    for h in HEADS:
        for s in (-1, 1):
            color = mix(color, rgb("#FF7F9A"), pk.near(p, (h.x + s * 0.21, h.y - 0.17, h.z - 0.09), (0.065, 0.08, 0.05)) * 0.85)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    sh.tint(sh.flat(p, "#22E6CC"), which, "Gem", color, height, rough, 0.05)
    a, v = np.arctan2(x, z + 0.4) / 1.25, (y - 0.16) / 0.72
    fur = np.clip(step(0.8, 0.86, np.abs(a)) + step(0.88, 0.94, v), 0, 1)
    tone = mix(sh.flat(p, "#C8204E"), rgb("#FFF6E4"), fur)
    tone = mix(tone, rgb("#FFAE22"), step(0.3, 0.6, pk.glowline(np.abs(a) - 0.7, 0.06) + pk.glowline(v - 0.79, 0.045)) * (1 - fur))
    sh.tint(tone, which, "Cape", color, height, rough, 0.7)
    return color, height, rough


kit.finish({"Root": (None, (0, 0, -0.5), (0, 0, -0.2)), "Body": ("Root", (0, -0.4, -0.2), (0, 0.4, -0.2)), "Tail": ("Body", (0, 0.45, -0.35), (0, 1.3, -0.2))}, WEIGHTS, paint, body)
