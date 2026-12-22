"""Раскраска рыб: общие приёмы для art/fish/<вид>/build.py. p — точки (N, 3), color — (N, 3)."""

import numpy as np
from fishkit import mix, noise, rgb, step


def base(p, hex_color, rough=0.42):
    """Основа: ровный цвет, нулевой рельеф, шероховатость."""
    n = len(p)
    return np.tile(rgb(hex_color), (n, 1)), np.zeros(n, np.float32), np.full(n, rough, np.float32)


def near(p, at, r):
    """Мягкое пятно: 1 в точке at, гаснет на расстоянии r (число или три полуоси)."""
    d = (p - np.array(at, np.float32)) / np.array(r, np.float32)
    return np.exp(-(d**2).sum(1))


def both(p, at, r):
    """То же с двух сторон: x и -x."""
    x, y, z = at
    return np.maximum(near(p, (x, y, z), r), near(p, (-x, y, z), r))


def blush(color, p, at, r=0.09, k=0.75, hex_color="#FF8FB2"):
    return mix(color, rgb(hex_color), both(p, at, (r, r, r * 0.7)) * k)


def freckles(p, size, seed=0, fill=0.5):
    """Круглые крапинки вразброс: ячейки size, в каждой точка со случайным сдвигом и радиусом."""
    q = p / size
    cell = np.floor(q)
    best = np.zeros(len(p), np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = cell + np.array((dx, dy, dz))
                h = np.sin(c @ np.array((127.1, 311.7, 74.7)) + seed) * 43758.5453
                h = h - np.floor(h)
                j = 0.15 + 0.7 * np.stack([np.sin(h * 91.7 + k * 2.1) * 0.5 + 0.5 for k in range(3)], 1)
                d = np.linalg.norm(q - (c + j), axis=1)
                r = (0.3 + 0.3 * h) * (h < fill)
                best = np.maximum(best, step(r, r * 0.72, d) * (r > 0))
    return best


def glowline(d, width):
    """Светящаяся линия: d — расстояние до неё."""
    return np.exp(-((d / width) ** 2))
