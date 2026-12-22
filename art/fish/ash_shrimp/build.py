"""Ash Shrimp — Вулканический разлом, Common. Пепельная креветка: клубочек с угольками между пластин.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ash_shrimp/build.py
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
kit = fishkit.Kit("ash_shrimp", {"Main": "#6F6470", "Light": "#FFB05A", "Iris": "#FF8A2E"}, OUT, 5000)
C = Vector((0, 0.02, -0.02))
for k in range(9):  # свёрнута почти в кольцо
    a = 2.6 - 0.5 * k
    r = 0.29 - 0.022 * k
    at = C + Vector((0, -math.cos(a) * -0.4, math.sin(a) * 0.4))
    kit.blob(at, (r * 1.02, r * 0.92, r))
HEAD = Vector((0, -0.42, 0.14))
kit.blob(HEAD, (0.31, 0.32, 0.29))
sh.cheeks(kit, 0.18, HEAD.y - 0.14, HEAD.z - 0.09, 0.14)
for s in (-1, 1):
    kit.tube([(HEAD + Vector((s * 0.13, -0.12, 0.2)), 0.055), (HEAD + Vector((s * 0.3, -0.24, 0.42)), 0.042), (HEAD + Vector((s * 0.46, -0.1, 0.56)), 0.05)])
    kit.tube([(HEAD + Vector((s * 0.2, -0.1, -0.18)), 0.075), (HEAD + Vector((s * 0.36, -0.32, -0.22)), 0.065), (HEAD + Vector((s * 0.3, -0.44, -0.1)), 0.075)])
    for k in range(3):
        y = -0.26 + 0.17 * k
        kit.tube([((s * 0.16, y, -0.12), 0.06), ((s * 0.34, y - 0.05, -0.3), 0.05), ((s * 0.3, y - 0.1, -0.5), 0.028)])
for y, z, h in ((-0.16, 0.6, 0.16), (0.06, 0.62, 0.18), (0.26, 0.54, 0.16)):
    kit.tube([((0, y, z - 0.09), 0.075), ((0, y + 0.06, z + h), 0.024)])
for a in (-0.7, 0, 0.7):
    end = C + Vector((0, -math.cos(2.6 - 4.0) * -0.4, math.sin(2.6 - 4.0) * 0.4))
    kit.fin([(end + Vector((math.sin(a) * 0.3 * t, -0.22 * t, -0.12 * t)), 0.09 + 0.02 * t) for t in [k / 4 for k in range(5)]], 0.045, 2)
body = kit.fuse("Body", tris=4200, voxel=0.0185, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(HEAD + Vector((0, 0.02, 0.05))), {s: (s * 0.74, -0.66, 0.14) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.1, HEAD.z - 0.1, 1.7), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.75)
    ash = noise(p * 8, 2)
    color = mix(color, rgb("#3F3844"), step(-0.05, 0.6, ash) * 0.75)
    color = mix(color, rgb("#A89CA8"), step(-0.05, -0.6, ash) * 0.6)
    a = np.arctan2(z - C.z, y - C.y)
    body_mask = step(0.36, 0.44, np.linalg.norm(p - np.array(tuple(HEAD), np.float32), axis=1)) * step(0.32, 0.28, np.abs(x))
    seam = pk.glowline(np.mod(a / 0.5, 1) - 0.5, 0.11) * body_mask
    height -= seam * 0.014
    hot = np.maximum(seam, step(0.34, 0.24, np.hypot(y - C.y, z - C.z)) * 0.8 * body_mask)
    color = mix(color, rgb("#E83A1F"), step(0.08, 0.35, hot))
    color = mix(color, rgb("#FF9A2E"), step(0.35, 0.7, hot))
    color = mix(color, rgb("#FFF08A"), step(0.78, 1.0, hot))
    tips = np.clip(step(0.66, 0.76, z) + step(0.38, 0.48, np.abs(x)) + step(-0.36, -0.5, z), 0, 1)
    color = mix(color, rgb("#FF7A2E"), tips * 0.9)
    embers = pk.freckles(p, 0.09, 6, 0.4) * (1 - seam) * step(-0.1, 0.05, z)
    color = mix(color, rgb("#FFB84A"), embers * 0.85)
    return pk.blush(color, p, (0.24, HEAD.y - 0.18, HEAD.z - 0.08), 0.08, 0.85, "#FF6F5A"), height, rough


kit.finish(sh.stand(-0.4, 0.5), sh.still, paint, body)
