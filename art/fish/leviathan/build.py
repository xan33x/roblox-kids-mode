"""Leviathan — Глубокая синева, Monster. Юный Левиафан: корона рогов, светящиеся руны бездны, плавники-паруса.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/leviathan/build.py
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
kit = fishkit.Kit("leviathan", {"Main": "#1F4F78", "Light": "#BFF6FF", "Iris": "#FF4F5E", "Horn": "#F2E4C2"}, OUT, 15000)
AXIS = sh.spline([(0, -0.55, 0.42), (0.02, -0.42, 0.0), (0.1, -0.16, -0.3), (0.2, 0.2, -0.36), (0.02, 0.56, -0.3), (-0.2, 0.86, -0.2), (-0.12, 1.16, -0.02), (0.06, 1.34, 0.22)], 30)
RAD = [0.27 + 0.06 * math.sin(math.pi * min(1, i / 29 * 1.5)) - 0.24 * (i / 29) ** 1.7 for i in range(30)]
kit.tube(list(zip(AXIS, RAD)))
head = Vector((0, -0.66, 0.54))
kit.blob(head, (0.38, 0.36, 0.32))
kit.blob(head + Vector((0, -0.32, -0.08)), (0.29, 0.26, 0.18))
kit.blob(head + Vector((0, -0.28, -0.24)), (0.24, 0.24, 0.1))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.22, -0.12, -0.14)), (0.18, 0.2, 0.16))
    kit.blob(head + Vector((s * 0.11, -0.54, 0.0)), (0.06, 0.06, 0.05))
    kit.fin([(head + Vector((s * (0.1 + 0.055 * k), -0.29 + 0.03 * k, 0.17 + 0.028 * k)), 0.055) for k in range(5)], 0.05, 1)  # брови
    for k in range(4):  # боковые паруса
        d = Vector((s * 0.95, 0.28 + 0.2 * k, 0.5 - 0.3 * k)).normalized()
        base = AXIS[7] + Vector((s * 0.2, 0.03 * k, 0.06))
        kit.fin([(base + d * (0.62 - 0.05 * k) * q, 0.085 + 0.015 * math.sin(math.pi * q)) for q in [j / 7 for j in range(8)]], 0.036, 2 if k > 0 else 1)
        kit.tube([(base, 0.05), (base + d * (0.74 - 0.05 * k), 0.022)])
for i in range(4, 29, 2):
    d = (AXIS[i + 1 if i < 29 else i] - AXIS[i - 1]).normalized()
    up = (Vector((0, 0, 1)) - d * d.z).normalized() if i > 7 else Vector((0, 0.95, 0.3)).normalized()
    size = 0.26 * (1 - 0.6 * i / 29)
    kit.tube([(AXIS[i] + up * RAD[i] * 0.7, 0.085 * (1 - 0.4 * i / 29)), (AXIS[i] + up * (RAD[i] + size * 0.6) + d * 0.06, 0.05 * (1 - 0.4 * i / 29)), (AXIS[i] + up * (RAD[i] + size) + d * 0.13, 0.02)])
for a in (-0.7, 0, 0.7):
    q = Vector((0.1, math.cos(a) * 0.5 + 0.3, math.sin(a) + 0.35)).normalized()
    kit.fin([(AXIS[-1] + q * 0.32 * t, 0.055 + 0.05 * math.sin(math.pi * t)) for t in [k / 5 for k in range(6)]], 0.034, 0)
body = kit.fuse("Body", tris=9600, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0.0, 0.03))), {s: (s * 0.76, -0.64, 0.12) for s in (-1, 1)}, (0.14, 0.145, 0.06))
sh.teeth(kit, skin, [(x, head.z - 0.17 + 0.5 * x * x) for x in (-0.2, -0.13, -0.065, 0.065, 0.13, 0.2)], (0.026, 0.022, 0.055))
for s in (-1, 1):  # корона рогов
    for x, y, L, r in ((0.12, 0.02, 0.42, 0.075), (0.25, 0.1, 0.32, 0.062), (0.33, 0.2, 0.2, 0.05)):
        at = head + Vector((s * x, y, 0.24 - 0.3 * (x - 0.12)))
        kit.tube([(at, r), (at + Vector((s * L * 0.35, L * 0.25, L * 0.6)), r * 0.75), (at + Vector((s * L * 0.3, L * 0.65, L * 1.1)), 0.018)], "Horn")
kit.rigid(kit.fuse("Horn", tris=1500, voxel=0.0175, smooth_iterations=2, group="Horn", mat="Horn"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    a = sh.Spine(p, AXIS, RAD)
    h = np.array(tuple(head), np.float32)
    away = np.linalg.norm(p - h, axis=1)
    trunk = step(1.3, 1.1, a.dist) * step(0.34, 0.44, away)
    color = mix(color, rgb("#0C1F45"), step(-0.2, 0.6, noise(p * 3, 3)) * 0.8)
    color = mix(color, rgb("#2F8FA8"), step(0.3, 0.95, n[:, 2]) * 0.45)
    belly = step(-0.4, -0.65, a.lift) * trunk * step(6, 8, a.k) + step(-0.3, -0.6, n[:, 1]) * trunk * step(8, 6, a.k)
    color = mix(color, rgb("#6FC0D0"), np.clip(belly, 0, 1) * 0.8)
    height -= belly * pk.glowline(np.mod(a.along, 1) - 0.5, 0.13) * 0.01
    ring = np.mod(a.along / 3, 1) - 0.5  # руны: кольцо, точка и засечка через каждые три звена
    q = np.hypot(ring * 0.9, (np.abs(a.side) - 0.72) * 0.42)
    rune = np.maximum(pk.glowline(q - 0.17, 0.035), pk.glowline(q, 0.05)) * step(0.3, 0.45, np.abs(a.side)) * step(-0.35, -0.1, a.lift) * trunk
    color = mix(color, rgb("#38F0FF"), np.clip(rune * 1.3, 0, 1))
    height -= rune * 0.008
    vein = pk.glowline(noise(p * 4.2, 8), 0.05) * step(0.5, 0.3, away) * step(0.08, 0.2, z - h[2] + 0.1)
    color = mix(color, rgb("#38F0FF"), vein * 0.85)
    sail = step(0.42, 0.52, np.abs(x - 0.1)) * step(0.5, 0.42, y) * step(-0.36, -0.28, y)
    color = mix(color, rgb("#5B3FC8"), sail)
    color = mix(color, rgb("#4FF2E6"), sail * step(0.55, 0.85, np.abs(x)))
    spikes = step(1.2, 1.5, a.dist) * step(0.4, 0.46, away) * (1 - sail)
    color = mix(color, rgb("#58F5E8"), spikes)
    color = pk.blush(color, p, (0.36, h[1] - 0.18, h[2] - 0.13), 0.1, 0.7, "#FF6F9A")
    horn = which["Horn"]
    tone = mix(np.tile(rgb(colors["Horn"]), (len(p), 1)), rgb("#B08A5A"), pk.glowline(np.sin(z * 75), 0.4) * 0.7)
    tone = mix(tone, rgb("#FFFBEF"), step(h[2] + 0.45, h[2] + 0.65, z))
    color[horn], height[horn], rough[horn] = tone[horn], 0, 0.4
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.4, 0.2, 1.4, -0.2), sh.bend(0.1, 0.95), paint, body)
