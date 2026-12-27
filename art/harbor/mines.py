"""Край моря: щит «DANGER MINES» на дне и сама мина. Ставит их client/Controllers/SeaEdge.

/opt/homebrew/bin/blender -b -P art/harbor/mines.py -- mine_sign sea_mine
Щит: ноль на дне, середина доски в 11 студах, лицом в −Z (к берегу). Мина: ноль в середине шара,
лампочку сверху добавляет игра, она мигает. Шрифт — Montserrat Black из Roblox Studio.
"""

import glob
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector

from aquarium_decor import Deco
from harborkit import MATERIALS, painted_metal, rgb
from kraken import Quick

TAU = math.tau
FONT = glob.glob("/Applications/RobloxStudio.app/Contents/Resources/content/fonts/Montserrat-Black.ttf")[0]


def hazard(n):
    """Жёлто-чёрные косые полосы, краска местами слезла."""
    c, rough, metal, h, depth = painted_metal(n, rgb(250, 196, 28), 0.55)
    slope = n.math("ADD", n.axis(n.pos, 0), n.axis(n.pos, 2))
    stripe = n.step(-0.06, 0.06, n.math("SINE", n.math("MULTIPLY", slope, 6.2)))
    dark, rough2, _, _, _ = painted_metal(n, rgb(30, 28, 34), 0.45)
    return n.mix(stripe, c, dark), rough, metal, h, depth


MATERIALS.update({
    "m_hazard": hazard,
    "m_plate": lambda n: painted_metal(n, rgb(252, 200, 34), 0.42),
    "m_ink": lambda n: painted_metal(n, rgb(28, 26, 32), 0.28),
    "m_red": lambda n: painted_metal(n, rgb(222, 44, 36), 0.35),
    "m_hull": lambda n: painted_metal(n, rgb(62, 72, 88), 0.75),
    "m_band": lambda n: painted_metal(n, rgb(104, 62, 46), 0.9),
})


class Danger(Deco, Quick):
    """Детали аквариума (ракушки, трава) и запекание на видеокарте."""

    def __init__(self, category, name, tex, seed, bevel):
        Deco.__init__(self, name, tex, seed, bevel, category)

    def text(self, body, center, tall, wide, thick, mat):
        """Выпуклые буквы лицом в −Z, не шире wide."""
        cu = bpy.data.curves.new("text", "FONT")
        cu.body, cu.font, cu.align_x, cu.align_y = body, bpy.data.fonts.load(FONT), "CENTER", "CENTER"
        cu.resolution_u, cu.extrude, cu.bevel_depth, cu.bevel_resolution = 3, 0.045, 0.02, 1
        o = bpy.data.objects.new("text", cu)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        xs, ys = [v.co.x for v in me.vertices], [v.co.y for v in me.vertices]
        k = min(tall / (max(ys) - min(ys)), wide / (max(xs) - min(xs)))
        mx, my = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
        c = Vector(center)
        # Зритель стоит со стороны −Z: его правая сторона — это −X.
        verts = [c + Vector((-(v.co.x - mx) * k, (v.co.y - my) * k, -v.co.z / 0.065 * thick)) for v in me.vertices]
        self.add(verts, [tuple(p.vertices) for p in me.polygons], mat, verts, 0.0)
        bpy.data.objects.remove(o)

    def chain(self, points, size, mat="iron"):
        """Цепь из звеньев вдоль ломаной."""
        pts = [Vector(p) for p in points]
        step, turn, left = size * 1.45, 0, 0.0
        for a, b in zip(pts, pts[1:]):
            d, long = (b - a).normalized(), (b - a).length
            side = d.cross(Vector((0.31, 0.2, 1))).normalized()
            t = left
            while t < long:
                c = a + d * t
                out = side if turn % 2 else d.cross(side)
                ring = [c + d * math.cos(q / 8 * TAU) * size + out * math.sin(q / 8 * TAU) * size * 0.58 for q in range(8)]
                self.tube(ring, size * 0.2, mat, 5, closed=True)
                t, turn = t + step, turn + 1
            left = t - long

    def mine(self, c, r, face, horn=0.3, flat=1.0):
        """Мина: шар с поясом, заклёпками и рогами. face — для знака: половинка на доске."""
        c = Vector(c)
        prof = [(math.cos(a) * r, math.sin(a) * r) for a in [(-0.5 + i / 14) * math.pi for i in range(15)]]
        if face:
            for q in range(8):
                a = q / 8 * TAU + TAU / 16
                d = Vector((math.cos(a), math.sin(a), 0))
                self.tube([c + d * r * 0.8, c + d * r * 1.28, c + d * r * 1.34], [r * 0.15, r * 0.13, r * 0.06], "m_ink", 8)
            rows = [(1.0, 0), (0.97, 0.16), (0.86, 0.3), (0.62, 0.42), (0.3, 0.48), (0.02, 0.5)]
            verts, faces, seg = [], [], 28
            for q, z in rows:
                for k in range(seg):
                    a = k / seg * TAU
                    verts.append(c + Vector((math.cos(a) * r * q, math.sin(a) * r * q, -z * r * flat)))
            for i in range(len(rows) - 1):
                for k in range(seg):
                    j = (k + 1) % seg
                    faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + j, i * seg + j))
            self.add(verts, faces, "m_ink", verts, 0.0)
            self.tube([c + Vector((0, 0, -0.44 * r * flat)), c + Vector((0, 0, -0.6 * r * flat)), c + Vector((0, 0, -0.68 * r * flat))], [r * 0.34, r * 0.32, r * 0.2], "m_red", 20)
            return
        self.lathe(c, [(max(0.02, q), y) for q, y in prof], "m_hull", 30)


def mine_sign():
    """Предупреждающий щит на двух сваях: стальной лист в раме, выпуклая мина и буквы."""
    m = Danger("sea", "mine_sign", 1024, 241, 0.02)
    r, y0 = m.rng, 11.0
    w, h = 7.4, 5.0
    # Сваи: бревно с кольцами, внизу обросли, в грунте камни.
    for s in (-1, 1):
        x = s * 2.7
        path = [(x + s * 0.12 * math.sin(i * 1.3), -1.4 + i * 1.62, 0.52) for i in range(10)]
        m.tube(path, [0.44, 0.43, 0.4, 0.41, 0.38, 0.39, 0.37, 0.38, 0.36, 0.33], "wood_wet", 14, jitter=0.03)
        for y in (1.6, 7.6, 13.0):
            m.tube([(x + s * 0.05, y - 0.16, 0.52), (x + s * 0.05, y + 0.16, 0.52)], 0.46, "iron", 16)
            m.bolt((x + s * 0.05, y, 0.06), (0, 0, -1), 0.12)
        for k in range(3):
            a = r.uniform(0, TAU)
            m.boulder((x + math.cos(a) * 0.75, 0.1, 0.5 + math.sin(a) * 0.7), (0.62, 0.45, 0.55), "rock", 3, 7)
    # Поперечины и раскос за доской.
    for y in (-1.7, 1.7):
        m.box((0, y0 + y, 0.12), (6.6, 0.42, 0.3), "wood_dark", chamfer=0.05, warp=0.02)
    m.box((0, 6.2, 0.55), (6.4, 0.34, 0.24), "wood_dark", Matrix.Rotation(0.42, 3, "Z"), 0.04, 0.03)
    # Лист, полосатая рама уголком и чёрный кант.
    m.box((0, y0, -0.12), (w, h, 0.16), "m_plate", chamfer=0.05)
    for s in (-1, 1):
        m.box((0, y0 + s * (h / 2 - 0.2), -0.27), (w + 0.3, 0.52, 0.2), "m_hazard", chamfer=0.06)
        m.box((s * (w / 2 - 0.2), y0, -0.27), (0.52, h - 0.5, 0.2), "m_hazard", chamfer=0.06)
        m.box((0, y0 + s * (h / 2 - 0.52), -0.23), (w - 0.95, 0.09, 0.1), "m_ink", chamfer=0.02)
        m.box((s * (w / 2 - 0.52), y0, -0.23), (0.09, h - 1.0, 0.1), "m_ink", chamfer=0.02)
        m.box((0, y0 + s * (h / 2 + 0.06), 0.0), (w + 0.46, 0.14, 0.5), "iron", chamfer=0.03)
        m.box((s * (w / 2 + 0.16), y0, 0.0), (0.14, h + 0.2, 0.5), "iron", chamfer=0.03)
        for t in (-1, 1):
            m.box((s * (w / 2 - 0.14), y0 + t * (h / 2 - 0.14), -0.4), (0.86, 0.86, 0.1), "iron", chamfer=0.05)
            for a, b in ((0, 0), (0.24, 0.24), (-0.24, 0.24), (0.24, -0.24), (-0.24, -0.24)):
                m.bolt((s * (w / 2 - 0.14) + a, y0 + t * (h / 2 - 0.14) + b, -0.45), (0, 0, -1), 0.1 if a else 0.15)
    for k in range(-3, 4):
        for s in (-1, 1):
            m.bolt((k * 0.86, y0 + s * (h / 2 - 0.2), -0.37), (0, 0, -1), 0.075)
    # Мина на доске, по бокам косые «молнии», под ней буквы.
    m.mine((0, y0 + 0.86, -0.2), 0.66, True)
    for s in (-1, 1):
        for a in (-0.42, 0.0, 0.42):
            d = Vector((s * math.cos(a), math.sin(a), 0))
            p = Vector((0, y0 + 0.86, -0.24)) + d * 1.2
            m.box(p + d * 0.42, (0.84, 0.17, 0.12), "m_red", Matrix.Rotation(math.atan2(d.y, d.x), 3, "Z"), 0.04)
    m.text("DANGER", (0, y0 - 0.5, -0.24), 0.84, 5.6, 0.13, "m_red")
    m.text("MINES", (0, y0 - 1.42, -0.24), 0.64, 4.8, 0.11, "m_ink")
    # Фонарь в клетке над доской.
    m.box((0, y0 + h / 2 + 0.24, 0), (0.7, 0.26, 0.6), "iron", chamfer=0.05)
    m.lathe((0, y0 + h / 2 + 0.36, 0), [(0.3, 0), (0.33, 0.12), (0.27, 0.16), (0.27, 0.62), (0.16, 0.8), (0.02, 0.84)], "lamp", 14)
    for k in range(6):
        a = k / 6 * TAU
        c, s = math.cos(a) * 0.35, math.sin(a) * 0.35
        m.tube([(c, y0 + h / 2 + 0.38, s), (c, y0 + h / 2 + 1.0, s), (c * 0.55, y0 + h / 2 + 1.28, s * 0.55), (0, y0 + h / 2 + 1.34, 0)], 0.035, "iron", 5)
    m.tube([(math.cos(k / 14 * TAU) * 0.35, y0 + h / 2 + 0.76, math.sin(k / 14 * TAU) * 0.35) for k in range(14)], 0.032, "iron", 5, closed=True)
    # Цепь провисает под доской между сваями, одна сторона оборвана.
    sag = [(-2.7 + 5.4 * t, y0 - h / 2 - 0.35 - 1.5 * math.sin(t * math.pi), 0.0) for t in [i / 9 for i in range(10)]]
    m.chain(sag, 0.2)
    m.chain([(3.1, y0 - h / 2 - 0.1, -0.05), (3.16, y0 - h / 2 - 1.9, -0.05)], 0.17)
    # Море берёт своё: жёлуди на раме и сваях, ленты водорослей, кораллы у ног.
    spots = []
    for k in range(20):
        s = r.choice((-1, 1))
        a = r.uniform(math.pi, TAU)
        spots.append(((s * 2.7 + math.cos(a) * 0.4, r.uniform(1.0, 6.4), 0.52 + math.sin(a) * 0.4), (math.cos(a), 0.2, math.sin(a))))
    for x, y in ((-3.5, -1.7), (-3.2, -2.2), (-2.6, -2.35), (3.45, 1.2), (3.5, 0.7), (2.3, -2.35), (3.3, -2.25)):
        spots.append(((x, y0 + y, -0.42), (0, 0, -1)))
    m.barnacles(spots, 0.17)
    m.tuft((-3.0, 0.1, -0.2), "weed", 7, 3.4, 0.34)
    m.tuft((2.5, 0.1, -0.1), "weed", 6, 2.6, 0.32)
    m.tuft((3.3, 0.1, 0.9), "weed_red", 6, 2.0, 0.3)
    for x, z, k in ((-1.8, -0.2, 0.8), (3.5, -0.4, 0.65)):
        for q in range(6):
            a = q / 6 * TAU + x
            d = Vector((math.cos(a) * 0.5, 1, math.sin(a) * 0.5)).normalized()
            p = Vector((x, 0, z))
            m.tube([p, p + d * 0.6 * k, p + d * 1.1 * k + Vector((0, 0.25, 0)) * k], [0.17 * k, 0.14 * k, 0.09 * k], "coral_pink" if x < 0 else "coral_violet", 7)
    m.finish(view=(-0.55, 0.15, -1.4))


def sea_mine():
    """Мина поперечником 4,4: клёпаные пояса, рога-взрыватели, ушко под цепь, ракушки."""
    m = Danger("sea", "sea_mine", 512, 242, 0.03)
    r, R = m.rng, 2.2
    m.mine((0, 0, 0), R, False)
    band = lambda y, t, out: m.tube([(0, y - t, 0), (0, y - t * 0.7, 0), (0, y + t * 0.7, 0), (0, y + t, 0)], [q * out for q in (0.985, 1, 1, 0.985)], "m_band", 30)
    band(0, 0.26, R + 0.09)
    for y in (-0.13, 0.13):
        for k in range(18):
            a = (k + (0.5 if y > 0 else 0)) / 18 * TAU
            d = Vector((math.cos(a), 0, math.sin(a)))
            m.bolt(d * (R + 0.08) + Vector((0, y, 0)), d, 0.075)
    for q in range(4):  # меридианы
        a = q / 4 * TAU
        side = Vector((math.cos(a), 0, math.sin(a)))
        pts = [side * math.cos(t) * (R + 0.02) + Vector((0, math.sin(t) * (R + 0.02), 0)) for t in [(-0.42 + i / 12 * 0.84) * math.pi for i in range(13)]]
        m.tube(pts, 0.085, "m_band", 5)
    horns = [(k / 6 * TAU + 0.3, 0.3) for k in range(6)] + [(k / 4 * TAU, 0.92) for k in range(4)] + [(k / 4 * TAU + 0.8, -0.72) for k in range(4)]
    for a, up in horns:
        d = Vector((math.cos(a) * math.cos(up), math.sin(up), math.sin(a) * math.cos(up)))
        m.tube([d * (R - 0.06), d * (R + 0.1), d * (R + 0.14)], [0.42, 0.4, 0.3], "iron", 12)
        m.tube([d * (R + 0.1), d * (R + 0.62), d * (R + 0.78), d * (R + 0.84)], [0.21, 0.19, 0.13, 0.04], "m_red", 10)
    m.tube([(0, R - 0.1, 0), (0, R + 0.12, 0), (0, R + 0.16, 0)], [0.62, 0.6, 0.5], "iron", 16)
    m.tube([(math.cos(k / 12 * TAU) * 0.34, -R - 0.22 + math.sin(k / 12 * TAU) * 0.34, 0) for k in range(12)], 0.1, "iron", 7, closed=True)
    m.barnacles([(d * R, d) for d in [Vector((r.uniform(-1, 1), r.uniform(-1, 0.1), r.uniform(-1, 1))).normalized() for _ in range(16)]], 0.17)
    m.finish(view=(0.6, 0.35, -1.2))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
