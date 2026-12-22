"""Storm Whale — Глубокая синева, Secret. Грозовой кит: на спине живая туча с молниями, на брюшке дождь.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/storm_whale/build.py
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
kit = fishkit.Kit("storm_whale", {"Main": "#4A5FA8", "Light": "#E6F2FF", "Iris": "#FFE23B", "Cloud": "#F2F5FF", "Bolt": "#FFE23B"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.86, 0.2, 0.42, 0.72, 1.08, -0.03, 0.22, 0.75)
kit.blob((0, -0.72, -0.02), (0.5, 0.36, 0.44))
kit.blob((0, -0.86, -0.2), (0.42, 0.24, 0.2))
for s in (-1, 1):
    kit.blob((s * 0.34, -0.72, -0.12), (0.22, 0.24, 0.22))
sh.pair(kit, (0.46, -0.3, -0.28), (0.86, 0.08, -0.44), 0.16, 0.1, 0.055, 2, 8, 0.02)
for s in (-1, 1):
    kit.fin([((s * 0.56 * t, 0.9 + 0.22 * t - 0.14 * t * t, 0.02 + 0.12 * t), 0.15 - 0.065 * t) for t in [k / 8 for k in range(9)]], 0.05, 2)
body = kit.fuse("Body", tris=6600, voxel=0.0225)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.02), {s: (s * 0.86, -0.5, 0.0) for s in (-1, 1)}, (0.125, 0.14, 0.055))
kit.smile(skin, sh.grin(0.24, -0.2, 0.75), 0.02)
rnd = np.random.default_rng(3)
for i in range(26):  # туча
    a, r = rnd.random() * TAU, math.sqrt(rnd.random())
    x, y = math.cos(a) * r * 0.42, -0.12 + math.sin(a) * r * 0.52
    size = 0.17 + 0.09 * (1 - r) + 0.03 * rnd.random()
    kit.blob((x, y, 0.5 + 0.16 * (1 - r * r) + 0.03 * rnd.random()), (size, size, size * 0.82), None, "Cloud")
kit.rigid(kit.fuse("Cloud", tris=3600, voxel=0.022, smooth_iterations=2, group="Cloud", mat="Cloud"), "Body")
for s, y in ((-1, -0.3), (1, 0.05), (-1, 0.24), (1, -0.42)):  # молнии по бокам
    at = Vector((s * 0.46, y, 0.5))
    pts = [at, at + Vector((s * 0.09, 0.07, -0.13)), at + Vector((s * 0.05, -0.03, -0.17)), at + Vector((s * 0.12, 0.05, -0.36))]
    kit.tube([(q, 0.042 - 0.009 * i) for i, q in enumerate(pts)], "Bolt")
kit.rigid(kit.fuse("Bolt", tris=700, voxel=0.017, smooth_iterations=1, group="Bolt", mat="Bolt"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    color = mix(color, rgb("#26306B"), step(0.0, 0.45, z + noise(p * 3, 4) * 0.08) * 0.9)
    belly = step(-0.1, -0.2, z + 0.1 * np.clip(y, 0, 1)) * step(0.75, 0.6, y) * step(0.58, 0.5, ax)
    color = mix(color, rgb(colors["Light"]), belly)
    groove = pk.glowline(np.sin(x * 38), 0.3) * belly * step(-0.98, -0.85, y)
    color = mix(color, rgb("#8FB0E0"), groove * 0.7)
    height -= groove * 0.012
    rain = pk.glowline(np.mod(y * 9 + z * 2, 1) - 0.5, 0.1) * step(0.25, 0.4, np.mod(z * 7 + np.floor(y * 9 + z * 2) * 0.37, 1)) * step(0.8, 0.7, np.mod(z * 7 + np.floor(y * 9 + z * 2) * 0.37, 1))
    side = step(-0.12, -0.04, z) * step(0.3, 0.22, z) * step(-0.42, -0.3, y) * step(0.85, 0.7, y)
    color = mix(color, rgb("#7FE4FF"), rain * side * 0.95)
    tips = np.clip(step(0.68, 0.84, ax) + step(0.36, 0.52, ax) * step(0.85, 0.92, y), 0, 1)
    color = mix(color, rgb("#7FE4FF"), tips * 0.85)
    color = pk.blush(color, p, (0.48, -0.78, -0.12), 0.1, 0.75)
    cloud, bolt = which["Cloud"], which["Bolt"]
    tone = np.tile(rgb("#F4F7FF"), (len(p), 1))
    tone = mix(tone, rgb("#5A628F"), step(0.62, 0.42, z) * 0.9)
    tone = mix(tone, rgb("#FFF2A0"), step(0.35, 0.75, noise(p * 4, 9)) * step(0.7, 0.45, z) * 0.7)
    color[cloud], height[cloud], rough[cloud] = tone[cloud], (noise(p * 9, 2) * 0.006)[cloud], 0.85
    color[bolt], height[bolt], rough[bolt] = rgb("#FFE94A"), 0, 0.15
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.25, 1.2), sh.bend(0.3, 0.95), paint, body)
