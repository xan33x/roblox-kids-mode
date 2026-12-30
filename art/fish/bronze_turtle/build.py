"""Bronze Turtle — Затонувший город, Rare. Черепаха в доспехе из круглых бронзовых щитов: в бороздках зелёная патина, на лапах наручи.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/bronze_turtle/build.py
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
kit = fishkit.Kit("bronze_turtle", {"Main": "#35B57F", "Light": "#FFE4CC", "Iris": "#FFA41F", "Shell": "#D9822B"}, OUT, 5000)
kit.blob((0, 0.08, 0.0), (0.58, 0.68, 0.18))
kit.blob((0, 0.08, -0.08), (0.48, 0.58, 0.16))
kit.tube([((0, -0.55, 0.04), 0.18), ((0, -0.8, 0.14), 0.2)])
kit.blob((0, -0.94, 0.2), (0.3, 0.31, 0.28))
sh.cheeks(kit, 0.16, -1.06, 0.09, 0.15)
for s in (-1, 1):
    kit.fin([((s * (0.42 + 0.6 * t), -0.36 - 0.1 * math.sin(math.pi * t) + 0.38 * t * t, -0.04 + 0.12 * t), 0.19 - 0.09 * t) for t in [k / 8 for k in range(9)]], 0.065, 2)
    kit.fin([((s * (0.34 + 0.28 * t), 0.6 + 0.26 * t, -0.05), 0.14 - 0.035 * t) for t in [k / 5 for k in range(6)]], 0.06, 2)
kit.tube([((0, 0.7, -0.02), 0.1), ((0, 0.98, -0.02), 0.045)])
body = kit.fuse("Body", tris=2150, voxel=0.022, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.92, 0.24), {s: (s * 0.78, -0.62, 0.12) for s in (-1, 1)}, (0.13, 0.15, 0.055))
kit.smile(skin, sh.grin(0.14, 0.035, 1.2), 0.036)

# --- Панцирь: купол и круглые щиты внахлёст ---
MID, AXES = Vector((0, 0.08, 0.06)), Vector((0.56, 0.66, 0.5))
dome = kit.ellipsoid("_Shell", MID, tuple(AXES * 0.94), "Main", None, 32, 16)
for v in dome.data.vertices:  # снизу плоско
    v.co.z = max(v.co.z, 0.0)
for k in range(28):  # толстый край
    a = k / 28 * TAU
    kit.blob((math.cos(a) * 0.59, 0.08 + math.sin(a) * 0.69, 0.05), (0.095, 0.095, 0.075), None, "Shell")
PLATES = [(Vector((0, 0, 1)), 0.35)] + [(Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.56)), 0.32) for a in [(k + 0.5) / 6 * TAU for k in range(6)]]
SPOTS = []
FORM = [(-0.06, 0.96), (0.02, 1.0), (0.04, 0.95), (0.0, 0.74), (0.0, 0.52), (0.06, 0.44), (0.085, 0.3), (0.09, 0.08)]
SEG = 32
for way, size in PLATES:
    at = MID + Vector([way[i] * AXES[i] for i in range(3)])
    out = Vector([way[i] / AXES[i] for i in range(3)]).normalized()
    turn = fishkit.basis(out, Vector((0, 1, 0.01)))
    SPOTS.append((at, out, size))
    verts = [at + turn @ Vector((math.cos(i / SEG * TAU) * r * size, math.sin(i / SEG * TAU) * r * size, h)) for h, r in FORM for i in range(SEG)]
    faces = [tuple(range(SEG)), tuple(range(SEG * (len(FORM) - 1), SEG * len(FORM)))]
    faces += [(SEG * j + i, SEG * j + (i + 1) % SEG, SEG * j + SEG + (i + 1) % SEG, SEG * j + SEG + i) for j in range(len(FORM) - 1) for i in range(SEG)]
    kit.make("_Shell", verts, faces, "Main")
kit.rigid(kit.fuse("Shell", tris=2150, voxel=0.0215, smooth_iterations=2, group="Shell", mat="Shell"), "Body")


def weights(co):
    k = fishkit.smooth(0.45, 0.8, co.y) * 0.7
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    top = step(0.1, 0.4, n[:, 2])
    dots = pk.freckles(p * np.array((1, 1, 0.4), np.float32), 0.17, 4, 0.8) * top * (step(0.6, 0.66, ax) + step(-0.72, -0.66, y) * step(0.22, 0.28, z) + step(0.66, 0.7, y))
    color = mix(color, rgb("#8FEFA8"), np.clip(dots, 0, 1))
    color = mix(color, rgb(colors["Light"]), step(-0.06, -0.12, z) * step(0.62, 0.56, ax) * step(-0.62, -0.56, y) + step(0.12, 0.09, z) * step(-0.86, -0.92, y))
    cuff = step(0.7, 0.71, ax) * step(0.86, 0.85, ax) * step(0.2, 0.1, y)
    color = mix(color, rgb("#D06A1C"), cuff)
    color = mix(color, rgb("#FFB23E"), cuff * step(0.025, 0.02, np.abs(ax - 0.78)))
    color = pk.blush(color, p, (0.23, -1.12, 0.09), 0.09, 0.9, "#FF8A86")
    # Бронза щитов: светлый обод, тёмное поле, патина в бороздке, золотая шишка.
    r = np.full(len(p), 9.0, np.float32)
    for at, out, size in SPOTS:
        q = p - np.array(tuple(at), np.float32)
        h = q @ np.array(tuple(out), np.float32)
        flat = np.linalg.norm(q - h[:, None] * np.array(tuple(out), np.float32), axis=1) / size
        near = np.where(np.abs(h) < 0.17, flat, 9)
        r = np.minimum(r, near)
    metal = np.tile(rgb("#12A593"), (len(p), 1))
    metal = mix(metal, rgb("#D06A1C"), step(1.06, 1.03, r))
    metal = mix(metal, rgb("#12A593"), step(0.78, 0.75, r))
    metal = mix(metal, rgb("#FFB23E"), step(0.5, 0.47, r))
    rim = step(0.98, 1.02, np.hypot(x / 0.56, (y - 0.08) / 0.66)) * step(1.1, 1.15, r)
    metal = mix(metal, rgb("#D06A1C"), rim)
    sh.tint(metal, which, "Shell", color, height, rough, 0.14)
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.4, 1.0), weights, paint, body)
