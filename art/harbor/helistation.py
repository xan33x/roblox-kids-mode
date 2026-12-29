"""Спасательная станция на дальнем гребне и вертолётная площадка при ней.

/opt/homebrew/bin/blender -b -P art/harbor/helistation.py -- helistation
Ноль — середина площадки, y = 0 — её верх. Здание справа (+X), панорамными окнами на −Z: туда, где
залив уходит за скалы. Стоит в 450 студах от берега, поэтому крупные формы важнее мелочей.
Стёкла, мачтовые и посадочные огни ставит игра (server/Game/HeliStation): ночью они горят.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit as kit  # noqa: E402
from harborkit import Matrix, Model, rgb  # noqa: E402

R = 17.5  # площадка
LOW = -30.0  # докуда уходят опоры: склон неровный


def concrete(light, dark):
    def paint(n):
        c, rough, metal, h, depth = kit.stone(n, light, dark, 0.0, 0.5)
        # Потёки сверху вниз и швы опалубки.
        streak = n.step(0.5, 0.78, n.noise(n.scale(n.pos, (1.1, 1.1, 0.07)), 1.3, 5))
        c = n.mix(n.math("MULTIPLY", streak, 0.45), c, tuple(k * 0.42 for k in dark[:3]) + (1,))
        line = n.step(0.965, 0.99, n.math("ABSOLUTE", n.math("SINE", n.math("MULTIPLY", n.height(), 1.4))))
        c = n.mix(n.math("MULTIPLY", line, 0.35), c, dark)
        return c, rough, metal, n.math("SUBTRACT", h, n.math("MULTIPLY", line, 0.4)), 0.07

    return paint


kit.MATERIALS.update({
    "concrete": concrete(rgb(188, 186, 180), rgb(138, 137, 134)),
    "concrete_dark": concrete(rgb(128, 127, 125), rgb(88, 88, 90)),
    "deck": lambda n: kit.stone(n, rgb(92, 95, 100), rgb(66, 69, 75), 0.0, 0.8),
    "mark": lambda n: kit.flat(n, rgb(240, 240, 234), 0.6, 0, 0.35),
    "mark_yellow": lambda n: kit.flat(n, rgb(244, 186, 40), 0.6, 0, 0.35),
    "mark_red": lambda n: kit.flat(n, rgb(206, 48, 38), 0.55, 0, 0.35),
    "frame": lambda n: kit.painted_metal(n, rgb(46, 52, 60), 0.15),
    "orange": lambda n: kit.painted_metal(n, rgb(226, 104, 34), 0.25),
})


def ring(m, r0, r1, y, mat, count, skip=None):
    """Плоское кольцо-разметка."""
    for i in range(count):
        if skip and skip(i):
            continue
        a, b = i / count * math.tau, (i + 1) / count * math.tau
        p = [(math.cos(t) * r, y, math.sin(t) * r) for r, t in ((r0, a), (r1, a), (r1, b), (r0, b))]
        m.add(p, [(0, 1, 2, 3)], mat, p)


def octagon(m, r, y0, y1, mat, taper=1.0):
    n = 8
    low = [(math.cos((i + 0.5) / n * math.tau) * r * taper, y0, math.sin((i + 0.5) / n * math.tau) * r * taper) for i in range(n)]
    top = [(math.cos((i + 0.5) / n * math.tau) * r, y1, math.sin((i + 0.5) / n * math.tau) * r) for i in range(n)]
    faces = [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)] + [tuple(range(n, 2 * n))[::-1], tuple(range(n))]
    m.add(low + top, faces, mat, low + top, smooth=False)


def rail(m, points, high=1.7, step=3.0):
    """Перила: стойки и две трубы."""
    for a, b in zip(points, points[1:]):
        long = math.dist(a, b)
        count = max(1, round(long / step))
        for k in (0.55, 1.0):
            m.tube([(a[0], a[1] + high * k, a[2]), (b[0], b[1] + high * k, b[2])], 0.1, "frame", 4)
        for i in range(count + 1):
            t = i / count
            x, y, z = (a[j] + (b[j] - a[j]) * t for j in range(3))
            m.tube([(x, y, z), (x, y + high, z)], 0.09, "frame", 4)


def turn(x=0.0, y=0.0, z=0.0):
    """Поворот в осях игры."""
    return Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(z, 3, "Z")


def helistation():
    m = Model("harbor", "helistation", tex=2048, seed=5, bevel=0.12)
    # Площадка: плита, под ней балки и опоры в склон, вокруг защитная сетка.
    octagon(m, R, -1.5, 0, "deck")
    octagon(m, R + 0.5, -1.9, -0.35, "concrete", 0.97)
    octagon(m, R - 3, -4.4, -1.9, "concrete_dark", 0.72)
    for i in range(8):
        a = (i + 0.5) / 8 * math.tau
        x, z = math.cos(a) * 11.5, math.sin(a) * 11.5
        m.tube([(x * 0.86, LOW, z * 0.86), (x, -2.5, z)], [1.7, 1.25], "concrete", 8)
        b = (i + 1.5) / 8 * math.tau
        m.tube([(x * 0.95, -13, z * 0.95), (math.cos(b) * 10.9, -13, math.sin(b) * 10.9)], 0.6, "concrete_dark", 6)
        p, q = (math.cos(a) * R, -0.6, math.sin(a) * R), (math.cos(b) * R, -0.6, math.sin(b) * R)
        p2, q2 = [tuple(v * k + (0.7 if j == 1 else 0) for j, (v, k) in enumerate(zip(o, (1.12, 1, 1.12)))) for o in (p, q)]
        if i not in (7,):  # со стороны здания сетки нет
            for t in range(7):
                u = t / 6
                m.tube([tuple(p[j] + (q[j] - p[j]) * u for j in range(3)), tuple(p2[j] + (q2[j] - p2[j]) * u for j in range(3))], 0.07, "frame", 3)
            m.tube([p2, q2], 0.12, "orange", 4)
            m.tube([tuple((p[j] + p2[j]) / 2 for j in range(3)), tuple((q[j] + q2[j]) / 2 for j in range(3))], 0.07, "frame", 3)
    ring(m, 14.9, 15.7, 0.05, "mark", 48)
    ring(m, 8.6, 9.8, 0.05, "mark_yellow", 40)
    for i in range(8):  # красно-белая кромка
        a = (i + 0.5) / 8 * math.tau
        b = a + math.tau / 8
        for t in range(6):
            u, v = t / 6, (t + 1) / 6
            p = [(math.cos(a) * r * (1 - w) + math.cos(b) * r * w, 0.05, math.sin(a) * r * (1 - w) + math.sin(b) * r * w) for r, w in ((R - 0.9, u), (R - 0.1, u), (R - 0.1, v), (R - 0.9, v))]
            m.add(p, [(0, 1, 2, 3)], "mark_red" if t % 2 else "mark", p)
    for x in (-2.6, 2.6):
        m.box((x, 0.05, 0), (1.5, 0.06, 9), "mark")
    m.box((0, 0.05, 0), (3.8, 0.06, 1.5), "mark")

    # Здание: цоколь в склоне, первый этаж, второй нависает окнами вперёд, крыша.
    x0, x1 = 18.5, 52.0
    mid, long = (x0 + x1) / 2, x1 - x0
    m.box((mid, LOW / 2 - 0.6, 1), (long - 2, -LOW - 1.2, 17), "concrete_dark", chamfer=0.3)
    for i in range(5):  # контрфорсы
        m.box((x0 + 3 + i * (long - 6) / 4, LOW / 2 - 2, -8.4), (1.6, -LOW - 4, 3.4), "concrete", turn(0.09), chamfer=0.2)
    m.box((mid, -0.6, 0), (long + 1.5, 1.4, 22), "concrete", chamfer=0.2)
    m.box((17.5, -0.55, 0), (4, 1.1, 11), "deck")
    m.box((mid, 3.6, 1.5), (long - 1, 7.4, 16.5), "concrete", chamfer=0.25)
    # Второй этаж: пол, потолок, задняя стена; спереди и с торцов стекло.
    m.box((mid, 7.9, 0), (long + 1.6, 1.3, 21.5), "concrete", chamfer=0.25)
    m.box((mid, 11.8, 5.5), (long - 0.4, 6.8, 10), "concrete", chamfer=0.2)
    m.box((mid, 15.6, -0.6), (long + 4.5, 1.3, 25), "concrete", chamfer=0.3)
    m.box((mid, 16.4, -0.6), (long + 3.6, 0.5, 24), "concrete_dark")
    m.box((mid, 14.75, -12.4), (long + 4.0, 0.55, 0.5), "orange")
    m.box((mid, 7.9, -10.95), (long + 1.7, 0.5, 0.3), "orange")
    # Переплёты: стекло наклонено верхом вперёд (низ z = −9.6, верх −11.6).
    lean = math.atan2(2.0, 6.4)
    for i in range(12):
        x = x0 + 0.2 + i * (long - 0.4) / 11
        m.box((x, 11.8, -10.75), (0.38, 6.9, 0.55), "frame", turn(-lean))
    for y, z in ((8.75, -9.8), (11.4, -10.6), (14.8, -11.65)):
        m.box((mid, y, z), (long, 0.34, 0.5), "frame")
    for x in (x0 - 0.05, x1 + 0.05):
        for z in (-9.4, -6.2, -3, 0.2):
            m.box((x, 11.8, z), (0.5, 6.6, 0.38), "frame")
        for y in (8.75, 11.4, 14.8):
            m.box((x, y, -4.7), (0.5, 0.34, 10.5), "frame")
    # Первый этаж: лента окон спереди, ворота к площадке, дверь.
    for i in range(9):
        m.box((x0 + 2.6 + i * (long - 5.2) / 8, 4.4, -6.85), (0.4, 3.0, 0.4), "frame")
    for y in (2.9, 5.9):
        m.box((mid, y, -6.85), (long - 4.6, 0.34, 0.45), "frame")
    m.box((x0 + 0.42, 3.2, 1.5), (0.4, 5.6, 8.4), "orange")
    for y in (1.3, 2.4, 3.5, 4.6, 5.6):
        m.box((x0 + 0.2, y, 1.5), (0.3, 0.14, 8.3), "frame")
    m.box((x0 + 0.3, 3.3, -2.95), (0.6, 6.2, 0.5), "concrete_dark")
    m.box((x0 + 0.3, 3.3, 5.95), (0.6, 6.2, 0.5), "concrete_dark")
    # Башня управления над площадкой: восьмигранник, стекло — от игры.
    tx, tz = x0 + 5.5, 2.5
    m.lathe((tx, 0, tz), [(4.4, 16.4), (4.4, 18.4), (5.0, 18.9), (5.0, 19.4)], "concrete", 8)
    m.lathe((tx, 0, tz), [(6.6, 23.6), (6.8, 23.9), (6.6, 24.6), (3.0, 25.1), (0.02, 25.1)], "concrete", 8)
    m.lathe((tx, 0, tz), [(0.02, 23.6), (6.6, 23.6)], "concrete_dark", 8)
    for i in range(8):
        a = i / 8 * math.tau
        m.tube([(tx + math.cos(a) * 4.9, 19.3, tz + math.sin(a) * 4.9), (tx + math.cos(a) * 6.0, 23.7, tz + math.sin(a) * 6.0)], 0.2, "frame", 4)
    # Крыша: мачта с растяжками, антенны, тарелка, купол радара, вентиляция.
    m.tube([(tx, 25, tz), (tx, 40, tz)], [0.45, 0.16], "frame", 6)
    for y, w in ((29, 3.2), (32.5, 2.6), (36, 2.0)):
        m.tube([(tx - w, y, tz), (tx + w, y, tz)], 0.12, "frame", 4)
        for s in (-1, 1):
            m.tube([(tx + s * w, y - 1, tz), (tx + s * w, y + 1.4, tz)], 0.1, "white", 4)
    for a in (0.6, 2.7, 4.8):
        m.tube([(tx, 35, tz), (tx + math.cos(a) * 6.2, 24.6, tz + math.sin(a) * 6.2)], 0.06, "frame", 3)
    m.lathe((x1 - 5, 0, 3), [(2.0, 16.4), (2.0, 18), (3.0, 18.6), (3.6, 20.4), (3.1, 22.4), (1.8, 23.7), (0.02, 24.1)], "white", 14)
    dish = [(math.cos(k / 14 * math.tau), math.sin(k / 14 * math.tau)) for k in range(14)]
    cx, cy, cz = x1 - 13, 20.4, -2
    verts = [(cx, cy, cz + 0.9)] + [(cx + c * r, cy + s * r, cz + 0.9 - q) for r, q in ((1.6, 0.35), (2.9, 1.2)) for c, s in dish]
    faces = [(0, 1 + (k + 1) % 14, 1 + k) for k in range(14)] + [(1 + k, 1 + (k + 1) % 14, 15 + (k + 1) % 14, 15 + k) for k in range(14)]
    m.add(verts, faces + [tuple(reversed(f)) for f in faces][:0], "white", verts)
    back = [(x, y, z + 0.12) for x, y, z in verts]
    m.add(back, [tuple(reversed(f)) for f in faces], "grey_paint", back)
    m.tube([(cx, 16.5, cz + 1.4), (cx, cy, cz + 1.0)], 0.3, "frame", 6)
    m.tube([(cx, cy, cz + 0.9), (cx, cy, cz - 1.8)], 0.1, "frame", 4)
    for x, z, w, h, d in ((mid + 1, 5, 5, 2.4, 3.6), (mid + 8, 6.5, 3.4, 1.8, 3), (mid - 5, 7, 2.6, 2, 2.6)):
        m.box((x, 16.6 + h / 2, z), (w, h, d), "grey_paint", chamfer=0.12)
        for k in range(4):
            m.box((x, 17 + k * h / 5, z - d / 2 - 0.05), (w * 0.8, 0.16, 0.12), "frame")
    for x in (mid + 5, mid - 1.5):
        m.tube([(x, 16.4, 8.5), (x, 19, 8.5), (x, 19.4, 7.6)], 0.5, "steel", 8)
    rail(m, [(x0 - 1.4, 16.6, -12.4), (x1 + 1.6, 16.6, -12.4), (x1 + 1.6, 16.6, 10.8), (x0 - 1.4, 16.6, 10.8), (x0 - 1.4, 16.6, -12.4)], step=4.4)
    # Балкон-терраса перед первым этажом и лестница к площадке.
    rail(m, [(x0 + 1, 0.1, -10.7), (x1 + 0.4, 0.1, -10.7), (x1 + 0.4, 0.1, 10.5)], step=4)
    for i in range(9):
        m.box((x0 - 0.6, 0.4 + i * 0.86, 9.6 - i * 0.55), (3, 0.24, 0.9), "frame")
    # Бочки с топливом и ветроуказатель у края площадки.
    for i in range(3):
        m.lathe((19.8 + i * 1.9, 0, -8.3), [(0.02, 0.1), (0.8, 0.1), (0.8, 2.3), (0.02, 2.3)], "mark_red" if i != 1 else "mark_yellow", 9)
    m.tube([(13.4, -0.6, -13.4), (13.4, 7, -13.4)], 0.14, "mark", 5)
    m.lathe((0, 0, 0), [(0.02, -5), (0.3, -5)], "frame", 3)
    m.tube([(13.4, 6.8, -13.4), (14.6, 6.6, -14.1), (16.4, 6.2, -15.1), (18, 5.7, -16)], [0.75, 0.66, 0.5, 0.34], "orange", 8)
    m.finish(view=(-0.55, 0.32, -1.0))


if __name__ == "__main__":
    for one in sys.argv[sys.argv.index("--") + 1:]:
        globals()[one]()
