"""Nautilus — Риф, Legendary. Древний наутилус: перламутровая спираль с огненными полосами, капюшон и щупальца.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/nautilus/build.py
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
kit = fishkit.Kit("nautilus", {"Main": "#FFB0A0", "Light": "#FFF4E8", "Iris": "#7F4FFF", "Shell": "#FFF1DC"}, OUT, 15000)
kit.blob((0, -0.52, -0.12), (0.36, 0.34, 0.34))
kit.blob((0, -0.44, 0.18), (0.34, 0.32, 0.2))
sh.cheeks(kit, 0.24, -0.66, -0.16, 0.15)
ARMS = []
for k in range(14):  # щупальца бородой
    a = -math.pi * (0.04 + 0.92 * k / 13)
    c, s = math.cos(a), math.sin(a)
    ring = 0.22 if k % 2 else 0.14
    pts = sh.spline([(c * ring, -0.74, -0.24 + s * ring * 0.6), (c * (ring + 0.1), -0.92, -0.32 + s * (ring + 0.06)), (c * (ring + 0.16), -1.04 + 0.08 * (k % 3), -0.38 + s * (ring + 0.18))], 7)
    kit.tube([(q, 0.062 - 0.004 * i) for i, q in enumerate(pts)])
body = kit.fuse("Body", tris=5200, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.0), {s: (s * 0.84, -0.54, 0.02) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.1, -0.15, 1.8), 0.015)
PATH = sh.coil(kit, (0, 0.24, 0.2), 1.02, 2.1, wide=0.94, flip=1, start=2.55, n=54, tube=0.42)
kit.rigid(kit.fuse("Shell", tris=4200, voxel=0.0235, smooth_iterations=3, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    hood = step(0.06, 0.16, z)
    color = mix(color, rgb("#D8533F"), hood)
    color = mix(color, rgb("#FFE0C0"), pk.freckles(p, 0.1, 5, 0.6) * hood * 0.9)
    arms = step(-0.76, -0.86, y)
    color = mix(color, rgb("#FFF0E0"), arms)
    color = mix(color, rgb("#FF8F70"), arms * step(0.0, 0.5, np.sin((z + y) * 48)) * 0.7)
    color = pk.blush(color, p, (0.34, -0.72, -0.14), 0.085, 0.85)
    t, d = sh.on_path(p, PATH)
    a = np.arctan2(z - 0.2, y - 0.24)
    pearl = mix(mix(np.tile(rgb("#FFF6E4"), (len(p), 1)), rgb("#FFE0F0"), 0.5 + 0.5 * np.sin(a * 3)), rgb("#DDF6FF"), 0.5 + 0.5 * np.sin(t * 30))
    grow = 1.02 * np.exp(-2.1 * (1 - t))
    outer = (np.hypot(y - 0.24, z - 0.2) - 0.58 * grow) / (0.42 * grow)  # 1 — внешний край витка, -1 — у центра
    tongue = np.sin(t * 74 + 0.8 * outer) + 0.9 * outer - 0.35
    fire = step(-0.1, 0.35, tongue) * step(0.4, 0.5, t) * step(1.0, 0.94, t)
    tone = mix(pearl, rgb("#E8502F"), fire)
    tone = mix(tone, rgb("#FFB03C"), pk.glowline(tongue - 0.12, 0.16) * step(0.4, 0.5, t) * step(0.97, 0.88, t) * 0.8)
    tone = mix(tone, rgb("#FFD23A"), step(0.36, 0.2, t) * 0.8)
    seam = pk.glowline(d - 1.07, 0.06) * step(0.95, 0.8, t)
    tone = mix(tone, rgb("#C89058"), seam * 0.55)
    ribs = 0.5 + 0.5 * np.cos(t * 210)
    sh.tint(tone, which, "Shell", color, height, rough, 0.1, (ribs * 0.004 - seam * 0.014).astype(np.float32))
    return color, height, rough


kit.finish(sh.stand(-0.4, 0.6), sh.still, paint, body)
