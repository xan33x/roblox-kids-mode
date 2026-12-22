"""Beluga — Ледяная впадина, Rare. Белуха-певунья: круглый лоб-дыня, перламутровая кожа и пузырьки-колечки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/beluga/build.py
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
kit = fishkit.Kit("beluga", {"Main": "#EAF2FF", "Light": "#FFFFFF", "Iris": "#3F6FD0", "Ring": "#8FE8FF"}, OUT, 5000)
for k in range(18):
    t = k / 17
    r = 0.24 + 0.12 * math.sin(math.pi * min(1, t * 1.2 + 0.05)) - 0.22 * max(0, t - 0.4) ** 1.1
    kit.blob((0, -0.5 + 1.42 * t, -0.02 + 0.02 * t), (r * 1.02, 0.15, r))
kit.blob((0, -0.56, 0.12), (0.33, 0.34, 0.33))
kit.blob((0, -0.72, 0.2), (0.25, 0.22, 0.23))
kit.blob((0, -0.82, -0.06), (0.17, 0.13, 0.1))
sh.cheeks(kit, 0.22, -0.68, -0.05, 0.15)
sh.pair(kit, (0.28, -0.14, -0.16), (0.52, 0.06, -0.26), 0.12, 0.09, 0.046, 2, 6)
for s in (-1, 1):
    kit.fin([((s * 0.42 * t, 0.92 + 0.2 * t - 0.1 * t * t, 0.02), 0.125 - 0.045 * t) for t in [k / 7 for k in range(8)]], 0.044, 2)
body = kit.fuse("Body", tris=3500, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.05), {s: (s * 0.84, -0.54, 0.02) for s in (-1, 1)}, (0.105, 0.12, 0.05))
kit.smile(skin, sh.grin(0.15, -0.05, 1.7), 0.016)
for (y, z, r, w) in ((-1.1, 0.12, 0.12, 0.03), (-1.3, 0.26, 0.085, 0.026)):  # пузырьки-кольца
    kit.tube([((math.cos(a) * r, y - 0.2 * math.sin(a) * r, z + math.sin(a) * r), w) for a in [k / 16 * TAU for k in range(17)]], "Ring")
kit.rigid(kit.fuse("Ring", tris=620, voxel=0.0125, smooth_iterations=2, group="Ring", mat="Ring"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    sheen = 0.5 + 0.5 * np.sin(y * 4 + z * 6 + noise(p * 2.5, 3) * 2)
    color = mix(color, rgb("#CFE0FF"), sheen * 0.6)
    color = mix(color, rgb("#F4DDFF"), step(0.4, 1.0, 0.5 + 0.5 * np.sin(y * 5 - z * 7 + 2)) * 0.5)
    color = mix(color, rgb("#FFFFFF"), step(-0.12, -0.24, z))
    fold = pk.glowline(np.mod((y + 0.3) * 7 + 0.4 * np.sin(z * 8), 1) - 0.5, 0.06) * step(-0.4, -0.34, y) * step(-0.05, -0.12, y)
    color = mix(color, rgb("#A8BCE0"), fold * 0.6)
    height -= fold * 0.01
    ridge = pk.glowline(x, 0.03) * step(0.26, 0.3, z + 0.12 * y) * step(0.0, 0.1, y) * step(0.7, 0.55, y)
    color = mix(color, rgb("#9FB4E0"), ridge * 0.7)
    tips = np.clip(step(0.4, 0.54, np.abs(x)) * step(0.3, 0.2, y) + step(0.2, 0.4, np.abs(x)) * step(0.94, 1.0, y), 0, 1)
    color = mix(color, rgb("#A8C0F0"), tips * 0.75)
    color = pk.blush(color, p, (0.3, -0.76, -0.03), 0.09, 0.85)
    sh.white(which, "Ring", color, height, "#A8F0FF")
    rough[which["Ring"]] = 0.03
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.25, 1.1), sh.bend(0.25, 0.85), paint, body)
