"""Пирс: секция настила 12×10, свая, перила 10, фонарь, кнехт с канатом.

Запуск: python art/harbor/pier.py [имя …]   (Blender 5.2: pip install bpy==5.2.6, или blender -b -P)
"""

import math
import sys

from harborkit import Matrix, Model, Vector


def pier_deck():
    """12 (X) × 10 (Z), верх настила на y = 0 — на этой высоте стоят игроки."""
    m = Model("harbor", "pier_deck", 1024, seed=3, bevel=0.06)
    r = m.rng
    count = 10
    for i in range(count):
        z = -5 + (i + 0.5) * 10 / count
        length = 12 + r.uniform(-0.3, 0.1)
        m.box(
            (r.uniform(-0.08, 0.08), -0.19 + r.uniform(-0.03, 0), z),
            (length, 0.36, 10 / count - r.uniform(0.07, 0.13)),
            "wood", Matrix.Rotation(r.uniform(-0.006, 0.006), 3, "Y"), chamfer=0.05, warp=0.015,
        )
        for x in (-4.6, 0, 4.6):
            for dz in (-0.24, 0.24):
                m.nail((x + r.uniform(-0.06, 0.06), -0.02, z + dz), (0, 1, 0))
    for x in (-4.6, 0, 4.6):  # лаги под досками
        m.box((x, -0.72, 0), (0.6, 0.7, 10), "wood_dark", chamfer=0.05)
    for s in (-1, 1):  # боковые брусья с болтами
        m.box((s * 5.86, -0.62, 0), (0.3, 0.8, 10), "wood_dark", chamfer=0.05)
        for z in (-3.6, 0, 3.6):
            m.bolt((s * 6.0, -0.62, z), (s, 0, 0), 0.15, "iron", 6)
    m.finish(view=(1, 0.8, -1.1))


def pier_pile():
    """Свая высотой 20: верх y = 3.4, вода y = 0; ракушки и водоросли у воды, обмотка канатом."""
    m = Model("harbor", "pier_pile", 1024, seed=5)
    r = m.rng
    path = [(math.sin(y * 0.4) * 0.05, y, math.cos(y * 0.5) * 0.05) for y in (-16.6, -10, -5, -2.5, -1, 0, 1, 2, 3.1, 3.4)]
    m.tube(path, [0.72, 0.7, 0.69, 0.68, 0.68, 0.67, 0.65, 0.64, 0.63, 0.5], "wood_wet", 14, jitter=0.03)
    for k in range(4):
        pts = [(math.cos(a) * 0.72, 1.75 + k * 0.23 + math.sin(a + k) * 0.03, math.sin(a) * 0.72)
               for a in [i / 14 * math.tau for i in range(14)]]
        m.tube(pts, 0.12, "rope", 6, closed=True)
    m.tube([(0.7, 1.9, 0.1), (0.82, 1.4, 0.16), (0.78, 0.9, 0.12)], [0.11, 0.1, 0.13], "rope", 6)
    for _ in range(46):  # морские жёлуди: маленькие кратеры
        a, y = r.uniform(0, math.tau), r.gauss(-0.4, 0.75)
        if y > 1.2:
            continue
        s = r.uniform(0.07, 0.17)
        n = Vector((math.cos(a), r.uniform(-0.1, 0.25), math.sin(a)))
        at = Vector((math.cos(a) * 0.64, y, math.sin(a) * 0.64))
        m.tube([at, at + n * s * 1.1, at + n * s * 1.0, at + n * s * 0.5], [s, s * 0.55, s * 0.34, s * 0.2], "barnacle", 6)
    m.finish(view=(1, 0.35, -1.2))


def pier_rail():
    """Перила 10 (Z): столбы из бруса, поручень и два провисающих каната. Низ y = 0."""
    m = Model("harbor", "pier_rail", 512, seed=7)
    for z in (-4.7, 0, 4.7):
        m.box((0, 1.45, z), (0.5, 2.9, 0.5), "wood_dark", chamfer=0.06)
        m.lathe((0, 2.9, z), [(0.34, 0), (0.36, 0.12), (0.2, 0.26), (0.04, 0.34)], "wood_dark", 8)
        for y in (1.05, 1.85):
            ring = [(math.cos(a) * 0.36, y, z + math.sin(a) * 0.36) for a in [i / 8 * math.tau for i in range(8)]]
            m.tube(ring, 0.09, "rope", 5, closed=True)
    m.box((0, 2.52, 0), (0.62, 0.2, 10), "wood", chamfer=0.05, warp=0.01)
    for a, b in ((-4.7, 0), (0, 4.7)):
        for y in (1.05, 1.85):
            pts = [(0.0, y - 0.32 * (1 - (2 * t - 1) ** 2), a + (b - a) * t) for t in [i / 8 for i in range(9)]]
            m.tube(pts, 0.1, "rope", 6, caps=False)
    m.finish(view=(1, 0.4, -0.6))


def pier_lamp():
    """Фонарь: низ y = 0, центр лампы y = 7.3 (шар-лампа остаётся деталью Neon)."""
    m = Model("harbor", "pier_lamp", 512, seed=9, bevel=0.03)
    m.lathe((0, 0, 0), [(0.75, 0), (0.75, 0.22), (0.6, 0.34), (0.52, 0.8), (0.36, 1.0), (0.24, 1.25),
                        (0.19, 3.2), (0.27, 3.3), (0.27, 3.45), (0.17, 3.55), (0.14, 5.9), (0.24, 6.0),
                        (0.42, 6.2), (0.8, 6.32), (0.8, 6.44)], "iron", 14)
    for i in range(6):
        a = i / 6 * math.tau
        x, z = math.cos(a), math.sin(a)
        m.bolt((x * 0.62, 0.24, z * 0.62), (0, 1, 0), 0.08, "steel", 6)
        m.tube([(x * 0.74, 6.4, z * 0.74), (x * 0.92, 7.3, z * 0.92), (x * 0.76, 8.15, z * 0.76)], 0.05, "iron", 5)
    ring = [(math.cos(i / 16 * math.tau) * 0.93, 7.3, math.sin(i / 16 * math.tau) * 0.93) for i in range(16)]
    m.tube(ring, 0.045, "brass", 5, closed=True)
    m.lathe((0, 8.1, 0), [(1.05, 0), (1.08, 0.08), (0.7, 0.42), (0.3, 0.62), (0.16, 0.72), (0.2, 0.86), (0.04, 1.08)], "iron", 14)
    m.tube([(0, 5.2, 0), (0.5, 5.35, 0), (0.8, 5.2, 0), (0.86, 4.95, 0)], 0.06, "iron", 6)  # крюк со спасательным кругом
    circ = [(0.86, 4.2 + math.cos(i / 16 * math.tau) * 0.7, math.sin(i / 16 * math.tau) * 0.7) for i in range(16)]
    m.tube(circ, 0.19, "red", 8, closed=True)
    for k in range(4):
        a = (k + 0.5) / 4 * math.tau
        arc = [(0.86, 4.2 + math.cos(a + d) * 0.7, math.sin(a + d) * 0.7) for d in (-0.2, 0, 0.2)]
        m.tube(arc, 0.215, "white", 8)
    m.finish(view=(1, 0.25, -1))


def bollard():
    """Чугунный кнехт с бухтой каната. Низ y = 0."""
    m = Model("harbor", "bollard", 512, seed=11, bevel=0.04)
    m.box((0, 0.08, 0), (1.9, 0.16, 1.9), "iron", chamfer=0.04)
    for x in (-0.72, 0.72):
        for z in (-0.72, 0.72):
            m.bolt((x, 0.16, z), (0, 1, 0), 0.13, "steel")
    m.lathe((0, 0.1, 0), [(0.62, 0), (0.46, 0.25), (0.42, 1.0), (0.5, 1.25), (0.78, 1.45), (0.8, 1.62), (0.6, 1.78), (0.2, 1.86)], "iron", 16)
    turns, pts = 3.6, []
    for i in range(48):
        t = i / 47
        a = t * turns * math.tau
        pts.append((math.cos(a) * 0.56, 0.42 + t * 0.6, math.sin(a) * 0.56))
    pts += [(0.9, 0.7, -0.5), (1.3, 0.2, -0.3), (1.8, 0.12, 0.2)]
    m.tube(pts, 0.11, "rope", 6)
    for k in range(3):  # бухта на настиле
        ring = [(1.9 + math.cos(a) * (0.75 - k * 0.09), 0.12 + k * 0.2, 0.9 + math.sin(a) * (0.75 - k * 0.09))
                for a in [i / 18 * math.tau for i in range(18)]]
        m.tube(ring, 0.12, "rope", 6, closed=True)
    m.finish(view=(1, 0.7, -1.2))


ALL = [pier_deck, pier_pile, pier_rail, pier_lamp, bollard]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
