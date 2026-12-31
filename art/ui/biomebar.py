"""Полоска прохождения биома вверху экрана погружения: у каждого биома своя панорама и рамка.

blender --background --factory-startup --python-exit-code 1 --python art/ui/biomebar.py -- [pier reef … common sheet]

<биом>_fill.png 1024×96 — три секции биома слева направо, границы на x = 341 и 683 (секции — DiveMoods.ROWS);
<биом>_dim.png — она же, ещё не открытая; <биом>_frame.png 1152×224 — рамка, окно (64,64)–(1088,160) пустое;
mark, glow, edge — метка рекорда, сияние и кромка воды; sheet.jpg — проверочный лист.
"""

import math
import os
import random
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import pixels, save  # noqa: E402

OUT = os.path.join(HERE, "biomebar")
K = 4  # запас для гладких краёв
W, H = 1024, 96
FW, FH, PAD = 1152, 224, 64
CUT = (341, 683)
LIGHT = (-0.55, -0.835)  # свет сверху слева
TILE = 128


# --- Цвет и плавные ступени -------------------------------------------------------------------


def rgb(*c):
    return np.array(c, np.float32) / 255


WHITE = rgb(255, 255, 255)


def lerp(a, b, t):
    return a + (b - a) * t


def mix(c, color, t):
    return c + (color - c) * np.clip(t, 0, 1)[..., None]


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bell(v, w):
    return np.exp(-((v / w) ** 2))


# --- Фигуры: расстояние до края, внутри меньше нуля ---------------------------------------------


class Shape:
    def __init__(self, box, f):
        self.box, self.f = box, f


def circle(x, y, r):
    return Shape((x - r, y - r, x + r, y + r), lambda u, v: np.hypot(u - x, v - y) - r)


def oval(x, y, a, b):
    def f(u, v):
        k = np.hypot((u - x) / a, (v - y) / b)
        g = np.hypot((u - x) / a**2, (v - y) / b**2)
        return np.where(k > 0.05, k * (k - 1) / np.maximum(g, 1e-4), -min(a, b))

    return Shape((x - a, y - b, x + a, y + b), f)


def rect(x0, y0, x1, y1, r=0.0):
    cx, cy, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - r, (y1 - y0) / 2 - r

    def f(u, v):
        a, b = np.abs(u - cx) - hx, np.abs(v - cy) - hy
        return np.hypot(np.maximum(a, 0), np.maximum(b, 0)) + np.minimum(np.maximum(a, b), 0) - r

    return Shape((x0, y0, x1, y1), f)


def poly(points, r=0.0):
    """Многоугольник; r скругляет углы наружу."""
    p = np.array(points, np.float32)

    def f(u, v):
        d, sign = np.full(u.shape, 1e9, np.float32), np.ones(u.shape, np.float32)
        for i in range(len(p)):
            (ax, ay), (bx, by) = p[i], p[i - 1]
            ex, ey, wx, wy = bx - ax, by - ay, u - ax, v - ay
            t = np.clip((wx * ex + wy * ey) / max(ex * ex + ey * ey, 1e-6), 0, 1)
            d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
            c1, c2, c3 = v >= ay, v < by, ex * wy > ey * wx
            sign = np.where((c1 & c2 & c3) | (~c1 & ~c2 & ~c3), -sign, sign)
        return sign * np.sqrt(d) - r

    return Shape((p[:, 0].min() - r, p[:, 1].min() - r, p[:, 0].max() + r, p[:, 1].max() + r), f)


def curve(points, n=8):
    """Плавная линия через точки."""
    p = np.array([points[0], *points, points[-1]], np.float32)
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1 : i + 3]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3))
    return np.array([*out, p[-2]])


def tube(points, radii):
    """Трубка вдоль линии. После расчёта хранит along (путь) и side (вбок): по ним кладём рисунок."""
    p = np.array(points, np.float32)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    if callable(radii):
        r = np.array([radii(t) for t in s / s[-1]], np.float32)
    else:
        r = np.interp(s / s[-1], np.linspace(0, 1, len(radii)), radii)
    top = float(r.max())
    shape = Shape((p[:, 0].min() - top, p[:, 1].min() - top, p[:, 0].max() + top, p[:, 1].max() + top), None)

    def f(u, v):
        d = np.full(u.shape, 1e3, np.float32)
        along, side = np.zeros_like(d), np.zeros_like(d)
        u0, u1, v0, v1 = u.min(), u.max(), v.min(), v.max()
        for i in range(len(p) - 1):
            (ax, ay), (bx, by) = p[i], p[i + 1]
            far = top + 30
            if min(ax, bx) - far > u1 or max(ax, bx) + far < u0 or min(ay, by) - far > v1 or max(ay, by) + far < v0:
                continue
            ex, ey = bx - ax, by - ay
            long = max(math.hypot(ex, ey), 1e-4)
            t = np.clip(((u - ax) * ex + (v - ay) * ey) / long**2, 0, 1)
            here = np.hypot(u - ax - ex * t, v - ay - ey * t) - (r[i] + (r[i + 1] - r[i]) * t)
            near = here < d
            d = np.where(near, here, d)
            along = np.where(near, s[i] + t * long, along)
            side = np.where(near, ((v - ay) * ex - (u - ax) * ey) / long, side)
        shape.along, shape.side = along, side
        return d

    shape.f = f
    return shape


def join(shapes, k=0.0):
    """Объединение; k — мягкость стыка."""

    def f(u, v):
        d = None
        for s in shapes:
            e = s.f(u, v)
            if d is None:
                d = e
            elif k:
                h = np.clip(0.5 + 0.5 * (d - e) / k, 0, 1)
                d = d * (1 - h) + e * h - k * h * (1 - h)
            else:
                d = np.minimum(d, e)
        return d

    b = np.array([s.box for s in shapes])
    return Shape((b[:, 0].min(), b[:, 1].min(), b[:, 2].max(), b[:, 3].max()), f)


def cut(a, b):
    return Shape(a.box, lambda u, v: np.maximum(a.f(u, v), -b.f(u, v)))


def under(line, x0, x1, bottom):
    """Всё ниже линии: дно, склон."""
    ys = line(np.linspace(x0, x1, 200))
    return Shape((x0, float(np.min(ys)), x1, bottom), lambda u, v: (line(u) - v) * 0.92)


# --- Холст и перо --------------------------------------------------------------------------------


class Art:
    def __init__(self, w, h, back=None):
        self.w, self.h = w, h
        self.c = np.zeros((h * K, w * K, 3), np.float32)
        self.a = np.zeros((h * K, w * K), np.float32)
        if back is not None:
            self.c[:], self.a[:] = back, 1

    def at(self, x=0.0, y=0.0, s=1.0, turn=0.0, flip=False):
        return Pen(self, x, y, s, math.radians(turn), flip)

    def over(self, win, color, alpha):
        ys, xs = win
        k = alpha[..., None]
        self.c[ys, xs] = self.c[ys, xs] * (1 - k) + color * k
        self.a[ys, xs] = self.a[ys, xs] * (1 - alpha) + alpha

    def small(self):
        """Уменьшение; у прозрачных точек цвет тянем от края, чтобы не было тёмной каймы."""
        c = self.c.reshape(self.h, K, self.w, K, 3).mean((1, 3))
        a = self.a.reshape(self.h, K, self.w, K).mean((1, 3))
        return np.dstack([bleed(c, a), a])


def bleed(c, a):
    out = c / np.maximum(a, 1e-4)[..., None]
    levels = [(c, a)]
    while min(levels[-1][1].shape) > 1:
        cc, aa = levels[-1]
        h, w = aa.shape[0] // 2 * 2, aa.shape[1] // 2 * 2
        levels.append((cc[:h, :w].reshape(h // 2, 2, w // 2, 2, 3).sum((1, 3)), aa[:h, :w].reshape(h // 2, 2, w // 2, 2).sum((1, 3))))
    todo = a < 0.02
    ys, xs = np.nonzero(todo)
    left = np.ones(len(ys), bool)
    for i, (cc, aa) in enumerate(levels[1:], 1):
        yy, xx = np.minimum(ys >> i, aa.shape[0] - 1), np.minimum(xs >> i, aa.shape[1] - 1)
        hit = left & (aa[yy, xx] > 0.05)
        out[ys[hit], xs[hit]] = cc[yy[hit], xx[hit]] / aa[yy[hit], xx[hit]][:, None]
        left &= ~hit
    return out


class Pen:
    """Место, размер и поворот рисунка. Свет и толщина контура — всегда в точках картинки."""

    def __init__(self, art, x, y, s, turn, flip):
        self.art, self.x, self.y, self.s, self.turn, self.flip = art, x, y, s, turn, flip
        self.cos, self.sin = math.cos(turn), math.sin(turn)

    def at(self, x=0.0, y=0.0, s=1.0, turn=0.0, flip=False):
        fx = -x if self.flip else x
        t = math.radians(-turn if self.flip else turn)
        return Pen(self.art, self.x + (fx * self.cos - y * self.sin) * self.s, self.y + (fx * self.sin + y * self.cos) * self.s, self.s * s, self.turn + t, self.flip != flip)

    def tiles(self, box, pad):
        x0, y0, x1, y1 = box
        q = np.array([(x0, y0), (x1, y0), (x0, y1), (x1, y1)], np.float32)
        if self.flip:
            q[:, 0] *= -1
        px = self.x + (q[:, 0] * self.cos - q[:, 1] * self.sin) * self.s
        py = self.y + (q[:, 0] * self.sin + q[:, 1] * self.cos) * self.s
        ax, bx = max(int((px.min() - pad) * K), 0), min(int((px.max() + pad) * K) + 1, self.art.w * K)
        ay, by = max(int((py.min() - pad) * K), 0), min(int((py.max() + pad) * K) + 1, self.art.h * K)
        if ay >= by:
            return
        for x in range(ax, bx, TILE * K):
            end = min(x + TILE * K, bx)
            m0, m1 = max(x - 2, 0), min(end + 2, self.art.w * K)  # поля нужны наклону
            Y, X = np.mgrid[ay:by, m0:m1].astype(np.float32)
            X, Y = ((X + 0.5) / K - self.x) / self.s, ((Y + 0.5) / K - self.y) / self.s
            u, v = X * self.cos + Y * self.sin, -X * self.sin + Y * self.cos
            keep = slice(x - m0, x - m0 + end - x)
            yield (slice(ay, by), slice(x, end)), keep, (-u if self.flip else u), v

    def put(self, shape, base, ink=None, ow=3.0, bevel=8.0, light=None, dark=None, gloss=0.6, foot=None, tex=None, alpha=1.0):
        """Наклейка: тёмный контур, объём от света сверху слева, блик. foot — цвет к низу фигуры."""
        base = np.asarray(base, np.float32)
        light = base + (WHITE - base) * 0.5 if light is None else light
        dark = base * rgb(150, 140, 175) if dark is None else dark
        ink = base * 0.22 + self.art.ink * 0.55 if ink is None else ink
        for win, keep, u, v in self.tiles(shape.box, ow + 2):
            d = shape.f(u, v) * self.s
            if d.min() > ow + 1:
                continue
            gy, gx = np.gradient(d)
            n = np.maximum(np.hypot(gx, gy), 1e-5)
            face = (gx * LIGHT[0] + gy * LIGHT[1]) / n
            t = np.clip(-d / bevel, 0, 1)
            lit = face * (1 - t) ** 0.8
            c = np.broadcast_to(base, (*d.shape, 3)).copy()
            if foot is not None:
                c = mix(c, foot, step(shape.box[1], shape.box[3], v))
            if tex:
                c = tex(c, u, v, d)
            c = mix(c, dark, step(0.05, 0.75, -lit) * 0.9)
            c = mix(c, light, step(0.05, 0.75, lit) * 0.85)
            if gloss:
                c = mix(c, WHITE, step(0.62, 0.9, face) * step(0.16, 0.3, t) * step(0.62, 0.44, t) * gloss)
            inside = np.clip(0.5 - d * K, 0, 1)
            c = ink + (c - ink) * inside[..., None]
            a = np.clip(0.5 - (d - ow) * K, 0, 1) * alpha
            self.art.over(win, c[:, keep], a[:, keep])

    def flat(self, shape, color, soft=0.0, alpha=1.0):
        """Ровное пятно; soft — размытие края в точках."""
        for win, keep, u, v in self.tiles(shape.box, soft + 2):
            d = shape.f(u, v) * self.s
            a = step(soft, -soft, d) if soft else np.clip(0.5 - d * K, 0, 1)
            self.art.over(win, np.asarray(color, np.float32), (a * alpha)[:, keep])

    def glow(self, x, y, r, color, power=0.7):
        for win, keep, u, v in self.tiles((x - r, y - r, x + r, y + r), 0):
            q = np.hypot(u - x, v - y) / r
            self.art.over(win, np.asarray(color, np.float32), (np.clip(1 - q, 0, 1) ** 2 * power)[:, keep])

    def dot(self, x, y, r, color, alpha=1.0):
        self.flat(circle(x, y, r), color, 0, alpha)


# --- Панорама: вода и общие мелочи ---------------------------------------------------------------


def panorama(rows, ink, blur=70):
    """Вода трёх секций: сверху свет, внизу глубина, стык размыт."""
    X, Y = np.meshgrid((np.arange(W * K) + 0.5) / K, (np.arange(H * K) + 0.5) / K / H)
    X, Y = X.astype(np.float32), Y.astype(np.float32)
    k1, k2 = step(CUT[0] - blur, CUT[0] + blur, X), step(CUT[1] - blur, CUT[1] + blur, X)
    out = 0
    for k, (fog, top, deep) in zip((1 - k1, k1 * (1 - k2), k2), rows):
        c = np.broadcast_to(rgb(*top), (*X.shape, 3))
        c = mix(mix(c, rgb(*fog), step(0, 0.55, Y)), rgb(*deep), step(0.45, 1.15, Y))
        out = out + c * k[..., None]
    art = Art(W, H, out)
    art.ink = rgb(*ink)
    return art


def rays(art, xs, color, alpha=0.3, lean=26):
    """Косые лучи солнца, книзу гаснут."""
    pen = art.at()
    for x, wide in xs:
        for win, keep, u, v in pen.tiles((x - lean - wide, 0, x + wide, H), 2):
            q = (u - x + lean * v / H) / (wide * (0.6 + 0.6 * v / H))
            art.over(win, color, (step(1, 0.45, np.abs(q)) * (1 - v / H) ** 0.8 * alpha)[:, keep])


def bubble(pen, x, y, r, color=WHITE):
    pen.dot(x, y, r, color, 0.22)
    pen.flat(cut(circle(x, y, r), circle(x, y, r - max(1.6, r * 0.2))), color, 0, 0.85)
    pen.dot(x - r * 0.35, y - r * 0.38, r * 0.24, WHITE, 0.95)


def wave(pen, x0, x1, y, amp, long, color, thick=2.2, alpha=0.8, phase=0.0):
    """Светлая линия ряби, к концам тоньше."""
    xs = np.linspace(x0, x1, 40)
    pen.flat(tube(np.stack([xs, y + amp * np.sin((xs - x0) / long * 2 * math.pi + phase)], 1), [0.3, thick, thick, 0.3]), color, 0, alpha)


def spark(pen, x, y, r, color=WHITE, alpha=1.0):
    """Четырёхлучевой блик."""
    q = []
    for i in range(8):
        a = i * math.pi / 4
        k = r if i % 2 == 0 else r * 0.2
        q.append((x + math.sin(a) * k, y - math.cos(a) * k))
    pen.glow(x, y, r * 1.3, color, 0.5 * alpha)
    pen.flat(poly(q), WHITE, 0, alpha)


def star(n, big, small, turn=0.0):
    return [((big if i % 2 == 0 else small) * math.sin(turn + i * math.pi / n), -(big if i % 2 == 0 else small) * math.cos(turn + i * math.pi / n)) for i in range(2 * n)]


# --- Sunny Shallows ------------------------------------------------------------------------------


def starfish(pen, color, dots, ow=3):
    arms = [tube([(0, 0), (math.sin(a) * 23, -math.cos(a) * 23)], [11, 5]) for a in (i * 2 * math.pi / 5 for i in range(5))]
    pen.put(join(arms, 5), color, ow=ow, bevel=9 * pen.s)
    for i in range(5):
        a = i * 2 * math.pi / 5
        for r, w in ((9, 2.7), (17, 2.1)):
            pen.dot(math.sin(a) * r, -math.cos(a) * r, w, dots)
    pen.dot(0, 0, 3, dots)


def scallop(pen, color, rib, ow=3):
    """Ракушка-гребешок, замком вниз."""
    q = []
    for i in range(57):
        a = lerp(-1.22, 1.22, i / 56)
        r = 30 + 2.6 * abs(math.sin((a + 1.22) / 2.44 * math.pi * 7))
        q.append((math.sin(a) * r, 10 - math.cos(a) * r))
    q += [(8, 14), (-8, 14)]

    def ribs(c, u, v, d):
        a = np.arctan2(u, 12 - v)
        c = mix(c, rib, bell(((a + 1.22) / 2.44 * 7 + 0.5) % 1 - 0.5, 0.16) * 0.85)
        return mix(c, WHITE, bell(np.hypot(u, v - 10) - 20, 2.6) * 0.4)

    pen.put(rect(-11, 8, 11, 17, 3), color * 0.94, ow=ow, bevel=4, gloss=0)
    pen.put(poly(q, 1), color, ow=ow, bevel=8 * pen.s, tex=ribs, gloss=0.4)


def conch(pen, color, band, ow=3):
    """Витая раковина, остриём вправо вверх."""
    pen.put(oval(-9, 5, 17, 14), color, ow=ow, bevel=10 * pen.s)
    pen.put(oval(-13, 8, 8, 7), band, ow=0, bevel=5, gloss=0)
    for x, y, r in ((6, -4, 11.5), (17, -11, 8.5), (25.5, -17, 5.8), (32, -21.5, 3.4)):
        pen.put(oval(x, y, r * 0.86, r), lerp(color, band, 0.25 if r in (11.5, 5.8) else 0), ow=ow * 0.8, bevel=6 * pen.s)


def grass(pen, blades, color, ow=2.4):
    for x, tall, lean, w in blades:
        pts = curve([(x, 4), (x + lean * 0.1, -tall * 0.35), (x + lean * 0.75, -tall * 0.7), (x + lean, -tall)])
        pen.put(tube(pts, [w * 0.7, w, w * 0.8, 0.8]), color, ow=ow, bevel=4, gloss=0.35)


def coin(pen, ow=2.2):
    pen.put(circle(0, 0, 9), rgb(255, 202, 52), ink=rgb(134, 66, 8), ow=ow, bevel=3, gloss=0)
    pen.flat(cut(circle(0, 0, 6.4), circle(0, 0, 5)), rgb(222, 138, 20))
    pen.flat(oval(-3.4, -3.6, 2.4, 1.6), WHITE, 0, 0.9)


def chest(pen):
    ink = rgb(66, 28, 14)
    gold, wood = rgb(255, 204, 60), rgb(176, 98, 44)
    pen.put(rect(-36, -46, 36, -14, 13), wood * 0.72, ink=ink, bevel=8, gloss=0)
    pen.put(rect(-29, -38, 29, -10, 9), rgb(92, 42, 26), ink=ink, ow=0, bevel=10, gloss=0)
    pen.glow(0, -18, 42, rgb(255, 232, 130), 0.9)
    for x, y in ((-24, -14), (-9, -19), (8, -20), (23, -14), (-16, -10), (0, -12), (16, -10)):
        coin(pen.at(x, y, 1.15))
    pen.put(rect(-38, -8, 38, 30, 4), wood, ink=ink, bevel=6, gloss=0, foot=wood * 0.78,
            tex=lambda c, u, v, d: mix(c, rgb(96, 46, 20), bell((v + 8) % 13 - 6.5, 1.2) * 0.8))
    for x in (-29, 23):
        pen.put(rect(x, -8, x + 7, 30, 1), gold, ink=ink, ow=1.6, bevel=3, gloss=0.3)
    pen.put(rect(-38, -9, 38, -2, 2), gold, ink=ink, ow=2, bevel=3, gloss=0.4)
    pen.put(rect(-8, -9, 8, 9, 3), rgb(255, 226, 112), ink=ink, ow=2.2, bevel=4)
    pen.dot(0, -1.4, 2.6, ink)
    pen.flat(rect(-1.3, -1, 1.3, 5), ink)


def gem(pen, color, ow=2.4):
    pen.put(poly([(-11, -4), (-6, -10), (6, -10), (11, -4), (0, 11)]), color, ow=ow, bevel=3, gloss=0)
    pen.flat(poly([(-9, -4), (-5, -8.5), (-1, -4)]), WHITE, 0, 0.75)
    pen.flat(poly([(-4, -3.4), (4, -3.4), (0, 9)]), WHITE, 0, 0.35)


def anchor(pen, color, ow=3):
    pen.put(cut(circle(0, -34, 9), circle(0, -34, 4.4)), color, ow=ow, bevel=4)
    hook = [(math.sin(a) * 27, 2 + math.cos(a) * 24) for a in np.linspace(-1.35, 1.35, 16)]
    parts = [tube([(0, -26), (0, 26)], [4.2, 5]), tube([(-15, -18), (15, -18)], [3.6, 3.6]), tube(hook, [4, 5.5, 4]),
             poly([(-35, 9), (-26, -8), (-18, 9)], 1), poly([(35, 9), (26, -8), (18, 9)], 1)]
    pen.put(join(parts, 3), color, ow=ow, bevel=5)


def wheel(pen, color, ow=3):
    """Штурвал, наполовину в песке."""
    spokes = [tube([(0, 0), (math.sin(a) * 39, -math.cos(a) * 39)], [3.2, 3, 3, 4.6]) for a in (i * math.pi / 4 for i in range(8))]
    pen.put(join(spokes), color * 0.86, ow=ow, bevel=4, gloss=0)
    pen.put(cut(circle(0, 0, 29), circle(0, 0, 20)), color, ow=ow, bevel=5, gloss=0.5)
    pen.put(circle(0, 0, 8), rgb(255, 204, 70), ow=ow * 0.8, bevel=6)


def fish(pen, color, belly, ow=2.4):
    """Простая рыбка носом вправо."""
    pen.put(poly([(-10, 0), (-21, -9), (-18, 0), (-21, 9)], 1), color * 0.85, ow=ow, bevel=4, gloss=0)
    pen.put(oval(0, 0, 14, 8), color, foot=belly, ow=ow, bevel=6)
    pen.dot(7, -1.5, 2.6, WHITE)
    pen.dot(7.7, -1.5, 1.5, rgb(16, 20, 50))


def pier_fill():
    art = panorama((((60, 192, 222), (214, 252, 244), (30, 140, 196)), ((44, 160, 208), (150, 232, 240), (22, 98, 170)), ((28, 120, 180), (104, 200, 224), (12, 62, 132))), (10, 44, 84))
    p = art.at()
    rays(art, ((52, 18), (118, 26), (206, 20), (290, 24), (404, 16), (520, 20), (640, 14)), rgb(255, 255, 226), 0.55)
    for x, y, long in ((8, 14, 96), (128, 26, 84), (222, 12, 100), (60, 40, 70), (330, 20, 80), (470, 14, 70)):
        wave(p, x, x + long, y, 3.4, 42, rgb(255, 255, 240), 2.3, 0.85)
    # Дальняя гряда и волнистый песок
    back = lambda x: 74 + 5 * np.sin(x / 47 + 1) + 3 * np.sin(x / 23)
    p.flat(under(back, 0, W, H), rgb(120, 206, 206), 0, 0.55)
    sand = lambda x: 80 + 5 * np.sin(x / 38) + 2 * np.sin(x / 17 + 2)
    p.put(under(sand, -9, W + 9, H + 20), rgb(255, 226, 158), ink=rgb(150, 98, 58), ow=2.6, bevel=9, gloss=0, foot=rgb(226, 166, 96),
          tex=lambda c, u, v, d: mix(mix(c, rgb(214, 158, 100), bell((v - sand(u) * 0.9 + 2 * np.sin(u / 9)) % 8 - 4, 1.1) * 0.55), rgb(190, 142, 128), step(520, 780, u) * 0.5))
    for x, y in ((186, 34), (202, 26), (206, 40), (222, 32), (656, 30), (670, 22), (676, 36)):
        p.flat(join([oval(x, y, 6.4, 3), poly([(x - 5, y), (x - 11, y - 3.6), (x - 11, y + 3.6)])]), rgb(48, 142, 192), 0, 0.6)
    # Мель: трава, морская звезда, пузыри
    grass(p.at(30, 84), ((-9, 34, -9, 4.4), (0, 52, 5, 5), (10, 38, 13, 4.4)), rgb(74, 206, 118))
    starfish(p.at(112, 66, 0.98, -12), rgb(255, 110, 78), rgb(255, 216, 150))
    grass(p.at(184, 86), ((-7, 30, -8, 4), (3, 44, 7, 4.6)), rgb(54, 188, 130))
    p.at(236, 80).put(oval(0, 0, 20, 12), rgb(168, 196, 210), bevel=9)
    p.at(258, 85).put(oval(0, 0, 13, 8), rgb(126, 162, 190), bevel=7)
    for x, y, r in ((70, 46, 7), (84, 26, 4.5), (152, 40, 5), (238, 50, 6.5), (252, 34, 4), (300, 44, 5)):
        bubble(p, x, y, r)
    # Ракушечный сад
    scallop(p.at(338, 72, 0.86, -14), rgb(255, 214, 160), rgb(240, 150, 104))
    scallop(p.at(410, 62, 1.18, 6), rgb(255, 158, 178), rgb(232, 92, 132))
    conch(p.at(484, 66, 1.12), rgb(255, 238, 204), rgb(255, 160, 104))
    # Открытая ракушка с жемчужиной
    q = p.at(568, 74, 1.05)
    scallop(q.at(0, -10, 1.06), rgb(196, 160, 255), rgb(146, 104, 228))
    q.put(oval(0, 8, 31, 11), rgb(222, 196, 255), bevel=8, gloss=0.3)
    q.put(oval(0, 4, 23, 6), rgb(255, 190, 214), ow=1.6, bevel=5, gloss=0)
    q.glow(0, -4, 26, rgb(255, 250, 230), 0.8)
    q.put(circle(0, -4, 10), rgb(255, 250, 244), ink=rgb(120, 84, 150), ow=2.4, bevel=9, dark=rgb(206, 178, 226))
    for x, y, r in ((372, 26, 5), (452, 28, 6), (530, 24, 5), (612, 40, 6), (624, 22, 4)):
        bubble(p, x, y, r)
    grass(p.at(636, 86), ((-6, 34, -8, 4), (4, 46, 8, 4.6)), rgb(40, 162, 140))
    # Затонувший клад
    anchor(p.at(712, 52, 1.0, 16), rgb(126, 156, 184))
    chest(p.at(818, 60, 1.06, -4))
    for x, y, t in ((764, 84, 0), (782, 80, 10), (874, 82, 0), (892, 84, 0), (884, 73, 0), (962, 85, 0), (980, 83, 0)):
        coin(p.at(x, y, 1.1, t))
    gem(p.at(918, 74, 1.25, -8), rgb(255, 78, 118))
    gem(p.at(944, 78, 1.0, 12), rgb(70, 226, 178))
    wheel(p.at(996, 62, 1.0, 10), rgb(186, 112, 60))
    for x, y, r in ((772, 34, 5), (900, 40, 8), (936, 30, 6), (966, 48, 6), (744, 20, 4)):
        spark(p, x, y, r * 1.35, rgb(255, 236, 150))
    return art


def plank(pen, x0, y0, x1, y1, color, seed, ow=3):
    r = random.Random(seed)
    knots = [(r.uniform(x0 + 20, x1 - 20), r.uniform(y0 + 7, y1 - 7)) for _ in range(max(1, int((x1 - x0) / 130)))]

    def grain(c, u, v, d):
        w = v + 2.2 * np.sin(u / 31 + seed) + 1.1 * np.sin(u / 13 + seed * 2)
        for kx, ky in knots:
            w = w + 5 * np.sign(v - ky) * bell(np.hypot((u - kx) / 2, v - ky), 7)
        c = mix(c, color * 0.68, bell((w - y0) % 8.5 - 4.2, 1.1) * 0.7)
        for kx, ky in knots:
            c = mix(c, color * 0.55, step(5, 3, np.hypot((u - kx) / 1.7, v - ky)))
        return c

    pen.put(rect(x0, y0, x1, y1, 5), color, ink=rgb(70, 32, 18), ow=ow, bevel=5, gloss=0, tex=grain)


def rope(pen, points, r, ow=3):
    s = tube(points, [r, r])

    def twist(c, u, v, d):
        t = (s.along + s.side * 1.1) / (r * 1.35)
        return mix(mix(c, rgb(150, 92, 44), bell(t % 1 - 0.5, 0.13)), rgb(255, 240, 196), bell((t + 0.5) % 1 - 0.5, 0.2) * 0.6)

    pen.put(s, rgb(236, 192, 120), ink=rgb(84, 42, 18), ow=ow, bevel=r, gloss=0, tex=twist)


def frame(ink):
    art = Art(FW, FH)
    art.ink = rgb(*ink)
    return art


def window(art, line, edge, thick=6):
    """Кант вокруг окна и само окно: пусто, край ровно по точкам."""
    p = art.at()
    outer, hole = rect(PAD - thick - 3, PAD - thick - 3, FW - PAD + thick + 3, FH - PAD + thick + 3, 6), rect(PAD - 3, PAD - 3, FW - PAD + 3, FH - PAD + 3)
    p.flat(outer, line)
    p.flat(rect(PAD - thick, PAD - thick, FW - PAD + thick, FH - PAD + thick, 3), edge)
    p.flat(hole, line)
    art.c[PAD * K : (FH - PAD) * K, PAD * K : (FW - PAD) * K] = 0
    art.a[PAD * K : (FH - PAD) * K, PAD * K : (FW - PAD) * K] = 0
    return art


def pier_frame():
    art = frame((58, 28, 20))
    p = art.at()
    # Доски вдоль полосы, встык
    plank(p, 40, 36, 420, 66, rgb(206, 134, 72), 1)
    plank(p, 416, 38, 760, 66, rgb(222, 150, 84), 2)
    plank(p, 756, 36, 1112, 66, rgb(202, 128, 68), 3)
    plank(p, 40, 158, 330, 188, rgb(196, 122, 64), 4)
    plank(p, 326, 158, 700, 186, rgb(212, 140, 76), 5)
    plank(p, 696, 158, 1112, 188, rgb(190, 116, 62), 6)
    for x in (400, 436, 740, 776):
        p.at(x, 46).put(circle(0, 0, 4.6), rgb(176, 188, 204), ow=2, bevel=3, gloss=0)
    for x in (310, 346, 680, 716):
        p.at(x, 178).put(circle(0, 0, 4.6), rgb(176, 188, 204), ow=2, bevel=3, gloss=0)
    # Канат провисает под нижней доской
    for a, b in ((60, 404), (404, 748), (748, 1092)):
        rope(p, curve([(a, 184), (a + 86, 199), ((a + b) / 2, 204), (b - 86, 199), (b, 184)], 10), 5.5, 2.6)
    for x in (404, 748):
        p.at(x, 187).put(circle(0, 0, 9), rgb(240, 198, 128), ink=rgb(84, 42, 18), ow=2.6, bevel=8, gloss=0.3)
    # Сваи по краям
    for x, flip in ((35, False), (FW - 35, True)):
        q = p.at(x, 0, 1, 0, flip)
        q.put(rect(-24, 16, 24, 212, 8), rgb(178, 106, 58), ink=rgb(62, 28, 16), ow=3.6, bevel=16, gloss=0,
              tex=lambda c, u, v, d: mix(c, rgb(118, 62, 32), bell((u + 2.5 * np.sin(v / 19)) % 11 - 5.5, 1.3) * 0.75))
        q.put(oval(0, 19, 24, 9.5), rgb(240, 186, 118), ink=rgb(62, 28, 16), ow=3.6, bevel=5, gloss=0,
              tex=lambda c, u, v, d: mix(c, rgb(186, 118, 62), bell(np.hypot(u / 2.5, v - 19) % 4 - 2, 0.7) * 0.8))
        for y in (54, 68, 82):
            rope(q, curve([(-23, y - 3), (-9, y + 3), (9, y + 3), (22, y - 3)]), 6.6, 2.6)
        rope(q, curve([(4, 84), (-8, 104), (-2, 126), (-12, 142)]), 5.5)
        rope(q, curve([(4, 84), (14, 100), (10, 116)]), 5.5)
        q.put(oval(3, 78, 13, 11), rgb(246, 206, 138), ink=rgb(84, 42, 18), ow=3, bevel=9, gloss=0.3)
    starfish(p.at(50, 186, 1.18, -14), rgb(255, 112, 80), rgb(255, 222, 156), 3.6)
    scallop(p.at(FW - 46, 182, 1.06, 10), rgb(255, 170, 188), rgb(236, 98, 136), 3.6)
    scallop(p.at(FW - 92, 200, 0.55, -12), rgb(255, 224, 170), rgb(240, 158, 108), 3)
    conch(p.at(112, 201, 0.66), rgb(255, 240, 210), rgb(255, 164, 108), 3)
    return window(art, rgb(58, 26, 16), rgb(255, 214, 140))


# --- Coral Reef ----------------------------------------------------------------------------------


def branch(pen, color, tip, tall, seed, wide=6.0, spread=0.55, depth=3, ow=3, ink=None, alpha=1.0):
    """Ветвистый коралл: корень в нуле, растёт вверх, кончики светлее."""
    r, parts = random.Random(seed), []

    def grow_twig(x, y, a, long, w, left):
        ex, ey = x + math.sin(a) * long, y - math.cos(a) * long
        parts.append(tube([(x, y), (ex, ey)], [w, w * 0.84]))
        if left:
            for side in (-1, 1):
                grow_twig(ex, ey, a + side * spread * r.uniform(0.75, 1.2), long * r.uniform(0.72, 0.9), w * 0.84, left - 1)

    grow_twig(0, 4, r.uniform(-0.1, 0.1), tall * 0.42, wide, depth - 1)
    shape = join(parts, 3)
    top = shape.box[1]
    pen.put(shape, color, ink=ink, ow=ow, bevel=wide * 0.95 * pen.s, alpha=alpha, gloss=0.5,
            tex=lambda c, u, v, d: mix(c, tip, step(top * 0.55, top * 0.95, v)))


def sponges(pen, pipes, color, hole, ow=3):
    """Губки-трубы с тёмным отверстием."""
    for x, tall, w in pipes:
        pen.put(tube([(x, 6), (x, -tall)], [w * 0.8, w]), color, ow=ow, bevel=w * 0.9)
        pen.flat(oval(x, -tall - w * 0.3, w * 0.66, w * 0.42), hole)


def anemone(pen, color, tip, n=9, tall=30, ow=2.6):
    arms = []
    for i in range(n):
        k = i / (n - 1) * 2 - 1
        arms.append((abs(k), curve([(k * 11, 4), (k * 20, -tall * 0.5), (k * 27 + 3 * math.sin(i * 2.1), -tall * (1.02 - 0.35 * k * k))])))
    for _, pts in sorted(arms, key=lambda a: -a[0]):
        pen.put(tube(pts, [4, 3.6, 3.4, 4.6]), color, ow=ow, bevel=4, gloss=0.3)
        pen.dot(pts[-1][0], pts[-1][1], 3.7, tip)
    pen.put(rect(-15, -2, 15, 13, 7), color * 0.82, ow=ow, bevel=6, gloss=0)


def fan(pen, color, vein, ow=3):
    """Веер: диск с жилками, снизу ножка."""
    q = []
    for i in range(61):
        a = lerp(-1.75, 1.75, i / 60)
        r = 36 + 2.2 * math.sin(a * 9) + 1.4 * math.sin(a * 17 + 1)
        q.append((math.sin(a) * r, -20 - math.cos(a) * r * 0.92))

    def net(c, u, v, d):
        a, r = np.arctan2(u, 6 - v), np.hypot(u, v - 6)
        c = mix(c, vein, bell(((a + 0.12 * np.sin(r / 7)) * 4.1 + 0.5) % 1 - 0.5, 0.13) * 0.95)
        return mix(c, vein, bell((r / 13 + 0.16 * np.sin(a * 16)) % 1 - 0.5, 0.11) * 0.75)

    pen.put(rect(-5, -12, 5, 12, 3), color * 0.7, ow=ow, bevel=4, gloss=0)
    pen.put(poly([*q, (0, 6)], 1), color, ow=ow, bevel=6, gloss=0, tex=net)


def brain(pen, color, groove, a=30, b=26, ow=3):
    def maze(c, u, v, d):
        w = np.sin(u / 4.6 + 1.7 * np.sin(v / 6.5)) + np.sin(v / 4.4 + 1.9 * np.sin(u / 7.5))
        return mix(c, groove, step(0.55, 0.15, np.abs(w)) * 0.8)

    pen.put(oval(0, 0, a, b), color, ow=ow, bevel=13, gloss=0.3, tex=maze)


def reef_fill():
    art = panorama((((44, 188, 200), (190, 250, 232), (20, 128, 164)), ((30, 136, 190), (140, 220, 240), (14, 78, 150)), ((46, 34, 146), (70, 88, 214), (40, 8, 98))), (12, 30, 82))
    p = art.at()
    rays(art, ((70, 20), (150, 26), (250, 20), (380, 22), (500, 18)), rgb(240, 255, 236), 0.42)
    # Дальние заросли — силуэты цвета воды
    for i, (x, tall, c) in enumerate(((60, 62, (70, 196, 200)), (176, 70, (62, 184, 196)), (300, 62, (48, 164, 194)), (396, 70, (40, 146, 192)), (546, 66, (42, 126, 188)), (664, 62, (58, 84, 186)), (770, 70, (86, 62, 186)), (900, 66, (92, 48, 180)), (1010, 70, (88, 44, 172)))):
        branch(p.at(x, 94), rgb(*c), rgb(*c), tall, i + 40, 7, ow=0, alpha=0.75)
    sand = lambda x: 82 + 4 * np.sin(x / 41 + 2) + 2 * np.sin(x / 15)
    p.put(under(sand, -9, W + 9, H + 20), rgb(255, 230, 190), ink=rgb(140, 84, 96), ow=2.6, bevel=9, gloss=0,
          tex=lambda c, u, v, d: mix(mix(c, rgb(214, 160, 178), step(330, 520, u) * 0.75), rgb(116, 58, 190), step(620, 760, u) * 0.94))
    # Ясли: нежные молодые кораллы
    branch(p.at(38, 86), rgb(255, 150, 180), rgb(255, 226, 226), 60, 3, 6, 0.5, 4)
    sponges(p.at(94, 84), ((-10, 22, 9), (22, 16, 8), (7, 34, 10)), rgb(255, 214, 96), rgb(184, 110, 34))
    p.at(146, 82).put(oval(0, 0, 21, 15), rgb(134, 232, 190), bevel=10, tex=lambda c, u, v, d: mix(c, rgb(70, 186, 156), bell(np.hypot((u + 3) % 10 - 5, (v + 2) % 9 - 4.5), 2) * 0.8))
    branch(p.at(204, 86), rgb(255, 176, 120), rgb(255, 236, 190), 56, 11, 6)
    fish(p.at(252, 34, 1.05), rgb(255, 190, 70), rgb(255, 240, 180))
    fish(p.at(140, 32, 0.8), rgb(255, 144, 170), rgb(255, 230, 226))
    anemone(p.at(274, 82, 0.95), rgb(206, 160, 255), rgb(255, 232, 255), 7, 32)
    # Сады: веера, мозговик, анемона
    fan(p.at(356, 82, 1.02), rgb(255, 112, 140), rgb(255, 196, 196))
    brain(p.at(426, 80), rgb(104, 214, 176), rgb(36, 140, 134))
    branch(p.at(482, 88), rgb(255, 142, 52), rgb(255, 224, 120), 62, 5, 7, 0.48, 4)
    anemone(p.at(552, 82, 1.12), rgb(240, 72, 96), rgb(255, 214, 140), 9, 34)
    fan(p.at(626, 84, 0.98, 4), rgb(168, 104, 240), rgb(226, 186, 255))
    fish(p.at(424, 30, 0.95), rgb(90, 220, 255), rgb(230, 252, 255))
    # Неон: свет идёт от самих кораллов
    ink = rgb(30, 10, 78)
    for x, y, r, c in ((722, 56, 58, (255, 70, 210)), (796, 66, 46, (60, 240, 255)), (868, 54, 60, (150, 255, 110)), (938, 62, 50, (255, 96, 200)), (1000, 52, 58, (80, 220, 255))):
        p.glow(x, y, r * 1.12, rgb(*c), 1.0)
    branch(p.at(722, 88), rgb(255, 70, 204), rgb(255, 220, 250), 62, 8, 6.4, 0.46, 4, ink=ink)
    sponges(p.at(796, 86), ((-16, 24, 9), (15, 18, 8.5), (0, 40, 10)), rgb(56, 222, 248), rgb(16, 60, 150))
    branch(p.at(866, 88), rgb(136, 240, 92), rgb(244, 255, 196), 60, 21, 6.4, 0.6, 3, ink=ink)
    anemone(p.at(938, 82, 1.08), rgb(255, 92, 190), rgb(255, 244, 150), 9, 36)
    branch(p.at(1000, 88), rgb(70, 206, 255), rgb(220, 252, 255), 62, 14, 6.4, 0.5, 4, ink=ink)
    for x, y, r in ((760, 24, 5), (830, 30, 6), (905, 22, 5), (962, 30, 5)):
        spark(p, x, y, r * 1.3, rgb(255, 160, 240))
    for x, y, r in ((74, 26, 6), (190, 22, 4.5), (316, 28, 6), (506, 22, 5), (584, 26, 6)):
        bubble(p, x, y, r)
    return art


def reef_frame():
    art = frame((92, 18, 58))
    p = art.at()
    pink, violet = rgb(255, 122, 138), rgb(196, 108, 236)

    def pores(c, u, v, d):
        c = mix(c, violet, step(250, 900, u))
        for size, k, r_ in ((37, 0.0, 3.0), (29, 11.0, 2.0)):  # поры вразброс
            w, z = u + 5 * np.sin(v / 5 + k), v + 5 * np.sin(u / 23 + k)
            q = np.hypot((w + k + size * 0.5 * np.floor(z / 14)) % size - size / 2, z % 14 - 7)
            c = mix(c, c * 0.6, step(r_, r_ - 1.1, q) * 0.8)
        return c

    lump = lambda k: lambda t: 12.5 + 5 * abs(math.sin(t * 34 + k)) ** 0.7 + 0.8 * math.sin(t * 131)
    xs = np.linspace(44, FW - 44, 220)
    p.put(tube(np.stack([xs, 50 + 1.6 * np.sin(xs / 40)], 1), lump(0)), pink, ow=3.2, bevel=11, gloss=0.35, tex=pores)
    p.put(tube(np.stack([xs, 174 + 1.6 * np.sin(xs / 36)], 1), lump(2)), pink * rgb(246, 226, 244), ow=3.2, bevel=11, gloss=0.2, tex=pores)
    for x in (39, FW - 39):
        ys = np.linspace(44, 180, 24)
        p.put(tube(np.stack([x + 2 * np.sin(ys / 13), ys], 1), lambda t: 20 + 2.6 * math.sin(t * 17)), pink, ow=3.2, bevel=13, gloss=0.35, tex=pores)
    # Чашечки полипов вдоль полосы
    for x, y, c in ((262, 46, (255, 214, 96)), (284, 50, (255, 186, 80)), (482, 47, (120, 236, 214)), (668, 47, (255, 214, 96)), (690, 50, (255, 186, 80)), (880, 46, (120, 236, 214)),
                    (230, 177, (120, 236, 214)), (420, 178, (255, 214, 96)), (576, 178, (255, 150, 180)), (598, 175, (255, 190, 206)), (770, 178, (120, 236, 214)), (930, 177, (255, 214, 96))):
        y += -4 if y < 100 else 4
        p.put(oval(x, y, 9, 8.4), rgb(*c), ow=2.6, bevel=6, gloss=0.3)
        p.put(oval(x + 0.6, y - 0.6, 5, 4.4), rgb(*c) * rgb(150, 90, 120), ow=0, bevel=3, gloss=0, light=rgb(*c) * 0.4, dark=rgb(*c) * 0.8)
    # Углы: ветки, губки, анемоны
    orange, sun, mint, foam = rgb(255, 150, 56), rgb(255, 232, 130), rgb(60, 212, 196), rgb(206, 255, 236)
    branch(p.at(92, 46, 1, 16), mint, foam, 31, 4, 5, 0.5, 4)
    branch(p.at(42, 62, 1, 2), orange, sun, 44, 3, 7, 0.42, 4)
    sponges(p.at(140, 44), ((-8, 14, 7), (9, 8, 6.4)), rgb(255, 220, 100), rgb(176, 96, 30))
    branch(p.at(FW - 92, 46, 1, -16), rgb(255, 116, 170), rgb(255, 224, 230), 31, 9, 5, 0.5, 4)
    branch(p.at(FW - 42, 62, 1, -2), rgb(110, 122, 255), rgb(206, 220, 255), 44, 12, 7, 0.42, 4)
    sponges(p.at(FW - 140, 44), ((8, 14, 7), (-9, 8, 6.4)), mint, rgb(20, 92, 110))
    anemone(p.at(42, 200, 1.05), rgb(176, 104, 240), rgb(255, 226, 130), 9, 32)
    starfish(p.at(102, 194, 0.86, 14), rgb(255, 176, 60), rgb(255, 240, 180))
    anemone(p.at(FW - 42, 200, 1.05), rgb(255, 86, 120), rgb(255, 232, 170), 9, 32)
    starfish(p.at(FW - 102, 194, 0.86, -14), rgb(64, 212, 196), rgb(214, 255, 240))
    return window(art, rgb(88, 16, 58), rgb(255, 214, 200))


# --- Kelp Jungle ---------------------------------------------------------------------------------


def leaf(pen, long, wide, color, vein, ow=2.6, bend=0.18):
    """Лист: ножка в нуле, остриё вверх."""
    pts = curve([(0, 0), (bend * long * 0.5, -long * 0.5), (bend * long * 0.2, -long)], 9)
    pen.put(tube(pts, lambda t: max(wide * math.sin(math.pi * min(t * 0.94 + 0.05, 1)) ** 0.75, 0.6)), color, ow=ow, bevel=wide * 0.8 * pen.s, gloss=0.25)
    pen.flat(tube(pts[1:-3], [1.6, 1.1, 0.4]), vein, 0, 0.9)


def kelp(pen, tall, color, vein, seed, ow=2.6, step_=17, size=1.0):
    """Стебель келпа с листьями по сторонам и поплавками."""
    r = random.Random(seed)
    sway = r.uniform(0, 6)
    at = lambda y: 5 * math.sin(y / 24 + sway)
    pts = [(at(y), -y) for y in np.linspace(-6, tall, 16)]
    pen.put(tube(pts, [3.4, 2.6]), color * 0.72, ow=ow, bevel=3, gloss=0)
    side = 1
    for y in np.arange(8, tall, step_):
        q = pen.at(at(y), -y, size, side * r.uniform(48, 66))
        leaf(q, 29, 6.6, color * r.uniform(0.88, 1.08), vein, ow, 0.3 * side)
        pen.put(circle(at(y) + side * 3, -y, 4 * size), lerp(color, rgb(236, 226, 110), 0.55), ow=ow * 0.8, bevel=4)
        side = -side


def root(pen, points, radii, color, ow=3):
    s = tube(curve(points, 10), radii)

    def bark(c, u, v, d):
        return mix(c, color * 0.6, bell((s.side + 1.5 * np.sin(s.along / 11)) % 6.4 - 3.2, 0.9) * 0.6)

    pen.put(s, color, ow=ow, bevel=9, gloss=0, tex=bark)


def lantern(pen, drop, color, size=1.0, top=0.0):
    """Плод-светляк на лиане: висит сверху."""
    pen.put(tube(curve([(-3, top - 6), (3, (top + drop) / 2), (0, drop)]), [2.2, 1.8]), rgb(58, 130, 84), ow=2.2, bevel=2, gloss=0)
    q = pen.at(0, drop, size)
    q.glow(0, 13, 46, color, 0.85)
    q.put(oval(0, 13, 12, 14.5), color, ink=rgb(26, 74, 44), ow=2.8, bevel=11, light=rgb(255, 255, 226), dark=color * rgb(170, 214, 130), gloss=0)
    q.flat(oval(0, 15, 6.5, 8.5), rgb(255, 255, 224), 2.6, 0.95)
    for a in (-46, 0, 46):
        q.at(0, 3, 1, 180 + a).put(tube([(0, 0), (0, -10)], [4.2, 3, 0.8]), rgb(84, 176, 92), ink=rgb(22, 66, 46), ow=2.2, bevel=3, gloss=0)


def mangrove_fill():
    art = panorama((((74, 182, 142), (212, 250, 186), (24, 112, 100)), ((48, 128, 92), (186, 226, 124), (16, 66, 60)), ((20, 80, 88), (70, 156, 136), (12, 34, 66))), (6, 40, 40))
    p = art.at()
    rays(art, ((60, 20), (140, 26), (240, 22), (340, 24), (460, 26), (590, 20)), rgb(250, 255, 190), 0.42)
    for x, c in ((30, (60, 150, 112)), (112, (64, 158, 112)), (196, (56, 146, 108)), (286, (50, 134, 100))):
        p.flat(tube([(x + 7 * math.sin(y / 17 + x), y) for y in range(-10, 110, 5)], lambda t, x=x: 9 + 3 * math.sin(t * 13 + x)), rgb(*c), 0, 0.75)
    for x, w in ((352, 9), (470, 12), (610, 10), (686, 13), (850, 11), (1010, 13)):  # дальние стволы
        p.flat(tube(curve([(x, -8), (x + 8, 40), (x - 6, 104)]), [w, w * 0.8, w * 1.5]), rgb(34, 98, 78) if x < 640 else rgb(18, 66, 78), 0, 0.8)
    mud = lambda x: 85 + 4 * np.sin(x / 45 + 1) + 2 * np.sin(x / 18)
    p.put(under(mud, -9, W + 9, H + 20), rgb(122, 144, 78), ink=rgb(14, 52, 44), ow=2.6, bevel=9, gloss=0,
          tex=lambda c, u, v, d: mix(mix(c, rgb(126, 98, 62), step(300, 440, u)), rgb(38, 96, 92), step(620, 760, u)))
    # Лес келпа
    greens = (rgb(110, 210, 78), rgb(58, 180, 98), rgb(150, 220, 70))
    for i, (x, tall) in enumerate(((24, 72), (82, 88), (142, 70), (204, 90), (264, 74))):
        kelp(p.at(x, 92), tall, greens[i % 3], rgb(222, 250, 150), i + 3)
    fish(p.at(172, 40, 0.95), rgb(255, 176, 64), rgb(255, 238, 170))
    # Лабиринт корней
    for x in (400, 520, 612):
        p.glow(x, 46, 60, rgb(255, 214, 110), 0.6)
    bark, pale = rgb(172, 112, 66), rgb(204, 142, 84)
    root(p, [(322, -8), (330, 26), (316, 60), (330, 98)], [11, 8, 8, 12], bark)
    root(p, [(452, -8), (446, 22), (404, 40), (376, 66), (370, 100)], [12, 9, 7, 8], bark)
    root(p, [(452, -8), (458, 26), (492, 46), (500, 74), (494, 100)], [12, 9, 7, 8], pale)
    root(p, [(448, 20), (440, 54), (446, 100)], [8, 6.4, 9], bark)
    root(p, [(584, -8), (578, 24), (546, 44), (538, 100)], [12, 9, 7, 9], pale)
    root(p, [(586, -8), (594, 30), (630, 50), (640, 100)], [12, 9, 7, 9], bark)
    for x, y, t, s in ((452, 4, 150, 0.8), (440, 6, 205, 0.75), (590, 6, 148, 0.8), (576, 4, 212, 0.75)):
        leaf(p.at(x, y, s, t), 28, 7.5, rgb(112, 204, 84), rgb(216, 248, 140))
    grass(p.at(414, 90), ((-7, 22, -9, 4), (2, 30, 4, 4.4), (9, 20, 9, 3.6)), rgb(132, 204, 74))
    grass(p.at(588, 90), ((-8, 22, -10, 4), (1, 34, -3, 4.4), (9, 24, 10, 4)), rgb(96, 190, 84))
    # Роща фонариков
    glow = (rgb(206, 255, 96), rgb(255, 230, 100), rgb(140, 255, 150))
    for i, (x, drop, s) in enumerate(((716, 22, 1.0), (778, 42, 1.12), (842, 16, 0.94), (902, 36, 1.18), (966, 18, 1.0), (1008, 46, 0.9))):
        lantern(p.at(x, 0), drop, glow[i % 3], s)
    for x, s in ((742, 1.0), (818, 0.9), (868, 1.0), (940, 1.1), (1000, 0.9)):
        for a in (-62, -24, 20, 58):
            leaf(p.at(x, 94, s, a), 27, 6, rgb(40, 158, 116), rgb(130, 230, 160), 2.4)
    for x, y in ((746, 26), (808, 60), (874, 62), (936, 28), (690, 60), (990, 26), (662, 26)):
        p.glow(x, y, 12, rgb(230, 255, 130), 0.9)
        p.dot(x, y, 2.6, rgb(255, 255, 220))
    return art


def braid(pen, line, amp, long, r, one, two, ow=3):
    """Две лианы вокруг общей линии; каждая попеременно сверху."""
    line = np.array(line, np.float32)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    n = int(s[-1] / 3)
    at = np.linspace(0, s[-1], n)
    mid = np.stack([np.interp(at, s, line[:, 0]), np.interp(at, s, line[:, 1])], 1)
    go = np.gradient(mid, axis=0)
    go /= np.hypot(*go.T)[:, None]
    side = np.stack([-go[:, 1], go[:, 0]], 1)
    wavy = np.sin(at / long * 2 * math.pi)[:, None] * amp * side
    a, b = mid + wavy, mid - wavy
    pen.put(tube(a, [r, r]), one, ow=ow, bevel=r, gloss=0.35)
    pen.put(tube(b, [r, r]), two, ow=ow, bevel=r, gloss=0.35)
    ink = one * 0.22 + pen.art.ink * 0.55
    for k in range(int(s[-1] / long) + 1):  # каждое второе скрещение: первая лиана поверх
        pick = np.nonzero(np.abs(at - (k + 0.5) * long) < long * 0.2)[0]
        if len(pick) < 4:
            continue
        pen.flat(tube(a[pick], [r + ow, r + ow]), ink)
        wide = np.arange(max(pick[0] - 4, 0), min(pick[-1] + 5, n))
        pen.put(tube(a[wide], [r, r]), one, ow=0, bevel=r, gloss=0.35)


def mangrove_frame():
    art = frame((14, 50, 30))
    p = art.at()
    moss, vine, brown = rgb(84, 152, 58), rgb(64, 136, 70), rgb(158, 100, 56)
    p.flat(rect(34, 40, FW - 34, 184, 8), rgb(16, 56, 38))
    braid(p, [(40, 51), (FW - 40, 51)], 6.5, 104, 8, moss, brown, 3)
    braid(p, [(40, 173), (FW - 40, 173)], 6.5, 104, 8, vine, brown, 3)
    # Стволы по краям, их обвивает лиана
    for flip in (False, True):
        q = p.at(FW if flip else 0, 0, 1, 0, flip)
        root(q, [(37, 32), (34, 76), (39, 118), (35, 156), (38, 194)], [19, 18, 17.5, 18, 20], brown * rgb(236, 230, 226), 3.4)
        for y in (74, 106, 138):
            q.put(tube(curve([(15, y + 9), (28, y + 8), (44, y - 5), (59, y - 6)]), [5, 7.4, 7.4, 5]), moss, ow=3, bevel=7, gloss=0.35)
        leaf(q.at(24, 92, 0.6, -70), 30, 11, rgb(136, 214, 74), rgb(224, 250, 150), 2.8)
        leaf(q.at(50, 128, 0.6, 76), 28, 10, rgb(136, 214, 74), rgb(224, 250, 150), 2.8)
    light, deep, vein = rgb(136, 214, 74), rgb(52, 168, 88), rgb(224, 250, 150)
    for flip in (False, True):
        x = FW if flip else 0
        q = p.at(x, 0, 1, 0, flip)
        for cx, cy, s, turns in ((44, 53, 1.0, (-60, 78, -20, 44, 12)), (45, 172, 1.0, (242, 104, 204, 138, 170))):
            for i, t in enumerate(turns):
                leaf(q.at(cx, cy, s, t), 43 if i > 1 else 38, 11, deep if i % 2 else light, vein, 3)
        for bx, by, r in ((42, 50, 9.5), (55, 59, 7), (45, 176, 9), (57, 167, 6.6)):
            q.glow(bx, by, r * 2.6, rgb(240, 255, 130), 0.7)
            q.put(circle(bx, by, r), rgb(255, 226, 92), ink=rgb(76, 66, 14), ow=2.8, bevel=r, light=rgb(255, 255, 226), dark=rgb(226, 160, 44))
        for lx, ly, t, s in ((140, 44, 62, 0.62), (150, 46, 20, 0.5), (138, 182, 118, 0.62), (150, 181, 160, 0.5)):
            leaf(q.at(lx, ly, s, t), 40, 11, light, vein, 2.8)
    for x, y, t in ((404, 44, 40), (420, 44, 82), (748, 44, -40), (732, 44, -82), (412, 181, 130), (740, 181, 230)):
        leaf(p.at(x, y, 0.5, t), 40, 11, light, vein, 2.6)
    return window(art, rgb(22, 34, 20), rgb(246, 226, 128))


# --- Deep Blue -----------------------------------------------------------------------------------


def shroom(pen, tall, wide, color, lean=0.0, ow=2.8, halo=1.0):
    """Светящийся гриб."""
    pen.glow(lean, -tall, wide * (2.3 if halo == 1 else 1.55), color, 0.75 * halo)
    pen.put(tube(curve([(0, 5), (lean * 0.3, -tall * 0.5), (lean, -tall)]), [wide * 0.26, wide * 0.18, wide * 0.24]), lerp(color, rgb(210, 226, 255), 0.6), ow=ow, bevel=4, gloss=0)
    cap = [(math.sin(a) * wide, -math.cos(a) * wide * 0.86) for a in np.linspace(-1.62, 1.62, 26)]
    q = pen.at(lean, -tall + wide * 0.14, 1, lean * 0.9)
    q.put(poly([*cap, (wide * 0.5, wide * 0.24), (-wide * 0.5, wide * 0.24)], 1), color, ow=ow, bevel=wide * 0.6, gloss=0.5, light=lerp(color, WHITE, 0.62), dark=color * rgb(170, 130, 214))
    for x, y, r in ((-0.42, -0.24, 0.13), (0.05, -0.5, 0.16), (0.5, -0.2, 0.12), (0.12, -0.08, 0.1)):
        q.dot(x * wide, y * wide, r * wide, WHITE, 0.9)


def jelly(pen, color, seed=1, ow=2.8):
    """Медуза: купол, щупальца волной."""
    pen.glow(0, 4, 54, color, 0.7)
    for i, x in enumerate((-13, -4.5, 4.5, 13)):
        pts = [(x + 4 * math.sin(y / 7 + i + seed), y) for y in np.linspace(4, 38 - 5 * (i % 2), 12)]
        pen.put(tube(pts, [3, 2.6, 1]), lerp(color, WHITE, 0.25), ow=ow * 0.8, bevel=3, gloss=0)
    dome = [(math.sin(a) * 23, 2 - math.cos(a) * 22) for a in np.linspace(-1.6, 1.6, 26)]
    hem = [(23 - i * 46 / 12, 5 + 3.2 * abs(math.sin(i / 12 * math.pi * 4))) for i in range(13)]
    pen.put(poly([*dome, *hem], 1), color, ow=ow, bevel=14, light=lerp(color, WHITE, 0.7), gloss=0.7)
    pen.flat(oval(0, -5, 10, 7), WHITE, 5, 0.45)


def arm(pen, points, radii, color, cup, ow=3, step_=9.5):
    """Щупальце с присосками по внутренней стороне."""
    pts = curve(points, 12)
    pen.put(tube(pts, radii), color, ow=ow, bevel=radii[0] * 0.9, gloss=0.35)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(pts, axis=0).T))])
    d = step_ * 0.6
    while d < s[-1] * 0.93:
        k = d / s[-1]
        r = float(np.interp(k, np.linspace(0, 1, len(radii)), radii))
        i = min(int(np.searchsorted(s, d)), len(pts) - 2)
        go = pts[i + 1] - pts[i]
        go = go / max(np.hypot(*go), 1e-4)
        x, y = pts[i][0] - go[1] * r * 0.45, pts[i][1] + go[0] * r * 0.45
        pen.dot(x, y, r * 0.36, cup)
        pen.dot(x, y, r * 0.16, color * 0.6)
        d += step_ * (0.45 + 0.55 * r / radii[0])


def ocean_fill():
    art = panorama((((36, 98, 190), (120, 190, 246), (14, 46, 128)), ((36, 52, 150), (92, 108, 226), (28, 20, 98)), ((16, 26, 92), (34, 58, 156), (10, 8, 52))), (8, 12, 62))
    p = art.at()
    rays(art, ((60, 22), (150, 26), (236, 20), (326, 20)), rgb(196, 232, 255), 0.42)
    # Скалы обрыва, дальние
    for x, tall, w, c in ((8, 84, 40, (34, 88, 176)), (96, 46, 34, (36, 92, 182)), (330, 60, 36, (38, 66, 162)), (470, 48, 40, (46, 54, 156)), (640, 60, 40, (38, 44, 138)), (800, 44, 50, (24, 34, 112)), (980, 66, 44, (24, 32, 108))):
        p.flat(oval(x, 104, w, tall), rgb(*c), 0, 0.9)
    bed = lambda x: 84 + 4 * np.sin(x / 43) + 2 * np.sin(x / 16 + 1)
    p.put(under(bed, -9, W + 9, H + 20), rgb(76, 112, 196), ink=rgb(10, 18, 74), ow=2.6, bevel=9, gloss=0,
          tex=lambda c, u, v, d: mix(mix(c, rgb(98, 72, 182), step(300, 440, u)), rgb(38, 44, 126), step(630, 760, u)))
    # Сумеречный обрыв: уступы и стайка
    stone = rgb(78, 122, 206)
    p.put(poly([(-20, 14), (24, 18), (38, 34), (62, 42), (70, 62), (96, 72), (104, 110), (-20, 110)], 7), stone, bevel=11, gloss=0, foot=rgb(44, 74, 160))
    p.put(poly([(262, 110), (268, 74), (286, 64), (296, 44), (318, 50), (330, 78), (340, 110)], 6), stone * 0.88, bevel=10, gloss=0, foot=rgb(50, 62, 156))
    for pts in ([(-6, 34), (18, 36), (26, 50)], [(20, 60), (46, 62), (56, 76)], [(284, 80), (300, 76), (308, 64)]):  # уступы
        p.flat(tube(curve(pts), [1, 2.4, 0.8]), rgb(44, 78, 164))
    grass(p.at(53, 44), ((-5, 18, -6, 3.4), (3, 24, 4, 3.6)), rgb(84, 206, 220))
    grass(p.at(306, 46), ((-5, 16, -6, 3.4), (3, 22, 5, 3.6)), rgb(84, 186, 230))
    grass(p.at(130, 90), ((-7, 26, -8, 4), (2, 38, 5, 4.4), (10, 24, 11, 3.6)), rgb(64, 176, 208))
    for x, y, s in ((122, 34, 0.86), (156, 20, 0.8), (164, 50, 0.98), (200, 34, 0.9), (212, 64, 0.8), (244, 22, 0.8)):
        fish(p.at(x, y, s, 8), rgb(126, 214, 255), rgb(236, 250, 255))
    # Сады света
    pinkish, cyan, lilac, lime = rgb(255, 104, 214), rgb(70, 232, 255), rgb(176, 128, 255), rgb(130, 255, 206)
    shroom(p.at(356, 88), 40, 20, cyan, -6)
    shroom(p.at(388, 90), 22, 14, pinkish, 6)
    jelly(p.at(446, 32, 1.06), pinkish, 1)
    shroom(p.at(492, 90), 26, 16, lime, -4)
    shroom(p.at(526, 90), 48, 23, pinkish, 6)
    shroom(p.at(558, 92), 20, 13, cyan, 7)
    jelly(p.at(612, 36, 0.96), lilac, 3)
    shroom(p.at(658, 90), 34, 18, cyan, -4)
    # Бездна: звёзды планктона, спираль света, щупальца и глаза
    r = random.Random(9)
    for _ in range(46):
        x, y = r.uniform(700, 1020), r.uniform(6, 78)
        c = r.choice((cyan, lilac, WHITE, pinkish))
        p.glow(x, y, r.uniform(5, 9), c, 0.6)
        p.dot(x, y, r.uniform(0.8, 1.7), lerp(c, WHITE, 0.6))
    q = p.at(872, 42)
    q.glow(0, 0, 64, rgb(70, 170, 255), 0.75)
    for turn in (0, math.pi):  # спираль планктона
        pts = [(math.cos(a + turn) * (4 + a * 11), math.sin(a + turn) * (3 + a * 6.6)) for a in np.linspace(0.2, 4.4, 34)]
        q.flat(tube(pts, [5.4, 4, 0.5]), rgb(120, 236, 255), 3, 0.75)
        for a in np.linspace(0.6, 4.2, 8):
            q.dot(math.cos(a + turn) * (4 + a * 11), math.sin(a + turn) * (3 + a * 6.6), 2.1, WHITE, 0.95)
    q.glow(0, 0, 20, WHITE, 1)
    purple, cup = rgb(112, 74, 214), rgb(126, 240, 255)
    arm(p, [(728, 106), (720, 76), (738, 52), (764, 44), (776, 58), (764, 68)], [12, 10, 8, 6, 4, 2.6], purple, cup)
    arm(p, [(806, 106), (812, 84), (800, 72), (786, 78)], [9, 7, 5, 2.6], purple * 0.86, cup)
    arm(p, [(1004, 108), (1012, 74), (996, 46), (968, 38), (956, 54), (970, 62)], [13, 11, 8, 6, 4, 2.6], purple, cup)
    arm(p, [(934, 106), (926, 86), (938, 74), (952, 80)], [9, 7, 5, 2.6], purple * 0.86, cup)
    for x in (856, 890):  # глаза из темноты
        p.glow(x, 82, 20, rgb(255, 220, 90), 0.7)
        p.put(oval(x, 83, 9, 6.6), rgb(255, 224, 84), ink=rgb(14, 10, 60), ow=2.6, bevel=5, gloss=0)
        p.flat(oval(x, 83, 2.2, 5.6), rgb(20, 12, 60))
    for x, y, s in ((760, 20, 7), (946, 18, 7), (1006, 22, 6), (704, 26, 6)):
        spark(p, x, y, s, cyan)
    return art


def blocks(pen, xs, y0, y1, color, seed, gap=0.0, wobble=4.0, r=3.0, tall=False, **kw):
    """Ряд камней неровной кладкой; tall — столбом, xs тогда идут по высоте."""
    rnd = random.Random(seed)
    lean = [(rnd.uniform(-wobble, wobble), rnd.uniform(-wobble, wobble)) for _ in xs]
    for i in range(len(xs) - 1):
        a, b = xs[i], xs[i + 1]
        bump = [rnd.uniform(-wobble * 0.5, wobble * 0.5) for _ in range(4)]
        g = gap / 2 + r
        q = [(a + lean[i][0] + g, y0 + bump[0] + r), ((a + b) / 2, y0 + bump[1] - wobble * 0.3 + r), (b + lean[i + 1][0] - g, y0 + bump[2] + r),
             (b + lean[i + 1][1] - g, y1 - bump[0] - r), ((a + b) / 2, y1 + bump[3] - r), (a + lean[i][1] + g, y1 - bump[2] - r)]
        if tall:
            q = [(v, u) for u, v in q]
        pen.put(poly(q, r), color * rnd.uniform(0.86, 1.12), **kw)


def spread_x(a, b, n, seed, shake=0.22):
    r = random.Random(seed)
    w = (b - a) / n
    return [a] + [a + w * (i + r.uniform(-shake, shake)) for i in range(1, n)] + [b]


def ocean_frame():
    art = frame((14, 12, 58))
    p = art.at()
    stone = rgb(72, 78, 158)
    p.flat(rect(12, 34, FW - 12, 190, 10), rgb(16, 14, 60))
    kw = dict(r=6.0, wobble=3.0, ow=2.8, bevel=9, gloss=0.2, light=rgb(138, 152, 236), dark=rgb(40, 38, 104))
    blocks(p, spread_x(50, FW - 50, 13, 3), 35, 66, stone, 1, **kw)
    blocks(p, spread_x(50, FW - 50, 13, 8), 158, 188, stone * 0.92, 2, **kw)
    for x0, x1, seed in ((10, 63, 3), (FW - 63, FW - 10, 4)):
        blocks(p, spread_x(30, 194, 4, seed + 3), x0, x1, stone, seed, tall=True, **kw)
    cyan, pinkish, lime = rgb(70, 232, 255), rgb(255, 104, 214), rgb(130, 255, 206)
    purple, cup = rgb(146, 88, 236), rgb(150, 244, 255)
    for flip, first, second in ((False, cyan, pinkish), (True, pinkish, cyan)):
        q = p.at(FW if flip else 0, 0, 1, 0, flip)
        shroom(q.at(98, 44), 16, 13, second, 4, 3, 0.6)
        shroom(q.at(40, 58), 26, 23, first, -3, 3.4, 0.6)
        shroom(q.at(128, 42), 8, 8.5, lime, 3, 2.8, 0.6)
        arm(q, [(150, 186), (108, 192), (62, 200), (26, 186), (20, 154), (34, 132), (50, 140), (44, 152)], [6, 9.5, 12, 12, 10, 8, 5.6, 3.4], purple, cup, 3.4, 11)
    for x, c in ((330, cyan), (404, pinkish), (748, cyan), (820, pinkish)):  # огоньки в щелях
        p.glow(x, 45, 15, c, 0.7)
        p.put(circle(x, 45, 5), c, ow=2.2, bevel=5, light=WHITE)
    for x, c in ((372, pinkish), (576, cyan), (780, pinkish)):
        p.glow(x, 179, 15, c, 0.7)
        p.put(circle(x, 179, 5), c, ow=2.2, bevel=5, light=WHITE)
    return window(art, rgb(12, 10, 54), rgb(96, 224, 255))


# --- Frozen Trench -------------------------------------------------------------------------------


def crystal(pen, tall, wide, color, ow=2.8, base=6.0):
    """Гранёный кристалл остриём вверх: светлая левая грань, тёмная правая."""
    w, neck = wide, -tall + wide * 1.5
    pen.put(poly([(-w * 0.8, base), (-w, neck), (-w * 0.1, -tall), (w, neck + w * 0.3), (w * 0.8, base)], 0.6), color, ow=ow, bevel=2, gloss=0)
    pen.flat(poly([(-w * 0.8, base), (-w, neck), (-w * 0.1, -tall), (-w * 0.34, neck + w * 0.5), (-w * 0.28, base)]), lerp(color, WHITE, 0.62))
    pen.flat(poly([(w * 0.36, base), (w * 0.42, neck + w * 0.6), (-w * 0.1, -tall), (w, neck + w * 0.3), (w * 0.8, base)]), color * rgb(150, 160, 214))
    pen.flat(tube([(-w * 0.66, base - tall * 0.3), (-w * 0.7, neck + 3)], [w * 0.1, w * 0.13]), WHITE, 0, 0.95)


def cluster(pen, color, s=1.0, ow=2.8):
    for t, tall, w in ((-34, 34, 7), (32, 36, 7.4), (-15, 48, 9), (14, 44, 8.4), (0, 62, 11)):
        crystal(pen.at(t * 0.36, 0, s, t), tall, w, color, ow)


def icicle(pen, long, wide, color, ow=2.6):
    pen.put(poly([(-wide, -5), (wide, -5), (wide * 0.55, long * 0.45), (0, long), (-wide * 0.6, long * 0.4)], 0.8), color, ow=ow, bevel=wide * 0.7, gloss=0)
    pen.flat(tube([(-wide * 0.42, 0), (-wide * 0.2, long * 0.55)], [wide * 0.22, 0.5]), WHITE, 0, 0.9)


def floe(pen, wide, deep, seed, ow=2.8):
    """Льдина: снежный верх у поверхности, гранёный низ под водой."""
    r = random.Random(seed)
    low = [(lerp(wide, -wide, i / 6) * 0.92, deep * (0.35 + 0.65 * math.sin(math.pi * (i + 0.6) / 7.2)) * r.uniform(0.78, 1.12)) for i in range(7)]
    pen.put(poly([(-wide, -2), (wide, -2), *low], 1.5), rgb(120, 206, 246), ow=ow, bevel=5, gloss=0, foot=rgb(70, 150, 226))
    k = low[3]
    pen.flat(poly([(-wide * 0.9, 1), (-wide * 0.2, 1), k, low[5], low[6]]), WHITE, 0, 0.36)
    pen.flat(poly([(-wide * 0.2, 1), (wide * 0.35, 1), k]), WHITE, 0, 0.16)
    pen.put(rect(-wide - 3, -12, wide + 3, 3, 6), rgb(248, 253, 255), ow=ow, bevel=6, gloss=0, dark=rgb(176, 214, 242))


def snowflake(pen, r, alpha=1.0):
    parts = []
    for i in range(6):
        a = i * math.pi / 3
        x, y = math.sin(a), -math.cos(a)
        parts.append(tube([(0, 0), (x * r, y * r)], [r * 0.11, r * 0.11]))
        for side in (-0.75, 0.75):
            bx, by = math.sin(a + side), -math.cos(a + side)
            parts.append(tube([(x * r * 0.55, y * r * 0.55), (x * r * 0.55 + bx * r * 0.32, y * r * 0.55 + by * r * 0.32)], [r * 0.1, r * 0.1]))
    pen.flat(join(parts), WHITE, 0, alpha)


def aurora(pen, x0, x1, y, tall, one, two, seed, power=0.9):
    """Занавес сияния: яркий нижний край, вверх уходит во второй цвет."""
    fold = lambda x: y + 9 * np.sin(x / 34 + seed) + 4 * np.sin(x / 15 + seed * 2)
    box = (x0, y - tall - 14, x1, y + 16)
    for win, keep, u, v in pen.tiles(box, 0):
        q = (fold(u) - v) / tall
        pleat = 0.72 + 0.28 * np.sin(u / 5.2 + 2.4 * np.sin(u / 21 + seed))
        a = step(-0.06, 0.05, q) * np.clip(1 - q, 0, 1) ** 1.25 * pleat * step(x0, x0 + 46, u) * step(x1, x1 - 46, u)
        c = mix(np.broadcast_to(one, (*q.shape, 3)), two, step(0.15, 0.85, q))
        c = mix(c, WHITE, bell(q - 0.03, 0.06) * 0.7)
        pen.art.over(win, c[:, keep], (a * power)[:, keep])


def frozen_fill():
    art = panorama((((112, 192, 236), (226, 247, 255), (58, 132, 206)), ((76, 146, 220), (178, 224, 255), (44, 80, 172)), ((46, 72, 160), (54, 104, 176), (50, 40, 132))), (22, 40, 112))
    p = art.at()
    rays(art, ((90, 24), (196, 24), (300, 22), (420, 20), (540, 20)), WHITE, 0.5)
    aurora(p, 650, 900, 52, 56, rgb(96, 255, 190), rgb(120, 120, 255), 1.0)
    aurora(p, 806, 1080, 42, 50, rgb(110, 255, 220), rgb(226, 110, 255), 2.6)
    for x, tall, w, c in ((60, 46, 20, (120, 190, 236)), (222, 52, 22, (108, 180, 232)), (352, 60, 20, (92, 164, 228)), (470, 72, 20, (90, 158, 230)), (600, 66, 20, (78, 140, 216)), (742, 50, 18, (54, 88, 178)), (880, 56, 20, (52, 78, 172)), (1004, 60, 20, (54, 74, 168))):
        p.flat(poly([(x - w, 100), (x - w * 0.7, 96 - tall * 0.6), (x, 96 - tall), (x + w * 0.8, 96 - tall * 0.5), (x + w, 100)]), rgb(*c), 0, 0.85)
    snow = lambda x: 83 + 4 * np.sin(x / 44 + 0.6) + 2 * np.sin(x / 19)
    p.put(under(snow, -9, W + 9, H + 20), rgb(244, 251, 255), ink=rgb(44, 88, 156), ow=2.6, bevel=9, gloss=0, dark=rgb(170, 206, 240), foot=rgb(178, 214, 244),
          tex=lambda c, u, v, d: mix(mix(c, rgb(178, 210, 250), step(300, 460, u) * 0.8), rgb(104, 128, 220), step(620, 760, u) * 0.85))
    # Дрейфующий лёд
    floe(p.at(44, 11), 40, 34, 2)
    floe(p.at(152, 11), 46, 46, 5)
    floe(p.at(258, 11), 36, 30, 8)
    crystal(p.at(96, 90, 1, -8), 32, 8, rgb(150, 220, 250))
    crystal(p.at(112, 92, 1, 12), 24, 7, rgb(130, 206, 246))
    p.at(212, 84).put(oval(0, 0, 24, 13), rgb(236, 248, 255), bevel=9, gloss=0, dark=rgb(162, 204, 238))
    p.at(30, 84).put(oval(0, 0, 20, 10), rgb(236, 248, 255), bevel=8, gloss=0, dark=rgb(162, 204, 238))
    for x, y, r in ((98, 38, 9), (208, 54, 8), (300, 56, 9), (56, 62, 7), (264, 66, 6)):
        snowflake(p.at(x, y, 1, x), r)
    # Хрустальные залы
    cluster(p.at(356, 92, 1.12), rgb(110, 196, 255))
    cluster(p.at(430, 94, 0.86), rgb(176, 160, 255))
    cluster(p.at(508, 92, 1.26), rgb(94, 220, 250))
    cluster(p.at(584, 94, 0.9), rgb(130, 180, 255))
    cluster(p.at(652, 92, 1.08), rgb(190, 150, 255))
    for x, long, w in ((394, 30, 9), (412, 20, 7), (458, 38, 10), (476, 22, 7), (556, 34, 9), (574, 20, 7), (618, 28, 8)):
        icicle(p.at(x, 0), long, w, rgb(170, 220, 255))
    for x, y, r in ((436, 34, 8), (536, 26, 9), (604, 44, 7), (384, 50, 6)):
        spark(p, x, y, r, rgb(190, 236, 255))
    # Свод под сиянием
    for x, long, w in ((700, 26, 9), (720, 16, 7), (786, 20, 8), (802, 13, 6), (902, 24, 9), (920, 14, 7), (1006, 28, 10)):
        icicle(p.at(x, 0), long, w, rgb(128, 178, 250))
    cluster(p.at(734, 94, 0.92), rgb(104, 240, 206))
    cluster(p.at(816, 96, 0.68), rgb(180, 136, 255))
    cluster(p.at(884, 94, 0.96), rgb(110, 190, 255))
    cluster(p.at(952, 96, 0.7), rgb(110, 246, 200))
    cluster(p.at(1006, 94, 0.96), rgb(196, 140, 255))
    for x, y, r in ((766, 34, 7), (846, 30, 8), (930, 48, 7), (976, 26, 7)):
        spark(p, x, y, r, rgb(170, 255, 226))
    return art


def frozen_frame():
    art = frame((26, 58, 130))
    p = art.at()
    ice = rgb(108, 184, 244)
    p.flat(rect(14, 38, FW - 14, 186, 8), rgb(52, 104, 184))

    def shine(c, u, v, d):
        return mix(c, WHITE, step(0.42, 0.36, np.abs((u + v * 0.8) / 62 % 1 - 0.5) * 2) * step(-3, -5, d) * 0.42)

    kw = dict(r=2.0, wobble=3.5, ow=2.8, bevel=5, gloss=0, light=rgb(236, 250, 255), dark=rgb(78, 146, 220), tex=shine)
    # Сосульки снизу: к концам длиннее
    r = random.Random(5)
    x = 92
    while x < FW - 90:
        far = abs(x - FW / 2) / (FW / 2)
        icicle(p.at(x, 184), (12 + 19 * far**2) * r.uniform(0.75, 1.15), r.uniform(6, 8.5), rgb(168, 224, 255))
        x += r.uniform(22, 48)
    blocks(p, spread_x(50, FW - 50, 11, 4), 38, 66, ice, 1, **kw)
    blocks(p, spread_x(50, FW - 50, 11, 9), 158, 187, ice * 0.95, 2, **kw)
    for x0, x1, seed in ((12, 63, 3), (FW - 63, FW - 12, 6)):
        blocks(p, spread_x(34, 192, 4, seed), x0, x1, ice, seed, tall=True, **kw)
    # Снежная шапка сверху
    white, shade = rgb(250, 254, 255), rgb(178, 212, 242)
    for a, b, k in ((176, 430, 0), (470, 700, 2), (742, 976, 4)):
        xs = np.linspace(a, b, 36)
        p.put(tube(np.stack([xs, 37 - 2 * np.sin((xs - a) / (b - a) * math.pi)], 1), lambda t, k=k: 2 + 6.5 * math.sin(math.pi * t) ** 0.5 + 1.5 * math.sin(t * 21 + k)), white, ow=2.6, bevel=6, gloss=0, dark=shade)
    for flip in (False, True):
        q = p.at(FW if flip else 0, 0, 1, 0, flip)
        for x, y, long, w in ((22, 190, 27, 9), (44, 190, 20, 8), (62, 188, 30, 8)):
            icicle(q.at(x, y), long, w, rgb(168, 224, 255))
        for x, y, t, tall, w, c in [(112, 48, 48, 42, 8, (170, 156, 255)), (30, 66, -20, 46, 10, (120, 210, 255)), (92, 50, 27, 48, 9.5, (110, 226, 250)), (44, 62, -4, 54, 13, (128, 200, 255)), (68, 56, 13, 52, 11, (176, 166, 255))]:
            crystal(q.at(x, y, 1, t), tall, w, rgb(*c), 3.2)
        q.put(tube([(14, 62), (40, 66), (70, 61), (104, 57), (136, 53)], [8, 10, 9, 7.5, 4]), white, ow=3, bevel=8, gloss=0, dark=shade)
        snowflake(q.at(37, 122, 1, 12), 17)
    return window(art, rgb(28, 66, 142), rgb(236, 251, 255))


# --- Volcanic Rift -------------------------------------------------------------------------------

EMBER, FIRE, SUNNY, BASALT = rgb(255, 86, 30), rgb(255, 142, 36), rgb(255, 226, 100), rgb(92, 66, 82)


def boulder(pen, points, color=BASALT, cracks=(), ow=3, r=4, bevel=9):
    """Глыба базальта; cracks — ломаные светящиеся трещины."""
    pen.put(poly(points, r), color, ow=ow, bevel=bevel, gloss=0, light=color + (rgb(214, 150, 140) - color) * 0.55, dark=color * rgb(120, 104, 130))
    for line in cracks:
        glowline(pen, line)


def glowline(pen, line, w=2.0):
    pen.flat(tube(line, [w * 1.9, w * 2.3, w * 1.3]), EMBER, 3.0, 0.75)
    pen.flat(tube(line, [w * 0.8, w * 1.2, w * 0.4]), FIRE)
    pen.flat(tube(line, [w * 0.3, w * 0.6, w * 0.1]), SUNNY)


def lava(pen, points, radii, ow=2.6):
    """Поток лавы: оранжевый край, жёлтая середина, светлые струи."""
    s = tube(curve(points, 8), radii)
    top = max(radii)

    def hot(c, u, v, d):
        c = mix(c, SUNNY, step(0.75, 0.2, np.abs(s.side) / top))
        return mix(c, rgb(255, 252, 214), bell(np.sin(s.side / top * 5 + 0.7 * np.sin(s.along / 13)) - 0.8, 0.22) * 0.6)

    pen.put(s, rgb(255, 112, 26), ink=rgb(120, 16, 14), ow=ow, bevel=3.5, gloss=0, tex=hot, light=FIRE, dark=rgb(232, 60, 20))


def puff(pen, spots_, color, dark, ow=2.6):
    """Клуб пепла."""
    pen.put(join([circle(*s) for s in spots_], 3), color, ow=ow, bevel=12, gloss=0, dark=dark)


def geode(pen, shell, inner, gems, ow=3):
    """Жеода: расколотый камень, изнутри растут кристаллы."""
    back = [(-31, 12), (-37, -4), (-30, -17), (-14, -20), (4, -15), (20, -20), (35, -9), (31, 12)]
    pen.glow(0, -8, 62, gems, 0.8)
    pen.put(poly(back, 3), shell, ow=ow, bevel=7, gloss=0, light=lerp(shell, rgb(255, 180, 150), 0.45))
    pen.put(poly([(x * 0.74, y * 0.74 - 1) for x, y in back], 3), inner, ink=lerp(gems, WHITE, 0.55), ow=2.4, bevel=3, gloss=0, light=inner)
    pen.glow(0, 2, 30, gems, 0.9)
    for x, t_, tall, w in ((-17, -30, 36, 7), (17, 30, 38, 7), (-8, -12, 50, 8.6), (9, 13, 44, 8), (0, 1, 60, 9.4)):
        crystal(pen.at(x, 12, 1, t_), tall, w, lerp(gems, WHITE, 0.12 if tall > 42 else 0), 2.6)
    front = [(-37, 20), (-34, 8), (-22, 12), (-12, 5), (2, 12), (14, 6), (24, 12), (35, 7), (38, 20), (28, 32), (-28, 32)]
    pen.put(poly(front, 2), shell * 1.08, ow=ow, bevel=8, gloss=0, light=lerp(shell, rgb(255, 190, 160), 0.55))


def drip(pen, parts, ow=3):
    """Натёк лавы одним куском: чем глубже от края, тем желтее."""
    pen.put(join(parts, 5), rgb(255, 118, 28), ink=rgb(120, 16, 14), ow=ow, bevel=4, gloss=0, light=SUNNY, dark=rgb(236, 66, 20),
            tex=lambda c, u, v, d: mix(c, SUNNY, step(2.5, 5.5, -d)))


def volcanic_fill():
    art = panorama((((150, 86, 82), (232, 168, 132), (92, 44, 62)), ((142, 44, 34), (250, 142, 70), (82, 18, 32)), ((120, 24, 58), (230, 74, 66), (70, 12, 58))), (52, 10, 30))
    p = art.at()
    p.glow(500, 92, 190, rgb(255, 150, 40), 0.5)
    p.glow(860, 60, 170, rgb(255, 120, 50), 0.55)
    # Дальние горы
    for x, tall, w, c in ((30, 40, 70, (136, 76, 78)), (300, 56, 70, (134, 62, 62)), (420, 64, 60, (128, 42, 42)), (620, 60, 60, (118, 32, 44)), (760, 56, 60, (112, 26, 56)), (1000, 64, 60, (108, 22, 56))):
        p.flat(poly([(x - w, 100), (x - w * 0.24, 94 - tall), (x + w * 0.2, 94 - tall + 3), (x + w, 100)], 2), rgb(*c), 0, 0.9)
    ash = lambda x: 84 + 4 * np.sin(x / 42 + 1) + 2 * np.sin(x / 15)
    p.put(under(ash, -9, W + 9, H + 20), rgb(158, 124, 124), ink=rgb(58, 18, 36), ow=2.6, bevel=9, gloss=0, light=rgb(220, 178, 162),
          tex=lambda c, u, v, d: mix(mix(c, rgb(118, 62, 66), step(300, 440, u)), rgb(94, 36, 72), step(630, 760, u)))
    # Пепельные склоны: вулкан дымит
    puff(p, ((146, 18, 13), (166, 10, 16), (190, 14, 15), (212, 8, 13), (130, 8, 9)), rgb(150, 126, 134), rgb(98, 74, 92))
    p.glow(154, 34, 40, FIRE, 0.8)
    boulder(p, [(84, 98), (124, 52), (138, 34), (170, 34), (184, 52), (228, 98)], rgb(124, 82, 90), bevel=12)
    p.put(oval(154, 33, 18, 5.5), FIRE, ink=rgb(84, 16, 22), ow=2.8, bevel=4, light=SUNNY, gloss=0)
    lava(p, [(150, 34), (146, 48), (154, 60), (148, 72)], [6, 5, 4.6, 3.4], 2)
    lava(p, [(164, 34), (170, 46), (168, 54)], [4.6, 4, 3], 2)
    boulder(p.at(34, 84), [(-20, 8), (-14, -12), (2, -17), (18, -8), (22, 8)], rgb(110, 76, 88), ([(-10, -7), (-1, -8), (3, 0), (13, -1)], [(3, 0), (-1, 6)]))
    boulder(p.at(262, 84), [(-24, 10), (-18, -18), (-2, -32), (14, -20), (22, 10)], rgb(110, 74, 86), ([(-8, -22), (0, -14), (-3, -4), (4, 5)], [(0, -14), (11, -11)], [(-3, -4), (-13, 1)]))
    boulder(p.at(304, 88), [(-15, 8), (-10, -9), (4, -13), (16, 8)], rgb(124, 82, 92))
    for x, y, r in ((62, 30, 4), (92, 48, 3), (26, 44, 3.4), (250, 34, 3.6), (292, 48, 3), (74, 66, 2.8), (318, 26, 3.4), (228, 62, 3), (108, 22, 3)):
        p.dot(x, y, r, rgb(255, 222, 196), 0.85)
    # Лавопады
    for x, w, c in ((352, 24, 0.96), (440, 26, 1.06), (532, 25, 0.96), (622, 27, 1.04)):  # уступы
        boulder(p, [(x - w, -14), (x + w, -14), (x + w - 5, 16), (x + w * 0.3, 24), (x - w + 4, 17)], BASALT * c, bevel=8)
        boulder(p, [(x - w - 4, 110), (x - w + 4, 78), (x + w - 6, 74), (x + w + 4, 110)], BASALT * c * 0.9, bevel=8)
    for x, w in ((396, 13), (486, 16), (578, 13)):
        p.glow(x, 74, 62, FIRE, 0.8)
        lava(p, [(x, -16), (x + 2, 30), (x - 1, 62), (x, 104)], [w, w * 0.9, w, w * 1.2])
        for dx, dy, r in ((-w - 8, 0, 8), (w + 8, 1, 8), (-w * 0.3, -3, 10), (w * 0.6, -1, 9)):
            p.put(circle(x + dx, 90 + dy, r), rgb(255, 196, 64), ink=rgb(140, 24, 14), ow=2.2, bevel=7, light=rgb(255, 250, 200), dark=rgb(255, 126, 30), gloss=0)
    for x, y in ((428, 44), (450, 58), (522, 40), (544, 62), (614, 46), (362, 50), (634, 62), (344, 38)):
        p.glow(x, y, 11, FIRE, 0.8)
        p.dot(x, y, 2.6, SUNNY)
    # Сердце магмы и жеоды
    q = p.at(852, 47)
    q.glow(0, 0, 96, rgb(255, 170, 50), 1.0)
    q.glow(0, 0, 56, rgb(255, 236, 130), 0.8)

    def crust(c, u, v, d):  # плиты коры, между ними огонь
        w = np.abs(np.sin(u / 9.5 + 1.1 * np.sin(v / 11 + 0.6)) * np.sin(v / 9 + 1.2 * np.sin(u / 12 + 2)))
        c = mix(c, rgb(255, 250, 200), bell(w, 0.09) * 0.9)
        return mix(c, rgb(124, 56, 62), step(0.24, 0.34, w))

    q.put(circle(0, 0, 36), rgb(255, 186, 52), ink=rgb(120, 18, 20), ow=3, bevel=13, dark=rgb(196, 40, 24), light=rgb(255, 214, 130), tex=crust, gloss=0)
    for x, y, s, a_ in ((-50, -22, 1.0, 0), (49, -26, 0.85, 40), (-47, 17, 0.8, 80), (52, 14, 1.0, 120)):  # осколки вокруг
        q.glow(x, y, 15, FIRE, 0.8)
        q.at(x, y, s, a_).put(poly([(-7, 2), (-3, -6), (6, -4), (5, 5), (-3, 6)], 1), rgb(140, 72, 82), ow=2.4, bevel=4, gloss=0, light=SUNNY)
    geode(p.at(734, 62, 1.02), rgb(124, 74, 108), rgb(92, 10, 82), rgb(255, 84, 176))
    geode(p.at(968, 62, 1.02), rgb(124, 74, 108), rgb(110, 40, 10), rgb(255, 190, 50))
    crystal(p.at(788, 92, 1, -10), 30, 7, rgb(255, 100, 180))
    crystal(p.at(802, 94, 1, 14), 20, 6, rgb(255, 146, 200))
    crystal(p.at(914, 92, 1, 12), 36, 7.5, rgb(255, 196, 70))
    crystal(p.at(900, 95, 1, -12), 24, 6.4, rgb(255, 220, 120))
    crystal(p.at(1014, 92, 1, 8), 44, 8.5, rgb(255, 100, 180))
    crystal(p.at(684, 92, 1, -8), 30, 7, rgb(255, 170, 70))
    for x, y in ((778, 22), (928, 20), (688, 30), (1008, 28)):
        spark(p, x, y, 7, SUNNY)
    return art


def volcanic_frame():
    art = frame((46, 10, 24))
    p = art.at()
    stone = rgb(98, 72, 88)
    p.put(rect(17, 40, FW - 17, 184, 6), FIRE, ink=rgb(46, 10, 24), ow=3, bevel=5, gloss=0, light=SUNNY, dark=EMBER,
          tex=lambda c, u, v, d: mix(c, SUNNY, 0.5 + 0.5 * np.sin(u / 23 + 2 * np.sin(v / 17))))
    kw = dict(r=2.0, gap=8.0, wobble=4.5, ow=1.6, bevel=7, gloss=0, light=rgb(176, 128, 138), dark=rgb(56, 34, 54))
    blocks(p, spread_x(54, FW - 54, 12, 7), 36, 64, stone, 1, **kw)
    blocks(p, spread_x(54, FW - 54, 12, 2), 160, 188, stone * 0.94, 2, **kw)
    for flip, seed in ((False, 3), (True, 8)):
        q = p.at(FW if flip else 0, 0, 1, 0, flip)
        # Потёки лавы вниз
        drip(q, [tube([(60, 176), (152, 174)], [9, 7]), tube([(82, 176), (83, 194), (82, 207)], [7.5, 5.4, 7.4]), tube([(106, 176), (107, 188), (107, 193)], [6, 4.6, 6]), tube([(128, 176), (128, 196), (128, 201)], [6, 4.4, 6])])
        # Шипы базальта
        for pts in ([(96, 52), (112, 22), (126, 52)], [(60, 54), (82, 6), (100, 54)], [(12, 66), (14, 24), (30, 12), (44, 58)], [(32, 62), (52, -2), (74, 60)]):
            pts = [(x, max(y, 7)) for x, y in pts]
            q.put(poly(pts, 1.6), stone * 1.06, ow=3.2, bevel=9, gloss=0, light=rgb(190, 138, 146), dark=rgb(56, 34, 54))
        blocks(q, spread_x(56, 192, 3, seed), 12, 62, stone, seed, tall=True, **kw)
        q.put(poly([(12, 184), (60, 184), (66, 200), (44, 216), (22, 210), (10, 198)], 3), stone, ow=3.2, bevel=10, gloss=0, light=rgb(176, 128, 138), dark=rgb(56, 34, 54))
        for line in ([(52, 22), (47, 36), (55, 46), (50, 58)], [(26, 30), (23, 44)], [(84, 26), (79, 38), (85, 50)], [(18, 192), (27, 199), (24, 206)], [(27, 199), (40, 197), (50, 205)], [(20, 80), (30, 84), (33, 93), (46, 90), (52, 80)], [(33, 93), (29, 103)], [(54, 126), (44, 130), (40, 141), (26, 139), (20, 148)], [(40, 141), (46, 151)]):
            glowline(q, line, 2.3)
    return window(art, rgb(44, 8, 24), rgb(255, 176, 60))


# --- Sunken City ---------------------------------------------------------------------------------

MARBLE, VEIN, GOLDEN, TEAL = rgb(240, 236, 222), rgb(168, 190, 186), rgb(255, 204, 70), rgb(38, 178, 168)
STONE = dict(light=WHITE, dark=rgb(168, 164, 178), gloss=0)
RICH = dict(ink=rgb(120, 64, 10), light=rgb(255, 244, 176), dark=rgb(222, 138, 30))


def veins(seed, power=0.55):
    """Прожилки мрамора."""
    return lambda c, u, v, d: mix(c, VEIN, bell(np.sin(u / 13 + seed + 1.7 * np.sin(v / 9 + seed)) + v / 60 % 1 - 0.5, 0.1) * power)


def pillar(pen, tall, wide=9.0, seed=0, broken=False, ow=2.8):
    """Колонна с желобками; стоит в точке пера. broken — верх сколот."""
    flute = lambda c, u, v, d: mix(c, rgb(166, 176, 190), bell((u / wide * 2.5 + 0.5) % 1 - 0.5, 0.17) * 0.7)
    body = [(-wide, 0), (-wide, -tall + (9 if broken else 0)), (-wide * 0.2, -tall - (5 if broken else 0)), (wide * 0.3, -tall + (6 if broken else 0)), (wide, -tall - (1 if broken else 0)), (wide, 0)]
    pen.put(poly(body), MARBLE, ow=ow, bevel=6, tex=flute, **STONE)
    pen.put(rect(-wide - 5, -7, wide + 5, 3, 2), MARBLE, ow=ow, bevel=4, **STONE)
    if not broken:
        pen.put(rect(-wide - 2, -tall - 1, wide + 2, -tall + 4, 2), GOLDEN, ow=2, bevel=3, gloss=0.4, **RICH)
        pen.put(rect(-wide - 6, -tall - 8, wide + 6, -tall - 1, 2), MARBLE, ow=ow, bevel=4, tex=veins(seed), **STONE)


def dome(pen, r, ow=2.8):
    """Бирюзовый купол с золотыми рёбрами и шариком."""
    ribs = lambda c, u, v, d: mix(c, GOLDEN, bell((np.arcsin(np.clip(u / np.maximum(np.sqrt(np.maximum(r * r - v * v, 1)), 1), -1, 1)) / math.pi * 5 + 0.5) % 1 - 0.5, 0.1) * 0.95)
    pen.put(tube([(0, -r - 11), (0, -r)], [1.2, 2.4]), GOLDEN, ow=2, bevel=2, gloss=0, **RICH)
    pen.put(cut(circle(0, 0, r), rect(-r - 2, 0, r + 2, r + 2)), TEAL, ow=ow, bevel=9, tex=ribs, light=rgb(150, 246, 226), dark=rgb(18, 104, 120), gloss=0.5)
    pen.put(circle(0, -r - 11, 3.2), GOLDEN, ow=1.8, bevel=3, gloss=0.5, **RICH)
    pen.put(rect(-r - 3, -2, r + 3, 4, 2), GOLDEN, ow=2, bevel=3, gloss=0.4, **RICH)


def lit(pen, x, y, w, h):
    """Тёплое окно с круглым верхом."""
    pen.glow(x, y, h * 1.5, rgb(255, 214, 110), 0.7)
    pen.put(join([rect(x - w, y - h * 0.3, x + w, y + h * 0.7), circle(x, y - h * 0.3, w)]), rgb(255, 222, 120), ink=rgb(136, 74, 16), ow=1.8, bevel=3, gloss=0, light=rgb(255, 250, 214), dark=rgb(255, 168, 54))


def tower(pen, tall, wide, seed, ow=2.8):
    pen.put(rect(-wide, -tall, wide, 6), MARBLE, ow=ow, bevel=7, tex=veins(seed), **STONE)
    dome(pen.at(0, -tall - 2), wide + 1, ow)
    for y in range(int(-tall + 16), -8, 25):
        lit(pen, 0, y, 4.6, 13)


def amphora(pen, color=rgb(214, 110, 60), ow=2.8):
    for s in (-1, 1):
        pen.put(tube(curve([(s * 6, -28), (s * 15, -27), (s * 14, -14)]), [2.6, 2.6]), color * 0.8, ow=ow * 0.8, bevel=2, gloss=0)
    zig = lambda c, u, v, d: mix(mix(c, rgb(66, 34, 40), step(1, 0, np.abs(v + 9) - 5)), rgb(255, 214, 150), bell(v + 9 - 2.6 * np.sign(np.sin(u / 1.9)), 1.2))
    pen.put(join([oval(0, -9, 15, 14), rect(-5, -30, 5, -18), rect(-7, 0, 7, 5, 1)], 4), color, ow=ow, bevel=8, tex=zig, light=rgb(255, 190, 130), gloss=0.5)
    pen.put(rect(-8, -34, 8, -28, 2), color, ow=ow * 0.8, bevel=3, gloss=0.3)


def cog(pen, r, teeth, ow=2.6):
    q = []
    for i in range(teeth * 4):
        a = i * math.pi / teeth / 2
        q.append((math.sin(a) * (r if i % 4 < 2 else r * 0.8), -math.cos(a) * (r if i % 4 < 2 else r * 0.8)))
    pen.put(cut(poly(q, 1), circle(0, 0, r * 0.3)), rgb(232, 160, 62), ow=ow, bevel=4, gloss=0.4, light=rgb(255, 236, 160), dark=rgb(166, 92, 34), ink=rgb(92, 44, 12))
    pen.flat(cut(circle(0, 0, r * 0.62), circle(0, 0, r * 0.52)), rgb(150, 84, 28), 0, 0.8)


def trident(pen, tall, s=1.0, ow=3.0):
    """Золотой трезубец; низ древка в точке пера."""
    y = -tall
    side = [tube(curve([(0, y + 26), (k * 13, y + 23), (k * 16, y + 8), (k * 15, y)]), [3.2, 3, 2.6]) for k in (-1, 1)]
    tips = [poly([(k * 15 - 6, y + 5), (k * 15, y - 11), (k * 15 + 6, y + 5)], 0.6) for k in (-1, 1)] + [poly([(-7, y - 6), (0, y - 23), (7, y - 6)], 0.6)]
    pen.at(0, 0, s).put(join([tube([(0, 2), (0, y - 6)], [3, 3]), *side, *tips], 2), GOLDEN, ow=ow, bevel=4.5, gloss=0.5, **RICH)
    q = pen.at(0, 0, s)
    q.glow(0, y + 27, 20, rgb(90, 255, 220), 0.9)
    q.put(circle(0, y + 27, 6), rgb(96, 255, 222), ink=rgb(12, 92, 96), ow=2.2, bevel=5, light=WHITE, dark=rgb(30, 180, 170))


def meander(pen, x0, x1, y, h, color, w=1.6, alpha=1.0):
    """Греческий узор вдоль полосы."""
    n = max(int(round((x1 - x0) / (h * 1.5))), 1)
    k = (x1 - x0) / n
    for i in range(n):
        x = x0 + i * k
        line = [(x, y + h), (x, y), (x + k * 0.78, y), (x + k * 0.78, y + h * 0.66), (x + k * 0.36, y + h * 0.66), (x + k * 0.36, y + h * 0.36)]
        pen.flat(tube(line, [w, w]), color, 0, alpha)
        pen.flat(tube([(x, y + h), (x + k, y + h)], [w, w]), color, 0, alpha)


def crown(pen, ow=2.6):
    pen.put(poly([(-22, 12), (-25, -10), (-13, -1), (0, -19), (13, -1), (25, -10), (22, 12)], 1), GOLDEN, ow=ow, bevel=5, gloss=0.5, **RICH)
    for x, y, c in ((-25, -12, (255, 92, 120)), (0, -21, (96, 255, 222)), (25, -12, (255, 92, 120)), (-10, 6, (96, 255, 222)), (10, 6, (96, 255, 222)), (0, 5, (255, 92, 120))):
        pen.put(circle(x, y, 3.2), rgb(*c), ow=1.5, bevel=3)


def atlantis_fill():
    art = panorama((((62, 176, 168), (226, 252, 222), (22, 106, 122)), ((44, 142, 144), (255, 234, 170), (16, 80, 102)), ((24, 104, 128), (122, 248, 216), (16, 46, 88))), (10, 48, 66))
    p = art.at()
    rays(art, ((70, 24), (170, 22), (300, 26), (420, 24), (540, 28), (640, 20), (850, 40)), rgb(255, 250, 206), 0.5)
    # Дальний город тенью
    for x, w, tall, c in ((24, 13, 50, (74, 166, 160)), (176, 14, 58, (72, 162, 158)), (300, 15, 52, (62, 148, 150)), (330, 11, 66, (60, 142, 146)), (468, 14, 60, (56, 130, 134)), (620, 14, 62, (40, 116, 128)), (650, 11, 48, (40, 112, 128)), (740, 13, 58, (30, 104, 124)), (968, 14, 62, (30, 100, 122))):
        p.flat(join([rect(x - w, 96 - tall, x + w, 100), circle(x, 96 - tall, w)]), rgb(*c), 0, 0.75)
        p.flat(rect(x - 1, 96 - tall - w - 8, x + 1, 96 - tall), rgb(*c), 0, 0.75)
    floor = lambda x: 85 + 0 * x
    p.put(under(floor, -9, W + 9, H + 20), rgb(226, 214, 186), ink=rgb(58, 84, 86), ow=2.6, bevel=5, gloss=0, light=WHITE,
          tex=lambda c, u, v, d: mix(mix(c, TEAL, np.clip(np.sign(np.sin(u / 7.5) * np.sin((v - 85) / 1.8)), 0, 1) * 0.5), rgb(96, 128, 150), step(600, 780, u) * 0.5))
    # Врата города: башни с куполами, арка, статуи рыб, колонны
    pillar(p.at(26, 88), 44, 8, 1)
    pillar(p.at(58, 88), 30, 8, 2, broken=True)
    p.put(cut(rect(118, 26, 210, 92), join([rect(143, 56, 185, 100), circle(164, 56, 21)])), MARBLE, ow=2.8, bevel=7, tex=veins(3), **STONE)
    p.glow(164, 66, 32, rgb(255, 226, 140), 0.55)
    p.put(rect(114, 20, 214, 29, 2), GOLDEN, ow=2.2, bevel=3, gloss=0.4, **RICH)
    meander(p, 146, 184, 23, 4, rgb(150, 84, 14), 0.7)
    tower(p.at(122, 88), 54, 15, 1)
    tower(p.at(206, 88), 54, 15, 2)
    fish(p.at(82, 40, 1.05), rgb(255, 176, 60), rgb(255, 236, 170))
    fish(p.at(286, 60, 0.85), rgb(255, 128, 110), rgb(255, 214, 190))
    pillar(p.at(262, 88), 48, 8.5, 4)
    pillar(p.at(306, 88), 48, 8.5, 5)
    p.put(rect(246, 25, 322, 34, 2), MARBLE, ow=2.8, bevel=4, tex=veins(6), **STONE)
    grass(p.at(86, 90), ((-6, 20, -6, 3.4), (3, 28, 5, 4)), rgb(60, 196, 140))
    for x, y, r in ((44, 24, 4.5), (100, 16, 3.6), (234, 54, 4), (296, 45, 3), (166, 44, 3.4)):
        bubble(p, x, y, r)
    # Золотой рынок: часы, прилавок, амфоры, сокровища
    amphora(p.at(362, 82, 1.05))
    q = p.at(424, 46)
    q.glow(0, 0, 58, rgb(255, 224, 120), 0.8)
    q.put(circle(0, 0, 37), GOLDEN, ow=3, bevel=6, gloss=0.4, **RICH)
    q.put(circle(0, 0, 29), rgb(18, 96, 104), ow=2, bevel=5, gloss=0, light=rgb(60, 180, 176), dark=rgb(10, 58, 78))
    cog(q.at(-7, 5, 1, 8), 17, 9)
    cog(q.at(13, -10, 1, 20), 11, 7, 2.2)
    for i in range(12):
        a = i * math.pi / 6
        q.flat(tube([(math.sin(a) * 23.5, -math.cos(a) * 23.5), (math.sin(a) * 27, -math.cos(a) * 27)], [1.5, 1.5]), rgb(255, 240, 170))
    q.put(tube([(0, 0), (-9, -17)], [2.2, 1.2]), WHITE, ow=1.6, bevel=2, gloss=0)
    q.put(tube([(0, 0), (17, -3)], [2.2, 1.2]), WHITE, ow=1.6, bevel=2, gloss=0)
    q.put(circle(0, 0, 3.4), rgb(255, 110, 90), ow=1.4, bevel=3)
    q = p.at(546, 88)
    for x in (-42, 42):
        q.put(rect(x - 3, -62, x + 3, 2), GOLDEN, ow=2.2, bevel=3, gloss=0.3, **RICH)
    q.put(rect(-46, -27, 46, 3, 2), MARBLE, ow=2.8, bevel=5, tex=veins(7), **STONE)
    meander(q, -38, 38, -18, 11, TEAL, 1.4)
    for x, c in ((-30, (255, 92, 124)), (-10, (96, 240, 214)), (30, (186, 120, 255))):
        gem(q.at(x, -36, 0.82), rgb(*c), 2.2)
    q.put(circle(11, -35, 7.4), rgb(255, 250, 242), ink=rgb(110, 90, 140), ow=2, bevel=6, dark=rgb(206, 186, 224))
    strip = lambda c, u, v, d: mix(c, rgb(255, 250, 238), np.clip(np.sign(np.sin(u / 26 * 2 * math.pi)) * 4, 0, 1))
    roof = join([poly([(-44, -86), (44, -86), (54, -62), (-54, -62)]), *[circle(x, -62, 6.5) for x in range(-46, 47, 13)]])
    q.put(roof, rgb(255, 104, 92), ink=rgb(110, 26, 40), ow=2.8, bevel=6, tex=strip, dark=rgb(196, 70, 90), gloss=0)
    amphora(p.at(626, 82, 1.12), rgb(64, 150, 176))
    for x, y in ((470, 84), (486, 82), (478, 73), (656, 84)):
        coin(p.at(x, y, 1.05))
    for x, y, r in ((388, 14, 6), (470, 20, 7), (610, 26, 6), (500, 48, 5)):
        spark(p, x, y, r, rgb(255, 236, 150))
    # Тронный зал: трезубцы, храм с куполом, раковина-трон, корона
    trident(p.at(708, 92), 58, 1.05)
    q = p.at(792, 88)
    q.glow(0, -30, 78, rgb(110, 255, 220), 0.55)
    dome(q.at(0, -52), 22)
    q.put(poly([(-50, -40), (0, -60), (50, -40)], 1), TEAL, ow=2.8, bevel=6, light=rgb(150, 246, 226), dark=rgb(18, 104, 120), gloss=0)
    q.put(rect(-50, -40, 50, -33, 1), GOLDEN, ow=2.2, bevel=3, gloss=0.4, **RICH)
    q.put(rect(-42, -33, 42, 2), rgb(18, 76, 100), ow=2.4, bevel=4, gloss=0)
    for x in (-13, 13):
        lit(q, x, -14, 5, 16)
    for x in (-40, -26, 0, 26, 40):
        q.put(rect(x - 4, -33, x + 4, 0, 1), MARBLE, ow=2, bevel=4, **STONE)
    q.put(rect(-54, -2, 54, 5, 1), MARBLE, ow=2.6, bevel=3, **STONE)
    q = p.at(902, 66)
    q.glow(0, -8, 74, rgb(255, 226, 120), 0.75)
    scallop(q.at(0, 2, 1.5), rgb(255, 206, 78), rgb(226, 140, 34))
    q.put(oval(0, 16, 32, 9), rgb(150, 66, 190), ink=rgb(60, 18, 84), ow=2.8, bevel=8, light=rgb(226, 160, 255))
    crown(q.at(0, 2, 0.92))
    trident(p.at(974, 92), 58, 1.05)
    for x, y in ((840, 84), (936, 84), (950, 82), (1010, 84), (998, 82)):
        coin(p.at(x, y, 1.05))
    gem(p.at(1008, 70, 1.05, 10), rgb(96, 255, 222))
    for x, y, r in ((744, 22, 6), (846, 26, 7), (948, 18, 6), (1010, 30, 6), (676, 34, 5)):
        spark(p, x, y, r, rgb(190, 255, 236))
    return art


def atlantis_frame():
    art = frame((14, 46, 62))
    p = art.at()
    for y0, y1, seed in ((35, 66, 2), (158, 189, 5)):
        p.put(rect(44, y0, FW - 44, y1, 3), MARBLE, ow=3, bevel=5, tex=veins(seed, 0.75), **STONE)
        p.put(rect(60, y0 + 6, FW - 60, y1 - 7, 2), TEAL, ink=rgb(150, 92, 20), ow=2.4, bevel=3, gloss=0, light=rgb(110, 230, 210), dark=rgb(18, 116, 124))
        for x0, x1 in ((82, 382), (420, 732), (770, 1070)):
            meander(p, x0, x1, y0 + 9.5, 10.5, GOLDEN, 1.7)
        for x in (401, 751):
            p.put(circle(x, (y0 + y1) / 2, 11), GOLDEN, ow=2.6, bevel=5, gloss=0.5, **RICH)
            p.put(circle(x, (y0 + y1) / 2, 5.6), rgb(90, 255, 220), ink=rgb(12, 92, 96), ow=1.8, bevel=5, light=WHITE, dark=rgb(30, 180, 170))
    for flip in (False, True):
        q = p.at(FW if flip else 0, 0, 1, 0, flip)
        flute = lambda c, u, v, d: mix(c, rgb(160, 172, 188), bell(((u - 34) / 19 * 2.5 + 0.5) % 1 - 0.5, 0.17) * 0.75)
        q.put(rect(15, 48, 53, 180), MARBLE, ow=3.2, bevel=8, tex=flute, **STONE)
        q.put(rect(11, 58, 57, 66, 2), GOLDEN, ow=2.4, bevel=4, gloss=0.4, **RICH)
        q.put(rect(8, 36, 60, 58, 4), MARBLE, ow=3.2, bevel=7, tex=veins(9), **STONE)
        for x in (14, 54):  # завитки капители
            q.put(circle(x, 56, 9), MARBLE, ow=2.8, bevel=6, **STONE)
            q.flat(cut(circle(x, 56, 5.6), circle(x, 56, 3.6)), rgb(150, 160, 178))
            q.dot(x, 56, 1.8, rgb(150, 160, 178))
        q.put(rect(9, 176, 59, 190, 3), MARBLE, ow=3.2, bevel=5, tex=veins(4), **STONE)
        scallop(q.at(34, 193, 0.76, 0), rgb(255, 206, 78), rgb(226, 140, 34), 4)
        trident(q.at(34, 60), 27, 1.0, 3.2)
        q.put(circle(84, 26, 8), rgb(255, 250, 242), ink=rgb(84, 74, 120), ow=2.8, bevel=7, dark=rgb(206, 186, 224))
        q.put(circle(100, 29, 5.4), rgb(255, 250, 242), ink=rgb(84, 74, 120), ow=2.6, bevel=5, dark=rgb(206, 186, 224))
    return window(art, rgb(14, 52, 68), rgb(255, 214, 92))


# --- Общие картинки ------------------------------------------------------------------------------


def mark():
    art = Art(96, 192)
    art.ink = rgb(120, 60, 0)
    p = art.at()
    gold = rgb(255, 214, 84)
    for win, keep, u, v in p.tiles((0, 0, 96, 192), 0):
        fade = step(4, 34, v) * step(192, 172, v)
        art.over(win, gold, (np.clip(1 - np.abs(u - 48) / 40, 0, 1) ** 2.4 * fade * 0.85)[:, keep])
    p.glow(48, 38, 38, rgb(255, 232, 140), 1.0)
    p.put(rect(41, 40, 55, 186, 7), rgb(255, 226, 116), ink=rgb(168, 92, 10), ow=2.6, bevel=6, gloss=0, light=WHITE, dark=rgb(255, 170, 40))
    p.flat(rect(45, 50, 50, 182, 2.5), WHITE)
    p.put(poly([(48, 10), (70, 38), (48, 66), (26, 38)], 2), rgb(255, 206, 60), ink=rgb(168, 92, 10), ow=3.4, bevel=4, gloss=0)
    for q, c in (([(48, 12), (28, 38), (48, 38)], rgb(255, 255, 255)), ([(48, 12), (68, 38), (48, 38)], rgb(255, 238, 160)),
                 ([(28, 38), (48, 64), (48, 38)], rgb(255, 226, 120)), ([(68, 38), (48, 64), (48, 38)], rgb(255, 176, 40))):
        p.flat(poly(q), c)
    spark(p, 39, 27, 13)
    return art.small()


def soft_glow():
    Y, X = np.mgrid[0:128, 0:128].astype(np.float32)
    r = np.hypot(X - 63.5, Y - 63.5) / 63.5
    a = (0.62 * bell(r, 0.26) + 0.38 * bell(r, 0.52)) * step(1, 0.6, r)
    return np.dstack([np.ones((128, 128, 3), np.float32), a])


def edge():
    """Кромка воды: яркий волнистый край справа, влево гаснет. По высоте узор сходится."""
    n = 4
    Y, X = np.mgrid[0 : 96 * n, 0 : 64 * n].astype(np.float32)
    X, Y = (X + 0.5) / n, (Y + 0.5) / n
    t = Y / 96 * 2 * math.pi
    d = 55 + 2.8 * np.sin(t * 2) + 0.7 * np.sin(t * 3 + 1) - X  # сколько до края, внутри больше нуля
    a = np.clip(d + 0.5, 0, 1) * (np.clip(1 - d / 52, 0, 1) ** 2.2 * 0.6 + bell(d - 2.6, 3.6)) * step(0, 10, X)
    a = np.maximum(a, bell(d + 1, 3.4) * 0.4)
    a = np.clip(a, 0, 1).reshape(96, n, 64, n).mean((1, 3))
    return np.dstack([np.ones((96, 64, 3), np.float32), a])


# --- Запись --------------------------------------------------------------------------------------


def dim(c):
    """Закрытая часть: чёрно-серая, рисунок еле виден. Размах яркости ровняем по ходу полосы."""
    g = c[..., :3] @ np.array([0.3, 0.55, 0.15], np.float32)
    at = np.linspace(0, W, 13)
    low, high = [], []
    for x in at:
        part = g[:, int(max(x - 90, 0)) : int(min(x + 90, W))]
        low.append(np.percentile(part, 4))
        high.append(np.percentile(part, 97))
    xs = np.arange(W)
    low, high = np.interp(xs, at, low), np.interp(xs, at, high)
    t = np.clip((g - low) / np.maximum(high - low, 0.12), 0, 1).astype(np.float32)
    v = 0.125 + 0.165 * t
    return np.dstack([v * 0.93, v * 0.99, v * 1.1, np.ones_like(v)])


def write(name, a):
    if name.endswith("frame"):  # рисунок не должен резаться краем картинки
        rim = {"верх": a[0, :, 3], "низ": a[-1, :, 3], "лево": a[:, 0, 3], "право": a[:, -1, 3]}
        for side, v in rim.items():
            if v.max() > 0.02:
                print(name, "режется:", side, np.nonzero(v > 0.02)[0][[0, -1]])
    save(np.ascontiguousarray(a[::-1]), os.path.join(OUT, name + ".png"))


def load(name):
    return pixels(os.path.join(OUT, name + ".png"))[::-1]


def lay(sheet, a, x, y):
    part = sheet[y : y + a.shape[0], x : x + a.shape[1]]
    part[:] = part * (1 - a[..., 3:]) + a[..., :3] * a[..., 3:]


def resize(a, w, h):
    from paint import shrink

    return shrink(a, w, h)


def sheet(names):
    """Каждый биом: крупно и в размер телефона; половина открыта, половина закрыта, риски на третях."""
    row = 236
    out = np.zeros((row * len(names), FW + 340, 3), np.float32)
    t = np.linspace(0, 1, out.shape[1])[None, :, None]
    out[:] = lerp(rgb(20, 96, 128), rgb(10, 52, 92), t)
    record = load("mark")
    for i, name in enumerate(names):
        full, off, rim = load(name + "_fill"), load(name + "_dim"), load(name + "_frame")
        big = np.zeros((FH, FW, 4), np.float32)
        bar = np.concatenate([full[:, : W // 2], off[:, W // 2 :]], 1)
        for x in CUT:
            bar[:, x - 2 : x + 2, :3] = bar[:, x - 2 : x + 2, :3] * 0.3 + 0.7 * (0.9 if x < W // 2 else 0.5)
        big[PAD : FH - PAD, PAD : FW - PAD] = bar
        big = big * (1 - rim[..., 3:]) + np.dstack([rim[..., :3], np.ones((FH, FW, 1))]) * rim[..., 3:]
        y = i * row + 6
        lay(out, big, 0, y)
        lay(out, resize(big, 300, 58), FW + 20, y + 30)
        alone = np.zeros((FH, FW, 4), np.float32)
        alone[PAD : FH - PAD, PAD : FW - PAD] = full
        alone = alone * (1 - rim[..., 3:]) + np.dstack([rim[..., :3], np.ones((FH, FW, 1))]) * rim[..., 3:]
        lay(out, resize(alone, 300, 58), FW + 20, y + 120)
        lay(out, resize(record, 24, 48), FW + 20 + 158 - 12 + 8, y + 24)
    path = os.path.join(OUT, "sheet.png")
    save(np.dstack([out, np.ones(out.shape[:2], np.float32)])[::-1].copy(), path)
    subprocess.run(["magick", path, "-quality", "70", os.path.join(OUT, "sheet.jpg")], check=True)
    os.remove(path)


BIOMES = ("pier", "reef", "mangrove", "ocean", "frozen", "volcanic", "atlantis")


def main():
    want = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    want = want or [*BIOMES, "common", "sheet"]
    os.makedirs(OUT, exist_ok=True)
    for name in want:
        if name in BIOMES:
            fill = globals()[name + "_fill"]().small()
            write(name + "_fill", fill)
            write(name + "_dim", dim(fill))
            write(name + "_frame", globals()[name + "_frame"]().small())
    if "common" in want:
        write("mark", mark())
        write("glow", soft_glow())
        write("edge", edge())
    if "sheet" in want:
        sheet([n for n in BIOMES if n in want] or BIOMES)


main()
