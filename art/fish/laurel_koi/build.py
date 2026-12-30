"""Laurel Koi — Затонувший город, Uncommon. Белый карп-победитель: лавровый венок на голове, золотые ягоды и лента, плавники-шлейфы.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/laurel_koi/build.py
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
kit = fishkit.Kit("laurel_koi", {"Main": "#FFF0E4", "Light": "#FFFFFF", "Iris": "#22A85A", "Leaf": "#34C24E", "Gold": "#FFA41F"}, OUT, 5000)
sh.trunk(kit, -0.98, 0.56, 0.14, 0.27, 0.45, 0.88, 0, 0.16)
kit.blob((0, -0.68, 0.0), (0.31, 0.3, 0.3))
kit.blob((0, -0.94, -0.06), (0.15, 0.11, 0.1))
sh.cheeks(kit, 0.18, -0.78, -0.09, 0.16)
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.98, -0.1), 0.05), ((s * 0.26, -1.06, -0.2), 0.04)])
    pts = sh.spline([(s * 0.24, -0.18, -0.12), (s * 0.5, 0.02, -0.22), (s * 0.66, 0.3, -0.2)], 8)
    kit.fin([(q, 0.09 + 0.05 * math.sin(math.pi * i / 7)) for i, q in enumerate(pts)], 0.045, 2)
for k in range(7):  # парус на спине
    t = k / 6
    pts = sh.spline([(0, -0.02 + 0.34 * t, 0.22), (0, 0.1 + 0.42 * t, 0.46 - 0.04 * t), (0, 0.26 + 0.46 * t, 0.56 - 0.12 * t)], 5)
    kit.fin([(q, 0.085) for q in pts], 0.045, 0)
for z, L in ((0.5, 0.6), (0.2, 0.62), (-0.14, 0.62), (-0.46, 0.6)):  # хвост-вуаль
    pts = sh.spline([(0, 0.52, 0.15 * z), (0, 0.52 + L * 0.5, 0.7 * z), (0, 0.52 + L, z * 1.1)], 8)
    kit.fin([(q, 0.08 + 0.055 * math.sin(math.pi * min(1, i / 7))) for i, q in enumerate(pts)], 0.045, 0)
sh.fin(kit, (0, 0.14, -0.24), (0, 0.36, -0.44), 0.08, 0.08, 0.045, 0, 5)
body = kit.fuse("Body", tris=2450, voxel=0.0195, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.02), {s: (s * 0.84, -0.56, 0.02) for s in (-1, 1)}, (0.145, 0.165, 0.06))
kit.smile(skin, sh.grin(0.1, -0.15, 1.8), 0.027)

# --- Венок: две ветви от затылка ко лбу, листья остриём вперёд, ягоды, лента ---
def leaf(at, d, out, length, group):
    """Лист: плоская капля вдоль d, лицом к out."""
    turn = fishkit.basis(out, d)
    for q in range(6):
        t = q / 5
        r = 0.026 + 0.06 * math.sin(math.pi * min(1, 0.2 + 0.8 * t)) ** 0.8
        kit.blob(at + d * length * t, (r, 0.05, 0.036), turn, group)


HEAD = Vector((0, -0.6, 0.0))
for s in (-1, 1):
    branch = sh.spline([(s * 0.05, -0.2, 0.37), (s * 0.22, -0.32, 0.34), (s * 0.32, -0.52, 0.32), (s * 0.27, -0.74, 0.33), (s * 0.13, -0.88, 0.3)], 13)
    kit.tube([(q, 0.034) for q in branch], "Leaf")
    for k in range(6):
        at = branch[2 * k + 1]
        go = (branch[min(12, 2 * k + 2)] - branch[2 * k]).normalized()
        out = (at - HEAD).normalized()
        side = go.cross(out).normalized()
        for tilt in (1, -1):
            d = (go * 0.85 + side * tilt * 0.6 + out * 0.42).normalized()
            d.z = max(d.z, 0.12)  # листья не закрывают глаза
            d.normalize()
            leaf(at, d, (out - d * out.dot(d)).normalized(), 0.21, "Gold" if (k + (tilt > 0)) % 4 == 0 else "Leaf")
    for k in (3, 7, 11):
        kit.blob(branch[k] + (branch[k] - HEAD).normalized() * 0.06, (0.055, 0.055, 0.055), None, "Gold")
    ribbon = sh.spline([(s * 0.03, -0.18, 0.4), (s * 0.24, -0.04, 0.42), (s * 0.34, 0.16, 0.34), (s * 0.44, 0.36, 0.36)], 9)
    kit.fin([(q, 0.055 + 0.02 * i / 8) for i, q in enumerate(ribbon)], 0.036, 2, "Gold")
kit.blob((0, -0.19, 0.4), (0.09, 0.075, 0.075), None, "Gold")
kit.rigid(kit.fuse("Leaf", tris=1050, voxel=0.0165, smooth_iterations=1, group="Leaf", mat="Leaf"), "Body")
gold = kit.fuse("Gold", tris=750, voxel=0.0165, smooth_iterations=1, group="Gold", mat="Gold")
sh.follow(kit, gold, sh.bend(0.1, 0.85))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    d = sh.scales(y, z, 0.13)
    flank = step(-0.28, -0.2, y) * step(0.52, 0.44, y) * step(0.3, 0.25, np.abs(z)) * step(0.36, 0.3, np.abs(x))
    color = mix(color, rgb("#D9CFE6"), step(0.4, 0.54, d) * flank * 0.8)
    height -= step(0.4, 0.55, d) * flank * 0.009
    patch = np.zeros(len(p), np.float32)
    for at, r in (((0, -0.74, 0.32), (0.17, 0.17, 0.16)), ((0.2, -0.06, 0.14), (0.24, 0.2, 0.24)), ((-0.22, 0.0, 0.06), (0.2, 0.17, 0.2)), ((-0.05, 0.42, 0.1), (0.3, 0.13, 0.2))):
        patch = np.maximum(patch, pk.near(p, at, r))
    patch = step(0.4, 0.44, patch + 0.1 * noise(p * 7, 6)) * step(0.33, 0.29, z)
    color = mix(color, rgb("#FFA41F"), patch)
    veil = np.clip(step(0.58, 0.64, y) + step(0.29, 0.34, z) * step(-0.08, -0.02, y) + step(0.31, 0.37, np.abs(x)) * step(-0.24, -0.18, y) + step(-0.24, -0.3, z) * step(0.04, 0.1, y), 0, 1)
    far = np.clip((np.linalg.norm(p - np.array((0, 0.1, 0), np.float32), axis=1) - 0.4) / 0.75, 0, 1)
    tone = mix(np.tile(rgb("#FFF0E4"), (len(p), 1)), rgb("#FFA41F"), step(0.35, 0.6, far))
    tone = mix(tone, rgb("#34C24E"), step(0.74, 0.86, far))
    ray = step(0.3, 0.8, np.cos(np.arctan2(z, y + 0.2) * 34))
    tone = mix(tone, rgb("#FFFFFF"), ray * 0.45)
    height += ray * veil * 0.006
    color = color * (1 - veil[:, None]) + tone * veil[:, None]
    color = pk.blush(color, p, (0.27, -0.82, -0.09), 0.085, 0.9, "#FF7F7F")
    green = mix(np.tile(rgb("#1E9E45"), (len(p), 1)), rgb("#5FD64A"), step(0.1, 0.6, n[:, 2]))
    sh.tint(green, which, "Leaf", color, height, rough, 0.3)
    sh.tint(np.tile(rgb("#FFA41F"), (len(p), 1)), which, "Gold", color, height, rough, 0.08)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.2), sh.bend(0.1, 0.85), paint, body)
