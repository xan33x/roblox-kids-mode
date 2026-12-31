"""Шесть мест, где лежит яйцо в первых двух биомах: у каждой части биома своё.

Пирс: песочный замок, гигантский цветок с жемчугом, золотой сундук. Риф: актиния-колыбель, коралловая
роза, неоновый моллюск. Запуск: blender -b --factory-startup -P art/harbor/nests.py -- [dive_nest_pier_1 …]
Яйцо стоит в нуле, верх песка y = 0, вокруг яйца свободно 3.6 студа, спереди (+Z) всё низкое.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from depths import around, chest, coins, ground, lantern  # noqa: F401
from reefkit import *  # noqa: F401,F403
from reefkit import BLOOMS, CORALS, GLOW, MATERIALS, NEST_VIEW, TAU, UP, Matrix, Vector, flat, main, math, model, noise, petal_paint, rgb

GLOW.update({"dive_nest_pier_1": (255, 214, 120), "dive_nest_pier": (255, 236, 150), "dive_nest_pier_3": (255, 206, 90),
             "dive_nest_reef_1": (255, 190, 240), "dive_nest_reef": (150, 255, 236), "dive_nest_reef_3": (90, 250, 255)})

MATERIALS.update({
    "rose_in": petal_paint((120, 20, 110), (240, 70, 130), (255, 196, 120), (255, 236, 170), (255, 246, 210)),
    "rose_mid": petal_paint((200, 40, 90), (255, 124, 80), (255, 232, 140), (255, 250, 200), (255, 90, 150)),
    "rose_out": petal_paint((30, 60, 160), (40, 176, 206), (190, 255, 220), (220, 255, 240), (255, 170, 210)),
    "lotus_in": petal_paint((255, 214, 90), (255, 150, 190), (255, 240, 246), (240, 80, 150), None),
    "lotus_out": petal_paint((236, 70, 140), (250, 130, 190), (255, 220, 236), (214, 40, 120), (255, 250, 230)),
    "leaf_pad": petal_paint((20, 96, 70), (52, 168, 96), (170, 224, 110), (210, 246, 160), None),
    "flag_red": lambda n: harborkit.cloth(n, rgb(240, 66, 70), rgb(170, 26, 50), 20),
    "flag_blue": lambda n: harborkit.cloth(n, rgb(66, 150, 246), rgb(24, 76, 180), 20),
    "flag_yellow": lambda n: harborkit.cloth(n, rgb(255, 214, 70), rgb(224, 140, 30), 20),
    "velvet": lambda n: harborkit.cloth(n, rgb(190, 30, 66), rgb(104, 10, 40), 24),
    "anem_arm": lambda n: anemone(n),
    "anem_foot": lambda n: harborkit.polyp(n, rgb(214, 70, 150), rgb(255, 196, 220), rgb(140, 30, 120), 4),
    "clam_rich": lambda n: clam(n),
    "mantle_rich": lambda n: mantle(n),
    "nacre_rich": lambda n: nacre(n),
})
import harborkit  # noqa: E402


def anemone(n):
    """Щупальце: полоски у основания, светлый кончик. lp.z — вдоль."""
    t = n.axis(n.lp, 2)
    f = n.noise(n.pos, 5, 4)
    c = n.mix(n.step(0.0, 0.6, t), rgb(150, 40, 150), rgb(255, 120, 190))
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 0.8, n.math("SINE", n.math("MULTIPLY", t, 42.0))), 0.35), c, rgb(255, 214, 236))
    c = n.mix(n.step(0.72, 0.9, t), c, rgb(196, 255, 214))
    dots = n.step(0.28, 0.16, n.voronoi(n.pos, 7.0))
    c = n.mix(n.math("MULTIPLY", dots, 0.6), c, rgb(255, 240, 190))
    return c, 0.3, 0.0, n.math("ADD", dots, n.math("MULTIPLY", f, 0.4)), 0.03


def clam(n):
    """Створка исполина: рёбра, наросты, розовые и лиловые кольца роста. lp.x — от замка к краю."""
    t = n.axis(n.lp, 0)
    f, big = n.noise(n.pos, 4, 6, 0.65), n.noise(n.pos, 0.5, 4)
    ring = n.math("SINE", n.math("ADD", n.math("MULTIPLY", t, 56.0), n.math("MULTIPLY", f, 5.0)))
    c = n.mix(n.step(0.0, 0.9, t), rgb(150, 110, 150), rgb(248, 226, 220))
    c = n.mix(n.math("MULTIPLY", n.step(0.3, 0.9, ring), 0.5), c, rgb(206, 110, 170))
    c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.65, big), 0.5), c, rgb(110, 170, 190))
    dots = n.step(0.2, 0.1, n.voronoi(n.pos, 2.4))
    c = n.mix(n.math("MULTIPLY", dots, 0.8), c, rgb(255, 250, 236))
    return c, 0.42, 0.0, n.math("ADD", n.math("MULTIPLY", ring, 0.4), n.math("ADD", f, dots)), 0.07


def nacre(n):
    """Перламутр: розовые, мятные и золотистые переливы дугами, тонкие лучи рёбер. lp.x — к краю, lp.y — вдоль."""
    t, u = n.axis(n.lp, 0), n.axis(n.lp, 1)
    f = n.noise(n.pos, 0.55, 5, 0.6, 0.8)
    wave = n.math("ADD", n.math("MULTIPLY", t, 3.2), n.math("MULTIPLY", f, 2.6))
    c = n.mix(n.step(0.0, 1.0, n.math("SINE", n.math("MULTIPLY", wave, 3.0))), rgb(255, 232, 238), rgb(255, 160, 214))
    c = n.mix(n.math("MULTIPLY", n.step(0.35, 1.0, n.math("SINE", n.math("ADD", n.math("MULTIPLY", wave, 4.0), 2.0))), 0.8), c, rgb(140, 244, 232))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 1.0, n.math("SINE", n.math("ADD", n.math("MULTIPLY", wave, 5.0), 4.2))), 0.7), c, rgb(255, 230, 150))
    rays = n.math("SINE", n.math("MULTIPLY", u, 25.0))
    c = n.mix(n.math("MULTIPLY", n.step(0.7, 1.0, rays), 0.35), c, rgb(190, 130, 240))
    c = n.mix(n.math("MULTIPLY", n.step(0.7, 1.0, t), 0.75), c, rgb(120, 90, 240))
    rings = n.step(0.8, 1.0, n.math("SINE", n.math("MULTIPLY", t, 70.0)))
    return c, 0.12, 0.0, n.math("ADD", n.math("MULTIPLY", rays, 0.5), rings), 0.03


def mantle(n):
    """Мантия: электрический узор — бирюзовые змейки и точки по синему бархату."""
    f = n.noise(n.pos, 1.7, 4, 0.6, 1.2)
    c = n.mix(n.step(0.3, 0.7, n.noise(n.pos, 0.9, 3)), rgb(40, 24, 150), rgb(20, 110, 220))
    snake = n.math("ABSOLUTE", n.math("SINE", n.math("MULTIPLY", f, 34.0)))
    c = n.mix(n.step(0.35, 0.05, snake), c, rgb(70, 255, 226))
    dots = n.step(0.24, 0.14, n.voronoi(n.pos, 3.6))
    c = n.mix(dots, c, rgb(230, 255, 160))
    return c, 0.2, 0.0, n.math("ADD", n.step(0.5, 0.0, snake), dots), 0.05


def frills(m, center, r0, r1, h0, h1, waves, amp, mat, a0=0.0, a1=TAU, rows=7, dense=8, curl=0.0, tilt=0.0, low=1.0):
    """Оборка: кольцо, что поднимается наружу и волнится к краю. low — доля высоты спереди (+Z)."""
    c = Vector(center)
    cols = int(waves * dense * (a1 - a0) / TAU) + 1
    whole = abs(a1 - a0 - TAU) < 1e-4
    off = m.rng.uniform(0, 6)
    verts, local, faces, edge = [], [], [], []
    for i in range(rows):
        t = i / (rows - 1)
        for j in range(cols):
            a = a0 + (a1 - a0) * j / (cols - 1)
            wave = math.cos(a * waves + off) + 0.35 * math.cos(a * waves * 2.0 + off * 2)
            dip = 1 - (1 - low) * max(0.0, math.sin(a)) ** 0.7
            rad = r0 + (r1 - r0) * (t ** (1 + tilt)) + amp * 0.55 * wave * t * t + curl * max(0, t - 0.7) ** 2 * 8
            y = h0 + (h1 - h0) * dip * math.sin(t * math.pi / 2) ** 0.85 + amp * 0.5 * math.sin(a * waves + off) * t * t * dip - curl * max(0, t - 0.75) ** 2 * 10 * dip
            p = c + Vector((math.cos(a) * rad, y, math.sin(a) * rad * 0.94))
            verts.append(p)
            local.append((t, math.sin(a * waves + off), 0))
            if i == rows - 1:
                edge.append(p)
    for i in range(rows - 1):
        for j in range(cols - 1):
            faces.append((i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j))
    m.add(verts, faces, mat, local, 0.0)
    m.two_sided.add(mat)
    return edge[:-1] if whole else edge


def big_petal(m, base, out, long, wide, mat, lift=0.6, curl=0.4, rows=9, cols=7):
    base, out = Vector(base), Vector(out).normalized()
    side = out.cross(UP).normalized()
    verts, local, faces = [], [], []
    for i in range(rows):
        t = i / (rows - 1)
        c = base + out * long * (t * 0.85 + 0.1 * t * t) + UP * long * (lift * math.sin(t * math.pi * 0.55) - curl * max(0, t - 0.6) ** 2 * 3)
        w = wide * (math.sin((0.13 + t * 0.85) * math.pi) ** 0.62) * (1 if t < 0.98 else 0.15)
        for j in range(cols):
            x = j / (cols - 1) * 2 - 1
            verts.append(c + side * x * w + (UP - out * 0.5).normalized() * (x * x * wide * 0.42 + 0.05 * math.sin(t * 9 + x * 4)))
            local.append((t, x, 0))
    for i in range(rows - 1):
        for j in range(cols - 1):
            faces.append((i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j))
    m.add(verts, faces, mat, local, 0.0)
    m.two_sided.add(mat)


def floor(m, tris=5200):
    """Скала из общего листа и песчаная подушка с ямкой."""
    mound(m, "stone")
    m.rocky(tris, 0.3, 0.5, 0.22, 0.42, seed=2.0)
    bed(m, 10.4, 1.1, "stone", 1.22)
    m.settle("Sand")
    m.sight()


def pearls(m, pts, r, mat="pearl"):
    for k, p in enumerate(pts):
        m.blob(p, (r * m.rng.uniform(0.85, 1.15),) * 3, mat, 2)


def scatter(m, count, r0, r1, make, front=True, gap=0.0):
    """Мелочь по песку вокруг яйца."""
    r = m.rng
    for k in range(count):
        a = r.uniform(0.05, math.pi - 0.05) if front and k % 3 else r.uniform(0, TAU)
        q = r.uniform(r0, r1)
        p = ground(m, math.cos(a) * q * 1.12, math.sin(a) * q * 0.86, 0.03)
        make(k, p, a)


def pebbles(m, count=26, r0=5.0, r1=9.6):
    def one(k, p, a):
        q = m.rng.uniform(0.16, 0.42)
        if k % 5 == 0:
            m.scallop(Matrix.Translation(p + UP * 0.05) @ Matrix.Rotation(a * 3, 4, "Y") @ Matrix.Rotation(-0.25, 4, "X"), q * 2.0, ("shell_pink", "shell_orange", "shell_blue", "shell_violet")[k // 5 % 4], "shell_inner", 7, 0.36, 0.08, 1.95, 5, 0.07, 2)
        else:
            m.boulder(p, (q * 1.3, q * 0.8, q), "pebble", 2, 5, 0.16)
    scatter(m, count, r0, r1, one)


# --- Пирс ------------------------------------------------------------------------------------------


def turret(m, x, z, w, h, mat="wet_sand_castle", roof=True, flag="flag_red", window=True):
    """Башня замка: зубцы или острая крыша, окно, флажок из палочки."""
    r = m.rng
    m.lathe((x, -0.4, z), [(w * 1.16, 0), (w * 1.05, 0.5), (w, 1.0), (w * 0.95, h - 0.7), (w * 1.12, h - 0.45), (w * 1.16, h), (w * 0.9, h + 0.02)], mat, 20)
    if roof:
        m.lathe((x, h - 0.42, z), [(w * 1.22, 0), (w * 0.8, w * 0.75), (w * 0.42, w * 1.6), (w * 0.08, w * 2.5)], mat, 18)
        for k in range(10):  # черепица из ракушек
            a = k / 10 * TAU
            m.scallop(Matrix.Translation((x + math.cos(a) * w * 1.1, h - 0.28, z + math.sin(a) * w * 1.1)) @ Matrix.Rotation(-a + math.pi / 2, 4, "Y") @ Matrix.Rotation(0.75, 4, "X"), w * 0.5, ("shell_pink", "shell_orange")[k % 2], "shell_inner", 5, 0.3, 0.08, 1.8, 4, 0.07, 2)
        top = h - 0.42 + w * 2.4
    else:
        for k in range(8):
            a = k / 8 * TAU + 0.2
            m.box((x + math.cos(a) * w * 1.02, h + 0.0, z + math.sin(a) * w * 1.02), (w * 0.36, 0.75, w * 0.42), mat, Matrix.Rotation(-a + math.pi / 2, 3, "Y"), chamfer=0.07)
        top = h - 0.2
    if window:
        for y in (h * 0.42, h * 0.70) if h > 5 else (h * 0.55,):
            m.blob((x, y, z + w * 0.95), (w * 0.24, w * 0.40, 0.14), "cavity", 2)
            m.tube([(x + math.cos(t) * w * 0.29, y + math.sin(t) * w * 0.45, z + w * 0.99) for t in [k / 14 * TAU for k in range(14)]], 0.075, mat, 6, closed=True)
            with m.glow():
                m.blob((x, y - w * 0.12, z + w * 0.99), (w * 0.12, w * 0.15, 0.08), "glow", 2)
    if flag:
        m.tube([(x, top - 0.3, z), (x + 0.05, top + 2.0, z)], 0.075, "n_drift", 6)
        s = 1 if x < 0 else -1
        m.sheet([[(x + 0.05 + s * 1.35 * u, top + 1.95 - v * (0.95 - 0.55 * u) - 0.1 * u, z + 0.16 * math.sin(u * 5)) for v in (0, 0.5, 1)] for u in [k / 6 for k in range(7)]], flag)


@model(NEST_VIEW, 401, "pier", 2048)
def dive_nest_pier_1(m, r):
    """Песочный замок: яйцо во дворе, сзади башни с флажками, сбоку ведёрко и лопатка."""
    floor(m)
    sand = "wet_sand_castle"
    turret(m, -6.6, -4.4, 1.75, 7.4, flag="flag_red")
    turret(m, 6.6, -4.6, 1.75, 6.6, flag="flag_blue")
    turret(m, 0.2, -7.0, 2.1, 9.6, flag="flag_yellow")
    turret(m, -9.4, 0.2, 1.15, 4.0, roof=False, flag=None)
    turret(m, 9.2, -0.4, 1.15, 4.4, roof=False, flag=None)
    turret(m, -5.6, 5.4, 0.95, 1.9, roof=False, flag=None, window=False)
    turret(m, 5.4, 5.6, 0.95, 1.7, roof=False, flag=None, window=False)
    # Стены между башнями с зубцами.
    for a, b, h in (((-6.6, -4.4), (0.2, -7.0), 4.4), ((0.2, -7.0), (6.6, -4.6), 4.2), ((-6.6, -4.4), (-9.4, 0.2), 2.8), ((6.6, -4.6), (9.2, -0.4), 2.8), ((-9.4, 0.2), (-5.6, 5.4), 1.1), ((9.2, -0.4), (5.4, 5.6), 1.1)):
        a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1]))
        d = b - a
        turn = Matrix.Rotation(math.atan2(-d.z, d.x), 3, "Y")
        m.box(a.lerp(b, 0.5) + UP * (h / 2 - 0.4), (d.length, h + 0.6, 1.1), sand, turn, chamfer=0.12, warp=0.06)
        n = max(2, int(d.length / 1.25))
        for k in range(n):
            m.box(a.lerp(b, (k + 0.5) / n) + UP * (h + 0.12), (0.62, 0.62, 1.15), sand, turn, chamfer=0.1)
    # Ворота с аркой из ракушек.
    m.blob((0.2, 1.35, -4.9), (1.15, 1.85, 0.4), "cavity", 3)
    for k in range(11):
        t = math.pi * (k / 10)
        m.scallop(Matrix.Translation((0.2 + math.cos(t) * 1.45, 1.6 + math.sin(t) * 1.6, -4.68)) @ Matrix.Rotation(1.35, 4, "X"), 0.44, ("shell_violet", "shell_pink", "shell_blue")[k % 3], "shell_inner", 7, 0.34, 0.08, 1.95, 5, 0.07, 2)
    pearls(m, [(0.2 + math.cos(math.pi * k / 16) * 1.95, 1.6 + math.sin(math.pi * k / 16) * 2.15, -4.7) for k in range(17)], 0.15)
    m.star((0.2, 5.4, -4.95), 0.72, "star_orange", Matrix.Rotation(1.5, 3, "X"), tris=320)
    # Ведёрко, лопатка, вертушка, формочки.
    m.at = Matrix.Translation((8.2, 0.15, 4.2)) @ Matrix.Rotation(-0.24, 4, "Z")
    m.lathe((0, 0, 0), [(0.95, 0), (1.0, 0.1), (1.35, 2.1), (1.46, 2.15), (1.46, 2.32), (1.3, 2.32), (1.18, 1.7), (0.4, 1.62)], "plastic_red", 26)
    m.tube([(math.cos(k / 22 * TAU) * 1.24, 1.25, math.sin(k / 22 * TAU) * 1.24) for k in range(22)], 0.10, "plastic_yellow", 6, closed=True)
    m.tube([(math.cos(math.pi * k / 10) * 1.42, 2.2 + math.sin(math.pi * k / 10) * 1.5, 0.3) for k in range(11)], 0.09, "plastic_yellow", 7)
    m.boulder((0, 1.75, 0), (1.15, 0.55, 1.15), sand, 3, 0, 0.1, 0.0)
    m.star((0, 1.2, 1.3), 0.5, "plastic_yellow", Matrix.Rotation(1.45, 3, "X"), tris=260)
    m.at = Matrix.Translation((-8.0, 0.0, 4.4)) @ Matrix.Rotation(0.35, 4, "Z") @ Matrix.Rotation(-0.3, 4, "X")
    m.tube([(0, 1.1, 0), (0, 3.2, 0)], 0.17, "plastic_blue", 9)
    m.tube([(-0.55, 3.3, 0), (0.55, 3.3, 0)], 0.17, "plastic_blue", 9)
    m.sheet([[(x * (0.72 - 0.25 * abs(y - 0.4)), 1.35 - y * 1.7, 0.14 - 0.3 * (1 - x * x) * (0.4 + y)) for x in (-1, -0.5, 0, 0.5, 1)] for y in (0, 0.25, 0.5, 0.75, 1.0)], "plastic_blue")
    m.at = None
    c = Vector((11.2, 4.0, -2.4))
    m.tube([(11.4, -0.8, -2.6), c], 0.11, "plastic_white", 8)
    for k in range(8):  # вертушка
        a = k / 8 * TAU
        d, e = Vector((math.cos(a), math.sin(a), 0)), Vector((math.cos(a + 0.62), math.sin(a + 0.62), 0))
        m.sheet([[c, c + d * 0.7 + Vector((0, 0, 0.32)), c + d * 1.5 + Vector((0, 0, 0.12))], [c, c + e * 0.55 + Vector((0, 0, 0.06)), c + e * 1.15]], ("flag_red", "flag_yellow", "flag_blue", "sail")[k % 4])
    m.blob(c + Vector((0, 0, 0.22)), (0.2, 0.2, 0.14), "gold_rich", 2)
    for k, (x, z) in enumerate(((-3.4, 7.2), (-1.2, 8.0), (3.2, 7.4))):  # куличики
        p = ground(m, x, z, 0.1)
        m.lathe(p, [(0.75, 0), (0.62, 0.62), (0.4, 0.7)], sand, 14)
        if k == 1:
            m.scallop(Matrix.Translation(p + UP * 0.72) @ Matrix.Rotation(-0.3, 4, "X"), 0.5, "shell_blue", "shell_inner", 7, 0.36, 0.08, 1.95, 5, 0.07, 2)
        else:
            m.bloom(p + UP * 0.62, UP, 0.5, ("sun", "", "sky")[k], 7)
    for k, look in enumerate(("rose", "violet", "poppy", "mint", "peach", "indigo")):
        x, z = ((-11.6, 2.4), (-10.4, 3.6), (11.8, 1.8), (12.0, -5.2), (-12.2, -3.6), (-3.2, -9.2))[k]
        m.posy(ground(m, x, z), UP, 1.0, [look, ("sun", "sky", "cream")[k % 3]], 4)
    pebbles(m)


@model(NEST_VIEW, 402, "pier", 2048)
def dive_nest_pier(m, r):
    """Гигантский цветок: яйцо в серединке, вокруг жемчуг, светящиеся тычинки и клумба десяти раскрасок."""
    floor(m)
    for k, a, d, p, front in around(9, 3.7, 3.5, 0.26):  # внешний ряд лежит, как блюдце
        big_petal(m, p - UP * 0.35, d, 5.6 if not front else 4.4, 2.0, "lotus_out", 0.5 if not front else 0.16, 0.5)
    for k, a, d, p, front in around(9, 3.35, 3.2, 0.61):
        big_petal(m, p - UP * 0.15, d, 4.8 if not front else 2.6, 1.65, "lotus_out", 0.98 if not front else 0.32, 0.35)
    for k, a, d, p, front in around(8, 3.0, 2.9, 0.4):
        if not front:
            big_petal(m, p, d, 4.6, 1.45, "lotus_in", 1.3, 0.2)
        else:
            big_petal(m, p, d, 1.7, 1.1, "lotus_in", 0.4, 0.2)
    for k, a, d, p, front in around(34, 3.0, 2.85):  # тычинки
        h = (0.75 if front else 1.9) * r.uniform(0.8, 1.2)
        tip = p + d * 0.42 * h + UP * h
        m.tube([p - UP * 0.2, p + d * 0.1 * h + UP * h * 0.6, tip], [0.075, 0.055, 0.045], "p_yellow", 5)
        with m.glow():
            m.blob(tip, (0.14, 0.19, 0.14), "glow", 1)
    pearls(m, [Vector((math.cos(k / 20 * TAU) * 3.35, 0.12, math.sin(k / 20 * TAU) * 3.2)) for k in range(20)], 0.36)
    for k, (x, z, w) in enumerate(((-9.6, -2.6, 3.0), (9.8, -2.2, 3.2), (-8.6, 4.4, 2.3), (8.9, 4.2, 2.2), (0.6, -8.6, 3.0))):  # листья-блюдца
        p = ground(m, x, z, -0.25)
        m.tube([p - UP * 1.2, p + UP * 0.1], 0.16, "weed", 7)
        frills(m, p, 0.1, w, 0.0, 0.42, 5, 0.16, "leaf_pad", 0.25 + k, 0.25 + k + TAU * 0.93, 6, 9)
        q = Vector((x + 0.3, p.y + 0.42, z + 0.2))
        m.blob(q, (0.42,) * 3, "pearl", 3)
    looks = list(BLOOMS)
    for k in range(20):
        a = k * 2.39996
        q = 8.6 + 3.4 * ((k * 7) % 5) / 5
        x, z = math.cos(a) * q * 1.08, math.sin(a) * q * 0.72
        if z > 6.6:
            z = 6.4
        p = ground(m, x, z)
        high = 0.6 if z > 2 else r.uniform(1.6, 3.8)
        m.bloom(p, UP, r.uniform(0.85, 1.35), looks[k % 10], r.choice((7, 8, 9)), 2, r.uniform(0.35, 0.8), high)
    for k, (x, z) in enumerate(((-12, -4.5), (12.2, -4.8), (-5.6, -8.2), (6.0, -8.6), (-13, 0.6), (13, 0.8))):
        m.tuft(ground(m, x, z, 0.3), "weed" if k % 3 else "weed_red", 8, r.uniform(4.0, 7.0), 0.55, 1.6)
    # Улитка и звезда у края.
    m.spiral(ground(m, 4.6, 7.4, 0.0) + UP * 0.1, 0.85, "shell_orange", Matrix.Rotation(1.3, 3, "Z"))
    m.star(ground(m, -4.6, 7.2, 0.05), 1.05, "star_violet", tris=360)
    pebbles(m, 20)


@model(NEST_VIEW, 403, "pier", 2048)
def dive_nest_pier_3(m, r):
    """Золотой сундук: крышка откинута, яйцо лежит на монетах, через край сыплются клад и жемчуг."""
    floor(m)
    W, D, H = 6.0, 4.5, 3.0  # половина ширины, половина глубины, высота стенок
    back, front = -D, D
    # Короб: чеканные панели в рамах, спереди борт низкий, чтобы яйцо было видно.
    for x in (-W, W):
        m.box((x, H / 2 - 0.5, 0), (0.5, H + 0.6, 2 * D), "gold_carved", chamfer=0.1)
    m.box((0, H / 2 - 0.5, back), (2 * W, H + 0.6, 0.5), "gold_carved", chamfer=0.1)
    m.box((0, 0.1, front), (2 * W, 1.5, 0.5), "gold_carved", chamfer=0.1)
    for x in (-W, W):
        for z in (back, front):
            top = H if z < 0 else 0.95
            m.tube([(x, -0.9, z), (x, top + 0.1, z)], 0.46, "gold_rich", 14)
            m.blob((x, top + 0.42, z), (0.55, 0.55, 0.55), "gold_rich", 3)
            m.blob((x, top + 0.9, z), (0.22, 0.26, 0.22), ("ruby", "gem_blue")[int(x > 0)], 2)
        m.tube([(x, H, back), (x, H * 0.92, back * 0.3), (x, 1.5, front * 0.6), (x, 0.95, front)], 0.26, "gold_rich", 9)
    for z, y in ((back, H), (front, 0.88)):
        m.tube([(-W, y, z), (W, y, z)], 0.24, "gold_rich", 9)
    m.tube([(-W, -0.5, front + 0.12), (W, -0.5, front + 0.12)], 0.2, "gold_rich", 9)
    for k in range(9):  # самоцветы в оправе по переднему борту
        x = (k - 4) * 1.32
        c = Vector((x, 0.18, front + 0.3))
        big = 0.42 if k % 2 == 0 else 0.28
        m.tube([c + Vector((math.cos(t) * big, math.sin(t) * big, 0)) for t in [j / 14 * TAU for j in range(14)]], 0.075, "gold_rich", 6, closed=True)
        m.blob(c, (big * 0.86, big * 0.86, 0.22), ("ruby", "gem_blue", "gem_green", "violet_gem")[k % 4], 2)
    # Замок-личико.
    c = Vector((0, 0.1, front + 0.42))
    m.box(c + UP * 0.35, (1.5, 1.5, 0.3), "gold_rich", chamfer=0.16)
    m.blob(c + Vector((0, 0.5, 0.14)), (0.24, 0.24, 0.1), "cavity", 2)
    m.box(c + Vector((0, 0.12, 0.14)), (0.18, 0.55, 0.1), "cavity", chamfer=0.02)
    # Крышка: свод из панелей, изнутри бархат.
    q = Matrix.Translation((0, H + 0.1, back - 0.1)) @ Matrix.Rotation(-1.32, 4, "X")
    arcs = [(2 * D * (0.5 - 0.5 * math.cos(math.pi * k / 12)), 2.6 * math.sin(math.pi * k / 12)) for k in range(13)]
    for grow, mat in ((1.0, "gold_carved"), (0.93, "velvet")):
        m.sheet([[q @ Vector((x * grow, y * grow, D + (z - D) * grow)) for z, y in arcs] for x in [W * (j / 6 - 1) for j in range(13)]], mat)
    for x in (-W, -W * 0.36, W * 0.36, W):
        m.tube([q @ Vector((x, y * 1.03, D + (z - D) * 1.02)) for z, y in arcs], 0.27, "gold_rich", 9)
        for z, y in arcs[1:-1:2]:
            m.bolt(q @ Vector((x, y * 1.03 + 0.24, D + (z - D) * 1.05)), q.to_3x3() @ Vector((0, 1, 0)), 0.17, "gold_rich")
    for z in (0.0, 2 * D):
        m.tube([q @ Vector((-W, 0, z)), q @ Vector((W, 0, z))], 0.27, "gold_rich", 9)
    for x in (-W, W):
        m.add([q @ Vector((x, y * 0.98, z)) for z, y in arcs], [tuple(range(len(arcs)))], "gold_carved", [(0, 0, 0)] * len(arcs))
    m.two_sided.add("gold_carved")
    # Солнце на бархате: сияет над яйцом.
    s = q @ Vector((0, 2.42, D))
    nrm = (q.to_3x3() @ Vector((0, -1, 0))).normalized()
    ax = Vector((1, 0, 0))
    ay = nrm.cross(ax).normalized()
    for k in range(16):
        a = k / 16 * TAU
        d = ax * math.cos(a) + ay * math.sin(a)
        long = 1.95 if k % 2 == 0 else 1.45
        w = ax * math.cos(a + 0.16) + ay * math.sin(a + 0.16)
        v = ax * math.cos(a - 0.16) + ay * math.sin(a - 0.16)
        m.add([s + w * 0.95 + nrm * 0.08, s + v * 0.95 + nrm * 0.08, s + d * long + nrm * 0.1, s + d * 1.1 + nrm * 0.26], [(0, 1, 3), (1, 2, 3), (2, 0, 3)], "gold_rich", [(0, 0, 0)] * 4)
    m.two_sided.add("gold_rich")
    m.blob(s + nrm * 0.1, (1.05, 1.05, 0.5), "gold_rich", 3)
    # Цепи крышки.
    for x in (-W + 0.5, W - 0.5):
        a, b = Vector((x, H * 0.95, -0.6)), q @ Vector((x * 0.96, 0.3, 2 * D * 0.72))
        n = 13
        for k in range(n):
            t = (k + 0.5) / n
            p = a.lerp(b, t) - UP * math.sin(t * math.pi) * 0.9
            d = (b - a).normalized()
            e = d.cross(Vector((0, 0, 1)) if k % 2 else Vector((1, 0, 0))).normalized()
            m.tube([p + d * math.cos(j / 7 * TAU) * 0.36 + e * math.sin(j / 7 * TAU) * 0.2 for j in range(7)], 0.08, "gold_rich", 4, closed=True)
    # Клад: внутри вокруг яйца и снаружи россыпью.
    for x, z, rad, h, n in ((-4.2, -2.2, 1.9, 1.7, 14), (4.2, -2.2, 1.9, 1.6, 14), (0, -3.4, 2.4, 1.2, 8), (-4.4, 1.6, 1.6, 0.95, 11), (4.4, 1.6, 1.6, 1.0, 11)):
        coins(m, (x, 0.0, z), rad, h, n)
    for x, z, rad, h, n in ((-3.0, 6.4, 2.0, 0.75, 16), (3.6, 6.2, 1.7, 0.6, 13), (8.4, 2.6, 1.6, 0.9, 9), (-8.6, 1.4, 1.7, 0.9, 9)):
        coins(m, ground(m, x, z, 0.1), rad, h, n)
    for k, (x, y, z) in enumerate(((-3.6, 1.9, -1.6), (4.6, 1.8, -1.9), (3.4, 1.3, 1.2), (-4.9, 1.2, 1.9), (-2.2, 0.75, 6.5), (3.4, 0.65, 6.6), (8.2, 0.95, 3.0), (-8.8, 0.95, 1.8), (-5.0, 2.0, -3.0), (5.2, 1.7, -3.2))):
        m.gem((x, y, z), 0.52, ("ruby", "gem_blue", "gem_green", "violet_gem")[k % 4])
    # Кубок, корона, нитка жемчуга через борт.
    m.lathe((-7.8, -0.2, 5.0), [(0.8, 0), (0.75, 0.14), (0.2, 0.4), (0.16, 1.0), (0.34, 1.2), (0.85, 1.6), (0.98, 2.4), (0.9, 2.4), (0.7, 1.7), (0.1, 1.5)], "gold_rich", 22)
    for k in range(6):
        a = k / 6 * TAU
        m.blob((-7.8 + math.cos(a) * 0.95, 1.8, 5.0 + math.sin(a) * 0.95), (0.13,) * 3, ("ruby", "gem_blue")[k % 2], 1)
    m.at = Matrix.Translation((8.6, 1.15, 2.2)) @ Matrix.Rotation(-0.3, 4, "Z") @ Matrix.Rotation(0.2, 4, "X")
    m.lathe((0, 0, 0), [(1.0, 0), (1.06, 0.1), (1.0, 0.45), (0.95, 0.45), (0.95, 0.1)], "gold_rich", 26)
    m.blob((0, 0.2, 0), (0.92, 0.55, 0.92), "velvet", 3)
    for k in range(8):
        a = k / 8 * TAU
        d = Vector((math.cos(a), 0, math.sin(a)))
        m.tube([d * 1.0 + UP * 0.35, d * 1.1 + UP * 1.0], [0.22, 0.05], "gold_rich", 6)
        m.blob(d * 1.12 + UP * 1.1, (0.13,) * 3, "pearl", 2)
        m.blob(d * 1.06 + UP * 0.24, (0.12, 0.12, 0.12), ("ruby", "gem_green")[k % 2], 1)
    m.at = None
    chain_ = [Vector(p) for p in ((2.0, 1.1, 3.2), (2.6, 1.5, 4.2), (2.9, 1.15, 5.0), (2.7, 0.3, 5.5), (1.9, 0.05, 6.4), (0.6, 0.0, 6.9), (-0.7, 0.02, 7.3))]
    pts = []
    for a, b in zip(chain_, chain_[1:]):
        n = max(1, int((b - a).length / 0.36))
        pts += [a.lerp(b, k / n) for k in range(n)]
    pearls(m, pts, 0.2)
    lantern(m, ground(m, -11.2, 2.4, -0.95), 0.95, "gold_rich")
    lantern(m, ground(m, 11.4, 1.0, -0.9), 0.9, "gold_rich")
    m.bush(ground(m, -10.8, -3.4), UP, 4.6, "r_red", 6, 1, 0.11, 5)
    m.bush(ground(m, 10.8, -4.0), UP, 4.4, "r_orange", 6, 1, 0.11, 5)
    for k, (x, z) in enumerate(((-12.4, -0.6), (12.8, -1.6), (-8.4, -7.0), (8.6, -7.2), (-12, 4.0), (11.6, 4.2))):
        m.posy(ground(m, x, z), UP, 1.0, (("sun", "poppy"), ("violet", "sun"), ("sky", "cream"), ("rose", "mint"), ("indigo", "peach"), ("poppy", "lime"))[k], 4)
        m.tuft(ground(m, x * 0.94, z - 0.8, 0.3), "weed" if k % 2 else "weed_red", 7, r.uniform(2.4, 5), 0.5, 1.4)
    pebbles(m, 18, 6.6, 10)


# --- Риф -------------------------------------------------------------------------------------------


@model(NEST_VIEW, 411, "reef", 2048)
def dive_nest_reef_1(m, r):
    """Актиния-колыбель: яйцо среди сотни щупалец со светлыми кончиками."""
    floor(m)
    m.lathe((0, -1.0, 0), [(4.2, 0), (4.7, 0.5), (4.3, 1.1), (4.5, 1.5), (3.7, 1.62), (3.2, 1.1)], "anem_foot", 34)
    for row, (rad, count, high, lean) in enumerate(((3.55, 24, 2.5, 0.30), (4.1, 28, 2.9, 0.62), (4.6, 30, 2.6, 0.98))):
        for k, a, d, p, front in around(count, rad, rad * 0.94, row * 0.11):
            h = high * r.uniform(0.82, 1.15) * (0.50 if front else 1.25)
            side = Vector((-d.z, 0, d.x)) * r.uniform(-0.35, 0.35)
            p0 = p + UP * 0.35
            p1 = p0 + (UP + d * lean * 0.6).normalized() * h * 0.45
            p2 = p1 + (UP * 0.9 + d * lean + side).normalized() * h * 0.35
            p3 = p2 + (UP * 0.5 + d * lean * 1.4 + side * 1.6).normalized() * h * 0.25
            m.tube([p0, p1, p2, p3], [0.25, 0.215, 0.19, 0.15], "anem_arm", 7, tint=0.0)
            with m.glow():
                m.blob(p3, (0.21,) * 3, "glow", 1)
    m.blob((-9.0, 0.7, -3.4), (3.4, 3.0, 3.1), "t_brain", 4, 0.05)
    m.blob((9.2, 0.3, -4.0), (2.8, 2.5, 2.7), "t_pink", 4, 0.05)
    m.blob((12.0, -0.3, 0.2), (1.8, 1.5, 1.7), "t_green", 3, 0.06)
    m.fan((-3.0, -0.4, -7.2), UP, 8.8, "r_pink", 5)
    m.fan((4.6, -0.4, -7.6), UP, 7.4, "r_yellow", 5)
    m.bush((-11.8, -0.4, 1.6), UP, 3.8, "r_yellow", 7, 2, 0.1)
    m.bush((10.2, -0.3, 3.4), UP, 3.2, "r_red", 7, 2, 0.1)
    m.pipes((0.8, -0.3, -8.4), UP, 5.8, "r_purple", 7)
    m.whorl(ground(m, -8.4, 4.4), UP, 2.6, "r_teal", 18)
    m.star(ground(m, 5.0, 7.0, 0.05), 1.3, "star_orange", tris=420)
    for k, (x, z) in enumerate(((-6.4, 6.2), (7.4, 5.4), (-12.6, -1.6), (12.4, -3.0), (-6.6, -7.4))):
        m.posy(ground(m, x, z), UP, 0.95, (("sky", "sun"), ("lime", "rose"), ("poppy", "cream"), ("violet", "mint"), ("indigo", "peach"))[k], 4)
    pebbles(m, 26, 5.6, 9.8)


@model(NEST_VIEW, 412, "reef", 2048)
def dive_nest_reef(m, r):
    """Коралловая роза: оборка за оборкой, от малиновой серединки к бирюзовому краю."""
    floor(m)
    glow_edge = []
    for k, (r0, r1, h0, h1, waves, amp, mat, low) in enumerate((
            (3.1, 4.0, 0.05, 2.7, 9, 0.30, "rose_in", 0.30),
            (3.6, 5.1, 0.0, 3.4, 10, 0.42, "rose_in", 0.26),
            (4.1, 6.3, -0.05, 3.7, 11, 0.52, "rose_mid", 0.22),
            (4.7, 7.6, -0.1, 3.4, 12, 0.60, "rose_mid", 0.18),
            (5.3, 8.9, -0.15, 2.5, 13, 0.66, "rose_out", 0.18))):
        edge = frills(m, (0, 0, 0), r0, r1, h0, h1, waves, amp, mat, k * 0.7, k * 0.7 + TAU, 7, 8, 0.16 * k, 0.1, low)
        glow_edge.append(edge)
    with m.glow():
        for edge in (glow_edge[1], glow_edge[4]):
            m.tube([p + UP * 0.04 for p in edge], 0.085, "glow", 4, closed=True)
    pearls(m, [Vector((math.cos(k / 26 * TAU) * 3.0, 0.14, math.sin(k / 26 * TAU) * 2.85)) for k in range(26)], 0.27)
    m.table((-10.6, -0.5, -3.4), 3.4, "t_table", 4.4, (0.12, 0.1), 26)
    m.table((-12.4, -0.6, 0.6), 2.5, "t_pink", 2.4, (0.1, 0.12), 22)
    m.bush((10.8, -0.4, -2.8), UP, 5.6, "r_red", 9, 2, 0.08)
    m.pipes((6.4, -0.3, -8.0), UP, 6.4, "r_purple", 7)
    m.fan((-3.6, -0.4, -8.8), UP, 8.6, "r_pink", 5)
    m.fan((12.6, -0.8, -3.6), UP, 6.4, "r_orange", 4)
    m.bush((12.4, -0.6, 2.4), UP, 3.2, "r_yellow", 7, 2, 0.1)
    m.blob((-10.4, -0.3, 4.4), (1.5, 1.2, 1.5), "t_brain", 3, 0.06)
    m.whorl(ground(m, 10.0, 4.8), UP, 2.3, "r_teal", 18)
    for k, (x, z) in enumerate(((-7.6, 6.8), (7.4, 7.0), (0.6, 8.8), (-13, -1.8), (3.2, -9.0))):
        m.posy(ground(m, x, z), UP, 0.9, (("sun", "violet"), ("cream", "poppy"), ("sky", "lime"), ("peach", "indigo"), ("mint", "rose"))[k], 4)
    m.star(ground(m, -4.0, 8.4, 0.05), 1.1, "star_violet", tris=380)
    pebbles(m, 18, 8.6, 10.2)


@model(NEST_VIEW, 413, "reef", 2048)
def dive_nest_reef_3(m, r):
    """Исполинский моллюск: рёбра створок, мантия с электрическим узором, неоновый сад вокруг."""
    floor(m)
    folds = 5
    for side, low, high in ((-1, 4.5, 6.8), (1, 4.3, 1.15)):
        rows, cols = 9, 57
        outer, inner, lo, li = [], [], [], []
        for i in range(rows):
            t = i / (rows - 1)
            for j in range(cols):
                u = j / (cols - 1)
                a = math.pi * (0.04 + 0.92 * u)
                wave = math.cos(u * TAU * folds) * (0.25 + 0.75 * t)
                scute = 0.16 * max(0, math.sin(t * 26)) * max(0, wave)
                rad = low + 2.1 * math.sin(t * 1.85) + 0.6 * wave + scute
                y = -0.7 + high * t * (0.5 + 0.5 * math.sin(a)) + 0.55 * wave * t * (0.45 if side > 0 else 1)
                p = Vector((math.cos(a) * rad * 1.08, y, side * math.sin(a) * rad))
                outer.append(p)
                inner.append(Vector((p.x * 0.93, p.y - 0.02, p.z * 0.93)))
                lo.append((t, u * 10, 0))
                li.append((t, u * 10, 1))
        n = len(outer)
        faces = [(i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j) for i in range(rows - 1) for j in range(cols - 1)]
        m.add(outer, faces, "clam_rich", lo, 0.0)
        m.add(inner, [f[::-1] for f in faces], "nacre_rich", li, 0.0)
        m.two_sided |= {"clam_rich", "nacre_rich"}
        rim = [(outer[n - cols + j] + inner[n - cols + j]) / 2 for j in range(cols)]
        # Мантия: пухлая волна по краю, внутри створки.
        m.tube([p * 0.95 - UP * 0.25 for p in rim], [0.62 if side < 0 else 0.42] * cols, "mantle_rich", 9)
        with m.glow():
            m.tube([p + UP * 0.07 for p in rim], 0.15 if side < 0 else 0.11, "glow", 5)
            for j in range(2, cols - 2, 3):
                p = rim[j] * 0.93 + UP * (0.22 if side < 0 else 0.1)
                m.blob(p, (0.13,) * 3, "glow", 1)
    pearls(m, [Vector((math.cos(k / 22 * TAU) * 3.35, 0.1, math.sin(k / 22 * TAU) * 3.1)) for k in range(22)], 0.34)
    for x, z, h in ((-10.4, -3.4, 8.6), (10.6, -3.0, 7.8), (-12.6, 1.6, 4.4), (12.6, 1.8, 4.2), (0.5, -8.8, 9.2)):
        for k in range(8):
            a = k * 2.4 + x
            d = (UP * 1.5 + Vector((math.cos(a), 0, math.sin(a) * 0.8)) * (0.16 + 0.15 * k)).normalized()
            q = h * r.uniform(0.6, 1.0)
            b = Vector((x, -0.8, z))
            bend_ = Vector((math.cos(a + 1.3), 0.2, math.sin(a + 1.3))) * h * 0.05
            m.tube([b, b + d * q * 0.35 + bend_, b + d * q * 0.7, b + d * q + bend_], [h * 0.07, h * 0.058, h * 0.048, h * 0.036], "r_purple", 8, tip=(0, 0.8))
            with m.glow():
                m.blob(b + d * q + bend_, (h * 0.05,) * 3, "glow", 2)
                for j in (0.45, 0.7):
                    m.blob(b + d * q * j + bend_ * 0.6 + Vector((math.cos(a), 0, math.sin(a))) * h * 0.05, (h * 0.018,) * 3, "glow", 1)
    m.whorl(ground(m, -8.6, 5.4), UP, 2.7, "r_pink", 22, True)
    m.whorl(ground(m, 8.8, 5.2), UP, 2.5, "r_teal", 20, True)
    m.fan((-5.8, -0.4, -7.6), UP, 7.6, "r_pink", 5)
    m.fan((6.4, -0.4, -7.8), UP, 7.0, "r_purple", 5)
    m.table((13.4, -0.8, -5.0), 2.8, "t_pink", 3.6, (0.05, 0.1), 22)
    for k, (x, z) in enumerate(((-5.4, 7.6), (5.0, 7.8), (-13, -3.8), (13, -1.2))):
        m.posy(ground(m, x, z), UP, 0.9, (("indigo", "violet"), ("sky", "rose"), ("mint", "sun"), ("violet", "lime"))[k], 4)
    pebbles(m, 20, 7.6, 10)


if __name__ == "__main__":
    main()
