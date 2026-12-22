"""Reef Dragon — Риф, Mythic. Рифовый дракон: изогнутое тело в листьях-водорослях, грива, рожки и золотое брюшко.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/reef_dragon/build.py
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

COLORS = {"Main": "#1FB89A", "Light": "#FFE08A", "Iris": "#FF5A4F"}
kit = fishkit.Kit("reef_dragon", COLORS, OUT, 15000)

N = 25
AXIS = []
for i in range(N):  # волна в вертикальной плоскости: голова поднята, хвост завит
    t = i / (N - 1)
    AXIS.append(Vector((0, -0.62 + 1.75 * t, 0.36 * math.cos(t * 6.6) * (1 - 0.35 * t))))
RAD = [0.2 + 0.05 * math.sin(math.pi * min(1, i / (N - 1) * 1.6)) - 0.2 * (i / (N - 1)) ** 1.4 + 0.012 for i in range(N)]
kit.tube(list(zip(AXIS, RAD)))
head = AXIS[0] + Vector((0, -0.2, 0.06))
kit.blob(head, (0.27, 0.3, 0.26))
kit.blob(head + Vector((0, -0.3, -0.08)), (0.17, 0.22, 0.13))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.15, -0.14, -0.1)), (0.14, 0.15, 0.12))
    kit.blob(head + Vector((s * 0.08, -0.47, -0.03)), (0.05, 0.05, 0.045))
    kit.tube([(head + Vector((s * 0.13, 0.08, 0.2)), 0.06), (head + Vector((s * 0.22, 0.24, 0.42)), 0.042), (head + Vector((s * 0.18, 0.44, 0.52)), 0.018)])
    kit.tube([(head + Vector((s * 0.1, -0.44, -0.1)), 0.035), (head + Vector((s * 0.3, -0.56, -0.12)), 0.026), (head + Vector((s * 0.48, -0.42, -0.02)), 0.014)])
    for i, size in ((5, 0.34), (11, 0.3), (16, 0.22)):  # листья-лапки
        at = AXIS[i]
        d = Vector((s * 0.72, 0.5, -0.42)).normalized()
        kit.fin([(at + d * (0.1 + size * q), 0.05 + 0.055 * math.sin(math.pi * q)) for q in [k / 5 for k in range(6)]], 0.028, 2)
        kit.fin([(at + d * (0.1 + size * 0.6) + Vector((s * 0.06 * q, 0.13 * q, 0.02 * q)), 0.05) for q in (0, 1)], 0.026, 2)
for i in range(1, N - 1):  # гребень листьями вдоль спины
    if i % 2:
        a, b = AXIS[i - 1], AXIS[i + 1]
        d = (b - a).normalized()
        up = Vector((0, -d.z, d.y))
        size = 0.3 * (1 - 0.55 * i / N) * (1.15 if i % 4 == 1 else 0.8)
        base = AXIS[i] + up * RAD[i] * 0.7
        kit.fin([(base + (up * 0.85 + d * 0.5) * size * q, 0.035 + 0.06 * math.sin(math.pi * min(1, q * 0.95)) * (1 - 0.4 * i / N)) for q in [k / 5 for k in range(6)]], 0.026, 0)
end = AXIS[-1]
for a in (-0.8, 0, 0.8):
    q = Vector((0, math.cos(a), math.sin(a)))
    kit.fin([(end + q * 0.34 * t, 0.045 + 0.05 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.028, 0)
body = kit.fuse("Body", tris=10200, voxel=0.0165, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0, 0.04))), {s: (s * 0.84, -0.54, 0.16) for s in (-1, 1)}, (0.12, 0.135, 0.05))

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.7, 0), (0, 0.25, 0)), "Tail": ("Body", (0, 0.25, 0), (0, 1.4, 0))}


def weights(co):
    k = fishkit.smooth(0.05, 0.75, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    axis = np.array([tuple(a) for a in AXIS], np.float32)
    k = np.argmin(((p[:, None, 1:] - axis[None, :, 1:]) ** 2).sum(2), axis=1)
    off = p - axis[k]
    dist = np.linalg.norm(off, axis=1)
    rad = np.array(RAD, np.float32)[k]
    nxt, prv = axis[np.minimum(k + 1, N - 1)], axis[np.maximum(k - 1, 0)]
    d = nxt - prv
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    up = np.stack([np.zeros(len(p)), -d[:, 2], d[:, 1]], 1)
    lift = (off * up).sum(1) / np.maximum(rad, 0.03)
    along = k + (off * d).sum(1) * 14
    trunk = step(1.35, 1.12, dist / np.maximum(rad, 0.03)) * step(-0.62, -0.5, y)
    color = mix(color, rgb("#0F6E8C"), step(0.1, 0.9, lift) * trunk * 0.8)
    belly = step(-0.35, -0.6, lift) * trunk
    color = mix(color, rgb(colors["Light"]), belly)
    plate = pk.glowline(np.mod(along, 1.0) - 0.5, 0.12)
    color = mix(color, rgb("#D98A2B"), belly * plate * 0.8)
    height -= belly * plate * 0.01
    u, v = along * 1.4, lift * 2.4 + (np.floor(along * 1.4) % 2) * 0.5
    scale = np.hypot(u - np.floor(u) - 0.5, v - np.floor(v) - 0.5)
    flank = trunk * (1 - belly)
    color = mix(color, rgb("#7DF2CF"), step(0.3, 0.12, scale) * flank * 0.55)
    height += step(0.45, 0.3, scale) * flank * 0.006
    leaf = (1 - trunk) * step(-0.62, -0.5, y)
    color = mix(color, rgb("#FF7A4A"), leaf)
    color = mix(color, rgb("#FFD24A"), leaf * step(1.7, 3.2, dist / np.maximum(rad, 0.05)) * 0.95)
    h = np.array(tuple(head), np.float32)
    horns = step(0.2, 0.28, z - h[2]) * step(0.0, 0.08, y - h[1]) * step(0.42, 0.36, np.abs(x)) * step(0.05, 0.1, np.abs(x)) * step(0.1, -0.05, y)
    color = mix(color, rgb("#FFF3D0"), horns)
    color = mix(color, rgb("#8CF5DA"), step(-0.26, -0.36, y - h[1]) * step(-0.02, -0.1, z - h[2]) * 0.6)
    color = pk.blush(color, p, (0.25, h[1] - 0.2, h[2] - 0.12), 0.09, 0.8, "#FF7F9A")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
