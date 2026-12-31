"""Заливка шкалы броска: шесть бесшовных плиток 256×256, в игре они медленно ползут вверх.
Снизу вверх: тихая вода, листья, волны, ток, пламя, перламутр (client/BandFx).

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


def noise(freq, seed):
    """Плавные бесшовные волны: сумма синусов со случайными фазами."""
    r = np.random.default_rng(seed)
    out = np.zeros((S, S), np.float32)
    for _ in range(5):
        a, b = r.integers(-freq, freq + 1), r.integers(1, freq + 1)
        out += np.sin(2 * np.pi * (a * x + b * y + r.uniform()))
    return out / 5


def far(px, py):
    """Расстояние до точки на плитке, которая повторяется."""
    return np.hypot((x - px + 0.5) % 1 - 0.5, (y - py + 0.5) % 1 - 0.5)


def spots(c, list_, color, k, rim=0.0):
    for px, py, pr in list_:
        d = far(px, py) / pr
        c = mix(c, color, step(1.0, 0.7 if not rim else 0.92, d) * k)
        if rim:
            c = mix(c, color, step(0.2, 0.05, np.abs(d - 0.88)) * rim)
            hx, hy = (x - px + pr * 0.35 + 0.5) % 1 - 0.5, (y - py + pr * 0.4 + 0.5) % 1 - 0.5
            c = mix(c, rgb(255, 255, 255), step(0.24, 0.1, np.hypot(hx, hy) / pr) * 0.85)
    return c


# Шесть зон, шесть стихий. Правило палитры: тон растёт по кругу от воды к теплу, середина насыщенная,
# тень — тот же тон темнее, блик — почти белый. Рисунок крупный и плавный, без резких линий.


def calm():
    """SOFT: тихая вода и пузырьки."""
    c = mix(rgb(96, 186, 196), rgb(148, 220, 218), 0.5 + 0.5 * np.sin(2 * np.pi * y + 1.4 * noise(1, 3)))
    return spots(c, ((0.22, 0.2, 0.085), (0.7, 0.42, 0.11), (0.36, 0.72, 0.065), (0.84, 0.86, 0.055), (0.52, 0.08, 0.045)), rgb(226, 252, 248), 0.24, 0.7)


def leaves():
    """GOOD: листья на ветру."""
    c = mix(rgb(46, 172, 96), rgb(126, 220, 92), 0.5 + 0.5 * np.sin(2 * np.pi * (y + 0.12 * np.sin(2 * np.pi * x)) + noise(1, 5)))
    for px, py, pr, turn in ((0.24, 0.2, 0.17, 0.7), (0.72, 0.46, 0.2, -0.5), (0.26, 0.74, 0.16, 0.3), (0.78, 0.92, 0.13, 1.1)):
        dx, dy = (x - px + 0.5) % 1 - 0.5, (y - py + 0.5) % 1 - 0.5
        u, v = (dx * np.cos(turn) + dy * np.sin(turn)) / pr, (-dx * np.sin(turn) + dy * np.cos(turn)) / pr
        w = 0.42 * np.clip(1 - v * v, 0, 1)
        inside = step(1.08, 0.9, np.abs(u) / np.maximum(w, 1e-3)) * (np.abs(v) < 1)
        c = mix(c, mix(rgb(178, 244, 118), rgb(226, 255, 168), step(-0.3, 0.3, u)), inside * 0.9)
        c = mix(c, rgb(74, 190, 92), step(0.05, 0.02, np.abs(u)) * inside * 0.7)
    return c


def surf():
    """GREAT: волны с мягкой пеной."""
    c = mix(rgb(34, 118, 236), rgb(70, 196, 255), 0.5 + 0.5 * np.cos(y * 2 * np.pi * 3))
    for k in range(3):
        line = (k + 0.5) / 3 + 0.045 * np.sin(2 * np.pi * (x + k / 3)) + 0.012 * np.sin(2 * np.pi * (3 * x + k * 0.4))
        d = (y - line + 0.5) % 1 - 0.5
        c = mix(c, rgb(18, 84, 206), step(0.13, 0.0, d) * (d > 0) * 0.55)
        c = mix(c, rgb(236, 252, 255), step(0.034, 0.016, np.abs(d)))
        c = mix(c, rgb(150, 228, 255), step(0.03, 0.012, np.abs(d + 0.07)) * 0.55)
    return spots(c, ((0.2, 0.36, 0.035), (0.76, 0.03, 0.045), (0.6, 0.7, 0.03)), rgb(214, 246, 255), 0.4, 0.8)


def volt():
    """SUPER: фиолетовый ток."""
    c = mix(rgb(98, 62, 220), rgb(176, 122, 255), 0.5 + 0.5 * noise(1, 8) + 0.3 * np.sin(2 * np.pi * y))
    for k, (px, amp) in enumerate(((0.28, 0.1), (0.76, 0.085))):
        saw = np.abs(((y * 3 + k * 0.5) % 1) * 2 - 1) * 2 - 1
        d = np.abs((x - px - amp * saw + 0.5) % 1 - 0.5)
        c = mix(c, rgb(214, 170, 255), step(0.12, 0.0, d) * 0.6)
        c = mix(c, rgb(255, 246, 214), step(0.034, 0.018, d))
    return spots(c, ((0.52, 0.2, 0.03), (0.06, 0.62, 0.026), (0.5, 0.78, 0.034)), rgb(255, 240, 255), 0.95)


def flame():
    """EPIC: золотое пламя языками."""
    c = mix(rgb(244, 120, 26), rgb(255, 170, 40), 0.5 + 0.5 * np.sin(2 * np.pi * y))
    for k, (count, color, k2, wide) in enumerate(((2, rgb(255, 196, 62), 0.95, 0.30), (3, rgb(255, 236, 140), 0.95, 0.15))):
        for j in range(count):
            px, py = (j + 0.5 * k + 0.25) / count, (0.18 + j * 0.47 + k * 0.23) % 1
            dy = (y - py + 0.5) % 1 - 0.5
            v = (dy + 0.27) / 0.54  # 0 — кончик, 1 — низ
            w = wide * 0.62 * np.clip(v, 0, 1) ** 0.85 * np.sqrt(np.clip(1 - v ** 5, 0, 1))
            dx = (x - px - 0.05 * np.sin(v * 5 + j) + 0.5) % 1 - 0.5
            c = mix(c, color, step(1.1, 0.72, np.abs(dx) / np.maximum(w, 1e-3)) * (v > 0) * (v < 1) * k2)
    return spots(c, ((0.5, 0.52, 0.024), (0.05, 0.86, 0.03), (0.9, 0.3, 0.022)), rgb(255, 252, 220), 0.95)


def rainbow():
    """PERFECT: перламутр — вся радуга, но мягкая, и четырёхлучевые блики."""
    c = hue(y + x + 0.05 * noise(1, 2))
    c = mix(c, rgb(255, 255, 255), 0.2 + 0.36 * (0.5 + 0.5 * np.cos(2 * np.pi * (x * 2 + y * 2 + 0.1 * noise(1, 9)))) ** 3)
    for px, py, pr in ((0.25, 0.22, 0.2), (0.74, 0.5, 0.16), (0.3, 0.78, 0.15), (0.84, 0.94, 0.1), (0.64, 0.12, 0.08)):
        dx, dy = np.abs((x - px + 0.5) % 1 - 0.5) / pr, np.abs((y - py + 0.5) % 1 - 0.5) / pr
        star = np.sqrt(dx) + np.sqrt(dy)
        c = mix(c, rgb(255, 255, 255), step(1.0, 0.86, star))
        c = mix(c, rgb(255, 255, 255), np.clip(1 - np.hypot(dx, dy) * 1.1, 0, 1) ** 2 * 0.55)
    return c


def small(a):
    a = a.reshape(N, K, N, K, 3).mean((1, 3))
    return np.dstack([a, np.ones((N, N))])[::-1]  # Blender хранит строки снизу вверх


tiles = {f.__name__: small(f()) for f in (calm, leaves, surf, volt, flame, rainbow)}
for name, tile in tiles.items():
    save(tile, os.path.join(HERE, f"meter_{name}.png"))
if sys.argv[-1].endswith(".png"):
    save(np.concatenate([np.tile(t, (2, 1, 1)) for t in tiles.values()], 1), sys.argv[-1])
