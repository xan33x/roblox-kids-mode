"""Частицы воды, секций погружения и сияния рыб: мягкие спрайты вместо стандартных искр Roblox.

blender --background --factory-startup --python-exit-code 1 --python art/ui/water.py -- [лист.png]

Почти всё белое по прозрачному, цвет даёт игра (client/Sprites). Правило одно: яркая середина, мягкий
край, ни одной резкой ступени — на телефоне спрайт в 20 точек остаётся чистым пятном света.
"""

import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import save  # noqa: E402

K = 3
OUT = os.path.join(HERE, "water")


def field(w=256, h=256):
    y, x = np.mgrid[0 : h * K, 0 : w * K].astype(np.float32)
    return (x + 0.5) / (w * K) * 2 - 1, (y + 0.5) / (h * K) * 2 - 1


X, Y = field()
R, A = np.hypot(X, Y), np.arctan2(Y, X)


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bell(v, w):
    return np.exp(-((v / w) ** 2))


def white(alpha):
    return np.dstack([np.ones((*alpha.shape, 3), np.float32), np.clip(alpha, 0, 1)])


def rgb(*c):
    return np.array(c, np.float32) / 255


def edge():
    """Гасит всё у границы картинки: у частицы не видно квадрата."""
    return step(1.0, 0.86, R)


def bubble():
    rim = bell(R - 0.78, 0.055) * 0.9 + step(0.35, 0.8, R) * step(0.84, 0.78, R) * 0.34
    lit = bell(np.hypot((X + 0.34) * 1.0, (Y + 0.38) * 1.3), 0.15) + bell(np.hypot(X - 0.42, Y - 0.44), 0.075) * 0.7
    arc = bell(R - 0.6, 0.05) * bell(A + 2.3, 0.5) * 0.55
    return white((rim * (0.62 + 0.38 * np.cos(A + 2.4)) + lit + arc + step(0.84, 0.7, R) * 0.07) * edge())


def mote():
    return white(bell(R, 0.17) + bell(R, 0.42) * 0.42 * step(1, 0.5, R))


def streak():
    """Штрих лежит вдоль X: так Roblox кладёт его по полёту (VelocityParallel)."""
    core = bell(Y, 0.055) + bell(Y, 0.17) * 0.3
    return white(core * step(-1, 0.1, X) * step(1, 0.45, X))


def ring():
    """Волна: тонкий яркий край и мягкий свет внутрь."""
    return white((bell(R - 0.84, 0.028) + step(0.42, 0.84, R) ** 2 * step(0.88, 0.82, R) * 0.42) * step(1, 0.92, R))


def glint():
    """Блик: четыре тонких луча и мягкое ядро."""
    a = bell(X, 0.02 + 0.05 * np.clip(1 - np.abs(Y), 0, 1) ** 2) * np.clip(1 - np.abs(Y), 0, 1) ** 1.6
    b = bell(Y, 0.02 + 0.05 * np.clip(1 - np.abs(X), 0, 1) ** 2) * np.clip(1 - np.abs(X) / 0.72, 0, 1) ** 1.6
    return white(np.maximum(a, b) + bell(R, 0.13) + bell(R, 0.36) * 0.28)


def flake():
    out = np.zeros_like(R)
    for k in range(6):
        t = k * math.pi / 3
        u, v = X * math.cos(t) + Y * math.sin(t), -X * math.sin(t) + Y * math.cos(t)
        arm = bell(v, 0.036) * step(0.86, 0.76, u) * (u > 0)
        for at, long in ((0.34, 0.2), (0.56, 0.17)):
            for s in (-1, 1):
                du, dv = u - at, v * s
                along = du * 0.6 + dv * 0.8
                off = -du * 0.8 + dv * 0.6
                arm = np.maximum(arm, bell(off, 0.032) * (along > 0) * step(long + 0.06, long, along))
        out = np.maximum(out, arm)
    return white(out + bell(R, 0.12) + bell(R, 0.5) * 0.14)


def ember():
    """Уголёк: капля огня, острым концом вверх."""
    y = Y + 0.12
    w = 0.34 * np.sqrt(np.clip(1 - ((y - 0.24) / 0.5) ** 2, 0, 1)) * (y > 0.24) + (y <= 0.24) * 0.34 * step(-0.8, 0.3, y) ** 1.5
    body = step(1.15, 0.45, np.abs(X + 0.05 * np.sin(y * 5)) / np.maximum(w, 1e-3)) * (w > 0.004)
    return white(body + bell(np.hypot(X, y - 0.2), 0.4) * 0.35 * edge())


def leaf():
    """Лист водоросли с прожилкой, чуть изогнут."""
    x = X - 0.16 * np.sin((Y + 0.2) * 2.2)
    w = 0.33 * np.clip(np.sin((Y * 0.52 + 0.5) * math.pi), 0, 1) ** 0.85
    body = step(1.0, 0.9, np.abs(x) / np.maximum(w, 1e-3)) * (w > 0.012)
    vein = bell(x, 0.018) + bell(np.abs(((Y + np.abs(x) * 0.9) * 5) % 1 - 0.5), 0.07) * 0.4
    tone = 0.74 + 0.22 * step(-0.4, 0.4, x / np.maximum(w, 0.05)) + 0.2 * vein
    return np.dstack([np.clip(np.dstack([tone] * 3), 0, 1), body])


def petal():
    x = X / (0.62 * np.clip(np.sin(np.clip((Y + 0.86) / 1.7, 0, 1) ** 0.72 * math.pi), 0, 1) ** 0.6 + 1e-3)
    notch = step(0.0, 0.05, 0.84 - Y - 0.16 * bell(X, 0.1) - 0)
    body = step(1.0, 0.88, np.abs(x)) * notch * (np.abs(Y) < 0.86)
    tone = 0.8 + 0.2 * step(-0.9, 0.6, Y) - 0.09 * bell(X, 0.04) * step(0.7, -0.6, Y)
    return np.dstack([np.dstack([tone] * 3), body])


def coin():
    """Монета-наклейка с волной: цвет свой."""
    c = rgb(255, 196, 44) * np.ones((*R.shape, 1), np.float32)

    def lay(c, color, t):
        return c * (1 - t[..., None]) + rgb(*color) * t[..., None]

    c = lay(c, (255, 232, 130), step(0.5, -0.8, X * 0.6 + Y))
    c = lay(c, (214, 128, 16), step(0.62, 0.66, R) * step(0.72, 0.68, R))
    c = lay(c, (255, 244, 180), bell(R - 0.8, 0.035) * step(0.3, -0.6, X * 0.6 + Y))
    for k in (-1, 1):  # две волны посередине
        d = np.abs(Y - 0.17 * k - 0.1 * np.sin(X * 6.5))
        c = lay(c, (206, 118, 12), step(0.075, 0.05, d) * step(0.46, 0.4, np.abs(X)))
    c = lay(c, (168, 92, 8), step(0.84, 0.88, R))
    c = lay(c, (255, 255, 255), bell(np.hypot(X + 0.42, Y + 0.46), 0.12) * 0.85)
    return np.dstack([c, step(0.94, 0.91, R)])


def shard():
    """Осколок льда: три грани."""
    u = X / 0.36 + 0.16 * Y
    inside = step(1.0, 0.95, np.abs(u) + np.clip(np.abs(Y + 0.05) - 0.36, 0, 1) * 1.9)
    tone = np.where(u < -0.2, 0.74, np.where(u < 0.42, 1.0, 0.86)) + 0.08 * np.sign(Y + u * 0.3)
    line = bell(u + 0.2, 0.05) * 0.2
    return np.dstack([np.dstack([np.clip(tone + line, 0, 1)] * 3), inside * 0.92])


def caustic():
    """Сетка бликов воды, бесшовная: плёнка между биомами и рябь."""
    n = 256 * K
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) / n
    rng = np.random.default_rng(11)
    pts = rng.uniform(0, 1, (18, 2))
    near = np.full((2, n, n), 9.0, np.float32)
    wx = x + 0.022 * np.sin(2 * np.pi * (2 * y + 0.2)) + 0.012 * np.sin(2 * np.pi * (3 * x + y))
    wy = y + 0.022 * np.sin(2 * np.pi * (2 * x + 0.6)) + 0.012 * np.sin(2 * np.pi * (3 * y - x))
    for px, py in pts:
        d = np.hypot((wx - px + 0.5) % 1 - 0.5, (wy - py + 0.5) % 1 - 0.5)
        far = np.maximum(near[0], d)
        near[0] = np.minimum(near[0], d)
        near[1] = np.minimum(near[1], far)
    gap = near[1] - near[0]
    return white(bell(gap, 0.017) * 0.95 + bell(gap, 0.06) * 0.35 + 0.05)


def ribbon():
    """Лента хвоста, вдоль X: яркая жила, мягкие края и две тонкие нити."""
    n = 256 * K
    y, x = np.mgrid[0 : n // 4, 0:n].astype(np.float32)
    u, v = x / n, y / (n // 4) * 2 - 1
    a = bell(v, 0.2) + bell(v, 0.52) * 0.35
    for s in (-1, 1):
        a += bell(v - s * (0.4 + 0.12 * np.sin(2 * np.pi * u * 2)), 0.05) * 0.4
    return white(a * step(1, 0.8, np.abs(v)))


def godray():
    """Луч сквозь воду, вдоль X: полосы разной силы, к концу тают."""
    n = 256 * K
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    u, v = x / n, y / n * 2 - 1
    beam = np.zeros_like(u)
    for at, w, k in ((-0.5, 0.12, 0.5), (-0.2, 0.2, 0.85), (0.12, 0.1, 0.6), (0.4, 0.17, 0.75), (0.66, 0.07, 0.35)):
        beam += bell(v - at, w) * k
    return white(beam * step(1.0, 0.7, np.abs(v)) * step(0, 0.1, u) * step(1, 0.2, u) ** 1.3 * 0.85)


def halo():
    """Лучи за рыбой: тонкие и длинные вперемежку, без единого жёсткого края."""
    a = np.zeros_like(R)
    for k in range(14):
        t = k / 14 * 2 * math.pi
        d = np.abs((A - t + math.pi) % (2 * math.pi) - math.pi)
        long = 1.0 if k % 2 == 0 else 0.7
        a = np.maximum(a, bell(d, 0.055 + 0.05 * (k % 3 == 0)) * np.clip(1 - R / long, 0, 1) ** 1.1)
    return white(a * step(0.05, 0.3, R) + bell(R, 0.34) * 0.6)


def bolt():
    """Росчерк молнии."""
    knots = [(-0.96, 0.0), (-0.6, 0.2), (-0.36, -0.14), (-0.02, 0.17), (0.22, -0.2), (0.56, 0.1), (0.96, 0.0)]
    d = np.full_like(R, 9)
    for (y0, x0), (y1, x1) in zip(knots, knots[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((X - x0) * dx + (Y - y0) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.minimum(d, np.hypot(X - x0 - t * dx, Y - y0 - t * dy))
    fade = step(1, 0.5, np.abs(Y))
    return white((bell(d, 0.035) + bell(d, 0.14) * 0.42) * fade)


def note():
    """Мазок-волна: дуга, из которой складываются кольца звука."""
    arc = bell(R - 0.72, 0.05) * bell(A + math.pi / 2, 0.62)
    return white(arc + bell(R - 0.72, 0.16) * bell(A + math.pi / 2, 0.55) * 0.3)


def heart():
    x, y = X * 1.55, -Y * 1.55 + 0.12
    f = (x * x + y * y - 1) ** 3 - x * x * y ** 3
    gy, gx = np.gradient(f)
    away = f / np.maximum(np.hypot(gx, gy), 1e-6)  # точек до края
    return white((step(4, -4, away) * 0.96 + bell(R, 0.62) * 0.25) * edge())


def small(a):
    h, w = a.shape[0] // K, a.shape[1] // K
    pm = np.dstack([a[..., :3] * a[..., 3:], a[..., 3:]]).reshape(h, K, w, K, 4).mean((1, 3))
    alpha = np.maximum(pm[..., 3:], 1e-4)
    out = np.dstack([np.where(pm[..., 3:] > 2e-4, pm[..., :3] / alpha, 1), pm[..., 3:]])
    return np.clip(out, 0, 1)[::-1]  # Blender хранит строки снизу вверх


MADE = {f.__name__: small(f()) for f in (bubble, mote, streak, ring, glint, flake, ember, leaf, petal, coin, shard, caustic, ribbon, godray, halo, bolt, note, heart)}
os.makedirs(OUT, exist_ok=True)
for name, image in MADE.items():
    save(image, os.path.join(OUT, name + ".png"))
if sys.argv[-1].endswith(".png") and "--" in sys.argv:
    cells = []
    for image in MADE.values():
        cell = np.zeros((256, 256, 4), np.float32)
        cell[: image.shape[0], : image.shape[1]] = image
        back = np.ones((256, 256, 3), np.float32) * rgb(20, 62, 96)
        cells.append(np.dstack([back * (1 - cell[..., 3:]) + cell[..., :3] * cell[..., 3:], np.ones((256, 256))]))
    rows = [np.concatenate(cells[i : i + 6], 1) for i in range(0, 18, 6)]
    save(np.concatenate(rows[::-1], 0), sys.argv[-1])
