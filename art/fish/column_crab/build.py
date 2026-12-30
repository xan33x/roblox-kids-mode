"""Column Crab — Затонувший город, Common. Краб-отшельник, который носит вместо раковины обломок мраморной колонны.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/column_crab/build.py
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
from mathutils import Matrix, Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("column_crab", {"Main": "#FF7452", "Light": "#FFE6CC", "Iris": "#17A596", "Shell": "#FFE4CC"}, OUT, 5000)
kit.blob((0, -0.32, -0.2), (0.42, 0.36, 0.27))
kit.blob((0, 0.0, -0.18), (0.36, 0.34, 0.24))
for s, k in ((-1, 1.05), (1, 0.8)):
    kit.tube([((s * 0.32, -0.42, -0.24), 0.1), ((s * 0.62, -0.54, -0.24), 0.095), ((s * 0.68, -0.64, -0.18), 0.11 * k)])
    c = Vector((s * 0.7, -0.74, -0.06))
    kit.blob(c, (0.2 * k, 0.18 * k, 0.22 * k))
    for dx, up in ((-0.1, 0.3), (0.1, 0.28)):
        kit.tube([(c + Vector((dx, -0.05, 0.13)) * k, 0.1 * k), (c + Vector((dx * 1.5, -0.1, up)) * k, 0.07 * k), (c + Vector((dx * 0.7, -0.13, up + 0.12)) * k, 0.036)])
for s in (-1, 1):
    kit.tube([((s * 0.15, -0.5, -0.02), 0.07), ((s * 0.19, -0.56, 0.18), 0.065)])
    kit.blob((s * 0.19, -0.58, 0.27), (0.16, 0.13, 0.16))
    for y in (-0.34, -0.1, 0.14):
        kit.tube([((s * 0.3, y, -0.26), 0.08), ((s * 0.58, y - 0.02, -0.14), 0.068), ((s * 0.68, y - 0.04, -0.46), 0.036)])
body = kit.fuse("Body", tris=2700, voxel=0.019, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.2, 0.27), {s: (s * 0.42, -0.9, 0.02) for s in (-1, 1)}, (0.12, 0.135, 0.05))
kit.smile(skin, sh.grin(0.14, -0.23, 1.4), 0.022)

# --- Колонна: от подошвы к капители, чуть завалена назад ---
AT, LEAN = Vector((0, 0.2, -0.3)), Matrix.Rotation(math.radians(-17), 3, "X")
FLUTES, TALL = 9, 1.42


def drum(rings, flute=0.0):
    """Точёная форма: rings — [(высота, радиус)], flute — глубина желобков."""
    seg, verts = 72, []
    for h, r in rings:
        for i in range(seg):
            a = i / seg * TAU
            q = r * (1 - flute * (0.5 + 0.5 * math.cos(a * FLUTES)) ** 0.7)
            verts.append(AT + LEAN @ Vector((math.sin(a) * q, math.cos(a) * q, h)))
    faces = [tuple(range(seg)), tuple(range(seg * (len(rings) - 1), seg * len(rings)))]
    faces += [(seg * j + i, seg * j + (i + 1) % seg, seg * j + seg + (i + 1) % seg, seg * j + seg + i) for j in range(len(rings) - 1) for i in range(seg)]
    kit.make("_Shell", verts, faces, "Main")


drum([(0.0, 0.46), (0.08, 0.48), (0.16, 0.44), (0.2, 0.4)])
drum([(0.14, 0.4), (0.6, 0.385), (1.12, 0.35)], 0.17)
drum([(1.06, 0.38), (1.12, 0.42), (1.18, 0.38)])
drum([(1.14, 0.34), (1.24, 0.42), (1.3, 0.44)])
for x, y, w, d in ((-0.18, 0.0, 0.3, 0.48), (0.24, 0.26, 0.24, 0.22), (0.12, -0.08, 0.14, 0.16)):  # плита с отбитым углом
    sh.box(kit, AT + LEAN @ Vector((x, y, 1.36)), (w, d, 0.075), LEAN, "Shell")
kit.rigid(kit.fuse("Shell", tris=1500, voxel=0.021, smooth_iterations=2, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    ax = np.abs(x)
    color = mix(color, rgb("#E23F3A"), step(-0.12, 0.14, z + noise(p * 5, 2) * 0.06) * step(0.42, 0.32, ax) * step(-0.62, -0.5, y) * 0.8)
    color = mix(color, rgb(colors["Light"]), step(-0.27, -0.37, z) * step(0.38, 0.3, ax))
    color = mix(color, rgb("#FFF0DC"), step(0.4, 0.5, ax) * step(-0.6, -0.68, y) * step(0.14, 0.26, z))
    color = mix(color, rgb("#FFC08A"), step(0.55, 0.62, ax) * step(-0.5, -0.44, y) * step(-0.26, -0.4, z))
    color = pk.blush(color, p, (0.28, -0.62, -0.2), 0.09, 0.9, "#FF9FB0")
    # Мрамор: желобки в бирюзовой тени, прожилки, золотой поясок под капителью.
    q = (p - np.array(tuple(AT), np.float32)) @ np.array(LEAN, np.float32)
    a, h, r = np.arctan2(q[:, 0], q[:, 1]), q[:, 2], np.hypot(q[:, 0], q[:, 1])
    shaft = step(0.2, 0.23, h) * step(1.05, 1.01, h)
    groove = step(0.35, 0.85, np.cos(a * FLUTES)) * shaft
    tone = mix(np.tile(rgb("#FFE4CC"), (len(p), 1)), rgb("#4CCFBE"), groove * 0.85)
    vein = pk.glowline(noise(q * np.array((2.0, 2.0, 1.5), np.float32), 11), 0.07) * (1 - groove)
    tone = mix(tone, rgb("#1FB8A6"), step(0.4, 0.8, vein) * (1 - shaft))
    ring = step(1.05, 1.07, h) * step(1.2, 1.17, h)
    tone = mix(tone, rgb("#FFA41F"), ring)
    tone = mix(tone, rgb("#FFA41F"), step(0.18, 0.15, h) * step(0.03, 0.06, h) * step(0.4, 0.43, r))
    moss = step(0.35, 0.55, noise(p * 3.2, 5) + step(0.9, 1.4, h) * 0.3) * step(0.35, 0.7, n[:, 2])
    tone = mix(tone, rgb("#5CCB2E"), moss)
    sh.tint(tone, which, "Shell", color, height, rough, 0.3)
    return color, height, rough


kit.finish(sh.stand(-0.4, 0.5), sh.still, paint, body)
