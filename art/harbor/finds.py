"""Находки на уступах первых двух биомов (client/DiveScene): то, что люди уронили в море.

Запуск: blender -b --factory-startup -P art/harbor/finds.py -- [find_phone …]
Низ y = 0, лицо в +Z, рост 4–6 студов. Светящееся — сетка Glow. Телефон дрожит и пускает пузыри из
динамиков, из дырки рюкзака выглядывает find_crab: это двигает client/DiveFinds.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reefkit import *  # noqa: F401,F403
from reefkit import GLOW, MATERIALS, TAU, UP, Matrix, Vector, flat, main, math, model, rgb

VIEW = (0.35, 0.3, 1.2)
GLOW.update({"find_phone": (90, 255, 150), "find_camera": (255, 250, 220), "find_robot": (110, 240, 255), "find_submarine": (255, 224, 120)})


def glossy(color, rough=0.25, dirt=0.12):
    return lambda n: flat(n, rgb(*color), rough, 0, dirt)


def screen(n):
    """Экран: закат над морем, волны, трещина. lp.y — высота, lp.x — ширина."""
    x, y = n.axis(n.pos, 0), n.axis(n.pos, 2)
    c = n.mix(n.step(0.8, 3.2, y), rgb(24, 60, 170), rgb(250, 110, 150))
    c = n.mix(n.step(3.0, 5.6, y), c, rgb(255, 206, 110))
    wave = n.math("SINE", n.math("ADD", n.math("MULTIPLY", y, 9.0), n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", x, 5.0)), 1.2)))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.9, wave), n.step(2.6, 1.8, y)), c, rgb(110, 214, 255))
    crack = n.step(0.035, 0.012, n.voronoi(n.scale(n.pos, (1, 1, 0.8)), 1.1, "DISTANCE_TO_EDGE"))
    zone = n.step(3.8, 4.8, n.math("ADD", y, n.math("MULTIPLY", x, 0.8)))
    c = n.mix(n.math("MULTIPLY", crack, zone), c, rgb(236, 246, 255))
    return c, 0.12, 0.0, n.math("SUBTRACT", 1.0, n.math("MULTIPLY", crack, zone)), 0.01


def porcelain(n):
    """Чайник: белый фарфор, синие волны и цветочки."""
    y = n.height()
    a = n.math("SINE", n.math("MULTIPLY", n.axis(n.pos, 0), 4.2))
    c = n.mix(n.noise(n.pos, 1.2, 3), rgb(232, 238, 246), rgb(255, 252, 246))
    band = n.step(0.10, 0.05, n.math("ABSOLUTE", n.math("SUBTRACT", y, n.math("ADD", 1.7, n.math("MULTIPLY", a, 0.22)))))
    c = n.mix(band, c, rgb(36, 92, 196))
    dots = n.math("MULTIPLY", n.step(0.26, 0.2, n.voronoi(n.pos, 2.6)), n.step(1.9, 2.1, y))
    c = n.mix(dots, c, n.mix(n.step(0.45, 0.55, n.noise(n.pos, 1.4, 2)), rgb(230, 70, 110), rgb(60, 130, 220)))
    crack = n.step(0.012, 0.004, n.voronoi(n.pos, 1.0, "DISTANCE_TO_EDGE"))
    c = n.mix(n.math("MULTIPLY", crack, 0.7), c, rgb(120, 110, 100))
    slime = n.math("MULTIPLY", n.step(0.52, 0.66, n.noise(n.pos, 1.2, 6)), n.step(-0.2, 0.9, n.axis(n.normal, 2)))
    c = n.mix(n.math("MULTIPLY", slime, 0.8), c, rgb(104, 156, 84))
    return c, 0.14, 0.0, n.math("SUBTRACT", slime, crack), 0.02


def face_dial(n):
    c = n.mix(n.noise(n.pos, 2, 5), rgb(244, 232, 202), rgb(255, 250, 232))
    return c, 0.3, 0.0, 0.0, 0.0


MATERIALS.update({
    "screen": screen, "porcelain": porcelain, "dial": face_dial,
    "ink": glossy((30, 32, 44)), "g_green": glossy((60, 220, 110)), "g_red": glossy((240, 64, 72)), "g_white": glossy((250, 250, 250)),
    "g_yellow": glossy((255, 214, 60)), "g_blue": glossy((66, 150, 255)), "g_pink": glossy((255, 110, 180)), "g_orange": glossy((255, 146, 50)),
    "crab_shell": lambda n: harborkit.polyp(n, rgb(240, 92, 54), rgb(255, 190, 120), rgb(196, 44, 40), 7),
    "eye_white": glossy((255, 255, 255), 0.08, 0.0), "eye_black": glossy((16, 14, 22), 0.05, 0.0),
    "canvas_shoe": __import__("reefkit").weave((230, 84, 76), (150, 44, 66), 0.34, 26.0),
    "uke": lambda n: harborkit.wood(n, rgb(224, 150, 84), rgb(150, 84, 44), 0.1),
})
import harborkit  # noqa: E402


def overgrow(m, tufts=5, box=(-2, 2, -1, 1.4), low=0.4, grow=(0.8, 1.7), seeds=7, face=(-1.8, 1.8, 0.4, 4)):
    """Море берёт своё: водоросли сверху, жёлуди и пара цветков на боках."""
    r = m.rng
    m.sight()
    for k, (p, _) in enumerate(m.above(tufts, box, 0.5, low, 0.3)):
        m.tuft(p - UP * 0.06, "weed" if k % 3 else "weed_red", 6, r.uniform(*grow), 0.18, 0.5, 5)
    m.barnacles(m.front(seeds, face), 0.13)


def base(m, wide=2.6, deep=1.6):
    """Кусочек дна под вещью: песок намыло, рядом камешки."""
    r = m.rng
    m.boulder((0, -0.35, 0.1), (wide, 0.62, deep), "sandy", 3, 0, 0.14, 0.0)
    for k in range(7):
        a = k * 2.4
        q = 0.2 + r.uniform(0, 0.16)
        m.boulder((math.cos(a) * wide * 0.8, 0.02, math.sin(a) * deep * 0.8), (q * 1.2, q, q), "pebble", 2, 4, 0.16)


@model(VIEW, 301)
def find_phone(m, r):
    """Телефон звонит до сих пор: экран с трещиной, две кнопки вызова, динамики."""
    base(m, 2.7, 1.5)
    m.at = Matrix.Translation((0, 0.1, 0)) @ Matrix.Rotation(-0.13, 4, "X") @ Matrix.Rotation(0.07, 4, "Z")
    m.box((0, 2.9, 0), (3.0, 5.9, 0.42), "plastic_dark", chamfer=0.13)
    m.box((0, 2.9, 0.18), (2.72, 5.5, 0.12), "screen", chamfer=0.04)
    m.box((0, 5.42, 0.25), (0.9, 0.16, 0.06), "ink", chamfer=0.04)  # верхний динамик
    m.blob((0.75, 5.42, 0.24), (0.09, 0.09, 0.05), "lens", 2)
    for k in range(9):  # решётка нижнего динамика
        m.blob((-0.8 + k * 0.2, 0.16, 0.235), (0.06, 0.06, 0.03), "cavity", 1)
    colors = ("g_yellow", "g_blue", "g_pink", "g_orange", "g_white", "g_green")
    for k in range(8):  # значки
        x, y = -0.93 + (k % 4) * 0.62, 4.75 - (k // 4) * 0.66
        m.box((x, y, 0.26), (0.46, 0.46, 0.05), colors[k % 6], chamfer=0.02)
        m.blob((x, y, 0.285), (0.12, 0.12, 0.02), "g_white" if k % 6 != 4 else "g_red", 1)
    m.blob((0, 2.85, 0.27), (0.62, 0.62, 0.05), "g_white", 3)  # кто звонит: рыбка
    m.blob((-0.05, 2.85, 0.31), (0.36, 0.22, 0.04), "g_orange", 2)
    m.add([(0.24, 2.85, 0.33), (0.52, 3.08, 0.33), (0.52, 2.62, 0.33)], [(0, 2, 1)], "g_orange", [(0, 0, 0)] * 3)
    m.blob((-0.24, 2.9, 0.35), (0.045, 0.045, 0.02), "ink", 1)
    m.blob((-0.72, 1.2, 0.27), (0.4, 0.4, 0.06), "g_red", 3)
    m.box((-0.72, 1.2, 0.34), (0.4, 0.13, 0.04), "g_white", Matrix.Rotation(0.6, 3, "Z"), chamfer=0.03)
    with m.glow():
        m.blob((0.72, 1.2, 0.27), (0.42, 0.42, 0.07), "glow", 3)
    m.box((0.72, 1.2, 0.35), (0.42, 0.13, 0.04), "g_white", Matrix.Rotation(-0.6, 3, "Z"), chamfer=0.03)
    for y in (3.9, 3.2):
        m.box((-1.53, y, 0), (0.1, 0.5, 0.16), "plastic_dark", chamfer=0.03)
    m.star((1.35, 5.45, 0.3), 0.5, "star_orange", Matrix.Rotation(1.45, 3, "X"), tris=260)
    m.at = None
    overgrow(m, 6, (-1.6, 1.6, -0.6, 0.6), 0.2, (0.7, 1.7), 5, (-1.7, -1.1, 0.3, 5))
    m.tuft((-1.9, 0.1, 0.5), "weed", 7, 2.2, 0.2, 0.7)
    m.bloom((1.9, 0.1, 0.8), UP, 0.55, "sky", 7, 2, 0.5, 0.5)


HOLE = (0.62, 1.55)  # где дырка у рюкзака: x, y


@model(VIEW, 302)
def find_backpack(m, r):
    """Рюкзак: выцвел, оброс водорослями, в кармане дырка — там живёт крабик."""
    base(m, 3.0, 2.0)
    m.fuse("bag", [((0, 2.2, 0), (1.95, 2.35, 1.1)), ((0, 3.8, -0.1), (1.6, 1.3, 0.95)), ((0, 1.0, 0.1), (2.0, 1.1, 1.15)), ((-1.75, 1.4, 0.2), (0.6, 1.1, 0.65)), ((1.75, 1.4, 0.1), (0.6, 1.1, 0.65))], (), 0.12, 6, 1700)
    m.fuse("bag_dark", [((0, 1.55, 0.95), (1.5, 1.2, 0.62)), ((0, 1.2, 1.0), (1.45, 0.9, 0.6))], (), 0.1, 6, 900)
    m.fuse("bag_dark", [((0, 4.35, 0.35), (1.62, 0.7, 0.95)), ((0, 3.7, 0.95), (1.3, 0.75, 0.3))], (), 0.1, 5, 800)  # клапан
    # Дырка: тёмное нутро и рваный край с торчащими нитками.
    x, y = HOLE
    m.sight()
    z = m.hit((x, y, 9), (0, 0, -1))[0].z
    m.blob((x, y, z - 0.05), (0.62, 0.52, 0.16), "cavity", 3)
    rim = []
    for k in range(18):
        a = k / 18 * TAU
        q = 1 + 0.16 * math.sin(k * 2.7) + r.uniform(-0.05, 0.05)
        px, py = x + math.cos(a) * 0.62 * q, y + math.sin(a) * 0.52 * q
        got = m.hit((px, py, 9), (0, 0, -1))
        rim.append(Vector((px, py, got[0].z + 0.02)))
        if k % 2:
            m.tube([rim[-1], rim[-1] + Vector((-math.cos(a) * 0.2, -math.sin(a) * 0.18, 0.12))], [0.045, 0.012], "strap", 4)
    m.tube(rim, 0.09, "bag_dark", 6, closed=True)
    # Молния, пряжка, лямки, ручка, заплатка-значок.
    m.tube([(-1.35, 2.62, 1.2), (-0.7, 2.76, 1.42), (0, 2.8, 1.48), (0.7, 2.76, 1.42), (1.35, 2.62, 1.2)], 0.06, "brass_old", 6)
    for k in range(13):
        t = k / 12 * 2 - 1
        m.box((t * 1.25, 2.79 - 0.12 * t * t, 1.5 - 0.22 * t * t), (0.07, 0.17, 0.08), "brass_old", chamfer=0.01)
    m.box((-0.9, 2.5, 1.5), (0.13, 0.4, 0.07), "brass_old", Matrix.Rotation(0.3, 3, "Z"), chamfer=0.03)
    for s in (-1, 1):
        m.strip([(s * 0.62, 4.9, 0.7), (s * 0.66, 4.3, 1.32), (s * 0.66, 3.5, 1.36), (s * 0.68, 2.95, 1.45)], [0.34] * 4, (0, 0, 1), "strap", flat=True)
        m.box((s * 0.67, 3.35, 1.42), (0.52, 0.42, 0.12), "brass_old", chamfer=0.04)
        m.box((s * 0.67, 3.35, 1.49), (0.3, 0.2, 0.06), "strap", chamfer=0.02)
        m.tube([(s * 1.2, 4.6, -0.6), (s * 2.3, 3.6, -0.5), (s * 2.5, 2.0, -0.2), (s * 2.0, 0.5, 0.0)], [0.2, 0.24, 0.22, 0.14], "strap", 7)
    m.tube([(-0.45, 4.95, -0.1), (-0.35, 5.5, -0.1), (0.35, 5.5, -0.1), (0.45, 4.95, -0.1)], 0.12, "strap", 7)
    m.blob((-0.82, 1.35, 1.5), (0.42, 0.42, 0.1), "g_yellow", 2)
    m.blob((-0.95, 1.45, 1.6), (0.06, 0.08, 0.03), "ink", 1)
    m.blob((-0.69, 1.45, 1.6), (0.06, 0.08, 0.03), "ink", 1)
    m.tube([(-1.02, 1.24, 1.6), (-0.82, 1.15, 1.61), (-0.62, 1.24, 1.6)], 0.028, "ink", 4)
    m.star((1.2, 4.6, 0.9), 0.55, "star_violet", Matrix.Rotation(0.9, 3, "X"), tris=260)
    overgrow(m, 11, (-1.9, 1.9, -0.9, 1.1), 0.5, (0.8, 2.0), 12, (-1.9, 1.9, 0.4, 4.6))
    for x0, z0, h in ((-1.6, 0.9, 1.6), (1.55, 0.7, 2.0), (-0.3, 1.0, 1.0)):  # свисающая зелень
        m.ribbon((x0, 4.3, z0), -h, 0.24, "weed", (0, 0.3), 0.2, 6)
    m.bloom((-2.3, 0.1, 1.1), UP, 0.6, "rose", 7, 2, 0.5, 0.6)


@model(VIEW, 303, "pier", 512)
def find_crab(m, r):
    """Житель рюкзака: глаза на стебельках, клешни. Ноль — середина дырки, вылезает вперёд."""
    m.blob((0, -0.18, 0), (0.5, 0.28, 0.32), "crab_shell", 3, 0.04)
    for s in (-1, 1):
        m.tube([(s * 0.17, 0.0, 0.14), (s * 0.2, 0.2, 0.22), (s * 0.21, 0.34, 0.24)], [0.055, 0.045, 0.06], "crab_shell", 7)
        m.blob((s * 0.21, 0.44, 0.25), (0.155,) * 3, "eye_white", 3)
        m.blob((s * 0.2, 0.45, 0.35), (0.09, 0.1, 0.07), "eye_black", 2)
        m.blob((s * 0.17, 0.5, 0.41), (0.032,) * 3, "eye_white", 1)
        m.tube([(s * 0.36, -0.2, 0.15), (s * 0.56, -0.12, 0.3)], [0.08, 0.1], "crab_shell", 7)
        m.blob((s * 0.62, -0.02, 0.36), (0.17, 0.2, 0.13), "crab_shell", 3)
        m.shard((s * 0.7, 0.1, 0.38), (s * 0.12, 1, 0), 0.075, 0.26, "crab_shell", 6, 0.3)
        m.shard((s * 0.52, 0.1, 0.38), (s * -0.05, 1, 0), 0.055, 0.2, "crab_shell", 6, 0.3)
    m.tube([(-0.1, -0.14, 0.32), (0, -0.19, 0.335), (0.1, -0.14, 0.32)], 0.02, "eye_black", 4)


@model(VIEW, 304)
def find_bottle(m, r):
    """Бутылка с письмом: свиток торчит из горлышка, перевязан лентой."""
    base(m, 3.0, 1.6)
    m.at = Matrix.Translation((-1.3, 0.75, 0)) @ Matrix.Rotation(-1.12, 4, "Z")
    m.lathe((0, -1.2, 0), [(0.2, 0.1), (0.9, 0), (1.0, 0.2), (1.0, 2.3), (0.86, 2.9), (0.42, 3.4), (0.36, 4.3), (0.46, 4.36), (0.46, 4.6), (0.36, 4.64)], "glass_green", 22)
    m.box((0, 0.35, 0.94), (1.25, 1.2, 0.12), "paper", chamfer=0.03)
    m.box((0, 0.35, 1.01), (0.5, 0.5, 0.05), "g_red", Matrix.Rotation(0.78, 3, "Z"), chamfer=0.02)
    m.tube([(0, 3.0, 0), (0.05, 4.6, 0)], 0.27, "paper", 12)
    m.tube([(0.02, 3.7, 0), (0.02, 3.92, 0)], 0.31, "cloth_red", 12)
    for s in (-1, 1):
        m.strip([(0.02, 3.8, 0.3), (s * 0.3, 3.65, 0.42), (s * 0.45, 3.35, 0.4)], [0.12, 0.15, 0.12], (0, 0, 1), "cloth_red", flat=True)
    m.at = None
    m.tube([(1.9, 0.18, 1.0), (2.2, 0.3, 1.05), (2.45, 0.42, 1.1)], [0.3, 0.3, 0.26], "cork", 10)
    m.scallop(Matrix.Translation((-2.2, 0.15, 1.2)) @ Matrix.Rotation(-0.5, 4, "X"), 0.6, "shell_orange", "shell_inner")
    overgrow(m, 6, (-2, 1.6, -0.7, 0.7), 0.5, (0.5, 1.2), 8, (-2, 1.5, 0.3, 2))
    m.bloom((0.4, 0.1, 1.4), UP, 0.5, "sun", 7, 2, 0.5, 0.4)
    m.tuft((-2.6, 0.0, -0.2), "weed_red", 7, 1.9, 0.2, 0.6)


@model(VIEW, 305)
def find_helmet(m, r):
    """Медный водолазный шлем: окошки с решёткой, болты по воротнику, сверху куст."""
    base(m, 3.0, 2.2)
    m.lathe((0, 0, 0), [(2.1, 0.0), (2.2, 0.35), (1.95, 0.8), (1.5, 1.1), (1.45, 1.4), (1.6, 1.45), (1.62, 1.7), (1.5, 1.75)], "brass_old", 28)
    m.blob((0, 2.95, 0), (1.72, 1.75, 1.72), "brass_old", 4)
    for k in range(12):
        a = k / 12 * TAU
        m.bolt((math.cos(a) * 2.0, 0.62, math.sin(a) * 2.0), (math.cos(a), 0.8, math.sin(a)), 0.17, "brass_old")
    for a, big in ((0, 1.0), (1.25, 0.72), (-1.25, 0.72)):
        d = Vector((math.sin(a), 0.02, math.cos(a)))
        side = d.cross(UP).normalized()
        c = Vector((0, 2.95, 0)) + d * 1.62
        ring = [c + (side * math.cos(k / 22 * TAU) + UP * math.sin(k / 22 * TAU)) * 0.86 * big for k in range(22)]
        m.tube(ring, 0.17 * big, "brass_old", 8, closed=True)
        m.tube([c - d * 0.1, c + d * 0.06], 0.8 * big, "lens", 22)
        for q in (-0.4, 0, 0.4):
            h = math.sqrt(1 - q * q) * 0.82 * big
            m.tube([c + side * q * big - UP * h + d * 0.1, c + side * q * big + d * 0.2, c + side * q * big + UP * h + d * 0.1], 0.055 * big, "brass_old", 6)
        for k in range(8):
            m.bolt(c + (side * math.cos(k / 8 * TAU) + UP * math.sin(k / 8 * TAU)) * 0.86 * big + d * 0.13, d, 0.08 * big, "brass_old")
    m.tube([(1.2, 4.1, -0.4), (1.9, 4.9, -0.5), (2.6, 4.7, -0.5), (3.0, 3.6, -0.4), (2.9, 1.8, -0.3), (2.7, 0.2, 0.4)], [0.22, 0.2, 0.19, 0.19, 0.19, 0.19], "strap", 9)
    m.bush((-0.3, 4.6, 0), UP, 1.7, "r_red", 6, 2, 0.1)
    m.bloom((0.6, 4.5, 0.6), (0.2, 1, 0.6), 0.6, "cream", 7, 2, 0.5, 0.3)
    m.star((-1.35, 3.9, 0.95), 0.6, "star_orange", Vector((-0.6, 0.5, 0.6)).to_track_quat("Y", "X").to_matrix(), tris=280)
    overgrow(m, 5, (-1.4, 1.4, -1.2, 1.2), 2.0, (0.5, 1.1), 14, (-2, 2, 0.3, 4))


@model(VIEW, 306)
def find_sneaker(m, r):
    """Кед-горшок: из него растёт целый букет."""
    base(m, 3.1, 1.6)
    m.at = Matrix.Translation((0, 0.3, 0)) @ Matrix.Rotation(0.12, 4, "Z") @ Matrix.Rotation(-0.35, 4, "Y")
    m.fuse("canvas_shoe", [((-1.25, 1.1, 0), (0.95, 1.05, 0.72)), ((0.2, 0.75, 0), (1.3, 0.75, 0.78)), ((1.5, 0.55, 0), (0.95, 0.55, 0.8)), ((-1.3, 2.0, 0), (0.82, 0.75, 0.62))], (), 0.1, 5, 1500, [((0, 2.35, 0), (0, 0, 1))], lambda c: (harborkit.TO_BLENDER.transposed() @ c).y > 2.36)
    m.blob((-1.3, 2.2, 0), (0.72, 0.16, 0.54), "cavity", 3)
    sole = [(-2.1, 0), (-1.6, 0.72), (0, 0.78), (1.5, 0.86), (2.35, 0.45), (2.45, 0), (2.35, -0.45), (1.5, -0.86), (0, -0.78), (-1.6, -0.72)]
    m.tube([(x, 0.1, z) for x, z in sole], 0.22, "plastic_white", 8, closed=True)
    m.tube([(x * 0.99, 0.18, z * 1.13) for x, z in sole], 0.05, "g_red", 5, closed=True)
    m.blob((1.95, 0.5, 0), (0.62, 0.42, 0.66), "plastic_white", 3)
    for k in range(5):
        x, y = -0.55 + k * 0.38, 1.62 - k * 0.16
        m.tube([(x, y - 0.2, 0.62), (x + 0.12, y + 0.02, 0), (x, y - 0.2, -0.62)], 0.065, "g_white", 5)
        for s in (-1, 1):
            m.bolt((x, y - 0.2, s * 0.64), (0, 0.4, s), 0.07, "brass_old")
    m.tube([(-0.55, 1.75, 0.1), (-0.3, 2.2, 0.6), (0.2, 1.9, 0.95), (0.3, 1.1, 1.05)], 0.06, "g_white", 5)
    m.blob((-1.35, 1.5, 0.7), (0.36, 0.36, 0.06), "plastic_white", 2)
    m.at = None
    for k, look in enumerate(("sky", "poppy", "sun", "violet", "mint")):
        a = k * 2.4
        m.bloom((-1.2 + math.cos(a) * 0.3, 2.4, 0.1 + math.sin(a) * 0.25), Vector((math.cos(a) * 0.7, 0.8, math.sin(a) * 0.6 + 0.2)), 0.72, look, 8, 2, 0.5, 0.9 + 0.3 * (k % 3))
    m.tuft((-1.2, 2.3, -0.2), "weed", 6, 2.2, 0.2, 0.8)
    overgrow(m, 4, (-0.4, 2, -0.6, 0.6), 0.5, (0.4, 0.8), 8, (-2, 2, 0.2, 1.4))


@model(VIEW, 307)
def find_clock(m, r):
    """Будильник с двумя звонками: стрелки застыли, цифры целы."""
    base(m, 2.6, 1.7)
    c = Vector((0, 2.35, 0))
    m.tube([c - Vector((0, 0, 0.75)), c - Vector((0, 0, 0.6)), c + Vector((0, 0, 0.6)), c + Vector((0, 0, 0.75))], [1.5, 1.72, 1.72, 1.6], "plastic_teal", 30)
    m.tube([c + Vector((math.cos(k / 28 * TAU) * 1.62, math.sin(k / 28 * TAU) * 1.62, 0.72)) for k in range(28)], 0.15, "brass_old", 8, closed=True)
    m.tube([c + Vector((0, 0, 0.7)), c + Vector((0, 0, 0.78))], 1.5, "dial", 30)
    for k in range(60):
        a = k / 60 * TAU
        big = k % 5 == 0
        d = Vector((math.sin(a), math.cos(a), 0))
        m.box(c + d * (1.3 if big else 1.38) + Vector((0, 0, 0.8)), (0.07 if big else 0.03, 0.22 if big else 0.08, 0.03), "ink", Matrix.Rotation(-a, 3, "Z"))
    for a, long, w, mat in ((-0.9, 0.75, 0.12, "ink"), (0.9, 1.1, 0.09, "ink"), (2.6, 1.15, 0.035, "g_red")):
        d = Vector((math.sin(a), math.cos(a), 0))
        m.box(c + d * long * 0.45 + Vector((0, 0, 0.86)), (w, long, 0.04), mat, Matrix.Rotation(-a, 3, "Z"), chamfer=0.01)
    m.blob(c + Vector((0, 0, 0.88)), (0.12, 0.12, 0.06), "brass_old", 2)
    for s in (-1, 1):
        q = Matrix.Translation(c + Vector((s * 1.0, 1.75, 0))) @ Matrix.Rotation(-s * 0.5, 4, "Z")
        m.at = q
        m.lathe((0, 0, 0), [(0.78, 0), (0.76, 0.2), (0.55, 0.52), (0.2, 0.7), (0.08, 0.74), (0.08, 0.9)], "brass_old", 20)
        m.at = None
        m.tube([c + Vector((s * 1.0, -1.2, 0)), c + Vector((s * 1.45, -2.25, 0.1))], [0.2, 0.15], "brass_old", 8)
        m.blob(c + Vector((s * 1.45, -2.25, 0.1)), (0.22, 0.18, 0.22), "brass_old", 2)
    m.tube([c + Vector((0, 1.7, 0)), c + Vector((0, 2.5, 0))], 0.07, "brass_old", 6)
    m.blob(c + Vector((0, 2.5, 0)), (0.2, 0.26, 0.2), "brass_old", 2)
    m.tube([c + Vector((-0.7, 2.5, 0)), c + Vector((-0.4, 3.15, 0)), c + Vector((0.4, 3.15, 0)), c + Vector((0.7, 2.5, 0))], 0.09, "brass_old", 7)
    m.bloom((-1.9, 0.1, 0.9), UP, 0.6, "peach", 7, 2, 0.5, 0.5)
    m.bush((1.9, 0.0, 0.6), UP, 1.7, "r_yellow", 6, 1, 0.12)
    overgrow(m, 6, (-1.6, 1.6, -0.6, 0.6), 1.5, (0.5, 1.1), 12, (-1.7, 1.7, 0.6, 4))


@model(VIEW, 308)
def find_submarine(m, r):
    """Заводная подлодка: иллюминаторы ещё горят, на корме винт и ключик."""
    base(m, 3.4, 1.7)
    m.at = Matrix.Translation((0, 1.65, 0)) @ Matrix.Rotation(0.16, 4, "Z") @ Matrix.Rotation(-0.25, 4, "Y")
    m.tube([(-2.7, 0, 0), (-2.5, 0, 0), (-1.8, 0, 0), (-0.6, 0, 0), (0.8, 0, 0), (1.8, 0, 0), (2.4, 0, 0), (2.65, 0, 0)], [0.2, 0.55, 0.98, 1.25, 1.25, 1.0, 0.55, 0.12], "plastic_yellow", 24)
    for x in (-1.2, 0.2, 1.45):
        k = 1.265 if x < 1 else 1.12
        m.tube([(x - 0.05, 0, 0), (x + 0.05, 0, 0)], k, "plastic_red", 24)
    m.tube([(-0.3, 1.0, 0), (-0.3, 1.9, 0), (-0.3, 2.0, 0)], [0.72, 0.62, 0.45], "plastic_red", 18)
    m.tube([(-0.1, 1.9, 0), (-0.1, 2.9, 0), (0.05, 3.1, 0), (0.45, 3.12, 0)], 0.12, "brass_old", 9)
    m.tube([(0.42, 3.12, 0), (0.52, 3.12, 0)], 0.19, "lens", 10)
    for x in (-0.55, 0.85):
        c = Vector((x, 0.12, 1.18))
        m.tube([c + Vector((math.cos(k / 16 * TAU) * 0.42, math.sin(k / 16 * TAU) * 0.42, 0)) for k in range(16)], 0.09, "brass_old", 7, closed=True)
        with m.glow():
            m.blob(c, (0.4, 0.4, 0.1), "glow", 2)
        for k in range(6):
            m.bolt(c + Vector((math.cos(k / 6 * TAU) * 0.42, math.sin(k / 6 * TAU) * 0.42, 0.06)), (0, 0, 1), 0.05, "brass_old")
    for k in range(4):
        a = k / 4 * TAU + 0.4
        d = Vector((0, math.cos(a), math.sin(a)))
        m.box(Vector((-2.85, 0, 0)) + d * 0.45, (0.08, 0.75, 0.34), "brass_old", Matrix.Rotation(a, 3, "X") @ Matrix.Rotation(0.5, 3, "Y"), chamfer=0.03)
        m.box(Vector((-2.2, 0, 0)) + d * 0.85, (0.7, 0.8, 0.1), "plastic_red", Matrix.Rotation(a, 3, "X"), chamfer=0.04)
    m.tube([(1.2, 1.0, 0), (1.2, 1.55, 0)], 0.07, "steel", 6)
    for s in (-1, 1):
        m.tube([Vector((1.2 + s * 0.24, 1.68, 0)) + Vector((math.cos(k / 12 * TAU) * 0.22, math.sin(k / 12 * TAU) * 0.18, 0)) for k in range(12)], 0.055, "steel", 5, closed=True)
    m.at = None
    m.star((1.5, 2.6, 0.75), 0.5, "star_violet", Matrix.Rotation(0.7, 3, "X"), tris=260)
    m.bloom((2.5, 0.0, 1.2), UP, 0.6, "indigo", 7, 2, 0.5, 0.4)
    overgrow(m, 7, (-2, 2, -0.7, 0.7), 1.2, (0.5, 1.2), 12, (-2.2, 2.2, 0.4, 2.4))


@model(VIEW, 309)
def find_teapot(m, r):
    """Чайник и чашка с блюдцем: чаепитие для рыб."""
    base(m, 3.3, 2.0)
    m.lathe((-0.5, 0.15, 0), [(0.8, 0), (0.95, 0.12), (1.55, 0.7), (1.8, 1.5), (1.6, 2.3), (1.05, 2.85), (0.9, 2.95), (1.0, 3.0), (0.8, 3.25), (0.3, 3.45), (0.12, 3.5)], "porcelain", 30)
    m.blob((-0.5, 3.8, 0), (0.24, 0.26, 0.24), "gold_rich", 3)
    m.tube([(1.0, 1.2, 0), (1.7, 1.5, 0), (2.05, 2.2, 0), (2.5, 2.85, 0), (2.7, 2.95, 0)], [0.48, 0.36, 0.26, 0.2, 0.24], "porcelain", 14)
    m.tube([(-1.9, 2.5, 0), (-2.7, 2.7, 0), (-3.0, 2.0, 0), (-2.7, 1.2, 0), (-2.1, 1.0, 0)], [0.16, 0.18, 0.18, 0.17, 0.14], "porcelain", 10)
    m.tube([Vector((-0.5, 3.15, 0)) + Vector((math.cos(k / 26 * TAU) * 1.0, 0, math.sin(k / 26 * TAU) * 1.0)) for k in range(26)], 0.06, "gold_rich", 6, closed=True)
    m.lathe((2.0, 0.1, 1.3), [(0.4, 0), (1.05, 0.14), (1.0, 0.2), (0.4, 0.1)], "porcelain", 22)
    m.lathe((2.0, 0.2, 1.3), [(0.3, 0), (0.42, 0.1), (0.68, 0.62), (0.74, 0.86), (0.68, 0.84), (0.5, 0.4), (0.1, 0.3)], "porcelain", 22)
    m.tube([(2.65, 0.85, 1.3), (3.0, 0.8, 1.3), (2.95, 0.45, 1.3), (2.55, 0.4, 1.3)], 0.06, "porcelain", 7)
    m.bloom((2.0, 0.6, 1.3), UP, 0.5, "rose", 7, 2, 0.6, 0.2)
    m.bush((-2.6, 0.0, 1.2), UP, 1.9, "r_teal", 6, 1, 0.12)
    overgrow(m, 6, (-1.8, 0.9, -1.2, 1.0), 1.8, (0.4, 1.0), 10, (-2, 1, 0.4, 3))


@model(VIEW, 310)
def find_board(m, r):
    """Скейтборд стоит в песке, как сёрф: рисунок с волной, колёса обросли."""
    base(m, 2.6, 1.6)
    m.at = Matrix.Translation((0, 0.1, 0)) @ Matrix.Rotation(-0.2, 4, "Z") @ Matrix.Rotation(-0.16, 4, "X")
    rows = []
    for k in range(17):
        t = k / 16
        w = 1.0 * min(1, math.sqrt(max(0.02, 1 - (2 * t - 1) ** 10))) * (1 if 0.06 < t < 0.94 else 0.72)
        bend_ = 0.55 * max(0, (abs(2 * t - 1) - 0.62) / 0.38) ** 1.5
        rows.append((Vector((0, t * 6.2 - 0.3, bend_)), (1, 0, 0), (0, 0, 1), 2 * w, 0.2))
    m.sweep(rows, "deck")
    for y in (1.35, 4.35):
        m.box((0, y, -0.24), (0.8, 0.9, 0.16), "steel", chamfer=0.03)
        m.tube([(-0.95, y, -0.55), (0.95, y, -0.55)], 0.12, "steel", 8)
        for s in (-1, 1):
            m.tube([(s * 0.75, y, -0.55), (s * 0.82, y, -0.55), (s * 1.18, y, -0.55), (s * 1.25, y, -0.55)], [0.3, 0.4, 0.4, 0.3], "g_orange", 16)
        for sx in (-1, 1):
            for sy in (-1, 1):
                m.bolt((sx * 0.25, y + sy * 0.28, 0.1), (0, 0, 1), 0.07, "steel")
    m.star((0.3, 5.2, 0.32), 0.62, "star_orange", Matrix.Rotation(1.5, 3, "X"), tris=280)
    m.at = None
    m.bush((-1.7, 0.0, 0.6), UP, 2.2, "r_pink", 6, 2, 0.1)
    m.bloom((1.6, 0.0, 1.0), UP, 0.65, "lime", 7, 2, 0.5, 0.6)
    m.tuft((1.9, 0.0, -0.1), "weed", 7, 2.4, 0.2, 0.7)
    overgrow(m, 4, (-1.4, 1.4, -0.7, 0.7), 0.6, (0.5, 1.0), 12, (-1, 1, 0.4, 5))


def deck(n):
    """Рисунок доски: лучи солнца и волна, царапины от катания."""
    x, y = n.axis(n.pos, 0), n.axis(n.pos, 2)
    a = n.math("ARCTAN2", n.math("SUBTRACT", y, 3.6), n.math("ADD", x, 0.4))
    c = n.mix(n.step(-0.2, 0.2, n.math("SINE", n.math("MULTIPLY", a, 14.0))), rgb(255, 176, 60), rgb(255, 120, 90))
    sun = n.math("ADD", n.math("MULTIPLY", n.math("SUBTRACT", y, 3.6), n.math("SUBTRACT", y, 3.6)), n.math("MULTIPLY", n.math("ADD", x, 0.4), n.math("ADD", x, 0.4)))
    c = n.mix(n.step(0.42, 0.36, sun), c, rgb(255, 244, 170))
    top = n.math("ADD", 2.5, n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", x, 4.0)), 0.28))
    c = n.mix(n.step(0.03, -0.03, n.math("SUBTRACT", y, top)), c, rgb(30, 110, 200))
    c = n.mix(n.step(0.16, 0.08, n.math("ABSOLUTE", n.math("SUBTRACT", y, top))), c, rgb(240, 252, 255))
    low = n.math("SUBTRACT", top, 0.8)
    c = n.mix(n.step(0.1, 0.05, n.math("ABSOLUTE", n.math("SUBTRACT", y, low))), c, rgb(120, 210, 250))
    worn = n.step(0.58, 0.7, n.noise(n.scale(n.pos, (6, 2, 1)), 1.4, 6, 0.7))
    c = n.mix(n.math("MULTIPLY", worn, 0.75), c, rgb(206, 160, 110))
    return c, 0.5, 0.0, n.math("SUBTRACT", 1.0, worn), 0.02


MATERIALS["deck"] = deck


@model(VIEW, 311)
def find_camera(m, r):
    """Плёночный фотоаппарат: объектив, вспышка, ремешок."""
    base(m, 3.0, 1.8)
    m.at = Matrix.Translation((0, 0.25, 0)) @ Matrix.Rotation(0.1, 4, "Z") @ Matrix.Rotation(-0.12, 4, "X")
    m.box((0, 1.5, 0), (4.4, 2.6, 1.3), "plastic_dark", chamfer=0.22)
    m.box((0, 2.62, 0), (4.2, 0.62, 1.2), "silver_rich", chamfer=0.14)
    m.box((0, 3.1, 0), (1.4, 0.7, 1.0), "silver_rich", chamfer=0.18)
    c = Vector((0, 1.45, 0.6))
    m.tube([c, c + Vector((0, 0, 0.5)), c + Vector((0, 0, 0.55)), c + Vector((0, 0, 1.05)), c + Vector((0, 0, 1.1))], [1.12, 1.12, 0.96, 0.96, 0.82], "silver_rich", 30)
    for k in range(30):
        a = k / 30 * TAU
        m.box(c + Vector((math.cos(a) * 1.12, math.sin(a) * 1.12, 0.28)), (0.1, 0.1, 0.36), "plastic_dark", Matrix.Rotation(a, 3, "Z"))
    m.tube([c + Vector((0, 0, 0.9)), c + Vector((0, 0, 1.06))], 0.74, "cavity", 24)
    m.blob(c + Vector((0, 0, 0.92)), (0.62, 0.62, 0.26), "lens", 3)
    m.blob(c + Vector((-0.2, 0.22, 1.14)), (0.13, 0.13, 0.03), "g_white", 2)
    m.box((-1.5, 2.75, 0.62), (0.95, 0.52, 0.16), "silver_rich", chamfer=0.05)
    with m.glow():
        m.box((-1.5, 2.75, 0.7), (0.78, 0.36, 0.08), "glow", chamfer=0.03)
    m.tube([(1.4, 2.9, 0), (1.4, 3.2, 0)], 0.34, "silver_rich", 16)
    m.tube([(-1.35, 2.9, 0), (-1.35, 3.12, 0)], 0.42, "silver_rich", 18)
    m.tube([(1.4, 3.2, 0), (1.4, 3.3, 0)], 0.17, "g_red", 12)
    m.box((1.55, 1.5, 0.67), (0.75, 1.5, 0.1), "strap", chamfer=0.04)
    m.at = None
    m.tube([(-2.2, 2.6, 0), (-3.0, 2.2, 0.4), (-3.1, 0.8, 0.9), (-2.2, 0.18, 1.6), (-0.6, 0.16, 2.0), (1.0, 0.18, 1.8), (2.5, 0.5, 1.2), (2.9, 1.8, 0.4), (2.2, 2.6, 0)], 0.12, "strap", 7)
    m.bush((2.3, 0.0, -0.2), UP, 2.0, "r_purple", 6, 2, 0.1)
    m.bloom((-1.2, 3.3, 0), UP, 0.5, "sun", 7, 2, 0.5, 0.2)
    overgrow(m, 6, (-2, 2, -0.5, 0.5), 1.8, (0.4, 1.0), 10, (-2, 2, 0.4, 2.8))


@model(VIEW, 312)
def find_robot(m, r):
    """Жестяной робот: глаза светятся, в руке цветок."""
    base(m, 2.6, 1.7)
    m.at = Matrix.Translation((0, 0.15, 0)) @ Matrix.Rotation(0.08, 4, "Z")
    m.box((0, 2.3, 0), (2.3, 2.1, 1.5), "plastic_blue", chamfer=0.14)
    m.box((0, 4.3, 0), (1.9, 1.5, 1.4), "rusty", chamfer=0.16)
    m.tube([(0, 3.3, 0), (0, 3.6, 0)], 0.4, "steel", 14)
    for s in (-1, 1):
        c = Vector((s * 0.46, 4.45, 0.72))
        m.tube([c, c + Vector((0, 0, 0.12))], 0.36, "steel", 18)
        with m.glow():
            m.blob(c + Vector((0, 0, 0.1)), (0.27, 0.27, 0.1), "glow", 2)
        m.tube([(s * 0.98, 4.3, 0), (s * 1.25, 4.3, 0)], [0.3, 0.2], "g_red", 12)
        m.box((s * 0.6, 0.75, 0), (0.7, 1.2, 0.8), "rusty", chamfer=0.08)
        m.box((s * 0.62, 0.18, 0.15), (0.95, 0.42, 1.3), "plastic_blue", chamfer=0.1)
        m.blob((s * 1.3, 3.0, 0), (0.32,) * 3, "steel", 2)
    m.tube([(1.3, 3.0, 0), (1.75, 2.3, 0.3), (1.9, 2.0, 0.95)], [0.2, 0.2, 0.18], "rusty", 9)
    m.tube([(-1.3, 3.0, 0), (-1.8, 2.2, 0.1), (-1.75, 1.3, 0.3)], [0.2, 0.2, 0.18], "rusty", 9)
    for x, y, z in ((1.9, 2.0, 1.05), (-1.75, 1.2, 0.35)):
        m.tube([Vector((x, y, z)) + Vector((math.cos(k * 0.55 + 0.7) * 0.28, math.sin(k * 0.55 + 0.7) * 0.28, 0.05)) for k in range(9)], 0.09, "steel", 7)
    m.box((0, 3.92, 0.72), (0.9, 0.2, 0.08), "cavity", chamfer=0.03)
    for k in range(5):
        m.box((-0.36 + k * 0.18, 3.92, 0.77), (0.05, 0.2, 0.04), "steel")
    m.box((0, 2.5, 0.77), (1.5, 1.1, 0.08), "plastic_white", chamfer=0.03)
    for k, mat in enumerate(("g_red", "g_yellow", "g_green")):
        m.blob((-0.45 + k * 0.45, 2.75, 0.83), (0.14, 0.14, 0.07), mat, 2)
    m.tube([Vector((0, 2.25, 0.83)) + Vector((math.cos(math.pi * (1 - k / 8)) * 0.45, math.sin(math.pi * k / 8) * 0.22, 0)) for k in range(9)], 0.03, "ink", 4)
    m.box((0.1, 2.33, 0.85), (0.04, 0.26, 0.02), "g_red", Matrix.Rotation(-0.5, 3, "Z"))
    m.tube([(0, 5.0, 0), (0.05, 5.6, 0)], 0.06, "steel", 6)
    m.blob((0.05, 5.7, 0), (0.18,) * 3, "g_red", 2)
    m.at = None
    m.bloom((1.75, 2.1, 1.15), (0.1, 1, 0.4), 0.7, "rose", 8, 2, 0.5, 1.0)
    m.bloom((-1.9, 0.0, 1.0), UP, 0.5, "mint", 7, 2, 0.5, 0.4)
    overgrow(m, 7, (-1.4, 1.4, -0.7, 0.7), 1.8, (0.4, 1.0), 14, (-1.4, 1.4, 0.4, 5))


@model(VIEW, 313)
def find_ukulele(m, r):
    """Укулеле в кораллах: струны целы, внутри кто-то живёт."""
    base(m, 2.6, 1.6)
    m.at = Matrix.Translation((0, 0.0, 0)) @ Matrix.Rotation(-0.24, 4, "Z") @ Matrix.Rotation(-0.14, 4, "X")
    grid = []
    sil = [(0.02, 0.0), (0.75, 0.05), (1.2, 0.5), (1.32, 1.1), (1.1, 1.65), (0.86, 2.0), (0.9, 2.4), (1.02, 2.75), (0.88, 3.15), (0.5, 3.35), (0.02, 3.4)]
    loop = [(x, y) for x, y in sil] + [(-x, y) for x, y in reversed(sil)]
    for z, k in ((-0.42, 0.94), (-0.36, 1.0), (0.3, 1.0), (0.36, 0.95)):
        grid.append([Vector((x * k, 1.7 + (y - 1.7) * k, z)) for x, y in loop])
    count = len(loop)
    verts = [p for row in grid for p in row]
    faces = [(i * count + k, i * count + (k + 1) % count, (i + 1) * count + (k + 1) % count, (i + 1) * count + k) for i in range(3) for k in range(count)]
    faces += [tuple(range(count))[::-1], tuple(3 * count + k for k in range(count))]
    m.add(verts, faces, "uke", verts, 0.0)
    m.tube([Vector((x * 0.985, 1.7 + (y - 1.7) * 0.985, 0.34)) for x, y in loop], 0.05, "g_white", 5, closed=True)
    m.tube([(0, 2.3, 0.34), (0, 2.3, 0.39)], 0.42, "cavity", 22)
    m.tube([(math.cos(k / 22 * TAU) * 0.46, 2.3 + math.sin(k / 22 * TAU) * 0.46, 0.38) for k in range(22)], 0.05, "gold_rich", 6, closed=True)
    m.box((0, 4.6, 0.32), (0.46, 3.2, 0.3), "wood_dark", chamfer=0.06)
    m.box((0, 6.5, 0.26), (0.72, 0.9, 0.24), "uke", chamfer=0.08)
    m.box((0, 0.95, 0.42), (0.9, 0.16, 0.14), "wood_dark", chamfer=0.03)
    for k in range(8):
        m.box((0, 3.4 + k * 0.36, 0.485), (0.46, 0.035, 0.03), "steel")
    for k in range(4):
        x = -0.15 + k * 0.1
        m.tube([(x * 1.3, 0.95, 0.5), (x, 6.2, 0.52)], 0.014, "g_white", 3)
        s = -1 if k < 2 else 1
        m.tube([(s * 0.3, 6.3 + 0.35 * (k % 2), 0.26), (s * 0.55, 6.3 + 0.35 * (k % 2), 0.26)], [0.05, 0.05], "steel", 5)
        m.blob((s * 0.6, 6.3 + 0.35 * (k % 2), 0.26), (0.11, 0.15, 0.08), "g_white", 2)
    m.at = None
    m.bush((-1.6, 0.0, 0.7), UP, 2.4, "r_orange", 7, 2, 0.1)
    m.bloom((1.7, 0.0, 1.0), UP, 0.7, "violet", 8, 2, 0.5, 0.6)
    m.bloom((2.2, 0.0, 0.3), UP, 0.55, "cream", 7, 2, 0.5, 1.0)
    overgrow(m, 5, (-1.4, 2.2, -0.6, 0.6), 1.0, (0.4, 0.9), 12, (-1.2, 1.6, 0.3, 4))


@model(VIEW, 314)
def find_anchor(m, r):
    """Якорь с цепью: ржавый, в мидиях и цветах. На всю дорогу он один."""
    base(m, 3.0, 1.8)
    m.at = Matrix.Translation((0, 0.2, 0)) @ Matrix.Rotation(-0.36, 4, "Z") @ Matrix.Rotation(-0.15, 4, "X") @ Matrix.Scale(1.45, 4)
    m.tube([(0, 0.2, 0), (0, 3.6, 0)], [0.25, 0.18], "rusty", 12)
    m.tube([(math.cos(t) * 1.4, 0.9 - math.sin(t) * 0.95, 0) for t in [k / 14 * math.pi for k in range(15)]], [0.08 + 0.16 * math.sin(k / 14 * math.pi) for k in range(15)], "rusty", 10)
    for s in (-1, 1):
        m.box((s * 1.38, 1.15, 0), (0.62, 0.8, 0.18), "rusty", Matrix.Rotation(s * 0.5, 3, "Z"), chamfer=0.06)
    m.tube([(-0.95, 3.0, 0), (0.95, 3.0, 0)], 0.13, "rusty", 9)
    for s in (-1, 1):
        m.blob((s * 0.98, 3.0, 0), (0.2,) * 3, "rusty", 2)
    m.tube([(math.cos(k / 16 * TAU) * 0.42, 3.95 + math.sin(k / 16 * TAU) * 0.42, 0) for k in range(16)], 0.1, "rusty", 8, closed=True)
    m.at = None
    path = [Vector((2.05, 5.4, -0.3)), Vector((2.6, 4.4, 0.2)), Vector((2.7, 3.2, 0.5)), Vector((2.6, 2.0, 0.7)), Vector((2.4, 0.9, 0.9)), Vector((1.6, 0.3, 1.2)), Vector((0.6, 0.22, 1.5)), Vector((-0.5, 0.22, 1.5))]
    for k in range(len(path) - 1):
        for j in range(2):
            c = path[k].lerp(path[k + 1], j / 2 + 0.25)
            d = (path[k + 1] - path[k]).normalized()
            side = d.cross(Vector((0, 0, 1)) if (2 * k + j) % 2 else Vector((0.7, 0.7, 0.1))).normalized()
            m.tube([c + d * math.cos(q / 10 * TAU) * 0.36 + side * math.sin(q / 10 * TAU) * 0.2 for q in range(10)], 0.075, "rusty", 6, closed=True)
    m.bush((-2.0, 0.0, 0.4), UP, 2.4, "r_red", 7, 2, 0.1)
    m.bloom((-1.0, 0.0, 1.3), UP, 0.65, "peach", 8, 2, 0.5, 0.4)
    m.star((0.55, 2.2, 0.4), 0.55, "star_violet", Matrix.Rotation(1.5, 3, "X"), tris=260)
    overgrow(m, 5, (-1.6, 2, -0.5, 0.5), 0.8, (0.5, 1.2), 14, (-2, 2.4, 0.3, 5))


if __name__ == "__main__":
    main()
