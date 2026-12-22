"""Cinder Snail — Вулканический разлом, Uncommon. Улитка с вулканом вместо домика: лава стекает по склонам.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cinder_snail/build.py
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
kit = fishkit.Kit("cinder_snail", {"Main": "#C8604A", "Light": "#FFE0B8", "Iris": "#FFD23A", "Shell": "#4A363C"}, OUT, 5000)
for k in range(12):
    t = k / 11
    w = 0.15 + 0.2 * math.sin(math.pi * min(1, t * 0.9 + 0.12))
    kit.blob((0, -0.7 + 1.44 * t, -0.44 + 0.02 * math.sin(t * 5)), (w, 0.13, 0.13 + 0.05 * math.sin(math.pi * t)))
kit.tube([((0, -0.5, -0.36), 0.23), ((0, -0.68, -0.12), 0.22)])
kit.blob((0, -0.74, 0.02), (0.29, 0.27, 0.25))
sh.cheeks(kit, 0.16, -0.86, -0.05, 0.13)
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.72, 0.18), 0.065), ((s * 0.2, -0.76, 0.4), 0.055)])
    kit.blob((s * 0.21, -0.78, 0.5), (0.145, 0.135, 0.145))
body = kit.fuse("Body", tris=2500, voxel=0.0195, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.45, 0.5), {s: (s * 0.46, -0.88, 0.02) for s in (-1, 1)}, (0.105, 0.12, 0.047))
kit.smile(skin, sh.grin(0.12, -0.07, 1.5), 0.016)
VC = Vector((0, 0.16, -0.3))
for k in range(9):  # конус вулкана с витками
    t = k / 8
    r = 0.5 - 0.31 * t**0.85
    kit.blob(VC + Vector((0, 0.03 * t, 0.84 * t)), (r, r, 0.105), None, "Shell")
    a = t * TAU * 1.6
    kit.blob(VC + Vector((math.cos(a) * r * 0.82, math.sin(a) * r * 0.82, 0.84 * t)), (0.13, 0.13, 0.1), None, "Shell")
for k in range(8):
    a = k / 8 * TAU
    kit.blob(VC + Vector((math.cos(a) * 0.17, 0.03 + math.sin(a) * 0.17, 0.9)), (0.085, 0.085, 0.06 + 0.025 * (k % 2)), None, "Shell")
kit.rigid(kit.fuse("Shell", tris=1700, voxel=0.0235, smooth_iterations=2, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    color = mix(color, rgb("#8F3A34"), step(-0.05, 0.5, noise(p * 5, 3)) * 0.6)
    color = mix(color, rgb(colors["Light"]), step(-0.47, -0.54, z))
    dots = pk.freckles(p, 0.09, 5, 0.55) * step(-0.42, -0.36, z)
    color = mix(color, rgb("#FFB84A"), dots * 0.9)
    color = pk.blush(color, p, (0.22, -0.92, -0.03), 0.08, 0.85, "#FF6F6F")
    q = p - np.array(tuple(VC), np.float32)
    a, r = np.arctan2(q[:, 1] - 0.03, q[:, 0]), np.hypot(q[:, 0], q[:, 1] - 0.03)
    t = q[:, 2] / 0.9
    tone = mix(np.tile(rgb("#4A363C"), (len(p), 1)), rgb("#2A1F26"), step(-0.1, 0.5, noise(p * 7, 4)) * 0.8)
    flow = 0.5 + 0.5 * np.cos(a * 5 + 1.1 + 0.8 * np.sin(z * 9))
    hot = np.maximum(step(0.55, 0.8, flow - (1 - t) * 0.62) * step(0.1, 0.3, t), step(0.15, 0.11, r) * step(0.9, 0.96, t))
    hot = np.maximum(hot, pk.glowline(noise(p * 4.5, 9), 0.05) * 0.75)
    tone = mix(tone, rgb("#E03A1F"), step(0.08, 0.35, hot))
    tone = mix(tone, rgb("#FF9A2E"), step(0.35, 0.7, hot))
    tone = mix(tone, rgb("#FFF08A"), step(0.8, 1.0, hot))
    sh.tint(tone, which, "Shell", color, height, rough, 0.55, (hot * 0.012).astype(np.float32))
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.4, 0.9, -0.4), sh.bend(0.45, 0.8), paint, body)
