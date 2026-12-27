"""Obsidian Octopus — Вулканический разлом, Legendary. Обсидиановый осьминог: гранёная голова-самоцвет, внутри жар.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/obsidian_octopus/build.py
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
kit = fishkit.Kit("obsidian_octopus", {"Main": "#2A2036", "Light": "#FF9A3C", "Iris": "#FFB52E", "Glass": "#1A1424"}, OUT, 15000)
kit.blob((0, 0.04, 0.5), (0.5, 0.46, 0.42))
kit.blob((0, 0, 0.18), (0.44, 0.42, 0.26))
sh.cheeks(kit, 0.27, -0.3, 0.32, 0.16)
ARMS = sh.tentacles(kit, 7, 0.1, 0.8, 0.52, 0.18, curl=0.5, tip=0.042, sway=0.1, start=0.25)
body = kit.fuse("Body", tris=7600, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.04, 0.5), {s: (s * 0.52, -0.85, 0.02) for s in (-1, 1)}, (0.15, 0.165, 0.065))
kit.smile(skin, sh.grin(0.12, 0.25, 1.6), 0.018)
glass = []
top = Vector((0, 0.14, 0.78))


def shard(at, d, length, r, flat=0.62, turn=0.0):
    """Осколок обсидиана: широкий, с косым остриём."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0.1, 1, 0.2))).normalized()
    up = side.cross(d)
    ring = lambda along, k, tilt: [Vector(at) + d * length * (along + tilt * math.cos(i / 5 * TAU + turn)) + (side * math.cos(i / 5 * TAU + turn) + up * flat * math.sin(i / 5 * TAU + turn)) * r * k for i in range(5)]  # noqa: E731
    verts = ring(-0.12, 0.8, 0) + ring(0.42, 1.0, 0.06) + ring(0.74, 0.62, 0.12) + [Vector(at) + d * length + side * r * 0.2]
    faces = [tuple(range(5))] + [(5 * j + i, 5 * j + (i + 1) % 5, 5 * j + 5 + (i + 1) % 5, 5 * j + 5 + i) for j in range(2) for i in range(5)] + [(10 + i, 10 + (i + 1) % 5, 15) for i in range(5)]
    o = kit.make("_glass", verts, faces, "Glass")
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    glass.append(o)


shard(top, (0, 0.12, 1), 0.72, 0.24, 0.8, 0.4)
for k in range(7):
    a = k / 7 * TAU + 0.2
    if math.sin(a) < -0.85:
        continue
    d = Vector((math.cos(a) * 0.62, math.sin(a) * 0.62 + 0.1, 1))
    shard(top + Vector((math.cos(a) * 0.24, math.sin(a) * 0.22, -0.06)), d, 0.5 - 0.06 * (k % 3), 0.17, 0.7, k)
for a, pts in ARMS:  # пластины на щупальцах
    out = Vector((math.cos(a), math.sin(a), 0.9))
    for i, L, r in ((4, 0.2, 0.085), (7, 0.17, 0.07), (10, 0.13, 0.055)):
        shard(pts[i][0] + out.normalized() * pts[i][1] * 0.6, out + (pts[i + 1][0] - pts[i - 1][0]).normalized() * 0.8, L, r, 0.6, i)
kit.rigid(kit.join(glass, "Glass"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    color = mix(color, rgb("#120D1A"), step(-0.1, 0.5, noise(p * 3.6, 1)) * 0.8)
    color = mix(color, rgb("#5F3F9A"), step(0.2, 0.9, n[:, 2]) * 0.4)
    hot = pk.glowline(noise(p * 3.4, 6), 0.055)
    hot = np.maximum(hot, step(0.75, 0.86, z) * 0.9)
    color = mix(color, rgb("#D82F3F"), step(0.08, 0.35, hot))
    color = mix(color, rgb("#FF8A2E"), step(0.35, 0.7, hot))
    color = mix(color, rgb("#FFF0A0"), step(0.8, 1.0, hot))
    height -= hot * 0.009
    arms = step(0.18, 0.0, z) * step(0.34, 0.46, np.hypot(x, y))
    color, height = sh.suckers(p, n, ARMS, color, height, arms, "#7A2F4F", "#FFB03C", "#FFF6C8", 0.12)
    color = pk.blush(color, p, (0.38, -0.42, 0.34), 0.1, 0.9, "#FF5F6F")
    shine = n[:, 2] * 0.6 + n[:, 0] * 0.6
    tone = mix(np.tile(rgb("#15101F"), (len(p), 1)), rgb("#6F5AB8"), step(0.25, 0.95, shine))
    tone = mix(tone, rgb("#3F2F6F"), step(0.0, 0.3, shine) * 0.6)
    root = np.maximum(step(0.98, 0.74, z) * step(0.5, 0.4, np.hypot(x, y - 0.1)), pk.glowline(noise(p * 5, 4), 0.035) * 0.8)
    tone = mix(tone, rgb("#FF6A2E"), root * 0.85)
    sh.tint(tone, which, "Glass", color, height, rough, 0.03)
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, sh.octo_bones(), sh.octo_weights), paint, body)
