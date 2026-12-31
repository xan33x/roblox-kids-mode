"""Стены и уступы первых двух биомов погружения: камень из общих листов, живность и цветы.

Запуск: blender -b --factory-startup -P art/harbor/reefs.py -- [dive_cliff_pier_a dive_shelf_reef_* …]
Меры как в dive.py: стена 40×34, ноль в середине; у уступа верх y = 0, лицо в +Z.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reefkit import *  # noqa: F401,F403
from reefkit import BLOOMS, CORALS, SHELF_VIEW, TAU, UP, WALL_VIEW, Matrix, Vector, ledges, main, math, model, perch

FACE = (-17.5, 17.5, -16, 16)
WARM = ("rose", "sun", "peach", "poppy", "cream")
COOL = ("sky", "violet", "mint", "indigo", "cream")


def wall(m, shift, count, spots, tris=4600):
    m.buttress("stone", shift, count, 5.0, 0.12, 1.3, (8, 15), 0.3)
    ledges(m, "stone", spots)
    m.rocky(tris, 0.55, 0.95, 0.3, 0.6, seed=shift)
    m.sight()


def garden(m, spots, looks, corals, tall=(4.0, 7.0)):
    """Садики на козырьках: трава, кораллы и цветы, у каждого козырька свои цвета."""
    r = m.rng
    for i, row in enumerate(perch(m, spots, 7)):
        for k, (p, d) in enumerate(row):
            if k == 1:
                m.posy(p, d, r.uniform(1.1, 1.5), [looks[(i + k) % len(looks)], looks[(i + k + 2) % len(looks)]], 4, fine=False)
            elif k == 2:
                m.bush(p, d, r.uniform(3.6, 5.0), corals[(i * 2 + k) % len(corals)], 5, 1, 0.125, 5)
            elif k == 5 and i % 2:
                m.pipes(p, d, 4.2, corals[(i + 1) % len(corals)], 5)
            else:
                m.tuft(p - UP * 0.3, "weed" if (k + i) % 3 else "weed_red", 6, r.uniform(*tall), 0.8, 2.0, 5)


@model(WALL_VIEW, 101)
def dive_cliff_pier_a(m, r):
    spots = ((-11, -8, 13, 7), (6, -1, 15, 8), (-7, 9, 12, 6.5), (13, 12, 11, 6))
    wall(m, 0.4, 6, spots)
    garden(m, spots, WARM, CORALS)
    for k, (p, d) in enumerate(m.front(5, FACE, -0.1, 7)):
        m.bloom(p, d, r.uniform(1.2, 1.7), WARM[k % 5], 9, fine=False)
    for k, (p, d) in enumerate(m.front(4, FACE, -0.2, 7)):
        m.bush(p + d * 0.2, d, r.uniform(2.6, 3.6), CORALS[(k * 5) % 6], 5, 1, 0.13, 5)


@model(WALL_VIEW, 102)
def dive_cliff_pier_b(m, r):
    spots = ((10, -10, 13, 7.5), (-9, -2, 14, 7), (8, 6, 11, 6), (-12, 13, 12, 7))
    wall(m, 2.2, 5, spots)
    garden(m, spots, COOL, CORALS[::-1])
    for k, (p, d) in enumerate(m.front(5, FACE, -0.1, 7)):
        m.bloom(p, d, r.uniform(1.2, 1.7), COOL[k % 5], 8, fine=False)
    for k, (p, d) in enumerate(m.front(4, FACE, -0.2, 7)):
        m.bush(p + d * 0.2, d, r.uniform(2.6, 3.6), CORALS[(k * 5 + 2) % 6], 5, 1, 0.13, 5)


def reef_life(m, spots, shift, looks):
    r = m.rng
    for i, row in enumerate(perch(m, spots, 6)):
        for k, (p, d) in enumerate(row):
            if k == 1:
                m.table(p - UP * 0.4, r.uniform(3.0, 4.0), ("t_table", "t_pink", "t_green")[i % 3], 2.8, (0.16, 0.1), 18)
            elif k == 2:
                m.posy(p, d, r.uniform(1.0, 1.4), [looks[i % len(looks)], looks[(i + 2) % len(looks)]], 4, fine=False)
            elif k == 4:
                m.pipes(p, d, r.uniform(4.6, 6.0), ("r_yellow", "r_purple", "r_teal")[(i + int(shift)) % 3], 5)
            else:
                m.bush(p, d, r.uniform(4.4, 6.0), CORALS[(k + i * 2 + int(shift)) % 6], 5, 1, 0.115, 5)
    for k, (p, d) in enumerate(m.front(12, FACE, -0.3, 5)):
        kind = k % 7
        if kind == 0:
            m.bush(p, d, r.uniform(3.2, 4.4), CORALS[(k * 5 + int(shift)) % 6], 5, 1, 0.125, 5)
        elif kind == 1:
            m.blob(p, (r.uniform(1.6, 2.3),) * 3, ("t_brain", "t_green", "t_pink")[k % 3], 3, 0.06)
        elif kind == 2:
            m.fan(p + d * 0.2, d, r.uniform(4.6, 6.0), ("r_pink", "r_purple", "r_orange")[k % 3], 4)
        elif kind == 4:
            m.whorl(p, d, 2.8, ("r_pink", "r_teal", "r_yellow")[k % 3], 10)
        elif kind == 5:
            m.table(p - UP * 0.4 + d * 1.2, r.uniform(2.2, 3.2), ("t_table", "t_pink")[k % 2], 1.3, (0.2, 0.0), 14)
        else:
            m.bloom(p, d, r.uniform(1.4, 2.0), looks[k % len(looks)], 9, fine=False)


@model(WALL_VIEW, 111, "reef")
def dive_cliff_reef_a(m, r):
    spots = ((-10, -9, 13, 7), (9, -3, 13, 7.5), (-8, 7, 12, 6.5))
    wall(m, 0.0, 6, spots, 4400)
    reef_life(m, spots, 0.0, ("sky", "sun", "rose", "mint", "violet", "poppy"))


@model(WALL_VIEW, 112, "reef")
def dive_cliff_reef_b(m, r):
    spots = ((9, -11, 13, 7), (-9, -1, 13, 7.5), (10, 9, 12, 6.5))
    wall(m, 2.3, 6, spots, 4400)
    reef_life(m, spots, 2.3, ("lime", "peach", "indigo", "cream", "violet", "sun"))


# --- Уступы ----------------------------------------------------------------------------------


def ledge(m, wide, deep, tris=2600, low=9.0, count=7):
    m.shelf(wide, deep, "stone", low, count)
    m.rocky(tris, 0.3, 0.45, 0.2, 0.34, seed=wide * 0.3)
    m.sight()


def edge_blooms(m, count, box, looks, size=(0.9, 1.4)):
    r = m.rng
    for k, (p, d) in enumerate(m.above(count, box, 1.5, -2.0)):
        m.bloom(p, d, r.uniform(*size), looks[k % len(looks)], r.choice((7, 9)), 2, r.uniform(0.3, 0.8), r.uniform(0.4, 1.6))


@model(SHELF_VIEW, 103)
def dive_shelf_pier_a(m, r):
    """Цветочная поляна: цветы шести раскрасок, трава, ракушка-веер."""
    ledge(m, 18, 11)
    edge_blooms(m, 11, (-7.5, 7.5, 3.0, 9), ("rose", "sky", "sun", "violet", "mint", "poppy"))
    m.sight()
    for k, (p, _) in enumerate(m.above(9, (-7.5, 7.5, 0.4, 4), 1.6)):
        m.tuft(p - UP * 0.2, "weed" if k % 4 else "weed_red", 7, r.uniform(2.6, 5.4), 0.46, 1.2)
    m.scallop(Matrix.Translation((-4.6, 0.5, 6.4)) @ Matrix.Rotation(0.4, 4, "Y") @ Matrix.Rotation(-0.75, 4, "X"), 1.7, "shell_pink", "shell_inner", 11, 0.36, 0.07, 1.95, 7, 0.06, 4)
    m.bush((5.6, -0.1, 3.4), UP, 3.8, "r_orange", 7, 2, 0.09)


@model(SHELF_VIEW, 104)
def dive_shelf_pier_b(m, r):
    """Сваи старого причала с сетью и спасательным кругом, губки, цветы прохладных тонов."""
    ledge(m, 20, 12)
    for x, z, h, a in ((-7.4, 3.4, 9.5, 0.1), (-4.6, 2.2, 7.0, -0.07), (7.2, 2.6, 8.4, -0.12)):
        q = Matrix.Rotation(a, 3, "Z")
        base = Vector((x, -0.6, z))
        m.tube([base, base + q @ Vector((0, h * 0.5, 0)), base + q @ Vector((0, h, 0)), base + q @ Vector((0, h + 0.4, 0))], [0.78, 0.72, 0.68, 0.4], "plank", 12, jitter=0.05)
        for y in (0.45, 0.52, 0.59):
            m.tube([base + q @ Vector((math.cos(k / 14 * TAU) * 0.8, h * y, math.sin(k / 14 * TAU) * 0.8)) for k in range(14)], 0.12, "rope", 5, closed=True)
    grid = [[Vector((-7.3 + 2.7 * j / 6, 7.4 - i * 0.95 - 0.9 * math.sin(j / 6 * math.pi), 3.7 - 1.2 * j / 6 + 0.7 * math.sin(i * 0.8))) for j in range(7)] for i in range(7)]
    for row in grid:
        m.tube(row, 0.05, "rope", 4)
    for j in range(7):
        m.tube([row[j] for row in grid], 0.05, "rope", 4)
    c = Vector((7.35, 5.0, 3.75))
    for k in range(8):  # спасательный круг: белые и красные доли
        a0 = k / 8 * TAU
        m.tube([c + Vector((math.cos(a0 + j / 4 * TAU / 8) * 1.35, math.sin(a0 + j / 4 * TAU / 8) * 1.35, 0.12)) for j in range(5)], 0.42, "plastic_red" if k % 2 else "plastic_white", 9, caps=False)
    edge_blooms(m, 8, (-8, 8, 4.5, 9.5), ("indigo", "cream", "sky", "peach"))
    m.pipes((3.0, 0.0, 3.4), UP, 3.8, "r_yellow", 6)
    m.sight()
    for k, (p, _) in enumerate(m.above(7, (-8.5, 8.5, 0.5, 4), 1.8, flat_=0.7)):
        if p.y < 1.5:
            m.tuft(p - UP * 0.2, "weed", 7, r.uniform(2.6, 4.6), 0.46, 1.2)


@model(SHELF_VIEW, 201)
def dive_spur_pier_1(m, r):
    """Песчаная коса: раскрытая раковина с жемчужиной, цветы тёплых тонов."""
    ledge(m, 15, 9, 2200, 7, 6)
    for k, a in ((0, -1.15), (1, 0.1)):
        m.scallop(Matrix.Translation((-1.8, 0.45, 2.6 + k * 0.5)) @ Matrix.Rotation(0.25, 4, "Y") @ Matrix.Rotation(a, 4, "X"), 3.3, "shell_pink", "shell_inner", 13, 0.34, 0.07, 1.95, 8, 0.06, 4)
    m.blob((-1.4, 1.25, 4.5), (0.85,) * 3, "pearl", 3)
    m.star(Vector((3.6, 0.35, 6.0)), 1.3, "star_orange", tris=420)
    m.spiral((5.2, 0.5, 3.4), 1.1, "shell_blue", Matrix.Rotation(1.2, 3, "Z"))
    edge_blooms(m, 6, (-6.4, 6.6, 5.0, 8), ("sun", "rose", "cream"), (0.8, 1.2))
    m.sight()
    for k, (p, _) in enumerate(m.above(8, (-6, 6.5, 0.5, 2.6), 1.4)):
        if p.y < 1.4:
            m.tuft(p - UP * 0.2, "weed" if k % 3 else "weed_red", 7, r.uniform(3.2, 5.8), 0.5, 1.4)


@model(SHELF_VIEW, 202)
def dive_spur_pier_2(m, r):
    """Расписная амфора в цветах: из горлышка растёт букет."""
    ledge(m, 15, 9, 2200, 7, 6)
    m.at = Matrix.Translation((-1.6, 0.0, 3.8)) @ Matrix.Rotation(0.2, 4, "Z") @ Matrix.Scale(1.15, 4)
    m.lathe((0, 0, 0), [(0.3, 0), (1.1, 0.9), (1.35, 2.0), (1.0, 3.2), (0.46, 3.9), (0.5, 4.5), (0.72, 4.8), (0.5, 4.8), (0.36, 4.2)], "clay", 20)
    for s in (-1, 1):
        m.tube([(s * 0.95, 3.1, 0), (s * 1.5, 3.7, 0), (s * 1.1, 4.4, 0), (s * 0.5, 4.3, 0)], 0.15, "clay", 7)
    m.at = None
    top = Vector((-2.7, 5.4, 3.8))
    for k, look in enumerate(("poppy", "sky", "sun", "violet", "cream", "mint")):
        a = k * 2.4
        m.bloom(top, Vector((math.cos(a) * 0.9, 0.7, math.sin(a) * 0.7)), 1.15, look, 8, 2, 0.5, 1.5 + 0.35 * (k % 3))
    m.bush((3.6, 0.0, 3.0), UP, 4.2, "r_red", 8, 2, 0.085)
    m.whorl((5.4, 0.0, 5.6), UP, 2.2, "r_pink", 20)
    m.blob((1.8, 0.3, 6.6), (1.2, 0.9, 1.1), "t_brain", 3, 0.05)
    edge_blooms(m, 5, (-6.4, 6.6, 5.4, 8), ("violet", "peach", "sky"), (0.8, 1.2))


@model(SHELF_VIEW, 203)
def dive_spur_pier_3(m, r):
    """Старинные часы и карта моряка: латунный глобус, свиток, фонарь, россыпь монет."""
    from depths import coins, lantern

    ledge(m, 16, 9, 2200, 7, 6)
    c = Vector((-2.0, 3.4, 3.8))  # глобус в оправе
    m.blob(c, (2.0, 2.0, 2.0), "globe_old", 4)
    q = Matrix.Rotation(0.4, 3, "Z")
    m.tube([c + q @ Vector((math.cos(k / 26 * TAU) * 2.35, math.sin(k / 26 * TAU) * 2.35, 0)) for k in range(26)], 0.14, "brass_old", 7, closed=True)
    m.tube([c + Vector((math.cos(k / 26 * TAU) * 2.5, 0, math.sin(k / 26 * TAU) * 2.5)) for k in range(26)], 0.13, "brass_old", 7, closed=True)
    m.lathe((-2.0, -0.2, 3.8), [(1.5, 0), (1.45, 0.3), (0.5, 0.6), (0.3, 1.0), (0.42, 1.3)], "brass_old", 18)
    coins(m, (3.6, 0.0, 5.2), 2.2, 0.7, 26)
    m.gem((3.2, 0.9, 6.0), 0.5, "ruby")
    m.gem((4.6, 0.7, 5.2), 0.42, "gem_blue")
    m.tube([(5.8, -0.4, 2.4), (5.9, 3.4, 2.5), (5.6, 5.2, 3.0), (4.8, 5.6, 3.6)], 0.2, "plank", 8)
    lantern(m, (4.8, 4.3, 3.7), 0.85)
    m.bush((-5.8, 0.0, 4.6), UP, 2.8, "r_orange", 6, 2, 0.1)
    edge_blooms(m, 4, (-6.6, 1.5, 6.0, 8), ("sun", "poppy", "violet"), (0.8, 1.1))


def meadow(m, r, looks, corals, size=(17, 10.5)):
    """Цветочный уступ без вещей: их четыре разных, поэтому соседние не похожи."""
    ledge(m, size[0], size[1], 2400, 8, 6)
    edge_blooms(m, 9, (-7.2, 7.2, 3.2, 8.6), looks, (0.9, 1.6))
    m.bush((-5.2, -0.1, 3.0), UP, 4.4, corals[0], 7, 2, 0.09)
    m.sight()
    for k, (p, _) in enumerate(m.above(6, (-7, 7, 0.4, 3.4), 1.8, flat_=0.7)):
        if p.y < 1.4:
            m.tuft(p - UP * 0.2, "weed" if k % 3 else "weed_red", 7, r.uniform(2.8, 5.6), 0.5, 1.3)


@model(SHELF_VIEW, 105)
def dive_shelf_pier_c(m, r):
    """Уступ с маками, лаймовыми цветами и бочонками губок."""
    meadow(m, r, ("poppy", "lime", "cream", "indigo"), ("r_yellow",))
    m.pipes((3.6, -0.1, 3.0), UP, 5.0, "r_purple", 7)
    m.spiral((0.6, 0.2, 7.4), 1.0, "shell_orange", Matrix.Rotation(1.3, 3, "Z"))
    m.blob((6.2, 0.2, 5.4), (1.4, 1.1, 1.3), "t_green", 3, 0.05)


@model(SHELF_VIEW, 106)
def dive_shelf_pier_d(m, r):
    """Уступ с веером, актиниями и звездой, цветы персиковые и небесные."""
    meadow(m, r, ("peach", "sky", "violet", "sun", "rose"), ("r_teal",))
    m.fan((3.4, -0.2, 2.4), UP, 6.6, "r_pink", 5)
    m.whorl((5.8, -0.1, 5.4), UP, 2.6, "r_orange", 18)
    m.star(Vector((-1.4, 0.3, 7.4)), 1.3, "star_violet", tris=360)


@model(SHELF_VIEW, 107)
def dive_perch_pier(m, r):
    """Полочка под находку: середина пустая."""
    ledge(m, 9.5, 7, 1300, 5, 4)
    for x, z in ((-4.0, 1.6), (3.9, 1.2), (-1.0, 0.7)):
        m.tuft((x, -0.3, z), "weed", 6, r.uniform(2.6, 4.2), 0.42, 1.0)


# --- Уступы рифа -------------------------------------------------------------------------------


@model(SHELF_VIEW, 113, "reef")
def dive_shelf_reef_a(m, r):
    """Лестница настольных кораллов, ветвистые кусты, цветы."""
    ledge(m, 18, 11)
    for x, z, rad, h, mat in ((-4.6, 3.6, 3.8, 3.2, "t_table"), (-1.4, 2.4, 3.2, 5.6, "t_pink"), (-6.4, 6.4, 2.5, 1.6, "t_green")):
        m.table((x, -0.2, z), rad, mat, h, (r.uniform(-0.1, 0.12), r.uniform(-0.1, 0.1)), 26)
    m.bush((5.0, -0.2, 3.6), UP, 5.2, "r_red", 8, 2, 0.085)
    m.bush((7.0, -0.4, 6.2), UP, 3.2, "r_yellow", 6, 2, 0.1)
    m.whorl((-1.8, -0.2, 8.2), UP, 2.4, "r_teal", 20)
    edge_blooms(m, 8, (-7, 7, 5.6, 9), ("sky", "poppy", "lime", "cream", "indigo"))


@model(SHELF_VIEW, 114, "reef")
def dive_shelf_reef_b(m, r):
    """Трубчатые губки, мозговики, морской веер и клумба."""
    ledge(m, 20, 12)
    m.pipes((-5.4, -0.1, 4.0), UP, 6.4, "r_purple", 8)
    m.pipes((-1.6, -0.1, 2.6), UP, 4.6, "r_yellow", 6)
    m.fan((3.6, -0.2, 2.6), UP, 7.6, "r_pink", 5)
    m.blob((5.6, 0.4, 5.6), (2.1, 1.7, 1.9), "t_brain", 4, 0.05)
    m.blob((2.6, 0.2, 7.2), (1.3, 1.0, 1.2), "t_green", 3, 0.06)
    m.bush((-3.2, -0.1, 7.6), UP, 2.8, "r_orange", 7, 1)
    edge_blooms(m, 8, (-8, 8, 5.6, 9.6), ("violet", "sun", "mint", "peach", "rose"))


@model(SHELF_VIEW, 231, "reef")
def dive_spur_reef_1(m, r):
    """Детский сад кораллов: мозговики, первые веточки, пара цветков."""
    ledge(m, 15, 9, 2200, 7, 6)
    for x, z, s, mat in ((-2.6, 3.4, 2.5, "t_brain"), (1.6, 2.8, 1.9, "t_pink"), (4.4, 4.6, 1.4, "t_green"), (-5.2, 5.4, 1.1, "t_green")):
        m.blob((x, s * 0.3, z), (s, s * 0.85, s * 0.95), mat, 4, 0.05)
    m.bush((5.8, 0.0, 2.4), UP, 3.4, "r_yellow", 7, 2, 0.1)
    m.whorl((-3.6, 0, 6.6), UP, 2.0, "r_teal", 18)
    m.star(Vector((3.0, 0.2, 6.8)), 1.0, "star_orange", tris=360)
    edge_blooms(m, 6, (-6, 6.4, 4.8, 8), ("cream", "sky", "peach"), (0.8, 1.2))


@model(SHELF_VIEW, 232, "reef")
def dive_spur_reef_2(m, r):
    """Башня из настольных кораллов, трубы и веер."""
    ledge(m, 15, 9, 2200, 7, 6)
    for k, (h, rad, mat) in enumerate(((1.6, 4.2, "t_table"), (3.7, 3.4, "t_pink"), (5.7, 2.6, "t_green"), (7.4, 1.8, "t_table"))):
        m.table((-2.0 + 0.5 * math.sin(k * 2), -0.2 if k == 0 else h - 1.9, 3.8 + 0.3 * math.cos(k * 2)), rad, mat, 1.9, (0.05, 0.07 * (-1) ** k), 26)
    m.pipes((4.4, -0.2, 3.6), UP, 6.2, "r_purple", 7)
    m.fan((1.8, -0.2, 1.8), UP, 7.6, "r_orange", 5)
    edge_blooms(m, 7, (-6, 6.6, 6.0, 8.4), ("poppy", "sun", "sky", "violet"))


@model(SHELF_VIEW, 233, "reef")
def dive_spur_reef_3(m, r):
    """Неоновый сад: светятся актинии и кончики веток."""
    ledge(m, 16, 9, 2200, 7, 6)
    for x, z, h in ((-3.6, 3.0, 6.5), (0.4, 2.2, 8.5), (4.0, 3.2, 6.0), (-6.0, 5.0, 3.6), (6.2, 5.6, 3.2)):
        base = Vector((x, -0.4, z))
        for k in range(6):
            a = k * 2.4 + x
            d = (UP * 1.5 + Vector((math.cos(a), 0, math.sin(a) * 0.8)) * (0.2 + 0.16 * k)).normalized()
            q = h * r.uniform(0.6, 1.0)
            bend = Vector((math.cos(a + 1), 0, math.sin(a + 1))) * 0.4
            tip = base + d * q + bend
            m.tube([base, base + d * q * 0.5, tip], [h * 0.07, h * 0.055, h * 0.042], "r_purple", 8, tip=(0, 0.8), jitter=0.05)
            with m.glow():
                m.blob(tip + d * 0.1, (h * 0.055,) * 3, "glow", 2)
    m.whorl((-1.8, -0.2, 6.4), UP, 2.8, "r_pink", 22, True)
    m.whorl((3.0, -0.2, 6.8), UP, 2.2, "r_teal", 18, True)
    m.table((-5.2, -0.3, 2.0), 2.6, "t_pink", 3.4, (0.05, 0.1), 22)
    edge_blooms(m, 5, (-6.6, 6.6, 6.4, 8.4), ("indigo", "violet", "sky"), (0.8, 1.2))


@model(SHELF_VIEW, 115, "reef")
def dive_shelf_reef_c(m, r):
    """Клумба с огненными ветками и мозговиками."""
    meadow(m, r, ("sun", "violet", "mint", "poppy"), ("r_red",))
    m.blob((3.2, 0.5, 3.2), (2.3, 1.9, 2.1), "t_pink", 4, 0.05)
    m.blob((5.9, 0.1, 5.2), (1.3, 1.0, 1.2), "t_brain", 3, 0.06)
    m.whorl((-1.2, -0.1, 7.2), UP, 2.0, "r_yellow", 18)
    m.pipes((0.2, -0.1, 2.0), UP, 5.2, "r_teal", 6)


@model(SHELF_VIEW, 116, "reef")
def dive_shelf_reef_d(m, r):
    """Два веера, столы и цветы холодных тонов."""
    meadow(m, r, ("sky", "rose", "indigo", "lime", "cream"), ("r_orange",))
    m.fan((1.2, -0.2, 2.0), UP, 7.4, "r_purple", 5)
    m.table((5.2, -0.2, 3.4), 2.9, "t_green", 3.2, (0.1, 0.08), 24)
    m.table((6.6, -0.3, 6.0), 1.9, "t_table", 1.6, (0.12, 0.05), 20)
    m.star(Vector((-2.4, 0.3, 7.2)), 1.2, "star_orange", tris=360)


@model(SHELF_VIEW, 117, "reef")
def dive_perch_reef(m, r):
    """Полочка под находку: середина пустая."""
    ledge(m, 9.5, 7, 1300, 5, 4)
    m.bush((-3.9, -0.2, 1.4), UP, 2.6, "r_yellow", 5, 1, 0.12)
    m.bush((4.0, -0.2, 1.2), UP, 2.4, "r_red", 5, 1, 0.12)


if __name__ == "__main__":
    main()
