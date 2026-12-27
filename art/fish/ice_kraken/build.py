"""Ice Kraken — Ледяная впадина, Mythic. Ледяной кракен: корона сосулек, прозрачно-голубые щупальца, морозный румянец.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ice_kraken/build.py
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
kit = fishkit.Kit("ice_kraken", {"Main": "#5FB8F0", "Light": "#F2FCFF", "Iris": "#7F5BFF", "Ice": "#D8F6FF", "Brow": "#2F6FB8"}, OUT, 15000)
kit.blob((0, 0.08, 0.58), (0.6, 0.58, 0.52))
kit.blob((0, 0.16, 0.86), (0.48, 0.47, 0.36))
kit.blob((0, 0, 0.18), (0.48, 0.46, 0.3))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.36, 0.38), (0.2, 0.18, 0.18))
ARMS = sh.tentacles(kit, 8, 0.1, 0.8, 0.62, 0.19, curl=0.42)
body = kit.fuse("Body", tris=9600, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.05, 0.6), {s: (s * 0.52, -0.85, 0.02) for s in (-1, 1)}, (0.165, 0.175, 0.07))
kit.smile(skin, sh.grin(0.13, 0.3, 1.5), 0.019)


def crystal(at, d, length, r):
    d = Vector(d).normalized()
    side = d.cross(Vector((0.2, 1, 0.1))).normalized()
    up = side.cross(d)
    verts = []
    for along, k in ((-0.12, 0.8), (0.55, 1.0)):
        for i in range(6):
            a = i / 6 * TAU
            verts.append(Vector(at) + d * length * along + (side * math.cos(a) + up * math.sin(a)) * r * k)
    verts.append(Vector(at) + d * length)
    faces = [tuple(range(6))] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(6 + i, 6 + (i + 1) % 6, 12) for i in range(6)]
    o = kit.make("_ice", verts, faces, "Ice")
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    return o


ice = []
for k in range(9):  # корона
    a = k / 9 * TAU + 0.17
    big = 1.0 if k % 2 == 0 else 0.68
    ice.append(crystal((math.cos(a) * 0.36, 0.14 + math.sin(a) * 0.36, 1.04), (math.cos(a) * 0.42, math.sin(a) * 0.42, 1), 0.44 * big, 0.09 * (0.7 + 0.3 * big)))
ice.append(crystal((0, 0.16, 1.16), (0, 0.05, 1), 0.52, 0.12))
kit.rigid(kit.join(ice, "Ice"), "Body")


def weights(co):
    r = math.hypot(co.x, co.y)
    k = fishkit.smooth(0.45, 1.1, r) * (1 - fishkit.smooth(0.2, 0.45, co.z)) * 0.55
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    color = mix(color, rgb("#2F6FD8"), step(-0.1, 0.6, noise(p * 3.2, 1)) * 0.6)
    color = mix(color, rgb("#CFF4FF"), step(0.6, 1.1, z) * 0.6)
    color = mix(color, rgb("#8F7BFF"), step(0.7, 1.1, np.hypot(x, y)) * step(0.0, -0.3, z) * 0.6)
    crack = pk.glowline(noise(p * 3.6, 5), 0.03) * step(-0.1, 0.1, z)
    color = mix(color, rgb("#FFFFFF"), crack * 0.85)
    height -= crack * 0.007
    snow = pk.freckles(p, 0.12, 6, 0.5) * step(0.25, 0.4, z)
    color = mix(color, rgb("#FFFFFF"), snow * 0.85)
    arms = step(0.2, 0.02, z) * step(0.36, 0.48, np.hypot(x, y))
    color, height = sh.suckers(p, n, ARMS, color, height, arms, "#EAF9FF", "#FFFFFF", "#6FA8FF")
    color = pk.blush(color, p, (0.42, -0.5, 0.4), 0.11, 0.85, "#FF8FD0")
    m = which["Ice"]
    tone = mix(np.tile(rgb("#6FC8FF"), (len(p), 1)), rgb("#FFFFFF"), step(1.05, 1.5, z))
    tone = mix(tone, rgb("#C0A8FF"), step(0.2, 0.8, n[:, 0]) * 0.5)
    color[m], height[m], rough[m] = tone[m], 0, 0.05
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, {"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.1), (0, 0.2, 1.1)), "Tail": ("Body", (0, 0, 0.1), (0, 0, -0.7))}, weights), paint, body)
