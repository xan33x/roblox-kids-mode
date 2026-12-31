"""Живность рифа на скелете: черепаха, скат, морской конёк с тремя малышами, акулёнок и рыбки стай.

Запуск: blender -b --factory-startup -P art/harbor/reeflife.py -- [sea_turtle sea_manta …]
Лицо в −Z, вверх +Y. Позы и пути — client/DiveActors, стаи — client/DiveScene.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from critter import *  # noqa: F401,F403
from critter import MATERIALS, TAU, UP, Critter, Matrix, Vector, blend, chain, critter, curve, eye, flat, live_bones, main, math, mix, noise, rgb, smooth, spline


# --- Узоры ---------------------------------------------------------------------------------------


def hexes(n, u, v):
    """Соты: расстояние от края клетки, 0 на границе, 0.5 в середине."""
    k = math.sqrt(3)

    def near(du, dv):
        x = n.math("SUBTRACT", n.math("FRACT", n.math("ADD", u, du)), 0.5)
        y = n.math("MULTIPLY", n.math("SUBTRACT", n.math("FRACT", n.math("ADD", n.math("DIVIDE", v, k), dv)), 0.5), k)
        x, y = n.math("ABSOLUTE", x), n.math("ABSOLUTE", y)
        return n.math("MAXIMUM", x, n.math("ADD", n.math("MULTIPLY", x, 0.5), n.math("MULTIPLY", y, k / 2)))

    return n.math("MAXIMUM", 0.0, n.math("SUBTRACT", 0.5, n.math("MINIMUM", near(0, 0), near(0.5, 0.5))))


def along(n):
    """Вдоль тела: морда — плюс."""
    return n.axis(n.pos, 1)


def add(n, *v):
    out = v[0]
    for q in v[1:]:
        out = n.math("ADD", out, q)
    return out


def mul(n, *v):
    out = v[0]
    for q in v[1:]:
        out = n.math("MULTIPLY", out, q)
    return out


def line(n, x, at, half, soft=0.03):
    """Полоса вокруг значения at."""
    return n.step(half + soft, half, n.math("ABSOLUTE", n.math("SUBTRACT", x, at)))


# --- Черепаха --------------------------------------------------------------------------------------


def carapace(n):
    """Панцирь: щитки с годовыми кольцами и лучами, кромка, зелёный налёт."""
    wob = mul(n, n.math("SUBTRACT", n.noise(n.pos, 1.1, 3), 0.5), 0.16)
    x, y = n.axis(n.pos, 0), along(n)
    e = hexes(n, add(n, mul(n, x, 0.83), 0.5, wob), add(n, mul(n, y, 0.83), 0.35, wob))
    ring = n.math("SINE", mul(n, e, 74.0))
    f, big = n.noise(n.pos, 6, 5, 0.65), n.noise(n.pos, 0.7, 4)
    c = n.mix(n.step(0.05, 0.42, add(n, e, mul(n, n.math("SUBTRACT", f, 0.5), 0.25))), rgb(74, 40, 26), rgb(206, 122, 46))
    c = n.mix(mul(n, n.step(0.45, 0.7, big), 0.55), c, rgb(240, 178, 74))
    ray = n.noise(n.scale(n.pos, (1, 1, 1)), 3.4, 4, 0.6, 1.4)
    c = n.mix(mul(n, n.step(0.56, 0.7, ray), 0.7), c, rgb(66, 30, 22))
    c = n.mix(mul(n, n.step(0.5, 1.0, ring), 0.24), c, rgb(255, 216, 130))
    c = n.mix(n.step(0.035, 0.012, e), c, rgb(250, 226, 150))
    moss = mul(n, n.step(0.56, 0.68, n.noise(n.pos, 1.0, 6, 0.6)), 0.75)
    c = n.mix(moss, c, n.mix(n.noise(n.pos, 9, 3), rgb(46, 104, 62), rgb(150, 196, 92)))
    rim = n.axis(n.lp, 1)
    edge = n.step(0.60, 0.53, rim)
    c = n.mix(mul(n, edge, n.step(0.0, 0.3, n.math("SINE", mul(n, y, 7.0)))), c, rgb(248, 214, 128))
    h = add(n, mul(n, n.step(0.0, 0.10, e), 1.0), mul(n, ring, 0.10), mul(n, f, 0.35), mul(n, moss, 0.25))
    return c, n.math("ADD", 0.28, mul(n, moss, 0.4)), 0.0, h, 0.07


def turtle_skin(n):
    """Кожа ласт и головы: тёмные пластинки с жёлтой каймой, крупные к середине."""
    e = n.voronoi(n.pos, 3.1, "DISTANCE_TO_EDGE")
    e2 = n.voronoi(n.pos, 7.5, "DISTANCE_TO_EDGE")
    f = n.noise(n.pos, 5, 4)
    c = n.mix(n.step(0.3, 0.7, f), rgb(26, 88, 82), rgb(74, 158, 118))
    c = n.mix(mul(n, n.step(0.5, 0.7, n.noise(n.pos, 1.2, 3)), 0.5), c, rgb(34, 62, 88))
    c = n.mix(mul(n, n.step(0.05, 0.015, e2), 0.45), c, rgb(156, 206, 128))
    c = n.mix(n.step(0.085, 0.04, e), c, rgb(246, 232, 156))
    low = n.step(0.42, 0.22, n.axis(n.lp, 1))
    c = n.mix(low, c, n.mix(f, rgb(240, 226, 170), rgb(255, 246, 208)))
    return c, 0.42, 0.0, add(n, n.step(0.02, 0.12, e), mul(n, n.step(0.0, 0.06, e2), 0.3)), 0.045


def plastron(n):
    x, y = n.axis(n.pos, 0), along(n)
    f = n.noise(n.pos, 4, 5)
    c = n.mix(n.step(0.3, 0.7, f), rgb(240, 200, 120), rgb(255, 236, 178))
    seam = n.math("MAXIMUM", line(n, x, 0.0, 0.015, 0.03), n.step(0.95, 0.99, n.math("ABSOLUTE", n.math("SINE", mul(n, y, 2.4)))))
    c = n.mix(mul(n, seam, 0.7), c, rgb(170, 110, 60))
    return c, 0.45, 0.0, n.math("SUBTRACT", f, seam), 0.03


MATERIALS.update({"carapace": carapace, "turtle_skin": turtle_skin, "plastron": plastron,
                  "turtle_eye": eye((236, 164, 62), (120, 62, 22), 0, (255, 251, 240), 0.74, True)})


def lash(k):
    """Бровка черепахи: дуга на веке."""
    c, look = Vector((0.36 * k, 0.36, -2.84)), Vector((0.62 * k, 0.10, -0.78)).normalized()
    side = look.cross(UP).normalized() * k
    return [c + (look * 0.62 + UP * (0.80 - 0.45 * x * x) + side * x * 0.62).normalized() * 0.345 for x in (-0.8, -0.45, 0, 0.45, 0.8)], [0.012, 0.03, 0.036, 0.03, 0.012], "dark"


@critter
def sea_turtle():
    sh = {"R": 1, "L": -1}
    bones = {"Body": ((0, 0, 0), None), "Neck": ((0, 0.05, -1.75), "Body"), "Head": ((0, 0.16, -2.35), "Neck"), "Jaw": ((0, -0.02, -2.75), "Head"), "Tail": ((0, -0.12, 2.1), "Body")}
    F = [(1.25, -0.08, -1.25), (2.15, -0.12, -1.55), (3.05, -0.14, -1.3), (3.85, -0.15, -0.7), (4.35, -0.15, 0.1)]
    R = [(0.95, -0.12, 1.55), (1.5, -0.16, 2.1), (1.95, -0.18, 2.75)]
    for s, k in sh.items():
        for i in range(4):
            x, y, z = F[i]
            bones[f"Flip{i + 1}{s}"] = ((x * k, y, z), f"Flip{i}{s}" if i else "Body")
        for i in range(2):
            x, y, z = R[i]
            bones[f"Rear{i + 1}{s}"] = ((x * k, y, z), f"Rear{i}{s}" if i else "Body")
        live_bones(bones, s, (0.36 * k, 0.36, -2.84), "Head", lash(k))
    m = Critter("sea_turtle", bones, 2048, 21, 0.02)
    r = m.rng
    # Панцирь: сердцем, сзади острее, по хребту низкий киль.
    zs = [-2.0, -1.9, -1.65, -1.3, -0.85, -0.35, 0.2, 0.75, 1.25, 1.7, 2.05, 2.3, 2.42]
    w = [0.35, 0.8, 1.22, 1.55, 1.78, 1.9, 1.88, 1.74, 1.48, 1.12, 0.72, 0.34, 0.08]
    t = [0.12, 0.34, 0.58, 0.8, 0.96, 1.05, 1.05, 0.97, 0.82, 0.6, 0.38, 0.2, 0.08]

    def dome(p, u, a):
        rim = smooth(0.5, 0.0, abs(math.cos(a)))
        p = p + Vector((p.x, 0, 0)).normalized() * rim * 0.07 * (0.5 + 0.5 * math.sin(p.z * 7.0)) if abs(p.x) > 0.2 else p
        if math.cos(a) > 0.2:
            p = p + UP * (0.07 * math.exp(-((p.x / 0.16) ** 2)) + 0.03 * noise.noise(p * 1.4))
        return p

    m.loft([((0, 0.02, z), (1, 0, 0), (0, 1, 0), q, h, 0.16, 2.15) for z, q, h in zip(zs, w, t)], 34, "carapace", "Body", dome)
    m.loft([((0, 0.0, z * 0.93), (1, 0, 0), (0, 1, 0), q * 0.84, 0.05, 0.34 * min(1, q * 1.4), 2.3) for z, q in zip(zs, w)], 22, "plastron", "Body")
    # Шея и голова.
    neck = [(0, -0.02, -1.45, 0.52, 0.42), (0, 0.04, -1.8, 0.46, 0.38), (0, 0.10, -2.1, 0.42, 0.36), (0, 0.17, -2.4, 0.50, 0.42), (0, 0.21, -2.72, 0.56, 0.45), (0, 0.18, -3.0, 0.47, 0.38), (0, 0.10, -3.22, 0.30, 0.27), (0, 0.02, -3.36, 0.13, 0.15), (0, -0.02, -3.40, 0.03, 0.04)]

    def nk(p):
        a, b = smooth(-1.5, -2.0, p.z), smooth(-2.1, -2.55, p.z)
        return {"Body": 1 - a, "Neck": a * (1 - b), "Head": a * b}

    m.loft([((x, y, z), (1, 0, 0), (0, 1, 0), q, h, h * 0.62, 2.2) for x, y, z, q, h in neck], 22, "turtle_skin", nk)
    m.loft([((0, -0.13, z), (1, 0, 0), (0, 1, 0), q, 0.05, h, 2.0) for z, q, h in ((-2.6, 0.36, 0.06), (-2.8, 0.42, 0.13), (-3.0, 0.36, 0.12), (-3.18, 0.22, 0.09), (-3.27, 0.06, 0.03))], 14, "turtle_skin", "Jaw", None, lambda p, u, a: (0, 0.1, 0))
    m.bone = "Head"  # улыбка и ноздри
    m.tube(spline([(-0.46, 0.06, -2.78), (-0.36, -0.09, -3.05), (0, -0.13, -3.37), (0.36, -0.09, -3.05), (0.46, 0.06, -2.78)], 4), 0.022, "dark", 5)
    for s, k in sh.items():
        m.live_eye(s, (0.36 * k, 0.36, -2.84), 0.265, (0.62 * k, 0.10, -0.78), "turtle_eye", "turtle_skin", lash(k), 3)
        m.bone = "Head"
        m.ball((0.085 * k, 0.14, -3.33), 0.035, "dark", 1, "Head")
        # Передняя ласта — крыло: толстый передний край, тонкий задний.
        path = spline([(x * k, y, z) for x, y, z in F], 4)
        ln = len(path) - 1
        pts, ws = [], []
        way = chain([f"Flip{i + 1}{s}" for i in range(4)], [0.0, 0.27, 0.55, 0.80])
        for i, p in enumerate(path):
            u = i / ln
            wide = curve([(0, 0.95), (0.25, 1.18), (0.5, 1.02), (0.8, 0.62), (0.94, 0.36), (1, 0.08)], u)
            d = (path[min(i + 1, ln)] - path[max(i - 1, 0)]).normalized()
            back = Vector((-d.z * k, 0, d.x * k)).normalized()
            pts.append([p + back * wide * (j / 7 - 0.30) for j in range(8)])
            ws += [blend((1 - 0.5 * smooth(0.1, 0, u), way(u)), (0.5 * smooth(0.1, 0, u), {"Body": 1}))] * 8
        up = -1 if k > 0 else 1
        m.plate(pts, lambda u, v: 0.02 + 0.17 * (1 - u * 0.75) * math.sin(min(1, v * 1.25 + 0.14) * math.pi) ** 0.8, "turtle_skin", ws, lambda u, v, q, up=up: (u, 0.8 if q * up > 0 else 0.12, 0))
        path = spline([(x * k, y, z) for x, y, z in R], 5)
        ln = len(path) - 1
        way = chain([f"Rear{i + 1}{s}" for i in range(2)], [0.0, 0.5])
        pts, ws = [], []
        for i, p in enumerate(path):
            u = i / ln
            wide = curve([(0, 0.6), (0.4, 0.8), (0.75, 0.86), (0.93, 0.6), (1, 0.2)], u)
            d = (path[min(i + 1, ln)] - path[max(i - 1, 0)]).normalized()
            back = Vector((-d.z * k, 0, d.x * k)).normalized()
            pts.append([p + back * wide * (j / 6 - 0.5) for j in range(7)])
            ws += [way(u)] * 7
        m.plate(pts, lambda u, v: 0.02 + 0.11 * (1 - u * 0.7) * math.sin((v * 0.9 + 0.05) * math.pi) ** 0.8, "turtle_skin", ws, lambda u, v, q, up=up: (u, 0.8 if q * up > 0 else 0.12, 0))
    m.bone = "Tail"
    m.tube([(0, -0.1, 2.0), (0, -0.12, 2.4), (0, -0.16, 2.75)], [0.2, 0.12, 0.02], "turtle_skin", 9)
    # Пассажиры на панцире: жёлуди, звезда, пучок водорослей.
    m.bone = "Body"
    for x, z, q in ((0.9, 0.9, 0.13), (1.08, 0.72, 0.09), (0.86, 1.14, 0.08), (-1.2, -0.3, 0.12), (-1.3, -0.08, 0.08), (-0.5, 1.5, 0.1)):
        p, d = m.surface((x, 5, z), (0, -1, 0))
        m.tube([p - d * q * 0.4, p + d * q * 0.9, p + d * q * 0.55], [q, q * 0.55, q * 0.3], "barnacle", 8)
    p, d = m.surface((-0.55, 5, -0.7), (0, -1, 0))
    side = d.cross(Vector((0, 0, 1))).normalized()
    for k in range(5):
        q = Matrix.Rotation(k / 5 * TAU, 3, d) @ side
        m.tube([p + d * 0.03, p + q * 0.18 + d * 0.05, p + q * 0.36 + d * 0.0], [0.11, 0.075, 0.02], "star_orange", 7)
    for k in range(6):
        p, d = m.surface((0.25 + r.uniform(-0.15, 0.15), 5, 1.35 + r.uniform(-0.2, 0.2)), (0, -1, 0))
        m.strip([p - d * 0.02, p + d * 0.24 + Vector((0, 0, 0.12)), p + d * 0.34 + Vector((0, 0, 0.34 + 0.05 * k))], [0.09, 0.08, 0.02], (1, 0.2, 0), "weed", flat=True)
    m.finish(view=(0.9, 0.7, -1.1))


# --- Скат -----------------------------------------------------------------------------------------


def manta_top(n):
    """Спина ската: ночное небо — синий в фиолетовый, светлые плечи, созвездия точек."""
    up = n.axis(n.lp, 1)
    x, y = n.math("ABSOLUTE", n.axis(n.pos, 0)), along(n)
    big, f = n.noise(n.pos, 0.7, 5), n.noise(n.pos, 7, 5, 0.65)
    c = n.mix(n.step(0.3, 0.7, big), rgb(22, 34, 104), rgb(48, 84, 186))
    c = n.mix(mul(n, n.step(1.2, 4.0, add(n, x, mul(n, big, 1.2))), 0.8), c, rgb(112, 56, 190))
    c = n.mix(mul(n, n.step(0.45, 0.8, f), 0.25), c, rgb(120, 170, 250))
    # Светлые «погоны» за головой.
    arc = add(n, y, mul(n, x, 0.55), mul(n, n.math("SUBTRACT", big, 0.5), 0.8), mul(n, n.math("SUBTRACT", f, 0.5), 0.55))
    pat = mul(n, n.step(0.66, 0.74, arc), n.step(1.6, 1.5, arc), n.step(0.4, 0.5, x), n.step(3.2, 2.9, add(n, x, mul(n, f, 0.6))))
    veins = n.step(0.10, 0.03, n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.pos, 3.2, 4), 0.5)))
    c = n.mix(pat, c, n.mix(mul(n, veins, 0.7), rgb(206, 232, 255), rgb(92, 140, 226)))
    # Точки разного размера с ободком.
    for scale, r0, col in ((2.3, 0.15, rgb(130, 244, 255)), (4.6, 0.15, rgb(236, 250, 255)), (9.5, 0.16, rgb(170, 200, 255))):
        v = n.voronoi(n.pos, scale)
        gate = n.step(0.44, 0.52, n.noise(n.pos, scale * 0.35, 2))
        c = n.mix(mul(n, n.step(r0 + 0.12, r0, v), gate, 0.35), c, rgb(12, 14, 60))
        c = n.mix(mul(n, n.step(r0, r0 * 0.6, v), gate), c, col)
    edge = n.step(0.93, 1.0, n.axis(n.lp, 2))
    c = n.mix(mul(n, edge, 0.8), c, rgb(150, 236, 255))
    low = n.step(0.55, 0.45, up)
    under = n.mix(n.step(0.35, 0.7, f), rgb(222, 232, 246), rgb(255, 255, 255))
    under = n.mix(mul(n, n.step(2.4, 4.4, x), 0.7), under, rgb(120, 130, 190))
    spots = mul(n, n.step(0.2, 0.12, n.voronoi(n.pos, 2.0)), n.step(0.5, 0.56, n.noise(n.pos, 0.8, 2)))
    under = n.mix(mul(n, spots, 0.8), under, rgb(60, 66, 110))
    gill = mul(n, n.step(0.86, 0.96, n.math("SINE", mul(n, y, 13.0))), n.step(0.35, 0.45, x), n.step(1.05, 0.9, x), n.step(-0.9, -0.7, y), n.step(1.1, 0.95, y))
    under = n.mix(gill, under, rgb(70, 60, 100))
    c = n.mix(low, c, under)
    return c, 0.32, 0.0, add(n, mul(n, f, 0.5), mul(n, gill, -1.0)), 0.03


MATERIALS.update({"manta": manta_top, "manta_eye": eye((110, 236, 255), (30, 90, 200), 0, (244, 250, 255), 0.74, True)})


@critter
def sea_manta():
    half = 4.6
    spots = [0.0, 0.2, 0.42, 0.64, 0.84]
    # Крыло: x — доля размаха; передний край, задний край, толщина.
    lead = [(0, -1.75), (0.12, -1.72), (0.2, -1.45), (0.35, -1.2), (0.6, -0.55), (0.82, 0.35), (0.95, 1.15), (1, 1.62)]
    trail = [(0, 1.75), (0.1, 1.55), (0.22, 1.15), (0.4, 0.92), (0.6, 1.0), (0.8, 1.3), (0.94, 1.62), (1, 1.72)]
    thick = [(0, 0.56), (0.1, 0.52), (0.2, 0.36), (0.4, 0.2), (0.7, 0.1), (1, 0.015)]

    def on(x):
        s = min(abs(x), 1)
        return Vector((x * half, 0.0, (curve(lead, s) + curve(trail, s)) / 2))

    bones = {"Body": ((0, 0, 0), None)}
    for s, k in (("R", 1), ("L", -1)):
        for i, q in enumerate(spots):
            if i:
                bones[f"Wing{i}{s}"] = (tuple(on(q * k * 0.98 if i else 0)), f"Wing{i - 1}{s}" if i > 1 else "Body")
        bones["Ceph1" + s] = ((0.72 * k, 0.0, -1.6), "Body")
        bones["Ceph2" + s] = ((0.82 * k, -0.06, -2.1), "Ceph1" + s)
        live_bones(bones, s, (1.0 * k, 0.17, -1.48), "Body")
    tail = [(0, 0.05, 1.6), (0, 0.06, 2.3), (0, 0.06, 3.0), (0, 0.05, 3.75), (0, 0.04, 4.5), (0, 0.03, 5.3)]
    for i in range(5):
        bones[f"Tail{i + 1}"] = (tail[i], f"Tail{i}" if i else "Body")
    m = Critter("sea_manta", bones, 2048, 31, 0.02)
    names = {s: chain(["Body", *[f"Wing{i}{s}" for i in range(1, 5)]], spots) for s in "RL"}
    stations = [i / 20 - 1 for i in range(41)]
    chord = 13
    verts, loc, w, faces = [], [], [], []
    for x in stations:
        s = abs(x)
        a, b, h = curve(lead, s), curve(trail, s), curve(thick, s)
        for up in (1, -1):
            for j in range(chord + 1):
                t = j / chord
                f = math.sin(math.pi * t ** 0.62) ** 0.75 if 0 < t < 1 else 0
                y = up * h * f * (1.0 if up > 0 else 0.7)
                verts.append(Vector((x * half, y + 0.02 * noise.noise(Vector((x * 5, t * 4, up))), mix(a, b, t))))
                loc.append((s, 1.0 if up > 0 else 0.0, max(s, 1 - min(t, 1 - t) * 14 * (0.4 + s))))
                w.append(names["R" if x >= 0 else "L"](s))
    row = 2 * (chord + 1)
    for i in range(len(stations) - 1):
        for side in (0, 1):
            for j in range(chord):
                a = i * row + side * (chord + 1) + j
                q = (a, a + 1, a + 1 + row, a + row)
                faces.append(q if side == 0 else tuple(reversed(q)))
    top = (Vector(verts[faces[20 * chord * 2 + 4][1]]) - Vector(verts[faces[20 * chord * 2 + 4][0]])).cross(Vector(verts[faces[20 * chord * 2 + 4][2]]) - Vector(verts[faces[20 * chord * 2 + 4][0]]))
    if top.y < 0:
        faces = [tuple(reversed(q)) for q in faces]
    m.add(verts, faces, "manta", loc, 0.0, bone=w)
    # Рот — широкая тёмная щель с губой.
    m.bone = "Body"
    m.loft([((x, -0.02, -1.70 + abs(x) * 0.06), (0, 0, 1), (0, 1, 0), 0.10, 0.15 * (1 - (x / 0.72) ** 4) + 0.01, 0.16 * (1 - (x / 0.72) ** 4) + 0.01, 2.0) for x in [i / 8 * 0.72 - 0.0 for i in range(-8, 9)]], 10, "dark", "Body")
    for up in (1, -1):
        m.tube([(x, -0.02 + up * (0.19 * (1 - (x / 0.78) ** 4) + 0.02), -1.72 + abs(x) * 0.07) for x in [i / 8 * 0.78 for i in range(-8, 9)]], 0.05, "manta", 7)
    for s, k in (("R", 1), ("L", -1)):
        c = Vector((1.0 * k, 0.17, -1.48))
        m.ball(c + Vector((-0.04 * k, -0.02, 0.10)), (0.32,) * 3, "manta", 2, "Body")
        m.live_eye(s, c, 0.27, (0.70 * k, 0.24, -0.68), "manta_eye", "manta", None, 3)
        # Головной плавник: лопасть, что загребает воду ко рту.
        path = spline([(0.70 * k, 0.02, -1.45), (0.80 * k, -0.02, -1.95), (0.84 * k, -0.12, -2.4), (0.72 * k, -0.24, -2.78)], 4)
        ln = len(path) - 1
        way = chain(["Ceph1" + s, "Ceph2" + s], [0.1, 0.5])
        pts, ws = [], []
        for i, p in enumerate(path):
            u = i / ln
            wide = curve([(0, 0.42), (0.4, 0.52), (0.8, 0.36), (0.93, 0.18), (1, 0.02)], u)
            pts.append([p + Vector((0.10 * k * math.sin(j / 5 * math.pi), wide * (0.5 - j / 5), 0)) for j in range(6)])
            ws += [way(u)] * 6
        m.plate(pts, lambda u, v: 0.015 + 0.05 * math.sin((v * 0.9 + 0.05) * math.pi), "manta", ws, lambda u, v, q: (u, 1.0, 0))
    way = chain([f"Tail{i + 1}" for i in range(5)], [0, 0.2, 0.4, 0.6, 0.8])
    path = spline(tail, 4)
    n0 = len(m.how)
    del n0
    seg = 9
    verts, loc, w, faces = [], [], [], []
    for i, p in enumerate(path):
        u = i / (len(path) - 1)
        q = 0.17 * (1 - u) ** 0.8 + 0.018
        for k in range(seg):
            a = k / seg * TAU
            verts.append(p + Vector((math.sin(a) * q, math.cos(a) * q, 0)))
            loc.append((0.2, 1.0, 0))
            w.append(way(u))
    for i in range(len(path) - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
    m.facing(verts, faces)
    m.add(verts, faces, "manta", loc, 0.0, bone=w)
    fin = [[(0, 0.18 + 0.42 * v * math.sin(min(1, u * 1.15 + 0.12) * math.pi), 1.05 + 0.72 * u + 0.26 * v) for v in (0, 0.35, 0.7, 1)] for u in [i / 6 for i in range(7)]]
    m.plate(fin, lambda u, v: 0.03 * (1 - v) + 0.006, "manta", "Body", lambda u, v, q: (0.1, 1.0, v))
    m.finish(view=(0.7, 0.9, -1.1))


# --- Морской конёк ----------------------------------------------------------------------------------


def horse_skin(light, mid, deep, spot, belly, ring):
    """Панцирь конька: кольца с бугорками, жилки и пятнышки, светлый живот."""
    def make(n):
        u, top = n.axis(n.lp, 0), n.axis(n.lp, 1)
        f, big = n.noise(n.pos, 6, 5, 0.62), n.noise(n.pos, 0.9, 4)
        c = n.mix(n.step(0.28, 0.72, big), rgb(*deep), rgb(*mid))
        c = n.mix(mul(n, n.step(0.5, 0.78, f), 0.4), c, rgb(*light))
        c = n.mix(n.step(0.88, 1.06, add(n, top, mul(n, n.math("SUBTRACT", big, 0.5), 0.5))), c, rgb(*belly))
        wave = n.math("SINE", mul(n, u, TAU))
        c = n.mix(mul(n, n.step(-0.5, -0.95, wave), 0.55), c, rgb(*[v * 0.5 for v in deep]))
        c = n.mix(mul(n, n.step(0.75, 1.0, wave), 0.4), c, rgb(*ring))
        v = n.voronoi(n.pos, 3.4)
        gate = n.step(0.45, 0.52, n.noise(n.pos, 1.2, 2))
        c = n.mix(mul(n, n.step(0.27, 0.22, v), n.step(0.13, 0.17, v), gate), c, rgb(*[q * 0.55 for q in deep]))
        c = n.mix(mul(n, n.step(0.17, 0.12, v), gate), c, rgb(*spot))
        d = n.voronoi(n.pos, 12.0)
        c = n.mix(mul(n, n.step(0.24, 0.12, d), 0.5), c, rgb(*spot))
        h = add(n, mul(n, n.step(-0.9, 0.6, wave), 0.7), mul(n, f, 0.35), mul(n, n.step(0.3, 0.0, d), 0.3))
        return c, 0.36, 0.0, h, 0.05
    return make


def fin_skin(root, tip, ray):
    def make(n):
        t, x = n.axis(n.lp, 0), n.axis(n.lp, 1)
        c = n.mix(n.step(0.0, 0.95, t), rgb(*root), rgb(*tip))
        q = n.math("ABSOLUTE", n.math("SINE", mul(n, x, 34.0)))
        c = n.mix(mul(n, n.step(0.4, 0.05, q), 0.6), c, rgb(*ray))
        s = n.voronoi(n.pos, 8.0)
        c = n.mix(mul(n, n.step(0.24, 0.14, s), n.step(0.3, 0.6, t), 0.8), c, rgb(*[min(255, v + 60) for v in tip]))
        return c, 0.36, 0.0, n.step(0.05, 0.5, q), 0.03
    return make


COATS = {
    "horse": dict(skin=((255, 196, 92), (246, 128, 52), (196, 56, 78), (255, 244, 190), (255, 230, 168), (255, 226, 120)), fin=((250, 120, 60), (255, 226, 140), (190, 50, 80)), iris=((90, 220, 200), (16, 110, 130)), cheek=(255, 120, 110)),
    "mint": dict(skin=((190, 255, 214), (74, 214, 176), (24, 128, 150), (255, 255, 200), (236, 255, 226), (214, 255, 200)), fin=((60, 200, 180), (220, 255, 200), (20, 120, 140)), iris=((250, 170, 70), (170, 70, 20)), cheek=(255, 150, 160)),
    "sunny": dict(skin=((255, 240, 150), (255, 204, 60), (236, 130, 40), (255, 120, 90), (255, 250, 214), (255, 255, 200)), fin=((255, 170, 60), (255, 248, 170), (220, 90, 50)), iris=((120, 150, 255), (40, 50, 170)), cheek=(255, 140, 110)),
    "rose": dict(skin=((255, 200, 232), (244, 118, 192), (150, 62, 190), (255, 246, 190), (255, 232, 244), (255, 220, 240)), fin=((226, 90, 200), (255, 214, 246), (130, 50, 170)), iris=((120, 230, 120), (24, 120, 70)), cheek=(255, 110, 150)),
}
for _k, _v in COATS.items():
    MATERIALS["coat_" + _k] = horse_skin(*_v["skin"])
    MATERIALS["fin_" + _k] = fin_skin(*_v["fin"])
    MATERIALS["iris_" + _k] = eye(*_v["iris"], 0, (255, 252, 246), 0.84, True)
    MATERIALS["brow_" + _k] = (lambda q: lambda n: flat(n, rgb(*[v * 0.6 for v in q]), 0.4, 0, 0.1))(_v["skin"][2])
    MATERIALS["cheek_" + _k] = (lambda q: lambda n: flat(n, rgb(*q), 0.5, 0, 0.0))(_v["cheek"])
MATERIALS["tongue_pink"] = lambda n: flat(n, rgb(255, 120, 150), 0.3, 0, 0.1)
MATERIALS["tooth"] = lambda n: flat(n, rgb(255, 252, 244), 0.2, 0, 0.0)


def seahorse(name, coat, mood, baby, seed):
    """Конёк по точкам хребта. baby — голова и глаза крупнее, хвост короче. mood — мордочка."""
    head = 1.38 if baby else 1.0
    big_eye = 0.40 if baby else 0.29
    belly = 1.12 if baby else 1.0
    # Хребет: от затылка вниз, хвост уходит вперёд кольцом. z < 0 — вперёд.
    back = [(0, 2.62, 0.02), (0, 1.75, 0.42), (0, 1.05, 0.46), (0, 0.3, 0.20), (0, -0.5, 0.02), (0, -1.2, 0.12), (0, -1.85, 0.30), (0, -2.5, 0.30), (0, -3.05, 0.02), (0, -3.35, -0.45), (0, -3.25, -0.95), (0, -2.85, -1.15), (0, -2.52, -0.92), (0, -2.6, -0.62)]
    path = spline(back, 5)
    dist = [0.0]
    for a, b in zip(path, path[1:]):
        dist.append(dist[-1] + (b - a).length)
    total = dist[-1]
    us = [d / total for d in dist]

    def at(u):
        for i in range(len(us) - 1):
            if us[i + 1] >= u:
                t = (u - us[i]) / max(1e-6, us[i + 1] - us[i])
                return path[i].lerp(path[i + 1], t)
        return path[-1]

    names = ["Neck", "Chest", "Body", "Hip", *[f"Tail{i}" for i in range(1, 9)]]
    spots = [0.0, 0.09, 0.19, 0.30, 0.40, 0.48, 0.56, 0.64, 0.72, 0.79, 0.86, 0.93]
    # Корень — середина тела; шея растёт от него вверх, хвост вниз.
    bones = {"Body": (tuple(at(0.25)), None), "Chest": (tuple(at(0.19)), "Body"), "Neck": (tuple(at(0.09)), "Chest"), "Head": (tuple(at(0.0)), "Neck"), "Hip": (tuple(at(0.30)), "Body")}
    last = "Hip"
    for i in range(1, 9):
        bones[f"Tail{i}"] = (tuple(at(spots[i + 3])), last)
        last = f"Tail{i}"
    H = Vector((0, 2.62, -0.15))  # середина головы
    ey = Vector((0.335 * head, 0.13 * head, -0.315 * head))
    look0 = Vector((0.30, 0.04, -0.95)).normalized()

    def brow(k):
        c, f = H + Vector((ey.x * k, ey.y, ey.z)), Vector((look0.x * k, look0.y, look0.z))
        side = f.cross(UP).normalized() * k
        return [c + (f * 0.55 + UP * (1.05 - 0.45 * x * x - 0.42 * x) + side * x * 0.62).normalized() * big_eye * 1.30 for x in (-0.75, -0.4, 0, 0.4, 0.75)], [0.012, 0.034, 0.042, 0.034, 0.012], "brow_" + coat.replace("coat_", "")
    for s, k in (("R", 1), ("L", -1)):
        live_bones(bones, s, H + Vector((ey.x * k, ey.y, ey.z)), "Head", brow(k))
        bones["Pec" + s] = ((0.42 * k, 1.75, 0.0), "Neck")
    for i, u in enumerate((0.20, 0.26, 0.32)):
        p = at(u)
        bones[f"Fin{i + 1}"] = ((0, p.y, p.z + 0.5), "Body")
    m = Critter(name, bones, 2048 if not baby else 1024, seed, 0.012)

    def wrap(u):
        """Верхняя половина тянется вверх от Body: переносим веса на суставы, что ближе к голове."""
        w = {}
        pts = [(0.0, "Head"), (0.05, "Neck"), (0.14, "Chest"), (0.25, "Body"), (0.35, "Hip")] + [((spots[i + 3] + (spots[i + 4] if i < 8 else 1.0)) / 2, f"Tail{i}") for i in range(1, 9)]
        for (a, x), (b, y) in zip(pts, pts[1:]):
            if a <= u <= b:
                t = smooth(0, 1, (u - a) / (b - a))
                return {x: 1 - t, y: t}
        w[pts[-1][1]] = 1.0
        return w

    rad = [(0, 0.40), (0.05, 0.40), (0.11, 0.50), (0.18, 0.70 * belly), (0.25, 0.78 * belly), (0.32, 0.64), (0.40, 0.44), (0.5, 0.34), (0.62, 0.27), (0.75, 0.20), (0.88, 0.13), (0.97, 0.07), (1, 0.02)]
    rings, seg = 27, 18
    steps = rings * 4
    rows = []
    for i in range(steps + 1):
        u = i / steps
        c = at(u)
        d = (at(min(1, u + 0.01)) - at(max(0, u - 0.01))).normalized()
        front = Vector((1, 0, 0)).cross(d).normalized()
        if front.z > 0 and u < 0.4:
            front = -front
        rows.append((c, d, front, u))
    prev = rows[0][2]
    verts, loc, w, faces = [], [], [], []
    for c, d, front, u in rows:
        if front.dot(prev) < 0:
            front = -front
        prev = front
        q = curve(rad, u)
        ridge = 0.5 + 0.5 * math.sin(u * rings * TAU)
        q *= 1 + 0.10 * ridge
        for k in range(seg):
            a = k / seg * TAU
            knob = 1 + 0.10 * ridge * max(0, math.cos(a * 4)) ** 3
            fwd = math.cos(a)
            shape = 1 + (0.28 * belly * smooth(0.1, 0.24, u) * smooth(0.40, 0.27, u)) * max(0, fwd)
            verts.append(c + (front * fwd * shape + Vector((1, 0, 0)) * math.sin(a) * 0.80) * q * knob)
            loc.append((u * rings, 0.5 + 0.5 * fwd, u))
            w.append(wrap(u))
    for i in range(steps):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
    faces.append(tuple(steps * seg + k for k in range(seg)))
    m.facing(verts, faces)
    hue = coat_name(coat)
    coat = "coat_" + hue
    m.add(verts, faces, coat, loc, 0.0, bone=w)

    # Голова: шар щёк, длинный носик, корона, гребешки.
    m.bone = "Head"

    def hd(p, u, a):
        return (3.25, 0.2 + 0.62 * smooth(-0.15, -0.5, (p - H).y / head), u)

    prof = [(0.52, 0.02, 0.04), (0.46, 0.10, 0.26), (0.30, 0.16, 0.42), (0.08, 0.18, 0.52), (-0.16, 0.14, 0.53), (-0.38, 0.03, 0.45), (-0.54, -0.09, 0.32), (-0.68, -0.17, 0.235), (-0.84, -0.22, 0.19), (-1.00, -0.25, 0.18), (-1.12, -0.26, 0.205), (-1.20, -0.265, 0.215), (-1.26, -0.265, 0.19), (-1.295, -0.265, 0.12)]
    if baby:
        prof = [(z if z > -0.6 else -0.6 + (z + 0.6) * 0.62, y, q) for z, y, q in prof]
    m.loft([(H + Vector((0, y, z)) * head, (1, 0, 0), (0, 1, 0), q * head * 0.92, q * head, q * head, 2.0) for z, y, q in prof], 20, coat, "Head", None, hd)
    tip = H + Vector((0, prof[-1][1], prof[-1][0])) * head
    if mood == "wow":  # открытый ротик
        m.ball(tip + Vector((0, 0, 0.02)), (0.17 * head, 0.19 * head, 0.05), "dark", 2, "Head")
        m.tube([tip + Vector((math.cos(k / 14 * TAU) * 0.17, math.sin(k / 14 * TAU) * 0.19, 0)) * head for k in range(14)], 0.045 * head, coat, 6, closed=True)
    elif mood == "sleepy":
        m.tube(spline([tip + Vector((x, y, -0.02 + 0.3 * x * x)) * head for x, y in ((-0.13, -0.02), (-0.05, 0.03), (0.05, -0.03), (0.13, 0.02))], 4), 0.018 * head, "brow_" + hue, 6)
    else:
        wide, deep_ = (0.19, 0.12) if mood == "grin" else (0.15, 0.07)
        curve_ = [(-wide, 0.05), (-wide * 0.5, -deep_ * 0.6), (0, -deep_), (wide * 0.5, -deep_ * 0.6), (wide, 0.05)]
        m.tube(spline([tip + Vector((x, y, -0.015 + 1.4 * x * x)) * head for x, y in curve_], 4), 0.019 * head, "brow_" + hue, 6)
        if mood == "grin":  # озорник: язычок и зуб
            m.ball(tip + Vector((0.05, -deep_ - 0.02, -0.03)) * head, (0.07 * head, 0.085 * head, 0.03 * head), "tongue_pink", 2, "Head")
            m.box(tip + Vector((-0.06, -deep_ * 0.55, -0.035)) * head, (0.06 * head, 0.07 * head, 0.03 * head), "tooth", chamfer=0.008)
    crown = [(0.0, 0.62, 0.16, 0.42, 0.0), (0.16, 0.56, 0.24, 0.30, 0.5), (-0.16, 0.56, 0.24, 0.30, -0.5), (0.13, 0.60, 0.02, 0.28, 0.4), (-0.13, 0.60, 0.02, 0.28, -0.4)]
    for x, y, z, h, lean in crown:
        p = H + Vector((x, y - 0.06, z)) * head
        m.tube([p - UP * 0.12, p + Vector((lean * 0.12, h * 0.55, 0.05)) * head, p + Vector((lean * 0.26, h, 0.02)) * head], [0.10 * head, 0.055 * head, 0.03 * head], "fin_" + hue, 7)
        m.ball(p + Vector((lean * 0.26, h, 0.02)) * head, 0.052 * head, "gold", 1, "Head")
    for s, k in (("R", 1), ("L", -1)):
        c = H + Vector((ey.x * k, ey.y, ey.z))
        m.live_eye(s, c, big_eye, (look0.x * k, look0.y, look0.z), "iris_" + hue, coat, brow(k), 3, (0.07, 0.03))
        m.bone = "Head"
        chk = H + Vector((0.33 * k, -0.265, -0.375)) * head
        m.ball(chk, (0.12 * head, 0.085 * head, 0.045 * head), "cheek_" + hue, 2, "Head", look=(0.62 * k, -0.45, -0.65))
        # Грудной плавник.
        fin = []
        root = Vector((0.42 * k, 1.75, 0.0))
        for i in range(6):
            u = i / 5
            fin.append([root + Vector((0.62 * k * u * head ** 0.5, (0.5 - v) * (0.28 + 0.75 * u) + 0.1 * u, 0.42 * u + 0.05 * math.sin(v * 16) * u)) for v in [j / 9 for j in range(10)]])
        m.plate(fin, lambda u, v: 0.035 * (1 - u) + 0.008, "fin_" + hue, "Pec" + s, lambda u, v, q: (u, v, 0))
    # Спинной плавник: три кости бегут волной.
    fin = []
    ws = []
    for i in range(6):
        t = i / 5
        for_row = []
        for j in range(13):
            v = j / 12
            u = 0.175 + 0.17 * v
            p = at(u)
            q = curve(rad, u)
            high = 0.95 * math.sin(math.pi * (0.10 + 0.86 * v)) ** 0.7 * (1 + 0.05 * math.cos(j * math.pi))
            for_row.append(Vector((0, p.y + 0.20 * t * (0.5 - v), p.z + q * 0.82 + high * t)))
            s = v * 2
            a = {"Fin1": max(0, 1 - s), "Fin2": max(0, 1 - abs(s - 1)), "Fin3": max(0, s - 1)}
            near = smooth(0.0, 0.5, t)
            ws.append(blend((1 - near, {"Body": 1.0}), (near, a)))
        fin.append(for_row)
    m.plate(fin, lambda u, v: 0.04 * (1 - u) + 0.008, "fin_" + hue, ws, lambda u, v, q: (u, v, 0))
    # Гребешки вдоль спины и пара водорослей на короне взрослого.
    for i in range(9 if not baby else 5):
        u = (0.03 + 0.016 * i) if i < 5 else 0.37 + 0.05 * (i - 5)
        p = at(u)
        q = curve(rad, u)
        d = (at(u + 0.01) - at(max(0, u - 0.01))).normalized()
        out_ = Vector((1, 0, 0)).cross(d).normalized()
        if out_.z < 0:
            out_ = -out_
        hh = 0.24 * (1 - i * 0.05)
        m.bone = max(wrap(u), key=wrap(u).get)
        m.tube([p + out_ * q * 0.9, p + out_ * (q + hh * 0.6) + UP * 0.04, p + out_ * (q + hh) + UP * 0.10], [0.085, 0.05, 0.012], "fin_" + hue, 6)
    m.finish(view=(0.85, 0.25, -1.1))


def coat_name(name):
    return name


@critter
def sea_horse():
    seahorse("sea_horse", "horse", "calm", False, 41)


@critter
def sea_foal_mint():
    seahorse("sea_foal_mint", "mint", "wow", True, 42)


@critter
def sea_foal_sunny():
    seahorse("sea_foal_sunny", "sunny", "grin", True, 43)


@critter
def sea_foal_rose():
    seahorse("sea_foal_rose", "rose", "sleepy", True, 44)


# --- Рыбки ---------------------------------------------------------------------------------------------


def scaled(n, size=9.0):
    """Чешуя: тень под краем и блеск, lp.x — вдоль, lp.z — вокруг."""
    e = hexes(n, mul(n, n.axis(n.lp, 0), size), mul(n, n.axis(n.lp, 2), size))
    return n.step(0.0, 0.16, e), n.step(0.2, 0.5, e)


def fish_paint(kind):
    def make(n):
        edge, core = scaled(n, {"clown": 11, "angel": 9, "damsel": 11, "sardine": 12, "anthias": 11, "shark": 16}[kind])
        y, z = n.height(), along(n)
        f, big = n.noise(n.pos, 7, 4), n.noise(n.pos, 1.6, 3)
        bend = add(n, z, mul(n, n.math("SUBTRACT", big, 0.5), 0.12))
        if kind == "clown":
            c = n.mix(n.step(-0.5, 0.45, add(n, y, mul(n, big, 0.3))), rgb(255, 150, 40), rgb(236, 74, 20))
            for at_, half in ((0.62, 0.10), (-0.05, 0.13), (-0.72, 0.07)):
                x = add(n, bend, mul(n, y, y, 0.28 if at_ > -0.3 else -0.2))
                c = n.mix(line(n, x, at_, half + 0.05, 0.02), c, rgb(26, 18, 34))
                c = n.mix(line(n, x, at_, half, 0.02), c, rgb(255, 252, 246))
        elif kind == "angel":
            c = n.mix(n.step(-0.9, 0.9, y), rgb(255, 176, 40), rgb(255, 226, 60))
            s = n.math("SINE", add(n, mul(n, y, 13.0), mul(n, z, 4.0), mul(n, big, 2.0)))
            c = n.mix(n.step(0.35, 0.6, s), c, rgb(40, 96, 236))
            c = n.mix(n.step(0.80, 0.95, s), c, rgb(130, 226, 255))
            c = n.mix(n.step(0.72, 0.84, add(n, z, mul(n, y, 0.1))), c, rgb(28, 44, 150))
            c = n.mix(n.step(1.02, 1.12, z), c, rgb(255, 236, 190))
        elif kind == "damsel":
            c = n.mix(n.step(-0.5, 0.5, y), rgb(40, 130, 255), rgb(30, 60, 226))
            c = n.mix(mul(n, core, 0.55), c, rgb(120, 236, 255))
            c = n.mix(n.step(-0.42, -0.72, bend), c, rgb(255, 214, 50))
            c = n.mix(n.step(-0.3, -0.5, add(n, y, mul(n, big, 0.2))), c, rgb(255, 206, 70))
        elif kind == "sardine":
            c = n.mix(n.step(-0.12, 0.2, add(n, y, mul(n, big, 0.1))), rgb(226, 240, 248), rgb(40, 104, 170))
            c = n.mix(line(n, y, 0.07, 0.03, 0.05), c, rgb(140, 244, 226))
            c = n.mix(n.step(0.12, 0.06, n.math("ABSOLUTE", n.math("SUBTRACT", y, 0.0))), c, n.mix(n.step(0.8, 0.95, n.math("SINE", mul(n, z, 12.0))), c, rgb(26, 44, 90)))
            c = n.mix(mul(n, core, 0.5), c, rgb(255, 255, 255))
        elif kind == "anthias":
            c = n.mix(n.step(-0.4, 0.45, y), rgb(255, 170, 90), rgb(246, 76, 130))
            c = n.mix(n.step(0.4, 1.0, bend), c, rgb(190, 80, 220))
            c = n.mix(mul(n, core, 0.5), c, rgb(255, 226, 140))
        else:  # акулёнок
            wob = mul(n, n.math("SINE", mul(n, z, 3.0)), 0.05)
            c = n.mix(n.step(-0.10, 0.02, add(n, y, wob)), rgb(244, 250, 252), n.mix(n.step(0.3, 0.7, big), rgb(66, 126, 176), rgb(110, 176, 214)))
            s = n.voronoi(n.pos, 4.2)
            c = n.mix(mul(n, n.step(0.2, 0.13, s), n.step(0.12, 0.25, y), 0.8), c, rgb(206, 240, 250))
            c = n.mix(mul(n, n.step(0.86, 0.95, n.math("SINE", mul(n, z, 21.0))), n.step(0.52, 0.56, z), n.step(1.28, 1.24, z), n.step(-0.26, -0.20, y), n.step(0.24, 0.18, y)), c, rgb(40, 70, 110))
        shade = {"shark": 0.12}.get(kind, 0.34)
        c = n.mix(mul(n, n.math("SUBTRACT", 1.0, edge), shade), c, rgb(30, 24, 60))
        c = n.mix(mul(n, n.step(0.55, 0.8, f), 0.12), c, rgb(255, 255, 255))
        return c, 0.24 if kind != "shark" else 0.4, 0.12 if kind == "sardine" else 0.0, add(n, edge, mul(n, f, 0.3)), 0.02 if kind != "shark" else 0.01
    return make


FISH = {
    "clown": dict(fin=((255, 140, 40), (255, 190, 90), (40, 20, 30)), iris=((250, 160, 50), (130, 60, 20))),
    "angel": dict(fin=((255, 200, 50), (70, 140, 255), (36, 60, 190)), iris=((255, 210, 80), (190, 110, 20))),
    "damsel": dict(fin=((40, 100, 250), (255, 224, 80), (30, 60, 190)), iris=((120, 220, 255), (20, 80, 190))),
    "sardine": dict(fin=((120, 170, 206), (220, 240, 250), (70, 110, 150)), iris=((250, 230, 150), (160, 130, 60))),
    "anthias": dict(fin=((250, 90, 140), (255, 206, 110), (170, 50, 160)), iris=((130, 220, 255), (90, 50, 170))),
    "shark": dict(fin=((84, 146, 192), (150, 206, 232), (60, 110, 156)), iris=((90, 170, 230), (30, 70, 140))),
}
for _k, _v in FISH.items():
    MATERIALS["hide_" + _k] = fish_paint(_k)
    MATERIALS["ray_" + _k] = fin_skin(*_v["fin"])
    MATERIALS["see_" + _k] = eye(*_v["iris"], 0, (255, 252, 246), 0.80)


def little(name, kind, body, tail, fins, eye_at, seed, tex=1024, seg=14, sub=2):
    """Рыбка: body — [(z, y, полуширина, верх, низ)] от носа к хвосту. Длина около 2.6, нос в −Z."""
    z0, z1 = body[0][0], body[-1][0]
    spots = [0.0, 0.42, 0.66, 0.86]
    zz = [mix(z0, z1, s) for s in spots]
    bones = {"Body": ((0, 0, mix(z0, z1, 0.3)), None), "Mid": ((0, 0, zz[1]), "Body"), "Tail1": ((0, 0, zz[2]), "Mid"), "Tail2": ((0, 0, zz[3]), "Tail1")}
    way = chain(["Body", "Mid", "Tail1", "Tail2"], spots)
    pz = mix(z0, z1, 0.30)

    def width(z):
        return curve([(b[0], b[2]) for b in body], z)

    for s, k in (("R", 1), ("L", -1)):
        bones["Pec" + s] = ((width(pz) * 0.92 * k, -0.08, pz), "Body")
    m = Critter(name, bones, tex, seed, 0.008)

    def w(p):
        return way(min(1, max(0, (p.z - z0) / (z1 - z0))))

    m.loft([((0, y, z), (1, 0, 0), (0, 1, 0), q, a, b, 2.1) for z, y, q, a, b in body], seg, "hide_" + kind, w, None,
           lambda p, u, a: (p.z, 0.5, abs((a if a < math.pi else TAU - a)) * 0.45))
    # Хвост: две лопасти веером.
    top, low, long, fork = tail
    grid = []
    for i in range(6):
        t = i / 5
        grid.append([Vector((0, mix(-0.10, 0.10, v) * (1 - t) + mix(-low, top, v) * t, z1 - 0.06 + long * t * (1 - fork * math.sin(v * math.pi)))) for v in [j / 9 for j in range(10)]])
    m.plate(grid, lambda u, v: 0.03 * (1 - u) + 0.006, "ray_" + kind, "Tail2", lambda u, v, q: (u, v * 0.8, 0))
    for (a, b, high, sweep, up) in fins:  # спинные и нижние плавники: от z=a до z=b
        grid, ws = [], []
        for i in range(5):
            t = i / 4
            row = []
            for j in range(9):
                v = j / 8
                z = mix(a, b, v)
                y = curve([(q[0], q[1] + (q[3] if up > 0 else -q[4])) for q in body], z)
                h = high * math.sin(math.pi * (0.16 + 0.78 * v ** 0.8)) ** 0.8
                p = Vector((0, y * 0.93 + up * h * t, z + sweep * t))
                row.append(p)
                ws.append(w(p))
            grid.append(row)
        m.plate(grid, lambda u, v: 0.025 * (1 - u) + 0.005, "ray_" + kind, ws, lambda u, v, q: (u, v, 0))
    ex, ey_, ez, er = eye_at
    for s, k in (("R", 1), ("L", -1)):
        m.ball((ex * k, ey_, ez), (er, er, er * 0.62), "see_" + kind, sub, "Body", look=(0.92 * k, 0.05, -0.30))
        root = Vector((width(pz) * 0.92 * k, -0.08, pz))
        big = 0.62 if kind != "shark" else 0.95
        grid = [[root + Vector((k * u * big * (0.55 if kind != "shark" else 0.9), (0.5 - v) * (0.14 + 0.42 * u) * (1 if kind != "shark" else 0.35) - 0.12 * u, u * big * 0.75 + (0.4 * v * u if kind == "shark" else 0))) for v in [j / 5 for j in range(6)]] for u in [i / 4 for i in range(5)]]
        m.plate(grid, lambda u, v: 0.022 * (1 - u) + 0.005, "ray_" + kind, "Pec" + s, lambda u, v, q: (u, v * 0.7, 0))
    return m


def smile(m, z, y, wide, back, mat="dark", r=0.018):
    m.bone = "Body"
    m.tube(spline([(-wide, y + 0.05, z + back), (-wide * 0.6, y - 0.02, z + back * 0.45), (0, y - 0.03, z), (wide * 0.6, y - 0.02, z + back * 0.45), (wide, y + 0.05, z + back)], 3), r, mat, 5)


@critter
def sea_clown():
    m = little("sea_clown", "clown", [(-1.25, -0.02, 0.05, 0.07, 0.07), (-1.15, -0.01, 0.17, 0.22, 0.2), (-0.9, 0, 0.29, 0.40, 0.36), (-0.5, 0, 0.36, 0.55, 0.50), (0, 0, 0.35, 0.60, 0.56), (0.45, 0, 0.27, 0.50, 0.46), (0.8, 0, 0.17, 0.32, 0.30), (1.05, 0, 0.09, 0.20, 0.19), (1.15, 0, 0.05, 0.17, 0.16)],
               (0.44, 0.44, 0.62, 0.02), [(-0.55, 0.75, 0.36, 0.18, 1), (0.15, 0.8, 0.32, 0.2, -1)], (0.27, 0.13, -0.86, 0.15), 51)
    smile(m, -1.24, -0.06, 0.13, 0.13)
    m.finish(view=(1.2, 0.3, -0.7))


@critter
def sea_angel():
    m = little("sea_angel", "angel", [(-1.35, -0.05, 0.04, 0.05, 0.05), (-1.2, -0.04, 0.12, 0.17, 0.15), (-0.95, 0, 0.21, 0.46, 0.42), (-0.55, 0, 0.27, 0.80, 0.76), (-0.05, 0, 0.27, 0.95, 0.92), (0.4, 0, 0.20, 0.82, 0.80), (0.75, 0, 0.12, 0.48, 0.46), (0.98, 0, 0.07, 0.22, 0.21), (1.08, 0, 0.04, 0.17, 0.17)],
               (0.46, 0.46, 0.52, 0.16), [(-0.45, 0.8, 0.62, 0.75, 1), (-0.1, 0.8, 0.60, 0.75, -1)], (0.17, 0.12, -0.95, 0.13), 52)
    smile(m, -1.36, -0.08, 0.07, 0.10)
    m.finish(view=(1.2, 0.3, -0.7))


@critter
def sea_damsel():
    m = little("sea_damsel", "damsel", [(-1.15, 0, 0.05, 0.06, 0.06), (-1.03, 0, 0.17, 0.22, 0.2), (-0.75, 0, 0.27, 0.42, 0.40), (-0.35, 0, 0.32, 0.56, 0.54), (0.1, 0, 0.30, 0.56, 0.54), (0.5, 0, 0.20, 0.42, 0.40), (0.8, 0, 0.11, 0.24, 0.23), (1.0, 0, 0.05, 0.16, 0.16)],
               (0.56, 0.56, 0.78, 0.42), [(-0.5, 0.65, 0.34, 0.34, 1), (0.05, 0.65, 0.32, 0.34, -1)], (0.245, 0.11, -0.78, 0.135), 53)
    smile(m, -1.15, -0.06, 0.11, 0.11)
    m.finish(view=(1.2, 0.3, -0.7))


@critter
def sea_sardine():
    m = little("sea_sardine", "sardine", [(-1.45, 0.02, 0.03, 0.03, 0.04), (-1.3, 0.02, 0.11, 0.12, 0.13), (-1.0, 0, 0.18, 0.22, 0.24), (-0.5, 0, 0.22, 0.29, 0.33), (0.05, 0, 0.20, 0.27, 0.31), (0.6, 0, 0.14, 0.19, 0.21), (1.0, 0, 0.08, 0.11, 0.12), (1.2, 0, 0.04, 0.08, 0.08)],
               (0.42, 0.42, 0.62, 0.55), [(-0.25, 0.3, 0.26, 0.2, 1), (0.35, 0.85, 0.12, 0.1, -1)], (0.135, 0.05, -1.08, 0.095), 54, 1024, 12)
    smile(m, -1.44, -0.02, 0.07, 0.14, "dark", 0.012)
    m.finish(view=(1.2, 0.3, -0.7))


@critter
def sea_anthias():
    m = little("sea_anthias", "anthias", [(-1.3, 0, 0.04, 0.05, 0.05), (-1.15, 0, 0.14, 0.18, 0.17), (-0.85, 0, 0.23, 0.34, 0.33), (-0.4, 0, 0.27, 0.44, 0.43), (0.1, 0, 0.25, 0.42, 0.40), (0.55, 0, 0.17, 0.31, 0.29), (0.9, 0, 0.09, 0.19, 0.18), (1.1, 0, 0.05, 0.13, 0.13)],
               (0.66, 0.66, 1.0, 0.62), [(-0.6, 0.7, 0.32, 0.3, 1), (0.1, 0.7, 0.30, 0.42, -1)], (0.205, 0.10, -0.92, 0.125), 55)
    smile(m, -1.3, -0.05, 0.09, 0.12)
    m.finish(view=(1.2, 0.3, -0.7))


@critter
def sea_pup():
    """Акулёнок: курносый, с улыбкой и пятнышками."""
    m = little("sea_pup", "shark", [(-1.85, 0.06, 0.06, 0.06, 0.05), (-1.75, 0.05, 0.24, 0.17, 0.14), (-1.5, 0.03, 0.42, 0.31, 0.27), (-1.1, 0, 0.53, 0.45, 0.40), (-0.6, 0, 0.55, 0.53, 0.46), (0, 0, 0.47, 0.49, 0.42), (0.6, 0, 0.33, 0.36, 0.31), (1.15, 0, 0.19, 0.22, 0.19), (1.6, 0.02, 0.10, 0.13, 0.11), (1.8, 0.03, 0.05, 0.09, 0.08)],
               (0.95, 0.55, 0.85, 0.35), [(-0.55, 0.35, 0.78, 0.55, 1), (0.95, 1.35, 0.24, 0.2, 1), (0.8, 1.25, 0.2, 0.2, -1)], (0.42, 0.13, -1.36, 0.17), 56, 1024, 20)
    smile(m, -1.70, -0.12, 0.30, 0.34, "dark", 0.024)
    for k in range(8):
        x = (k / 7 - 0.5) * 0.44
        m.shard((x, -0.125, -1.70 + 0.34 * (abs(x) / 0.30) ** 1.4 + 0.0), (0, -1, 0), 0.028, 0.07, "tooth", 4, 0.0) if hasattr(m, "shard") else None
    m.finish(view=(1.0, 0.25, -1.0))


if __name__ == "__main__":
    main()
