"""Frost Shark — Ледяная впадина, Legendary. Морозная акула: кристаллы льда на спине, иней на носу.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/frost_shark/build.py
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
kit = fishkit.Kit("frost_shark", {"Main": "#6FB8EC", "Light": "#FFFFFF", "Iris": "#2FE0FF", "Ice": "#CFF4FF"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.82, 0.16, 0.33, 0.55, 0.96, 0, 0.12)
kit.blob((0, -0.96, 0.07), (0.21, 0.2, 0.14))
for s in (-1, 1):
    kit.blob((s * 0.22, -0.66, -0.1), (0.2, 0.22, 0.18))
sh.pair(kit, (0.32, -0.28, -0.16), (0.76, 0.12, -0.32), 0.16, 0.055, 0.044, 2, 9)
sh.pair(kit, (0.14, 0.38, -0.2), (0.28, 0.54, -0.28), 0.08, 0.045)
sh.fin(kit, (0, 0.8, 0.03), (0, 1.22, 0.56), 0.17, 0.06, 0.044, 0, 9)
sh.fin(kit, (0, 0.82, -0.03), (0, 1.1, -0.38), 0.14, 0.055, 0.044)
body = kit.fuse("Body", tris=6400, voxel=0.019)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.12), {s: (s * 0.82, -0.56, 0.1) for s in (-1, 1)}, (0.14, 0.155, 0.06))
arc = [(0.2 * math.cos(a), -0.12 - 0.075 * math.sin(a)) for a in [math.pi * i / 12 for i in range(13)]]
kit.smile(skin, arc, 0.018)
sh.teeth(kit, skin, [(x, -0.185 + 1.3 * x * x) for x in (-0.13, -0.045, 0.045, 0.13)], (0.024, 0.02, 0.04))


def crystal(at, d, length, r):
    """Гранёный кристалл льда: шестигранная призма с остриём."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 1, 0.3))).normalized()
    up = side.cross(d)
    verts = []
    for along, k in ((-0.1, 0.8), (0.62, 1.0)):
        for i in range(6):
            a = i / 6 * TAU
            verts.append(Vector(at) + d * length * along + (side * math.cos(a) + up * math.sin(a)) * r * k)
    verts.append(Vector(at) + d * length)
    faces = [tuple(range(6))] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(6 + i, 6 + (i + 1) % 6, 12) for i in range(6)]
    o = kit.make("_ice", verts, faces, "Ice")
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    return o


ice = []
for x, y, z, dx, dy, L, r in ((0, -0.08, 0.36, 0, 0.42, 0.62, 0.13), (0.09, 0.08, 0.34, 0.32, 0.5, 0.42, 0.095), (-0.1, 0.02, 0.34, -0.36, 0.4, 0.44, 0.1),
                              (0, 0.24, 0.31, 0.05, 0.6, 0.36, 0.085), (-0.05, -0.28, 0.38, -0.12, 0.2, 0.32, 0.08), (0.07, -0.24, 0.38, 0.22, 0.24, 0.26, 0.07),
                              (0.03, 0.46, 0.24, 0.0, 0.7, 0.24, 0.06), (0.24, -0.08, 0.27, 0.8, 0.4, 0.24, 0.06), (-0.24, 0.12, 0.25, -0.8, 0.5, 0.22, 0.055)):
    ice.append(crystal((x, y, z), (dx, dy, 1), L, r))
kit.rigid(kit.join(ice, "Ice"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    rel = z + noise(p * 3, 6) * 0.04
    color = sh.shade(color, rel, "#2F6FC0", colors["Light"], (0.05, 0.34), (-0.02, -0.12))
    frost = step(0.0, 0.4, noise(p * 6, 4) + 0.6 * step(-0.7, -1.0, y) + 0.5 * step(0.2, 0.36, z) - 0.25) * step(-0.06, 0.02, rel)
    color = mix(color, rgb("#F2FDFF"), frost * 0.8)
    rough = np.where(frost > 0.5, 0.5, rough)
    crack = pk.glowline(noise(p * 4.5, 9), 0.035) * step(-0.02, 0.05, rel) * step(-0.5, -0.35, y) * (1 - frost)
    color = mix(color, rgb("#BFF6FF"), crack * 0.9)
    height -= crack * 0.006
    tips = np.clip(step(0.55, 0.72, ax) + step(0.34, 0.5, np.abs(z)) * step(0.95, 1.08, y), 0, 1)
    color = mix(color, rgb("#EAFBFF"), tips)
    for k in range(3):
        gill = pk.glowline(y + 0.36 - k * 0.075 - z * 0.2, 0.012) * step(0.2, 0.14, np.abs(z)) * step(0.15, 0.25, ax)
        color = mix(color, rgb("#1F4F96"), gill * 0.8)
        height -= gill * 0.008
    color = pk.blush(color, p, (0.36, -0.74, -0.09), 0.1, 0.8)
    m = which["Ice"]
    tone = mix(np.tile(rgb("#6FD8FF"), (len(p), 1)), rgb("#F6FFFF"), step(0.35, 0.85, z))
    tone = mix(tone, rgb("#B8A8FF"), step(0.2, 0.8, n[:, 0]) * 0.5)
    color[m], height[m], rough[m] = tone[m], 0, 0.05
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.2), sh.bend(0.45, 0.95), paint, body)
