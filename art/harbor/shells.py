"""Гарпунное ружьё с патронташем, гарпун, пять патронов и лёд на ружье.

/opt/homebrew/bin/blender -b -P art/harbor/shells.py -- harpoon_gun harpoon_spear harpoon_bolt \
    shell_plasma shell_fire shell_volt shell_ice shell_tracker tracker_claw gun_ice
Ружьё, гарпун, затвор и лёд нарисованы в S раз крупнее, патроны — в P раз: так на них хватает мелкой
фактуры. Игра ставит их с масштабом 1/S и 1/P (client/Harpoon, client/KrakenShells). Оси ружья: ствол в −Z,
ноль — рукоять. Патрон стоит носом вверх, ноль в середине. Сетки с именем …Glow в игре неоновые.
"""

import math
import os
import sys
from contextlib import contextmanager

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh
import bpy
from mathutils import Matrix, Vector, noise

from harborkit import MATERIALS, TO_BLENDER, bare_metal, flat, painted_metal, rgb
from mines import Danger

TAU = math.tau
S, P = 8.0, 10.0
BACK = TO_BLENDER.transposed()

SLOTS = [0.42 - 0.25 * i for i in range(5)]  # места патронов вдоль ружья, как Harpoon.Slots
SHELL_X = -0.43


def ice(n, deep=rgb(74, 150, 205), pale=rgb(214, 240, 252), scale=1.0):
    """Лёд: где тонкий — светлый, где толстый — синий; трещины двух размеров, царапины, пузырьки, иней."""
    big = n.noise(n.pos, 0.32 * scale, 5, 0.6, 0.6)
    body = n.mix(n.step(0.34, 0.66, big), deep, pale)
    vein = n.noise(n.pos, 0.9 * scale, 4, 0.7, 1.6)
    body = n.mix(n.math("MULTIPLY", n.step(0.52, 0.72, vein), 0.55), body, rgb(150, 210, 238))
    wob = n.scale(n.pos, (1, 1, 1))
    cell = n.voronoi(wob, 0.42 * scale, "DISTANCE_TO_EDGE")
    small = n.voronoi(wob, 1.5 * scale, "DISTANCE_TO_EDGE")
    where = n.step(0.42, 0.6, n.noise(n.pos, 0.5 * scale, 3))
    crack = n.step(0.035, 0.006, cell)
    hair = n.math("MULTIPLY", n.step(0.03, 0.004, small), where)
    halo = n.math("MULTIPLY", n.step(0.2, 0.0, cell), 0.4)
    scratch = n.step(0.68, 0.74, n.noise(n.scale(n.pos, (0.5, 7, 7)), 1.1 * scale, 2, 0.4))
    bubble = n.math("MULTIPLY", n.step(0.14, 0.05, n.voronoi(n.pos, 3.4 * scale)), n.step(0.5, 0.66, big))
    snow = n.step(0.45, 0.95, n.math("ADD", n.axis(n.normal, 2), n.math("MULTIPLY", n.math("SUBTRACT", vein, 0.5), 1.4)))
    c = n.mix(halo, body, rgb(206, 238, 252))
    c = n.mix(n.math("MULTIPLY", crack, 0.95), c, rgb(252, 254, 255))
    c = n.mix(n.math("MULTIPLY", hair, 0.8), c, rgb(244, 252, 255))
    c = n.mix(n.math("MULTIPLY", scratch, 0.4), c, rgb(228, 246, 255))
    c = n.mix(n.math("MULTIPLY", bubble, 0.6), c, rgb(240, 250, 255))
    c = n.mix(n.math("MULTIPLY", snow, 0.5), c, rgb(244, 251, 255))
    rough = n.math("ADD", 0.05, n.math("ADD", n.math("MULTIPLY", snow, 0.35), n.math("MULTIPLY", scratch, 0.2)))
    # Трещины — внутри льда: светлые и почти без рельефа, иначе он похож на камень.
    h = n.math("ADD", n.math("MULTIPLY", vein, 0.5), n.math("MULTIPLY", big, 0.8))
    h = n.math("SUBTRACT", h, n.math("ADD", n.math("MULTIPLY", crack, 0.12), n.math("MULTIPLY", scratch, 0.1)))
    return c, rough, 0.0, h, 0.09


def blaze(n):
    """Огненный корпус: красный внизу, к носу оранжевый и жёлтый, языки пламени рваные."""
    y = n.height()
    lick = n.noise(n.scale(n.pos, (1.6, 1.6, 0.5)), 0.9, 5, 0.62, 1.2)
    t = n.math("ADD", n.math("MULTIPLY", y, 0.2), n.math("MULTIPLY", n.math("SUBTRACT", lick, 0.5), 2.3))
    c = n.mix(n.step(-0.75, -0.1, t), rgb(168, 16, 14), rgb(240, 52, 18))
    c = n.mix(n.step(-0.05, 0.35, t), c, rgb(255, 132, 20))
    c = n.mix(n.step(0.4, 0.8, t), c, rgb(255, 214, 64))
    fine = n.noise(n.lp, 9, 3)
    return c, n.math("ADD", 0.22, n.math("MULTIPLY", fine, 0.16)), 0.35, n.math("MULTIPLY", lick, 0.3), 0.05


def brushed(paint, wear=0.3):
    return lambda n: painted_metal(n, paint, wear)


MATERIALS.update({
    "g_graphite": brushed(rgb(50, 58, 76), 0.35),
    "g_dark": brushed(rgb(27, 31, 41), 0.25),
    "g_plate": brushed(rgb(232, 238, 246), 0.28),
    "g_orange": brushed(rgb(255, 118, 30), 0.32),
    "g_steel": lambda n: bare_metal(n, rgb(206, 218, 232), rgb(164, 174, 190)),
    "g_brass": lambda n: bare_metal(n, rgb(238, 186, 88), rgb(140, 94, 42)),
    "g_copper": lambda n: bare_metal(n, rgb(236, 138, 84), rgb(130, 66, 42)),
    "g_rubber": lambda n: flat(n, rgb(24, 26, 32), 0.72, 0, 0.3),
    "g_glass": lambda n: flat(n, rgb(16, 40, 62), 0.05, 0.2, 0.05),
    "s_plasma": lambda n: flat(n, rgb(236, 246, 255), 0.18, 0.1, 0.12),
    "s_azure": brushed(rgb(52, 150, 255), 0.12),
    "s_volt": brushed(rgb(18, 92, 255), 0.14),
    "s_deep": brushed(rgb(10, 34, 128), 0.18),
    "s_fire": blaze,
    "s_red": brushed(rgb(198, 24, 18), 0.2),
    "s_frost": lambda n: ice(n, rgb(128, 196, 236), rgb(232, 248, 255), 1.3),
    "s_ice": lambda n: ice(n, rgb(46, 140, 214), rgb(178, 228, 252), 1.0),
    "s_tech": brushed(rgb(64, 70, 82), 0.4),
    "s_warn": brushed(rgb(255, 188, 30), 0.35),
    "gun_ice": lambda n: ice(n, rgb(62, 150, 214), rgb(196, 234, 252), 0.7),
})


def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


class Kit(Danger):
    """Деталь со светящимися сетками. scale — во сколько раз крупнее, чем в игре."""

    def __init__(self, name, tex, seed, scale, bevel=0.05, category="gun"):
        super().__init__(category, name, tex, seed, bevel)
        self.k, self.lit, self.shine, self.extras = scale, None, {}, []
        self.at = Matrix.Scale(scale, 4)

    @contextmanager
    def glow(self, name, color):
        self.lit = self.shine.setdefault(name, (color, [], []))
        yield
        self.lit = None

    def add(self, verts, faces, mat, local, tint=None, smooth=True):
        if self.lit is not None:
            _, vs, fs = self.lit
            base = len(vs)
            vs += [self.at @ Vector(v) for v in verts]
            fs += [tuple(i + base for i in f) for f in faces]
            return None
        # Рисунок материала — в крупном масштабе.
        return super().add(verts, faces, mat, [Vector(q) * (self.k if self.k > 1 else 1) for q in local], tint, smooth)

    def rod(self, x, y, z0, z1, r, mat, seg=24, r1=None, steps=None):
        """Труба вдоль ствола; steps — [(доля длины, радиус)]."""
        rows = steps or [(0, r), (1, r1 or r)]
        self.tube([(x, y, z0 + (z1 - z0) * t) for t, _ in rows], [q for _, q in rows], mat, seg)

    def ring(self, x, y, z, r, thick, mat, seg=22, tube=6):
        self.tube([(x + math.cos(a) * r, y + math.sin(a) * r, z) for a in [i / seg * TAU for i in range(seg)]], thick, mat, tube, closed=True)

    def slab(self, outline, x0, x1, mat, chamfer=0.012):
        """Пластина: контур в плоскости (z, y), толщина по X, кромки сняты."""
        tmp = bmesh.new()
        ring = [[tmp.verts.new((x, y, z)) for z, y in outline] for x in (x0, x1)]
        n = len(outline)
        tmp.faces.new(ring[0]), tmp.faces.new(reversed(ring[1]))
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((ring[0][i], ring[1][i], ring[1][j], ring[0][j]))
        if chamfer:
            edges = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.6]
            bmesh.ops.bevel(tmp, geom=edges, offset=chamfer, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        tmp.verts.index_update()
        verts = [v.co.copy() for v in tmp.verts]
        self.add(verts, [[v.index for v in f.verts] for f in tmp.faces], mat, verts, None, False)
        tmp.free()

    def _export(self, obj, view):
        for name, (color, verts, faces) in self.shine.items():
            me = bpy.data.meshes.new(self.name + name)
            me.from_pydata([TO_BLENDER @ v for v in verts], [], faces)
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            for f in bm.faces:
                f.smooth = True
            bm.to_mesh(me)
            bm.free()
            mat = bpy.data.materials.new(self.name + name)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Base Color"].default_value = color
            bsdf.inputs["Emission Color"].default_value = color
            bsdf.inputs["Emission Strength"].default_value = 2.5
            me.materials.append(mat)
            o = bpy.data.objects.new(self.name + name, me)
            bpy.context.scene.collection.objects.link(o)
            o.select_set(True)
            self.extras.append(o)
        super()._export(obj, view)


def spike(rng, pts, faces, base, tip, r, sides=7):
    """Острая сосулька с перетяжками, дописывает вершины и грани в pts и faces."""
    d = (tip - base).normalized()
    u = d.orthogonal().normalized()
    v, long, first = d.cross(u), (tip - base).length, len(pts)
    rows = (0, 0.12, 0.3, 0.5, 0.72, 0.9)
    for t in rows:
        q = r * (1 - t) ** 0.8 * (1.35 if t == 0 else rng.uniform(0.86, 1.14))
        for k in range(sides):
            a = k / sides * TAU
            pts.append(base + d * long * t + (u * math.cos(a) + v * math.sin(a)) * q * rng.uniform(0.92, 1.08))
    pts.append(tip.copy())
    for i in range(len(rows) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append([first + i * sides + k, first + i * sides + j, first + (i + 1) * sides + j, first + (i + 1) * sides + k])
    end = first + (len(rows) - 1) * sides
    faces.extend([end + k, end + (k + 1) % sides, first + len(rows) * sides] for k in range(sides))


class Shards(Kit):
    """Ледяная корка, расколотая на куски: в игре каждый — своя сетка и падает сам."""

    def crust(self, verts, faces, seeds, mat, voxel, lift, rough, thick, tris, keep=None, freq=0.6, cones=(), soft=4):
        """Корка поверх формы verts/faces (оси Roblox). lift — на сколько выше неё, rough — бугры."""
        me = bpy.data.meshes.new("crust")
        me.from_pydata([Vector(v) for v in verts], [], faces)
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("crust", me)
        bpy.context.scene.collection.objects.link(o)
        mod = o.modifiers.new("v", "REMESH")
        mod.mode, mod.voxel_size = "VOXEL", voxel
        mod = o.modifiers.new("s", "SMOOTH")
        mod.factor, mod.iterations = 0.5, soft
        me = self._apply(o, me)
        me.update()
        off = self.shift()
        for v, nrm in [(v, v.normal.copy()) for v in me.vertices]:
            q = v.co * freq
            ridge = 1 - abs(noise.noise(q * 1.7 + off)) * 2.2
            bump = noise.fractal(q + off, 1.0, 2.0, 4) * 0.6 + ridge * 0.5
            v.co += nrm * (lift + bump * rough)
        mod = o.modifiers.new("d", "DECIMATE")
        mod.ratio = min(1, tris / max(1, len(me.polygons) * 2))
        me = self._apply(o, me)
        bm = bmesh.new()
        bm.from_mesh(me)
        if keep:
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
        bm.to_mesh(me)
        bm.free()
        mod = o.modifiers.new("t", "SOLIDIFY")
        mod.thickness, mod.offset = thick, -1
        me = self._apply(o, me)
        seeds = [Vector(s) for s in seeds]
        hang = [[] for _ in seeds]
        for base, tip, r in cones:  # сосулька растёт на ближайшем куске и падает с ним
            base, tip = Vector(base), Vector(tip)
            if keep is None or keep(base):
                hang[min(range(len(seeds)), key=lambda i: (seeds[i] - base).length)].append((base, tip, r))
        for i, a in enumerate(seeds):
            bm = bmesh.new()
            bm.from_mesh(me)
            for b in sorted((s for j, s in enumerate(seeds) if j != i), key=lambda s: (s - a).length)[:14]:
                if not bm.faces:
                    break
                way = (b - a).normalized()
                wild = Vector([self.rng.uniform(-0.16, 0.16) for _ in range(3)])
                # Плоскость раскола чуть наклонена — но одинаково для обоих соседей.
                key = (a + b) * 7.31
                wild = Vector((math.sin(key.x), math.sin(key.y + 1), math.sin(key.z + 2))) * 0.14
                nrm = (way + (wild if a.x + a.y * 1.7 < b.x + b.y * 1.7 else -wild)).normalized()
                cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(a + b) / 2, plane_no=nrm, clear_outer=True)
                edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
                if edges:
                    bmesh.ops.triangle_fill(bm, edges=edges, use_beauty=True, use_dissolve=False)
            if len(bm.faces) < 12:
                bm.free()
                continue
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.verts.index_update()
            pts = [v.co.copy() for v in bm.verts]
            made = [[v.index for v in f.verts] for f in bm.faces]
            for base, tip, r in hang[i]:
                spike(self.rng, pts, made, base, tip, r)
            self.pieces.append((len(self.bm.verts), len(pts)))
            super().add(pts, made, mat, pts, None, True)
            bm.free()
        bpy.data.objects.remove(o)

    def __init__(self, *args, **kw):
        super().__init__(*args, **kw)
        self.pieces = []

    def _export(self, obj, view):
        """Куски делят одну текстуру, но каждый — отдельная сетка Piece01, Piece02…"""
        whole = bmesh.new()
        whole.from_mesh(obj.data)
        parts = []
        for i, (first, count) in enumerate(self.pieces):
            bm = whole.copy()
            bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not first <= v.index < first + count], context="VERTS")
            me = obj.data.copy()
            bm.to_mesh(me)
            bm.free()
            for name in ("lp", "tint"):
                me.attributes.remove(me.attributes[name])
            me.set_sharp_from_angle(angle=math.radians(40))
            o = bpy.data.objects.new(f"Piece{i + 1:02d}", me)
            bpy.context.scene.collection.objects.link(o)
            parts.append(o)
        whole.free()
        bpy.ops.object.select_all(action="DESELECT")
        # Первый кусок занимает место целой модели: габарит и треугольники считает общий код.
        first = parts[0]
        for name in ("lp", "tint"):
            first.data.attributes.new(name, "FLOAT", "POINT")
        self.extras += parts[1:]
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = first
        bpy.data.objects.remove(obj)
        super()._export(first, view)


# --- Ружьё ------------------------------------------------------------------------------------------


def gun_shape(m):
    """Все детали ружья в студах. Лоток для патрона — сверху, перед прицелом; патронташ — слева."""
    # Корпус: под лотком ниже, сзади до верха.
    m.slab([(0.55, -0.1), (0.55, 0.36), (0.5, 0.39), (-0.36, 0.39), (-0.42, 0.33), (-0.42, 0.2), (-1.14, 0.2), (-1.14, 0.3), (-1.36, 0.3), (-1.36, -0.02), (-1.2, -0.11), (0.45, -0.11)], -0.21, 0.21, "g_graphite", 0.03)
    # Светлые щитки с вырезами, оранжевая полоса, винты.
    for s in (-1, 1):
        x = s * 0.21
        a, b = sorted((x, x + s * 0.045))
        m.slab([(0.5, 0.12), (0.5, 0.33), (0.44, 0.36), (-0.3, 0.36), (-0.38, 0.28), (-0.38, 0.12)], a, b, "g_plate", 0.014)
        m.slab([(-0.5, 0.05), (-0.46, 0.17), (-1.1, 0.17), (-1.3, 0.27), (-1.34, 0.1), (-1.2, 0.05)], a, b, "g_plate", 0.014)
        m.slab([(0.52, -0.03), (0.52, 0.06), (-1.3, 0.06), (-1.34, 0.02), (-1.3, -0.03)], a, b, "g_orange", 0.012)
        for z, y in ((0.44, 0.3), (0.44, 0.17), (-0.2, 0.32), (-1.24, 0.2), (-1.24, 0.1), (0.46, -0.07), (-0.4, -0.07), (-1.1, -0.07)):
            m.bolt((x + s * 0.045, y, z), (s, 0, 0), 0.022, "g_steel", 8)
        for k in range(4):  # прорези охлаждения
            m.box((x + s * 0.046, 0.11, -0.62 - k * 0.12), (0.012, 0.055, 0.07), "g_dark", chamfer=0.004)
    # Лоток: жёлоб с направляющими, спереди патронник.
    rows = []
    for z in (-0.42, -0.6, -0.8, -1.0, -1.14):
        rows.append([(math.cos(a) * 0.145, 0.38 + math.sin(a) * 0.145, z) for a in [math.pi * (1.08 + 0.84 * i / 12) for i in range(13)]])
    m.sheet(rows, "g_steel")
    for s in (-1, 1):
        m.box((s * 0.158, 0.345, -0.78), (0.035, 0.05, 0.74), "g_dark", chamfer=0.01)
        for z in (-0.5, -0.78, -1.06):
            m.bolt((s * 0.158, 0.37, z), (0, 1, 0), 0.016, "g_brass", 6)
    m.rod(0, 0.38, -1.12, -1.42, 0.2, "g_dark", 28, steps=[(0, 0.17), (0.05, 0.235), (0.35, 0.235), (0.42, 0.215), (1, 0.215)])
    m.ring(0, 0.38, -1.13, 0.17, 0.022, "g_brass")
    # Ствол: ступени, кольца, рёбра; дуло с короной.
    m.rod(0, 0.38, -1.36, -2.62, 0.18, "g_graphite", 28, steps=[(0, 0.19), (0.12, 0.19), (0.14, 0.165), (0.74, 0.165), (0.77, 0.19), (0.94, 0.19), (1, 0.21)])
    for z in (-1.47, -1.53, -2.34):
        m.ring(0, 0.38, z, 0.187, 0.024, "g_orange" if z == -1.47 else "g_steel")
    for k in range(6):
        a = k / 6 * TAU + TAU / 12
        c, s = math.cos(a), math.sin(a)
        m.box((c * 0.18, 0.38 + s * 0.18, -1.96), (0.028, 0.05, 0.68), "g_dark", Matrix.Rotation(a + math.pi / 2, 3, "Z"), 0.008)
    m.rod(0, 0.38, -2.6, -2.94, 0.27, "g_dark", 32, steps=[(0, 0.2), (0.14, 0.275), (0.6, 0.29), (0.86, 0.285), (1, 0.25), (1, 0.17), (0.5, 0.15)])
    for k in range(8):
        a = k / 8 * TAU
        c, s = math.cos(a), math.sin(a)
        m.box((c * 0.285, 0.38 + s * 0.285, -2.76), (0.05, 0.07, 0.2), "g_orange" if k % 2 else "g_steel", Matrix.Rotation(a + math.pi / 2, 3, "Z"), 0.014)
    # Планка под стволом и цевьё с насечкой.
    m.slab([(-1.3, -0.02), (-1.3, 0.16), (-2.66, 0.16), (-2.78, 0.1), (-2.6, 0.02), (-1.5, -0.04)], -0.12, 0.12, "g_dark", 0.02)
    for k in range(9):
        m.box((0, 0.165, -1.62 - k * 0.11), (0.26, 0.045, 0.05), "g_graphite", chamfer=0.008)
    m.slab([(-0.82, -0.26), (-0.8, 0.02), (-1.58, 0.04), (-1.62, -0.14), (-1.46, -0.28)], -0.155, 0.155, "g_orange", 0.04)
    for k in range(6):
        m.box((0, -0.12, -0.92 - k * 0.1), (0.335, 0.2, 0.035), "g_rubber", chamfer=0.01)
    m.slab([(-1.06, -0.62), (-1.1, -0.26), (-1.34, -0.26), (-1.3, -0.62), (-1.24, -0.66), (-1.1, -0.66)], -0.11, 0.11, "g_rubber", 0.03)
    for k in range(5):
        m.box((0, -0.34 - k * 0.062, -1.2), (0.25, 0.022, 0.24), "g_dark", chamfer=0.006)
    # Крылья у дула: стреловидные, с кромкой.
    for s in (-1, 1):
        for up, tall in ((0.0, 1.0),):
            pts = [(-1.78, 0.36), (-2.5, 0.36), (-2.62, 0.42), (-1.86, 0.86), (-1.7, 0.84)]
            rot = Matrix.Rotation(-s * math.pi / 2, 4, "Z")
            keep = m.at
            m.at = keep @ Matrix.Translation((0, 0.38, 0)) @ rot @ Matrix.Translation((0, -0.24, 0))
            m.slab(pts, -0.05, 0.05, "g_orange", 0.018)
            m.slab([(-1.82, 0.4), (-2.3, 0.4), (-1.88, 0.74), (-1.8, 0.74)], -0.062, 0.062, "g_plate", 0.01)
            m.at = keep
    # Рукоять с накладками, скоба, спуск.
    m.slab([(0.0, -0.1), (0.36, -0.1), (0.38, -0.3), (0.46, -0.7), (0.4, -0.76), (0.18, -0.74), (0.12, -0.66), (0.06, -0.34)], -0.13, 0.13, "g_dark", 0.04)
    for s in (-1, 1):
        for k in range(6):
            m.box((s * 0.132, -0.26 - k * 0.075, 0.2 + k * 0.021), (0.02, 0.034, 0.22), "g_rubber", chamfer=0.006)
        m.bolt((s * 0.135, -0.19, 0.2), (s, 0, 0), 0.03, "g_brass", 8)
    m.tube([(0, -0.1, -0.5), (0, -0.3, -0.52), (0, -0.4, -0.42), (0, -0.42, -0.2), (0, -0.38, 0.06)], 0.034, "g_dark", 10)
    m.tube([(0, -0.1, -0.16), (0, -0.2, -0.2), (0, -0.3, -0.16)], [0.03, 0.028, 0.02], "g_steel", 8)
    # Баллон, обручи, манометр, шланг к корпусу; приклад с подушкой.
    m.rod(0, 0.16, 0.5, 1.48, 0.25, "g_orange", 32, steps=[(0, 0.1), (0.02, 0.17), (0.07, 0.22), (0.13, 0.25), (0.82, 0.25), (0.9, 0.22), (0.97, 0.15), (1, 0.06)])
    for z in (0.7, 1.22):
        m.rod(0, 0.16, z - 0.05, z + 0.05, 0.268, "g_dark", 32)
        m.ring(0, 0.16, z - 0.05, 0.262, 0.013, "g_steel", 32, 6)
        m.ring(0, 0.16, z + 0.05, 0.262, 0.013, "g_steel", 32, 6)
        m.box((0, 0.43, z), (0.1, 0.05, 0.12), "g_steel", chamfer=0.012)
    m.slab([(0.78, 0.13), (0.78, 0.19), (1.14, 0.19), (1.14, 0.13)], -0.262, 0.262, "g_plate", 0.012)
    m.tube([(0, 0.4, 0.94), (0, 0.46, 0.94)], [0.05, 0.045], "g_brass", 12)
    m.tube([(0, 0.45, 0.94), (0, 0.52, 0.94), (0, 0.535, 0.94)], [0.085, 0.085, 0.07], "g_brass", 20)
    m.tube([(0, 0.534, 0.94), (0, 0.538, 0.94)], 0.066, "g_glass", 20)
    m.tube([(0.1, 0.33, 1.02), (0.24, 0.42, 0.86), (0.27, 0.44, 0.62), (0.2, 0.38, 0.44)], 0.03, "g_rubber", 10)
    for z in (0.98, 0.5):
        m.tube([(0.12 if z > 0.8 else 0.24, 0.35 if z > 0.8 else 0.41, z), (0.15 if z > 0.8 else 0.23, 0.37 if z > 0.8 else 0.405, z - 0.05)], 0.042, "g_brass", 10)
    m.slab([(1.4, -0.4), (1.38, 0.36), (1.46, 0.4), (1.58, 0.4), (1.6, 0.3), (1.62, -0.36), (1.56, -0.44), (1.46, -0.44)], -0.15, 0.15, "g_dark", 0.04)
    m.slab([(1.58, -0.42), (1.56, 0.4), (1.64, 0.38), (1.7, 0.2), (1.7, -0.24), (1.66, -0.4)], -0.165, 0.165, "g_rubber", 0.035)
    m.tube([(0, -0.1, 0.5), (0, -0.16, 0.8), (0, -0.24, 1.42)], [0.045, 0.045, 0.05], "g_graphite", 12)
    # Прицел: труба, кольца крепления, барабанчики.
    m.slab([(-0.36, 0.38), (-0.3, 0.52), (-0.26, 0.64), (-0.14, 0.64), (-0.1, 0.52), (-0.04, 0.38)], -0.07, 0.07, "g_dark", 0.015)
    m.slab([(-0.02, 0.38), (0.0, 0.52), (0.04, 0.64), (0.14, 0.64), (0.18, 0.52), (0.24, 0.38)], -0.07, 0.07, "g_dark", 0.015)
    m.rod(0, 0.78, 0.29, -0.72, 0.16, "g_graphite", 28, steps=[(0, 0.11), (0.02, 0.145), (0.16, 0.15), (0.24, 0.12), (0.62, 0.12), (0.74, 0.19), (0.97, 0.2), (1, 0.2), (1, 0.165), (0.97, 0.16)])
    for z in (-0.18, 0.07):
        m.ring(0, 0.78, z, 0.135, 0.026, "g_orange")
    m.tube([(0, 0.88, -0.05), (0, 0.98, -0.05), (0, 0.99, -0.05)], [0.055, 0.055, 0.04], "g_brass", 16)
    m.tube([(0.1, 0.78, -0.05), (0.2, 0.78, -0.05), (0.21, 0.78, -0.05)], [0.05, 0.05, 0.035], "g_brass", 16)
    # Катушка справа: щёки, намотка витками, ручка.
    c = (0.42, 0.02, -0.55)
    for x in (0.28, 0.54):
        m.tube([(x - 0.018, c[1], c[2]), (x + 0.018, c[1], c[2])], 0.36, "g_graphite", 26)
        m.tube([(x, c[1] + math.cos(a) * 0.35, c[2] + math.sin(a) * 0.35) for a in [i / 36 * TAU for i in range(26)]], 0.022, "g_steel", 5, closed=True)
    for k in range(6):
        m.tube([(0.315 + k * 0.038, c[1] + math.cos(a) * 0.3, c[2] + math.sin(a) * 0.3) for a in [i / 26 * TAU for i in range(20)]], 0.024, "rope", 5, closed=True)
    m.tube([(0.2, c[1], c[2]), (0.6, c[1], c[2]), (0.63, c[1], c[2])], [0.12, 0.12, 0.08], "g_brass", 18)
    for k in range(5):
        a = k / 5 * TAU
        m.tube([(0.56, c[1] + math.cos(a) * 0.2, c[2] + math.sin(a) * 0.2), (0.572, c[1] + math.cos(a) * 0.2, c[2] + math.sin(a) * 0.2)], 0.055, "g_dark", 14)
    m.box((0.6, c[1] + 0.1, c[2]), (0.035, 0.26, 0.06), "g_steel", chamfer=0.01)
    m.tube([(0.6, c[1] + 0.21, c[2]), (0.74, c[1] + 0.21, c[2]), (0.75, c[1] + 0.21, c[2])], [0.04, 0.045, 0.03], "g_rubber", 12)


def saddle(m):
    """Патронташ на левом боку: плита на винтах и пять пружинных гнёзд, каждое своего цвета."""
    m.slab([(0.6, -0.2), (0.6, 0.18), (0.54, 0.24), (-0.7, 0.24), (-0.76, 0.18), (-0.76, -0.2), (-0.7, -0.26), (0.54, -0.26)], -0.312, -0.252, "g_dark", 0.018)
    m.slab([(0.57, -0.25), (0.57, -0.2), (-0.73, -0.2), (-0.73, -0.25)], -0.36, -0.3, "g_steel", 0.012)
    for z, y in ((0.565, 0.17), (0.565, -0.12), (-0.725, 0.17), (-0.725, -0.12)):
        m.bolt((-0.312, y, z), (-1, 0, 0), 0.022, "g_brass", 6)
    tones = ("s_azure", "s_fire", "s_volt", "s_frost", "s_warn")
    for i, z in enumerate(SLOTS):
        for y in (-0.13, 0.13):
            # Скоба обнимает патрон на три четверти, концы отогнуты.
            arc = [(SHELL_X - math.cos(a) * 0.126, y, z + math.sin(a) * 0.126) for a in [math.radians(-128 + 256 * k / 16) for k in range(13)]]
            rows = [(p, (0, 1, 0), (p[0] - SHELL_X, 0, p[2] - z), 0.062, 0.02) for p in arc]
            m.sweep(rows, "g_steel")
            m.sweep([((p[0] * 1.0 + (p[0] - SHELL_X) * 0.1, y, p[2] + (p[2] - z) * 0.1), s, o, 0.03, 0.012) for p, s, o, _, _ in rows[4:9]], tones[i])
        m.box((-0.335, 0.0, z), (0.05, 0.3, 0.09), "g_rubber", chamfer=0.012)
        m.tube([(SHELL_X, -0.35, z), (SHELL_X, -0.325, z)], [0.1, 0.115], "g_rubber", 18)
        m.box((-0.36, -0.342, z), (0.16, 0.024, 0.1), "g_steel", chamfer=0.008)
        m.box((-0.29, -0.3, z), (0.024, 0.1, 0.1), "g_steel", chamfer=0.006)


def harpoon_gun():
    m = Kit("harpoon_gun", 2048, 301, S, 0.05)
    gun_shape(m)
    saddle(m)
    # Свет: четыре кольца заряда на стволе, кольцо у дула, линзы.
    for i in range(4):
        with m.glow(f"Cell{i + 1}", rgb(90, 230, 255)):
            m.ring(0, 0.38, -1.66 - i * 0.17, 0.176, 0.026, "", 24, 6)
    with m.glow("Muzzle", rgb(90, 230, 255)):
        m.ring(0, 0.38, -2.585, 0.215, 0.03, "", 28, 6)
    with m.glow("Lens", rgb(90, 230, 255)):
        m.rod(0, 0.78, -0.69, -0.7, 0.162, "", 24)
        m.rod(0, 0.78, 0.294, 0.288, 0.105, "", 20)
    m.finish(view=(-1.0, 0.45, -0.75))


def harpoon_bolt():
    """Затвор: ноль — середина ручки. Шток с кольцами, ручка с накаткой влево."""
    m = Kit("harpoon_bolt", 512, 302, S, 0.04)
    m.box((0.16, 0.0, 0.0), (0.12, 0.1, 0.24), "g_steel", chamfer=0.02)
    m.tube([(0.14, 0, 0), (-0.02, 0, 0), (-0.05, 0, 0)], [0.05, 0.045, 0.06], "g_steel", 14)
    m.tube([(-0.05, 0, 0), (-0.08, 0, 0), (-0.2, 0, 0), (-0.23, 0, 0)], [0.05, 0.075, 0.075, 0.05], "g_orange", 18)
    for k in range(4):
        m.tube([(-0.09 - k * 0.032, math.cos(a) * 0.075, math.sin(a) * 0.075) for a in [i / 18 * TAU for i in range(18)]], 0.009, "g_dark", 5, closed=True)
    m.finish(view=(-1.0, 0.5, -0.8))


def harpoon_spear():
    """Гарпун: ноль — середина древка, остриё в −Z на 2,95. Оперение узкое: целиком входит в ствол."""
    m = Kit("harpoon_spear", 1024, 303, S, 0.04)
    m.rod(0, 0, 0.6, -1.8, 0.1, "g_steel", 20, steps=[(0, 0.07), (0.02, 0.1), (0.36, 0.1), (0.38, 0.085), (0.66, 0.085), (0.68, 0.1), (1, 0.1)])
    for z in (-0.28, -0.34, -0.4, -0.98, -1.04):
        m.ring(0, 0, z, 0.1, 0.018, "g_brass", 20, 6)
    m.rod(0, 0, -1.42, -1.74, 0.2, "g_orange", 24, steps=[(0, 0.11), (0.15, 0.2), (0.5, 0.2), (0.7, 0.16), (1, 0.13)])
    # Клетка вокруг сердцевины: четыре дуги.
    for k in range(4):
        a = k / 4 * TAU + TAU / 8
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.13, s * 0.13, -1.6), (c * 0.27, s * 0.27, -1.78), (c * 0.3, s * 0.3, -1.95), (c * 0.25, s * 0.25, -2.12), (c * 0.1, s * 0.1, -2.26)], [0.035, 0.034, 0.032, 0.034, 0.04], "g_steel", 8)
    m.rod(0, 0, -2.16, -2.34, 0.13, "g_dark", 20, steps=[(0, 0.08), (0.2, 0.14), (0.8, 0.13), (1, 0.09)])

    def blade(turn, wide, z0, z1, mat):
        """Клинок с долом: ромб в сечении, к острию сходится."""
        rot = Matrix.Rotation(turn, 3, "Z")
        rows = [(z0, 0.05), (z0 - 0.1, wide * 0.62), (z0 - 0.02, wide), (z0 - 0.2, wide * 0.93), (z1 + 0.28, wide * 0.4), (z1, 0.004)]
        verts, faces = [], []
        for z, w in rows:
            t = 0.055 * min(1, w / wide * 1.4)
            for x, y in ((w, 0), (w * 0.35, t), (0, t * 0.62), (-w * 0.35, t), (-w, 0), (-w * 0.35, -t), (0, -t * 0.62), (w * 0.35, -t)):
                verts.append(rot @ Vector((x, y, z)))
        for i in range(len(rows) - 1):
            for k in range(8):
                j = (k + 1) % 8
                faces.append((i * 8 + k, i * 8 + j, i * 8 + 8 + j, i * 8 + 8 + k))
        faces += [tuple(range(8)), tuple(reversed(range(40, 48)))]
        tmp = bmesh.new()
        vs = [tmp.verts.new(v) for v in verts]
        for f in faces:
            tmp.faces.new([vs[i] for i in f])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        tmp.verts.index_update()
        m.add(verts, [[v.index for v in f.verts] for f in tmp.faces], mat, verts, None, False)
        tmp.free()

    blade(0, 0.27, -2.12, -2.95, "g_steel")
    blade(math.pi / 2, 0.17, -2.16, -2.86, "g_steel")
    for k in range(4):
        a = k / 4 * TAU
        keep = m.at
        m.at = keep @ Matrix.Rotation(a, 4, "Z")
        m.slab([(-0.2, 0.08), (0.5, 0.08), (0.62, 0.158), (0.1, 0.158)], -0.016, 0.016, "g_orange", 0.006)
        m.at = keep
    m.finish(view=(-1.0, 0.5, -1.0))


# --- Патроны ----------------------------------------------------------------------------------------


def case(m, mat, rim="g_brass", top=-0.2):
    """Донце: закраина, капсюль, стакан с накаткой. Радиус 0,11, длина 0,72."""
    m.lathe((0, 0, 0), [(0.05, -0.36), (0.118, -0.36), (0.12, -0.352), (0.12, -0.33), (0.1, -0.32), (0.1, -0.305), (0.112, -0.295), (0.112, top), (0.1, top + 0.008)], rim, 40)
    m.lathe((0, 0, 0), [(0.02, -0.366), (0.042, -0.366), (0.046, -0.36), (0.046, -0.35)], "g_copper", 20)
    for k in range(20):
        a = k / 20 * TAU
        m.box((math.cos(a) * 0.112, (top - 0.29) / 2, math.sin(a) * 0.112), (0.009, abs(top + 0.29) * 0.7, 0.007), mat, Matrix.Rotation(-a, 3, "Y"))


def hoop(m, y, r, thick, mat, seg=32, tube=8):
    m.tube([(math.cos(i / seg * TAU) * r, y, math.sin(i / seg * TAU) * r) for i in range(seg)], thick, mat, tube, closed=True)


def shell_plasma():
    """Плазма: белая керамика, за решёткой светится столб, на носу кольцо-ускоритель."""
    m = Kit("shell_plasma", 1024, 311, P, 0.05)
    case(m, "g_steel", "g_steel")
    m.lathe((0, 0, 0), [(0.09, -0.2), (0.11, -0.19), (0.11, -0.12), (0.096, -0.1), (0.05, -0.095)], "s_plasma", 40)
    m.lathe((0, 0, 0), [(0.05, 0.135), (0.096, 0.14), (0.11, 0.16), (0.11, 0.2), (0.1, 0.25), (0.078, 0.3), (0.05, 0.33), (0.03, 0.335)], "s_plasma", 40)
    for k in range(6):
        a = k / 6 * TAU
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.1, -0.12, s * 0.1), (c * 0.108, -0.06, s * 0.108), (c * 0.108, 0.1, s * 0.108), (c * 0.1, 0.16, s * 0.1)], 0.012, "g_steel" if k % 2 else "s_azure", 10)
    for y, mat in ((-0.105, "s_azure"), (0.02, "g_steel"), (0.145, "s_azure"), (0.262, "s_azure")):
        hoop(m, y, 0.104 if y < 0.2 else 0.1, 0.0105, mat)
    for k in range(3):
        a = k / 3 * TAU + 0.5
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.075, 0.3, s * 0.075), (c * 0.085, 0.34, s * 0.085), (c * 0.055, 0.375, s * 0.055)], [0.012, 0.011, 0.005], "g_steel", 8)
    with m.glow("Glow", rgb(120, 215, 255)):
        m.lathe((0, 0, 0), [(0.02, -0.11), (0.062, -0.1), (0.076, -0.04), (0.062, 0.02), (0.078, 0.08), (0.06, 0.14), (0.02, 0.15)], "", 28)
        m.blob((0, 0.352, 0), (0.034, 0.034, 0.034), "", 2)
        hoop(m, 0.2, 0.111, 0.006, "", 28, 6)
    m.finish(view=(0.8, 0.35, -1.2))


def shell_fire():
    """Огонь: красно-оранжевый корпус, в прорезях жар, острый нос и стабилизаторы-языки."""
    m = Kit("shell_fire", 1024, 312, P, 0.05)
    case(m, "g_brass")
    m.lathe((0, 0, 0), [(0.095, -0.2), (0.112, -0.19), (0.112, 0.12), (0.106, 0.18), (0.09, 0.25), (0.062, 0.315), (0.028, 0.36), (0.006, 0.378)], "s_fire", 48)
    for y in (-0.17, 0.1):
        hoop(m, y, 0.112, 0.012, "g_brass")
    for k in range(4):
        a = k / 4 * TAU + TAU / 8
        keep = m.at
        m.at = keep @ Matrix.Rotation(a, 4, "Y") @ Matrix.Rotation(math.pi / 2, 4, "X")
        m.at = keep @ Matrix.Rotation(a, 4, "Y")
        # Язык пламени: пластина вдоль корпуса. slab строит контур (z, y).
        m.slab([(0.1, -0.15), (0.132, -0.13), (0.136, -0.06), (0.124, 0.0), (0.134, 0.05), (0.118, 0.08), (0.1, 0.09)], -0.011, 0.011, "s_red", 0.004)
        m.at = keep
        b = k / 4 * TAU
        c, s = math.cos(b), math.sin(b)
        for y in (-0.1, -0.03, 0.04):
            m.box((c * 0.111, y, s * 0.111), (0.012, 0.05, 0.034), "g_dark", Matrix.Rotation(-b, 3, "Y"), 0.004)
    with m.glow("Glow", rgb(255, 170, 40)):
        for k in range(4):
            b = k / 4 * TAU
            c, s = math.cos(b), math.sin(b)
            for y in (-0.1, -0.03, 0.04):
                m.box((c * 0.1165, y, s * 0.1165), (0.006, 0.034, 0.018), "", Matrix.Rotation(-b, 3, "Y"))
        hoop(m, 0.19, 0.104, 0.008, "", 28, 6)
        m.blob((0, 0.366, 0), (0.018, 0.03, 0.018), "", 2)
    m.finish(view=(0.8, 0.35, -1.2))


def shell_volt():
    """Ток: синий корпус, медная обмотка, стеклянная колба и три электрода на носу."""
    m = Kit("shell_volt", 1024, 313, P, 0.05)
    case(m, "s_deep", "s_deep")
    m.lathe((0, 0, 0), [(0.09, -0.2), (0.111, -0.19), (0.111, -0.13), (0.07, -0.12)], "s_volt", 40)
    turns, pts = 9, []
    for i in range(turns * 22 + 1):
        a = i / 22 * TAU
        pts.append((math.cos(a) * 0.093, -0.105 + 0.19 * i / (turns * 22), math.sin(a) * 0.093))
    m.tube(pts, 0.0105, "g_copper", 7)
    m.lathe((0, 0, 0), [(0.07, 0.1), (0.111, 0.11), (0.111, 0.16), (0.1, 0.2), (0.06, 0.215)], "s_volt", 40)
    for y in (-0.16, 0.135):
        hoop(m, y, 0.112, 0.009, "s_deep")
        for k in range(6):
            a = k / 6 * TAU
            m.bolt((math.cos(a) * 0.112, y, math.sin(a) * 0.112), (math.cos(a), 0, math.sin(a)), 0.012, "g_steel", 6)
    for k in range(3):
        a = k / 3 * TAU
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.07, 0.19, s * 0.07), (c * 0.088, 0.27, s * 0.088), (c * 0.07, 0.335, s * 0.07), (c * 0.024, 0.365, s * 0.024)], [0.016, 0.014, 0.011, 0.005], "g_steel", 10)
        m.tube([(c * 0.086, 0.245, s * 0.086), (c * 0.087, 0.262, s * 0.087)], 0.022, "g_copper", 12)
    with m.glow("Glow", rgb(70, 150, 255)):
        m.lathe((0, 0, 0), [(0.03, -0.12), (0.066, -0.11), (0.066, 0.1), (0.03, 0.11)], "", 26)
        m.blob((0, 0.285, 0), (0.042, 0.05, 0.042), "", 3)
        for k in range(6):
            a = k / 6 * TAU + 0.3
            c, s = math.cos(a) * 0.1125, math.sin(a) * 0.1125
            m.box((c, -0.255, s), (0.006, 0.06, 0.012), "", Matrix.Rotation(-a, 3, "Y"))
    m.finish(view=(0.8, 0.35, -1.2))


def crystal(m, base, tip, r, mat, sides=6, wild=0.12):
    """Гранёный кристалл с рёбрами."""
    base, tip = Vector(base), Vector(tip)
    d = (tip - base).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    long = (tip - base).length
    verts, turn = [], m.rng.uniform(0, TAU)
    for t, k in ((0, 0.82), (0.16, 1.0), (0.68, 0.86)):
        for i in range(sides):
            a = turn + i / sides * TAU + m.rng.uniform(-wild, wild)
            q = r * k * (1 + m.rng.uniform(-wild, wild))
            verts.append(base + d * long * (t + m.rng.uniform(-0.03, 0.03) * (t > 0.5)) + (u * math.cos(a) + v * math.sin(a)) * q)
    verts.append(tip)
    faces = [tuple(reversed(range(sides)))]
    for row in range(2):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((row * sides + i, row * sides + j, (row + 1) * sides + j, (row + 1) * sides + i))
    faces += [(2 * sides + i, 2 * sides + (i + 1) % sides, 3 * sides) for i in range(sides)]
    m.add(verts, faces, mat, verts, None, False)


def shell_ice():
    """Лёд: заиндевевший стакан, из него растёт друза кристаллов, снизу сосульки."""
    m = Kit("shell_ice", 1024, 314, P, 0.03)
    case(m, "s_frost", "g_steel", -0.17)
    r = m.rng
    m.lathe((0, 0, 0), [(0.095, -0.18), (0.113, -0.17), (0.115, -0.02), (0.108, 0.02), (0.09, 0.035)], "s_frost", 40)
    for y in (-0.16, -0.01):
        hoop(m, y, 0.114, 0.011, "g_steel")
    # Наледь буграми по стакану.
    for k in range(16):
        a, y = r.uniform(0, TAU), r.uniform(-0.3, 0.02)
        s = r.uniform(0.014, 0.03)
        m.blob((math.cos(a) * 0.108, y, math.sin(a) * 0.108), (s, s * r.uniform(0.8, 1.7), s), "s_frost", 2, 0.35, 1.6)
    crystal(m, (0, 0.0, 0), (0.008, 0.372, -0.005), 0.062, "s_ice", 6)
    for k in range(7):
        a = k / 7 * TAU + r.uniform(-0.2, 0.2)
        c, s = math.cos(a), math.sin(a)
        lean, tall = r.uniform(0.05, 0.075), r.uniform(0.17, 0.29)
        crystal(m, (c * 0.055, 0.0, s * 0.055), (c * (0.045 + lean * 0.8), tall, s * (0.045 + lean * 0.8)), r.uniform(0.026, 0.04), "s_ice", 6)
    for k in range(9):
        a = r.uniform(0, TAU)
        c, s = math.cos(a) * 0.116, math.sin(a) * 0.116
        long = r.uniform(0.04, 0.1)
        m.tube([(c, -0.155, s), (c, -0.155 - long * 0.5, s), (c, -0.155 - long, s)], [0.012, 0.007, 0.001], "s_ice", 8)
    with m.glow("Glow", rgb(190, 238, 255)):
        hoop(m, 0.03, 0.082, 0.012, "", 26, 6)
        hoop(m, -0.085, 0.1145, 0.006, "", 26, 6)
    m.finish(view=(0.8, 0.35, -1.2))


def shell_tracker():
    """Маяк: бронеплиты на винтах, антенны, на кончике красный огонёк. Когти — отдельная модель."""
    m = Kit("shell_tracker", 1024, 315, P, 0.05)
    case(m, "g_dark", "g_graphite")
    m.lathe((0, 0, 0), [(0.08, -0.2), (0.096, -0.19), (0.096, 0.14), (0.09, 0.18), (0.075, 0.22), (0.04, 0.23)], "g_dark", 36)
    for k in range(6):
        a = k / 6 * TAU
        keep = m.at
        m.at = keep @ Matrix.Rotation(-a, 4, "Y")
        m.box((0.101, -0.06, 0), (0.02, 0.2, 0.086), "s_tech" if k % 3 else "s_warn", chamfer=0.007)
        m.box((0.099, 0.095, 0), (0.018, 0.07, 0.078), "g_graphite", chamfer=0.006)
        for y in (-0.14, 0.02):
            for z in (-0.03, 0.03):
                m.bolt((0.111, y, z), (1, 0, 0), 0.006, "g_steel", 6)
        for q in range(3):
            m.box((0.112, -0.085 + q * 0.026, 0), (0.005, 0.011, 0.046), "g_dark", chamfer=0.002)
        m.box((0.108, 0.095, 0), (0.008, 0.03, 0.04), "g_steel", chamfer=0.003)
        m.at = keep
    for y in (-0.175, 0.055, 0.14):
        hoop(m, y, 0.099, 0.009, "g_steel")
    # Втулка, в которой ходят когти, и шток с огоньком.
    m.lathe((0, 0, 0), [(0.05, 0.2), (0.066, 0.215), (0.066, 0.25), (0.05, 0.262), (0.024, 0.266), (0.024, 0.3), (0.032, 0.306), (0.032, 0.316), (0.012, 0.318)], "g_steel", 28)
    for k in range(2):
        a = k * math.pi + 0.5
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.112, 0.1, s * 0.112), (c * 0.118, 0.24, s * 0.118), (c * 0.118, 0.33, s * 0.118)], [0.007, 0.005, 0.003], "g_steel", 7)
        m.blob((c * 0.118, 0.335, s * 0.118), (0.009, 0.009, 0.009), "s_warn", 2)
    with m.glow("Lamp", rgb(255, 40, 30)):
        m.blob((0, 0.335, 0), (0.03, 0.032, 0.03), "", 3)
    with m.glow("Glow", rgb(255, 60, 40)):
        hoop(m, 0.17, 0.0945, 0.0055, "", 26, 6)
    m.finish(view=(0.8, 0.35, -1.2))


def tracker_claw():
    """Коготь маяка: ноль — шарнир, вытянут вверх, зубцы внутрь (−X)."""
    m = Kit("tracker_claw", 512, 316, P, 0.03)
    m.tube([(0, 0, -0.018), (0, 0, 0.018)], 0.018, "g_brass", 14)
    m.slab([(-0.013, -0.01), (0.013, -0.01), (0.012, 0.07), (-0.012, 0.07)], -0.011, 0.011, "s_tech", 0.004)
    # Рычаг и загнутый клык: контур в плоскости (x, y), поэтому поворачиваем slab.
    keep = m.at
    m.at = keep @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    fang = [(0.012, 0.055), (0.02, 0.1), (0.012, 0.15), (-0.016, 0.19), (-0.06, 0.215), (-0.03, 0.175), (-0.016, 0.145), (-0.028, 0.14), (-0.012, 0.125), (-0.024, 0.115), (-0.01, 0.1), (-0.012, 0.06)]
    m.slab([(-x, y) for x, y in fang], -0.0085, 0.0085, "g_steel", 0.003)
    m.at = keep
    m.tube([(0.014, 0.02, 0), (0.022, 0.06, 0), (0.016, 0.1, 0)], [0.006, 0.007, 0.005], "g_copper", 8)
    m.finish(view=(0.8, 0.35, -1.2))


# --- Лёд на ружье -----------------------------------------------------------------------------------


def shape_of(build, name):
    """Собирает форму без запекания: вершины и грани в осях Roblox, уже увеличенные."""
    m = Kit(name, 64, 1, S)
    build(m)
    m.bm.verts.index_update()
    return [BACK @ v.co for v in m.bm.verts], [[v.index for v in f.verts] for f in m.bm.faces]


def gun_ice():
    """Корка на ружье: 16 кусков, нарастают от лотка в обе стороны. Дуло и прицел остаются открыты."""
    verts, faces = shape_of(gun_shape, "tmp")
    m = Shards("gun_ice", 2048, 317, 1.0, 0.03)
    r = m.rng
    cones = []
    for k in range(34):
        z = r.uniform(-2.6, 1.45)
        x = r.uniform(-0.18, 0.18)
        y = -0.02 if z < -1.6 else -0.2 if z < -0.9 else -0.06 if z < 0.5 else -0.05
        long = r.uniform(0.14, 0.42)
        cones.append(((x * S, y * S, z * S), ((x + r.uniform(-0.02, 0.02)) * S, (y - long) * S, z * S), r.uniform(0.035, 0.07) * S))
    for k in range(18):  # кристаллы вверх и в стороны
        z = r.uniform(-2.3, 1.3)
        a = r.uniform(-0.2, math.pi + 0.2)
        base = Vector((math.cos(a) * 0.17, 0.32 + math.sin(a) * 0.17, z))
        tip = base + Vector((math.cos(a), math.sin(a), r.uniform(-0.7, 0.7))).normalized() * r.uniform(0.12, 0.26)
        cones.append((base * S, tip * S, r.uniform(0.03, 0.055) * S))

    def keep(p):
        p = p / S
        if p.z < -2.84 or p.z > 1.6:
            return False
        if -1.1 < p.z < -0.42 and p.y > 0.3 and abs(p.x) < 0.14:
            return False  # лоток
        if p.y > 0.62 and abs(p.x) < 0.24 and (p.z < -0.6 or p.z > 0.2):
            return False  # стёкла прицела
        if p.x < -0.27 and -0.8 < p.z < 0.65 and -0.3 < p.y < 0.27:
            return False  # патронташ
        # Рваная кромка: местами голый металл.
        return noise.noise(p * 3.1 + Vector((3, 7, 1))) > -0.5

    seeds = []
    for i in range(16):
        z = -2.75 + 4.3 * (i + 0.5) / 16
        seeds.append(((0.18 if i % 2 else -0.18) * S, (0.2 + r.uniform(-0.3, 0.3)) * S, (z + r.uniform(-0.05, 0.05)) * S))
    m.crust(verts, faces, seeds, "gun_ice", 0.2, 0.1, 0.14, 0.12, 7500, keep, 0.45, cones, 3)
    m.finish(view=(-1.0, 0.45, -0.75))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
