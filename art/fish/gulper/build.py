"""Gulper Eel — награда за Кракена, Epic. Рот больше самого угря: пасть-мешок, глазки сверху и фонарик на хвосте.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/gulper/build.py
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
kit = fishkit.Kit("gulper", {"Main": "#35296B", "Light": "#FF6FB5", "Iris": "#FFD23F", "Glow": "#7DFFE8", "Tongue": "#FF8FB8"}, OUT, 15000)
HINGE = Vector((0, 0.04, 0.0))


def on_jaw(sign, tilt, radii, a, b):
    """Точка челюсти: a — по кругу спереди, b — от губы (0) к своду (1)."""
    b *= math.pi / 2
    y, z = -math.sin(a) * math.cos(b) * radii[1], sign * math.sin(b) * radii[2]
    c, s = math.cos(tilt), math.sin(tilt)
    return HINGE + Vector((math.cos(a) * math.cos(b) * radii[0], y * c - z * s, y * s + z * c))


UPPER, LOWER = (1, -0.6, (0.46, 0.86, 0.26)), (-1, 0.3, (0.54, 0.9, 0.62))
for jaw in (UPPER, LOWER):
    for i in range(27):
        for j in range(13):
            r = 0.078 if j else 0.092
            kit.ellipsoid("_Body", on_jaw(*jaw, math.pi * i / 26, j / 12), (r, r, r), "Main", None, 12, 7)
for s in (0, 1):  # перепонки в углах рта
    def web(u, v, s=s):
        a = u * 0.62
        a = math.pi - a if s else a
        return on_jaw(*UPPER, a, 0).lerp(on_jaw(*LOWER, a, 0), v) + Vector((0, 0.3 * u * math.sin(math.pi * v), 0))

    sh.sheet(kit, web, 8, 14, 0.055)
kit.blob((0, 0.14, 0.02), (0.36, 0.26, 0.4))
kit.blob((0, 0.1, -0.16), (0.55, 0.13, 0.5))  # задняя стенка пасти
kit.blob((0, 0.1, 0.14), (0.47, 0.13, 0.32))
for s in (-1, 1):
    kit.blob((s * 0.23, -0.38, 0.5), (0.18, 0.18, 0.18))  # глаза на макушке
    kit.fin([((s * (0.3 + 0.26 * t), 0.24 + 0.16 * t, 0.04), 0.1 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.036, 2)
AXIS = sh.curve(kit, [(0, 0.2, 0.0), (0.03, 0.62, 0.08), (0.16, 0.98, -0.08), (-0.1, 1.32, -0.06), (-0.12, 1.55, 0.22), (0.1, 1.52, 0.5)], 0.3, 0.045, 18, power=0.8)
for k in range(9):  # гребень
    at = AXIS[1 + k]
    kit.fin([(at + Vector((0, 0.03 * q, 0.2 - 0.016 * k + 0.06 * q)), 0.075 - 0.02 * q) for q in range(3)], 0.03, 0)
body = kit.fuse("Body", tris=10800, voxel=0.0225, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.23, -0.38, 0.5), (s * 0.4, -0.88, 0.2)) for s in (-1, 1)}, (0.135, 0.15, 0.055), far=0.5)
row = []
for i in range(2, 15):
    a = math.pi * i / 16
    row.append((on_jaw(*UPPER, a, 0) + Vector((0, 0.02, -0.05)), (0, 0.25, -1), 0.13 if i % 2 else 0.19))
    row.append((on_jaw(*LOWER, a, 0) + Vector((0, 0.02, 0.05)), (0, 0.2, 1), 0.1 if i % 2 else 0.15))
kit.rigid(sh.spikes(kit, row, 0.032), "Body")
kit.blob((0, -0.36, -0.36), (0.2, 0.36, 0.09), None, "Tongue")
kit.blob((0, -0.66, -0.36), (0.17, 0.14, 0.08), None, "Tongue")
kit.rigid(kit.fuse("Tongue", tris=500, voxel=0.024, smooth_iterations=3, group="Tongue", mat="Tongue"), "Body")
TIP = AXIS[-1]
kit.rigid(kit.ellipsoid("Glow", TIP + Vector((0.03, 0, 0.08)), (0.13, 0.13, 0.15), "Glow", None, 20, 12), "Tail")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    color = mix(color, rgb("#1B1440"), step(-0.1, 0.5, noise(p * 3.5, 3)) * 0.8)
    color = mix(color, rgb("#5C3FB0"), step(0.3, 0.9, n[:, 2]) * 0.5)
    dots = pk.freckles(p, 0.12, 6, 0.45)
    color = mix(color, rgb("#6BE9FF"), dots * 0.9)
    height += dots * 0.004
    line = pk.glowline(z - 0.02 - 0.05 * np.sin(y * 6), 0.022) * step(0.25, 0.4, y) * step(1.25, 1.1, y)
    color = mix(color, rgb("#7DFFE8"), line * 0.9)
    away = p - np.array((0, -0.4, 0.02), np.float32)
    inward = -(n * away).sum(1) / np.maximum(np.linalg.norm(away, axis=1), 1e-3)
    mouth = step(0.05, 0.4, inward) * step(0.16, 0.05, y) * step(0.66, 0.6, np.abs(x))
    deep = step(-0.6, 0.0, y)
    tone = mix(mix(sh.flat(p, "#FF7FBF"), rgb("#C0288F"), deep), rgb("#4A0F5C"), step(-0.12, 0.08, y))
    ribs = 0.5 + 0.5 * np.cos(np.arctan2(x, -(y - 0.1)) * 16)
    tone = mix(tone, rgb("#FFB3DA"), ribs * 0.28)
    color = color * (1 - mouth[:, None]) + tone * mouth[:, None]
    height += mouth * ribs * 0.006
    fins = step(0.42, 0.5, np.abs(x)) * step(0.2, 0.3, y) * step(0.62, 0.5, y)
    color = mix(color, rgb("#8F5BFF"), fins * 0.9)
    color = pk.blush(color, p, (0.4, -0.3, 0.36), 0.09, 0.8, "#FF5FA8")
    sh.white(which, "Teeth", color, height, "#FFF8E6")
    tone = mix(sh.flat(p, "#FF8FB8"), rgb("#E0508F"), pk.glowline(x, 0.02) * 0.7)
    sh.tint(tone, which, "Tongue", color, height, rough, 0.12)
    tone = mix(sh.flat(p, "#7DFFE8"), rgb("#FFFFFF"), step(0.2, 0.9, n[:, 2]) * 0.8)
    sh.tint(tone, which, "Glow", color, height, rough, 0.05)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.5), sh.bend(0.3, 1.2), paint, body)
