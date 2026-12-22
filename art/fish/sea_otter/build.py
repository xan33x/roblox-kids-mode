"""Sea Otter — Ледяная впадина, Rare. Калан: обнимает ракушку-сердечко, пушистые щёки и довольная улыбка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sea_otter/build.py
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
kit = fishkit.Kit("sea_otter", {"Main": "#8A5A3C", "Light": "#FFE8C8", "Iris": "#4F8F5F", "Shell": "#FF8FA8"}, OUT, 5000)
kit.blob((0, 0.06, -0.2), (0.38, 0.34, 0.5))
kit.blob((0, 0.04, 0.12), (0.34, 0.31, 0.3))
kit.blob((0, 0.0, 0.5), (0.36, 0.33, 0.31))
for s in (-1, 1):
    kit.blob((s * 0.1, -0.3, 0.42), (0.125, 0.1, 0.095))
    kit.blob((s * 0.22, -0.16, 0.42), (0.17, 0.15, 0.15))
    kit.blob((s * 0.27, 0.06, 0.74), (0.085, 0.06, 0.085))
    kit.tube([((s * 0.3, 0.0, 0.14), 0.12), ((s * 0.36, -0.24, 0.02), 0.1), ((s * 0.17, -0.4, 0.05), 0.09)])
    kit.tube([((s * 0.22, 0.0, -0.58), 0.14), ((s * 0.27, -0.16, -0.7), 0.11)])
    for k in (-1, 0, 1):
        kit.blob((s * 0.28 + 0.07 * k, -0.28, -0.7), (0.05, 0.085, 0.045))
kit.blob((0, -0.36, 0.5), (0.06, 0.05, 0.045))
kit.tube([((0, 0.26, -0.5), 0.16), ((0.04, 0.54, -0.56), 0.13), ((-0.02, 0.8, -0.46), 0.09), ((0.0, 0.96, -0.3), 0.055)])
body = kit.fuse("Body", tris=3900, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 0.56), {s: (s * 0.52, -0.84, 0.08) for s in (-1, 1)}, (0.1, 0.115, 0.05))
for i in range(5):  # ракушка-сердечко
    a = (i / 4 - 0.5) * 1.7
    kit.tube([((0, -0.45, -0.1), 0.045), ((math.sin(a) * 0.17, -0.5, -0.1 + math.cos(a) * 0.2), 0.062)], "Shell")
kit.rigid(kit.fuse("Shell", tris=380, voxel=0.0145, smooth_iterations=2, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.88)
    fur = noise(p * np.array((20, 20, 8), np.float32), 1)
    color = mix(color, rgb("#5F3A28"), step(-0.05, 0.6, fur) * 0.6)
    color = mix(color, rgb("#B07F55"), step(-0.05, -0.6, fur) * 0.45)
    height += fur * 0.008
    face = step(1.05, 0.88, np.hypot(x / 0.33, (z - 0.47) / 0.24)) * step(0.0, -0.1, y)
    chest = step(1.05, 0.85, np.hypot(x / 0.24, (z + 0.12) / 0.36)) * step(-0.05, -0.15, y)
    color = mix(color, rgb(colors["Light"]), np.maximum(face, chest * 0.9))
    nose = pk.near(p, (0, -0.4, 0.5), (0.065, 0.055, 0.045))
    color = mix(color, rgb("#2F2028"), step(0.4, 0.55, nose))
    smile = pk.glowline(z - 0.375 - 2.2 * (ax - 0.09) ** 2, 0.011) * step(0.17, 0.15, ax) * step(-0.32, -0.36, y)
    color = mix(color, rgb("#3A2430"), smile)
    dots = pk.glowline(np.hypot(np.mod(x * 26, 1) - 0.5, np.mod(z * 26, 1) - 0.5), 0.18) * step(0.07, 0.1, ax) * step(0.19, 0.16, ax) * step(0.4, 0.42, z) * step(0.48, 0.46, z) * step(-0.33, -0.37, y)
    color = mix(color, rgb("#8A5A48"), dots)
    paws = np.clip(pk.near(p, (0.17, -0.42, 0.05), 0.1) + pk.near(p, (-0.17, -0.42, 0.05), 0.1) + step(-0.64, -0.68, z), 0, 1)
    color = mix(color, rgb("#4A2F24"), step(0.35, 0.6, paws) * 0.85)
    color = pk.blush(color, p, (0.27, -0.27, 0.41), 0.085, 0.85)
    a = np.arctan2(x, z + 0.12)
    tone = mix(np.tile(rgb("#FF8FA8"), (len(p), 1)), rgb("#FFF0F2"), pk.glowline(np.sin(a * 11), 0.4) * 0.7)
    sh.tint(tone, which, "Shell", color, height, rough, 0.25)
    return color, height, rough


def weights(co):
    k = fishkit.smooth(0.3, 0.7, co.y)
    return {"Body": 1 - k, "Tail": k}


kit.finish({"Root": (None, (0, 0, -0.6), (0, 0, -0.3)), "Body": ("Root", (0, 0, -0.3), (0, 0, 0.6)), "Tail": ("Body", (0, 0.3, -0.5), (0, 1.0, -0.4))}, weights, paint, body)
