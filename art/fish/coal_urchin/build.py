"""Coal Urchin — Вулканический разлом, Uncommon. Угольный ёж: шар из шипов с раскалёнными кончиками и добрыми глазами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/coal_urchin/build.py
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
kit = fishkit.Kit("coal_urchin", {"Main": "#33282F", "Light": "#FF9A3A", "Iris": "#FFD23A"}, OUT, 5000)
kit.blob((0, 0, 0), (0.48, 0.46, 0.46))
kit.blob((0, -0.26, 0.0), (0.36, 0.26, 0.32))
sh.cheeks(kit, 0.2, -0.38, -0.08, 0.13)
SPIKES = []
count = 74
for i in range(count):
    h = 1 - 2 * (i + 0.5) / count
    a = i * 2.39996
    d = Vector((math.cos(a) * math.sqrt(1 - h * h), math.sin(a) * math.sqrt(1 - h * h), h))
    if d.y < -0.5:
        continue
    L = 0.42 + 0.09 * math.sin(i * 2.7)
    kit.tube([(d * 0.4, 0.085), (d * (0.42 + L * 0.5), 0.052), (d * (0.44 + L), 0.02)])
    SPIKES.append(tuple(d))
for s in (-1, 1):  # ножки-комочки
    kit.blob((s * 0.2, -0.26, -0.46), (0.11, 0.14, 0.08))
body = kit.fuse("Body", tris=4200, voxel=0.0215, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.14, 0.08), {s: (s * 0.44, -0.9, 0.06) for s in (-1, 1)}, (0.15, 0.165, 0.062))
kit.smile(skin, sh.grin(0.1, -0.12, 1.8), 0.017)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.6)
    r = np.linalg.norm(p, axis=1)
    color = mix(color, rgb("#1F181E"), step(0.0, 0.5, noise(p * 6, 3)) * 0.7)
    face = step(1.05, 0.85, np.hypot(x / 0.36, z / 0.32)) * step(-0.25, -0.35, y)
    crack = pk.glowline(noise(p * 4.2, 7), 0.06) * step(0.6, 0.5, r) * (1 - face)
    hot = np.maximum(crack, step(0.62, 0.92, r + 0.04 * noise(p * 14, 5)))
    color = mix(color, rgb("#D82F1F"), step(0.08, 0.35, hot))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, hot))
    color = mix(color, rgb("#FFF08A"), step(0.78, 1.0, hot))
    height -= crack * 0.012
    color = mix(color, rgb("#5A4048"), face * (1 - crack) * 0.6)
    return pk.blush(color, p, (0.25, -0.47, -0.07), 0.08, 0.95, "#FF6F5A"), height, rough


kit.finish(sh.stand(-0.4, 0.4), sh.still, paint, body)
