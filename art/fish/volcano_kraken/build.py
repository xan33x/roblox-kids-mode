"""Volcano Kraken — Вулканический разлом, Secret. Кракен-вулкан: голова-жерло с лавой, пепельные щупальца с горящими присосками.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/volcano_kraken/build.py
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
kit = fishkit.Kit("volcano_kraken", {"Main": "#4A2F3A", "Light": "#FFB03A", "Iris": "#FFE04A", "Brow": "#241820"}, OUT, 15000)
kit.blob((0, 0.06, 0.5), (0.6, 0.56, 0.44))
kit.blob((0, 0, 0.16), (0.5, 0.47, 0.3))
for k in range(8):  # жерло
    t = k / 7
    r = 0.56 - 0.27 * t
    kit.blob((0, 0.12, 0.62 + 0.52 * t), (r, r * 0.95, 0.1))
for i in range(9):
    a = i / 9 * TAU
    kit.blob((math.cos(a) * 0.26, 0.12 + math.sin(a) * 0.25, 1.2 + 0.02 * (i % 2)), (0.1, 0.1, 0.075 + 0.03 * (i % 3 == 0)))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.36, 0.36), (0.2, 0.19, 0.18))
ARMS = sh.tentacles(kit, 8, 0.08, 0.82, 0.62, 0.2, curl=0.4)
body = kit.fuse("Body", tris=11200, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.05, 0.6), {s: (s * 0.54, -0.84, 0.02) for s in (-1, 1)}, (0.165, 0.17, 0.07))
kit.smile(skin, sh.grin(0.17, 0.28, 0.9, 0.006), 0.02)
for s in (-1, 1):
    look = Vector((s * 0.52, -0.85, 0)).normalized()
    bits = []
    for i in range(11):
        t = i / 10 - 0.5
        q = Vector((s * (0.28 + t * 0.3), 0, 0.8 + t * 0.13))
        hit = fishkit.project(skin, q, fishkit.FRONT, 2)
        bits.append(kit.ellipsoid("_brow", hit + look * 0.025, (0.052, 0.05, 0.055 * (1 - 1.6 * t * t)), "Brow", None, 8, 5))
    kit.rigid(kit.join(bits, "Brow" + ("L" if s < 0 else "R")), "Body")


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def weights(co):
    r = math.hypot(co.x, co.y)
    k = fishkit.smooth(0.45, 1.1, r) * (1 - fishkit.smooth(0.2, 0.45, co.z)) * 0.55
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.55)
    color = mix(color, rgb("#251820"), step(-0.1, 0.5, noise(p * 3.4, 1)) * 0.85)
    r, a = np.hypot(x, y - 0.12), np.arctan2(y - 0.12, x)
    crater = step(0.23, 0.18, r) * step(1.0, 1.08, z)
    flow = np.cos(a * 4 + 0.9) * 0.5 + 0.5 + 0.12 * np.sin(z * 16)
    drip = step(0.55, 0.75, flow - (1.2 - z) * 0.62) * step(0.52, 0.66, z) * (1 - step(-0.36, -0.42, y) * step(0.86, 0.78, z))
    head = step(0.2, 0.35, z)
    k = np.maximum(np.maximum(crater, drip * (0.72 + 0.25 * np.cos(r * 40))), lava(p, 3.3, 0.05, 6) * (0.5 + 0.5 * head))
    color = heat(color, np.clip(k, 0, 1))
    height += drip * 0.018
    height -= lava(p, 3.3, 0.05, 6) * (1 - drip) * 0.01
    rough = np.where(k > 0.4, 0.16, rough)
    arms = step(0.2, 0.02, z) * step(0.36, 0.48, np.hypot(x, y))
    color, height = sh.suckers(p, n, ARMS, color, height, arms, "#B8431F", "#FFD23B", "#FFFBD0")
    color = pk.blush(color, p, (0.42, -0.5, 0.38), 0.11, 0.8, "#FF5F4A")
    for name in ("BrowL", "BrowR"):
        sh.white(which, name, color, height, colors["Brow"])
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, {"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.1), (0, 0.2, 1.1)), "Tail": ("Body", (0, 0, 0.1), (0, 0, -0.7))}, weights), paint, body)
