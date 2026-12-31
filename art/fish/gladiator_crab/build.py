"""Gladiator Crab — Затонувший город, Rare. Краб-гладиатор: бронзовый шлем с алым гребнем, в одной клешне — круглый щит.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/gladiator_crab/build.py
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
kit = fishkit.Kit("gladiator_crab", {"Main": "#3F78F5", "Light": "#FFE4CC", "Iris": "#FFC83A", "Bronze": "#D9822B", "Crest": "#F0322F"}, OUT, 5000)
kit.blob((0, 0, 0.0), (0.62, 0.43, 0.33))
kit.blob((0, 0.0, 0.2), (0.5, 0.4, 0.36))
sh.cheeks(kit, 0.3, -0.28, 0.0, 0.18)
for s in (-1, 1):
    for k in range(3):
        y = -0.02 + k * 0.17
        kit.tube([((s * 0.48, y, -0.1), 0.085), ((s * (0.84 - k * 0.03), y + 0.06 + k * 0.05, 0.0), 0.075), ((s * (0.96 - k * 0.05), y + 0.1 + k * 0.08, -0.4), 0.04)])
# Одна клешня поднята, другая держит щит — с той стороны, откуда рыбу снимают для карточки.
kit.tube([((0.5, -0.2, 0.02), 0.12), ((0.8, -0.34, 0.04), 0.11), ((0.9, -0.5, 0.16), 0.13)])
kit.blob((0.92, -0.62, 0.32), (0.23, 0.2, 0.26))
kit.tube([((1.03, -0.68, 0.48), 0.12), ((1.1, -0.74, 0.7), 0.09), ((1.02, -0.78, 0.84), 0.045)])
kit.tube([((0.82, -0.7, 0.48), 0.11), ((0.74, -0.78, 0.66), 0.08), ((0.8, -0.8, 0.78), 0.045)])
kit.tube([((-0.5, -0.2, 0.02), 0.12), ((-0.8, -0.34, -0.02), 0.11), ((-0.94, -0.44, -0.04), 0.14)])
body = kit.fuse("Body", tris=2150, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.0, 0.18), {s: (s * 0.5, -0.86, 0.04) for s in (-1, 1)}, (0.155, 0.175, 0.065))
kit.smile(skin, sh.grin(0.13, -0.05, 1.2), 0.03)

# --- Шлем: купол с вырезом для лица, козырёк, нащёчники, гребень ---
HC, HR = Vector((0, 0.0, 0.2)), (0.56, 0.47, 0.44)


def helmet(u, v):
    """Скорлупа шлема: u — вокруг, v — от края к макушке; спереди вырез."""
    a, e = (u - 0.5) * TAU, v * math.pi / 2
    if abs(a) < 0.86 and e < 0.84:
        return None
    return HC + Vector((math.sin(a) * math.cos(e) * HR[0], -math.cos(a) * math.cos(e) * HR[1], math.sin(e) * HR[2]))


sh.sheet(kit, helmet, 40, 12, 0.055, "Bronze")
kit.tube([(HC + Vector((math.sin(a) * HR[0] * 0.86, -math.cos(a) * HR[1] * 0.78 - 0.07, HR[2] * 0.8)), 0.06) for a in [-0.95 + 1.9 * k / 10 for k in range(11)]], "Bronze")  # козырёк
kit.tube([(HC + Vector((math.sin(a) * HR[0], -math.cos(a) * HR[1], 0)) * 1.03, 0.065) for a in [0.9 + (TAU - 1.8) * k / 24 for k in range(25)]], "Bronze")  # кант
for s in (-1, 1):
    kit.fin([((s * (0.47 - 0.05 * t), -0.3 - 0.06 * t, 0.2 - 0.26 * t), 0.12 - 0.03 * t) for t in (0, 0.33, 0.66, 1)], 0.055, 0, "Bronze")
kit.tube([(HC + Vector((0, math.sin(a) * HR[1] * 1.08, math.cos(a) * HR[2] * 1.1)), 0.07) for a in [-1.0 + 2.5 * k / 12 for k in range(13)]], "Bronze")
# Щит: тарелка с ободом и шишкой, смотрит вперёд и чуть в сторону.
SC, SN = Vector((-1.02, -0.6, -0.04)), Vector((-0.62, -0.78, 0.1)).normalized()
SU = Vector((0, 0, 1)).cross(SN).normalized()
SV, SR = SN.cross(SU), 0.94
FORM = [(-0.05, 0.4), (0.0, 0.44), (0.07, 0.43), (0.05, 0.36), (0.1, 0.22), (0.12, 0.13), (0.2, 0.1), (0.22, 0.03)]
SEG = 40
verts = [SC + SN * h + (SU * math.cos(i / SEG * TAU) + SV * math.sin(i / SEG * TAU)) * r * SR for h, r in FORM for i in range(SEG)]
faces = [tuple(range(SEG)), tuple(range(SEG * (len(FORM) - 1), SEG * len(FORM)))]
faces += [(SEG * j + i, SEG * j + (i + 1) % SEG, SEG * j + SEG + (i + 1) % SEG, SEG * j + SEG + i) for j in range(len(FORM) - 1) for i in range(SEG)]
kit.make("_Bronze", verts, faces, "Main")
kit.rigid(kit.fuse("Bronze", tris=1700, voxel=0.0205, smooth_iterations=2, group="Bronze", mat="Bronze"), "Body")
for k in range(19):  # щётка гребня: высокая, от лба до затылка
    a = -0.95 + 2.5 * k / 18
    d = Vector((0, math.sin(a), math.cos(a)))
    long = 0.2 + 0.1 * math.sin(math.pi * k / 18)
    at = HC + Vector((0, d.y * HR[1] * 1.1, d.z * HR[2] * 1.14))
    kit.fin([(at + d * long * t, 0.075) for t in (0.1, 0.4, 0.7, 1)], 0.085, 0, "Crest")
kit.rigid(kit.fuse("Crest", tris=440, voxel=0.022, smooth_iterations=1, group="Crest", mat="Crest"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    ax = np.abs(x)
    color = mix(color, rgb(colors["Light"]), step(-0.14, -0.19, z) * step(0.58, 0.48, ax))
    face = step(-0.2, -0.3, y) * step(-0.15, -0.12, z) * step(0.44, 0.4, ax)
    color = mix(color, rgb("#8CC4FF"), face)
    claw = step(0.76, 0.8, x) * step(0.06, 0.14, z)
    color = mix(color, rgb("#5BA0FF"), claw * 0.7)
    color = mix(color, rgb(colors["Light"]), claw * step(0.62, 0.68, z))
    color = mix(color, rgb("#22D0C0"), step(0.6, 0.64, ax) * step(-0.14, -0.08, y) * step(-0.16, -0.22, z))
    color = pk.blush(color, p, (0.36, -0.46, 0.0), 0.095, 0.95, "#FF7FA8")
    # Бронза: светлые канты, бирюзовая патина в складках, на щите — волны и солнце.
    metal = np.tile(rgb("#E07F22"), (len(p), 1))
    patina = step(0.12, 0.2, noise(p * 3.0, 8)) * step(0.6, 0.35, n[:, 2])
    metal = mix(metal, rgb("#2CBFA4"), patina * 0.9)
    q = p - np.array(tuple(SC), np.float32)
    u, v, h = (q @ np.array(tuple(axis), np.float32) for axis in (SU, SV, SN))
    r, a = np.hypot(u, v) / SR, np.arctan2(v, u)
    disc = step(0.5, 0.48, r) * step(0.3, 0.27, np.abs(h)) * step(-0.62, -0.66, x)
    plate = np.tile(rgb("#E07F22"), (len(p), 1))
    plate = mix(plate, rgb("#12A89A"), step(0.35, 0.34, r) * step(0.15, 0.16, r))
    plate = mix(plate, rgb("#FFE4CC"), step(0.35, 0.34, r) * step(0.15, 0.16, r) * step(0.3, 0.5, np.cos(a * 8)))
    plate = mix(plate, rgb("#FFB23E"), np.maximum(step(0.36, 0.38, r), step(0.14, 0.12, r)))
    metal = metal * (1 - disc[:, None]) + plate * disc[:, None]
    e = p - np.array(tuple(HC), np.float32)
    edge = step(0.075, 0.06, np.abs(e[:, 2])) * step(0.42, 0.46, np.hypot(e[:, 0] / 1.2, e[:, 1])) * (1 - disc)
    metal = mix(metal, rgb("#FFB23E"), edge)
    sh.tint(metal, which, "Bronze", color, height, rough, 0.12)
    s = np.arctan2(e[:, 1] / HR[1], e[:, 2] / HR[2])
    brush = mix(np.tile(rgb("#E8262E"), (len(p), 1)), rgb("#FF6B4A"), step(0.0, 0.5, np.cos(s * 19)))
    sh.tint(brush, which, "Crest", color, height, rough, 0.5)
    return color, height, rough


kit.finish(sh.stand(-0.3, 0.6), sh.still, paint, body)
