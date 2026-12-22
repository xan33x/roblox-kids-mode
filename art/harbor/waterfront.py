"""Вход на причал: арка, бочка с удочками, киоск снастей, торговец.

Размеры и места деталей — как в src/server/Game/Waterfront.luau: надписи, меню магазина и рамка
для фото остаются там. Запуск: python art/harbor/waterfront.py [имя …]
"""

import math
import sys

from harborkit import Matrix, Model, Vector

TAU = math.tau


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


def rod(m, base, tip, color, thick=0.07):
    """Удочка: пробковая ручка, катушка, цветной бланк с кольцами."""
    a, b = Vector(base), Vector(tip)
    d = (b - a).normalized()
    side = d.cross(Vector((0.3, 0.1, 1))).normalized()
    m.tube([a, a + d * 1.1], [thick * 1.7, thick * 1.5], "leather", 7)
    m.tube([a + d * 1.05, b], [thick, thick * 0.35], color, 6)
    c = a + d * 1.35 + side * 0.24
    m.tube([c - d * 0.14, c + d * 0.14], [0.2, 0.2], "steel", 9)
    m.tube([c, c + side * 0.2, c + side * 0.2 + d * 0.16], 0.035, "iron", 5)
    for t in (0.5, 0.72, 0.9):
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


def kiosk():
    """Киоск 10×8×7, низ y = 0, центр пола в нуле, прилавок смотрит в −Z."""
    m = Model("harbor", "kiosk", 1024, seed=53, bevel=0.05)
    r = m.rng
    W, D, H = 10, 7, 8
    for i in range(7):
        m.box((0, 0.27, -3 + i), (W, 0.5, 0.95), "wood_dark", chamfer=0.04)
    for i in range(10):  # стены из вертикальных досок
        x = -4.5 + i
        m.box((x, H / 2, D / 2 - 0.2), (0.96, H, 0.3), "oak")
    for s in (-1, 1):
        for i in range(7):
            m.box((s * (W / 2 - 0.2), H / 2, -3 + i), (0.3, H, 0.96), "oak")
        for z in (-D / 2, D / 2):
            m.box((s * (W / 2 - 0.2), H / 2, z), (0.72, H, 0.72), "wood_red", chamfer=0.08)
            m.box((s * (W / 2 - 0.2), 0.3, z), (0.95, 0.6, 0.95), "stone", chamfer=0.08)
    front = -D / 2 + 1
    for i in range(9):  # прилавок
        m.box((-4 + i, 1.95, front - 0.45), (0.95, 3.1, 0.22), "oak")
    for y in (0.75, 3.1):
        m.box((0, y, front - 0.6), (9, 0.35, 0.16), "wood_red", chamfer=0.04)
    for i in range(3):
        m.box((0, 3.62, front - 0.6 + i * 0.6), (9.6, 0.26, 0.56), "wood_red", chamfer=0.05)
    # Навес волной: полосы с круглыми фестонами.
    stripes, width = 10, W + 0.8
    for i in range(stripes):
        x0, w = -width / 2 + i * width / stripes, width / stripes
        grid = []
        for y, z in ((8.05, -3.3), (7.75, -4.1), (7.35, -5.0), (6.85, -5.95)):
            grid.append([(x0 + w * c / 6, y - 0.05 * math.sin(c / 6 * math.pi), z) for c in range(7)])
        for k in (0.5, 1.0):
            grid.append([(x0 + w * c / 6, 6.85 - (0.3 + 0.45 * math.sin(c / 6 * math.pi)) * k, -5.98) for c in range(7)])
        m.sheet(grid, "cloth_red" if i % 2 == 0 else "cloth_white")
    for s in (-1, 1):
        m.tube([(s * 5.1, 5.9, -3.6), (s * 5.1, 6.85, -5.85)], 0.07, "iron", 6)
    m.tube([(-5.4, 6.86, -5.92), (5.4, 6.86, -5.92)], 0.06, "iron", 6)
    # Крыша из дранки, скат назад.
    slope = Matrix.Rotation(0.13, 3, "X")
    for row in range(5):
        for c in range(9):
            z, x = -1.6 + row * 1.25, -5.0 + c * 1.25 + (0.3 if row % 2 else 0)
            m.box((x, 8.95 - row * 0.16 + r.uniform(-0.02, 0.02), z), (1.2, 0.14, 1.65), "wood_dark", slope @ Matrix.Rotation(r.uniform(-0.03, 0.03), 3, "Y"))
    m.box((0, 8.3, 0), (W + 0.4, 0.5, D + 0.3), "oak")
    # Щит вывески: надпись лежит на плоскости z = −2.7.
    y0, z0 = H + 2.2, -D / 2 + 1
    for i in range(3):
        m.box((0, y0 - 0.87 + i * 0.87, z0), (9, 0.84, 0.3), "wood_white", chamfer=0.04)
    for y in (y0 - 1.5, y0 + 1.5):
        m.box((0, y, z0), (9.7, 0.34, 0.56), "wood_red", chamfer=0.06)
    for s in (-1, 1):
        m.box((s * 4.7, y0, z0), (0.36, 3.2, 0.56), "wood_red", chamfer=0.06)
        m.box((s * 3.6, y0 - 0.9, z0 + 0.7), (0.3, 2.6, 0.3), "wood_dark", Matrix.Rotation(0.5, 3, "X"))
        lantern(m, (s * 3.7, 7.2, -4.3))
    # Задняя стена: удочки, полка с деталями удочки, трофей.
    wall = D / 2 - 0.5
    for i, color in enumerate(("red", "blue", "yellow", "green", "purple")):
        rod(m, (-4.1 + i * 0.55, 0.8, wall - 0.15), (-4.1 + i * 0.55, 7.4, wall - 0.12), color, 0.06)
    m.box((-3.0, 5.4, wall), (3.0, 0.22, 0.24), "wood_dark")
    for y in (3.2, 1.4):
        m.box((1.9, y, wall - 0.3), (4.4, 0.2, 0.9), "wood_dark", chamfer=0.03)
        for x in (0.1, 3.7):
            m.box((x, y - 0.3, wall - 0.1), (0.18, 0.5, 0.5), "iron")
    m.tube(ring((0.4, 3.75, wall - 0.3), 0.3, 12, "xy"), 0.08, "blue", 6, closed=True)  # прицел
    m.tube([(0.4, 3.45, wall - 0.3), (0.4, 4.05, wall - 0.3)], 0.025, "red", 4)
    m.tube([(0.1, 3.75, wall - 0.3), (0.7, 3.75, wall - 0.3)], 0.025, "red", 4)
    m.lathe((1.35, 3.3, wall - 0.3), [(0.34, 0), (0.34, 0.1), (0.24, 0.12), (0.24, 0.6), (0.34, 0.62), (0.34, 0.72)], "yellow", 12)  # леска
    m.tube([(2.3, 3.32, wall - 0.3), (2.3, 4.2, wall - 0.3)], [0.16, 0.12], "leather", 8)  # рукоять
    m.tube([(3.25, 3.68, wall - 0.55), (3.25, 3.68, wall - 0.1)], [0.34, 0.34], "purple", 12)  # катушка
    m.tube([(3.25, 3.68, wall - 0.6), (3.6, 3.68, wall - 0.62), (3.6, 3.68, wall - 0.8)], 0.05, "steel", 6)
    for i in range(5):  # банки с наживкой
        m.lathe((0.3 + i * 0.8, 1.5, wall - 0.35), [(0.26, 0), (0.28, 0.1), (0.28, 0.55), (0.2, 0.62), (0.22, 0.66), (0.22, 0.8)], ("green", "red", "white", "blue", "yellow")[i], 9)
    m.box((1.45, 5.6, wall), (2.5, 1.5, 0.18), "wood_dark", chamfer=0.07)
    bz = wall - 0.32
    m.fuse("bass", [((1.7, 5.6, bz), (0.85, 0.36, 0.2)), ((2.2, 5.6, bz), (0.42, 0.32, 0.2)), ((1.6, 5.98, bz), (0.42, 0.18, 0.05)), ((1.5, 5.28, bz), (0.2, 0.18, 0.05))],
           [[((1.0, 5.6, bz), 0.12), ((0.7, 5.62, bz), 0.1)], [((0.72, 5.6, bz), 0.09), ((0.5, 5.95, bz), 0.06)], [((0.72, 5.6, bz), 0.09), ((0.5, 5.28, bz), 0.06)]], 0.035, 3, 700)
    m.blob((2.32, 5.68, bz - 0.18), (0.07, 0.07, 0.04), "black", 2)
    # Мелочи на прилавке и рядом.
    for x, c in ((-3.6, "red"), (-3.0, "white")):
        m.lathe((x, 3.75, front - 0.1), [(0.2, 0), (0.24, 0.2), (0.2, 0.42), (0.06, 0.5)], c, 9)
    m.box((3.2, 4.05, front), (1.3, 0.6, 0.8), "green", Matrix.Rotation(0.2, 3, "Y"), chamfer=0.06)
    m.tube([(2.9, 4.35, front), (2.95, 4.6, front), (3.45, 4.6, front), (3.5, 4.35, front)], 0.04, "steel", 5)
    for k in range(3):
        m.tube(ring((5.75, 0.14 + k * 0.22, -1.8), 0.75 - k * 0.06, 16), 0.12, "rope", 6, closed=True)
    m.box((-5.9, 0.75, -1.6), (1.4, 1.4, 1.4), "wood_dark", Matrix.Rotation(0.25, 3, "Y"), chamfer=0.08)
    for s in (-1, 1):
        for y in (0.2, 1.3):
            m.box(Vector((-5.9, y, -1.6)), (1.5, 0.22, 1.5), "oak", Matrix.Rotation(0.25, 3, "Y"), chamfer=0.04)
    for i in range(7):  # поплавки под навесом
        x = -3 + i
        m.tube([(x, 7.55, -4.45), (x, 6.75 - 0.2 * (i % 2), -4.45)], 0.015, "steel", 4)
        m.lathe((x, 6.4 - 0.2 * (i % 2), -4.45), [(0.03, 0), (0.15, 0.14), (0.16, 0.2)], "white", 8)
        m.lathe((x, 6.6 - 0.2 * (i % 2), -4.45), [(0.16, 0), (0.12, 0.12), (0.03, 0.2)], "red", 8)
    m.finish(view=(0.45, 0.22, -1.2))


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
