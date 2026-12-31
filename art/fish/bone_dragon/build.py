"""Bone Dragon — The Underworld, Mythic. Костяной дракон: крылья из фиолетового пламени на косточках, внутри рёбер горит сердце.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/bone_dragon/build.py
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

kit = fishkit.Kit("bone_dragon", {"Main": "#F6EBD2", "Fire": "#B84DFF", "Horn": "#5A3A8C", "Iris": "#B84DFF"}, OUT, 15000)
AXIS = sh.spline([(0, -0.8, 0.52), (0, -0.52, 0.2), (0, -0.16, 0.0), (0, 0.24, 0.04), (0.08, 0.62, 0.2), (-0.08, 0.98, 0.12), (0, 1.36, 0.26)], 34)
RAD = [0.125 - 0.075 * i / 33 for i in range(34)]
kit.tube(list(zip(AXIS, RAD)))
for i in range(3, 34, 2):  # позвонки с шипами
    kit.blob(AXIS[i], (RAD[i] * 1.5, 0.05, RAD[i] * 1.5))
    kit.tube([(AXIS[i] + Vector((0, 0, RAD[i])), 0.045), (AXIS[i] + Vector((0, 0.06, RAD[i] + 0.15 - 0.003 * i)), 0.022)])
for y, r in ((-0.34, 0.27), (-0.18, 0.33), (-0.02, 0.34), (0.14, 0.3), (0.3, 0.22)):  # рёбра
    for s in (-1, 1):
        kit.tube([((s * math.sin(q) * r, y + 0.05 * q, 0.06 - (1 - math.cos(q)) * r * 0.8), 0.042) for q in [j / 9 * 2.7 for j in range(10)]])
H = Vector((0, -0.98, 0.62))
kit.blob(H, (0.32, 0.32, 0.29))
kit.blob(H + Vector((0, -0.3, -0.09)), (0.21, 0.22, 0.13))
kit.blob(H + Vector((0, -0.22, -0.26)), (0.19, 0.24, 0.07))
sh.cheeks(kit, 0.19, H.y - 0.12, H.z - 0.12, 0.13)
for s in (-1, 1):
    WING = [(s * 0.14, -0.2, 0.16), (s * 0.5, -0.26, 0.62), (s * 0.94, -0.1, 0.86)]
    kit.tube([(q, 0.06) for q in WING])
    for tip in ((s * 1.36, 0.06, 0.66), (s * 1.18, 0.36, 0.4), (s * 0.84, 0.56, 0.2)):
        kit.tube([(WING[2], 0.052), (tip, 0.032)])
    kit.tube([((s * 0.2, 0.2, -0.16), 0.06), ((s * 0.34, 0.12, -0.42), 0.05), ((s * 0.34, -0.04, -0.52), 0.06)])  # лапки
body = kit.fuse("Body", tris=8200, voxel=0.0215, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: (tuple(H + Vector((0, 0, 0.02))), (s * 0.72, -0.68, 0.14)) for s in (-1, 1)}, (0.12, 0.135, 0.054), far=0.8)
row = [(H + Vector((s * 0.1, -0.44 + 0.08 * k, -0.17)), (0, -0.05, -1), 0.1) for s in (-1, 1) for k in range(3)]
kit.rigid(sh.spikes(kit, row, 0.03), "Body")
for s in (-1, 1):
    pts = sh.spline([H + Vector((s * 0.16, 0.08, 0.22)), H + Vector((s * 0.3, 0.26, 0.44)), H + Vector((s * 0.36, 0.5, 0.52)), H + Vector((s * 0.3, 0.68, 0.66))], 11)
    kit.tube([(q, 0.085 * (1 - i / 10) ** 0.8 + 0.025) for i, q in enumerate(pts)], "Horn")
kit.rigid(kit.fuse("Horn", tris=900, voxel=0.0195, smooth_iterations=1, group="Horn", mat="Horn"), "Body")


def flame(s):
    def f(u, v):  # перепонка крыла из огня с рваным краем
        a, b = Vector((s * 0.92, -0.1, 0.84)), Vector((s * 0.2, -0.02, 0.16))
        rim = sh.spline([(s * 1.36, 0.06, 0.66), (s * 1.18, 0.36, 0.4), (s * 0.84, 0.56, 0.2), (s * 0.3, 0.4, 0.1)], 41)[round(u * 40)]
        root = a.lerp(b, u)
        return root.lerp(rim, v * (0.9 - 0.12 * abs(math.sin(u * 14))))
    return f


for s in (-1, 1):
    sh.sheet(kit, flame(s), 40, 18, 0.03, "Fire")
kit.blob((0, -0.06, -0.16), (0.13, 0.16, 0.14), None, "Fire")
fire = kit.fuse("Fire", tris=2600, voxel=0.02, smooth_iterations=1, group="Fire", mat="Fire")
kit.rigid(fire, "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    color = mix(color, rgb("#C9A978"), step(0.1, 0.5, noise(p * 5, 3)) * 0.6)
    color = mix(color, rgb("#8E5CE0"), step(0.7, 1.2, y))
    color = mix(color, rgb("#B84DFF"), step(1.24, 1.34, y))
    jaw = step(H.z - 0.17, H.z - 0.2, z) * step(-1.0, -1.08, y)
    color = mix(color, rgb("#5A3A8C"), jaw * 0.6)
    for s in (-1, 1):
        color = mix(color, rgb("#2B1248"), step(0.5, 0.7, pk.near(p, (s * 0.07, H.y - 0.5, H.z - 0.04), (0.035, 0.06, 0.035))))
    sh.white(which, "Teeth", color, height)
    horn = mix(sh.flat(p, colors["Horn"]), rgb("#B84DFF"), step(1.08, 1.24, z))
    sh.tint(horn, which, "Horn", color, height, rough, 0.4)
    f = mix(sh.flat(p, "#D07CFF"), rgb("#8A2BE8"), step(0.35, 0.95, np.hypot(np.abs(x) - 0.55, y + 0.05)))
    f = mix(f, rgb("#FFD2FF"), step(0.3, 0.1, np.abs(x)))
    sh.tint(f, which, "Fire", color, height, rough, 0.1)
    return pk.blush(color, p, (0.27, H.y - 0.16, H.z - 0.1), 0.085, 0.9, "#FF7FB8"), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.3), sh.bend(0.35, 1.1), paint, body)
