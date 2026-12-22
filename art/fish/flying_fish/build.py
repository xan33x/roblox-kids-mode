"""Flying Fish — Глубокая синева, Uncommon. Летучая рыба: широкие крылья-плавники с узором заката.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/flying_fish/build.py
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
kit = fishkit.Kit("flying_fish", {"Main": "#4F9BF0", "Light": "#FFFFFF", "Iris": "#8A5BFF"}, OUT, 5000)
sh.trunk(kit, -0.92, 0.74, 0.12, 0.22, 0.5, 0.92, 0, 0.12)
kit.blob((0, -0.64, 0.0), (0.27, 0.27, 0.25))
for s in (-1, 1):
    kit.blob((s * 0.16, -0.66, -0.08), (0.15, 0.17, 0.14))
    for k in range(6):  # крыло веером
        a = -0.5 + 0.27 * k
        d = Vector((s * math.cos(a), math.sin(a) * 0.95, 0.34)).normalized()
        base = Vector((s * 0.2, -0.32 + 0.045 * k, 0.05))
        kit.fin([(base + d * q * (0.86 - 0.06 * k), 0.06 + 0.055 * q) for q in [j / 7 for j in range(8)]], 0.034, 2)
sh.pair(kit, (0.12, 0.26, -0.1), (0.38, 0.46, -0.12), 0.065, 0.06)
sh.fin(kit, (0, 0.24, 0.18), (0, 0.46, 0.34), 0.09, 0.035)
for z, r in ((0.3, 1.0), (-0.4, 1.15)):
    kit.fin([((0, 0.72 + 0.32 * t * r, z * t), 0.085 - 0.02 * t) for t in [k / 6 for k in range(7)]], 0.034, 0)
body = kit.fuse("Body", tris=4100, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.07), {s: (s * 0.8, -0.58, 0.12) for s in (-1, 1)}, (0.135, 0.155, 0.06))
kit.smile(skin, sh.grin(0.1, -0.07, 1.6), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    color = sh.shade(color, z + noise(p * 4, 2) * 0.03, "#2456B8", colors["Light"], (0.03, 0.18), (-0.02, -0.12))
    wing = step(0.24, 0.32, ax) * np.maximum(step(-0.62, -0.5, y), step(0.3, 0.36, ax)) * step(0.36, 0.3, y)
    r = np.hypot(ax - 0.2, y + 0.2)
    tone = mix(np.tile(rgb("#6FC4FF"), (len(p), 1)), rgb("#B07BFF"), step(0.15, 0.5, r))
    tone = mix(tone, rgb("#FF8FB0"), step(0.45, 0.75, r))
    tone = mix(tone, rgb("#FFD36B"), step(0.72, 0.95, r))
    color = color * (1 - wing[:, None]) + tone * wing[:, None]
    a = np.arctan2(y + 0.3, ax - 0.15)
    ray = pk.glowline(np.sin(a * 11.6), 0.3) * wing
    color = mix(color, rgb("#FFFFFF"), ray * 0.6)
    height += ray * 0.007
    color = mix(color, rgb("#FFFFFF"), pk.freckles(p, 0.12, 4, 0.5) * wing * step(0.3, 0.4, r) * 0.85)
    fins = np.clip(step(0.2, 0.26, z) * step(0.2, 0.26, y) + step(0.76, 0.84, y) + step(0.15, 0.2, ax) * step(0.28, 0.34, y) * step(0.62, 0.55, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 60, "#FF9A7A", "#FFE0A8")
    return pk.blush(color, p, (0.23, -0.74, -0.07), 0.085, 0.8), height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.1), sh.bend(0.4, 0.8), paint, body)
