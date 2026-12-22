"""Дальнее море: корабли, платформа, самолёты. Стоят в 160–900 студах от пирса, поэтому
крупные формы и мало треугольников, а мелочь — в текстуре.

Размеры — как у набросков в src/server/Game/SeaProps.luau; у плавающих вода y = 0, нос в −Z,
у летающих нулевая точка в середине корпуса. Запуск: python art/harbor/ships.py [имя …]
"""

import math
import sys

from harborkit import Matrix, Model, Vector

TAU = math.tau


def hull(m, length, width, bottom, deck, mat, sheer=0.6, stern=0.8, flare=0.25, n=11, bow=0.42, z0=0.0, split=None):
    """Корпус судна: нос в −Z острый, корма почти плоская. split = (высота, материал) — низ другого цвета."""
    rows = []
    for i in range(n):
        t = i / (n - 1)
        z = z0 - length / 2 + length * t
        w = min(1.0, (t / bow) ** 0.62) if t < bow else 1 - (1 - stern) * ((t - bow) / (1 - bow)) ** 3
        w = max(w, 0.02) * width / 2
        top = deck + sheer * max(0, 1 - t / 0.5) ** 2 + sheer * 0.4 * max(0, (t - 0.7) / 0.3) ** 2
        rake = length * 0.06 * (1 - t) ** 3
        mid = split[0] if split else (bottom + deck) / 2
        k = (mid - bottom) / (deck - bottom)
        rows.append([Vector((0, bottom, z + rake * 1.6)), Vector((w * (1 - flare) * 0.8, bottom + 0.05 * (deck - bottom), z + rake * 1.4)),
                     Vector((w * (1 - flare * (1 - k)), mid, z + rake)), Vector((w, top, z))])
    for a, b, material in ((0, 2, split[1] if split else mat), (2, 3, mat)):
        verts, faces = [], []
        cols = b - a + 1
        for s in (1, -1):
            base = len(verts)
            for r in rows:
                verts += [Vector((p.x * s, p.y, p.z)) for p in r[a:b + 1]]
            for i in range(n - 1):
                for c in range(cols - 1):
                    q = (base + i * cols + c, base + i * cols + c + 1, base + (i + 1) * cols + c + 1, base + (i + 1) * cols + c)
                    faces.append(q if s > 0 else tuple(reversed(q)))
        # корма
        base = len(verts)
        last = rows[-1][a:b + 1]
        verts += [Vector((p.x * s, p.y, p.z)) for s in (1, -1) for p in last]
        for c in range(cols - 1):
            faces.append((base + c, base + c + 1, base + cols + c + 1, base + cols + c))
        m.add(verts, faces, material, [tuple(v) for v in verts], 0)
    return [r[3] for r in rows]


def deck_plate(m, edge, mat, drop=0.15):
    """Палуба по верхней кромке корпуса."""
    verts, faces = [], []
    for p in edge:
        verts += [Vector((p.x * 0.97, p.y - drop, p.z)), Vector((-p.x * 0.97, p.y - drop, p.z))]
    for i in range(len(edge) - 1):
        faces.append((i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2))
    m.add(verts, faces, mat, [Vector((v.z, v.x, 0)) for v in verts], 0)


def windows(m, x, y, z0, z1, count, size, mat="glass"):
    for s in (-1, 1):
        for i in range(count):
            m.box((s * x, y, z0 + (z1 - z0) * (i + 0.5) / count), (0.08, size[0], size[1]), mat)


def rail(m, edge, height, mat, r=0.06, step=1):
    for s in (-1, 1):
        pts = [Vector((p.x * s * 0.97, p.y + height, p.z)) for p in edge]
        m.tube(pts, r, mat, 4)
        for p in pts[::step]:
            m.tube([p - Vector((0, height, 0)), p], r * 0.8, mat, 4, caps=False)


def yacht():
    """Яхта 8×32, три палубы."""
    m = Model("sea", "yacht", 512, seed=81, bevel=0.08)
    edge = hull(m, 32, 8, -1.6, 2.4, "v_white", 1.3, 0.85, split=(0.35, "v_navy"))
    deck_plate(m, edge, "oak")
    rail(m, edge[:9], 0.9, "steel", 0.06, 2)
    for y, w, l, z in ((3.7, 6.2, 14, 2.6), (6.0, 4.9, 9, 3.4)):
        m.box((0, y, z), (w, 2.5, l), "v_white", chamfer=0.5)
        m.box((0, y + 0.3, z), (w + 0.08, 1.0, l * 0.82), "glass", chamfer=0.1)
        m.box((0, y + 0.3, z - l / 2 + 0.05), (w * 0.72, 1.1, 0.2), "glass", Matrix.Rotation(0.3, 3, "X"))
    m.box((0, 7.5, 4.2), (5.4, 0.25, 7.4), "v_white", chamfer=0.1)
    m.tube([(-2.2, 7.6, 6.6), (-1.6, 9.4, 5.6), (1.6, 9.4, 5.6), (2.2, 7.6, 6.6)], 0.2, "v_white", 6)
    m.blob((0, 9.9, 5.6), (0.55, 0.5, 0.55), "v_white", 2)
    m.tube([(0, 9.4, 5.6), (0, 11.8, 6.0)], 0.05, "steel", 4)
    for x in (-1.6, 1.6):
        m.box((x, 2.55, -5.5), (1.3, 0.35, 3.4), "v_teal", chamfer=0.12)
    m.finish(view=(1, 0.35, -0.9), angle=35)


def container_ship():
    """Контейнеровоз 22×124."""
    m = Model("sea", "container_ship", 1024, seed=82, bevel=0.15)
    r = m.rng
    edge = hull(m, 124, 22, -4, 5.2, "navy", 3.4, 0.92, 0.12, 13, 0.24, split=(0.6, "red"))
    deck_plate(m, edge, "iron", 0.3)
    colors = ("red", "blue", "orange_metal", "green", "yellow", "white")
    for row in range(7):
        for col in range(-1, 2):
            for h in range(r.randint(1, 3)):
                m.box((col * 6.7, 7.0 + h * 3.75, -40 + row * 13), (6.3, 3.6, 12.2), r.choice(colors))
    m.box((0, 13, 49), (18, 16, 10), "v_white", chamfer=0.4)
    for y in (9, 12.5, 16):
        m.box((0, y, 49), (18.1, 1.1, 9), "glass")
    m.box((0, 19.2, 43.9), (20, 2.2, 0.4), "glass")
    m.box((0, 21.4, 48), (22, 0.7, 9), "v_white", chamfer=0.15)
    m.lathe((0, 21.5, 52), [(2.2, 0), (2.0, 5.5)], "red", 12)
    m.lathe((0, 25, 52), [(2.12, 0), (2.08, 1.2)], "white", 12)
    m.tube([(0, 21.5, 45), (0, 29, 45)], 0.25, "white", 6)
    m.box((0, 27, 45), (5, 0.4, 0.5), "white")
    m.finish(view=(1, 0.4, -0.8), angle=35)


def pirate_ship():
    """Старинный парусник 12×46 с надутыми парусами и флагом со скрещёнными удочками."""
    m = Model("sea", "pirate_ship", 1024, seed=83, bevel=0.1)
    edge = hull(m, 42, 12.5, -2.6, 5, "wood_dark", 2.2, 0.8, 0.28, 13)
    deck_plate(m, edge, "wood", 0.9)
    for s in (-1, 1):
        for off, mat, w in ((0.1, "brass", 0.22), (-1.5, "wood", 0.3), (-2.9, "wood", 0.24)):
            m.tube([Vector((p.x * s * (1 + off * 0.02) + s * 0.05, p.y + off, p.z)) for p in edge], w, mat, 5)
        for z in (-7, -1, 5, 11):
            m.box((s * 6.05, 2.6, z), (0.3, 1.5, 1.5), "red", chamfer=0.1)
            m.tube([(s * 5.4, 2.6, z), (s * 7.5, 2.7, z)], [0.42, 0.34], "iron", 8)
    m.box((0, 6.4, 15.6), (10.2, 3.6, 9.5), "wood_dark", chamfer=0.3)
    m.box((0, 8.3, 15.6), (10.8, 0.35, 10), "wood", chamfer=0.08)
    for x in (-3, 0, 3):
        m.box((x, 6.3, 20.4), (1.8, 1.7, 0.2), "lamp")
        m.box((x, 6.3, 20.48), (0.15, 1.9, 0.12), "brass")
    for x in (-4.6, 4.6):
        m.blob((x, 9.6, 20.2), (0.55, 0.75, 0.55), "lamp", 2)
    m.tube([(0, 6.2, -18), (0, 10.5, -28)], [0.5, 0.25], "wood", 7)
    for z, top, sails in ((-8, 32, ((9.5, 8.2, 15), (18.5, 7, 12.5), (26, 4.6, 9))), (5.5, 28, ((9.5, 7.4, 13.5), (17.8, 6, 11)))):
        m.tube([(0, 3.5, z), (0, top, z)], [0.65, 0.35], "wood", 8)
        for y, h, w in sails:
            for yy, ww in ((y, w), (y + h, w * 0.88)):
                m.tube([(-ww / 2 - 0.6, yy, z - 0.7), (ww / 2 + 0.6, yy, z - 0.7)], 0.2, "wood", 6)
            grid = []
            for i in range(5):
                t = i / 4
                ww = w * (0.88 + 0.12 * t)
                grid.append([((c / 8 - 0.5) * ww, y + h * (1 - t), z - 0.8 - 2.0 * math.sin(t * math.pi) * (1 - (2 * c / 8 - 1) ** 2 * 0.55)) for c in range(9)])
            m.sheet(grid, "cloth_white")
        m.lathe((0, top - 3.2, z), [(0.9, 0), (1.25, 0.2), (1.35, 1.3)], "wood_dark", 10)
    for s in (-1, 1):
        for z, top in ((-8, 27), (5.5, 23)):
            for dz in (-2.5, 0, 2.5):
                m.tube([(s * 6.1, 5.4, z + dz), (0, top, z)], 0.06, "rope", 4, caps=False)
    flag = [[(0.1 + 4.4 * c / 6, 32.6 - 2.9 * k, -8 + 0.35 * math.sin(c * 1.1)) for c in range(7)] for k in (0, 0.5, 1)]
    m.sheet(flag, "black")
    for s in (-1, 1):  # эмблема: скрещённые удочки
        for dz in (-0.45, 0.45):
            m.tube([(2.2 - s * 1.1, 30.2, -8 + dz), (2.2 + s * 1.1, 32.2, -8 + dz)], 0.09, "v_white", 4)
    m.tube([(0, 28, -8), (0, 33, -8)], 0.14, "wood", 5)
    m.finish(view=(1, 0.25, -0.9), angle=40)


def person(m, at, shirt, hat):
    x, y, z = at
    m.fuse(shirt, [((x, y + 0.75, z), (0.5, 0.65, 0.36))], [[((x + s * 0.45, y + 1.2, z), 0.2), ((x + s * 0.72, y + 0.72, z - 0.8), 0.15), ((x + s * 0.8, y + 0.52, z - 1.6), 0.13)] for s in (-1, 1)] + [[((x, y + 1.2, z), 0.24), ((x, y + 1.5, z), 0.2)]], 0.08, 3, 320)
    m.blob((x, y + 1.82, z - 0.05), (0.42, 0.46, 0.42), "skin", 2)
    m.lathe((x, y + 1.98, z), [(0.46, 0), (0.44, 0.2), (0.2, 0.36)], hat, 9)
    for s in (-1, 1):
        m.blob((x + s * 0.15, y + 1.87, z - 0.44), (0.06, 0.08, 0.04), "black", 1)


def jet_ski():
    """Гидроцикл с ездоком в жилете."""
    m = Model("sea", "jet_ski", 512, seed=84, bevel=0.04)
    edge = hull(m, 6.2, 2.5, -0.5, 0.75, "v_red", 0.55, 0.85, split=(0.2, "v_white"))
    deck_plate(m, edge, "v_white", 0.05)
    m.fuse("v_red", [((0, 0.8, -0.9), (0.85, 0.55, 1.7)), ((0, 1.05, -1.3), (0.55, 0.6, 0.8))], [], 0.08, 3, 350)
    m.fuse("black", [((0, 1.15, 0.9), (0.45, 0.42, 1.5))], [], 0.08, 3, 200)
    m.tube([(-0.95, 1.95, -1.2), (0, 1.75, -1.35), (0.95, 1.95, -1.2)], 0.1, "black", 6)
    for s in (-1, 1):
        m.box((s * 1.0, 0.72, 0.4), (0.3, 0.12, 4.0), "v_yellow", chamfer=0.04)
        m.tube([(s * 0.35, 1.6, 0.5), (s * 0.68, 1.25, -0.25), (s * 0.7, 0.75, 0.1)], [0.24, 0.2, 0.17], "navy", 7)
    person(m, (0, 1.45, 0.5), "v_orange", "v_blue")
    m.finish(view=(1, 0.5, -1))


def life_raft():
    """Спасательный плот с тентом и припасами, радиус 3.8."""
    m = Model("sea", "life_raft", 512, seed=85, bevel=0.03)
    ring = [Vector((math.cos(k / 24 * TAU), 0, math.sin(k / 24 * TAU))) for k in range(24)]
    for y, mat in ((0.2, "v_orange"), (1.05, "v_yellow")):
        m.tube([p * 3 + Vector((0, y, 0)) for p in ring], 0.72, mat, 10, closed=True)
    m.lathe((0, -0.15, 0), [(2.9, 0), (2.9, 0.25)], "v_yellow", 20)
    m.tube([p * 3.72 + Vector((0, 0.65, 0)) for p in ring], 0.06, "rope", 5, closed=True)
    for z in (-0.4, 2.2):
        m.tube([(math.cos(a) * 2.7, 1.2 + math.sin(a) * 2.9, z) for a in [i / 10 * math.pi for i in range(11)]], 0.13, "v_yellow", 6)
    grid = [[(math.cos(a) * 2.75, 1.25 + math.sin(a) * 2.95, z) for a in [i / 12 * math.pi for i in range(13)]] for z in (-0.4, 0.9, 2.2)]
    m.sheet(grid, "v_orange")
    m.box((-1.1, 0.75, -1.2), (1.3, 1.2, 1.3), "wood", Matrix.Rotation(0.3, 3, "Y"), chamfer=0.05)
    m.lathe((1.1, 0.15, -1.1), [(0.5, 0), (0.58, 0.7), (0.5, 1.4)], "blue", 12)
    m.box((0.2, 0.5, 0.5), (1.4, 0.8, 0.9), "leather", Matrix.Rotation(-0.4, 3, "Y"), chamfer=0.1)
    m.tube([(0, 4.1, 0.9), (0, 5.4, 0.9)], 0.05, "steel", 4)
    m.sheet([[(0.05 + c * 0.35, 5.35 - k, 0.9 + 0.1 * math.sin(c * 1.5)) for c in range(4)] for k in (0, 0.4, 0.8)], "cloth_red")
    m.finish(view=(0.8, 0.5, -1))


def oil_rig():
    """Нефтяная платформа 38×38, вышка до 58."""
    m = Model("sea", "oil_rig", 1024, seed=86, bevel=0.15)
    for x in (-14, 14):
        for z in (-14, 14):
            m.lathe((x, -10, z), [(2.6, 0), (2.6, 6), (1.7, 8), (1.7, 29)], "yellow", 12)
            m.lathe((x, 0.4, z), [(1.95, 0), (1.95, 1.6)], "red", 12)
    for k in range(4):
        q = Matrix.Rotation(k * math.pi / 2, 3, "Y")
        for a, b in (((-14, 3, 14), (14, 17, 14)), ((14, 3, 14), (-14, 17, 14))):
            m.tube([q @ Vector(a), q @ Vector(b)], 0.45, "yellow", 6)
        m.box(q @ Vector((0, 22.6, 18.4)), (37, 1.3, 0.2), "red", q)
        m.box(q @ Vector((0, 23.6, 18.6)), (37, 0.15, 0.15), "white", q)
    m.box((0, 20, 0), (37, 3.4, 37), "iron", chamfer=0.4)
    m.box((-8, 26, -7), (15, 8.5, 13), "white", chamfer=0.4)
    for y in (24.4, 28):
        m.box((-8, y, -7), (15.15, 1.3, 11.5), "glass")
        m.box((-8, y, -7), (13.5, 1.3, 13.15), "glass")
    for i, c in enumerate(("red", "blue", "green")):
        m.box((-13 + i * 5.2, 23.6, 14), (4.6, 3.6, 7), c)
    m.lathe((-8, 30.2, -7), [(7.4, 0), (7.4, 0.5)], "green", 20)
    m.tube([Vector((-8, 30.75, -7)) + Vector((math.cos(k / 20 * TAU), 0, math.sin(k / 20 * TAU))) * 5.2 for k in range(20)], 0.2, "white", 4, closed=True)
    legs = [(sx, sz) for sx in (-1, 1) for sz in (-1, 1)]
    for sx, sz in legs:
        m.tube([(10 + sx * 4, 21.7, 7 + sz * 4), (10 + sx * 1.2, 54, 7 + sz * 1.2)], [0.5, 0.3], "red", 6)
    levels = 6
    for i in range(levels):
        y0, y1 = 21.7 + 32.3 * i / levels, 21.7 + 32.3 * (i + 1) / levels
        w0, w1 = 4 - 2.8 * i / levels, 4 - 2.8 * (i + 1) / levels
        for k in range(4):
            q = Matrix.Rotation(k * math.pi / 2, 3, "Y")
            c = Vector((10, 0, 7))
            m.tube([c + q @ Vector((-w0, y0, w0)), c + q @ Vector((w1, y1, w1))], 0.2, "white" if i % 2 else "red", 4)
            m.tube([c + q @ Vector((-w1, y1, w1)), c + q @ Vector((w1, y1, w1))], 0.2, "red", 4)
    m.lathe((10, 54, 7), [(1.7, 0), (1.7, 0.8), (0.4, 1.4), (0.3, 3)], "yellow", 8)
    m.tube([(17, 22, -15), (17, 34, -15), (30, 40, -22)], 0.6, "yellow", 6)  # кран
    m.tube([(29.8, 40, -21.9), (29.8, 27, -21.9)], 0.1, "iron", 4)
    m.tube([(-17, 21, 17), (-30, 33, 26)], 0.45, "red", 6)  # факельная стрела
    m.finish(view=(1, 0.3, -1), angle=35)


def aircraft_carrier():
    """Авианосец 44×170 с четырьмя самолётами на палубе."""
    m = Model("sea", "aircraft_carrier", 1024, seed=87, bevel=0.2)
    hull(m, 168, 34, -5, 7.4, "grey_paint", 2.0, 0.9, 0.2, 13, 0.3, split=(-0.6, "red"))
    verts = []
    for y in (7.6, 9.0):
        verts += [Vector((x, y, z)) for x, z in ((-9, -86), (9, -86), (21, -52), (21, 84), (-17, 84), (-24, 40), (-24, -30), (-16, -52))]
    faces = [tuple(range(8, 16)), tuple(reversed(range(8)))] + [(i, i + 8, (i + 1) % 8 + 8, (i + 1) % 8) for i in range(8)]
    m.add(verts, [tuple(reversed(f)) for f in faces], "asphalt", verts, 0, False)
    for i in range(12):
        m.box((-2, 9.03, -76 + i * 13), (0.6, 0.06, 7), "v_white")
    for s in (-1, 1):
        m.box((-2 + s * 9, 9.03, 0), (0.45, 0.06, 150), "v_yellow")
    m.box((15.5, 14, 20), (8, 10, 26), "grey_paint", chamfer=0.6)
    m.box((15.5, 21, 18), (7, 5, 15), "grey_paint", chamfer=0.5)
    for y, w, l in ((16.5, 8.1, 22), (21.8, 7.1, 13)):
        m.box((15.5, y, 19), (w, 1.2, l), "glass")
    m.tube([(15.5, 23, 20), (15.5, 38, 21)], [0.9, 0.35], "grey_paint", 7)
    for y, w in ((28, 9), (32, 6)):
        m.box((15.5, y, 20.4), (w, 0.35, 0.6), "grey_paint")
    m.box((15.5, 25.2, 14), (6, 2.4, 0.6), "iron", Matrix.Rotation(0.5, 3, "Y"))
    m.lathe((15.5, 23.4, 26), [(1.6, 0), (1.5, 3)], "iron", 10)
    for i in range(4):
        fighter(m, Vector((-11 + (i % 2) * 11, 10.6, -52 + i * 24)), 0.25 if i % 2 else -0.15)
    m.finish(view=(1, 0.45, -0.7), angle=35)


def fighter(m, at, yaw):
    q = Matrix.Rotation(yaw, 3, "Y")

    def w(*p):
        return at + q @ Vector(p)

    m.tube([w(0, 0, -8), w(0, 0.1, -5), w(0, 0.2, -1), w(0, 0.1, 5), w(0, 0.1, 6.6)], [0.08, 0.7, 1.1, 1.0, 0.7], "steel_blue", 8)
    m.blob(w(0, 0.95, -3), (0.5, 0.5, 1.4), "glass", 2)
    for s in (-1, 1):
        for pts, y in ((((0.8, -1.5), (6.2, 3.2), (6.2, 4.6), (0.8, 4.4)), 0.1), (((0.6, 4.6), (3, 6.6), (3, 7.4), (0.6, 6.6)), 0.2)):
            top = [w(s * x, y + 0.1, z) for x, z in pts]
            low = [w(s * x, y - 0.1, z) for x, z in pts]
            f = [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)]
            m.add(top + low, f if s > 0 else [tuple(reversed(g)) for g in f], "steel_blue", top + low, 0, False)
        m.box(w(s * 0.9, 1.6, 5.2), (0.18, 2.8, 2.2), "steel_blue", q @ Matrix.Rotation(-s * 0.3, 3, "Z"))


def aerofoil(m, mat, root, tip, chord0, chord1, thick, sweep=0.0, up=(0, 1, 0)):
    """Крыло от root к tip: ромбовидный профиль, хорда вдоль Z."""
    up = Vector(up)
    verts = []
    for p, c, k in ((Vector(root), chord0, 1), (Vector(tip) + Vector((0, 0, sweep)), chord1, 0.45)):
        for z, y in ((-0.5, 0), (-0.15, 0.5), (0.5, 0), (-0.15, -0.5)):
            verts.append(p + Vector((0, 0, z * c)) + up * (y * thick * k))
    m.add(verts, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (0, 3, 2, 1), (4, 5, 6, 7)], mat, verts, 0, False)


def sunken_plane():
    """Торчащие из воды крыло и хвост старого самолёта, в ракушках."""
    m = Model("sea", "sunken_plane", 512, seed=88, bevel=0.06)
    r = m.rng
    aerofoil(m, "old_paint", (0, -4, 0), (5, 11, 1), 7, 3.6, 1.2, 0.8, (1, -0.35, 0))
    m.tube([(-6, -3, 3), (-1, -0.2, 2.5), (5, 1.6, 2), (10, 2.6, 1.6)], [2.0, 2.0, 1.5, 0.5], "old_paint", 12)
    m.box((9.2, 5.6, 2.4), (0.45, 6.5, 3.2), "old_paint", Matrix.Rotation(-0.2, 3, "Z"), chamfer=0.1)
    aerofoil(m, "old_paint", (9, 2.6, 0.8), (9.5, 4.2, -4), 2.6, 1.6, 0.5)
    m.tube([(2.4, 3, -3.4), (2.6, 3.3, 0.2)], [1.05, 1.25], "iron", 10)
    for k in range(3):
        a = k / 3 * TAU + 0.5
        m.box((2.4 + math.cos(a) * 1.7, 3 + math.sin(a) * 1.7, -3.6), (0.5, 3.0, 0.14), "iron", Matrix.Rotation(a - math.pi / 2, 3, "Z"))
    for _ in range(26):
        x = r.uniform(-3, 7)
        m.blob((x, 0.25 + x * 0.22 + r.uniform(0.6, 1.3), 2.4 + r.uniform(-1.4, 1.0)), (r.uniform(0.12, 0.3),) * 3, "barnacle", 1)
    for k in range(4):
        x = 1 + k * 1.6
        m.strip([(x, 1.6 + x * 0.12, 0.9), (x + 0.2, 0.6, 0.3), (x, -0.8, 0.1)], [0.4, 0.55, 0.2], (0, 0.2, -1), "kelp")
    m.finish(view=(0.6, 0.35, -1.2), angle=35)


def helicopter():
    """Спасательный вертолёт длиной 20; несущий винт — отдельная модель helicopter_rotor."""
    m = Model("sea", "helicopter", 512, seed=89, bevel=0.05)
    m.fuse("v_red", [((0, 0, 0), (2.6, 2.4, 4.2)), ((0, 1.4, 1), (1.3, 1.2, 2.6))], [[((0, 0.9, 3), 1.3), ((0, 1.2, 8), 0.7), ((0, 1.6, 13), 0.42)]], 0.28, 3, 700)
    m.fuse("glass", [((0, 0.35, -1.55), (2.35, 1.75, 2.95))], [], 0.25, 3, 300)
    m.box((0, -0.8, 0.4), (5.3, 0.7, 5), "v_white", chamfer=0.2)
    for s in (-1, 1):
        m.tube([(s * 2.2, -3.0, -4.4), (s * 2.2, -3.4, -3.4), (s * 2.2, -3.4, 3.6)], 0.17, "iron", 6)
        for z in (-1.8, 2):
            m.tube([(s * 1.4, -1.7, z), (s * 2.2, -3.4, z)], 0.13, "iron", 5)
    m.box((0, 3.0, 13.2), (0.3, 3.8, 1.8), "v_red", Matrix.Rotation(-0.35, 3, "X"), chamfer=0.1)
    m.box((0, 1.5, 11.6), (4.4, 0.2, 1.2), "v_white", chamfer=0.05)
    for a in (0.4, 0.4 + math.pi / 2):
        m.box((0.45, 4, 13.6), (0.08, 3.6, 0.35), "black", Matrix.Rotation(a, 3, "X"))
    m.tube([(0, 2.2, 0.6), (0, 3.3, 0.6)], [0.5, 0.25], "iron", 8)
    m.finish(view=(1, 0.3, -1), angle=40)


def helicopter_rotor():
    """Винт вертолёта, размах 22, ось в нулевой точке."""
    m = Model("sea", "helicopter_rotor", 256, seed=90, bevel=0.03)
    m.lathe((0, -0.2, 0), [(0.5, 0), (0.55, 0.3), (0.2, 0.55)], "iron", 8)
    for k in range(4):
        q = Matrix.Rotation(k * math.pi / 2, 3, "Y")
        m.box(q @ Vector((5.7, 0, 0)), (10.4, 0.12, 0.8), "black", q)
        m.box(q @ Vector((10.4, 0, 0)), (1.1, 0.14, 0.82), "v_yellow", q)
    m.finish(view=(0.4, 1, -0.7))


def airplane():
    """Пассажирский самолёт, длина 32, размах 36, нос в −Z."""
    m = Model("sea", "airplane", 512, seed=91, bevel=0.06)
    path = [(0, -0.2, -16), (0, -0.1, -15), (0, 0, -12.5), (0, 0, 6), (0, 0.6, 12), (0, 1.3, 16)]
    m.tube(path, [0.25, 1.2, 2.2, 2.25, 1.4, 0.3], "v_white", 14)
    m.box((0, 0.95, -14.1), (2.2, 0.7, 1.3), "glass", Matrix.Rotation(-0.5, 3, "X"), chamfer=0.15)
    for s in (-1, 1):
        aerofoil(m, "v_blue", (s * 1.6, -0.9, -1), (s * 18, 0.7, 3), 7.5, 2.4, 1.1, 2.4)
        aerofoil(m, "v_blue", (s * 0.8, 1.2, 13), (s * 6.5, 1.6, 14), 3.4, 1.6, 0.5, 0.8)
        m.box((s * 18, 1.8, 6.4), (0.25, 2.2, 1.6), "v_yellow", chamfer=0.06)
        m.tube([(s * 6.4, -1.7, -3.6), (s * 6.4, -1.6, 0.6)], [1.05, 0.8], "v_white", 10)
        m.tube([(s * 6.4, -1.7, -3.7), (s * 6.4, -1.7, -3.3)], [0.8, 0.82], "black", 10)
        for i in range(12):
            m.box((s * 2.22, 0.55, -10 + i * 1.4), (0.12, 0.6, 0.5), "glass", chamfer=0.0)
    m.box((0, 4.7, 14.2), (0.45, 6.8, 3.2), "v_blue", Matrix.Rotation(-0.35, 3, "X"), chamfer=0.1)
    m.finish(view=(1, 0.4, -0.8), angle=40)


ALL = [yacht, container_ship, pirate_ship, jet_ski, life_raft, oil_rig, aircraft_carrier, sunken_plane,
       helicopter, helicopter_rotor, airplane]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
