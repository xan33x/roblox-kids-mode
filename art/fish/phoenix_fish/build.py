"""Phoenix Fish — Вулканический разлом, Legendary. Рыба-феникс: хвост и плавники из перьев пламени, золотая грудка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/phoenix_fish/build.py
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
kit = fishkit.Kit("phoenix_fish", {"Main": "#FF5A2A", "Light": "#FFE27A", "Iris": "#2FD0FF"}, OUT, 15000)
sh.trunk(kit, -0.92, 0.56, 0.14, 0.33, 0.5, 0.8, 0, 0.1)
kit.tube([((0, -0.88, 0.02), 0.11), ((0, -1.04, -0.03), 0.05), ((0, -1.1, -0.07), 0.022)])
for s in (-1, 1):
    kit.blob((s * 0.18, -0.6, -0.1), (0.17, 0.19, 0.17))
    for k in range(5):  # крыло-перья
        d = Vector((s * 0.72, 0.5 + 0.12 * k, 0.72 - 0.3 * k)).normalized()
        base = Vector((s * 0.24, -0.26 + 0.05 * k, 0.04 - 0.03 * k))
        L = 0.74 - 0.08 * k
        kit.fin([(base + d * L * q + Vector((0, 0.1 * q * q, 0)), 0.055 + 0.045 * math.sin(math.pi * min(1, q * 0.9))) for q in [j / 7 for j in range(8)]], 0.036, 0 if k < 1 else 1)
for k, (z, L, dy) in enumerate(((0.52, 0.72, 0.62), (0.26, 0.86, 0.84), (0.0, 0.92, 0.92), (-0.26, 0.86, 0.84), (-0.52, 0.7, 0.62))):  # хвост-пламя
    pts = sh.spline([(0, 0.52, 0.12 * z), (0, 0.52 + dy * 0.5, z * 0.42), (0, 0.52 + dy, z + 0.12 * (1 if z >= 0 else -1) * (z != 0))], 11)
    kit.fin([(q, 0.075 + 0.06 * math.sin(math.pi * min(1, i / 10 * 0.95)) - 0.04 * i / 10) for i, q in enumerate(pts)], 0.038, 0)
for k in range(4):  # хохолок
    kit.fin([((0, -0.56 + 0.12 * k + 0.24 * q, 0.34 + (0.34 - 0.05 * k) * q), 0.07 - 0.035 * q) for q in [j / 5 for j in range(6)]], 0.036, 0)
sh.fin(kit, (0, 0.18, -0.28), (0, 0.46, -0.52), 0.11, 0.045)
body = kit.fuse("Body", tris=9600, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.54, 0.12), {s: (s * 0.82, -0.56, 0.1) for s in (-1, 1)}, (0.135, 0.155, 0.06))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.28)
    rel = z + noise(p * 4, 2) * 0.04
    color = sh.shade(color, rel, "#C81F3A", colors["Light"], (0.08, 0.34), (-0.02, -0.2))
    u, v = y * 9.5, z * 9.5 + (np.floor(y * 9.5) % 2) * 0.5
    fu, fv = np.mod(u, 1), np.mod(v, 1) - 0.5
    feather = np.hypot(fu - 0.2, fv * 1.1)
    chest = step(-0.45, -0.32, y) * step(0.5, 0.36, y) * step(0.32, 0.26, ax)
    color = mix(color, rgb("#FFB02E"), pk.glowline(feather - 0.55, 0.1) * chest * 0.8)
    height -= pk.glowline(feather - 0.55, 0.1) * chest * 0.007
    wing = step(0.28, 0.36, ax) * step(-0.36, -0.28, y)
    tail = step(0.5, 0.64, y)
    crest = step(0.4, 0.47, z) * step(-0.66, -0.58, y) * step(0.4, 0.3, y)
    low = step(-0.34, -0.42, z) * step(0.1, 0.2, y) * (1 - tail)
    fire = np.clip(wing + tail + crest + low, 0, 1)
    reach = np.maximum(np.maximum((ax - 0.25) / 0.6 * wing, (np.hypot(y - 0.5, z) - 0.1) / 0.95 * tail), np.maximum((z - 0.4) / 0.34 * crest, 0.6 * low))
    lick = np.clip(reach + 0.12 * np.sin(y * 26 + z * 19) + 0.06 * np.sin(z * 47), 0, 1)
    tone = mix(np.tile(rgb("#FF3B2A"), (len(p), 1)), rgb("#FF8A1F"), step(0.1, 0.4, lick))
    tone = mix(tone, rgb("#FFD93B"), step(0.4, 0.7, lick))
    tone = mix(tone, rgb("#FFFBD8"), step(0.78, 1.0, lick))
    color = color * (1 - fire[:, None]) + tone * fire[:, None]
    quill = pk.glowline(np.sin(np.arctan2(z, y - 0.45) * 18), 0.25) * tail
    color = mix(color, rgb("#D8261F"), quill * 0.4)
    height += fire * (0.5 + 0.5 * np.cos((y - z) * 70)) * 0.004
    eye = pk.glowline(np.hypot((y - 1.18) / 0.075, (np.abs(z) - 0.27) / 0.055), 0.7) * tail  # «глазки» на перьях
    color = mix(color, rgb("#2FC8FF"), np.clip(eye * 1.4, 0, 1))
    color = mix(color, rgb("#FFC22E"), step(-0.88, -0.94, y))
    return pk.blush(color, p, (0.27, -0.66, -0.1), 0.09, 0.8, "#FF6F8A"), height, rough


def weights(co):
    k = fishkit.smooth(0.2, 0.85, co.y) if abs(co.x) < 0.26 else 0.0
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.bones(-0.6, 0.2, 1.4), weights, paint, body)
