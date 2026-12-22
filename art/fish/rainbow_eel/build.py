"""Rainbow Eel — Риф, Secret. Радужный угорь: лента всех цветов, шёлковый плавник-гребень, искры по бокам.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/rainbow_eel/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#FF5FA8", "Light": "#FFFFFF", "Iris": "#9B4DFF"}
kit = fishkit.Kit("rainbow_eel", COLORS, OUT, 15000)

N = 29
AXIS = [Vector((0.3 * math.sin(i / (N - 1) * 7.4) * min(1, i / 6), -0.85 + 2.1 * i / (N - 1), 0.05 * math.sin(i / (N - 1) * 5))) for i in range(N)]
RAD = [0.215 - 0.135 * (i / (N - 1)) ** 1.3 for i in range(N)]
kit.tube(list(zip(AXIS, RAD)))
head = AXIS[0]
kit.blob(head + Vector((0, -0.08, 0.02)), (0.27, 0.32, 0.25))
kit.blob(head + Vector((0, -0.3, -0.05)), (0.2, 0.17, 0.14))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.15, -0.18, -0.08)), (0.14, 0.15, 0.12))
    for k in (-1, 0, 1):
        d = Vector((s * 0.8, 0.55, 0.35 * k)).normalized()
        kit.fin([(AXIS[3] + Vector((s * 0.14, 0, 0)) + d * 0.32 * q, 0.05 + 0.035 * q) for q in [j / 4 for j in range(5)]], 0.028, 0 if k else 2)
    kit.tube([(head + Vector((s * 0.1, -0.12, 0.2)), 0.04), (head + Vector((s * 0.2, -0.02, 0.42)), 0.026), (head + Vector((s * 0.2, 0.04, 0.5)), 0.045)])
for i in range(2, N):  # волнистый гребень сверху и снизу
    h = 0.14 + 0.045 * math.sin(i * 1.6)
    kit.fin([(AXIS[i] + Vector((0, 0.03 * q, RAD[i] * 0.7 + h * q)), 0.1 - 0.02 * q) for q in (0, 0.35, 0.7, 1)], 0.027, 0)
    if i > 9:
        kit.fin([(AXIS[i] - Vector((0, -0.03 * q, RAD[i] * 0.7 + h * 0.7 * q)), 0.095 - 0.02 * q) for q in (0, 0.5, 1)], 0.027, 0)
end = AXIS[-1]
for sz in (-1, 0, 1):
    kit.fin([(end + Vector((0, 0.3 * t, sz * 0.13 * t)), 0.07 + 0.035 * t) for t in [k / 4 for k in range(5)]], 0.03, 0)
body = kit.fuse("Body", tris=9600, voxel=0.0165, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, -0.08, 0.06))), {s: (s * 0.82, -0.56, 0.12) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, [(x, -0.09 + 1.1 * x * x) for x in (-0.12, -0.08, -0.04, 0, 0.04, 0.08, 0.12)], 0.015)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.8, 0), (0, 0.2, 0)), "Tail": ("Body", (0, 0.2, 0), (0, 1.5, 0))}
HUES = ["#FF4F6D", "#FF9A3C", "#FFE04A", "#5BE67A", "#3CC8FF", "#6B6BFF", "#D25BFF", "#FF5FB8"]


def weights(co):
    k = fishkit.smooth(0.0, 0.8, co.y)
    return {"Body": 1 - k, "Tail": k}


def rainbow(t):
    f = np.mod(t, 1.0) * len(HUES)
    k = np.floor(f).astype(int) % len(HUES)
    table = np.array([rgb(h) for h in HUES], np.float32)
    q = (f - np.floor(f))[:, None]
    q = q * q * (3 - 2 * q)
    return table[k] * (1 - q) + table[(k + 1) % len(HUES)] * q


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    axis = np.array([tuple(a) for a in AXIS], np.float32)
    k = np.argmin(((p[:, None, :2] - axis[None, :, :2]) ** 2).sum(2), axis=1)
    off = p - axis[k]
    rad = np.array(RAD, np.float32)[k]
    slant = off[:, 2] * 0.22
    color = rainbow((y + 0.85) / 1.75 + slant)
    color = mix(color, rgb("#FFFFFF"), step(-0.3, -0.85, off[:, 2] / rad) * step(1.15, 1.0, np.abs(off[:, 2]) / rad) * 0.85)
    fin = step(0.95, 1.2, np.abs(off[:, 2]) / rad) * step(-0.72, -0.6, y)
    color = color * (1 - fin[:, None]) + rainbow((y + 0.85) / 1.75 + 0.42) * fin[:, None]
    ray = 0.5 + 0.5 * np.cos(y * 95)
    color = mix(color, rgb("#FFFFFF"), fin * ray * 0.4)
    height += fin * ray * 0.005
    side = step(0.55, 0.35, np.abs(off[:, 2]) / rad) * step(-0.62, -0.5, y)
    gems = pk.glowline(np.hypot(np.mod(y, 0.125) - 0.0625, off[:, 2] - 0.02), 0.03) * side
    color = mix(color, rgb("#FFFFFF"), np.clip(gems * 1.4, 0, 1))
    height += gems * 0.012
    color = mix(color, rgb("#FFFFFF"), pk.freckles(p, 0.075, 5, 0.3) * (1 - fin) * step(0.2, 0.5, off[:, 2] / rad) * step(-0.75, -0.65, y))
    color = pk.blush(color, p, (0.24, float(head.y) - 0.24, float(head.z) - 0.09), 0.09, 0.85, "#FF3F7F")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
