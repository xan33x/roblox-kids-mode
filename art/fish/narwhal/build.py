"""Narwhal — Ледяная впадина, Epic. Нарвал-единорог: спиральный бивень цвета северного неба, звёздная пыль.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/narwhal/build.py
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
kit = fishkit.Kit("narwhal", {"Main": "#8FB4E8", "Light": "#FFFFFF", "Iris": "#7A4FFF", "Horn": "#FFE9B8"}, OUT, 15000)
sh.trunk(kit, -0.86, 0.84, 0.18, 0.33, 0.66, 1.0, 0, 0.18)
kit.blob((0, -0.66, 0.04), (0.38, 0.32, 0.36))
kit.blob((0, -0.8, -0.12), (0.26, 0.2, 0.16))
for s in (-1, 1):
    kit.blob((s * 0.24, -0.62, -0.1), (0.19, 0.2, 0.18))
    kit.fin([((s * 0.5 * t, 0.86 + 0.24 * t - 0.16 * t * t, 0.02 + 0.08 * t), 0.14 - 0.055 * t) for t in [k / 8 for k in range(9)]], 0.046, 2)
sh.pair(kit, (0.34, -0.24, -0.16), (0.64, 0.02, -0.3), 0.14, 0.09, 0.05)
for k in range(5):
    y = 0.0 + 0.12 * k
    kit.fin([((0, y, 0.34 - 0.03 * k), 0.075), ((0, y + 0.04, 0.43 - 0.035 * k), 0.045)], 0.036, 0)
body = kit.fuse("Body", tris=6400, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.06), {s: (s * 0.84, -0.54, 0.06) for s in (-1, 1)}, (0.135, 0.15, 0.06))
kit.smile(skin, sh.grin(0.14, -0.13, 1.2), 0.017)
kit.tube([((0, -0.9, 0.22), 0.085), ((0, -1.2, 0.34), 0.06), ((0, -1.5, 0.45), 0.02)], "Horn")
for k in range(22):  # витки
    t = k / 21
    r, a = 0.082 - 0.06 * t, k * 1.15
    at = Vector((0, -0.9 - 0.56 * t, 0.22 + 0.215 * t))
    kit.blob(at + Vector((math.cos(a) * r, -math.sin(a) * r * 0.36, math.sin(a) * r * 0.93)), (0.036 - 0.018 * t,) * 3, None, "Horn")
kit.rigid(kit.fuse("Horn", tris=1500, voxel=0.0125, smooth_iterations=1, group="Horn", mat="Horn"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    rel = z + noise(p * 3, 2) * 0.05
    color = sh.shade(color, rel, "#5A78CF", colors["Light"], (0.03, 0.32), (-0.03, -0.18))
    spots = pk.freckles(p, 0.11, 7, 0.6) * step(0.04, 0.12, rel) * step(-0.62, -0.5, y)
    color = mix(color, rgb("#3E4FA8"), spots * 0.7)
    dust = pk.freckles(p, 0.07, 3, 0.35) * step(0.0, 0.1, rel)
    color = mix(color, rgb("#FFFFFF"), dust * (1 - spots) * 0.9)
    band = pk.glowline(rel - 0.02 - 0.05 * np.sin(y * 8), 0.045) * step(-0.5, -0.35, y)
    tone = mix(mix(np.tile(rgb("#6BFFD0"), (len(p), 1)), rgb("#7FC8FF"), step(-0.3, 0.2, y)), rgb("#D08CFF"), step(0.2, 0.8, y))
    color = color * (1 - 0.8 * band[:, None]) + tone * 0.8 * band[:, None]
    tips = np.clip(step(0.5, 0.64, np.abs(x)) + step(0.3, 0.46, np.abs(x)) * step(0.85, 0.95, y) + step(0.38, 0.43, z + 0.25 * y) * step(-0.08, 0.0, y), 0, 1)
    color = mix(color, rgb("#C08CFF"), tips * 0.85)
    color = pk.blush(color, p, (0.33, -0.72, -0.09), 0.09, 0.85)
    h = which["Horn"]
    t = np.clip((-0.9 - y) / 0.6, 0, 1)
    tone = mix(mix(np.tile(rgb("#FFF3C8"), (len(p), 1)), rgb("#7FFFD8"), step(0.1, 0.5, t)), rgb("#C58CFF"), step(0.5, 0.95, t))
    color[h], height[h], rough[h] = tone[h], 0, 0.1
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.1), sh.bend(0.2, 0.9), paint, body)
