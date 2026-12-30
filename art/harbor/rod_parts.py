"""Подробные накладки на удилища всех 14 удочек: короткие звенья, которые гнутся вместе с ним.
Всё в одной модели rod_parts: детали R<тир>_<звено>_<деталь>. Расставляет и красит
Shared/RodModel. Удилище — вдоль −Z от −1,15 до −6,3, ноль — кулак; толщина 0,29 → 0,14.

blender --background --factory-startup --python-exit-code 1 --python art/harbor/rod_parts.py -- [кадр.png]

W<тир>_<деталь> — то же одной сеткой на всю длину: для удочки в руке и в магазине.
Детали: Body — основа накладки, Trim — отделка, Glow — светится (неон), Gem — камни и стекло.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import listing  # noqa: E402
from toykit import ball, cone, curve, flat, gem, mesh_of, part, scene, tube  # noqa: E402

TAU = math.tau
FROM, TO = 1.2, 6.2
LINKS = 9  # звеньев на удилище


def thick(z):
    """Радиус удилища на расстоянии z от кулака."""
    return 0.148 - 0.078 * (z - 1.15) / 5.15


def at(z, a, r):
    """Точка вокруг удилища: a = 0 — верх."""
    return Vector((math.sin(a) * r, math.cos(a) * r, -z))


def way(a, forward=0.0):
    return Vector((math.sin(a), math.cos(a), -forward))


def sleeve(z0, z1, rings, sides=18):
    """Муфта: rings — пары (доля длины, радиус в толщинах удилища)."""
    pts = [Vector((0, 0, -(z0 + (z1 - z0) * u))) for u, _ in rings]
    rad = [q * thick(z0 + (z1 - z0) * u) for u, q in rings]
    verts, faces = [], []
    for p, r in zip(pts, rad):
        for k in range(sides):
            a = TAU * k / sides
            verts.append((math.sin(a) * r, math.cos(a) * r, p.z))
    n = len(pts)
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces += [tuple(range(sides)), tuple(range((n - 1) * sides, n * sides))]
    return mesh_of(verts, faces)


def band(z, wide, q):
    """Кольцо с фаской."""
    return sleeve(z - wide / 2, z + wide / 2, [(0, q * 0.9), (0.18, q), (0.82, q), (1, q * 0.9)])


def helix(z0, z1, turns, phase, q, r, steps=16, sides=7):
    """Жгут спиралью: непрерывен между звеньями, потому что угол считается от начала удилища."""
    pts = []
    for i in range(steps + 1):
        z = z0 + (z1 - z0) * i / steps
        pts.append(at(z, phase + turns * TAU * (z - FROM) / (TO - FROM), thick(z) * q))
    return tube(pts, lambda u: r * (1.25 - 0.55 * (z0 + (z1 - z0) * u - FROM) / (TO - FROM)), sides)


def spike(z, a, r, h, lean, bend=0.0, sides=9, tip=0.006, steps=4):
    out = way(a, lean).normalized()
    return cone(r, h, at(z, a, thick(z) * 0.85), out, sides, tip, Vector((0, 0, -bend)), steps)


def scale(z, a, wide, long, lift=0.16):
    """Чешуйка: щиток, приподнятый к кончику."""
    side = Vector((math.cos(a), -math.sin(a), 0))
    fwd = (Vector((0, 0, -1)) + way(a) * lift).normalized()
    shape = [(-wide, 0), (-wide * 0.94, long * 0.5), (-wide * 0.5, long * 0.86), (0, long), (wide * 0.5, long * 0.86), (wide * 0.94, long * 0.5), (wide, 0)]
    return flat(shape, 0.028, at(z, a, thick(z) * 1.06), side, fwd)


def cog(r, wide, teeth, at, axis, hole=0.6, spokes=0):
    """Шестерёнка: зубчатое кольцо, спицы и ступица; axis — куда смотрит её ось."""
    axis = Vector(axis).normalized()
    u = axis.cross(Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, 1, 0))).normalized()
    v, at = axis.cross(u), Vector(at)
    rim = [(TAU * (k + d) / teeth, q) for k in range(teeth) for d, q in ((-0.34, 0.8), (-0.19, 1), (0.19, 1), (0.34, 0.8))]
    n, verts = len(rim), []
    for h in (wide / 2, -wide / 2):
        verts += [tuple(at + (u * math.cos(a) + v * math.sin(a)) * r * q + axis * h) for a, q in rim]
        verts += [tuple(at + (u * math.cos(a) + v * math.sin(a)) * r * hole + axis * h) for a, _ in rim]
    faces = []
    for k in range(n):
        j = (k + 1) % n
        faces += [(k, j, n + j, n + k), (2 * n + k, 2 * n + j, 3 * n + j, 3 * n + k), (k, j, 2 * n + j, 2 * n + k), (n + k, n + j, 3 * n + j, 3 * n + k)]
    out = [mesh_of(verts, faces)]
    for k in range(spokes):
        d = u * math.cos(TAU * k / spokes) + v * math.sin(TAU * k / spokes)
        out.append(tube([at + d * r * 0.12, at + d * r * (hole + 0.04)], lambda _: (r * 0.09, wide * 0.36), 4))
    if spokes:
        out.append(cone(r * 0.27, wide * 1.3, at - axis * wide * 0.65, axis, 12, r * 0.23))
    return out


def fluted(z0, z1, q, count=11, deep=0.15):
    """Каменный барабан колонны: желобки вдоль, чуть пузатый посередине."""
    sides, verts, faces = count * 4, [], []
    levels = ((0, 0.97), (0.5, 1.03), (1, 0.97))
    for u, w in levels:
        z = z0 + (z1 - z0) * u
        for k in range(sides):
            r = thick(z) * q * w * (1 - deep * abs(math.sin(math.pi * k / 4)))
            verts.append(tuple(at(z, TAU * k / sides, r)))
    for i in range(len(levels) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces += [tuple(range(sides)), tuple(range(2 * sides, 3 * sides))]
    return mesh_of(verts, faces)


def ripple(z, r, high, waves, thin, phase=0.0, steps=40):
    """Кольцо-волна вокруг удилища."""
    pts = [at(z + high * math.sin(waves * TAU * k / steps + phase), TAU * k / steps, r) for k in range(steps + 1)]
    return tube(pts, lambda v: thin, 6)


def scroll(at_, side, up, r, thin):
    """Завиток: от внешнего края внутрь, полтора оборота."""
    at_, side, up = Vector(at_), Vector(side).normalized(), Vector(up).normalized()
    pts = [at_ + (side * math.cos(a) + up * math.sin(a)) * r * (1 - 0.8 * a / 9.5) for a in [9.5 * k / 22 for k in range(23)]]
    return tube(pts, lambda v: thin * (1 - 0.35 * v), 7)


def leaf(p, out, side, s, thin=0.016):
    """Лавровый лист: растёт вдоль out, плоскость держит side."""
    return flat([(0, 0), (-0.15 * s, 0.3 * s), (-0.17 * s, 0.55 * s), (0, s), (0.17 * s, 0.55 * s), (0.15 * s, 0.3 * s)], thin, p, side, out)


def link(tier, i, z0, z1):
    """Звено i (0 — у рукояти): деталь → сетки."""
    mid, length = (z0 + z1) / 2, z1 - z0
    u = i / (LINKS - 1)  # 0 у рукояти, 1 у кончика
    k = 1 - 0.5 * u  # мельчает к кончику
    B, T, G, S = [], [], [], []
    if tier == 1:  # бамбук: узлы, волокна, верёвка, листья и светлячки
        B += [sleeve(z0, z1, [(0, 1.2), (0.03, 1.5), (0.08, 1.24), (0.4, 1.12), (0.7, 1.12), (0.94, 1.22), (1, 1.36)])]
        B += [tube([at(z0 + length * 0.12, a, thick(z0) * 1.2), at(z1 - length * 0.12, a, thick(z1) * 1.16)], lambda v: 0.009, 5) for a in [TAU * q / 7 for q in range(7)]]
        if i % 2 == 0:
            T += [band(mid + d, 0.045, 1.36) for d in (-0.1, -0.05, 0, 0.05, 0.1)]
        for j in range(2 if i % 2 else 1):
            a = i * 2.3 + j * 2.6
            out = (way(a, 0.75)).normalized()
            side = out.cross(Vector((0, 0, 1))).normalized()
            p = at(z1 - 0.04, a, thick(z1) * 1.2)
            s = 0.42 * k
            S.append(flat([(0, 0), (-0.16 * s, 0.28 * s), (-0.19 * s, 0.6 * s), (0, 1.25 * s), (0.19 * s, 0.6 * s), (0.16 * s, 0.28 * s)], 0.02, p, side, out))
        G += [ball(0.036 * k + 0.012, at(mid + 0.12, i * 1.9 + 1, thick(mid) * 1.9), 1, 10, 7)]
    elif tier == 2:  # плавник: кора, сеть, ракушки, морское стекло
        B += [tube([at(z0 + length * v / 6, a + 0.35 * math.sin(v * 1.3 + i), thick(z0 + length * v / 6) * 1.05) for v in range(7)], lambda v: 0.036 * k + 0.008, 6) for a in [TAU * q / 8 for q in range(8)]]
        B += [spike(mid, i * 2.4, 0.055 * k, 0.3 * k, 0.8, 0.05, 8, 0.02)] if i % 2 else []
        T += [helix(z0, z1, s * 5.4, p, 1.42, 0.017) for s in (-1, 1) for p in (0, TAU / 2)] + [band(z0 + 0.03, 0.05, 1.5)]
        if i % 2 == 0:
            a = i * 1.7
            T += [cone(0.03 * k, 0.1 * k, at(mid, a, thick(mid) * 1.4) + (Vector((math.cos(a), -math.sin(a), 0)) * math.cos(t) + Vector((0, 0, 1)) * math.sin(t)) * 0.05 * k, way(a), 6, 0.012) for t in [TAU * q / 6 for q in range(6)]]
        S += [gem(0.07 * k, at(mid + 0.1, i * 2.1 + 2.4, thick(mid) * 1.35), way(i * 2.1 + 2.4))]
        G += [ball(0.026, at(z0 + 0.03, a, thick(z0) * 1.62), 1, 8, 6) for a in (i, i + 2.1, i + 4.2)]
    elif tier == 3:  # медь: трубы, фланцы с болтами, манометры, заклёпки
        B += [sleeve(z0, z1, [(0, 1.16), (1, 1.16)])]
        B += [tube(curve([at(z0 + 0.04, a, thick(z0) * 1.2), at(z0 + 0.1, a, thick(z0) * 1.75), at(z1 - 0.1, a, thick(z1) * 1.75), at(z1 - 0.04, a, thick(z1) * 1.2)], 4), lambda v: 0.026 * k + 0.008, 8) for a in (0.9, -0.9, math.pi)]
        T += [band(z0 + 0.035, 0.07, 1.72), band(z1 - 0.02, 0.035, 1.44)] + [ball(0.021 * k + 0.006, at(z0 + 0.035, TAU * q / 8, thick(z0) * 1.72), 1, 8, 6) for q in range(8)]
        if i % 3 == 0:
            p = at(mid, 0, thick(mid) * 1.7)
            T.append(cone(0.105 * k, 0.06, p, (0, 1, 0), 18, 0.105 * k))
            G.append(cone(0.082 * k, 0.074, p, (0, 1, 0), 18, 0.075 * k))
        else:
            G.append(band(mid, 0.04, 1.3))
    elif tier == 4:  # коралл: ветки с полипами, жемчуг, розовая лента
        B += [helix(z0, z1, 3, p, 1.12, 0.05, 12, 8) for p in (0, TAU / 3, 2 * TAU / 3)]
        for j in range(3):
            a, z = i * 1.3 + j * 2.1, z0 + length * (0.2 + 0.3 * j)
            h = (0.34 - 0.05 * j) * k
            out = way(a, 0.65).normalized()
            p = at(z, a, thick(z) * 0.9)
            pts = curve([p, p + out * h * 0.5, p + out * h * 0.8 + way(a) * h * 0.3, p + out * h + way(a) * h * 0.62], 3)
            B.append(tube(pts, lambda v: 0.045 * k * (1 - 0.45 * v) + 0.006, 8))
            tw = p + out * h * 0.5
            B.append(tube([tw, tw + (out + Vector((math.cos(a), -math.sin(a), 0)) * 0.9).normalized() * h * 0.42], lambda v: 0.03 * k * (1 - 0.4 * v) + 0.005, 7))
            G += [ball(0.036 * k + 0.006, pts[-1], 1, 10, 7), ball(0.028 * k + 0.005, tw + (out + Vector((math.cos(a), -math.sin(a), 0)) * 0.9).normalized() * h * 0.42, 1, 8, 6)]
        T += [ball(0.04 * k + 0.006, at(z0 + 0.03, TAU * q / 6 + i, thick(z0) * 1.45), 1, 10, 7) for q in range(6)]
    elif tier == 5:  # прилив: чешуя, волна спиралью, пузыри
        for row in range(4):
            z = z0 + length * row / 4
            B += [scale(z, TAU * q / 7 + (row + i * 4) % 2 * TAU / 14, thick(z) * 0.52, length * 0.36) for q in range(7)]
        T += [helix(z0, z1, 2.5, p, 1.62, 0.04, 14, 8) for p in (0, TAU / 2)]
        S += [ball(0.034 + 0.018 * (j % 3), at(z0 + length * (0.15 + 0.23 * j), i * 2 + j * 1.8, thick(mid) * 2.0), 1, 12, 8) for j in range(4)]
        G += [helix(z0, z1, 2.5, p, 1.9, 0.014, 14, 6) for p in (0, TAU / 2)]
    elif tier == 6:  # шторм: катушки, изоляторы, молнии
        B += [sleeve(z0, z1, [(0, 1.2), (0.42, 1.12), (0.44, 1.5), (0.5, 1.1), (0.52, 1.5), (0.58, 1.1), (0.6, 1.5), (0.66, 1.1), (0.68, 1.5), (0.74, 1.12), (1, 1.18)])]
        T += [band(z0 + 0.04, 0.08, 1.6)] + [ball(0.02 * k + 0.006, at(z0 + 0.04, TAU * q / 6, thick(z0) * 1.6), 1, 8, 6) for q in range(6)]
        for j in range(2):
            a = i * 1.25 + j * math.pi
            s = 0.4 * k
            side, out = Vector((math.cos(a), -math.sin(a), 0)), way(a)
            G.append(flat([(-0.05 * s, 0.1 * s), (0.34 * s, 0.34 * s), (0.2 * s, 0.4 * s), (0.62 * s, 0.86 * s), (0.02 * s, 0.5 * s), (0.18 * s, 0.44 * s), (-0.22 * s, 0.12 * s)], 0.03, at(z0 + 0.16, a, thick(z0) * 0.9), Vector((0, 0, -1)), out))
        G += [band(z0 + length * v, 0.03, 1.28) for v in (0.47, 0.55, 0.63)] + [helix(z0, z1, 6, 0, 1.32, 0.01, 12, 5)]
    elif tier == 7:  # мороз: кристаллы, иней, снежинки
        B += [spike(z0 + length * (0.12 + 0.17 * j), i * 1.1 + j * 2.4, 0.062 * k, (0.34 - 0.04 * (j % 3)) * k, 0.75, 0, 6, 0.004, 1) for j in range(5)]
        B += [sleeve(z0, z1, [(0, 1.36), (0.12, 1.2), (0.3, 1.3), (0.5, 1.12), (0.72, 1.26), (1, 1.14)], 6)]
        S += [spike(z0 + length * (0.25 + 0.3 * j), i * 1.7 + 1.2 + j * 2.8, 0.045 * k, 0.4 * k, 0.55, 0, 6, 0.004, 1) for j in range(2)]
        a = i * 2.2
        c, side, out = at(mid, a, thick(mid) * 2.5), Vector((math.cos(a), -math.sin(a), 0)), Vector((0, 0, -1))
        s = 0.15 * k + 0.02
        for q in range(6):
            t = TAU * q / 6
            d, n = side * math.sin(t) + out * math.cos(t), side * math.cos(t) - out * math.sin(t)
            T += [tube([c, c + d * s], lambda v: 0.011, 5)] + [tube([c + d * s * 0.55, c + d * s * 0.82 + n * s * 0.26 * e], lambda v: 0.009, 5) for e in (-1, 1)]
        G += [helix(z0, z1, 3.5, 0, 1.42, 0.014, 12, 5), ball(0.028, c, 1, 8, 6)]
    elif tier == 8:  # магма: плиты базальта, лава в щелях, шипы
        for row in range(3):
            z = z0 + length * (0.04 + row / 3)
            for q in range(5):
                a = TAU * q / 5 + (row + i) * 0.63
                w = thick(z) * 0.62
                B.append(flat([(-w, 0), (-w * 1.08, length * 0.16), (-w * 0.5, length * 0.29), (w * 0.7, length * 0.27), (w, length * 0.1), (w * 0.6, -length * 0.01)], 0.07 * k + 0.02, at(z, a, thick(z) * 1.24), Vector((math.cos(a), -math.sin(a), 0)), Vector((0, 0, -1))))
        B += [spike(z0 + 0.12, i * 1.9, 0.07 * k, 0.32 * k, 0.45, 0.14 * k)]
        B += [spike(z0 + 0.34, i * 1.9 + 2.6, 0.06 * k, 0.26 * k, 0.45, 0.12 * k)]
        G += [sleeve(z0, z1, [(0, 1.24), (1, 1.22)], 14)]
        T += [band(z0 + 0.02, 0.05, 1.74)]
        S += [gem(0.055 * k + 0.008, at(z0 + 0.02, a, thick(z0) * 1.8), way(a)) for a in (0, TAU / 3, 2 * TAU / 3)]
    elif tier == 9:  # фантом: двойная нить, черепа-огоньки, цепь, кристаллы
        B += [helix(z0, z1, 3, p, 1.3, 0.048, 14, 9) for p in (0, TAU / 2)]
        G += [helix(z0, z1, 3, p + TAU / 4, 1.32, 0.022, 14, 6) for p in (0, TAU / 2)]
        a = i * 2.4
        p = at(mid, a, thick(mid) * 1.5)
        S += [spike(mid - 0.05, a, 0.05 * k, 0.32 * k, 0.5, 0, 5, 0.004, 1), spike(mid + 0.02, a + 0.6, 0.036 * k, 0.22 * k, 0.6, 0, 5, 0.004, 1), spike(mid + 0.02, a - 0.6, 0.036 * k, 0.2 * k, 0.6, 0, 5, 0.004, 1)]
        T += [band(z0 + 0.03, 0.06, 1.64)] + [spike(z0 + 0.03, TAU * q / 5 + i, 0.026 * k, 0.12 * k, 0.1, 0.05, 6) for q in range(5)]
        q0 = at(mid + 0.06, a + math.pi, thick(mid) * 2.3)
        G += [tube([q0 + Vector((0, 0, 0.055 * j)) + way(a + math.pi) * 0.012 * j for j in range(6)], lambda v: (0.05 * k + 0.012) * (1 - v) ** 0.7 + 0.003, 9)]
    elif tier == 10:  # бездна: шипастая кожа, усики с фонариками, светящиеся пятна
        for row in range(3):
            z = z0 + length * row / 3
            B += [scale(z, TAU * q / 6 + (row + i) % 2 * TAU / 12, thick(z) * 0.6, length * 0.44, 0.34) for q in range(6)]
        for j in range(2):
            a, z = i * 2.0 + j * 2.9, z0 + length * (0.3 + 0.4 * j)
            p = at(z, a, thick(z))
            h = 0.4 * k
            pts = curve([p, p + way(a, 0.2) * h * 0.5, p + way(a, 0.55) * h * 0.86, p + way(a, 1.15) * h], 4)
            T.append(tube(pts, lambda v: 0.022 - 0.01 * v, 7))
            G.append(ball(0.06 * k + 0.012, pts[-1], 1, 14, 9))
        G += [ball(0.022, at(z0 + length * (0.17 + 0.33 * j), TAU * q / 6 + (j + i + 1) % 2 * TAU / 12, thick(mid) * 1.42), 1, 8, 6) for j in range(3) for q in range(0, 6, 2)]
        S += [gem(0.05 * k, at(z0 + 0.04, i * 1.4 + 1.2, thick(z0) * 1.5), way(i * 1.4 + 1.2))]
        T += [band(z0 + 0.02, 0.045, 1.5)]
    elif tier == 11:  # кракен: щупальце обвивает удилище, присоски светятся
        turns = 3.2
        pts = [at(z0 + length * j / 16, turns * TAU * (z0 + length * j / 16 - FROM) / (TO - FROM), thick(mid) * 1.75) for j in range(17)]
        B += [tube(pts, lambda v: 0.105 * (1.18 - 0.72 * (u + v / LINKS)) + 0.012, 12)]
        for j in range(1, 16, 2):
            z = z0 + length * j / 16
            a = turns * TAU * (z - FROM) / (TO - FROM)
            r = 0.105 * (1.18 - 0.72 * (u + j / 16 / LINKS)) + 0.012
            for d in (-0.42, 0.42):
                G.append(ball(r * 0.36, at(z, a, thick(mid) * 1.75) + (way(a) * 0.86 + Vector((0, 0, -d))) .normalized() * r * 0.94, 0.8, 9, 6))
        T += [ball(0.03 * k + 0.006, at(z0 + length * (0.2 + 0.3 * j), i + j * 2.2, thick(mid) * 1.12), 1, 8, 6) for j in range(3)] + [band(z0 + 0.02, 0.05, 1.34)]
        S += [gem(0.055 * k + 0.006, at(z0 + 0.02, turns * TAU * (z0 - FROM) / (TO - FROM) + math.pi, thick(z0) * 1.4), way(turns * TAU * (z0 - FROM) / (TO - FROM) + math.pi))]
    elif tier == 13:  # реликвия: шестерни, заклёпки, бирюзовый стержень в клетке
        e = lambda v: z0 + length * v  # noqa: E731
        B += [sleeve(e(0.02), e(0.24), [(0, 1.3), (0.12, 1.75), (0.8, 1.75), (1, 1.4)], 12), sleeve(e(0.8), e(0.95), [(0, 1.35), (0.2, 1.62), (0.8, 1.62), (1, 1.25)], 12)]
        a = i * 1.15
        for q in range(4):  # прутья клетки
            c = a + TAU / 8 + TAU * q / 4
            B.append(tube([at(e(0.2), c, thick(z0) * 1.55), at(e(0.32), c, thick(mid) * 1.95), at(e(0.7), c, thick(mid) * 1.95), at(e(0.84), c, thick(z1) * 1.5)], lambda v: 0.021 * k + 0.007, 6))
        S += [sleeve(e(0.22), e(0.82), [(0, 1.15), (0.22, 1.5), (0.78, 1.5), (1, 1.15)], 6)]
        T += cog(thick(z0) * 2.35, 0.055, 14, at(e(0.13), 0, 0), (0, 0, -1), 0.6)
        T += [ball(0.02 * k + 0.006, at(e(0.875), TAU * q / 8, thick(z1) * 1.66), 1, 6, 4) for q in range(8)]
        for s in (0, math.pi):  # большая шестерня с бирюзой и малая, зуб в зуб
            r = 0.23 * k + 0.02
            c = at(e(0.5), a + s, thick(mid) * 2.0)
            T += cog(r, 0.05, 12, c, way(a + s), 0.66, 5)
            S.append(gem(r * 0.25, c + way(a + s) * 0.05, way(a + s)))
            c = at(e(0.5) + r * 1.42, a + s + 0.12, thick(mid) * 2.0)
            B += cog(r * 0.56, 0.05, 8, c, way(a + s), 0.55, 4)
        G += [band(e(0.27), 0.03, 1.62), band(e(0.77), 0.03, 1.62)]
        G += [tube([at(e(0.05), c, thick(z0) * 1.78), at(e(0.09), c + 0.12, thick(z0) * 1.78)], lambda v: 0.012, 5) for c in [TAU * q / 7 for q in range(7)]]
    elif tier == 14:  # атлантида: мраморная колонна, золотой лавровый венок, кольцо-волна
        e = lambda v: z0 + length * v  # noqa: E731
        B += [fluted(e(0.12), e(0.88), 1.66), band(e(0.095), 0.05, 1.96), band(e(0.9), 0.045, 1.84)]
        T += [band(e(0.02), 0.06, 2.0), band(e(0.955), 0.03, 1.7)]
        T += [ball(0.02 * k + 0.007, at(e(0.02), TAU * q / 10, thick(z0) * 2.05), 1, 8, 5) for q in range(10)]
        if i % 2:  # венок: листья бегут по кругу двумя рядами
            T.append(band(e(0.5), 0.03, 1.82))
            for q in range(9):
                for f in (-1, 1):
                    a = TAU * (q + 0.25 * f) / 9
                    side = Vector((math.cos(a), -math.sin(a), 0))
                    out = (side + Vector((0, 0, 0.62 * f)) + way(a) * 0.3).normalized()
                    T.append(leaf(at(e(0.5) - 0.012 * f, a, thick(mid) * 1.82), out, out.cross(way(a)), 0.2 * k + 0.02, 0.02))
            S += [gem(0.07 * k + 0.012, at(e(0.5), a, thick(mid) * 1.95), way(a)) for a in (0.5, 0.5 + math.pi)]
        else:  # волна парит вокруг колонны, гребни к кончику
            G += [ripple(e(0.5 + d), thick(mid) * q, 0.036 * k, 5, 0.013 * k + 0.004, i, 60) for d, q in ((-0.09, 2.45), (0.09, 2.65))]
            S += [gem(0.06 * k + 0.008, at(e(0.095), a, thick(z0) * 1.98), way(a)) for a in [TAU * q / 4 + 0.4 for q in range(4)]]
        if i % 4 == 0:  # капитель с завитками
            for s in (-1, 1):
                for f in (-1, 1):
                    T.append(scroll((s * thick(z0) * 1.9, f * thick(z0) * 1.15, -e(0.15)), (s, 0, 0), (0, 0, 1), 0.12 * k, 0.026 * k + 0.004))
    else:  # посейдон: золотые волны, камни, жемчуг, лента воды
        B += [sleeve(z0, z1, [(0, 1.5), (0.06, 1.62), (0.12, 1.3), (0.5, 1.14), (0.88, 1.3), (0.94, 1.5), (1, 1.4)])]
        for q in range(4):
            a = TAU * q / 4 + i * 0.4
            pts = curve([at(z0 + 0.06, a, thick(z0) * 1.3), at(z0 + length * 0.35, a + 0.5, thick(mid) * 1.55), at(z0 + length * 0.62, a + 0.1, thick(mid) * 1.62), at(z0 + length * 0.62, a - 0.35, thick(mid) * 1.5), at(z0 + length * 0.46, a - 0.2, thick(mid) * 1.42)], 4)
            B.append(tube(pts, lambda v: 0.026 * k * (1.1 - 0.6 * v) + 0.005, 7))
        T += [ball(0.026 * k + 0.007, at(z0 + 0.03, TAU * q / 10, thick(z0) * 1.66), 1, 8, 6) for q in range(10)]
        S += [gem((0.1 if q == 0 else 0.055) * k + 0.008, at(mid, TAU * q / 3 + i * 0.4 + 0.7, thick(mid) * 1.2), way(TAU * q / 3 + i * 0.4 + 0.7)) for q in range(3)]
        G += [helix(z0, z1, 2, p, 2.0, 0.026, 14, 7) for p in (0, TAU / 2)] + [band(z1 - 0.05, 0.03, 1.56)]
    return {"Body": B, "Trim": T, "Glow": G, "Gem": S}


def finial(tier):
    """Навершие у самого кончика — силуэт удочки издалека."""
    B, T, G, S = [], [], [], []
    z = 6.12
    if tier == 7:
        B += [cone(0.05, 0.42, (0, 0, -z), (0, 0, -1), 6, 0.004)] + [cone(0.035, 0.26, (0, 0, -z), (math.sin(a) * 0.6, math.cos(a) * 0.6, -1), 6, 0.004) for a in [TAU * q / 5 for q in range(5)]]
    elif tier == 8:
        for s in (-1, 1):
            B.append(tube(curve([(s * 0.05, 0, -z), (s * 0.24, 0.02, -z - 0.06), (s * 0.3, 0.05, -z - 0.28), (s * 0.18, 0.06, -z - 0.46)], 4), lambda v: 0.06 - 0.052 * v, 9))
    elif tier == 9:
        B += [tube(curve([(0, 0.02, -z), (0, 0.26, -z - 0.12), (0, 0.34, -z - 0.4), (0, 0.16, -z - 0.6)], 4), lambda v: 0.05 - 0.04 * v, 9)]
        G += [ball(0.08, (0, 0.1, -z - 0.62), 1, 14, 9)]
    elif tier == 10:
        T += [tube(curve([(0, 0.02, -z), (0, 0.24, -z - 0.14), (0, 0.24, -z - 0.36), (0, 0.06, -z - 0.5)], 4), lambda v: 0.032 - 0.014 * v, 8)]
        G += [ball(0.11, (0, 0.0, -z - 0.54), 1, 18, 12)]
    elif tier == 11:
        B += [tube(curve([(0.04, 0.0, -z), (0.2, 0.08, -z - 0.18), (0.08, 0.26, -z - 0.36), (-0.12, 0.2, -z - 0.3), (-0.06, 0.08, -z - 0.24)], 5), lambda v: 0.06 - 0.045 * v, 10)]
    elif tier == 12:
        for x, h in ((-0.26, 0.46), (0, 0.66), (0.26, 0.46)):
            B.append(tube([(x, 0, -z - 0.14), (x, 0, -z - h)], lambda v: 0.036, 9))
            B.append(flat([(-0.09, 0), (0, 0.04), (0.09, 0), (0, 0.24)], 0.05, (x, 0, -z - h + 0.02), (1, 0, 0), (0, 0, -1)))
        B.append(tube(curve([(-0.26, 0, -z - 0.16), (-0.2, 0, -z - 0.04), (0, 0, -z), (0.2, 0, -z - 0.04), (0.26, 0, -z - 0.16)], 4), lambda v: 0.04, 9))
        S += [gem(0.09, (0, s * 0.05, -z - 0.06), (0, s, 0)) for s in (-1, 1)]
        G += [ball(0.05, (x, 0, -z - 0.16), 1, 10, 7) for x in (-0.26, 0.26)]
    elif tier == 13:  # армиллярная сфера: кольца вокруг бирюзового кристалла
        c = Vector((0, 0, -z - 0.36))
        B += [sleeve(z - 0.06, z + 0.06, [(0, 1.6), (0.3, 2.1), (0.7, 2.1), (1, 1.3)], 12)]
        for a in (0, TAU / 4, TAU / 2, 3 * TAU / 4):  # лапки держат сферу
            B.append(tube(curve([at(z, a, 0.09), at(z + 0.08, a, 0.2), at(z + 0.22, a, 0.3)], 3), lambda v: 0.034 - 0.014 * v, 7))
        for u, v, r in (((1, 0, 0), (0, 0, 1), 0.3), ((0, 1, 0), (0, 0, 1), 0.33), ((1, 0.5, 0), (-0.5, 1, 0.8), 0.27)):
            u, v = Vector(u).normalized(), Vector(v).normalized()
            T.append(tube([c + (u * math.cos(a) + v * math.sin(a)) * r for a in [TAU * q / 32 for q in range(33)]], lambda _: 0.022, 7))
        T += cog(0.4, 0.05, 18, c, (0, 0, -1), 0.78) + [cone(0.04, 0.2, (0, 0, -z - 0.68), (0, 0, -1), 8, 0.006)]
        S += [tube([c + Vector((0, 0, d)) for d in (0.24, 0.07, -0.07, -0.26)], lambda v: (0.008, 0.115, 0.115, 0.008)[round(v * 3)], 6)]
        G += [ball(0.036, c + Vector(p) * 0.33, 1, 10, 7) for p in ((0, 1, 0), (0, -1, 0))] + [ball(0.036, c + Vector(p) * 0.3, 1, 10, 7) for p in ((1, 0, 0), (-1, 0, 0))]
    elif tier == 14:  # золотой трезубец лирой: завитки, изумруд, волна у основания
        B += [sleeve(z - 0.1, z + 0.08, [(0, 1.7), (0.25, 2.4), (0.75, 2.4), (1, 1.5)])]
        T += [band(z + 0.1, 0.05, 2.1)]
        for s in (-1, 1):
            T.append(tube(curve([(0, 0, -z - 0.12), (s * 0.24, 0, -z - 0.12), (s * 0.46, 0, -z - 0.32), (s * 0.44, 0, -z - 0.6), (s * 0.34, 0, -z - 0.8)], 5), lambda v: 0.06 - 0.022 * v, 9))
            T.append(scroll((s * 0.4, 0, -z - 0.06), (s, 0, 0), (0, 0, 1), 0.14, 0.03))
            T += [leaf((s * 0.05, d * 0.05, -z), Vector((s * 1.1, d, -0.9)), (0, 1, 0), 0.3, 0.024) for d in (0.6, -0.6)]
        T.append(tube([(0, 0, -z - 0.05), (0, 0, -z - 1.0)], lambda v: 0.056 - 0.016 * v, 9))
        for x, h, s in ((-0.34, 0.76, 0.32), (0, 0.96, 0.42), (0.34, 0.76, 0.32)):
            # гранёный наконечник с двумя зубцами
            T.append(tube([(x, 0, -z - h - s * d) for d in (-0.14, 0.0, 0.3, 1.0)], lambda v: ((0.03, 0.03), (0.38 * s, 0.11 * s), (0.24 * s, 0.12 * s), (0.006, 0.006))[round(v * 3)], 4))
        S += [gem(0.13, (0, s * 0.05, -z - 0.22), (0, s, 0)) for s in (-1, 1)]
        G += [ripple(z - 0.02, 0.3, 0.035, 5, 0.017, 0.0, 60)]
    elif tier == 6:
        G += [ball(0.085, (0, 0, -z - 0.16), 1, 16, 10)]
        T += [tube([(0, 0, -z), (0, 0, -z - 0.12)], lambda v: 0.04, 9)] + [cone(0.02, 0.2, (0, 0, -z - 0.04), (math.sin(a), math.cos(a), -0.8), 7, 0.006) for a in [TAU * q / 4 for q in range(4)]]
    elif tier == 5:
        S += [ball(0.1, (0, 0, -z - 0.12), 1, 16, 10)]
        T += [cone(0.03, 0.22, (0, 0, -z), (math.sin(a) * 0.7, math.cos(a) * 0.7, -1), 7, 0.006, Vector((-math.sin(a) * 0.12, -math.cos(a) * 0.12, -0.04)), 4) for a in [TAU * q / 3 for q in range(3)]]
    elif tier == 4:
        T += [cone(0.045, 0.2, (0, 0, -z - 0.02), (math.sin(a), math.cos(a), -0.25), 8, 0.014) for a in [TAU * q / 5 for q in range(5)]]
        G += [ball(0.05, (0, 0, -z - 0.06), 1, 10, 7)]
    elif tier == 3:
        T += [ball(0.07, (0, 0, -z - 0.04), 1, 14, 9)]
        G += [ball(0.05, (0, 0, -z - 0.12), 1, 12, 8)]
    return {"Body": B, "Trim": T, "Glow": G, "Gem": S}


made, whole = {}, {}
step = (TO - FROM) / LINKS
for tier in range(1, 15):
    for i in range(LINKS + 1):
        parts = finial(tier) if i == LINKS else link(tier, i, FROM + step * i, FROM + step * (i + 1))
        for name, meshes in parts.items():
            if meshes:
                # Копия для цельной удочки: её держат в руке и видят в магазине, гнуться ей не надо.
                whole.setdefault(f"W{tier}_{name}", []).extend(m.copy() for m in meshes)
                key = f"R{tier}_{i + 1}_{name}"
                made[key] = part(key, meshes, 30 if name == "Gem" or tier == 7 else 42)

for key, meshes in whole.items():
    made[key] = part(key, meshes, 30 if key.endswith("Gem") or key.startswith("W7_") else 42)

path = os.path.join(HERE, "models", "rod_parts.glb")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True)
size = made["R1_1_Body"].dimensions
listing.register("rod_parts", {"category": "social", "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)], "center": [0, 0, 0]})
per = {t: sum(len(p.vertices) - 2 for n, o in made.items() if n.startswith(f"R{t}_") for p in o.data.polygons) for t in range(1, 15)}
print("MODEL whole", {k: sum(len(p.vertices) - 2 for p in o.data.polygons) for k, o in made.items() if k[0] == "W" and k.endswith("Body")})
print("MODEL rod_parts", len(made), "деталей", per)

if sys.argv[-1].endswith(".png"):
    BODY = [(206, 178, 96), (150, 122, 92), (214, 112, 62), (246, 96, 116), (24, 140, 186), (92, 104, 134), (168, 222, 252), (52, 40, 46), (92, 64, 190), (26, 44, 104), (152, 56, 184), (255, 196, 48), (58, 138, 118), (250, 246, 236)]
    TRIM = [(150, 96, 52), (232, 208, 160), (255, 206, 120), (255, 236, 214), (150, 240, 232), (52, 58, 76), (240, 250, 255), (120, 92, 84), (220, 190, 255), (40, 150, 170), (255, 176, 96), (255, 236, 200), (226, 154, 66), (255, 200, 60)]
    GLOW = [(190, 255, 90), (90, 240, 200), (120, 236, 255), (255, 226, 130), (120, 255, 250), (255, 230, 70), (150, 226, 255), (255, 110, 20), (210, 130, 255), (70, 255, 220), (255, 120, 210), (60, 200, 255), (90, 255, 236), (40, 255, 186)]
    GEM = [(96, 200, 70), (80, 220, 190), (255, 255, 255), (255, 255, 255), (200, 250, 255), (255, 255, 255), (220, 246, 255), (255, 190, 40), (230, 170, 255), (120, 160, 255), (255, 220, 90), (30, 130, 255), (40, 220, 214), (0, 196, 140)]
    looks = {}

    def paint(c):
        if c not in looks:
            m = bpy.data.materials.new("c")
            m.diffuse_color = (*((v / 255) ** 2.2 for v in c), 1)
            m.metallic, m.roughness = 0.1, 0.4
            looks[c] = m
        return looks[c]

    for key, o in made.items():
        if key[0] == "W":
            o.hide_render = True
            continue
        t = int(key[1:].split("_")[0])
        c = {"Body": BODY, "Trim": TRIM, "Glow": GLOW, "Gem": GEM}[key.split("_")[2]][t - 1]
        o.data.materials[0] = paint(c)
        # Удилище смотрит в −Z игры — это +Y Blender; кладём их рядами слева направо.
        o.matrix_world = Matrix.Translation((((t - 1) // 7) * 6.6, 0, -((t - 1) % 7) * 1.35)) @ Matrix.Rotation(-0.5, 4, "X") @ Matrix.Rotation(-math.pi / 2, 4, "Z")
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 13.8
    cam.location, cam.rotation_euler = (7.35, -30, -4.05), (math.pi / 2, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.05, 0.12, 0.24)
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.background_type = "STUDIO", "WORLD"
    shading.show_cavity = shading.show_shadows = shading.show_specular_highlight = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 1.1
    scene.render.resolution_x, scene.render.resolution_y = 1900, 1370
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
