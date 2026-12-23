"""Заливка шкалы броска: три бесшовные плитки 256×256, в игре они медленно ползут вверх.
Зелёная — чешуя, голубая — волны с пеной, радужная — переливы со звёздами.

blender --background --factory-startup --python-exit-code 1 --python art/ui/meter.py -- [кадр.png]
"""

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import save  # noqa: E402

N, K = 256, 3  # плитка и запас для гладких краёв
S = N * K
y, x = np.mgrid[0:S, 0:S].astype(np.float32)
x, y = (x + 0.5) / S, (y + 0.5) / S  # 0…1, y сверху вниз


def rgb(*c):
    return np.array(c, np.float32) / 255


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a * (1 - t) + b * t


def step(edge0, edge1, v):
    t = np.clip((v - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def hue(h):
    """Сочные цвета радуги без грязных переходов."""
    stops = [rgb(255, 72, 96), rgb(255, 158, 46), rgb(255, 226, 60), rgb(92, 226, 96), rgb(52, 206, 255), rgb(124, 108, 255), rgb(255, 92, 222)]
    h = (h % 1) * len(stops)
    out = np.zeros((*h.shape, 3), np.float32)
    for i, c in enumerate(stops):
        far = np.abs((h - i + len(stops) / 2) % len(stops) - len(stops) / 2)
        out += c * np.clip(1 - far, 0, 1)[..., None]
    return out


def scales(across, paint):
    """Черепица чешуи: ряды полукругов, верхний ряд лежит поверх нижнего."""
    out = np.zeros((S, S, 3), np.float32)
    done = np.zeros((S, S), bool)
    rows = across * 3
    for back in (2, 1, 0):  # сначала самая верхняя чешуя, что достаёт до точки
        row = np.floor(y * rows) - back
        shift = (row % 2) * 0.5
        cx = (np.floor(x * across - shift) + 0.5 + shift) / across
        cy = row / rows
        dx, dy = (x - cx) * across, (y - cy) * across
        r = np.hypot(dx, dy) / 0.63
        inside = (r < 1) & ~done
        color = paint(r, dx, dy, (row % rows), np.floor(x * across - shift) % across)
        out[inside] = color[inside]
        done |= inside
    return out


def green(r, dx, dy, row, col):
    odd = ((row * 3 + col * 5) % 4) / 3
    c = mix(rgb(52, 176, 62), rgb(132, 236, 84), 0.95 - 1.1 * np.clip(dy / 0.63, 0, 1) + 0.3 * odd)
    c = mix(c, rgb(26, 118, 58), step(0.86, 0.97, r))
    c = mix(c, rgb(206, 255, 140), step(0.07, 0.02, np.abs(r - 0.76)) * step(0.25, 0.5, dy) * 0.8)
    return mix(c, rgb(240, 255, 210), step(0.13, 0.07, np.hypot((dx + 0.14) * 0.8, dy - 0.3)) * 0.85)


def blue():
    c = mix(rgb(40, 140, 250), rgb(60, 208, 255), 0.5 + 0.5 * np.cos(y * 2 * np.pi * 4))
    c = np.broadcast_to(c, (S, S, 3)).copy()
    for k in range(4):
        edge = (k + 0.5) / 4 + 0.034 * np.sin(2 * np.pi * (x * 2 + k * 0.5))
        far = (y - edge + 0.5) % 1 - 0.5
        c = mix(c, rgb(20, 96, 214), step(0.075, 0.0, far) * (far > 0) * 0.75)  # тень под гребнем
        c = mix(c, rgb(228, 250, 255), step(0.026, 0.019, np.abs(far + 0.012)))  # пена
        c = mix(c, rgb(150, 232, 255), step(0.012, 0.007, np.abs(far + 0.062)) * 0.8)
    for bx, by, br in ((0.18, 0.05, 0.034), (0.62, 0.3, 0.028), (0.34, 0.55, 0.03), (0.86, 0.79, 0.036), (0.74, 0.06, 0.018), (0.1, 0.32, 0.018), (0.46, 0.81, 0.02)):
        d = np.hypot((x - bx + 0.5) % 1 - 0.5, (y - by + 0.5) % 1 - 0.5) / br
        c = mix(c, rgb(190, 242, 255), step(1.05, 0.9, d) * 0.55)
        c = mix(c, rgb(240, 253, 255), step(0.24, 0.12, np.abs(d - 0.9)))
    return c


def rainbow():
    wave = 0.045 * np.sin(2 * np.pi * (x + y)) + 0.03 * np.sin(2 * np.pi * (2 * x - y))
    c = hue(y + x * 1.0 + wave)
    band = 0.5 + 0.5 * np.cos(2 * np.pi * (x * 3 + y * 3 + wave * 3))
    c = mix(c, rgb(255, 255, 255), band ** 6 * 0.5)
    for sx, sy, sr, turn in ((0.25, 0.2, 0.125, 0.2), (0.74, 0.46, 0.1, -0.25), (0.3, 0.74, 0.11, 0.1), (0.82, 0.92, 0.07, 0.4), (0.62, 0.12, 0.055, 0), (0.06, 0.48, 0.05, 0.3)):
        dx, dy = (x - sx + 0.5) % 1 - 0.5, (y - sy + 0.5) % 1 - 0.5
        a = np.arctan2(dx, -dy) + turn
        a = np.abs((a + np.pi / 5) % (2 * np.pi / 5) - np.pi / 5)
        # Край пятиконечной звезды: прямая между лучом и впадиной.
        px, py = np.cos(a), np.sin(a)
        q = 0.5
        bx, by = q * np.cos(np.pi / 5), q * np.sin(np.pi / 5)
        reach = by / (py * (1 - bx) + by * px)
        d = np.hypot(dx, dy) / sr / reach
        c = mix(c, rgb(120, 40, 150), step(1.36, 1.2, d) * 0.55)
        c = mix(c, rgb(255, 255, 255), step(1.06, 0.98, d))
    return c


def small(a):
    a = a.reshape(N, K, N, K, 3).mean((1, 3))
    return np.dstack([a, np.ones((N, N))])[::-1]  # Blender хранит строки снизу вверх


tiles = {"green": small(scales(4, green)), "blue": small(blue()), "rainbow": small(rainbow())}
for name, tile in tiles.items():
    save(tile, os.path.join(HERE, f"meter_{name}.png"))
if sys.argv[-1].endswith(".png"):
    save(np.concatenate([np.tile(t, (2, 1, 1)) for t in tiles.values()], 1), sys.argv[-1])
