"""Swamp Serpent — Джунгли водорослей, Mythic. Змей кольцом: грива из мха, светящиеся грибы на спине.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/swamp_serpent/build.py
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

COLORS = {"Main": "#6BAF3A", "Light": "#F7F0B0", "Iris": "#C65BFF", "Cap": "#FF5FA0"}
kit = fishkit.Kit("swamp_serpent", COLORS, OUT, 15000)

N = 33
AXIS = []
for i in range(N):  # поднятая шея, потом две дуги по земле
    t = i / (N - 1)
    if t < 0.36:
        q = t / 0.36
        AXIS.append(Vector((0, -0.5 + 0.16 * math.sin(q * math.pi) + 0.18 * q, 0.62 - 1.0 * q ** 1.3)))
    else:
        q = (t - 0.36) / 0.64
        AXIS.append(Vector((0.46 * math.sin(q * 7.4) * (1 - 0.35 * q), -0.32 + 1.5 * q, -0.38 - 0.02 * q)))
RAD = [0.2 + 0.05 * math.sin(math.pi * min(1, i / (N - 1) * 1.5)) - 0.17 * (i / (N - 1)) ** 2 for i in range(N)]
kit.tube(list(zip(AXIS, RAD)))
head = AXIS[0] + Vector((0, -0.12, 0.08))
kit.blob(head, (0.31, 0.32, 0.26))
kit.blob(head + Vector((0, -0.28, -0.06)), (0.23, 0.22, 0.15))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.17, -0.12, -0.1)), (0.15, 0.16, 0.12))
    kit.blob(head + Vector((s * 0.08, -0.47, 0.0)), (0.05, 0.05, 0.045))
    kit.tube([(head + Vector((s * 0.18, 0.1, 0.16)), 0.075), (head + Vector((s * 0.34, 0.26, 0.3)), 0.055), (head + Vector((s * 0.36, 0.42, 0.46)), 0.022)])
    for k in range(4):  # грива прядями
        a = head + Vector((s * (0.1 + 0.05 * k), 0.16, 0.12 - 0.1 * k))
        kit.tube([(a, 0.085), (a + Vector((s * 0.1, 0.2, -0.04)), 0.062), (a + Vector((s * 0.15, 0.3, -0.18)), 0.024)])
for i in range(2, 13, 2):
    at = AXIS[i] + Vector((0, RAD[i] * 0.8, 0.05))
    kit.tube([(at, 0.08), (at + Vector((0, 0.14, 0.02)), 0.055), (at + Vector((0, 0.22, -0.09)), 0.022)])
kit.fin([(AXIS[-1] + Vector((0, 0.2 * t, 0.02 + 0.03 * t)), 0.075 + 0.05 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.036, 2)
body = kit.fuse("Body", tris=9200, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0.0, 0.05))), {s: (s * 0.8, -0.58, 0.14) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, [(x, float(head.z) - 0.11 + 0.8 * x * x) for x in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)], 0.016)
SHROOMS = []
for i, dx, size in ((15, 0.05, 0.1), (17, -0.06, 0.075), (21, 0.04, 0.095), (23, -0.05, 0.065), (27, 0.0, 0.07)):  # грибы
    at = AXIS[i] + Vector((dx, 0, RAD[i] * 0.85))
    kit.tube([(at, size * 0.42), (at + Vector((0, 0, size * 1.5)), size * 0.34)], "Cap")
    kit.blob(at + Vector((0, 0, size * 1.7)), (size, size, size * 0.62), None, "Cap")
    SHROOMS.append((*at, size))
caps = kit.fuse("Cap", tris=1500, voxel=0.016, smooth_iterations=2, group="Cap", mat="Cap")
for v in caps.data.vertices:  # грибы качаются вместе с хвостом
    k = fishkit.smooth(-0.1, 0.75, v.co.y)
    for bone, w in (("Body", 1 - k), ("Tail", k)):
        if w > 0.01:
            (caps.vertex_groups.get(bone) or caps.vertex_groups.new(name=bone)).add([v.index], w, "REPLACE")

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.6, 0), (0, 0.1, 0)), "Tail": ("Body", (0, 0.1, -0.3), (0, 1.3, -0.3))}


def weights(co):
    k = fishkit.smooth(-0.1, 0.75, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.36)
    axis = np.array([tuple(a) for a in AXIS], np.float32)
    k = np.argmin(((p[:, None] - axis[None]) ** 2).sum(2), axis=1)
    off = p - axis[k]
    dist = np.linalg.norm(off, axis=1) / np.array(RAD, np.float32)[k]
    nxt, prv = axis[np.minimum(k + 1, N - 1)], axis[np.maximum(k - 1, 0)]
    d = (nxt - prv) / np.linalg.norm(nxt - prv, axis=1, keepdims=True)
    along = k + (off * d).sum(1) * 18
    trunk = step(1.3, 1.08, dist)
    neck = k < 12
    belly = np.where(neck, step(-0.1, -0.45, n[:, 1]), step(-0.3, -0.7, n[:, 2])) * trunk
    color = mix(color, rgb("#2F6B34"), step(0.3, -0.1, np.abs(np.mod(along / 4, 1) - 0.5) * 2 - 0.15) * trunk * (1 - belly) * 0.85)
    diamonds = pk.glowline(np.hypot(np.mod(along / 4, 1) - 0.5, np.where(neck, x * 1.6, off[:, 0] * 1.6)), 0.16) * trunk * (1 - belly)
    color = mix(color, rgb("#D8F25A"), np.clip(diamonds * 1.2, 0, 1) * 0.85)
    color = mix(color, rgb(colors["Light"]), belly)
    plate = pk.glowline(np.mod(along, 1.0) - 0.5, 0.13) * belly
    color = mix(color, rgb("#B9A84A"), plate * 0.75)
    height -= plate * 0.009
    h = np.array(tuple(head), np.float32)
    horns = step(0.2, 0.26, np.abs(x)) * step(0.14, 0.2, z - h[2]) * step(0.0, 0.08, y - h[1])
    moss = (1 - trunk) * step(0.1, 0.16, y - h[1]) * step(-0.36, -0.28, z) * (1 - horns)
    color = mix(color, rgb("#1F8F6E"), moss)
    color = mix(color, rgb("#8CF0A0"), moss * (0.5 + 0.5 * np.cos(x * 60 + z * 40)) * 0.55)
    height += moss * noise(p * 14, 3) * 0.012
    color = mix(color, rgb("#E8D9B0"), horns)
    color = pk.blush(color, p, (0.28, float(head.y) - 0.18, float(head.z) - 0.1), 0.09, 0.8)
    m = which["Cap"]
    tone = np.tile(rgb("#FFF2E0"), (len(p), 1))
    grid = np.array(SHROOMS, np.float32)
    mine = grid[np.argmin(((p[:, None, :2] - grid[None, :, :2]) ** 2).sum(2), axis=1)]
    lid = step(0.0, 0.25, n[:, 2] + 0.25) * step(1.2, 1.4, (z - mine[:, 2]) / mine[:, 3])
    tone = mix(tone, rgb(colors["Cap"]), lid)
    tone = mix(tone, rgb("#FFF3B0"), pk.freckles(p, 0.055, 4, 0.7) * lid)
    color[m], height[m], rough[m] = tone[m], 0, 0.3
    return color, height, rough


kit.finish(BONES, weights, paint, body)
