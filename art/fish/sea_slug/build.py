"""Sea Slug — Риф, Uncommon. Голожаберный слизень: кружевная юбка, рожки-перья и букетик жабр на спинке.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sea_slug/build.py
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
kit = fishkit.Kit("sea_slug", {"Main": "#B45BFF", "Light": "#FFF0FF", "Iris": "#FFB52E", "Gill": "#FF8F3C"}, OUT, 5000)
for k in range(13):
    t = k / 12
    r = 0.15 + 0.15 * math.sin(math.pi * min(1, t * 0.88 + 0.14))
    kit.blob((0, -0.76 + 1.5 * t, -0.06 + 0.05 * math.sin(t * 5)), (r, 0.14, r * 0.9))
kit.blob((0, -0.72, 0.04), (0.28, 0.26, 0.26))
sh.cheeks(kit, 0.16, -0.84, -0.03, 0.12)
for s in (-1, 1):  # юбка волнами
    for k in range(15):
        t = k / 14
        w = 0.24 + 0.16 * math.sin(math.pi * min(1, t * 0.9 + 0.1))
        z = -0.12 + 0.075 * math.sin(k * 1.75)
        kit.fin([((s * (w - 0.1 + 0.2 * q), -0.56 + 1.28 * t, -0.1 + (z + 0.1) * q), 0.078) for q in (0, 0.5, 1)], 0.036, 2)
body = kit.fuse("Body", tris=3300, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.68, 0.08), {s: (s * 0.68, -0.72, 0.12) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.smile(skin, sh.grin(0.1, -0.05, 1.6), 0.015)
for s in (-1, 1):  # рожки
    a, b = Vector((s * 0.12, -0.7, 0.24)), Vector((s * 0.22, -0.72, 0.56))
    kit.tube([(a, 0.05), (b, 0.06)], "Gill")
    for q in (0.45, 0.65, 0.85, 1.0):
        kit.blob(a.lerp(b, q), (0.085 - 0.02 * q, 0.085 - 0.02 * q, 0.026), None, "Gill")
for k in range(7):  # букет жабр
    a = k / 7 * TAU
    base = Vector((0, 0.4, 0.16))
    tip = base + Vector((math.cos(a) * 0.2, math.sin(a) * 0.18, 0.27))
    kit.tube([(base, 0.05), (tip, 0.05)], "Gill")
    kit.blob(tip, (0.075, 0.075, 0.075), None, "Gill")
kit.rigid(kit.fuse("Gill", tris=1000, voxel=0.0165, smooth_iterations=2, group="Gill", mat="Gill"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    ax = np.abs(x)
    color = mix(color, rgb("#5F2FD0"), step(-0.1, 0.5, noise(p * 5, 3)) * 0.6)
    lines = pk.glowline(np.sin(x * 26), 0.32) * step(-0.52, -0.42, y) * step(0.24, 0.18, ax) * step(0.0, 0.3, n[:, 2])
    color = mix(color, rgb("#FFE24A"), lines * 0.95)
    dots = pk.freckles(p, 0.1, 4, 0.6) * step(-0.46, -0.56, y)
    color = mix(color, rgb("#FFE24A"), dots * 0.9)
    w = 0.24 + 0.16 * np.sin(np.pi * np.clip((y + 0.56) / 1.28 * 0.9 + 0.1, 0, 1))
    edge = step(w + 0.0, w + 0.09, ax) * step(-0.72, -0.62, y)
    color = mix(color, rgb("#FF8FD8"), step(w - 0.12, w - 0.02, ax) * step(-0.72, -0.62, y) * 0.8)
    color = mix(color, rgb("#FFFFFF"), edge)
    color = mix(color, rgb(colors["Light"]), step(-0.4, -0.8, n[:, 2]) * step(0.3, 0.22, ax))
    color = pk.blush(color, p, (0.23, -0.9, -0.02), 0.075, 0.85)
    tone = mix(np.tile(rgb("#FF8F3C"), (len(p), 1)), rgb("#FFE86B"), step(0.36, 0.52, z))
    sh.tint(tone, which, "Gill", color, height, rough, 0.2)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.45, 0.95), sh.bend(0.5, 0.85), paint, body)
