"""Подробные накладки на удилища всех 12 удочек: короткие звенья, которые гнутся вместе с ним.
Всё в одной модели rod_parts: детали R<тир>_<звено>_<деталь>. Расставляет и красит
Shared/RodModel. Удилище — вдоль −Z от −1,15 до −6,3, ноль — кулак; толщина 0,29 → 0,14.

blender --background --factory-startup --python-exit-code 1 --python art/harbor/rod_parts.py -- [кадр.png]

W<тир>_<деталь> — то же одной сеткой на всю длину: для удочки в руке и в магазине.
Детали: Body — основа накладки, Trim — отделка, Glow — светится (неон), Gem — камни и стекло.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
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
for tier in range(1, 13):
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
listing = os.path.join(HERE, "models", "manifest.json")
data = json.load(open(listing, encoding="utf-8"))
size = made["R1_1_Body"].dimensions
data["rod_parts"] = {**data.get("rod_parts", {}), "category": "social", "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)], "center": [0, 0, 0]}
with open(listing, "w") as f:  # как в harborkit
    json.dump(dict(sorted(data.items())), f, indent=1)
per = {t: sum(len(p.vertices) - 2 for n, o in made.items() if n.startswith(f"R{t}_") for p in o.data.polygons) for t in range(1, 13)}
print("MODEL whole", {k: sum(len(p.vertices) - 2 for p in o.data.polygons) for k, o in made.items() if k[0] == "W" and k.endswith("Body")})
print("MODEL rod_parts", len(made), "деталей", per)

if sys.argv[-1].endswith(".png"):
    BODY = [(206, 178, 96), (150, 122, 92), (214, 112, 62), (246, 96, 116), (24, 140, 186), (92, 104, 134), (168, 222, 252), (52, 40, 46), (92, 64, 190), (26, 44, 104), (152, 56, 184), (255, 196, 48)]
    TRIM = [(150, 96, 52), (232, 208, 160), (255, 206, 120), (255, 236, 214), (150, 240, 232), (52, 58, 76), (240, 250, 255), (120, 92, 84), (220, 190, 255), (40, 150, 170), (255, 176, 96), (255, 236, 200)]
    GLOW = [(190, 255, 90), (90, 240, 200), (120, 236, 255), (255, 226, 130), (120, 255, 250), (255, 230, 70), (150, 226, 255), (255, 110, 20), (210, 130, 255), (70, 255, 220), (255, 120, 210), (60, 200, 255)]
    GEM = [(96, 200, 70), (80, 220, 190), (255, 255, 255), (255, 255, 255), (200, 250, 255), (255, 255, 255), (220, 246, 255), (255, 190, 40), (230, 170, 255), (120, 160, 255), (255, 220, 90), (30, 130, 255)]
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
        o.matrix_world = Matrix.Translation((((t - 1) // 6) * 6.6, 0, -((t - 1) % 6) * 1.35)) @ Matrix.Rotation(-0.5, 4, "X") @ Matrix.Rotation(-math.pi / 2, 4, "Z")
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 13.2
    cam.location, cam.rotation_euler = (7.1, -30, -3.4), (math.pi / 2, 0, 0)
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
    scene.render.resolution_x, scene.render.resolution_y = 1900, 1180
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
