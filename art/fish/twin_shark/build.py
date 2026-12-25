"""Twin Shark — награда за Кракена, Legendary. Акула о двух головах: ледяная всем рада, огненная всем недовольна.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/twin_shark/build.py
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
kit = fishkit.Kit("twin_shark", {"Main": "#2F9FE8", "Light": "#FFF8F0", "Iris": "#FFD23F"}, OUT, 15000)
for k in range(15):
    t = k / 14
    h = 0.1 + 0.36 * math.sin(math.pi * min(1, (t + 0.42) / 1.36)) * (1 - 0.45 * t)
    kit.blob((0, -0.1 + 0.95 * t, 0.0), (h * (1.1 - 0.35 * t), 0.17, h))
HEADS = {}
for s in (-1, 1):
    d = Vector((s * 0.13, -0.99, 0)).normalized()
    neck = sh.spline([(s * 0.1, 0.12, 0.0), (s * 0.34, -0.22, 0.02), (s * 0.46, -0.62, 0.04)], 10)
    for k, q in enumerate(neck):
        r = 0.36 - 0.006 * k
        kit.blob(q, (r * 0.92, r * 0.92, r))
    H = neck[-1]
    HEADS[s] = (H, d)
    for k in range(6):  # острый нос
        t = k / 5
        kit.blob(H + d * (0.16 + 0.42 * t) + Vector((0, 0, 0.03 + 0.05 * t)), (0.27 - 0.13 * t, 0.17, 0.23 - 0.13 * t))
    side = Vector((-d.y, d.x, 0))
    kit.blob(H + d * 0.16 - Vector((0, 0, 0.18)), (0.23, 0.22, 0.13))
    for q in (-1, 1):
        kit.blob(H + d * 0.1 + side * 0.18 * q - Vector((0, 0, 0.1)), (0.16, 0.17, 0.15))
sh.pair(kit, (0.36, 0.12, -0.16), (0.86, 0.44, -0.34), 0.17, 0.07, 0.045, 2, 9)
sh.fin(kit, (0, 0.14, 0.34), (0, 0.44, 0.78), 0.21, 0.06, 0.048, 0, 10)
sh.fin(kit, (0, 0.68, 0.16), (0, 0.8, 0.28), 0.08, 0.04, 0.034, 0, 5)
sh.fin(kit, (0, 0.84, 0.02), (0, 1.26, 0.5), 0.17, 0.075, 0.044, 0, 10)
sh.fin(kit, (0, 0.86, -0.02), (0, 1.14, -0.34), 0.15, 0.07, 0.044, 0, 8)
body = kit.fuse("Body", tris=10400, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
places = {}
for s, (H, d) in HEADS.items():
    for q in (-1, 1):
        look = fishkit.Matrix.Rotation(q * 0.92, 3, "Z") @ d
        places[(s + 1) * 2 + q + 1] = (H + Vector((0, 0, 0.08)), (look.x, look.y, 0.08))
kit.many_eyes(skin, places, (0.12, 0.135, 0.05), far=0.45)
row = []
for s, bend in ((-1, 1.6), (1, -1.3)):  # одна улыбается, другая ворчит
    cx = HEADS[s][0].x + s * 0.03
    arc = [(cx + q, -0.15 + bend * q * q) for q in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)]
    kit.smile(skin, arc, 0.017)
    for q in (-0.1, -0.035, 0.035, 0.1):
        at = fishkit.project(skin, Vector((cx + q, -1.2, -0.15 + bend * q * q)), fishkit.FRONT)
        row.append((at + Vector((0, -0.01, 0)), (0, -0.1, -1 if s < 0 else 1), 0.075))
kit.rigid(sh.spikes(kit, row, 0.026), "Body")
mouths = [o for o, _ in kit.extra_parts if o.name.startswith("Mouth")]
kit.extra_parts = [(o, b) for o, b in kit.extra_parts if o not in mouths]
kit.rigid(kit.join(mouths, "Mouth"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, "#7A4FE0", 0.16)
    wob = x + noise(p * 3, 5) * 0.12
    cold = mix(sh.flat(p, "#2F9FE8"), rgb("#1B4FB8"), step(0.05, 0.4, z))
    hot = mix(sh.flat(p, "#FF7A2E"), rgb("#D8263F"), step(0.05, 0.4, z))
    cold = mix(cold, rgb("#D6FBFF"), pk.freckles(p, 0.12, 4, 0.5) * step(-0.02, 0.1, z) * 0.95)  # снежинки
    ember = pk.glowline(noise(p * 4.2, 8), 0.07) * step(-0.02, 0.1, z)
    hot = mix(hot, rgb("#FFE04A"), ember * 0.95)
    k = step(-0.04, -0.2, wob)[:, None]
    color = color * (1 - k) + cold * k
    k = step(0.04, 0.2, wob)[:, None]
    color = color * (1 - k) + hot * k
    belly = step(-0.06, -0.17, z + noise(p * 3, 6) * 0.03) * step(1.0, 0.85, y)
    color = mix(color, rgb(colors["Light"]), belly * step(0.75, 0.6, np.where(y > 0.05, ax, 0)))
    ridge = pk.glowline(wob, 0.035) * step(0.1, 0.2, z) * step(0.0, 0.12, y)
    color = mix(color, rgb("#FFF0A8"), ridge * 0.6)
    tips = np.clip(step(0.62, 0.74, ax) * step(-0.05, 0.1, y) + step(0.62, 0.74, z) + step(1.1, 1.24, y), 0, 1)
    color = mix(color, rgb("#FFFFFF"), tips * 0.7)
    for s, (H, d) in HEADS.items():
        along = (p[:, 0] - H.x) * d.x + (p[:, 1] - H.y) * d.y
        far = np.abs((p[:, 0] - H.x) * -d.y + (p[:, 1] - H.y) * d.x)
        for j in range(3):  # жабры
            gill = pk.glowline(along + 0.3 + 0.075 * j - z * 0.15, 0.012) * step(0.15, 0.1, np.abs(z)) * step(0.2, 0.26, far) * (s * x > 0)
            color = mix(color, rgb("#1B1A50"), gill * 0.8)
            height -= gill * 0.008
        for q in (-1, 1):
            c = H + d * 0.18 + Vector((-d.y, d.x, 0)) * 0.24 * q
            color = mix(color, rgb("#FF8FB2"), pk.near(p, (c.x, c.y, -0.04), (0.08, 0.08, 0.06)) * 0.75)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.2), sh.bend(0.3, 1.0), paint, body)
