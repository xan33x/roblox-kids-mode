"""Molten Megalodon — Вулканический разлом, Mythic. Расплавленный мегалодон: базальтовая броня, лава в трещинах и пасти.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/molten_megalodon/build.py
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
kit = fishkit.Kit("molten_megalodon", {"Main": "#463238", "Light": "#FFB05A", "Iris": "#FFD23B", "Plate": "#2A2026"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.86, 0.2, 0.4, 0.6, 1.0, 0, 0.18)
kit.blob((0, -0.84, 0.08), (0.38, 0.3, 0.26))
kit.blob((0, -0.8, -0.24), (0.34, 0.28, 0.13))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.64, -0.12), (0.22, 0.24, 0.22))
    kit.fin([((s * (0.13 + 0.05 * k), -0.76 + 0.03 * k, 0.37 + 0.015 * k), 0.06) for k in range(5)], 0.055, 1)
sh.pair(kit, (0.4, -0.26, -0.22), (0.86, 0.16, -0.42), 0.2, 0.07, 0.056, 2, 9)
sh.pair(kit, (0.18, 0.42, -0.22), (0.34, 0.6, -0.32), 0.1, 0.05, 0.045)
sh.fin(kit, (0, -0.1, 0.42), (0, 0.24, 0.92), 0.22, 0.07, 0.055, 0, 9)
sh.fin(kit, (0, 0.84, 0.04), (0, 1.28, 0.6), 0.2, 0.07, 0.052, 0, 9)
sh.fin(kit, (0, 0.86, -0.04), (0, 1.14, -0.42), 0.17, 0.065, 0.05)
body = kit.fuse("Body", tris=7600, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.14), {s: (s * 0.84, -0.54, 0.1) for s in (-1, 1)}, (0.145, 0.15, 0.065))
kit.smile(skin, [(0.3 * k / 6, -0.13 + 0.55 * (0.3 * k / 6) ** 2) for k in range(-6, 7)], 0.022)
sh.teeth(kit, skin, [(x, -0.16 + 0.55 * x * x) for x in (-0.25, -0.17, -0.085, 0.0, 0.085, 0.17, 0.25)], (0.032, 0.026, 0.062))
plates = []
rnd = np.random.default_rng(8)
for i in range(22):  # базальтовые плиты
    y = -0.5 + 1.25 * rnd.random()
    a = (rnd.random() - 0.5) * 2.4
    o = Vector((math.sin(a) * 2, y, math.cos(a) * 2))
    hit = skin.ray_cast(o, Vector((-math.sin(a), 0, -math.cos(a))))[0]
    if hit is None or hit.z > 0.52 or abs(hit.x) > 0.55:
        continue
    out = Vector((math.sin(a), 0, math.cos(a)))
    side = Vector((0, 1, 0))
    up = out.cross(side)
    r, turn = 0.1 + 0.05 * rnd.random(), rnd.random()
    verts = [hit + out * h + (side * math.cos(q * TAU / 6 + turn) * 1.15 + up * math.sin(q * TAU / 6 + turn)) * r * k for h, k in ((-0.05, 1.0), (0.05, 0.86)) for q in range(6)]
    faces = [tuple(range(6)), tuple(range(6, 12))] + [(q, (q + 1) % 6, 6 + (q + 1) % 6, 6 + q) for q in range(6)]
    o = kit.make("_plate", verts, faces, "Plate")
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    plates.append(o)
plate = kit.join(plates, "Plates")
WEIGHTS = sh.bend(0.1, 0.9)
sh.follow(kit, plate, WEIGHTS)


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.6)
    color = mix(color, rgb("#241A20"), step(-0.05, 0.5, noise(p * 4, 3)) * 0.8)
    belly = step(-0.16, -0.34, z + noise(p * 3, 5) * 0.06) * step(0.62, 0.54, ax)
    glow = belly * (0.55 + 0.4 * noise(p * 5, 6))
    k = np.maximum(np.maximum(lava(p, 3.4, 0.07, 10), lava(p, 6.5, 0.04, 14) * 0.7), np.clip(glow, 0, 0.92))
    k = np.maximum(k, step(0.1, 0.02, np.abs(z + 0.13 - 0.55 * x * x)) * step(-0.86, -0.95, y) * step(0.36, 0.3, ax) * 0.8)
    color = heat(color, k)
    height -= lava(p, 3.4, 0.07, 10) * 0.014
    rough = np.where(k > 0.4, 0.2, rough)
    tips = np.clip(step(0.62, 0.86, ax) + step(0.66, 0.92, z) * step(0.5, 0.3, y) + step(0.36, 0.56, np.abs(z)) * step(0.98, 1.14, y), 0, 1)
    color = heat(color, np.where(tips > 0.05, np.maximum(tips, k), 0))
    color = pk.blush(color, p, (0.42, -0.76, -0.12), 0.1, 0.65, "#FF5F4A")
    m = which["Plates"]
    tone = mix(np.tile(rgb("#3A2E36"), (len(p), 1)), rgb("#6B5560"), step(-0.2, 0.5, noise(p * 9, 2)))
    color[m], height[m], rough[m] = tone[m], (noise(p * 16, 4) * 0.006)[m], 0.75
    sh.white(which, "Teeth", color, height, "#FFF6E0")
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.25, 1.3), WEIGHTS, paint, body)
