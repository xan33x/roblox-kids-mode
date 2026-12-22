"""Seal Pup — Ледяная впадина, Uncommon. Белёк: пушистый белоснежный тюленёнок, чёрный носик и бровки-точки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/seal_pup/build.py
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
kit = fishkit.Kit("seal_pup", {"Main": "#F6F9FF", "Light": "#FFFFFF", "Iris": "#3F2F4F"}, OUT, 5000)
for k in range(15):
    t = k / 14
    r = 0.3 + 0.12 * math.sin(math.pi * min(1, t * 1.25)) - 0.33 * max(0, t - 0.3) ** 1.15
    kit.blob((0, -0.32 + 1.12 * t, -0.08 + 0.05 * t), (r * 1.08, 0.15, r * 0.88))
kit.blob((0, -0.46, 0.14), (0.39, 0.37, 0.36))
for s in (-1, 1):
    kit.blob((s * 0.09, -0.8, 0.06), (0.115, 0.095, 0.09))
    kit.blob((s * 0.21, -0.68, 0.06), (0.15, 0.13, 0.13))
    sh.fin(kit, (s * 0.32, -0.16, -0.24), (s * 0.6, -0.02, -0.36), 0.12, 0.09, 0.055, 2, 6)
    sh.fin(kit, (s * 0.05, 0.78, -0.02), (s * 0.22, 1.02, 0.1), 0.1, 0.085, 0.045, 2, 6)
kit.blob((0, -0.87, 0.13), (0.065, 0.05, 0.045))
body = kit.fuse("Body", tris=4150, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.44, 0.18), {s: (s * 0.6, -0.78, 0.12) for s in (-1, 1)}, (0.14, 0.155, 0.058))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.92)
    fur = noise(p * np.array((22, 9, 22), np.float32), 1)
    color = mix(color, rgb("#D8E4F6"), step(-0.1, 0.6, fur) * 0.6)
    color = mix(color, rgb("#B8CCE8"), step(0.0, -0.8, n[:, 2]) * 0.55)
    height += fur * 0.009
    spots = pk.freckles(p, 0.15, 5, 0.45) * step(-0.05, 0.05, z) * step(-0.12, 0.0, y)
    color = mix(color, rgb("#A8BCD8"), spots * 0.6)
    pad = np.minimum(1, pk.near(p, (0.09, -0.84, 0.06), (0.1, 0.09, 0.075)) + pk.near(p, (-0.09, -0.84, 0.06), (0.1, 0.09, 0.075)))
    color = mix(color, rgb("#FFFFFF"), pad)
    dots = pk.glowline(np.hypot(np.mod(x * 24, 1) - 0.5, np.mod(z * 24, 1) - 0.5), 0.2) * step(0.45, 0.7, pad) * step(-0.84, -0.88, y)
    color = mix(color, rgb("#8F9AB0"), dots * 0.8)
    nose = pk.near(p, (0, -0.9, 0.13), (0.07, 0.06, 0.045))
    color = mix(color, rgb("#2A2436"), step(0.4, 0.55, nose))
    rough = np.where(nose > 0.5, 0.15, rough)
    mouth = pk.glowline(x, 0.01) * step(0.09, 0.075, z) * step(0.0, 0.02, z) * step(-0.84, -0.88, y)
    color = mix(color, rgb("#3A3448"), mouth)
    for s in (-1, 1):
        color = mix(color, rgb("#5F5A78"), step(0.45, 0.65, pk.near(p, (s * 0.17, -0.75, 0.42), (0.05, 0.06, 0.035))))
    color = mix(color, rgb("#C8D4E8"), np.clip(step(0.46, 0.56, np.abs(x)) + step(0.9, 1.0, y), 0, 1) * 0.8)
    return pk.blush(color, p, (0.31, -0.7, 0.06), 0.095, 0.85), height, rough


kit.finish(sh.bones(-0.4, 0.2, 1.0), sh.bend(0.2, 0.8), paint, body)
