"""Ferryman Turtle — The Underworld, Mythic. Перевозчик душ: черепаха в плаще везёт на спине лодку, в лодке сидят две души и горит фонарь.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ferryman_turtle/build.py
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

kit = fishkit.Kit("ferryman_turtle", {"Main": "#6CB84A", "Hood": "#4A2C8C", "Boat": "#6E4324", "Soul": "#E9FFF8", "Lamp": "#FFC53A", "Iris": "#FFC21F"}, OUT, 15000)
kit.blob((0, 0.06, -0.1), (0.56, 0.68, 0.26))
kit.tube([((0, -0.5, -0.04), 0.24), ((0, -0.82, 0.14), 0.27)])
kit.blob((0, -0.9, 0.18), (0.34, 0.33, 0.32))
sh.cheeks(kit, 0.18, -1.05, 0.08, 0.15)
kit.tube([((0, 0.64, -0.1), 0.12), ((0, 0.96, -0.06), 0.05)])
for s in (-1, 1):
    kit.fin([((s * (0.42 + 0.68 * t), -0.3 + 0.5 * t * t, -0.14 - 0.1 * t), 0.2 - 0.07 * t) for t in [k / 8 for k in range(9)]], 0.075, 2)
    sh.fin(kit, (s * 0.38, 0.5, -0.14), (s * 0.7, 0.84, -0.2), 0.15, 0.11, 0.07, 2, 6)
body = kit.fuse("Body", tris=4800, voxel=0.0235, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.9, 0.2), {s: (s * 0.66, -0.75, 0.06) for s in (-1, 1)}, (0.13, 0.15, 0.056))
kit.smile(skin, sh.grin(0.1, 0.04, 2.0), 0.02)


def hood(u, v):
    """Капюшон на голове, сзади переходит в накидку."""
    a = (u - 0.5) * (4.2 - 0.3 * v)
    phi = 0.05 + 1.7 * v
    r = 0.4 * math.sin(phi)
    return Vector((math.sin(a) * r, -0.84 + math.cos(a) * r * 1.05, 0.2 + 0.4 * math.cos(phi)))


sh.sheet(kit, hood, 30, 16, 0.05, "Hood")
kit.tube([((0, -0.78, 0.6), 0.1), ((0, -0.62, 0.74), 0.05)], "Hood")
kit.rigid(kit.fuse("Hood", tris=1700, voxel=0.0225, smooth_iterations=2, group="Hood", mat="Hood"), "Body")


def hull(u, v):
    """Лодка: борта расходятся вверх, нос и корма загнуты."""
    t = u * 2 - 1
    a = (v - 0.5) * math.pi
    wide = 0.42 * (1 - abs(t) ** 2.4) + 0.02
    lift = 0.34 * abs(t) ** 3
    return Vector((math.sin(a) * wide, 0.1 + t * 0.8, 0.5 + lift - math.cos(a) * 0.32 * (1 - 0.55 * abs(t) ** 3)))


sh.sheet(kit, hull, 34, 16, 0.05, "Boat")
for y in (-0.16, 0.34):
    sh.box(kit, (0, y, 0.42), (0.38, 0.07, 0.035), None, "Boat")
kit.tube([((0, 0.86, 0.8), 0.06), ((0, 0.94, 1.06), 0.055), ((0, 0.8, 1.2), 0.045)], "Boat")
kit.rigid(kit.fuse("Boat", tris=2700, voxel=0.023, smooth_iterations=1, group="Boat", mat="Boat"), "Body")
SOULS = [Vector((0.0, -0.18, 0.62)), Vector((0.02, 0.34, 0.6))]
for q in SOULS:
    kit.blob(q, (0.17, 0.16, 0.19), None, "Soul")
    kit.tube([(q + Vector((0, 0, 0.1)), 0.12), (q + Vector((0, 0.05, 0.28)), 0.04)], "Soul")
kit.rigid(kit.fuse("Soul", tris=800, voxel=0.024, smooth_iterations=2, group="Soul", mat="Soul"), "Body")
kit.blob((0, 0.72, 1.04), (0.09, 0.09, 0.11), None, "Lamp")
kit.tube([((0, 0.76, 1.18), 0.03), ((0, 0.72, 1.12), 0.03)], "Lamp")
kit.rigid(kit.fuse("Lamp", tris=250, voxel=0.021, smooth_iterations=1, group="Lamp", mat="Lamp"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.35)
    spots = step(0.44, 0.6, sh.scales(np.abs(x), y, 0.15))
    color = mix(color, rgb("#2F7A3C"), spots * step(-0.62, -0.5, y))
    shell = step(0.6, 0.52, np.hypot(x / 0.95, (y - 0.06) / 1.15)) * step(-0.1, -0.04, z) * step(-0.6, -0.5, y)
    color = mix(color, rgb("#5B3A2E"), shell)
    color = mix(color, rgb("#E6F7C8"), step(-0.18, -0.28, z) * step(0.6, 0.5, np.abs(x)))
    hood_c = mix(sh.flat(p, colors["Hood"]), rgb("#2C1660"), step(0.0, 0.5, noise(p * 4, 3)))
    rim = step(-0.98, -1.02, y - 0.2 * np.abs(x)) + step(0.0, -0.06, z)
    hood_c = mix(hood_c, rgb("#FFB52E"), np.clip(rim, 0, 1))
    sh.tint(hood_c, which, "Hood", color, height, rough, 0.8)
    plank = step(0.75, 0.92, np.cos((z - 0.34 * np.abs((y - 0.1) / 0.8) ** 3) * 58))
    boat = mix(sh.flat(p, colors["Boat"]), rgb("#402310"), plank)
    boat = mix(boat, rgb("#FFB52E"), step(0.5, 0.53, z - 0.34 * np.abs((y - 0.1) / 0.8) ** 3) * step(0.72, 0.66, y))
    sh.tint(boat, which, "Boat", color, height, rough, 0.75)
    soul = mix(sh.flat(p, colors["Soul"]), rgb("#5CFFE0"), step(0.7, 0.86, z))
    for q in SOULS:
        for s in (-1, 1):
            soul = mix(soul, rgb("#3A1C78"), step(0.5, 0.65, pk.near(p, (q.x + s * 0.065, q.y - 0.15, q.z + 0.03), (0.032, 0.07, 0.045))))
    sh.tint(soul, which, "Soul", color, height, rough, 0.2)
    sh.tint(sh.flat(p, colors["Lamp"]), which, "Lamp", color, height, rough, 0.1)
    return pk.blush(color, p, (0.27, -1.1, 0.1), 0.085, 0.9, "#FF7FA8"), height, rough


kit.finish(sh.bones(-0.8, 0.4, 1.0, 0.0), sh.bend(0.65, 0.9), paint, body)
