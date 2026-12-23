"""Птицы над гаванью: чайка и пеликан. Крыло из двух частей, перья отдельные.

Летят в −Z. Плечо крыла — нулевая точка *_wing, растёт в +X; кисть *_wing_tip крепится к концу
крыла (x = WING). Верх и низ одинаковые: левое крыло — то же, повёрнутое вокруг Z на 180°.
*_sit — птица на столбике, крылья сложены, лапы стоят на y = 0.
Запуск: blender -b --factory-startup --python art/harbor/creatures.py -- gull_body
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harborkit import MATERIALS, Matrix, Model, Vector, flat, rgb  # noqa: E402

TAU = math.tau


# --- Материалы ------------------------------------------------------------------------


def plume(light, dark, tip=None, start=0.62):
    """Одно перо: lp = (доля длины, поперёк −1…1, номер). Светлый стержень, бородки наискось."""
    def make(n):
        t, s = n.axis(n.lp, 0), n.math("ABSOLUTE", n.axis(n.lp, 1))
        barb = n.math("SINE", n.math("ADD", n.math("MULTIPLY", t, 70.0), n.math("MULTIPLY", s, -14.0)))
        barb = n.step(-0.4, 0.9, barb)
        c = n.mix(n.math("MULTIPLY", barb, 0.35), light, dark)
        c = n.mix(n.math("MULTIPLY", n.step(0.55, 1.0, s), 0.5), c, dark)
        c = n.mix(n.math("MULTIPLY", n.step(0.35, 0.0, t), 0.45), c, dark)
        if tip:
            c = n.mix(n.step(start, start + 0.1, t), c, tip)
        c = n.mix(n.math("MULTIPLY", n.step(0.1, 0.03, s), 0.6), c, rgb(250, 246, 236))
        return c, 0.62, 0.0, n.math("ADD", n.math("MULTIPLY", barb, 0.5), n.step(0.12, 0.0, s)), 0.012
    return make


def down(light, dark, k):
    """Пух корпуса: чешуйки перьев рядами."""
    def make(n):
        cell = n.voronoi(n.scale(n.pos, (1, 0.62, 1)), k)
        soft = n.noise(n.pos, 1.6, 3)
        c = n.mix(n.step(0.25, 0.62, cell), light, dark)
        c = n.mix(n.math("MULTIPLY", n.step(0.4, 0.75, soft), 0.35), c, dark)
        return c, 0.75, 0.0, n.math("SUBTRACT", 1.0, cell), 0.035
    return make


WHITE, SHADE, GREY, SLATE, INK = rgb(255, 253, 248), rgb(206, 216, 232), rgb(168, 184, 208), rgb(112, 130, 164), rgb(30, 32, 48)
MATERIALS.update({
    "b_white": down(WHITE, SHADE, 7.0),
    "b_mantle": down(GREY, SLATE, 7.0),
    "b_pelican": down(rgb(255, 246, 232), rgb(232, 206, 186), 5.0),
    "p_grey": plume(GREY, SLATE, WHITE, 0.86),
    "p_covert": plume(rgb(196, 208, 226), SLATE),
    "p_black": plume(rgb(120, 134, 164), rgb(70, 80, 110), INK, 0.4),
    "p_white": plume(WHITE, SHADE),
    "p_cream": plume(rgb(255, 246, 230), rgb(236, 206, 178)),
    "p_coal": plume(rgb(78, 74, 96), rgb(40, 38, 56), INK, 0.5),
    "bill": lambda n: flat(n, rgb(255, 176, 30), 0.3, 0, 0.12),
    "bill_red": lambda n: flat(n, rgb(236, 66, 40), 0.3, 0, 0.05),
    "pouch": lambda n: flat(n, rgb(255, 122, 40), 0.35, 0, 0.25),
    "foot": lambda n: flat(n, rgb(255, 140, 48), 0.45, 0, 0.2),
    "iris_y": lambda n: flat(n, rgb(255, 214, 60), 0.15, 0, 0),
    "shine": lambda n: flat(n, rgb(255, 255, 255), 0.1, 0, 0),
    "blush": lambda n: flat(n, rgb(255, 172, 150), 0.6, 0, 0),
})


# --- Части ----------------------------------------------------------------------------


def plume_at(m, root, tip, width, mat, up=(0, 1, 0), bend=0.0, thin=0.09, rows=5):
    """Перо от root к tip: ромб в сечении, шире к концу, кончик закруглён."""
    root, tip, up = Vector(root), Vector(tip), Vector(up).normalized()
    d = tip - root
    side = d.cross(up).normalized()
    shape = [(0, 0.45), (0.3, 0.86), (0.68, 1.0), (0.9, 0.72), (1, 0.16)] if rows == 5 else [(0, 0.5), (0.6, 1.0), (0.88, 0.72), (1, 0.15)]
    verts, local, faces = [], [], []
    for t, w in shape:
        p = root + d * t + up * bend * t * t
        h = width * thin * (1.1 - 0.7 * t)
        for x, y in ((-1, 0), (0, 1), (1, 0), (0, -1)):
            verts.append(p + side * x * w * width / 2 + up * y * h)
            local.append((t, x, 0))
    n = len(shape)
    for i in range(n - 1):
        for k in range(4):
            q = (k + 1) % 4
            faces.append((i * 4 + k, i * 4 + 4 + k, i * 4 + 4 + q, i * 4 + q))
    faces += [(0, 1, 2, 3), tuple(reversed(range(n * 4 - 4, n * 4)))]
    f = faces[0]
    if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]]).dot(up - side) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    m.add(verts, faces, mat, local)


def arm(m, pts, radii, mat, squash=0.55):
    """Плечо и кисть под перьями: сплюснутая трубка."""
    seg, verts, local, faces = 8, [], [], []
    for (x, z), r in zip(pts, radii):
        for k in range(seg):
            a = k / seg * TAU
            verts.append(Vector((x, math.sin(a) * r * squash, z + math.cos(a) * r)))
            local.append((x, math.sin(a), 0))
    for i in range(len(pts) - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, i * seg + seg + q, i * seg + seg + k))
    faces += [tuple(reversed(range(seg))), tuple((len(pts) - 1) * seg + k for k in range(seg))]
    f = faces[0]
    n = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]])
    if n.dot(verts[f[0]] - Vector((pts[0][0], 0, pts[0][1]))) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    m.add(verts, faces, mat, local, 0)


def inner(m, span, chord, mats, count=7):
    """Плечевая часть: маховые перья и два ряда кроющих сверху и снизу."""
    skin, big, small = mats
    arm(m, [(-0.12 * span, -0.05 * chord), (0.4 * span, -0.2 * chord), (span * 1.02, -0.3 * chord)],
        [0.2 * chord, 0.17 * chord, 0.12 * chord], skin, 0.42)
    for i in range(count):
        t = i / (count - 1)
        x = span * (0.02 + 0.96 * t)
        z = -chord * (0.02 + 0.24 * t)
        plume_at(m, (x, 0, z), (x + 0.1 * chord, 0, z + chord * (0.84 + 0.1 * math.sin(t * 3))), span / count * 1.65, big, rows=4)
    for s in (-1, 1):
        for i in range(4):
            t = (i + 0.4) / 4
            x, z = span * t, -chord * (0.1 + 0.22 * t)
            plume_at(m, (x, s * 0.05 * chord, z), (x + 0.06 * chord, s * 0.03 * chord, z + chord * 0.5), span / 4 * 1.45, small, (0, s, 0), thin=0.07, rows=4)


def outer(m, span, chord, mats, count=8):
    """Кисть: длинные маховые веером, между концами просветы, как пальцы."""
    skin, big, small = mats
    z0 = -0.3 * chord
    arm(m, [(-0.04 * span, z0), (0.22 * span, z0 - 0.02 * chord), (0.5 * span, z0 + 0.12 * chord)],
        [0.125 * chord, 0.1 * chord, 0.035 * chord], skin, 0.42)
    for i in range(count):
        t = i / (count - 1)
        a = 1.42 - 1.12 * t ** 0.85  # от «назад» к «вбок»
        size = chord * 0.86 + (span * 0.72 - chord * 0.5) * math.sin(min(1, t * 1.12) * math.pi / 2) ** 1.4
        root = Vector((span * 0.44 * t, (i % 2 - 0.5) * 0.012 * chord, z0 + 0.1 * chord * t))
        plume_at(m, root, root + Vector((math.cos(a), 0, math.sin(a))) * size, chord * 0.235, big, rows=4)
    for s in (-1, 1):
        for i in range(4):
            t = (i + 0.3) / 4
            a = 1.35 - 0.8 * t
            root = Vector((span * 0.34 * t, s * 0.045 * chord, z0))
            plume_at(m, root, root + Vector((math.cos(a), 0, math.sin(a))) * chord * 0.52, chord * 0.24, small, (0, s, 0), thin=0.07, rows=4)


def bird_eye(m, x, y, z, r, iris="iris_y"):
    """Глаз по обе стороны головы: радужка, зрачок, блик."""
    for s in (-1, 1):
        at, n = m.surface((s * 5, y, z), (-s, 0, 0))
        n = (n + Vector((s * 0.6, 0, -0.35))).normalized()
        m.blob(at - n * r * 0.35, (r, r, r), iris, 2)
        m.blob(at + n * r * 0.34, (r * 0.62, r * 0.66, r * 0.62), "black", 1)
        m.blob(at + n * r * 0.86 + Vector((0, r * 0.3, -r * 0.18)), (r * 0.2,) * 3, "shine", 1)


def webbed(m, at, size, mat="foot"):
    """Лапа с перепонкой, стоит на y = at.y."""
    at = Vector(at)
    toes = [at + Vector((math.sin(a) * size, 0.02, -math.cos(a) * size)) for a in (-0.6, 0, 0.6)]
    for t in toes:
        m.tube([at + Vector((0, 0.05, 0)), at.lerp(t, 0.6) + Vector((0, 0.045, 0)), t], [size * 0.14, size * 0.11, size * 0.06], mat, 5)
    m.sheet([[at + Vector((0, 0.05, 0))] * 3, [t.lerp(at, 0.12) + Vector((0, 0.02, 0)) for t in toes]], mat)


def tail(m, z, y, length, width, mat, count=6, tilt=0.0):
    for i in range(count):
        a = (i / (count - 1) - 0.5) * 0.95
        up = 0.012 * abs(i - count // 2)
        root = Vector((math.sin(a) * 0.1, y - up, z))
        plume_at(m, root, root + Vector((math.sin(a) * length, tilt * length, math.cos(a) * length)), width, mat)


# --- Чайка ----------------------------------------------------------------------------

GULL_WING, GULL_TIP, GULL_CHORD = 1.2, 1.75, 0.95


def gull_head(m, o, k=1.0):
    """Клюв с крючком и красным пятном; o — середина головы."""
    o = Vector(o)
    m.tube([o + Vector(p) * k for p in ((0, 0.03, -0.2), (0, 0.02, -0.36), (0, -0.01, -0.5), (0, -0.09, -0.58))],
           [0.105 * k, 0.085 * k, 0.06 * k, 0.012 * k], "bill", 7)
    m.tube([o + Vector(p) * k for p in ((0, -0.06, -0.19), (0, -0.075, -0.34), (0, -0.09, -0.48))], [0.08 * k, 0.06 * k, 0.012 * k], "bill", 7)
    m.blob(o + Vector((0, -0.085, -0.41)) * k, (0.05 * k, 0.035 * k, 0.05 * k), "bill_red", 1)


def gull_body():
    """Корпус чайки длиной около 2.8, лапы поджаты; плечи в точках (±0.2, 0.12, −0.15)."""
    m = Model("harbor", "gull_body", 512, seed=144, bevel=0.01)
    m.fuse("b_white", [((0, 0, 0.0), (0.37, 0.34, 0.78)), ((0, 0.15, -0.88), (0.265, 0.26, 0.28)), ((0, -0.05, -0.3), (0.34, 0.3, 0.5))],
           [[((0, 0.02, -0.4), 0.29), ((0, 0.12, -0.8), 0.23)], [((0, 0.02, 0.5), 0.24), ((0, 0.05, 1.0), 0.1)]], 0.035, 4, 520)
    m.fuse("b_mantle", [((0, 0.17, 0.05), (0.31, 0.22, 0.62))], [], 0.035, 3, 180)
    tail(m, 0.78, 0.06, 0.66, 0.21, "p_white")
    for s in (-1, 1):  # перья на плечах и пояснице
        for i in range(3):
            root = Vector((s * (0.13 + 0.05 * i), 0.31 - 0.05 * i, 0.12 + 0.02 * i))
            plume_at(m, root, root + Vector((s * 0.02, -0.12, 0.55)), 0.2, "p_covert", (s * 0.4, 1, 0), rows=4)
    gull_head(m, (0, 0.13, -0.95))
    bird_eye(m, 0, 0.21, -0.97, 0.068)
    for s in (-1, 1):  # поджатые лапы
        m.tube([(s * 0.13, -0.27, 0.35), (s * 0.13, -0.27, 0.62), (s * 0.12, -0.2, 0.92)], [0.05, 0.034, 0.03], "foot", 6)
        m.tube([(s * 0.12, -0.2, 0.9), (s * 0.12, -0.13, 1.1), (s * 0.12, -0.12, 1.24)], [0.04, 0.075, 0.015], "foot", 6)
    m.finish(view=(1, 0.45, -1), angle=50)


def gull_wing():
    """Плечевая часть крыла чайки: от плеча до локтя, 1.2."""
    m = Model("harbor", "gull_wing", 512, seed=145, bevel=0.01)
    inner(m, GULL_WING, GULL_CHORD, ("b_white", "p_grey", "p_covert"))
    m.finish(view=(0.3, 1, -0.7), angle=50)


def gull_wing_tip():
    """Кисть крыла чайки с чёрными концами перьев, 1.75."""
    m = Model("harbor", "gull_wing_tip", 512, seed=146, bevel=0.01)
    outer(m, GULL_TIP, GULL_CHORD, ("b_white", "p_black", "p_covert"))
    m.finish(view=(0.3, 1, -0.7), angle=50)


def folded(m, x, y, z, k, mats, drop=0.35, cover="b_mantle"):
    """Сложенное крыло на боку: ряды перьев от плеча к хвосту."""
    big, small, dark = mats
    for s in (-1, 1):
        for i in range(4):
            root = Vector((s * x * (1.02 - 0.05 * i), y - 0.02 * i * k, z + 0.1 * i * k))
            plume_at(m, root, root + Vector((-s * 0.16 * k, -drop * k * (0.9 - 0.12 * i), (1.35 + 0.1 * i) * k)), 0.2 * k, dark, (s, 0.35, 0))
        for i in range(5):
            root = Vector((s * x * 1.05, y + (0.16 - 0.1 * i) * k, z + 0.02 * k))
            plume_at(m, root, root + Vector((-s * 0.05 * k, -0.2 * k, (0.95 - 0.06 * i) * k)), 0.22 * k, big, (s, 0.35, 0))
        for i in range(5):
            root = Vector((s * x * 1.1, y + (0.17 - 0.1 * i) * k, z - 0.12 * k))
            plume_at(m, root, root + Vector((0, -0.12 * k, 0.5 * k)), 0.2 * k, small, (s, 0.3, 0), rows=4)
        # Плечо закрывает корни перьев, иначе крыло выглядит дощечкой.
        m.blob((s * x * 0.98, y - 0.02 * k, z + 0.02 * k), (0.12 * k, 0.33 * k, 0.24 * k), cover, 2)


def gull_sit():
    """Чайка стоит на столбике: лапы на y = 0, крылья сложены."""
    m = Model("harbor", "gull_sit", 512, seed=147, bevel=0.01)
    m.fuse("b_white", [((0, 0.86, 0.05), (0.37, 0.38, 0.62)), ((0, 1.5, -0.5), (0.27, 0.27, 0.28)), ((0, 0.92, -0.3), (0.34, 0.36, 0.36))],
           [[((0, 1.0, -0.36), 0.29), ((0, 1.45, -0.46), 0.22)], [((0, 0.86, 0.45), 0.25), ((0, 0.8, 0.95), 0.09)]], 0.035, 4, 640)
    m.fuse("b_mantle", [((0, 1.06, 0.12), (0.31, 0.24, 0.52))], [], 0.035, 3, 160)
    tail(m, 0.75, 0.82, 0.55, 0.2, "p_white", 5, -0.12)
    folded(m, 0.35, 0.96, -0.22, 0.98, ("p_grey", "p_covert", "p_black"))
    gull_head(m, (0, 1.49, -0.57))
    bird_eye(m, 0, 1.57, -0.6, 0.068)
    for s in (-1, 1):
        m.tube([(s * 0.15, 0.6, 0.02), (s * 0.15, 0.32, 0.04), (s * 0.15, 0.04, 0.0)], [0.06, 0.035, 0.035], "foot", 6)
        webbed(m, (s * 0.15, 0, 0), 0.26)
    m.finish(view=(1, 0.3, -1), angle=50)


# --- Пеликан --------------------------------------------------------------------------

PEL_WING, PEL_TIP, PEL_CHORD = 2.1, 2.7, 1.45


def pelican_bill(m, o, k=1.0, dip=0.12):
    """Огромный клюв с мешком; o — середина головы, клюв вперёд и вниз."""
    o = Vector(o)
    d = Vector((0, -dip, -1)).normalized()
    line = [o + d * t * k + Vector((0, y, 0)) * k for t, y in ((0.18, 0.02), (0.6, 0.0), (1.2, -0.01), (1.62, -0.04), (1.72, -0.14))]
    m.tube(line, [0.17 * k, 0.15 * k, 0.13 * k, 0.1 * k, 0.02 * k], "bill", 8)
    m.fuse("pouch", [(o + d * 0.72 * k + Vector((0, -0.2, 0)) * k, (0.17 * k, 0.24 * k, 0.58 * k))],
           [[(o + d * 0.22 * k + Vector((0, -0.14, 0)) * k, 0.16 * k), (o + d * 1.55 * k + Vector((0, -0.08, 0)) * k, 0.06 * k)]], 0.05, 4, 260)
    m.blob(o + d * 1.66 * k + Vector((0, -0.08, 0)) * k, (0.06 * k, 0.09 * k, 0.08 * k), "bill_red", 1)


def pelican_body():
    """Пеликан в полёте, длина около 5: шея сложена, клюв лежит на груди. Плечи (±0.36, 0.2, −0.25)."""
    m = Model("harbor", "pelican_body", 512, seed=148, bevel=0.015)
    m.fuse("b_pelican", [((0, 0, 0.1), (0.64, 0.6, 1.3)), ((0, 0.52, -1.42), (0.36, 0.35, 0.4))],
           [[((0, 0.0, -0.8), 0.46), ((0, 0.1, -1.25), 0.33), ((0, 0.5, -1.35), 0.27)], [((0, 0.05, 0.9), 0.4), ((0, 0.1, 1.6), 0.16)]], 0.06, 4, 620)
    for i in range(4):  # хохолок
        root = Vector((0, 0.72 - 0.07 * i, -1.2 + 0.06 * i))
        plume_at(m, root, root + Vector((0, 0.1 - 0.12 * i, 0.42)), 0.14, "p_cream", (1, 0, 0), rows=4)
    tail(m, 1.35, 0.1, 0.8, 0.32, "p_cream")
    for s in (-1, 1):
        for i in range(3):
            root = Vector((s * (0.22 + 0.1 * i), 0.55 - 0.08 * i, 0.1))
            plume_at(m, root, root + Vector((s * 0.04, -0.2, 0.95)), 0.34, "p_cream", (s * 0.4, 1, 0), rows=4)
        m.tube([(s * 0.24, -0.48, 0.7), (s * 0.24, -0.44, 1.2), (s * 0.22, -0.32, 1.6)], [0.09, 0.06, 0.05], "foot", 6)
        m.tube([(s * 0.22, -0.32, 1.58), (s * 0.22, -0.24, 1.86), (s * 0.22, -0.22, 2.1)], [0.07, 0.15, 0.03], "foot", 6)
        m.blob((s * 0.27, 0.5, -1.56), (0.12, 0.13, 0.14), "blush", 2)
    pelican_bill(m, (0, 0.46, -1.56))
    bird_eye(m, 0, 0.62, -1.56, 0.09)
    m.finish(view=(1, 0.4, -1), angle=50)


def pelican_wing():
    m = Model("harbor", "pelican_wing", 512, seed=149, bevel=0.015)
    inner(m, PEL_WING, PEL_CHORD, ("b_pelican", "p_coal", "p_cream"), 8)
    m.finish(view=(0.3, 1, -0.7), angle=50)


def pelican_wing_tip():
    m = Model("harbor", "pelican_wing_tip", 512, seed=150, bevel=0.015)
    outer(m, PEL_TIP, PEL_CHORD, ("b_pelican", "p_coal", "p_cream"), 8)
    m.finish(view=(0.3, 1, -0.7), angle=50)


def pelican_sit():
    """Пеликан стоит: лапы на y = 0, клюв прижат к груди."""
    m = Model("harbor", "pelican_sit", 512, seed=151, bevel=0.015)
    m.fuse("b_pelican", [((0, 1.45, 0.1), (0.66, 0.68, 0.98)), ((0, 2.85, -0.55), (0.36, 0.36, 0.4)), ((0, 1.4, -0.4), (0.56, 0.58, 0.6))],
           [[((0, 1.7, -0.55), 0.42), ((0, 2.1, -0.3), 0.3), ((0, 2.45, -0.25), 0.26), ((0, 2.8, -0.45), 0.26)], [((0, 1.4, 0.8), 0.4), ((0, 1.25, 1.4), 0.14)]], 0.06, 4, 820)
    for i in range(4):
        root = Vector((0, 3.05 - 0.09 * i, -0.33 + 0.04 * i))
        plume_at(m, root, root + Vector((0, 0.06 - 0.14 * i, 0.4)), 0.14, "p_cream", (1, 0, 0), rows=4)
    tail(m, 1.15, 1.28, 0.6, 0.3, "p_cream", 5, -0.15)
    folded(m, 0.62, 1.66, -0.35, 1.5, ("p_cream", "p_cream", "p_coal"), cover="b_pelican")
    pelican_bill(m, (0, 2.8, -0.68), 1.0, 0.75)
    for s in (-1, 1):
        m.blob((s * 0.27, 2.82, -0.68), (0.12, 0.13, 0.14), "blush", 2)
        m.tube([(s * 0.27, 0.95, 0.05), (s * 0.27, 0.45, 0.08), (s * 0.27, 0.06, 0.0)], [0.12, 0.07, 0.07], "foot", 6)
        webbed(m, (s * 0.27, 0, 0), 0.46)
    bird_eye(m, 0, 2.95, -0.69, 0.09)
    m.finish(view=(1, 0.3, -1), angle=50)


ALL = [gull_body, gull_wing, gull_wing_tip, gull_sit, pelican_body, pelican_wing, pelican_wing_tip, pelican_sit]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
