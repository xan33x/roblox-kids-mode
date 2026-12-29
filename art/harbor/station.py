"""Орбитальная станция SF-67: огромная, по частям. Обшивка — общие листы (sheets.py), поэтому запекать нечего.

/opt/homebrew/bin/blender -b -P art/harbor/station.py -- station_drum station_nose station_core station_aft station_ring station_wing station_gun
Кадры как в игре: … station.py -- look <папка>
Станция смотрит в −Z, все части — в общих осях (сцена — client/KrakenOrbit). Крыло —
правое, вдоль +X от корпуса; ноль пушки — середина её заднего фланца, кольцо крутится вокруг Z.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import listing
from harborkit import HERE, TO_BLENDER, camera, rgb
from sheets import BANDS, N, NAME_WIDE
from shells import TAU, Kit


TILE = {"hull": 12.0, "tech": 9.5, "trim": 8.0}  # студов в листе
# Материал детали — лист или полоса листа trim (sheets.py, BANDS). Мелочь из h_dark берёт гладкую полосу.
LOOK = {
    "h_white": "hull", "h_grey": "tech", "h_dark": "tech", "h_orange": "orange", "h_foil": "foil", "h_cells": "cells",
    "g_steel": "steel", "g_copper": "copper", "g_brass": "brass", "h_ink": "dark", "h_name": "name",
}
WARM, BLUE = rgb(255, 226, 160), rgb(110, 215, 255)
LAMPS = {"Red": rgb(255, 60, 40), "Green": rgb(80, 255, 120), "Amber": rgb(255, 176, 40), "White": rgb(240, 250, 255)}


class Station(Kit):
    """Часть станции: три сетки (Hull, Tech, Trim) с общими листами обшивки и светящиеся огоньки."""

    def __init__(self, name, seed):
        super().__init__(name, 64, seed, 1.0, 0.04, "orbit")
        self.windows, self.strips = [], []
        self.lamps = {color: [] for color in LAMPS}
        self.sheets = {"Hull": ([], [], [], []), "Tech": ([], [], [], []), "Trim": ([], [], [], [])}
        self.round = None  # (точек в кольце, колец, замкнута ли) у труб и тел вращения
        self.clear = []  # [(место, радиус)] — сюда мелочь не ставится: там надписи
        self.chart = None  # своя развёртка в студах: { номер вершины: (u, v) }

    def tube(self, path, radii, mat, seg=8, caps=True, closed=False, *rest, **kw):
        self.round = (seg, len(path), closed)
        super().tube(path, radii, mat, seg, caps, closed, *rest, **kw)
        self.round = None

    def lathe(self, center, profile, mat, seg=16, tint=None):
        self.round = (seg, len(profile), False)
        super().lathe(center, profile, mat, seg, tint)
        self.round = None

    def add(self, verts, faces, mat, local, tint=None, smooth=True):
        if self.lit is not None:
            return super().add(verts, faces, mat, local, tint, smooth)
        pts = [self.at @ Vector(v) for v in verts]
        look = LOOK[mat]
        span = max((max(p[i] for p in pts) - min(p[i] for p in pts)) for i in range(3))
        if mat == "h_dark" and span < 0.7:
            look = "dark"
        sheet = {"hull": "Hull", "tech": "Tech"}.get(look, "Trim")
        out, polys, uvs, soft = self.sheets[sheet]
        base, r = len(out), self.rng
        out += pts
        shift = (r.randrange(64) / 64, r.randrange(64) / 64)
        ring = self._ring(pts) if self.round else None
        for f in faces:
            flat = None
            if ring:
                flat = self._around(f, ring)
            elif self.chart and all(i in self.chart for i in f):
                flat = [self.chart[i] for i in f]
            curved = flat is not None and self.round is not None
            if flat is None:
                flat = self._plane([pts[i] for i in f])
                if sheet != "Trim":
                    shift = (r.randrange(64) / 64, r.randrange(64) / 64)
            polys.append(tuple(i + base for i in f))
            soft.append(smooth and curved)
            uvs.append(self._lay(flat, look, shift, ring[2] if curved else None))

    def _ring(self, pts):
        """Длины вдоль трубы и её обхват."""
        seg, rows, closed = self.round
        long = [0.0]
        for i in range(1, rows + (1 if closed else 0)):
            long.append(long[-1] + (pts[(i % rows) * seg] - pts[(i - 1) * seg]).length)
        wide = max((pts[i * seg] - pts[i * seg + seg // 2]).length for i in range(rows)) * math.pi
        return seg, long, wide

    def _around(self, f, ring):
        seg, long, wide = ring
        if len(f) != 4:
            return None
        rows, ks = [i // seg for i in f], [i % seg for i in f]
        if max(rows) - min(rows) > 1:  # замкнутая труба: последнее кольцо встречает первое
            rows = [i or len(long) - 1 for i in rows]
        if max(ks) - min(ks) > 1:
            ks = [k or seg for k in ks]
        return [(long[i], k / seg * wide) for i, k in zip(rows, ks)]

    def _plane(self, p):
        """Грань в своей плоскости: U — вдоль самого длинного ребра, снаружи не зеркально."""
        n = Vector((0, 0, 0))
        for i in range(len(p)):
            n += (p[i] - p[0]).cross(p[(i + 1) % len(p)] - p[0])
        if n.length < 1e-9:
            return [(0.0, 0.0)] * len(p)
        n.normalize()
        u = max((p[(i + 1) % len(p)] - p[i] for i in range(len(p))), key=lambda e: e.length).normalized()
        v = n.cross(u)
        return [((q - p[0]).dot(u), (q - p[0]).dot(v)) for q in p]

    def _lay(self, flat, look, shift, around):
        if look in ("hull", "tech"):
            return [(u / TILE[look] + shift[0], v / TILE[look] + shift[1]) for u, v in flat]
        top, low = BANDS[look]
        room = (low - top - 8) / N * TILE["trim"]
        lo = 0.0 if around else min(v for _, v in flat)
        tall = around or max(v for _, v in flat) - lo
        if look == "name":
            return [(u * NAME_WIDE / N, 1 - (low - v * (low - top)) / N) for u, v in flat]  # доли от 0 до 1
        k = room / tall if (look == "cells" or tall > room) else 1.0
        slack = (room - tall * k) * shift[1]
        return [(u * k / TILE["trim"] + (0 if look == "cells" else shift[0]), 1 - (low - 4 - ((v - lo) * k + slack) / TILE["trim"] * N) / N) for u, v in flat]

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
        if self.taken(at):
            return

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
            self.lamp(at + up * tall, 0.1)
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
        self.lamp(at + aim * r * 1.22, 0.12, "White")

    # Огни, датчики, трубы ---------------------------------------------------------------

    def lamp(self, at, r, color=None):
        """Мигающий огонёк: у каждого цвета в игре свой ритм."""
        color = color or self.rng.choices(("Red", "Green", "Amber", "White"), (4, 3, 4, 2))[0]
        self.lamps[color].append((self.at @ Vector(at) if self.at else Vector(at), r))

    def taken(self, at):
        return any((at - c).length < far for c, far in self.clear)

    def sensors(self, count, z0, z1, w, h, size=(0.24, 0.42)):
        """Датчики по граням восьмигранного корпуса."""
        r = self.rng
        pts = [Vector((x, y, 0)) for x, y in outline(w, h)]
        while count > 0:
            k = r.randrange(8)
            a, b = pts[k], pts[(k + 1) % 8]
            n = Vector(((b - a).y, -(b - a).x, 0)).normalized()
            n = n if n.dot(a + b) > 0 else -n
            at = a.lerp(b, r.uniform(0.12, 0.88)) + Vector((0, 0, r.uniform(z0, z1)))
            if not self.taken(at):
                self.sensor(at + n * 0.12, n, r.uniform(*size))
            count -= 1

    def arc(self, r, z, a0, a1, thick, mat):
        """Труба по кругу корпуса, концы уходят в обшивку."""
        cut = max(3, int(abs(a1 - a0) * r / 0.5))
        line = [polar(r - 0.6, a0, z)] + [polar(r, a0 + (a1 - a0) * i / cut, z) for i in range(cut + 1)] + [polar(r - 0.6, a1, z)]
        self.tube(line, thick, mat, 8)
        for i in range(1, cut, 3):
            c, d = polar(r, a0 + (a1 - a0) * i / cut, z), Vector((-math.sin(a0 + (a1 - a0) * i / cut), math.cos(a0 + (a1 - a0) * i / cut), 0))
            self.tube([c - d * thick * 0.7, c + d * thick * 0.7], thick * 1.45, "h_ink", 8)

    def name_on(self, at, out, up, wide):
        out, up = Vector(out).normalized(), Vector(up).normalized()
        self.name_flat(at, up.cross(out), up, wide)

    def sensor(self, at, up, size=0.4, color=None, kind=None):
        """Датчик на ножке: маяк, глазок звёздного датчика, гребёнка антенн, плоская антенна, шарик."""
        r, at, up = self.rng, Vector(at), Vector(up).normalized()
        side = up.cross(Vector((0, 0, 1)) if abs(up.z) < 0.8 else Vector((1, 0, 0))).normalized()
        far = up.cross(side)
        rot = Matrix((side, up, far)).transposed()
        kind = kind or r.choice(("beacon", "beacon", "eye", "comb", "patch", "ball"))
        self.tube([at - up * 0.05, at + up * size * 0.25, at + up * size * 0.3], [size * 0.75, size * 0.75, size * 0.6], "h_dark", 12)
        if kind == "beacon":
            self.tube([at + up * size * 0.3, at + up * size * 0.62], size * 0.36, "g_brass", 10)
            self.lamp(at + up * size * 0.86, size * 0.36, color)
            for k in range(3 if size > 0.34 else 0):  # клетка вокруг лампы
                a = k / 3 * math.pi
                d = side * math.cos(a) + far * math.sin(a)
                self.tube([at + d * size * 0.55 + up * size * 0.3, at + d * size * 0.5 + up * size * 1.05, at + up * size * 1.32, at - d * size * 0.5 + up * size * 1.05, at - d * size * 0.55 + up * size * 0.3], size * 0.05, "g_steel", 4, False)
        elif kind == "eye":
            aim = (up * 0.7 + side * r.uniform(-0.7, 0.7) + far * r.uniform(-0.7, 0.7)).normalized()
            c = at + up * size * 0.75
            self.tube([c - aim * size * 0.6, c + aim * size * 0.5, c + aim * size * 0.7, c + aim * size * 0.7, c + aim * size * 0.45], [size * 0.42, size * 0.42, size * 0.55, size * 0.46, size * 0.4], "h_white", 14, True, False, None, (0, 1), 0, aim)
            self.lamp(c + aim * size * 0.42, size * 0.26, color)
        elif kind == "comb":
            for k in range(4):
                p = at + side * (k - 1.5) * size * 0.35
                tall = size * r.uniform(1.6, 3.2)
                self.tube([p, p + up * tall], size * 0.05, "g_steel", 5)
            self.box(at + up * size * 0.45, (size * 1.6, size * 0.3, size * 0.5), "h_orange", rot, size * 0.06)
            self.lamp(at + side * size * 0.52 + up * size * 3.3, size * 0.16, color)
            self.tube([at + side * size * 0.52, at + side * size * 0.52 + up * size * 3.2], size * 0.06, "g_steel", 5)
        elif kind == "patch":
            self.box(at + up * size * 0.7, (size * 1.7, size * 0.18, size * 1.7), "h_white", rot, size * 0.05)
            for i in (-1, 1):
                for j in (-1, 1):
                    self.box(at + rot @ Vector((i * 0.4, 0.84, j * 0.4)) * size, (size * 0.6, size * 0.1, size * 0.6), "g_brass", rot, size * 0.03)
            self.lamp(at + up * size * 0.98, size * 0.15, color)
        else:
            self.tube([at + up * size * 0.3, at + up * size * 0.6], size * 0.2, "g_steel", 8)
            self.blob(at + up * size * 1.0, (size * 0.5,) * 3, "h_foil", 2)
            self.lamp(at + up * size * 1.52, size * 0.15, color)

    def conduit(self, path, r, mat, bend=None, clamp=2.1):
        """Труба с закруглёнными коленами, фланцами на прямых и хомутами."""
        pts = [Vector(p) for p in path]
        bend = bend or r * 3
        line = [pts[0]]
        for a, b, c in zip(pts, pts[1:], pts[2:]):
            d, e = (a - b), (c - b)
            q = min(bend, d.length * 0.45, e.length * 0.45)
            p0, p2 = b + d.normalized() * q, b + e.normalized() * q
            line += [p0 * (1 - t) ** 2 + b * 2 * t * (1 - t) + p2 * t * t for t in (0, 0.33, 0.67, 1)]
        line.append(pts[-1])
        self.tube(line, r, mat, 8 if r > 0.13 else 6, True)
        for a, b in zip(pts, pts[1:]):
            long, d = (b - a).length, (b - a).normalized()
            for k in range(1, int(long / clamp) + 1):
                c = a + d * long * k / (int(long / clamp) + 1)
                self.tube([c - d * r * 0.6, c + d * r * 0.6], r * 1.45, "g_steel" if mat != "g_steel" else "h_ink", 6)

    def bundle(self, path, side, radii, mats, gap=0.1, bend=None):
        """Пучок параллельных труб; side — куда сдвигать соседние."""
        off, side = 0.0, Vector(side).normalized()
        for i, r in enumerate(radii):
            off += r
            self.conduit([Vector(p) + side * off for p in path], r, mats[i % len(mats)], bend)
            off += r + gap

    def rail(self, a, b, up, mat="h_orange", tall=0.32):
        """Поручень для выхода в космос."""
        a, b, up = Vector(a), Vector(b), Vector(up).normalized()
        self.tube([a, a + up * tall, b + up * tall, b], 0.05, mat, 6)
        for t in (0.33, 0.66):
            c = a.lerp(b, t)
            self.tube([c, c + up * tall], 0.04, "g_steel", 5)

    def name_flat(self, at, right, up, wide):
        """Борт с белой надписью SF-67: плита, которую читают со стороны right × up."""
        at, right, up = Vector(at), Vector(right).normalized(), Vector(up).normalized()
        out, tall = right.cross(up), wide / 3
        rot = Matrix((right, out, right.cross(out))).transposed()
        self.box(at, (wide + 0.24, 0.16, tall + 0.24), "h_dark", rot, 0.05)
        verts = [at + out * 0.1 + right * x * wide / 2 + up * y * tall / 2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        self.chart = {0: (0, 0), 1: (1, 0), 2: (1, 1), 3: (0, 1)}
        self.add(verts, [(0, 1, 2, 3)], "h_name", verts, None, False)
        self.chart = None

    def name_round(self, r0, z0, r1, z1, a0, a1, lift, along, flip=False, cut=8):
        """Надпись на теле вращения. along — буквы идут вдоль оси Z, иначе по кругу."""
        verts, chart = [], {}
        for i in range(cut + 1):
            a = a0 + (a1 - a0) * i / cut
            for j, (r, z) in enumerate(((r0, z0), (r1, z1))):
                way = Vector((z0 - z1, r1 - r0)).normalized()
                way = -way if way.x < 0 else way
                q = r + way.x * lift
                u, v = (j, i / cut) if along else (i / cut, j)
                if flip:
                    u, v = 1 - u, 1 - v
                chart[len(verts)] = (u, v)
                verts.append(Vector((math.cos(a) * q, math.sin(a) * q, z + way.y * lift)))
        faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(cut)]
        mid = verts[cut // 2 * 2]
        n = (verts[1] - verts[0]).cross(verts[3] - verts[0])
        if n.dot(Vector((verts[0].x, verts[0].y, 0))) < 0:
            faces = [tuple(reversed(f)) for f in faces]
            n = -n
        # Зеркально? Тогда буквы пойдут в другую сторону.
        e1, e2 = verts[1] - verts[0], verts[2] - verts[0]
        du = Vector((chart[1][0] - chart[0][0], chart[2][0] - chart[0][0]))
        dv = Vector((chart[1][1] - chart[0][1], chart[2][1] - chart[0][1]))
        if (du.x * dv.y - du.y * dv.x) * e1.cross(e2).dot(n) < 0:
            chart = {k: ((u, 1 - v) if along else (1 - u, v)) for k, (u, v) in chart.items()}
        self.chart = chart
        self.add(verts, faces, "h_name", verts, None, False)
        self.chart = None

    def done(self, view):
        if self.windows:
            with self.glow("Win", WARM):
                for at, frame, w, d in self.windows:
                    self.box(at, (w, 0.06, d), "", frame)
        for color, spots in self.lamps.items():
            if spots:
                with self.glow("Lamp" + color, LAMPS[color]):
                    for at, r in spots:
                        self.blob(at, (r, r, r), "", 2 if r > 0.13 else 1)
        if self.strips:
            with self.glow("Glow", BLUE):
                for at, size in self.strips:
                    self.box(at, size, "")
        self.finish(view=view)

    def finish(self, view=None, angle=40):
        """Сетки без картинок: листы на них вешаются в Studio (art/README.md)."""
        made = []

        def mesh(name, verts, faces, uvs, soft):
            me = bpy.data.meshes.new(name)
            me.from_pydata([TO_BLENDER @ v for v in verts], [], faces)
            if uvs:
                layer = me.uv_layers.new(name="UVMap").data
                layer.foreach_set("uv", [c for face in uvs for uv in face for c in uv])
                me.polygons.foreach_set("use_smooth", soft)
                me.set_sharp_from_angle(angle=math.radians(angle))
            else:
                bm = bmesh.new()
                bm.from_mesh(me)
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
                bm.to_mesh(me)
                bm.free()
            me.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
            o = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(o)
            o.select_set(True)
            me.calc_loop_triangles()
            made.append((name, len(me.loop_triangles), me))

        for sheet, (verts, faces, uvs, soft) in self.sheets.items():
            # Roblox берёт сетки до 20 тысяч треугольников: большую режем на куски Trim, Trim2…
            sizes = np.cumsum([len(f) - 2 for f in faces]) // 17000
            for k in range(int(sizes[-1]) + 1 if verts else 0):
                ids = [i for i, q in enumerate(sizes) if q == k]
                used = sorted({v for i in ids for v in faces[i]})
                new = {v: i for i, v in enumerate(used)}
                mesh(self.name + sheet + (str(k + 1) if k else ""), [verts[v] for v in used], [tuple(new[v] for v in faces[i]) for i in ids], [uvs[i] for i in ids], [soft[i] for i in ids])
        for name, (_, verts, faces) in self.shine.items():
            mesh(self.name + name, verts, faces, None, None)
        path = os.path.join(HERE, "models", f"{self.name}.glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
        co = np.array([v.co for _, _, me in made for v in me.vertices])
        lo, hi = co.min(0), co.max(0)
        lo, hi = np.array((lo[0], lo[2], -hi[1])), np.array((hi[0], hi[2], -lo[1]))
        listing.register(self.name, {
            "category": "orbit", "size": [round(float(v), 3) for v in hi - lo], "center": [round(float(v), 3) for v in (hi + lo) / 2],
            "triangles": sum(t for _, t, _ in made),
        })
        print("ГОТОВО", self.name, {n[len(self.name):]: t for n, t, _ in made}, os.path.getsize(path) // 1024, "КБ", flush=True)


def polar(r, a, z):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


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
    slant = Vector((0.69, 0.724, 0))
    names = []
    for s in (-1, 1):
        names.append((Vector((s * 5.32, 0, 1.0)), Vector((s, 0, 0)), Vector((0, 1, 0)), 3.6))
        for z in (1.0, -3.8):
            names.append((Vector((s * (3.9 + 0.23), -2.55 - 0.24, z)), Vector((s * slant.x, -slant.y, 0)), Vector((s * slant.y, slant.x, 0)), 3.6))
    for at, out, up, wide in names:
        m.name_on(at, out, up, wide)
        m.clear += [(at + Vector((0, 0, q)), 1.15) for q in (-1.3, 0, 1.3)]
    for z0, z1 in ((9.2, 8.6), (7.7, 3.9), (2.9, -0.9), (-1.9, -5.7), (-6.7, -9.2)):
        m.dress(z0, z1, 5, 3.6, 1.45, 0.82)
    m.sensors(34, 9, -9, 5, 3.6)
    for s in (-1, 1):  # магистрали вдоль рёбер: от кормы к барабану
        for y, tilt in ((-1.5, -0.38), (1.5, 0.38)):
            out = Vector((s * 0.92, tilt, 0))
            edge = Vector((s * 5, y, 0)) + out * 0.42
            m.bundle([edge - out * 0.7 + Vector((0, 0, 9.3)), edge + Vector((0, 0, 9.0)), edge + Vector((0, 0, -9.0)), edge - out * 0.7 + Vector((0, 0, -9.4))],
                     (0, 1 if tilt > 0 else -1, 0), (0.15, 0.09, 0.09), ("g_steel", "h_orange", "g_copper"), 0.05)
        for z in (7.2, 2.4, -2.4, -7.0):
            m.rail((s * 2.0, 3.62, z), (s * 2.0, 3.62, z - 1.8), (0, 1, 0))
            m.rail((s * 2.2, -3.62, z), (s * 2.2, -3.62, z - 1.8), (0, -1, 0))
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
    for a in (3.52, 5.35, 1.35):  # борт с именем во всю длину барабана
        half = 11.2 / 3 / 8.45 / 2
        sector(m, 8.02, -13.5, 8.02, -25.05, a - half - 0.02, a + half + 0.02, 0.45, "h_dark", 8, 0.02)
        m.name_round(8.02, -13.7, 8.02, -24.9, a - half, a + half, 0.47, True, math.sin(a) < 0)
        m.clear += [(polar(8.2, a, z), 2.5) for z in (-14.5, -17, -19.5, -22, -24.2)]
        for e in (-1, 1):
            for z in (-15, -18.4, -21.8, -24.4):
                m.sensor(polar(8.3, a + e * (half + 0.075), z), polar(1, a + e * half, 0), 0.3)
    r = m.rng
    for a in (0.75, 1.02, 2.0, 2.95, 4.05, 4.95, 5.9):  # трубы с конуса на бок
        path = [polar(q, a, z) for q, z in ((4.9, -9.3), (5.5, -9.5), (8.55, -13.0), (8.62, -14.2), (8.62, -18.0), (8.0, -18.3))]
        m.bundle(path, (-math.sin(a), math.cos(a), 0), r.choice(((0.2, 0.1, 0.1), (0.12, 0.12, 0.12, 0.08), (0.26, 0.09))), r.sample(("g_steel", "h_orange", "g_copper", "h_ink", "g_brass"), 4), 0.07, 0.5)
    for a0, a1 in ((0.65, 1.0), (1.75, 2.9), (4.0, 4.95), (5.75, 6.4)):  # и по кругу
        for q, (z, thick, mat) in enumerate(((-19.5, 0.13, "g_steel"), (-19.85, 0.09, "h_orange"), (-20.1, 0.09, "h_ink"), (-24.9, 0.12, "g_copper"))):
            m.arc(8.5, z, a0 + q * 0.03, a1 - q * 0.05, thick, mat)
    for _ in range(34):
        at = polar(8.24, r.uniform(0, TAU), r.uniform(-14, -25))
        if not m.taken(at):
            m.sensor(at, polar(1, math.atan2(at.y, at.x), 0), r.uniform(0.26, 0.5))
    for k in range(9):  # датчики на заднем конусе
        a = (k + 0.5) / 9 * TAU
        m.sensor(polar(6.6, a, -10.9), (math.cos(a) * 0.8, math.sin(a) * 0.8, 0.6), 0.36)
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
    half = 0.39
    for deg, flip in ((90, True), (215, False), (325, False)):  # имя на щите: спереди читается не вверх ногами
        a = math.radians(deg)
        sector(m, 7.12, -27.45, 6.1, -29.05, a - half - 0.02, a + half + 0.02, 0.26, "h_dark", 8, 0.02)
        m.name_round(7.08, -27.52, 6.14, -28.98, a - half, a + half, 0.28, False, flip)
        m.clear.append((polar(6.6, a, -28.2), 2.6))
    r = m.rng
    for k in range(16):  # трубы от кромки к излучателю
        a = (k + 0.1) / 16 * TAU
        if m.taken(polar(6.6, a, -28.2)):
            continue
        path = [polar(q, a, z) for q, z in ((7.6, -26.2), (7.95, -26.5), (6.45, -29.05), (4.75, -31.1), (4.3, -31.0))]
        m.bundle(path, (-math.sin(a), math.cos(a), 0), (0.13, 0.08, 0.08), r.sample(("g_steel", "h_orange", "g_copper", "h_ink", "g_brass"), 3), 0.05, 0.4)
    for k in range(30):
        a, t = r.uniform(0, TAU), r.choice((0.12, 0.45, 0.62, 0.85))
        at = polar(7.95 - 3.1 * t, a, -26.3 - 4.4 * t)
        if not m.taken(at):
            m.sensor(at, (math.cos(a) * 0.72, math.sin(a) * 0.72, -0.7), r.uniform(0.22, 0.36))
    for k in range(8):
        a = (k + 0.5) / 8 * TAU
        turn = Matrix.Rotation(a, 3, "Z")
        if m.taken(polar(6.6, a, -28.2)):
            continue
        m.box(turn @ Vector((7.0, 0, -27.95)), (0.5, 0.9, 0.7), "h_grey", turn, 0.08)
        m.box(turn @ Vector((6.9, 0, -28.35)), (0.3, 0.5, 0.3), "g_steel", turn, 0.04)
        m.lamp(turn @ Vector((7.95, 0.0, -26.6)), 0.14, ("Red", "White")[k % 2])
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
    for s in (-1, 1):
        at = Vector((s * 5.0, 0, 28))
        m.name_on(at, (s, 0, 0), (0, 1, 0), 4.4)
        m.clear += [(at + Vector((0, 0, q)), 1.4) for q in (-1.5, 0, 1.5)]
        m.bundle([(s * 1.6, -3.9, 16.6), (s * 1.6, -4.7, 17.2), (s * 1.6, -4.7, 25.4), (s * 1.6, -4.4, 26.2), (s * 1.6, -4.4, 29.8), (s * 1.6, -3.6, 30.4)], (s, 0, 0), (0.18, 0.1, 0.1), ("h_orange", "g_steel", "g_copper"), 0.06)
    m.sensors(26, 30.2, 25.8, 4.6, 4.0)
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
            if k % 4 == 2:
                m.name_on(turn @ Vector((0, R - 0.1, s * 1.62)), (0, 0, s), turn @ Vector((0, 1, 0)), 2.85)
                continue
            face = turn @ Matrix(((1, 0, 0), (0, 0, 1), (0, s, 0)))
            for q in range(5):
                m.windows.append((turn @ Vector(((q - 2) * long * 0.16, R - 0.1, s * 1.58)), face, long * 0.1, 0.42))
        edge = turn @ Matrix.Rotation(math.pi / count, 3, "Z")
        m.box(edge @ Vector((0, R / math.cos(math.pi / count), 0)), (0.5, 1.6, 2.5), "h_dark", edge, 0.08)
        for s in (-1, 1):
            m.sensor(edge @ Vector((0, R / math.cos(math.pi / count) + 0.1, s * 1.3)), (0, 0, s), 0.26)
    for k in range(6):
        a = k / 6 * TAU
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        for q, mat in ((0.62, "h_orange"), (-0.62, "g_copper")):
            m.conduit([d * 2.9 + side * q, d * (R - 1.2) + side * q], 0.08, mat)
        m.tube([d * 2.6, d * 3.2, d * (R - 1.4), d * (R - 0.9)], [0.85, 0.5, 0.5, 0.85], "h_grey", 12)
        for q in (4.6, 6.4, 8.2):
            m.tube([d * q, d * (q + 0.35)], 0.66, "h_dark", 12)
        m.lamp(d * (R + 1.35), 0.18, ("Red", "Green", "White")[k % 3])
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
    m.lamp((27.3, 0, 0), 0.24, "Red")
    m.lamp((27, 0, 4.8), 0.16, "White")
    m.lamp((27, 0, -4.8), 0.16, "Green")
    for p in range(5):  # датчики на стыках панелей
        m.sensor((6.72 + p * 5.05, 0.55, 0), (0, 1, 0), 0.3, ("Amber", "Green", "Red", "White")[p % 4])
        m.sensor((6.72 + p * 5.05, -0.55, 0), (0, -1, 0), 0.3, ("Green", "Red", "White", "Amber")[p % 4])
    for q in (-0.62, 0.62):  # кабели вдоль фермы
        m.conduit([(1.6, 0.3, q), (9, 0.42, q), (18, 0.3, q), (26.6, 0.42, q)], 0.07, "h_orange" if q > 0 else "h_ink")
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
    for k in range(12):
        a = (k + 0.5) / 12 * TAU
        m.sensor((math.cos(a) * 3.42, math.sin(a) * 3.42, -10.4), (math.cos(a), math.sin(a), 0), 0.26, ("Red", "Amber", "White", "Green")[k % 4], "beacon")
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


PARTS = (
    ("station_core", (0, 0, 0), 0), ("station_drum", (0, 0, 0), 0), ("station_nose", (0, 0, 0), 0), ("station_aft", (0, 0, 0), 0),
    ("station_wing", (6.2, 0, 5.6), 0), ("station_wing", (6.2, 0, -5), 0), ("station_wing", (-6.2, 0, 5.6), 180), ("station_wing", (-6.2, 0, -5), 180),
    ("station_ring", (0, 0, 14), 0), ("station_gun", (0, 0, -17.6 - 11.2), 0),
)
# Кадры: { откуда, куда, угол объектива }.
VIEWS = {
    "side": ((-34, -14, 6), (0, 0, -9), 46), "low": ((-13, -13, -4), (-1, -3, -19), 60), "front": ((-14, 9, -58), (0, 0, -20), 40),
    "close": ((-15, -7, -10), (-6, -4, -19), 50), "core": ((-13, -9, 10), (0, -2, -1), 55), "aft": ((-16, -10, 42), (0, 0, 18), 50),
}


def look(folder, *want):
    """Вся станция в космосе, свет — как в игре."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import sheets
    sheets.HERE = HERE
    mats = {}
    for name in ("hull", "tech", "trim"):
        m = mats[name] = bpy.data.materials.new(name)
        m.use_nodes = True
        t = m.node_tree
        bsdf = t.nodes["Principled BSDF"]

        def node(kind):
            q = t.nodes.new("ShaderNodeTexImage")
            q.image = bpy.data.images.load(os.path.join(sheets.OUT, f"{name}_{kind}.png"))
            q.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            return q.outputs[0]

        t.links.new(node("color"), bsdf.inputs["Base Color"])
        sep = t.nodes.new("ShaderNodeSeparateColor")
        t.links.new(node("mr"), sep.inputs[0])
        t.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
        t.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
        nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(node("normal"), nm.inputs["Color"])
        t.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    shine = {"Win": WARM, "Glow": BLUE, "Core": BLUE, **{"Lamp" + k: v for k, v in LAMPS.items()}}
    for name, color in shine.items():
        m = mats[name] = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = 4
    for name, at, turn in PARTS:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", name + ".glb"))
        for o in set(bpy.data.objects) - before:
            if o.type != "MESH":
                continue
            key = o.data.name.split(".")[0][len(name):]
            for slot in range(len(o.data.materials)):
                o.data.materials[slot] = mats[key[:4].lower() if key[:4] in ("Hull", "Tech", "Trim") else key]
            spin = Matrix.Rotation(math.radians(turn), 4, "Z")
            # В осях Blender ось Z игры — это −Y.
            spin = Matrix.Rotation(math.radians(-turn), 4, "Y")
            o.matrix_world = Matrix.Translation(TO_BLENDER @ Vector(at)) @ spin @ o.matrix_world
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.05, 0.1, 1)
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy, sun.angle = 5, 0.01
    so = bpy.data.objects.new("Sun", sun)
    so.rotation_euler = (TO_BLENDER @ Vector((0.72, -0.35, -0.6))).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(so)
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_x, scene.render.resolution_y = 1280, 800
    scene.render.image_settings.file_format = "JPEG"
    scene.view_settings.view_transform = "Standard"
    for name in want or VIEWS:
        eye, target, wide = VIEWS[name]
        camera(eye, target, 18 / math.tan(math.radians(wide) / 2))
        scene.render.filepath = os.path.join(folder, f"st_{name}.jpg")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:]
    if want[0] == "look":
        look(*want[1:])
    else:
        for name in want:
            globals()[name]()
