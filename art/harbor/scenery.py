"""Окружение гавани: пальма, буёк, секция забора. Запуск: python art/harbor/scenery.py [имя …]"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import Matrix, Model, Vector
from nature import Plant, palm_crown, palm_trunk


def palm():
    """Кокосовая пальма высотой около 17 с наклоном в +X. Низ ствола y = 0."""
    m = Plant("palm", 1024, seed=41, category="harbor")
    path = []
    for i in range(21):  # на каждом стыке — кольцо от старого листа
        t = i / 20
        path.append((3.2 * t ** 1.8, 14.5 * t - 0.3, 0.3 * math.sin(t * 3)))
    palm_trunk(m, path, 0.95, 0.46)
    palm_crown(m, path[-1], 18, 7.6, 16, 2.15, 4, 6)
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
        m.box((x, 1.7, 0), (0.6, 3.6, 0.6), "wood_dark")
        m.lathe((x, 3.48, 0), [(0.42, 0), (0.44, 0.12), (0.03, 0.42)], "wood_dark", 6)
        ring = [(x + math.cos(a) * 0.43, 2.95, math.sin(a) * 0.43) for a in [i / 7 * math.tau for i in range(7)]]
        m.tube(ring, 0.09, "rope", 4, closed=True)
    for y in (0.85, 2.15):
        m.box((0, y, 0.16), (7.6, 0.36, 0.2), "wood_dark")
    for k in range(9):
        x, h = -3.12 + k * 0.78, r.uniform(2.65, 3.0)
        rot = Matrix.Rotation(r.uniform(-0.025, 0.025), 3, "Z")
        m.box((x, h / 2 + 0.05, -0.04), (0.58, h, 0.16), "wood_white", rot)
        top = Vector((x, h + 0.02, -0.04))
        m.box(top, (0.41, 0.41, 0.155), "wood_white", rot @ Matrix.Rotation(math.pi / 4, 3, "Z"))
    m.finish(view=(0.5, 0.35, -1.2))


ALL = [palm, buoy, fence]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
