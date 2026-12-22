"""Окружение гавани: пальма, буёк, секция забора. Запуск: python art/harbor/scenery.py [имя …]"""

import math
import sys

from harborkit import Matrix, Model, Vector


def palm():
    """Пальма высотой около 17 с наклоном в +X. Низ ствола y = 0."""
    m = Model("harbor", "palm", 1024, seed=41, bevel=0.03)
    r = m.rng
    path, radii = [], []
    steps = 26
    for i in range(steps + 1):  # кольца от старых листьев
        t = i / steps
        base = 0.95 - 0.5 * t ** 0.7 + 0.45 * math.exp(-t * 14)
        path.append((3.2 * t ** 1.8, 14.5 * t - 0.2, 0.3 * math.sin(t * 3)))
        radii.append(base * (1.07 if i % 2 else 0.95))
    m.tube(path, radii, "bark", 12, jitter=0.02)
    top = Vector(path[-1])
    m.blob(top + Vector((0, 0.1, 0)), (0.65, 0.7, 0.65), "bark", 2, 0.2)
    for k in range(5):
        a = k / 5 * math.tau
        m.blob(top + Vector((math.cos(a) * 0.75, -0.45, math.sin(a) * 0.75)), (0.45, 0.52, 0.45), "coconut", 2, 0.05)
    fronds = 13
    for k in range(fronds):
        a = k / fronds * math.tau * 1.0 + r.uniform(-0.15, 0.15)
        lift = (0.95, 0.45, 0.1)[k % 3] + r.uniform(-0.1, 0.1)
        length = r.uniform(7.0, 8.4)
        out = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-math.sin(a), 0, math.cos(a)))
        spine = []
        for i in range(9):
            t = i / 8
            spine.append(top + Vector((0, 0.3, 0)) + out * length * (t - 0.12 * t * t) + Vector((0, lift * 3.4 * t - (3.6 + lift * 2.4) * t * t, 0)))
        m.tube(spine, [0.13 - 0.1 * i / 8 for i in range(9)], "palm", 4, caps=False, tint=0.6)
        for i in range(15):  # перья листа по обе стороны
            t = 0.1 + 0.9 * i / 14
            f = t * 8
            j = min(7, int(f))
            p = spine[j].lerp(spine[j + 1], f - j)
            d = (spine[j + 1] - spine[j]).normalized()
            size = 2.3 * math.sin(min(1, t * 0.86 + 0.16) * math.pi) ** 0.55 + 0.25
            for s in (-1, 1):
                tip = p + side * s * size * 0.8 + d * size * 0.62 + Vector((0, -size * r.uniform(0.28, 0.5), 0))
                mid = p.lerp(tip, 0.5) + Vector((0, size * 0.1, 0))
                m.strip([p, mid, tip], [0.16, 0.42, 0.03], (0, 1, 0), "palm", cup=0.12)
    m.finish(view=(0.6, 0.15, -1.3))


def buoy():
    """Навигационный буй: вода y = 0, центр лампы y = 5.2 (сама лампа — деталь Neon)."""
    m = Model("harbor", "buoy", 512, seed=42, bevel=0.05)
    m.lathe((0, 0, 0), [(0.7, -1.6), (1.5, -1.0), (1.75, -0.4), (1.8, 0.45), (1.7, 0.6)], "red", 18)
    m.lathe((0, 0.55, 0), [(1.7, 0), (1.74, 0.1), (1.74, 0.45), (1.66, 0.55), (0.9, 0.72)], "white", 18)
    ring = [(math.cos(i / 20 * math.tau) * 1.86, 0.1, math.sin(i / 20 * math.tau) * 1.86) for i in range(20)]
    m.tube(ring, 0.16, "rope", 6, closed=True)
    for k in range(4):
        a = k / 4 * math.tau + 0.4
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 1.15, 1.15, s * 1.15), (c * 0.5, 4.5, s * 0.5)], 0.1, "red", 6)
        m.bolt((c * 1.35, 1.2, s * 1.35), (0, 1, 0), 0.13)
    for y, rad in ((2.3, 0.93), (3.5, 0.69)):
        m.tube([(math.cos(i / 12 * math.tau) * rad, y, math.sin(i / 12 * math.tau) * rad) for i in range(12)], 0.06, "white", 5, closed=True)
    m.lathe((0, 4.4, 0), [(0.72, 0), (0.74, 0.14), (0.4, 0.22)], "iron", 12)
    for k in range(4):  # клетка лампы
        a = k / 4 * math.tau
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.62, 4.5, s * 0.62), (c * 0.78, 5.2, s * 0.78), (c * 0.5, 5.9, s * 0.5), (0, 6.1, 0)], 0.045, "iron", 5)
    m.lathe((0, 3.0, 0), [(0.12, 0.75), (0.34, 0.35), (0.3, 0.5), (0.1, 0.95)], "brass", 10)  # колокол
    m.finish(view=(1, 0.35, -1.2))


def fence():
    """Секция пляжного забора 8 (X): штакетник, перекладины, канат на столбах. Низ y = 0.

    Секций на карте около сотни, поэтому фаски здесь только на карте нормалей, а не в сетке.
    """
    m = Model("harbor", "fence", 1024, seed=43, bevel=0.05)
    r = m.rng
    for x in (-3.85, 3.85):
        m.box((x, 1.7, 0), (0.6, 3.6, 0.6), "wood_dark", chamfer=0.07)
        m.lathe((x, 3.48, 0), [(0.42, 0), (0.44, 0.12), (0.2, 0.34), (0.03, 0.42)], "wood_dark", 8)
        ring = [(x + math.cos(a) * 0.43, 2.95, math.sin(a) * 0.43) for a in [i / 8 * math.tau for i in range(8)]]
        m.tube(ring, 0.09, "rope", 5, closed=True)
    for y in (0.85, 2.15):
        m.box((0, y, 0.16), (7.6, 0.36, 0.2), "wood_dark")
    for k in range(9):
        x, h = -3.12 + k * 0.78, r.uniform(2.65, 3.0)
        rot = Matrix.Rotation(r.uniform(-0.025, 0.025), 3, "Z")
        m.box((x, h / 2 + 0.05, -0.04), (0.58, h, 0.16), "wood_white", rot)
        top = Vector((x, h + 0.02, -0.04))
        m.box(top, (0.41, 0.41, 0.155), "wood_white", rot @ Matrix.Rotation(math.pi / 4, 3, "Z"))
        for y in (0.85, 2.15):
            m.nail((x, y, -0.12), (0, 0, -1), 0.07)
    m.finish(view=(0.5, 0.35, -1.2))


def gull_body():
    """Корпус чайки длиной около 2.7, летит в −Z; плечи крыльев в точках (±0.2, 0.12, −0.15)."""
    m = Model("harbor", "gull_body", 512, seed=44, bevel=0.01)
    m.fuse("feather", [((0, 0, 0.05), (0.31, 0.3, 0.78)), ((0, 0.12, -0.84), (0.2, 0.2, 0.23)), ((0, 0.03, 0.95), (0.28, 0.05, 0.42))],
           [[((0, 0.02, -0.4), 0.24), ((0, 0.1, -0.78), 0.17)]], 0.03, 3, 700)
    m.tube([(0, 0.09, -1.0), (0, 0.07, -1.2), (0, 0.0, -1.32)], [0.075, 0.05, 0.012], "beak", 7)
    for s in (-1, 1):
        at, n = m.surface((s * 3, 0.17, -0.92), (-s, 0, 0))
        m.blob(at, (0.022, 0.034, 0.034), "black", 2)
        m.tube([(s * 0.12, -0.2, 0.45), (s * 0.12, -0.22, 0.95)], [0.035, 0.025], "beak", 5)
    m.finish(view=(1, 0.4, -1))


def gull_wing():
    """Крыло длиной 2.5 от плеча (нулевая точка) в сторону +X. Верх и низ одинаковые:
    второе крыло — это же, повёрнутое вокруг оси Z на 180°."""
    m = Model("harbor", "gull_wing", 512, seed=45, bevel=0.01)
    verts, local, faces = [], [], []
    spans = 11
    for i in range(spans):
        t = i / (spans - 1)
        lead = -0.34 + (-0.24 * math.sin(min(1, t / 0.45) * math.pi / 2) if t < 0.45 else -0.24 + 0.95 * ((t - 0.45) / 0.55) ** 1.5)
        chord = 0.74 * (1 - t ** 3) ** 0.8 + 0.05
        thick = 0.075 * (1 - t) + 0.012
        x = 2.5 * t
        saw = 0.05 if i % 2 else 0.0
        for z, y in ((lead, 0), (lead + chord * 0.3, thick), (lead + chord + saw, 0), (lead + chord * 0.3, -thick)):
            verts.append((x, y, z))
            local.append((t, z, y))
    for i in range(spans - 1):
        for k in range(4):
            q = (k + 1) % 4
            faces.append((i * 4 + k, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + k))
    faces += [(3, 2, 1, 0), tuple((spans - 1) * 4 + k for k in range(4))]
    m.add(verts, [tuple(reversed(f)) for f in faces], "wing", local, 0)
    m.finish(view=(0.4, 1, -0.6))


ALL = [palm, buoy, fence, gull_body, gull_wing]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
