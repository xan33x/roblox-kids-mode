"""Спасательный вертолёт SF-67: корпус, втулка винта, одна лопасть, рулевой винт и размытый круг.

/opt/homebrew/bin/blender -b -P art/harbor/heli.py -- heli_body heli_hub heli_blade heli_tail heli_disc
Нос смотрит в −Z, колёса стоят на y = WHEELS. Места винтов (их же знает client/Controllers/Helicopter):
втулка — HUB, рулевой винт — TAIL. Лопасть лежит вдоль +X, ноль — её шарнир на втулке: в игре она
провисает на стоянке и поднимается на оборотах.

Обшивка нарисована: для каждой точки корпуса известно место в студах, поэтому стёкла, двери, листы,
заклёпки, надписи и копоть ложатся куда надо без искажений (класс Wrap).
"""

import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector

import listing
from globe import png
from harborkit import HERE, MATERIALS, Model, bare_metal, flat, rgb
from sheets import text_mask

TAU = math.tau
HUB = (0, 4.75, -0.3)
TAIL = (0.62, 6.05, 16.35)
WHEELS = -3.7
OUT = tempfile.mkdtemp()

WHITE, RED = (226, 228, 226), (178, 30, 26)
INK, GLASS = (34, 38, 44), (13, 19, 26)

# --- Форма --------------------------------------------------------------------------------
# Сечения: z, середина y, полуширина, верх, низ, «квадратность».
BODY = [
    (-10.7, -1.30, 0.05, 0.05, 0.05, 2.0), (-10.5, -1.30, 0.55, 0.36, 0.34, 2.0), (-9.9, -1.24, 1.15, 0.74, 0.62, 2.1),
    (-8.9, -1.10, 1.72, 1.18, 0.90, 2.2), (-7.6, -0.90, 2.14, 2.02, 1.16, 2.3), (-6.2, -0.66, 2.40, 2.82, 1.42, 2.5),
    (-4.8, -0.52, 2.52, 3.04, 1.60, 2.7), (-2.6, -0.48, 2.56, 3.10, 1.68, 2.8), (0.4, -0.48, 2.56, 3.10, 1.68, 2.8),
    (3.0, -0.42, 2.50, 3.02, 1.66, 2.7), (4.8, -0.10, 2.10, 2.56, 1.50, 2.5), (6.6, 0.50, 1.44, 1.82, 1.22, 2.3),
    (8.4, 1.02, 0.98, 1.20, 0.98, 2.2), (11.2, 1.46, 0.74, 0.86, 0.80, 2.1), (14.4, 1.92, 0.56, 0.64, 0.62, 2.1),
    (16.2, 2.20, 0.40, 0.44, 0.44, 2.0), (16.9, 2.32, 0.08, 0.08, 0.08, 2.0),
]
COWL = [
    (-4.9, 2.30, 0.10, 0.05, 0.05, 2.0), (-4.5, 2.32, 0.72, 0.30, 0.20, 2.1), (-3.6, 2.36, 1.26, 0.86, 0.35, 2.4),
    (-2.2, 2.40, 1.62, 1.38, 0.40, 2.7), (-0.2, 2.40, 1.72, 1.62, 0.40, 2.8), (2.0, 2.40, 1.70, 1.56, 0.40, 2.8),
    (4.0, 2.30, 1.46, 1.26, 0.40, 2.6), (5.8, 2.14, 1.02, 0.88, 0.35, 2.4), (7.6, 2.02, 0.56, 0.50, 0.30, 2.2), (8.8, 2.00, 0.10, 0.10, 0.10, 2.0),
]


class Shape:
    """Тело по сечениям. Точка поверхности — (z, q): q — доля обвода от киля через правый борт и крышу."""

    def __init__(self, rows, rings=600, steps=1440):
        t = np.array(rows, float)
        self.z = np.linspace(t[0, 0], t[-1, 0], rings)
        cols = [self.curve(t[:, 0], t[:, i], self.z) for i in range(1, 6)]
        y, w, top, low, power = [c[:, None] for c in cols]
        a = (np.linspace(0, 1, steps + 1) - 0.25)[None] * TAU
        c, s = np.cos(a), np.sin(a)
        px = np.sign(c) * np.abs(c) ** (2 / power) * np.maximum(w, 0.01)
        py = y + np.sign(s) * np.abs(s) ** (2 / power) * np.maximum(np.where(s > 0, top, low), 0.01)
        run = np.concatenate([np.zeros((rings, 1)), np.cumsum(np.hypot(np.diff(px), np.diff(py)), 1)], 1)
        self.round = run[:, -1]
        self.n = 512
        q = np.linspace(0, 1, self.n + 1)
        self.x = np.array([np.interp(q * r[-1], r, p) for r, p in zip(run, px)])
        self.y = np.array([np.interp(q * r[-1], r, p) for r, p in zip(run, py)])

    @staticmethod
    def curve(x, y, at):
        """Кубическая кривая без выбросов между узлами (Фритш — Карлсон)."""
        h, d = np.diff(x), np.diff(y) / np.diff(x)
        m = np.concatenate([[d[0]], np.where(d[1:] * d[:-1] > 0, 2 * d[1:] * d[:-1] / np.where(d[1:] + d[:-1] == 0, 1, d[1:] + d[:-1]), 0), [d[-1]]])
        i = np.clip(np.searchsorted(x, at) - 1, 0, len(h) - 1)
        t = (at - x[i]) / h[i]
        return ((1 + 2 * t) * (1 - t) ** 2 * y[i] + t * (1 - t) ** 2 * h[i] * m[i] + t * t * (3 - 2 * t) * y[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])

    def grid(self, wide, tall):
        """x, y, z и обвод для каждой точки картинки: слева направо — z, снизу вверх — q."""
        f = (np.arange(wide) + 0.5) / wide * (len(self.z) - 1)
        g = (np.arange(tall) + 0.5) / tall * self.n
        i, j = np.minimum(f.astype(int), len(self.z) - 2), np.minimum(g.astype(int), self.n - 1)
        u, v = (f - i).astype(np.float32)[None], (g - j).astype(np.float32)[:, None]

        def pick(a):
            a = a.astype(np.float32).T
            return (a[np.ix_(j, i)] * (1 - u) + a[np.ix_(j, i + 1)] * u) * (1 - v) + (a[np.ix_(j + 1, i)] * (1 - u) + a[np.ix_(j + 1, i + 1)] * u) * v

        z = np.broadcast_to(np.interp(f, np.arange(len(self.z)), self.z).astype(np.float32)[None], (tall, wide))
        around = np.broadcast_to(np.interp(f, np.arange(len(self.z)), self.round).astype(np.float32)[None], (tall, wide))
        return pick(self.x), pick(self.y), z, around

    def at(self, z, q, out=0.0):
        k = (z - self.z[0]) / (self.z[-1] - self.z[0]) * (len(self.z) - 1)
        i = min(max(int(k), 0), len(self.z) - 2)
        xs, ys = self.x[i] + (self.x[i + 1] - self.x[i]) * (k - i), self.y[i] + (self.y[i + 1] - self.y[i]) * (k - i)
        g = np.linspace(0, 1, self.n + 1)
        p = Vector((float(np.interp(q, g, xs)), float(np.interp(q, g, ys)), z))
        if out:
            a, b = [Vector((float(np.interp(q + e, g, xs)), float(np.interp(q + e, g, ys)), 0)) for e in (-0.004, 0.004)]
            d = (b - a).normalized()
            p += Vector((d.y, -d.x, 0)) * out
        return p

    def side(self, z, y, s=1, out=0.0):
        """Точка борта на высоте y; s — правый (1) или левый (−1) борт."""
        lo, hi = 0.0, 0.5
        for _ in range(24):
            mid = (lo + hi) / 2
            if self.at(z, mid).y < y:
                lo = mid
            else:
                hi = mid
        p = self.at(z, lo, out)
        return Vector((p.x * s, p.y, p.z))

    def skin(self, m, mat, stations, seg):
        """Сетка: stations — z колец. В lp — место на картинке."""
        verts, local, faces = [], [], []
        span = self.z[-1] - self.z[0]
        for z in stations:
            for k in range(seg + 1):
                verts.append(self.at(z, k / seg))
                local.append(((z - self.z[0]) / span, k / seg, 0))
        n = seg + 1
        for i in range(len(stations) - 1):
            for k in range(seg):
                faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
        made = m.add(verts, faces, mat, local, 0)
        return made


def body_z():
    return [*np.linspace(-10.7, -9.9, 5), *np.linspace(-9.5, -4.6, 15), *np.linspace(-3.9, 3.0, 9), *np.linspace(3.7, 9.0, 10), *np.linspace(10.2, 15.4, 5), 16.2, 16.6, 16.9]


# --- Краска --------------------------------------------------------------------------------


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Wrap:
    """Картинка обшивки: u, v — координаты точек в студах, по ним рисуются фигуры."""

    def __init__(self, x, y, z, long, seed=5):
        self.x, self.y, self.z, self.long = x, y, z, long  # long — студов в точке
        self.shape = x.shape
        self.rng = np.random.default_rng(seed)
        self.c = np.ones((*x.shape, 3), np.float32) * (np.array(WHITE, np.float32) / 255)
        self.r = np.full(x.shape, 0.34, np.float32)
        self.m = np.zeros(x.shape, np.float32)
        self.h = np.full(x.shape, 0.5, np.float32)
        self.free = np.ones(x.shape, np.float32)  # 0 — стекло: грязь и заклёпки не ложатся

    def noise(self, fx, fy, octaves=4, gain=0.55):
        tall, wide = self.shape
        out, amp, total = np.zeros(self.shape, np.float32), 1.0, 0.0
        for _ in range(octaves):
            g = self.rng.random((fy + 2, fx + 2)).astype(np.float32)
            px, py = np.arange(wide) / wide * fx, np.arange(tall) / tall * fy
            i, j = px.astype(int), py.astype(int)
            u, v = (px - i).astype(np.float32), (py - j).astype(np.float32)[:, None]
            u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
            a = g[np.ix_(j, i)] * (1 - u) + g[np.ix_(j, i + 1)] * u
            b = g[np.ix_(j + 1, i)] * (1 - u) + g[np.ix_(j + 1, i + 1)] * u
            out += (a * (1 - v) + b * v) * amp
            total, amp, fx, fy = total + amp, amp * gain, fx * 2, fy * 2
        return out / total

    def fill(self, a, color=None, rough=None, metal=None):
        a = np.clip(a, 0, 1)
        if color is not None:
            self.c += (np.array(color, np.float32) / 255 - self.c) * a[..., None]
        if rough is not None:
            self.r += (rough - self.r) * a
        if metal is not None:
            self.m += (metal - self.m) * a

    def ink(self, d, soft=0.012):
        """Закраска по расстоянию до края: внутри 1."""
        return np.clip(0.5 - d / soft / 2, 0, 1)

    def groove(self, d, wide=0.022, deep=0.4, dark=0.62):
        """Стык листов: d — расстояние до линии."""
        a = np.clip(1.25 - np.abs(d) / wide, 0, 1) * self.free
        self.h -= a * deep
        self.c *= 1 - (a * dark)[..., None]
        self.r += a * 0.25

    def rivets(self, d, along, gap=0.17, off=0.075, r=0.02):
        """Заклёпки двумя рядами вдоль стыка."""
        for s in (-1, 1):
            e = np.hypot(d - s * off, (along / gap - np.round(along / gap)) * gap)
            a = np.clip(1.4 - e / r, 0, 1) * self.free
            self.h += a * 0.22
            self.c *= 1 - (a * 0.2)[..., None]

    def text(self, body, u, v, at, tall, color, mask=1.0, font="BuilderSans-ExtraBold.otf", wear=0.0):
        """Надпись: u — вдоль чтения, v — вверх, в студах; at — её середина."""
        ink = text_mask(body, font, 128)
        h, w = ink.shape
        px = (u - at[0]) / tall * h + w / 2
        py = h / 2 - (v - at[1]) / tall * h
        inside = (px > 0) & (px < w - 1) & (py > 0) & (py < h - 1)
        i, j = np.clip(px, 0, w - 2).astype(int), np.clip(py, 0, h - 2).astype(int)
        fu, fv = np.clip(px - i, 0, 1), np.clip(py - j, 0, 1)
        a = (ink[j, i] * (1 - fu) + ink[j, i + 1] * fu) * (1 - fv) + (ink[j + 1, i] * (1 - fu) + ink[j + 1, i + 1] * fu) * fv
        a = a * inside * mask
        if wear:
            a = a * (1 - wear * step(0.55, 0.7, self.noise(220, 120, 3)))
        self.fill(a, color)

    def save(self, name):
        flip = slice(None, None, -1)  # в картинке первый ряд — верхний
        png(f"{OUT}/{name}_c.png", self.c[flip])
        png(f"{OUT}/{name}_h.png", self.h[flip])
        png(f"{OUT}/{name}_rm.png", np.stack([self.r, self.m, self.r * 0], -1)[flip])


def poly(u, v, pts, r=0.0):
    """Расстояние до многоугольника со скруглёнными углами: внутри меньше нуля."""
    p = [np.array(q, np.float32) for q in pts]
    d = np.full(u.shape, 1e9, np.float32)
    inside = np.zeros(u.shape, bool)
    for a, b in zip(p, p[1:] + p[:1]):
        e = b - a
        t = np.clip(((u - a[0]) * e[0] + (v - a[1]) * e[1]) / max(float(e @ e), 1e-9), 0, 1)
        d = np.minimum(d, np.hypot(u - a[0] - e[0] * t, v - a[1] - e[1] * t))
        if a[1] != b[1]:
            inside ^= ((a[1] > v) != (b[1] > v)) & (u < (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]) + a[0])
    return np.where(inside, -d, d) - r


def rect(u, v, u0, u1, v0, v1, r=0.1):
    x, y = np.abs(u - (u0 + u1) / 2) - (u1 - u0) / 2 + r, np.abs(v - (v0 + v1) / 2) - (v1 - v0) / 2 + r
    return np.hypot(np.maximum(x, 0), np.maximum(y, 0)) + np.minimum(np.maximum(x, y), 0) - r


# Стёкла борта в плоскости (z, y).
PANES = [
    [(-7.25, 0.02), (-6.35, 1.22), (-5.3, 1.62), (-5.05, 1.5), (-5.05, -0.05)],  # дверь пилота
    [(-3.95, -0.02), (-3.95, 1.52), (-2.35, 1.52), (-2.35, -0.02)],
    [(-1.75, -0.02), (-1.75, 1.52), (-0.15, 1.52), (-0.15, -0.02)],
    [(1.0, 0.02), (1.0, 1.5), (2.35, 1.42), (2.75, 0.95), (2.6, 0.02)],
]
CHIN = [(-9.15, -1.42), (-8.7, -0.72), (-7.75, -0.5), (-7.55, -0.95), (-8.1, -1.6)]
SCREEN = [(-8.62, 0.12), (-6.02, 0.12), (-5.72, 0.34), (-5.72, 1.32), (-6.1, 1.72), (-7.3, 1.62), (-8.42, 1.0)]  # (z, дуга от середины крыши)
DOORS = [(-7.7, -4.62, -1.72, 1.98), (-4.42, 0.42, -1.86, 2.02)]


def paint_body(shape):
    wide, tall = 4096, 2560
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 150)
    right = x > 0
    away = np.abs(q - 0.5) * around  # дуга от конька крыши
    under = np.minimum(q, 1 - q) * around  # дуга от киля
    flank = step(0.09, 0.12, np.minimum(np.abs(q - 0.5), np.minimum(q, 1 - q)))  # 1 на бортах
    read = np.where(right, -z, z)  # вдоль чтения надписи

    # Раскраска: белый верх, красное брюхо уходит вверх и забирает весь хвост; между ними две полосы.
    edge = -1.02 + 0.10 * np.sin((z + 6) * 0.35) + 5.2 * step(1.4, 9.2, z) + 0.55 * step(-7.5, -10.6, z)
    d = (y - edge) / np.sqrt(1 + (5.2 * 0.16 * step(0.8, 4.5, z) * step(10, 6, z)) ** 2)
    w.fill(w.ink(d), RED)
    w.fill(w.ink(np.abs(d - 0.30) - 0.085), RED)
    w.fill(w.ink(np.abs(d - 0.13) - 0.045), INK)
    # Чёрная матовая накладка перед стеклом и обтекатель радара.
    w.fill(w.ink(rect(z, away, -9.75, -8.3, -1, 0.78, 0.2)), INK, 0.75)
    w.fill(w.ink(z + 9.86), (58, 62, 68), 0.6)
    w.groove(z + 9.86, 0.03, 0.5)

    # Стёкла: тёмные, гладкие, в резиновой окантовке, чуть утоплены.
    panes = [np.where(flank > 0.02, poly(z, y, p, 0.12), 9) for p in PANES] + [np.where(np.abs(q - 0.5) > 0.1, poly(z, y, CHIN, 0.08), 9)]
    panes.append(poly(z, away, SCREEN, 0.05))
    panes.append(rect(z, away, -5.35, -4.35, 0.3, 1.15, 0.16))  # верхние окошки
    glass = np.min(panes, 0)
    rim = np.clip(1 - np.abs(glass - 0.045) / 0.05, 0, 1)
    w.fill(w.ink(glass - 0.09), INK, 0.7)
    sky = 0.5 + 0.5 * np.sin(z * 1.7 + y * 2.6 + 3 * w.noise(9, 6, 2))
    shade = np.array(GLASS, np.float32) / 255 * (1 + 1.1 * step(-0.4, 2.2, y) + 0.5 * step(0.6, 1.0, sky))[..., None]
    a = w.ink(glass)
    w.c += (shade - w.c) * a[..., None]
    w.r += (0.05 - w.r) * a
    w.m += (0.25 - w.m) * a
    w.h -= a * 0.16
    w.h += rim * 0.14
    w.free = 1 - w.ink(glass - 0.12)
    # Винты по окантовке.
    ring = np.clip(1.4 - np.hypot(glass - 0.075, ((z * 1.0 + y) / 0.2 - np.round((z + y) / 0.2)) * 0.2) / 0.02, 0, 1)
    w.c += ring[..., None] * 0.18

    # Двери, люки, стыки листов, заклёпки.
    door = np.full(w.shape, 9, np.float32)
    for z0, z1, y0, y1 in DOORS:
        e = np.where(flank > 0.02, rect(z, y, z0, z1, y0, y1, 0.34), 9)
        w.groove(e, 0.034, 0.75, 0.8)
        w.groove(e + 0.13, 0.012, 0.16, 0.25)
        door = np.minimum(door, e)
    off = 1 - w.ink(door - 0.06)
    keep = w.free
    w.free = keep * off
    for at in (-8.95, -4.52, 0.62, 2.95, 4.35, 5.7, 7.1, 8.7, 10.3, 11.9, 13.5, 15.1):
        w.groove(z - at)
        w.rivets(z - at, q * around)
    for level in (-1.62, 0.0, 2.1):  # вдоль бортов
        band = flank * step(3.4, 3.0, z) * step(-9.2, -8.9, z)
        e = np.where(band > 0.5, y - level, 9)
        w.groove(e)
        w.rivets(e, z)
    for k in (0.12, 0.5, 0.88):
        e = np.where((z > 7.1) | (k == 0.5), (q - k) * around, 9)
        w.groove(e)
        w.rivets(e, z)
    e = np.where((z > -8.9) & (z < 5.7), under - 1.15, 9)
    w.groove(e)
    w.rivets(e, z)
    # Лючки с винтами по углам.
    hatches = [(3.35, 4.15, 0.1, 1.1), (4.7, 5.45, 0.5, 1.2), (-9.6, -9.1, -1.2, -0.8), (3.2, 4.2, -1.45, -0.7), (6.0, 6.8, 0.35, 0.95),
               (9.1, 9.8, 1.15, 1.6), (12.3, 13.0, 1.5, 1.95), (1.15, 2.4, -1.35, -0.6), (-8.6, -7.95, -0.35, 0.0)]
    for z0, z1, y0, y1 in hatches:
        e = np.where(flank > 0.02, rect(z, y, z0, z1, y0, y1, 0.07), 9)
        w.groove(e, 0.016, 0.3, 0.45)
        for cz in (z0 + 0.09, z1 - 0.09):
            for cy in (y0 + 0.09, y1 - 0.09):
                a = np.clip(1.3 - np.hypot(z - cz, y - cy) / 0.032, 0, 1) * (flank > 0.02) * w.free
                w.c *= 1 - (a * 0.5)[..., None]
                w.h -= a * 0.2
    # Багажная дверь с решёткой, заправка.
    e = np.where(right & (flank > 0.02), np.hypot(z - 2.0, y + 1.0) - 0.2, 9)
    w.fill(w.ink(e), (196, 158, 40), 0.4, 0.3)
    w.groove(e, 0.02, 0.4)
    for i in range(6):
        e = np.where(flank > 0.02, rect(z, y, 5.95, 6.75, 1.12 + i * 0.12, 1.19 + i * 0.12, 0.02), 9)
        w.fill(w.ink(e), (20, 22, 26), 0.8)
        w.h -= w.ink(e) * 0.4
    w.free = keep

    # Надписи.
    side = (flank > 0.02) & (np.abs(q - 0.5) > 0.12)
    for s, here in ((1, side & right), (-1, side & ~right)):
        w.text("RESCUE", read, y, (-s * -2.05, -0.37), 0.44, RED, here, wear=0.15)
        w.text("SF-67", read, y, (-s * 10.7, 1.52), 0.72, (238, 238, 234), here, wear=0.3)
        w.text("DANGER", read, y, (-s * 14.3, 2.18), 0.2, (240, 200, 60), here)
        w.text("TAIL ROTOR", read, y, (-s * 14.3, 1.94), 0.14, (238, 238, 234), here)
        w.text("EXIT", read, y, (-s * -4.18, 1.82), 0.13, RED, here)
        w.text("PULL TO OPEN", read, y, (-s * -5.55, -0.32), 0.09, INK, here)
        w.text("NO STEP", read, y, (-s * 1.75, -1.22), 0.12, (238, 238, 234), here)
        w.text("BATTERY", read, y, (-s * 3.75, 0.6), 0.11, INK, here)
        w.text("LIFT HERE", read, y, (-s * -8.3, -0.18), 0.09, INK, here)
    w.text("JET A-1", read, y, (-2.0, -0.7), 0.13, (240, 200, 60), side & right)
    w.text("SF-67", x, z, (0, 0.2), 1.3, (238, 238, 234), (np.minimum(q, 1 - q) < 0.2) * 1.0)
    # Стрелки спасателям у дверей и полосатая метка перед рулевым винтом.
    a = w.ink(np.where(side, np.abs(z - 15.0) - 0.16, 9)) * (np.sin((z + y) * 24) > 0)
    w.fill(a, (240, 200, 60))

    # Время: потёки от стыков, пыль на брюхе, сажа за выхлопом, сколы на носу.
    streak = step(0.52, 0.8, w.noise(420, 9, 4)) * step(0.35, 0.65, w.noise(24, 5, 3))
    drip = streak * step(2.4, -1.6, y) * 0.32
    grime = step(0.4, 0.8, w.noise(26, 18, 5)) * (0.10 + 0.32 * step(-0.9, -2.0, y))
    soot = step(4.2, 6.0, z) * step(15.5, 7.5, z) * step(1.0, 2.0, y + 0.35 * w.noise(14, 10, 3) - 0.09 * (z - 5)) * (0.45 + 0.55 * w.noise(60, 12, 4))
    dirt = np.clip((drip + grime) * w.free, 0, 0.6)
    w.c *= 1 - dirt[..., None] * np.array([0.62, 0.68, 0.76], np.float32)
    w.c += (np.array([0.06, 0.055, 0.05], np.float32) - w.c) * (np.clip(soot * 0.72, 0, 0.8) * w.free)[..., None]
    w.r = np.clip(w.r + (dirt * 0.5 + soot * 0.4) * w.free + (w.noise(90, 60, 4) - 0.5) * 0.12 * w.free, 0.04, 1)
    chips = step(0.665, 0.69, w.noise(300, 190, 4)) * step(-7.6, -9.6, z) * w.free
    w.fill(chips * 0.85, (150, 152, 150), 0.5, 0.6)
    w.c *= (1 + (w.noise(38, 24, 3) - 0.5) * 0.10 * w.free)[..., None]  # листы чуть разного тона
    w.h += (w.noise(30, 20, 2) - 0.5) * 0.10 * w.free  # лёгкая волна жести
    w.save("body")


def paint_cowl(shape):
    wide, tall = 2560, 1280
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 180, 8)
    away = np.abs(q - 0.5) * around
    read = np.where(x > 0, -z, z)
    w.fill(np.ones(w.shape, np.float32), RED)
    w.fill(w.ink(rect(z, y, -4.0, 5.6, 2.2, 2.62, 0.1)), INK)
    w.fill(w.ink(rect(z, y, -3.7, 5.2, 2.70, 2.78, 0.03)), WHITE)
    # Воздухозаборник: сетка в раме.
    e = rect(z, y, -2.95, -1.25, 2.86, 3.5, 0.14)
    w.fill(w.ink(e), (24, 26, 30), 0.8, 0.3)
    mesh = np.maximum(np.cos((z + y) * 46), np.cos((z - y) * 46))
    w.c += (w.ink(e) * step(0.55, 0.95, mesh) * 0.22)[..., None]
    w.h -= w.ink(e) * (0.32 - 0.2 * step(0.55, 0.95, mesh))
    w.groove(e - 0.05, 0.03, 0.5)
    w.free = 1 - w.ink(e - 0.1)
    # Жалюзи охлаждения.
    for i in range(9):
        e = rect(z, y, 0.7 + i * 0.2, 0.8 + i * 0.2, 2.9, 3.5, 0.03)
        w.fill(w.ink(e), (18, 18, 22), 0.8)
        w.h -= w.ink(e) * 0.45
        w.h += np.clip(1 - np.abs(rect(z, y, 0.6 + i * 0.2, 0.7 + i * 0.2, 2.9, 3.5, 0.03)) / 0.05, 0, 1) * 0.12
    for at in (-3.7, -1.0, 0.45, 2.75, 4.3, 5.9):
        w.groove(z - at)
        w.rivets(z - at, q * around, 0.15)
    w.groove(away - 0.03, 0.02)
    e = np.where((z > -3.7) & (z < 5.9), away - 1.3, 9)
    w.groove(e)
    w.rivets(e, z, 0.15)
    for cz in (-3.2, -0.6, 0.1, 2.4, 3.1, 4.0, 4.6, 5.5):  # замки капотов
        e = rect(z, y, cz - 0.13, cz + 0.13, 2.64, 2.70, 0.02)
        w.fill(w.ink(e), (170, 172, 176), 0.35, 0.8)
        w.h += w.ink(e) * 0.2
    for s in (1, -1):
        here = (x * s > 0) & (np.abs(q - 0.5) > 0.06)
        w.text("NO STEP", read, y, (-s * 3.5, 3.05), 0.15, WHITE, here)
        w.text("HOT EXHAUST", read, y, (-s * 3.5, 2.42), 0.13, (240, 200, 60), here)
    soot = step(3.4, 5.0, z) * (0.35 + 0.65 * w.noise(40, 10, 4))
    dirt = step(0.42, 0.8, w.noise(24, 14, 5)) * 0.35 + step(0.55, 0.8, w.noise(260, 8, 4)) * 0.2
    w.c *= 1 - (dirt * w.free)[..., None] * np.array([0.6, 0.66, 0.74], np.float32)
    w.c += (np.array([0.06, 0.055, 0.05], np.float32) - w.c) * (soot * 0.7)[..., None]
    w.r = np.clip(w.r + dirt * 0.3 + soot * 0.4, 0.05, 1)
    w.h += (w.noise(24, 14, 2) - 0.5) * 0.08
    w.save("cowl")


# Киль: ломаная (z, y). Картинка покрывает прямоугольник FIN_BOX.
FIN = [(12.9, 2.2), (13.9, 2.9), (15.35, 6.7), (15.75, 7.0), (17.2, 7.0), (17.35, 6.7), (16.95, 4.6), (16.6, 2.2)]
FIN_BOX = (12.5, 17.7, 1.8, 7.3)


def paint_fin():
    z0, z1, y0, y1 = FIN_BOX
    wide, tall = 1000, 1060
    z = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide * (z1 - z0) + z0)[None], (tall, wide))
    y = np.broadcast_to(((np.arange(tall, dtype=np.float32) + 0.5) / tall * (y1 - y0) + y0)[:, None], (tall, wide))
    w = Wrap(z, y, z, 1 / 190, 12)
    w.fill(np.ones(w.shape, np.float32), RED)
    lean = z - 0.38 * (y - 2.2)  # полосы повторяют наклон киля
    w.fill(w.ink(np.abs(y - 6.55) - 0.22), WHITE)
    w.fill(w.ink(np.abs(y - 6.22) - 0.05), INK)
    for at in (3.1, 4.1, 5.1, 5.95):
        w.groove(y - at)
        w.rivets(y - at, z, 0.15)
    for at in (13.75, 15.0):
        w.groove(lean - at)
        w.rivets(lean - at, y, 0.15)
    w.groove(np.where(y < 5.9, lean - 15.55, 9), 0.035, 0.8, 0.8)  # щель руля
    e = rect(z, y, 14.6, 15.2, 3.4, 3.8, 0.06)
    w.groove(e, 0.016, 0.3)
    dirt = step(0.42, 0.8, w.noise(10, 10, 5)) * 0.3 + step(0.55, 0.8, w.noise(60, 5, 4)) * 0.25
    w.c *= 1 - dirt[..., None] * np.array([0.6, 0.66, 0.74], np.float32)
    w.r = np.clip(w.r + dirt * 0.4, 0.05, 1)
    w.save("fin")


def wrap(name):
    """Материал по нарисованным картинкам: место в картинке лежит в lp."""

    def make(n):
        def image(kind, data):
            node = n.t.nodes.new("ShaderNodeTexImage")
            node.image = bpy.data.images.load(f"{OUT}/{name}_{kind}.png")
            node.extension = "EXTEND"
            if data:
                node.image.colorspace_settings.name = "Non-Color"
            n.t.links.new(n.lp, node.inputs["Vector"])
            return node.outputs["Color"]

        rm = n.t.nodes.new("ShaderNodeSeparateColor")
        n.t.links.new(image("rm", True), rm.inputs[0])
        return image("c", False), rm.outputs[0], rm.outputs[1], image("h", True), 0.06

    return make


def carbon(n, color, tip=None):
    """Лопасть: матовый композит с продольными волокнами и светлой накладкой по передней кромке."""
    grain = n.noise(n.scale(n.lp, (3, 60, 1)), 2.0, 3)
    c = n.mix(n.math("MULTIPLY", grain, 0.35), color, rgb(86, 90, 96))
    edge = n.step(-0.36, -0.42, n.axis(n.lp, 1))
    c = n.mix(edge, c, rgb(150, 154, 160))
    worn = n.step(0.55, 0.75, n.noise(n.pos, 3.0, 5))
    c = n.mix(n.math("MULTIPLY", worn, 0.35), c, rgb(110, 108, 104))
    return c, n.math("SUBTRACT", 0.62, n.math("MULTIPLY", edge, 0.3)), n.math("MULTIPLY", edge, 0.8), grain, 0.01


MATERIALS.update({
    "k_body": wrap("body"), "k_cowl": wrap("cowl"), "k_fin": wrap("fin"),
    "k_white": lambda n: flat(n, rgb(*WHITE), 0.36, 0, 0.35),
    "k_red": lambda n: flat(n, rgb(*RED), 0.36, 0, 0.35),
    "k_ink": lambda n: flat(n, rgb(*INK), 0.6, 0.1, 0.3),
    "k_black": lambda n: flat(n, rgb(10, 11, 13), 0.8, 0, 0),
    "k_rubber": lambda n: flat(n, rgb(28, 28, 30), 0.88, 0, 0.3),
    "k_steel": lambda n: bare_metal(n, rgb(170, 174, 180), rgb(86, 84, 82)),
    "k_burnt": lambda n: bare_metal(n, rgb(142, 112, 88), rgb(58, 50, 56)),
    "k_yellow": lambda n: flat(n, rgb(232, 178, 36), 0.45, 0, 0.3),
    "k_glass": lambda n: flat(n, rgb(*GLASS), 0.05, 0.25, 0),
    "k_lens": lambda n: flat(n, rgb(196, 210, 218), 0.08, 0.6, 0),
    "k_red_lens": lambda n: flat(n, rgb(210, 26, 20), 0.12, 0, 0),
    "k_green_lens": lambda n: flat(n, rgb(24, 170, 74), 0.12, 0, 0),
    "k_blade": lambda n: carbon(n, rgb(44, 47, 52)),
    "k_cable": lambda n: flat(n, rgb(60, 60, 62), 0.5, 0.6, 0),
})


# --- Детали --------------------------------------------------------------------------------


def wing(m, rows, mat, spin=None):
    """Крыло или лопасть: rows — [(середина, хорда, толщина, поворот)]; профиль с тупым носом.
    Хорда вдоль Z (нос в −Z), размах вдоль пути середин."""
    shape = [(-0.5, 0.0), (-0.47, 0.22), (-0.36, 0.42), (-0.15, 0.5), (0.2, 0.33), (0.5, 0.04), (0.5, -0.04), (0.2, -0.3), (-0.15, -0.44), (-0.36, -0.38), (-0.47, -0.2)]
    n = len(shape)
    verts, local, faces = [], [], []
    first, last = Vector(rows[0][0]), Vector(rows[-1][0])
    along = (last - first).normalized()
    up = Vector((0, 0, 1)).cross(along).normalized()
    for i, (mid, chord, thick, twist) in enumerate(rows):
        turn = Matrix.Rotation(twist, 3, along)
        for u, v in shape:
            verts.append(Vector(mid) + turn @ (Vector((0, 0, 1)) * u * chord + up * v * thick))
            local.append(((Vector(mid) - first).length, u, v))
    for i in range(len(rows) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    faces += [tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))]
    f = faces[2]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(up) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    m.add(verts, faces, mat, local, 0)


def wheel(m, at, r, wide):
    x, y, z = at
    m.tube([(x - wide / 2, y, z), (x - wide * 0.42, y, z), (x + wide * 0.42, y, z), (x + wide / 2, y, z)], [r * 0.82, r, r, r * 0.82], "k_rubber", 20)
    for s in (-1, 1):
        m.tube([(x + s * wide * 0.46, y, z), (x + s * wide * 0.56, y, z)], [r * 0.56, r * 0.5], "k_white", 14)
        m.tube([(x + s * wide * 0.5, y, z), (x + s * wide * 0.66, y, z)], [r * 0.2, r * 0.16], "k_steel", 8)


def heli_body():
    """Корпус с шасси, лебёдкой, прожектором, антеннами и хвостом."""
    body, cowl = Shape(BODY), Shape(COWL)
    m = Model("sea", "heli_body", int(os.environ.get("TEX", "2048")), seed=311, bevel=0.02)
    paint_body(body)
    paint_cowl(cowl)
    paint_fin()
    body.skin(m, "k_body", body_z(), 56)
    cowl.skin(m, "k_cowl", [*np.linspace(-4.9, -3.6, 5), *np.linspace(-2.9, 4.0, 9), *np.linspace(4.8, 8.8, 6)], 40)

    # Переплёт лобового стекла, дворники, трубки приёмника воздуха, ножи для проводов.
    top = lambda z, a, out=0.03: body.at(z, 0.5 + a / float(np.interp(z, body.z, body.round)), out)
    m.tube([top(z, 0) for z in np.linspace(-8.7, -5.7, 9)], 0.07, "k_ink", 6)
    for s in (-1, 1):
        m.tube([top(z, s * (0.55 + 0.1 * i)) + Vector((0, 0.05, 0)) for i, z in enumerate((-8.55, -7.9, -7.2))], 0.03, "k_black", 5)
        m.tube([top(-8.75, s * 0.55), top(-8.55, s * 0.55) + Vector((0, 0.06, 0))], 0.06, "k_steel", 6)
        base = body.side(-9.5, -1.0, s)
        m.tube([base, base + Vector((s * 0.12, 0.02, -0.3)), base + Vector((s * 0.12, 0.02, -1.05))], [0.05, 0.035, 0.022], "k_steel", 6)
    m.tube([top(-5.3, 0), top(-5.3, 0) + Vector((0, 0.62, -0.5))], [0.09, 0.03], "k_steel", 6)
    m.tube([body.at(-8.6, 0.0), body.at(-8.6, 0.0) + Vector((0, -0.7, -0.45))], [0.09, 0.03], "k_steel", 6)

    # Двери: рельсы, ручки, подножки; зеркала.
    for s in (-1, 1):
        for y in (2.12, -1.94):
            m.tube([body.side(z, y, s, 0.05) for z in np.linspace(-1.2, 3.2, 6)], 0.045, "k_steel", 6)
        for z, y in ((-4.85, -0.42), (0.12, -0.42)):
            m.box(body.side(z, y, s, 0.03), (0.07, 0.1, 0.42), "k_ink", chamfer=0.02)
            m.tube([body.side(z - 0.18, y, s, 0.02), body.side(z - 0.1, y, s, 0.11), body.side(z + 0.1, y, s, 0.11), body.side(z + 0.18, y, s, 0.02)], 0.026, "k_steel", 5)
        for z in (-7.5, -7.5):
            for y in (-1.2, 0.9):
                m.box(body.side(-7.62, y if y < 0 else 0.4, s, 0.02), (0.06, 0.24, 0.12), "k_ink", chamfer=0.02)
        step_at = [body.side(z, -1.9, s, 0.0) for z in (-6.8, -5.4)]
        rail = [p + Vector((s * 0.42, -0.36, 0)) for p in step_at]
        m.tube([step_at[0], rail[0], rail[1], step_at[1]], 0.05, "k_steel", 6)
        rail = [body.side(z, -1.75, s, 0.0) + Vector((s * 0.36, -0.42, 0)) for z in (-3.9, 0.0)]
        m.box((rail[0] + rail[1]) / 2, (0.42, 0.07, 4.0), "k_ink", chamfer=0.02)
        for z in (-3.6, -2.0, -0.4):
            p = body.side(z, -1.7, s)
            m.tube([p, p + Vector((s * 0.36, -0.44, 0))], 0.045, "k_steel", 6)

    # Спонсоны с основными колёсами.
    for s in (-1, 1):
        rows = [(0.7, 0.1), (1.2, 0.42), (2.2, 0.66), (3.4, 0.7), (4.6, 0.52), (5.6, 0.12)]
        path = [Vector((s * (2.42 - 0.09 * max(0, z - 3)), -1.28 + 0.12 * max(0, z - 3), z)) for z, _ in rows]
        m.tube(path, [r for _, r in rows], "k_red", 16)
        m.tube([path[3] + Vector((s * 0.45, 0.42, -0.4)), path[3] + Vector((s * 0.47, 0.44, 0.4))], 0.05, "k_white", 6)
        hub = Vector((s * 2.75, WHEELS + 0.62, 3.1))
        m.tube([(s * 2.62, -1.5, 2.7), (s * 2.66, -2.35, 2.9)], 0.17, "k_white", 10)
        m.tube([(s * 2.66, -2.35, 2.9), (s * 2.72, hub.y, 3.05)], 0.1, "k_lens", 10)
        m.tube([(s * 2.45, -1.6, 3.7), (s * 2.62, hub.y + 0.1, 3.15)], 0.07, "k_steel", 8)
        m.tube([(s * 2.6, -2.2, 2.75), (s * 2.6, -2.5, 2.55), (s * 2.66, hub.y + 0.1, 2.75)], 0.035, "k_black", 5)
        m.tube([(s * 2.6, hub.y, 3.1), (s * 3.0, hub.y, 3.1)], 0.1, "k_steel", 8)
        wheel(m, hub + Vector((s * 0.22, 0, 0)), 0.62, 0.42)
        for z in (2.4, 3.4):  # створки ниши
            m.box((s * (2.62 + 0.42), -1.86, z), (0.05, 0.5, 0.7), "k_red", Matrix.Rotation(s * 0.35, 3, "Z"), chamfer=0.02)
        # Бортовые огни на спонсонах.
        m.blob((s * 3.08, -1.2, 2.0), (0.12, 0.09, 0.2), "k_red_lens" if s < 0 else "k_green_lens", 2)

    # Носовое колесо — пара.
    m.box((0, -2.02, -6.9), (0.9, 0.08, 1.7), "k_black")
    m.tube([(0, -1.9, -6.7), (0, -2.75, -6.9)], 0.15, "k_white", 10)
    m.tube([(0, -2.7, -6.9), (0, WHEELS + 0.5, -6.95)], 0.09, "k_lens", 10)
    m.tube([(0, -2.0, -6.1), (0, -2.7, -6.8)], 0.06, "k_steel", 6)
    m.tube([(-0.3, WHEELS + 0.46, -6.95), (0.3, WHEELS + 0.46, -6.95)], 0.08, "k_steel", 8)
    for s in (-1, 1):
        wheel(m, (s * 0.34, WHEELS + 0.46, -6.95), 0.46, 0.3)
        m.box((s * 0.55, -2.3, -6.9), (0.05, 0.6, 1.5), "k_red", Matrix.Rotation(-s * 0.2, 3, "Z"), chamfer=0.02)

    # Камера-шар и прожектор под носом.
    m.tube([(0, -1.95, -8.5), (0, -2.2, -8.55)], [0.34, 0.3], "k_ink", 14)
    m.blob((0, -2.42, -8.6), (0.36, 0.36, 0.36), "k_ink", 3)
    m.tube([(-0.12, -2.42, -8.92), (-0.12, -2.42, -8.99)], [0.13, 0.12], "k_lens", 12)
    m.tube([(0.16, -2.36, -8.9), (0.16, -2.36, -8.97)], [0.07, 0.06], "k_lens", 10)
    m.tube([(1.1, -1.9, -5.0), (1.1, -2.25, -5.05)], 0.06, "k_steel", 6)
    m.tube([(1.1, -2.35, -4.75), (1.1, -2.38, -5.0), (1.1, -2.45, -5.4)], [0.16, 0.3, 0.33], "k_ink", 14)
    m.tube([(1.1, -2.45, -5.38), (1.1, -2.46, -5.43)], [0.29, 0.27], "k_lens", 14)

    # Воздухозаборники: губа и тёмная щель; выхлопные трубы; спина мачты.
    for s in (-1, 1):
        lip = [cowl.side(z, y, s, 0.05) for z, y in ((-3.05, 2.86), (-3.05, 3.5), (-2.1, 3.62), (-1.15, 3.5), (-1.15, 2.86), (-2.1, 2.78))]
        m.tube(lip, 0.07, "k_red", 6, closed=True)
        a = Vector((s * 1.15, 2.85, 3.5))
        pipe = [a, a + Vector((s * 0.35, 0.16, 0.7)), a + Vector((s * 0.72, 0.34, 1.35)), a + Vector((s * 0.80, 0.38, 1.5))]
        m.tube(pipe, [0.44, 0.44, 0.47, 0.5], "k_burnt", 18, caps=False)
        m.tube([pipe[3], pipe[2], pipe[1]], [0.46, 0.42, 0.38], "k_black", 18, caps=False)
        m.tube([pipe[1], pipe[1] + Vector((s * 0.05, 0.022, 0.09))], [0.44, 0.0], "k_black", 18)
        m.tube([pipe[0] * 0.25 + pipe[1] * 0.75, pipe[0] * 0.15 + pipe[1] * 0.85], 0.475, "k_steel", 18)
    m.lathe((0, 3.75, HUB[2]), [(0.95, 0), (0.86, 0.16), (0.5, 0.3), (0.34, 0.42), (0.3, 0.7)], "k_ink", 20)
    m.tube([(0, 3.9, HUB[2]), (0, HUB[1], HUB[2])], 0.17, "k_steel", 12)

    # Лебёдка над правой дверью: балка, барабан, трос с крюком.
    p = Vector((1.75, 2.75, -2.6))
    m.tube([p, p + Vector((0.8, 0.18, 0)), p + Vector((1.75, 0.2, 0))], [0.13, 0.12, 0.1], "k_yellow", 10)
    m.tube([p + Vector((0.2, -0.3, 0.5)), p + Vector((1.2, 0.16, 0))], 0.055, "k_steel", 6)
    drum = p + Vector((1.5, 0.0, 0))
    m.tube([drum + Vector((0, 0, -0.34)), drum + Vector((0, 0, -0.28)), drum + Vector((0, 0, 0.28)), drum + Vector((0, 0, 0.34))], [0.24, 0.27, 0.27, 0.24], "k_ink", 16)
    m.tube([drum + Vector((0.18, -0.2, 0)), drum + Vector((0.18, -1.0, 0))], 0.02, "k_cable", 5)
    hook = drum + Vector((0.18, -1.0, 0))
    m.tube([hook, hook + Vector((0, -0.16, 0))], 0.07, "k_yellow", 8)
    m.tube([hook + Vector((0, -0.16, 0)), hook + Vector((0.09, -0.3, 0)), hook + Vector((0, -0.42, 0)), hook + Vector((-0.09, -0.32, 0))], 0.03, "k_steel", 6)

    # Хвост: киль, стабилизатор с шайбами, редуктор, пята.
    z0, z1, y0, y1 = FIN_BOX
    outer = [Vector((0, y, z)) for z, y in FIN]
    mid = Vector((0, 4.6, 15.6))
    verts, local, faces = [], [], []
    n = len(FIN)
    for s in (-1, 1):
        for ring, half in ((1.0, 0.045), (0.82, 0.17)):
            for v in outer:
                c = mid + (v - mid) * ring
                verts.append(Vector((s * half, c.y, c.z)))
                local.append(((c.z - z0) / (z1 - z0), (c.y - y0) / (y1 - y0), 0))
    for j, s in enumerate((-1, 1)):
        o = j * 2 * n
        for i in range(n):
            k = (i + 1) % n
            f = (o + i, o + k, o + n + k, o + n + i)
            faces.append(f if s > 0 else tuple(reversed(f)))
        cap = tuple(o + n + i for i in range(n))
        faces.append(cap if s > 0 else tuple(reversed(cap)))
    for i in range(n):
        k = (i + 1) % n
        faces.append((i, k, 2 * n + k, 2 * n + i))
    # Лицо наружу: у правой щеки нормаль в +X.
    f = faces[-n - 1]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).x < 0:
        faces = [tuple(reversed(g)) for g in faces]
    m.add(verts, faces, "k_fin", local, 0)
    for s in (-1, 1):
        rows = [((s * 0.4, 1.72, 11.7), 1.55, 0.2, 0.0), ((s * 2.0, 1.74, 11.8), 1.35, 0.17, 0.0), ((s * 3.35, 1.76, 11.9), 1.15, 0.13, 0.0)]
        wing(m, rows, "k_white")
        m.box((s * 3.4, 1.92, 12.0), (0.08, 1.35, 1.35), "k_red", Matrix.Rotation(-0.25, 3, "X"), chamfer=0.03)
        m.box((s * 3.4, 2.35, 12.0), (0.1, 0.14, 1.3), "k_white", Matrix.Rotation(-0.25, 3, "X"), chamfer=0.02)
        m.tube([(s * 0.55, 1.2, 11.9), (s * 1.6, 1.68, 11.9)], 0.045, "k_steel", 6)
    m.tube([(0.05, TAIL[1], TAIL[2]), (0.34, TAIL[1], TAIL[2]), (0.5, TAIL[1], TAIL[2])], [0.42, 0.36, 0.2], "k_ink", 14)
    m.tube([(-0.12, TAIL[1], TAIL[2] - 0.5), (-0.24, TAIL[1], TAIL[2]), (-0.12, TAIL[1], TAIL[2] + 0.5)], [0.05, 0.3, 0.05], "k_red", 12)
    m.tube([(0, 1.7, 15.6), (0, 0.95, 16.3), (0, 0.75, 17.0)], [0.08, 0.07, 0.06], "k_steel", 8)
    m.lathe((0, 7.0, 16.5), [(0.16, 0), (0.16, 0.1), (0.12, 0.14)], "k_ink", 12)
    m.blob((0, 7.22, 16.5), (0.13, 0.17, 0.13), "k_red_lens", 2)
    m.lathe((0, -2.36, 0.6), [(0.05, 0), (0.13, 0.05), (0.15, 0.14), (0.17, 0.3)], "k_red_lens", 12)

    # Антенны: ножи, штырь, провод вдоль балки, белый диск связи.
    for z, tall in ((9.6, 0.55), (10.9, 0.4)):
        a = body.at(z, 0.5)
        m.box(a + Vector((0, tall / 2, 0.08)), (0.05, tall, 0.34), "k_white", Matrix.Rotation(-0.35, 3, "X"), chamfer=0.02)
    for z in (-3.2, 1.6, 4.6):
        a = body.at(z, 0.0)
        m.box(a + Vector((0, -0.2, 0.05)), (0.05, 0.46, 0.3), "k_white", Matrix.Rotation(0.35, 3, "X"), chamfer=0.02)
    m.lathe(body.at(8.6, 0.5) - Vector((0, 0.03, 0)), [(0.34, 0), (0.34, 0.12), (0.22, 0.2), (0.05, 0.22)], "k_white", 16)
    for s in (-1, 1):
        a, b = body.side(8.2, 1.5, s, 0.22), body.side(13.6, 2.1, s, 0.22)
        m.tube([a, b], 0.016, "k_cable", 4)
        for t in (0.0, 0.5, 1.0):
            c = a.lerp(b, t)
            m.tube([c, Vector((c.x - s * 0.25, c.y, c.z))], 0.025, "k_ink", 5)
    a = body.at(5.4, 0.0)
    m.tube([a, a + Vector((0, -0.75, 0.6))], [0.03, 0.012], "k_black", 5)
    m.finish(view=(1, 0.28, -1), angle=38)


def heli_hub():
    """Втулка на пять лопастей: звезда, рычаги, демпферы, автомат перекоса. Ноль — в плоскости лопастей."""
    m = Model("sea", "heli_hub", 512, seed=312, bevel=0.015)
    m.lathe((0, -0.95, 0), [(0.46, 0), (0.52, 0.05), (0.52, 0.16), (0.3, 0.2), (0.24, 0.55)], "k_steel", 18)
    m.lathe((0, -0.22, 0), [(0.3, 0), (0.5, 0.05), (0.54, 0.14), (0.54, 0.28), (0.44, 0.36), (0.3, 0.42), (0.26, 0.52), (0.08, 0.56)], "k_ink", 20)
    for k in range(5):
        q = Matrix.Rotation(k * TAU / 5, 3, "Y")
        for y in (-0.13, 0.13):  # вилка
            m.box(q @ Vector((0.86, y, 0)), (0.95, 0.09, 0.42), "k_steel", q, chamfer=0.03)
        m.tube([q @ Vector((1.18, -0.24, 0)), q @ Vector((1.18, 0.24, 0))], 0.09, "k_steel", 8)
        m.tube([q @ Vector((0.42, 0.0, 0.3)), q @ Vector((0.75, 0.0, 0.42)), q @ Vector((1.3, 0.0, 0.34))], [0.06, 0.095, 0.05], "k_yellow", 8)
        m.tube([q @ Vector((0.42, -0.8, -0.34)), q @ Vector((0.95, -0.12, -0.34))], 0.04, "k_steel", 6)
        m.tube([q @ Vector((0.92, -0.12, -0.38)), q @ Vector((1.02, -0.05, -0.18))], 0.06, "k_ink", 6)
        for x in (0.55, 0.8, 1.05):
            m.bolt(q @ Vector((x, 0.17, 0.12)), (0, 1, 0), 0.05, "k_lens")
            m.bolt(q @ Vector((x, 0.17, -0.12)), (0, 1, 0), 0.05, "k_lens")
    m.finish(view=(1, 0.7, -1), angle=40)


def heli_blade():
    """Лопасть вдоль +X от шарнира: манжета, профиль со стреловидным концом, жёлто-белые метки."""
    m = Model("sea", "heli_blade", 512, seed=313, bevel=0.01)
    m.tube([(-0.12, 0, 0), (0.5, 0, 0), (1.2, 0, 0)], [0.13, 0.13, 0.09], "k_steel", 10)
    m.box((0.62, 0, 0), (0.62, 0.17, 0.4), "k_ink", chamfer=0.04)
    for x in (0.45, 0.62, 0.79):
        m.bolt((x, 0.085, 0.1), (0, 1, 0), 0.045, "k_lens")
        m.bolt((x, 0.085, -0.1), (0, 1, 0), 0.045, "k_lens")

    def rows(points):
        return [((x, 0, back), chord, thick, twist) for x, back, chord, thick, twist in points]

    wing(m, rows([(0.85, 0.02, 0.36, 0.13, 0.16), (1.5, 0.05, 0.62, 0.12, 0.15), (2.3, 0.08, 0.86, 0.105, 0.13), (6.0, 0.08, 0.86, 0.095, 0.08), (10.0, 0.08, 0.86, 0.085, 0.03)]), "k_blade")
    wing(m, rows([(10.0, 0.08, 0.862, 0.087, 0.03), (10.7, 0.08, 0.862, 0.085, 0.02)]), "k_yellow")
    wing(m, rows([(10.7, 0.08, 0.86, 0.083, 0.02), (11.3, 0.08, 0.86, 0.08, 0.01)]), "k_blade")
    wing(m, rows([(11.3, 0.08, 0.862, 0.082, 0.01), (11.9, 0.12, 0.82, 0.07, 0.0), (12.5, 0.36, 0.56, 0.05, 0.0), (12.7, 0.52, 0.3, 0.03, 0.0)]), "k_yellow")
    m.box((7.4, 0.0, 0.62), (1.1, 0.02, 0.18), "k_lens")
    m.finish(view=(0.3, 1, -0.8), angle=42)


def heli_tail():
    """Рулевой винт, ось X, радиус 2.3."""
    m = Model("sea", "heli_tail", 512, seed=314, bevel=0.01)
    m.tube([(-0.2, 0, 0), (0.1, 0, 0), (0.24, 0, 0)], [0.2, 0.24, 0.12], "k_steel", 14)
    m.tube([(0.2, 0, 0), (0.34, 0, 0)], [0.09, 0.05], "k_ink", 10)
    for k in range(4):
        d = Vector((0, math.cos(k / 4 * TAU), math.sin(k / 4 * TAU)))
        side = Vector((1, 0, 0)).cross(d)
        shape = [(-0.5, 0), (-0.3, 0.45), (0.1, 0.4), (0.5, 0.03), (0.1, -0.35), (-0.3, -0.4)]
        m.tube([d * 0.12, d * 0.6], [0.09, 0.07], "k_steel", 8)

        def part(rows, mat):
            verts, local, faces = [], [], []
            for r, chord, thick, twist in rows:
                turn = Matrix.Rotation(twist, 3, d)
                for u, v in shape:
                    verts.append(d * r + turn @ (side * u * chord + Vector((1, 0, 0)) * v * thick))
                    local.append((r, u, v))
            n = len(shape)
            for i in range(len(rows) - 1):
                for j in range(n):
                    e = (j + 1) % n
                    faces.append((i * n + j, i * n + e, (i + 1) * n + e, (i + 1) * n + j))
            faces += [tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))]
            f = faces[0]
            c = sum((verts[i] for i in f), Vector()) / 4
            hub = d * rows[0][0]
            if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(c - hub - d * (c - hub).dot(d)) < 0:
                faces = [tuple(reversed(x)) for x in faces]
            m.add(verts, faces, mat, local, 0)

        part([(0.45, 0.24, 0.09, 0.3), (0.75, 0.42, 0.075, 0.26), (1.75, 0.42, 0.06, 0.18)], "k_blade")
        part([(1.75, 0.424, 0.062, 0.18), (2.02, 0.424, 0.06, 0.16)], "k_yellow")
        part([(2.02, 0.42, 0.058, 0.16), (2.24, 0.4, 0.05, 0.15), (2.3, 0.28, 0.03, 0.15)], "k_red")
    m.finish(view=(1, 0.3, -0.5), angle=42)


def heli_disc():
    """Размытие винта на оборотах: прозрачный круг радиусом 1, лежит в плоскости XZ, виден с двух сторон."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    size = 1024
    v, u = np.mgrid[0:size, 0:size].astype(np.float32)
    u, v = (u + 0.5) / size * 2 - 1, (v + 0.5) / size * 2 - 1
    r, a = np.hypot(u, v), np.arctan2(v, u)
    lobe = (a / TAU * 5) % 1  # за каждой лопастью тянется гаснущий след
    trail = np.exp(-lobe * 3.2) * step(0, 0.05, lobe) + 0.18
    lines = 0.85 + 0.15 * np.sin(r * 210) * np.sin(r * 77)
    alpha = trail * lines * step(0.10, 0.2, r) * step(1.0, 0.985, r) * (0.62 - 0.22 * r)
    tip = np.exp(-(((r - 0.955) / 0.022) ** 2)) + 0.8 * np.exp(-(((r - 0.83) / 0.022) ** 2))
    color = np.ones((size, size, 3), np.float32) * np.array([0.11, 0.12, 0.135])
    color += (np.array([0.80, 0.62, 0.16]) - color) * np.clip(tip, 0, 1)[..., None]
    png(f"{OUT}/disc.png", np.concatenate([color, np.clip(alpha, 0, 1)[..., None]], -1))
    mat = bpy.data.materials.new("heli_disc")
    mat.use_nodes = True
    t = mat.node_tree
    skin = t.nodes["Principled BSDF"]
    skin.inputs["Roughness"].default_value = 0.9
    node = t.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(f"{OUT}/disc.png")
    t.links.new(node.outputs["Color"], skin.inputs["Base Color"])
    t.links.new(node.outputs["Alpha"], skin.inputs["Alpha"])
    seg, verts, faces = 40, [], []
    for up in (1, -1):
        o = len(verts)
        for rad in (0.08, 1.02):
            verts += [(math.cos(k / seg * TAU) * rad, math.sin(k / seg * TAU) * rad, up * 0.002) for k in range(seg)]
        for k in range(seg):
            j = (k + 1) % seg
            f = (o + k, o + seg + k, o + seg + j, o + j)
            faces.append(f if up > 0 else tuple(reversed(f)))
    data = bpy.data.meshes.new("heli_disc")
    data.from_pydata(verts, [], faces)
    layer = data.uv_layers.new()
    for loop in data.loops:
        p = data.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = (p.x * 0.49 + 0.5, p.y * 0.49 + 0.5)
    data.materials.append(mat)
    o = bpy.data.objects.new("heli_disc", data)
    bpy.context.scene.collection.objects.link(o)
    o.select_set(True)
    path = os.path.join(HERE, "models", "heli_disc.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True, export_animations=False)
    info = {"category": "sea", "size": [2.04, 0.004, 2.04], "center": [0.0, 0.0, 0.0], "triangles": seg * 4}
    listing.register("heli_disc", info)
    print("ГОТОВО heli_disc", info, os.path.getsize(path) // 1024, "КБ", flush=True)


ALL = [heli_body, heli_hub, heli_blade, heli_tail, heli_disc]
if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for build in ALL:
        if not names or build.__name__ in names:
            build()
