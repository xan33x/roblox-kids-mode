"""Bat Minnow — The Underworld, Common. Малёк — летучая мышь: перепончатые крылья вместо плавников, большие уши и один клычок.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/bat_minnow/build.py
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
from fishkit import mix, rgb, step  # noqa: E402

kit = fishkit.Kit("bat_minnow", {"Main": "#6A3FB8", "Light": "#F6C9FF", "Iris": "#FFC21F"}, OUT, 5000)
sh.trunk(kit, -0.74, 0.5, 0.15, 0.26, 0.6, 0.85, 0.02, 0.26, 0.8)
kit.blob((0, -0.44, 0.06), (0.35, 0.34, 0.35))
sh.cheeks(kit, 0.17, -0.62, -0.08, 0.14)
kit.tube([((0, 0.4, 0.02), 0.12), ((0, 0.72, 0.04), 0.07)])
sh.forked(kit, 0.7, 0.42, 0.34, 0.1, 0.05, 0.04, 1.3, 0.045)
for s in (-1, 1):
    sh.fin(kit, (s * 0.18, -0.36, 0.34), (s * 0.34, -0.3, 0.72), 0.13, 0.05, 0.05, 1, 7)  # уши
    for k in range(4):  # крыло: пальцы и перепонка
        t = k / 3
        tip = (s * (1.02 - 0.34 * t), -0.28 + 0.72 * t, 0.62 - 0.5 * t)
        kit.tube([((s * 0.28, -0.14 + 0.1 * t, 0.06), 0.05), (tip, 0.032)])
        if k < 3:
            u = (k + 0.5) / 3
            end = (s * (0.84 - 0.3 * u), -0.24 + 0.66 * u, 0.5 - 0.42 * u)
            sh.fin(kit, (s * 0.3, -0.1 + 0.1 * u, 0.06), end, 0.1, 0.13, 0.03, 2, 6)
sh.fin(kit, (0, -0.02, 0.32), (0, 0.24, 0.46), 0.1, 0.07, 0.045, 0, 5)
body = kit.fuse("Body", tris=4100, voxel=0.0195, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.46, 0.1), {s: (s * 0.68, -0.74, 0.06) for s in (-1, 1)}, (0.13, 0.15, 0.056))
kit.smile(skin, sh.grin(0.1, -0.1, 2.0), 0.019)
sh.teeth(kit, skin, [(0.055, -0.13)], (0.028, 0.02, 0.05))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    color = mix(color, rgb("#3E2288"), step(0.12, 0.32, z) * step(0.34, 0.28, ax))
    color = mix(color, rgb(colors["Light"]), step(-0.08, -0.2, z) * step(0.36, 0.3, ax) * step(0.62, 0.5, y))
    wing = step(0.3, 0.38, ax) * step(-0.42, -0.36, y)
    color = mix(color, rgb("#FF6FD0"), wing * 0.95)
    a = np.arctan2(y + 0.14, ax - 0.2)
    color = mix(color, rgb("#5A2AA0"), wing * step(0.55, 0.9, np.cos((a + 0.2) * 12)))
    color = mix(color, rgb("#FF8FDC"), step(0.45, 0.52, z) * step(-0.33, -0.36, y))
    tail = step(0.74, 0.84, y)
    color = mix(color, rgb("#FF6FD0"), tail)
    color = mix(color, rgb("#FFD24A"), step(1.02, 1.08, y))
    sh.white(which, "Teeth", color, height)
    return pk.blush(color, p, (0.24, -0.68, -0.04), 0.085, 0.9, "#FF7FB0"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.15), sh.bend(0.2, 0.85), paint, body)
