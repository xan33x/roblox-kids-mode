"""Soul Angler — The Underworld, Legendary. Удильщик душ: на удочке клетка, в ней сидит маленькая душа, на боках созвездия.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/soul_angler/build.py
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
kit = fishkit.Kit("soul_angler", {"Main": "#2B1E5C", "Cage": "#FFB52E", "Soul": "#5CFFE0", "Iris": "#5CFFE0"}, OUT, 15000)
kit.blob((0, -0.16, 0.0), (0.54, 0.62, 0.54))
kit.blob((0, -0.5, -0.12), (0.5, 0.4, 0.4))
kit.blob((0, -0.76, -0.28), (0.4, 0.22, 0.14))  # нижняя челюсть
kit.tube([((0, 0.36, 0.02), 0.22), ((0, 0.72, 0.02), 0.12)])
sh.fan(kit, 0.74, 0.46, 0.44, 0.11, 0.15, 0.02, 0.058, 4)
sh.pair(kit, (0.44, -0.04, -0.1), (0.94, 0.2, -0.02), 0.14, 0.17, 0.055, 1, 8)
kit.fin([((0, 0.0 + 0.5 * t, 0.52 + 0.12 * math.sin(math.pi * t)), 0.15) for t in [k / 8 for k in range(9)]], 0.055, 0)
ROD = sh.spline([(0, -0.24, 0.48), (0, -0.3, 0.84), (0, -0.62, 1.12), (0, -1.02, 1.08), (0, -1.16, 0.88)], 16)
kit.tube([(q, 0.065 - 0.025 * i / 15) for i, q in enumerate(ROD)])
body = kit.fuse("Body", tris=7000, voxel=0.0235, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.4, 0.14), {s: (s * 0.7, -0.7, 0.16) for s in (-1, 1)}, (0.14, 0.155, 0.06))
row = [((0.3 * t, -0.94 + 0.12 * t * t, -0.2), (0.1 * t, -0.25, 1), 0.17 - 0.05 * abs(t)) for t in (-1, -0.6, -0.2, 0.2, 0.6, 1)]
kit.rigid(sh.spikes(kit, row, 0.045), "Body")
C = Vector((0, -1.16, 0.62))
for z in (0.2, -0.2):
    kit.blob(C + Vector((0, 0, z)), (0.2, 0.2, 0.045), None, "Cage")
for k in range(7):
    a = k / 7 * TAU
    kit.tube([(C + Vector((math.cos(a) * 0.18, math.sin(a) * 0.18, z)), 0.026) for z in (-0.2, 0.2)], "Cage")
kit.tube([(C + Vector((0, 0, 0.22)), 0.04), (C + Vector((0, 0, 0.32)), 0.035)], "Cage")
kit.rigid(kit.fuse("Cage", tris=1900, voxel=0.0175, smooth_iterations=1, group="Cage", mat="Cage"), "Body")
kit.blob(C + Vector((0, 0, 0.01)), (0.1, 0.1, 0.12), None, "Soul")
kit.tube([(C + Vector((0, 0.02, -0.06)), 0.08), (C + Vector((0.03, 0.05, -0.15)), 0.03)], "Soul")
kit.rigid(kit.fuse("Soul", tris=350, voxel=0.021, smooth_iterations=1, group="Soul", mat="Soul"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#4A34A0"), step(0.0, 0.5, noise(p * 3, 6)))
    color = mix(color, rgb("#8E78E0"), step(-0.24, -0.42, z))
    stars = pk.freckles(p, 0.2, 11, 0.4) * step(-0.3, -0.2, y) * step(-0.24, -0.14, z) * step(0.6, 0.5, y)
    color = mix(color, rgb("#5CFFE0"), stars)
    mouth = step(-0.6, -0.68, y) * step(-0.2, -0.16, z) * step(-0.02, -0.07, z)
    color = mix(color, rgb("#120A2C"), mouth)
    fins = np.clip(step(0.8, 0.92, y) + step(0.6, 0.72, ax) + step(0.6, 0.66, z) * step(-0.1, 0.0, y), 0, 1)
    color = sh.stripes(color, height, fins, np.arctan2(z, y - 0.4) * 22 + ax * 18, "#7A3FE0", "#5CFFE0")
    rod = step(0.62, 0.7, z) * step(-0.12, -0.2, y)
    color = mix(color, rgb("#B45CFF"), rod * step(0.0, 0.6, np.cos((z - y) * 26)))
    sh.white(which, "Teeth", color, height, "#F6EBD2")
    sh.tint(sh.flat(p, colors["Cage"]), which, "Cage", color, height, rough, 0.1)
    soul = sh.flat(p, colors["Soul"])
    for q in (-1, 1):
        soul = mix(soul, rgb("#1A1050"), step(0.5, 0.65, pk.near(p, (q * 0.04, C.y - 0.1, C.z + 0.03), (0.025, 0.05, 0.035))))
    sh.tint(soul, which, "Soul", color, height, rough, 0.1)
    return pk.blush(color, p, (0.42, -0.66, -0.06), 0.085, 0.9, "#FF6FB8"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.2), sh.bend(0.35, 0.9), paint, body)
