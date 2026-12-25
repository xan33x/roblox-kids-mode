"""Shipwreck Turtle — награда за Кракена, Mythic. Черепаха носит на панцире корабль, который Кракен утащил на дно.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/shipwreck_turtle/build.py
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
kit = fishkit.Kit("shipwreck_turtle", {"Main": "#2FB09A", "Light": "#FFE9C0", "Iris": "#FFA42E", "Wood": "#8F5630", "Sail": "#FFF0D0", "Glow": "#FFE27A"}, OUT, 15000)
kit.blob((0, 0.08, -0.04), (0.68, 0.78, 0.19))
kit.blob((0, 0.08, 0.08), (0.56, 0.66, 0.22))
kit.tube([((0, -0.56, 0.0), 0.2), ((0, -0.84, 0.1), 0.21)])
kit.blob((0, -1.0, 0.2), (0.31, 0.31, 0.28))
kit.blob((0, -1.2, 0.12), (0.18, 0.13, 0.12))
sh.cheeks(kit, 0.2, -1.08, 0.08, 0.15)
for s in (-1, 1):
    for a, b, r0, r1 in (((0.52, -0.4, -0.06), (1.12, 0.1, -0.3), 0.23, 0.14), ((0.44, 0.62, -0.1), (0.82, 0.98, -0.2), 0.14, 0.09)):
        kit.fin([((s * (a[0] + (b[0] - a[0]) * t), a[1] + (b[1] - a[1]) * t**1.5, a[2] + (b[2] - a[2]) * t), r0 + (r1 - r0) * t) for t in [k / 8 for k in range(9)]], 0.06, 2)
kit.tube([((0, 0.78, -0.05), 0.12), ((0, 1.02, -0.04), 0.04)])
body = kit.fuse("Body", tris=6200, voxel=0.0225, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.96, 0.24), {s: (s * 0.66, -0.74, 0.06) for s in (-1, 1)}, (0.135, 0.15, 0.055))
kit.smile(skin, sh.grin(0.11, 0.06, 1.6), 0.016)


def half(u):
    return 0.38 * max(0.0, math.sin(math.pi * (0.06 + 0.8 * u))) ** 0.75


def hull(u, v):
    """Борт лодки: u — от носа к корме, v — поперёк. В правом борту пробоина."""
    a = (v - 0.5) * math.pi
    if 0.5 < u < 0.7 and 0.72 < v < 0.9:
        return None
    lift = 0.3 * (2 * u - 0.95) ** 2
    return Vector((math.sin(a) * half(u) * (1 + 0.1 * math.sin(a) ** 2), -0.52 + 1.12 * u - 0.1 * (1 - u) * math.sin(a) ** 2, 0.52 + lift - 0.36 * math.cos(a) * (1 - 0.3 * lift)))


sh.sheet(kit, hull, 34, 26, 0.042, "Wood")
sh.sheet(kit, lambda u, v: Vector(((v - 0.5) * 1.8 * half(0.06 + 0.88 * u), -0.46 + 1.0 * u, 0.42 + 0.12 * (2 * u - 0.95) ** 2)), 26, 14, 0.036, "Wood")
kit.tube([((0, 0.0, 0.4), 0.055), ((0.05, 0.05, 1.42), 0.036)], "Wood")  # мачта и рея
kit.tube([((-0.46, 0.0, 1.12), 0.032), ((0.52, 0.05, 1.24), 0.032)], "Wood")
kit.tube([((0, 0.42, 0.46), 0.055), ((-0.07, 0.5, 0.92), 0.046)], "Wood")  # обломок второй
kit.tube([((0, -0.5, 0.78), 0.045), ((0, -0.86, 0.98), 0.026)], "Wood")  # бушприт
wood = kit.fuse("Wood", tris=4700, voxel=0.0215, smooth_iterations=1, group="Wood", mat="Wood")
kit.rigid(wood, "Body")


def sail(u, v):
    """Парус надут, нижний край в лохмотьях."""
    x = -0.4 + 0.84 * u
    end = 0.7 + 0.3 * abs((u * 5) % 1 * 2 - 1)
    if v > end:
        return None
    return Vector((x * (1 - 0.08 * v), -0.03 + 0.05 * u - 0.2 * math.sin(math.pi * v * 0.9) * math.sin(math.pi * (0.1 + 0.8 * u)), 1.12 + 0.12 * u - 0.56 * v))


sh.sheet(kit, sail, 34, 24, 0.028, "Sail")
sh.sheet(kit, lambda u, v: Vector((0.05 + 0.34 * u, 0.05 + 0.04 * math.sin(u * 7), 1.41 - 0.05 * u + (v - 0.5) * 0.17 * (1 - u))), 14, 5, 0.022, "Sail")
kit.rigid(kit.fuse("Sail", tris=1700, voxel=0.0185, smooth_iterations=1, group="Sail", mat="Sail"), "Body")
kit.rigid(kit.ellipsoid("Glow", (0, -0.86, 0.86), (0.075, 0.075, 0.095), "Glow", None, 14, 9), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    oval = np.sqrt((x / 0.68) ** 2 + ((y - 0.08) / 0.78) ** 2)
    shell = step(1.03, 0.97, oval) * step(-0.1, -0.04, z)
    cell = sh.scales(y, x, 0.27)
    tone = mix(sh.flat(p, "#1E6F7A"), rgb("#4FD0B0"), step(0.5, 0.1, cell))
    tone = mix(tone, rgb("#0F3A50"), step(0.46, 0.6, cell) * 0.85)
    tone = mix(tone, rgb("#FFB08F"), pk.freckles(p, 0.13, 3, 0.35) * 0.85)  # кораллы на панцире
    color = color * (1 - shell[:, None]) + tone * shell[:, None]
    rim = step(0.88, 0.94, oval) * step(1.08, 1.02, oval) * step(-0.2, -0.12, z)
    color = mix(color, rgb("#FFD27A"), rim * 0.9)
    height -= shell * step(0.46, 0.6, cell) * 0.01
    skin_dots = pk.freckles(p, 0.12, 6, 0.6) * step(1.02, 1.1, oval)
    color = mix(color, rgb("#1C7F80"), skin_dots * 0.8)
    color = mix(color, rgb(colors["Light"]), step(-0.25, -0.7, n[:, 2]) * 0.9)
    color = mix(color, rgb("#FFE27A"), step(0.98, 1.16, np.hypot(ax, y - 0.0)) * step(0.6, 0.7, ax) * 0.8)
    color = pk.blush(color, p, (0.29, -1.12, 0.1), 0.085, 0.9, "#FF7F8F")
    grain = noise(np.stack([x * 5, y * 2.4, z * 14], 1), 3)
    tone = mix(sh.flat(p, "#8F5630"), rgb("#5A3020"), step(-0.1, 0.6, grain) * 0.75)
    tone = mix(tone, rgb("#C98A52"), step(-0.1, -0.6, grain) * 0.6)
    plank = pk.glowline(np.mod(z * 9.5, 1) - 0.5, 0.07) * step(0.8, 0.74, z)
    tone = mix(tone, rgb("#3A1A18"), plank * 0.75)
    weed = step(0.2, 0.55, noise(p * 3.2, 9)) * step(0.62, 0.5, z)
    tone = mix(tone, rgb("#4FA85F"), weed * 0.85)
    tone = mix(tone, rgb("#F4EAD8"), pk.freckles(p, 0.075, 5, 0.3) * step(0.5, 0.4, z) * 0.9)  # ракушки
    sh.tint(tone, which, "Wood", color, height, rough, 0.6, (grain * 0.005 - plank * 0.008).astype(np.float32))
    tone = mix(sh.flat(p, "#FFF0D0"), rgb("#D8BE92"), step(0.0, 0.6, noise(p * 4, 2)) * 0.7)
    cx, cz = x - 0.02, z - 0.93  # знак Кракена на парусе
    mark = step(1.05, 0.93, np.hypot(cx / 0.13, cz / 0.12))
    for k in range(4):
        leg = -0.105 + 0.07 * k
        mark = np.maximum(mark, step(0.024, 0.016, np.abs(cx - leg * (1 - (cz + 0.05) * 1.6) - 0.014 * np.sin(cz * 45 + k))) * step(-0.24, -0.23, cz) * step(-0.02, -0.05, cz))
    mark *= step(1.2, 1.1, z)
    tone = mix(tone, rgb("#6A2FB8"), mark)
    tone = mix(tone, rgb("#FFF0D0"), mark * step(0.034, 0.026, np.hypot(np.abs(cx) - 0.05, cz + 0.01)))
    tone = mix(tone, rgb("#E8304F"), step(1.27, 1.29, z + 0.0 * x))
    sh.tint(tone, which, "Sail", color, height, rough, 0.7)
    tone = mix(sh.flat(p, "#FFC93A"), rgb("#FFFFE0"), step(0.0, -0.7, n[:, 1]) * 0.9)
    sh.tint(tone, which, "Glow", color, height, rough, 0.05)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.55, 1.1, -0.04), sh.bend(0.72, 1.0), paint, body)
