"""Вход на причал: арка, бочка с удочками, киоск снастей, торговец.

Размеры и места деталей — как в src/server/Game/Waterfront.luau: надписи, меню магазина и рамка
для фото остаются там. Запуск: python art/harbor/waterfront.py [имя …]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
from harborkit import MATERIALS, Matrix, Model, Vector, flat, polyp, rgb, wood

TAU = math.tau

# Краски только для киоска.
MATERIALS.update({
    "wood_teal": lambda n: wood(n, rgb(46, 172, 176), rgb(20, 112, 128), 0.12),
    "shingle": lambda n: wood(n, rgb(70, 112, 176), rgb(34, 58, 112), 0.15),
    "fish_orange": lambda n: polyp(n, rgb(255, 138, 34), rgb(255, 206, 92), rgb(226, 82, 24), 6),
    "fish_blue": lambda n: polyp(n, rgb(58, 132, 214), rgb(120, 200, 244), rgb(30, 70, 160), 7),
    "wood_cream": lambda n: wood(n, rgb(255, 226, 172), rgb(228, 180, 118), 0.05),
    "ice": lambda n: flat(n, rgb(206, 236, 250), 0.15),
})


class Fine(Model):
    """Запекает карты вдвое крупнее и уменьшает: у мелочи (удочки, гвозди) площадка развёртки
    тоньше точки, и без этого она остаётся чёрной."""

    def _bake(self, kind, samples, shaders):
        tex, self.tex = self.tex, self.tex * 2
        a = super()._bake(kind, samples, shaders)
        self.tex = tex
        full = (a[..., :3].sum(-1, keepdims=True) > 1e-4).astype(np.float32)
        if kind in ("metal", "ao"):  # здесь чёрное — это значение, а не пустота
            full[:] = 1
        a[..., :3] *= full

        def quad(x):
            return x.reshape(tex, 2, tex, 2, -1).sum((1, 3))

        rgb_, n = quad(a[..., :3]), quad(full)
        for _ in range(12):  # пустые точки берут цвет соседей
            if n.min() > 0:
                break
            near = [(np.roll(rgb_ / np.maximum(n, 1), d, ax), np.roll(n > 0, d, ax)) for ax in (0, 1) for d in (-1, 1)]
            add, cnt = sum(c * k for c, k in near), sum(k.astype(np.float32) for _, k in near)
            empty = n == 0
            rgb_, n = np.where(empty, add, rgb_), np.where(empty, cnt, n)
        return np.dstack([rgb_ / np.maximum(n, 1), np.ones((tex, tex, 1), np.float32)])


def ring(center, r, n, plane="xz", start=0.0):
    c = Vector(center)
    pts = []
    for i in range(n):
        a = start + i / n * TAU
        u, v = math.cos(a) * r, math.sin(a) * r
        pts.append(c + Vector({"xz": (u, 0, v), "xy": (u, v, 0), "yz": (0, u, v)}[plane]))
    return pts


def lantern(m, at):
    x, y, z = at
    m.lathe((x, y - 0.95, z), [(0.3, 0), (0.32, 0.1), (0.24, 0.16)], "iron", 8)
    for k in range(4):
        a = k / 4 * TAU + 0.4
        c, s = math.cos(a) * 0.27, math.sin(a) * 0.27
        m.tube([(x + c, y - 0.82, z + s), (x + c, y - 0.3, z + s)], 0.03, "iron", 4)
    m.lathe((x, y - 0.8, z), [(0.16, 0), (0.2, 0.2), (0.16, 0.45)], "yellow", 8)
    m.lathe((x, y - 0.32, z), [(0.36, 0), (0.34, 0.06), (0.1, 0.24), (0.04, 0.3)], "iron", 8)
    m.tube([(x, y - 0.05, z), (x, y + 0.35, z)], 0.03, "iron", 4)


def pier_arch():
    """Проём 12: столбы x = ±6.8, балка на 10.6, щит 14×3 на 12.8. Низ y = 0, щит смотрит в ±Z.

    Основание уходит до y = −1.4: арка стоит на склоне пляжа.
    """
    m = Model("harbor", "pier_arch", 1024, seed=51, bevel=0.06)
    for s in (-1, 1):
        x = s * 6.8
        m.box((x, 4.8, 0), (1.1, 12.4, 1.1), "wood_white", chamfer=0.1)
        for y in (1.5, 4.0, 6.5, 9.0):
            m.box((x, y, 0), (1.22, 0.7, 1.22), "wood_red", chamfer=0.06)
        m.box((x, -0.4, 0), (1.7, 2.0, 1.7), "stone", chamfer=0.1)
        for k in range(3):
            m.tube(ring((x, 9.75 + k * 0.17, 0), 0.8, 10), 0.09, "rope", 5, closed=True)
        m.lathe((s * 7.35, 14.6, 0), [(0.4, 0), (0.42, 0.12), (0.22, 0.22), (0.4, 0.45), (0.46, 0.7), (0.38, 0.95), (0.18, 1.1), (0.03, 1.15)], "brass", 12)
        m.box((s * 5.65, 9.35, 0), (0.45, 2.6, 0.5), "wood_dark", Matrix.Rotation(-s * 0.85, 3, "Z"), chamfer=0.05)
        lantern(m, (s * 4.2, 9.75, 0))
    m.box((0, 10.6, 0), (15.6, 0.9, 1.3), "wood_red", chamfer=0.1)
    for k in range(9):
        for z in (-1, 1):
            m.bolt((-6 + k * 1.5, 10.6, z * 0.65), (0, 0, z), 0.13, "brass")
    for i in range(4):  # щит из досок: надпись лежит на его плоскости
        m.box((0, 11.67 + i * 0.76, 0), (14.1, 0.72, 0.3), "wood_white", chamfer=0.04, warp=0.004)
    for y in (11.15, 14.45):
        m.box((0, y, 0), (15.1, 0.36, 0.62), "wood_red", chamfer=0.07)
    for x in (-7.35, 7.35):
        m.box((x, 12.8, 0), (0.4, 3.6, 0.62), "wood_red", chamfer=0.07)
    for x in (-7.35, 7.35):
        for y in (11.15, 14.45):
            for z in (-1, 1):
                m.bolt((x, y, z * 0.31), (0, 0, z), 0.16, "brass")
    # Щупальце выползает из песка, обвивает столб и заглядывает через щит.
    points = []
    for i in range(19):
        t = i / 18
        a = 0.6 + t * (TAU * 2 - 0.69 - 0.6)
        away = 1.0 + 0.35 * t + 1.6 * (1 - min(1, t * 5)) ** 2
        points.append(Vector((6.8 + math.cos(a) * away, -1.4 + 11.0 * t ** 0.92, math.sin(a) * away)))
    points += [Vector(p) for p in ((8.15, 11.2, -0.85), (8.2, 12.8, -0.75), (7.95, 14.4, -0.65), (7.1, 15.6, -0.35),
                                   (5.9, 15.75, -0.1), (5.0, 15.1, -0.45), (4.75, 14.35, -0.6), (5.15, 13.95, -0.62), (5.45, 14.25, -0.6))]
    path, radii = [], []
    n = 84
    for i in range(n + 1):  # сплайн Катмулла — Рома через точки
        f = i / n * (len(points) - 1)
        k = min(int(f), len(points) - 2)
        f -= k
        p0, p1, p2, p3 = points[max(k - 1, 0)], points[k], points[k + 1], points[min(k + 2, len(points) - 1)]
        path.append(0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3))
        radii.append(0.62 * (1 - i / n) ** 0.7 + 0.08)
    m.tube(path, radii, "tentacle", 10)
    post = Vector((6.8, 0, 0))
    for i in range(2, n - 2):  # присоски рядами на стороне, что видна из проёма
        p, d = Vector(path[i]), (Vector(path[i + 1]) - Vector(path[i - 1])).normalized()
        out = (p - post) * Vector((1, 0, 1))
        out = (out - d * out.dot(d)).normalized()
        side = d.cross(out)
        r = radii[i]
        for s in (-1, 1):
            nrm = (out * 0.35 + side * s * 0.4 - d.cross(side) * 0 + Vector((0, -0.75, 0))).normalized()
            nrm = (nrm - d * nrm.dot(d)).normalized()
            if i % 2 == (s > 0):
                at, w = p + nrm * r * 0.9, r * 0.36
                m.tube([at, at + nrm * w * 0.6, at + nrm * w * 0.25], [w, w * 0.85, w * 0.4], "sucker", 7)
    m.finish(view=(0.35, 0.12, -1.3))


def rod(m, base, tip, color, thick=0.07, lite=False):
    """Удочка: пробковая ручка, катушка, цветной бланк с кольцами. lite — вдвое меньше треугольников."""
    a, b = Vector(base), Vector(tip)
    d = (b - a).normalized()
    side = d.cross(Vector((0.3, 0.1, 1))).normalized()
    m.tube([a, a + d * 1.1], [thick * 1.7, thick * 1.5], "leather", 7)
    m.tube([a + d * 1.05, b], [thick, thick * 0.35], color, 6)
    c = a + d * 1.35 + side * 0.24
    big = 0.3 if lite else 0.2
    m.tube([c - d * 0.14, c + d * 0.14], [big, big], "steel", 7 if lite else 9)
    m.tube([c, c + side * 0.2, c + side * 0.2 + d * 0.16], 0.035, "iron", 3 if lite else 5)
    for t in (0.5, 0.72, 0.9):
        if lite:  # кольцо издалека — светлая обмотка
            p = a.lerp(b, t)
            m.tube([p - d * 0.12, p + d * 0.12], thick * 1.15, "white" if color != "white" else "red", 5)
            continue
        m.tube(ring(a.lerp(b, t) + side * 0.08, 0.07, 6, "xz"), 0.018, "steel", 4, closed=True)


def rod_barrel():
    """Бочка с четырьмя удочками, низ y = 0, высота около 8.6."""
    m = Model("harbor", "rod_barrel", 512, seed=52, bevel=0.04)
    staves = 14
    for k in range(staves):
        a = k / staves * TAU
        pts = [(math.cos(a) * r, y, math.sin(a) * r) for y, r in ((0, 1.02), (0.7, 1.2), (1.4, 1.27), (2.1, 1.2), (2.8, 1.02))]
        out = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-math.sin(a), 0, math.cos(a)))
        verts, local, tint = [], [], m.rng.uniform(-1, 1)
        off = m.shift()
        for p in pts:
            p = Vector(p)
            w = p.dot(out) * math.tan(math.pi / staves) * 0.97
            for o, s in ((0.06, -1), (0.06, 1), (-0.12, 1), (-0.12, -1)):
                verts.append(p + out * o + side * s * w)
                local.append(Vector((p.y, o * 3, s * w)) + off)
        faces = [tuple(reversed(range(4))), tuple(16 + i for i in range(4))]
        for i in range(4):
            for j in range(4):
                q = (j + 1) % 4
                faces.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
        m.add(verts, faces, "oak", local, tint)
    m.lathe((0, 0.05, 0), [(1.0, 0), (1.0, 0.1)], "wood_dark", 14)
    m.lathe((0, 2.2, 0), [(1.0, 0), (1.0, 0.1)], "wood_dark", 14)
    for y, r in ((0.42, 1.2), (1.0, 1.31), (1.85, 1.31), (2.42, 1.19)):
        m.tube([(p.x, y, p.z) for p in ring((0, y, 0), r, 20)], 0.07, "iron", 5, closed=True)
    for i, color in enumerate(("red", "blue", "yellow", "green")):
        a = (i + 0.5) / 4 * TAU
        c, s = math.cos(a), math.sin(a)
        rod(m, (c * 0.35, 2.2, s * 0.35), (c * 1.5, 8.4 + 0.25 * i, s * 1.5), color)
    m.finish(view=(1, 0.35, -1.2))


def cask(m, at, h, r, wood="oak"):
    """Бочка: пузатая, доски разного оттенка, три обруча."""
    x, y, z = at
    n = 12
    prof = [(0.84, 0), (0.97, 0.28), (1.0, 0.5), (0.97, 0.72), (0.84, 1), (0.74, 1), (0.74, 0.86)]
    for k in range(n):
        a0, a1 = (k + 0.04) / n * TAU, (k + 0.96) / n * TAU
        verts = [(x + math.cos(a) * r * p, y + h * t, z + math.sin(a) * r * p) for p, t in prof for a in (a0, a1)]
        off = m.shift()
        local = [Vector((h * t, r * p, s * 0.3)) + off for p, t in prof for s in (0, 1)]
        m.add(verts, [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(len(prof) - 1)], wood, local)
    for t, p in ((0.12, 0.93), (0.5, 1.03), (0.88, 0.93)):
        m.tube(ring((x, y + h * t, z), r * p, 12), 0.08, "iron", 4, closed=True)


def crate(m, at, s, turn=0.0, mat="oak"):
    """Ящик: дощатые бока, тёмный каркас, гвозди. at — середина низа."""
    q = Matrix.Rotation(turn, 3, "Y")
    c = Vector(at) + Vector((0, s / 2, 0))
    m.box(c, (s * 0.86, s * 0.9, s * 0.86), "wood_dark", q)
    for i in range(3):
        y = (i - 1) * s * 0.3
        m.box(c + Vector((0, y, 0)), (s * 0.94, s * 0.26, s * 0.94), mat, q, chamfer=0.03)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p = c + q @ Vector((sx * s * 0.45, 0, sz * s * 0.45))
            m.box(p, (s * 0.17, s, s * 0.17), "wood", q)
            if sz < 0:
                y = 0.38
                m.nail(p + q @ Vector((0, y * s, sz * s * 0.085)), q @ Vector((0, 0, sz)), 0.05, "steel")


def spool(m, at, color, k=1.0):
    m.lathe(at, [(0.38 * k, 0), (0.38 * k, 0.1 * k), (0.27 * k, 0.12 * k), (0.3 * k, 0.4 * k), (0.27 * k, 0.68 * k), (0.38 * k, 0.7 * k), (0.38 * k, 0.8 * k)], color, 9)
    m.lathe(Vector(at) + Vector((0, 0.8 * k, 0)), [(0.16 * k, 0), (0.12 * k, 0.05)], "white", 8)


def reel(m, at, color, k=1.0):
    """Катушка лицом к покупателю: обод, спицы, ручка, ножка."""
    c = Vector(at)
    m.tube([c + Vector((0, 0, -0.2 * k)), c + Vector((0, 0, 0.2 * k))], 0.42 * k, color, 12)
    m.tube([c + Vector((0, 0, -0.27 * k)), c + Vector((0, 0, -0.2 * k))], [0.3 * k, 0.34 * k], "steel", 10)
    m.nail(c + Vector((0, 0, -0.27 * k)), (0, 0, -1), 0.1 * k, "brass")
    m.tube([c + Vector((0, 0, -0.3 * k)), c + Vector((0.36 * k, 0.16 * k, -0.34 * k))], 0.045 * k, "steel", 5)
    m.tube([c + Vector((0.36 * k, 0.16 * k, -0.34 * k)), c + Vector((0.36 * k, 0.16 * k, -0.58 * k))], [0.07 * k, 0.1 * k], "white", 7)
    m.box(c + Vector((0, -0.5 * k, 0)), (0.7 * k, 0.12 * k, 0.3 * k), "iron", chamfer=0.03)


def lure(m, at, color, k=1.0):
    """Блесна-рыбка на леске: тело, глаз, хвост, тройник."""
    x, y, z = at
    m.tube([(x, y + 1.0 * k, z), (x, y + 0.42 * k, z)], 0.015, "steel", 3)
    m.tube([(x, y + 0.45 * k, z), (x, y + 0.25 * k, z), (x, y - 0.1 * k, z), (x, y - 0.4 * k, z)], [0.05 * k, 0.19 * k, 0.17 * k, 0.05 * k], color, 8)
    m.tube([(x, y - 0.36 * k, z), (x, y - 0.6 * k, z)], [0.04 * k, 0.17 * k], "yellow", 4)
    m.blob((x, y + 0.2 * k, z - 0.16 * k), (0.07 * k, 0.07 * k, 0.05 * k), "eye", 1)
    m.nail((x, y + 0.2 * k, z - 0.2 * k), (0, 0, -1), 0.035 * k, "black")
    m.tube([(x, y - 0.6 * k, z), (x + 0.03, y - 0.84 * k, z), (x + 0.2 * k, y - 0.72 * k, z)], 0.025, "steel", 3)


def life_ring(m, at, r, normal):
    """Спасательный круг: белый с красными поясами и верёвкой."""
    plane = "yz" if normal == "x" else "xy"
    pts = ring(at, r, 16, plane)
    m.tube(pts, r * 0.28, "white", 6, closed=True)
    for k in range(4):
        m.tube([pts[(k * 4 + j) % 16] for j in (0, 1)], r * 0.3, "red", 6)
    m.tube(ring(at, r * 1.32, 12, plane), 0.05, "rope", 3, closed=True)


def kiosk():
    """Киоск 18×8.6×8, низ y = 0, центр пола в нуле, прилавок смотрит в −Z.

    Два окна: слева от покупателя витрина с катушками, леской и блёснами (x 2.9…8.3), справа —
    длинный прилавок торговца (x −8.3…2.3). Щит вывески 15×2.9: надпись лежит на плоскости z = −3.6.
    """
    m = Fine("harbor", "kiosk", 1024, seed=53, bevel=0.05)
    r = m.rng
    W, D, H = 18, 8, 8.6
    MID = 2.6  # столб между окнами
    X, wall, front = W / 2 - 0.3, D / 2 - 0.5, -D / 2 + 1
    # Пол, стены, столбы.
    for i in range(8):
        m.box((0, 0.27, -3.5 + i), (W, 0.5, 0.95), "wood_dark")
    n = 16
    for i in range(n):
        m.box((-W / 2 + (i + 0.5) * W / n, H / 2, D / 2 - 0.2), (W / n, H, 0.3), "wood_teal")
        m.box((-W / 2 + (i + 0.5) * W / n, H / 2, D / 2 - 0.4), (W / n * 0.96, H, 0.12), "wood_cream")  # внутри светлые
    for y in (1.2, 5.0, 8.2):
        m.box((0, y, D / 2), (W, 0.4, 0.2), "wood_white", chamfer=0.04)
    for s in (-1, 1):
        for i in range(9):  # бока внахлёст, как на рыбацких домиках
            m.box((s * (W / 2 - 0.2), 0.75 + i * 0.93, 0), (0.3, 1.02, D - 0.5), "wood_teal", Matrix.Rotation(s * 0.07, 3, "Z"))
        m.box((s * (W / 2 - 0.42), H / 2, 0), (0.1, H, D - 0.6), "wood_cream")
        for z in (-D / 2, D / 2):
            m.box((s * X, H / 2, z), (0.85, H, 0.85), "wood_red", chamfer=0.09)
            m.box((s * X, 0.35, z), (1.15, 0.7, 1.15), "stone", chamfer=0.1)
            m.box((s * X, H - 0.55, z), (1.02, 0.3, 1.02), "wood_white", chamfer=0.05)
        for k in range(3):
            m.tube(ring((s * X, 4.3 + k * 0.2, -D / 2), 0.62, 8), 0.11, "rope", 4, closed=True)
    m.box((MID, 6.1, front - 0.35), (0.5, 4.8, 0.5), "wood_red", chamfer=0.06)
    # Прилавок: доски, белые рейки, на передке рыба и якорная верёвка.
    n = 17
    for i in range(n):
        m.box((-8 + i, 1.95, front - 0.45), (0.95, 3.1, 0.22), "oak" if i % 2 else "wood")
    for y in (0.72, 3.2):
        m.box((0, y, front - 0.62), (17, 0.4, 0.18), "wood_red", chamfer=0.05)
    for x in (-8.2, -2.8, MID, 8.2):  # стойки
        m.box((x, 1.95, front - 0.62), (0.42, 2.4, 0.2), "wood_white", chamfer=0.05)
    for i in range(3):
        m.box((0, 3.64, front - 0.75 + i * 0.62), (17.4, 0.3, 0.58), "wood_dark" if i else "wood_red", chamfer=0.07)
    for i in range(9):
        m.nail((-8 + i * 2, 3.64, front - 1.04), (0, 0, -1), 0.17, "brass")
    life_ring(m, (5.4, 1.95, front - 0.8), 0.8, "z")
    fz = front - 0.68
    m.fuse("fish_orange", [((-5.7, 1.95, fz), (1.05, 0.55, 0.2))], [[((-4.8, 1.95, fz), 0.16), ((-4.35, 2.4, fz), 0.14)], [((-4.8, 1.95, fz), 0.16), ((-4.35, 1.5, fz), 0.14)]], 0.06, 3, 200)
    for x in (-5.35, -5.85):
        m.tube([(x, 2.42, fz - 0.1), (x - 0.1, 1.95, fz - 0.21), (x, 1.48, fz - 0.1)], 0.07, "white", 5)
    m.blob((-6.3, 2.08, fz - 0.15), (0.17, 0.17, 0.1), "eye", 1)
    m.blob((-6.33, 2.08, fz - 0.23), (0.09, 0.1, 0.05), "black", 1)
    # Верёвка волной с поплавками по передку справа.
    pts = [(-2.4 + i * 0.29, 2.85 - 0.75 * math.sin(i / 16 * math.pi), front - 0.72) for i in range(17)]
    m.tube(pts, 0.06, "rope", 3)
    for i, c in ((3, "red"), (6, "yellow"), (10, "blue"), (13, "red")):
        m.lathe(Vector(pts[i]) + Vector((0, -0.36, -0.08)), [(0.05, 0), (0.22, 0.12), (0.24, 0.32), (0.08, 0.5)], c, 8)
    # Настил перед прилавком, ступеньки нет.
    for i in range(12):
        m.box((-6.6 + i * 1.2, 0.05, -5.5), (1.12, 0.16, 2.3 + r.uniform(-0.2, 0.2)), "wood")
    # Навес: волнистые полосы с фестонами и белой каймой.
    stripes, width = 15, W + 1.2
    for i in range(stripes):
        x0, w = -width / 2 + i * width / stripes, width / stripes
        grid = []
        for y, z in ((9.05, -3.7), (8.85, -4.5), (8.5, -5.3), (8.05, -6.1)):
            grid.append([(x0 + w * c / 6, y + 0.1 * math.sin(c / 6 * math.pi), z) for c in range(7)])
        for k in (1.0,):
            grid.append([(x0 + w * c / 6, 8.05 - (0.3 + 0.45 * math.sin(c / 6 * math.pi)) * k, -6.13) for c in range(7)])
        m.sheet(grid, "cloth_red" if i % 2 == 0 else "cloth_white")
    for x in (-X, X):
        m.tube([(x, 6.6, -4.2), (x, 8.0, -6.0)], 0.09, "iron", 6)
    m.tube([(-width / 2 + 0.1, 8.06, -6.08), (width / 2 - 0.1, 8.06, -6.08)], 0.07, "brass", 6)
    # Крыша: дранка скатом назад, белый карниз.
    m.box((0, 8.85, 0), (W + 0.5, 0.5, D + 0.3), "wood_white", chamfer=0.06)
    slope = Matrix.Rotation(0.16, 3, "X")
    for row in range(6):
        for c in range(12):
            z, x = -2.4 + row * 1.35, -8.95 + c * 1.6 + (0.35 if row % 2 else -0.1)
            m.box((x, 9.95 - row * 0.21 + r.uniform(-0.03, 0.03), z), (1.53, 0.17, 1.75), "shingle", slope @ Matrix.Rotation(r.uniform(-0.04, 0.04), 3, "Y"))
    m.box((0, 9.3, 0.6), (W + 1.5, 0.9, 7.9), "wood_white", slope)
    for s in (-1, 1):
        m.box((s * (W / 2 + 0.98), 9.45, 0.95), (0.34, 0.85, 8.9), "wood_red", slope, chamfer=0.05)
    # Вывеска.
    y0, z0 = 11.0, -3.45
    for i in range(3):
        m.box((0, y0 - 0.99 + i * 0.99, z0), (15, 0.95, 0.3), "wood_white", chamfer=0.04)
    for y in (y0 - 1.68, y0 + 1.68):
        m.box((0, y, z0), (16, 0.46, 0.75), "wood_red", chamfer=0.09)
    for s in (-1, 1):
        m.box((s * 7.75, y0, z0), (0.5, 3.8, 0.75), "wood_red", chamfer=0.09)
        m.box((s * 5.5, y0 - 0.5, z0 + 1.2), (0.35, 3.6, 0.35), "wood_dark", Matrix.Rotation(-0.6, 3, "X"))
        for y in (y0 - 1.68, y0 + 1.68):
            m.bolt((s * 7.75, y, z0 - 0.38), (0, 0, -1), 0.22, "brass")
    for i in range(13):  # лампочки по раме
        x = -6.9 + i * 1.15
        for y in (y0 - 1.68, y0 + 1.68):
            m.tube([(x, y, z0 - 0.36), (x, y, z0 - 0.62)], [0.18, 0.08], "lamp", 5)
    # Деревянная рыба выпрыгивает над вывеской.
    q = Matrix.Rotation(-0.22, 3, "Z")

    def f(x, y, z=0.0):
        return Vector((4.9, 13.35, z0)) + q @ Vector((-x, y, z))  # морда вправо от покупателя

    def e(c, s):
        return (tuple(f(*c)), s)

    m.fuse("fish_orange", [e((-0.2, 0), (1.5, 0.92, 0.55)), e((0.75, -0.02), (0.95, 0.75, 0.5))], [[(f(-1.2, 0.05), 0.42), (f(-1.9, 0.1), 0.24)]], 0.09, 4, 640)
    m.fuse("yellow", [], [[(f(-1.8, 0.1), 0.2), (f(-2.75, 0.95), 0.2)], [(f(-1.8, 0.1), 0.2), (f(-2.65, -0.75), 0.18)], [(f(-2.3, 0.1), 0.17), (f(-2.35, 0.1), 0.17)]], 0.07, 3, 200)
    m.fuse("yellow", [], [[(f(0.45, 0.8), 0.16), (f(-0.1, 1.4), 0.17), (f(-0.75, 1.25), 0.14), (f(-1.0, 0.7), 0.12)], [(f(0.0, 1.0), 0.2), (f(-0.6, 0.95), 0.2)]], 0.07, 3, 160)
    for zz in (-1, 1):
        m.fuse("yellow", [], [[(f(0.1, -0.35, zz * 0.52), 0.16), (f(-0.55, -0.8, zz * 0.85), 0.2)]], 0.06, 3, 80)
        m.blob(f(1.0, 0.25, zz * 0.42), (0.3, 0.32, 0.18), "eye", 2)
        m.blob(f(1.06, 0.24, zz * 0.57), (0.17, 0.19, 0.08), "black", 1)
        m.blob(f(1.12, 0.33, zz * 0.63), (0.05, 0.06, 0.03), "eye", 1)
    for x, k in ((0.35, 0.86), (-0.65, 0.8)):  # белые полосы
        loop = [f(x + 0.08 * math.cos(a * 2), k * 0.99 * math.sin(a), 0.56 * k * 1.16 * math.cos(a)) for a in (j / 12 * TAU for j in range(12))]
        m.tube(loop, 0.12, "white", 4, closed=True)
    m.tube([f(1.72, -0.12, -0.12), f(1.62, -0.28, -0.24), f(1.4, -0.33, -0.37)], 0.05, "leather", 5)
    # Поплавок-великан на другом углу.
    b = Vector((-6.6, 12.9, z0))
    m.lathe(b, [(0.12, 0), (0.55, 0.18), (0.85, 0.6), (0.92, 0.95)], "white", 16)
    m.lathe(b + Vector((0, 0.95, 0)), [(0.97, 0), (0.97, 0.12)], "navy", 16)
    m.lathe(b + Vector((0, 1.05, 0)), [(0.92, 0), (0.82, 0.42), (0.5, 0.78), (0.16, 0.92)], "red", 16)
    m.lathe(b + Vector((0, 1.95, 0)), [(0.14, 0), (0.11, 0.5), (0.2, 0.55), (0.16, 0.72)], "brass", 10)
    # Фонари под навесом.
    for x in (-7.4, MID, 7.4):
        lantern(m, (x, 7.85, -5.0))
        m.tube([(x, 8.1, -5.0), (x, 8.65, -4.9)], 0.03, "iron", 3)

    # Окно торговца: удочки на стене, полка с банками, трофей.
    for i, color in enumerate(("red", "blue", "yellow", "green", "purple")):
        rod(m, (-8.0 + i * 0.5, 0.9, wall - 0.3), (-8.0 + i * 0.5, 7.9, wall - 0.2), color, 0.1, True)
    m.box((-6.75, 5.6, wall - 0.05), (3.1, 0.24, 0.24), "wood_red", chamfer=0.04)
    m.box((0.5, 4.75, wall - 0.35), (3.6, 0.2, 0.9), "wood_red", chamfer=0.04)
    for x in (-0.9, 1.9):
        m.box((x, 4.4, wall - 0.1), (0.2, 0.5, 0.5), "iron")
    for i, c in enumerate(("green", "red", "blue", "yellow", "purple")):  # банки с наживкой
        x = -0.9 + i * 0.7
        m.lathe((x, 4.85, wall - 0.4), [(0.26, 0), (0.29, 0.1), (0.29, 0.5), (0.2, 0.6)], c, 8)
        m.lathe((x, 5.45, wall - 0.4), [(0.24, 0), (0.24, 0.16)], "brass", 8)
    bz = wall - 0.42
    m.box((0.55, 6.95, wall - 0.05), (3.5, 1.7, 0.2), "leather", chamfer=0.1)
    m.fuse("fish_blue", [((0.85, 6.95, bz), (1.1, 0.46, 0.27)), ((1.5, 6.95, bz), (0.5, 0.4, 0.26)), ((0.7, 7.45, bz), (0.5, 0.2, 0.06)), ((0.6, 6.55, bz), (0.24, 0.2, 0.06))],
           [[((-0.1, 6.95, bz), 0.15), ((-0.5, 6.97, bz), 0.12)], [((-0.45, 6.95, bz), 0.11), ((-0.8, 7.42, bz), 0.08)], [((-0.45, 6.95, bz), 0.11), ((-0.8, 6.5, bz), 0.08)]], 0.045, 3, 380)
    m.blob((1.62, 7.06, bz - 0.24), (0.11, 0.11, 0.06), "eye", 1)
    m.blob((1.64, 7.06, bz - 0.29), (0.06, 0.065, 0.03), "black", 1)
    # На прилавке: ящик со снастями, звонок, касса.
    q = Matrix.Rotation(0.2, 3, "Y")
    c = Vector((-7.1, 3.8, front - 0.2))
    m.box(c + Vector((0, 0.32, 0)), (1.6, 0.62, 0.9), "green", q, chamfer=0.07)
    m.box(c + q @ Vector((0, 1.05, 0.55)), (1.6, 0.9, 0.2), "green", q @ Matrix.Rotation(0.3, 3, "X"), chamfer=0.07)
    m.box(c + q @ Vector((0, 0.72, -0.12)), (1.4, 0.14, 0.62), "yellow", q, chamfer=0.03)
    for i, col in enumerate(("red", "blue", "white", "purple")):
        m.blob(c + q @ Vector((-0.5 + i * 0.33, 0.84, -0.14)), (0.13, 0.12, 0.2), col, 1)
    m.box(c + q @ Vector((0, 0.45, -0.47)), (0.3, 0.26, 0.08), "brass", q, chamfer=0.02)
    m.lathe((-5.3, 3.8, front - 0.35), [(0.32, 0), (0.32, 0.08), (0.1, 0.1)], "wood_dark", 12)
    m.lathe((-5.3, 3.9, front - 0.35), [(0.3, 0), (0.27, 0.16), (0.12, 0.28), (0.06, 0.3), (0.07, 0.38)], "brass", 12)
    c = Vector((1.2, 3.8, front - 0.05))
    m.box(c + Vector((0, 0.28, 0)), (1.5, 0.55, 1.1), "red", chamfer=0.07)
    m.box(c + Vector((0, 0.8, 0.25)), (1.3, 0.7, 0.55), "red", chamfer=0.08)
    m.box(c + Vector((0, 1.3, 0.25)), (0.95, 0.4, 0.3), "wood_white", chamfer=0.05)
    m.box(c + Vector((0, 0.2, -0.57)), (1.2, 0.24, 0.06), "brass", chamfer=0.02)
    for i in range(4):
        for j in range(2):
            m.nail(c + Vector((-0.42 + i * 0.28, 0.6 + j * 0.2, -0.3 + j * 0.24)), (0, 0.7, -0.7), 0.11, "white" if (i + j) % 2 else "yellow")

    # Витрина: ступени с катушками, леской и поплавками, сверху висят блёсны.
    cx = (MID + X) / 2
    for i, (y, z) in enumerate(((3.95, -2.3), (4.95, -1.3), (5.95, -0.3))):
        m.box((cx, y - 0.1, z), (5.5, 0.2, 1.0), "wood", chamfer=0.04)
        m.box((cx, y - 0.6, z - 0.4), (5.5, 0.85, 0.12), "wood_cream")
    for i, c in enumerate(("red", "blue", "purple", "green")):
        reel(m, (cx - 1.95 + i * 1.3, 4.6, -2.45), c, 1.12)
    for i, c in enumerate(("yellow", "red", "green", "blue", "purple", "white")):
        spool(m, (cx - 2.2 + i * 0.88, 4.95, -1.4), c, 0.95)
    for i in range(6):
        x, tip = cx - 2.2 + i * 0.88, ("red", "yellow", "blue", "green", "purple", "red")[i]
        m.lathe((x, 5.95, -0.4), [(0.05, 0), (0.26, 0.18), (0.31, 0.42)], "white", 8)
        m.lathe((x, 6.37, -0.4), [(0.32, 0), (0.24, 0.24), (0.05, 0.38), (0.05, 0.62)], tip, 8)
    m.tube([(MID, 7.95, -2.7), (X, 7.95, -2.7)], 0.07, "brass", 6)
    for i, c in enumerate(("fish_orange", "green", "blue", "red", "purple", "yellow")):
        lure(m, (cx - 2.2 + i * 0.88, 6.95 - 0.16 * (i % 2), -2.7), c, 0.95)

    # Снаружи со стороны ворот (−x): стойка с удочками, бухта каната, бочка с наживкой.
    for y in (1.6, 5.3):
        m.box((-9.55, y, 0.3), (0.5, 0.28, 6.2), "wood_red", chamfer=0.05)
    for i, color in enumerate(("yellow", "red", "blue", "white", "green", "purple")):
        z = -2.2 + i
        rod(m, (-9.85, 0.4, z), (-9.75, 8.3 + 0.3 * (i % 3), z + 0.1), color, 0.11, True)
    for k in range(3):
        m.tube(ring((-10.3, 0.15 + k * 0.24, -3.5), 0.8 - k * 0.07, 12), 0.15, "rope", 5, closed=True)
    # Снаружи со стороны доски заказов (+x): круг, сеть с поплавками, бочка с рыбой, ящики.
    life_ring(m, (9.3, 6.4, -1.9), 0.95, "x")
    nx, nz0, nw = 9.35, 0.1, 3.4

    def net(u, v):  # сеть висит складкой
        return (nx + 0.18 * math.sin(u * 7) + 0.12, 7.9 - 4.2 * v - 0.9 * math.sin(u * math.pi) * (0.3 + v * 0.7), nz0 + nw * u)

    for i in range(7):  # ячейки: зигзаги навстречу друг другу
        for s in (-1, 1):
            m.tube([net((i + 0.5 + s * 0.5 * (j % 2)) / 7, j / 7) for j in range(8)], 0.045, "rope", 3, caps=False)
    for v in (0.0, 1.0):
        edge = [net(j / 10, v) for j in range(11)]
        m.tube(edge, 0.07, "rope", 5)
        for j in range(1, 10, 2):
            m.lathe((edge[j][0], edge[j][1] - 0.24, edge[j][2]), [(0.05, 0), (0.2, 0.12), (0.2, 0.36), (0.05, 0.48)], ("red", "yellow", "white", "blue")[(j // 2) % 4], 7)
    cask(m, (10.5, 0, -3.1), 2.5, 1.05)
    m.lathe((10.5, 2.1, -3.1), [(0.8, 0), (0.0, 0.06)], "ice", 12)
    for k, (c, a, lean) in enumerate((("fish_blue", 0.3, 0.32), ("fish_orange", 2.5, 0.42), ("bass", 4.4, 0.36))):
        d = Vector((math.cos(a) * lean, 1, math.sin(a) * lean)).normalized()
        o = Vector((10.5 + math.cos(a) * 0.34, 2.0, -3.1 + math.sin(a) * 0.34))
        side = Vector((math.sin(a + 0.8), 0, math.cos(a + 0.8)))
        t = o + d * 1.25
        m.fuse(c, [], [[(o, 0.36), (o + d * 0.6, 0.3), (t, 0.12)], [(t, 0.1), (t + d * 0.5 + side * 0.42, 0.08)], [(t, 0.1), (t + d * 0.5 - side * 0.42, 0.08)]], 0.05, 3, 120)
    crate(m, (10.55, 0, -0.35), 1.9, 0.18)
    crate(m, (10.5, 1.9, -0.3), 1.35, -0.3, "wood")
    m.blob((10.45, 3.45, -0.3), (0.42, 0.42, 0.42), "red", 2)
    m.lathe((10.45, 3.75, -0.3), [(0.2, 0), (0.12, 0.3), (0.05, 0.6)], "white", 8)
    crate(m, (10.4, 0, 2.2), 1.6, -0.15, "wood")
    m.finish(view=(0.35, 0.16, -1.3))


def merchant():
    """Торговец, рост 6.6, стоит на y = 0 и машет рукой; смотрит в −Z. По art/shop/merchant-ref.png."""
    m = Model("harbor", "merchant", 1024, seed=54, bevel=0.02)
    front = (0, 0, 1)
    for s in (-1, 1):
        x = s * 0.44
        m.fuse("rubber", [((x, 0.24, -0.22), (0.29, 0.2, 0.5)), ((x, 0.2, 0.12), (0.27, 0.2, 0.28))],
               [[((x, 0.35, 0.06), 0.27), ((x, 1.3, 0.04), 0.33)]], 0.05, 4, 500)
        m.fuse("black", [((x, 0.07, -0.24), (0.31, 0.09, 0.52)), ((x, 0.07, 0.14), (0.29, 0.09, 0.28))], [], 0.05, 2, 160)
        m.tube([(p.x, 1.52, p.z) for p in ring((x, 0, 0.04), 0.4, 12)], 0.07, "rubber", 6, closed=True)
        m.box((s * 0.88, 2.0, 0), (0.12, 0.55, 0.5), "trousers", chamfer=0.05)  # карман штанов
    m.fuse("trousers", [((0, 2.62, 0), (0.82, 0.42, 0.54))],
           [[((s * 0.45, 1.5, 0.04), 0.4), ((s * 0.43, 2.0, 0), 0.42), ((s * 0.36, 2.55, 0), 0.46)] for s in (-1, 1)], 0.06, 4, 700)
    m.fuse("plaid", [((0, 3.55, 0), (0.88, 0.95, 0.56)), ((0, 3.2, -0.12), (0.84, 0.62, 0.56))],
           [[((-0.72, 4.2, 0), 0.36), ((0.72, 4.2, 0), 0.36)],
            [((0.84, 4.16, 0), 0.35), ((1.42, 3.62, 0.18), 0.29)],
            [((-0.84, 4.16, 0), 0.35), ((-1.5, 3.98, -0.1), 0.28), ((-1.58, 4.25, -0.16), 0.27)],
            [((0, 4.45, 0), 0.34), ((0, 4.66, 0), 0.3)]], 0.05, 4, 1200)
    m.tube([(p.x, 4.74, p.z) for p in ring((0, 0, 0.0), 0.33, 12)], 0.08, "plaid", 6, closed=True)  # воротник
    m.fuse("vest", [((0, 3.52, 0), (0.97, 1.02, 0.66)), ((0, 3.18, -0.12), (0.93, 0.7, 0.66))],
           [[((-0.55, 4.24, 0), 0.41), ((0.55, 4.24, 0), 0.41)]], 0.05, 4, 700,
           cuts=[((s * 0.2, 0, 0), (1, 0, 0)) for s in (-1, 1)] + [((s * 0.86, 0, 0), (1, 0, 0)) for s in (-1, 1)]
           + [((0, 2.72, 0), (0, 1, 0)), ((0, 4.52, 0), (0, 1, 0)), ((0, 3.6, 0), (0, 1, 0))],
           drop=lambda c: (abs(c.x) < 0.2 and c.z < 0) or c.y < 2.72 or c.y > 4.52 or (abs(c.x) > 0.86 and c.y > 3.6), shell=0.07)
    # Ремень и сумка.
    m.tube([(p.x * 1.02, 2.72, p.z * 0.7) for p in ring((0, 0, 0), 0.84, 20)], 0.09, "leather", 6, closed=True)
    m.box((0, 2.72, -0.64), (0.34, 0.28, 0.1), "brass", chamfer=0.04)
    m.box((0.86, 2.42, -0.3), (0.5, 0.55, 0.34), "leather", chamfer=0.08)
    # Карманы, молния, поплавки на жилете — садятся на форму лучом.
    for s in (-1, 1):
        for y, h in ((3.12, 0.44), (3.85, 0.36)):
            at, n = m.surface((s * 0.52, y, -4), front)
            q = Vector((0, 0, -1)).rotation_difference(n).to_matrix()
            m.box(at + n * 0.02, (0.5, h, 0.14), "vest", q, chamfer=0.05)
            m.box(at + n * 0.08 + q @ Vector((0, h * 0.36, 0)), (0.54, h * 0.34, 0.08), "vest", q, chamfer=0.03)
            m.nail(at + n * 0.12 + q @ Vector((0, h * 0.28, 0)), n, 0.045, "brass")
    for x, c in ((-0.62, "red"), (-0.44, "yellow")):
        at, n = m.surface((x, 4.18, -4), front)
        m.lathe(at + n * 0.06 - Vector((0, 0.12, 0)), [(0.02, 0), (0.08, 0.09), (0.08, 0.12)], "white", 8)
        m.lathe(at + n * 0.06, [(0.08, 0), (0.05, 0.08), (0.02, 0.12)], c, 8)
    for y in (3.0, 3.35, 3.7, 4.05):
        at, n = m.surface((0, y, -4), front)
        m.nail(at, n, 0.045, "white")
    # Голова.
    m.fuse("skin", [((0, 5.42, 0), (0.56, 0.6, 0.53)), ((0, 5.1, -0.07), (0.47, 0.36, 0.45)), ((0, 5.33, -0.6), (0.13, 0.13, 0.15)),
                    ((0, 5.45, -0.52), (0.08, 0.16, 0.1)), ((0.3, 5.2, -0.36), (0.18, 0.15, 0.15)), ((-0.3, 5.2, -0.36), (0.18, 0.15, 0.15)),
                    ((0.58, 5.36, 0.04), (0.08, 0.17, 0.12)), ((-0.58, 5.36, 0.04), (0.08, 0.17, 0.12))],
           [[((0, 4.55, 0), 0.27), ((0, 4.95, 0), 0.28)]], 0.035, 3, 1500)
    for s in (-1, 1):
        at, n = m.surface((s * 0.22, 5.5, -4), front)
        m.blob(at - n * 0.03, (0.115, 0.135, 0.08), "eye", 2)
        m.blob(at + Vector((s * -0.012, -0.005, -0.045)), (0.088, 0.1, 0.034), "iris", 2)
        m.blob(at + Vector((s * -0.014, -0.005, -0.066)), (0.05, 0.06, 0.024), "black", 2)
        m.blob(at + Vector((-0.03, 0.04, -0.09)), (0.022, 0.022, 0.01), "eye", 2)
        brow = [m.surface((s * x, y, -4), front)[0] + Vector((0, 0, -0.03)) for x, y in ((0.09, 5.68), (0.22, 5.735), (0.37, 5.68))]
        m.tube(brow, [0.04, 0.055, 0.03], "hair", 6)
        stache = [m.surface((s * x, y, -4), front)[0] + Vector((0, 0, -0.05)) for x, y in ((0.0, 5.17), (0.14, 5.15), (0.28, 5.08), (0.38, 5.07))]
        m.tube(stache, [0.085, 0.1, 0.07, 0.02], "hair", 7)
        m.fuse("hair", [((s * 0.5, 5.52, 0.12), (0.1, 0.24, 0.24))], [], 0.04, 3, 160)
    m.fuse("hair", [((0, 5.4, 0.3), (0.5, 0.36, 0.3))], [], 0.05, 3, 300)
    smile = [m.surface((x, 4.985 - 0.05 * math.cos(x * 9), -4), front)[0] + Vector((0, 0, -0.004)) for x in (-0.15, -0.08, 0, 0.08, 0.15)]
    m.tube(smile, [0.012, 0.02, 0.024, 0.02, 0.012], "leather", 5)
    # Руки: правая машет, левая на поясе.
    up = [((-1.58, 4.3, -0.16), 0.2), ((-1.66, 4.95, -0.26), 0.155)]
    fingers = [[((-1.68 + 0.095 * k, 5.28, -0.3), 0.075), ((-1.7 + 0.15 * k, 5.66 - 0.035 * abs(k), -0.33), 0.062)] for k in (-1.4, -0.45, 0.5, 1.4)]
    m.fuse("skin", [((-1.67, 5.16, -0.28), (0.21, 0.23, 0.12))], [up, *fingers, [((-1.52, 5.1, -0.3), 0.08), ((-1.32, 5.34, -0.36), 0.065)]], 0.032, 3, 600)
    m.fuse("skin", [((0.98, 2.98, -0.28), (0.13, 0.22, 0.2))],
           [[((1.42, 3.55, 0.16), 0.2), ((1.12, 3.05, -0.16), 0.15)], [((0.94, 2.95, -0.42), 0.075), ((0.72, 2.84, -0.62), 0.06)],
            [((0.96, 2.86, -0.38), 0.075), ((0.76, 2.72, -0.6), 0.06)], [((1.02, 3.1, -0.3), 0.07), ((0.98, 3.28, -0.46), 0.06)]], 0.032, 3, 500)
    m.tube([Vector((1.4, 3.62, 0.17)), Vector((1.3, 3.44, 0.1))], [0.34, 0.33], "plaid", 12)
    m.tube([Vector((-1.57, 4.24, -0.15)), Vector((-1.6, 4.46, -0.19))], [0.32, 0.31], "plaid", 12)
    # Панама с блёснами.
    tilt = 0.03
    m.lathe((0, 0.14, tilt), [(0.55, 5.78), (0.93, 5.64), (0.98, 5.64), (0.97, 5.69), (0.7, 5.84), (0.6, 5.88), (0.6, 6.0), (0.56, 6.32), (0.48, 6.46), (0.2, 6.52)], "khaki", 22)
    m.lathe((0, 6.01, tilt), [(0.615, 0), (0.62, 0.03), (0.605, 0.14), (0.59, 0.15)], "leather", 22)
    for a, c in ((-0.5, "red"), (0.1, "yellow"), (0.6, "green")):
        p = Vector((math.sin(a) * 0.64, 6.07, -math.cos(a) * 0.64 + tilt))
        out = Vector((math.sin(a), 0, -math.cos(a)))
        m.blob(p, (0.06, 0.13, 0.06), c, 2)
        m.tube([p - Vector((0, 0.1, 0)), p - Vector((0, 0.2, 0)) + out * 0.03, p - Vector((0.05, 0.17, 0)) + out * 0.05], 0.014, "steel", 4)
    # Удочки и рюкзак за спиной.
    m.fuse("leather", [((0, 3.6, 0.72), (0.52, 0.62, 0.26))], [], 0.05, 3, 350)
    rod(m, (-0.5, 2.3, 0.98), (0.9, 7.6, 0.9), "red", 0.055)
    rod(m, (-0.2, 2.2, 1.06), (1.35, 7.2, 0.98), "blue", 0.055)
    m.finish(view=(-0.35, 0.12, -1.2))


ALL = [pier_arch, rod_barrel, kiosk, merchant]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
