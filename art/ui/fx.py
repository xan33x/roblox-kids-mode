"""Сияния и узоры интерфейса, всё белым по прозрачному — цвет даёт игра.

blender --background --factory-startup --python-exit-code 1 --python art/ui/fx.py

fx.png, 1024×1024: верхний ряд — свечение, лучи, искра, капли-блики (клетки по 256),
ниже три ленты узора 1024×256: звёзды с монетами, пузыри, волны (Ui.FX, Ui.PATTERNS).
"""

import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import CELL, save  # noqa: E402

K = 2  # рисуем вдвое крупнее и усредняем: гладкие края


def grid(w, h):
    y, x = np.mgrid[0 : h * K, 0 : w * K].astype(np.float32)
    return (x + 0.5) / K, (y + 0.5) / K


def small(a):
    h, w = a.shape[0] // K, a.shape[1] // K
    return a.reshape(h, K, w, K).mean((1, 3))


def soft(d, edge=1.2):
    return np.clip(0.5 - d / edge, 0, 1)


def cell():
    x, y = grid(CELL, CELL)
    x, y = (x - CELL / 2) / (CELL / 2), (y - CELL / 2) / (CELL / 2)
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def glow():
    _, _, r, _ = cell()
    return np.clip(1 - r, 0, 1) ** 1.7


def rays():
    _, _, r, a = cell()
    n = 12
    beam = np.clip((np.cos(a * n) + 0.12) * 5, 0, 1)
    return beam * np.clip(1 - r, 0, 1) ** 0.8 * np.clip(r * 5, 0, 1)


def spark():
    x, y, r, _ = cell()
    d = np.sqrt(np.abs(x)) + np.sqrt(np.abs(y))
    return np.clip((0.97 - d) * 9, 0, 1) * 1.0 + np.clip(1 - r * 1.6, 0, 1) ** 3 * 0.5


def gloss():
    """Два блика-капли, как на мокром леденце."""
    x, y, _, _ = cell()
    a = np.hypot((x + 0.12) / 0.62, (y - 0.1) / 0.3) - 1
    b = np.hypot((x - 0.74) / 0.12, (y - 0.02) / 0.22) - 1
    return np.clip(-a * 14, 0, 1) + np.clip(-b * 8, 0, 1)


def star(px, py, cx, cy, size, turn):
    a = np.arctan2(py - cy, px - cx) + turn
    r = np.hypot(px - cx, py - cy)
    k = np.cos(math.pi / 5) / np.cos(np.mod(a, 2 * math.pi / 5) - math.pi / 5)
    k2 = 0.62 + 0.38 * np.abs(np.mod(a / (2 * math.pi / 5), 1) - 0.5) * 2
    return r - size * np.minimum(1, k * 0 + k2)


def coins():
    x, y = grid(CELL * 4, CELL)
    out = np.zeros_like(x)
    for i in range(9):
        for j in range(3):
            cx, cy = i * 128 + (64 if j % 2 else 0), 42 + j * 86
            if (i + j) % 2:
                out = np.maximum(out, soft(star(x, y, cx, cy, 26, i * 0.7)))
            else:
                r = np.hypot(x - cx, y - cy)
                ring = np.abs(r - 23) - 4
                out = np.maximum(out, np.maximum(soft(ring), soft(r - 9)))
    return out


def bubbles():
    x, y = grid(CELL * 4, CELL)
    out = np.zeros_like(x)
    rnd = np.random.default_rng(4)
    put = []
    while len(put) < 46:
        r = float(rnd.choice([7, 12, 19, 28]))
        cx, cy = rnd.uniform(0, CELL * 4), rnd.uniform(0, CELL)
        if all(math.hypot(cx - a, cy - b) > r + c + 9 for a, b, c in put):
            put.append((cx, cy, r))
    for cx, cy, r in put:
        d = np.hypot(x - cx, y - cy)
        shine = np.hypot(x - cx + r * 0.35, y - cy - r * 0.35) - r * 0.18
        out = np.maximum(out, np.maximum(soft(d - r) * 0.4, np.maximum(soft(np.abs(d - r + 2) - 2), soft(shine))))
    return out


def waves():
    x, y = grid(CELL * 4, CELL)
    out = np.zeros_like(x)
    for j in range(6):
        line = 22 + j * 44 + 9 * np.sin(x / 1024 * 2 * math.pi * 8 + j * 1.9)
        out = np.maximum(out, soft(np.abs(y - line) - 6))
    return out


a = np.zeros((CELL * 4, CELL * 4), np.float32)
for i, make in enumerate((glow, rays, spark, gloss)):
    a[CELL * 3 :, i * CELL : (i + 1) * CELL] = small(make())
for i, make in enumerate((coins, bubbles, waves)):
    a[CELL * (2 - i) : CELL * (3 - i)] = small(make())
save(np.dstack([np.ones((*a.shape, 3), np.float32), a]), os.path.join(HERE, "fx.png"))
