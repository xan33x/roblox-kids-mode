"""Coin Fish — Затонувший город, Common. Старинная золотая монета с плавниками: рубчатый ободок и чеканный профиль рыбки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/coin_fish/build.py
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
kit = fishkit.Kit("coin_fish", {"Main": "#FFBE2B", "Light": "#FFE98A", "Iris": "#0FA89A"}, OUT, 5000)
R = 0.66
disc = [(x, math.cos(i / 40 * TAU) * R, math.sin(i / 40 * TAU) * R) for x in (-0.09, 0.09) for i in range(40)]  # поле монеты
kit.make("_Body", disc, [tuple(range(40)), tuple(range(40, 80))] + [(i, (i + 1) % 40, 40 + (i + 1) % 40, 40 + i) for i in range(40)], "Main")
for k in range(44):  # ободок
    a = k / 44 * TAU
    kit.blob((0, math.cos(a) * R, math.sin(a) * R), (0.15, 0.085, 0.085))
for k in range(22):  # рубчик снаружи
    a = (k + 0.5) / 22 * TAU
    kit.blob((0, math.cos(a) * (R + 0.07), math.sin(a) * (R + 0.07)), (0.11, 0.045, 0.045))
FISH = Vector((0, 0.13, -0.1))
for s in (-1, 1):  # чеканная рыбка
    for dy, w, h in ((-0.2, 0.1, 0.1), (-0.07, 0.15, 0.16), (0.07, 0.12, 0.11), (0.17, 0.07, 0.055)):
        kit.blob(FISH + Vector((s * 0.1, dy, 0)), (0.055, w, h))
    for up in (-1, 1):
        kit.tube([(FISH + Vector((s * 0.1, 0.18, 0)), 0.055), (FISH + Vector((s * 0.1, 0.32, up * 0.14)), 0.055)])
kit.blob((0, -0.62, -0.04), (0.17, 0.2, 0.2))  # мордочка
kit.blob((0, -0.8, -0.08), (0.1, 0.06, 0.045))
sh.cheeks(kit, 0.11, -0.56, -0.12, 0.12)
for up in (1, -1):  # хвост-полумесяц
    sh.fin(kit, (0, 0.68, up * 0.04), (0, 1.1, up * 0.42), 0.09, 0.12, 0.05, 0, 7, 0.03)
sh.fin(kit, (0, -0.16, 0.66), (0, 0.3, 0.86), 0.12, 0.1, 0.05, 0, 7, 0.04)
sh.fin(kit, (0, 0.1, -0.68), (0, 0.36, -0.82), 0.1, 0.08, 0.05, 0, 5)
sh.pair(kit, (0.1, -0.28, -0.24), (0.42, -0.04, -0.34), 0.08, 0.11, 0.045, 2, 6)
body = kit.fuse("Body", tris=4150, voxel=0.02, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.2), {s: (s * 0.95, -0.36, 0.06) for s in (-1, 1)}, (0.15, 0.165, 0.06))
kit.smile(skin, sh.grin(0.09, -0.16, 2.2), 0.021)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    r = np.hypot(y, z)
    field = step(0.59, 0.55, r) * step(-0.5, -0.42, y)
    color = mix(color, rgb("#EE7A12"), field)
    rim = step(0.58, 0.62, r)
    color = mix(color, rgb("#FFB02A"), rim)
    color = mix(color, rgb("#D9820F"), step(0.2, 0.7, -np.cos(np.arctan2(z, y) * 22)) * step(0.72, 0.75, r) * 0.8)
    q = p - np.array(tuple(FISH), np.float32)
    fish = np.maximum(step(1.12, 1.0, np.hypot((q[:, 1] + 0.04) / 0.27, q[:, 2] / 0.155)),
                      step(0.065, 0.055, np.abs(np.abs(q[:, 2]) - (q[:, 1] - 0.13) * 0.75)) * step(0.13, 0.15, q[:, 1]) * step(0.39, 0.37, q[:, 1])) * field
    color = mix(color, rgb("#FFE2B8"), fish)
    color = mix(color, rgb("#A85A0C"), pk.near(p * np.array((0, 1, 1), np.float32), (0, FISH.y - 0.2, FISH.z + 0.03), 0.05) * fish)
    # Плавники — бирюзовая патина с золотыми лучами.
    fins = np.clip(step(0.76, 0.8, r) * step(-0.6, -0.5, y) + step(0.17, 0.22, np.abs(x)) * step(-0.34, -0.28, y) * step(0.1, 0.0, z), 0, 1)
    a = np.where(np.abs(x) > 0.17, np.arctan2(y + 0.3, np.abs(x)), np.arctan2(z, y - 0.3))
    ray = step(0.2, 0.7, np.cos(a * 20))
    color = mix(color, rgb("#12BBA8"), fins)
    color = mix(color, rgb("#8FF2DC"), fins * ray * 0.8)
    height += fins * ray * 0.006
    return pk.blush(color, p, (0.2, -0.6, -0.14), 0.08, 0.9, "#FF6F5A"), height, rough


kit.finish(sh.bones(-0.4, 0.5, 1.2), sh.bend(0.45, 0.95), paint, body)
