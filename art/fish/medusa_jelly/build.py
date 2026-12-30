"""Medusa Jelly — Затонувший город, Rare. Добрая медуза-горгона: светящийся купол с золотой диадемой, а щупальца — улыбчивые змейки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/medusa_jelly/build.py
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
from fishkit import mix, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("medusa_jelly", {"Main": "#22D9A8", "Light": "#FFE4CC", "Iris": "#FF5FA0", "Gold": "#FFA41F"}, OUT, 7000)
for k in range(9):  # купол-колокол
    t = k / 8
    r = 0.62 * math.sqrt(1 - (0.92 * (1 - t)) ** 2)
    kit.blob((0, 0, 0.86 - 0.66 * t), (r, r, 0.18))
for k in range(12):  # волнистый край
    a = (k + 0.5) / 12 * TAU
    kit.blob((math.cos(a) * 0.58, math.sin(a) * 0.58, 0.14), (0.18, 0.18, 0.12))
sh.cheeks(kit, 0.3, -0.46, 0.2, 0.17)

# --- Змейки: спускаются из-под купола и загибаются вверх, головой наружу ---
TONES = ["#2F8FF0", "#FF5F7E", "#8E5BFF", "#FFA41F", "#FF5F7E"]
SNAKES, FACES = [], []
for k in range(5):
    a = math.pi / 2 + k / 5 * TAU
    out, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0)) * (1 if k % 2 else -1)
    drop, pts = 0.8 + 0.14 * (k % 2), []
    for i in range(16):
        t = i / 15
        at = out * (0.36 + 0.2 * t) + Vector((0, 0, 0.08 - drop * math.sin(min(1, t * 1.3) * math.pi / 2)))
        if t > 0.7:
            q = (t - 0.7) / 0.3
            at += Vector((0, 0, 0.34 * q * q)) + out * 0.14 * q
        pts.append((at + side * 0.13 * math.sin(t * 7.5), 0.098 - 0.012 * t))
    kit.tube(pts)
    look = (out + Vector((0, -0.55, 0.15))).normalized()
    head = pts[-1][0] + Vector((0, 0, 0.07)) + look * 0.06
    kit.blob(head, (0.15, 0.15, 0.13))
    kit.blob(head + look * 0.11, (0.105, 0.105, 0.085))
    pts.append((head, 0.15))
    SNAKES.append((a, pts))
    FACES.append((head, look))
body = kit.fuse("Body", tris=4100, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0, 0.43), {s: (s * 0.42, -0.9, 0.04) for s in (-1, 1)}, (0.155, 0.18, 0.065))
kit.smile(skin, sh.grin(0.14, 0.17, 1.0), 0.028)
# Глазки змеек — той же сеткой, что и большие: игра знает только одни глаза.
for k, (head, look) in enumerate(FACES):
    right = Vector((0, 0, 1)).cross(look).normalized()
    for s in (-1, 1):
        d = (look * 0.62 + right * s * 0.68 + Vector((0, 0, 0.42))).normalized()
        hit = skin.ray_cast(head + d * 0.5, -d)[0] or head + d * 0.14
        turn = fishkit.basis(d, Vector((0, 0, 1)))
        kit.eyes_info[10 + k * 2 + (s > 0)] = (tuple(hit), tuple(d), 0.066, 0.075)
        kit.ellipsoid("_small", hit, (0.066, 0.075, 0.034), "Eye", turn, 8, 5)
        kit.ellipsoid("_glint", hit + turn @ Vector((0.02, 0.028, 0.03)), (0.026, 0.026, 0.012), "Shine", turn, 6, 3)
parts = {o.name: o for o, _ in kit.extra_parts}
kit.extra_parts = [(parts["Mouth"], "Body")]
eyes = kit.join([parts["EyeBalls"]] + [o for o in kit.scene.objects if o.name.startswith("_small")], "EyeBalls")
shine = kit.join([parts["EyeShine"]] + [o for o in kit.scene.objects if o.name.startswith("_glint")], "EyeShine")
# Диадема: обруч над глазами, зубцы и кораллы.
for k in range(40):
    a = k / 40 * TAU
    kit.blob((math.cos(a) * 0.575, math.sin(a) * 0.575, 0.68), (0.065, 0.065, 0.06), None, "Gold")
for k in range(5):
    a = -math.pi / 2 + (k - 2) * 0.58
    long = 0.32 - 0.07 * abs(k - 2)
    c, s = math.cos(a), math.sin(a)
    kit.tube([((c * 0.57, s * 0.57, 0.7), 0.07), ((c * 0.57, s * 0.57, 0.7 + long), 0.04)], "Gold")
kit.blob((0, -0.61, 0.74), (0.105, 0.07, 0.115), None, "Gold")
kit.rigid(kit.fuse("Gold", tris=750, voxel=0.0205, smooth_iterations=1, group="Gold", mat="Gold"), "Body")
BONES, WEIGHTS = sh.arm_rig(SNAKES, sh.octo_bones(), lambda co: {"Body": 1.0})
for o in (eyes, shine):
    sh.follow(kit, o, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    a, r = np.arctan2(y, x), np.hypot(x, y)
    color = mix(color, rgb("#0FA890"), step(0.45, 0.2, z) * 0.75)
    rib = step(0.2, 0.12, np.abs(np.sin(a * 5)) * r / 0.3) * step(0.2, 0.26, r)  # дольки купола
    color = mix(color, rgb("#0B8C80"), rib)
    front = step(1.05, 0.95, np.hypot(x / 0.46, (z - 0.34) / 0.26)) * step(-0.2, -0.3, y)
    color = mix(color, rgb("#A8F5D0"), front)
    petal = np.abs(r - 0.25 - 0.06 * np.cos(a * 5))  # цветок на макушке
    color = mix(color, rgb("#C8FFE6"), step(0.07, 0.05, petal) * step(0.82, 0.88, z))
    dots = pk.freckles(p, 0.2, 5, 0.6) * step(0.22, 0.28, z) * step(0.56, 0.5, z) * step(-0.25, -0.1, y)
    color = mix(color, rgb("#FFF3A8"), dots * (1 - rib))
    color = pk.blush(color, p, (0.36, -0.54, 0.22), 0.1, 0.95, "#FF7F9F")
    # Змейки: каждая своего цвета, светлые колечки и улыбка.
    best, tone = np.full(len(p), 9.0, np.float32), color.copy()
    along = np.zeros(len(p), np.float32)
    for k, (_, pts) in enumerate(SNAKES):
        run = 0.0
        for (q, rq), (w, _) in zip(pts, pts[1:]):
            q, w = np.array(tuple(q), np.float32), np.array(tuple(w), np.float32)
            ab = w - q
            t = np.clip(((p - q) @ ab) / (ab @ ab), 0, 1)
            d = np.linalg.norm(p - q - t[:, None] * ab, axis=1) / (1.6 if rq > 0.1 else 1)
            near = d < best
            best = np.where(near, d, best)
            along = np.where(near, run + t * np.linalg.norm(ab), along)
            tone[near] = rgb(TONES[k])
            run += float(np.linalg.norm(ab))
    snake = step(0.12, 0.06, z)
    ring = step(0.0, 0.3, np.sin(along * 13)) * step(0.95, 0.85, along)
    tone = mix(tone, rgb("#FFF0DC"), ring * 0.85)
    for head, look in FACES:
        right = Vector((0, 0, 1)).cross(look).normalized()
        q = p - np.array(tuple(head), np.float32)
        u, f = q @ np.array(tuple(right), np.float32), q @ np.array(tuple(look), np.float32)
        lip = step(0.03, 0.02, np.abs(q[:, 2] + 0.035 - 3.0 * u * u)) * step(0.1, 0.09, np.abs(u)) * step(0.08, 0.12, f) * step(0.3, 0.28, np.linalg.norm(q, axis=1))
        tone = mix(tone, rgb("#3A2A55"), lip)
    color = color * (1 - snake[:, None]) + tone * snake[:, None]
    gold = mix(np.tile(rgb("#FFA41F"), (len(p), 1)), rgb("#FFBE3C"), step(0.3, 0.7, n[:, 2]))
    gem = step(0.1, 0.08, np.hypot(x, z - 0.74)) * step(-0.57, -0.61, y)
    gold = mix(gold, rgb("#FF3F6E"), gem)
    sh.tint(gold, which, "Gold", color, height, rough, 0.08)
    return color, height, rough


kit.finish(BONES, WEIGHTS, paint, body)
