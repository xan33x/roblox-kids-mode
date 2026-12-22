"""Giant Frog — Джунгли водорослей, Legendary. Лягушка-царь: сидит, раздув щёки, на макушке кувшинка-корона.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/giant_frog/build.py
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
kit = fishkit.Kit("giant_frog", {"Main": "#4FC84A", "Light": "#FFF9C0", "Iris": "#FFB01F", "Pad": "#2F9A4F", "Petal": "#FF8FC8", "Core": "#FFD23A"}, OUT, 15000)
kit.blob((0, 0.1, -0.12), (0.56, 0.56, 0.46))
kit.blob((0, -0.12, 0.2), (0.54, 0.46, 0.36))
kit.blob((0, -0.34, 0.06), (0.46, 0.28, 0.24))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.16, 0.52), (0.2, 0.19, 0.19))
    kit.blob((s * 0.4, -0.3, 0.06), (0.18, 0.18, 0.16))
    kit.blob((s * 0.5, 0.26, -0.26), (0.26, 0.4, 0.27))  # бедро
    kit.tube([((s * 0.58, 0.42, -0.42), 0.15), ((s * 0.62, 0.08, -0.54), 0.12), ((s * 0.64, -0.16, -0.56), 0.1)])
    kit.tube([((s * 0.34, -0.22, -0.16), 0.15), ((s * 0.42, -0.36, -0.36), 0.115), ((s * 0.4, -0.44, -0.54), 0.1)])
    for x0, y0 in ((0.64, -0.18), (0.4, -0.46)):
        for k in (-1, 0, 1):
            e = Vector((s * x0 + 0.13 * k, y0 - 0.17 + 0.03 * abs(k), -0.58))
            kit.tube([((s * x0, y0, -0.57), 0.07), (e, 0.045)])
            kit.blob(e, (0.065, 0.065, 0.04))
body = kit.fuse("Body", tris=6800, voxel=0.0225)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.3, -0.16, 0.53), (s * 0.42, -0.9, 0.14)) for s in (-1, 1)}, (0.14, 0.15, 0.06), far=0.8)
kit.smile(skin, sh.grin(0.33, 0.1, 0.62), 0.021)
top = skin.ray_cast(Vector((0, 0.06, 3)), Vector((0, 0, -1)))[0]
for k in range(16):  # лист кувшинки
    a = k / 16 * TAU
    if k == 4:
        continue
    kit.blob(top + Vector((math.cos(a) * 0.23, math.sin(a) * 0.23, 0.035 + 0.02 * math.cos(a * 3))), (0.13, 0.13, 0.035), None, "Pad")
kit.blob(top + Vector((0, 0, 0.03)), (0.2, 0.2, 0.05), None, "Pad")
kit.rigid(kit.fuse("Pad", tris=700, voxel=0.0165, smooth_iterations=2, group="Pad", mat="Pad"), "Body")
for ring, (cnt, lean, L) in enumerate(((8, 1.0, 0.25), (6, 0.5, 0.25))):  # цветок
    for k in range(cnt):
        a = (k + 0.5 * ring) / cnt * TAU
        d = Vector((math.cos(a) * lean, math.sin(a) * lean, 1.0 - 0.45 * lean)).normalized()
        kit.tube([(top + Vector((0, 0, 0.08)), 0.05), (top + Vector((0, 0, 0.08)) + d * L * 0.6, 0.075), (top + Vector((0, 0, 0.08)) + d * L, 0.022)], "Petal")
kit.rigid(kit.fuse("Petal", tris=1500, voxel=0.014, smooth_iterations=1, group="Petal", mat="Petal"), "Body")
kit.rigid(kit.ellipsoid("Core", top + Vector((0, 0, 0.19)), (0.07, 0.07, 0.06), "Core", None, 12, 8), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = mix(color, rgb("#2A8F3F"), step(0.1, 0.8, n[:, 2]) * 0.55)
    warts = pk.freckles(p, 0.14, 5, 0.6) * step(-0.1, 0.2, n[:, 2] + 0.4 * n[:, 1])
    color = mix(color, rgb("#1F6F35"), warts * 0.85)
    height += warts * 0.01
    belly = step(-0.1, -0.45, n[:, 1] + 0.3 * n[:, 2]) * step(0.36, 0.28, np.abs(x)) * step(0.12, 0.05, z + 0.0 * x)
    color = mix(color, rgb(colors["Light"]), belly)
    side = pk.glowline(z - 0.22 - 0.25 * (y - 0.1), 0.035) * step(-0.1, 0.0, y) * step(0.3, 0.4, np.abs(x))
    color = mix(color, rgb("#FFE04A"), side)
    leg = step(0.46, 0.54, np.abs(x)) * step(0.1, 0.5, np.sin(y * 17 + z * 6)) * step(-0.02, -0.1, z)
    color = mix(color, rgb("#1F7A3A"), leg * 0.7)
    toes = step(-0.53, -0.57, z) * step(0.04, -0.03, y)
    color = mix(color, rgb("#FFB03C"), toes)
    color = pk.blush(color, p, (0.48, -0.42, 0.08), 0.11, 0.85, "#FF8F8F")
    r = np.hypot(x - top.x, y - top.y)
    a = np.arctan2(y - top.y, x - top.x)
    tone = mix(np.tile(rgb("#3FB85F"), (len(p), 1)), rgb("#A8F07A"), pk.glowline(np.sin(a * 6), 0.2) * 0.7)
    tone = mix(tone, rgb("#FF8FA8"), step(0.31, 0.36, r))
    sh.tint(tone, which, "Pad", color, height, rough, 0.25)
    tone = mix(np.tile(rgb("#FFF6FF"), (len(p), 1)), rgb("#FF6FB8"), step(0.08, 0.26, np.linalg.norm(p - np.array(tuple(top + Vector((0, 0, 0.08))), np.float32), axis=1)))
    sh.tint(tone, which, "Petal", color, height, rough, 0.4)
    sh.white(which, "Core", color, height, "#FFD23A")
    return color, height, rough


kit.finish(sh.stand(-0.4, 0.6), sh.still, paint, body)
