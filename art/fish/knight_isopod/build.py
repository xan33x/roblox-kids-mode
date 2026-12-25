"""Knight Isopod — награда за Кракена, Rare. Глубоководная мокрица в рыцарских латах: пластины внахлёст, золотые канты, алый плюмаж.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/knight_isopod/build.py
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
kit = fishkit.Kit("knight_isopod", {"Main": "#8FA9CC", "Light": "#FFE3BE", "Iris": "#FFB52E", "Plume": "#F0384F"}, OUT, 5000)
PITCH, FIRST = 0.19, -0.34
kit.blob((0, 0.12, -0.12), (0.4, 0.82, 0.18))
for k, w in enumerate((0.52, 0.57, 0.59, 0.57, 0.52, 0.44, 0.34)):  # пластины внахлёст
    y = FIRST + PITCH * k
    kit.blob((0, y, -0.03), (w, 0.135, 0.68 * w))
    for s in (-1, 1):
        kit.blob((s * w * 0.95, y + 0.05, -0.16), (0.085, 0.12, 0.1))
kit.blob((0, -0.64, 0.02), (0.43, 0.29, 0.32))
kit.fin([((0.4 * math.sin(a), -0.62 - 0.3 * math.cos(a), 0.21), 0.075) for a in [-1.2 + 0.3 * k for k in range(9)]], 0.055, 2)  # козырёк
sh.cheeks(kit, 0.24, -0.74, -0.12, 0.15)
for s in (-1, 1):
    kit.tube([((s * 0.2, -0.8, 0.24), 0.05), ((s * 0.4, -1.06, 0.44), 0.036), ((s * 0.62, -1.08, 0.34), 0.026)])
    for k in range(4):
        y = -0.24 + 0.24 * k
        kit.tube([((s * 0.34, y, -0.18), 0.075), ((s * 0.6, y - 0.03, -0.2), 0.06), ((s * 0.66, y - 0.06, -0.46), 0.032)])
for a in (-0.62, 0, 0.62):  # хвостовые пластинки
    kit.fin([((math.sin(a) * (0.1 + 0.34 * t), 0.86 + math.cos(a) * 0.36 * t, -0.12 + 0.03 * t), 0.13 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.045, 2)
body = kit.fuse("Body", tris=3500, voxel=0.0195, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.02), {s: (s * 0.56, -0.83, 0.0) for s in (-1, 1)}, (0.135, 0.15, 0.055))
kit.smile(skin, sh.grin(0.1, -0.17, 1.8), 0.016)



def crest(u, v):
    """Плюмаж: гребень веером от лба к затылку, верхний край — перьями."""
    a = math.pi * (0.96 - 0.98 * u)
    r = 0.2 + (0.3 + 0.045 * abs(math.sin(u * math.pi * 7))) * v
    return Vector((0, -0.52 - math.cos(math.pi - a) * r * 1.1, 0.2 + math.sin(a) * r))


sh.sheet(kit, crest, 34, 7, 0.05, "Plume")
kit.rigid(kit.fuse("Plume", tris=740, voxel=0.024, smooth_iterations=1, group="Plume", mat="Plume"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = mix(color, rgb("#5470A8"), step(0.05, 0.6, noise(p * 4, 3)) * 0.6)
    color = mix(color, rgb("#DDF0FF"), step(0.5, 1.0, n[:, 2]) * 0.55)
    cell = np.mod((y - FIRST) / PITCH, 1)  # 0 — гребень пластины, 0.5 — стык
    plates = step(-0.42, -0.38, y) * step(0.94, 0.88, y) * step(-0.22, -0.16, z)
    gold = step(0.2, 0.25, cell) * step(0.43, 0.38, cell) * plates
    color = mix(color, rgb("#FFC93A"), gold)
    seam = pk.glowline(cell - 0.5, 0.07) * plates
    color = mix(color, rgb("#22305C"), seam * 0.85)
    height += gold * 0.006 - seam * 0.014
    rivet = step(0.034, 0.024, np.hypot((np.mod((y - FIRST) / PITCH + 0.5, 1) - 0.5) * PITCH, ax - 0.4)) * plates * step(0.05, 0.1, z)
    color = mix(color, rgb("#FFF0B0"), rivet)
    height += rivet * 0.012
    face = step(0.46, 0.4, np.abs(x)) * step(-0.72, -0.8, y) * step(0.17, 0.14, z)
    color = mix(color, rgb(colors["Light"]), face * step(-0.14, -0.2, z) + 0)
    color = mix(color, rgb("#2A3566"), face * step(-0.2, -0.14, z) * 0.95)
    color = mix(color, rgb("#FFC93A"), step(0.15, 0.165, z) * step(0.285, 0.27, z) * step(1.0, 1.05, np.hypot(x / 0.4, (y + 0.62) / 0.3)) * step(-0.46, -0.5, y))
    legs = step(-0.2, -0.27, z) * step(0.4, 0.5, ax) + step(0.24, 0.3, z) * step(-0.94, -0.98, y)
    color = mix(color, rgb("#F28A5A"), np.clip(legs, 0, 1) * 0.95)
    under = step(-0.35, -0.75, n[:, 2]) * step(0.42, 0.34, ax)
    color = mix(color, rgb(colors["Light"]), under * 0.85)
    tail = step(0.96, 1.02, y)
    color = mix(color, rgb("#FFC93A"), tail * step(1.2, 1.27, np.hypot(ax, y)))
    far = np.hypot((y + 0.52) / 1.1, z - 0.2)
    tone = mix(sh.flat(p, "#D81F45"), rgb("#FF8A5A"), step(0.3, 0.54, far) * 0.9)
    tone = mix(tone, rgb("#8F0F38"), pk.glowline(np.mod(np.arctan2(z - 0.2, (y + 0.52) / 1.1) / math.pi * 1.02 * 7, 1) - 0.5, 0.1) * 0.6)
    sh.tint(tone, which, "Plume", color, height, rough, 0.6)
    return pk.blush(color, p, (0.3, -0.86, -0.13), 0.07, 0.8, "#FF7F8F"), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.1), sh.bend(0.15, 0.95), paint, body)
