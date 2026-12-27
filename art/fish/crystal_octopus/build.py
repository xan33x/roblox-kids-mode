"""Crystal Octopus — Риф, Mythic. Кристальный осьминог: аметисты на голове и кончиках щупалец, внутри свет.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/crystal_octopus/build.py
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
kit = fishkit.Kit("crystal_octopus", {"Main": "#6F4FE0", "Light": "#FFD8FF", "Iris": "#4FFFE8", "Gem": "#D8A8FF"}, OUT, 15000)
kit.blob((0, 0.08, 0.58), (0.5, 0.48, 0.44))
kit.blob((0, 0.18, 0.8), (0.4, 0.4, 0.34))
kit.blob((0, 0, 0.22), (0.4, 0.38, 0.26))
sh.cheeks(kit, 0.26, -0.3, 0.38, 0.16)
ARMS = sh.tentacles(kit, 6, 0.12, 0.86, 0.5, 0.175, curl=0.62, tip=0.05, sway=0.13, start=0.0)
body = kit.fuse("Body", tris=8200, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.04, 0.58), {s: (s * 0.52, -0.85, 0.02) for s in (-1, 1)}, (0.15, 0.17, 0.065))
kit.smile(skin, sh.grin(0.1, 0.33, 2.0), 0.017)
gems = []
for i in range(16):  # друза на макушке
    a, t = i * 2.39996, math.sqrt((i + 0.5) / 16)
    o = Vector((math.cos(a) * t * 0.4, 0.17 + math.sin(a) * t * 0.36, 3))
    hit = skin.ray_cast(o, Vector((0, 0, -1)))[0]
    size = 1.0 - 0.55 * t
    gems.append(sh.crystal(kit, hit, (hit.x * 1.5, (hit.y - 0.17) * 1.5, 1), 0.52 * size + 0.05, 0.095 * (0.55 + 0.45 * size), "Gem"))
for a, pts in ARMS:  # кристалл на каждом завитке
    end, prev = pts[-1][0], pts[-3][0]
    gems.append(sh.crystal(kit, end, end - prev, 0.2, 0.06, "Gem"))
    out = Vector((math.cos(a), math.sin(a), 0.7))
    gems.append(sh.crystal(kit, pts[7][0] + out * 0.06, out, 0.19, 0.045, "Gem"))
kit.rigid(kit.join(gems, "Gems"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    color = mix(color, rgb("#2F2A9A"), step(-0.1, 0.6, noise(p * 3.4, 1)) * 0.75)
    color = mix(color, rgb("#FF6FE0"), step(0.6, 1.05, np.hypot(x, y)) * step(0.2, -0.1, z) * 0.7)
    vein = pk.glowline(noise(p * 3.6, 6), 0.035) * step(-0.2, 0.0, z)
    color = mix(color, rgb("#7FFFF4"), np.clip(vein * 1.2, 0, 1))
    height -= vein * 0.006
    stars = pk.freckles(p, 0.09, 4, 0.35) * step(0.25, 0.4, z)
    color = mix(color, rgb("#FFFFFF"), stars * (1 - vein))
    arms = step(0.2, 0.02, z) * step(0.32, 0.44, np.hypot(x, y))
    color, height = sh.suckers(p, n, ARMS, color, height, arms, "#E8B8FF", "#FFFFFF", "#4FFFE8", 0.12)
    color = pk.blush(color, p, (0.37, -0.42, 0.4), 0.1, 0.85, "#FF6FC0")
    tone = mix(np.tile(rgb("#B06BFF"), (len(p), 1)), rgb("#FFE6FF"), step(-0.3, 0.8, n[:, 2] * 0.7 + n[:, 0] * 0.5))
    tone = mix(tone, rgb("#7FE8FF"), step(0.2, 0.9, -n[:, 0]) * 0.55)
    sh.tint(tone, which, "Gems", color, height, rough, 0.04)
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, sh.octo_bones(), sh.octo_weights), paint, body)
