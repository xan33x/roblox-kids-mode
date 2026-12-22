"""Electric Eel — Джунгли водорослей, Epic. Электрический угорь: молнии вдоль тела, светящиеся рожки-катушки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/electric_eel/build.py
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

COLORS = {"Main": "#24406B", "Light": "#F9FF7A", "Iris": "#FFE63B"}
kit = fishkit.Kit("electric_eel", COLORS, OUT, 15000)

N = 25
AXIS = [Vector((0.3 * math.sin(i / (N - 1) * 6.6) * min(1, i / 6), -0.78 + 1.75 * i / (N - 1), 0.0)) for i in range(N)]
RAD = [0.25 - 0.14 * (i / (N - 1)) ** 1.4 for i in range(N)]
kit.tube(list(zip(AXIS, RAD)))
head = AXIS[0]
kit.blob(head + Vector((0, -0.08, 0.02)), (0.32, 0.34, 0.27))
kit.blob(head + Vector((0, -0.3, -0.07)), (0.24, 0.16, 0.14))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.18, -0.18, -0.09)), (0.15, 0.16, 0.13))
    a = head + Vector((s * 0.15, 0.0, 0.22))
    b = a + Vector((s * 0.1, 0.02, 0.22))
    kit.tube([(a, 0.05), (b, 0.034)])
    for q in (0.35, 0.65):  # витки катушки
        kit.blob(a.lerp(b, q), (0.075, 0.075, 0.028))
    kit.blob(b + Vector((s * 0.02, 0, 0.06)), (0.09, 0.09, 0.09))
    kit.fin([(AXIS[4] + Vector((s * (0.18 + 0.24 * t), 0.12 * t, -0.06 - 0.05 * t)), 0.07 + 0.035 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.032, 2)
for i in range(5, N):  # нижний плавник-лента и зубчатый гребень
    kit.fin([(AXIS[i] - Vector((0, 0, RAD[i] * 0.7 + 0.15 * q)), 0.09 - 0.015 * q) for q in (0, 0.5, 1)], 0.03, 0)
    if i % 3 == 0:
        kit.tube([(AXIS[i] + Vector((0, -0.02, RAD[i] * 0.75)), 0.065), (AXIS[i] + Vector((0, 0.07, RAD[i] + 0.15)), 0.02)])
end = AXIS[-1]
kit.fin([(end + Vector((0, 0.24 * t, 0)), 0.1 + 0.05 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.032, 0)
body = kit.fuse("Body", tris=8800, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, -0.08, 0.06))), {s: (s * 0.8, -0.58, 0.12) for s in (-1, 1)}, (0.135, 0.15, 0.055))
kit.smile(skin, [(x, -0.1 + 0.9 * x * x) for x in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)], 0.016)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.7, 0), (0, 0.15, 0)), "Tail": ("Body", (0, 0.15, 0), (0, 1.25, 0))}


def weights(co):
    k = fishkit.smooth(0.0, 0.7, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    axis = np.array([tuple(a) for a in AXIS], np.float32)
    k = np.argmin(((p[:, None, :2] - axis[None, :, :2]) ** 2).sum(2), axis=1)
    rel = z / np.array(RAD, np.float32)[k]
    color = mix(color, rgb("#111E3D"), step(0.1, 0.8, rel))
    color = mix(color, rgb("#3FD0C8"), step(-0.3, -0.8, rel) * step(-1.25, -1.05, rel))
    ribbon = step(-1.0, -1.15, rel)
    color = mix(color, rgb("#FFC93B"), ribbon)
    color = mix(color, rgb("#FFF6A8"), ribbon * (0.5 + 0.5 * np.cos(y * 80)) * 0.7)
    zig = np.abs(np.mod(y * 4.2, 1.0) - 0.5) * 4 - 1  # молния: зигзаг вдоль бока
    body_mask = step(-0.62, -0.5, y) * (1 - ribbon)
    d = np.abs(rel - zig * 0.42 - 0.05)
    color = mix(color, rgb("#FFD21F"), pk.glowline(d, 0.32) * body_mask * 0.55)
    bolt = pk.glowline(d, 0.13) * body_mask
    color = mix(color, rgb("#FFFFC2"), np.clip(bolt * 1.3, 0, 1))
    height += bolt * 0.01
    spikes = step(1.05, 1.2, rel) * step(-0.6, -0.5, y)
    color = mix(color, rgb("#FFE84A"), spikes)
    horn = step(0.27, 0.32, z) * step(-0.6, -0.64, y)
    color = mix(color, rgb("#C9853B"), horn)
    color = mix(color, rgb("#FFFF9E"), step(0.44, 0.48, z) * step(-0.6, -0.64, y))
    color = pk.blush(color, p, (0.3, float(head.y) - 0.24, -0.08), 0.09, 0.75, "#FF7FA8")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
