"""Amphora Eel — Затонувший город, Uncommon. Угорёк живёт в расписной амфоре: голова из горлышка, кончик хвоста — из пробоины сзади.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/amphora_eel/build.py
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
kit = fishkit.Kit("amphora_eel", {"Main": "#14B8A8", "Light": "#FFE9A8", "Iris": "#FF8A1F", "Clay": "#EE6A2C"}, OUT, 5000)
AXIS = sh.spline([(0, 0.02, 0.2), (0, 0.06, 0.46), (0, 0.1, 0.7), (0, -0.02, 0.92), (0, -0.24, 0.98)], 16)
for q in AXIS:
    kit.blob(q, (0.155, 0.155, 0.155))
HEAD = Vector((0, -0.34, 0.98))
kit.blob(HEAD, (0.25, 0.27, 0.23))
kit.blob(HEAD + Vector((0, -0.22, -0.05)), (0.19, 0.17, 0.13))
sh.cheeks(kit, 0.16, HEAD.y - 0.1, HEAD.z - 0.09, 0.12)
for i in range(1, 15):  # плавник-гребень от макушки к горлышку
    up = Vector((0, 0.75, 0.66)) if i < 9 else Vector((0, 0.45, 0.9))
    kit.fin([(AXIS[i] + up.normalized() * (0.1 + 0.16 * q), 0.075) for q in (0, 0.5, 1)], 0.045, 0)
TAIL = sh.spline([(0, 0.4, -0.3), (0, 0.66, -0.34), (0, 0.87, -0.2), (0, 0.92, 0.04)], 9)
kit.tube([(q, 0.105 - 0.05 * i / 8) for i, q in enumerate(TAIL)])
sh.fin(kit, TAIL[-2], TAIL[-1] + Vector((0, 0.02, 0.12)), 0.09, 0.07, 0.045, 0, 4)
body = kit.fuse("Body", tris=2500, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(HEAD + Vector((0, 0.02, 0.05))), {s: (s * 0.74, -0.66, 0.12) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.12, HEAD.z - 0.1, 1.6), 0.021)

# --- Амфора: точёное тело, две ручки, ножка ---
FORM = [(-0.86, 0.2), (-0.8, 0.22), (-0.76, 0.15), (-0.7, 0.17), (-0.6, 0.36), (-0.44, 0.52), (-0.22, 0.59), (-0.02, 0.54), (0.1, 0.42), (0.19, 0.27), (0.28, 0.21),
        (0.36, 0.22), (0.4, 0.29), (0.47, 0.29), (0.47, 0.17), (0.3, 0.15)]
SEG = 48
verts = [(math.sin(i / SEG * TAU) * r, math.cos(i / SEG * TAU) * r, h) for h, r in FORM for i in range(SEG)]
faces = [tuple(range(SEG)), tuple(range(SEG * (len(FORM) - 1), SEG * len(FORM)))]
faces += [(SEG * j + i, SEG * j + (i + 1) % SEG, SEG * j + SEG + (i + 1) % SEG, SEG * j + SEG + i) for j in range(len(FORM) - 1) for i in range(SEG)]
kit.make("_Clay", verts, faces, "Main")
for s in (-1, 1):
    sh.curve(kit, [(s * 0.2, 0, 0.36), (s * 0.42, 0, 0.43), (s * 0.6, 0, 0.28), (s * 0.5, 0, 0.0)], 0.062, 0.062, 9, "Clay")
kit.rigid(kit.fuse("Clay", tris=1750, voxel=0.021, smooth_iterations=2, group="Clay", mat="Clay"), "Body")

KEY = np.array([[int(c) for c in row] for row in ("111111", "100000", "101110", "101010", "100010", "111110")], np.float32)  # меандр, снизу вверх


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    h = np.array(tuple(HEAD), np.float32)
    crest = step(0.05, 0.036, np.abs(x)) * np.where(z > 0.4, step(0.15, 0.2, y + 0.55 * (z - h[2]) - h[1] - 0.12), 0)
    tailfin = step(0.02, 0.08, z) * step(0.68, 0.74, y)
    fins = np.clip(crest * step(0.02, 0.1, n[:, 1] + n[:, 2]) + tailfin, 0, 1)
    front = step(-0.25, -0.6, n[:, 1]) * step(h[2] - 0.2, h[2] - 0.28, z) + step(h[2] - 0.06, h[2] - 0.12, z) * step(h[1] + 0.12, h[1] + 0.02, y)
    spots = pk.freckles(p, 0.16, 5, 0.7) * step(-0.2, 0.1, n[:, 1] + 0.7 * np.abs(n[:, 0]) + n[:, 2]) * step(h[1] - 0.1, h[1], y)
    color = mix(color, rgb("#0A7F88"), spots * (1 - fins))
    color = mix(color, rgb(colors["Light"]), np.clip(front, 0, 1))
    color = mix(color, rgb("#FFA41F"), fins)
    color = pk.blush(color, p, (0.23, h[1] - 0.14, h[2] - 0.09), 0.075, 0.9, "#FF6F7A")
    # Роспись: меандр на пузе, зубчики на плечах, лепестки у ножки.
    turn = np.arctan2(x, y) / TAU + 0.5
    r = np.hypot(x, y)
    pot = step(0.64, 0.62, r)
    ink = np.zeros(len(p), np.float32)
    cell = 0.09
    row, col = np.floor((z + 0.49) / cell).astype(int), np.floor(turn * 36).astype(int) % 6
    ink = np.where((row >= 0) & (row < 6), KEY[np.clip(row, 0, 5), col], ink)
    ink = np.maximum(ink, step(0.03, 0.022, np.abs(z - 0.085)))
    saw = np.abs(np.mod(turn * 10, 1) - 0.5) * 2
    ink = np.where((z > 0.115) & (z < 0.25) & (saw > (z - 0.115) / 0.14), 1, ink)
    ink = np.where((z < -0.53) & (z > -0.72) & (np.abs(np.mod(turn * 8, 1) - 0.5) * 2 < (z + 0.74) / 0.26), 1, ink)
    ink = ink * pot
    tone = mix(np.tile(rgb(colors["Clay"]), (len(p), 1)), rgb("#FFC08A"), step(-0.5, -0.49, z) * step(0.055, 0.045, z) * pot)
    tone = mix(tone, rgb("#33192B"), ink)
    tone = mix(tone, rgb("#33192B"), step(0.37, 0.39, z) * step(0.32, 0.3, r) + step(-0.76, -0.78, z))
    hole = step(0.17, 0.13, np.hypot(x, z + 0.31)) * step(0.3, 0.4, y)  # пробоина, откуда торчит хвост
    tone = mix(tone, rgb("#33192B"), hole)
    sh.tint(tone, which, "Clay", color, height, rough, 0.35)
    return color, height, rough


BONES = {"Root": (None, (0, 0, -0.9), (0, 0, -0.7)), "Body": ("Root", (0, 0, -0.7), (0, 0, 0.7)), "Tail": ("Body", (0, 0.5, -0.3), (0, 1.0, -0.1))}


def weights(co):
    k = fishkit.smooth(0.52, 0.76, co.y) if co.z < 0.3 else 0
    return {"Body": 1 - k, "Tail": k}


kit.finish(BONES, weights, paint, body)
