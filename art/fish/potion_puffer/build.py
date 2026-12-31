"""Potion Puffer — The Underworld, Uncommon. Рыба-колба: внутри булькает зелёное зелье, на макушке пробка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/potion_puffer/build.py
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
from fishkit import mix, rgb, step  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("potion_puffer", {"Main": "#7CF25A", "Cork": "#B9793F", "Light": "#EFFFF0", "Iris": "#FF5FC0"}, OUT, 5000)
kit.blob((0, -0.12, -0.08), (0.6, 0.62, 0.56))
kit.tube([((0, -0.1, 0.4), 0.24), ((0, -0.1, 0.62), 0.2)])
for k in range(16):  # горлышко
    a = k / 16 * TAU
    kit.blob((math.cos(a) * 0.22, -0.1 + math.sin(a) * 0.22, 0.68), (0.08, 0.08, 0.06))
sh.cheeks(kit, 0.28, -0.56, -0.22, 0.17)
kit.tube([((0, 0.44, -0.06), 0.14), ((0, 0.7, -0.02), 0.09)])
sh.fan(kit, 0.7, 0.3, 0.3, 0.09, 0.12, 0.0, 0.055)
sh.pair(kit, (0.5, -0.12, -0.1), (0.86, 0.06, 0.02), 0.11, 0.13, 0.055, 1, 6)
sh.fin(kit, (0, 0.2, 0.42), (0, 0.44, 0.52), 0.1, 0.08, 0.05, 0, 5)
body = kit.fuse("Body", tris=3700, voxel=0.0225, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.2, 0.0), {s: (s * 0.52, -0.84, 0.05) for s in (-1, 1)}, (0.15, 0.175, 0.06))
kit.smile(skin, sh.grin(0.11, -0.25, 1.9), 0.021)
kit.blob((0, -0.1, 0.78), (0.19, 0.19, 0.12), None, "Cork")
kit.blob((0, -0.1, 0.88), (0.17, 0.17, 0.08), None, "Cork")
kit.rigid(kit.fuse("Cork", tris=400, voxel=0.024, smooth_iterations=1, group="Cork", mat="Cork"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    level = 0.12 + 0.035 * np.sin(np.arctan2(y + 0.12, x) * 5)
    color = mix(color, rgb("#24B85A"), step(-0.1, -0.55, z))
    glass = step(level, level + 0.02, z)
    color = mix(color, rgb("#DCD2FF"), glass)
    color = mix(color, rgb("#F6FFB8"), step(0.045, 0.03, np.abs(z - level)))
    bubble = pk.freckles(p, 0.2, 5, 0.6) * step(level, level - 0.06, z) * step(0.5, 0.4, y)
    color = mix(color, rgb("#D8FF7A"), bubble)
    color = mix(color, rgb("#A97BFF"), step(0.58, 0.62, z))
    fins = np.clip(step(0.62, 0.7, y) + step(0.6, 0.66, np.abs(x)) + step(0.3, 0.36, y) * step(0.36, 0.42, z), 0, 1)
    color = sh.stripes(color, height, fins, y * 18 + z * 30, "#9A4DF0", "#E3B0FF")
    shine = pk.near(p, (0.3, -0.5, 0.3), (0.05, 0.3, 0.12))
    color = mix(color, rgb("#FFFFFF"), step(0.4, 0.6, shine))
    cork = mix(sh.flat(p, colors["Cork"]), rgb("#7E4B22"), pk.freckles(p, 0.1, 2, 0.5))
    sh.tint(cork, which, "Cork", color, height, rough, 0.8)
    return pk.blush(color, p, (0.4, -0.58, -0.18), 0.1, 0.95, "#FF6FB0"), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.05), sh.bend(0.4, 0.8), paint, body)
