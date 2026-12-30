"""Temple Shrimp — Затонувший город, Common. Розовая креветка с маленьким храмом на спине: мраморные колонны и бирюзовая крыша.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/temple_shrimp/build.py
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
from fishkit import mix, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("temple_shrimp", {"Main": "#FF7FA6", "Light": "#FFE9F0", "Iris": "#12A79B", "Temple": "#FFE4CC"}, OUT, 5000)
AXIS = sh.spline([(0, -0.62, 0.0), (0, -0.3, 0.08), (0, 0.06, 0.08), (0, 0.4, 0.0), (0, 0.68, -0.2), (0, 0.76, -0.44)], 15)
for i, q in enumerate(AXIS):
    r = 0.3 - 0.15 * (i / 14) ** 1.3
    kit.blob(q, (r * 0.95, 0.12, r))
kit.blob((0, -0.66, 0.02), (0.3, 0.29, 0.28))
sh.cheeks(kit, 0.17, -0.8, -0.07, 0.14)
kit.tube([((0, -0.84, 0.2), 0.08), ((0, -1.04, 0.3), 0.04)])
for s in (-1, 1):
    kit.tube([((s * 0.14, -0.82, 0.18), 0.055), ((s * 0.34, -1.0, 0.42), 0.046), ((s * 0.56, -0.86, 0.6), 0.04), ((s * 0.66, -0.6, 0.62), 0.036)])
    for k in range(4):
        y = -0.48 + 0.24 * k
        kit.tube([((s * 0.15, y, -0.1), 0.07), ((s * 0.34, y - 0.05, -0.28), 0.058), ((s * 0.36, y - 0.12, -0.5), 0.036)])
for a in (-0.9, -0.3, 0.3, 0.9):  # веер хвоста
    d = Vector((math.sin(a), math.cos(a) * 0.75, -0.65 * math.cos(a)))
    kit.fin([(AXIS[-1] + d * 0.36 * t, 0.08 + 0.04 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.045, 2)
body = kit.fuse("Body", tris=2750, voxel=0.0175, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.64, 0.08), {s: (s * 0.82, -0.56, 0.14) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.12, -0.1, 1.6), 0.022)

# --- Храм: ступень, колонны, двускатная крыша вдоль спины ---
Y0, Y1, WIDE = -0.36, 0.4, 0.27
MID, LONG = (Y0 + Y1) / 2, (Y1 - Y0) / 2
sh.box(kit, (0, MID, 0.34), (WIDE + 0.05, LONG + 0.05, 0.055), None, "Temple")
for s in (-1, 1):
    for k in range(4):
        at = Vector((s * (WIDE - 0.05), Y0 + 0.05 + (Y1 - Y0 - 0.1) * k / 3, 0))
        kit.tube([(at + Vector((0, 0, 0.36)), 0.055), (at + Vector((0, 0, 0.7)), 0.05)], "Temple")
sh.box(kit, (0, MID, 0.73), (WIDE + 0.05, LONG + 0.05, 0.05), None, "Temple")
roof = [Vector((x, y, z)) for y in (Y0 - 0.1, Y1 + 0.1) for x, z in ((-WIDE - 0.13, 0.76), (WIDE + 0.13, 0.76), (WIDE + 0.13, 0.81), (0, 1.07), (-WIDE - 0.13, 0.81))]
kit.make("_Temple", roof, [(0, 1, 2, 3, 4), (5, 6, 7, 8, 9)] + [(i, (i + 1) % 5, 5 + (i + 1) % 5, 5 + i) for i in range(5)], "Main")
for y in (Y0 - 0.06, Y1 + 0.06):  # золотые шарики на коньке
    kit.blob((0, y, 1.1), (0.07, 0.07, 0.08), None, "Temple")
kit.rigid(kit.fuse("Temple", tris=1300, voxel=0.0165, smooth_iterations=1, group="Temple", mat="Temple"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    a = np.array([tuple(q) for q in AXIS], np.float32)
    k = np.argmin(((p[:, None, 1:] - a[None, :, 1:]) ** 2).sum(2), axis=1)
    up = z - a[k, 2]
    trunk = step(0.33, 0.29, np.abs(x)) * step(-0.3, -0.22, up)
    color = mix(color, rgb("#F0447E"), step(0.02, 0.22, up) * trunk)
    color = mix(color, rgb(colors["Light"]), step(-0.1, -0.16, up) * trunk * step(-0.7, -0.6, y))
    seam = step(0.25, 0.35, np.abs(np.mod(y * 5.2 - z * 2.2, 1) - 0.5)) * trunk * step(-0.42, -0.36, y)
    color = mix(color, rgb("#FFC4D8"), seam * 0.9)
    legs = np.clip(step(-0.2, -0.28, z) * step(0.6, 0.5, y) + step(0.33, 0.38, np.abs(x)), 0, 1)
    color = mix(color, rgb("#FFFFFF"), legs * step(0.0, 0.4, np.sin(z * 26)) * 0.85)
    fan = step(-0.5, -0.58, z) * step(0.6, 0.66, y)
    color = mix(color, rgb("#FFA41F"), fan)
    color = pk.blush(color, p, (0.25, -0.86, -0.06), 0.08, 0.85, "#FF4F7A")
    tone = np.tile(rgb("#FFE4CC"), (len(p), 1))
    tone = mix(tone, rgb("#F5C98F"), step(0.42, 0.45, z) * step(0.67, 0.64, z) * step(WIDE - 0.09, WIDE - 0.13, np.abs(x)))
    slope = step(0.3, 0.45, n[:, 2]) * step(0.79, 0.82, z)
    tile = step(-0.2, 0.3, np.cos(y * TAU / 0.15))
    roofing = mix(np.tile(rgb("#0E9E93"), (len(p), 1)), rgb("#35D9C2"), tile)
    tone = tone * (1 - slope[:, None]) + roofing * slope[:, None]
    gold = np.maximum(step(1.05, 1.08, z), step(0.7, 0.72, z) * step(0.81, 0.79, z) * (1 - slope))
    tone = mix(tone, rgb("#FFA41F"), gold)
    sun = step(0.09, 0.07, np.hypot(x, z - 0.9)) * step(0.5, 0.8, np.abs(n[:, 1]))  # солнце на фронтоне
    tone = mix(tone, rgb("#FF8A3A"), sun)
    sh.tint(tone, which, "Temple", color, height, rough, 0.3)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.35, 0.95), sh.bend(0.42, 0.75), paint, body)
