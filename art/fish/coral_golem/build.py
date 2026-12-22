"""Coral Golem — Риф, Monster. Каменный великан рифа: тело-валун, кулаки, коралловый сад на плечах, руны светятся.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/coral_golem/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#5F6E8C", "Light": "#FF7F9A", "Iris": "#2FE6FF", "Pink": "#FF5F86", "Orange": "#FF9A3C", "Violet": "#A15BFF"}
kit = fishkit.Kit("coral_golem", COLORS, OUT, 15000)

for at, r in (((0, 0.05, 0.1), (0.56, 0.42, 0.5)), ((0, 0.02, 0.42), (0.62, 0.42, 0.34)), ((0, 0.05, -0.3), (0.42, 0.36, 0.28)),
              ((0, -0.16, 0.66), (0.36, 0.32, 0.3)), ((0, -0.3, 0.5), (0.3, 0.2, 0.16))):
    kit.blob(at, r)
for s in (-1, 1):
    kit.blob((s * 0.62, 0.04, 0.5), (0.28, 0.27, 0.25))
    kit.tube([((s * 0.7, 0.0, 0.42), 0.17), ((s * 0.9, -0.1, 0.1), 0.16), ((s * 0.88, -0.28, -0.14), 0.18)])
    kit.blob((s * 0.88, -0.36, -0.28), (0.27, 0.27, 0.26))
    for k in range(3):
        kit.blob((s * (0.76 + 0.12 * k), -0.58, -0.3), (0.075, 0.09, 0.12))
    kit.tube([((s * 0.24, 0.05, -0.42), 0.18), ((s * 0.28, 0.02, -0.72), 0.19)])
    kit.blob((s * 0.29, -0.06, -0.86), (0.23, 0.29, 0.13))
rnd = np.random.default_rng(4)
for _ in range(16):  # сколы и выступы камня
    d = Vector(rnd.normal(size=3)).normalized()
    if d.y < -0.4 and d.z > 0:
        continue
    kit.blob((d.x * 0.5, 0.05 + d.y * 0.36, 0.14 + d.z * 0.46), tuple(0.1 + 0.07 * rnd.random(3)))
body = kit.fuse("Body", tris=7400, voxel=0.024, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.1, 0.7), {s: (s * 0.46, -0.88, 0.05) for s in (-1, 1)}, (0.115, 0.115, 0.05))
kit.smile(skin, [(x, 0.47 + 0.7 * x * x) for x in (-0.17, -0.11, -0.05, 0, 0.05, 0.11, 0.17)], 0.02)


def branch(group, at, d, length, r, depth, seed):
    """Веточка коралла, на конце шарик."""
    rn = np.random.default_rng(seed)
    end = at + d * length
    kit.tube([(at, r), (end, r * 0.72)], group)
    if depth == 0:
        kit.ellipsoid("_" + group, end, (r * 1.05,) * 3, "Main", None, 12, 6)
        return
    for j in range(2 + (depth > 1)):
        nd = (d + Vector(rn.normal(size=3)) * 0.55 + Vector((0, 0, 0.25))).normalized()
        branch(group, end, nd, length * 0.78, r * 0.72, depth - 1, seed * 7 + j + 1)


CORAL = {
    "Pink": [((-0.6, 0.08, 0.68), (-0.35, 0.05, 1), 0.2, 0.075, 2, 3), ((0.12, 0.2, 0.86), (0.2, 0.3, 1), 0.16, 0.06, 2, 8)],
    "Orange": [((0.64, 0.08, 0.68), (0.4, 0.05, 1), 0.19, 0.075, 2, 5), ((-0.3, 0.38, 0.4), (-0.3, 0.9, 0.5), 0.15, 0.06, 1, 11)],
    "Violet": [((-0.16, 0.0, 0.92), (-0.25, 0.1, 1), 0.18, 0.065, 2, 6), ((0.3, 0.4, 0.3), (0.4, 0.9, 0.4), 0.16, 0.06, 1, 13)],
}
for name, items in CORAL.items():
    for at, d, length, r, depth, seed in items:
        branch(name, Vector(at), Vector(d).normalized(), length, r, depth, seed)
    kit.rigid(kit.fuse(name, tris=1750, voxel=0.022, smooth_iterations=3, group=name, mat=name), "Body")

BONES = {"Root": (None, (0, 0, -0.5), (0, 0, -0.2)), "Body": ("Root", (0, 0, -0.2), (0, 0, 0.8))}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.78)
    rough_noise = noise(p * 5, 1) * 0.6 + noise(p * 13, 2) * 0.4
    color = mix(color, rgb("#3C4766"), step(0.0, 0.5, rough_noise) * 0.8)
    color = mix(color, rgb("#8FA2BF"), step(-0.05, -0.5, rough_noise) * 0.6)
    height += rough_noise * 0.012
    moss = step(0.35, 0.75, n[:, 2]) * step(-0.35, 0.15, noise(p * 4, 7))
    color = mix(color, rgb("#4FBF9A"), moss * 0.9)
    height += moss * 0.006
    cell = np.abs(noise(p * 3.1, 12))
    crack = pk.glowline(cell, 0.035) * step(0.5, 0.35, np.abs(noise(p * 1.7, 5)))
    color = mix(color, rgb("#1FE0FF"), np.clip(crack * 1.2, 0, 1) * which["Body"])
    height -= crack * 0.014 * which["Body"]
    ring = np.hypot(x, z - 0.12)
    front = step(-0.2, -0.3, y)
    rune = np.maximum(pk.glowline(ring - 0.17, 0.018), pk.glowline(np.abs(x) + np.abs(z - 0.12) - 0.1, 0.018)) * front * step(0.3, 0.22, ring)
    color = mix(color, rgb("#9BFFF6"), rune)
    height -= rune * 0.012
    color = pk.blush(color, p, (0.27, -0.42, 0.56), 0.085, 0.75, "#FF7F9A")
    for name, tip in (("Pink", "#FFD0DC"), ("Orange", "#FFE6B0"), ("Violet", "#E6CCFF")):
        m = which[name]
        base = np.tile(rgb(colors[name]), (len(p), 1))
        base = mix(base, rgb(tip), np.clip(pk.freckles(p, 0.05, 2, 0.7) * 0.6 + step(0.98, 1.3, z) * 0.6, 0, 1))
        color[m], height[m], rough[m] = base[m], (pk.freckles(p, 0.05, 2, 0.7) * 0.01)[m], 0.5
    return color, height, rough


kit.finish(BONES, lambda co: {"Body": 1.0}, paint, body)
