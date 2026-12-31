"""Spellbook Clam — The Underworld, Uncommon. Моллюск-книга заклинаний: обложка с глазом, между страницами зубастая улыбка и закладка-язычок.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/spellbook_clam/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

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

kit = fishkit.Kit("spellbook_clam", {"Main": "#7A2FC0", "Page": "#FFF1CE", "Gold": "#FFB52E", "Tongue": "#FF6FB0", "Iris": "#4CF5D8"}, OUT, 5000)
UP = Matrix.Rotation(-0.42, 3, "X")
sh.box(kit, (0, 0, -0.3), (0.62, 0.5, 0.07))
sh.box(kit, Vector((0, 0.5, -0.02)) + UP @ Vector((0, -0.5, 0.2)), (0.62, 0.5, 0.07), UP)
kit.tube([((-0.62, 0.52, -0.08), 0.24), ((0.62, 0.52, -0.08), 0.24)])
for s in (-1, 1):
    kit.blob(Vector((0, 0.5, -0.02)) + UP @ Vector((s * 0.3, -0.72, 0.46)), (0.17, 0.17, 0.18))
    kit.blob(Vector((0, 0.5, -0.02)) + UP @ Vector((s * 0.3, -0.68, 0.32)), (0.12, 0.12, 0.14))
body = kit.fuse("Body", tris=1900, voxel=0.024, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: (tuple(Vector((0, 0.5, -0.02)) + UP @ Vector((s * 0.3, -0.72, 0.46))), (s * 0.2, -0.92, 0.3)) for s in (-1, 1)}, (0.135, 0.145, 0.05))
sh.box(kit, (0, 0.04, -0.15), (0.55, 0.45, 0.1), None, "Page")
sh.box(kit, Vector((0, 0.5, -0.02)) + UP @ Vector((0, -0.46, 0.06)), (0.55, 0.45, 0.08), UP, "Page")
kit.rigid(kit.fuse("Page", tris=700, voxel=0.024, smooth_iterations=1, group="Page", mat="Page"), "Body")
row = [((x, -0.4, -0.05), (0, -0.1, 1), 0.15) for x in (-0.42, -0.21, 0.21, 0.42)]
row += [(Vector((0, 0.5, -0.02)) + UP @ Vector((x, -0.88, -0.01)), UP @ Vector((0, -0.1, -1)), 0.15) for x in (-0.32, 0.0, 0.32)]
kit.rigid(sh.spikes(kit, row, 0.065), "Body")
kit.fin([((0.0, -0.3 - 0.1 * k, -0.03 - 0.012 * k * k), 0.12) for k in range(6)], 0.035, 2, "Tongue")
kit.rigid(kit.fuse("Tongue", tris=300, voxel=0.023, smooth_iterations=1, group="Tongue", mat="Tongue"), "Body")
for x in (-0.6, 0.6):  # золотые уголки
    for y in (-0.48, 0.42):
        kit.blob((x, y, -0.3), (0.1, 0.1, 0.1), None, "Gold")
    kit.blob(Vector((0, 0.5, -0.02)) + UP @ Vector((x, -0.98, 0.2)), (0.1, 0.1, 0.1), None, "Gold")
kit.rigid(kit.fuse("Gold", tris=500, voxel=0.026, smooth_iterations=1, group="Gold", mat="Gold"), "Body")
BACK = np.array(UP, np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.4)
    color = mix(color, rgb("#4A1A88"), step(0.1, 0.5, noise(p * 5, 3)) * 0.7)
    q = (p - np.array((0, 0.5, -0.02), np.float32)) @ BACK  # координаты верхней обложки
    top = step(0.2, 0.23, q[:, 2]) * step(0.35, 0.25, y)
    r = np.hypot(q[:, 0], q[:, 1] + 0.3)
    color = mix(color, rgb("#FFB52E"), top * step(0.035, 0.022, np.abs(r - 0.2)))
    star = step(0.17, 0.15, r * (1 + 0.45 * np.cos(np.arctan2(q[:, 1] + 0.3, q[:, 0]) * 5)))
    color = mix(color, rgb("#4CF5D8"), top * star)
    spine = step(0.55, 0.62, y) * step(0.5, 0.8, np.cos(x * 16))
    color = mix(color, rgb("#FFB52E"), spine)
    page = mix(sh.flat(p, colors["Page"]), rgb("#D2B27A"), step(0.2, 0.8, np.cos((z - y * 0.44 * (z > 0.0)) * 150)) * 0.7)
    sh.tint(page, which, "Page", color, height, rough, 0.8)
    sh.white(which, "Teeth", color, height)
    sh.tint(mix(sh.flat(p, colors["Tongue"]), rgb("#D93A84"), step(0.03, 0.02, np.abs(x))), which, "Tongue", color, height, rough, 0.3)
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.5), sh.still, paint, body)
