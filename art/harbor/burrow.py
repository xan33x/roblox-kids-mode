"""Следы щупалец под землёй: вал со щелью вдоль хода и воронка, где щупальце вышло наружу.

/opt/homebrew/bin/blender -b -P art/harbor/burrow.py -- burrow_ridge burrow_hole
y = 0 — земля. Ставит client/Rubble; цвет подгоняет под грунт (картинка нарисована по песку пляжа).
Щель глубже земли быть не может, пляж её закроет: поэтому она прорезана в приподнятом вале.
"""

import json
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lagoon import cells, chance, fractal, smooth  # noqa: E402
from rim import SAND, build, material, mix, shot, softer  # noqa: E402

DAMP, DEEP = np.array((0.50, 0.385, 0.255)), np.array((0.085, 0.06, 0.045))
SINK = -0.3  # края вала уходят в землю


def f(x, z, freq, octaves, salt, gain=0.55):
    return fractal(np.stack([x * freq, z * freq, np.full_like(x, 0.37)], -1), octaves, salt, None, gain)


def soil(x, z, mound, gash, rays, seed):
    """mound — высота вала без щели, gash — до края щели (меньше нуля — внутри), rays — трещины."""
    lump, fine, grain = f(x, z, 0.75, 4, seed), f(x, z, 3.4, 4, seed + 1, 0.6), f(x, z, 13, 2, seed + 2, 0.8)
    # Комья: у щели крупные, вывернутые наклонно, к краю вала — ровный песок.
    p = np.stack([x * 1.25 + lump * 0.3, z * 1.25 + fine * 0.12, np.full_like(x, 0.5)], -1)
    d1, d2, c, rel = cells(p, seed + 3)
    tilt = (chance(c, seed + 4) - 0.5) * rel[..., 0] + (chance(c, seed + 5) - 0.5) * rel[..., 1]
    near = smooth(1.25, 0.1, gash) * smooth(0.02, 0.3, mound)
    seam = smooth(0.1, 0.0, d2 - d1) * near
    h = mound + (lump * 0.1 + fine * 0.035) * smooth(-0.1, 0.35, mound) + grain * 0.008
    h += near * (0.17 * (chance(c, seed + 6) - 0.4) + 0.5 * tilt) - 0.2 * seam
    h -= rays * 0.22
    inside = smooth(0.05, -0.1, gash + fine * 0.05)
    h = h * (1 - inside) + inside * np.minimum(h, 0.05 + 0.04 * fine)
    fresh = np.clip(near * 0.75 + 0.35 * lump * near + 0.5 * seam, 0, 1)
    c = mix(np.broadcast_to(SAND, x.shape + (3,)) * (1 + 0.06 * lump + 0.1 * grain + 0.05 * fine)[..., None], DAMP * (1 + 0.35 * fine + 0.16 * grain)[..., None], fresh)
    c = mix(c, DEEP, np.clip(0.6 * seam + 0.62 * rays, 0, 0.7))
    c = mix(c, DEEP * (1 + 0.8 * fine)[..., None], inside)
    return h, np.clip(c, 0.01, 1), np.clip(0.93 + 0.06 * fine, 0, 1)


def make(name, wide, long, rows, cols, paint, view):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    n = 512
    u, v = np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n)
    h, c, rough = paint((u - 0.5) * wide, (v - 0.5) * long)
    mat = material(name, h, c, rough, np.zeros_like(h), wide / n, long / n, False, n / cols * 0.5)
    low = softer(h, n / cols * 0.4, False)
    su, sv = np.meshgrid(np.linspace(0, 1, cols), np.linspace(0, 1, rows))
    at = low[np.clip((sv * n).astype(int), 0, n - 1), np.clip((su * n).astype(int), 0, n - 1)]
    verts = np.stack([(su - 0.5) * wide, at, (sv - 0.5) * long], -1).reshape(-1, 3)
    uv = np.stack([su, sv], -1).reshape(-1, 2)
    faces = []
    for i in range(rows - 1):
        for j in range(cols - 1):
            a, b, d, e = i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j
            if max(verts[k][1] for k in (a, b, d, e)) > SINK * 0.6:  # что целиком под землёй, не нужно
                faces.append((a, e, d, b))
    used = sorted({k for one in faces for k in one})
    new = {k: i for i, k in enumerate(used)}
    o = build(name, verts[used].tolist(), [tuple(new[k] for k in one) for one in faces], uv[used].tolist(), mat)
    shot(name, [(o, 1)], (3.6, -5.2, 3.6), (0, 0, 0.1), 42, 0.0)


def burrow_ridge():
    """Вал 3,8 × 6 студов вдоль z."""

    def paint(x, z):
        bend = 0.32 * np.sin(z * 0.9 + 0.6) + 0.22 * f(x * 0, z, 1.1, 3, 11)
        off = np.abs(x - bend)
        ends = smooth(3.0, 1.7, np.abs(z) + 0.25 * f(x, z, 0.8, 2, 12))
        edge = 1.75 + 0.3 * f(x, z, 0.8, 3, 13)
        mound = SINK + (0.62 - SINK) * smooth(edge, 0.3, off) * ends
        gash = off - (0.3 + 0.12 * f(x * 0.2, z, 1.6, 3, 14)) * smooth(2.7, 1.5, np.abs(z)) + 0.02
        return soil(x, z, mound, gash, np.zeros_like(x), 21)

    make("burrow_ridge", 3.8, 6.0, 34, 22, paint, None)


def burrow_hole():
    """Воронка 6 × 6: вывернутая кромка, чёрная дыра, трещины лучами."""

    def paint(x, z):
        r, a = np.hypot(x, z), np.arctan2(z, x)
        wob = 0.3 * f(np.cos(a) * 1.3, np.sin(a) * 1.3, 1.0, 3, 31)
        mound = SINK + (0.82 - SINK) * smooth(2.85 + wob, 1.3, r)
        rays = np.zeros_like(r)
        for k in range(8):
            mid = k * math.tau / 8 + 0.35 * math.sin(k * 2.7) + 0.22 * f(r, np.full_like(r, k * 3.1), 1.3, 3, 32 + k)
            d = np.abs(np.mod(a - mid + math.pi, math.tau) - math.pi) * r
            rays = np.maximum(rays, smooth(0.13, 0.03, d + 0.055 * np.maximum(r - 1.2, 0)) * smooth(2.7 - 0.5 * (k % 3), 1.6, r))
        return soil(x, z, mound, r - 1.12 - wob * 0.8, rays * smooth(1.0, 1.3, r), 41)

    make("burrow_hole", 6.0, 6.0, 34, 34, paint, None)


if __name__ == "__main__":
    for one in sys.argv[sys.argv.index("--") + 1:]:
        globals()[one]()
