"""Fire Angler — Вулканический разлом, Epic. Огненный удильщик: фонарик-пламя, пасть с зубками, угольки на боках.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/fire_angler/build.py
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
kit = fishkit.Kit("fire_angler", {"Main": "#7A2B2F", "Light": "#FFB86B", "Iris": "#FFE04A", "Flame": "#FFC02E"}, OUT, 15000)
kit.blob((0, 0, 0.02), (0.56, 0.64, 0.56))
kit.blob((0, -0.32, -0.16), (0.52, 0.44, 0.34))
kit.blob((0, -0.62, -0.3), (0.4, 0.2, 0.12))
kit.blob((0, -0.5, 0.1), (0.4, 0.3, 0.3))
kit.blob((0, 0.52, 0.02), (0.26, 0.34, 0.3))
for s in (-1, 1):
    kit.blob((s * 0.34, -0.38, -0.14), (0.22, 0.24, 0.2))
    for dz in (0.12, 0, -0.12):
        sh.fin(kit, (s * 0.48, 0.02, -0.12), (s * 0.82, 0.22, -0.14 + 1.3 * dz), 0.08, 0.06, 0.038, 2, 6)
for z in (1, 0, -1):
    kit.fin([((0, 0.78 + 0.36 * t, 0.02 + z * 0.22 * t), 0.12 + 0.03 * t) for t in [k / 6 for k in range(7)]], 0.04, 0)
for k in range(5):
    y = 0.0 + 0.13 * k
    kit.tube([((0, y, 0.52 - 0.06 * k), 0.085), ((0, y + 0.1, 0.76 - 0.075 * k), 0.026)])
STALK = sh.spline([(0, -0.22, 0.5), (0, -0.34, 0.84), (0, -0.6, 1.0), (0, -0.84, 0.88)], 9)
kit.tube([(q, 0.06 - 0.002 * i) for i, q in enumerate(STALK)])
body = kit.fuse("Body", tris=7600, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.34, 0.2), {s: (s * 0.74, -0.66, 0.16) for s in (-1, 1)}, (0.15, 0.165, 0.065))
kit.smile(skin, [(0.33 * k / 6, -0.17 + 0.75 * (0.33 * k / 6) ** 2) for k in range(-6, 7)], 0.022)
sh.teeth(kit, skin, [(x, -0.13 + 0.75 * x * x) for x in (-0.27, -0.18, -0.09, 0.0, 0.09, 0.18, 0.27)], (0.03, 0.026, 0.065))
tip = STALK[-1] + Vector((0, -0.05, 0.0))
for r, dz in ((0.13, 0.0), (0.115, 0.08), (0.085, 0.17), (0.055, 0.25), (0.028, 0.32)):
    kit.blob(tip + Vector((0.02 * math.sin(dz * 20), 0.03 * math.sin(dz * 12), dz)), (r, r, r * 1.1), None, "Flame")
for a in range(4):
    q = Vector((math.cos(a * TAU / 4 + 0.6) * 0.085, math.sin(a * TAU / 4 + 0.6) * 0.085, 0.03))
    kit.tube([(tip + q, 0.05), (tip + q * 1.5 + Vector((0, 0, 0.14)), 0.016)], "Flame")
kit.rigid(kit.fuse("Flame", tris=900, voxel=0.016, smooth_iterations=2, group="Flame", mat="Flame"), "Body")


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.42)
    color = mix(color, rgb("#3A1626"), step(-0.1, 0.55, z + noise(p * 3, 4) * 0.16) * 0.9)
    color = mix(color, rgb("#D8563A"), step(-0.12, -0.38, z) * 0.85)
    ember = pk.freckles(p, 0.14, 5, 0.6) * step(-0.25, -0.1, y) * step(-0.3, -0.15, z)
    color = heat(color, ember * 0.95)
    height += ember * 0.012
    k = lava(p, 3.4, 0.045, 11) * step(-0.05, 0.12, y) * step(0.8, 0.7, y) * (1 - ember)
    color = heat(color, k)
    height -= k * 0.008
    fins = np.clip(step(0.52, 0.6, ax) + step(0.84, 0.94, y) + step(0.55, 0.64, z + 0.55 * np.clip(y, 0, 1)) * step(0.0, 0.05, y), 0, 1)
    color = sh.stripes(color, height, fins, (y * 0.7 + z) * 55, "#FF6A1F", "#FFE07A")
    stalk = step(0.6, 0.68, z) * step(-0.18, -0.24, y)
    color = mix(color, rgb("#B8432F"), stalk * (0.5 + 0.5 * np.cos((z - y) * 60)))
    color = pk.blush(color, p, (0.44, -0.56, -0.1), 0.1, 0.75, "#FF6F5A")
    f = which["Flame"]
    t = (z - tip.z) / 0.3
    tone = mix(mix(np.tile(rgb("#FFFBD0"), (len(p), 1)), rgb("#FFC22E"), step(0.0, 0.4, t)), rgb("#FF5A1F"), step(0.45, 1.0, t))
    color[f], height[f], rough[f] = tone[f], 0, 0.1
    sh.white(which, "Teeth", color, height, "#FFF8E8")
    return color, height, rough


kit.finish(sh.bones(-0.4, 0.3, 1.2), sh.bend(0.35, 0.85), paint, body)
