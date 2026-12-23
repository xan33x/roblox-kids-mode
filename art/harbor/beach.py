"""Пляж и ближнее море: площадка появления, игрушки в песке, надувные круги, щенок на каяке.

Размеры — как у набросков в src/server/Game/SeaProps.luau; плавающие модели: вода y = 0,
остальные стоят на y = 0. Запуск: python art/harbor/beach.py [имя …]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import MATERIALS, Matrix, Model, Vector, rgb

TAU = math.tau


def circle(center, r, n, a0=0.0, a1=TAU, closed=True):
    c = Vector(center)
    k = n if closed else n - 1
    return [c + Vector((math.cos(a0 + (a1 - a0) * i / k) * r, 0, math.sin(a0 + (a1 - a0) * i / k) * r)) for i in range(n)]


def eyes(m, spots, r, look=(0, 0, -1)):
    """Живые глаза: белок, зрачок, блик."""
    d = Vector(look).normalized()
    for x, y, z in spots:
        at = Vector((x, y, z))
        m.blob(at, (r, r * 1.1, r), "eye", 2)
        m.blob(at + d * r * 0.62, (r * 0.62, r * 0.72, r * 0.5), "black", 2)
        m.blob(at + d * r * 1.02 + Vector((-r * 0.22, r * 0.3, 0)), (r * 0.17,) * 3, "eye", 1)


def spawn_plaza():
    """Площадка появления: круг радиусом 5.3, верх y = 0.4; каменный обод, доски, роза ветров."""
    m = Model("beach", "spawn_plaza", 1024, seed=61, bevel=0.05)
    m.lathe((0, 0, 0), [(5.0, -0.6), (5.0, 0.3)], "wood_dark", 32)
    for i in range(20):  # обод из камней
        a0 = (i + 0.03) / 20 * TAU
        a1 = (i + 0.97) / 20 * TAU
        verts = []
        for a in (a0, a1):
            for r in (4.35, 5.3):
                for y in (-0.6, 0.38 + m.rng.uniform(-0.02, 0.02)):
                    verts.append(Vector((math.cos(a) * r, y, math.sin(a) * r)))
        m.add(verts, [(0, 1, 3, 2), (4, 6, 7, 5), (1, 5, 7, 3), (0, 2, 6, 4), (2, 3, 7, 6), (0, 4, 5, 1)], "stone", verts, smooth=False)
    for i in range(11):  # круглый настил
        z = -4.0 + i * 0.8
        half = math.sqrt(max(0.1, 4.33 ** 2 - max(abs(z) + 0.39, 0.39) ** 2)) if abs(z) < 3.95 else 1.3
        m.box((0, 0.26, z), (half * 2, 0.2, 0.75), "wood", chamfer=0.03)
    m.tube(circle((0, 0.38, 0), 4.34, 40), 0.1, "rope", 6, closed=True)
    for k in range(8):  # роза ветров: восемь двухцветных лучей
        a = k / 8 * TAU
        long, wide = (3.7, 0.62) if k % 2 == 0 else (2.3, 0.45)
        tip = Vector((math.sin(a) * long, 0.37, -math.cos(a) * long))
        for s, mat in ((-1, "v_red" if k == 0 else "navy"), (1, "v_white")):
            b = a + s * math.pi / 8
            side = Vector((math.sin(b) * wide * 1.5, 0.37, -math.cos(b) * wide * 1.5))
            c = Vector((0, 0.44, 0))
            mid = tip * 0.45 + Vector((0, 0.25, 0))
            m.add([c, tip, side, mid], [(0, 3, 2), (3, 1, 2)] if s > 0 else [(0, 2, 3), (3, 2, 1)], mat, [c, tip, side, mid], 0, False)
    m.tube(circle((0, 0.4, 0), 2.75, 36), 0.045, "brass", 5, closed=True)
    m.lathe((0, 0.36, 0), [(0.42, 0), (0.42, 0.08), (0.3, 0.14), (0.05, 0.17)], "brass", 16)
    m.finish(view=(0.3, 1, -1))


def sand_castle():
    """Песочный замок 5.5×5.5: башни, зубцы, ворота, ракушки, флажок."""
    m = Model("beach", "sand_castle", 512, seed=62, bevel=0.06)
    r = m.rng
    m.blob((0, -0.1, 0), (3.5, 0.55, 3.4), "wet_sand", 3, 0.14, 1.2, flat_below=-0.2)
    for s in (-1, 1):
        m.box((s * 1.9, 0.95, 0), (0.5, 1.5, 3.6), "wet_sand", chamfer=0.05)
        m.box((0, 0.95, s * 1.9), (3.6, 1.5, 0.5), "wet_sand", chamfer=0.05)
        for k in (-1, 0, 1):
            m.box((s * 1.9, 1.82, k * 0.75), (0.46, 0.36, 0.4), "wet_sand", chamfer=0.05)
            m.box((k * 0.75, 1.82, s * 1.9), (0.4, 0.36, 0.46), "wet_sand", chamfer=0.05)

    def tower(x, z, rad, h, cone):
        m.lathe((x, 0.1, z), [(rad * 1.18, 0), (rad, 0.3), (rad * 0.94, h - 0.35), (rad * 1.14, h - 0.2), (rad * 1.14, h)], "wet_sand", 14)
        for k in range(6):
            a = k / 6 * TAU
            m.box((x + math.cos(a) * rad * 0.95, h + 0.2, z + math.sin(a) * rad * 0.95), (0.3, 0.3, 0.3), "wet_sand", Matrix.Rotation(-a, 3, "Y"), chamfer=0.04)
        if cone:
            m.lathe((x, h + 0.05, z), [(rad * 0.8, 0), (rad * 0.4, 0.7), (0.04, 1.3)], "wet_sand", 12)

    for x in (-1.9, 1.9):
        for z in (-1.9, 1.9):
            tower(x, z, 0.62, 2.4 + r.uniform(-0.1, 0.2), True)
    tower(0, 0.2, 1.0, 3.6, False)
    m.lathe((0, 3.6, 0.2), [(0.55, 0), (0.5, 0.8), (0.62, 0.9), (0.62, 1.05)], "wet_sand", 12)
    for k, y in ((-0.35, 2.5), (0.35, 2.5), (0, 3.1)):  # окна
        m.blob((k, y, -0.78), (0.12, 0.2, 0.08), "black", 2)
    m.box((0, 0.6, -2.16), (0.8, 0.95, 0.08), "wood_dark")
    m.tube([(math.cos(a) * 0.42, 1.07 + math.sin(a) * 0.42, -2.18) for a in [i / 8 * math.pi for i in range(9)]], 0.09, "barnacle", 6)
    for i in range(9):
        a = i * 0.7
        m.blob((math.cos(a) * 2.75, 0.38, math.sin(a) * 2.75), (0.18, 0.1, 0.15), ("barnacle", "v_rose", "v_white")[i % 3], 2)
    m.tube([(0, 4.5, 0.2), (0, 6.1, 0.2)], 0.05, "wood_dark", 6)
    m.sheet([[(0.03 + 0.95 * c / 5, 6.0 - 0.55 * k * (1 - 0.0 * c) + 0.05 * math.sin(c * 1.4), 0.2 + 0.09 * math.sin(c * 1.5)) for c in range(6)] for k in (0, 0.5, 1)], "cloth_red")
    m.finish()


def sand_bucket():
    """Ведёрко с песком и лопаткой, высота около 2."""
    m = Model("beach", "sand_bucket", 512, seed=63, bevel=0.03)
    m.lathe((0, 0, 0), [(0.62, 0), (0.86, 1.45), (0.95, 1.5), (0.95, 1.62), (0.84, 1.62)], "v_red", 20)
    m.lathe((0, 0.35, 0), [(0.695, 0), (0.715, 0.12)], "v_yellow", 20)
    m.lathe((0, 1.1, 0), [(0.82, 0), (0.84, 0.12)], "v_yellow", 20)
    m.blob((0, 1.55, 0), (0.83, 0.3, 0.83), "wet_sand", 3, 0.12, 2)
    arc = [(math.cos(a) * 0.96, 1.52 + math.sin(a) * 0.35, math.sin(a) * 0.95) for a in [i / 12 * math.pi for i in range(13)]]
    m.tube(arc, 0.06, "v_yellow", 6)
    q = Matrix.Rotation(0.4, 3, "Z") @ Matrix.Rotation(0.2, 3, "X")
    m.tube([q @ Vector((0.1, 1.6, 0)), q @ Vector((0.1, 2.7, 0))], 0.075, "v_blue", 7)
    m.tube([q @ Vector((-0.12, 2.75, 0)), q @ Vector((0.32, 2.75, 0))], 0.09, "v_blue", 7)
    # Звезда на боку.
    c = Vector((0, 0.86, -0.77))
    pts = [c + Vector((0, 0, -0.06))] + [c + Vector((math.sin(i / 10 * TAU), math.cos(i / 10 * TAU), 0)) * (0.27 if i % 2 == 0 else 0.12) for i in range(10)]
    m.add(pts, [(0, 1 + (i + 1) % 10, 1 + i) for i in range(10)], "v_white", pts, 0, False)
    m.finish()


def beach_crab():
    """Весёлый краб шириной около 3, смотрит в −Z."""
    m = Model("beach", "beach_crab", 512, seed=64, bevel=0.02)
    m.fuse("v_crab", [((0, 0.62, 0), (0.95, 0.42, 0.68)), ((0, 0.75, 0.05), (0.75, 0.42, 0.55))], [], 0.05, 4, 700)
    m.fuse("fur_light", [((0, 0.42, -0.08), (0.75, 0.24, 0.58))], [], 0.06, 3, 250)
    for s in (-1, 1):
        m.tube([(s * 0.75, 0.62, -0.35), (s * 1.15, 0.72, -0.6), (s * 1.2, 0.98, -0.85)], [0.13, 0.12, 0.15], "v_crab", 7)
        m.fuse("v_crab", [((s * 1.22, 1.2, -0.92), (0.28, 0.34, 0.2))],
               [[((s * 1.08, 1.4, -0.95), 0.13), ((s * 1.05, 1.72, -1.0), 0.05)], [((s * 1.36, 1.38, -0.95), 0.12), ((s * 1.3, 1.7, -1.02), 0.05)]], 0.035, 2, 350)
        for k in range(3):
            z = -0.1 + k * 0.32
            m.tube([(s * 0.7, 0.5, z), (s * 1.2, 0.72 - k * 0.04, z + 0.12 * k), (s * 1.5, 0.02, z + 0.2 * k)], [0.1, 0.085, 0.03], "v_crab", 6)
        m.tube([(s * 0.25, 1.0, -0.35), (s * 0.3, 1.4, -0.45)], 0.055, "v_crab", 6)
    eyes(m, [(-0.3, 1.52, -0.47), (0.3, 1.52, -0.47)], 0.18)
    smile = [(x, 0.62 + 0.5 * x * x, -0.69 + 0.25 * x * x) for x in (-0.28, -0.14, 0, 0.14, 0.28)]
    m.tube(smile, [0.015, 0.03, 0.034, 0.03, 0.015], "black", 5)
    m.finish(view=(0.5, 0.5, -1.2))


def inflated(r, g, b):
    """Надувной винил: низ насыщеннее, верх светлее, морщинки у шва, блеск."""
    top = rgb(min(255, r + 26), min(255, g + 26), min(255, b + 26))
    low = rgb(int(r * 0.78), int(g * 0.72), int(b * 0.8))

    def make(n):
        up = n.step(-0.9, 0.8, n.axis(n.normal, 2))
        c = n.mix(up, low, top)
        # Морщины там, где поверхность стоит вертикально: рядом со швом винил стянут.
        side = n.step(0.45, 0.05, n.math("ABSOLUTE", n.axis(n.normal, 2)))
        fold = n.noise(n.scale(n.pos, (2.6, 2.6, 0.5)), 2.2, 3)
        h = n.math("MULTIPLY", side, fold)
        return n.mix(n.math("MULTIPLY", n.math("MULTIPLY", side, n.step(0.5, 0.7, fold)), 0.25), c, low), 0.13, 0.0, h, 0.05
    return make


MATERIALS.update({
    "i_red": inflated(236, 46, 48), "i_white": inflated(248, 248, 246), "i_pink": inflated(255, 92, 162),
    "i_rose": inflated(255, 160, 204), "i_yellow": inflated(255, 206, 40), "i_blue": inflated(40, 132, 236),
    "i_teal": inflated(40, 200, 196), "i_dough": inflated(232, 166, 88), "i_glaze": inflated(255, 110, 176),
    "i_green": inflated(96, 206, 80), "i_clear": inflated(196, 232, 250),
})


def valve(m, at, normal, k=1.0, cap="i_yellow"):
    """Клапан: круглая нашивка, ниппель, крышка на хвостике."""
    at, n = Vector(at), Vector(normal).normalized()
    side = n.cross(Vector((0.3, 1, 0.2))).normalized()
    m.tube([at - n * 0.02 * k, at + n * 0.03 * k], [0.2 * k, 0.18 * k], "i_clear", 10)
    m.tube([at, at + n * 0.14 * k], [0.09 * k, 0.075 * k], "i_clear", 8)
    m.tube([at + n * 0.12 * k, at + n * 0.2 * k], [0.095 * k, 0.085 * k], cap, 8)
    m.tube([at + n * 0.15 * k, at + n * 0.13 * k + side * 0.17 * k, at + n * 0.03 * k + side * 0.17 * k], 0.02 * k, cap, 4)


def swim_ring():
    """Полосатый надувной круг радиусом 1.6: сварной шов, леер на петлях, клапан, две ручки."""
    m = Model("beach", "swim_ring", 512, seed=65, bevel=0.02)
    seg, sides = 5, 14
    for k in range(8):  # дольки тора с общими границами — без щелей и нахлёстов
        verts, faces = [], []
        for i in range(seg + 1):
            a = (k + i / seg) / 8 * TAU
            puff = 0.62 + 0.035 * math.sin(i / seg * math.pi)  # между перетяжками раздуто
            for q in range(sides):
                b = q / sides * TAU
                rad = 1.6 + math.cos(b) * puff
                verts.append(Vector((math.cos(a) * rad, 0.3 + math.sin(b) * puff, math.sin(a) * rad)))
        for i in range(seg):
            for q in range(sides):
                n = (q + 1) % sides
                faces.append((i * sides + q, i * sides + n, (i + 1) * sides + n, (i + 1) * sides + q))
        m.add(verts, faces, "i_red" if k % 2 == 0 else "i_white", verts, 0)
    m.tube(circle((0, 0.3, 0), 2.235, 32), 0.035, "i_white", 4, closed=True)
    m.tube(circle((0, 0.3, 0), 0.965, 20), 0.03, "i_white", 4, closed=True)
    rope = []
    for i in range(48):
        a = i / 48 * TAU
        r = 2.3 + 0.1 * abs(math.sin(a * 4))
        rope.append((math.cos(a) * r, 0.42 - 0.16 * abs(math.sin(a * 4)), math.sin(a) * r))
    m.tube(rope, 0.055, "rope", 5, closed=True)
    for k in range(8):  # петли леера стоят на белых полосах
        q = Matrix.Rotation(-k / 8 * TAU, 3, "Y")
        m.box(q @ Vector((2.25, 0.42, 0)), (0.14, 0.2, 0.3), "i_blue", q, chamfer=0.04)
    for s in (-1, 1):  # ручки сверху
        a = s * 0.5 + 0.39
        c, t = Vector((math.cos(a), 0, math.sin(a))) * 1.6, Vector((-math.sin(a), 0, math.cos(a)))
        m.tube([c + t * x + Vector((0, y, 0)) for x, y in ((-0.34, 0.88), (-0.24, 1.08), (0.24, 1.08), (0.34, 0.88))], 0.065, "i_blue", 6)
    valve(m, (math.cos(2.75) * 1.45, 0.92, math.sin(2.75) * 1.45), (0, 1, 0))
    m.finish(view=(0.6, 0.8, -1))


def donut_ring():
    """Круг-пончик: пышное тесто, толстая глазурь с потёками, посыпка, надкус, клапан."""
    m = Model("beach", "donut_ring", 512, seed=66, bevel=0.02)
    r = m.rng
    m.tube(circle((0, 0.3, 0), 1.65, 32), [0.66 + 0.025 * math.sin(i * 1.3) for i in range(32)], "i_dough", 12, closed=True)
    m.tube(circle((0, 0.28, 0), 2.33, 32), 0.035, "i_dough", 4, closed=True)
    n, grid = 48, []

    def reach(a):  # как низко стекла глазурь
        return 1.0 + 0.2 * max(0, math.sin(a * 7)) ** 0.7 + 0.1 * math.sin(a * 11 + 1)

    for i in range(9):
        t, row = i / 8, []
        for k in range(n + 1):
            a = k / n * TAU
            b = (-1.2 + 2.4 * t) * reach(a)
            swell = 0.75 if 0 < i < 8 else 0.67  # край подвёрнут к тесту
            row.append((math.cos(a) * (1.65 + math.sin(b) * swell), 0.3 + math.cos(b) * swell, math.sin(a) * (1.65 + math.sin(b) * swell)))
        grid.append(row)
    verts = [Vector(p) for row in grid for p in row]
    faces = [(j * (n + 1) + c, j * (n + 1) + c + 1, (j + 1) * (n + 1) + c + 1, (j + 1) * (n + 1) + c) for j in range(8) for c in range(n)]
    f = faces[4 * n]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).y < 0:
        faces = [tuple(reversed(q)) for q in faces]
    m.add(verts, faces, "i_glaze", verts, 0)
    for i in range(44):  # посыпка: короткие толстые палочки
        a, b = i / 44 * TAU + r.uniform(-0.06, 0.06), r.uniform(-0.85, 0.85)
        nrm = Vector((math.cos(a) * math.sin(b), math.cos(b), math.sin(a) * math.sin(b)))
        at = Vector((math.cos(a) * 1.65, 0.3, math.sin(a) * 1.65)) + nrm * 0.78
        d = nrm.cross(Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1)))).normalized() * 0.13
        m.tube([at - d * 1.2, at - d * 0.9, at + d * 0.9, at + d * 1.2], [0.02, 0.06, 0.06, 0.02], r.choice(("i_white", "i_yellow", "i_blue", "i_teal", "i_green")), 5)
    valve(m, (-1.05, 0.12, -0.32), (0.9, 0.3, 0.3), 0.9, "i_blue")
    m.finish(view=(0.6, 0.8, -1))


def flamingo():
    """Надувной фламинго высотой около 6: швы, перья рядами, ресницы, подстаканник с коктейлем."""
    m = Model("beach", "flamingo", 1024, seed=67, bevel=0.02)
    m.tube(circle((0, 0.4, 0), 2.2, 32), [0.85 + 0.02 * math.sin(i * 1.57) for i in range(32)], "i_pink", 13, closed=True)
    m.tube(circle((0, 0.4, 0), 3.06, 36), 0.045, "i_rose", 4, closed=True)
    for k in range(10):  # складки-перетяжки камеры
        a = (k + 0.5) / 10 * TAU
        d = Vector((math.cos(a), 0, math.sin(a)))
        m.tube([d * (2.2 + 0.862 * math.cos(b)) + Vector((0, 0.4 + 0.862 * math.sin(b), 0)) for b in [0.15 + 2.6 * i / 6 for i in range(7)]], 0.022, "i_rose", 3, caps=False)
    neck = [(0, 0.9, -2.2), (0, 2.0, -2.75), (0, 3.1, -2.7), (0, 4.0, -2.2), (0, 4.8, -1.75), (0, 5.5, -1.9), (0, 5.85, -2.4)]
    smooth = []
    for i in range(25):
        f = i / 24 * (len(neck) - 1)
        k = min(int(f), len(neck) - 2)
        f -= k
        p = [Vector(neck[j]) for j in (max(k - 1, 0), k, k + 1, min(k + 2, len(neck) - 1))]
        smooth.append(0.5 * (2 * p[1] + (p[2] - p[0]) * f + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f * f + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f ** 3))
    radii = [0.74 - 0.26 * min(1, i / 14) for i in range(25)]
    m.tube(smooth, radii, "i_pink", 12)
    for s in (-1, 1):  # шов по бокам шеи
        m.tube([p + Vector((s * (w + 0.01), 0, 0)) for p, w in zip(smooth[1:23], radii[1:23])], 0.03, "i_rose", 4)
    m.blob((0, 5.75, -2.65), (0.68, 0.66, 0.8), "i_pink", 3)
    m.tube([(0, 5.65, -3.15), (0, 5.5, -3.65), (0, 5.2, -3.95)], [0.43, 0.35, 0.26], "i_white", 10)
    m.tube([(0, 5.24, -3.93), (0, 4.95, -4.05), (0, 4.62, -3.96)], [0.27, 0.21, 0.05], "black", 10)
    for s in (-1, 1):
        m.tube([(s * 0.42, 5.55, -3.2), (s * 0.34, 5.38, -3.62), (s * 0.2, 5.08, -3.95)], 0.025, "black", 4)
        m.blob((s * 0.6, 5.55, -2.85), (0.1, 0.13, 0.17), "i_rose", 2)
        for j in range(3):  # ресницы
            m.tube([(s * 0.6, 6.12, -2.98 + j * 0.07), (s * (0.72 + 0.03 * j), 6.3 + 0.03 * j, -3.08 + j * 0.13)], [0.035, 0.008], "black", 4)
    eyes(m, [(-0.52, 5.97, -2.98), (0.52, 5.97, -2.98)], 0.22, (0, 0, -1))
    for s in (-1, 1):  # крылья: два ряда надутых перьев
        for row, y, count in ((0, 1.3, 4), (1, 0.85, 3)):
            for k in range(count):
                m.blob((s * (2.72 + 0.14 * row + 0.07 * k), y - k * 0.1, -0.75 + 0.4 * row + k * 0.68), (0.28, 0.44 - k * 0.04, 0.72), "i_rose" if (k + row) % 2 == 0 else "i_white", 2)
    for k in range(-2, 3):
        m.tube([(k * 0.24, 0.9, 2.5), (k * 0.5, 1.8, 3.05 - abs(k) * 0.08), (k * 0.78, 2.5 - 0.2 * abs(k), 2.85)], [0.36, 0.3, 0.1], "i_rose" if k % 2 == 0 else "i_white", 8)
    # Подстаканник на борту: кокос с трубочкой и зонтиком.
    c = Vector((-1.75, 1.2, 1.35))
    m.lathe(c + Vector((0, -0.12, 0)), [(0.42, 0), (0.46, 0.22), (0.4, 0.26)], "i_white", 12)
    m.blob(c + Vector((0, 0.35, 0)), (0.36, 0.34, 0.36), "coconut", 2)
    m.lathe(c + Vector((0, 0.56, 0)), [(0.27, 0), (0.27, 0.05)], "i_white", 10)
    m.tube([c + Vector((0.05, 0.5, 0.05)), c + Vector((0.2, 1.05, 0.12)), c + Vector((0.4, 1.12, 0.2))], 0.035, "i_red", 5)
    m.lathe(c + Vector((-0.14, 0.92, -0.05)), [(0.34, 0), (0.18, 0.12), (0.02, 0.2)], "i_yellow", 8)
    m.tube([c + Vector((-0.05, 0.5, 0)), c + Vector((-0.14, 1.12, -0.05))], 0.015, "i_white", 4)
    valve(m, (1.35, 1.24, 1.55), (0.1, 1, 0.1), 1.2)
    m.finish(view=(0.9, 0.35, -1.1))


def beach_ball():
    """Мяч диаметром 1.8: шесть долек, сварные швы, звёзды на белых, клапан."""
    m = Model("beach", "beach_ball", 512, seed=68, bevel=0.02)
    colors, R, c = ("i_red", "i_white", "i_blue", "i_white", "i_yellow", "i_white"), 0.9, Vector((0, 0.55, 0))
    q = Matrix.Rotation(0.5, 3, "X") @ Matrix.Rotation(0.3, 3, "Z")

    def on(a, b, r=R):
        return c + q @ (Vector((math.sin(b) * math.cos(a), math.cos(b), math.sin(b) * math.sin(a))) * r)

    for g, mat in enumerate(colors):
        verts, faces, rows, cols = [], [], 12, 5
        for i in range(rows):
            b = (0.04 + 0.92 * i / (rows - 1)) * math.pi
            for k in range(cols):
                puff = R * (1 + 0.012 * math.sin(k / (cols - 1) * math.pi))
                verts.append(on((g + k / (cols - 1)) / 6 * TAU, b, puff))
        for i in range(rows - 1):
            for k in range(cols - 1):
                j = i * cols + k
                faces.append((j, j + 1, j + cols + 1, j + cols))
        m.add(verts, faces, mat, verts, 0)
        m.tube([on(g / 6 * TAU, (0.08 + 0.84 * i / 10) * math.pi, R + 0.004) for i in range(11)], 0.016, "i_white", 4, caps=False)
        if mat == "i_white":  # звезда на белой дольке
            a0 = (g + 0.5) / 6 * TAU
            pts = []
            for i in range(10):
                w = (0.2 if i % 2 == 0 else 0.09)
                pts.append(on(a0 + math.sin(i / 10 * TAU) * w * 1.1, math.pi / 2 - math.cos(i / 10 * TAU) * w * 1.1, R * 1.02))
            star = [on(a0, math.pi / 2, R * 1.024)] + pts
            f = [(0, 1 + i, 1 + (i + 1) % 10) for i in range(10)]
            if (star[f[0][1]] - star[0]).cross(star[f[0][2]] - star[0]).dot(star[0] - c) < 0:
                f = [tuple(reversed(x)) for x in f]
            m.add(star, f, ("i_red", "i_teal", "i_pink")[g // 2], star, 0)
    for s in (-1, 1):
        m.blob(c + q @ Vector((0, s * R * 0.985, 0)), (0.17, 0.06, 0.17), "i_white", 2)
    up = q @ Vector((0, 1, 0))
    valve(m, c + up * (R + 0.03), up, 0.6, "i_red")
    m.finish()


def dog_kayak():
    """Щенок в спасательном жилете на каяке длиной 7, нос в −Z."""
    m = Model("beach", "dog_kayak", 1024, seed=69, bevel=0.03)
    seg, stations, verts, faces = 16, 19, [], []
    for i in range(stations):
        t = -1 + 2 * i / (stations - 1)
        w, lift = 0.9 * (1 - abs(t) ** 2.6) + 0.03, 0.5 * abs(t) ** 3
        for k in range(seg):
            a = k / seg * TAU
            verts.append((math.cos(a) * w, 0.35 + lift + math.sin(a) * (0.26 if math.sin(a) > 0 else 0.55) * (1 - 0.75 * abs(t) ** 3), t * 3.6))
    for i in range(stations - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + q, i * seg + q))
    faces += [tuple(range(seg)), tuple(reversed([(stations - 1) * seg + k for k in range(seg)]))]
    m.add(verts, faces, "v_yellow", verts, 0)
    m.tube([(p.x * 0.72, 0.62, p.z * 1.15 + 0.1) for p in circle((0, 0, 0), 0.9, 24)], 0.09, "black", 7, closed=True)
    m.lathe((0, 0.56, 0.1), [(0.62, 0), (0.62, 0.05)], "black", 16)
    for z in (-2.2, 2.3):  # багажные резинки
        for s in (-1, 1):
            m.tube([(s * 0.5, 0.72, z - 0.35), (0, 0.76, z), (-s * 0.5, 0.72, z + 0.35)], 0.035, "black", 5)
    for s in (-1, 1):
        m.tube([(s * 0.93, 0.42, -1.6), (s * 0.95, 0.42, 0), (s * 0.93, 0.42, 1.6)], 0.05, "v_red", 5)
    # Щенок.
    m.fuse("fur", [((0, 1.25, 0.2), (0.52, 0.62, 0.5)), ((0, 2.45, -0.05), (0.52, 0.48, 0.47)), ((0, 2.02, 0.05), (0.36, 0.3, 0.33))],
           [[((s * 0.4, 1.6, 0.05), 0.17), ((s * 0.68, 1.42, -0.35), 0.15), ((s * 0.62, 1.55, -0.72), 0.16)] for s in (-1, 1)]
           + [[((0, 0.95, 0.6), 0.13), ((0.15, 1.35, 1.0), 0.12), ((0.25, 1.75, 0.95), 0.06)]], 0.045, 4, 1500)
    m.fuse("fur_light", [((0, 2.28, -0.5), (0.27, 0.2, 0.24)), ((0, 2.12, -0.42), (0.2, 0.14, 0.2))], [], 0.035, 3, 350)
    m.blob((0, 2.4, -0.74), (0.11, 0.08, 0.07), "black", 2)
    m.tube([(-0.13, 2.17, -0.63), (0, 2.12, -0.69), (0.13, 2.17, -0.63)], 0.018, "black", 5)
    m.blob((0.02, 2.05, -0.62), (0.075, 0.1, 0.03), "v_pink", 2)
    eyes(m, [(-0.21, 2.58, -0.43), (0.21, 2.58, -0.43)], 0.105)
    for s in (-1, 1):
        m.fuse("fur", [((s * 0.54, 2.42, 0.0), (0.12, 0.34, 0.2)), ((s * 0.46, 2.66, 0.0), (0.12, 0.14, 0.16))], [], 0.045, 3, 220)
    m.fuse("v_orange", [((0, 1.32, 0.18), (0.6, 0.5, 0.57))], [[((-0.3, 1.75, 0.1), 0.2), ((0.3, 1.75, 0.1), 0.2)]], 0.05, 3, 600)
    for y in (1.2, 1.5):
        m.tube([(p.x * 0.61, y, p.z * 0.58 + 0.18) for p in circle((0, 0, 0), 1.0, 20)], 0.045, "black", 5, closed=True)
        m.box((0, y, -0.42), (0.2, 0.13, 0.08), "v_white", chamfer=0.02)
    m.lathe((0, 2.78, -0.02), [(0.44, 0), (0.45, 0.08), (0.36, 0.28), (0.14, 0.38), (0.03, 0.4)], "v_red", 14)
    m.blob((0, 2.82, -0.48), (0.32, 0.045, 0.3), "v_red", 2)
    a, b = Vector((-2.1, 1.05, -0.85)), Vector((2.1, 2.0, -0.85))  # весло
    m.tube([a, b], 0.055, "wood_white", 7)
    for end, s in ((a, -1), (b, 1)):
        d = (b - a).normalized() * s
        m.blob(end + d * 0.35, (0.46, 0.24, 0.05), "v_red", 2)
    m.finish(view=(0.9, 0.5, -1.1))


def parasol():
    """Пляжный зонт высотой около 7.6, купол радиусом 3.4."""
    m = Model("beach", "parasol", 512, seed=70, bevel=0.02)
    m.tube([(0, -0.5, 0), (0, 7.5, 0)], 0.09, "wood_white", 8)
    m.blob((0, 0, 0), (0.8, 0.28, 0.8), "wet_sand", 2, 0.2, 1.5, flat_below=-0.15)
    m.lathe((0, 7.45, 0), [(0.14, 0), (0.18, 0.12), (0.1, 0.28), (0.02, 0.34)], "v_yellow", 10)
    for g in range(8):
        grid = []
        for r, y in ((0.02, 7.5), (1.2, 7.28), (2.4, 6.75), (3.4, 5.95)):
            row = []
            for c in range(5):
                a, sag = (g + c / 4) / 8 * TAU, math.sin(c / 4 * math.pi)
                row.append((math.cos(a) * r * (1 - 0.05 * sag), y - 0.09 * sag * r / 3.4, math.sin(a) * r * (1 - 0.05 * sag)))
            grid.append(row)
        grid.append([(p[0] * 1.005, p[1] - 0.18 - 0.24 * math.sin(c / 4 * math.pi), p[2] * 1.005) for c, p in enumerate(grid[-1])])
        m.sheet(grid, "cloth_red" if g % 2 == 0 else "cloth_white")
        a = g / 8 * TAU
        m.tube([(0, 6.2, 0), (math.cos(a) * 1.6, 6.95, math.sin(a) * 1.6)], 0.03, "steel", 4)
        m.tube([(0, 7.35, 0), (math.cos(a) * 1.6, 7.0, math.sin(a) * 1.6), (math.cos(a) * 3.36, 5.93, math.sin(a) * 3.36)], 0.03, "steel", 4)
    m.finish(view=(0.8, 0.15, -1.1))


def lounger():
    """Деревянный лежак 2.4×6 с матрасом и полотенцем, изголовье в +Z."""
    m = Model("beach", "lounger", 512, seed=71, bevel=0.03)
    back = Matrix.Rotation(-0.6, 3, "X")
    for s in (-1, 1):
        m.box((s * 1.1, 1.0, -0.4), (0.18, 0.26, 5.2), "oak", chamfer=0.03)
        for z in (-2.6, 1.6):
            m.box((s * 1.05, 0.45, z), (0.2, 1.1, 0.24), "oak", chamfer=0.03)
        m.box(Vector((s * 0.95, 1.12, 1.0)) + back @ Vector((0, 0, 1.2)), (0.14, 0.18, 2.5), "oak", back, chamfer=0.03)
    for i in range(8):
        m.box((0, 1.12, -2.8 + i * 0.5), (2.2, 0.1, 0.38), "oak", chamfer=0.02)
    for i in range(3):  # матрас из мягких валиков
        m.box((0, 1.33, -2.35 + i * 1.18), (1.95, 0.36, 1.14), "cloth_white" if i % 2 else "cloth_red", chamfer=0.13)
    for i in range(2):
        m.box(Vector((0, 1.33, 1.0)) + back @ Vector((0, 0.05, 0.62 + i * 1.16)), (1.95, 0.36, 1.12), "cloth_red" if i else "cloth_white", back, chamfer=0.13)
    m.box(Vector((0, 1.5, 1.0)) + back @ Vector((0, 0.32, 1.95)), (1.4, 0.34, 0.6), "v_teal", back, chamfer=0.14)
    m.sheet([[(x, y + 0.02 * math.sin(x * 9), z) for x in [-0.55 + 1.1 * k / 6 for k in range(7)]]
             for y, z in ((1.56, -1.2), (1.56, -2.0), (1.55, -2.85), (1.2, -3.0), (0.5, -3.02))], "v_teal")
    m.finish(view=(1, 0.6, -1))


def starfish():
    """Морская звезда на песке, размах 1.7."""
    m = Model("beach", "starfish", 512, seed=72, bevel=0.02)
    m.fuse("coral_brain", [((0, 0.14, 0), (0.34, 0.18, 0.34))],
           [[((0, 0.14, 0), 0.2), ((math.sin(k / 5 * TAU) * 0.8, 0.07, math.cos(k / 5 * TAU) * 0.8), 0.07)] for k in range(5)], 0.035, 3, 700)
    for k in range(5):
        for t in (0.25, 0.42, 0.58, 0.72):
            a = k / 5 * TAU
            m.blob((math.sin(a) * t, 0.36 - t * 0.28, math.cos(a) * t), (0.035, 0.03, 0.035), "v_white", 1)
    m.finish(view=(0.4, 1, -0.8))


ALL = [spawn_plaza, sand_castle, sand_bucket, beach_crab, swim_ring, donut_ring, flamingo, beach_ball,
       dog_kayak, parasol, lounger, starfish]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
