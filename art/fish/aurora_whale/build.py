"""Aurora Whale — Ледяная впадина, Secret. Кит-сияние: по телу струится северное сияние, плавники как вуаль.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/aurora_whale/build.py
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
kit = fishkit.Kit("aurora_whale", {"Main": "#16224F", "Light": "#D8FFF2", "Iris": "#5BFFC8"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.86, 0.18, 0.38, 0.7, 1.05, -0.02, 0.22, 0.75)
kit.blob((0, -0.72, -0.02), (0.45, 0.34, 0.4))
kit.blob((0, -0.88, -0.17), (0.36, 0.22, 0.18))
for s in (-1, 1):
    kit.blob((s * 0.31, -0.7, -0.11), (0.2, 0.22, 0.2))
    for k in range(3):  # длинный слоистый плавник
        kit.fin([((s * (0.4 + (0.62 - 0.1 * k) * t), -0.3 + 0.13 * k + 0.4 * t * t + 0.1 * t, -0.2 - 0.12 * t + 0.03 * math.sin(6 * t + k)), 0.13 - 0.03 * t) for t in [j / 8 for j in range(9)]], 0.046, 2)
    kit.fin([((s * 0.68 * t, 0.88 + 0.3 * t - 0.12 * t * t, 0.02 + 0.16 * t), 0.17 - 0.07 * t) for t in [k / 9 for k in range(10)]], 0.05, 2)
for k in range(9):  # гребень-вуаль
    t = k / 8
    y = -0.35 + 1.0 * t
    kit.fin([((0, y + 0.1 * q, 0.5 - 0.23 * t + (0.16 + 0.07 * math.sin(t * 9)) * (1 - 0.5 * t) * q), 0.1 - 0.02 * q) for q in (0, 0.5, 1)], 0.036, 0)
body = kit.fuse("Body", tris=9200, voxel=0.0215)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.02), {s: (s * 0.86, -0.5, 0.02) for s in (-1, 1)}, (0.125, 0.14, 0.055))
kit.smile(skin, sh.grin(0.2, -0.17, 0.9), 0.019)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    color = mix(color, rgb("#2B1F6B"), step(-0.2, 0.7, noise(p * 2.4, 3)) * 0.8)
    glow = np.zeros((len(p), 3), np.float32)
    power = np.zeros(len(p), np.float32)
    for c, w, a, f, tint in ((0.24, 0.14, 0.09, 5.0, "#3BFFA8"), (0.1, 0.11, 0.08, 6.2, "#3BE0FF"), (-0.02, 0.09, 0.07, 7.1, "#A86BFF"), (0.36, 0.08, 0.06, 5.6, "#FF7FD8")):
        d = z - (c - 0.18 * np.clip(y, 0, 1)) - a * np.sin(y * f + c * 20) - 0.03 * np.sin(y * 17)
        up = np.where(d > 0, np.exp(-((d / w) ** 2)), np.exp(-((d / (w * 0.22)) ** 2)))  # резкий низ, мягкий верх
        up = up * (0.75 + 0.25 * np.sin(y * 60 + c * 9))
        glow += rgb(tint) * up[:, None]
        power = np.maximum(power, up)
    reach = step(-0.98, -0.6, y) * step(1.15, 0.8, y)
    k = np.clip(power * reach * 1.1, 0, 1)
    color = color * (1 - k[:, None]) + np.clip(glow * 1.05, 0, 1) * k[:, None]
    belly = step(-0.16, -0.25, z + 0.1 * np.clip(y, 0, 1)) * step(0.7, 0.55, y) * step(0.5, 0.42, ax)
    color = mix(color, rgb(colors["Light"]), belly * 0.9)
    groove = pk.glowline(np.sin(x * 40), 0.3) * belly
    color = mix(color, rgb("#7FD8D0"), groove * 0.7)
    height -= groove * 0.011
    stars = pk.freckles(p, 0.075, 5, 0.3) * (1 - belly) * (1 - k)
    color = mix(color, rgb("#FFFFFF"), stars)
    veil = np.clip(step(0.44, 0.6, ax) + step(0.16, 0.3, ax) * step(0.86, 0.95, y), 0, 1)
    hue = np.mod(ax * 1.4 + y * 0.4, 1.0)
    tone = mix(mix(np.tile(rgb("#2FE8A8"), (len(p), 1)), rgb("#3FC8FF"), step(0.2, 0.5, hue)), rgb("#B06BFF"), step(0.5, 0.95, hue))
    color = color * (1 - 0.85 * veil[:, None]) + tone * 0.85 * veil[:, None]
    ray = 0.5 + 0.5 * np.cos(y * 60 - ax * 20)
    color = mix(color, rgb("#EFFFFA"), veil * ray * 0.35)
    height += veil * ray * 0.005
    return pk.blush(color, p, (0.45, -0.78, -0.11), 0.095, 0.7, "#FF7FC8"), height, rough


def weights(co):
    k = fishkit.smooth(0.3, 0.95, co.y) if abs(co.x) < 0.5 or co.y > 0.75 else 0.0
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.bones(-0.7, 0.25, 1.25), weights, paint, body)
