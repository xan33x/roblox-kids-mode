"""Obsidian Ray — Вулканический разлом, Rare. Обсидиановый скат: гранёное вулканическое стекло и огненная кромка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/obsidian_ray/build.py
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
kit = fishkit.Kit("obsidian_ray", {"Main": "#241C33", "Light": "#FF7A3C", "Iris": "#FF5A2A"}, OUT, 5000)
kit.blob((0, -0.1, 0), (0.42, 0.6, 0.22))
kit.blob((0, -0.4, 0.03), (0.34, 0.34, 0.2))
for s in (-1, 1):
    for k in range(13):  # угловатое крыло
        t = k / 12
        c = 0.58 * (1 - t) + 0.045
        kit.blob((s * (0.2 + 0.96 * t), -0.1 + 0.2 * t, 0.02 + 0.2 * t * t), (0.11, c, 0.1 * (1 - t) + 0.034))
    kit.blob((s * 0.2, -0.6, -0.03), (0.15, 0.15, 0.12))
    kit.tube([((s * 0.13, -0.3, 0.17), 0.07), ((s * 0.19, -0.14, 0.33), 0.022)])
for y, h in ((0.02, 0.2), (0.2, 0.17), (0.37, 0.13)):
    kit.tube([((0, y, 0.15), 0.085), ((0, y + 0.08, 0.17 + h), 0.02)])
kit.tube([((0, 0.42, 0), 0.11), ((0, 0.75, 0.02), 0.07), ((0, 1.05, 0.05), 0.05)])
for d in ((0, 0.22, 0.14), (0, 0.22, -0.12), (0, 0.3, 0.01)):
    kit.tube([((0, 1.04, 0.05), 0.075), (tuple(Vector((0, 1.04, 0.05)) + Vector(d)), 0.02)])
body = kit.fuse("Body", tris=4100, voxel=0.0195, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.46, 0.05), {s: (s * 0.66, -0.68, 0.34) for s in (-1, 1)}, (0.12, 0.135, 0.05))
kit.smile(skin, sh.grin(0.14, -0.05, 1.0), 0.015)


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def facets(p, size, seed):
    """Грани скола: каждой ячейке свой наклон, на стыках ребро."""
    q = p[:, :2] / size
    cell = np.floor(q)
    d1, d2, tone = np.full(len(p), 9.0), np.full(len(p), 9.0), np.zeros(len(p))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            c = cell + np.array((dx, dy))
            h = np.sin(c @ np.array((127.1, 311.7)) + seed) * 43758.5453
            h = h - np.floor(h)
            at = c + 0.5 + 0.42 * np.stack([np.cos(h * 40), np.sin(h * 40)], 1)
            d = np.linalg.norm(q - at, axis=1)
            closer = d < d1
            d2 = np.where(closer, d1, np.minimum(d2, d))
            tone = np.where(closer, h, tone)
            d1 = np.where(closer, d, d1)
    return tone.astype(np.float32), (d2 - d1).astype(np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.06)
    tone, edge = facets(p, 0.2, 3)
    top = step(-0.2, 0.15, n[:, 2])
    color = mix(color, rgb("#5A4A8F"), step(0.45, 1.0, tone) * 0.75 * top)
    color = mix(color, rgb("#0F0B18"), step(0.45, 0.0, tone) * 0.7)
    height += tone * 0.02 * top
    rib = step(0.09, 0.02, edge) * top
    color = mix(color, rgb("#A88CFF"), rib * 0.55)
    lead = 0.64 - 0.6 * np.clip((ax - 0.2) / 0.96, 0, 1)
    rim = step(0.1, 0.02, lead - np.abs(y + 0.1 - 0.2 * np.clip((ax - 0.2) / 0.96, 0, 1)) - 0.03) * step(0.34, 0.46, ax)
    k = np.maximum(np.maximum(rim, step(1.04, 1.14, ax)), lava(p, 3.1, 0.035, 9) * step(0.6, 0.2, ax) * top)
    k = np.maximum(k, step(1.0, 1.12, y))
    k = np.maximum(k, step(0.24, 0.32, z) * step(0.45, 0.4, ax))
    color = heat(color, k * 0.95)
    under = (1 - top) * step(0.95, 0.6, ax) * step(0.5, 0.4, y)
    color = mix(color, rgb("#6B3A5A"), under * 0.7)
    return pk.blush(color, p, (0.29, -0.66, 0.0), 0.08, 0.75, "#FF5F5A"), height, rough


def weights(co):
    k = fishkit.smooth(0.4, 0.8, co.y) if abs(co.x) < 0.3 else 0.0
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.bones(-0.6, 0.4, 1.3), weights, paint, body)
