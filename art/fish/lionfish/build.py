"""Lionfish — Риф, Epic. Крылатка: веера из длинных лучей, бордовые полосы, надменный взгляд.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/lionfish/build.py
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

COLORS = {"Main": "#FFF0DC", "Light": "#FFFFFF", "Iris": "#FFB52E"}
kit = fishkit.Kit("lionfish", COLORS, OUT, 15000)

NOSE, STEM = -0.9, 0.66
for k in range(18):
    t = k / 17
    h = 0.17 + 0.28 * math.sin(math.pi * min(1, (t + 0.14) / 1.02)) ** 0.85 * (1 - 0.4 * t)
    kit.blob((0, NOSE + 0.14 + t * (STEM - NOSE - 0.14), 0), (h * 0.8, 0.19, h))
for s in (-1, 1):
    kit.blob((s * 0.18, -0.6, -0.08), (0.17, 0.19, 0.16))
    for k in range(7):  # боковые веера
        a = -0.75 + k * 0.3
        d = Vector((s * 0.78, 0.52 - 0.1 * abs(k - 3) / 3, math.sin(a) * 0.95)).normalized()
        base = Vector((s * 0.24, -0.26, -0.06 + 0.03 * (k - 3)))
        kit.tube([(base, 0.05), (base + d * 0.42, 0.036), (base + d * (0.82 - 0.03 * abs(k - 3)), 0.02)])
        kit.fin([(base + d * q, 0.075) for q in (0.1, 0.18, 0.26, 0.34, 0.42)], 0.03, 0 if abs(d.x) < 0.5 else 1)
    kit.tube([((s * 0.1, -0.72, 0.24), 0.045), ((s * 0.2, -0.82, 0.48), 0.02)])  # рожки над глазами
    kit.tube([((s * 0.09, -0.84, -0.16), 0.04), ((s * 0.15, -0.92, -0.34), 0.018)])
for k in range(9):  # спинные лучи
    t = k / 8
    base = Vector((0, -0.42 + 0.8 * t, 0.36 - 0.1 * t))
    tip = base + Vector((0, 0.2 + 0.12 * t, 0.5 + 0.16 * math.sin(math.pi * min(1, t + 0.25)) - 0.22 * t))
    kit.tube([(base, 0.055), (base.lerp(tip, 0.5), 0.036), (tip, 0.018)])
    kit.fin([(base.lerp(tip, q), 0.075 - 0.03 * q) for q in (0.05, 0.2, 0.35, 0.5)], 0.028, 0)
for sz in (-1, -0.35, 0.35, 1):
    kit.fin([((0, STEM + 0.38 * t, sz * 0.22 * t), 0.075 + 0.05 * t) for t in [k / 5 for k in range(6)]], 0.032, 0)
kit.fin([((0, 0.3 + 0.2 * t, -0.24 - 0.16 * t), 0.09 - 0.03 * t) for t in [k / 4 for k in range(5)]], 0.03, 0)
body = kit.fuse("Body", tris=9000, voxel=0.0165, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.1), {s: (s * 0.8, -0.58, 0.12) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, [(x, -0.12 + 1.2 * x * x) for x in (-0.09, -0.06, -0.03, 0, 0.03, 0.06, 0.09)], 0.014)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.6, 0), (0, 0.2, 0)), "Tail": ("Body", (0, 0.2, 0), (0, 1.1, 0))}


def weights(co):
    k = fishkit.smooth(0.2, 0.7, co.y) if abs(co.x) < 0.3 and co.z < 0.45 else 0.0
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.36)
    ax = np.abs(x)
    spread = np.clip(step(0.27, 0.34, ax) + step(0.4, 0.48, z) + step(0.68, 0.74, y) + step(-0.3, -0.36, z), 0, 1)
    wave = np.sin((y + 0.05 * np.sin(z * 9)) * 30)
    wide = step(-0.1, 0.25, wave) * (1 - spread)
    thin = step(0.75, 0.92, np.sin((y + 0.05 * np.sin(z * 9)) * 30 + 3.14)) * (1 - spread)
    color = mix(color, rgb("#A3213A"), wide)
    color = mix(color, rgb("#E0607A"), thin * 0.9)
    reach = np.where(ax > 0.3, np.linalg.norm(p - np.stack([np.sign(x) * 0.24, np.full(len(p), -0.26), np.full(len(p), -0.06)], 1), axis=1), np.abs(z) + (y > 0.68) * (y - 0.4))
    bands = step(-0.1, 0.2, np.sin(reach * 38))
    color = mix(color, mix(np.tile(rgb("#FF8A5C"), (len(p), 1)), rgb("#B0263F"), bands), spread)
    color = mix(color, rgb("#FFF6E8"), spread * step(0.62, 0.8, reach) * (1 - bands) * 0.9)
    color = pk.blush(color, p, (0.26, -0.66, -0.12), 0.08, 0.8)
    return color, height, rough


kit.finish(BONES, weights, paint, body)
