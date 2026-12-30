"""Поплавки, по одному на каждую из 14 удочек, и коготь, которым они хватают яйцо.
Всё в одной модели lures: детали T<тир>_<деталь>, середина поплавка — ноль. Собирает и красит
client/Lure по цветам удочки (Shared/RodModel).

blender --background --factory-startup --python-exit-code 1 --python art/harbor/lures.py -- [кадр.png]

Детали: Body — корпус, Trim — отделка, Glow — светится, White, Iris, Dark — глаза,
Spin — часть, которая крутится вокруг оси. Claw — хромовый коготь: шарнир в нуле, остриё вниз
и к −Z; ClawGlow — светящаяся жила вдоль него.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from toykit import around, ball, box, cone, curve, flat, gem, lathe, mesh_of, part, scene, torus, tube  # noqa: E402

TAU = math.tau


def on(a, r, y):
    """Точка на круге: угол 0 — перёд (−Z)."""
    return (math.sin(a) * r, y, -math.cos(a) * r)


def off(a, y=0.0):
    return (math.sin(a), y, -math.cos(a))


def stem(r=0.12, top=1.62):
    """Ушко для лески с насечкой."""
    return [lathe([(r * 1.5, 0.62), (r, 0.72), (r, top - 0.32), (r * 1.55, top - 0.28), (r * 1.55, top - 0.2), (r * 0.9, top - 0.16)], 18),
            torus(r * 0.9, r * 0.42, (0, top - 0.02, 0), 18, 8) if False else tube(curve([(r * math.sin(t) * 1.25, top - 0.02 + r * 1.25 * math.cos(t), 0) for t in [TAU * k / 8 for k in range(9)]], 2), lambda u: r * 0.36, 8)]


def seat(r=0.42):
    """Гнездо когтей: чаша с тремя проушинами."""
    out = [lathe([(0.04, -1.24), (r * 0.5, -1.2), (r * 0.95, -1.04), (r, -0.94), (r * 0.8, -0.86), (r * 0.86, -0.72)], 28), torus(r * 0.98, 0.045, (0, -0.96, 0), 28, 8)]
    return out + around(6, lambda a, k: ball(0.045, on(a, r * 0.86, -1.08), 1, 10, 6))


def eye(size, x, y, z, lid=None):
    """Глаз смотрит прямо вперёд: белок, радужка, зрачок и блик. lid — веко сверху."""
    white = [ball(size, (x, y, z), 1, 24, 16), ball(size * 0.17, (x - size * 0.26, y + size * 0.34, z - size * 1.02), 1, 10, 8)]
    iris = [ball(size * 0.62, (x, y, z - size * 0.52), 1, 20, 12, (1, 1, 0.86))]
    dark = [ball(size * 0.36, (x, y, z - size * 0.86), 1, 16, 10, (1, 1.15, 0.7))]
    lids = []
    if lid is not None:
        verts, faces, n, m = [], [], 14, 7
        for i in range(m + 1):  # купол: четверть сферы над белком, край наклонён на lid
            p = math.pi / 2 * i / m
            for k in range(n + 1):
                q = math.pi * k / n
                v = Vector((math.cos(q) * math.cos(p), math.sin(p), -math.sin(q) * math.cos(p))) * size * 1.1
                v = Matrix.Rotation(0.62, 3, "X") @ (Matrix.Rotation(lid, 3, "Z") @ v)
                verts.append((v.x + x, v.y + y + size * 0.02, v.z + z))
        for i in range(m):
            for k in range(n):
                a = i * (n + 1) + k
                faces.append((a, a + 1, a + n + 2, a + n + 1))
        lids = [mesh_of(verts, faces)]
    return white, iris, dark, lids


def pair(size, x, y, z, lid=None):
    out = ([], [], [], [])
    for s in (-1, 1):
        for box_, new in zip(out, eye(size, s * x, y, z, None if lid is None else s * lid)):
            box_.extend(new)
    return out


def leaf(at, a, size, droop=0.25):
    """Лист с жилкой, выгнут."""
    way, side = Vector(off(a)), Vector((math.cos(a), 0, math.sin(a)))
    verts, faces, n = [], [], 8
    for i in range(n + 1):
        u = i / n
        wide = 0.26 * math.sin(math.pi * min(1, u * 0.94 + 0.04)) ** 0.8
        p = Vector(at) + way * (0.18 + u) * size + Vector((0, (0.55 * u - droop * 2.2 * u * u) * size, 0))
        for w, lift in ((-1, 0.07), (0, 0), (1, 0.07)):
            verts.append(tuple(p + side * wide * w * size + Vector((0, lift * size * math.sin(math.pi * u), 0))))
    for i in range(n):
        for w in (0, 1):
            a0 = i * 3 + w
            faces.append((a0, a0 + 1, a0 + 4, a0 + 3))
    under = [(x, y - 0.03 * size, z) for x, y, z in verts]
    m = len(verts)
    return mesh_of(verts + under, faces + [tuple(m + i for i in reversed(f)) for f in faces])


def star(r, thick, at, out, dents=0.42):
    """Морская звезда: пухлые лучи."""
    way = Vector(out).normalized()
    side = way.cross(Vector((0, 1, 0))).normalized()
    up = side.cross(way)
    return [cone(thick, r, Vector(at) + (side * math.sin(a) + up * math.cos(a)) * r * 0.1, side * math.sin(a) + up * math.cos(a) - way * 0.12, 9, thick * 0.35) for a in [TAU * k / 5 for k in range(5)]] + [ball(thick * 1.05, at, 1, 12, 8)]


def rivets(count, r, y, size, phase=0.0):
    return around(count, lambda a, k: ball(size, on(a, r, y), 1, 10, 7), phase)


L = {}

# 1. Бамбук: коленце, стянутое верёвкой с узлом; листья крутятся, вокруг светлячки.
L[1] = {
    "Body": [lathe([(0.3, -0.9), (0.5, -0.88), (0.6, -0.8), (0.52, -0.7), (0.49, -0.42), (0.52, -0.12), (0.61, 0.0), (0.52, 0.12), (0.49, 0.42), (0.52, 0.7), (0.6, 0.8), (0.52, 0.88), (0.4, 0.84), (0.38, 0.7)], 32)]
    + around(9, lambda a, k: tube([on(a, 0.505, -0.66), on(a, 0.495, -0.2)], lambda u: 0.018, 6))
    + around(9, lambda a, k: tube([on(a, 0.505, 0.2), on(a, 0.495, 0.66)], lambda u: 0.018, 6), 0.3),
    "Trim": [torus(0.54, 0.055, (0, y, 0), 32, 8) for y in (-0.52, -0.42, -0.32, 0.32, 0.42, 0.52)]
    + [tube(curve([(-0.1, 0.4, -0.58), (0.1, 0.5, -0.68), (0.16, 0.36, -0.66), (0, 0.38, -0.6), (-0.16, 0.36, -0.66), (-0.1, 0.5, -0.68), (0.1, 0.4, -0.58)], 4), lambda u: 0.05, 8), cone(0.05, 0.34, (0.03, 0.36, -0.62), (0.3, -1, -0.1), 8, 0.03), cone(0.05, 0.3, (-0.03, 0.36, -0.62), (-0.35, -1, -0.1), 8, 0.03)]
    + stem() + seat(),
    "Spin": [leaf((0, 0.86, 0), a, s) for a, s in ((0.2, 1.05), (1.5, 0.85), (2.7, 1.1), (3.9, 0.9), (5.1, 1.0))],
    "Glow": around(6, lambda a, k: ball(0.085, on(a, 0.98 + 0.12 * (k % 2), -0.35 + 0.36 * (k % 3)), 1, 14, 9)),
}

# 2. Плавник: обкатанный чурбак в сети, на нём моллюски, звезда и морское стекло.
def barnacle(at, out, r):
    way = Vector(out).normalized()
    side = way.cross(Vector((0.1, 1, 0.2))).normalized()
    up = side.cross(way)
    return [cone(r * 0.36, r * 1.05, Vector(at) + (side * math.cos(a) + up * math.sin(a)) * r * 0.62, way - (side * math.cos(a) + up * math.sin(a)) * 0.35, 6, r * 0.16) for a in [TAU * k / 7 for k in range(7)]]
wood = []
for k in range(14):
    a = TAU * k / 14
    wood.append(tube([on(a + 0.12 * math.sin(y * 3 + k), 0.72 - 0.2 * y * y - 0.03 * (k % 3), y) for y in [-0.78 + 0.13 * i for i in range(13)]], lambda u: 0.035, 5))
L[2] = {
    "Body": [lathe([(0.2, -0.94), (0.44, -0.9), (0.66, -0.64), (0.75, -0.2), (0.74, 0.14), (0.62, 0.58), (0.4, 0.84), (0.16, 0.9)], 20)] + wood
    + [cone(0.19, 0.72, on(1.5, 0.6, 0.1), off(1.5, 0.75), 10, 0.09, (0, 0.14, 0), 3), cone(0.09, 0.34, on(1.5, 1.0, 0.44), off(1.0, 0.9), 8, 0.04), cone(0.14, 0.5, on(4.4, 0.58, 0.38), off(4.4, 1.0), 10, 0.06, (0, 0.1, 0), 3)],
    "Trim": [tube(curve([on(a + d * s, 0.8 - 0.22 * y * y, y) for d, y in ((0, -0.66), (0.4, -0.33), (0.8, 0), (1.2, 0.33), (1.6, 0.62))], 3), lambda u: 0.036, 7) for s in (-1, 1) for a in [TAU * k / 7 for k in range(7)]]
    + [torus(0.7, 0.06, (0, -0.6, 0), 28, 8), torus(0.66, 0.06, (0, 0.55, 0), 28, 8)] + stem() + seat(),
    "White": barnacle(on(0.5, 0.74, -0.12), off(0.5, 0.1), 0.2) + barnacle(on(0.95, 0.72, -0.36), off(0.95, -0.2), 0.15) + barnacle(on(0.72, 0.7, 0.2), off(0.72, 0.3), 0.13) + star(0.34, 0.09, on(-0.45, 0.74, 0.12), off(-0.45, 0.15)),
    "Glow": [gem(s, on(a, 0.76, y), off(a, y * 0.5)) for a, y, s in ((-1.3, -0.2, 0.17), (2.2, 0.1, 0.19), (3.3, -0.25, 0.16), (-2.2, 0.3, 0.14), (0.05, -0.42, 0.13))],
}

# 3. Медь: водолазный шлем — иллюминаторы в рамах, болты, вентиль, вокруг крутится шестерня.
def window(a, y=0.2, r=0.3):
    way = Vector(off(a, 0.22)).normalized()
    side = way.cross(Vector((0, 1, 0))).normalized()
    up = side.cross(way)
    at = Vector((0, 0, 0)) + way * 0.8 + Vector((0, y - 0.18, 0))
    ringed = [tuple(at + (side * math.cos(t) + up * math.sin(t)) * r) for t in [TAU * k / 20 for k in range(21)]]
    bars = [tube([at + way * 0.07 + side * d * r, at + way * 0.07 + side * d * r + up * h * r] if False else [at + way * 0.08 + side * d * r - up * h * r, at + way * 0.08 + side * d * r + up * h * r], lambda u: 0.028, 6) for d, h in ((-0.36, 0.9), (0.36, 0.9))]
    bolts = [ball(0.036, at + way * 0.06 + (side * math.cos(t) + up * math.sin(t)) * r, 1, 8, 6) for t in [TAU * k / 8 for k in range(8)]]
    glass = ball(r * 0.94, at - way * 0.06, 1, 18, 12, (1, 1, 1))
    return [tube(ringed, lambda u: 0.07, 10)] + bars + bolts, glass
frames, panes = [], []
for a in (0.0, TAU / 4, TAU / 2, 3 * TAU / 4):
    f, g = window(a)
    frames += f
    panes.append(g)
teeth = []
for k in range(14):
    a = TAU * k / 14
    teeth.append(flat([(-0.1, 0), (0.1, 0), (0.06, 0.16), (-0.06, 0.16)], 0.12, on(a, 1.2, -0.34), (math.cos(a), 0, math.sin(a)), off(a)))
L[3] = {
    "Body": [ball(0.82, (0, 0.05, 0), 1, 36, 24), lathe([(0.6, -0.9), (0.95, -0.86), (1.0, -0.76), (0.98, -0.66), (0.78, -0.58), (0.7, -0.5)], 40)],
    "Trim": frames + [torus(0.82, 0.05, (0, -0.44, 0), 36, 8), torus(0.36, 0.05, (0, 0.78, 0), 24, 8), lathe([(0.3, 0.74), (0.32, 0.92), (0.2, 0.98)], 20)] + rivets(12, 0.97, -0.7, 0.05) + stem() + seat(),
    "Glow": panes,
    "Spin": [torus(1.14, 0.075, (0, -0.34, 0), 48, 8)] + teeth,
}

# 4. Коралл: шар в веточках со светящимися полипами, морская звезда и ракушка-гребешок.
def coral(a, k):
    tilt = (0.15, 0.62, 1.15)[k % 3]
    way = Vector(off(a, tilt)).normalized()
    base = way * 0.68
    top = base + way * 0.5 + Vector((0, 0.34, 0))
    main = tube(curve([base, base + way * 0.26, base + way * 0.44 + Vector((0, 0.14, 0)), top], 3), lambda u: 0.13 - 0.055 * u, 9)
    side = Vector((math.cos(a), 0.5, math.sin(a))) * (1 if k % 2 else -1)
    twig_at = base + way * 0.3 + Vector((0, 0.05, 0))
    twig = tube(curve([twig_at, twig_at + side * 0.16 + way * 0.1, twig_at + side * 0.2 + way * 0.16 + Vector((0, 0.18, 0))], 3), lambda u: 0.08 - 0.03 * u, 8)
    return [main, twig], [top, twig_at + side * 0.2 + way * 0.16 + Vector((0, 0.18, 0))]
branches, polyps = [], []
for k in range(11):
    m, tips = coral(TAU * k / 11 + 0.28, k)
    branches += m
    polyps += [ball(0.095, t, 1, 12, 8) for t in tips]
scallop = [flat([(-0.03, -0.05), (0.03, -0.05), (0.045, 0.3), (0, 0.34), (-0.045, 0.3)], 0.07, on(-0.62, 0.78, -0.3), Vector((math.cos(-0.62), 0, math.sin(-0.62))) * math.cos(t) + Vector((0, 1, 0)) * -math.sin(t), Vector((math.cos(-0.62), 0, math.sin(-0.62))) * math.sin(t) + Vector((0, 1, 0)) * math.cos(t)) for t in (-1.0, -0.66, -0.33, 0, 0.33, 0.66, 1.0)]
L[4] = {
    "Body": [ball(0.76, (0, 0, 0), 1, 32, 22)] + branches + [ball(0.07, on(k * 2.4, 0.74 * math.cos(y), 0.74 * math.sin(y)), 1, 8, 6) for k, y in enumerate([-0.9 + 0.06 * i for i in range(26)])],
    "Trim": star(0.42, 0.11, on(0.12, 0.8, 0.02), off(0.12, 0.05)) + scallop + stem() + seat(),
    "Glow": polyps + around(12, lambda a, k: ball(0.06, on(a, 0.68, -0.42), 1, 10, 7)),
}

# 5. Прилив: гранёная капля, вокруг три гребня волны с пеной.
def crest(p):
    pts = [(p + t * 0.3, 1.0 + 0.1 * math.sin(t * 0.8), -0.66 + t * 0.1) for t in range(14)]
    return tube([on(a, r, y) for a, r, y in pts], lambda u: (0.03 + 0.1 * math.sin(math.pi * u), 0.05 + 0.19 * math.sin(math.pi * u)), 12)
L[5] = {
    "Body": [lathe([(0.05, -0.94), (0.42, -0.86), (0.68, -0.58), (0.78, -0.2), (0.72, 0.14), (0.54, 0.44), (0.34, 0.72), (0.2, 0.98), (0.1, 1.16)], 36)] + around(8, lambda a, k: tube([on(a + 0.5 * y, 0.79 - 0.05 * abs(y + 0.2) - 0.62 * max(0, y) , y) for y in (-0.5, -0.3, -0.1, 0.1, 0.3, 0.5)], lambda u: 0.026 * math.sin(math.pi * min(1, u + 0.1)) + 0.004, 6)),
    "Trim": [torus(0.6, 0.05, (0, -0.68, 0), 30, 8)] + around(10, lambda a, k: flat([(-0.1, -0.12), (0.1, -0.12), (0.12, 0.02), (0, 0.16), (-0.12, 0.02)], 0.06, on(a, 0.72, -0.52), (math.cos(a), 0, math.sin(a)), (0, 1, 0))) + stem(0.1) + seat(),
    "Spin": [crest(TAU * k / 3) for k in range(3)],
    "Glow": [ball(0.05 + 0.03 * (i % 3), on(TAU * k / 3 + t * 0.3, 1.13 + 0.09 * (i % 2), -0.5 + t * 0.1 + 0.1 * (i % 3 - 1)), 1, 10, 7) for k in range(3) for i, t in enumerate((3, 5, 6.5, 8, 10))] + [torus(0.8, 0.03, (0, -0.2, 0), 40, 6)],
}

# 6. Шторм: катушка Теслы — шар из стальных листов, кольца, электроды и крутящиеся молнии.
def bolt(a, r=1.2, h=1.0):
    zig = [(0.02, 0.66), (0.3, 0.12), (0.1, 0.1), (0.24, -0.66), (-0.22, -0.02), (-0.0, 0.0), (-0.14, 0.66)]
    return flat([(x * h, y * h) for x, y in zig], 0.12, on(a, r, 0.05), (math.cos(a), 0, math.sin(a)), (0, 1, 0))
L[6] = {
    "Body": [ball(0.8, (0, 0, 0), 1, 36, 24)] + around(8, lambda a, k: tube([on(a, 0.81 * math.cos(y), 0.81 * math.sin(y)) for y in [-1.0 + 0.2 * i for i in range(11)]], lambda u: 0.024, 6)),
    "Trim": [torus(0.83, 0.085, (0, 0, 0), 40, 10)] + [torus(0.4 - 0.05 * i, 0.055, (0, 0.72 + 0.12 * i, 0), 26, 8) for i in range(4)] + rivets(12, 0.92, 0, 0.045)
    + around(6, lambda a, k: cone(0.1, 0.34, on(a, 0.56, 0.5), off(a, 0.85), 12, 0.05)) + around(6, lambda a, k: cone(0.09, 0.26, on(a, 0.56, -0.48), off(a, -0.8), 12, 0.05), 0.5) + stem() + seat(),
    "Glow": around(6, lambda a, k: ball(0.085, Vector(on(a, 0.56, 0.5)) + Vector(off(a, 0.85)).normalized() * 0.38, 1, 14, 9)) + around(6, lambda a, k: ball(0.07, Vector(on(a, 0.56, -0.48)) + Vector(off(a, -0.8)).normalized() * 0.3, 1, 12, 8), 0.5) + [torus(0.815, 0.03, (0, 0.24, 0), 40, 6), torus(0.815, 0.03, (0, -0.24, 0), 40, 6)],
    "Spin": [bolt(TAU * k / 4) for k in range(4)],
}

# 7. Мороз: друза кристаллов, сосульки, вокруг кольцо из снежинок.
def crystal(r, h, at, out, twist=0.0):
    way = Vector(out).normalized()
    at = Vector(at)
    return tube([at - way * 0.05, at + way * h * 0.12, at + way * h * 0.72, at + way * h], lambda u: r * 0.82 if u < 0.2 else r if u < 0.9 else 0.01, 6, 0)
def flake(a, r=1.24, size=0.34):
    at, right, up = Vector(on(a, r, 0.05)), Vector((math.cos(a), 0, math.sin(a))), Vector((0, 1, 0))
    out = []
    for k in range(6):
        t = TAU * k / 6
        d = right * math.sin(t) + up * math.cos(t)
        n = right * math.cos(t) - up * math.sin(t)
        out.append(tube([at, at + d * size], lambda u: 0.032, 6))
        for q in (0.5, 0.78):
            for s in (-1, 1):
                out.append(tube([at + d * size * q, at + d * size * (q + 0.24) + n * s * size * 0.24], lambda u: 0.024, 5))
    return out
L[7] = {
    "Body": [lathe([(0.05, -0.98), (0.44, -0.66), (0.74, -0.16), (0.72, 0.16), (0.42, 0.54), (0.1, 0.66)], 9)]
    + [crystal(0.2 + 0.04 * (k % 2), 0.86 - 0.16 * (k % 3), on(TAU * k / 7, 0.4, 0.22), off(TAU * k / 7, 1.0 + 0.4 * (k % 2))) for k in range(7)]
    + [crystal(0.15, 0.55 - 0.1 * (k % 2), on(TAU * k / 8 + 0.3, 0.58, -0.02), off(TAU * k / 8 + 0.3, 0.12)) for k in range(8)]
    + [crystal(0.1, 0.46 - 0.12 * (k % 2), on(TAU * k / 7, 0.5, -0.5), off(TAU * k / 7, -1.6)) for k in range(7)],
    "Trim": stem(0.1) + seat(0.36) + [torus(0.72, 0.05, (0, -0.2, 0), 9, 6)],
    "Glow": [crystal(0.11, 0.62, on(TAU * k / 5 + 0.6, 0.2, 0.42), off(TAU * k / 5 + 0.6, 2.2)) for k in range(5)] + around(9, lambda a, k: ball(0.05, on(a, 0.76, 0.02), 1, 8, 6)),
    "Spin": [m for k in range(6) for m in flake(TAU * k / 6)],
}

# 8. Магма: демон из базальтовых плит — рога, злые светящиеся глаза, оскал и трещины лавы.
plates = []
for ring_, (y, r, n, tilt) in enumerate(((-0.62, 0.52, 7, -0.7), (-0.24, 0.74, 9, -0.2), (0.18, 0.76, 9, 0.2), (0.54, 0.54, 7, 0.75))):
    for k in range(n):
        a = TAU * k / n + ring_ * 0.35
        w = TAU * r / n * 0.44
        plates.append(flat([(-w, -0.15), (-w * 0.6, -0.21), (w * 0.7, -0.19), (w, -0.06), (w * 0.86, 0.17), (0.0, 0.21), (-w * 0.9, 0.14)], 0.2, on(a, r, y), (math.cos(a), 0, math.sin(a)), Vector((0, 1, 0)) + Vector(off(a)) * -tilt))
horns = []
for s in (-1, 1):
    pts = curve([(s * 0.42, 0.5, -0.1), (s * 0.82, 0.62, -0.12), (s * 1.08, 0.92, -0.1), (s * 1.06, 1.3, -0.14), (s * 0.84, 1.56, -0.26)], 5)
    horns.append(tube(pts, lambda u: 0.21 - 0.19 * u, 12))
    horns += [torus(0.01, 0.01, (0, 0, 0), 3, 3)] if False else [tube([pts[i] - (pts[i + 1] - pts[i]) * 0.12, pts[i] + (pts[i + 1] - pts[i]) * 0.12], lambda u, r=0.225 - 0.0092 * i: r, 12) for i in range(3, 17, 3)]
L[8] = {
    "Body": plates + horns,
    "Trim": stem() + seat() + around(5, lambda a, k: cone(0.12, 0.34, on(a, 0.62, -0.02), off(a, 0.1), 5, 0.02), 0.95),
    "Glow": [ball(0.72, (0, -0.02, 0), 1, 26, 18)] + [flat([(-0.2 * s, 0.13), (0.17 * s, -0.02), (0.12 * s, -0.12), (-0.17 * s, -0.08)], 0.1, (s * 0.32, 0.26, -0.84), (1, 0, 0), (0, 1, 0)) for s in (-1, 1)] + [tube([(x, -0.2 + (0.075 if i % 2 else -0.02) + 0.12 * abs(x), -0.9 + 0.35 * x * x) for i, x in enumerate([-0.42 + 0.07 * j for j in range(13)])], lambda u: 0.042, 7)],
}

# 9. Фантом: привидение с хвостиками и фонариком, вокруг огоньки с хвостами.
white, iris, dark, lids = pair(0.24, 0.27, 0.24, -0.6, 0.12)
hem = []
for k in range(9):
    a = TAU * k / 9
    hem.append(tube(curve([on(a, 0.5, -0.42), on(a + 0.08, 0.62, -0.72), on(a + 0.2, 0.58, -0.98), on(a + 0.36, 0.44, -1.16)], 3), lambda u: (0.2 * (1 - u) ** 0.8 + 0.01, 0.14 * (1 - u) + 0.01), 10))
wisps = []
for k in range(6):
    a, y = TAU * k / 6, -0.42 + 0.14 * math.sin(k * 2.1)
    wisps.append(tube([on(a - 0.09 * i, 1.3 - 0.02 * i, y + 0.03 * i) for i in range(8)], lambda u: 0.13 * math.sin(math.pi * min(1, 0.06 + u * 0.96) ** 0.6) ** 1.2 + 0.005, 10))
L[9] = {
    "Body": [lathe([(0.5, -0.52), (0.66, -0.4), (0.7, -0.1), (0.73, 0.2), (0.64, 0.54), (0.46, 0.76), (0.22, 0.88), (0.03, 0.9)], 36)] + hem + lids
    + [tube(curve([(s * 0.6, 0.02, -0.16), (s * 0.92, -0.08, -0.34), (s * 1.02, 0.14, -0.5), (s * 0.94, 0.3, -0.56)], 4), lambda u: 0.17 - 0.07 * u, 12) for s in (-1, 1)] + [ball(0.12, (s * 0.94, 0.33, -0.57), 1, 14, 10) for s in (-1, 1)],
    "Trim": stem(0.1) + seat(0.3) + [torus(0.5, 0.05, (0, 0.76, 0), 28, 8)] + around(5, lambda a, k: cone(0.1, 0.26, on(a, 0.47, 0.78), off(a, 2.6), 8, 0.02)) + around(5, lambda a, k: ball(0.055, on(a, 0.52, 1.06), 1, 10, 7)),
    "White": white,
    "Iris": iris,
    "Dark": dark + [ball(0.13, (0, -0.12, -0.7), 1, 18, 12, (0.9, 1.25, 0.5))],
    "Glow": [ball(0.1, (s * 0.46, 0.02, -0.62), 1, 14, 10, (1.2, 0.7, 0.4)) for s in (-1, 1)] + around(5, lambda a, k: gem(0.09, on(a, 0.55, 0.77), off(a)), 0.63),
    "Spin": wisps,
}

# 10. Бездна: удильщик — фонарик, зубастая пасть, плавники с лучами, светящиеся пятна.
white, iris, dark, lids = pair(0.27, 0.36, 0.34, -0.6, 0.45)
def fin(at, out, up, size, rays=5):
    at, out, up = Vector(at), Vector(out).normalized(), Vector(up).normalized()
    pts = [Vector((0, 0, 0))]
    ribs = []
    for i in range(rays):
        t = -0.9 + 1.8 * i / (rays - 1)
        d = out * math.cos(t) + up * math.sin(t)
        ribs.append(tube([at, at + d * size * (1 - 0.14 * abs(t))], lambda u: 0.05 - 0.035 * u, 7))
        pts.append(d * size * (0.94 - 0.14 * abs(t)))
        if i < rays - 1:
            t2 = t + 0.9 / (rays - 1)
            pts.append((out * math.cos(t2) + up * math.sin(t2)) * size * 0.76)
    n = out.cross(up).normalized() * 0.02
    verts = [tuple(at + p + n) for p in pts] + [tuple(at + p - n) for p in pts]
    m = len(pts)
    return ribs, mesh_of(verts, [tuple(range(m)), tuple(range(m, 2 * m))] + [(k, (k + 1) % m, (k + 1) % m + m, k + m) for k in range(m)])
ribs, webs = [], []
for at, out, up, size in (((0.7, -0.05, 0.05), (1, 0.05, 0.55), (0, 1, 0), 0.62), ((-0.7, -0.05, 0.05), (-1, 0.05, 0.55), (0, 1, 0), 0.62), ((0, 0.05, 0.72), (0, 0.1, 1), (0, 1, 0), 0.8), ((0, 0.7, 0.2), (0, 1, 0.45), (0, -0.4, 1), 0.46)):
    r_, w_ = fin(at, out, up, size)
    ribs += r_
    webs.append(w_)
teeth = []
for k in range(9):
    a = -0.72 + 0.18 * k
    y = -0.2 - 0.12 * math.cos(a * 1.9)
    teeth.append(cone(0.062, 0.24 - 0.03 * (k % 2), on(a, 0.86, y + 0.12), (0, -1, 0.06), 8, 0.008))
    if k < 8:
        teeth.append(cone(0.058, 0.2, on(a + 0.09, 0.84, y - 0.2), (0, 1, 0.04), 8, 0.008))
L[10] = {
    "Body": [ball(0.84, (0, 0, 0), 1, 36, 24, (1, 0.96, 1.04))] + webs + lids,
    "Trim": ribs + stem(0.1) + seat() + [tube(curve([(0, 0.74, -0.24), (0.02, 1.12, -0.5), (0.0, 1.22, -0.92), (0, 0.98, -1.2)], 5), lambda u: 0.06 - 0.025 * u, 10)]
    + [tube([on(a, 0.87, -0.2 - 0.12 * math.cos(a * 1.9) + d) for a in [-0.84 + 0.12 * i for i in range(15)]], lambda u: 0.05, 9) for d in (0.13, -0.2)]
    + [tube([(s * 0.74, 0.12 - 0.13 * i, -0.36 + 0.02 * i), (s * 0.8, 0.02 - 0.13 * i, -0.12)], lambda u: 0.024, 6) for s in (-1, 1) for i in range(3)],
    "Glow": [ball(0.21, (0, 0.86, -1.24), 1, 22, 14)] + [ball(q, on(a, 0.84 * math.cos(p) + 0.02, 0.82 * math.sin(p)), 1, 10, 7) for a, p, q in ((1.5, 0.5, 0.075), (1.9, 0.15, 0.06), (2.3, 0.55, 0.08), (2.7, 0.2, 0.06), (-1.5, 0.5, 0.075), (-1.9, 0.15, 0.06), (-2.3, 0.55, 0.08), (-2.7, 0.2, 0.06), (1.7, -0.4, 0.06), (-1.7, -0.4, 0.06), (2.4, -0.3, 0.07), (-2.4, -0.3, 0.07))],
    "White": white + teeth,
    "Iris": iris,
    "Dark": dark + [ball(0.52, (0, -0.26, -0.44), 1, 20, 12, (1, 0.34, 0.86))],
}

# 11. Кракен: осьминог с присосками на щупальцах, веснушками и пиратской шляпкой-короной.
white, iris, dark, lids = pair(0.29, 0.35, 0.14, -0.6, 0.28)
arms, suckers = [], []
for k in range(8):
    a = TAU * k / 8 + TAU / 16
    s = 1 if k % 2 else -1
    pts = curve([on(a, 0.4, -0.6), on(a, 0.78, -0.9), on(a + 0.1 * s, 1.14, -0.86), on(a + 0.24 * s, 1.36, -0.56), on(a + 0.34 * s, 1.3, -0.3), on(a + 0.26 * s, 1.14, -0.34)], 5)
    arms.append(tube(pts, lambda u: 0.2 * (1 - u) ** 0.75 + 0.035, 12))
    for i in range(6, 22, 3):
        p, q = Vector(pts[i]), Vector(pts[i + 1])
        way = (q - p).normalized()
        down = Vector((0, -1, 0)) if i < 13 else -Vector(off(a)) * -1
        down = (down - way * down.dot(way)).normalized()
        suckers.append(ball((0.2 * (1 - i / 25) ** 0.75 + 0.03) * 0.42, p + down * (0.2 * (1 - i / 25) ** 0.75 + 0.02), 1, 10, 7))
L[11] = {
    "Body": [lathe([(0.42, -0.8), (0.58, -0.68), (0.64, -0.4), (0.7, -0.14), (0.86, 0.14), (0.9, 0.42), (0.8, 0.7), (0.56, 0.92), (0.24, 1.02), (0.03, 1.04)], 38)] + arms + lids,
    "Trim": [ball(q, on(a, 0.88 * math.cos((y - 0.35) * 0.95), y), 1, 12, 8, (1, 1, 1)) for a, y, q in ((1.3, 0.55, 0.11), (1.8, 0.3, 0.08), (2.2, 0.62, 0.12), (2.8, 0.36, 0.09), (-1.3, 0.55, 0.11), (-1.8, 0.3, 0.08), (-2.2, 0.62, 0.12), (-2.8, 0.36, 0.09), (0.28, 0.72, 0.07), (-0.3, 0.76, 0.08))]
    + [tube(curve([(-0.17, -0.3, -0.62), (0, -0.37, -0.68), (0.17, -0.3, -0.62)], 4), lambda u: 0.035, 8)] + stem(0.1) + seat(0.36),
    "White": white,
    "Iris": iris,
    "Dark": dark,
    "Glow": suckers,
}

# 12. Посейдон: корона с большим камнем, жемчугом и волнами, вокруг три трезубца.
def trident(a):
    side = Vector((math.cos(a), 0, math.sin(a)))
    c = Vector(on(a, 1.24, 0))
    up = Vector((0, 1, 0))
    out = [tube([c - up * 0.78, c + up * 0.16], lambda u: 0.045, 10), ball(0.075, c - up * 0.8, 1, 12, 8), ball(0.085, c + up * 0.14, 1, 12, 8)]
    out.append(tube(curve([c + side * -0.27 + up * 0.36, c + side * -0.22 + up * 0.2, c + up * 0.15, c + side * 0.22 + up * 0.2, c + side * 0.27 + up * 0.36], 4), lambda u: 0.045, 9))
    for d, h in ((-0.27, 0.3), (0, 0.52), (0.27, 0.3)):
        out.append(cone(0.05, h, c + side * d + up * 0.34 - (up * 0.18 if d == 0 else up * 0), up, 9, 0.03))
        out.append(flat([(-0.1, 0), (0, 0.05), (0.1, 0), (0, 0.24)], 0.05, c + side * d + up * (0.34 + h - (0.2 if d == 0 else 0.02)), side, up))
    return out
L[12] = {
    "Body": [lathe([(0.5, -0.92), (0.74, -0.88), (0.84, -0.78), (0.8, -0.64), (0.74, -0.56), (0.76, -0.3), (0.82, -0.2), (0.86, -0.06), (0.8, 0.04), (0.7, 0.08)], 44)]
    + around(8, lambda a, k: flat([(-0.27, 0), (0.27, 0), (0.2, 0.2), (0.06, 0.34), (0, 0.72 if k % 2 == 0 else 0.5), (-0.06, 0.34), (-0.2, 0.2)], 0.09, on(a, 0.8, 0.0), (math.cos(a), 0, math.sin(a)), Vector((0, 1, 0)) + Vector(off(a)) * 0.22))
    + around(16, lambda a, k: tube(curve([on(a - 0.16, 0.8, -0.42), on(a - 0.04, 0.84, -0.5), on(a + 0.1, 0.84, -0.36), on(a + 0.2, 0.8, -0.42)], 3), lambda u: 0.03, 7)),
    "Trim": stem(0.11) + seat() + around(8, lambda a, k: ball(0.085, Vector(on(a, 0.8, 0)) + (Vector((0, 1, 0)) + Vector(off(a)) * 0.22).normalized() * (0.78 if k % 2 == 0 else 0.56), 1, 14, 10)) + around(20, lambda a, k: ball(0.05, on(a, 0.85, -0.78), 1, 10, 7)),
    "Glow": [lathe([(0.03, -0.2), (0.4, 0.02), (0.58, 0.2), (0.56, 0.34), (0.38, 0.58), (0.02, 0.66)], 10)] + around(8, lambda a, k: gem(0.15 if k % 2 == 0 else 0.1, on(a, 0.86, -0.1), off(a))),
    "Spin": [m for k in range(3) for m in trident(TAU * k / 3)],
}

# 13. Реликвия: заводной шар с иллюминаторами, вокруг крутится большая шестерня.
def cog(r, teeth, thick, at, out, up, hole=0.0):
    """Шестерня: зубья трапецией; hole — вырез не нужен, середину закрывает ступица."""
    pts = []
    for k in range(teeth):
        a = TAU * k / teeth
        for d, q in ((-0.5, 0.8), (-0.26, 1.0), (0.26, 1.0), (0.5, 0.8)):
            t = a + d * TAU / teeth * 0.86
            pts.append((math.sin(t) * r * q, math.cos(t) * r * q))
    out, up = Vector(out).normalized(), Vector(up)
    side = up.cross(out).normalized()
    return [flat(pts, thick, at, side, up)]


def port(a, y=0.1, r=0.36):
    d = Vector(off(a))
    c = Vector(on(a, 0.86, y))
    side = Vector((math.cos(a), 0, math.sin(a)))
    ring = [c + (side * math.cos(TAU * k / 20) + Vector((0, 1, 0)) * math.sin(TAU * k / 20)) * r for k in range(21)]
    return tube(ring, lambda u: 0.075, 9)


L[13] = {
    "Body": [lathe([(0.4, -0.86), (0.62, -0.8), (0.7, -0.66), (0.66, -0.58), (0.84, -0.4), (0.95, -0.12), (0.97, 0.12), (0.9, 0.4), (0.72, 0.62), (0.74, 0.7), (0.56, 0.86), (0.3, 0.96), (0.05, 0.98)], 40)],
    "Trim": stem(0.12) + seat(0.4) + [torus(0.7, 0.055, (0, -0.62, 0), 34, 8), torus(0.74, 0.055, (0, 0.67, 0), 34, 8)]
    + around(3, lambda a, k: port(a)) + around(14, lambda a, k: ball(0.045, on(a, 0.7, -0.62), 1, 8, 6)) + around(14, lambda a, k: ball(0.045, on(a, 0.76, 0.68), 1, 8, 6))
    + [g for k in range(3) for g in cog(0.3, 9, 0.1, on(TAU * (k + 0.5) / 3, 0.9, 0.34), off(TAU * (k + 0.5) / 3, 0.3), (0, 1, 0))]
    + [g for k in range(3) for g in cog(0.2, 7, 0.1, on(TAU * (k + 0.5) / 3 + 0.36, 0.86, -0.3), off(TAU * (k + 0.5) / 3 + 0.36, -0.3), (0, 1, 0))],
    "Glow": around(3, lambda a, k: ball(0.36, on(a, 0.76, 0.1), 1, 20, 12, (1, 1, 1))) + [gem(0.12, on(TAU * (k + 0.5) / 3, 0.98, 0.37), off(TAU * (k + 0.5) / 3, 0.3)) for k in range(3)],
    "Spin": [torus(1.2, 0.07, (0, -0.02, 0), 48, 8), torus(1.06, 0.045, (0, -0.02, 0), 44, 7)]
    + around(16, lambda a, k: box((0.17, 0.13, 0.2), on(a, 1.31, -0.02), -math.degrees(a), 0.03, "y")) + around(8, lambda a, k: ball(0.055, on(a, 1.13, 0.04), 1, 8, 6)),
}

# 14. Атлантида: мраморный храм-ротонда, внутри горит жемчужина, вокруг бегут золотые волны.
def surf(a):
    side = Vector((math.cos(a), 0, math.sin(a)))
    c, up = Vector(on(a, 1.16, -0.38)), Vector((0, 1, 0))
    pts = [c - side * 0.36 - up * 0.16, c - side * 0.14 + up * 0.02, c + side * 0.02 + up * 0.26, c + side * 0.2 + up * 0.3, c + side * 0.26 + up * 0.14, c + side * 0.14 + up * 0.1]
    return tube(curve(pts, 4), lambda u: 0.085 * (1 - u) ** 0.6 + 0.022, 9)


L[14] = {
    "Body": [lathe([(0.45, -0.92), (0.8, -0.9), (0.86, -0.8), (0.86, -0.7), (0.76, -0.68), (0.76, -0.56), (0.04, -0.55)], 40),
             lathe([(0.04, 0.3), (0.74, 0.31), (0.8, 0.36), (0.8, 0.5), (0.72, 0.52), (0.68, 0.62), (0.5, 0.86), (0.24, 1.0), (0.04, 1.03)], 40)]
    + around(7, lambda a, k: tube([on(a, 0.62, -0.58), on(a, 0.62, -0.1), on(a, 0.62, 0.34)], lambda u: 0.1 - 0.016 * u, 9)),
    "Trim": stem(0.11) + seat(0.42) + [torus(0.86, 0.04, (0, -0.75, 0), 40, 7), torus(0.8, 0.045, (0, 0.43, 0), 40, 7)]
    + around(7, lambda a, k: torus(0.105, 0.035, on(a, 0.62, 0.27), 12, 6)) + around(7, lambda a, k: torus(0.115, 0.035, on(a, 0.62, -0.52), 12, 6))
    + around(7, lambda a, k: tube(curve([on(a, 0.74, 0.55), on(a, 0.64, 0.72), on(a, 0.42, 0.93), on(a, 0.12, 1.04)], 4), lambda u: 0.036, 7))
    + around(14, lambda a, k: ball(0.045, on(a, 0.87, -0.75), 1, 8, 6)),
    "Glow": [ball(0.36, (0, -0.13, 0), 1, 24, 16)] + around(7, lambda a, k: gem(0.09, on(a + TAU / 14, 0.82, 0.43), off(a + TAU / 14))),
    "Spin": [torus(1.16, 0.05, (0, -0.56, 0), 48, 8)] + around(9, lambda a, k: surf(a)),
}

made = {}
SHARP = {"Glow": 28, "White": 60, "Iris": 80, "Dark": 80}
for tier, parts in L.items():
    for name, meshes in parts.items():
        made[f"T{tier}_{name}"] = part(f"T{tier}_{name}", meshes, SHARP.get(name, 38))

# Коготь: три членика с шарнирами, плоское лезвие, зазубрина и жила света по спине.
bone = curve([(0, 0.02, 0), (0, 0.05, -0.36), (0, -0.12, -0.76), (0, -0.5, -1.06), (0, -0.96, -1.18), (0, -1.4, -1.08), (0, -1.74, -0.82), (0, -1.94, -0.46)], 5)
def blade(u):
    if u > 0.86:
        q = (1 - u) / 0.14
        return (0.02 + 0.07 * q, 0.012 + 0.11 * q)
    knuckle = 0.045 * max(0, 1 - abs(u - 0.36) / 0.05) + 0.04 * max(0, 1 - abs(u - 0.68) / 0.05)
    return (0.105 - 0.02 * u + knuckle, 0.16 - 0.04 * u + knuckle)
chrome = [tube(bone, blade, 14), ball(0.21, (0, 0, 0), 1, 20, 14), tube([(-0.27, 0, 0), (0.27, 0, 0)], lambda u: 0.085, 14), ball(0.1, (-0.28, 0, 0), 1, 12, 8), ball(0.1, (0.28, 0, 0), 1, 12, 8)]
chrome += [cone(0.075, 0.36, (0, -1.7, -0.78), (0, 0.75, -0.75), 9, 0.008), cone(0.05, 0.24, (0, -1.32, -0.96), (0, 0.5, 1), 8, 0.008), cone(0.05, 0.22, (0, -0.96, -1.03), (0, 0.4, 1), 8, 0.008)]
for i in (13, 24):
    p = Vector(bone[i])
    chrome += [tube([p - Vector((0.17, 0, 0)), p + Vector((0.17, 0, 0))], lambda u: 0.055, 10)]
made["Claw"] = part("Claw", chrome, 40)
vein = []
for i in range(3, 30):
    p, q = Vector(bone[i]), Vector(bone[i + 1])
    way = (q - p).normalized()
    out = Vector((1, 0, 0)).cross(way)
    out = out if out.dot(p - Vector((0, -0.9, -0.1))) > 0 else -out
    vein.append(p + out * (blade(i / 35)[1] + 0.005))
made["ClawGlow"] = part("ClawGlow", [tube(vein, lambda u: 0.036 * math.sin(math.pi * min(1, u + 0.06)) + 0.006, 8)] + [ball(0.055, (s * 0.37, 0, 0), 1, 10, 7) for s in (-1, 1)], 60)

path = os.path.join(HERE, "models", "lures.glb")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True)
listing = os.path.join(HERE, "models", "manifest.json")
data = json.load(open(listing, encoding="utf-8"))
size = made["Claw"].dimensions
data["lures"] = {**data.get("lures", {}), "category": "social", "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)], "center": [0, 0, 0]}
with open(listing, "w") as f:  # как в harborkit
    json.dump(dict(sorted(data.items())), f, indent=1)
per = {t: sum(len(p.vertices) - 2 for n, o in made.items() if n.startswith(f"T{t}_") for p in o.data.polygons) for t in L}
print("MODEL lures", per, "claw", sum(len(p.vertices) - 2 for p in made["Claw"].data.polygons))

if sys.argv[-1].endswith(".png"):
    BODY = [(206, 178, 96), (150, 122, 92), (214, 112, 62), (246, 96, 116), (30, 150, 190), (104, 116, 144), (168, 222, 252), (58, 44, 50), (124, 92, 224), (30, 52, 112), (152, 56, 184), (255, 196, 48), (58, 138, 118), (250, 246, 236)]
    TRIM = [(150, 96, 52), (232, 208, 160), (255, 206, 120), (255, 236, 214), (180, 250, 244), (60, 66, 84), (240, 250, 255), (30, 24, 30), (220, 190, 255), (40, 150, 170), (255, 176, 96), (255, 236, 170), (226, 154, 66), (255, 200, 60)]
    GLOW = [(190, 255, 90), (90, 240, 200), (120, 236, 255), (255, 226, 130), (200, 255, 255), (255, 230, 70), (150, 226, 255), (255, 110, 20), (210, 160, 255), (90, 255, 226), (255, 130, 210), (60, 190, 255), (90, 255, 236), (40, 255, 186)]
    SPIN = [(96, 200, 70), None, (255, 196, 110), None, (70, 210, 240), (255, 220, 50), (225, 248, 255), None, (190, 130, 255), None, None, (255, 214, 90), (226, 154, 66), (255, 206, 70)]
    looks = {}

    def paint(c, metal=0.0):
        if (c, metal) not in looks:
            m = bpy.data.materials.new("c")
            m.diffuse_color = (*((v / 255) ** 2.2 for v in c), 1)
            m.metallic, m.roughness = metal, 0.25 if metal else 0.5
            looks[(c, metal)] = m
        return looks[(c, metal)]

    for t in L:
        x, y = 6 * 3.7 - ((t - 1) % 7) * 3.7, -((t - 1) // 7) * 5.0
        base = Matrix.Translation((x, 0, y)) @ Matrix.Rotation(-0.3, 4, "Z")
        for name in L[t]:
            o = made[f"T{t}_{name}"]
            c = {"Body": BODY, "Trim": TRIM, "Glow": GLOW, "Spin": SPIN, "Iris": GLOW}.get(name)
            o.data.materials[0] = paint(c[t - 1] if c else ((250, 250, 255) if name == "White" else (14, 12, 26)))
            o.matrix_world = base
        for k in range(3):
            for key, c, metal in (("Claw", (214, 222, 236), 0.9), ("ClawGlow", GLOW[t - 1], 0)):
                o = bpy.data.objects.new("c", made[key].data.copy())
                o.data.materials[0] = paint(c, metal)
                scene.collection.objects.link(o)
                o.matrix_world = base @ Matrix.Translation((0, 0, -1.05)) @ Matrix.Rotation(TAU * k / 3 + 0.5, 4, "Z") @ Matrix.Translation((0, 0.3, 0)) @ Matrix.Rotation(0.5, 4, "X") @ Matrix.Scale(0.72, 4)
    made["Claw"].hide_render = made["ClawGlow"].hide_render = True
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 26.4
    cam.location = (11.1, 30, 4)
    if "close" in sys.argv:  # три персонажа крупно
        cam.data.ortho_scale = 11.4
    cam.rotation_euler = ((Vector((7.4, 0, -5.4)) if 'close' in sys.argv else Vector((11.1, 0, -2.6))) - cam.location).to_track_quat("-Z", "Y").to_euler()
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
    scene.render.resolution_x, scene.render.resolution_y = 1900, 880
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
