"""Hippocampus — Затонувший город, Rare. Морской конь из мифов: лошадиная голова, копытца, грива-волна, хвост кольцом.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/hippocampus/build.py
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
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("hippocampus", {"Main": "#22C9B4", "Light": "#FFF1CF", "Iris": "#FF9A2E", "Mane": "#2456D8", "Hoof": "#FFAE22"}, OUT, 5000)
NECK = sh.spline([(0, -0.6, 0.66), (0, -0.4, 0.58), (0, -0.28, 0.36), (0, -0.26, 0.1)], 9)
TAIL = sh.spline([(0, -0.2, -0.02), (0, 0.18, -0.08), (0, 0.56, -0.24), (0, 0.92, -0.16), (0, 1.02, 0.12), (0, 0.94, 0.36), (0, 1.0, 0.54)], 20)
kit.tube([(q, 0.17 + 0.09 * (i / 8) ** 1.5) for i, q in enumerate(NECK)])
kit.tube([(q, 0.31 * (1 - i / 19) ** 0.8 + 0.07) for i, q in enumerate(TAIL)])
kit.blob((0, -0.26, 0.0), (0.3, 0.32, 0.32))  # грудь
kit.blob((0, -0.62, 0.7), (0.235, 0.27, 0.23))
kit.tube([((0, -0.72, 0.62), 0.18), ((0, -0.94, 0.5), 0.135), ((0, -1.04, 0.45), 0.145)])  # морда
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.5, 0.86), 0.075), ((s * 0.17, -0.47, 1.0), 0.06), ((s * 0.17, -0.48, 1.1), 0.025)])  # уши
    fore = 0.1 if s > 0 else 0.0  # передние ножки бегут
    kit.tube([((s * 0.17, -0.36, -0.12), 0.13), ((s * 0.2, -0.68, -0.16 + fore), 0.105), ((s * 0.2, -0.74, -0.4 + fore), 0.085)])
    kit.tube([((s * 0.2, -0.74, -0.42 + fore), 0.095), ((s * 0.2, -0.76, -0.54 + fore), 0.13)], "Hoof")
    for q in (0.55, 0.85):  # хвостовые лопасти
        kit.fin([((s * 0.34 * t, 1.0 + 0.16 * t * q, 0.52 + 0.34 * t * q), 0.11 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.045, 1)
body = kit.fuse("Body", tris=3150, voxel=0.02, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.62, 0.74), {s: (s * 0.88, -0.46, 0.08) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, sh.grin(0.09, 0.42, 1.6), 0.015)
for k, (y, z, L) in enumerate(((-0.62, 0.9, 0.2), (-0.44, 0.86, 0.32), (-0.26, 0.7, 0.38), (-0.12, 0.46, 0.36), (-0.02, 0.22, 0.28))):  # грива: гребни волн
    a = 1.35 - 0.33 * k
    d, up = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
    at = Vector((0, y, z))
    kit.tube([(at - d * 0.06, 0.12), (at + d * L * 0.55, 0.1), (at + d * L + up * 0.06, 0.075), (at + d * L * 0.86 + up * 0.17, 0.045)], "Mane")
mane = kit.fuse("Mane", tris=760, voxel=0.021, smooth_iterations=2, group="Mane", mat="Mane")
WEIGHTS = sh.bend(0.25, 0.95)
kit.rigid(mane, "Body")
kit.rigid(kit.fuse("Hoof", tris=240, voxel=0.018, smooth_iterations=2, group="Hoof", mat="Hoof"), "Body")
BACK = np.array([tuple(q) for q in list(NECK) + list(TAIL)], np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    i = np.argmin(((p[:, None] - BACK[None]) ** 2).sum(2), axis=1)
    t = np.clip((i - 9) / 19, 0, 1)
    color = mix(color, rgb("#1E7FE0"), step(0.35, 0.8, t))
    color = mix(color, rgb("#2B3FC8"), step(0.8, 1.0, t))
    d = sh.scales(y + z * 0.4, z - y * 0.3, 0.19)
    tail = step(0.12, 0.25, y)
    color = mix(color, rgb("#A8FFEE"), step(0.4, 0.26, d) * tail * 0.85)
    height -= step(0.42, 0.55, d) * tail * 0.008
    low = np.clip(step(-0.45, -0.75, n[:, 2]) + step(-0.35, -0.7, n[:, 1]) * step(0.42, 0.34, z), 0, 1) * step(0.24, 0.18, np.abs(x)) * step(0.9, 0.7, y) * step(-0.6, -0.5, y)
    color = mix(color, rgb(colors["Light"]), low * 0.95)
    color = mix(color, rgb(colors["Light"]), step(-0.84, -0.93, y) * step(0.3, 0.34, z))  # светлый нос
    color = mix(color, rgb("#7A4A3A"), pk.both(p, (0.075, -1.15, 0.5), 0.045))
    color = mix(color, rgb("#FFB0A8"), step(-0.45, -0.75, n[:, 1]) * step(0.9, 0.95, z) * step(1.08, 1.02, z))
    fluke = step(0.56, 0.66, z) * step(0.8, 0.9, y)
    color = mix(color, rgb("#9BFFE8"), fluke * step(0.12, 0.3, np.abs(x)))
    color = pk.blush(color, p, (0.2, -0.78, 0.58), 0.08, 0.85, "#FF8FA8")
    far = np.sqrt(((p[:, None] - BACK[None, :9]) ** 2).sum(2)).min(1)
    tone = mix(np.tile(rgb(colors["Mane"]), (len(p), 1)), rgb("#E2F4FF"), step(0.36, 0.42, far))
    tone = mix(tone, rgb("#4FB8FF"), pk.glowline(far - 0.31, 0.035))
    sh.tint(tone, which, "Mane", color, height, rough, 0.3)
    sh.tint(np.tile(rgb(colors["Hoof"]), (len(p), 1)), which, "Hoof", color, height, rough, 0.15)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.0), WEIGHTS, paint, body)
