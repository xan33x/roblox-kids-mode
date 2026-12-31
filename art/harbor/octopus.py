"""Осьминог первого биома: круглая голова, большие блестящие живые глаза, улыбка, восемь пухлых рук по девять
суставов, перепонка, звёздочка на макушке. Краски заката: сирень, розовый, персик, золотые кончики.

Запуск: blender -b --factory-startup -P art/harbor/octopus.py -- sea_octopus
Мантия смотрит вверх (+Y), лицо в −Z, руки расходятся вниз и в стороны. Позы — client/DiveActors.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from critter import *  # noqa: F401,F403
from critter import MATERIALS, TAU, UP, Critter, Matrix, Vector, blend, chain, critter, flat, live_bones, main, math, mix, noise, rgb, smooth

ARMS, LONG = 8, 7.0
SPOTS = [0.0, 0.09, 0.19, 0.30, 0.42, 0.54, 0.66, 0.78, 0.89]
SLOPE = Vector((0.78, -0.62))  # наружу, вниз
EYE, EYE_R = Vector((0.99, 0.92, -1.36)), 0.80
LOOK = Vector((0.24, 0.0, -1.0)).normalized()
# Голова: высота, радиус, сдвиг назад.
HEAD = [(-1.32, 0.45, 0), (-1.2, 0.95, 0), (-0.9, 1.36, 0), (-0.5, 1.62, 0), (-0.05, 1.80, 0.0), (0.45, 1.95, 0.02), (0.95, 2.08, 0.05), (1.45, 2.18, 0.09), (1.95, 2.22, 0.14),
        (2.45, 2.17, 0.20), (2.9, 2.02, 0.26), (3.3, 1.78, 0.31), (3.65, 1.45, 0.35), (3.92, 1.05, 0.38), (4.1, 0.62, 0.40), (4.17, 0.16, 0.41)]


def front(x, y, lift=0.0):
    """Точка на личике: высота y, сбоку x, приподнята над кожей на lift."""
    for (y0, q0, z0), (y1, q1, z1) in zip(HEAD, HEAD[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            q, z = mix(q0, q1, t), mix(z0, z1, t)
            return Vector((x, y, z - 0.95 * q * math.sqrt(max(1 - (x / q) ** 2, 0)) - lift))
    raise ValueError(y)


def out(k):
    a = (k + 0.5) / ARMS * TAU
    return Vector((math.sin(a), 0, -math.cos(a)))


def arm_at(k, s):
    """Точка и радиус руки в исходной позе."""
    o = out(k)
    base = o * 1.02 + Vector((0, -0.80, 0))
    return base + (o * SLOPE.x + UP * SLOPE.y) * LONG * s, 0.66 * (1 - s) ** 0.72 + 0.075


def skin(n):
    """Кожа. lp.x — место в закате: 1 макушка, 0 низ головы, −1.2 кончик руки; lp.y — 0 низ, 1 верх; lp.z — румянец."""
    g, top, blush = n.axis(n.lp, 0), n.axis(n.lp, 1), n.axis(n.lp, 2)
    big, mid = n.noise(n.pos, 0.5, 3), n.noise(n.pos, 2.4, 5, 0.6)
    g = n.math("ADD", g, n.math("MULTIPLY", n.math("SUBTRACT", big, 0.5), 0.35))
    c = n.mix(n.step(-1.2, -0.75, g), rgb(255, 206, 92), rgb(255, 146, 112))
    c = n.mix(n.step(-0.75, -0.1, g), c, rgb(255, 104, 158))
    c = n.mix(n.step(0.12, 0.55, g), c, rgb(226, 92, 224))
    c = n.mix(n.step(0.5, 1.0, g), c, rgb(140, 92, 250))
    # Бархатные облачка: чуть светлее и чуть гуще.
    c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.72, mid), 0.30), c, rgb(255, 206, 226))
    c = n.mix(n.math("MULTIPLY", n.step(0.46, 0.26, mid), 0.22), c, rgb(150, 40, 170))
    upper = n.step(0.45, 0.62, top)
    # Веснушки: мелкие точки по всей коже.
    cell = n.voronoi(n.pos, 8.5)
    dots = n.math("MULTIPLY", n.math("MULTIPLY", n.step(0.22, 0.13, cell), n.step(0.45, 0.6, n.noise(n.pos, 1.1, 3))), upper)
    c = n.mix(n.math("MULTIPLY", dots, 0.75), c, rgb(255, 238, 170))
    # Круглые пятна: светлая серединка, мятное колечко, ещё одно тонкое снаружи.
    s = n.voronoi(n.pos, 1.35)
    where = n.math("MULTIPLY", n.step(0.47, 0.53, n.noise(n.pos, 0.6, 2)), upper)
    where = n.math("MULTIPLY", where, n.step(0.25, 0.05, blush))
    ring = n.math("MULTIPLY", n.step(0.20, 0.225, s), n.step(0.285, 0.26, s))
    thin = n.math("MULTIPLY", n.step(0.32, 0.33, s), n.step(0.36, 0.35, s))
    c = n.mix(n.math("MULTIPLY", n.step(0.21, 0.17, s), n.math("MULTIPLY", where, 0.85)), c, rgb(255, 226, 246))
    c = n.mix(n.math("MULTIPLY", ring, where), c, rgb(92, 246, 224))
    c = n.mix(n.math("MULTIPLY", thin, n.math("MULTIPLY", where, 0.7)), c, rgb(255, 214, 120))
    # Бугорки-жемчужинки.
    p = n.voronoi(n.pos, 5.6)
    bump = n.math("MULTIPLY", n.step(0.24, 0.04, p), upper)
    c = n.mix(n.math("MULTIPLY", bump, 0.35), c, rgb(255, 236, 250))
    # Кремовый низ рук и румянец.
    under = n.mix(n.step(0.3, 0.7, n.noise(n.pos, 3, 4)), rgb(255, 214, 190), rgb(255, 240, 214))
    c = n.mix(n.step(0.42, 0.2, n.math("ADD", top, n.math("MULTIPLY", n.math("SUBTRACT", mid, 0.5), 0.2))), c, under)
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 0.75, blush), 0.95), c, rgb(255, 70, 110))
    h = n.math("ADD", n.math("ADD", n.math("MULTIPLY", bump, 0.8), n.math("MULTIPLY", n.math("ADD", n.math("MULTIPLY", ring, where), dots), 0.35)), n.math("MULTIPLY", mid, 0.35))
    return c, n.math("SUBTRACT", 0.34, n.math("MULTIPLY", bump, 0.12)), 0.0, h, 0.05


def soft(n):
    """Веки и трубочка: та же сирень, но ровная."""
    f = n.noise(n.pos, 2.4, 5, 0.6)
    c = n.mix(n.step(0.3, 0.7, f), rgb(206, 92, 226), rgb(236, 128, 226))
    dots = n.step(0.22, 0.13, n.voronoi(n.pos, 8.5))
    return n.mix(n.math("MULTIPLY", dots, 0.6), c, rgb(255, 238, 190)), 0.34, 0.0, f, 0.03


def sucker(n):
    """Присоска: lp.x от основания к серединке."""
    t = n.axis(n.lp, 0)
    c = n.mix(n.step(0.1, 0.55, t), rgb(255, 176, 170), rgb(255, 248, 226))
    c = n.mix(n.step(0.72, 0.95, t), c, rgb(240, 96, 160))
    return c, 0.32, 0.0, n.noise(n.pos, 20, 2), 0.01


def web(n):
    """Перепонка: розовая, веером жилки, по краю мятная кромка."""
    t, x = n.axis(n.lp, 0), n.axis(n.lp, 1)
    f = n.noise(n.pos, 2.4, 5)
    c = n.mix(n.step(0.0, 0.9, t), rgb(236, 74, 170), rgb(255, 160, 168))
    fan = n.math("ABSOLUTE", n.math("SINE", n.math("ADD", n.math("MULTIPLY", x, 22.0), n.math("MULTIPLY", f, 2.0))))
    c = n.mix(n.math("MULTIPLY", n.step(0.3, 0.0, fan), 0.5), c, rgb(190, 60, 210))
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 0.12, n.voronoi(n.pos, 6.0)), 0.8), c, rgb(255, 236, 170))
    c = n.mix(n.step(0.84, 0.94, t), c, rgb(120, 246, 226))
    return c, 0.36, 0.0, n.math("ADD", fan, f), 0.03


def gaze(n):
    """Радужка цвета лагуны: сверху синяя, снизу мятная, лучики и тёмный ободок. Зрачок и блики — отдельно."""
    x, y, z = (n.axis(n.lp, i) for i in range(3))
    r = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", x, x), n.math("MULTIPLY", y, y)))
    r = n.math("ADD", r, n.math("MULTIPLY", n.step(0.0, -0.05, z), 2.0))
    size = 0.74
    c = n.mix(n.step(0.86, 1.2, r), rgb(255, 253, 250), rgb(238, 206, 230))
    a = n.math("ARCTAN2", y, x)
    ray = n.math("ADD", n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", a, 34.0)), 0.14), n.noise(n.scale(n.lp, (1, 1, 0.2)), 9, 3))
    tone = n.mix(n.step(0.5, -0.5, y), rgb(24, 96, 204), rgb(86, 255, 220))
    tone = n.mix(n.math("MULTIPLY", n.step(0.45, 0.8, ray), 0.5), tone, rgb(214, 255, 236))
    tone = n.mix(n.math("MULTIPLY", n.step(0.62, 0.42, r), 0.45), tone, rgb(170, 255, 240))
    tone = n.mix(n.step(size * 0.84, size * 0.98, r), tone, rgb(30, 34, 110))
    c = n.mix(n.step(size + 0.02, size - 0.02, r), c, tone)
    return c, 0.05, 0.0, 0.0, 0.0


def smile(n):
    """Открытая улыбка: lp.x поперёк (−1…1), lp.y сверху вниз (0…1); внизу язычок."""
    x, v = n.axis(n.lp, 0), n.axis(n.lp, 1)
    d = n.math("ADD", n.math("POWER", n.math("ABSOLUTE", n.math("DIVIDE", x, 0.62)), 2.0), n.math("POWER", n.math("ABSOLUTE", n.math("DIVIDE", n.math("SUBTRACT", v, 1.05), 0.55)), 2.0))
    c = n.mix(n.step(1.1, 0.9, d), rgb(96, 14, 62), rgb(255, 112, 140))
    return c, 0.3, 0.0, 0.0, 0.0


MATERIALS.update({"skin": skin, "sucker": sucker, "web": web, "oct_eye": gaze, "smile": smile, "soft": soft, "lip": lambda n: flat(n, rgb(214, 52, 128), 0.28, 0, 0.1), "brow": lambda n: flat(n, rgb(120, 40, 170), 0.4, 0, 0.1)})


def brow(k):
    return ([front(k * x, y, 0.05) for x, y in ((0.40, 2.05), (0.52, 2.15), (0.68, 2.21), (0.86, 2.20), (1.02, 2.12), (1.14, 1.99))], [0.03, 0.07, 0.085, 0.08, 0.06, 0.025], "brow")


CHEEKS = {"R": front(1.12, -0.16), "L": front(-1.12, -0.16)}
MOUTH = {"MouthU": front(0, 0.16), "MouthD": front(0, -0.24), "MouthR": front(0.42, 0.29), "MouthL": front(-0.42, 0.29)}


def bones():
    b = {"Body": ((0, -0.4, 0), None), "Mantle1": ((0, 1.7, 0.1), "Body"), "Mantle2": ((0, 2.9, 0.26), "Mantle1"), "Siphon": ((1.5, 0.1, 0.8), "Body")}
    for side, k in (("R", 1), ("L", -1)):
        at = Vector((EYE.x * k, EYE.y, EYE.z))
        live_bones(b, side, at, "Body", brow(k))
        b["Cheek" + side] = (tuple(CHEEKS[side]), "Body")
    for name, at in MOUTH.items():
        b[name] = (tuple(at), "Body")
    for i in range(ARMS):
        last = "Body"
        for j, s in enumerate(SPOTS):
            name = f"A{i + 1}_{j + 1}"
            b[name] = (arm_at(i, s)[0], last)
            last = name
    return b


@critter
def sea_octopus():
    m = Critter("sea_octopus", bones(), 2048, 7, 0.02)
    r = m.rng
    arms = [chain([f"A{i + 1}_{j + 1}" for j in range(len(SPOTS))], SPOTS) for i in range(ARMS)]

    # Голова: круглая, без шеи.
    rows = [((0, y, z), (1, 0, 0), (0, 0, -1), q, q * 0.95, q * 1.02, 2.0) for y, q, z in HEAD]
    cheeks = [front(k * 1.12, -0.16) for k in (1, -1)]

    def shape(p, u, a):
        n1 = noise.fractal(p * 0.6, 1.0, 2.0, 2) * 0.05 * smooth(1.6, 2.4, p.y)
        puff = 0.10 * sum(math.exp(-(((p - c).length / 0.5) ** 2)) for c in cheeks)
        return p + Vector((p.x, 0, p.z)).normalized() * (n1 + puff)

    def body_weight(p):
        a, b = smooth(1.75, 2.6, p.y), smooth(2.6, 3.6, p.y)
        w = {"Body": 1 - a, "Mantle1": a * (1 - b), "Mantle2": a * b}
        for side, c in CHEEKS.items():
            q = 0.85 * math.exp(-(((p - c).length / 0.42) ** 2))
            if q > 0.02:
                w = {**{n: v * (1 - q) for n, v in w.items()}, "Cheek" + side: q}
        return w

    def paint(p, u, a):
        return p.y / 4.0, smooth(-1.3, -0.7, p.y), max(math.exp(-(((p - c).length / 0.40) ** 2)) for c in cheeks)

    # Ряды чаще, чтобы румянец и щёки лежали гладко.
    fine = []
    for i in range(len(rows) - 1):
        for h in (0, 0.5):
            a, b = rows[i], rows[i + 1]
            fine.append((tuple(mix(a[0][k], b[0][k], h) for k in range(3)), a[1], a[2], *(mix(a[k], b[k], h) for k in (3, 4, 5)), 2.0))
    fine.append(rows[-1])
    m.loft(fine, 44, "skin", body_weight, shape, paint)
    for k in (1, -1):
        name = "R" if k > 0 else "L"
        look = Vector((LOOK.x * k, 0.0, LOOK.z))
        c = Vector((EYE.x * k, EYE.y, EYE.z))
        m.live_eye(name, c, EYE_R, look, "oct_eye", "soft", brow(k), 4)
    # Улыбка лежит на коже.
    nu, nv = 16, 6
    verts, loc, faces = [], [], []
    for i in range(nu + 1):
        x = mix(-1, 1, i / nu)
        up = 0.16 + 0.13 * x * x
        deep = 0.40 * math.sqrt(max(1 - x * x, 0))
        for j in range(nv + 1):
            v = j / nv
            verts.append(front(x * 0.42, up - deep * v, 0.045 + 0.02 * math.sin(v * math.pi)))
            loc.append((x, v, 0))
    for i in range(nu):
        for j in range(nv):
            q = i * (nv + 1) + j
            faces.append((q, q + 1, q + nv + 2, q + nv + 1))
    if (verts[faces[40][1]] - verts[faces[40][0]]).cross(verts[faces[40][2]] - verts[faces[40][0]]).z > 0:
        faces = [f[::-1] for f in faces]
    # Углы рта тянут Mouth R/L, верхнюю губу — U, нижнюю — D: подняв D, рот закрывается в дугу.
    def lips(x, v):
        side = 1 - math.sqrt(max(1 - x * x, 0))
        return {"MouthR" if x > 0 else "MouthL": side, "MouthU": (1 - side) * (1 - v), "MouthD": (1 - side) * v}

    m.add(verts, faces, "smile", loc, 0.0, bone=[lips(x, v) for x, v, _ in loc])
    ring = [(x, 0.0) for x in [i / 12 * 2 - 1 for i in range(13)]] + [(x, 1.0) for x in [1 - i / 12 * 2 for i in range(1, 12)]]
    pts = [front(x * 0.43, 0.16 + 0.13 * x * x - 0.41 * math.sqrt(max(1 - x * x, 0)) * v, 0.05) for x, v in ring]
    m.bone = lambda p: lips(*ring[min(range(len(pts)), key=lambda j: (pts[j] - p).length)])
    m.tube(pts, 0.034, "lip", 7, closed=True, axis=(0, 0, 1))
    m.bone = "Siphon"
    m.tube([(1.3, 0.35, 0.7), (1.75, 0.05, 0.95), (2.05, -0.3, 1.05), (2.12, -0.42, 1.06), (2.08, -0.3, 1.05)], [0.34, 0.31, 0.25, 0.21, 0.12], "soft", 12)
    # Звёздочка-заколка.
    top = Vector((-1.25, 3.18, -0.86))
    nrm = (top - Vector((0, 1.7, 0.2))).normalized()
    ax = UP.cross(nrm).normalized()
    ay = nrm.cross(ax)
    m.bone = "Mantle2"
    for k in range(5):
        a = k / 5 * TAU + 0.3
        d = ax * math.cos(a) + ay * math.sin(a)
        m.tube([top + nrm * 0.05, top + d * 0.34 + nrm * 0.07, top + d * 0.66 + nrm * 0.02], [0.19, 0.145, 0.05], "star_orange", 8)

    # Руки с присосками.
    rows_n, seg = 26, 11
    for i in range(ARMS):
        o = out(i)
        along = (o * SLOPE.x + UP * SLOPE.y).normalized()
        side = UP.cross(o).normalized()
        under = side.cross(along).normalized()
        if under.y > 0:
            under = -under
        verts, loc, faces, w = [], [], [], []
        for a in range(rows_n + 1):
            s = (a / rows_n) ** 0.92
            c, q = arm_at(i, s)
            for k in range(seg):
                t = k / seg * TAU
                d = under * math.cos(t) * (0.84 if math.cos(t) > 0 else 1.0) + side * math.sin(t)
                verts.append(c + d * q)
                loc.append((-0.12 - 1.1 * s, 0.5 - 0.5 * math.cos(t), 0))
                w.append(blend((1 - 0.5 * smooth(0.06, 0.0, s), arms[i](s)), (0.5 * smooth(0.06, 0.0, s), {"Body": 1.0})))
        for a in range(rows_n):
            for k in range(seg):
                q = (k + 1) % seg
                faces.append((a * seg + k, a * seg + q, (a + 1) * seg + q, (a + 1) * seg + k))
        faces.append(tuple(rows_n * seg + k for k in range(seg)))
        m.facing(verts, faces)
        m.add(verts, faces, "skin", loc, 0.0, bone=w)
        s = 0.075
        while s < 0.94:
            c, q = arm_at(i, s)
            for k in (-1, 1):
                z = q * 0.36
                nrm = (under + side * k * 0.42).normalized()
                p = c + (under * 0.80 + side * k * 0.42) * q
                ax = nrm.cross(along).normalized()
                ay = ax.cross(nrm)
                prof_ = [(0.86, -0.12, 0.0), (1.0, 0.34, 0.35), (0.80, 0.50, 0.62), (0.34, 0.22, 1.0)]
                sides = 7 if s < 0.6 else 5
                verts, loc, faces = [], [], []
                for rad, h, t in prof_:
                    for g in range(sides):
                        e = g / sides * TAU
                        verts.append(p + (ax * math.cos(e) + ay * math.sin(e)) * rad * z + nrm * h * z)
                        loc.append((t, 0, 0))
                for a in range(len(prof_) - 1):
                    for g in range(sides):
                        e = (g + 1) % sides
                        faces.append((a * sides + g, a * sides + e, (a + 1) * sides + e, (a + 1) * sides + g))
                faces.append(tuple((len(prof_) - 1) * sides + g for g in range(sides)))
                m.facing(verts, faces)
                m.add(verts, faces, "sucker", loc, 0.0, bone=[arms[i](s)] * len(verts))
            s += max(0.028, q * 0.92 / LONG)

    # Перепонка между руками: край провисает дугой.
    nu, nv = 7, 8
    for i in range(ARMS):
        j = (i + 1) % ARMS
        verts, loc, w, faces = [], [], [], []
        for a in range(nu + 1):
            for b in range(nv + 1):
                x = b / nv
                edge = 0.34 - 0.13 * math.sin(x * math.pi)
                s = edge * a / nu
                pa, qa = arm_at(i, s)
                pb, qb = arm_at(j, s)
                p = pa.lerp(pb, x)
                mid = Vector((p.x, 0, p.z))
                p += mid.normalized() * (0.10 * math.sin(x * math.pi) * (1 + a / nu)) + UP * 0.12 * math.sin(x * math.pi)
                verts.append(p)
                loc.append((a / nu, x, i))
                q = smooth(0, 1, x)
                w.append(blend(((1 - q), arms[i](s)), (q, arms[j](s))))
        for a in range(nu):
            for b in range(nv):
                k = nv + 1
                faces.append((a * k + b, a * k + b + 1, (a + 1) * k + b + 1, (a + 1) * k + b))
        m.add(verts, faces, "web", loc, 0.0, bone=w)
    m.two_sided.add("web")

    # Для пробного рендера: руки чуть подкручены.
    m.pose = {}
    for i in range(ARMS):
        side = UP.cross(out(i)).normalized()
        for j in range(len(SPOTS)):
            m.pose[f"A{i + 1}_{j + 1}"] = (side, (-0.12 if j < 3 else 0.10 + 0.05 * j) * (1 if i % 2 else 0.6))
    m.finish(view=(0.35, 0.15, -1.2))


if __name__ == "__main__":
    main()
