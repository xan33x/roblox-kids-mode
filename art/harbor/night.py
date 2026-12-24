"""Ночь в гавани: водяной фонарь-лотос и небесный фонарик. Категория night.

Запуск: python art/harbor/night.py [имя …]. Бумага светится отдельной сеткой Glow (см. dive.py),
цвет ей даёт игра (client/Controllers/DayNight). Лотос: y = 0 — поверхность воды. Небесный
фонарик: ноль посередине.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import MATERIALS, Vector, flat, rgb
from aquarium_decor import tint_leaf
import dive
from dive import TAU, UP, Dive

MATERIALS.update({
    "petal": lambda n: tint_leaf(n, rgb(255, 150, 190), rgb(226, 70, 140), rgb(255, 232, 226)),
    "pad": lambda n: tint_leaf(n, rgb(84, 176, 92), rgb(24, 98, 72), rgb(150, 220, 110)),
    "bamboo_rib": lambda n: flat(n, rgb(150, 92, 48), 0.6, 0.0, 0.3),
    "wax": lambda n: flat(n, rgb(255, 244, 222), 0.4, 0.0, 0.05),
})
dive.GLOW.update({"night_lotus": (255, 190, 110), "night_sky": (255, 150, 60)})


def petal(m, a, lift, length, width, base, y):
    """Лепесток: лента, выгнутая чашей, с острым концом."""
    d, side = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
    pts, widths = [], []
    for i in range(7):
        t = i / 6
        out = base + length * math.sin(t * 1.25) / math.sin(1.25) * math.cos(lift * (0.4 + 0.6 * t))
        pts.append(d * out + UP * (y + length * math.sin(lift) * t ** 1.5))
        widths.append(width * (math.sin((t * 0.82 + 0.16) * math.pi) ** 0.7) + 0.02)
    m.strip(pts, widths, UP * math.cos(lift) - d * math.sin(lift), "petal", cup=0.2)
    del side


def night_lotus():
    """Бумажный лотос на листе кувшинки, внутри свеча. Поперечник около 4.4."""
    m = Dive("night_lotus", 512, 201, 0.03)
    m.category = "night"
    verts, faces, local = [Vector((0, 0.1, 0))], [], [(0, 0, 0)]
    n = 30  # лист с вырезом и загнутым краем
    for r, y in ((1.2, 0.07), (2.0, 0.08), (2.25, 0.26)):
        for k in range(n + 1):
            a = 0.16 + (TAU - 0.32) * k / n
            verts.append(Vector((math.cos(a) * r, y + 0.03 * math.sin(a * 6), math.sin(a) * r)))
            local.append((r / 2.25, 1 if k % 3 else 0, 0))
    faces += [(0, 1 + k + 1, 1 + k) for k in range(n)]
    for i in range(2):
        for k in range(n):
            a = 1 + i * (n + 1) + k
            faces.append((a, a + 1, a + n + 2, a + n + 1))
    m.add(verts, faces, "pad", local, 0.0)
    m.two_sided.add("pad")
    for count, lift, length, width, base, y, turn in ((8, 0.35, 1.7, 1.0, 0.3, 0.16, 0.0), (8, 0.75, 1.5, 0.92, 0.26, 0.22, 0.39), (6, 1.12, 1.25, 0.78, 0.2, 0.28, 0.1)):
        for k in range(count):
            petal(m, k / count * TAU + turn, lift, length, width, base, y)
    m.tube([(0, 0.2, 0), (0, 0.95, 0), (0, 1.0, 0)], [0.27, 0.27, 0.2], "wax", 12)
    with m.glow():
        m.lathe((0, 0.98, 0), [(0.05, 0), (0.17, 0.14), (0.15, 0.3), (0.05, 0.54), (0.01, 0.7)], "glow", 10)
        m.blob((0, 0.42, 0), (0.62, 0.34, 0.62), "glow", 2)
    m.finish(view=(0.4, 0.55, 1.2))


def night_sky():
    """Небесный фонарик: бумажный колокол с бамбуковыми рёбрами и огнём снизу. Высота 4."""
    m = Dive("night_sky", 256, 202, 0.03)
    m.category = "night"
    prof = [(0.98, -2.0), (1.16, -1.3), (1.36, -0.4), (1.46, 0.5), (1.4, 1.2), (1.08, 1.72), (0.55, 1.95), (0.06, 2.0)]
    with m.glow():
        m.lathe((0, 0, 0), prof, "glow", 16)
    for k in range(8):
        a = k / 8 * TAU + 0.2
        m.tube([(math.cos(a) * (r + 0.02), y, math.sin(a) * (r + 0.02)) for r, y in prof], 0.045, "bamboo_rib", 4)
    for r, y in ((1.0, -2.0), (1.47, 0.5)):
        m.tube([(math.cos(k / 18 * TAU) * r, y, math.sin(k / 18 * TAU) * r) for k in range(18)], 0.07, "bamboo_rib", 5, closed=True)
    m.finish(view=(0.4, 0.1, 1.2))


ALL = [night_lotus, night_sky]

if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
