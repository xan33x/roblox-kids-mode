"""Мелкие живые детали берега: гнездо, краб по частям, небесный фонарик с огнём, зонт с грязью.

/opt/homebrew/bin/blender -b -P art/harbor/details.py -- bird_nest …
Краб собран из корпуса, клешни, верхнего пальца и ноги: ими шевелит client/Controllers/Crab.
Ноль у частей — сустав, вытянуты они в −Z (нога — в +X).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Matrix, Vector

from beach import eyes
from harborkit import MATERIALS, cloth, rgb
from kraken import Quick

TAU = math.tau


def straw(light, dark):
    """Сухой стебель: волокна вдоль, тон у каждого свой."""

    def make(n):
        fiber = n.noise(n.scale(n.lp, (0.6, 9, 9)), 2.4, 4)
        t = n.math("ADD", n.math("MULTIPLY", n.tint, 0.42), fiber)
        c = n.mix(n.step(0.1, 0.95, t), dark, light)
        return c, 0.92, 0.0, fiber, 0.03

    return make


def grime(light, dark):
    """Ткань, которая простояла сезон: разводы у края, пятна и пыль сверху."""

    def make(n):
        c, rough, metal, h, depth = cloth(n, light, dark, 14)
        low = n.step(7.0, 5.75, n.height())
        streak = n.step(0.42, 0.68, n.noise(n.scale(n.pos, (1.6, 1.6, 0.25)), 1.5, 5, 0.6))
        c = n.mix(n.math("MULTIPLY", n.math("MULTIPLY", low, streak), 0.6), c, rgb(122, 98, 66))
        spot = n.step(0.64, 0.7, n.noise(n.pos, 1.15, 6, 0.7))
        c = n.mix(n.math("MULTIPLY", spot, 0.5), c, rgb(104, 90, 66))
        dust = n.step(0.45, 0.8, n.noise(n.pos, 0.6, 4))
        return n.mix(n.math("MULTIPLY", dust, 0.16), c, rgb(196, 172, 130)), rough, metal, h, depth

    return make


def shell(n):
    """Панцирь: рыжая спина в крапинку, светлый низ, бугорки."""
    up = n.axis(n.normal, 2)
    big, fine = n.noise(n.pos, 1.6, 4), n.noise(n.pos, 9.0, 3)
    c = n.mix(n.step(0.3, 0.75, big), rgb(196, 58, 30), rgb(238, 104, 52))
    c = n.mix(n.math("MULTIPLY", n.step(0.58, 0.68, fine), 0.7), c, rgb(255, 190, 120))
    c = n.mix(n.math("MULTIPLY", n.step(0.4, 0.3, fine), 0.5), c, rgb(140, 32, 22))
    c = n.mix(n.step(-0.1, -0.7, up), c, rgb(250, 214, 172))
    return c, 0.42, 0.0, n.math("ADD", n.math("MULTIPLY", big, 0.4), fine), 0.05


def paper(n):
    """Бумага, внутри которой огонь: у пламени почти белая, выше оранжевая, складки темнее."""
    y = n.height()
    crease = n.noise(n.scale(n.pos, (1, 1, 0.35)), 2.6, 5, 0.6)
    t = n.math("ADD", y, n.math("MULTIPLY", n.math("SUBTRACT", crease, 0.5), 1.5))
    c = n.mix(n.step(-2.0, -0.9, t), rgb(255, 214, 120), rgb(255, 240, 180))
    c = n.mix(n.step(-1.0, 0.7, t), c, rgb(255, 166, 62))
    c = n.mix(n.step(0.5, 2.0, t), c, rgb(206, 78, 24))
    fold = n.step(0.035, 0.0, n.math("ABSOLUTE", n.math("SUBTRACT", crease, 0.5)))
    return n.mix(n.math("MULTIPLY", fold, 0.4), c, rgb(170, 70, 22)), 0.85, 0.0, crease, 0.04


MATERIALS.update({
    "s_hay": straw(rgb(214, 178, 104), rgb(142, 102, 50)),
    "s_twig": straw(rgb(134, 98, 62), rgb(66, 44, 28)),
    "s_dry": straw(rgb(176, 134, 78), rgb(98, 68, 38)),
    "s_egg": lambda n: (n.mix(n.step(0.56, 0.62, n.noise(n.pos, 5.0, 4)), rgb(226, 226, 208), rgb(112, 92, 70)), 0.5, 0.0, 0.0, 0.0),
    "s_down": lambda n: (rgb(244, 242, 236), 0.9, 0.0, n.noise(n.scale(n.lp, (30, 2, 1)), 1, 2), 0.02),
    "s_red": grime(rgb(224, 58, 50), rgb(178, 36, 36)),
    "s_white": grime(rgb(246, 238, 222), rgb(212, 200, 178)),
    "s_shell": shell,
    "s_paper": paper,
    "s_cane": straw(rgb(168, 112, 60), rgb(92, 54, 28)),
    "s_soot": lambda n: (rgb(58, 44, 36), 0.7, 0.3, n.noise(n.pos, 6, 3), 0.02),
})


def bird_nest():
    """Гнездо чаек поперечником около 5.6: свитые кольцом ветки, внутри сено, пух и яйца."""
    m = Quick("nature", "bird_nest", 1024, seed=81, bevel=0.0)
    r = m.rng
    m.lathe((0, 0, 0), [(1.0, 0.02), (1.7, 0.1), (2.25, 0.5), (2.15, 1.0), (1.6, 0.78), (0.9, 0.42), (0.05, 0.34)], "s_dry", 26)

    def coil(radius, y, long, thick, mat, seg, stray):
        a, d = r.uniform(0, TAU), r.choice((-1, 1))
        lean, off = r.uniform(-stray, stray), r.uniform(-stray, stray) * 0.8
        pts = []
        for i in range(5):
            t = i / 4 - 0.5
            b = a + d * t * long / radius
            # Концы веток выбиваются из кольца наружу.
            out = radius + off * t * 2 + abs(t) * abs(t) * r.uniform(0, 1.6) * stray * 2
            pts.append((math.cos(b) * out, y + lean * t * 1.6 + r.uniform(-0.03, 0.03), math.sin(b) * out))
        m.tube(pts, [thick * 0.7, thick, thick, thick * 0.85, thick * 0.4], mat, seg)

    for k in range(150):
        q = r.random()
        coil(1.95 + 0.75 * math.sin(q * math.pi) * r.uniform(0.5, 1), 0.08 + q * 1.15, r.uniform(1.6, 3.4), r.uniform(0.035, 0.085), "s_twig" if r.random() < 0.55 else "s_dry", 5, 0.5)
    for k in range(230):
        q = r.random()
        coil(1.55 + 0.95 * math.sin(q * math.pi) * r.random(), 0.3 + q * 0.95, r.uniform(1.2, 2.6), r.uniform(0.014, 0.028), "s_hay", 3, 0.75)
    for k in range(90):  # подстилка
        a, q = r.uniform(0, TAU), r.uniform(0.1, 1.45)
        c = Vector((math.cos(a) * q, 0.42 + q * q * 0.2, math.sin(a) * q))
        d = Vector((r.uniform(-1, 1), r.uniform(-0.1, 0.25), r.uniform(-1, 1))).normalized() * r.uniform(0.3, 0.7)
        m.tube([c - d, c + Vector((0, 0.05, 0)), c + d], [0.012, 0.022, 0.01], "s_hay", 3)
    for x, z, a in ((-0.36, 0.12, 0.4), (0.32, 0.2, 1.9), (0.02, -0.4, 3.1)):
        m.fuse("s_egg", [((x, 0.72, z), (0.3, 0.29, 0.3)), ((x + math.cos(a) * 0.13, 0.72, z + math.sin(a) * 0.13), (0.24, 0.24, 0.24))], [], 0.05, 5, 260)
    for k in range(6):  # перья
        a, q = r.uniform(0, TAU), r.uniform(1.2, 2.3)
        p = Vector((math.cos(a) * q, 1.12 + r.uniform(-0.1, 0.1), math.sin(a) * q))
        d = Vector((r.uniform(-1, 1), r.uniform(0.1, 0.6), r.uniform(-1, 1))).normalized()
        m.strip([p + d * 0.2 * i for i in range(5)], [0.03, 0.15, 0.17, 0.12, 0.02], (0, 1, 0), "s_down", cup=0.15)
    m.finish(view=(0.4, 0.75, 1.1))


def crab_body():
    """Корпус краба: широкий панцирь с зубцами по краю, глаза на стебельках, рот."""
    m = Quick("beach", "crab_body", 512, seed=64, bevel=0.02)
    m.fuse("s_shell", [((0, 0.66, 0.02), (1.02, 0.36, 0.66)), ((0, 0.82, 0.06), (0.78, 0.36, 0.52)), ((0, 0.5, -0.1), (0.72, 0.26, 0.54))], [], 0.035, 4, 2600)
    for s in (-1, 1):
        for k in range(5):  # зубцы панциря
            a = 0.15 + k * 0.26
            p = Vector((s * math.cos(a) * 1.0, 0.68, -math.sin(a) * 0.64))
            m.tube([p * 0.94 + Vector((0, 0.04, 0)), p * 1.1 + Vector((0, 0.05, 0))], [0.075, 0.012], "s_shell", 6)
        m.tube([(s * 0.24, 1.0, -0.4), (s * 0.27, 1.22, -0.47), (s * 0.28, 1.42, -0.5)], [0.075, 0.05, 0.07], "s_shell", 8)
        m.tube([(s * 0.1, 0.86, -0.58), (s * 0.2, 1.0, -0.86), (s * 0.34, 1.02, -1.02)], [0.025, 0.016, 0.006], "s_shell", 4)  # усики
        m.blob((s * 0.13, 0.5, -0.66), (0.12, 0.16, 0.06), "s_shell", 2)  # челюсти
        for k in range(3):
            m.blob((s * (0.25 + 0.2 * k), 1.08 - 0.05 * k * k, 0.12 + 0.1 * k), (0.07, 0.04, 0.07), "s_shell", 1)
    eyes(m, [(-0.28, 1.5, -0.52), (0.28, 1.5, -0.52)], 0.17)
    smile = [(x, 0.7 + 0.5 * x * x, -0.665 + 0.25 * x * x) for x in (-0.26, -0.13, 0, 0.13, 0.26)]
    m.tube(smile, [0.012, 0.026, 0.03, 0.026, 0.012], "black", 5)
    m.finish(view=(0.5, 0.5, -1.2))


def crab_claw():
    """Кисть клешни с нижним пальцем. Ноль — запястье, верхний палец крепится в (0, 0.16, −0.5)."""
    m = Quick("beach", "crab_claw", 256, seed=66, bevel=0.015)
    m.fuse("s_shell", [((0, 0.02, -0.34), (0.23, 0.3, 0.34)), ((0, -0.02, -0.12), (0.13, 0.15, 0.16))],
           [[((0, -0.12, -0.5), 0.17), ((0, -0.16, -0.78), 0.115), ((0, -0.06, -1.02), 0.05), ((0, 0.0, -1.1), 0.028)]], 0.025, 3, 1300)
    for k, y in enumerate((0.005, -0.035, -0.05, -0.045)):
        m.blob((0, y, -0.62 - 0.1 * k), (0.045, 0.04, 0.045), "s_egg", 1)
    m.finish(view=(1.1, 0.4, -0.7))


def crab_pincer():
    """Верхний палец клешни: ноль — его сустав."""
    m = Quick("beach", "crab_pincer", 256, seed=67, bevel=0.015)
    m.fuse("s_shell", [((0, 0, 0.0), (0.13, 0.13, 0.13))],
           [[((0, 0.03, -0.08), 0.125), ((0, 0.08, -0.32), 0.1), ((0, 0.0, -0.54), 0.05), ((0, -0.08, -0.62), 0.025)]], 0.022, 3, 700)
    for k in range(3):
        m.blob((0, -0.045, -0.18 - 0.11 * k), (0.035, 0.035, 0.04), "s_egg", 1)
    m.finish(view=(1.1, 0.4, -0.7))


def crab_leg():
    """Нога: ноль — бедро, идёт в +X дугой вниз, кончик острый."""
    m = Quick("beach", "crab_leg", 256, seed=68, bevel=0.01)
    m.fuse("s_shell", [], [
        [((0, 0, 0), 0.1), ((0.24, 0.13, 0), 0.115), ((0.46, 0.2, 0), 0.085)],
        [((0.5, 0.2, 0), 0.09), ((0.72, 0.06, 0), 0.085), ((0.82, -0.06, 0), 0.06)],
        [((0.84, -0.08, 0), 0.065), ((0.94, -0.3, 0), 0.04), ((0.97, -0.52, 0), 0.014)],
    ], 0.018, 2, 700)
    m.finish(view=(0.3, 0.4, -1.2))


def parasol():
    """Пляжный зонт высотой около 7.6, купол радиусом 3.4. Ткань с разводами и пылью."""
    m = Quick("beach", "parasol", 1024, seed=70, bevel=0.02)
    m.tube([(0, -0.5, 0), (0, 7.5, 0)], 0.09, "wood_white", 12)
    m.tube([(0, 3.4, 0), (0, 3.9, 0)], 0.13, "steel", 12)
    m.blob((0, 0, 0), (0.95, 0.3, 0.95), "wet_sand", 3, 0.2, 1.5, flat_below=-0.15)
    m.lathe((0, 7.45, 0), [(0.14, 0), (0.18, 0.12), (0.1, 0.28), (0.02, 0.34)], "v_yellow", 14)
    steps = 8
    for g in range(8):
        grid = []
        for r, y in ((0.02, 7.5), (0.7, 7.42), (1.4, 7.23), (2.1, 6.92), (2.8, 6.47), (3.4, 5.95)):
            row = []
            for c in range(steps + 1):
                a, sag = (g + c / steps) / 8 * TAU, math.sin(c / steps * math.pi)
                row.append((math.cos(a) * r * (1 - 0.05 * sag), y - 0.12 * sag * r / 3.4, math.sin(a) * r * (1 - 0.05 * sag)))
            grid.append(row)
        for drop in (0.16, 0.34):  # волан фестонами
            grid.append([(p[0] * (1 + 0.012 * drop), p[1] - drop - drop * 0.9 * math.sin(c / steps * math.pi), p[2] * (1 + 0.012 * drop)) for c, p in enumerate(grid[5])])
        m.sheet(grid, "s_red" if g % 2 == 0 else "s_white")
        a = g / 8 * TAU
        m.tube([(0, 6.2, 0), (math.cos(a) * 1.6, 6.95, math.sin(a) * 1.6)], 0.03, "steel", 5)
        m.tube([(0, 7.35, 0), (math.cos(a) * 1.6, 7.0, math.sin(a) * 1.6), (math.cos(a) * 3.36, 5.93, math.sin(a) * 3.36)], 0.03, "steel", 5)
        m.blob((math.cos(a) * 3.42, 5.92, math.sin(a) * 3.42), (0.07, 0.07, 0.07), "v_yellow", 1)
    m.finish(view=(0.8, 0.35, -1.1))


def night_sky():
    """Небесный фонарик высотой 4: бумага на бамбуке, снизу горелка на проволоке. Пламя ставит игра
    в точку (0, −1.75, 0) — client/Controllers/DayNight."""
    m = Quick("night", "night_sky", 1024, seed=202, bevel=0.02)
    prof = [(0.98, -2.0), (1.08, -1.65), (1.2, -1.2), (1.32, -0.6), (1.42, 0.0), (1.47, 0.5), (1.44, 0.95), (1.3, 1.4), (1.02, 1.72), (0.62, 1.92), (0.25, 2.0), (0.02, 2.02)]
    ribs, per = 8, 6
    grid = []
    for i, (r, y) in enumerate(prof):
        row = []
        for k in range(ribs * per + 1):
            a = k / (ribs * per) * TAU
            puff = abs(math.sin(k / per * math.pi)) ** 0.8  # между рёбрами бумагу надувает
            q = r * (1 + 0.075 * puff * math.sin(min(1, i / 9) * math.pi)) - 0.02
            row.append((math.cos(a) * q, y + 0.02 * math.sin(k * 2.3 + i), math.sin(a) * q))
        grid.append(row)
    m.sheet(grid, "s_paper")
    for k in range(ribs):
        a = k / ribs * TAU
        m.tube([(math.cos(a) * (r + 0.015), y, math.sin(a) * (r + 0.015)) for r, y in prof[:-1]], 0.028, "s_cane", 5)
    for r, y, t in ((1.0, -2.0, 0.055), (1.48, 0.5, 0.025)):
        m.tube([(math.cos(k / 32 * TAU) * r, y, math.sin(k / 32 * TAU) * r) for k in range(32)], t, "s_cane", 6, closed=True)
    for a in (0.0, math.pi / 2):  # проволока крестом и чашка с фитилём
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 1.0, -2.0, s * 1.0), (0, -2.06, 0), (-c * 1.0, -2.0, -s * 1.0)], 0.014, "s_soot", 4)
    m.lathe((0, -2.1, 0), [(0.05, 0), (0.24, 0.03), (0.28, 0.16), (0.22, 0.17), (0.18, 0.08), (0.03, 0.07)], "s_soot", 14)
    m.blob((0, -1.93, 0), (0.17, 0.1, 0.17), "s_dry", 2, 0.25, 3)
    m.finish(view=(0.5, -0.25, 1.2))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
