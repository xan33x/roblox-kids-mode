"""Общее для ведёр, предметов тренировки и удочек: материалы и тела вращения в любую сторону."""

import math

from harborkit import MATERIALS, Vector, bare_metal, cloth, flat, painted_metal, polyp, rgb, stone, wood

TAU = math.tau


def copper(n):
    c, r, m, h, d = bare_metal(n, rgb(226, 128, 78), rgb(150, 74, 44))
    green = n.step(0.6, 0.74, n.noise(n.pos, 1.6, 6, 0.65))
    c = n.mix(n.math("MULTIPLY", green, 0.8), c, rgb(98, 176, 148))
    return c, n.math("ADD", r, n.math("MULTIPLY", green, 0.4)), 0.75, h, d


def crystal(r, g, b, light=(236, 250, 255)):
    """Гранёный самоцвет: каждая грань своего тона — по наклону к свету."""
    def make(n):
        up = n.step(-0.5, 0.5, n.axis(n.normal, 2))
        side = n.step(-0.7, 0.7, n.axis(n.normal, 0))
        c = n.mix(up, rgb(int(r * 0.5), int(g * 0.6), int(b * 0.82)), rgb(r, g, b))
        flash = n.step(0.45, 0.75, n.math("SINE", n.math("ADD", n.math("MULTIPLY", up, 7.0), n.math("MULTIPLY", side, 11.0))))
        c = n.mix(n.math("MULTIPLY", flash, 0.8), c, rgb(*light))
        return c, 0.06, 0.1, 0.0, 0.0
    return make


def bamboo(n):
    x = n.axis(n.lp, 0)
    fiber = n.noise(n.scale(n.lp, (0.6, 30, 30)), 2.2, 3)
    c = n.mix(n.step(0.3, 0.7, fiber), rgb(226, 190, 104), rgb(196, 156, 76))
    c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.75, n.noise(n.pos, 1.2, 4)), 0.4), c, rgb(150, 164, 84))
    return c, 0.42, 0.0, n.math("ADD", n.math("MULTIPLY", fiber, 0.4), n.math("MULTIPLY", x, 0.0)), 0.02


def cork(n):
    a = n.noise(n.pos, 9, 4, 0.7)
    c = n.mix(n.step(0.35, 0.65, a), rgb(216, 176, 122), rgb(182, 138, 88))
    pits = n.step(0.66, 0.74, n.noise(n.pos, 16, 3))
    return n.mix(pits, c, rgb(92, 62, 40)), 0.9, 0.0, n.math("SUBTRACT", 0.0, pits), 0.03


def banana(n):
    spot = n.step(0.6, 0.7, n.noise(n.pos, 5, 4))
    c = n.mix(n.math("MULTIPLY", spot, 0.75), rgb(255, 214, 56), rgb(130, 86, 36))
    return c, 0.5, 0.0, spot, 0.01


def lava(n):
    crack = n.step(0.05, 0.012, n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.pos, 3.2, 3), 0.5)))
    c = n.mix(n.noise(n.pos, 5, 4), rgb(40, 28, 32), rgb(84, 62, 66))
    c = n.mix(crack, c, rgb(255, 120, 26))
    return c, n.math("SUBTRACT", 0.75, n.math("MULTIPLY", crack, 0.5)), 0.0, n.math("SUBTRACT", 0.0, crack), 0.05


def marble(n):
    """Белый мрамор с бирюзовыми прожилками."""
    vein = n.step(0.045, 0.0, n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.pos, 1.7, 5, 0.6, 1.2), 0.5)))
    c = n.mix(n.noise(n.pos, 2.4, 4), rgb(255, 252, 244), rgb(236, 232, 220))
    return n.mix(n.math("MULTIPLY", vein, 0.6), c, rgb(112, 196, 188)), 0.22, 0.0, 0.0, 0.0


def bronze_old(n):
    """Старая бронза: в пятнах бирюзовой патины."""
    c, r, m, h, d = bare_metal(n, rgb(196, 128, 62), rgb(112, 70, 38))
    green = n.step(0.44, 0.6, n.noise(n.pos, 2.2, 6, 0.65))
    c = n.mix(n.math("MULTIPLY", green, 0.9), c, rgb(76, 172, 146))
    return c, n.math("ADD", r, n.math("MULTIPLY", green, 0.4)), 0.6, h, d


def plain(r, g, b, rough=0.45, metal=0.0, dirt=0.2):
    return lambda n: flat(n, rgb(r, g, b), rough, metal, dirt)


MATERIALS.update({
    "copper": copper,
    "gold": lambda n: bare_metal(n, rgb(255, 204, 70), rgb(246, 178, 46)),
    "gold_light": lambda n: bare_metal(n, rgb(255, 230, 140), rgb(255, 214, 104)),
    "tin": lambda n: bare_metal(n, rgb(196, 202, 210), rgb(164, 172, 182)),
    "rust": lambda n: painted_metal(n, rgb(150, 92, 66), 1.0),
    "rust_blue": lambda n: painted_metal(n, rgb(60, 116, 150), 1.0),
    "rust_iron": lambda n: painted_metal(n, rgb(88, 92, 100), 1.0),
    "ice_gem": crystal(110, 196, 246),
    "marble": marble,
    "bronze": lambda n: bare_metal(n, rgb(232, 158, 74), rgb(160, 98, 46)),
    "bronze_old": bronze_old,
    "emerald_gem": crystal(24, 206, 140, (214, 255, 232)),
    "sea_gem": crystal(48, 226, 214),
    "violet_gem": crystal(170, 104, 255, (246, 226, 255)),
    "fire_gem": crystal(255, 110, 36, (255, 238, 170)),
    "ruby": crystal(236, 44, 74, (255, 200, 206)),
    "bamboo": bamboo,
    "driftwood": lambda n: wood(n, rgb(188, 170, 146), rgb(120, 100, 82), 0.5),
    "walnut": lambda n: wood(n, rgb(142, 88, 50), rgb(78, 44, 26), 0.1),
    "cork": cork,
    "banana": banana,
    "banana_in": plain(255, 244, 206, 0.6),
    "lava": lava,
    "bone": plain(246, 240, 222, 0.6, 0, 0.3),
    "pearl": plain(252, 246, 255, 0.1, 0.1, 0.0),
    "clam": lambda n: polyp(n, rgb(236, 120, 160), rgb(255, 214, 226), rgb(200, 80, 130), 3),
    "leaf_wet": plain(46, 134, 74, 0.25, 0, 0.5),
    "leaf_light": plain(98, 186, 88, 0.25, 0, 0.4),
    "denim": lambda n: cloth(n, rgb(96, 136, 196), rgb(58, 92, 150)),
    "denim_dark": lambda n: cloth(n, rgb(66, 96, 150), rgb(40, 64, 110)),
    "captain": lambda n: cloth(n, rgb(44, 62, 116), rgb(28, 40, 80)),
    "sack": lambda n: cloth(n, rgb(224, 192, 132), rgb(180, 144, 88), 18),
    "paper": plain(246, 230, 184, 0.85, 0, 0.35),
    "sole": plain(238, 236, 228, 0.7, 0, 0.5),
    "screen": plain(28, 44, 66, 0.06, 0, 0.0),
    "screen_on": plain(96, 196, 236, 0.08, 0, 0.0),
    "bottle_green": plain(74, 172, 104, 0.05, 0, 0.1),
    "bottle_aqua": plain(128, 212, 196, 0.05, 0, 0.1),
    "cone": plain(255, 112, 28, 0.45, 0, 0.3),
    "statue": lambda n: stone(n, rgb(178, 190, 186), rgb(116, 132, 134), 0.6, 2),
    "tire_black": plain(52, 54, 62, 0.8, 0, 0.3),
    "ink": plain(34, 30, 44, 0.5, 0, 0.1),
    "slate_grip": plain(44, 48, 60, 0.75, 0, 0.2),
    "teal_grip": plain(28, 96, 116, 0.6, 0, 0.2),
})


def frame(axis):
    a = Vector(axis).normalized()
    side = a.cross(Vector((0.0, 1.0, 0.0)) if abs(a.y) < 0.9 else Vector((0.0, 0.0, 1.0))).normalized()
    return a, side, a.cross(side)


def spin(m, at, axis, profile, mat, seg=14, smooth=True, turn=0.0, squash=1.0):
    """Тело вращения вокруг любой оси: profile — [(радиус, путь вдоль оси)]. squash — сплющенность."""
    a, side, up = frame(axis)
    at = Vector(at)
    verts, local, faces = [], [], []
    for r, h in profile:
        for k in range(seg):
            t = k / seg * TAU + turn
            verts.append(at + a * h + side * math.cos(t) * r + up * math.sin(t) * r * squash)
            local.append((h, math.cos(t) * r, math.sin(t) * r))
    for i in range(len(profile) - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple((len(profile) - 1) * seg + k for k in range(seg)))
    m.add(verts, faces, mat, local, None, smooth)


def ring(m, at, axis, r, thick, mat, seg=18, sides=6):
    a, side, up = frame(axis)
    at = Vector(at)
    m.tube([at + side * math.cos(k / seg * TAU) * r + up * math.sin(k / seg * TAU) * r for k in range(seg)], thick, mat, sides, closed=True)


def plate(m, points, normal, thick, mat, smooth=False):
    """Плоская фигура по контуру; порядок обхода исправляется сам."""
    n = Vector(normal).normalized() * thick
    pts = [Vector(p) for p in points]
    area = sum((a.cross(b) for a, b in zip(pts, pts[1:] + pts[:1])), Vector())
    if area.dot(n) < 0:
        pts.reverse()
    c = sum(pts, Vector()) / len(pts)
    k = len(pts)
    verts = [c + n, *[p + n for p in pts], c, *pts]
    faces = [(0, 1 + i, 1 + (i + 1) % k) for i in range(k)] + [(k + 1, k + 2 + (i + 1) % k, k + 2 + i) for i in range(k)]
    faces += [(1 + i, k + 2 + i, k + 2 + (i + 1) % k, 1 + (i + 1) % k) for i in range(k)]
    m.add(verts, faces, mat, verts, None, smooth)


def arc(center, r, a0, a1, n, u, v):
    """Точки дуги в плоскости (u, v)."""
    c, u, v = Vector(center), Vector(u), Vector(v)
    return [c + u * math.cos(a0 + (a1 - a0) * i / (n - 1)) * r + v * math.sin(a0 + (a1 - a0) * i / (n - 1)) * r for i in range(n)]


def gem(m, at, axis, r, length, mat, seg=6):
    """Кристалл с двумя остриями."""
    spin(m, at, axis, [(0.001, -length * 0.4), (r, -length * 0.08), (r * 0.92, length * 0.25), (0.001, length * 0.6)], mat, seg, False)


def main(builders):
    import sys
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for name, build in builders.items():
        if not names or name in names:
            build()
