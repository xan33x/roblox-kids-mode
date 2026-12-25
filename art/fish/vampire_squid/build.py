"""Vampire Squid — награда за Кракена, Epic. Граф глубин: плащ-перепонка с алой подкладкой, стоячий воротник и клыки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/vampire_squid/build.py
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
kit = fishkit.Kit("vampire_squid", {"Main": "#4B1536", "Light": "#FF3B62", "Iris": "#45D0FF", "Gem": "#FF2F55"}, OUT, 15000)
kit.blob((0, 0.02, 0.6), (0.47, 0.45, 0.45))
kit.blob((0, 0.1, 0.92), (0.33, 0.32, 0.28))
kit.blob((0, 0.02, 0.24), (0.34, 0.32, 0.22))
sh.cheeks(kit, 0.24, -0.27, 0.44, 0.17)
for s in (-1, 1):  # ушки-крылышки
    kit.fin([((s * (0.32 + 0.36 * t), 0.14, 0.9 + 0.34 * t - 0.1 * t * t), 0.17 - 0.1 * t) for t in [k / 7 for k in range(8)]], 0.05, 1)


def cloak(u, v):
    """Плащ: восемь лучей и провисшая перепонка между ними."""
    a = u * TAU + TAU / 16
    ray = 0.5 + 0.5 * math.cos(8 * (a - TAU / 16))
    r = (0.3 + 0.64 * v**1.15) * (1 + 0.1 * (ray - 0.5) * v)
    return Vector((math.cos(a) * r, math.sin(a) * r, 0.26 - 0.92 * v**0.85 + (1 - ray) * 0.2 * v**2.2))


sh.sheet(kit, cloak, 72, 15, 0.042)
for k in range(8):
    a = (k + 0.5) / 8 * TAU
    out = Vector((math.cos(a), math.sin(a), 0))
    kit.tube([(cloak(k / 8, v), 0.075 - 0.02 * v) for v in (0.1, 0.3, 0.5, 0.7, 0.85, 1.0)])
    end = cloak(k / 8, 1.0)
    kit.tube([(end, 0.056), (end + out * 0.14 - Vector((0, 0, 0.06)), 0.045), (end + out * 0.25 + Vector((0, 0, 0.04)), 0.034), (end + out * 0.2 + Vector((0, 0, 0.13)), 0.024)])


def collar(u, v):
    a = -0.42 + u * (math.pi + 0.84)
    side = abs(math.cos(a))
    r = 0.4 + 0.24 * v
    return Vector((math.cos(a) * r * 1.02, math.sin(a) * r + 0.02, 0.24 + v * (0.34 + 0.3 * side**2)))


sh.sheet(kit, collar, 44, 9, 0.04)
body = kit.fuse("Body", tris=12400, voxel=0.0215, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.02, 0.62), {s: (s * 0.5, -0.86, 0.02) for s in (-1, 1)}, (0.16, 0.175, 0.065))
kit.smile(skin, sh.grin(0.13, 0.385, 1.2), 0.017)
kit.rigid(sh.spikes(kit, [((s * 0.075, fishkit.project(skin, Vector((s * 0.075, -1, 0.39)), fishkit.FRONT).y - 0.012, 0.395), (0, -0.1, -1), 0.1) for s in (-1, 1)], 0.026), "Body")
at = fishkit.project(skin, Vector((0, -1, 0.2)), fishkit.FRONT)
kit.rigid(kit.ellipsoid("Gem", at + Vector((0, -0.03, 0.0)), (0.075, 0.05, 0.09), "Gem", None, 12, 8), "Body")
kit.rigid(kit.ellipsoid("Setting", at + Vector((0, -0.004, 0.0)), (0.105, 0.045, 0.12), "Light", None, 14, 8), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#2A0B2E"), step(-0.1, 0.5, noise(p * 3.4, 3)) * 0.8)
    face = step(0.62, 0.3, np.hypot(x * 1.0, (z - 0.52) * 1.15)) * step(-0.05, -0.2, y) * step(0.2, 0.3, z)
    peak = step(0.02, -0.03, z - (0.86 - 0.5 * np.clip(0.17 - ax, 0, 1) + 0.35 * ax * ax))  # мысок волос
    color = mix(color, rgb("#E8A0D0"), face * peak * 0.92)
    head = step(0.7, 0.9, z)
    color = mix(color, rgb("#1D0826"), head * (1 - face * peak) * 0.8)
    r = np.hypot(x, y)
    outward = (n[:, 0] * x + n[:, 1] * y) / np.maximum(r, 1e-3)
    low = step(0.2, 0.1, z)
    lining = low * step(0.05, -0.25, outward * 0.8 + n[:, 2] * 0.6)
    neck = step(0.3, 0.36, z) * step(0.41, 0.44, r) * step(-0.24, -0.16, y) * step(0.95, 0.9, z) * step(0.5, 0.44, z - 0.2 * ax)
    lining = np.maximum(lining, neck * step(0.1, -0.2, outward))
    a = np.arctan2(y, x)
    rib = 0.5 + 0.5 * np.cos(a * 8 - math.pi)
    tone = mix(sh.flat(p, "#FF2F55"), rgb("#A80F45"), step(0.2, 0.9, r) * 0.0 + rib * 0.55)
    color = color * (1 - lining[:, None]) + tone * lining[:, None]
    seam = low * (1 - lining) * pk.glowline(np.sin(a * 4 - math.pi / 2), 0.09)
    color = mix(color, rgb("#FF4F7F"), seam * 0.7)
    stars = pk.freckles(p, 0.1, 5, 0.4) * low * (1 - lining)
    color = mix(color, rgb("#7FE8FF"), stars * 0.95)
    hem = step(0.86, 0.94, r) * low
    color = mix(color, rgb("#FFC24A"), hem * 0.9)
    ears = step(0.42, 0.5, ax) * step(0.86, 0.94, z)
    color = mix(color, rgb("#FF4F7F"), ears * step(0.0, -0.4, n[:, 1]) * 0.85)
    color = pk.blush(color, p, (0.32, -0.36, 0.45), 0.09, 0.9, "#FF5F98")
    sh.white(which, "Teeth", color, height)
    tone = mix(sh.flat(p, "#FF2F55"), rgb("#FFC0CF"), step(0.2, 0.9, n[:, 2]) * 0.8)
    sh.tint(tone, which, "Gem", color, height, rough, 0.05)
    sh.tint(mix(sh.flat(p, "#FFC93A"), rgb("#FFF3A8"), step(0.2, 0.9, n[:, 2]) * 0.7), which, "Setting", color, height, rough, 0.12)
    return color, height, rough


def weights(co):
    k = (1 - fishkit.smooth(-0.55, 0.15, co.z)) * 0.6
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.octo_bones(), weights, paint, body)
