"""Marble Minnow — Затонувший город, Common. Кругленькая рыбка из сливочного мрамора: бирюзовые прожилки, резные плавники, золотые губки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/marble_minnow/build.py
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
kit = fishkit.Kit("marble_minnow", {"Main": "#FFE4CC", "Light": "#FFFFFF", "Iris": "#12B8A6"}, OUT, 5000)
sh.trunk(kit, -0.78, 0.42, 0.14, 0.36, 0.5, 0.86, 0, 0.14)
kit.blob((0, -0.36, 0.0), (0.4, 0.38, 0.43))
sh.cheeks(kit, 0.22, -0.56, -0.12, 0.17)
for z in (-0.04, -0.13):  # пухлые губки
    kit.blob((0, -0.8, z), (0.12, 0.07, 0.05))
for z in (0.46, 0.0, -0.46):  # хвост из трёх резных лепестков
    sh.fin(kit, (0, 0.4, z * 0.2), (0, 0.82, z * 0.82), 0.09, 0.15, 0.05, 0, 7, 0.03)
for t in (0.0, 0.33, 0.66, 1.0):  # гребень-ракушка на спине
    sh.fin(kit, (0, -0.3 + 0.42 * t, 0.34 - 0.06 * t), (0, -0.26 + 0.6 * t, 0.62 - 0.12 * t), 0.09, 0.085, 0.05, 0, 5)
sh.pair(kit, (0.28, -0.3, -0.14), (0.6, -0.06, -0.24), 0.09, 0.12, 0.05, 2, 6)
sh.pair(kit, (0.08, 0.02, -0.36), (0.14, 0.16, -0.5), 0.07, 0.08, 0.045, 0, 4)
body = kit.fuse("Body", tris=4100, voxel=0.019, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.48, 0.1), {s: (s * 0.82, -0.6, 0.1) for s in (-1, 1)}, (0.15, 0.17, 0.065))
kit.smile(skin, sh.grin(0.12, -0.235, 1.8), 0.021)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    fins = np.clip(step(0.42, 0.5, y) + step(0.37, 0.43, z) * step(-0.42, -0.36, y) + step(0.34, 0.4, np.abs(x)) * step(-0.36, -0.28, y) + step(-0.38, -0.43, z), 0, 1)
    # Прожилки: крупная сетка и тонкие веточки, одинаковые с обеих сторон.
    q = np.stack([np.abs(x), y, z], 1)
    vein = np.maximum(pk.glowline(noise(q * 2.5, 7), 0.12), pk.glowline(noise(q * 3.4, 21), 0.11) * 0.9) * step(-0.34, -0.24, z) * step(-0.58, -0.5, y)
    color = mix(color, rgb("#8FE6D6"), step(0.1, 0.35, vein) * 0.8)
    color = mix(color, rgb("#10B5A4"), step(0.35, 0.75, vein))
    height -= vein * 0.008
    # Плавники — резьба: бирюзовые бороздки и золотой край.
    a = np.where(y > 0.42, np.arctan2(z, y - 0.2), np.where(z > 0.3, np.arctan2(y + 0.1, z), np.abs(x) * 0 + np.arctan2(y + 0.3, np.abs(x))))
    ray = step(0.1, 0.6, np.cos(a * 22))
    color = mix(color, rgb("#22C4B0"), fins)
    color = mix(color, rgb("#D8FFF2"), fins * ray * 0.9)
    height += fins * ray * 0.008
    gold = step(-0.79, -0.83, y) * step(0.02, -0.02, z)
    gold = np.maximum(gold, step(0.76, 0.79, y))
    color = mix(color, rgb("#FFA41F"), gold)
    color = pk.blush(color, p, (0.34, -0.62, -0.13), 0.09, 0.9, "#FF8F8A")
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.15, 0.95), sh.bend(0.05, 0.6), paint, body)
