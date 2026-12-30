"""Секции биомов погружения (client/DiveScene): у каждого биома их три — начало, середина, конец.
Стены, уступы и середина биома — в dive.py. Здесь то, чем секции различаются:
  dive_spur_<биом>_<1–3>  выступ с приметой секции, растёт из стены ближе к крючку;
  dive_nest_<биом>_<1|3>  место яйца в начале и в конце биома (в середине — dive_nest_<биом>);
  dive_land_<биом>_<1|3>  достопримечательность вдали.

Запуск: blender -b --factory-startup -P art/harbor/depths.py -- [имя …]
Меры те же, что в dive.py: лицо в +Z, верх уступа и гнезда y = 0, яйцо лежит в нуле.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dive
from dive import CORALS, GLOW, NEST_VIEW, SHELF_VIEW, TAU, UP, Dive, Matrix, Vector, basalt, bed, mound, sandtop, smoker, snowtop

LAND_VIEW = (0.3, 0.14, 1.3)
SHINE = {
    "pier": (255, 206, 96), "reef": (255, 96, 214), "mangrove": (170, 255, 120),
    "ocean": (84, 226, 255), "frozen": (130, 255, 226), "volcanic": (255, 132, 36),
}
for _zone, _color in SHINE.items():
    for _kind in ("spur", "nest", "land"):
        for _part in (1, 2, 3):
            GLOW[f"dive_{_kind}_{_zone}_{_part}"] = _color
ALL = []


def model(view, seed, tex=1024):
    """Обёртка: имя модели — имя функции, в функцию приходят модель и её случайные числа."""
    def wrap(build):
        def run():
            m = Dive(build.__name__, tex, seed)
            build(m, m.rng)
            m.finish(view=view)
        run.__name__ = build.__name__
        ALL.append(run)
        return run
    return wrap


def around(count, rx, rz, start=0.0):
    """Точки венца вокруг яйца: угол, направление наружу, место, спереди ли она."""
    for k in range(count):
        a = start + k / count * TAU
        d = Vector((math.cos(a), 0, math.sin(a) * rz / rx))
        yield k, a, d, d * rx, math.sin(a) > 0.32


def ground(m, x, z, sink=0.15, top=3.0):
    """Точка на поверхности под (x, z), чуть утопленная: звёзды, трава и фонари не висят в воздухе."""
    m.sight()
    got = m.hit((x, top, z), (0, -1, 0))
    return Vector((x, (got[0].y if got else -0.4) - sink, z))


def hang(m, x, z, low=-5.0):
    """Точка на нижней стороне выступа над (x, z): отсюда растёт сосулька."""
    got = m.hit((x, low, z), (0, 1, 0))
    return Vector((x, got[0].y + 0.4, z)) if got and got[0].y < 0 else None


def lantern(m, at, s, frame="iron"):
    """Фонарь: светящаяся колба в оправе."""
    at = Vector(at)
    with m.glow():
        m.blob(at, (s * 0.62, s * 0.98, s * 0.62), "glow", 2)
    for y, w in ((-0.95, 0.72), (0.95, 0.72)):
        m.tube([at + UP * s * (y - 0.12), at + UP * s * (y + 0.12)], s * w, frame, 10)
    for k in range(4):
        a = k / 4 * TAU + 0.4
        d = Vector((math.cos(a), 0, math.sin(a))) * s * 0.68
        m.tube([at + d - UP * s * 0.9, at + d * 1.12, at + d + UP * s * 0.9], s * 0.08, frame, 5)
    m.lathe(at + UP * s, [(s * 0.7, 0), (s * 0.34, s * 0.5), (s * 0.08, s * 0.72)], frame, 10)


def bell(m, top, w, arms=8, trail=1.0):
    """Медуза-фонарь: купол и щупальца, всё светится."""
    top = Vector(top)
    r = m.rng
    with m.glow():
        m.lathe(top, [(w * 0.72, -w * 0.3), (w * 1.02, -w * 0.18), (w * 0.98, w * 0.14), (w * 0.68, w * 0.5), (w * 0.3, w * 0.68), (w * 0.04, w * 0.72)], "glow", 18)
        for k in range(arms):
            a = k / arms * TAU
            p = top + Vector((math.cos(a) * w * 0.7, -w * 0.2, math.sin(a) * w * 0.7))
            h = w * trail * r.uniform(1.2, 2.2)
            m.tube([p, p + Vector((0.12 * w, -h * 0.35, 0)), p + Vector((-0.1 * w, -h * 0.7, 0.05)), p + Vector((0.05, -h, 0))], [w * 0.09, w * 0.07, w * 0.05, w * 0.02], "glow", 5)


def petal(m, base, out, length, width, mat, curl=0.5, glow=False):
    """Лепесток: лодочка, что поднимается наружу и загибается."""
    base, out = Vector(base), Vector(out).normalized()
    side = out.cross(UP).normalized()
    rows, cols = 9, 7
    grid = []
    for i in range(rows):
        t = i / (rows - 1)
        lift = math.sin(t * math.pi * (0.5 + 0.22 * curl))
        c = base + out * length * (t * 0.62 + 0.12 * t * t) + UP * length * 0.72 * lift
        w = width * math.sin((t * 0.88 + 0.12) * math.pi) ** 0.7
        grid.append([c + side * w * (j / (cols - 1) - 0.5) * 2 + (UP - out * 0.6).normalized() * abs(j / (cols - 1) - 0.5) ** 2 * width * 1.1 for j in range(cols)])
    m.sheet(grid, mat)
    if glow:
        with m.glow():
            m.tube([g[cols // 2] + (UP - out).normalized() * 0.06 for g in grid[1:-1]], [0.05 + 0.07 * math.sin(i / 6 * math.pi) for i in range(rows - 2)], "glow", 5)


def coins(m, center, r, h, count):
    """Золотая горка: насыпь и монеты поверх, как попало."""
    c, rng = Vector(center), m.rng
    m.boulder(c, (r, h, r * 0.85), "gold", 3, 0, 0.12, 0.0)
    for _ in range(count):
        a, q = rng.uniform(0, TAU), math.sqrt(rng.uniform(0, 1))
        y = h * (1 - q * q) ** 0.6
        n = Vector((rng.uniform(-0.6, 0.6) + math.cos(a) * q, 1, rng.uniform(-0.6, 0.6) + math.sin(a) * q))
        m.coin(c + Vector((math.cos(a) * r * q, y + 0.1, math.sin(a) * r * 0.85 * q)), n, rng.uniform(0.34, 0.5), "gold_light" if rng.random() < 0.5 else "gold", 8)


def chest(m, at, turn, s):
    """Раскрытый сундук, полный золота."""
    m.at = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Y") @ Matrix.Scale(s, 4)
    m.box((0, 0.6, 0), (2.4, 1.2, 1.5), "plank", chamfer=0.06)
    for x in (-1.0, 0, 1.0):
        m.box((x, 0.6, 0), (0.22, 1.28, 1.6), "iron", chamfer=0.04)
    lid = [(0.75 * math.cos(math.pi * k / 7), 0.62 * math.sin(math.pi * k / 7)) for k in range(8)]
    q = Matrix.Translation((0, 1.2, -0.75)) @ Matrix.Rotation(-1.15, 4, "X")
    m.sheet([[q @ Vector((x, y, z + 0.75)) for z, y in lid] for x in (-1.2, -0.4, 0.4, 1.2)], "plank")
    for x in (-1.0, 1.0):
        m.tube([q @ Vector((x, y * 1.05, z + 0.75)) for z, y in lid], 0.09, "iron", 5)
    m.at = m.at @ Matrix.Translation((0, 1.15, 0))
    coins(m, (0, 0, 0), 1.0, 0.45, 16)
    m.gem((0.4, 0.5, 0.35), 0.24, "ruby")
    m.gem((-0.45, 0.48, 0.3), 0.22, "gem_blue")
    m.at = None


def reeds(m, spots, mats, low, high, width=1.2, lean=2.0):
    """Заросли лент: каждая своей длины."""
    r = m.rng
    for k, p in enumerate(spots):
        m.ribbon(Vector(p), r.uniform(low, high), width * r.uniform(0.75, 1.2), mats[k % len(mats)], (r.uniform(-lean, lean), r.uniform(-0.5, lean * 0.5)), 1.0, 11)


def arc(count, rx, rz, a0=1.0, a1=2.0):
    """Точки дугой позади яйца: от a0 до a1 в долях π."""
    for k in range(count):
        a = math.pi * (a0 + (a1 - a0) * (k + 0.5) / count)
        yield k, Vector((math.cos(a) * rx, -0.5, math.sin(a) * rz))


# --- 1. Солнечное мелководье ----------------------------------------------------------------


@model(SHELF_VIEW, 201)
def dive_spur_pier_1(m, r):
    """Песчаная коса: раскрытая раковина с жемчужиной, трава, звёзды."""
    m.shelf(15, 9, "c_pier", 7, 6)
    sandtop(m, 15, 9)
    for k, z, a in ((0, 3.0, -1.15), (1, 3.2, 0.1)):
        m.scallop(Matrix.Translation((-1.8, 0.45, 2.4 + k * 0.5)) @ Matrix.Rotation(0.25, 4, "Y") @ Matrix.Rotation(a, 4, "X"), 3.3, "shell_pink", "shell_inner", 11, 0.34, 0.07, 1.95, 7, 0.06, 4)
    m.blob((-1.4, 1.25, 4.4), (0.85,) * 3, "pearl", 3)
    m.star(Vector((3.6, 0.5, 6.0)), 1.3, "star_orange", tris=360)
    m.star(Vector((-5.2, 0.4, 5.4)), 0.9, "star_violet", tris=260)
    m.spiral((5.4, 0.6, 3.4), 1.1, "shell_blue", Matrix.Rotation(1.2, 3, "Z"))
    m.sight()
    for k, (p, _) in enumerate(m.above(10, (-6, 6.5, 0.5, 3.4), 1.5)):
        m.tuft(p - UP * 0.2, "weed" if k % 3 else "weed_red", 8, r.uniform(3.2, 5.8), 0.5, 1.4)


@model(SHELF_VIEW, 202)
def dive_spur_pier_2(m, r):
    """Старая бочка и амфора, из них растут кораллы."""
    m.shelf(15, 9, "c_pier", 7, 6)
    sandtop(m, 15, 9)
    m.at = Matrix.Translation((-2.4, 1.5, 3.6)) @ Matrix.Rotation(0.5, 4, "Y") @ Matrix.Rotation(1.3, 4, "Z") @ Matrix.Scale(1.9, 4)
    m.lathe((0, -0.95, 0), [(0.58, 0), (0.7, 0.5), (0.75, 0.95), (0.7, 1.4), (0.58, 1.9), (0.5, 1.9), (0.5, 1.6)], "plank", 16)
    for y in (-0.6, 0.6):
        m.tube([(0, y - 0.09, 0), (0, y + 0.09, 0)], 0.73, "iron", 16)
    m.at = Matrix.Translation((3.6, 0.2, 4.4)) @ Matrix.Rotation(-0.35, 4, "Z")
    m.lathe((0, 0, 0), [(0.3, 0), (1.1, 0.9), (1.35, 2.0), (1.0, 3.2), (0.46, 3.9), (0.5, 4.5), (0.72, 4.8), (0.5, 4.8), (0.36, 4.2)], "clay", 16)
    for s in (-1, 1):
        m.tube([(s * 0.95, 3.1, 0), (s * 1.5, 3.7, 0), (s * 1.1, 4.4, 0), (s * 0.5, 4.3, 0)], 0.15, "clay", 6)
    m.at = None
    m.bush((-4.4, 0.4, 3.0), UP, 4.4, "r_red", 8, 2, 0.09)
    m.bush((0.6, 0.3, 6.4), UP, 2.8, "r_yellow", 7, 1)
    m.pipes((5.8, 0.2, 2.6), UP, 4.4, "r_purple", 6)
    m.whorl((-4.8, 0.3, 6.2), UP, 2.2, "r_pink", 18)
    m.sight()
    for k, (p, _) in enumerate(m.above(7, (-6, 6.5, 0.5, 2.6), 1.6)):
        m.tuft(p - UP * 0.2, "weed", 7, r.uniform(3.0, 5.0), 0.5, 1.3)


@model(SHELF_VIEW, 203)
def dive_spur_pier_3(m, r):
    """Клад: сундук на золотой горе, фонари."""
    m.shelf(16, 9, "c_pier", 7, 6)
    sandtop(m, 16, 9)
    coins(m, (0.2, 0.1, 4.2), 5.0, 2.0, 60)
    chest(m, (-0.8, 1.5, 3.4), 0.25, 1.75)
    for x, z, mat in ((3.6, 6.0, "ruby"), (-4.2, 6.2, "sea_gem"), (1.2, 7.4, "gem_blue"), (4.6, 4.2, "gem_green")):
        m.gem((x, 0.8, z), 0.62, mat)
    m.tube([(5.8, -0.4, 2.4), (5.9, 3.4, 2.5), (5.6, 5.2, 3.0), (4.8, 5.6, 3.6)], 0.2, "plank", 7)
    lantern(m, (4.8, 4.3, 3.7), 0.85)
    m.tube([(-6.2, -0.4, 3.0), (-6.4, 2.6, 3.0)], 0.2, "plank", 7)
    lantern(m, (-6.4, 3.5, 3.0), 0.75)
    m.bush((-5.4, 0.1, 5.2), UP, 2.6, "r_orange", 6, 1)


@model(NEST_VIEW, 211)
def dive_nest_pier_1(m, r):
    """Яйцо в огромной раковине на песке."""
    mound(m, "c_pier")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    m.scallop(Matrix.Translation((0, 0.2, -4.6)) @ Matrix.Rotation(-1.28, 4, "X"), 9.6, "shell_pink", "shell_inner", 13, 0.3, 0.05, 2.05, 9, 0.05, 4)
    for k, a, d, p, front in around(13, 4.9, 4.5, 0.12):
        if front or k % 2:
            m.blob(p + UP * 0.05, (0.55 if front else 0.75,) * 3, "pearl", 3)
        else:
            m.boulder(p, (1.2, 0.9, 1.0), "pebble", 3, 6, 0.16)
    m.star(ground(m, 5.8, 5.4, 0.1), 1.6, "star_orange", tris=460)
    m.star(ground(m, -7.2, 4.6, 0.1), 1.2, "star_violet", tris=360)
    m.spiral((8.4, 0.3, 2.2), 1.7, "shell_blue", Matrix.Rotation(1.2, 3, "X"))
    m.scallop(Matrix.Translation(ground(m, -4.2, 7.2, 0.1)) @ Matrix.Rotation(0.5, 4, "Y") @ Matrix.Rotation(-0.4, 4, "X"), 1.4, "shell_orange", "shell_inner")
    for k, p in arc(18, 10.8, 6.6, 0.92, 2.08):
        if abs(p.x) < 7.6:
            continue  # трава проткнула бы раковину
        m.tuft(ground(m, p.x, p.z, 0.3), "weed" if k % 3 else "weed_red", 8, r.uniform(3.4, 6.8), 0.55, 1.6)


@model(NEST_VIEW, 213)
def dive_nest_pier_3(m, r):
    """Яйцо в пиратской сокровищнице."""
    mound(m, "c_pier")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    for k, a, d, p, front in around(11, 5.4, 5.0, 0.2):
        coins(m, p - UP * 0.4, 2.1 if front else 2.6, 0.9 if front else 1.9, 5)
    for k, a, d, p, front in around(8, 5.2, 4.8, 0.5):
        m.gem(p + UP * (0.9 if front else 1.8), 0.58, ("ruby", "sea_gem", "gem_blue", "violet_gem")[k % 4])
    chest(m, (-7.6, -0.2, -3.4), 0.6, 2.5)
    # Обломок мачты со штурвалом.
    m.tube([(8.6, -1, -5.0), (8.2, 5, -5.2), (7.4, 12.5, -5.6)], [0.75, 0.62, 0.5], "plank", 11, jitter=0.05)
    m.tube([(4.4, 9.4, -5.4), (11.4, 9.0, -5.2)], 0.3, "plank", 8)
    c = Vector((8.0, 5.0, -4.2))
    m.tube([(8.2, 5.0, -5.4), c + Vector((0, 0, 0.35))], 0.42, "iron", 9)
    m.tube([c + Vector((math.cos(k / 18 * TAU) * 2.1, math.sin(k / 18 * TAU) * 2.1, 0)) for k in range(18)], 0.24, "wood_red", 7, closed=True)
    for k in range(8):
        a = k / 8 * TAU
        m.tube([c, c + Vector((math.cos(a), math.sin(a), 0)) * 2.9], [0.13, 0.17], "wood_red", 6)
    lantern(m, (4.9, 8.1, -5.3), 0.9)
    lantern(m, (11.0, 7.8, -5.1), 0.8)
    lantern(m, ground(m, -11.2, 2.6, -0.95), 0.95)
    lantern(m, ground(m, 11.2, 3.0, -0.85), 0.85)
    m.bush((-10.8, -0.6, -0.6), UP, 4.4, "r_red", 7, 2, 0.095)
    m.bush((3.0, -0.4, -7.2), UP, 4.0, "r_orange", 7, 2, 0.1)
    for k, p in arc(8, 11.4, 7.4, 1.0, 1.75):
        if (p - Vector((-7.6, -0.5, -3.4))).length < 4.6:
            continue  # здесь сундук
        m.tuft(ground(m, p.x, p.z, 0.3), "weed", 7, r.uniform(3, 5.4), 0.5, 1.5)


@model(LAND_VIEW, 221)
def dive_land_pier_1(m, r):
    """Затонувший маяк: стоит с наклоном и всё ещё светит."""
    m.shelf(32, 15, "c_pier", 13, 10)
    sandtop(m, 32, 15)
    m.at = Matrix.Translation((-1.5, -0.6, 5.0)) @ Matrix.Rotation(0.16, 4, "Z")
    for k in range(5):
        y, w = k * 4.3, 4.6 - k * 0.42
        m.lathe((0, y, 0), [(w, 0), (w - 0.4, 4.3)], ("red", "white")[k % 2], 20)
    m.lathe((0, 21.3, 0), [(2.4, 0), (3.6, 0.3), (3.6, 0.9), (2.2, 1.0)], "iron", 20)
    with m.glow():
        m.lathe((0, 22.2, 0), [(1.7, 0), (1.95, 1.2), (1.7, 2.8)], "glow", 14)
        for y in (5.6, 12.4):
            m.blob((0.5, y, 4.4 - y * 0.09), (0.62, 0.95, 0.4), "glow", 2)
    for k in range(8):
        a = k / 8 * TAU
        m.tube([(math.cos(a) * 2.1, 22.2, math.sin(a) * 2.1), (math.cos(a) * 2.0, 25.1, math.sin(a) * 2.0)], 0.15, "iron", 5)
        m.tube([(math.cos(a) * 3.4, 22.2, math.sin(a) * 3.4), (math.cos(a) * 3.4, 23.6, math.sin(a) * 3.4)], 0.1, "iron", 5)
    m.tube([(math.cos(k / 20 * TAU) * 3.4, 23.6, math.sin(k / 20 * TAU) * 3.4) for k in range(20)], 0.12, "iron", 5, closed=True)
    m.lathe((0, 25.0, 0), [(2.5, 0), (1.5, 1.5), (0.3, 2.4), (0.12, 3.6)], "red", 18)
    m.at = None
    for x, z, s in ((-9, 7, 2.6), (7.6, 8, 3.2), (11.4, 5, 2.2), (-13, 9, 2.0)):
        m.boulder((x, 0, z), (s * 1.3, s, s), "c_pier", 3, 8)
    m.sight()
    for k, (p, _) in enumerate(m.above(18, (-15, 15, 8, 13), 1.8)):
        if p.y > 5:
            continue  # на куполе маяка трава не растёт
        m.tuft(p - UP * 0.3, "weed" if k % 4 else "weed_red", 7, r.uniform(3.0, 6.0), 0.55, 1.5)
    for k, (p, d) in enumerate(m.front(11, (-7, 6, 1, 14), -0.4, 3)):
        if min((p - Vector((-1.5 - 0.16 * y, y - 0.6, 9))).length for y in (5.6, 12.4)) > 2.6:  # окна открыты
            m.bush(p, d, r.uniform(1.8, 2.8), CORALS[k % 6], 6, 1, 0.11, 5)


@model((-0.35, 0.14, 1.3), 223)
def dive_land_pier_3(m, r):
    """Корма пиратского корабля: окна горят, на палубе мачта с рваным парусом."""
    m.shelf(38, 16, "c_pier", 13, 12)
    sandtop(m, 38, 16)
    m.at = Matrix.Translation((1, 0.4, 6)) @ Matrix.Rotation(0.09, 4, "Z")

    def rib(x, u):  # поперечник корпуса: x вдоль, u от −1 до 1 через киль
        t = (x + 16) / 31
        wide = 5.0 * min(1, 0.9 + 0.3 * t) * (1 - (max(0, t - 0.62) / 0.4) ** 1.8)  # корма широкая, нос острый
        high = 6.4 + 3.4 * (2 * t - 1) ** 2 + (2.6 if x < -6 else 0)
        a = abs(u) ** 0.75
        return Vector((x, high * a ** 1.4, math.copysign(wide * math.sin(a * math.pi * 0.5) ** 0.7, u)))

    xs = [-16 + 31 * i / 20 for i in range(21)]
    grid = [[rib(x, -1 + 2 * j / 16) for j in range(17)] for x in xs]
    m.sheet(grid, "plank")
    for j in (1, 3, 13, 15):  # пояса обшивки
        m.tube([g[j] * 1.0 + Vector((0, 0, 0.16 if j > 8 else -0.16)) for g in grid], 0.26, "sunk_dark", 6)
    m.sheet([[Vector((x, rib(x, 1).y - 1.4, z * rib(x, 1).z * 0.98)) for z in (-1, -0.5, 0, 0.5, 1)] for x in xs], "plank")  # палуба
    m.sheet([[rib(-16, -1 + j / 8).lerp(rib(-16, 1 - j / 8), q / 4) for q in range(5)] for j in range(9)], "plank")  # задняя стенка
    # Корма: резной щит с окнами.
    m.box((-16.2, 8.6, 0), (0.9, 8.6, 9.0), "wood_red", chamfer=0.12)
    m.box((-16.2, 13.2, 0), (1.5, 0.8, 10.2), "gold", chamfer=0.1)
    m.box((-16.2, 4.6, 0), (1.5, 0.6, 9.4), "gold", chamfer=0.1)
    m.box((-10.8, 10.6, 5.05), (9.4, 4.4, 0.5), "wood_red", chamfer=0.1)
    for k in range(3):
        x = -13.8 + k * 3.0
        with m.glow():
            m.box((x, 10.7, 5.28), (1.9, 2.5, 0.36), "glow", chamfer=0.1)
        for dx in (-1.1, 0, 1.1):
            m.box((x + dx, 10.7, 5.42), (0.2, 2.9, 0.3), "gold", chamfer=0.04)
        for dy in (-1.4, 1.4):
            m.box((x, 10.7 + dy, 5.42), (2.5, 0.24, 0.3), "gold", chamfer=0.04)
    with m.glow():
        for k in range(4):  # пушечные порты
            m.box((-3.5 + k * 3.6, 5.0 + 0.1 * k, 4.95 - 0.35 * max(0, k - 2)), (1.5, 1.5, 0.5), "glow", chamfer=0.06)
    for k in range(4):
        m.tube([(-3.5 + k * 3.6, 5.0 + 0.1 * k, 4.6), (-3.5 + k * 3.6, 5.1 + 0.1 * k, 7.0)], [0.5, 0.42], "iron", 9)
    for x, h, w in ((-5.5, 25, 7.0), (6.5, 20, 5.4)):
        m.tube([(x, 3, 0), (x + 0.4, h * 0.6, 0), (x + 0.2, h, 0)], [0.75, 0.6, 0.35], "plank", 10)
        for y, k in ((0.86, 0.8), (0.55, 1.0)):
            m.tube([(x, h * y, -w * k), (x + 0.3, h * y + 0.3, 0), (x, h * y, w * k)], [0.18, 0.32, 0.18], "plank", 7)
        m.sheet([[Vector((x + 0.7 + 1.5 * math.sin(i / 5 * math.pi), h * 0.86 - h * 0.31 * i / 5 * (0.75 + 0.25 * math.sin(j * 2.1)), -w * 0.78 + w * 1.56 * j / 8)) for j in range(9)] for i in range(6)], "sail")
    lantern(m, (-17.6, 14.6, 3.6), 1.1, "gold")
    lantern(m, (-17.6, 14.6, -3.6), 1.1, "gold")
    m.at = None
    coins(m, (8.5, 0.2, 13.2), 4.0, 1.4, 34)
    chest(m, (13.6, 0.2, 12.4), -0.4, 1.8)
    m.sight()
    for k, (p, _) in enumerate(m.above(16, (-17, 17, 11.4, 15), 2.0)):
        if p.y > 3 or p.x > 4.5:
            continue  # справа золото, выше — борт
        m.tuft(p - UP * 0.3, "weed" if k % 4 else "weed_red", 7, r.uniform(2.6, 5.0), 0.55, 1.5)
    for k, (p, d) in enumerate(m.front(8, (-12, 14, 1, 8), -0.6, 3.4)):
        m.bush(p, d, r.uniform(1.8, 2.8), CORALS[k % 6], 6, 1, 0.11, 5)


# --- 2. Коралловый риф ------------------------------------------------------------------------


@model(SHELF_VIEW, 231)
def dive_spur_reef_1(m, r):
    """Детский сад кораллов: мозговики и первые веточки на песке."""
    m.shelf(15, 9, "c_reef", 7, 6)
    sandtop(m, 14, 8)
    for x, z, s, mat in ((-2.6, 3.4, 2.7, "t_brain"), (1.6, 2.8, 2.0, "t_pink"), (4.4, 4.6, 1.5, "t_green"), (-5.2, 5.4, 1.2, "t_green")):
        m.blob((x, s * 0.3, z), (s, s * 0.85, s * 0.95), mat, 4, 0.05)
    m.bush((1.2, 0.3, 6.2), UP, 2.6, "r_pink", 7, 1, 0.12)
    m.bush((5.8, 0.1, 2.6), UP, 3.4, "r_yellow", 7, 2, 0.1)
    m.whorl(ground(m, -3.8, 6.2), UP, 2.0, "r_teal", 18)
    m.star(ground(m, 3.2, 6.4, 0.1), 1.0, "star_orange", tris=300)


@model(SHELF_VIEW, 232)
def dive_spur_reef_2(m, r):
    """Башня из настольных кораллов, трубы и веер."""
    m.shelf(15, 9, "c_reef", 7, 6)
    for k, (h, rad, mat) in enumerate(((1.6, 4.4, "t_table"), (3.7, 3.6, "t_pink"), (5.7, 2.8, "t_green"), (7.4, 1.9, "t_table"))):
        m.table((-2.0 + 0.5 * math.sin(k * 2), -0.2 if k == 0 else h - 1.9, 3.8 + 0.3 * math.cos(k * 2)), rad, mat, 1.9, (0.05, 0.07 * (-1) ** k), 22)
    m.pipes((4.4, -0.2, 3.6), UP, 6.6, "r_purple", 8)
    m.fan((1.8, -0.2, 1.8), UP, 8.0, "r_orange", 5)
    m.bush((3.4, -0.2, 6.8), UP, 3.0, "r_red", 8, 2, 0.09)
    m.bush((-5.6, -0.3, 6.4), UP, 2.6, "r_yellow", 7, 1)
    m.whorl((0.4, -0.2, 7.4), UP, 2.2, "r_pink", 18)


@model(SHELF_VIEW, 233)
def dive_spur_reef_3(m, r):
    """Неоновый сад: светятся актинии и кончики веток."""
    m.shelf(16, 9, "c_reef", 7, 6)
    for x, z, h in ((-3.6, 3.0, 6.5), (0.4, 2.2, 8.5), (4.0, 3.2, 6.0), (-6.0, 5.0, 3.6), (6.2, 5.6, 3.2)):
        base = ground(m, x, z, 0.5, 1.0)
        for k in range(6):  # куст с горящими кончиками
            a = k * 2.4 + x
            d = (UP * 1.5 + Vector((math.cos(a), 0, math.sin(a) * 0.8)) * (0.2 + 0.16 * k)).normalized()
            q = h * r.uniform(0.6, 1.0)
            bend = Vector((math.cos(a + 1), 0, math.sin(a + 1))) * 0.4
            tip = base + d * q + bend
            m.tube([base, base + d * q * 0.5, tip], [h * 0.075, h * 0.06, h * 0.045], "r_purple", 7, tip=(0, 0.8), jitter=0.05)
            with m.glow():
                m.blob(tip + d * 0.1, (h * 0.075,) * 3, "glow", 2)
    m.whorl((-1.8, -0.3, 6.6), UP, 3.0, "r_pink", 22, True)
    m.whorl((3.0, -0.3, 7.0), UP, 2.4, "r_teal", 18, True)
    m.table((-5.2, -0.3, 2.0), 2.8, "t_pink", 3.6, (0.05, 0.1), 20)


@model(NEST_VIEW, 241)
def dive_nest_reef_1(m, r):
    """Яйцо среди мозговиков и молодых веточек на белом песке."""
    mound(m, "c_reef")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    for k, a, d, p, front in around(12, 4.9, 4.5, 0.1):
        s = 0.95 if front else 1.55
        m.blob(p + UP * 0.1, (s * 1.1, s * 0.85, s), ("t_brain", "t_pink", "t_green")[k % 3], 3, 0.06)
    m.blob((-8.6, 0.6, -3.6), (4.0, 3.5, 3.6), "t_brain", 4, 0.05)
    m.blob((8.4, 0.2, -4.2), (3.2, 2.8, 3.0), "t_pink", 4, 0.05)
    m.blob((11.6, -0.4, 0.4), (1.9, 1.6, 1.8), "t_green", 3, 0.06)
    m.fan((-2.6, -0.4, -7.0), UP, 8.4, "r_pink", 5)
    m.fan((4.2, -0.4, -7.4), UP, 6.8, "r_yellow", 5)
    m.bush((-11.2, -0.6, 1.8), UP, 3.8, "r_yellow", 7, 2, 0.1)
    m.bush((9.2, -0.5, 3.8), UP, 3.0, "r_red", 7, 2, 0.1)
    m.whorl((-7.8, -0.4, 4.8), UP, 2.6, "r_teal", 18)
    m.star(ground(m, 3.8, 7.0, 0.1), 1.3, "star_orange", tris=420)
    m.star(ground(m, -3.6, 7.4, 0.1), 0.95, "star_violet", tris=320)


@model(NEST_VIEW, 243)
def dive_nest_reef_3(m, r):
    """Яйцо в исполинском моллюске, вокруг неоновый сад."""
    mound(m, "c_reef")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    # Две створки: задняя стоит, передняя лежит; по краям светится мантия.
    for side, low, high in ((-1, 4.6, 6.4), (1, 4.4, 1.2)):
        rows, cols, grid = 6, 41, []
        for i in range(rows):
            t = i / (rows - 1)
            row = []
            for j in range(cols):
                a = math.pi * (0.06 + 0.88 * j / (cols - 1))
                wave = math.cos(j / (cols - 1) * TAU * 5) * t
                rad = low + 1.9 * math.sin(t * 1.9) + 0.45 * wave
                row.append(Vector((math.cos(a) * rad * 1.08, -0.6 + high * t * (0.55 + 0.45 * math.sin(a)) + 0.4 * wave * (0.4 if side > 0 else 1), side * math.sin(a) * rad)))
            grid.append(row)
        m.sheet(grid, "clam")
        with m.glow():
            m.tube([p + UP * 0.06 for p in grid[-1]], 0.24 if side < 0 else 0.17, "glow", 6)
        m.tube([p * 0.965 for p in grid[-2]], 0.4 if side < 0 else 0.24, "r_teal", 7)
    for x, z, h in ((-9.6, -3.4, 9.0), (9.8, -3.0, 8.0), (-12, 1.6, 4.6), (12, 1.8, 4.4)):
        for k in range(7):
            a = k * 2.4 + x
            d = (UP * 1.5 + Vector((math.cos(a), 0, math.sin(a) * 0.8)) * (0.16 + 0.15 * k)).normalized()
            q = h * r.uniform(0.6, 1.0)
            m.tube([(x, -0.8, z), Vector((x, -0.8, z)) + d * q * 0.5, Vector((x, -0.8, z)) + d * q], [h * 0.07, h * 0.055, h * 0.04], "r_purple", 7, tip=(0, 0.8))
            with m.glow():
                m.blob(Vector((x, -0.8, z)) + d * q * 1.01, (h * 0.062,) * 3, "glow", 2)
    m.whorl((-7.8, -0.4, 5.0), UP, 3.0, "r_pink", 20, True)
    m.whorl((8.0, -0.4, 5.2), UP, 2.8, "r_teal", 18, True)
    m.table((-6.0, -0.4, -7.2), 3.6, "t_pink", 6.0, (0.1, 0.06), 22)
    m.pipes((6.0, -0.3, -7.0), UP, 7.6, "r_yellow", 7)


@model(LAND_VIEW, 251)
def dive_land_reef_1(m, r):
    """Коралловые грибы-исполины: каменные ножки, на шляпках сады."""
    m.shelf(34, 15, "c_reef", 13, 10)
    for x, z, h, w in ((-9.5, 5, 15, 7.0), (1.0, 3, 22, 8.6), (11.0, 6, 12, 6.0), (-2.6, 10, 7, 4.2)):
        for k in range(4):
            m.crag((x + r.uniform(-0.4, 0.4), h * (k + 0.5) / 4.4, z), (w * (0.72 - 0.1 * k), h / 3.4, w * (0.7 - 0.1 * k)), "c_reef", r.uniform(-1, 1), (0, 0), 0.3)
        m.blob((x, h, z), (w * 0.95, w * 0.34, w * 0.85), ("t_brain", "t_pink", "t_green", "t_table")[int(h) % 4], 4 if w > 6.5 else 3, 0.06)
        for k in range(6):
            a = k * 2.4
            p = Vector((x + math.cos(a) * w * 0.5, h + w * 0.24, z + math.sin(a) * w * 0.42))
            if k % 2:
                m.bush(p, UP, w * 0.42, CORALS[(k + int(h)) % 6], 5, 1, 0.12, 4)
            else:
                m.table(p, w * 0.26, "t_table", w * 0.14, (0.1, 0.05), 10)
        for k in range(7):
            a = k / 7 * TAU
            m.ribbon((x + math.cos(a) * w * 0.7, h - 0.4, z + math.sin(a) * w * 0.6), -h * r.uniform(0.2, 0.42), 0.6, "weed", (0, 0), 0.4)
    m.sight()
    for k, (p, d) in enumerate(m.above(6, (-15, 15, 8, 13), 3)):
        m.bush(p, d, r.uniform(2.4, 3.8), CORALS[k % 6], 5, 1, 0.12, 4)


@model(LAND_VIEW, 253)
def dive_land_reef_3(m, r):
    """Коралловый замок: башни-трубы с окнами, крылья из вееров."""
    m.shelf(36, 15, "c_reef", 13, 11)
    for x, z, h, w, mat in ((0, 4, 25, 3.6, "r_pink"), (-6.4, 5, 19, 2.8, "r_purple"), (6.4, 5, 18, 2.8, "r_purple"), (-11.6, 7, 12, 2.2, "r_teal"), (11.6, 7, 11, 2.2, "r_teal"), (-3.4, 9, 9, 1.8, "r_yellow"), (3.6, 9, 8.4, 1.8, "r_yellow")):
        m.lathe((x, -0.6, z), [(w * 1.3, 0), (w, h * 0.12), (w * 0.86, h * 0.5), (w * 0.95, h * 0.84), (w * 1.35, h * 0.9), (w * 1.3, h * 0.97), (w * 0.9, h * 0.96)], mat, 16)
        for k in range(7):  # зубцы-веточки
            a = k / 7 * TAU
            p = Vector((x + math.cos(a) * w * 1.15, h * 0.94 - 0.6, z + math.sin(a) * w * 1.15))
            m.tube([p, p + UP * w * 0.5, p + UP * w * 0.85], [w * 0.17, w * 0.15, w * 0.04], mat, 6, tip=(0.4, 1))
        m.lathe((x, h * 0.95 - 0.6, z), [(w * 0.95, 0), (w * 0.5, w * 1.1), (w * 0.06, w * 2.3)], "t_table" if mat == "r_pink" else "t_pink", 14)
        with m.glow():
            for y in [q for q in (0.3, 0.55, 0.76) if q * h > 3]:
                m.blob((x, h * y, z + w * 0.86), (w * 0.24, w * 0.42, w * 0.2), "glow", 2)
            m.blob((x, h * 0.95 - 0.5 + w * 2.35, z), (w * 0.17,) * 3, "glow", 2)
    for k in range(9):  # арка врат
        a = math.pi * k / 8
        m.blob((math.cos(a) * 2.4, 1.6 + math.sin(a) * 3.2, 8.6), (0.95, 0.95, 0.95), "t_brain", 2, 0.05)
    with m.glow():
        m.blob((0, 2.0, 8.4), (1.8, 2.7, 0.4), "glow", 3)
    m.fan((-15, -0.4, 5), UP, 13.0, "r_orange", 5)
    m.fan((15, -0.4, 5), UP, 12.0, "r_orange", 5)
    for k in range(10):
        x = -15 + k * 3.3
        m.bush(ground(m, x, 11.0 - abs(x) * 0.16, 0.3), UP, r.uniform(2.4, 3.8), CORALS[k % 6], 6, 1, 0.11, 5)


# --- 3. Джунгли из водорослей ------------------------------------------------------------------


@model(SHELF_VIEW, 261)
def dive_spur_mangrove_1(m, r):
    """Мшистые валуны и высокая золотая ламинария."""
    m.shelf(15, 9, "c_mangrove", 7, 6)
    for x, z, s in ((-3.0, 3.0, 2.6), (2.4, 2.6, 2.1), (5.2, 4.6, 1.4), (-5.6, 5.4, 1.3)):
        m.boulder((x, 0.2, z), (s * 1.2, s, s), "c_mangrove", 3, 7)
    reeds(m, [ground(m, -6 + k * 0.95, 2.0 + 3.6 * abs(math.sin(k * 1.9)), 0.4) for k in range(14)], ("leaf_kelp", "leaf_kelp", "leaf_deep"), 8, 17)
    for x, z in ((0.2, 6.4), (-3.0, 7.0), (3.6, 7.0)):
        m.tuft((x, -0.3, z), "leaf_deep", 8, r.uniform(2.0, 3.0), 0.7, 1.7)
    m.spiral((1.4, 0.5, 6.0), 1.0, "shell_orange", Matrix.Rotation(1.3, 3, "X"))


@model(SHELF_VIEW, 262)
def dive_spur_mangrove_2(m, r):
    """Арка из корней, на ней грибы."""
    m.shelf(15, 9, "c_mangrove", 7, 6)
    for k in range(5):
        z, h = 3.0 + k * 0.7, 9.5 - k * 0.7
        m.creep([(-6.0 + k * 0.3, -0.8, z), (-5.6 + k * 0.5, h * 0.55, z + 0.4), (-1.4, h, z + 0.6 * math.sin(k)), (3.4, h * 0.8, z), (5.8 - k * 0.3, h * 0.3, z + 0.3), (6.0, -0.8, z)], 0.95 - 0.1 * k, 0.6 - 0.05 * k, "root" if k % 2 else "root_dark", 8)
    m.sight()
    for k, (p, d) in enumerate(m.above(8, (-3.6, 3.6, 2.6, 6.4), 1.5, low=5)):
        m.caps(p - UP * 0.2, d, r.uniform(1.6, 2.6), 5, "r_yellow", 0.5)
    m.caps((-1.0, -0.2, 5.6), Vector((0, 0, 1)), 3.6, 7, "r_yellow")
    m.caps((3.4, -0.2, 6.8), Vector((0, 0, 1)), 2.0, 5, "r_yellow")
    for k in range(6):
        m.ribbon((-3.6 + k * 1.4, 7.6 - 0.35 * abs(k - 2), 4.6), -r.uniform(2.4, 5.0), 0.6, "leaf_kelp", (0, 0.3), 0.4)
    for x in (-5.4, 0.8, 5.2):
        m.tuft((x, -0.3, 6.4), "leaf_deep", 8, 2.8, 0.75, 1.8)


@model(SHELF_VIEW, 263)
def dive_spur_mangrove_3(m, r):
    """Цветы-фонари: светящиеся бутоны на гнутых стеблях."""
    m.shelf(15, 9, "c_mangrove", 7, 6)
    for x, z, h, s in ((-2.8, 3.2, 10, -1), (-0.4, 2.4, 13, 1), (4.0, 3.8, 8.4, 1), (-5.4, 5.0, 5.0, -1), (0.6, 6.2, 4.4, -1)):
        top = Vector((x + s * h * 0.2, h * 0.86, z + 1.2))
        m.creep([ground(m, x, z, 0.4, 0.8), (x - s * 0.4, h * 0.5, z), (x + s * h * 0.06, h, z + 0.6), top], h * 0.05, h * 0.03, "root", 7, 0.05)
        w = h * 0.13
        for k in range(6):
            a = k / 6 * TAU
            d = Vector((math.cos(a), 0, math.sin(a)))
            m.leaf(top + UP * w * 0.4, top - UP * w * 1.3 + d * w * 1.7, w * 1.1, d, "leaf_deep")
        with m.glow():
            m.blob(top - UP * w * 0.7, (w * 0.8, w * 1.1, w * 0.8), "glow", 3)
    for x, z in ((-2.4, 5.8), (3.6, 6.0)):
        m.caps((x, -0.2, z), Vector((0, 0, 1)), 2.4, 6, "r_white")
    for k in range(6):
        m.tuft(ground(m, -5.6 + k * 2.2, 6.0 - 0.8 * (k % 2), 0.5, 0.8), "leaf_deep", 8, r.uniform(1.8, 3.2), 0.75, 1.8)


@model(NEST_VIEW, 271)
def dive_nest_mangrove_1(m, r):
    """Яйцо в венке из ламинарии посреди подводного леса."""
    mound(m, "c_mangrove")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    for k in range(10):
        a0, rad = k * 2.4, 4.7 + 0.3 * (k % 3)
        pts = [(math.cos(a0 + t) * rad, 0.1 + 0.28 * (k % 4) + 0.3 * math.sin(t * 2.4 + k) - (0.4 if math.sin(a0 + t) > 0.3 else 0), math.sin(a0 + t) * rad * 0.93) for t in [i * 0.5 for i in range(8)]]
        m.creep(pts, 0.46, 0.26, ("leaf_kelp", "leaf_deep", "root")[k % 3], 6)
    for k, a, d, p, front in around(18, 5.6, 5.2, 0.1):
        m.tuft(p - UP * 0.2, "leaf_deep" if k % 2 else "leaf_kelp", 6, 1.4 if front else 3.0, 0.7, 1.8)
    for x, z, s in ((-9.4, -2.6, 3.0), (9.8, -2.8, 2.6), (11.4, 2.6, 1.7), (-11.4, 3.0, 1.6)):
        m.boulder((x, -0.4, z), (s * 1.25, s, s), "c_mangrove", 3, 8)
    reeds(m, [ground(m, p.x, p.z, 0.5) for _, p in arc(20, 9.6, 6.8, 0.94, 2.06)], ("leaf_kelp", "leaf_kelp", "leaf_deep"), 9, 17, 1.3)
    m.spiral(ground(m, 3.8, 6.8, -0.35), 1.2, "shell_orange", Matrix.Rotation(1.35, 3, "X"))
    m.star(ground(m, -4.2, 7.2, 0.1), 1.2, "star_orange", tris=400)


@model(NEST_VIEW, 273)
def dive_nest_mangrove_3(m, r):
    """Яйцо в сердце исполинского лотоса, над ним фонари."""
    mound(m, "c_mangrove")
    bed(m, 10.4, 1.1, "ash", 1.22)
    for ring, (count, start, length, wide, mat) in enumerate(((9, 0.1, 5.2, 1.7, "p_pink"), (9, 0.45, 6.6, 2.0, "r_pink"))):
        for k, a, d, p, front in around(count, 3.6 + ring * 0.8, 3.4 + ring * 0.8, start):
            petal(m, p - UP * 0.5, d, length * (0.4 if front else 1.0), wide, mat, 0.35 if front else 0.0, True)
    for k, a, d, p, front in around(8, 7.8, 6.8, 0.3):
        m.tuft(p - UP * 0.4, "leaf_deep", 7, 1.6 if front else 3.4, 0.95, 2.6)
    for x, z, h, s in ((-10.0, -3.6, 13, 1), (10.2, -3.4, 12, -1), (-11.8, 1.6, 7, 1), (12.2, 1.4, 6.4, -1), (-3.6, -7.6, 15, 1)):
        top = Vector((x + s * h * 0.17, h * 0.84, z + 1.4))
        m.creep([ground(m, x, z, 0.5), (x - s * 0.5, h * 0.5, z), (x + s * h * 0.05, h, z + 0.7), top], h * 0.045, h * 0.028, "root", 7, 0.05)
        w = h * 0.105
        for k in range(6):
            a = k / 6 * TAU
            d = Vector((math.cos(a), 0, math.sin(a)))
            m.leaf(top + UP * w * 0.4, top - UP * w * 1.3 + d * w * 1.7, w * 1.1, d, "leaf_deep")
        with m.glow():
            m.blob(top - UP * w * 0.7, (w * 0.8, w * 1.1, w * 0.8), "glow", 3)
    for x, z in ((-7.4, 5.6), (7.6, 5.8)):
        m.caps(ground(m, x, z, 0.3), Vector((0, 0, 0.6)), 2.2, 6, "r_white", 0.7)


@model(LAND_VIEW, 281)
def dive_land_mangrove_1(m, r):
    """Каменная черепаха-исполин: на панцире лес."""
    m.shelf(36, 15, "c_mangrove", 13, 10)
    m.blob((1, 5.0, 4), (12.6, 8.0, 8.8), "root_dark", 4, 0.03, 0.5)
    m.tube([(1 + math.cos(k / 28 * TAU) * 13.0, 4.6, 4 + math.sin(k / 28 * TAU) * 9.2) for k in range(28)], 1.25, "bone", 8, closed=True, jitter=0.05)
    for ring, (count, u) in enumerate(((1, 0.0), (6, 0.62), (11, 1.14))):  # щитки панциря: рядами, между ними тёмные швы
        for k in range(count):
            a = (k + 0.5 * (ring % 2)) / count * TAU + 0.26
            n = Vector((math.cos(a) * math.sin(u), math.cos(u), math.sin(a) * math.sin(u)))
            p = Vector((1 + n.x * 12.7, 5.0 + n.y * 8.0, 4 + n.z * 8.9))
            m.crag(p, (6.4 - ring * 0.2, 1.7, 5.4 - ring * 0.2), "c_mangrove", 0, (n.z * u, -n.x * u), 0.24, 0.24)
    m.fuse("bone", [(Vector((-15.4, 6.6, 8.4)), (4.2, 3.4, 3.4)), (Vector((-18.4, 5.6, 9.4)), (2.3, 1.9, 2.3)), (Vector((-11.4, 5.4, 6.6)), (3.4, 2.3, 2.5))], (), 0.36, 6, 1300)
    with m.glow():
        m.blob((-16.4, 7.9, 11.4), (0.8, 0.95, 0.5), "glow", 3)
        m.blob((-13.4, 7.9, 11.5), (0.8, 0.95, 0.5), "glow", 3)
    for x in (-16.3, -13.5):
        m.blob((x, 7.8, 11.95), (0.32, 0.5, 0.22), "inside", 2)
    m.tube([(-17.9, 5.1, 11.55), (-16.4, 4.6, 12.0), (-14.6, 4.9, 11.7), (-13.4, 5.7, 11.4)], [0.1, 0.2, 0.2, 0.1], "inside", 6)  # улыбка
    m.fuse("bone", [(Vector((14.6, 3.4, 5)), (3.0, 1.2, 1.4)), (Vector((17.2, 2.8, 5.4)), (1.7, 0.7, 0.8))], (), 0.3, 5, 300)  # хвост
    for x, z in ((-8.6, 11), (9.4, 11), (13.4, 3)):
        m.fuse("bone", [(Vector((x, 1.8, z)), (3.0, 2.6, 2.6)), (Vector((x + (1.6 if x > 0 else -1.6), 0.2, z + 1.4)), (3.2, 1.0, 2.0))], (), 0.42, 4, 500)
    m.sight()
    for k, (p, d) in enumerate(m.above(20, (-9, 12, -2, 10), 1.8, low=6)):
        if p.y < 8:
            continue
        if k % 3 == 2:
            m.tuft(p - UP * 0.2, "leaf_deep", 8, r.uniform(2.4, 4), 0.8, 2)
        else:
            m.ribbon(p - UP * 0.3, r.uniform(7, 15), 1.2, "leaf_kelp" if k % 2 else "leaf_deep", (r.uniform(-2, 2), 0), 1.0, 11)
    for k, (p, d) in enumerate(m.above(8, (-16, 16, 11, 14), 2)):
        m.tuft(p, "leaf_deep", 8, r.uniform(2, 4), 0.8, 2)


@model(LAND_VIEW, 283)
def dive_land_mangrove_3(m, r):
    """Древо-сердце: дупло светится, с ветвей свисают фонари."""
    m.shelf(36, 15, "c_mangrove", 13, 10)
    m.tube([(0, -1, 4), (0.4, 4, 4.4), (-0.3, 10, 4), (0.4, 15, 3.6), (0, 18, 3.6)], [6.2, 4.2, 3.6, 3.9, 3.0], "root_dark", 16, jitter=0.08)
    for k in range(12):
        a = k / 12 * TAU
        d = Vector((math.cos(a), 0, math.sin(a)))
        far = r.uniform(9, 14)
        m.creep([Vector((0, 6, 4)) + d * 3, Vector((0, 2.6, 4)) + d * 5.4, Vector((0, 0.2, 4)) + d * far * 0.75, Vector((0, -1.5, 4)) + d * far * Vector((1, 0, 0.6)).length / 1.17], 1.4, 0.35, "root", 8)
    for k in range(9):
        a = -0.3 + (math.pi + 0.6) * k / 8
        d = Vector((math.cos(a), 0, 0.35 * math.sin(k * 2.2)))
        far, up = 8 + 6 * abs(math.cos(a)), 19 + 8 * max(0, math.sin(a))
        tip = Vector((d.x * far * 1.3, up - 2, 4 + d.z * 8))
        bough = [Vector((0, 16, 3.8)), Vector((d.x * far * 0.4, up - 1, 4 + d.z * 3)), Vector((d.x * far * 0.9, up + 0.6, 4 + d.z * 6)), tip]
        m.creep(bough, 1.3, 0.3, "root_dark", 8)
        if k == 4:
            continue  # средняя ветвь смотрит вверх, фонарь повис бы перед стволом
        h = r.uniform(3, 7)
        m.tube([tip, tip - UP * h], 0.1, "root", 5)
        with m.glow():
            m.blob(tip - UP * (h + 1.0), (0.95, 1.35, 0.95), "glow", 3)
        for q in range(4):
            hang = bough[3].lerp(bough[2], q * 0.6 + 0.1) if q < 2 else bough[2].lerp(bough[1], (q - 2) * 0.45 + 0.2)
            m.ribbon(hang + UP * 0.25, -r.uniform(4, 9), 0.95, "leaf_kelp" if q % 2 else "leaf_deep", (0, 0.3), 0.6)
    line = []  # сердце: выпуклое, в раме из корня
    for k in range(32):
        a = k / 32 * TAU
        line.append((16 * math.sin(a) ** 3 * 0.2, (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) * 0.2))
    with m.glow():
        m.sheet([[Vector((line[k % 32][0] * q, 9.6 + line[k % 32][1] * q, 6.6 + 2.0 * math.sqrt(1 - q * q))) for k in range(33)] for q in (1.0, 0.92, 0.75, 0.5, 0.25, 0.02)], "glow")
    m.tube([Vector((x * 1.06, 9.6 + y * 1.06, 6.9)) for x, y in line], 0.5, "root", 7, closed=True)
    for x, z, s in ((-9, 11, 3.4), (8, 11.4, 3.8), (-13, 8, 2.6), (13, 8, 2.8), (3, 12.4, 2.0)):
        m.caps(ground(m, x, z - 0.6, 0.3), Vector((0, 0, 0.6)), s, 7, "r_white", 0.8)


# --- 4. Тёмная глубина --------------------------------------------------------------------------


def vase(m, at, h, w):
    """Стеклянная губка: ребристая ваза-решётка."""
    at = ground(m, at[0], at[2], 0.3, 1.2)
    prof = [(0.42, 0), (0.62, 0.25), (0.86, 0.6), (1.0, 0.92), (1.1, 1.0)]
    for k in range(10):
        a = k / 10 * TAU
        m.tube([at + Vector((math.cos(a + y * 1.2) * w * q, h * y, math.sin(a + y * 1.2) * w * q)) for q, y in prof], w * 0.085, "r_white", 5, tip=(0.2, 1))
    for q, y in ((0.6, 0.22), (0.82, 0.5), (0.95, 0.78), (1.1, 1.0)):
        m.tube([at + Vector((math.cos(k / 14 * TAU) * w * q, h * y, math.sin(k / 14 * TAU) * w * q)) for k in range(14)], w * 0.08, "r_white", 5, closed=True)
    with m.glow():  # огонёк на донышке
        m.blob(at + UP * h * 0.3, (w * 0.4, h * 0.3, w * 0.4), "glow", 2)


@model(SHELF_VIEW, 291)
def dive_spur_ocean_1(m, r):
    """Базальтовые ступени и стеклянные губки."""
    m.shelf(15, 9, "c_ocean", 7, 6)
    basalt(m, -6.5, 6.5, -2, 3, 1.4, 2.4, 0.6, 0.2)
    for x, z, h, w in ((-3.8, 5.2, 5.4, 1.4), (0.6, 5.8, 4.2, 1.15), (4.2, 5.0, 6.2, 1.5), (-1.6, 7.2, 2.6, 0.8)):
        vase(m, (x, 0, z), h, w)
    m.tuft(ground(m, 5.4, 6.0, 0.4), "leaf_blue", 8, 3.0, 0.5, 1.6)
    m.tuft(ground(m, -5.4, 6.0, 0.4), "leaf_blue", 8, 3.4, 0.5, 1.6)


@model(SHELF_VIEW, 292)
def dive_spur_ocean_2(m, r):
    """Рой медуз-фонарей над светящимся садом."""
    m.shelf(15, 9, "c_ocean", 7, 6)
    for x, y, z, w in ((-3.4, 8.2, 3.4, 1.9), (1.8, 11.0, 3.0, 2.3), (4.8, 6.4, 4.6, 1.4), (-0.6, 5.2, 5.6, 1.1)):
        bell(m, (x, y, z), w)
    for x, z, s in ((-5.0, 5.6, 2.8), (0.4, 6.8, 2.4), (5.2, 6.4, 2.6)):
        m.whorl((x, -0.3, z), UP, s, "r_purple", 18, True)
    for k in range(5):
        m.tuft(ground(m, -5.8 + k * 2.8, 3.4 + (k % 2), 0.4, 0.8), "leaf_blue", 8, r.uniform(2.6, 4.2), 0.5, 1.6)


@model(SHELF_VIEW, 293)
def dive_spur_ocean_3(m, r):
    """Глазастые стебли: любопытные глаза бездны между шипов."""
    m.shelf(15, 9, "c_ocean", 7, 6)
    for x, z, h, w in ((-3.6, 3.6, 7.0, 1.35), (0.8, 2.8, 9.8, 1.7), (4.6, 4.2, 6.0, 1.15), (-1.0, 6.4, 3.6, 0.95), (3.0, 7.0, 2.6, 0.75)):
        top = Vector((x + r.uniform(-0.8, 0.8), h, z + 0.8))
        m.creep([(x, -0.5, z), (x + r.uniform(-0.8, 0.8), h * 0.5, z), top], w * 0.42, w * 0.3, "r_purple", 8, 0.1)
        m.blob(top, (w * 1.12, w * 1.12, w * 0.95), "r_purple", 3)
        with m.glow():
            m.blob(top + Vector((0, 0, w * 0.34)), (w * 0.86, w * 0.86, w * 0.72), "glow", 3)
        m.blob(top + Vector((0.1 * w, 0, w * 0.86)), (w * 0.3, w * 0.52, w * 0.26), "inside", 2)
        m.tube([top + Vector((math.cos(k / 8 * math.pi) * w * 1.08, math.sin(k / 8 * math.pi) * w * 1.0, w * 0.4)) for k in range(9)], w * 0.2, "r_purple", 6)
    for k in range(9):
        x = -6.4 + k * 1.6
        m.shard(ground(m, x, 6.6 - abs(x) * 0.42, 0.5, 0.8), (r.uniform(-0.3, 0.3), 1, 0.4), 0.42, r.uniform(1.8, 3.6), "bone", 6, 0.3)


@model(NEST_VIEW, 301)
def dive_nest_ocean_1(m, r):
    """Яйцо в чаше из базальтовых столбов, рядом стеклянные губки."""
    mound(m, "c_ocean")
    bed(m, 10.4, 1.1, "sandy", 1.22)
    for k, a, d, p, front in around(17, 5.2, 4.8):
        h = r.uniform(0.7, 1.2) if front else r.uniform(2.4, 4.6)
        m.tube([p - UP * 2, p + UP * (h - 0.2), p + UP * h], [1.08, 1.06, 0.9], "c_ocean", 6, axis=(0, 1, 0))
    basalt(m, -14, 14, -4, 3.5, 1.9, -7.4, 0.8, 0.4)
    for x, z, h, w in ((-8.8, -1.6, 7.4, 1.8), (9.4, -1.4, 8.4, 2.0), (-11.6, 2.6, 4.4, 1.3), (11.8, 2.8, 4.0, 1.2), (-6.6, 5.4, 2.6, 0.9)):
        vase(m, (x, 0, z), h, w)
    for k, p in arc(8, 8.2, 6.0, 1.0, 2.0):
        m.tuft(p, "leaf_blue", 8, r.uniform(2.6, 4.6), 0.5, 1.6)
    m.star(ground(m, 4.6, 7.0, 0.1), 1.3, "star_violet", tris=420)
    m.spiral((-3.0, 0, 7.4), 1.0, "shell_blue", Matrix.Rotation(1.35, 3, "X"))


@model(NEST_VIEW, 303)
def dive_nest_ocean_3(m, r):
    """Яйцо в раскрытой пасти: зубы вокруг, позади горят глаза."""
    mound(m, "c_ocean")
    bed(m, 10.4, 1.1, "r_purple", 1.22)
    m.tube([Vector((math.cos(k / 26 * TAU) * 5.7, 0.0 + (0.7 if math.sin(k / 26 * TAU) < 0 else -0.1), math.sin(k / 26 * TAU) * 5.3)) for k in range(26)], 1.05, "r_purple", 9, closed=True, jitter=0.05)
    for k, a, d, p, front in around(17, 5.3, 4.9, 0.1):
        h = r.uniform(1.4, 1.9) if front else r.uniform(3.4, 5.2)
        m.creep([p + UP * 0.2, p + UP * h * 0.5 + d * 0.5, p + UP * h - d * (0.2 if front else 0.9)], 0.55 if front else 0.78, 0.07, "bone", 8, 0.02)
    # Голова-скала с двумя глазами.
    for x, y, z, s in ((-7.4, 3.4, -7.6, 7.4), (0, 4.6, -9.0, 9.0), (7.4, 3.4, -7.6, 7.4)):
        m.crag((x, y, z), (s, s * 1.05, 6), "c_ocean", 0, (0.1, 0), 0.3)
    for x in (-6.0, 6.0):
        c = Vector((x, 7.2, -4.4))
        with m.glow():
            m.blob(c, (1.8, 1.9, 0.9), "glow", 3)
        m.blob(c + Vector((-0.1 * x / 6, -0.1, 0.72)), (0.52, 1.35, 0.36), "inside", 3)
        m.crag(c + Vector((0, 1.95, 0.4)), (4.8, 1.5, 2.2), "c_ocean", 0, (0, 0.34 * x / 6), 0.14)
    for x, z, s in ((-10.4, 3.6, 2.8), (10.6, 3.8, 2.6)):
        m.whorl(ground(m, x, z, 0.3), UP, s, "r_purple", 18, True)
    for x in (-11.6, 11.6):
        m.creep([(x, -0.8, -1.6), (x * 1.06, 5, -1.4), (x * 0.9, 9, 0.4), (x * 0.76, 10, 1.6)], 0.8, 0.14, "horn", 9, 0.06)


@model((-0.3, 0.12, 1.3), 311)
def dive_land_ocean_1(m, r):
    """Затерянная подлодка: в иллюминаторах горит свет."""
    m.shelf(38, 15, "c_ocean", 13, 11)
    m.at = Matrix.Translation((0, 6.2, 6.5)) @ Matrix.Rotation(0.12, 4, "Z")
    prof = [(-17, 0.5), (-15.6, 1.9), (-12, 3.8), (-6, 4.8), (4, 4.9), (10, 4.4), (14.6, 2.8), (16.6, 1.0), (17, 0.2)]
    m.tube([(x, 0, 0) for x, _ in prof], [w for _, w in prof], "v_yellow", 22, axis=(1, 0, 0))
    for x, w in ((-12, 3.85), (-6, 4.85), (4, 4.95), (10, 4.45)):
        m.tube([(x - 0.18, 0, 0), (x + 0.18, 0, 0)], w + 0.14, "iron", 22, axis=(1, 0, 0))
        for k in range(10):
            a = k / 10 * TAU
            m.bolt((x, math.cos(a) * (w + 0.02), math.sin(a) * (w + 0.02)), (0, math.cos(a), math.sin(a)), 0.2, "steel")
    m.lathe((-1.6, 3.8, 0), [(3.0, 0), (2.7, 2.6), (2.4, 4.0), (1.6, 4.4), (0.1, 4.5)], "v_yellow", 18)
    m.tube([(-2.6, 8, 0), (-2.6, 11.4, 0), (-2.4, 11.9, 0.4), (-2.4, 11.9, 1.4)], 0.32, "steel", 9)
    for x in (-9, -3, 3, 8.2):
        rad = 1.35 if abs(x) < 9 else 1.1
        z = {-9: 4.15, -3: 4.72, 3: 4.76, 8.2: 4.4}[x]  # по округлости борта
        m.tube([(x + math.cos(k / 16 * TAU) * rad, math.sin(k / 16 * TAU) * rad + 0.4, z) for k in range(16)], 0.3, "brass", 7, closed=True)
        with m.glow():
            m.blob((x, 0.4, z - 0.02), (rad * 0.95, rad * 0.95, 0.42), "glow", 3)
    with m.glow():
        m.blob((-1.6, 5.8, 2.6), (0.75, 0.75, 0.3), "glow", 2)
        m.blob((-16.7, 0.2, 0.3), (0.9, 0.95, 0.95), "glow", 2)
    for s in (-1, 1):
        m.box((13.4, s * 3.6, 0), (3.6, 3.6, 0.4), "iron", chamfer=0.1)
        m.box((13.4, 0, s * 3.6), (3.6, 0.4, 3.6), "iron", chamfer=0.1)
    for k in range(4):
        a = k / 4 * TAU + 0.4
        d = Vector((0, math.cos(a), math.sin(a)))
        m.tube([Vector((17.4, 0, 0)), Vector((17.6, 0, 0)) + d * 1.6, Vector((17.9, 0, 0)) + d * 3.2], [0.4, 0.75, 0.3], "brass", 6)
    m.at = None
    for x, z, s in ((-13, 9, 3), (-5, 11, 2.2), (8, 11, 2.6), (15, 9, 2.4)):
        m.boulder(ground(m, x, z - 1.0, 0.3, 1.2), (s * 1.3, s, s), "c_ocean", 3, 8)
    m.sight()
    for k, (p, d) in enumerate(m.above(14, (-17, 17, 10.6, 14), 2.2)):
        if p.y > 4:
            continue  # борт и иллюминаторы чистые
        if k % 2:
            m.whorl(p, d, r.uniform(1.8, 2.6), "r_purple", 14, True)
        else:
            m.tuft(p, "leaf_blue", 8, r.uniform(2.6, 5), 0.5, 1.6)
    for k, (p, d) in enumerate(m.above(6, (-12, 12, 4, 9), 2.4, low=6)):
        m.bush(p, d, 2.0, "r_teal", 6, 1, 0.12, 5)


@model(LAND_VIEW, 313)
def dive_land_ocean_3(m, r):
    """Око бездны: огромный глаз в скале, вокруг шипы и щупальца."""
    m.shelf(36, 14, "c_ocean", 13, 10)
    for x, y, s in ((-12, 6, 10), (12, 6, 10), (-10, 17, 10), (10, 17, 10), (0, 23, 11), (0, 2, 11), (-16, 12, 8), (16, 12, 8)):
        m.crag((x, y, 1), (s, s * 1.1, 8), "c_ocean", r.uniform(-0.3, 0.3), (0, r.uniform(-0.3, 0.3)), 0.32)
    m.crag((0, 12.4, 1.6), (25, 16, 7), "c_ocean", 0, (0, 0), 0.2)
    c = Vector((0, 12.4, 5.6))
    m.blob(c, (10.4, 6.8, 3.2), "white", 4)
    with m.glow():  # радужка: кольцо из лучей и ободок
        for k in range(30):
            a = k / 30 * TAU
            d = Vector((math.cos(a), math.sin(a), 0))
            m.tube([c + d * 2.0 + Vector((0, 0, 3.35)), c + d * 3.4 + Vector((0, 0, 3.25)), c + d * (4.5 + 0.35 * (k % 2)) + Vector((0, 0, 3.05))], [0.2, 0.3, 0.1], "glow", 5)
        m.tube([c + Vector((math.cos(k / 32 * TAU) * 4.9, math.sin(k / 32 * TAU) * 4.9, 2.95)) for k in range(32)], 0.26, "glow", 6, closed=True)
    m.blob(c + Vector((0, 0, 2.8)), (1.5, 3.9, 0.9), "inside", 4)
    for s in (-1, 1):  # веки
        m.sheet([[c + Vector((math.cos(math.pi * j / 18) * (10.6 + i * 0.9), s * (math.sin(math.pi * j / 18) * (6.0 + i * 1.6) - (0 if i else 0.6)), 3.4 - 1.8 * i - 2.4 * abs(math.cos(math.pi * j / 18)) ** 3)) for j in range(19)] for i in range(3)], "r_purple")
        for j in range(1, 10):
            a = math.pi * j / 10
            p = c + Vector((math.cos(a) * 10.6, s * math.sin(a) * 6.7, 1.7 - 2.0 * abs(math.cos(a)) ** 3))
            m.shard(p, (math.cos(a) * 0.9, s * math.sin(a), 0.5), 0.7, r.uniform(3.2, 5.4), "bone", 7, 0.3)
    for k, (x, h) in enumerate(((-15, 15), (15, 14), (-9.5, 8), (9.5, 9))):
        arm = m.creep([ground(m, x * 0.94, 6.0, 1.2, 1.0), (x * 1.08, h * 0.35, 9.6), (x * 0.96, h * 0.7, 11), (x * 1.06, h, 10), (x * 0.96, h * 1.05, 9.4)], 1.35, 0.16, "r_purple", 10, 0.06)
        with m.glow():
            for q in range(5):  # присоски по лицевой стороне
                i = 3 + 2 * q
                m.blob(arm[i] + Vector((0, 0, 1.35 - 1.19 * i / (len(arm) - 1))), (0.36 - 0.04 * q,) * 3, "glow", 2)


# --- 5. Ледяная впадина --------------------------------------------------------------------------


def igloo(m, at, s, turn=0.0):
    """Иглу из снежных блоков, в проходе тёплый свет."""
    m.at = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Y") @ Matrix.Scale(s, 4)
    m.blob((0, 0.1, 0), (3.0, 3.1, 3.0), "snow", 3, 0, 1, 0)  # стена изнутри: в щелях снег, а не свет
    for i in range(5):
        a = i / 5 * 1.45
        w, y = 3.2 * math.cos(a), 3.0 * math.sin(a)
        n = max(5, int(13 * math.cos(a)))
        for k in range(n):
            t = (k + 0.5 * (i % 2)) / n * TAU
            if i < 2 and abs((t - math.pi / 2 + math.pi) % TAU - math.pi) < 0.42:
                continue
            m.box((math.cos(t) * w, y + 0.42, math.sin(t) * w), (TAU * w / n * 0.96, 0.92, 0.8), "snow", Matrix.Rotation(math.pi / 2 - t, 3, "Y") @ Matrix.Rotation(-a * 0.8, 3, "X"), chamfer=0.12)
    m.blob((0, 3.2, 0), (1.2, 0.5, 1.2), "snow", 2)
    for k in range(7):
        t = math.pi * k / 6
        m.box((math.cos(t) * 1.25, 0.3 + math.sin(t) * 1.5, 3.7), (0.72, 0.62, 1.7), "snow", Matrix.Rotation(t - math.pi / 2, 3, "Z"), chamfer=0.1)
    with m.glow():
        m.blob((0, 0.7, 3.1), (1.0, 1.15, 0.25), "glow", 2)
    m.at = None


@model(SHELF_VIEW, 321)
def dive_spur_frozen_1(m, r):
    """Снежный уступ с иглу."""
    m.shelf(15, 9, "c_frozen", 7, 6)
    snowtop(m, 15, 9)
    igloo(m, (-0.8, 0.2, 3.6), 1.15, 0.12)
    for x, z, s in ((4.8, 4.0, 1.5), (-5.4, 3.4, 1.7), (3.6, 6.8, 0.9)):
        m.boulder((x, 0.3, z), (s * 1.2, s, s), "snow", 3, 5, 0.1)
    m.bush((5.6, 0.2, 6.0), UP, 2.6, "r_white", 7, 2, 0.095)
    for k in range(8):
        m.sight()
        p = hang(m, -6 + k * 1.7, 5.4 - abs(k - 3.5) * 0.4)
        if p:
            m.shard(p, (0, -1, 0), r.uniform(0.35, 0.6), r.uniform(2.6, 5.5), "ice_clear", 6, 0.35)


@model(SHELF_VIEW, 322)
def dive_spur_frozen_2(m, r):
    """Веер огромных кристаллов."""
    m.shelf(15, 9, "c_frozen", 7, 6)
    snowtop(m, 15, 9)
    for k in range(9):
        a = math.pi * (0.12 + 0.76 * k / 8)
        h = 7 + 6.5 * math.sin(a) ** 2 * (1 if k % 2 == 0 else 0.7)
        m.shard((math.cos(a) * -3.0, -0.8, 3.6 + 0.5 * (k % 2)), (-math.cos(a) * 0.9, math.sin(a) + 0.4, 0.12), 1.15 + 0.4 * (k % 2 == 0), h, ("ice_clear", "ice_violet", "c_frozen")[k % 3], 6, 0.78)
    m.cluster((-4.6, -0.3, 6.2), (-0.3, 1, 0.5), 0.7, 4.4, "ice_violet", 7)
    m.cluster((4.4, -0.3, 6.4), (0.3, 1, 0.5), 0.75, 4.8, "ice_clear", 7)
    with m.glow():
        for x, z, h, a in ((-1.6, 6.4, 3.2, -0.2), (1.2, 6.8, 2.6, 0.2), (2.8, 5.6, 4.2, 0.3)):
            m.shard((x, -0.3, z), (a, 1, 0.3), 0.42, h, "glow", 6)


def curl(m, at, h, rad, turns=1.4, start=0.0, mat=None):
    """Завиток сияния: лента света, что вьётся вверх."""
    at = Vector(at)
    n = 22
    pts, radii = [], []
    for i in range(n):
        t = i / (n - 1)
        a = start + t * turns * TAU
        q = rad * (1 - 0.75 * t)
        pts.append(at + Vector((math.cos(a) * q, h * t, math.sin(a) * q)))
        radii.append(0.1 + 0.24 * math.sin(min(1, t * 1.1 + 0.08) * math.pi))
    if mat:
        m.tube(pts, [x * 1.7 for x in radii], mat, 7)
    else:
        with m.glow():
            m.tube(pts, radii, "glow", 6)


@model(SHELF_VIEW, 323)
def dive_spur_frozen_3(m, r):
    """Сад сияния: завитки света вокруг ледяных игл."""
    m.shelf(15, 9, "c_frozen", 7, 6)
    snowtop(m, 15, 9)
    for x, z, h, w in ((-3.4, 3.4, 11, 1.2), (1.6, 2.8, 14, 1.4), (5.0, 4.6, 8, 1.0), (-5.8, 5.6, 5.4, 0.8), (-0.4, 6.4, 4.4, 0.7)):
        m.shard((x, -0.6, z), (0.02 * x, 1, 0.04), w, h, "ice_violet" if x > 0 else "ice_clear", 6, 0.6)
        curl(m, (x, 0, z), h * 0.92, w * 2.1, 1.7, x)
    m.cluster((3.2, -0.3, 6.8), (0.2, 1, 0.5), 0.6, 3.6, "ice_violet", 7)


@model(NEST_VIEW, 331)
def dive_nest_frozen_1(m, r):
    """Яйцо в снежной крепости: стена из блоков, иглу и ёлки изо льда."""
    mound(m, "c_frozen")
    bed(m, 10.4, 1.2, "snow", 1.22)
    for i in range(3):
        for k, a, d, p, front in around(17, 5.2, 4.8, 0.18 * (i % 2)):
            if front and i > 0 or i == 2 and k % 2:
                continue
            m.box(p + UP * (0.35 + i * 1.0), (1.9, 1.06, 1.15), "snow" if (k + i) % 4 else "ice_clear", Matrix.Rotation(math.pi / 2 - a, 3, "Y"), chamfer=0.14)
    igloo(m, (-9.0, -0.6, -3.8), 1.5, 0.45)
    for x, z, h in ((8.6, -4.0, 9.5), (11.4, -1.0, 6.5), (4.8, -7.4, 7.5)):  # ледяные ёлки
        m.tube([(x, -0.8, z), (x, h * 0.3, z)], h * 0.06, "ice_violet", 7)
        for i in range(4):
            y, w = h * (0.18 + 0.2 * i), h * (0.27 - 0.05 * i)
            m.lathe((x, y, z), [(w, 0), (w * 0.94, h * 0.03), (w * 0.35, h * 0.24), (0.05, h * 0.3)], "snow" if i % 2 else "c_frozen", 12)
    # Снеговик-сторож.
    for y, s in ((0.3, 1.3), (2.1, 0.95), (3.4, 0.68)):
        m.blob((9.0, y - 0.4, 3.6), (s, s * 0.92, s), "snow", 3)
    m.shard((9.0, 3.0, 4.2), (-0.1, 0, 1), 0.17, 1.0, "v_orange", 7, 0.2)
    for x in (8.78, 9.24):
        m.blob((x, 3.24, 4.2), (0.1,) * 3, "black", 2)
    m.tube([(9 + math.cos(k / 12 * TAU) * 0.74, 2.4, 3.6 + math.sin(k / 12 * TAU) * 0.74) for k in range(12)], 0.2, "v_red", 6, closed=True)
    m.bush((-7.8, -0.4, 5.2), UP, 2.6, "r_white", 7, 2, 0.1)
    m.sight()
    for k in range(20):
        a = math.pi * (0.06 + 0.88 * k / 19)
        p = hang(m, math.cos(a) * 12.6, math.sin(a) * 9.4, -9)
        if p:
            m.shard(p, (0, -1, 0.05), r.uniform(0.3, 0.55), r.uniform(2, 5), "ice_clear", 6, 0.35)


@model(NEST_VIEW, 333)
def dive_nest_frozen_3(m, r):
    """Яйцо в короне северного сияния."""
    mound(m, "c_frozen")
    bed(m, 10.4, 1.2, "snow", 1.22)
    for k, a, d, p, front in around(15, 4.8, 4.5):
        h = r.uniform(1.4, 2.0) if front else r.uniform(4.0, 6.4) * (1 if k % 2 else 0.72)
        m.shard(p - UP * 0.6, d * 0.42 + UP, 0.5 if front else 0.85, h, "ice_violet" if k % 2 else "ice_clear", 6, 0.62)
    with m.glow():
        m.tube([Vector((math.cos(k / 36 * TAU) * 5.7, 0.25 + 0.18 * math.sin(k * 1.4), math.sin(k / 36 * TAU) * 5.3)) for k in range(36)], 0.2, "glow", 6, closed=True)
    for x, z, h, w in ((-9.4, -3.6, 14, 1.7), (9.6, -3.4, 13, 1.6), (1.6, -8.0, 16, 1.8), (-12, 1.4, 7, 1.1), (12.2, 1.6, 6.6, 1.1)):
        m.shard((x, -0.9, z), (0.012 * x, 1, 0.02), w, h, "ice_violet", 6, 0.6)
        curl(m, (x, -0.4, z), h * 0.94, w * 2.2, 1.8, x)
    m.cluster((-7.4, -0.5, 5.4), (-0.3, 1, 0.5), 0.6, 3.0, "ice_clear", 7)
    m.cluster((7.6, -0.5, 5.6), (0.3, 1, 0.5), 0.6, 3.0, "ice_violet", 7)


@model(LAND_VIEW, 341)
def dive_land_frozen_1(m, r):
    """Ледяная арка, под ней деревня иглу."""
    m.shelf(36, 15, "c_frozen", 13, 10)
    snowtop(m, 36, 15)
    for k in range(15):
        a = -0.1 + (math.pi + 0.2) * k / 14
        s = 6.6 - 1.8 * math.sin(max(0, min(math.pi, a)))
        m.crag((math.cos(a) * 14, math.sin(a) * 19, 3.4), (s * 1.2, s * 1.2, 7.4), "c_frozen", r.uniform(-0.3, 0.3), (0, a), 0.3, 0.04, 0.08)
        if 1 < k < 13:
            if 3 < k < 11:  # снег лежит только сверху
                m.boulder((math.cos(a) * 14.6, math.sin(a) * 19 + s * 0.5, 3.6), (s * 0.66, 0.9, 3.4), "snow", 2, 0, 0.14)
            for q in range(3):
                m.shard((math.cos(a) * 12.8 + (q - 1) * 0.9, math.sin(a) * 17.6, 3.4 + q), (0, -1, 0), 0.42, r.uniform(2.4, 6.4), "ice_clear", 6, 0.35)
    igloo(m, (-6.0, 0.3, 7.4), 1.35, 0.3)
    igloo(m, (4.6, 0.3, 8.4), 1.6, -0.2)
    igloo(m, (0.2, 0.3, 3.0), 1.2, 0.0)
    for x, z, h in ((-11.6, 9, 7), (11.6, 10, 6), (9.4, 4, 8)):
        for i in range(4):
            y, w = h * (0.1 + 0.2 * i), h * (0.27 - 0.05 * i)
            m.lathe((x, y, z), [(w, 0), (w * 0.94, h * 0.03), (w * 0.35, h * 0.24), (0.05, h * 0.3)], "snow" if i % 2 else "c_frozen", 12)


@model(LAND_VIEW, 343)
def dive_land_frozen_3(m, r):
    """Ледяной дракон: голова на шее вполоборота, рога назад, из пасти льётся сияние."""
    m.shelf(36, 14, "c_frozen", 13, 10)
    snowtop(m, 36, 14)
    for x, z, h in ((-13, 5, 17), (14, 4, 15), (-15.6, 9, 9), (15.6, 8, 8)):
        m.shard((x, -1, z), (x * 0.012, 1, 0), 1.9, h, "ice_violet", 6, 0.62)
        curl(m, (x, 0, z), h * 0.92, 3.6, 1.6, x)
    m.at = Matrix.Translation((-1.0, 15.0, 3.2)) @ Matrix.Rotation(0.85, 4, "Y") @ Matrix.Rotation(0.1, 4, "X")
    m.fuse("c_frozen", [
        ((0, 0, 0), (4.2, 3.7, 4.6)), ((0, -0.4, 4.6), (2.9, 2.2, 4.0)), ((0, -0.5, 9.0), (2.5, 1.7, 2.2)),
        ((-1.2, 0.9, 10.0), (0.9, 0.8, 1.0)), ((1.2, 0.9, 10.0), (0.9, 0.8, 1.0)),
        ((-3.1, -1.4, 1.2), (1.8, 2.1, 2.8)), ((3.1, -1.4, 1.2), (1.8, 2.1, 2.8)),
        ((-2.4, -3.4, 1.4), (1.2, 2.0, 1.8)), ((2.4, -3.4, 1.4), (1.2, 2.0, 1.8)),
        ((0, -5.0, 3.6), (2.7, 1.1, 3.4)), ((0, -5.9, 7.0), (2.0, 0.95, 2.4)),  # нижняя челюсть
        ((0, -3.6, -3.4), (3.6, 4.2, 3.8)), ((0, -8.0, -4.6), (3.9, 4.6, 4.0)), ((0, -13.0, -3.8), (4.8, 5.0, 4.8)),  # шея
    ], (), 0.32, 5, 3600)
    for s in (-1, 1):
        m.creep([(s * 2.2, 2.4, -1.4), (s * 4.4, 6.0, -4.4), (s * 5.6, 10.4, -6.6), (s * 5.0, 14.4, -6.4)], 1.25, 0.12, "ice_violet", 8, 0.1)
        m.creep([(s * 3.4, 0.6, -2.0), (s * 6.0, 2.2, -5.0), (s * 7.6, 5.0, -7.0)], 0.85, 0.1, "ice_violet", 7, 0.1)
        for k in range(3):  # гребень на щеке
            m.shard((s * 3.1, -1.2 - k * 1.1, 0.2), (s * 0.9, 0.25 - 0.4 * k, -1.0), 0.75, 5.0 - k * 0.9, "ice_clear", 6, 0.5)
        with m.glow():
            m.blob((s * 3.1, 1.3, 3.5), (1.0, 0.95, 1.35), "glow", 3)
        m.blob((s * 3.95, 1.3, 3.9), (0.24, 0.8, 0.36), "inside", 2)
        m.crag((s * 3.0, 2.6, 3.4), (2.2, 1.1, 4.4), "ice_clear", s * 0.12, (0.28, -s * 0.25), 0.15)
        m.blob((s * 1.3, 0.9, 10.9), (0.42, 0.4, 0.3), "inside", 2)
        for j in range(6):  # зубы
            z = 10.2 - j * 1.4
            m.shard((s * (1.6 + 0.12 * j), -1.1, z), (0, -1, 0.05), 0.5 if j < 2 else 0.38, 2.3 if j == 1 else 1.5, "ice_clear", 6, 0.3)
            m.shard((s * (1.3 + 0.17 * j), -5.8 + 0.18 * j, 8.4 - j * 1.2), (0, 1, 0.05), 0.42, 1.7 if j == 0 else 1.2, "ice_clear", 6, 0.3)
    for k in range(9):  # гребень по темени и шее
        y, z = ((3.4, 0.8), (3.0, -1.8), (1.2, -4.6), (-1.2, -6.6), (-3.8, -7.6), (-6.4, -8.4), (-9.0, -8.6), (-11.6, -8.6), (-14.0, -8.4))[k]
        m.shard((0, y - 0.4, z + 0.5), (0, 0.9 - 0.12 * k, -0.8), 0.8, 3.4 - 0.12 * k, "ice_clear", 6, 0.5)
    with m.glow():
        m.blob((0, -3.4, 4.2), (1.7, 1.2, 3.6), "glow", 3)
        for x in (-1.0, -0.2, 0.7):
            m.tube([(x * 0.8, -3.4, 6), (x * 1.2, -3.9, 10.4), (x * 2.0, -5.6, 13.6), (x * 2.8, -10.0, 15.6), (x * 2.4 + 0.5, -16.0, 16.0), (x * 3.4, -22 - 3 * abs(x), 15.6)], [0.6, 0.95, 0.9, 0.7, 0.5, 0.06], "glow", 8)
    m.at = None


# --- 6. Вулканический разлом -----------------------------------------------------------------------


@model(SHELF_VIEW, 351)
def dive_spur_volcanic_1(m, r):
    """Пепельный уступ: первые курильщики, кости и угольки."""
    m.shelf(15, 9, "c_volcanic", 7, 6)
    m.boulder((0, -0.4, 3.6), (6.2, 0.9, 3.8), "ash", 3, 0, 0.14)
    for x, z, h, w in ((-3.6, 3.0, 7.0, 1.3), (0.4, 2.4, 4.6, 1.05), (4.6, 3.6, 8.6, 1.4)):
        smoker(m, x, z, h, w)
    m.creep([(-4.2, 0.35, 4.9), (-1.5, 0.5, 4.75), (1.2, 0.5, 4.75), (3.4, 0.3, 5.0)], 0.42, 0.2, "bone", 7, 0.25)  # хребет
    for k in range(5):
        x = -2.6 + k * 1.05
        h = 3.4 - 0.4 * abs(k - 2)
        m.creep([(x, -0.3, 4.8), (x + 0.1, h * 0.7, 4.7), (x + 0.2, h, 5.8), (x + 0.2, h * 0.5, 7.0)], 0.24, 0.1, "bone", 6, 0.03)
    m.bush((3.4, -0.2, 6.6), UP, 2.6, "r_ember", 7, 1)
    m.cluster((-5.6, -0.3, 5.6), (-0.3, 1, 0.4), 0.6, 3.4, "obsidian", 6, 0.6, 5)


@model(SHELF_VIEW, 352)
def dive_spur_volcanic_2(m, r):
    """Лавовые чаши: огонь переливается сверху вниз."""
    m.shelf(15, 9, "c_volcanic", 7, 6)
    for x, y, z, w in ((-2.6, 7.4, 2.6, 2.3), (1.6, 4.4, 4.2, 2.5), (-1.8, 1.6, 6.2, 2.6)):
        m.lathe((x, y - 2.6, z), [(w * 0.62, 1.6 - y), (w * 0.4, (2.6 - y) * 0.4), (w * 0.42, 0.4), (w * 1.0, 2.0), (w * 1.14, 2.6), (w * 0.92, 2.7), (w * 0.8, 2.3)], "c_volcanic", 14)
        with m.glow():
            m.blob((x, y - 0.12, z), (w * 0.9, 0.22, w * 0.9), "glow", 2)
    with m.glow():
        m.tube([(-0.9, 7.35, 3.4), (-0.2, 7.3, 3.8), (0.3, 6.2, 4.0), (0.4, 4.5, 4.1)], [0.5, 0.55, 0.45, 0.4], "glow", 8)
        m.tube([(0.6, 4.35, 5.6), (-0.1, 4.3, 6.3), (-0.4, 3.2, 6.4), (-0.6, 1.6, 6.4)], [0.5, 0.55, 0.45, 0.4], "glow", 8)
        m.tube([(-2.4, 1.5, 8.0), (-2.4, 1.4, 8.9), (-2.4, -1.4, 9.1), (-2.3, -7, 8.8)], [0.6, 0.65, 0.5, 0.08], "glow", 8)
    m.cluster((5.0, -0.4, 3.6), (0.35, 1, 0.1), 1.2, 8.6, "obsidian", 8, 0.55, 5)
    m.cluster((-5.8, -0.4, 5.0), (-0.4, 1, 0.2), 0.8, 5.0, "obsidian", 7, 0.6, 5)
    m.bush((3.4, -0.2, 6.8), UP, 2.4, "r_ember", 7, 1)


def geode(m, c, rad, open_=0.15, shell="c_volcanic"):
    """Расколотая жеода: каменная скорлупа, внутри раскалённые кристаллы."""
    c, r = Vector(c), m.rng
    for k in range(26):  # куски скорлупы
        y = 1 - 2 * (k + 0.5) / 26
        a = k * 2.39996
        d = Vector((math.cos(a) * math.sqrt(1 - y * y), y, math.sin(a) * math.sqrt(1 - y * y)))
        if d.z > open_ and d.y > -0.55:
            continue
        m.crag(c + d * rad, (rad * 0.62,) * 3, shell, a, (r.uniform(-0.5, 0.5), r.uniform(-0.5, 0.5)), 0.34)
    with m.glow():
        m.blob(c - Vector((0, 0, rad * 0.24)), (rad * 0.72,) * 3, "glow", 3, 0.08)
    for k in range(17):  # кристаллы растут с краёв внутрь, середина открыта
        a = k / 17 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        far = 0.8 if k % 2 else 0.66
        m.shard(c + d * rad * far - Vector((0, 0, rad * 0.1)), d * -0.42 + Vector((0, 0, 1)), rad * 0.15, rad * r.uniform(0.55, 0.95), "fire_gem", 6, 0.6)


@model(SHELF_VIEW, 353)
def dive_spur_volcanic_3(m, r):
    """Огненная жеода."""
    m.shelf(15, 9, "c_volcanic", 7, 6)
    geode(m, (-0.6, 4.4, 3.4), 4.2)
    m.cluster((5.4, -0.4, 4.6), (0.4, 1, 0.3), 0.9, 6.0, "fire_gem", 8, 0.55, 6)
    m.cluster((-5.8, -0.4, 5.2), (-0.4, 1, 0.3), 0.8, 5.0, "obsidian", 7, 0.6, 5)
    with m.glow():
        m.tube([(-0.4, 1.6, 5.4), (-0.2, 0.2, 7.0), (0, -0.2, 8.4), (0, -2, 8.9), (0.1, -8, 8.4)], [0.7, 0.9, 0.8, 0.6, 0.08], "glow", 8)
    coins(m, (2.6, 0, 6.4), 1.8, 0.7, 14)


@model(NEST_VIEW, 361)
def dive_nest_volcanic_1(m, r):
    """Яйцо на пепле в грудной клетке древнего зверя."""
    mound(m, "c_volcanic")
    bed(m, 10.4, 1.1, "ash", 1.22)
    for k, a, d, p, front in around(13, 5.0, 4.6, 0.12):
        s = 0.9 if front else 1.35
        m.boulder(p + UP * 0.05, (s * 1.2, s * 0.85, s), "c_volcanic", 3, 8, 0.2)
    m.creep([(0.3, 0.9, -9.4), (-0.2, 0.6, -7.2), (0.2, 0.3, -5.2), (0, 0.1, -3.4)], 1.0, 0.6, "bone", 8, 0.2)
    for k in range(5):  # рёбра: дальние выше и уже, ближние ниже и шире
        z, w, h = -8.6 + k * 1.5, 4.6 + k * 1.15, 12.4 - k * 1.75
        for s in (-1, 1):
            m.creep([(0, 0.2, z), (s * w * 0.72, h * 0.1, z), (s * w, h * 0.5, z + 0.2), (s * w * 0.86, h * 0.85, z + 0.5), (s * w * 0.42, h, z + 0.8)], 0.56, 0.16, "bone", 8, 0.03)
    for x, z, h, w in ((-11.8, -2.4, 7.4, 1.4), (11.8, -2.8, 6.0, 1.3), (11.4, 1.4, 3.4, 0.95)):
        smoker(m, x, z, h, w)
    c = ground(m, -8.4, 4.4, -1.0)  # череп с рогами
    m.fuse("bone", [(c, (1.7, 1.45, 1.7)), (c + Vector((0.15, -0.75, 1.4)), (1.05, 0.75, 1.1))], (), 0.16, 4, 700)
    for s in (-1, 1):
        m.blob(c + Vector((s * 0.68, 0.32, 1.42)), (0.42, 0.46, 0.34), "inside", 2)
        m.blob(c + Vector((0.15 + s * 0.28, -0.5, 2.42)), (0.14, 0.2, 0.16), "inside", 1)
        m.creep([c + Vector((s * 1.1, 0.9, 0)), c + Vector((s * 2.2, 1.6, -0.1)), c + Vector((s * 2.7, 2.9, 0.3))], 0.42, 0.07, "horn", 7, 0.05)
    spots = [ground(m, math.cos(k * 2.4) * (7.2 + 0.3 * (k % 4)), math.sin(k * 2.4) * 6.2, 0.08) for k in range(12)]
    m.bush(ground(m, 8.4, 4.8, 0.3), UP, 2.6, "r_ember", 8, 1)
    m.cluster(ground(m, -12.2, 1.2, 0.4), (-0.4, 1, 0.3), 0.8, 4.4, "obsidian", 7, 0.6, 5)
    with m.glow():
        for p in spots:
            m.blob(p, (0.36, 0.24, 0.32), "glow", 1)


@model(NEST_VIEW, 363)
def dive_nest_volcanic_3(m, r):
    """Яйцо в золотой короне у раскалённой жеоды."""
    mound(m, "c_volcanic")
    bed(m, 10.4, 1.1, "ash", 1.22)
    for y, w in ((0.0, 0.42), (1.2, 0.3)):
        m.tube([Vector((math.cos(k / 40 * TAU) * 5.0, y, math.sin(k / 40 * TAU) * 4.7)) for k in range(40)], w, "gold", 8, closed=True)
    for k, a, d, p, front in around(12, 5.0, 4.7):
        h = 1.9 if front else 4.4 - 0.9 * (k % 2)
        m.tube([p, p + UP * h * 0.6 + d * 0.3, p + UP * h + d * 0.7], [0.85, 0.5, 0.08], "gold", 6)
        m.blob(p + UP * h + d * 0.72, (0.34,) * 3, "gold_light", 2)
        m.gem(p + UP * 0.6 + d * 0.5, 0.42, ("ruby", "fire_gem")[k % 2])
    with m.glow():
        ring = [(math.cos(k / 36 * TAU) * (7.4 + 0.3 * math.sin(k * 1.1)), -0.12, math.sin(k / 36 * TAU) * 6.7) for k in range(36)]
        m.tube(ring, 0.6, "glow", 6, closed=True)
        for a, w, h in ((0.5, 0.9, 10), (1.1, 0.6, 7), (2.0, 0.8, 9), (2.65, 1.0, 11)):
            d = Vector((math.cos(a) * 1.22, 0, math.sin(a)))
            m.tube([d * 6.6 - UP * 0.1, d * 8.8 + UP * 0.05, d * 10.6 - UP * 1.4, d * 10.9 - UP * h * 0.6, d * 10.4 - UP * h], [w * 0.7, w, w, w * 0.8, w * 0.15], "glow", 8)
    geode(m, (-8.4, 4.0, -5.4), 4.0)
    geode(m, (8.8, 3.2, -5.2), 3.4)
    m.cluster((0.4, -0.6, -8.4), (0, 1, 0), 1.5, 11, "fire_gem", 9, 0.5, 6)
    m.cluster((-11.4, -0.8, 2.4), (-0.4, 1, 0.3), 0.9, 5.0, "obsidian", 7, 0.6, 5)
    m.cluster((11.8, -0.8, 2.4), (0.4, 1, 0.3), 0.9, 5.0, "fire_gem", 7, 0.6, 6)


@model(LAND_VIEW, 371)
def dive_land_volcanic_1(m, r):
    """Подводный вулкан: раскалённый кратер, по склонам бегут ручьи."""
    m.shelf(38, 15, "c_volcanic", 13, 11)
    cone = [(14.5, 0), (11.2, 4.5), (8.4, 9.5), (6.2, 14.5), (4.7, 19), (4.0, 22), (3.3, 22.4), (2.4, 21.2)]
    m.at = Matrix.Translation((0, -0.8, 4.4)) @ Matrix.Diagonal((1, 1, 0.62, 1))
    m.lathe((0, 0, 0), cone, "c_volcanic", 30)
    m.at = None

    def slope(a, y, out=0.0):  # точка на склоне: угол от лица и высота
        for (r0, y0), (r1, y1) in zip(cone, cone[1:6]):
            if y <= y1:
                break
        q = r0 + (r1 - r0) * (y - y0) / (y1 - y0) + out
        return Vector((math.sin(a) * q, y - 0.8, 4.4 + math.cos(a) * q * 0.62))

    for k in range(34):  # выходы породы, гуще у подножия
        y = 19 * ((k + 0.5) / 34) ** 1.35
        a = k * 2.4
        size = 5.4 - 0.15 * y
        m.crag(slope(a, y, -0.9), (size, size * r.uniform(0.7, 1.0), size * 0.8), "c_volcanic", a, (r.uniform(-0.35, 0.35), r.uniform(-0.35, 0.35)), 0.36, 0.3)
    for k in range(9):  # зубцы кратера
        a = k / 9 * TAU + 0.35
        m.crag(slope(a, 21.4, -0.3), (2.0, 2.2 + 0.9 * (k % 2), 1.6), "c_volcanic", a, (0, 0), 0.3, 0.3)
    with m.glow():
        m.blob((0, 21.0, 4.4), (3.5, 1.1, 2.2), "glow", 3)
        for k, (a0, a1, low) in enumerate(((-0.9, -0.75, 1.0), (-0.3, -0.12, 0.0), (0.35, 0.3, 5.0), (0.8, 0.95, 0.4))):
            path = [slope(a0 + (a1 - a0) * t + 0.1 * math.sin(t * 8 + k), 21.6 - (21.6 - low) * t, 1.05 + 0.75 * t) for t in [q / 11 for q in range(12)]]
            m.tube(path, [0.5 + 0.45 * q / 11 + 0.14 * math.sin(q * 1.7 + k) for q in range(12)], "glow", 7)
        for k in range(8):  # выброс
            a = k * 2.4
            m.blob((math.cos(a) * (0.8 + k * 0.45), 23.4 + k * 1.0, 4.4 + math.sin(a) * 1.6), (0.85 - 0.06 * k,) * 3, "glow", 2)
    for x, z, h, w in ((-15.4, 6.6, 8, 1.6), (15.4, 6.6, 10, 1.7)):
        smoker(m, x, z, h, w)
    m.cluster(ground(m, -11.5, 9.0, 0.4, 1.0), (-0.2, 1, 0.3), 1.0, 6, "obsidian", 7, 0.6, 5)
    m.cluster(ground(m, 11.0, 9.4, 0.4, 1.0), (0.2, 1, 0.3), 0.8, 4.4, "fire_gem", 7, 0.6, 6)


@model(LAND_VIEW, 373)
def dive_land_volcanic_3(m, r):
    """Сердце вулкана: огненный шар в когтях обсидиана."""
    m.shelf(38, 15, "c_volcanic", 13, 11)
    c = Vector((0, 14, 5))
    with m.glow():
        m.blob(c, (6.4,) * 3, "glow", 4)
    for k in range(30):  # треснувшая корка: между кусками видно огонь
        y = 1 - 2 * (k + 0.5) / 30
        a = k * 2.39996
        d = Vector((math.cos(a) * math.sqrt(1 - y * y), y, math.sin(a) * math.sqrt(1 - y * y)))
        m.crag(c + d * 6.5, (3.5, 3.5, 3.5), "c_volcanic", a, (r.uniform(-0.4, 0.4), r.uniform(-0.4, 0.4)), 0.3)
    for k in range(8):  # когти
        a = k / 8 * TAU + 0.2
        d = Vector((math.cos(a), 0, math.sin(a) * 0.6))
        m.creep([Vector((0, -1, 5)) + d * 9, Vector((0, 6, 5)) + d * 12.4, Vector((0, 15, 5)) + d * 11.4, Vector((0, 22.5 if k % 2 else 19, 5)) + d * 6.2], 1.7, 0.16, "obsidian", 6, 0.03)
    for k in range(3):  # кольца силы
        q = Matrix.Rotation(0.5 * (k - 1), 3, "Z") @ Matrix.Rotation(0.3 + 0.2 * k, 3, "X")
        with m.glow():
            m.tube([c + q @ Vector((math.cos(j / 40 * TAU) * (9.0 + k * 0.7), 0, math.sin(j / 40 * TAU) * (9.0 + k * 0.7))) for j in range(40)], 0.17, "glow", 5, closed=True)
    m.crag((0, 1, 5), (12, 5, 9), "c_volcanic", 0.2, (0, 0), 0.3)
    with m.glow():
        for x, w in ((-3.4, 0.8), (0.6, 1.2), (4.2, 0.7)):
            m.tube([(x, 7.4, 9), (x, 3.4, 10.6), (x * 1.1, 0.2, 12), (x * 1.1, -1, 14.4), (x * 1.1, -9, 14.2)], [w * 0.8, w, w, w * 0.8, 0.1], "glow", 8)
    m.cluster((-14, -0.6, 8), (-0.3, 1, 0.2), 1.4, 10, "fire_gem", 9, 0.5, 6)
    m.cluster((14, -0.6, 8), (0.3, 1, 0.2), 1.4, 9, "fire_gem", 9, 0.5, 6)


if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if a.startswith("dive_")]
    for build in ALL:
        if not names or build.__name__ in names:
            try:
                build()
            except Exception as error:  # одна модель не должна остановить ночь работы
                import traceback
                traceback.print_exc()
                print("СЛОМАЛАСЬ", build.__name__, error, flush=True)
