"""Вертолёт, гидросамолёт, дирижабль-рыба и большие суда; яхта, парусник и мелочь — в boats.py.

У плавающих вода y = 0, нос в −Z; у летающих нулевая точка в середине корпуса. Винты — отдельные
модели с осью в нуле, места для них — в src/server/Game/SeaProps.luau. Швы обшивки и заклёпки —
в текстуре (panel), крупные детали — в сетке.
Запуск: blender -b --factory-startup --python art/harbor/ships.py -- имя
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import MATERIALS, Matrix, Model, Vector, cloth, flat, rgb, wood  # noqa: E402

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


def rail(m, edge, height, mat, r=0.06, step=1):
    for s in (-1, 1):
        pts = [Vector((p.x * s * 0.97, p.y + height, p.z)) for p in edge]
        m.tube(pts, r, mat, 4)
        for p in pts[::step]:
            m.tube([p - Vector((0, height, 0)), p], r * 0.8, mat, 4, caps=False)


def corrugated(color, step=0.62):
    """Стенка контейнера: гофр стоячими рёбрами, пыль и ржавчина у низа рёбер."""
    dark = tuple(c * 0.45 for c in color[:3]) + (1,)

    def make(n):
        u = n.math("ADD", n.axis(n.pos, 1), n.axis(n.pos, 0))
        wave = n.math("SINE", n.math("MULTIPLY", u, TAU / step))
        dirt = n.noise(n.scale(n.pos, (1, 1, 0.3)), 0.9, 5)
        c = n.mix(n.math("MULTIPLY", n.step(0.1, -0.7, wave), 0.55), color, dark)
        c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.78, dirt), 0.55), c, rgb(148, 82, 48))
        return c, 0.5, 0.1, wave, 0.12
    return make


for _name, _color in (("red", (222, 54, 48)), ("blue", (40, 122, 214)), ("orange", (244, 128, 36)), ("green", (58, 168, 92)),
                      ("yellow", (250, 196, 44)), ("white", (236, 238, 240)), ("teal", (34, 172, 178))):
    MATERIALS["c_" + _name] = corrugated(rgb(*_color))


def container_ship():
    """Контейнеровоз 22×124: гофрированные контейнеры с рамами, кран, мостик, шлюпки, труба."""
    m = Model("sea", "container_ship", 1024, seed=82, bevel=0.15)
    r = m.rng
    edge = hull(m, 124, 22, -4, 5.2, "navy", 3.4, 0.92, 0.12, 13, 0.24, split=(0.6, "red"))
    deck_plate(m, edge, "iron", 0.3)
    for s in (-1, 1):
        m.tube([(p.x * s, p.y + 0.1, p.z) for p in edge], 0.32, "white", 5)
        m.tube([(p.x * s * 1.003, p.y - 1.6, p.z) for p in edge], 0.2, "white", 4)
    colors = ("c_red", "c_blue", "c_orange", "c_green", "c_yellow", "c_white", "c_teal")
    for row in range(7):
        z = -40 + row * 13
        for col in range(-1, 2):
            for h in range(r.randint(2, 3) if row not in (2, 5) else 1):
                y = 7.0 + h * 3.75
                m.box((col * 6.7, y, z), (6.1, 3.5, 12.0), r.choice(colors))
                for sx in (-1, 1):  # угловые стойки
                    for sz in (-1, 1):
                        m.box((col * 6.7 + sx * 3.0, y, z + sz * 5.95), (0.4, 3.72, 0.4), "iron")
        for sx in (-1, 1):  # направляющие между рядами
            m.box((sx * 10.4, 9.5, z + 6.5), (0.5, 9.5, 0.5), "white")
    for z in (-14.0, 25.0):  # палубные краны
        m.lathe((0, 5, z), [(1.6, 0), (1.3, 9), (1.3, 13)], "yellow", 10)
        m.box((0, 19, z), (3.4, 3, 3.6), "white", chamfer=0.4)
        m.box((0, 19.3, z - 1.85), (2.6, 1.3, 0.2), "g_blue")
        for sx in (-0.7, 0.7):
            m.tube([(sx, 19.5, z - 1.5), (sx, 29, z - 15)], 0.3, "yellow", 5)
        for k in range(5):
            t = (k + 0.5) / 5
            m.tube([(-0.7, 19.5 + 9.5 * t, z - 1.5 - 13.5 * t), (0.7, 19.5 + 9.5 * (t + 0.08), z - 1.5 - 13.5 * (t + 0.08))], 0.16, "yellow", 4)
        m.tube([(0, 20.8, z + 0.5), (0, 23.5, z + 0.8), (0, 29, z - 15)], 0.12, "iron", 4)
        m.tube([(0, 29, z - 15), (0, 19, z - 15)], 0.1, "iron", 4)
        m.box((0, 18.6, z - 15), (0.9, 0.9, 0.9), "red", chamfer=0.15)
    m.box((0, 13, 49), (18, 16, 10), "v_white", chamfer=0.4)  # надстройка
    for y in (8.6, 11.6, 14.6):
        for i in range(7):
            m.box((-7.2 + i * 2.4, y, 43.95), (1.5, 1.2, 0.2), "g_blue")
        for s in (-1, 1):
            for i in range(3):
                m.box((s * 9.05, y, 46 + i * 3), (0.2, 1.2, 1.6), "g_blue")
        m.box((0, y + 1.5, 49), (19.4, 0.25, 11.2), "white")
    m.box((0, 19.2, 48), (23, 2.6, 7.6), "v_white", chamfer=0.4)
    m.box((0, 19.5, 44.15), (22.2, 1.3, 0.3), "g_blue")
    for s in (-1, 1):
        m.box((s * 11.5, 19.5, 47.6), (0.2, 1.3, 5.5), "g_blue")
        m.tube([(s * 10.4, 10.8, 45.5), (s * 10.4, 11.3, 46.6), (s * 10.4, 11.3, 50.4), (s * 10.4, 10.8, 51.5)], [0.3, 1.1, 1.1, 0.3], "v_orange", 8)  # шлюпки
        for z in (46.4, 50.6):
            m.tube([(s * 9.2, 13.4, z), (s * 10.6, 13.6, z), (s * 10.5, 12.3, z)], 0.16, "white", 4)
        m.tube([(s * 9.0, 3.4, -46), (s * 9.4, 1.6, -46.2)], 0.4, "iron", 6)
        m.tube([(s * 9.6, 1.9, -47.6), (s * 9.7, 0.7, -46.2), (s * 9.6, 1.9, -44.8)], [0.12, 0.42, 0.12], "iron", 6)
    m.box((0, 21.0, 48), (22, 0.5, 8), "white", chamfer=0.15)
    m.lathe((0, 20.5, 52), [(2.4, 0), (2.1, 6.5)], "red", 14)
    m.lathe((0, 24, 52), [(2.3, 0), (2.24, 1.3)], "white", 14)
    m.lathe((0, 27, 52), [(2.2, 0), (2.2, 0.5), (1.6, 0.5)], "black", 14)
    m.tube([(0, 21.0, 46), (0, 31, 46)], [0.36, 0.16], "white", 6)
    for y, w in ((26, 5), (28.6, 3.4)):
        m.box((0, y, 46), (w, 0.35, 0.4), "white")
    m.box((0, 24.4, 45.6), (3.2, 0.5, 0.5), "white", Matrix.Rotation(0.4, 3, "Y"))
    for y, mat in ((31.1, "red_lamp"), (26.4, "warm")):
        m.blob((0, y, 45.8), (0.36, 0.36, 0.36), mat, 1)
    m.finish(view=(1, 0.4, -0.8), angle=35)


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
    """Старый самолёт торчит из воды: крыло со шпангоутами в пробоине, гнутый винт, хвост, кораллы, водоросли."""
    m = Model("sea", "sunken_plane", 1024, seed=88, bevel=0.05)
    r = m.rng
    body = [(-7.0, 0, 0.7, 0.7, 0.7), (-6.4, 0, 1.55, 1.6, 1.5), (-3.0, 0.1, 1.85, 2.1, 1.8), (1.0, 0.15, 1.6, 1.75, 1.6), (6.0, 0.5, 0.9, 1.0, 0.95), (9.5, 0.9, 0.35, 0.5, 0.45)]
    tilt = Matrix.Rotation(-0.42, 3, "Z") @ Matrix.Rotation(-0.3, 3, "X") @ Matrix.Rotation(-0.9, 3, "Y")
    base = Vector((0.5, 0.2, 0.5))

    def w(*p):
        return base + tilt @ Vector(p)

    line = spline(body, 15)

    def patch(rows, a0, a1, mat, grow, seg):
        verts, faces = [], []
        for z, y, wd, top, low in rows:
            for k in range(seg + 1):
                a = math.radians(a0 + (a1 - a0) * k / seg)
                c, s = math.cos(a), math.sin(a)
                verts.append(w(c * (wd + grow), y + s * ((top if s > 0 else low) + grow), z))
        n = seg + 1
        for i in range(len(rows) - 1):
            for k in range(seg):
                faces.append((i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1))
        f = faces[len(faces) // 2]
        mid = rows[len(rows) // 2]
        if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(verts[f[0]] - w(0, mid[1], mid[0])) < 0:
            faces = [tuple(reversed(q)) for q in faces]
        m.add(verts, faces, mat, [tuple(v) for v in verts], 0)

    patch(line, 0, 360, "old_skin", 0, 18)
    patch(line[1:12], -14, 10, "old_red", 0.03, 3)
    patch(line[1:12], 194, 170, "old_red", 0.03, 3)
    patch(line[4:8], 25, 155, "g_blue", 0.05, 9)  # фонарь кабины
    for deg in (25, 60, 90, 120, 155):
        a = math.radians(deg)
        m.tube([w(math.cos(a) * (q[2] + 0.1), q[1] + math.sin(a) * (q[3] + 0.1), q[0]) for q in line[4:8]], 0.08, "iron", 5)
    for q in (line[4], line[7]):
        m.tube([w(math.cos(a) * (q[2] + 0.1), q[1] + math.sin(a) * (q[3] + 0.1), q[0]) for a in [math.radians(25 + 13 * i) for i in range(11)]], 0.09, "iron", 5)
    # Нос: капот, цилиндры, гнутые лопасти.
    m.tube([w(math.cos(i / 20 * TAU) * 1.5, math.sin(i / 20 * TAU) * 1.5, -6.5) for i in range(20)], 0.2, "old_red", 7, closed=True)
    m.tube([w(0, 0, -6.8), w(0, 0, -7.6), w(0, 0, -8.2)], [0.55, 0.42, 0.06], "iron", 10)
    for k in range(3):
        a = k / 3 * TAU + 0.5
        d, e = Vector((math.cos(a), math.sin(a), 0)), Vector((0, 0, 1))
        pts = [w(*(d * t - e * (7.3 + (0 if k else -0.35 * max(0, t - 1.2) ** 2)))) for t in (0.3, 1.2, 2.2, 3.0)]
        m.tube(pts, [0.16, 0.3, 0.32, 0.12], "iron", 6)
    # Крылья: одно задрано вверх, обшивка сорвана, видны нервюры; второе ушло в воду.
    for s, length in ((1, 11.0), (-1, 6.0)):
        root, tip = w(s * 1.2, 0.1, -1.6), w(s * length, 0.9, -0.4)
        up = tilt @ Vector((0, 1, 0))
        a, b = root.lerp(tip, 0.42), root.lerp(tip, 0.64)
        blade(m, root, a, 4.4, 3.8, 0.8, "old_skin", 0, up)
        blade(m, tip, b, 2.4, 3.2, 0.5, "old_skin", 0, up)
        fwd = up.cross(tip - root).normalized()
        for o in (-1.0, 0.7):  # лонжероны в пробоине
            m.tube([a + fwd * o, b + fwd * o], 0.12, "iron", 5)
        for i in range(4):
            c = a.lerp(b, (i + 0.5) / 4)
            m.tube([c - fwd * 1.6, c - fwd * 0.4 + up * 0.26, c + fwd * 1.4], [0.05, 0.1, 0.05], "iron", 5)
        c = root.lerp(tip, 0.82)  # опознавательный круг: жёлтый с рыжим
        for rad, h, mat in ((0.95, 0.34, "yellow"), (0.6, 0.37, "old_red")):
            m.tube([c - up * h, c + up * h], rad, mat, 14)
    for s in (-1, 1):  # хвост
        blade(m, w(s * 0.2, 1.0, 8.2), w(s * 3.4, 1.2, 8.6), 2.0, 1.4, 0.3, "old_skin", 0, tilt @ Vector((0, 1, 0)))
    blade(m, w(0, 1.0, 8.2), w(0, 4.4, 9.2), 2.6, 1.6, 0.34, "old_red", 0, tilt @ Vector((1, 0, 0)))
    # Жизнь на обломках: ракушки, кораллы, водоросли, звезда.
    spots = []
    for _ in range(90):
        q = r.choice(line[1:12])
        a = r.uniform(0.1, math.pi - 0.1)
        p = w(math.cos(a) * q[2], q[1] + math.sin(a) * q[3], q[0])
        if -0.8 < p.y < 1.4:
            spots.append((p, (p - w(0, q[1], q[0])).normalized()))
    for i, (p, d) in enumerate(spots[:26]):
        k = r.uniform(0.14, 0.3)
        if i % 5 == 0:
            for j in range(4):
                e = (d + Vector((r.uniform(-0.6, 0.6), r.uniform(0, 0.7), r.uniform(-0.6, 0.6)))).normalized()
                m.tube([p, p + e * k * 2, p + e * k * 3.6], [k * 0.5, k * 0.42, k * 0.5], "coral_pink" if i % 2 else "coral_violet", 6)
        else:
            m.tube([p, p + d * k, p + d * k * 1.5], [k, k * 0.7, k * 0.3], "barnacle", 6)
    for i, (p, d) in enumerate(spots[26:34]):
        m.strip([p + d * 0.05, p + d * 0.5 - Vector((0, 0.3, 0)), p + d * 0.6 - Vector((0, 1.5, 0))], [0.35, 0.5, 0.12], d, "kelp", flat=True)
    m.finish(view=(0.6, 0.45, -1.2), angle=38)


# --- Воздух ---------------------------------------------------------------------------


def panel(color, dark=None, step=1.7, gloss=0.22):
    """Крашеная обшивка: швы листов поперёк корпуса, ряды заклёпок вдоль швов, потёртости."""
    dark = dark or tuple(c * 0.55 for c in color[:3]) + (1,)

    def make(n):
        along = n.math("DIVIDE", n.axis(n.pos, 1), step)
        off = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", along), 0.5))
        seam = n.step(0.026 / step, 0.012 / step, off)
        row = n.math("ABSOLUTE", n.math("SUBTRACT", off, 0.13 / step))
        dots = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", n.axis(n.pos, 2), 3.4)), 0.5))
        rivet = n.math("MULTIPLY", n.step(0.05 / step, 0.03 / step, row), n.step(0.2, 0.12, dots))
        tone = n.noise(n.pos, 0.6, 4)
        c = n.mix(n.math("MULTIPLY", n.step(0.4, 0.75, tone), 0.28), color, dark)
        c = n.mix(n.math("MULTIPLY", seam, 0.7), c, dark)
        c = n.mix(n.math("MULTIPLY", rivet, 0.45), c, rgb(255, 255, 255))
        h = n.math("ADD", n.math("SUBTRACT", 1.0, seam), rivet)
        return c, gloss, 0.05, h, 0.03
    return make


def scales(light, dark, k=0.9):
    """Чешуя дирижабля: крупная, рядами."""
    def make(n):
        cell = n.voronoi(n.scale(n.pos, (1, 0.8, 1)), k)
        c = n.mix(n.step(0.2, 0.7, cell), light, dark)
        c = n.mix(n.math("MULTIPLY", n.step(-4.0, 3.5, n.axis(n.pos, 2)), 0.35), c, dark)
        return c, 0.35, 0.0, n.math("SUBTRACT", 1.0, cell), 0.12
    return make


MATERIALS.update({
    "h_red": panel(rgb(232, 52, 44), rgb(150, 22, 34)),
    "h_white": panel(rgb(252, 250, 244), rgb(190, 200, 214)),
    "h_navy": panel(rgb(38, 62, 122), rgb(18, 30, 66)),
    "h_yellow": panel(rgb(255, 200, 40), rgb(222, 138, 24)),
    "h_teal": panel(rgb(38, 188, 190), rgb(18, 116, 138)),
    "h_orange": panel(rgb(255, 128, 36), rgb(206, 72, 24)),
    "old_skin": lambda n: weathered(n, rgb(150, 172, 176), rgb(92, 116, 122)),
    "old_red": lambda n: weathered(n, rgb(206, 74, 56), rgb(136, 40, 40)),
    "g_blue": lambda n: glassy(n),
    "f_scale": scales(rgb(64, 208, 226), rgb(30, 104, 206)),
    "f_belly": scales(rgb(236, 255, 244), rgb(150, 232, 224)),
    "f_fin": lambda n: fin(n),
    "warm": lambda n: flat(n, rgb(255, 222, 130), 0.25, 0, 0),
    "red_lamp": lambda n: flat(n, rgb(255, 70, 56), 0.2, 0, 0),
    "green_lamp": lambda n: flat(n, rgb(70, 240, 110), 0.2, 0, 0),
    "chrome": lambda n: flat(n, rgb(214, 220, 230), 0.14, 0.7, 0.1),
    "flag_white": lambda n: cloth(n, rgb(255, 252, 244), rgb(222, 226, 236), 16),
    "flag_red": lambda n: cloth(n, rgb(244, 62, 60), rgb(196, 34, 44), 16),
    "flag_teal": lambda n: cloth(n, rgb(36, 196, 210), rgb(20, 140, 170), 16),
    "seat": lambda n: cloth(n, rgb(74, 78, 98), rgb(44, 46, 62), 12),
})


def weathered(n, color, dark):
    """Старая обшивка: швы и заклёпки panel, ржавые потёки, зелень у воды."""
    c, _, _, h, depth = panel(color, dark, 1.3)(n)
    rust = n.step(0.54, 0.68, n.noise(n.scale(n.pos, (1, 1, 0.45)), 0.9, 6, 0.65))
    c = n.mix(n.math("MULTIPLY", rust, 0.85), c, n.mix(n.noise(n.pos, 5, 4), rgb(186, 96, 44), rgb(104, 50, 32)))
    wet = n.math("MULTIPLY", n.step(1.1, -0.2, n.axis(n.pos, 2)), n.step(0.3, 0.6, n.noise(n.pos, 1.3, 5)))
    c = n.mix(n.math("MULTIPLY", wet, 0.7), c, rgb(70, 112, 62))
    return c, 0.62, 0.1, n.math("SUBTRACT", h, n.math("MULTIPLY", rust, 0.6)), depth


def glassy(n):
    """Стекло кабины: небо сверху, тёмная кабина снизу и косые блики."""
    up = n.step(-0.5, 1.0, n.axis(n.normal, 2))
    c = n.mix(up, rgb(18, 50, 92), rgb(116, 206, 246))
    band = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", n.math("ADD", n.axis(n.pos, 1), n.axis(n.pos, 2)), 0.32)), 0.5))
    c = n.mix(n.math("MULTIPLY", n.step(0.1, 0.07, band), 0.55), c, rgb(232, 250, 255))
    return c, 0.06, 0.1, 0.0, 0.0


def fin(n):
    """Плавник: лучи от корня к краю. lp = (доля от корня, вдоль, 0)."""
    ray = n.step(-0.3, 0.9, n.math("SINE", n.math("MULTIPLY", n.axis(n.lp, 1), 30.0)))
    c = n.mix(n.axis(n.lp, 0), rgb(255, 88, 150), rgb(255, 190, 90))
    c = n.mix(n.math("MULTIPLY", ray, 0.4), c, rgb(206, 48, 150))
    return c, 0.4, 0.0, ray, 0.08


def spline(rows, n):
    """Гладкая кривая через строки чисел: n точек."""
    out = []
    for i in range(n):
        f = i / (n - 1) * (len(rows) - 1)
        k = min(int(f), len(rows) - 2)
        t = f - k
        p = [rows[max(k - 1, 0)], rows[k], rows[k + 1], rows[min(k + 2, len(rows) - 1)]]
        out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(*p)))
    return out


def loft(m, rows, mat, rings=14, seg=18, arc=None, grow=0.0, span=None, caps=True, x=0.0, power=2.4):
    """Корпус по сечениям: строка — (z, середина y, полуширина, верх, низ). Сечение — скруглённый
    прямоугольник. arc = (от, до) в градусах — только полоса обшивки, 90 — верх, 0 — правый борт;
    span = (от, до) — доля длины; grow — насколько полоса выступает."""
    line = spline(rows, 41 if span else rings)
    if span:
        a, b = span
        pick = [a + (b - a) * i / (rings - 1) for i in range(rings)]
        line = [tuple(u + (v - u) * (q * 40 - int(q * 40)) for u, v in zip(line[int(q * 40)], line[min(40, int(q * 40) + 1)])) for q in pick]
    count = seg if arc is None else seg + 1
    verts, local, faces = [], [], []
    for z, y, w, top, low in line:
        for k in range(count):
            a = k / seg * TAU if arc is None else math.radians(arc[0] + (arc[1] - arc[0]) * k / seg)
            c, s = math.cos(a), math.sin(a)
            u = math.copysign(abs(c) ** (2 / power), c)
            v = math.copysign(abs(s) ** (2 / power), s)
            verts.append(Vector((x + u * (max(w, 0.01) + grow), y + v * ((top if v > 0 else low) + grow), z)))
            local.append((z, k / seg, 0))
    for i in range(len(line) - 1):
        for k in range(count if arc is None else count - 1):
            q = (k + 1) % count
            faces.append((i * count + k, (i + 1) * count + k, (i + 1) * count + q, i * count + q))
    if caps and arc is None:
        faces += [tuple(range(count)), tuple(reversed(range((len(line) - 1) * count, len(line) * count)))]
    mid = faces[((len(line) - 1) // 2) * (count if arc is None else count - 1) + 1]
    nrm = (verts[mid[1]] - verts[mid[0]]).cross(verts[mid[2]] - verts[mid[1]])
    z, y, w, top, low = line[(len(line) - 1) // 2]
    if nrm.dot(verts[mid[0]] - Vector((x, y, z))) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    m.add(verts, faces, mat, local, 0)


def blade(m, root, tip, chord0, chord1, thick, mat, twist=0.0, axis=(0, 1, 0), tips=None):
    """Лопасть или крыло с закруглённым концом: профиль-капля, хорда поперёк axis."""
    root, tip, up = Vector(root), Vector(tip), Vector(axis).normalized()
    d = (tip - root)
    fwd = up.cross(d).normalized()
    rows = [(0, 1), (0.5, 1), (0.9, 1), (0.975, 0.8), (1, 0.42)]
    verts, local, faces = [], [], []
    shape = [(-0.5, 0), (-0.3, 0.42), (0.05, 0.5), (0.5, 0), (0.05, -0.4), (-0.3, -0.36)]
    for t, k in rows:
        c = (chord0 + (chord1 - chord0) * t) * k
        q = Matrix.Rotation(twist * (1 - t), 3, d)
        for u, v in shape:
            verts.append(root + d * t + q @ (fwd * u * c + up * v * thick * (1 - 0.5 * t) * (0.5 + 0.5 * k)))
            local.append((t, u, v))
    n = len(shape)
    for i in range(len(rows) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    faces += [tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))]
    f = faces[1]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(up) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    if tips:
        split = 2 * n  # последние кольца — цвет конца
        end = [f for f in faces if min(f) >= split]
        body = [f for f in faces if min(f) < split]
        m.add(verts, body, mat, local, 0)
        m.add(verts, end, tips, local, 0)
    else:
        m.add(verts, faces, mat, local, 0)


HELI = [(-5.0, -0.55, 0.35, 0.3, 0.3), (-4.6, -0.4, 1.45, 1.1, 0.95), (-3.4, -0.05, 2.15, 2.0, 1.75), (-1.6, 0.1, 2.45, 2.45, 2.1),
        (0.8, 0.1, 2.45, 2.5, 2.1), (2.8, 0.35, 2.0, 2.15, 1.7), (4.6, 0.95, 1.15, 1.25, 0.95), (6.4, 1.3, 0.78, 0.8, 0.7)]


def helicopter():
    """Спасательный вертолёт длиной 20. Несущий винт — helicopter_rotor в (0, 3.3, 0.6),
    рулевой — helicopter_tail_rotor в (0.62, 4, 13.6)."""
    m = Model("sea", "helicopter", 1024, seed=189, bevel=0.04)
    loft(m, HELI, "h_red", 18, 22)
    loft(m, [(6.2, 1.28, 0.8, 0.82, 0.72), (9.5, 1.55, 0.58, 0.6, 0.55), (13.6, 2.0, 0.4, 0.42, 0.4), (14.3, 2.05, 0.2, 0.2, 0.2)], "h_red", 7, 14)
    # Полосы: белая с синей кромкой вдоль борта, белое брюхо.
    for s in (0, 180):
        a = -14 if s == 0 else 194
        loft(m, HELI, "h_white", 14, 3, (a, a + (20 if s == 0 else -20)), 0.03, (0.3, 0.98))
        a = -20 if s == 0 else 200
        loft(m, HELI, "h_navy", 14, 2, (a, a + (6 if s == 0 else -6)), 0.035, (0.3, 0.98))
    loft(m, HELI, "h_white", 12, 8, (-140, -40), 0.03, (0.06, 0.92))
    # Фонарь кабины: стекло и переплёт.
    loft(m, HELI, "g_blue", 9, 14, (8, 172), 0.05, (0.055, 0.36))
    loft(m, HELI, "g_blue", 5, 5, (-52, 4), 0.05, (0.06, 0.2))
    loft(m, HELI, "g_blue", 5, 5, (184, 232), 0.05, (0.06, 0.2))
    line = spline(HELI, 41)

    def skin(q, deg, out=0.08):
        z, y, w, top, low = [u + (v - u) * (q * 40 - int(q * 40)) for u, v in zip(line[int(q * 40)], line[min(40, int(q * 40) + 1)])]
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        return Vector((math.copysign(abs(c) ** (2 / 2.4), c) * (w + out), y + math.copysign(abs(s) ** (2 / 2.4), s) * ((top if s > 0 else low) + out), z))

    for deg in (8, 50, 90, 130, 172):
        m.tube([skin(0.05 + 0.31 * i / 8, deg) for i in range(9)], 0.075, "h_white", 5)
    for q in (0.2, 0.36):
        m.tube([skin(q, 8 + 164 * i / 16) for i in range(17)], 0.08, "h_white", 5)
    for s in (-1, 1):  # двери со стеклом, ручкой и направляющей
        m.box((s * 2.44, 0.12, 0.35), (0.16, 3.2, 2.5), "h_red", chamfer=0.07)
        m.box((s * 2.53, 0.85, 0.35), (0.1, 1.25, 1.85), "g_blue", chamfer=0.04)
        m.tube([(s * 2.56, 0.2, -0.6), (s * 2.56, 1.5, -0.6), (s * 2.56, 1.5, 1.3), (s * 2.56, 0.2, 1.3)], 0.06, "h_white", 5, closed=True)
        m.box((s * 2.58, -0.35, 1.2), (0.1, 0.12, 0.45), "chrome", chamfer=0.03)
        m.box((s * 2.5, 1.78, 1.0), (0.12, 0.12, 3.6), "chrome")
        m.box((s * 2.4, 0.75, 2.45), (0.1, 0.9, 0.8), "g_blue", Matrix.Rotation(-s * 0.18, 3, "Y"), chamfer=0.04)
        # Лыжи: стойки, подножка, загнутый нос.
        m.tube([(s * 2.35, -2.75, -5.0), (s * 2.35, -3.3, -4.3), (s * 2.35, -3.45, -3.4), (s * 2.35, -3.45, 3.4), (s * 2.35, -3.3, 3.8)], 0.18, "chrome", 8)
        for z in (-1.9, 2.0):
            m.tube([(s * 1.2, -1.7, z), (s * 1.9, -2.3, z), (s * 2.35, -3.4, z)], [0.2, 0.15, 0.14], "h_navy", 7)
            m.lathe((s * 2.35, -3.62, z), [(0.26, 0), (0.26, 0.3)], "iron", 8)
        m.box((s * 2.62, -2.35, 0.1), (0.55, 0.1, 3.2), "iron", chamfer=0.03)
        # Стабилизатор с концевыми шайбами.
        blade(m, (s * 0.3, 1.75, 11.2), (s * 2.7, 1.75, 11.4), 1.6, 1.1, 0.24, "h_white")
        m.box((s * 2.72, 1.9, 11.5), (0.14, 1.7, 1.5), "h_navy", chamfer=0.06)
    # Двигатель: горб, решётки, выхлоп, колонка винта.
    loft(m, [(-1.6, 2.35, 0.5, 0.25, 0.2), (-0.9, 2.45, 1.15, 0.65, 0.3), (1.2, 2.4, 1.3, 0.8, 0.4), (3.2, 2.0, 0.95, 0.75, 0.4), (4.6, 1.7, 0.4, 0.4, 0.3)], "h_navy", 10, 14)
    for s in (-1, 1):
        for i in range(4):
            m.box((s * 1.28, 2.6, 0.1 + i * 0.42), (0.1, 0.5, 0.2), "black", Matrix.Rotation(0.5, 3, "X"))
        m.tube([(s * 0.8, 2.5, 2.7), (s * 1.15, 2.75, 3.5), (s * 1.3, 2.95, 4.1)], [0.36, 0.38, 0.42], "chrome", 10)
        m.tube([(s * 1.3, 2.95, 4.08), (s * 1.31, 2.96, 4.14)], [0.33, 0.33], "black", 10)
    m.lathe((0, 2.9, 0.6), [(0.62, 0), (0.5, 0.18), (0.26, 0.25), (0.24, 0.5)], "chrome", 12)
    # Хвост: киль, бугель, кожух редуктора.
    fin_pts = [(1.8, 12.2), (2.2, 14.7), (5.2, 15.5), (5.4, 14.4), (3.2, 13.0)]
    verts = [Vector((s * 0.17, y, z)) for s in (-1, 1) for y, z in fin_pts]
    faces = [tuple(range(5)), tuple(reversed(range(5, 10)))] + [(i, i + 5, (i + 1) % 5 + 5, (i + 1) % 5) for i in range(5)]
    if (verts[1] - verts[0]).cross(verts[2] - verts[1]).x > 0:
        faces = [tuple(reversed(f)) for f in faces]
    m.add(verts, faces, "h_red", verts, 0, False)
    m.box((0, 4.75, 14.75), (0.38, 0.9, 1.35), "h_white", Matrix.Rotation(-0.35, 3, "X"), chamfer=0.05)
    m.tube([(0, 1.6, 13.0), (0, 0.6, 14.0), (0, 0.4, 14.8)], 0.09, "chrome", 6)
    m.tube([(0.1, 4, 13.6), (0.56, 4, 13.6)], [0.3, 0.22], "h_navy", 9)
    m.blob((0, 5.0, 14.2), (0.2, 0.24, 0.24), "red_lamp", 2)
    # Прожектор под носом, антенна, лебёдка с крюком, круг со спасательным кругом на борту.
    m.tube([(0, -2.2, -3.0), (0, -2.75, -3.1)], 0.14, "iron", 6)
    m.tube([(0, -2.85, -2.7), (0, -2.9, -3.1), (0, -3.0, -3.6)], [0.3, 0.5, 0.55], "h_navy", 12)
    m.tube([(0, -3.0, -3.58), (0, -3.02, -3.68)], [0.48, 0.42], "warm", 12)
    m.tube([(-0.7, 2.4, -2.6), (-0.7, 3.2, -2.3)], 0.04, "iron", 4)
    m.tube([(1.2, 2.9, -0.9), (2.7, 3.05, -0.9)], [0.2, 0.16], "h_yellow", 8)
    m.tube([(2.7, 3.0, -0.9), (2.7, 1.9, -0.9)], 0.035, "rope", 4)
    m.tube([(2.7, 1.9, -0.9), (2.7, 1.65, -0.8), (2.7, 1.55, -0.95), (2.7, 1.68, -1.08)], 0.06, "chrome", 5)
    for s in (-1, 1):
        ring = [Vector((s * (0.72 + 0.03), 1.62 + math.sin(i / 16 * TAU) * 0.46, 7.6 + math.cos(i / 16 * TAU) * 0.46)) for i in range(16)]
        for k in range(4):
            m.tube([ring[(k * 4 + j) % 16] for j in range(5)], 0.12, "v_orange" if k % 2 else "v_white", 6)
    for s, mat in ((-1, "red_lamp"), (1, "green_lamp")):
        m.blob((s * 2.86, 1.8, 11.0), (0.13, 0.13, 0.2), mat, 1)
    m.finish(view=(1, 0.3, -1), angle=42)


def helicopter_rotor():
    """Несущий винт, размах 23, ось Y в нулевой точке."""
    m = Model("sea", "helicopter_rotor", 512, seed=190, bevel=0.02)
    m.lathe((0, -0.45, 0), [(0.3, 0), (0.55, 0.12), (0.62, 0.34), (0.45, 0.62), (0.2, 0.8), (0.05, 0.86)], "chrome", 14)
    m.lathe((0, -0.62, 0), [(0.75, 0), (0.75, 0.08)], "h_red", 14)
    for k in range(4):
        q = Matrix.Rotation(k * TAU / 4, 3, "Y")
        m.box(q @ Vector((0.95, 0, 0)), (1.1, 0.24, 0.42), "h_navy", q, chamfer=0.05)
        m.tube([q @ Vector((0.6, -0.5, 0.25)), q @ Vector((1.35, -0.05, 0.36))], 0.05, "chrome", 5)
        for x in (0.75, 1.2):
            m.bolt(q @ Vector((x, 0.12, 0)), (0, 1, 0), 0.09)
        blade(m, q @ Vector((1.4, 0, 0)), q @ Vector((11.4, 0.12, 0)), 0.95, 0.8, 0.16, "h_navy", 0.12, tips="v_yellow")
        m.box(q @ Vector((8.4, 0.05, 0)), (0.7, 0.15, 0.86), "v_white", q)
    m.finish(view=(0.4, 1, -0.7), angle=42)


def helicopter_tail_rotor():
    """Рулевой винт, радиус 1.9, ось X в нулевой точке."""
    m = Model("sea", "helicopter_tail_rotor", 256, seed=191, bevel=0.02)
    m.tube([(-0.12, 0, 0), (0.12, 0, 0), (0.26, 0, 0)], [0.3, 0.26, 0.08], "chrome", 10)
    for k in range(4):
        a = k / 4 * TAU
        d = Vector((0, math.cos(a), math.sin(a)))
        blade(m, d * 0.2, d * 1.9, 0.44, 0.36, 0.09, "h_navy", 0.3, (1, 0, 0), "v_yellow")
    m.finish(view=(1, 0.3, -0.5), angle=42)


PLANE = [(-7.6, 0.2, 1.42, 1.42, 1.42), (-5.4, 0.2, 1.5, 1.55, 1.5), (-3.4, 0.25, 1.52, 1.75, 1.5), (-0.6, 0.3, 1.5, 1.85, 1.5),
         (2.4, 0.45, 1.2, 1.3, 1.15), (6.0, 0.95, 0.72, 0.72, 0.68), (9.2, 1.4, 0.26, 0.34, 0.3)]


def airplane():
    """Гидросамолёт с верхним крылом: длина 18, размах 23, поплавки. Винт airplane_prop — в (0, 0.2, −8.2)."""
    m = Model("sea", "airplane", 1024, seed=191, bevel=0.04)
    loft(m, PLANE, "h_yellow", 16, 20)
    for s in (0, 180):
        k = 1 if s == 0 else -1
        loft(m, PLANE, "h_red", 14, 3, (s - k * 16, s + k * 6), 0.03, (0.02, 0.97))
        loft(m, PLANE, "h_white", 14, 2, (s + k * 6, s + k * 13), 0.035, (0.02, 0.97))
    # Капот: хромовое кольцо, цилиндры, выхлоп.
    m.tube([Vector((math.cos(i / 24 * TAU) * 1.38, 0.2 + math.sin(i / 24 * TAU) * 1.38, -7.62)) for i in range(24)], 0.17, "h_red", 8, closed=True)
    m.tube([(0, 0.2, -7.4), (0, 0.2, -7.55)], [1.3, 1.3], "black", 20)
    for i in range(7):
        a = i / 7 * TAU + 0.2
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([Vector((0, 0.2, -7.62)) + d * 0.4, Vector((0, 0.2, -7.62)) + d * 1.12], [0.24, 0.2], "chrome", 8)
    m.tube([(0, 0.2, -7.5), (0, 0.2, -8.0)], [0.5, 0.28], "chrome", 10)
    for s in (-1, 1):
        m.tube([(s * 1.1, -0.85, -6.4), (s * 1.42, -1.15, -5.9), (s * 1.48, -1.25, -4.9)], [0.2, 0.2, 0.22], "chrome", 8)
    # Кабина: лобовое стекло, боковые окна, переплёт.
    loft(m, PLANE, "g_blue", 5, 10, (20, 160), 0.06, (0.262, 0.335))
    for s in (-1, 1):
        side = (lambda a, b: (a, b)) if s > 0 else (lambda a, b: (180 - a, 180 - b))
        for a, b in ((0.35, 0.41), (0.425, 0.485), (0.5, 0.56)):
            loft(m, PLANE, "h_white", 4, 4, side(15, 56), 0.05, (a - 0.007, b + 0.007))
            loft(m, PLANE, "g_blue", 4, 4, side(19, 52), 0.08, (a, b))
        loft(m, PLANE, "h_white", 4, 4, side(-52, 12), 0.045, (0.42, 0.49))
        m.box((s * 1.58, -0.35, -0.75), (0.08, 0.1, 0.35), "chrome", chamfer=0.02)
    # Крыло над кабиной: красные концы, закрылки, подкосы.
    m.box((0, 2.35, -1.5), (2.4, 0.7, 3.0), "h_yellow", chamfer=0.2)
    for s in (-1, 1):
        blade(m, (s * 0.6, 2.62, -1.6), (s * 11.4, 2.95, -1.5), 3.2, 2.5, 0.5, "h_yellow")
        blade(m, (s * 8.4, 2.86, -1.52), (s * 11.5, 2.955, -1.5), 2.74, 2.58, 0.44, "h_red")
        blade(m, (s * 7.7, 2.84, -1.53), (s * 8.5, 2.865, -1.52), 2.86, 2.8, 0.46, "h_white")
        m.box((s * 5.0, 2.78, 0.0), (5.4, 0.13, 0.5), "h_white", Matrix.Rotation(s * 0.03, 3, "Z"), chamfer=0.04)
        for z0, z1 in ((-2.3, -2.5), (-0.6, -0.7)):
            m.tube([(s * 1.4, -0.6, z0), (s * 5.8, 2.62, z1)], 0.13, "h_white", 6)
        m.blob((s * 11.45, 2.93, -1.7), (0.16, 0.16, 0.3), "green_lamp" if s > 0 else "red_lamp", 1)
        m.tube([(s * 3.0, 2.72, -3.0), (s * 3.0, 2.72, -3.7)], [0.34, 0.3], "chrome", 9)  # посадочные фары
        m.tube([(s * 3.0, 2.72, -3.68), (s * 3.0, 2.72, -3.76)], [0.26, 0.24], "warm", 9)
        # Хвостовое оперение.
        blade(m, (s * 0.15, 1.6, 8.0), (s * 4.0, 1.75, 8.4), 2.1, 1.4, 0.26, "h_yellow")
        blade(m, (s * 3.0, 1.71, 8.3), (s * 4.05, 1.752, 8.4), 1.72, 1.45, 0.25, "h_red")
        # Поплавок: киль, люки, стойки, растяжки.
        loft(m, [(-6.8, -3.2, 0.1, 0.1, 0.1), (-6.0, -3.4, 0.5, 0.3, 0.55), (-3.8, -3.5, 0.72, 0.38, 0.85), (-0.2, -3.5, 0.72, 0.38, 0.85), (0.4, -3.45, 0.66, 0.36, 0.55), (4.2, -3.3, 0.16, 0.2, 0.25)],
             "h_white", 11, 12, x=s * 2.7)
        loft(m, [(-6.5, -3.3, 0.3, 0.22, 0.3), (-3.8, -3.5, 0.74, 0.4, 0.87), (-0.2, -3.5, 0.74, 0.4, 0.87), (3.6, -3.32, 0.24, 0.24, 0.3)], "h_red", 9, 4, (-200, -160) if s < 0 else (-20, 20), 0.02, x=s * 2.7)
        for z in (-4.4, -0.4):
            m.tube([(s * 1.0, -0.95, z + 0.5), (s * 2.7, -3.1, z)], 0.14, "h_navy", 6)
            m.tube([(s * 1.0, -0.95, z + 0.5), (s * 2.7, -3.1, z + (1.6 if z < -2 else -1.4))], 0.09, "chrome", 5)
        for z in (-5.0, -2.2, 1.4):
            m.lathe((s * 2.7, -3.16, z), [(0.24, 0), (0.24, 0.06), (0.1, 0.1)], "chrome", 9)
    for z in (-4.4, -0.4):
        m.tube([(-2.7, -3.25, z), (2.7, -3.25, z)], 0.1, "chrome", 6)
    # Киль с рулём и звезда на нём.
    blade(m, (0, 1.4, 8.0), (0, 4.6, 8.9), 2.6, 1.5, 0.3, "h_red", 0, (1, 0, 0))
    blade(m, (0, 1.5, 9.45), (0, 4.3, 9.75), 0.9, 0.7, 0.2, "h_white", 0, (1, 0, 0))
    m.blob((0, 4.75, 8.95), (0.12, 0.16, 0.2), "red_lamp", 1)
    m.tube([(0, 2.7, 0.6), (0, 3.7, 0.9)], 0.04, "iron", 4)
    m.tube([(0, 1.15, 9.0), (0, 1.05, 9.9), (0, 0.9, 10.2)], 0.08, "chrome", 5)  # буксирный крюк
    m.finish(view=(1, 0.35, -0.85), angle=42)


def airplane_prop():
    """Трёхлопастный винт радиусом 2.2, ось Z в нулевой точке, кок в −Z."""
    m = Model("sea", "airplane_prop", 256, seed=192, bevel=0.02)
    m.tube([(0, 0, 0.2), (0, 0, -0.1), (0, 0, -0.55), (0, 0, -0.85)], [0.42, 0.42, 0.27, 0.04], "v_red", 12)
    for k in range(3):
        a = k / 3 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(m, d * 0.25, d * 2.25, 0.5, 0.42, 0.13, "h_navy", 0.55, (0, 0, 1), "v_yellow")
    m.finish(view=(0.5, 0.2, -1), angle=42)


def airplane_banner():
    """Флаг за самолётом: 7.4 вдоль Z, начало в нуле, рыба с двух сторон. Без текста."""
    m = Model("sea", "airplane_banner", 512, seed=193, bevel=0.02)

    def at(z, y, off=0.0):
        k = min(1, z / 2.5)
        return Vector((0.26 * k * math.sin(z * 1.5) + off, y + 0.08 * k * math.sin(z * 0.9), z))

    cols = [0.25 + 7.0 * i / 16 for i in range(17)]
    for lo, hi, mat in ((-1.65, -1.25, "flag_red"), (-1.25, 1.25, "flag_white"), (1.25, 1.65, "flag_red")):
        m.sheet([[at(z, y) for z in cols] for y in (hi, (hi + lo) / 2, lo)], mat)
    for z in (0.22, 7.27):
        m.tube([at(z, -1.85), at(z, 0), at(z, 1.85)], 0.09, "chrome", 6)
        for s in (-1, 1):
            m.blob(at(z, s * 1.9), (0.15, 0.15, 0.15), "v_yellow", 1)
    m.tube([at(0.22, 1.75), (0, 0.5, -0.6), (0, 0, -0.95), (0, -0.5, -0.6), at(0.22, -1.75)], 0.045, "rope", 4)
    # Рыба: тело, хвост, плавник, глаз — тонкие накладки по волне флага.
    body = [(1.6 + 3.7 * i / 12, 0.92 * math.sin(i / 12 * math.pi) ** 0.62) for i in range(13)]
    for s in (-1, 1):
        o = s * 0.07
        m.sheet([[at(z, h * k, o) for z, h in body] for k in (1, 0.33, -0.33, -1)], "flag_teal")
        m.sheet([[at(z, y * k, o * 1.05) for z, y in ((5.1, 0.12), (5.6, 0.5), (6.2, 1.0))] for k in (1, 0, -1)], "flag_red")
        m.sheet([[at(3.0 + 0.5 * i, 0.85 + (0.5 * math.sin(i / 3 * math.pi) if k else 0), o * 1.05) for i in range(4)] for k in (1, 0)], "flag_red")
        m.sheet([[at(3.3 + 0.28 * i + 0.1 * k, 0.8 - 0.4 * k, o * 1.4) for i in range(2)] for k in range(5)], "flag_white")
        m.blob(at(2.35, 0.25, o * 1.6), (0.05, 0.24, 0.24), "v_white", 2)
        m.blob(at(2.3, 0.25, o * 2.2), (0.05, 0.12, 0.12), "black", 1)
    m.finish(view=(1, 0.2, -0.35), angle=60)


BLIMP = [(-14.4, 0.2, 0.5, 0.5, 0.5), (-13.6, 0.1, 2.0, 1.8, 1.8), (-11.0, 0, 3.7, 3.8, 3.6), (-6.5, 0, 5.0, 5.5, 5.1), (-1.0, 0, 5.2, 5.8, 5.3),
         (5.0, 0.1, 4.0, 4.6, 4.2), (10.0, 0.3, 2.1, 2.5, 2.3), (13.2, 0.5, 0.8, 1.2, 1.1)]


def ray_fin(m, root, edge, thick, mat="f_fin", bulge=0.0):
    """Плавник: root и edge — ряды точек корня и края, посередине толще; стороны расходятся по нормали."""
    n = len(root)
    root, edge = [Vector(p) for p in root], [Vector(p) for p in edge]
    nrm = (edge[n // 2] - root[n // 2]).cross(root[-1] - root[0]).normalized()
    verts, local, faces = [], [], []
    rows = [(0, 1), (0.5, 0.75), (0.92, 0.45), (1, 0.05)]
    for s in (1, -1):
        for t, k in rows:
            for i in range(n):
                verts.append(root[i].lerp(edge[i], t) + nrm * (s * thick * k * (0.6 + 0.4 * math.sin(i / (n - 1) * math.pi)) + bulge * math.sin(t * math.pi)))
                local.append((t, i / (n - 1), s))
    r = len(rows)
    for side in (0, 1):
        for j in range(r - 1):
            for i in range(n - 1):
                a = side * r * n + j * n + i
                q = (a, a + 1, a + n + 1, a + n)
                faces.append(q if side == 0 else tuple(reversed(q)))
    f = faces[0]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(nrm) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    k = r * n
    for i in (0, n - 1):  # торцы
        for j in range(r - 1):
            faces.append((j * n + i, (j + 1) * n + i, k + (j + 1) * n + i, k + j * n + i) if i == 0 else (k + j * n + i, k + (j + 1) * n + i, (j + 1) * n + i, j * n + i))
    m.add(verts, faces, mat, local, 0)


def fish_blimp():
    """Дирижабль-рыба длиной 32: чешуя, плавники, глаза, гондола. Винты blimp_prop — в (±4.4, −7.2, 5)."""
    m = Model("sea", "fish_blimp", 1024, seed=194, bevel=0.06)
    loft(m, BLIMP, "f_scale", 22, 26, power=2.1)
    loft(m, BLIMP, "f_belly", 18, 10, (-150, -30), 0.05, (0.04, 0.95), power=2.1)
    for a, b in ((0.3, 0.38), (0.62, 0.69)):  # жёлтые полосы с синей каймой
        loft(m, BLIMP, "h_navy", 4, 26, None, 0.07, (a - 0.012, b + 0.012), False, power=2.1)
        loft(m, BLIMP, "v_yellow", 4, 26, None, 0.12, (a, b), False, power=2.1)
    for s in (-1, 1):  # глаза, щёки, жабры
        c = Vector((s * 3.55, 1.7, -10.2))
        n = Vector((s * 0.86, 0.22, -0.46)).normalized()
        m.blob(c, (1.55, 1.75, 1.55), "v_white", 3)
        m.blob(c + n * 0.78, (1.0, 1.15, 1.0), "g_blue", 3)
        m.blob(c + n * 1.36, (0.6, 0.74, 0.6), "black", 2)
        m.blob(c + n * 1.86 + Vector((0, 0.36, -0.1)), (0.2, 0.22, 0.2), "v_white", 1)
        m.blob((s * 3.6, -0.7, -10.9), (0.35, 0.6, 0.75), "v_pink", 2)
        gill = [Vector((s * (4.75 + 0.1 * math.sin(i / 8 * math.pi)), 2.2 - 0.52 * i, -7.1 + 0.95 * math.sin(i / 8 * math.pi))) for i in range(9)]
        m.tube(gill, [0.12 + 0.12 * math.sin(i / 8 * math.pi) for i in range(9)], "v_red", 6)
        # Боковые плавники — рули.
        ray_fin(m, [(s * 4.6, -0.6 - 0.25 * i, -3.4 + 0.75 * i) for i in range(6)],
                [(s * (7.2 + 1.6 * math.sin(i / 5 * 2.4)), -2.0 - 0.5 * i, -1.6 + 1.7 * i) for i in range(6)], 0.32)
    # Губы.
    for y, r in ((0.55, 0.42), (-0.35, 0.46)):
        m.tube([(math.sin(a) * 1.75, y - 0.18 * abs(math.sin(a)), -14.55 + 1.35 * (1 - math.cos(a))) for a in [-1.3 + 2.6 * i / 10 for i in range(11)]],
               [r * (0.45 + 0.55 * math.cos((i - 5) / 5 * 1.35)) for i in range(11)], "v_red", 9)
    # Спинной плавник, хвост, анальный.
    ray_fin(m, [(0, 5.35 - 0.02 * i * i, -5.0 + 1.35 * i) for i in range(9)],
            [(0, 7.0 + 2.0 * math.sin((i + 1.2) / 9 * math.pi) - 0.1 * i, -3.6 + 1.6 * i) for i in range(9)], 0.36)
    for s in (-1, 1):
        ray_fin(m, [(0, 0.5 + s * (0.1 + 0.18 * i), 12.4 + 0.12 * i) for i in range(6)],
                [(0, 0.5 + s * (0.5 + 1.25 * i), 16.2 + 0.42 * i - 0.05 * i * i) for i in range(6)], 0.4)
    ray_fin(m, [(0, -4.1 + 0.28 * i, 5.0 + 0.9 * i) for i in range(5)], [(0, -5.9 + 0.35 * i, 7.0 + 0.95 * i) for i in range(5)], 0.3)
    # Гондола: борта, окна со светом, киль, перила, двери.
    gondola = [(-4.6, -8.4, 0.3, 0.5, 0.4), (-3.9, -8.4, 1.3, 1.15, 0.9), (-2.0, -8.4, 1.7, 1.4, 1.2), (2.4, -8.4, 1.7, 1.4, 1.2), (4.4, -8.3, 1.2, 1.1, 0.9), (5.0, -8.2, 0.4, 0.5, 0.4)]
    loft(m, gondola, "h_white", 12, 16, power=3.2)
    loft(m, gondola, "h_teal", 12, 8, (-160, -20), 0.05, (0.06, 0.94), power=3.2)
    loft(m, gondola, "g_blue", 4, 8, (15, 165), 0.05, (0.08, 0.2), power=3.2)
    for s in (-1, 1):
        for i in range(5):
            m.box((s * 1.72, -8.05, -1.7 + i * 1.12), (0.12, 0.85, 0.8), "warm" if i % 2 else "g_blue", chamfer=0.05)
            m.box((s * 1.72, -8.55, -1.7 + i * 1.12), (0.2, 0.1, 0.95), "chrome")
        for z in (-3.0, 0.0, 3.2):
            m.tube([(s * 1.3, -7.2, z), (s * 2.3, -4.7, z * 1.2)], 0.09, "rope", 5)
        # Мотогондолы на пилонах.
        blade(m, (s * 1.5, -7.7, 3.4), (s * 4.3, -7.2, 3.4), 1.7, 1.3, 0.45, "h_teal")
        m.tube([(s * 1.3, -7.1, 1.2), (s * 4.3, -7.0, 3.0)], 0.1, "chrome", 5)
        m.tube([(s * 4.4, -7.2, 2.0), (s * 4.4, -7.2, 2.5), (s * 4.4, -7.2, 3.8), (s * 4.4, -7.2, 4.9)], [0.3, 0.62, 0.62, 0.34], "h_red", 12)
        m.tube([(s * 4.4, -7.2, 2.55), (s * 4.4, -7.2, 2.85)], [0.66, 0.66], "h_white", 12)
    m.box((0, -7.0, 0.2), (1.8, 0.5, 6.4), "h_navy", chamfer=0.15)
    m.finish(view=(1, 0.1, -0.85), angle=45)


def blimp_prop():
    """Винт дирижабля, радиус 1.5, ось Z."""
    m = Model("sea", "blimp_prop", 256, seed=195, bevel=0.02)
    m.tube([(0, 0, -0.15), (0, 0, 0.15), (0, 0, 0.45)], [0.3, 0.3, 0.05], "v_yellow", 10)
    for k in range(4):
        a = k / 4 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(m, d * 0.15, d * 1.5, 0.5, 0.4, 0.1, "h_white", 0.6, (0, 0, 1), "v_red")
    m.finish(view=(0.5, 0.2, 1), angle=42)


ALL = [container_ship, oil_rig, aircraft_carrier, sunken_plane,
       helicopter, helicopter_rotor, helicopter_tail_rotor, airplane, airplane_prop, airplane_banner,
       fish_blimp, blimp_prop]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
