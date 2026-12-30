"""Рукояти удочек с катушкой: 14 штук, по одной на удочку из src/shared/Config.luau (Rods).

Гнущееся удилище остаётся деталями в src/shared/RodModel.luau, модель заменяет только рукоять:
от z = 1.1 (торец) до z = −1.2 (переход в удилище), кулак в нуле, кончик в −Z, катушка снизу.
Запуск: python art/harbor/rods.py [имя …]
"""

import math

from harborkit import Matrix, Model, Vector
from props import TAU, frame, gem, main, ring, spin

FORWARD = Vector((0, 0, -1))
BUILD = {}


def rod(build):
    def run():
        m = Model("rods", build.__name__, 512, seed=sum(map(ord, build.__name__)), bevel=0.012)
        build(m)
        m.finish(view=(1.4, 0.3, -0.5))
    BUILD[build.__name__] = run
    return build


def along(m, start, profile, mat, seg=14, smooth=True, squash=1.0):
    """Тело вращения вдоль удочки: start — где начинается, путь идёт к кончику (−Z)."""
    spin(m, (0, 0, start), FORWARD, profile, mat, seg, smooth, 0.0, squash)


def grip(m, mat, trim, fore=None):
    """Удобная рукоять: торец, сама рукоять под ладонь, муфты и передняя часть."""
    along(m, 1.08, [(0.001, 0), (0.17, 0.0), (0.22, 0.05), (0.22, 0.14), (0.17, 0.19), (0.001, 0.19)], trim)
    along(m, 0.92, [(0.16, 0), (0.175, 0.1), (0.15, 0.5), (0.18, 0.86), (0.17, 1.16), (0.18, 1.4), (0.16, 1.44)], mat)
    along(m, -0.48, [(0.16, 0), (0.2, 0.02), (0.2, 0.09), (0.165, 0.11), (0.165, 0.16), (0.16, 0.18)], trim)
    along(m, -0.64, [(0.155, 0), (0.16, 0.12), (0.135, 0.4), (0.12, 0.5), (0.105, 0.56)], fore or mat)
    along(m, -1.13, [(0.1, 0), (0.135, 0.02), (0.135, 0.07), (0.1, 0.09), (0.001, 0.09)], trim)


def reel(m, body, trim, knob, line="white", r=0.32, style="round"):
    """Катушка под рукоятью: ножка, шпуля с леской, щёки, ручка."""
    c = Vector((0, -0.5, -0.3))
    m.tube([(0, -0.14, -0.12), (0, -0.2, -0.24), (0, -0.34, -0.3)], [0.05, 0.06, 0.07], trim, 8)
    m.box((0, -0.17, -0.22), (0.12, 0.06, 0.52), trim, chamfer=0.02)
    X = Vector((1, 0, 0))
    turns = []
    for k in range(9):
        turns += [(r * 0.68, -0.15 + 0.0375 * k - 0.012), (r * 0.72, -0.15 + 0.0375 * k + 0.006)]
    spin(m, c, X, turns, line, 18)
    for s in (-1, 1):
        prof = [(0.001, 0.13), (r * 0.98, 0.13), (r, 0.15), (r, 0.19), (r * 0.9, 0.22), (r * 0.55, 0.24), (r * 0.3, 0.27), (0.001, 0.27)]
        spin(m, c, X * s, prof, body, 6 if style == "hex" else 20, style != "hex")
        if style == "holes":
            for k in range(6):
                a = k / 6 * TAU
                spin(m, c + Vector((s * 0.215, math.cos(a) * r * 0.66, math.sin(a) * r * 0.66)), X * s, [(0.055, 0), (0.05, 0.018), (0.001, 0.018)], "ink", 8)
    spin(m, c + X * 0.26, X, [(0.07, 0), (0.07, 0.07), (0.001, 0.08)], trim, 10)
    m.tube([c + X * 0.3, c + Vector((0.31, 0.12, 0.2)), c + Vector((0.31, 0.16, 0.34))], [0.045, 0.036, 0.04], trim, 7)
    spin(m, c + Vector((0.31, 0.16, 0.34)), X, [(0.045, 0), (0.05, 0.04), (0.085, 0.08), (0.08, 0.2), (0.001, 0.22)], knob, 10)
    return c


def cog(m, at, axis, r, wide, teeth, mat):
    """Шестерёнка: сплошной диск с зубцами по кругу."""
    a, side, up = frame(axis)
    at = Vector(at)
    spin(m, at - a * wide / 2, a, [(0.001, 0), (r * 0.84, 0), (r * 0.84, wide), (0.001, wide)], mat, teeth * 2, False)
    for k in range(teeth):
        t = k / teeth * TAU
        d, s = side * math.cos(t) + up * math.sin(t), up * math.cos(t) - side * math.sin(t)
        m.box(at + d * r * 0.9, (r * 0.24, r * 0.3, wide * 0.96), mat, Matrix((d, s, a)).transposed())


def wrap(m, z, mat, n=4, r=0.17, t=0.026, step=0.05):
    for k in range(n):
        ring(m, (0, 0, z - step * k), FORWARD, r, t, mat, 14, 5)


@rod
def rod_bamboo(m):
    for k in range(5):  # коленца бамбука
        z, r = 1.05 - 0.45 * k, 0.17 - 0.011 * k
        along(m, z, [(r + 0.02, 0), (r + 0.035, 0.03), (r, 0.08), (r - 0.012, 0.22), (r, 0.4), (r + 0.02, 0.45)], "bamboo", 12)
    along(m, 1.1, [(0.001, 0), (0.15, 0.0), (0.18, 0.05), (0.001, 0.06)], "bamboo", 12)
    wrap(m, 0.36, "rope", 7, 0.165, 0.035, 0.065)
    wrap(m, -0.86, "rope", 4, 0.14, 0.03, 0.055)
    reel(m, "walnut", "bamboo", "wood_red", "rope", 0.3)
    m.strip([(0.0, 0.12, -1.02), (0.05, 0.3, -1.12), (0.12, 0.42, -1.32)], [0.05, 0.12, 0.02], (0, 1, 0), "leaf_light", cup=0.02)
    m.strip([(-0.02, 0.12, -1.0), (-0.12, 0.26, -1.06), (-0.26, 0.3, -1.2)], [0.05, 0.1, 0.02], (0, 1, 0), "leaf_wet", cup=0.02)


@rod
def rod_driftwood(m):
    pts = [Vector((0.03 * math.sin(k * 1.7), 0.03 * math.cos(k * 2.3), 1.08 - 0.25 * k)) for k in range(10)]
    pts[-1] = Vector((0, 0, -1.2))
    m.tube(pts, [0.13, 0.19, 0.17, 0.155, 0.17, 0.18, 0.16, 0.15, 0.13, 0.1], "driftwood", 11, jitter=0.012)
    m.tube([(0.02, 0.12, -0.62), (0.08, 0.28, -0.76), (0.05, 0.42, -0.94)], [0.07, 0.05, 0.03], "driftwood", 7)
    m.tube([(-0.05, 0.1, 0.82), (-0.2, 0.2, 0.96)], [0.07, 0.035], "driftwood", 7)
    wrap(m, 0.3, "leather", 6, 0.17, 0.034, 0.07)
    wrap(m, -0.62, "rope", 5, 0.165, 0.028, 0.055)
    reel(m, "driftwood", "leather", "clam", "sack", 0.31)
    m.blob((0.1, 0.13, -0.98), (0.09, 0.06, 0.08), "clam", 2)
    m.blob((-0.08, 0.14, 0.62), (0.07, 0.05, 0.06), "barnacle", 2, 0.2, 5)
    m.blob((0.02, 0.19, 0.7), (0.05, 0.04, 0.05), "barnacle", 2, 0.2, 5)


@rod
def rod_copper(m):
    grip(m, "cork", "copper")
    reel(m, "copper", "brass", "cork", "sack", 0.33, "holes")
    for k in range(6):
        a = k / 6 * TAU
        m.bolt((math.cos(a) * 0.2, math.sin(a) * 0.2, -0.53), (math.cos(a), math.sin(a), 0), 0.03, "brass")
    ring(m, (0, 0, 0.42), FORWARD, 0.165, 0.022, "copper", 16, 6)
    ring(m, (0, 0, -0.1), FORWARD, 0.175, 0.022, "copper", 16, 6)


@rod
def rod_coral(m):
    grip(m, "v_rose", "pearl", "coral_pink")
    reel(m, "clam", "pearl", "pearl", "white", 0.33)
    for a, z in ((0.3, 0.92), (1.5, 0.98), (2.7, 0.94), (4.1, 0.96), (5.3, 0.93)):  # веточки у торца
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 0.14 + Vector((0, 0, z)), d * 0.28 + Vector((0, 0, z + 0.12)), d * 0.34 + Vector((0, 0, z + 0.3))], [0.06, 0.05, 0.035], "coral_pink", 7)
        m.tube([d * 0.26 + Vector((0, 0, z + 0.1)), d * 0.42 + Vector((0.03, 0.02, z + 0.12))], [0.045, 0.03], "coral_pink", 6)
    for k in range(5):
        a = k / 5 * TAU + 0.5
        m.tube([(math.cos(a) * 0.12, math.sin(a) * 0.12, -0.9), (math.cos(a) * 0.2, math.sin(a) * 0.2, -1.04), (math.cos(a) * 0.17, math.sin(a) * 0.17, -1.22)], [0.045, 0.04, 0.02], "coral_pink", 6)
    for k in range(3):
        m.blob((0, 0.19, 0.3 - 0.24 * k), (0.045, 0.045, 0.045), "pearl", 2)


@rod
def rod_tide(m):
    grip(m, "teal_grip", "tin")
    reel(m, "sea_gem", "tin", "v_teal", "white", 0.34)
    for s in (0, math.pi):  # волна обвивает рукоять
        pts = [(math.cos(s + t * 7.5) * 0.19, math.sin(s + t * 7.5) * 0.19, 0.86 - 1.9 * t) for t in [i / 40 for i in range(41)]]
        m.tube(pts, [0.02 + 0.022 * abs(math.sin(i * 0.4)) for i in range(41)], "v_teal" if s else "white", 6)
    for a in (0.5, 2.4, 4.0):  # гребешки у муфты
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 0.15 + Vector((0, 0, -0.56)), d * 0.3 + Vector((0, 0, -0.62)), d * 0.36 + Vector((0, 0, -0.78)), d * 0.27 + Vector((0, 0, -0.84))], [0.06, 0.055, 0.04, 0.02], "v_teal", 7)
        m.blob(d * 0.27 + Vector((0, 0, -0.85)), (0.04, 0.04, 0.04), "white", 2)
    gem(m, (0, 0, 1.14), (0, 0, 1), 0.13, 0.32, "sea_gem")


@rod
def rod_storm(m):
    grip(m, "slate_grip", "steel")
    reel(m, "steel", "v_yellow", "v_yellow", "screen_on", 0.34, "hex")
    for s in (-1, 1):  # молнии по бокам
        z = [(0.52, -0.05), (0.2, 0.09), (0.2, 0.0), (-0.34, 0.03), (-0.02, -0.1), (-0.02, -0.02)]
        front = [Vector((s * 0.19, y, zz)) for zz, y in z]
        back = [p + Vector((s * 0.05, 0, 0)) for p in front]
        for tri in ((0, 1, 2), (0, 2, 5), (5, 2, 3), (5, 3, 4)):
            t = [front[i] for i in tri] + [back[i] for i in tri]
            up = (t[1] - t[0]).cross(t[2] - t[0]).x * s > 0
            f = [(3, 4, 5), (2, 1, 0)] if up else [(5, 4, 3), (0, 1, 2)]
            f += [(i, (i + 1) % 3, (i + 1) % 3 + 3, i + 3) if up else (i + 3, (i + 1) % 3 + 3, (i + 1) % 3, i) for i in range(3)]
            m.add(t, f, "v_yellow", t, 0, False)
    for k in range(3):
        ring(m, (0, 0, -0.72 - 0.13 * k), FORWARD, 0.2 - 0.018 * k, 0.03, "steel", 16, 6)
    spin(m, (0, 0, 1.06), (0, 0, 1), [(0.13, 0), (0.17, 0.05), (0.17, 0.16), (0.1, 0.24), (0.001, 0.26)], "screen_on", 14)


@rod
def rod_frost(m):
    grip(m, "ice_gem", "tin", "white")
    reel(m, "ice_gem", "tin", "ice_gem", "white", 0.33, "hex")
    for k in range(9):  # друза у торца
        a = k * 2.4
        d = Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 1 - 0.06 * k)).normalized()
        gem(m, d * 0.12 + Vector((0, 0, 1.02)), d, 0.055, 0.42 - 0.02 * k, "ice_gem")
    for a, L in ((1.57, 0.4), (0.7, 0.28), (2.44, 0.28), (3.5, 0.2), (5.9, 0.2)):
        d = Vector((math.cos(a), math.sin(a), -0.9)).normalized()
        gem(m, Vector((math.cos(a) * 0.13, math.sin(a) * 0.13, -0.6)), d, 0.05, L, "ice_gem")
    for z in (0.62, 0.1, -0.36):
        ring(m, (0, 0, z), FORWARD, 0.178, 0.028, "white", 14, 5)


@rod
def rod_magma(m):
    grip(m, "lava", "iron")
    reel(m, "lava", "iron", "fire_gem", "v_orange", 0.34)
    for k in range(7):  # шипы застывшей лавы вокруг муфты
        a = k / 7 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 0.15 + Vector((0, 0, -0.56)), d * 0.3 + Vector((0, 0, -0.74)), d * 0.27 + Vector((0, 0, -0.98))], [0.07, 0.05, 0.012], "lava", 6)
    for k in range(5):
        a = k / 5 * TAU
        d = Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 1)).normalized()
        gem(m, d * 0.12 + Vector((0, 0, 1.04)), d, 0.055, 0.34, "fire_gem")
    for z in (0.7, 0.28, -0.14):
        ring(m, (0, 0, z), FORWARD, 0.18, 0.024, "v_orange", 14, 5)


@rod
def rod_phantom(m):
    grip(m, "ink", "violet_gem", "slate_grip")
    reel(m, "ink", "tin", "violet_gem", "v_rose", 0.34, "holes")
    for s in range(3):  # призрачные ленты
        a0 = s / 3 * TAU
        pts = [(math.cos(a0 + t * 5) * (0.18 + 0.1 * t), math.sin(a0 + t * 5) * (0.18 + 0.1 * t), 0.2 - 1.4 * t) for t in [i / 24 for i in range(25)]]
        m.tube(pts, [0.03 * (1 - i / 25) + 0.008 for i in range(25)], "violet_gem", 6)
    m.fuse("bone", [((0, 0, 1.2), (0.19, 0.19, 0.18)), ((0, -0.12, 1.24), (0.13, 0.1, 0.13))], [], 0.022, 2, 320)  # добрый черепок
    for s in (-1, 1):
        m.blob((s * 0.08, 0.02, 1.36), (0.055, 0.06, 0.035), "violet_gem", 2)
    m.blob((0, -0.06, 1.38), (0.025, 0.03, 0.02), "ink", 1)


@rod
def rod_abyss(m):
    grip(m, "navy", "sea_gem", "teal_grip")
    reel(m, "navy", "sea_gem", "sea_gem", "v_teal", 0.35)
    m.fuse("navy", [((0, 0, 1.12), (0.22, 0.2, 0.2))], [], 0.03, 2, 220)  # рыба-удильщик на торце
    for s in (-1, 1):
        m.blob((s * 0.14, 0.09, 1.24), (0.055, 0.06, 0.05), "eye", 2)
        m.blob((s * 0.16, 0.09, 1.28), (0.03, 0.035, 0.03), "black", 2)
        m.sheet([[(s * 0.18, 0.06, 1.05), (s * 0.34, 0.12, 0.96)], [(s * 0.19, -0.04, 1.02), (s * 0.36, -0.06, 0.92)]], "sea_gem")
    m.tube([(0, 0.18, 1.1), (0, 0.36, 1.16), (0, 0.38, 1.34)], [0.03, 0.022, 0.018], "navy", 6)
    m.blob((0, 0.35, 1.38), (0.06, 0.06, 0.06), "sea_gem", 2)
    for k in range(5):
        x = -0.1 + 0.05 * k
        m.tube([(x, -0.09, 1.3 - abs(x) * 0.4), (x, -0.02, 1.32 - abs(x) * 0.4)], [0.018, 0.006], "white", 4)
    for k in range(6):
        for a in (0.6, 2.5):
            m.blob((math.cos(a) * 0.175, math.sin(a) * 0.175, 0.7 - 0.21 * k), (0.032, 0.032, 0.032), "sea_gem", 2)


@rod
def rod_kraken(m):
    grip(m, "purple", "gold", "tentacle")
    reel(m, "gold", "gold", "ruby", "v_rose", 0.35, "holes")
    for s in range(2):  # два щупальца обвивают рукоять и держат удилище
        a0 = s * math.pi
        pts, rad = [], []
        for i in range(34):
            t = i / 33
            a = a0 + t * 8.2
            r = 0.2 + 0.03 * math.sin(t * 9) + (0.12 * (t - 0.86) / 0.14 if t > 0.86 else 0)
            pts.append(Vector((math.cos(a) * r, math.sin(a) * r, 1.0 - 2.15 * t)))
            rad.append(0.075 * (1 - t) ** 0.7 + 0.014)
        m.tube(pts, rad, "tentacle", 8)
        for i in range(2, 30, 2):
            d = Vector((pts[i].x, pts[i].y, 0)).normalized()
            m.blob(pts[i] + d * rad[i] * 0.85, (rad[i] * 0.5,) * 3, "sucker", 1)
    m.fuse("tentacle", [((0, 0.02, 1.2), (0.24, 0.22, 0.26)), ((0, 0.06, 1.36), (0.18, 0.18, 0.16))], [], 0.03, 3, 320)
    for s in (-1, 1):
        m.blob((s * 0.2, 0.05, 1.2), (0.05, 0.07, 0.07), "v_yellow", 2)
        m.blob((s * 0.235, 0.05, 1.2), (0.02, 0.05, 0.022), "black", 1)


@rod
def rod_poseidon(m):
    grip(m, "teal_grip", "gold", "gold")
    c = reel(m, "gold", "gold", "sea_gem", "screen_on", 0.37)
    for s in (-1, 1):
        spin(m, c + Vector((s * 0.26, 0, 0)), (s, 0, 0), [(0.13, 0), (0.13, 0.03), (0.07, 0.07), (0.001, 0.08)], "sea_gem", 8, False)
    for x in (-0.22, 0, 0.22):  # трезубец на торце
        m.tube([(0, 0, 1.06), (x * 0.9, 0, 1.16), (x, 0, 1.3), (x, 0, 1.52 + (0.08 if x == 0 else 0))], [0.06, 0.055, 0.05, 0.03], "gold", 8)
        spin(m, (x, 0, 1.46 + (0.08 if x == 0 else 0)), (0, 0, 1), [(0.03, 0), (0.085, 0.02), (0.001, 0.2)], "gold", 4, False)
    for s in (-1, 1):  # крылья-волны у муфты
        for k in range(3):
            y = 0.1 - 0.12 * k
            m.tube([(s * 0.15, y, -0.54), (s * (0.36 - 0.05 * k), y + 0.08, -0.62), (s * (0.44 - 0.06 * k), y + 0.12, -0.86), (s * (0.36 - 0.05 * k), y + 0.12, -0.98)], [0.055, 0.05, 0.036, 0.012], "gold", 7)
    for z in (0.72, 0.24, -0.22):
        ring(m, (0, 0, z), FORWARD, 0.18, 0.026, "gold", 16, 6)
        gem(m, (0, 0.2, z), (0, 1, 0), 0.05, 0.1, "sea_gem")
    pts = [(math.cos(t * 12) * 0.185, math.sin(t * 12) * 0.185, 0.86 - 1.3 * t) for t in [i / 40 for i in range(41)]]
    m.tube(pts, 0.016, "gold", 5)


@rod
def rod_relic(m):
    grip(m, "leather", "bronze_old", "bronze_old")
    c = reel(m, "bronze_old", "bronze", "sea_gem", "screen_on", 0.38, "holes")
    cog(m, c + Vector((0.3, 0, 0)), (1, 0, 0), 0.24, 0.05, 10, "bronze")
    cog(m, c + Vector((-0.27, 0, 0)), (-1, 0, 0), 0.3, 0.06, 12, "bronze")
    gem(m, c + Vector((-0.31, 0, 0)), (-1, 0, 0), 0.09, 0.14, "sea_gem")
    for z, r in ((0.98, 0.33), (-0.56, 0.3)):  # шестерни-гарды у торца и у муфты
        cog(m, (0, 0, z), FORWARD, r, 0.07, 14, "bronze")
    for k in range(5):  # заклёпки и обмотка
        ring(m, (0, 0, 0.62 - 0.22 * k), FORWARD, 0.168, 0.02, "bronze", 16, 6)
    for k in range(4):  # лапки держат кристалл на торце
        a = k / 4 * TAU + TAU / 8
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 0.16 + Vector((0, 0, 1.04)), d * 0.21 + Vector((0, 0, 1.18)), d * 0.1 + Vector((0, 0, 1.36))], [0.045, 0.04, 0.02], "bronze", 7)
    gem(m, (0, 0, 1.2), (0, 0, 1), 0.13, 0.42, "sea_gem")
    for k in range(6):
        a = k / 6 * TAU
        m.bolt((math.cos(a) * 0.145, math.sin(a) * 0.145, -0.86), (math.cos(a), math.sin(a), 0), 0.03, "bronze")


@rod
def rod_atlantis(m):
    n = 10  # рукоять — мраморная колонна с желобками
    for start, end, r0, r1 in ((0.88, -0.46, 0.165, 0.18), (-0.66, -1.14, 0.17, 0.15)):
        verts, local, faces = [], [], []
        levels = (0.0, 0.04, 0.5, 0.96, 1.0)
        for i, u in enumerate(levels):
            z = start + (end - start) * u
            for k in range(n * 4):
                a = k / (n * 4) * TAU
                r = (r0 + (r1 - r0) * u + 0.012 * math.sin(u * math.pi)) * (1 - (0.0 if i in (0, 4) else 0.2) * abs(math.sin(math.pi * k / 4)))
                verts.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))
                local.append((z, math.cos(a) * r, math.sin(a) * r))
        for i in range(len(levels) - 1):
            for k in range(n * 4):
                q = (k + 1) % (n * 4)
                faces.append((i * n * 4 + k, (i + 1) * n * 4 + k, (i + 1) * n * 4 + q, i * n * 4 + q))
        m.add(verts, faces, "marble", local, None, True)
    along(m, 1.1, [(0.001, 0), (0.2, 0), (0.25, 0.04), (0.25, 0.09), (0.2, 0.12), (0.22, 0.16), (0.22, 0.2), (0.17, 0.24), (0.001, 0.24)], "gold")  # база
    along(m, -0.44, [(0.001, 0), (0.18, 0), (0.24, 0.04), (0.24, 0.09), (0.19, 0.12), (0.22, 0.16), (0.22, 0.2), (0.16, 0.24), (0.001, 0.24)], "gold")
    along(m, -1.1, [(0.1, 0), (0.17, 0.02), (0.17, 0.07), (0.1, 0.1), (0.001, 0.1)], "gold")
    c = reel(m, "marble", "gold", "emerald_gem", "screen_on", 0.38)
    for s in (-1, 1):  # золотой обод и розетка на щеках
        ring(m, c + Vector((s * 0.2, 0, 0)), (1, 0, 0), 0.36, 0.035, "gold", 26, 6)
        for k in range(8):
            a = k / 8 * TAU
            d = Vector((0, math.cos(a), math.sin(a)))
            m.tube([c + Vector((s * 0.25, 0, 0)) + d * 0.09, c + Vector((s * 0.245, 0, 0)) + d * 0.18, c + Vector((s * 0.225, 0, 0)) + d * 0.28], [0.03, 0.04, 0.008], "gold", 6)
        spin(m, c + Vector((s * 0.25, 0, 0)), (s, 0, 0), [(0.1, 0), (0.1, 0.03), (0.06, 0.07), (0.001, 0.08)], "emerald_gem", 8, False)
        for f in (-1, 1):  # завитки капители
            pts = [Vector((s * 0.2, f * 0.1, -0.56)) + Vector((s * math.cos(a), 0, -math.sin(a))) * 0.13 * (1 - 0.8 * a / 9) for a in [9 * i / 18 for i in range(19)]]
            m.tube(pts, 0.024, "gold", 6)
    for f in (-1, 1):  # лавровая ветвь обвивает переднюю часть
        for k in range(5):
            a, z = f * (0.5 + 0.42 * k), -0.68 - 0.075 * k
            d, t = Vector((math.sin(a), math.cos(a), 0)), Vector((f * math.cos(a), -f * math.sin(a), 0))
            p = d * 0.17 + Vector((0, 0, z))
            m.tube([p, p + (t * 0.6 + Vector((0, 0, -0.6)) + d * 0.25) * 0.1, p + (t * 0.7 + Vector((0, 0, -1.0)) + d * 0.35) * 0.18], [0.012, 0.034, 0.006], "gold", 5)
    m.tube([(0, 0, 1.08), (0, 0, 1.18)], [0.09, 0.07], "gold", 10)
    m.blob((0, 0, 1.3), (0.15, 0.15, 0.15), "pearl", 3)  # жемчужина в волнах
    for k in range(5):
        a = k / 5 * TAU
        d, t = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        m.tube([d * 0.1 + Vector((0, 0, 1.1)), d * 0.2 + Vector((0, 0, 1.2)), d * 0.21 + t * 0.06 + Vector((0, 0, 1.36)), d * 0.13 + t * 0.12 + Vector((0, 0, 1.42))], [0.04, 0.042, 0.03, 0.01], "gold", 7)


if __name__ == "__main__":
    main(BUILD)
