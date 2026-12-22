"""Ice Cod — Ледяная впадина, Common. Ледяная треска: морозный узор на боках, усик на подбородке, шарфик.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ice_cod/build.py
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
kit = fishkit.Kit("ice_cod", {"Main": "#8FD0EE", "Light": "#FFFFFF", "Iris": "#4F6BFF", "Scarf": "#FF5A5F"}, OUT, 5000)
sh.trunk(kit, -1.0, 0.76, 0.14, 0.27, 0.52, 0.9, 0, 0.16)
kit.blob((0, -0.72, -0.02), (0.31, 0.29, 0.3))
kit.blob((0, -0.94, -0.08), (0.17, 0.12, 0.1))
kit.tube([((0, -0.92, -0.18), 0.04), ((0, -0.95, -0.3), 0.022)])
for s in (-1, 1):
    kit.blob((s * 0.19, -0.7, -0.1), (0.16, 0.18, 0.16))
sh.pair(kit, (0.26, -0.24, -0.1), (0.52, 0.06, -0.18), 0.085, 0.07)
for y, h in ((-0.14, 0.24), (0.2, 0.18), (0.48, 0.13)):
    sh.fin(kit, (0, y, 0.3 - 0.13 * y), (0, y + 0.14, 0.32 - 0.13 * y + h), 0.13, 0.055)
sh.fin(kit, (0, 0.2, -0.26), (0, 0.38, -0.38), 0.1, 0.05)
for z in (1, 0, -1):
    kit.fin([((0, 0.76 + 0.3 * t, z * 0.17 * t), 0.09 + 0.045 * t) for t in [k / 5 for k in range(6)]], 0.034, 0)
body = kit.fuse("Body", tris=3300, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.66, 0.1), {s: (s * 0.82, -0.56, 0.12) for s in (-1, 1)}, (0.13, 0.15, 0.06))
kit.smile(skin, sh.grin(0.12, -0.09, 1.3), 0.015)
kit.tube([((math.cos(a) * 0.36, -0.36 + 0.03 * math.sin(a), math.sin(a) * 0.37), 0.075) for a in [k / 14 * TAU for k in range(15)]], "Scarf")
kit.tube([((0.3, -0.36, -0.2), 0.075), ((0.42, -0.24, -0.34), 0.075), ((0.46, -0.1, -0.44), 0.06)], "Scarf")
kit.rigid(kit.fuse("Scarf", tris=800, voxel=0.022, smooth_iterations=3, group="Scarf", mat="Scarf"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    rel = z + noise(p * 4, 2) * 0.04
    color = sh.shade(color, rel, "#4B9BD8", colors["Light"], (0.04, 0.28), (-0.03, -0.17))
    for cy, cz, r in ((-0.05, 0.08, 0.15), (0.26, 0.05, 0.12), (0.52, 0.04, 0.085)):  # снежинки
        dy, dz = y - cy, z - cz
        rr, a = np.hypot(dy, dz), np.arctan2(dz, dy)
        ray = pk.glowline(rr * np.sin((np.mod(a + TAU / 12, TAU / 6) - TAU / 12)), 0.009) * step(r, r * 0.9, rr)
        twig = pk.glowline(np.mod(rr / r * 3, 1) - 0.5, 0.16) * step(0.3, 0.2, np.abs(np.mod(a + TAU / 12, TAU / 6) - TAU / 12)) * step(r * 0.95, r * 0.8, rr) * step(r * 0.3, r * 0.4, rr)
        flake = np.clip(ray + twig * 0.8, 0, 1) * step(0.1, 0.16, np.abs(x))
        color = mix(color, rgb("#FFFFFF"), flake)
        height += flake * 0.006
    fins = np.clip(step(0.35, 0.41, z + 0.13 * y) + step(0.3, 0.36, np.abs(x)) * step(-0.24, -0.16, y) + step(0.78, 0.86, y) + step(-0.27, -0.32, z) * step(0.0, 0.1, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 55, "#5AB4F0", "#E6FAFF")
    color = pk.blush(color, p, (0.27, -0.78, -0.1), 0.09, 0.85)
    s = which["Scarf"]
    knit = 0.5 + 0.5 * np.cos(np.arctan2(z, x) * 14 + y * 30)
    tone = mix(np.tile(rgb("#FF5A5F"), (len(p), 1)), rgb("#FFF2E0"), step(0.55, 0.75, knit))
    color[s], height[s], rough[s] = tone[s], (noise(p * 22, 1) * 0.006)[s], 0.9
    return color, height, rough


kit.finish(sh.bones(-0.7, 0.2, 1.1), sh.bend(0.1, 0.75), paint, body)
