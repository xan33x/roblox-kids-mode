"""Mangrove Titan — Джунгли водорослей, Monster. Древний великан-мангр: ноги-корни, крона вместо волос, янтарный огонь в груди.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mangrove_titan/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#7A5638", "Light": "#C99A63", "Iris": "#FFB21F", "Leaf": "#4FAF3F", "Vine": "#A9E05A"}
kit = fishkit.Kit("mangrove_titan", COLORS, OUT, 15000)

kit.tube([((0, 0.05, -0.3), 0.36), ((0, 0.05, 0.05), 0.4), ((0, 0.02, 0.38), 0.45), ((0, 0.0, 0.62), 0.38)])
kit.blob((0, -0.18, 0.62), (0.33, 0.26, 0.26))
kit.blob((0, -0.32, 0.5), (0.27, 0.16, 0.14))
kit.tube([((0, -0.42, 0.6), 0.065), ((0, -0.6, 0.57), 0.05), ((0, -0.68, 0.62), 0.03)])  # нос-сучок
for k in range(7):  # корни
    a = k / 7 * TAU + 0.25
    c, s = math.cos(a), math.sin(a)
    kit.tube([((c * 0.2, 0.05 + s * 0.2, -0.28), 0.17), ((c * 0.46, 0.05 + s * 0.42, -0.42), 0.125), ((c * 0.6, 0.05 + s * 0.56, -0.74), 0.1), ((c * 0.72, 0.05 + s * 0.68, -0.98), 0.075)])
for s in (-1, 1):
    kit.tube([((s * 0.36, 0.02, 0.44), 0.19), ((s * 0.68, -0.02, 0.36), 0.14), ((s * 0.86, -0.18, 0.06), 0.135), ((s * 0.84, -0.4, -0.12), 0.16)])
    for k in range(4):
        d = Vector((s * (-0.45 + 0.3 * k), -0.75, -0.55 + 0.12 * k)).normalized()
        kit.tube([((s * 0.84, -0.42, -0.14), 0.085), (tuple(Vector((s * 0.84, -0.42, -0.14)) + d * 0.2), 0.065), (tuple(Vector((s * 0.84, -0.42, -0.14)) + d * 0.32), 0.032)])
    kit.tube([((s * 0.2, 0.05, 0.86), 0.11), ((s * 0.36, 0.08, 1.06), 0.07), ((s * 0.5, 0.1, 1.2), 0.045)])
    kit.tube([((s * 0.6, 0.02, 0.44), 0.08), ((s * 0.7, 0.08, 0.66), 0.045)])
    kit.fin([((s * (0.16 + 0.04 * k), -0.4, 0.78 - 0.02 * k + 0.05 * (k > 1)), 0.045) for k in range(5)], 0.05, 1)  # брови
body = kit.fuse("Body", tris=7600, voxel=0.024, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.15, 0.65), {s: (s * 0.5, -0.86, 0.02) for s in (-1, 1)}, (0.11, 0.115, 0.05))
kit.smile(skin, [(x, 0.43 + 0.8 * x * x) for x in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)], 0.02)
rnd = np.random.default_rng(6)
clumps = [((0, 0.1, 0.98), 0.32), ((-0.26, 0.12, 0.96), 0.24), ((0.26, 0.12, 0.96), 0.24), ((0, 0.34, 0.86), 0.27), ((-0.5, 0.12, 1.2), 0.17),
          ((0.5, 0.12, 1.2), 0.17), ((-0.7, 0.1, 0.72), 0.13), ((0.7, 0.1, 0.72), 0.13), ((0, -0.08, 1.06), 0.22)]
for at, r in clumps:  # крона: пышные шапки листвы
    kit.blob(at, (r, r, r * 0.8), None, "Leaf")
    for _ in range(9):
        d = Vector(rnd.normal(size=3)).normalized()
        kit.blob(Vector(at) + Vector((d.x * r, d.y * r, d.z * r * 0.8)) * 0.85, (r * 0.36,) * 3, None, "Leaf")
kit.rigid(kit.fuse("Leaf", tris=4300, voxel=0.024, smooth_iterations=2, group="Leaf", mat="Leaf"), "Body")
for x, y, z, L in ((-0.42, -0.02, 0.86, 0.42), (0.38, 0.0, 0.88, 0.34), (-0.66, 0.02, 0.62, 0.36), (0.68, 0.0, 0.6, 0.4), (0.2, 0.42, 0.72, 0.5)):  # лианы
    kit.tube([((x, y, z), 0.04), ((x * 1.05, y - 0.04, z - L * 0.5), 0.034), ((x, y - 0.02, z - L), 0.05)], "Vine")
kit.rigid(kit.fuse("Vine", tris=900, voxel=0.02, smooth_iterations=2, group="Vine", mat="Vine"), "Body")

BONES = {"Root": (None, (0, 0, -0.6), (0, 0, -0.3)), "Body": ("Root", (0, 0, -0.3), (0, 0, 0.9))}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.82)
    a = np.arctan2(y - 0.05, x)
    limb = step(0.42, 0.55, np.abs(x))
    grain = noise(np.stack([a * 5, z * 1.4, np.abs(x) * 3], 1), 1) * (1 - limb) + noise(p * np.array((9, 9, 3), np.float32), 2) * limb
    ridge = np.abs(np.sin(grain * 7 + a * 9 * (1 - limb) + limb * (y + x) * 26))
    color = mix(color, rgb("#3F2A1C"), step(0.45, 0.05, ridge) * 0.8)
    color = mix(color, rgb(colors["Light"]), step(0.7, 1.0, ridge) * 0.5)
    height += ridge * 0.016
    moss = step(0.3, 0.8, n[:, 2]) * step(-0.3, 0.2, noise(p * 4, 8))
    color = mix(color, rgb("#6FBF3F"), moss * 0.9)
    color = mix(color, rgb("#3E6B5A"), step(-0.55, -0.95, z) * 0.7)
    heart = np.hypot(x, (z - 0.08) * 0.8)  # дупло с янтарным светом
    front = step(-0.1, -0.25, y)
    color = mix(color, rgb("#2B1A10"), step(0.19, 0.17, heart) * front)
    color = mix(color, rgb("#FF9A1F"), step(0.15, 0.08, heart) * front)
    color = mix(color, rgb("#FFF0A0"), step(0.08, 0.02, heart) * front)
    height -= step(0.19, 0.12, heart) * front * 0.03
    cracks = pk.glowline(noise(p * 3, 12), 0.03) * step(0.62, 0.25, heart) * front
    color = mix(color, rgb("#FFB53B"), cracks)
    color = pk.blush(color, p, (0.26, -0.38, 0.54), 0.08, 0.7, "#FF8C6B")
    leaf, vine = which["Leaf"], which["Vine"]
    tone = np.tile(rgb(colors["Leaf"]), (len(p), 1))
    tuft = pk.freckles(p, 0.1, 3, 0.95)
    tone = mix(tone, rgb("#1F6B35"), step(0.2, -0.6, n[:, 2]) * 0.8)
    tone = mix(tone, rgb("#A8E85A"), tuft * step(-0.3, 0.6, n[:, 2]) * 0.8)
    tone = mix(tone, rgb("#FFE3F0"), pk.freckles(p, 0.16, 9, 0.22) * step(0.0, 0.3, n[:, 2]))
    color[leaf], height[leaf], rough[leaf] = tone[leaf], (tuft * 0.014)[leaf], 0.6
    tone = mix(np.tile(rgb(colors["Vine"]), (len(p), 1)), rgb("#4F8F2F"), 0.5 + 0.5 * np.cos(z * 70))
    color[vine], height[vine], rough[vine] = tone[vine], 0, 0.5
    return color, height, rough


kit.finish(BONES, lambda co: {"Body": 1.0}, paint, body)
