"""Орбитальная станция маяка: огромная, по частям.

/opt/homebrew/bin/blender -b -P art/harbor/station.py -- station_drum station_nose station_core station_aft station_ring station_wing station_gun planet
Станция смотрит в −Z, все части — в общих осях (сцена — client/KrakenOrbit). Крыло —
правое, вдоль +X от корпуса; ноль пушки — середина её заднего фланца, кольцо крутится вокруг Z.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: F401
from mathutils import Matrix, Vector

from harborkit import MATERIALS, painted_metal, rgb
from orbit import cells, foil, world
from shells import TAU, Kit


def plated(light, dark, size=0.62):
    """Обшивка: листы разного тона со швами, потёртая у кромок."""

    def paint(n):
        def grid(freq, wide):
            lines = None
            for i, k in ((0, freq), (1, freq * 0.62), (2, freq * 1.0)):
                f = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", n.axis(n.pos, i), k)), 0.5))
                line = n.step(0.5 - wide, 0.5 - wide * 0.4, f)
                lines = line if lines is None else n.math("MAXIMUM", lines, line)
            return lines

        big, small = grid(size, 0.03), grid(size * 2.7, 0.035)
        patch = n.voronoi(n.pos, size * 1.9, "F1")
        zone = n.step(0.45, 0.55, n.noise(n.pos, 0.55, 2))
        dirt = n.noise(n.pos, 1.1, 7, 0.7)
        c = n.mix(n.math("MULTIPLY", patch, 0.75), light, dark)
        c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.78, dirt), 0.45), c, rgb(70, 68, 70))
        seam = n.math("MAXIMUM", big, n.math("MULTIPLY", n.math("MULTIPLY", small, zone), 0.7))
        c = n.mix(n.math("MULTIPLY", seam, 0.85), c, rgb(26, 28, 34))
        rough = n.math("ADD", 0.3, n.math("MULTIPLY", dirt, 0.35))
        return c, rough, 0.6, n.math("MULTIPLY", seam, -1.0), 0.05

    return paint


MATERIALS.update({
    "h_white": plated(rgb(226, 230, 236), rgb(150, 158, 170)),
    "h_grey": plated(rgb(140, 148, 160), rgb(78, 84, 96), 0.8),
    "h_dark": plated(rgb(62, 68, 80), rgb(28, 31, 39), 0.9),
    "h_orange": lambda n: painted_metal(n, rgb(255, 118, 30), 0.2),
    "h_foil": foil,
    "h_cells": cells,
    "o_world": world,
})
WARM, RED, BLUE = rgb(255, 226, 160), rgb(255, 60, 40), rgb(110, 215, 255)


class Station(Kit):
    def __init__(self, name, seed, tex=2048):
        super().__init__(name, tex, seed, 1.0, 0.04, "orbit")
        self.windows, self.lamps, self.strips = [], [], []

    def loft(self, rows, mat):
        """Восьмигранный корпус: rows — [(z, полуширина, полувысота)] от кормы к носу."""
        verts, faces = [], []
        for z, w, h in rows:
            verts += [Vector((x, y, z)) for x, y in outline(w, h)]
        for i in range(len(rows) - 1):
            for k in range(8):
                j = (k + 1) % 8
                faces.append((i * 8 + k, i * 8 + j, (i + 1) * 8 + j, (i + 1) * 8 + k))
        faces += [tuple(reversed(range(8))), tuple((len(rows) - 1) * 8 + k for k in range(8))]
        self.add(verts, faces, mat, verts, None, False)

    def dress(self, z0, z1, w, h, cell=1.35, busy=0.8):
        """Мелочь по всем граням между z0 и z1: листы, люки, решётки, трубы, окна, антенны."""
        rng = self.rng
        pts = [Vector((x, y, 0)) for x, y in outline(w, h)]
        for k in range(8):
            a, b = pts[k], pts[(k + 1) % 8]
            u = (b - a).normalized()
            nrm = Vector((u.y, -u.x, 0))
            if nrm.dot((a + b) / 2) < 0:
                nrm = -nrm
            frame = Matrix((u, nrm, u.cross(nrm))).transposed()
            wide = (b - a).length
            cols = max(1, int(wide / cell))
            rows = max(1, int(abs(z1 - z0) / cell))
            for i in range(cols):
                for j in range(rows):
                    if rng.random() > busy:
                        continue
                    s = (i + 0.5) / cols * wide - wide / 2
                    z = z0 + (z1 - z0) * (j + 0.5) / rows
                    self.bit((a + b) / 2 + u * s + Vector((0, 0, z)), frame, wide / cols * 0.88, abs(z1 - z0) / rows * 0.88)

    def bit(self, at, frame, w, d):
        """Одна деталь обшивки w × d; frame: X вдоль грани, Y наружу."""
        r = self.rng

        def box(x, y, z, sx, sy, sz, mat, chamfer=0.0):
            self.box(at + frame @ Vector((x, y, z)), (sx, sy, sz), mat, frame, chamfer)

        kind = r.random()
        if kind < 0.3:  # лист брони, иногда двойной
            t = r.uniform(0.08, 0.26)
            box(0, t / 2, 0, w, t, d, r.choice(("h_white", "h_white", "h_grey", "h_dark")), 0.05)
            if r.random() < 0.5:
                box(r.uniform(-0.2, 0.2) * w, t + 0.06, r.uniform(-0.2, 0.2) * d, w * 0.45, 0.14, d * 0.4, "h_grey", 0.03)
        elif kind < 0.42:  # решётка радиатора
            box(0, 0.06, 0, w, 0.12, d, "h_dark")
            for q in range(5):
                box(0, 0.17, (q - 2) * d * 0.18, w * 0.84, 0.13, d * 0.07, "g_steel")
        elif kind < 0.54:  # трубы вдоль борта
            for q in range(r.randint(2, 3)):
                x = (q - 1) * w * 0.28
                p = [at + frame @ Vector((x, y, z)) for y, z in ((0, -d / 2), (0.24, -d * 0.36), (0.24, d * 0.36), (0, d / 2))]
                self.tube(p, 0.075, r.choice(("g_copper", "g_steel", "h_orange")), 6)
            box(0, 0.2, 0, w * 0.95, 0.24, 0.14, "h_dark")
        elif kind < 0.64:  # люк
            c = at + frame @ Vector((0, 0, 0))
            up = frame @ Vector((0, 1, 0))
            q = min(w, d) * 0.42
            self.tube([c, c + up * 0.16, c + up * 0.16, c + up * 0.08], [q, q, q * 0.78, q * 0.74], "h_white", 14)
            self.tube([c + up * 0.08, c + up * 0.2], [q * 0.3, q * 0.22], "g_brass", 8)
        elif kind < 0.74:  # ряд окон в раме
            box(0, 0.09, 0, w, 0.18, d * 0.5, "h_grey", 0.04)
            for q in range(4):
                self.windows.append((at + frame @ Vector(((q - 1.5) * w * 0.21, 0.18, 0)), frame, w * 0.13, d * 0.24))
        elif kind < 0.84:  # приборный ящик ступеньками
            t = r.uniform(0.3, 0.6)
            box(0, t / 2, 0, w * 0.8, t, d * 0.7, "h_grey", 0.06)
            box(0, t + 0.08, d * 0.08, w * 0.5, 0.2, d * 0.4, "h_dark", 0.03)
            box(w * 0.2, t * 0.5, -d * 0.38, w * 0.3, t * 0.7, d * 0.14, "h_orange")
        elif kind < 0.9:  # баллоны
            for q in (-1, 1):
                c = at + frame @ Vector((q * w * 0.22, 0.2, 0))
                ax = Vector((0, 0, 1))
                e = d * 0.36
                self.tube([c - ax * e, c - ax * (e - 0.12), c + ax * (e - 0.12), c + ax * e], [0.08, 0.2, 0.2, 0.08], "h_foil", 9)
        elif kind < 0.95:  # антенна с огоньком
            up = frame @ Vector((0, 1, 0))
            tall = r.uniform(0.9, 2.0)
            box(0, 0.08, 0, w * 0.4, 0.16, w * 0.4, "h_dark", 0.03)
            self.tube([at, at + up * tall * 0.6, at + up * tall], [0.06, 0.04, 0.02], "g_steel", 5)
            self.lamps.append((at + up * tall, 0.09))
        else:  # купол датчика
            up = frame @ Vector((0, 1, 0))
            q = min(w, d) * 0.4
            self.tube([at, at + up * 0.12, at + up * 0.12], [q, q, q * 0.85], "g_brass", 12)
            self.blob(at + up * 0.12, (q * 0.8,) * 3, "h_dark", 2)

    def hoop(self, z, w, h, mat, thick=0.3, deep=0.5):
        """Шпангоут: пояс вокруг корпуса с болтами."""
        pts = [Vector((x, y, z)) for x, y in outline(w + thick / 2, h + thick / 2)]
        for k in range(8):
            a, b = pts[k], pts[(k + 1) % 8]
            u = (b - a).normalized()
            rot = Matrix((u, Vector((u.y, -u.x, 0)), Vector((0, 0, -1)))).transposed()
            self.box((a + b) / 2, ((b - a).length + thick * 0.5, thick, deep), mat, rot, 0.05)

    def truss(self, a, b, half, bays, mat="g_steel", r=0.09):
        """Ферма квадратного сечения из трубок."""
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        s = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized()
        t = d.cross(s)
        corner = [s * half + t * half, s * half - t * half, -s * half - t * half, -s * half + t * half]
        for c in corner:
            self.tube([a + c, b + c], r * 1.4, mat, 6)
        for i in range(bays):
            p, q = a.lerp(b, i / bays), a.lerp(b, (i + 1) / bays)
            for k in range(4):
                c, e = corner[k], corner[(k + 1) % 4]
                self.tube([p + c, p + e], r, mat, 4, caps=False)
                self.tube([p + c, q + e] if (i + k) % 2 else [p + e, q + c], r * 0.8, mat, 4, caps=False)

    def dish(self, at, aim, r):
        at, aim = Vector(at), Vector(aim).normalized()
        side = aim.cross(Vector((0, 0, 1))).normalized()
        keep = self.at
        self.at = keep @ Matrix.Translation(at) @ Matrix((side, aim, side.cross(aim))).transposed().to_4x4() @ Matrix.Scale(r, 4)
        self.lathe((0, 0, 0), [(0.08, 0), (0.45, 0.07), (0.78, 0.24), (1, 0.48), (1.04, 0.5), (0.98, 0.52), (0.74, 0.3), (0.42, 0.14), (0.06, 0.08)], "h_white", 28)
        for k in range(3):
            a = k / 3 * TAU
            self.tube([(math.cos(a) * 0.9, 0.44, math.sin(a) * 0.9), (0, 1.05, 0)], 0.025, "g_steel", 5)
        self.lathe((0, 0.95, 0), [(0.04, 0), (0.11, 0.04), (0.11, 0.18), (0.04, 0.24)], "g_brass", 10)
        self.at = keep
        self.lamps.append((at + aim * r * 1.22, 0.1))

    def done(self, view):
        if self.windows:
            with self.glow("Win", WARM):
                for at, frame, w, d in self.windows:
                    self.box(at, (w, 0.06, d), "", frame)
        if self.lamps:
            with self.glow("Lamp", RED):
                for at, r in self.lamps:
                    self.blob(at, (r, r, r), "", 1)
        if self.strips:
            with self.glow("Glow", BLUE):
                for at, size in self.strips:
                    self.box(at, size, "")
        self.finish(view=view)


def outline(w, h):
    a, b = w * 0.56, h * 0.42
    return [(w, -b), (w, b), (a, h), (-a, h), (-w, b), (-w, -b), (-a, -h), (a, -h)]


def keel(m, z0, z1, h):
    """Жёлоб под брюхом с голубыми полосами: на него камера смотрит в пролёте."""
    long, mid = abs(z1 - z0), (z0 + z1) / 2
    for s in (-1, 1):
        m.box((s * 1.15, -h - 0.35, mid), (0.45, 0.8, long), "h_white", None, 0.09)
        m.strips.append(((s * 0.86, -h - 0.3, mid), (0.1, 0.16, long * 0.94)))
        count = int(long / 1.6)
        for i in range(count):
            z = z0 + (z1 - z0) * (i + 0.5) / count
            m.box((s * 1.45, -h - 0.35, z), (0.24, 0.5, 0.7), "h_orange" if i % 4 == 0 else "h_dark", None, 0.04)
    for i in range(int(long / 1.1)):
        z = z0 + (z1 - z0) * (i + 0.5) / int(long / 1.1)
        m.box((0, -h - 0.12, z), (1.7, 0.3, 0.42), "h_dark" if i % 2 else "g_steel", None, 0.03)
    m.tube([(-0.3, -h - 0.42, z0), (-0.3, -h - 0.42, z1)], 0.14, "g_copper", 8)
    m.tube([(0.3, -h - 0.42, z0), (0.3, -h - 0.42, z1)], 0.14, "h_orange", 8)


def station_core():
    m = Station("station_core", 401)
    m.loft([(10, 4.6, 3.3), (9.4, 5, 3.6), (-9.4, 5, 3.6), (-10, 4.6, 3.3)], "h_white")
    for z in (8.2, 3.4, -1.4, -6.2):
        m.hoop(z, 5, 3.6, "h_dark" if z != 3.4 else "h_orange")
    for z0, z1 in ((9.2, 8.6), (7.7, 3.9), (2.9, -0.9), (-1.9, -5.7), (-6.7, -9.2)):
        m.dress(z0, z1, 5, 3.6, 1.45, 0.82)
    keel(m, 9.4, -9.4, 3.6)
    # Надстройка сверху: рубка с окнами и две тарелки.
    m.box((0, 4.6, 1.5), (4.2, 2.2, 7.5), "h_grey", None, 0.4)
    m.box((0, 6.2, 0.2), (2.8, 1.2, 3.6), "h_white", None, 0.3)
    for z in range(7):
        for s in (-1, 1):
            rot = Matrix(((0, s, 0), (1, 0, 0), (0, 0, 1)))
            m.windows.append((Vector((s * 2.12, 4.9, -1.4 + z * 0.95)), rot.transposed(), 0.3, 0.55))
    for q in range(5):
        m.windows.append((Vector((-1.0 + q * 0.5, 6.35, -1.62)), Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))), 0.36, 0.42))
    m.dish((0, 7.6, 3.4), (0.35, 0.8, -0.5), 2.0)
    m.dish((3.4, -4.6, 5.4), (0.6, -0.8, -0.3), 1.5)
    m.dish((-3.4, -4.6, -4.6), (-0.6, -0.75, -0.4), 1.2)
    m.tube([(0, 6.0, 3.4), (0, 7.7, 3.4)], [0.35, 0.22], "h_dark", 10)
    m.tube([(2.9, -3.4, 5.4), (3.4, -4.7, 5.4)], [0.3, 0.18], "h_dark", 10)
    m.tube([(-2.9, -3.4, -4.6), (-3.4, -4.7, -4.6)], [0.26, 0.15], "h_dark", 10)
    # Гнёзда крыльев.
    for s in (-1, 1):
        for z in (5.6, -5.0):
            m.tube([(s * 4.6, 0, z), (s * 5.6, 0, z), (s * 5.9, 0, z), (s * 6.4, 0, z)], [1.35, 1.35, 1.0, 1.0], "h_dark", 20)
            m.tube([(s * 5.62, 0, z), (s * 5.82, 0, z)], 1.45, "g_brass", 20)
    m.done((-0.9, 0.55, -1.1))


def sector(m, r0, z0, r1, z1, a0, a1, t, mat, cut=3, gap=0.05):
    """Лист брони на теле вращения: от круга r0 на z0 до круга r1 на z1, угол a0…a1, толщина t."""
    way = Vector((z0 - z1, r1 - r0)).normalized()  # наружу: (по радиусу, по z)
    if way.x < 0:
        way = -way
    long = math.hypot(r1 - r0, z1 - z0)
    g = gap / long
    ends = ((r0 + (r1 - r0) * g, z0 + (z1 - z0) * g), (r1 - (r1 - r0) * g, z1 - (z1 - z0) * g))
    verts, faces = [], []
    for lift in (0, t):
        for r, z in ends:
            for k in range(cut + 1):
                side = gap * 0.5 / max(r, 0.5)
                a = a0 + side + (a1 - a0 - 2 * side) * k / cut
                q = r + way.x * lift
                verts.append(Vector((math.cos(a) * q, math.sin(a) * q, z + way.y * lift)))
    n = cut + 1
    for k in range(cut):
        faces.append((2 * n + k, 2 * n + k + 1, 3 * n + k + 1, 3 * n + k))
    rim = [k for k in range(n)] + [n + k for k in reversed(range(n))]
    for k in range(len(rim)):
        a, b = rim[k], rim[(k + 1) % len(rim)]
        faces.append((a, b, b + 2 * n, a + 2 * n))
    import bmesh
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for f in faces:
        tmp.faces.new([made[q] for q in f])
    middle = sum(verts, Vector()) / len(verts)
    for f in tmp.faces:  # нормали наружу от середины листа
        f.normal_update()
        if f.normal.dot(f.calc_center_median() - middle) < 0:
            f.normal_flip()
    tmp.verts.index_update()
    m.add(verts, [[v.index for v in f.verts] for f in tmp.faces], mat, verts, None, False)
    tmp.free()


def around(m, r, z0, z1, count, rows, busy, first=0.0):
    """Мелочь по боку барабана."""
    for k in range(count):
        a = first + (k + 0.5) / count * TAU
        n = Vector((math.cos(a), math.sin(a), 0))
        u = Vector((-n.y, n.x, 0))
        frame = Matrix((u, n, u.cross(n))).transposed()
        for j in range(rows):
            if m.rng.random() < busy:
                z = z0 + (z1 - z0) * (j + 0.5) / rows
                m.bit(n * r + Vector((0, 0, z)), frame, TAU * r / count * 0.86, abs(z1 - z0) / rows * 0.86)


def station_drum():
    """Барабан: бок в листах, фермах и приборах; на задней кромке корпус сужается к середине станции."""
    m = Station("station_drum", 412)
    m.tube([(0, 0, -8.4), (0, 0, -9), (0, 0, -12.6), (0, 0, -13), (0, 0, -25.6), (0, 0, -26)], [4.2, 4.9, 7.6, 8.0, 8.0, 7.7], "h_dark", 48)
    for k in range(16):  # задний конус
        a = k / 16 * TAU
        sector(m, 4.95, -9.0, 7.7, -12.6, a, a + TAU / 16, 0.2, "h_white" if k % 5 else "h_orange")
    for z, mat in ((-13.2, "h_orange"), (-18.9, "h_dark"), (-25.4, "h_grey")):
        m.ring(0, 0, z, 8.15, 0.3, mat, 48, 6)
    count = 20
    for k in range(count):
        a, b = k / count * TAU, (k + 1) / count * TAU
        # Крупные листы; каждый четвёртый проём открыт — там фермы и трубы.
        if k % 5 != 2:
            sector(m, 8.0, -13.6, 8.0, -18.5, a, b, 0.24, "h_white" if k % 7 else "h_grey")
        if k % 5 != 4:
            sector(m, 8.0, -19.3, 8.0, -22.1, a, b, 0.24, "h_white" if k % 6 else "h_orange")
        sector(m, 8.0, -22.2, 8.0, -25.0, a, b, 0.24, "h_grey" if k % 3 else "h_white")
        for z0, z1, hole in ((-13.8, -18.3, k % 5 == 2), (-19.4, -22.0, k % 5 == 4)):
            if hole:
                q = (a + b) / 2
                n, u = Vector((math.cos(q), math.sin(q), 0)), Vector((-math.sin(q), math.cos(q), 0))
                bays = 4 if z0 > -19 else 3
                for i in range(bays):
                    p0, p1 = z0 + (z1 - z0) * i / bays, z0 + (z1 - z0) * (i + 1) / bays
                    s = 1 if i % 2 else -1
                    m.tube([n * 8.12 + u * s * 1.0 + Vector((0, 0, p0)), n * 8.12 - u * s * 1.0 + Vector((0, 0, p1))], 0.09, "g_steel", 6)
                    m.tube([n * 8.12 + u * 1.05 + Vector((0, 0, p0)), n * 8.12 - u * 1.05 + Vector((0, 0, p0))], 0.09, "g_steel", 6)
                for s in (-1, 1):
                    m.tube([n * 8.15 + u * s * 1.05 + Vector((0, 0, z0)), n * 8.15 + u * s * 1.05 + Vector((0, 0, z1))], 0.12, "g_steel", 6)
                m.tube([n * 8.0 + Vector((0, 0, z0)), n * 8.0 + Vector((0, 0, z1))], 0.2, "g_copper", 8)
    around(m, 8.22, -13.8, -18.3, 20, 3, 0.42)
    around(m, 8.22, -19.5, -21.9, 20, 2, 0.45)
    around(m, 8.22, -22.4, -24.8, 20, 2, 0.4)
    for k in range(3):  # большие надстройки на боку: ангар, сенсорный горб, радиатор
        a = (0.3, 2.45, 4.55)[k]
        n = Vector((math.cos(a), math.sin(a), 0))
        rot = Matrix((Vector((-n.y, n.x, 0)), n, Vector((0, 0, -1)))).transposed()
        m.box(n * 8.5 + Vector((0, 0, -17.5)), (2.6, 1.3, 6.4), "h_white", rot, 0.35)
        m.box(n * 9.25 + Vector((0, 0, -17.0)), (1.7, 0.6, 3.6), "h_grey", rot, 0.18)
        for q in range(6):
            m.windows.append((n * 9.56 + Vector((0, 0, -15.8 - q * 0.46)), Matrix((Vector((-n.y, n.x, 0)), n, Vector((0, 0, -1)))).transposed(), 0.9, 0.16))
    for k in range(8):  # голубые прожекторы по кромке
        a = k / 8 * TAU + 0.2
        c = Vector((math.cos(a) * 8.35, math.sin(a) * 8.35, -24.2))
        m.strips.append((c, (0.34, 0.34, 0.5)))
    m.done((-1.0, 0.25, 0.75))


def station_nose():
    """Щит на носу: тёмные листы, белое кольцо, тёмная чаша; в середине сидит излучатель."""
    m = Station("station_nose", 413)
    m.tube([(0, 0, -25.6), (0, 0, -26.2), (0, 0, -29.0), (0, 0, -30.8), (0, 0, -31.2), (0, 0, -30.4), (0, 0, -28.0)], [7.6, 7.75, 6.1, 4.6, 4.25, 4.12, 4.1], "h_dark", 64, True, False, None, (0, 1), 0, (0, 0, -1))
    for k in range(24):
        a, b = k / 24 * TAU, (k + 1) / 24 * TAU
        sector(m, 7.85, -26.1, 7.05, -27.5, a, b, 0.2, "h_dark" if k % 8 else "h_orange", 2)
        sector(m, 7.05, -27.55, 6.15, -29.0, a, b, 0.2, "h_dark", 2, 0.07)
    for k in range(16):
        a, b = k / 16 * TAU, (k + 1) / 16 * TAU
        sector(m, 6.1, -29.05, 5.2, -30.15, a, b, 0.24, "h_white", 3, 0.04)
        sector(m, 5.15, -30.2, 4.5, -30.95, a, b, 0.18, "h_grey" if k % 4 else "h_orange", 3)
    m.ring(0, 0, -26.0, 7.95, 0.22, "g_steel", 64, 6)
    m.ring(0, 0, -29.05, 6.28, 0.09, "g_brass", 64, 5)
    for k in range(48):  # болты и приборы по швам
        a = k / 48 * TAU
        c, s = math.cos(a), math.sin(a)
        m.bolt((c * 5.85, s * 5.85, -29.62), (c * 0.75, s * 0.75, -0.65), 0.07, "g_steel", 6)
        if k % 2:
            m.bolt((c * 7.3, s * 7.3, -27.45), (c * 0.85, s * 0.85, -0.5), 0.08, "g_brass", 6)
    for k in range(8):
        a = (k + 0.5) / 8 * TAU
        turn = Matrix.Rotation(a, 3, "Z")
        m.box(turn @ Vector((7.0, 0, -27.95)), (0.5, 0.9, 0.7), "h_grey", turn, 0.08)
        m.box(turn @ Vector((6.9, 0, -28.35)), (0.3, 0.5, 0.3), "g_steel", turn, 0.04)
        m.lamps.append((turn @ Vector((7.9, 0.0, -26.6)), 0.1))
        m.strips.append((turn @ Vector((4.7, 0, -31.0)), (0.22, 0.22, 0.16)))
    m.done((-0.5, 0.35, -1.2))


def station_aft():
    """Корма: ферма с баками, двигатели."""
    m = Station("station_aft", 403)
    m.truss((0, 0, 10), (0, 0, 25), 1.9, 7)
    m.tube([(0, 0, 10), (0, 0, 25)], 0.9, "h_grey", 14)
    for i in range(6):
        a = i / 6 * TAU
        c, s = math.cos(a) * 3.3, math.sin(a) * 3.3
        for z in (18.4, 22.6):
            m.tube([(c, s, z - 1.9), (c, s, z - 1.65), (c, s, z - 1.1), (c, s, z + 1.1), (c, s, z + 1.65), (c, s, z + 1.9)], [0.2, 0.75, 1.15, 1.15, 0.75, 0.2], "h_foil" if (i + int(z)) % 2 else "h_white", 16)
            m.ring(c, s, z, 1.18, 0.09, "h_dark", 16, 5)
    m.loft([(31, 4.2, 3.6), (30.4, 4.6, 4.0), (25.6, 4.6, 4.0), (25, 4.2, 3.6)], "h_grey")
    m.hoop(28, 4.6, 4.0, "h_orange")
    m.dress(30.2, 28.5, 4.6, 4.0, 1.25, 0.9)
    m.dress(27.5, 25.8, 4.6, 4.0, 1.25, 0.9)
    for x, y, r in ((0, 0, 1.7), (2.7, 1.9, 1.0), (-2.7, 1.9, 1.0), (2.7, -1.9, 1.0), (-2.7, -1.9, 1.0)):
        m.tube([(x, y, 30.8), (x, y, 31.4), (x, y, 31.8), (x, y, 32.6), (x, y, 34), (x, y, 34), (x, y, 32.4)], [q * r for q in (0.6, 0.6, 0.42, 0.72, 1, 0.94, 0.35)], "h_dark", 24)
        for z in (32.7, 33.3, 33.9):
            m.ring(x, y, z, r * (0.76 + (z - 32.7) * 0.2), 0.06, "g_copper", 24, 5)
    with m.glow("Glow", BLUE):
        for x, y, r in ((0, 0, 1.7), (2.7, 1.9, 1.0), (-2.7, 1.9, 1.0), (2.7, -1.9, 1.0), (-2.7, -1.9, 1.0)):
            m.tube([(x, y, 32.7), (x, y, 32.8)], r * 0.55, "", 18)
    m.done((-0.9, 0.5, 1.1))


def station_ring():
    """Жилое кольцо: шестнадцать отсеков с окнами на шести спицах, крутится вокруг Z."""
    m = Station("station_ring", 404)
    R = 11.0
    m.tube([(0, 0, -1.3), (0, 0, -1.1), (0, 0, 1.1), (0, 0, 1.3)], [2.3, 2.75, 2.75, 2.3], "h_dark", 28)
    m.ring(0, 0, 0, 2.8, 0.22, "h_orange", 28, 6)
    count = 16
    for k in range(count):
        a = k / count * TAU
        keep = m.at
        m.at = keep @ Matrix.Rotation(a, 4, "Z")
        long = 2 * R * math.tan(math.pi / count) * 0.95
        m.box((0, R, 0), (long, 1.9, 2.9), "h_white" if k % 4 else "h_orange", None, 0.3)
        m.box((0, R + 1.08, 0), (long * 0.6, 0.35, 1.9), "h_grey", None, 0.08)
        m.box((0, R - 1.05, 0), (long * 0.7, 0.3, 1.5), "h_dark", None, 0.06)
        for s in (-1, 1):
            m.box((0, R - 0.1, s * 1.5), (long * 0.86, 0.9, 0.16), "h_grey", None, 0.04)
            m.tube([(-long / 2, R + 0.75, s * 1.35), (long / 2, R + 0.75, s * 1.35)], 0.1, "g_copper", 6)
        if k % 2:
            m.box((0, R + 1.35, 0.4), (0.7, 0.3, 0.7), "g_brass", None, 0.05)
        m.at = keep
        turn = Matrix.Rotation(a, 3, "Z")
        for s in (-1, 1):
            face = turn @ Matrix(((1, 0, 0), (0, 0, 1), (0, s, 0)))
            for q in range(5):
                m.windows.append((turn @ Vector(((q - 2) * long * 0.16, R - 0.1, s * 1.58)), face, long * 0.1, 0.42))
        edge = turn @ Matrix.Rotation(math.pi / count, 3, "Z")
        m.box(edge @ Vector((0, R / math.cos(math.pi / count), 0)), (0.5, 1.6, 2.5), "h_dark", edge, 0.08)
    for k in range(6):
        a = k / 6 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        m.tube([d * 2.6, d * 3.2, d * (R - 1.4), d * (R - 0.9)], [0.85, 0.5, 0.5, 0.85], "h_grey", 12)
        for q in (4.6, 6.4, 8.2):
            m.tube([d * q, d * (q + 0.35)], 0.66, "h_dark", 12)
        m.lamps.append((d * (R + 1.35), 0.16))
    m.done((-0.7, 0.4, -1.2))


def station_wing():
    """Крыло: поворотный узел, ферма вдоль X, по пять панелей с двух сторон."""
    m = Station("station_wing", 405)
    m.tube([(0, 0, 0), (0.5, 0, 0), (0.9, 0, 0), (1.6, 0, 0)], [0.95, 0.95, 0.6, 0.6], "h_grey", 18)
    m.truss((1.4, 0, 0), (27, 0, 0), 0.42, 14, "g_steel", 0.06)
    m.tube([(1.4, 0, 0), (27, 0, 0)], 0.16, "g_copper", 7)
    for p in range(5):
        x = 4.2 + p * 5.05
        for s in (-1, 1):
            z = s * 2.75
            verts = [(x - 2.35, 0.08, z - 2.1), (x + 2.35, 0.08, z - 2.1), (x + 2.35, 0.08, z + 2.1), (x - 2.35, 0.08, z + 2.1)]
            uv = [(0, 0, 0), (4.7, 0, 0), (4.7, 4.2, 0), (0, 4.2, 0)]
            m.add(verts, [(3, 2, 1, 0)], "h_cells", uv, None, False)
            low = [(a, -0.08, c) for a, _, c in verts]
            m.add(low, [(0, 1, 2, 3)], "h_cells", uv, None, False)
            for q in (-2.13, 2.13):
                m.box((x, 0, z + q), (4.85, 0.26, 0.16), "g_steel", None, 0.03)
            for q in (-2.38, 0, 2.38):
                m.box((x + q, 0, z), (0.14 if q else 0.07, 0.26, 4.2), "g_steel" if q else "h_white", None, 0.02)
            for q in (-1.2, 1.2):
                m.tube([(x + q, 0, s * 0.4), (x + q, 0, s * 0.7)], 0.13, "g_brass", 8)
                m.box((x + q, -0.2, z), (0.5, 0.2, 0.5), "h_orange", None, 0.03)
        m.box((x + 2.52, 0, 0), (0.5, 1.1, 1.1), "h_dark", None, 0.06)
    m.lamps += [(Vector((27.3, 0, 0)), 0.2), (Vector((27, 0, 4.7)), 0.12), (Vector((27, 0, -4.7)), 0.12)]
    m.done((0.3, 1.0, -0.8))


def station_gun():
    """Излучатель: ускоритель из колец, у дула — чаша с линзой, кристаллами и двенадцатью лепестками."""
    m = Station("station_gun", 406)
    m.tube([(0, 0, 1.5), (0, 0, 0.4), (0, 0, 0), (0, 0, -1)], [1.9, 2.3, 2.6, 2.6], "h_dark", 36)
    for i in range(5):
        z = -1.7 - i * 1.55
        m.tube([(0, 0, z + 0.45), (0, 0, z + 0.38), (0, 0, z - 0.38), (0, 0, z - 0.45)], [2.0, 2.45, 2.45, 2.0], "h_white" if i % 2 else "h_grey", 36)
        m.ring(0, 0, z, 2.5, 0.12, "g_copper", 36, 6)
        for k in range(10):
            a = k / 10 * TAU + i * 0.2
            m.box((math.cos(a) * 2.6, math.sin(a) * 2.6, z), (0.3, 0.55, 0.6), "h_orange" if k % 5 == 0 else "h_dark", Matrix.Rotation(a, 3, "Z"), 0.05)
    for k in range(8):
        a = k / 8 * TAU
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 1.9, s * 1.9, 0), (c * 1.9, s * 1.9, -9.4)], 0.16, "g_steel", 8)
        m.tube([(c * 2.75, s * 2.75, -0.4), (c * 2.9, s * 2.9, -4), (c * 2.7, s * 2.7, -8.6), (c * 3.0, s * 3.0, -9.6)], 0.1, "g_copper", 6)
    # Чаша дула: ступенями внутрь.
    m.tube([(0, 0, -8.7), (0, 0, -9.2), (0, 0, -11.4), (0, 0, -11.9), (0, 0, -11.9), (0, 0, -11.5), (0, 0, -11.5), (0, 0, -10.9), (0, 0, -10.9), (0, 0, -10.2)], [2.2, 3.1, 3.5, 3.4, 3.0, 2.85, 2.35, 2.25, 1.8, 1.6], "h_white", 48, True, False, None, (0, 1), 0, (0, 0, -1))
    m.ring(0, 0, -11.75, 3.48, 0.13, "h_orange", 48, 6)
    m.ring(0, 0, -11.5, 2.6, 0.08, "g_brass", 48, 6)
    for k in range(24):
        a = k / 24 * TAU
        c, s = math.cos(a), math.sin(a)
        m.box((c * 2.6, s * 2.6, -11.55), (0.3, 0.14, 0.24), "g_steel", Matrix.Rotation(a, 3, "Z"), 0.03)
        m.bolt((c * 3.2, s * 3.2, -11.88), (0, 0, -1), 0.09, "g_brass", 6)
    for k in range(12):  # лепестки направляют луч
        a = k / 12 * TAU
        keep = m.at
        m.at = keep @ Matrix.Rotation(a, 4, "Z")
        m.slab([(-9.4, 3.2), (-9.4, 3.95), (-11.8, 4.05), (-14.4, 3.1), (-14.6, 2.85), (-11.9, 3.45)], -0.34, 0.34, "h_grey" if k % 3 else "h_orange", 0.06)
        m.box((0, 3.85, -10.6), (0.44, 0.4, 1.3), "h_dark", None, 0.06)
        m.tube([(0, 3.6, -11.6), (0, 3.25, -13.2)], 0.07, "g_copper", 6)
        m.at = keep
    for k in range(6):  # кристаллы вокруг линзы
        a = k / 6 * TAU + 0.26
        c, s = math.cos(a) * 1.95, math.sin(a) * 1.95
        m.tube([(c, s, -10.8), (c, s, -11.3), (c * 0.85, s * 0.85, -11.9)], [0.3, 0.22, 0.04], "g_brass", 6)
    with m.glow("Core", BLUE):
        m.tube([(0, 0, -0.6), (0, 0, -10)], 1.55, "", 28)
        m.blob((0, 0, -10.2), (1.55, 1.55, 0.7), "", 3)
    with m.glow("Glow", BLUE):
        m.ring(0, 0, -11.0, 2.05, 0.07, "", 48, 5)
        m.ring(0, 0, -11.62, 2.9, 0.06, "", 48, 5)
        for k in range(12):
            a = k / 12 * TAU
            p = Matrix.Rotation(a, 3, "Z")
            m.tube([p @ Vector((0, 3.32, -12.1)), p @ Vector((0, 2.86, -14.3))], 0.06, "", 5)
    m.done((-0.6, 0.35, -1.2))


def planet():
    """Шапка планеты радиусом 40: спутник видит только её, зато вблизи она резкая. Верх — +Y."""
    m = Kit("planet", 2048, 333, 1.0, 0.05, "orbit")
    seg, rows, top = 96, 40, math.radians(62)
    verts, faces = [Vector((0, 40, 0))], []
    for i in range(1, rows + 1):
        t = i / rows * top
        verts += [Vector((math.sin(t) * math.cos(k / seg * TAU), math.cos(t), math.sin(t) * math.sin(k / seg * TAU))) * 40 for k in range(seg)]
    faces += [(0, 1 + (k + 1) % seg, 1 + k) for k in range(seg)]
    for i in range(rows - 1):
        for k in range(seg):
            j = (k + 1) % seg
            a, b = 1 + i * seg, 1 + (i + 1) * seg
            faces.append((a + k, a + j, b + j, b + k))
    m.add(verts, faces, "o_world", verts, 0.0)
    m.finish(view=(0.3, 1.0, -0.6))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
