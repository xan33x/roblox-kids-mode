"""Yeti Crab — Ледяная впадина, Mythic. Краб-йети: мохнатые клешни-варежки, рога-льдины и пар изо рта.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/yeti_crab/build.py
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
kit = fishkit.Kit("yeti_crab", {"Main": "#EAF2FC", "Light": "#FFFFFF", "Iris": "#4FC8FF", "Horn": "#8FDCFF", "Fur": "#FFFFFF"}, OUT, 15000)
kit.blob((0, 0.04, 0.0), (0.56, 0.44, 0.36))
kit.blob((0, -0.12, 0.12), (0.46, 0.36, 0.3))
sh.cheeks(kit, 0.28, -0.36, 0.0, 0.17)
for s in (-1, 1):
    kit.tube([((s * 0.42, -0.06, 0.0), 0.15), ((s * 0.8, -0.12, 0.02), 0.14), ((s * 0.98, -0.3, 0.04), 0.16)])
    kit.blob((s * 1.02, -0.48, 0.14), (0.26, 0.25, 0.28))
    kit.tube([((s * 0.9, -0.6, 0.34), 0.13), ((s * 0.84, -0.68, 0.56), 0.09), ((s * 0.9, -0.7, 0.7), 0.04)])
    kit.tube([((s * 1.15, -0.54, 0.34), 0.12), ((s * 1.22, -0.58, 0.53), 0.085), ((s * 1.13, -0.64, 0.66), 0.038)])
    for k in range(3):
        y = 0.0 + k * 0.17
        kit.tube([((s * 0.42, y, -0.12), 0.1), ((s * (0.74 - k * 0.03), y + 0.08, 0.02), 0.085), ((s * (0.88 - k * 0.05), y + 0.14 + 0.05 * k, -0.42), 0.04)])
body = kit.fuse("Body", tris=6000, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.1, 0.18), {s: (s * 0.46, -0.86, 0.12) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.15, -0.05, 1.1), 0.019)
sh.teeth(kit, skin, [(-0.1, -0.065), (0.1, -0.065)], (0.026, 0.022, 0.05))
rnd = np.random.default_rng(3)


def tuft(at, d, L, r):
    d = Vector(d).normalized()
    drop = Vector((0, 0, -0.75 * L))
    kit.tube([(at, r), (at + d * L * 0.5 + drop * 0.35, r * 0.95), (at + d * L * 0.8 + drop, r * 0.36)], "Fur")


for s in (-1, 1):
    c = Vector((s * 1.02, -0.46, 0.1))
    for i in range(24):  # шерсть на клешнях
        h = 1 - 2 * (i + 0.5) / 24
        a = i * 2.39996
        d = Vector((math.cos(a) * math.sqrt(1 - h * h), math.sin(a) * math.sqrt(1 - h * h), h * 0.8 - 0.15))
        if d.z > 0.62:
            continue
        tuft(c + Vector((d.x * 0.22, d.y * 0.21, d.z * 0.24)), d, 0.17 + 0.05 * rnd.random(), 0.09)
for i in range(34):  # грива на спине и воротник
    a = i * 2.39996
    t = math.sqrt((i + 0.5) / 34)
    hit = skin.ray_cast(Vector((math.cos(a) * t * 0.46, 0.12 + math.sin(a) * t * 0.36, 3)), Vector((0, 0, -1)))[0]
    if hit is None or hit.y < -0.2:
        continue
    tuft(hit - Vector((0, 0, 0.03)), (hit.x * 1.6, (hit.y - 0.05) * 1.8 + 0.15, 0.75), 0.2, 0.105)
for x in (-0.2, -0.1, 0.0, 0.1, 0.2):  # борода
    at = fishkit.project(skin, Vector((x, 0, -0.17)), fishkit.FRONT, 3)
    tuft(at + Vector((0, 0.03, 0)), (x * 0.8, -0.35, -1), 0.23 - 0.4 * abs(x), 0.055)
kit.rigid(kit.fuse("Fur", tris=6200, voxel=0.0185, smooth_iterations=1, group="Fur", mat="Fur"), "Body")
horns = []
for s in (-1, 1):
    pts = sh.spline([(s * 0.26, 0.0, 0.36), (s * 0.46, 0.04, 0.54), (s * 0.5, -0.06, 0.8), (s * 0.36, -0.2, 0.94)], 9)
    kit.tube([(q, 0.09 * (1 - i / 9) ** 0.8 + 0.016) for i, q in enumerate(pts)], "Horn")
kit.rigid(kit.fuse("Horn", tris=900, voxel=0.016, smooth_iterations=2, group="Horn", mat="Horn"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    color = mix(color, rgb("#8FB8E8"), step(0.0, 0.5, noise(p * 5, 3)) * 0.5)
    color = mix(color, rgb("#5F8FD8"), step(0.0, -0.8, n[:, 2]) * 0.5)
    face = step(1.05, 0.9, np.hypot(x / 0.36, (z - 0.06) / 0.25)) * step(-0.2, -0.3, y)
    color = mix(color, rgb("#A8D4F8"), face * 0.9)
    legs = step(0.6, 0.76, ax) * step(-0.08, 0.0, y)
    color = mix(color, rgb("#5F8FD8"), legs * step(0.0, -0.36, z))
    claws = step(0.34, 0.5, z) * step(0.68, 0.76, ax)
    color = mix(color, rgb("#4FA8F0"), claws)
    rune = pk.glowline(noise(p * 4, 8), 0.035) * step(0.5, 0.6, ax) * (1 - claws)
    color = mix(color, rgb("#6FF0FF"), rune * 0.8)
    color = pk.blush(color, p, (0.34, -0.46, 0.0), 0.095, 0.9)
    strand = noise(p * np.array((18, 18, 7), np.float32), 2)
    tone = mix(np.tile(rgb("#FFFFFF"), (len(p), 1)), rgb("#B8D0F0"), step(-0.1, 0.6, strand) * 0.7)
    tone = mix(tone, rgb("#8FB0E0"), step(0.1, -0.8, n[:, 2]) * 0.6)
    sh.tint(tone, which, "Fur", color, height, rough, 0.95, (strand * 0.007).astype(np.float32))
    tone = mix(np.tile(rgb("#4F9FE8"), (len(p), 1)), rgb("#F0FFFF"), step(0.45, 0.95, z))
    tone = mix(tone, rgb("#FFFFFF"), pk.glowline(np.sin(z * 60), 0.3) * 0.4)
    sh.tint(tone, which, "Horn", color, height, rough, 0.06)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.5), sh.still, paint, body)
