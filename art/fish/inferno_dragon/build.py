"""Inferno Dragon — Вулканический разлом, Mythic. Дракончик инферно: крылья-языки пламени, рога, огненная грива и смешной пузик.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/inferno_dragon/build.py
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
kit = fishkit.Kit("inferno_dragon", {"Main": "#D8302F", "Light": "#FFD86B", "Iris": "#FFE04A", "Wing": "#FF8A2E", "Horn": "#3A2430", "Fire": "#FFB02E"}, OUT, 15000)
kit.blob((0, 0.12, -0.12), (0.4, 0.42, 0.42))
kit.blob((0, 0.02, 0.12), (0.31, 0.3, 0.28))
kit.tube([((0, -0.02, 0.2), 0.22), ((0, -0.16, 0.44), 0.2)])
HEAD = Vector((0, -0.3, 0.62))
kit.blob(HEAD, (0.36, 0.35, 0.31))
kit.blob(HEAD + Vector((0, -0.3, -0.09)), (0.25, 0.23, 0.17))
sh.cheeks(kit, 0.22, HEAD.y - 0.12, HEAD.z - 0.12, 0.17)
for s in (-1, 1):
    kit.blob(HEAD + Vector((s * 0.1, -0.5, -0.03)), (0.055, 0.05, 0.048))
    kit.fin([(HEAD + Vector((s * (0.3 + 0.24 * t), 0.08 + 0.12 * t, 0.02 + 0.06 * t)), 0.09 - 0.05 * t) for t in [k / 4 for k in range(5)]], 0.045, 1)  # ушки
    kit.tube([((s * 0.28, -0.04, 0.04), 0.12), ((s * 0.42, -0.24, -0.04), 0.095), ((s * 0.36, -0.4, 0.0), 0.09)])
    kit.blob((s * 0.3, 0.14, -0.36), (0.2, 0.27, 0.22))
    kit.blob((s * 0.34, -0.08, -0.54), (0.16, 0.25, 0.09))
    for k in (-1, 0, 1):
        kit.blob((s * 0.34 + 0.095 * k, -0.3, -0.55), (0.055, 0.075, 0.055))
        kit.tube([((s * 0.36 + 0.055 * k, -0.44, 0.0), 0.05), ((s * 0.36 + 0.07 * k, -0.53, -0.01), 0.024)])
TAIL = sh.spline([(0, 0.4, -0.3), (0.05, 0.74, -0.42), (0.2, 1.04, -0.3), (0.16, 1.22, -0.02)], 13)
kit.tube([(q, 0.22 - 0.0135 * i) for i, q in enumerate(TAIL)])
body = kit.fuse("Body", tris=7200, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(HEAD + Vector((0, 0.02, 0.04))), {s: (s * 0.66, -0.74, 0.1) for s in (-1, 1)}, (0.14, 0.155, 0.06))
kit.smile(skin, sh.grin(0.18, HEAD.z - 0.17, 0.9), 0.018)
sh.teeth(kit, skin, [(-0.12, HEAD.z - 0.19), (0.12, HEAD.z - 0.19)], (0.024, 0.02, 0.05))
WEIGHTS = sh.bend(0.5, 1.0)
for s in (-1, 1):  # крылья: пальцы и перепонка-пламя
    root = Vector((s * 0.2, 0.28, 0.2))
    elbow = root + Vector((s * 0.34, 0.12, 0.42))
    kit.tube([(root, 0.085), (elbow, 0.065)], "Wing")
    tips = [elbow + Vector((s * x, y, z)) for x, y, z in ((0.34, 0.1, 0.4), (0.62, 0.18, 0.1), (0.62, 0.24, -0.26), (0.38, 0.26, -0.5))]
    for t in tips:
        kit.tube([(elbow, 0.055), (elbow.lerp(t, 0.6), 0.045), (t, 0.02)], "Wing")
    chain = [*tips, root + Vector((s * 0.06, 0.12, -0.18))]
    for a, b in zip(chain, chain[1:]):
        for i in range(1, 6):
            for j in range(1, 6):
                q = a.lerp(b, i / 6)
                k = j / 6 * (0.98 - 0.24 * math.sin(math.pi * i / 6))
                kit.blob(elbow.lerp(q, k), (0.062, 0.03, 0.062), None, "Wing")
wing = kit.fuse("Wing", tris=3300, voxel=0.0185, smooth_iterations=2, group="Wing", mat="Wing")
kit.rigid(wing, "Body")
for s in (-1, 1):  # рога
    pts = sh.spline([HEAD + Vector((s * 0.15, 0.06, 0.24)), HEAD + Vector((s * 0.26, 0.2, 0.42)), HEAD + Vector((s * 0.26, 0.38, 0.54))], 7)
    kit.tube([(q, 0.075 * (1 - i / 7) + 0.014) for i, q in enumerate(pts)], "Horn")
for k in range(4):  # шипы
    kit.tube([((0, 0.34 + 0.07 * k, 0.24 - 0.17 * k), 0.07), ((0, 0.5 + 0.06 * k, 0.33 - 0.17 * k), 0.02)], "Horn")
horn = kit.fuse("Horn", tris=900, voxel=0.0165, smooth_iterations=1, group="Horn", mat="Horn")
kit.rigid(horn, "Body")
for i, L in ((3, 0.16), (6, 0.15), (9, 0.13)):  # огоньки на хвосте и кисточка
    kit.blob(TAIL[i] + Vector((0, 0.02, 0.17)), (0.05, 0.05, 0.05), None, "Fire")
    kit.tube([(TAIL[i] + Vector((0, 0, 0.12)), 0.065), (TAIL[i] + Vector((0, 0.05, 0.12 + L)), 0.016)], "Fire")
for r, dz in ((0.1, 0.0), (0.135, 0.1), (0.11, 0.21), (0.07, 0.32), (0.03, 0.42)):
    kit.blob(TAIL[-1] + Vector((0.02 * math.sin(dz * 14), 0.02, dz)), (r, r, r * 1.1), None, "Fire")
fire = kit.fuse("Fire", tris=1100, voxel=0.0165, smooth_iterations=2, group="Fire", mat="Fire")
sh.follow(kit, fire, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    color = mix(color, rgb("#8F1A2A"), step(-0.05, 0.5, noise(p * 4, 3)) * 0.6)
    belly = step(-0.15, -0.5, n[:, 1]) * step(0.27, 0.19, np.abs(x)) * step(0.4, 0.3, z) * step(-0.52, -0.42, z)
    color = mix(color, rgb(colors["Light"]), belly)
    plate = pk.glowline(np.mod(z / 0.1, 1) - 0.5, 0.11) * belly
    color = mix(color, rgb("#E8903A"), plate * 0.8)
    height -= plate * 0.01
    d = sh.scales(y + 0.6 * np.abs(x), z, 0.1)
    back = (1 - belly) * step(HEAD.y + 0.18, HEAD.y + 0.3, y)
    color = mix(color, rgb("#FF7A3A"), step(0.26, 0.04, d) * back * 0.8)
    height -= step(0.4, 0.52, d) * back * 0.006
    vein = pk.glowline(noise(p * 4, 9), 0.035) * (1 - belly) * step(HEAD.y + 0.1, HEAD.y + 0.2, y)
    color = mix(color, rgb("#FFD23A"), vein * 0.85)
    snout = step(HEAD.y - 0.32, HEAD.y - 0.44, y) * step(HEAD.z - 0.2, HEAD.z - 0.1, z)
    color = mix(color, rgb("#FF8A4A"), snout * 0.6)
    claws = np.clip(step(-0.34, -0.38, y) * step(-0.5, -0.54, z) + step(-0.48, -0.52, y) * step(0.12, 0.06, z), 0, 1)
    color = mix(color, rgb("#FFF0C8"), claws)
    color = pk.blush(color, p, (0.33, HEAD.y - 0.22, HEAD.z - 0.1), 0.095, 0.85, "#FF8F7A")
    t = np.clip((np.abs(x) - 0.25) / 0.85 + 0.09 * np.sin(z * 24), 0, 1)
    tone = mix(np.tile(rgb("#B8202A"), (len(p), 1)), rgb("#FF6A1F"), step(0.05, 0.4, t))
    tone = mix(tone, rgb("#FFC22E"), step(0.4, 0.72, t))
    tone = mix(tone, rgb("#FFF9C0"), step(0.78, 1.0, t))
    sh.tint(tone, which, "Wing", color, height, rough, 0.22)
    tone = mix(np.tile(rgb("#3A2430"), (len(p), 1)), rgb("#FFB03C"), step(0.1, 0.9, n[:, 2]) * 0.25)
    tone = mix(tone, rgb("#8F6A5A"), pk.glowline(np.sin((z + y) * 50), 0.3) * 0.5)
    sh.tint(tone, which, "Horn", color, height, rough, 0.25)
    sh.white(which, "Teeth", color, height)
    t = np.where(y > 1.05, (z - TAIL[-1].z) / 0.42, 0.55)
    tone = mix(mix(np.tile(rgb("#FFFBD0"), (len(p), 1)), rgb("#FFC22E"), step(0.0, 0.4, t)), rgb("#FF4F1F"), step(0.45, 1.0, t))
    sh.tint(tone, which, "Fire", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.bones(-0.2, 0.45, 1.3, -0.1), WEIGHTS, paint, body)
