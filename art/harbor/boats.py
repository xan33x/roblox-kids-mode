"""Лодки и плавучие вещи залива: яхта, парусник, гидроцикл, плот, гребная лодка и мелочь у пирса.

Вода y = 0, нос в −Z. Общие формы (hull, loft, spline) и краски — в ships.py.
Запуск: blender -b --factory-startup --python art/harbor/boats.py -- имя
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import MATERIALS, Matrix, Model, Vector, cloth, flat, polyp, rgb, wood  # noqa: E402
from ships import deck_plate, hull, loft, rail, spline  # noqa: E402

TAU = math.tau


# --- Материалы ------------------------------------------------------------------------


def planks(light, dark, step=0.62, gloss=0.55):
    """Обшивка из досок вдоль судна: швы, волокна, доски разного тона."""
    def make(n):
        f = n.noise(n.scale(n.pos, (6, 0.7, 6)), 1.6, 5)
        c = n.mix(n.step(0.3, 0.7, f), dark, light)
        up = n.math("DIVIDE", n.axis(n.pos, 2), step)
        off = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", up), 0.5))
        seam = n.step(0.44, 0.49, off)
        tone = n.noise(n.scale(n.pos, (0.4, 0.12, 1.9)), 1.0, 1)
        c = n.mix(n.math("MULTIPLY", n.step(0.35, 0.65, tone), 0.3), c, dark)
        c = n.mix(n.math("MULTIPLY", seam, 0.8), c, tuple(v * 0.35 for v in dark[:3]) + (1,))
        return c, gloss, 0.0, n.math("SUBTRACT", f, n.math("MULTIPLY", seam, 2.0)), 0.05
    return make


def canvas(light, dark):
    """Парус: полотнища со швами и складки."""
    def make(n):
        w = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", n.axis(n.pos, 0), 0.55)), 0.5))
        seam = n.step(0.465, 0.49, w)
        fold = n.noise(n.scale(n.pos, (1, 1, 0.35)), 0.9, 4)
        c = n.mix(n.step(0.3, 0.72, fold), light, dark)
        c = n.mix(n.math("MULTIPLY", seam, 0.45), c, dark)
        return c, 0.85, 0.0, n.math("SUBTRACT", fold, n.math("MULTIPLY", seam, 0.4)), 0.12
    return make


def lily(n):
    """Лист кувшинки: lp = (доля радиуса, угол, 0). Прожилки лучами, край темнее."""
    ray = n.step(0.88, 1.0, n.math("SINE", n.math("MULTIPLY", n.axis(n.lp, 1), 11.0)))
    spot = n.noise(n.pos, 1.5, 4)
    c = n.mix(n.step(0.35, 0.7, spot), rgb(92, 190, 74), rgb(40, 136, 70))
    c = n.mix(n.math("MULTIPLY", ray, 0.55), c, rgb(196, 236, 120))
    c = n.mix(n.math("MULTIPLY", n.step(0.86, 1.0, n.axis(n.lp, 0)), 0.7), c, rgb(176, 84, 84))
    return c, 0.32, 0.0, ray, 0.04


MATERIALS.update({
    "deck": lambda n: wood(n, rgb(226, 176, 112), rgb(168, 116, 68), 0.05),
    "hull_wood": planks(rgb(166, 104, 58), rgb(98, 56, 34)),
    "hull_blue": planks(rgb(48, 138, 206), rgb(26, 84, 152), 0.42, 0.4),
    "hull_red": planks(rgb(214, 62, 48), rgb(142, 30, 34)),
    "gold": lambda n: flat(n, rgb(255, 196, 64), 0.24, 0.45, 0.2),
    "sail": canvas(rgb(255, 246, 224), rgb(226, 206, 170)),
    "sail_red": canvas(rgb(226, 58, 52), rgb(166, 30, 38)),
    "wet_net": lambda n: cloth(n, rgb(72, 150, 130), rgb(32, 92, 92), 9),
    "lily": lily,
    "petal": lambda n: flat(n, rgb(255, 178, 214), 0.45, 0, 0.1),
    "frog": lambda n: polyp(n, rgb(90, 200, 80), rgb(206, 246, 130), rgb(36, 128, 66), 5),
    "crate_side": planks(rgb(226, 166, 100), rgb(150, 92, 50), 0.46),
    "crate": lambda n: wood(n, rgb(222, 162, 98), rgb(148, 92, 52), 0.1),
    "carbon": lambda n: flat(n, rgb(46, 50, 64), 0.4, 0, 0.3),
    "r_vest": lambda n: cloth(n, rgb(255, 140, 40), rgb(220, 90, 24), 12),
    "r_shirt": lambda n: cloth(n, rgb(48, 70, 130), rgb(26, 40, 86), 12),
    "r_short": lambda n: cloth(n, rgb(38, 190, 196), rgb(20, 130, 150), 12),
    "r_helmet": lambda n: flat(n, rgb(236, 46, 58), 0.14, 0, 0.05),
})


def circle(c, r, n=16, axis="y", squash=1.0):
    """Точки кольца вокруг оси."""
    c, out = Vector(c), []
    for i in range(n):
        u, v = math.cos(i / n * TAU) * r, math.sin(i / n * TAU) * r * squash
        out.append(c + Vector({"y": (u, 0, v), "x": (0, u, v), "z": (u, v, 0)}[axis]))
    return out


def lantern(m, x, y, z, k=1.0):
    m.lathe((x, y, z), [(0.34 * k, 0), (0.42 * k, 0.1 * k), (0.42 * k, 0.16 * k)], "gold", 8)
    m.lathe((x, y + 0.16 * k, z), [(0.3 * k, 0), (0.38 * k, 0.3 * k), (0.34 * k, 0.75 * k)], "warm", 8)
    m.lathe((x, y + 0.9 * k, z), [(0.46 * k, 0), (0.28 * k, 0.24 * k), (0.06 * k, 0.5 * k)], "gold", 8)
    for i in range(4):
        a = i / 4 * TAU + 0.4
        c, s = math.cos(a) * k, math.sin(a) * k
        m.tube([(x + c * 0.36, y + 0.15 * k, z + s * 0.36), (x + c * 0.4, y + 0.92 * k, z + s * 0.4)], 0.035 * k, "gold", 4)


def beam(edge, z):
    """Точка верхней кромки борта на длине z."""
    k = next((j for j in range(len(edge) - 1) if edge[j + 1].z >= z), len(edge) - 2)
    t = (z - edge[k].z) / (edge[k + 1].z - edge[k].z)
    return edge[k].lerp(edge[k + 1], min(1, max(0, t)))


# --- Яхта и парусник ------------------------------------------------------------------


def yacht():
    """Яхта 8.6×33: обтекаемые палубы, флайбридж, радар, леера, иллюминаторы, шезлонги, кранцы."""
    m = Model("sea", "yacht", 1024, seed=81, bevel=0.08)
    edge = hull(m, 33, 8.6, -1.6, 2.5, "v_white", 1.5, 0.86, split=(0.3, "v_navy"), n=15)
    deck_plate(m, edge, "deck")
    for s in (-1, 1):
        m.tube([(p.x * s * 1.005, p.y - 0.16, p.z) for p in edge], 0.14, "v_navy", 6)
        m.tube([(p.x * s * 0.975, p.y - 0.95, p.z) for p in edge], 0.07, "gold", 5)
        for i in range(7):
            z = -8.5 + i * 2.7
            x = beam(edge, z).x * 0.95
            m.tube([(s * (x - 0.15), 1.05, z), (s * (x + 0.05), 1.08, z)], 0.36, "chrome", 12)
            m.tube([(s * (x - 0.15), 1.05, z), (s * (x + 0.09), 1.08, z)], 0.26, "g_blue", 12)
    rail(m, edge[:12], 1.0, "chrome", 0.055, 1)
    rail(m, edge[:12], 0.55, "chrome", 0.03, 12)
    salon = [(-7.2, 3.1, 1.2, 0.4, 0.7), (-5.4, 3.3, 2.7, 1.2, 0.9), (-2.4, 3.5, 3.15, 1.75, 1.1), (6.4, 3.5, 3.2, 1.8, 1.1), (9.0, 3.4, 2.9, 1.5, 1.0)]
    fly = [(-3.6, 5.8, 1.0, 0.3, 0.5), (-2.4, 5.9, 2.2, 0.8, 0.7), (0.5, 6.0, 2.5, 1.2, 0.8), (5.2, 6.0, 2.5, 1.2, 0.8), (6.8, 5.9, 2.1, 0.8, 0.7)]
    loft(m, salon, "v_white", 12, 18, power=3.4)
    loft(m, fly, "v_white", 10, 16, power=3.2)
    loft(m, salon, "g_blue", 7, 12, (-4, 184), 0.05, (0.18, 0.36), power=3.4)
    loft(m, fly, "g_blue", 6, 10, (-4, 184), 0.05, (0.16, 0.36), power=3.2)
    for s in (0, 180):
        k = 1 if s == 0 else -1
        loft(m, salon, "g_blue", 9, 3, (s - k * 2, s + k * 28), 0.06, (0.4, 0.92), power=3.4)
        loft(m, fly, "g_blue", 8, 3, (s, s + k * 30), 0.05, (0.4, 0.9), power=3.2)
        for q in (0.52, 0.64, 0.76):
            loft(m, salon, "v_white", 2, 3, (s - k * 3, s + k * 29), 0.1, (q, q + 0.014), power=3.4)
    m.box((0, 5.32, 2.0), (6.7, 0.24, 12.6), "v_white", chamfer=0.11)
    m.box((0, 5.46, 7.3), (5.6, 0.06, 1.9), "deck")
    m.box((0, 7.35, 2.2), (5.6, 0.22, 8.6), "v_white", chamfer=0.1)
    m.box((0, 7.42, 2.2), (4.6, 0.2, 7.4), "v_navy", chamfer=0.08)
    m.tube([(-2.5, 7.4, 5.6), (-2.0, 9.4, 4.4), (0, 9.8, 4.2), (2.0, 9.4, 4.4), (2.5, 7.4, 5.6)], [0.34, 0.28, 0.26, 0.28, 0.34], "v_white", 9)
    m.box((0, 10.1, 4.2), (2.6, 0.3, 0.42), "chrome", Matrix.Rotation(0.5, 3, "Y"), chamfer=0.08)
    for x in (-1.3, 1.3):
        m.blob((x, 9.9, 4.4), (0.52, 0.5, 0.52), "v_white", 2)
    m.tube([(0, 9.8, 4.5), (0, 12.6, 5.0)], [0.07, 0.03], "chrome", 5)
    m.blob((0, 12.65, 5.0), (0.15, 0.15, 0.15), "red_lamp", 1)
    m.sheet([[(0.05 + 0.3 * math.sin(c * 0.9), 5.6 - 0.45 * r - 0.1 * c, 14.6 + c * 0.42) for c in range(6)] for r in range(4)], "flag_teal")
    m.tube([(0, 2.4, 14.3), (0, 5.8, 14.7)], 0.06, "gold", 5)
    for x in (-1.36, 1.36):  # шезлонги на носу и корме
        for z, mat in ((-9.4, "v_teal"), (11.0, "v_orange")):
            m.box((x, beam(edge, z).y + 0.28, z), (1.15, 0.24, 2.0), mat, chamfer=0.1)
            m.box((x, beam(edge, z).y + 0.6, z + 1.2), (1.15, 0.22, 1.0), mat, Matrix.Rotation(-0.7, 3, "X"), chamfer=0.1)
    m.box((0, 2.75, 13.4), (2.6, 0.5, 1.4), "v_white", chamfer=0.14)  # джакузи
    m.box((0, 2.98, 13.4), (2.0, 0.08, 0.95), "v_teal")
    m.box((0, 0.35, 17.0), (6.4, 0.3, 1.6), "deck", chamfer=0.08)  # купальная площадка с трапом
    for s in (-1, 1):
        m.tube([(s * 0.5, 0.5, 17.6), (s * 0.5, 1.3, 17.7), (s * 0.5, 1.2, 17.95), (s * 0.5, -0.9, 18.0)], 0.06, "chrome", 5)
        for z in (-3.0, 3.0, 9.0):  # кранцы
            x = beam(edge, z).x
            m.tube([(s * (x + 0.05), 2.4, z), (s * (x + 0.28), 1.5, z)], 0.03, "rope", 4)
            m.tube([(s * (x + 0.28), 1.55, z), (s * (x + 0.28), 1.35, z), (s * (x + 0.2), 0.5, z), (s * (x + 0.18), 0.3, z)], [0.1, 0.27, 0.27, 0.1], "v_navy", 8)
    m.finish(view=(1, 0.4, -0.9), angle=38)


def pirate_ship():
    """Парусник 12.5×46: ванты с выбленками, пушки, фонари, морской змей на носу, флаг с удочками."""
    m = Model("sea", "pirate_ship", 1024, seed=83, bevel=0.1)
    edge = hull(m, 42, 12.5, -2.6, 5, "hull_wood", 2.4, 0.82, 0.28, 15, split=(-0.2, "hull_red"))
    deck_plate(m, edge, "deck", 0.9)
    for s in (-1, 1):
        for off, mat, w in ((0.12, "gold", 0.24), (-1.35, "wood", 0.3), (-3.0, "gold", 0.16)):
            m.tube([(p.x * s * (1 + off * 0.02) + s * 0.05, p.y + off, p.z) for p in edge], w, mat, 5)
        posts = [beam(edge, -15 + i * 1.85) for i in range(13)]
        for p in posts:  # балясины фальшборта
            m.tube([(s * p.x * 0.97, p.y, p.z), (s * p.x * 0.97, p.y + 0.95, p.z)], [0.13, 0.1], "wood", 5, caps=False)
        m.tube([(s * p.x * 0.97, p.y + 1.0, p.z) for p in posts], 0.15, "wood", 6)
        for z in (-9, -4, 1, 6):  # порты с поднятой крышкой, пушки
            x = beam(edge, z).x * 0.9
            m.box((s * x, 2.7, z), (0.5, 1.7, 1.8), "black")
            for dy in (-0.95, 0.95):
                m.box((s * (x + 0.22), 2.7 + dy, z), (0.3, 0.2, 2.1), "gold")
            m.box((s * (x + 0.85), 3.95, z), (1.3, 0.16, 1.7), "sail_red", Matrix.Rotation(s * 0.35, 3, "Z"))
            m.tube([(s * (x + d), 2.62, z) for d in (-0.2, 0.9, 1.6, 1.66, 1.86)], [0.52, 0.44, 0.36, 0.5, 0.48], "iron", 7)
            m.tube([(s * (x + d), 2.62, z) for d in (1.85, 1.9)], 0.28, "black", 6)
    # Корма: каюта с окнами, балкон, перила, фонари, штурвал.
    m.box((0, 6.6, 15.4), (10.4, 4.0, 9.6), "hull_wood", chamfer=0.35)
    m.box((0, 8.75, 15.4), (11.1, 0.4, 10.3), "deck", chamfer=0.1)
    m.box((0, 5.1, 20.6), (9.8, 0.35, 1.3), "gold", chamfer=0.1)
    for x in (-3.3, 0, 3.3):
        m.box((x, 6.9, 20.25), (2.1, 2.1, 0.2), "warm")
        for dx in (-1.1, 1.1):
            m.box((x + dx, 6.9, 20.35), (0.22, 2.5, 0.25), "gold")
        for dy in (-1.15, 0, 1.15):
            m.box((x, 6.9 + dy, 20.35), (2.3, 0.18, 0.22), "gold")
    m.tube([(-5.2, 10.15, 20.4), (5.2, 10.15, 20.4)], 0.17, "wood", 6)
    for s in (-1, 1):
        for z in (12.6, 15.4, 18.2):
            m.box((s * 5.22, 6.9, z), (0.16, 1.3, 1.3), "warm")
            m.tube([(s * 5.3, 6.2, z - 0.7), (s * 5.3, 7.6, z - 0.7), (s * 5.3, 7.6, z + 0.7), (s * 5.3, 6.2, z + 0.7)], 0.1, "gold", 5, closed=True)
        for i in range(6):
            m.tube([(s * 5.2, 8.9, 10.8 + i * 1.85), (s * 5.2, 10.1, 10.8 + i * 1.85)], [0.14, 0.1], "wood", 5, caps=False)
        m.tube([(s * 5.2, 10.15, 10.5), (s * 5.2, 10.15, 20.4)], 0.17, "wood", 6)
        lantern(m, s * 4.9, 10.3, 20.4, 1.35)
    lantern(m, 0, 10.4, 20.5, 1.7)
    wheel = Vector((0, 10.3, 11.8))
    m.tube(circle(wheel, 0.95, 14, "z"), 0.12, "wood_dark", 6, closed=True)
    for i in range(4):
        d = Vector((math.cos(i / 4 * math.pi), math.sin(i / 4 * math.pi), 0)) * 1.35
        m.tube([wheel - d, wheel + d], 0.07, "wood", 5)
    m.box((0, 9.4, 12.1), (0.5, 1.6, 0.4), "wood_dark", chamfer=0.06)
    # Нос: бушприт, змей, якоря.
    m.tube([(0, 6.4, -18), (0, 10.8, -28.5)], [0.55, 0.22], "wood", 8)
    neck = spline([(0, 3.2, -19.0), (0, 4.6, -21.6), (0, 6.6, -22.6), (0, 8.1, -23.8), (0, 7.8, -25.9)], 12)
    m.tube(neck, [1.0, 1.0, 0.95, 0.9, 0.84, 0.78, 0.76, 0.78, 0.86, 0.84, 0.62, 0.3], "gold", 10)
    for i in range(1, 9):
        p = Vector(neck[i])
        m.tube([p + Vector((0, 0.35, 0.55)), p + Vector((0, 0.95, 1.35))], [0.32, 0.03], "sail_red", 5)
    for s in (-1, 1):
        m.blob((s * 0.66, 8.3, -24.4), (0.26, 0.3, 0.3), "red_lamp", 2)
        m.tube([(s * 0.45, 8.6, -23.6), (s * 1.1, 9.4, -23.0), (s * 1.2, 10.0, -22.4)], [0.24, 0.14, 0.03], "v_white", 6)
        x = beam(edge, -13).x + 0.45
        m.tube([(s * (x - 0.25), 4.6, -13), (s * x, 1.6, -13)], 0.13, "iron", 6)
        m.tube([(s * x, y, z) for y, z in ((2.4, -14.1), (1.6, -13.7), (1.3, -13), (1.6, -12.3), (2.4, -11.9))], [0.05, 0.16, 0.2, 0.16, 0.05], "iron", 6)
    # Мачты: реи, надутые паруса с красными полосами, марсы, ванты.
    for z, top, sails in ((-8, 33, ((9.5, 8.4, 15.5), (19, 7, 12.8), (27, 4.4, 9))), (5.5, 29, ((9.8, 7.6, 14), (18.6, 6.2, 11)))):
        m.tube([(0, 3.5, z), (0, top * 0.6, z), (0, top, z)], [0.72, 0.55, 0.26], "wood", 9)
        for y in (7, 12, 17):
            m.lathe((0, y, z), [(0.78, 0), (0.78, 0.35)], "rope", 9)
        for y, h, w in sails:
            for yy, ww in ((y, w), (y + h, w * 0.88)):
                m.tube([(-ww / 2 - 0.9, yy, z - 0.8), (0, yy, z - 0.8), (ww / 2 + 0.9, yy, z - 0.8)], [0.12, 0.27, 0.12], "wood", 6)

            def cloth_at(u, t):
                wide = w * (0.88 + 0.12 * t)
                puff = max(0, math.sin(t * math.pi)) ** 0.8 * (1 - (2 * u - 1) ** 2 * 0.55)
                return ((u - 0.5) * wide, y + h * (1 - t), z - 0.9 - 2.3 * puff)

            for a in range(5):
                m.sheet([[cloth_at((a + c / 2) / 5, r / 5) for c in range(3)] for r in range(6)], "sail" if a % 2 == 0 else "sail_red")
        m.lathe((0, top - 3.4, z), [(0.7, 0), (1.3, 0.35), (1.45, 0.5), (1.45, 1.5), (1.6, 1.55), (1.6, 1.75)], "wood_dark", 12)
        head = Vector((0, top - 3.4, z))
        for s in (-1, 1):
            feet = [beam(edge, z + dz) for dz in (-1.6, 0.2, 2.0, 3.8)]
            feet = [Vector((s * (f.x + 0.15), f.y + 0.2, f.z)) for f in feet]
            for f in feet:
                m.tube([f, head], 0.07, "rope", 3, caps=False)
            for k in range(1, 8):
                m.tube([f.lerp(head, k / 10.5) for f in (feet[0], feet[3])], 0.045, "rope", 3, caps=False)
    for a, b in (((0, 10.6, -28), (0, 31, -8)), ((0, 9.4, -25), (0, 23, -8)), ((0, 31, -8), (0, 26, 5.5)), ((0, 27, 5.5), (0, 10.2, 20))):
        m.tube([a, b], 0.06, "rope", 3, caps=False)
    m.tube([(0, 28, -8), (0, 34.6, -8)], 0.14, "wood", 6)
    m.blob((0, 34.7, -8), (0.3, 0.3, 0.3), "gold", 1)
    m.sheet([[(0.1 + 5.2 * c / 8, 34.2 - 3.6 * k - 0.05 * c, -8 + 0.5 * math.sin(c * 0.95)) for c in range(9)] for k in (0, 0.33, 0.66, 1)], "black")
    for s in (-1, 1):  # эмблема: скрещённые удочки
        for o in (-0.62, 0.62):
            m.tube([(2.6 - s * 1.35, 31.2, -8 + o), (2.6 + s * 1.35, 33.6, -8 + o)], 0.1, "v_white", 4)
    for x, z in ((-2.6, -2.5), (2.4, -1.6), (3.0, 9.0)):  # бочки на палубе
        m.lathe((x, 4.2, z), [(0.6, 0), (0.78, 0.7), (0.78, 1.0), (0.6, 1.7)], "wood", 9)
        m.lathe((x, 4.65, z), [(0.79, 0), (0.8, 0.16)], "iron", 9)
        m.lathe((x, 5.3, z), [(0.75, 0), (0.72, 0.16)], "iron", 9)
    m.finish(view=(1, 0.25, -0.9), angle=42)


# --- Гидроцикл и плот -----------------------------------------------------------------


def rider(m, at, lean=0.25):
    """Ездок: шлем с визором, спасжилет, шорты, босые ноги. at — точка сиденья."""
    o = Vector(at)

    def w(x, y, z):
        return o + Vector((x, y * math.cos(lean), z - y * math.sin(lean)))

    m.fuse("r_vest", [(w(0, 0.75, 0), (0.52, 0.56, 0.4)), (w(0, 0.35, 0.05), (0.44, 0.4, 0.38))], [], 0.07, 4, 360)
    for y in (0.5, 0.86):  # ремни жилета
        c = w(0, y, 0)
        m.tube(circle(c, 0.54, 14, "y", 0.8), 0.05, "carbon", 5, closed=True)
        m.box(c + Vector((0, 0, -0.45)), (0.22, 0.13, 0.08), "v_yellow", chamfer=0.02)
    for s in (-1, 1):
        sh, el, ha = w(s * 0.46, 1.08, 0), w(s * 0.86, 0.62, -0.55), Vector((s * 0.86, 2.14, -1.3))
        m.tube([sh, sh.lerp(el, 0.5), el], [0.22, 0.2, 0.17], "r_shirt", 8)
        m.tube([el, el.lerp(ha, 0.6), ha], [0.165, 0.14, 0.12], "skin", 8)
        m.blob(ha, (0.17, 0.16, 0.19), "carbon", 2)
        hip, knee, foot = o + Vector((s * 0.28, 0.12, 0.1)), o + Vector((s * 0.72, -0.05, -0.85)), o + Vector((s * 0.9, -0.72, -0.35))
        m.tube([hip, hip.lerp(knee, 0.6), knee], [0.3, 0.27, 0.23], "r_short", 8)
        m.tube([knee, knee.lerp(foot, 0.5), foot], [0.19, 0.18, 0.13], "skin", 8)
        m.blob(foot + Vector((0, -0.06, -0.15)), (0.16, 0.12, 0.3), "skin", 2)
    head = w(0, 1.62, -0.1)
    m.tube([w(0, 1.15, 0), head], 0.2, "skin", 8)
    m.blob(head + Vector((0, 0.08, 0)), (0.47, 0.48, 0.5), "r_helmet", 3)
    m.blob(head + Vector((0, 0.02, -0.14)), (0.45, 0.3, 0.45), "g_blue", 2)
    m.tube([head + Vector((math.sin(a) * 0.47, 0.32, -math.cos(a) * 0.47)) for a in [-1.5 + 3.0 * i / 8 for i in range(9)]], 0.055, "v_white", 5)
    m.tube([head + Vector((0, 0.1, 0.46)), head + Vector((0, 0.56, 0.1)), head + Vector((0, 0.48, -0.32))], [0.05, 0.09, 0.05], "v_yellow", 6)


def jet_ski():
    """Гидроцикл 7×2.7 с ездоком: острый нос, капот, ветровик, зеркала, подножки, водомёт."""
    m = Model("sea", "jet_ski", 1024, seed=84, bevel=0.03)
    low = [(-3.6, 0.75, 0.1, 0.12, 0.2), (-2.9, 0.55, 0.75, 0.3, 0.7), (-1.4, 0.3, 1.2, 0.35, 0.8), (1.0, 0.22, 1.28, 0.36, 0.76), (2.9, 0.2, 1.1, 0.35, 0.6), (3.2, 0.2, 0.95, 0.3, 0.45)]
    loft(m, low, "v_white", 13, 18, power=2.9)
    loft(m, low, "v_red", 11, 4, (-34, -4), 0.03, (0.04, 0.97), power=2.9)
    loft(m, low, "v_red", 11, 4, (214, 184), 0.03, (0.04, 0.97), power=2.9)
    loft(m, low, "carbon", 12, 12, (-3, 183), 0.02, (0.05, 0.98), power=2.9)
    line = spline(low, 14)
    for s in (-1, 1):  # отбойник, подножки
        m.tube([(s * (w + 0.03), y, z) for z, y, w, _, _ in line], 0.09, "v_yellow", 6)
        m.box((s * 0.98, 0.66, 0.5), (0.34, 0.12, 2.9), "carbon", chamfer=0.04)
        for i in range(6):
            m.box((s * 0.98, 0.74, -0.7 + i * 0.48), (0.3, 0.05, 0.12), "v_yellow")
    hood = [(-3.35, 0.95, 0.12, 0.1, 0.2), (-2.6, 0.95, 0.62, 0.42, 0.4), (-1.6, 1.05, 0.74, 0.72, 0.5), (-0.9, 1.1, 0.62, 0.72, 0.5), (-0.4, 1.05, 0.45, 0.5, 0.5)]
    loft(m, hood, "v_red", 11, 16)
    loft(m, hood, "v_white", 9, 5, (70, 110), 0.03, (0.08, 0.7))
    loft(m, hood, "carbon", 5, 4, (30, 60), 0.035, (0.3, 0.55))
    loft(m, hood, "carbon", 5, 4, (150, 120), 0.035, (0.3, 0.55))
    seat = [(-0.75, 1.0, 0.3, 0.45, 0.5), (0.2, 1.05, 0.42, 0.42, 0.6), (1.3, 1.05, 0.46, 0.4, 0.6), (1.6, 1.1, 0.46, 0.55, 0.6), (2.6, 1.05, 0.38, 0.45, 0.6), (2.9, 0.95, 0.2, 0.2, 0.4)]
    loft(m, seat, "seat", 12, 14)
    loft(m, seat, "v_red", 9, 3, (-20, 12), 0.03, (0.1, 0.92))
    loft(m, seat, "v_red", 9, 3, (200, 168), 0.03, (0.1, 0.92))
    m.sheet([[(x, 1.75 + 0.5 * r - 0.24 * abs(x), -1.75 + 0.35 * r + 0.5 * x * x) for x in (-0.55, -0.28, 0, 0.28, 0.55)] for r in (0, 0.5, 1)], "g_blue")
    m.tube([(0, 1.6, -1.1), (0, 2.0, -1.25)], [0.24, 0.16], "carbon", 8)
    m.tube([(-0.98, 2.16, -1.24), (-0.5, 2.06, -1.36), (0, 2.02, -1.36), (0.5, 2.06, -1.36), (0.98, 2.16, -1.24)], 0.085, "chrome", 7)
    for s in (-1, 1):
        m.tube([(s * 0.72, 2.11, -1.32), (s * 1.06, 2.19, -1.22)], 0.13, "carbon", 8)
        m.box((s * 1.12, 1.55, -1.75), (0.36, 0.26, 0.2), "v_red", Matrix.Rotation(s * 0.4, 3, "Y"), chamfer=0.06)
        m.tube([(s * 0.6, 1.3, -1.75), (s * 1.1, 1.5, -1.72)], 0.05, "carbon", 5)
        m.blob((s * 0.34, 1.18, -2.8), (0.17, 0.12, 0.14), "warm", 2)
        m.tube([(s * 0.5, 0.45, 3.0), (s * 0.5, 0.95, 3.25), (0, 1.0, 3.3)], 0.06, "chrome", 6)
    m.tube([(0, 0.0, 3.0), (0, 0.0, 3.5)], [0.34, 0.27], "chrome", 10)
    m.tube([(0, 0.0, 3.48), (0, 0.0, 3.53)], 0.2, "black", 10)
    rider(m, (0, 1.5, 0.75))
    m.finish(view=(1, 0.5, -1), angle=42)


def life_raft():
    """Плот радиусом 3.8: две камеры со швами и клапанами, полосатый тент, леер, припасы, весло."""
    m = Model("sea", "life_raft", 1024, seed=85, bevel=0.03)
    for y, mat in ((0.2, "v_orange"), (1.08, "v_yellow")):
        m.tube(circle((0, y, 0), 3, 28), 0.72, mat, 11, closed=True)
        for k in range(8):  # швы камер
            d = Vector((math.cos(k / 8 * TAU), 0, math.sin(k / 8 * TAU)))
            m.tube([d * (3 + 0.735 * math.cos(b)) + Vector((0, y + 0.735 * math.sin(b), 0)) for b in [-1.7 + 3.4 * i / 6 for i in range(7)]], 0.035, "v_white", 3, caps=False)
    for k in range(8):  # нашивки и петли леера
        q = Matrix.Rotation(-(k + 0.5) / 8 * TAU, 3, "Y")
        m.box(q @ Vector((3.72, 1.1, 0)), (0.08, 0.34, 0.8), "chrome", q)
        m.box(q @ Vector((3.74, 0.64, 0)), (0.14, 0.24, 0.34), "v_red", q)
    m.tube([(math.cos(k / 40 * TAU) * 3.86, 0.64 - 0.2 * abs(math.sin(k / 40 * TAU * 4)), math.sin(k / 40 * TAU) * 3.86) for k in range(40)], 0.07, "rope", 4, closed=True)
    m.lathe((0, -0.15, 0), [(2.9, 0), (2.9, 0.25)], "v_yellow", 24)
    arch = [i / 14 * math.pi for i in range(15)]
    for z in (-0.5, 2.3):
        m.tube([(math.cos(a) * 2.75, 1.25 + math.sin(a) * 3.0, z) for a in arch], 0.17, "v_yellow", 8)
    for z0, z1, mat in ((-0.5, 0.45, "v_orange"), (0.45, 1.35, "v_white"), (1.35, 2.3, "v_orange")):
        m.sheet([[(math.cos(a) * 2.8, 1.3 + math.sin(a) * 3.05 - 0.09 * math.sin((z + 0.5) / 2.8 * math.pi), z) for a in arch] for z in (z0, (z0 + z1) / 2, z1)], mat)
    m.sheet([[(math.cos(a) * 2.72 * k, 1.3 + math.sin(a) * 2.95 * k, 2.32 + 0.45 * (1 - k)) for a in arch] for k in (1, 0.6, 0.22)], "v_orange")
    for s in (-1, 1):  # откинутый полог и клапаны
        m.tube([(s * 2.55, 1.6, -0.6), (s * 2.35, 2.7, -0.72), (s * 1.7, 3.55, -0.66)], [0.24, 0.2, 0.12], "v_white", 8)
        m.lathe((s * 2.2, 1.72, -2.05), [(0.16, 0), (0.16, 0.1), (0.09, 0.14), (0.09, 0.24)], "v_white", 9)
    q = Matrix.Rotation(0.3, 3, "Y")
    m.box((-1.1, 0.75, -1.2), (1.35, 1.2, 1.3), "crate", q, chamfer=0.05)
    for dy in (-0.5, 0.5):
        m.box((-1.1, 0.75 + dy, -1.2), (1.45, 0.18, 1.4), "wood_dark", q, chamfer=0.04)
    m.lathe((1.1, 0.15, -1.1), [(0.45, 0), (0.58, 0.3), (0.58, 1.1), (0.45, 1.4), (0.16, 1.42), (0.16, 1.56)], "v_blue", 14)
    for y in (0.65, 1.1):
        m.lathe((1.1, y, -1.1), [(0.61, 0), (0.61, 0.1)], "v_white", 14)
    m.box((0.2, 0.55, 0.5), (1.5, 0.8, 0.9), "v_red", Matrix.Rotation(-0.4, 3, "Y"), chamfer=0.12)
    m.box((0.2, 0.98, 0.5), (0.5, 0.08, 0.5), "v_white", Matrix.Rotation(-0.4, 3, "Y"), chamfer=0.02)
    m.tube([(-3.1, 1.95, -1.7), (1.5, 2.0, -2.7)], 0.075, "wood_white", 7)
    m.blob((2.1, 2.02, -2.83), (0.75, 0.08, 0.3), "v_orange", 2)
    m.tube([(0, 4.2, 0.9), (0, 5.7, 0.9)], 0.06, "chrome", 6)
    m.blob((0, 5.75, 0.9), (0.16, 0.16, 0.16), "red_lamp", 2)
    m.sheet([[(0.05 + c * 0.3, 5.6 - k - 0.03 * c, 0.9 + 0.14 * math.sin(c * 1.3)) for c in range(6)] for k in (0, 0.45, 0.9)], "flag_red")
    m.finish(view=(0.8, 0.5, -1), angle=45)


# --- У пирса --------------------------------------------------------------------------


def rowing_boat():
    """Гребная лодка 3.3×8.4: обшивка внакрой, банки, вёсла в уключинах, сеть, фонарь, ведро."""
    m = Model("sea", "rowing_boat", 1024, seed=201, bevel=0.03)
    n, cols = 15, 6
    outer, inside = [], []
    for i in range(n):
        t = i / (n - 1)
        z = -4.2 + 8.4 * t
        w = 1.62 * math.sin(min(1, t / 0.55) * math.pi / 2) ** 0.75 * (1 - 0.28 * max(0, (t - 0.55) / 0.45) ** 2) + 0.03
        top = 1.05 + 0.75 * (1 - t) ** 3 + 0.25 * t ** 3
        low = -0.5 + 0.55 * (1 - min(1, t / 0.3)) ** 2
        a, b = [], []
        for c in range(cols + 1):
            g = c / cols * math.pi / 2
            x, y = math.sin(g) ** 0.72 * w, (1 - math.cos(g))
            a.append(Vector((x + 0.05 * (c % 2), low + y * (top - low), z)))  # доски внакрой
            b.append(Vector((max(0, x - 0.13), low + 0.14 + y * (top - low - 0.14), z + (0.14 if i == 0 else -0.14 if i == n - 1 else 0))))
        outer.append(a)
        inside.append(b)
    k = cols + 1
    for grid, mat, flip in ((outer, "hull_blue", False), (inside, "deck", True)):
        for s in (1, -1):
            verts = [Vector((p.x * s, p.y, p.z)) for r in grid for p in r]
            faces = [(i * k + c, i * k + c + 1, (i + 1) * k + c + 1, (i + 1) * k + c) for i in range(n - 1) for c in range(cols)]
            f = faces[(n // 2) * cols + cols - 1]
            out = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).x * s > 0
            if out == flip:
                faces = [tuple(reversed(q)) for q in faces]
            m.add(verts, faces, mat, [(v.z, v.y * 3, v.x) for v in verts], 0)
    m.box((0, 0.42, 4.12), (0.1, 0.1, 0.1), "hull_blue")
    for s in (1, -1):  # транец
        r = outer[-1]
        verts = [Vector((p.x * s, p.y, p.z + dz)) for dz in (0.0, -0.14) for p in r] + [Vector((0, p.y, p.z + dz)) for dz in (0.0, -0.14) for p in r]
        faces = []
        for c in range(cols):
            faces += [(2 * k + c, c, c + 1, 2 * k + c + 1), (3 * k + c + 1, k + c + 1, k + c, 3 * k + c)]
        nrm = (verts[c] - verts[2 * k + c]).cross(verts[c + 1] - verts[c])
        if nrm.z < 0:
            faces = [tuple(reversed(q)) for q in faces]
        m.add(verts, faces, "hull_blue", [(v.x, v.y, 0) for v in verts], 0)
        m.tube([(p[-1].x * s, p[-1].y + 0.02, p[-1].z) for p in outer], 0.12, "wood_white", 7)
        m.tube([(p[2].x * s * 1.02, p[2].y, p[2].z) for p in outer[2:]], 0.05, "wood_white", 5)
    m.tube([(-outer[-1][-1].x, 1.32, 4.15), (outer[-1][-1].x, 1.32, 4.15)], 0.12, "wood_white", 7)
    m.tube([(0, 1.8, -4.2), (0, 0.9, -4.42), (0, -0.05, -4.1), (0, -0.55, -2.6), (0, -0.58, 4.0)], 0.12, "wood_white", 6)
    # Настил выше уровня моря: вода в Roblox — сплошная плоскость и проходит сквозь корпус.
    deck = 0.34

    def half(z):  # ширина лодки внутри на высоте настила
        i = min(n - 2, max(0, int((z + 4.2) / 8.4 * (n - 1))))
        def wide(row):
            for p, q in zip(row, row[1:]):
                if q.y >= deck:
                    return p.x + (q.x - p.x) * max(0, (deck - p.y) / max(1e-6, q.y - p.y))
            return row[-1].x
        t = (z - inside[i][0].z) / (inside[i + 1][0].z - inside[i][0].z)
        return wide(inside[i]) + (wide(inside[i + 1]) - wide(inside[i])) * min(1, max(0, t))

    rows = [-4.05 + 8.13 * i / 24 for i in range(25)]
    verts = [Vector((s * (half(z) + 0.06), deck - 0.05, z)) for z in rows for s in (-1, 1)]
    faces = [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(24)]
    m.add(verts, faces, "wood_dark", [(v.x, v.z, 0) for v in verts], 0)
    for i in range(17):
        z = -3.6 + 7.6 * i / 16
        w = min(half(z - 0.2), half(z + 0.2))
        m.box((0, deck - 0.03, z), (2 * w, 0.08, 0.44), "oak", chamfer=0.015)
    for z, w in ((-2.2, 2.1), (0.1, 2.95), (2.5, 2.7)):
        m.box((0, 0.62, z), (w, 0.14, 0.75), "oak", chamfer=0.03)
    for i in range(8):  # шпангоуты
        for s in (-1, 1):
            m.tube([(p.x * s * 0.985, p.y + 0.02, p.z) for p in inside[2 + int(i * 1.4)][1:]], 0.05, "wood_dark", 4)
    for s in (-1, 1):  # вёсла лежат в уключинах
        a, b = Vector((s * 0.55, 1.25, 3.3)), Vector((s * 1.75, 1.6, -0.6))
        m.tube([(s * 1.6, 1.08, 0.0), (s * 1.6, 1.42, 0.0)], 0.05, "brass", 6)
        m.tube(circle((s * 1.58, 1.52, 0.0), 0.15, 9, "z"), 0.035, "brass", 5, closed=True)
        d = (b - a).normalized()
        m.tube([a, b], 0.075, "wood_white", 7)
        m.tube([b, b + d * 0.35, b + d * 1.3, b + d * 1.45], [0.08, 0.14, 0.17, 0.06], "v_red", 8)
        m.tube([a - d * 0.05, a - d * 0.5], [0.095, 0.085], "carbon", 7)
    m.blob((0.1, 0.62, 3.35), (0.85, 0.42, 0.5), "wet_net", 3, 0.25, 2.0, flat_below=0.1)
    for i in range(5):  # поплавки сети
        m.blob((0.1 + math.cos(i * 1.3) * 0.65, 0.9 + 0.08 * math.sin(i * 2), 3.3 + math.sin(i * 1.3) * 0.36), (0.16, 0.13, 0.13), "v_orange", 2)
    m.lathe((-0.6, 0.36, 1.3), [(0.3, 0), (0.4, 0.62), (0.44, 0.64), (0.44, 0.7)], "steel", 12)
    m.lathe((-0.6, 1.04, 1.3), [(0.38, 0), (0.38, 0.05)], "v_teal", 12)
    lantern(m, 0, 1.5, -3.5, 0.7)
    m.tube([(0.5 + math.cos(j * 0.7) * (0.5 - 0.02 * j), 0.42 + 0.02 * j, -1.1 + math.sin(j * 0.7) * (0.42 - 0.02 * j)) for j in range(20)], 0.06, "rope", 5)
    m.finish(view=(1, 0.65, -0.9), angle=42)


def mooring_posts():
    """Две причальные сваи в (±3.2) с канатом, кранцем, кругом и ракушками. Верх 3.9 и 4.6."""
    m = Model("sea", "mooring_posts", 1024, seed=202, bevel=0.04)
    r = m.rng
    for x, top in ((-3.2, 3.9), (3.2, 4.6)):
        m.tube([(x, -7, 0.1), (x, 0, 0.05), (x, top - 0.55, 0), (x, top - 0.12, 0), (x, top, 0)], [0.72, 0.66, 0.6, 0.6, 0.5], "wood_wet", 12, jitter=0.05)
        m.lathe((x, top - 0.8, 0), [(0.68, 0), (0.7, 0.05), (0.7, 0.3), (0.66, 0.34)], "iron", 12)
        for i in range(4):
            d = Vector((math.cos(i * 1.57), 0, math.sin(i * 1.57)))
            m.bolt(Vector((x, top - 0.63, 0)) + d * 0.7, d, 0.1)
        for k in range(5):  # витки каната
            m.tube([p + Vector((0, 0.05 * math.sin(i / 14 * TAU + k), 0)) for i, p in enumerate(circle((x, 1.7 + k * 0.17, 0), 0.72, 14))], 0.1, "rope", 4, closed=True)
        for _ in range(9):  # ракушки у воды
            a, y = r.uniform(0, TAU), r.uniform(-0.9, 0.55)
            d, w = Vector((math.cos(a), 0.2, math.sin(a))), r.uniform(0.09, 0.19)
            p = Vector((x + math.cos(a) * 0.68, y, math.sin(a) * 0.68))
            m.tube([p, p + d * w, p + d * w * 1.5], [w, w * 0.7, w * 0.3], "barnacle", 5)
        for k in range(6):  # водоросли
            d, c = Vector((math.cos(k / 6 * TAU + 0.3), 0, math.sin(k / 6 * TAU + 0.3))), Vector((x, 0, 0))
            m.strip([c + d * 0.66 + Vector((0, 0.4, 0)), c + d * 0.9 + Vector((0.05, -0.1, 0)), c + d + Vector((0.1, -1.0, 0.1))], [0.3, 0.42, 0.12], d.cross(Vector((0, 1, 0))).cross(d) + d, "kelp", flat=True)
    m.tube([(-3.2 + 6.4 * t, 2.2 - 1.35 * math.sin(t * math.pi) + 0.35 * t, 0.66) for t in [i / 16 for i in range(17)]], 0.115, "rope", 7)
    m.tube([(-3.2, 2.1, 0.7), (-3.1, 1.2, 1.4), (-2.8, 0.25, 2.4), (-2.6, 0.05, 3.2)], 0.09, "rope", 6)
    m.tube([(3.2, 1.75, -0.7), (3.2, 1.1, -0.95)], 0.05, "rope", 5)
    m.tube([(3.2, 1.15, -0.95), (3.2, 0.95, -0.95), (3.2, 0.1, -0.95), (3.2, -0.1, -0.95)], [0.12, 0.34, 0.34, 0.12], "v_orange", 10)
    m.tube(circle((3.2, 3.05, 0.86), 0.75, 16, "z"), 0.2, "v_red", 7, closed=True)
    for k in range(4):
        a = k / 4 * TAU + 0.4
        m.tube([(3.2 + math.cos(a + d) * 0.75, 3.05 + math.sin(a + d) * 0.75, 0.86) for d in (-0.2, 0, 0.2)], 0.225, "v_white", 8)
    m.finish(view=(0.6, 0.3, 1), angle=42)


def lobster_pots():
    """Три ловушки для омаров на плотике: рейки, сетка, буйки, бухта каната; наверху сам омар."""
    m = Model("sea", "lobster_pots", 1024, seed=203, bevel=0.03)
    for i in range(5):
        m.box((0, 0.16, -1.8 + i * 0.9), (5.4, 0.26, 0.78), "wood_wet", chamfer=0.04, warp=0.02)
    for x in (-2.0, 2.0):
        m.tube([(x, -0.15, -2.3), (x, -0.15, 2.3)], 0.4, "v_blue", 10)

    def pot(at, turn, k=1.0):
        q, o = Matrix.Rotation(turn, 3, "Y"), Vector(at)

        def w(*p):
            return o + q @ (Vector(p) * k)

        for z in (-1.45, 0, 1.45):
            m.tube([w(math.cos(i / 9 * math.pi) * 0.95, 0.12 + math.sin(i / 9 * math.pi) * 1.25, z) for i in range(10)], 0.1 * k, "crate", 5)
            m.box(w(0, 0.08, z), (2.1 * k, 0.16 * k, 0.2 * k), "crate", q)
        for i in range(9):
            a = i / 8 * math.pi
            m.box(w(math.cos(a) * 1.03, math.sin(a) * 1.33 + 0.12, 0), (0.09 * k, 0.24 * k, 3.1 * k), "crate", q @ Matrix.Rotation(a, 3, "Z"))
        for z in (-1.45, 1.45):  # сетка на торцах
            for i in range(1, 8):
                x = -0.95 + i * 0.2375
                m.tube([w(x, 0.14, z), w(x, 0.12 + 1.25 * math.sqrt(1 - (x / 0.95) ** 2), z)], 0.028 * k, "wet_net", 3, caps=False)
            for y in (0.4, 0.68, 0.96):
                h = 0.95 * math.sqrt(1 - ((y - 0.12) / 1.25) ** 2)
                m.tube([w(-h, y, z), w(h, y, z)], 0.028 * k, "wet_net", 3, caps=False)
        m.tube([w(*p) for p in circle((0, 0.68, -1.5), 0.4, 10, "z")], 0.07 * k, "v_orange", 5, closed=True)

    pot((-1.2, 0.3, 0.1), 0.12)
    pot((1.3, 0.3, 0.0), -0.1)
    pot((0.05, 1.62, 0.1), 0.5, 0.92)
    c = Vector((0.1, 2.98, -0.35))  # омар

    def at(*p):
        return c + Vector(p)

    m.fuse("v_crab", [(at(0, 0.12, 0), (0.3, 0.26, 0.5))], [[(at(0, 0.1, 0.4), 0.24), (at(0, 0.06, 0.8), 0.2), (at(0, -0.05, 1.15), 0.14)]], 0.045, 3, 260)
    for s in (-1, 1):
        m.tube([at(s * 0.24, 0.1, -0.3), at(s * 0.6, 0.2, -0.55), at(s * 0.55, 0.34, -0.95)], [0.09, 0.09, 0.1], "v_crab", 7)
        for o in (-0.1, 0.1):
            m.blob(at(s * 0.55 + o, 0.42, -1.2), (0.12, 0.13, 0.28), "v_crab", 2)
        m.tube([at(s * 0.12, 0.3, -0.42), at(s * 0.14, 0.48, -0.5)], 0.04, "v_crab", 5)
        m.blob(at(s * 0.14, 0.52, -0.52), (0.09, 0.09, 0.09), "v_white", 1)
        m.blob(at(s * 0.145, 0.53, -0.59), (0.045, 0.055, 0.04), "black", 1)
        m.tube([at(s * 0.08, 0.2, -0.5), at(s * 0.4, 0.7, -1.0), at(s * 0.8, 0.75, -1.3)], [0.03, 0.022, 0.01], "v_red", 4)
        for i in range(3):
            m.tube([at(s * 0.24, 0.05, -0.1 + i * 0.2), at(s * 0.5, 0.12, -0.1 + i * 0.25), at(s * 0.62, -0.08, -0.1 + i * 0.28)], [0.045, 0.04, 0.02], "v_crab", 4)
        m.blob(at(s * 0.13, -0.08, 1.28), (0.12, 0.05, 0.16), "v_crab", 1)
    for x, z, a, b in ((-2.5, -1.7, "v_red", "v_white"), (2.55, 1.6, "v_yellow", "v_blue"), (-2.35, 1.9, "v_orange", "v_white")):
        m.lathe((x, 0.3, z), [(0.12, 0), (0.32, 0.15), (0.38, 0.45)], a, 10)
        m.lathe((x, 0.75, z), [(0.38, 0), (0.37, 0.3)], b, 10)
        m.lathe((x, 1.05, z), [(0.37, 0), (0.28, 0.35), (0.07, 0.5), (0.07, 0.95)], a, 10)
    m.tube([(2.2 + math.cos(j * 0.62) * (0.62 - 0.012 * j), 0.36 + 0.016 * j, -1.7 + math.sin(j * 0.62) * (0.62 - 0.012 * j)) for j in range(22)], 0.08, "rope", 4)
    m.finish(view=(1, 0.5, -1), angle=42)


def sea_crates():
    """Плавучий груз: два ящика, бочка на боку, сундучок с золотом, сеть с поплавками, краб на доске."""
    m = Model("sea", "sea_crates", 1024, seed=204, bevel=0.04)

    def crate(c, size, q):
        c, h = Vector(c), size / 2
        m.box(c, (size, size, size), "crate_side", q)
        for ax in range(3):  # рама по рёбрам
            for u in (-1, 1):
                for v in (-1, 1):
                    p, dims = [0, 0, 0], [0.24, 0.24, 0.24]
                    p[(ax + 1) % 3], p[(ax + 2) % 3], dims[ax] = u * h, v * h, size + 0.26
                    m.box(c + q @ Vector(p), dims, "wood", q)
        for u in (-1, 1):  # косые доски
            m.box(c + q @ Vector((u * (h + 0.03), 0, 0)), (0.12, size * 1.28, 0.26), "wood", q @ Matrix.Rotation(0.785 * u, 3, "X"))
            m.box(c + q @ Vector((0, 0, u * (h + 0.03))), (0.26, size * 1.28, 0.12), "wood", q @ Matrix.Rotation(0.785, 3, "Z"))
            for v in (-1, 1):
                for z in (-1, 1):
                    m.nail(c + q @ Vector((u * h * 0.96, v * h * 0.96, z * (h + 0.12))), q @ Vector((0, 0, z)), 0.07)

    q1 = Matrix.Rotation(0.18, 3, "Z") @ Matrix.Rotation(0.3, 3, "Y")
    crate((-1.3, 0.35, 0.2), 2.0, q1)
    crate((1.3, 0.25, 1.3), 1.5, Matrix.Rotation(-0.3, 3, "X") @ Matrix.Rotation(-0.5, 3, "Y"))
    o, axis = Vector((1.4, 0.3, -1.1)), Vector((0.87, 0.08, -0.48)).normalized()
    prof = [(-1.25, 0.66), (-1.2, 0.72), (-0.6, 0.88), (0, 0.94), (0.6, 0.88), (1.2, 0.72), (1.25, 0.66)]
    m.tube([o + axis * a for a, _ in prof], [r for _, r in prof], "wood", 14)
    for a, r in ((-0.95, 0.83), (-0.4, 0.94), (0.4, 0.94), (0.95, 0.83)):
        m.tube([o + axis * (a - 0.09), o + axis * (a + 0.09)], r, "iron", 14)
    for s in (-1, 1):
        m.tube([o + axis * s * 1.22, o + axis * s * 1.27], 0.56, "wood_dark", 12)
    c = Vector((-1.35, 1.75, 0.1))  # сундучок
    m.box(c, (1.35, 0.6, 0.95), "wood_red", q1, chamfer=0.05)
    m.blob(c + q1 @ Vector((0, 0.3, 0)), (0.58, 0.24, 0.4), "gold", 3, 0.25, 4.0)
    lid = q1 @ Matrix.Rotation(1.35, 3, "X")
    hinge = c + q1 @ Vector((0, 0.32, 0.46))
    m.tube([hinge + lid @ Vector((x, 0, -0.42)) for x in (-0.68, 0.68)], 0.44, "wood_red", 12)
    for x in (-0.5, 0, 0.5):
        m.box(c + q1 @ Vector((x, 0, 0)), (0.16, 0.66, 1.02), "gold", q1, chamfer=0.03)
        m.tube([hinge + lid @ Vector((x + d, 0, -0.42)) for d in (-0.08, 0.08)], 0.48, "gold", 12)
    for i in range(7):  # монеты
        p = c + q1 @ Vector((math.cos(i * 2.4) * 0.36, 0.5 + 0.02 * i, math.sin(i * 2.4) * 0.24))
        m.tube([p, p + Vector((0.01, 0.04, 0.02))], 0.12, "gold", 8)
    m.blob((0.55, 0.35, -0.2), (0.62, 0.5, 0.62), "wet_net", 3, 0.3, 2.2)
    for p in ((0.4, 0.85, -0.5), (0.0, 0.6, -1.0), (0.95, 0.75, 0.15)):
        m.blob(p, (0.21, 0.17, 0.17), "v_orange", 2)
    m.tube([(-2.6, 0.7, 0.6), (-1.4, 0.05, -1.5), (0.2, 0.15, -2.0), (2.3, 0.2, -1.9), (2.7, 0.1, 0.4), (1.7, 0.2, 2.5), (-0.5, 0.1, 2.0), (-2.4, 0.2, 1.7)], 0.09, "rope", 6, closed=True)
    m.box((-0.2, 0.05, 2.7), (3.6, 0.18, 0.6), "wood_wet", Matrix.Rotation(0.25, 3, "Y"), chamfer=0.03, warp=0.03)
    c = Vector((-1.2, 0.34, 2.95))  # краб
    m.blob(c, (0.26, 0.13, 0.2), "v_crab", 2)
    for s in (-1, 1):
        m.tube([c + Vector((s * 0.2, 0, -0.1)), c + Vector((s * 0.36, 0.06, -0.24))], 0.045, "v_crab", 5)
        m.blob(c + Vector((s * 0.36, 0.1, -0.32)), (0.1, 0.08, 0.13), "v_crab", 1)
        m.blob(c + Vector((s * 0.09, 0.17, -0.12)), (0.05, 0.07, 0.05), "black", 1)
    m.finish(view=(0.9, 0.6, -1), angle=42)


def weed_mat():
    """Ковёр на воде радиусом около 4: листья кувшинок, цветы, ленты водорослей с пузырями, лягушка."""
    m = Model("sea", "weed_mat", 1024, seed=205, bevel=0.02)
    r = m.rng
    spots = [(0, 0, 1.35), (2.2, 0.5, 1.05), (-1.9, 1.3, 1.1), (0.4, 2.3, 0.95), (-1.5, -1.6, 1.0), (1.5, -1.8, 1.15), (3.3, -0.9, 0.6), (-3.2, -0.2, 0.7), (-0.6, -3.0, 0.65), (2.5, 2.3, 0.6)]
    for i, (x, z, R) in enumerate(spots):
        turn, seg = r.uniform(0, TAU), 16
        verts, local, faces = [Vector((x, 0.1, z))], [(0, 0, 0)], []
        for t, up in ((0.5, 0.1), (0.93, 0.13), (1.0, 0.26)):
            for k in range(seg + 1):
                a = turn + 0.17 + (TAU - 0.34) * k / seg
                verts.append(Vector((x + math.cos(a) * R * t, up + 0.03 * math.sin(a * 5 + i), z + math.sin(a) * R * t)))
                local.append((t, a, 0))
        n = seg + 1
        for k in range(seg):
            faces.append((0, k + 2, k + 1))
            for j in range(2):
                a = 1 + j * n + k
                faces.append((a, a + 1, a + n + 1, a + n))
        f = faces[0]
        if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).y < 0:
            faces = [tuple(reversed(q)) for q in faces]
        m.add(verts, faces, "lily", local)
    for x, z, k in ((1.1, 0.9, 1.0), (-2.6, 0.4, 0.75), (0.9, -3.0, 0.8)):  # цветы
        for row, count, tilt, size in ((0, 7, 0.35, 0.62), (1, 5, 0.8, 0.52), (2, 3, 1.15, 0.42)):
            for i in range(count):
                a = i / count * TAU + row * 0.4
                d = Vector((math.cos(a) * math.cos(tilt), math.sin(tilt), math.sin(a) * math.cos(tilt)))
                c = Vector((x, 0.22, z))
                m.tube([c + d * 0.08 * k, c + d * size * 0.55 * k, c + d * size * k], [0.05 * k, 0.17 * k, 0.015], "petal" if row else "v_pink", 4)
        m.blob((x, 0.42 * k + 0.12, z), (0.15 * k, 0.16 * k, 0.15 * k), "v_yellow", 2)
    for i in range(9):  # ленты с пузырями
        a = i / 9 * TAU + r.uniform(-0.2, 0.2)
        d, side = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        length = r.uniform(2.6, 4.2)
        pts = [d * (0.6 + length * j / 6) + side * 0.35 * math.sin(j * 1.17 + i) + Vector((0, 0.08 + 0.04 * math.sin(j * 1.5 + i), 0)) for j in range(7)]
        m.strip(pts, [0.3, 0.42, 0.5, 0.48, 0.42, 0.3, 0.08], (0, 1, 0), "kelp", cup=0.12)
        for j in (3,):
            m.blob(pts[j] + side * 0.24 + Vector((0, 0.06, 0)), (0.12, 0.1, 0.12), "v_yellow", 1)
    c = Vector((-0.1, 0.16, 0.0))  # лягушка на большом листе

    def at(*p):
        return c + Vector(p)

    m.fuse("frog", [(at(0, 0.24, 0.1), (0.34, 0.24, 0.42)), (at(0, 0.42, -0.28), (0.3, 0.2, 0.26))],
           [[(at(s * 0.28, 0.14, 0.32), 0.13), (at(s * 0.5, 0.12, 0.02), 0.1), (at(s * 0.48, 0.03, 0.36), 0.07)] for s in (-1, 1)]
           + [[(at(s * 0.22, 0.25, -0.16), 0.08), (at(s * 0.3, 0.04, -0.4), 0.07)] for s in (-1, 1)], 0.04, 3, 300)
    for s in (-1, 1):
        m.blob(at(s * 0.17, 0.6, -0.34), (0.12, 0.13, 0.12), "frog", 2)
        m.blob(at(s * 0.19, 0.62, -0.41), (0.09, 0.1, 0.07), "v_yellow", 2)
        m.blob(at(s * 0.2, 0.62, -0.47), (0.04, 0.07, 0.03), "black", 1)
    m.finish(view=(0.8, 1.0, -1), angle=45)


ALL = [yacht, pirate_ship, jet_ski, life_raft, rowing_boat, mooring_posts, lobster_pots, sea_crates, weed_mat]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
