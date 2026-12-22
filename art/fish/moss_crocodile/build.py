"""Moss Crocodile — Джунгли водорослей, Mythic. Древний крокодил: на спине целый сад, мох, папоротник и светящиеся цветы.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/moss_crocodile/build.py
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
kit = fishkit.Kit("moss_crocodile", {"Main": "#5F8F4F", "Light": "#FFF3C0", "Iris": "#7FFF5A", "Moss": "#6FD04A", "Bloom": "#FF7FD0"}, OUT, 15000)
AXIS = sh.spline([(0, -0.3, 0.02), (0, 0.1, 0.04), (0.02, 0.5, 0.0), (0.14, 0.86, -0.06), (0.02, 1.22, -0.08), (-0.16, 1.5, -0.02)], 21)
RAD = [0.33 - 0.27 * (i / 20) ** 1.15 for i in range(21)]
for q, r in zip(AXIS, RAD):
    kit.blob(q, (r * 1.12, 0.12, r * 0.86))
kit.blob((0, -0.48, 0.12), (0.34, 0.34, 0.27))
for k in range(9):
    t = k / 8
    w = 0.27 - 0.09 * t + 0.045 * (t > 0.8)
    kit.blob((0, -0.66 - 0.56 * t, 0.12 + 0.01 * t), (w, 0.1, 0.09))
    kit.blob((0, -0.64 - 0.52 * t, -0.04 - 0.05 * t), (w * 0.94, 0.1, 0.065))
for s in (-1, 1):
    kit.blob((s * 0.19, -0.5, 0.33), (0.135, 0.15, 0.13))
    kit.blob((s * 0.09, -1.2, 0.21), (0.055, 0.06, 0.05))
    kit.blob((s * 0.26, -0.48, 0.0), (0.16, 0.2, 0.15))
    for y, f in ((-0.1, -0.16), (0.56, 0.08)):
        kit.tube([((s * 0.28, y, -0.06), 0.16), ((s * 0.52, y + f * 0.4, -0.12), 0.13), ((s * 0.56, y + f, -0.36), 0.115)])
        for k in (-1, 0, 1):
            kit.tube([((s * 0.56 + 0.08 * k, y + f - 0.08, -0.41), 0.05), ((s * 0.56 + 0.1 * k, y + f - 0.18, -0.43), 0.022)])
for i in range(8, 21):  # гребень хвоста
    kit.tube([(AXIS[i] + Vector((0, 0, RAD[i] * 0.6)), 0.06), (AXIS[i] + Vector((0, 0.05, RAD[i] * 0.86 + 0.13)), 0.022)])
body = kit.fuse("Body", tris=7600, voxel=0.0215, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.3), {s: (s * 0.7, -0.64, 0.24) for s in (-1, 1)}, (0.12, 0.13, 0.052))
made = []
for s in (-1, 1):
    for k in range(7):
        t = k / 6
        made.append(kit.ellipsoid("_tooth", (s * (0.245 - 0.085 * t), -0.68 - 0.5 * t, 0.035 if k % 2 else -0.0), (0.024, 0.026, 0.05), "Shine", None, 7, 4))
kit.rigid(kit.join(made, "Teeth"), "Body")
rnd = np.random.default_rng(4)
for i in range(26):  # мох подушками
    y, a = -0.3 + 1.0 * rnd.random(), (rnd.random() - 0.5) * 1.5
    hit = skin.ray_cast(Vector((math.sin(a) * 0.34, y, 3)), Vector((0, 0, -1)))[0]
    r = 0.075 + 0.06 * rnd.random()
    kit.blob(hit, (r, r, r * 0.6), None, "Moss")
for x, y, L in ((-0.16, -0.12, 0.34), (0.14, 0.1, 0.4), (-0.1, 0.36, 0.34), (0.1, 0.56, 0.26), (0.02, -0.02, 0.3)):  # папоротники
    hit = skin.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))[0]
    pts = sh.spline([hit, hit + Vector((x * 0.6, 0.06, L * 0.6)), hit + Vector((x * 1.8, 0.2, L)), hit + Vector((x * 2.4, 0.32, L * 0.86))], 9)
    kit.tube([(q, 0.03) for q in pts], "Moss")
    for j in range(1, 9):
        w = 0.13 * math.sin(math.pi * min(1, j / 8 * 0.86 + 0.12))
        for m in (-1, 1):
            kit.tube([(pts[j], 0.03), (pts[j] + Vector((m * w, 0.03, 0.01)), 0.02)], "Moss")
moss = kit.fuse("Moss", tris=2700, voxel=0.0175, smooth_iterations=1, group="Moss", mat="Moss")
kit.rigid(moss, "Body")
BLOOMS = []
for x, y in ((0.2, -0.2), (-0.2, 0.14), (0.18, 0.36), (-0.04, 0.66)):
    hit = skin.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))[0] + Vector((0, 0, 0.1))
    BLOOMS.append(tuple(hit))
    for k in range(5):
        a = k / 5 * TAU
        kit.blob(hit + Vector((math.cos(a) * 0.065, math.sin(a) * 0.065, 0.02)), (0.05, 0.05, 0.028), None, "Bloom")
    kit.blob(hit + Vector((0, 0, 0.035)), (0.04, 0.04, 0.04), None, "Bloom")
kit.rigid(kit.fuse("Bloom", tris=700, voxel=0.0125, smooth_iterations=1, group="Bloom", mat="Bloom"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.45)
    a = sh.Spine(p, AXIS, RAD)
    color = mix(color, rgb("#2F5A3A"), step(-0.1, 0.5, noise(p * 5, 3)) * 0.7)
    belly = step(-0.2, -0.6, n[:, 2])
    color = mix(color, rgb(colors["Light"]), belly)
    u, v = y / 0.11, x / 0.12 + (np.floor(y / 0.11) % 2) * 0.5
    scute = np.maximum(np.abs(np.mod(u, 1) - 0.5), np.abs(np.mod(v, 1) - 0.5))
    back = step(0.0, 0.4, n[:, 2]) * step(-0.4, -0.3, y)
    color = mix(color, rgb("#1F3F2A"), step(0.38, 0.47, scute) * back * 0.75)
    height -= step(0.36, 0.48, scute) * back * 0.012
    rune = pk.glowline(noise(p * 3.4, 9), 0.035) * step(0.3, 0.0, n[:, 2]) * (1 - belly) * step(-0.36, -0.26, y)
    color = mix(color, rgb("#8FFF6B"), np.clip(rune * 1.2, 0, 1))
    mouth = step(0.075, 0.05, np.abs(z - 0.035)) * step(-0.62, -0.68, y) * step(0.5, 0.2, np.abs(n[:, 2]))
    color = mix(color, rgb("#D8506A"), mouth * 0.85)
    tail = step(0.7, 1.1, a.lift) * step(0.4, 0.5, y)
    color = mix(color, rgb("#8FE05A"), tail)
    claws = step(-0.41, -0.43, z) * step(0.2, 0.5, -n[:, 1])
    color = mix(color, rgb("#FFF6D8"), claws)
    color = pk.blush(color, p, (0.37, -0.58, 0.02), 0.09, 0.8, "#FF8C7A")
    sh.white(which, "Teeth", color, height)
    tuft = noise(p * 16, 2)
    tone = mix(mix(np.tile(rgb("#5FC04A"), (len(p), 1)), rgb("#2F8F3F"), step(0.0, 0.5, tuft)), rgb("#C8FF7A"), step(0.3, 0.9, n[:, 2]) * 0.6)
    sh.tint(tone, which, "Moss", color, height, rough, 0.85, (tuft * 0.008).astype(np.float32))
    b = np.array(BLOOMS, np.float32)
    r = np.min(np.linalg.norm(p[:, None, :2] - b[None, :, :2], axis=2), axis=1)
    tone = mix(np.tile(rgb("#FFF6A0"), (len(p), 1)), rgb("#FF6FD0"), step(0.03, 0.055, r))
    sh.tint(tone, which, "Bloom", color, height, rough, 0.3)
    return color, height, rough


kit.finish(sh.bones(-0.4, 0.5, 1.5), sh.bend(0.6, 1.2), paint, body)
