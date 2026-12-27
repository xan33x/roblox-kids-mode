"""Dock Kraken — Причал, Monster. Кракен-малыш из-под пирса: восемь щупалец с присосками, хмурые брови, ракушки на голове.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/dock_kraken/build.py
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
import shapes as sh  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#6C3FA8", "Light": "#FFB9D8", "Iris": "#FFB21F", "Brow": "#3C1F6B", "Shell": "#EFE6D2"}
kit = fishkit.Kit("dock_kraken", COLORS, OUT, 15000)

kit.blob((0, 0.1, 0.62), (0.6, 0.6, 0.56))  # голова
kit.blob((0, 0.22, 0.92), (0.46, 0.46, 0.42))
kit.blob((0, 0.3, 1.18), (0.26, 0.27, 0.24))
kit.blob((0, 0, 0.2), (0.48, 0.46, 0.3))
for s in (-1, 1):
    kit.blob((s * 0.3, -0.36, 0.38), (0.21, 0.19, 0.18))
    kit.fin([((s * (0.5 + 0.22 * t), 0.34 + 0.1 * t, 0.98 + 0.14 * t), 0.13 - 0.04 * t) for t in [k / 5 for k in range(6)]], 0.05, 1)
ARMS = []
for k in range(8):  # щупальца: вниз, в сторону и завиток вверх
    a = (k + 0.5) / 8 * TAU
    out = Vector((math.cos(a), math.sin(a), 0))
    side = Vector((-out.y, out.x, 0)) * (1 if k % 2 else -1)
    reach = 1.0 + 0.12 * (k % 3)
    pts = []
    for i in range(16):
        t = i / 15
        at = out * (0.3 + reach * 0.72 * t ** 0.85) + Vector((0, 0, 0.1 - 0.62 * math.sin(min(1, t * 1.45) * math.pi / 2)))
        if t > 0.62:
            q = (t - 0.62) / 0.38
            at += Vector((0, 0, 0.34 * q * q + 0.06 * q)) - out * 0.26 * q ** 2.5 + side * 0.2 * q
        pts.append((at + side * 0.1 * math.sin(t * 5), 0.19 * (1 - t) ** 0.72 + 0.036))
    ARMS.append(pts)
    kit.tube(pts)
body = kit.fuse("Body", tris=10600, voxel=0.021, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.05, 0.62), {s: (s * 0.52, -0.85, 0.02) for s in (-1, 1)}, (0.165, 0.175, 0.07))
kit.smile(skin, [(x, 0.3 + 1.1 * x * x + 0.18 * x) for x in (-0.16, -0.11, -0.05, 0, 0.05, 0.11, 0.16)], 0.019)
for s in (-1, 1):  # хмурые брови
    look = Vector((s * 0.52, -0.85, 0)).normalized()
    bits = []
    for i in range(11):
        t = i / 10 - 0.5
        q = Vector((s * (0.31 + t * 0.32), 0, 0.83 + t * 0.13))
        hit = skin.ray_cast(q + Vector((0, -2, 0)), Vector((0, 1, 0)))[0]
        bits.append(kit.ellipsoid("_brow", hit + look * 0.025, (0.05, 0.045, 0.05 * (1 - 1.6 * t * t)), "Brow", None, 8, 5))
    kit.rigid(kit.join(bits, "Brow" + ("L" if s < 0 else "R")), "Body")
shells = []
for x, y, r in ((-0.2, 0.0, 0.1), (-0.05, -0.08, 0.075), (0.24, 0.16, 0.085), (-0.32, 0.2, 0.07)):  # ракушки
    hit = skin.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))[0]
    up = (hit - Vector((0, 0.15, 0.6))).normalized()
    for j, (h, w) in enumerate(((0.0, 1.0), (0.5, 0.78), (0.95, 0.52))):
        shells.append(kit.ellipsoid("_shell", hit + up * r * h, (r * w, r * w, r * 0.62), "Shell", None, 10, 6))
kit.rigid(kit.join(shells, "Shells"), "Body")

BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.2)),
    "Body": ("Root", (0, 0, 0.1), (0, 0.2, 1.1)),
    "Tail": ("Body", (0, 0, 0.1), (0, 0, -0.7)),
}


def weights(co):
    r = math.hypot(co.x, co.y)
    k = fishkit.smooth(0.45, 1.1, r) * (1 - fishkit.smooth(0.2, 0.45, co.z)) * 0.55
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    mottled = noise(p * 3.4, 1) * 0.6 + noise(p * 8, 2) * 0.4
    color = mix(color, rgb("#3F2380"), step(0.0, 0.6, mottled) * 0.75)
    color = mix(color, rgb("#A24FD0"), step(0.75, 1.25, z) * 0.6)
    rings = pk.freckles(p, 0.24, 5, 0.6)
    head_mask = step(0.3, 0.45, z)
    color = mix(color, rgb("#2FE0D0"), rings * (0.35 + 0.6 * head_mask) * step(-0.25, -0.1, y + z))
    color = mix(color, rgb("#D9FFF6"), pk.freckles(p, 0.1, 9, 0.22) * head_mask * 0.8)
    # Щупальца: снизу розовые, с двумя рядами присосок.
    best, along = np.full(len(p), 9.0, np.float32), np.zeros(len(p), np.float32)
    down, side = np.zeros(len(p), np.float32), np.zeros(len(p), np.float32)
    for k, pts in enumerate(ARMS):
        a0 = (k + 0.5) / 8 * TAU
        lat = np.array((-math.sin(a0), math.cos(a0), 0), np.float32)  # поперёк щупальца
        run = 0.0
        for (a, _), (b, _) in zip(pts, pts[1:]):
            a, b = np.array(tuple(a), np.float32), np.array(tuple(b), np.float32)
            ab = b - a
            length = float(np.linalg.norm(ab))
            t = np.clip(((p - a) @ ab) / (length * length), 0, 1)
            dist = np.linalg.norm(p - a - t[:, None] * ab, axis=1)
            under = np.cross(lat, ab / length)  # снизу, а на завитке — наружу
            closer = dist < best
            best = np.where(closer, dist, best)
            along = np.where(closer, run + t * length, along)
            down = np.where(closer, n @ under, down)
            side = np.where(closer, n @ lat, side)
            run += length
    arms = step(0.2, 0.02, z) * step(0.36, 0.48, np.hypot(x, y))
    pink = arms * step(0.0, 0.3, down)
    color = mix(color, rgb(colors["Light"]), pink * 0.92)
    row = np.where(side > 0, 0.0, 0.5)
    u = np.mod(along / 0.13 + row, 1.0) - 0.5
    v = (np.abs(side) - 0.42) * np.maximum(best, 0.05) / 0.13
    cup = np.hypot(u, v)
    sucker = step(0.36, 0.3, cup) * step(0.35, 0.5, down) * arms
    color = mix(color, rgb("#FFF4F9"), sucker)
    color = mix(color, rgb("#D9609A"), step(0.19, 0.13, cup) * sucker)
    height += sucker * step(0.1, 0.2, cup) * 0.014
    color = pk.blush(color, p, (0.42, -0.5, 0.4), 0.11, 0.8, "#FF6FA8")
    for name in ("BrowL", "BrowR"):
        color[which[name]] = rgb(colors["Brow"])
        height[which[name]] = 0
    shell = which["Shells"]
    color[shell] = (rgb(colors["Shell"]) * (0.8 + 0.2 * np.cos(z * 75)[:, None]))[shell]
    height[shell] = 0
    rough[shell] = 0.8
    return color, height, rough


kit.finish(*sh.arm_rig([(0, pts) for pts in ARMS], BONES, weights), paint, body)
