"""Подробные 3D-значки интерфейса: два атласа 1024×1024, по 4×4 клетки 256.

blender --background --factory-startup --python-exit-code 1 --python art/ui/icons3d.py -- rod fish
blender --background --factory-startup --python-exit-code 1 --python art/ui/icons3d.py -- atlas

С именами — рисует эти значки в папку клеток (переменная CELLS, по умолчанию временная).
С atlas — собирает из клеток icons3d_a.png, icons3d_b.png, icons3d.json (имя -> атлас и место)
и icons3d_small.png: все значки по 48 точек на цветных плашках, проверка читаемости.

Каждый значок — отдельная сцена. Рендеров два: цвет и номера деталей с глубиной. По номерам
рисуются тонкие линии между деталями, по силуэту — светлый кант и толстый тёмный контур.
Камера смотрит вдоль +Y, вверх — Z, фигура примерно в кубе ±1,6. Рыба смотрит влево.
"""

import colorsys
import json
import math
import os
import random
import sys
import tempfile

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import CELL, pixels, save, shrink  # noqa: E402

CELLS = os.environ.get("CELLS") or os.path.join(tempfile.gettempdir(), "icons3d")
UP = 3  # рендер втрое больше клетки
BIG = CELL * UP
INK = np.array([12, 16, 38], np.float32) / 255
RIM, EDGE, MARGIN = 2.4, 8.5, 8  # кант, контур и пустое поле клетки, в точках клетки
LINE = 1.5  # толщина линий между деталями
TAU = math.tau

ATLAS = {
    "a": ["rod", "fish", "book", "scroll", "anchor", "dumbbell", "backpack", "bolt",
          "upgrade", "heart", "crown", "trophy", "lock", "bag", "coin", "hand"],
    "b": ["gem", "clover", "flame", "egg", "star", "check", "pin", "alert",
          "timer", "swap", "gift", "power"],
}

# --- Материалы ---------------------------------------------------------------------------


def srgb(h):
    return tuple(int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c[:3]) + (1,)


def shade(h, k):
    """Тень (k < 0) уходит в насыщенный и чуть синеватый тон, свет (k > 0) — к белому."""
    r, g, b = srgb(h)
    if k >= 0:
        return tuple(x + (1 - x) * k for x in (r, g, b))
    hue, s, v = colorsys.rgb_to_hsv(r, g, b)
    # Жёлтый в тени становится рыжим, а не зелёным.
    hue = hue - 0.035 * -k * 2 if 0.05 < hue < 0.2 else hue
    return colorsys.hsv_to_rgb(hue % 1, min(1, s * (1 - k * 0.5)), v * (1 + k))


def mat(color, rough=0.3, metal=0.0, glow=0.0, lo=None, hi=None, coat=0.7, cavity=0.75, edge=0.45, span=(-1.5, 1.5), pattern=None):
    """Крашеная поверхность: светлее кверху, тёмные щели, светлые кромки.
    lo, hi — свои цвета низа и верха; pattern(дерево, цвет) -> цвет рисует узор."""
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]

    def node(kind, **inputs):
        n = t.nodes.new("ShaderNode" + kind)
        for key, value in inputs.items():
            n.inputs[key].default_value = value
        return n

    geo, sep = node("NewGeometry"), node("SeparateXYZ")
    t.links.new(geo.outputs["Position"], sep.inputs[0])
    rng = node("MapRange", **{"From Min": span[0], "From Max": span[1]})
    t.links.new(sep.outputs["Z"], rng.inputs["Value"])
    ramp = node("ValToRGB")
    e = ramp.color_ramp.elements
    e[0].color = lin(srgb(lo) if lo else shade(color, -0.3))
    e[1].color = lin(srgb(hi) if hi else shade(color, 0.16))
    mid = e.new(0.5)
    mid.color = lin(srgb(color))
    t.links.new(rng.outputs[0], ramp.inputs[0])
    out = ramp.outputs[0]
    if pattern:
        out = pattern(t, node, out)

    def mix(fac, a, col, mode="MIX"):
        n = t.nodes.new("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", mode
        t.links.new(fac, n.inputs[0])
        t.links.new(a, n.inputs[6])
        n.inputs[7].default_value = col
        return n.outputs[2]

    def ao(dist, inside, lo_, hi_, k):
        n = node("AmbientOcclusion", Distance=dist)
        n.inside, n.samples = inside, 8
        r = node("MapRange", **{"From Min": lo_, "From Max": hi_, "To Min": k, "To Max": 0.0})
        t.links.new(n.outputs["AO"], r.inputs["Value"])
        return r.outputs[0]

    if cavity:
        out = mix(ao(0.4, False, 0.25, 0.9, cavity), out, lin(shade(color, -0.68)))
    if edge:
        out = mix(ao(0.07, True, 0.35, 0.8, edge), out, lin(shade(color, 0.72)))
    t.links.new(out, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.08
    if glow:
        t.links.new(out, b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = glow
    return m


def noise(color, scale=3.0, k=0.6, stretch=(1, 1, 1), lo=0.45, hi=0.62):
    """Пятна или волокна другого цвета."""

    def paint(t, node, base):
        co = node("TexCoord")
        mp = node("Mapping", Scale=stretch)
        t.links.new(co.outputs["Object"], mp.inputs[0])
        n = node("TexNoise", Scale=scale, Detail=3.0)
        t.links.new(mp.outputs[0], n.inputs["Vector"])
        r = node("MapRange", **{"From Min": lo, "From Max": hi, "To Min": 0.0, "To Max": k})
        t.links.new(n.outputs[0], r.inputs["Value"])
        x = t.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        t.links.new(r.outputs[0], x.inputs[0])
        t.links.new(base, x.inputs[6])
        x.inputs[7].default_value = lin(srgb(color))
        return x.outputs[2]

    return paint


def facets(colors):
    """Каждой грани свой цвет: атрибут f от 0 до 1 выбирает из списка."""

    def paint(t, node, base):
        a = node("Attribute")
        a.attribute_name = "f"
        r = node("ValToRGB")
        r.color_ramp.interpolation = "CONSTANT"
        e = r.color_ramp.elements
        e[0].color = lin(srgb(colors[0]))
        e.remove(e[1])
        for i, c in enumerate(colors[1:], 1):
            e.new(i / len(colors)).color = lin(srgb(c))
        t.links.new(a.outputs["Fac"], r.inputs[0])
        return r.outputs[0]

    return paint


def gold(k=0.0):
    return mat("FFC21A", 0.2, 0.18, lo="E8780A", hi="FFE45C", edge=0.7)


def gold2():
    return mat("FFDF6B", 0.22, 0.15, lo="FFB01F", hi="FFF3A8", edge=0.7)


def chrome():
    return mat("D3E0F2", 0.14, 0.6, lo="7E93BC", hi="F6FBFF", edge=0.6)


def steel():
    return mat("8FA3C4", 0.22, 0.55, lo="4B5F8C", hi="C3D3EA", edge=0.6)


def white():
    return mat("FFFFFF", 0.25, lo="C9D8F2", hi="FFFFFF", cavity=0.45)


def dark():
    return mat("2B2F55", 0.2, lo="15183A", hi="4A5088")


def wood(c="A8643A"):
    return mat(c, 0.45, pattern=noise("6B3A20", 2.2, 0.7, (1, 6, 6)), coat=0.35)


# --- Детали ------------------------------------------------------------------------------


class G:
    id = 0
    hold = False


class one:
    """Детали внутри блока считаются одной: линий между ними нет."""

    def __enter__(self):
        G.id += 1
        G.hold = True

    def __exit__(self, *_):
        G.hold = False


def tag(o):
    if not G.hold:
        G.id += 1
    o.pass_index = G.id
    return o


def mesh(m, verts, faces, bevel=0.0, seg=3, sub=0, angle=40, smooth=True):
    me = bpy.data.meshes.new("m")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("m", me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(m)
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        if not sub:
            me.set_sharp_from_angle(angle=math.radians(angle))
    if bevel:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = bevel, seg, "ANGLE", math.radians(35)
        b.harden_normals = True
    if sub:
        s = o.modifiers.new("s", "SUBSURF")
        s.levels = s.render_levels = sub
    return tag(o)


def put(o, at=(0, 0, 0), rot=(0, 0, 0), s=(1, 1, 1)):
    o.location, o.rotation_euler, o.scale = at, rot, s
    return o


def ball(m, at=(0, 0, 0), s=1.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=20)
    o = bpy.context.object
    o.data.materials.append(m)
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    return tag(put(o, at, rot, (s, s, s) if isinstance(s, (int, float)) else s))


def box(m, at=(0, 0, 0), s=(1, 1, 1), rot=(0, 0, 0), bevel=0.12, taper=1.0, seg=4):
    """s — половины сторон, taper — во сколько раз верх уже низа."""
    v = [(x * s[0] * (taper if z > 0 else 1), y * s[1] * (taper if z > 0 else 1), z * s[2]) for z in (-1, 1) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return put(mesh(m, v, f, bevel, seg), at, rot)


def turn(m, a, b, prof, n=48, bevel=0.0, squash=1.0, cut=None):
    """Точёная деталь от точки a к b: prof — [(доля пути, радиус)]. cut(угол, доля) — множитель радиуса."""
    a, b = Vector(a), Vector(b)
    d = b - a
    q = d.to_track_quat("Z", "Y").to_matrix()
    L = d.length
    verts, faces = [], []
    for t, r in prof:
        for k in range(n):
            w = k / n * TAU
            rr = r * (cut(w, t) if cut else 1)
            verts.append(a + q @ Vector((math.cos(w) * rr, math.sin(w) * rr * squash, t * L)))
    for i in range(len(prof) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    faces += [tuple(range(n)), tuple((len(prof) - 1) * n + k for k in range(n))]
    return mesh(m, verts, faces, bevel)


def cyl(m, a, b, r, r2=None, bevel=0.05, n=48):
    r2 = r if r2 is None else r2
    return turn(m, a, b, [(0, r), (1, r2)], n, bevel)


def torus(m, at=(0, 0, 0), R=1.0, r=0.2, rot=(0, 0, 0), s=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=64, minor_segments=16)
    o = bpy.context.object
    o.data.materials.append(m)
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    return tag(put(o, at, rot, s))


def tube(m, pts, r, closed=False, taper=None):
    c = bpy.data.curves.new("c", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps = "3D", r, 6, True
    s = c.splines.new("BEZIER")
    s.bezier_points.add(len(pts) - 1)
    for i, (p, q) in enumerate(zip(s.bezier_points, pts)):
        p.co = q
        p.handle_left_type = p.handle_right_type = "AUTO"
        p.radius = taper[i] if taper else 1
    s.use_cyclic_u = closed
    o = bpy.data.objects.new("c", c)
    bpy.context.scene.collection.objects.link(o)
    c.materials.append(m)
    return tag(o)


def rope(pts, r=0.09, m=None, twist=5.0, strands=3):
    """Канат из прядей вдоль ломаной."""
    m = m or mat("E8BE7C", 0.7, lo="B5793A", hi="FFE3AE", coat=0.1)
    pts = [Vector(p) for p in pts]
    length = [0.0]
    for a, b in zip(pts, pts[1:]):
        length.append(length[-1] + (b - a).length)
    ref = None
    lines = [[] for _ in range(strands)]
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = ref or d.cross(Vector((0.3, 0.9, 0.2))).normalized()
        ref = (ref - d * ref.dot(d)).normalized()
        side = d.cross(ref)
        for k in range(strands):
            w = k / strands * TAU + length[i] * twist
            lines[k].append(p + (ref * math.cos(w) + side * math.sin(w)) * r * 0.55)
    with one():
        for line in lines:
            tube(m, line, r * 0.62)


def smooth_path(pts, n=60):
    """Гладкая линия через точки (Катмулл — Ром)."""
    pts = [Vector(p) for p in pts]
    out = []
    for i in range(n + 1):
        f = i / n * (len(pts) - 1)
        k = min(int(f), len(pts) - 2)
        f -= k
        p0, p1, p2, p3 = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
        out.append(0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f**3))
    return out


FRONT = (math.pi / 2, 0, 0)


def slab(m, pts, depth=0.4, bevel=0.08, at=(0, 0, 0), rot=FRONT, inset=0.0, s=1.0):
    """Плоская фигура по контуру (x, z), толщиной depth; inset — отступ внутрь от контура."""
    c = bpy.data.curves.new("s", "CURVE")
    c.dimensions, c.fill_mode = "2D", "BOTH"
    c.extrude, c.bevel_depth, c.bevel_resolution, c.offset = depth / 2, bevel, 5, -inset - bevel
    p = c.splines.new("POLY")
    p.points.add(len(pts) - 1)
    for q, w in zip(p.points, pts):
        q.co = (w[0], w[1], 0, 1)
    p.use_cyclic_u = True
    o = bpy.data.objects.new("s", c)
    bpy.context.scene.collection.objects.link(o)
    c.materials.append(m)
    return tag(put(o, at, rot, (s, s, 1)))


def puff(m, pts, depth=0.5, at=(0, 0, 0), rot=(0, 0, 0), center=(0, 0), power=0.5, rings=12, back=True, s=1.0):
    """Подушка по контуру: power 0.5 — круглая, 1 — гранёная с рёбрами к середине."""
    n = len(pts)
    cx, cy = center
    verts, faces = [], []
    sides = (-1, 1) if back else (-1,)
    base = 0
    for sg in sides:
        for i in range(rings):
            k = 1 - i / rings
            y = sg * depth * (1 - k * k) ** power if power < 1 else sg * depth * (1 - k)
            for x, z in pts:
                verts.append(((cx + (x - cx) * k) * s, y * s, (cy + (z - cy) * k) * s))
        verts.append((cx * s, sg * depth * s, cy * s))
        tip = base + rings * n
        for i in range(rings - 1):
            for j in range(n):
                q = (j + 1) % n
                faces.append((base + i * n + j, base + i * n + q, base + (i + 1) * n + q, base + (i + 1) * n + j))
        faces += [(base + (rings - 1) * n + j, base + (rings - 1) * n + (j + 1) % n, tip) for j in range(n)]
        base = tip + 1
    o = mesh(m, verts, faces, angle=30 if power >= 1 else 60)
    if back:
        w = o.modifiers.new("w", "WELD")
        w.merge_threshold = 0.001
    return put(o, at, rot)


def fuse(m, blobs=(), tubes=(), voxel=0.05, soften=6):
    """Сплавляет шары и конусные трубки в одну мягкую форму: рука, перчатка."""
    bm = bmesh.new()

    def orb(c, s):
        made = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1)["verts"]
        for v in made:
            v.co = Vector(c) + Vector([v.co[i] * s[i] for i in range(3)])

    for c, s in blobs:
        orb(c, s)
    for path in tubes:
        for (a, ra), (b, rb) in zip(path, path[1:]):
            a, b = Vector(a), Vector(b)
            steps = max(1, int((b - a).length / (min(ra, rb) * 0.3)))
            for k in range(steps + 1):
                t = k / steps
                orb(a.lerp(b, t), (ra + (rb - ra) * t,) * 3)
    me = bpy.data.meshes.new("f")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("f", me)
    bpy.context.scene.collection.objects.link(o)
    r = o.modifiers.new("r", "REMESH")
    r.mode, r.voxel_size, r.use_smooth_shade = "VOXEL", voxel, True
    k = o.modifiers.new("k", "SMOOTH")
    k.factor, k.iterations = 0.5, soften
    me.materials.append(m)
    return tag(o)


# --- Контуры -----------------------------------------------------------------------------


def star(R=1.0, r=0.45, n=5, turn_=math.pi / 2):
    return [((R if i % 2 == 0 else r) * math.cos(turn_ + i * math.pi / n), (R if i % 2 == 0 else r) * math.sin(turn_ + i * math.pi / n)) for i in range(2 * n)]


def dense(pts, k=6):
    out = []
    for a, b in zip(pts, pts[1:] + pts[:1]):
        out += [(a[0] + (b[0] - a[0]) * i / k, a[1] + (b[1] - a[1]) * i / k) for i in range(k)]
    return out


def soft(pts, times=2):
    """Скругляет углы многоугольника (Чайкин)."""
    for _ in range(times):
        out = []
        for a, b in zip(pts, pts[1:] + pts[:1]):
            out.append((a[0] * 0.78 + b[0] * 0.22, a[1] * 0.78 + b[1] * 0.22))
            out.append((a[0] * 0.22 + b[0] * 0.78, a[1] * 0.22 + b[1] * 0.78))
        pts = out
    return pts


def circle(r, n=48, at=(0, 0)):
    return [(at[0] + math.cos(i / n * TAU) * r, at[1] + math.sin(i / n * TAU) * r) for i in range(n)]


def heart(k=1.0, n=64):
    """Сердце с равным шагом точек и чуть скруглёнными концами: на острых краях кант даёт шипы."""
    t = np.linspace(0, TAU, 2000)
    x = np.sin(t) ** 3
    y = (13 * np.cos(t) - 5 * np.cos(2 * t) - 2 * np.cos(3 * t) - np.cos(4 * t)) / 16
    way = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(y)))]
    at = np.linspace(0, way[-1], n, endpoint=False)
    p = np.c_[np.interp(at, way, x), np.interp(at, way, y)]
    for _ in range(max(1, n // 40)):
        p = (np.roll(p, 1, 0) + 2 * p + np.roll(p, -1, 0)) / 4
    return [(k * u, k * v) for u, v in p]


def fishmark(k=1.0):
    """Силуэт рыбки носом влево, длина около 2k."""
    body = [(-0.95, 0.0), (-0.8, 0.24), (-0.5, 0.42), (-0.12, 0.48), (0.25, 0.36), (0.52, 0.14)]
    tail = [(0.95, 0.48), (0.82, 0.0)]
    pts = body + tail
    pts += [(x, -y) for x, y in reversed(body + tail[:1]) if y > 0]
    return [(x * k, y * k) for x, y in pts]


def spark(m, at, k=0.3):
    """Четырёхлучевой блик."""
    pts = []
    for i in range(32):
        a = i / 32 * TAU
        r = k * (0.16 + 0.84 * abs(math.cos(2 * a)) ** 5)
        pts.append((r * math.cos(a), r * math.sin(a)))
    return puff(m, pts, 0.35 * k, at)


def fan(m, rays, root, thick=0.05, ridge=0.045, cut=0.12, mray=None, steps=7, bow=0.0):
    """Плавник: rays — [(начало, конец)], между ними перепонка с выемками, сверху лучи."""
    verts, faces = [], []
    cols = []
    lines = []
    for i, (a, b) in enumerate(rays):
        cols.append((Vector(a), Vector(b)))
        if i < len(rays) - 1:
            a2, b2 = rays[i + 1]
            ma, mb = (Vector(a) + Vector(a2)) / 2, (Vector(b) + Vector(b2)) / 2
            cols.append((ma, ma + (mb - ma) * (1 - cut)))
    for a, b in cols:
        for k in range(steps + 1):
            t = k / steps
            verts.append(a.lerp(b, t) + Vector((0, -bow * math.sin(t * math.pi), 0)))
    n = steps + 1
    for i in range(len(cols) - 1):
        for k in range(steps):
            faces.append((i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1))
    with one():
        o = mesh(m, verts, faces, sub=1)
        sl = o.modifiers.new("t", "SOLIDIFY")
        sl.thickness, sl.offset = thick, 0
        for i in range(0, len(cols), 2):
            line = [verts[i * n + k] + Vector((0, -thick * 0.5, 0)) for k in range(steps + 1)]
            tube(mray or m, line, ridge, taper=[1.15 - 0.75 * k / steps for k in range(steps + 1)])
    del lines
    return o


def tilt(rx=0.0, ry=0.0, rz=0.0):
    """Наклон всей фигуры, градусы."""
    e = bpy.data.objects.new("e", None)
    bpy.context.scene.collection.objects.link(e)
    for o in list(bpy.context.scene.objects):
        if o.type in ("MESH", "CURVE") and o.parent is None:
            o.parent = e
    e.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))


def ramped(stops, rough=0.25, span=(-1.0, 1.0), **kw):
    """Окраска по высоте из многих цветов: [(доля, цвет)]."""

    def paint(t, node, base):
        sep, geo = node("SeparateXYZ"), node("NewGeometry")
        t.links.new(geo.outputs["Position"], sep.inputs[0])
        r = node("MapRange", **{"From Min": span[0], "From Max": span[1]})
        t.links.new(sep.outputs["Z"], r.inputs["Value"])
        ramp = node("ValToRGB")
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = stops[0][0], lin(srgb(stops[0][1]))
        e[1].position, e[1].color = stops[-1][0], lin(srgb(stops[-1][1]))
        for p, c in stops[1:-1]:
            e.new(p).color = lin(srgb(c))
        t.links.new(r.outputs[0], ramp.inputs[0])
        return ramp.outputs[0]

    return mat(stops[len(stops) // 2][1], rough, pattern=paint, **kw)


def eye(at, r, look=(-0.18, 0.02), color="3FA9FF", face=(-0.25, -1, 0.05)):
    """Большой глаз: белок, радужка, зрачок и два блика."""
    f = Vector(face).normalized()
    q = f.to_track_quat("-Y", "Z")
    e = q.to_euler()
    at = Vector(at)

    def on(x, z, y):
        return at + q @ Vector((x * r, -y * r, z * r))

    ball(mat("FFFFFF", 0.12, lo="D5E2F7", cavity=0.3, edge=0), at, (r, r * 0.55, r), e)
    ball(mat(color, 0.1, lo=None, cavity=0.2, edge=0), on(look[0], look[1], 0.36), (r * 0.66, r * 0.3, r * 0.7), e)
    ball(mat("0B0F2A", 0.08, cavity=0, edge=0), on(look[0] * 1.15, look[1], 0.5), (r * 0.44, r * 0.22, r * 0.5), e)
    w = mat("FFFFFF", 0.1, glow=1.0, cavity=0, edge=0)
    with one():
        ball(w, on(look[0] - 0.2, look[1] + 0.26, 0.68), (r * 0.19, r * 0.08, r * 0.21), e)
        ball(w, on(look[0] + 0.2, look[1] - 0.24, 0.68), (r * 0.1, r * 0.05, r * 0.11), e)


# --- Значки ------------------------------------------------------------------------------


def rod():
    d = Vector((0.66, 0, 0.75)).normalized()
    a = Vector((-1.45, 0, -1.5))
    cork = mat("E9B06B", 0.65, lo="B87334", hi="FFD59A", pattern=noise("9C5B28", 7, 0.7, lo=0.5, hi=0.6), coat=0.15)
    cane = mat("FFC23E", 0.28, lo="E07A14", hi="FFE680")
    g, c, red = gold(), chrome(), mat("FF3A3A", 0.2, lo="C3123C")
    p = lambda t: a + d * t  # noqa: E731
    turn(g, p(-0.12), p(0.06), [(0, 0.2), (0.3, 0.3), (0.8, 0.3), (1, 0.26)])
    prof = []
    for i in range(4):  # пробковая ручка кольцами
        prof += [(i / 4, 0.235), (i / 4 + 0.05, 0.3), (i / 4 + 0.2, 0.3), (i / 4 + 0.245, 0.235)]
    turn(cork, p(0.04), p(0.98), prof)
    turn(dark(), p(0.96), p(1.5), [(0, 0.2), (0.1, 0.24), (0.9, 0.24), (1, 0.2)])
    for t in (1.0, 1.42):
        turn(g, p(t - 0.07), p(t + 0.07), [(0, 0.27), (0.2, 0.31), (0.8, 0.31), (1, 0.27)])
    # Бланк из бамбука: узлы толще, к концу он тоньше и гнётся.
    blank = smooth_path([p(1.45), p(2.3), p(3.1) + Vector((0.02, 0, -0.02)), p(3.7) + Vector((0.14, 0, -0.16)), p(4.1) + Vector((0.36, 0, -0.42))], 72)
    radii = []
    for i in range(len(blank)):
        t = i / (len(blank) - 1)
        k = abs(((t * 5.0 + 0.5) % 1) - 0.5) * 2
        radii.append((0.235 - 0.12 * t) * (1 + 0.3 * max(0, 1 - k * 7)))
    tube(cane, blank, 1.0, taper=radii)
    for i in (15, 34, 52):  # красная обмотка и кольца под леску
        q, dd = blank[i], (blank[i + 1] - blank[i - 1]).normalized()
        r = radii[i]
        turn(red, q - dd * 0.11, q + dd * 0.11, [(0, r * 1.05), (0.15, r * 1.4), (0.5, r * 1.3), (0.85, r * 1.4), (1, r * 1.05)])
        side = Vector((dd.z, 0, -dd.x))
        torus(c, q + side * (r + 0.13) + Vector((0, -0.05, 0)), 0.115, 0.042, dd.to_track_quat("Z", "Y").to_euler())
    # Катушка: хромированный корпус, шпуля с голубой леской, ручка.
    o = p(1.22) + Vector((0.42, -0.28, -0.36))
    y = Vector((0, 1, 0))
    tube(steel(), [p(1.22), o + y * 0.1], 0.1)
    turn(c, o + y * 0.22, o + y * 0.1, [(0, 0.4), (0.1, 0.5), (1, 0.5)])
    turn(mat("35B6FF", 0.3, lo="1572E0"), o + y * 0.12, o - y * 0.12, [(0, 0.4), (0.5, 0.44), (1, 0.4)])
    turn(c, o - y * 0.08, o - y * 0.24, [(0, 0.5), (0.3, 0.56), (0.7, 0.56), (0.85, 0.46), (1, 0.42)])
    turn(red, o - y * 0.2, o - y * 0.3, [(0, 0.36), (0.6, 0.36), (1, 0.3)])
    for k in range(5):
        w = k / 5 * TAU + 0.3
        ball(dark(), o + Vector((math.cos(w) * 0.23, -0.3, math.sin(w) * 0.23)), (0.06, 0.03, 0.06))
    h = o + Vector((0.42, -0.42, -0.28))
    with one():
        tube(g, [o - y * 0.38, o + (h - o) * 0.5 - y * 0.2, h], 0.075)
        turn(g, o - y * 0.26, o - y * 0.44, [(0, 0.14), (0.7, 0.14), (1, 0.08)])
    ball(mat("FFF3DC", 0.2, lo="E2B98A"), h - y * 0.1, (0.17, 0.15, 0.17))
    # Леска, поплавок, крючок.
    tip = blank[-1]
    x = tip.x
    tube(mat("FFFFFF", 0.3, glow=0.3, cavity=0), [tip, (x + 0.02, 0, tip.z - 0.45), (x, 0, 0.12)], 0.032)
    z = -0.42
    turn(g, (x, 0, z + 0.74), (x, 0, z + 0.36), [(0, 0.05), (0.3, 0.075), (1, 0.09)])
    n = 14
    top, low = [], []
    for i in range(n + 1):
        w = i / n * math.pi / 2
        top.append((i / n, 0.44))
        low.append((i / n, 0.44))
        top[-1] = (math.sin(w), max(0.02, 0.44 * math.cos(w)))
        low[-1] = (math.sin(w), max(0.02, 0.44 * math.cos(w)))
    turn(mat("FF2F36", 0.1, lo="D0103C", hi="FF6A55"), (x, 0, z), (x, 0, z + 0.46), top)
    turn(white(), (x, 0, z), (x, 0, z - 0.46), low)
    turn(dark(), (x, 0, z - 0.05), (x, 0, z + 0.05), [(0, 0.44), (0.2, 0.465), (0.8, 0.465), (1, 0.44)])
    hz = z - 0.46
    tube(c, [(x, 0, hz + 0.05), (x, 0, hz - 0.3), (x - 0.06, 0, hz - 0.52), (x - 0.24, 0, hz - 0.6), (x - 0.42, 0, hz - 0.48), (x - 0.44, 0, hz - 0.28)], 0.055, taper=[1, 1, 1, 1, 0.9, 0.25])


BODY = [(-1.5, 0.05), (-1.42, 0.3), (-1.2, 0.58), (-0.8, 0.86), (-0.3, 0.98), (0.2, 0.86), (0.62, 0.6), (0.92, 0.36), (1.12, 0.26), (1.2, 0.24)]


def fishbody(m, prof=BODY, flat=0.62, n=40):
    line = smooth_path([(x, 0, h) for x, h in prof], 44)
    verts, faces = [], []
    for p in line:
        for k in range(n):
            w = k / n * TAU
            verts.append((p.x, math.cos(w) * p.z * flat, math.sin(w) * p.z * (1.0 if math.sin(w) > 0 else 0.92)))
    for i in range(len(line) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    faces += [tuple(range(n)), tuple((len(line) - 1) * n + k for k in range(n))]
    mesh(m, verts, faces, angle=70)

    def at(x, w):
        """Точка и нормаль на боку: w — угол вверх от середины."""

        def h(v):
            return min(line, key=lambda q: abs(q.x - v)).z

        r = h(x)
        slope = (h(x + 0.06) - h(x - 0.06)) / 0.12
        p = Vector((x, -math.cos(w) * r * flat, math.sin(w) * r))
        nn = Vector((-slope, -math.cos(w) / flat, math.sin(w))).normalized()
        return p, nn

    return at


def fish():
    skin = [(0.0, "FFF0C2"), (0.22, "FFD45A"), (0.42, "FF9A1F"), (0.68, "FF6A14"), (1.0, "E8351E")]
    at = fishbody(ramped(skin, 0.16, (-0.95, 1.0), edge=0.1))
    sc = ramped([(0.0, "FFE9A0"), (0.25, "FFC63C"), (0.45, "FF8A1C"), (0.7, "FF5C16"), (1.0, "D92C22")], 0.14, (-0.95, 1.0), edge=0.75, cavity=0.95)
    G.id += 1
    G.hold = True
    for i in range(6):  # чешуя рядами, каждая лежит на следующей
        x = 0.86 - i * 0.215
        for j in range(-3, 5):
            w = (j + (0.5 if i % 2 else 0)) * 0.36
            if abs(w) > 1.45:
                continue
            p, nn = at(x, w)
            size = 0.2 * min(1, 0.42 + abs(p.z) * 0.1 + (0.95 - x) * 0.62)
            nn = (nn + Vector((0.42, 0, 0))).normalized()
            ball(sc, p + nn * 0.01, (size, size, size * 0.3), nn.to_track_quat("Z", "X").to_euler())
    G.hold = False
    fin = mat("FFC21F", 0.25, lo="FF7A18", hi="FFE96A", cavity=0.5)
    ray = mat("FF8A1A", 0.25, lo="E85A14", hi="FFB52E", cavity=0.2)
    tail = []
    for k in range(9):
        w = -1.02 + k * 0.255
        L = 0.72 + 0.42 * abs(math.sin(w * 1.25))
        tail.append(((1.08, 0, 0.03 * (k - 4)), (1.1 + math.cos(w) * L, 0, math.sin(w) * L * 1.12)))
    fan(fin, tail, None, 0.1, 0.05, mray=ray)
    fan(fin, [((-0.72 + 0.2 * k, 0, 0.82 - 0.016 * (k - 2) ** 2 * 2), (-0.5 + 0.28 * k, 0, 1.5 - 0.075 * (k - 1.4) ** 2)) for k in range(6)], None, 0.1, 0.05, mray=ray)
    fan(fin, [((0.1 + 0.13 * k, 0, -0.72 + 0.06 * k), (0.25 + 0.2 * k, 0, -1.22 + 0.09 * k)) for k in range(4)], None, 0.09, 0.045, mray=ray)
    p, nn = at(-0.28, -0.22)
    fan(fin, [(p + Vector((0, -0.02, 0.16 - 0.1 * k)), p + Vector((0.62 - 0.05 * abs(k - 1.5), -0.36, 0.2 - 0.26 * k))) for k in range(4)], None, 0.08, 0.045, mray=ray)
    # Жаберная крышка, щека, рот.
    arc = [at(-0.52 + 0.17 * math.cos(w * 1.2), w)[0] + Vector((0, -0.02, 0)) for w in np.linspace(-0.85, 0.95, 12)]
    tube(mat("E8481C", 0.3, edge=0), arc, 0.05, taper=[0.4] + [1] * 10 + [0.4])
    p, nn = at(-0.98, -0.36)
    ball(mat("FF6E78", 0.4, cavity=0, edge=0), p, (0.15, 0.15, 0.03), nn.to_track_quat("Z", "Y").to_euler())
    mouth = [at(x, w)[0] + Vector((-0.01, -0.02, 0)) for x, w in ((-1.45, -0.35), (-1.34, -0.55), (-1.2, -0.62), (-1.08, -0.5))]
    tube(mat("6B1420", 0.3, cavity=0, edge=0), mouth, 0.045, taper=[0.8, 1, 1, 0.5])
    p, nn = at(-0.92, 0.28)
    eye(p + Vector((-0.02, 0.02, 0)), 0.36, (-0.16, 0.0), "2C8CFF", nn + Vector((0.25, -0.6, 0)))
    for x, z, r in ((-1.62, 0.95, 0.15), (-1.42, 1.28, 0.1)):  # пузыри
        ball(mat("8FE6FF", 0.08, lo="4FB9FF", hi="E2FAFF", edge=0), (x, -0.1, z), r)


def book():
    cover = mat("2F7BFF", 0.38, lo="1743C8", hi="5FB2FF", pattern=noise("1E58E0", 5, 0.5), coat=0.4)
    back = mat("1D4FD0", 0.4, lo="12309A")
    g, g2 = gold(), gold2()
    W, H, D = 1.12, 1.46, 0.36
    box(back, (0.02, 0.36, 0), (W, 0.09, H), bevel=0.07)
    G.id += 1
    G.hold = True
    paper = mat("FFF3D2", 0.6, lo="E9C98C", hi="FFFFF2", coat=0)
    for i in range(7):  # листы стопкой
        k = 0.02 * (i % 2)
        box(paper, (0.0 - k, 0.27 - i * 0.09, 0), (W - 0.09, 0.042, H - 0.1 - k), bevel=0.012, seg=1)
    G.hold = False
    box(cover, (0.02, -0.36, 0), (W, 0.09, H), bevel=0.07)
    # Корешок с выпуклыми бинтами.
    turn(cover, (-W + 0.02, 0, -H), (-W + 0.02, 0, H), [(0, 0.38), (0.02, 0.43), (0.98, 0.43), (1, 0.38)])
    for z in (-1.0, -0.42, 0.42, 1.0):
        torus(g, (-W + 0.02, 0, z), 0.42, 0.075)
    y = -0.46
    frame = [(-0.72, -1.22), (0.94, -1.22), (0.94, 1.22), (-0.72, 1.22)]
    tube(g2, [(a + (c - a) * t, y - 0.01, b + (d - b) * t) for (a, b), (c, d) in zip(frame, frame[1:] + frame[:1]) for t in (0.02, 0.5, 0.98)], 0.035, True)
    for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)):  # уголки с заклёпками
        cx, cz = (1.16 if sx > 0 else -0.82), 1.48 * sz
        pts = [(0, 0), (-0.58 * sx, 0), (-0.4 * sx, -0.2 * sz), (-0.2 * sx, -0.4 * sz), (0, -0.58 * sz)]
        slab(g, pts if sx * sz < 0 else pts[::-1], 0.1, 0.04, (cx, y - 0.02, cz), inset=-0.05)
        ball(g2, (cx - 0.17 * sx, y - 0.11, cz - 0.17 * sz), (0.075, 0.05, 0.075))
    cx = 0.12
    slab(g, circle(0.76), 0.1, 0.04, (cx, y - 0.03, 0.06))
    slab(mat("123A9E", 0.3, lo="0D2470"), circle(0.6), 0.1, 0.02, (cx, y - 0.07, 0.06))
    puff(g2, dense(fishmark(0.52), 3), 0.17, (cx, y - 0.12, 0.06), center=(-0.08, 0))
    ball(dark(), (cx - 0.28, y - 0.27, 0.12), (0.05, 0.04, 0.05))
    slab(mat("FF3655", 0.35, lo="C8113C", hi="FF7A86"), [(-0.17, 0), (0.17, 0), (0.17, -0.72), (0, -0.52), (-0.17, -0.72)], 0.06, 0.02, (0.66, -0.12, -H + 0.12), inset=-0.03)
    tilt(6, 0, -24)


def scroll():
    paper = mat("FFE2A4", 0.7, lo="E9A95C", hi="FFF6D8", pattern=noise("DE9A4E", 2.2, 0.55, lo=0.52, hi=0.72), coat=0.05, edge=0.6)
    inner = mat("C98744", 0.7, coat=0)
    ink = mat("8A4A22", 0.6, cavity=0, edge=0.1, coat=0)
    L, R = [], []
    for i in range(13):  # рваные края
        z = -1.0 + i * 2.05 / 12
        k = 0.05 * ((i * 7) % 3 - 1)
        L.append((-1.02 + k, z))
        R.append((1.02 + 0.05 * ((i * 5) % 3 - 1), z))
    slab(paper, R + L[::-1], 0.08, 0.02, (0, 0, 0))
    for z, s in ((1.12, 1), (-1.12, -1)):  # рулоны сверху и снизу
        turn(paper, (-1.16, -0.1, z), (1.16, -0.1, z), [(0, 0.27), (0.015, 0.31), (0.985, 0.31), (1, 0.27)])
        for x in (-1, 1):
            torus(inner, (x * 1.165, -0.1, z), 0.17, 0.035, (0, math.pi / 2, 0))
            turn(wood("B5652E"), (x * 1.12, -0.1, z), (x * 1.42, -0.1, z), [(0, 0.12), (0.5, 0.12), (0.6, 0.19), (0.85, 0.19), (1, 0.08)])
    # Рисунок рыбы и строки.
    puff(mat("FF7A2A", 0.4, lo="E04A16", hi="FFB04A", edge=0.3), dense(fishmark(0.72), 3), 0.1, (-0.04, -0.05, 0.32), center=(-0.1, 0))
    fan(ink, [((0.36, -0.13, 0.32 + 0.03 * k), (0.56, -0.13, 0.32 + 0.14 * k)) for k in (-1, 0, 1)], None, 0.01, 0.022)
    tube(ink, [(-0.36, -0.15, 0.55), (-0.28, -0.16, 0.32), (-0.36, -0.15, 0.09)], 0.028)
    ball(white(), (-0.5, -0.14, 0.42), (0.085, 0.04, 0.085))
    ball(dark(), (-0.52, -0.18, 0.42), (0.045, 0.03, 0.045))
    for z, a, b in ((-0.3, -0.75, 0.6), (-0.55, -0.75, 0.2)):
        tube(ink, [(a, -0.07, z), ((a + b) / 2, -0.08, z + 0.02), (b, -0.07, z)], 0.055)
    # Сургуч с якорем и лентами.
    red = mat("FF3340", 0.2, lo="B80F33", hi="FF7A70")
    for s in (-1, 1):
        slab(mat("E31C46", 0.35, lo="A60C34"), [(-0.15, 0), (0.15, 0), (0.15, -0.62), (0, -0.46), (-0.15, -0.62)], 0.05, 0.02, (0.68 + 0.13 * s, -0.42, -0.72), (math.pi / 2, 0.32 * -s, 0), inset=-0.03)
    blob = [(0.42 * (1 + 0.09 * math.sin(i * 7 / 48 * TAU + 1)) * math.cos(i / 48 * TAU), 0.42 * (1 + 0.09 * math.sin(i * 7 / 48 * TAU + 1)) * math.sin(i / 48 * TAU)) for i in range(48)]
    slab(red, blob, 0.12, 0.07, (0.68, -0.48, -0.62), inset=-0.05)
    torus(red, (0.68, -0.6, -0.62), 0.27, 0.035, FRONT)
    slab(gold2(), star(0.2, 0.09), 0.06, 0.02, (0.68, -0.62, -0.62), inset=-0.02)
    # Канат обхватывает верхний рулон и свисает кистью.
    for x in (-0.72, -0.56):
        rope([(x, -0.1 + math.cos(w) * 0.36, 1.12 + math.sin(w) * 0.36) for w in np.linspace(0, TAU, 28)], 0.08, twist=9)
    rope(smooth_path([(-0.66, -0.46, 1.1), (-0.9, -0.5, 0.86), (-1.12, -0.48, 0.5), (-1.14, -0.46, 0.16)], 24), 0.08, twist=9)
    turn(mat("E8BE7C", 0.7, lo="B5793A", coat=0), (-1.14, -0.46, 0.2), (-1.14, -0.46, -0.24), [(0, 0.08), (0.2, 0.14), (0.3, 0.1), (1, 0.18)], 16)
    tilt(4, -7, -14)


def anchor():
    m = mat("3E8BFF", 0.2, 0.3, lo="1B3FC4", hi="7CC4FF", edge=0.75)
    g = gold()
    turn(m, (0, 0, -1.2), (0, 0, 1.0), [(0, 0.3), (0.5, 0.24), (0.9, 0.2), (1, 0.18)], 8, 0.05)
    torus(g, (0, 0, 1.3), 0.33, 0.125, FRONT)
    turn(m, (0, 0, 0.86), (0, 0, 1.08), [(0, 0.24), (0.3, 0.29), (0.7, 0.29), (1, 0.24)])
    turn(m, (-0.92, 0, 0.6), (0.92, 0, 0.6), [(0, 0.13), (0.1, 0.15), (0.42, 0.21), (0.58, 0.21), (0.9, 0.15), (1, 0.13)], 8, 0.04)
    for s in (-1, 1):
        ball(g, (0.98 * s, 0, 0.6), 0.2)
        turn(g, (s * 0.3, 0, 0.6), (s * 0.42, 0, 0.6), [(0, 0.24), (0.3, 0.27), (0.7, 0.27), (1, 0.24)])
    pts, rad = [], []
    for w in np.linspace(-1.42, 1.42, 25):
        pts.append((1.3 * math.sin(w), 0, 0.02 - 1.28 * math.cos(w)))
        rad.append(1.25 - 0.55 * abs(w) / 1.42)
    tube(m, pts, 0.25, taper=rad)
    for s in (-1, 1):  # лапы: гранёные наконечники
        tip = [(0.02, 0.72), (0.46, -0.12), (0.16, -0.02), (0, -0.3), (-0.16, -0.02), (-0.46, -0.12)]
        puff(m, dense([(x, z) for x, z in tip], 4), 0.24, (1.3 * s, 0, 0.05), (0, 0.16 * s, 0), (0, 0.1), power=1)
    # Канат обвивает веретено и спускается петлёй.
    wrap = [(0.33 * math.cos(w), 0.33 * math.sin(w), 0.34 - w * 0.032) for w in np.linspace(-1.0, 5.6 * math.pi, 80)]
    end = Vector(wrap[-1])
    rope(wrap, 0.105, twist=8)
    rope(smooth_path([(0.1, -0.33, 0.36), (0.42, -0.36, 0.3), (0.8, -0.3, 0.0), (0.74, -0.3, -0.42), (0.52, -0.34, -0.5)], 26), 0.1, twist=8)
    del end
    # Ракушка и морская звезда.
    shell, line = mat("FF9EC0", 0.3, lo="F0588E", hi="FFE0EA"), mat("F0588E", 0.3)
    fan(shell, [((-0.04 + 0.02 * k, -0.34, -1.42), (-0.04 + 0.42 * math.sin((k - 3) * 0.33), -0.44, -1.42 + 0.52 * math.cos((k - 3) * 0.33))) for k in range(7)], None, 0.12, 0.055, 0.07, mray=mat("FFD0E0", 0.3, lo="FF9EC0"), bow=0.12)
    del line
    puff(mat("FF9A2E", 0.4, lo="F0601A", hi="FFD06A"), dense(soft(star(0.4, 0.17), 1), 3), 0.16, (-0.86, -0.3, -0.72), (0, 0.3, 0))
    for i in range(5):
        w = math.pi / 2 + i / 5 * TAU
        ball(mat("FFE9B0", 0.4, edge=0), (-0.86 + 0.19 * math.cos(w + 0.3), -0.42, -0.72 + 0.19 * math.sin(w - 0.3)), 0.04)


def dumbbell():
    ax = Vector((0.78, -0.42, 0.5)).normalized()
    red, dk = mat("FF3D4A", 0.25, lo="B5123E", hi="FF7A6E"), mat("4A5380", 0.3, 0.3, lo="272C54", hi="7C88BC")
    c, g = chrome(), gold()
    p = lambda t: ax * t  # noqa: E731
    turn(dark(), p(-0.75), p(0.75), [(0, 0.2), (0.5, 0.215), (1, 0.2)])
    u = ax.orthogonal().normalized()
    v = ax.cross(u)
    G.id += 1
    G.hold = True
    for s in (-1, 1):  # насечка накрест
        for k in range(7):
            tube(c, [p(-0.6 + 1.2 * i / 14) + (u * math.cos(k / 7 * TAU + s * i * 0.2) + v * math.sin(k / 7 * TAU + s * i * 0.2)) * 0.215 for i in range(15)], 0.03)
    G.hold = False
    for s in (-1, 1):
        turn(g, p(0.56 * s), p(0.7 * s), [(0, 0.26), (0.3, 0.32), (0.7, 0.32), (1, 0.28)])
        turn(red, p(0.7 * s), p(1.04 * s), [(0, 0.78), (0.14, 0.92), (0.3, 0.95), (0.7, 0.95), (0.86, 0.92), (1, 0.78)])
        turn(dk, p(1.02 * s), p(1.3 * s), [(0, 0.64), (0.2, 0.74), (0.8, 0.74), (1, 0.62)])
        turn(red, p(1.28 * s), p(1.5 * s), [(0, 0.46), (0.2, 0.54), (0.8, 0.54), (1, 0.44)])
        turn(c, p(1.48 * s), p(1.74 * s), [(0, 0.24), (0.7, 0.24), (1, 0.16)], 6, 0.03)
    # Спереди видны торцы блинов: кольцо и болты.
    q = ax.to_track_quat("Z", "Y").to_euler()
    torus(c, p(1.3), 0.6, 0.035, q)
    torus(g, p(-0.72), 0.7, 0.045, q)
    for k in range(6):
        w = k / 6 * TAU
        d = u * math.cos(w) + v * math.sin(w)
        turn(g, p(1.49) + d * 0.35, p(1.57) + d * 0.35, [(0, 0.075), (0.6, 0.075), (1, 0.05)], 6)
        turn(c, p(-0.71) - d * 0.55, p(-0.6) - d * 0.55, [(0, 0.09), (0.6, 0.09), (1, 0.06)], 6)
        turn(c, p(1.02) + d * 0.84, p(1.1) + d * 0.84, [(0, 0.07), (0.6, 0.07), (1, 0.05)], 6)


def backpack():
    b = mat("1FB7A6", 0.5, lo="0B6E86", hi="4FE3BE", pattern=noise("1596A0", 4, 0.4), coat=0.25)
    f = mat("FF8A2B", 0.45, lo="DB4A12", hi="FFBE4E", coat=0.3)
    lea, g = mat("9A5A30", 0.45, lo="6A3318", hi="C98347", coat=0.3), gold()
    thread = mat("FFF1CE", 0.6, cavity=0.2, edge=0)
    # Хвост рыбы и удочка торчат из рюкзака.
    tail, ray = mat("38B6FF", 0.25, lo="1C6BE8", hi="9BE6FF"), mat("1C6BE8", 0.25, hi="3E9BFF")
    turn(tail, (0.12, 0.1, 0.9), (0.42, 0.1, 1.62), [(0, 0.36), (0.5, 0.24), (1, 0.13)], squash=0.7)
    fan(tail, [((0.36 + 0.03 * k, 0.05, 1.56 - 0.012 * k), (0.45 + 0.66 * math.sin((k - 3) * 0.36 + 0.38), 0.05, 1.55 + (0.42 + 0.17 * abs(k - 3)) * math.cos((k - 3) * 0.36 + 0.38))) for k in range(7)], None, 0.1, 0.045, mray=ray)
    box(b, (0, 0, -0.25), (1.05, 0.55, 1.15), bevel=0.36, taper=0.9, seg=8)
    for s in (-1, 1):  # боковые карманы
        box(f, (1.08 * s, -0.05, -0.62), (0.24, 0.4, 0.5), bevel=0.18, seg=6)
        turn(lea, (1.08 * s, -0.05, -0.18), (1.08 * s, -0.05, -0.02), [(0, 0.27), (0.3, 0.32), (0.7, 0.32), (1, 0.27)], squash=1.35)
    box(f, (0, -0.08, 0.6), (1.06, 0.62, 0.42), bevel=0.32, seg=8)  # клапан
    tube(lea, [(-0.3, 0.05, 0.94), (-0.26, 0.05, 1.24), (0, 0.05, 1.34), (0.26, 0.05, 1.24), (0.3, 0.05, 0.94)], 0.085)
    box(f, (0, -0.62, -0.72), (0.72, 0.2, 0.46), bevel=0.17, seg=6)  # передний карман
    box(b, (0, -0.72, -0.44), (0.76, 0.18, 0.16), bevel=0.1, seg=5)
    G.id += 1
    G.hold = True
    for i in range(9):  # строчка
        x = -0.6 + i * 0.15
        tube(thread, [(x - 0.045, -0.825, -1.02), (x + 0.045, -0.825, -1.02)], 0.022)
    for i in range(11):
        x = -0.8 + i * 0.16
        tube(thread, [(x - 0.05, -0.7, 0.32), (x + 0.05, -0.7, 0.32)], 0.024)
    G.hold = False
    for s in (-1, 1):  # ремни с пряжками
        x = 0.52 * s
        tube(lea, [(x, -0.6, 0.86), (x, -0.74, 0.62), (x, -0.76, 0.2), (x, -0.7, -0.2), (x, -0.86, -0.42), (x, -0.88, -0.6)], 0.11)
        box(g, (x, -0.84, 0.08), (0.2, 0.05, 0.17), bevel=0.05)
        box(dark(), (x, -0.88, 0.08), (0.1, 0.04, 0.08), bevel=0.02)
        tube(g, [(x, -0.93, 0.08), (x, -0.93, -0.06)], 0.03)
    slab(mat("FFFFFF", 0.4), circle(0.27), 0.06, 0.02, (0, -0.72, 0.62))
    slab(mat("FF3D5A", 0.3), star(0.21, 0.095), 0.06, 0.02, (0, -0.77, 0.61), inset=-0.01)
    tilt(0, 5, 16)


BOLT = [(0.5, 1.6), (-1.0, -0.12), (-0.22, -0.12), (-0.62, -1.6), (1.05, 0.38), (0.2, 0.38), (0.98, 1.6)]


def bolt():
    slab(mat("FF9414", 0.25, 0.2, lo="E2540A", hi="FFC02E", edge=0.7), BOLT, 0.62, 0.1, inset=-0.1)
    slab(mat("FFD52B", 0.18, lo="FFA616", hi="FFF07A", glow=0.12), BOLT, 0.2, 0.1, (0, -0.4, 0), inset=0.02)
    slab(mat("FFFBD2", 0.15, lo="FFEB6E", hi="FFFFFF", glow=0.55, cavity=0.2), BOLT, 0.12, 0.06, (0, -0.56, 0), inset=0.2)
    e = mat("6FE8FF", 0.15, lo="2CA8FF", hi="E4FCFF", glow=0.25)
    for z, s, k in ((0.86, -1, 1), (-0.7, 1, 1), (-0.95, -1, 0.72)):  # искры-разряды
        x = 0.62 * s if k == 1 else -0.95
        pts = [(x, -0.2, z), (x + 0.24 * s * k, -0.22, z + 0.16 * k), (x + 0.3 * s * k, -0.22, z - 0.08 * k), (x + 0.62 * s * k, -0.2, z + 0.12 * k)]
        dense_ = [Vector(a).lerp(Vector(b), t) for a, b in zip(pts, pts[1:]) for t in (0, 0.33, 0.66)] + [Vector(pts[-1])]
        tube(e, dense_, 0.075, taper=[1.1 - 0.75 * i / (len(dense_) - 1) for i in range(len(dense_))])
    spark(e, (1.18, -0.2, 1.05), 0.34)
    spark(e, (-1.12, -0.2, 0.62), 0.24)


ARROW = [(0, 1.62), (1.34, 0.28), (0.66, 0.28), (0.66, -1.35), (-0.66, -1.35), (-0.66, 0.28), (-1.34, 0.28)]


def gear(m, at, R=0.7, teeth=9, depth=0.3, rot=FRONT):
    pts = []
    for i in range(teeth):
        for r, k in ((R * 0.8, -0.32), (R, -0.2), (R, 0.2), (R * 0.8, 0.32)):
            w = (i + k) / teeth * TAU
            pts.append((r * math.cos(w), r * math.sin(w)))
    slab(m, pts, depth, 0.05, at, rot)


def upgrade():
    st = steel()
    gear(st, (0.92, 0.12, -0.86), 0.78, 9, 0.34)
    slab(dark(), circle(0.34), 0.1, 0.03, (0.92, -0.1, -0.86))
    torus(chrome(), (0.92, -0.13, -0.86), 0.4, 0.06, FRONT)
    slab(mat("14B548", 0.25, lo="067A44", hi="3BE05C", edge=0.7), ARROW, 0.66, 0.1, inset=-0.08)
    slab(mat("4BEB55", 0.18, lo="16C457", hi="B6FF6A"), ARROW, 0.14, 0.08, (0, -0.42, 0), inset=0.1)
    for i, z in enumerate((-1.02, -0.62, -0.22)):  # шевроны бегут вверх
        w = 0.4
        pts = [(-w, z - 0.12), (0, z + 0.14), (w, z - 0.12), (w, z + 0.08), (0, z + 0.34), (-w, z + 0.08)]
        slab(mat(("1FC95A", "8CFF6A", "E8FFB0")[i], 0.2, cavity=0.4), pts, 0.08, 0.04, (0, -0.54, 0))
    puff(gold(), dense(star(0.56, 0.26), 4), 0.26, (0, -0.5, 0.62), power=1)
    puff(mat("FFF3A0", 0.15, lo="FFD23A", hi="FFFFFF"), dense(star(0.3, 0.14), 4), 0.2, (0, -0.64, 0.62), power=1)
    spark(mat("FFFFFF", 0.1, glow=0.6), (-1.0, -0.4, 1.12), 0.32)


def heart_icon():
    slabm = mat("C4123F", 0.2, lo="8A0A38", hi="F0304A", edge=0.6)
    slab(slabm, heart(1.42, 80), 0.6, 0.16, (0, 0, 0.1), inset=-0.06)
    puff(mat("FF2F4E", 0.1, lo="DE0F46", hi="FF6A6A", coat=1, edge=0.0), heart(1.2, 80), 0.62, (0, -0.36, 0.12), center=(0, 0.08), back=False)
    w = mat("FFFFFF", 0.15, glow=0.5, cavity=0, edge=0, lo="FFD6DE")
    with one():
        tube(w, [(-0.88, -0.78, 0.42), (-0.82, -0.82, 0.68), (-0.62, -0.84, 0.86)], 0.1, taper=[0.7, 1.15, 0.8])
        ball(w, (-0.86, -0.74, 0.16), (0.09, 0.05, 0.1))
    # Маленькое сердечко с золотым кантом и блики.
    slab(gold(), heart(0.5, 48), 0.24, 0.07, (0.98, -0.55, -0.86), inset=-0.05, rot=(math.pi / 2, 0.28, 0))
    puff(mat("FF7FA8", 0.12, lo="FF4A86", hi="FFC0D2"), heart(0.42, 48), 0.24, (0.98, -0.7, -0.86), (0, 0.28, 0), back=False)
    spark(gold2(), (1.28, -0.4, 1.12), 0.3)


def crown():
    g, g2 = gold(), gold2()
    ruby, blue = mat("FF2B55", 0.06, lo="B8063E", hi="FF8296", glow=0.08), mat("2FA8FF", 0.06, lo="1450DC", hi="A6ECFF", glow=0.08)
    N, R, P = 120, 1.28, 5
    verts, faces = [], []

    def top(k):
        wave = abs(((k / N * P + 0.5) % 1) - 0.5) * 2
        return -0.25 + 1.25 * (1 - wave) ** 1.15, 1 - wave

    for k in range(N):
        w = k / N * TAU - math.pi / 2
        z, up = top(k)
        for r, zz in ((R, -0.95), (R * (1.02 + 0.1 * up), z), (R * (0.93 + 0.1 * up), z), (R * 0.9, -0.95)):
            verts.append((math.cos(w) * r, math.sin(w) * r, zz))
    for k in range(N):
        j = (k + 1) % N
        faces += [(k * 4 + i, k * 4 + (i + 1) % 4, j * 4 + (i + 1) % 4, j * 4 + i) for i in range(4)]
    velvet = mat("D0246E", 0.7, lo="8A0F58", hi="FF5A8E", coat=0.05)
    turn(velvet, (0, 0, -0.8), (0, 0, 0.5), [(0, 1.1), (0.3, 1.14), (0.62, 1.02), (0.85, 0.7), (0.96, 0.35), (1, 0.05)], cut=lambda w, t: 1 - 0.06 * math.cos(w * 10))
    mesh(g, verts, faces, 0.03, 2)
    torus(g2, (0, 0, -0.92), R * 1.0, 0.16)
    torus(g2, (0, 0, -0.32), R * 1.015, 0.075)
    for k in range(P):
        w = k / P * TAU - math.pi / 2
        c, s = math.cos(w), math.sin(w)
        ball(g2, (c * R * 1.13, s * R * 1.13, 1.12), 0.2)
        out = Vector((c, s, 0))
        q = out.to_track_quat("Z", "Y").to_euler()
        torus(g2, out * R * 1.05 + Vector((0, 0, 0.28)), 0.16, 0.045, q)
        ball(blue, out * R * 1.05 + Vector((0, 0, 0.28)), (0.15, 0.15, 0.11), q)
    for k in range(10):  # камни и жемчуг на ободе
        w = k / 10 * TAU - math.pi / 2
        out = Vector((math.cos(w), math.sin(w), 0))
        q = out.to_track_quat("Z", "Y").to_euler()
        at = out * R * 1.03 + Vector((0, 0, -0.62))
        if k % 2 == 0:
            torus(g2, at, 0.24, 0.05, q)
            ball(ruby, at, (0.23, 0.23, 0.17), q)
        else:
            ball(mat("FFF6EA", 0.12, lo="E6CFE0"), at + out * 0.04, 0.12)
    spark(white(), (1.12, -1.5, 1.32), 0.32)
    tilt(14, -7, 0)


def trophy():
    g, g2 = gold(), gold2()
    turn(g, (0, 0, -0.32), (0, 0, 1.3), [(0, 0.16), (0.06, 0.42), (0.18, 0.7), (0.4, 0.92), (0.75, 1.02), (0.93, 1.06), (0.94, 0.98), (0.86, 0.9)], 64)
    turn(mat("E88A10", 0.3, 0.4, lo="C05A08"), (0, 0, 1.1), (0, 0, 1.2), [(0, 0.98), (1, 0.98)], 64)
    torus(g2, (0, 0, 1.24), 1.06, 0.11)
    torus(g2, (0, 0, 0.36), 0.965, 0.05)
    G.id += 1
    G.hold = True
    for k in range(16):  # дольки внизу чаши
        w = k / 16 * TAU + 0.1
        ball(g2, (math.cos(w) * 0.7, math.sin(w) * 0.7, 0.06), (0.115, 0.115, 0.27), (0, 0.62, w))
    G.hold = False
    for s in (-1, 1):
        tube(g, smooth_path([(0.94 * s, 0, 1.0), (1.3 * s, 0, 1.12), (1.56 * s, 0, 0.86), (1.44 * s, 0, 0.44), (1.08 * s, 0, 0.18), (0.8 * s, 0, 0.1)], 26), 0.115)
        ball(g2, (1.55 * s, 0, 0.95), 0.15)
    turn(g, (0, 0, -0.8), (0, 0, -0.26), [(0, 0.5), (0.1, 0.42), (0.3, 0.2), (0.55, 0.16), (0.62, 0.27), (0.74, 0.27), (0.82, 0.16), (1, 0.2)])
    turn(g2, (0, 0, -0.92), (0, 0, -0.76), [(0, 0.56), (0.25, 0.62), (0.7, 0.62), (1, 0.52)])
    box(wood("9C5630"), (0, 0, -1.26), (0.92, 0.66, 0.34), bevel=0.1, taper=0.86)
    box(g, (0, -0.68, -1.24), (0.46, 0.05, 0.17), (-0.17, 0, 0), bevel=0.04)
    slab(mat("B5620C", 0.4, edge=0), [(-0.3, -0.03), (0.3, -0.03), (0.3, 0.03), (-0.3, 0.03)], 0.03, 0.01, (0, -0.74, -1.24))
    puff(mat("3E9BFF", 0.12, lo="1C5AE8", hi="9BE0FF"), dense(star(0.54, 0.25), 4), 0.24, (0, -1.0, 0.72), (-0.1, 0, 0), power=1)
    puff(gold2(), dense(star(0.68, 0.33), 4), 0.12, (0, -0.94, 0.72), (-0.1, 0, 0), power=1)
    spark(white(), (-0.7, -1.05, 1.32), 0.34)


def lock():
    b, g, st = mat("FFB31F", 0.25, 0.12, lo="F07A08", hi="FFE06A", edge=0.7), gold2(), steel()
    arc = [(-0.64, 0, -0.2), (-0.64, 0, 0.5)] + [(-0.64 * math.cos(w), 0, 0.62 + 0.72 * math.sin(w)) for w in np.linspace(0.15, math.pi - 0.15, 11)] + [(0.64, 0, 0.5), (0.64, 0, -0.2)]
    tube(chrome(), arc, 0.21)
    for s in (-1, 1):
        turn(st, (0.64 * s, 0, 0.12), (0.64 * s, 0, 0.34), [(0, 0.3), (0.3, 0.33), (0.7, 0.33), (1, 0.27)])
    box(b, (0, 0, -0.62), (1.16, 0.46, 0.84), bevel=0.24, seg=6)
    box(mat("FFA200", 0.5, 0, 0.22, lo="F07000", hi="FFC414", coat=0.05), (0, -0.42, -0.62), (0.94, 0.08, 0.62), bevel=0.07)
    for z in (0.02, -1.26):  # стальные накладки
        box(st, (0, 0, z), (1.21, 0.52, 0.13), bevel=0.07)
        for x in (-0.95, -0.32, 0.32, 0.95):
            ball(g, (x, -0.54, z), (0.09, 0.06, 0.09))
    slab(g, circle(0.44), 0.1, 0.05, (0, -0.52, -0.6))
    slab(mat("3A2230", 0.3, lo="1E1024", edge=0.1), [(x, z) for x, z in ([(0.17 * math.cos(w), 0.1 + 0.17 * math.sin(w)) for w in np.linspace(-0.9, math.pi + 0.9, 20)] + [(-0.15, -0.3), (0.15, -0.3)])], 0.06, 0.01, (0, -0.6, -0.6))
    for w in (0.8, 2.34, 3.94, 5.48):
        ball(b, (0.35 * math.cos(w), -0.62, -0.6 + 0.35 * math.sin(w)), 0.05)
    tilt(0, 4, -12)


def bag():
    N = 9
    red, wh = mat("FF3F5E", 0.45, lo="C81644", hi="FF7C7C", coat=0.3), mat("FFF6E8", 0.45, lo="E9C7B4", coat=0.3)
    # Из пакета торчат удочка, поплавок и хвост рыбы.
    turn(mat("FFC23E", 0.3, lo="E07A14"), (0.62, 0.1, 0.5), (1.02, 0.1, 1.66), [(0, 0.09), (0.45, 0.085), (0.5, 0.12), (0.55, 0.085), (1, 0.06)])
    torus(chrome(), (1.13, 0.05, 1.42), 0.12, 0.045)
    fan(mat("38B6FF", 0.25, lo="1C6BE8", hi="9BE6FF"), [((-0.72 + 0.03 * k, 0.1, 0.78), (-0.78 + 0.62 * math.sin((k - 3) * 0.34 - 0.2), 0.1, 0.8 + (0.55 + 0.13 * abs(k - 3)) * math.cos((k - 3) * 0.34 - 0.2))) for k in range(7)], None, 0.12, 0.05, mray=mat("1C6BE8", 0.25, hi="3E9BFF"))
    turn(mat("38B6FF", 0.25, lo="1C6BE8", hi="9BE6FF"), (-0.55, 0.1, 0.2), (-0.62, 0.1, 0.86), [(0, 0.34), (0.6, 0.22), (1, 0.13)], squash=0.7)
    ball(mat("FF2F36", 0.1, lo="D0103C", hi="FF6A55"), (0.2, 0.05, 0.86), 0.33)
    turn(gold(), (0.2, 0.05, 1.12), (0.2, 0.05, 1.44), [(0, 0.09), (0.6, 0.06), (1, 0.04)])
    G.id += 1
    G.hold = True
    for i in range(N):  # полосатый пакет
        x = -1.08 + (i + 0.5) * 2.16 / N
        k = 2.16 / N / 2
        v = []
        for z, w in ((-1.5, 0.94), (0.62, 1.06)):
            v += [((x - k) * w, -0.55 * w, z), ((x + k) * w, -0.55 * w, z), ((x + k) * w, 0.55 * w, z), ((x - k) * w, 0.55 * w, z)]
        mesh(red if i % 2 == 0 else wh, v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (0, 1, 2, 3)], 0.02, 1)
    G.hold = False
    pts = []
    for i in range(N):  # кромка фестонами
        pts += [(-1.18 + 2.36 * (i + t) / N, -0.12 - 0.16 * math.sin(t * math.pi)) for t in (0.0, 0.2, 0.5, 0.8)]
    slab(mat("2F7BFF", 0.35, lo="1743C8", hi="6FC0FF"), [(-1.18, 0.16), *pts, (1.18, -0.12), (1.18, 0.16)], 1.24, 0.05, (0, 0, 0.56), inset=-0.02)
    rope(smooth_path([(-0.5, -0.66, 0.5), (-0.56, -0.86, 0.96), (-0.3, -0.98, 1.24), (0.0, -1.0, 1.3), (0.3, -0.98, 1.24), (0.56, -0.86, 0.96), (0.5, -0.66, 0.5)], 40), 0.1, twist=8)
    for s in (-1, 1):
        torus(gold(), (0.5 * s, -0.68, 0.52), 0.13, 0.05, FRONT)
    slab(gold(), circle(0.66), 0.1, 0.05, (0, -0.6, -0.68))
    slab(white(), circle(0.52), 0.1, 0.03, (0, -0.65, -0.68))
    puff(mat("FF8A1F", 0.2, lo="F0501A", hi="FFC04A"), dense(fishmark(0.47), 3), 0.18, (0.0, -0.72, -0.68), center=(-0.08, 0))
    ball(dark(), (-0.25, -0.87, -0.62), (0.05, 0.04, 0.05))
    tilt(3, 0, 13)


def coin():
    g, g2, d = gold(), gold2(), mat("FA9000", 0.5, 0, 0.2, lo="E86400", hi="FFB408", edge=0.3, coat=0.05)
    n = 180
    turn(g, (0, 0.28, 0), (0, -0.28, 0), [(0, 1.42), (0.12, 1.52), (0.88, 1.52), (1, 1.42)], n, cut=lambda w, t: 1 - (0.035 if 0.05 < t < 0.95 and int(w / TAU * n / 3) % 2 else 0))
    torus(g2, (0, -0.28, 0), 1.34, 0.13, FRONT)
    slab(d, circle(1.24, 72), 0.06, 0.02, (0, -0.28, 0))
    G.id += 1
    G.hold = True
    for k in range(20):
        w = k / 20 * TAU
        ball(g2, (1.08 * math.cos(w), -0.33, 1.08 * math.sin(w)), (0.065, 0.05, 0.065))
    G.hold = False
    slab(gold2(), fishmark(0.93), 0.1, 0.05, (0.02, -0.33, 0), inset=-0.02)
    puff(g2, dense(fishmark(0.86), 3), 0.26, (0.02, -0.38, 0), center=(-0.16, 0))
    tube(d, [(-0.36, -0.6, 0.27), (-0.26, -0.63, 0.0), (-0.36, -0.6, -0.27)], 0.04)
    for x, z in ((-0.06, 0.12), (0.18, 0.1), (0.06, -0.12), (0.3, -0.06), (-0.14, -0.24)):
        torus(d, (x, -0.61 + 0.24 * abs(x), z), 0.075, 0.022, (math.pi / 2, 0, 0.35))
    ball(mat("7A3206", 0.2, edge=0), (-0.55, -0.55, 0.12), (0.085, 0.05, 0.085))
    fan(g2, [((-0.22 + 0.12 * k, -0.36, 0.4), (-0.06 + 0.15 * k, -0.36, 0.72 - 0.05 * k)) for k in range(4)], None, 0.08, 0.035, mray=d)
    spark(mat("FFFFFF", 0.1, glow=0.7), (-0.98, -0.5, 0.98), 0.4)
    tilt(0, 0, -24)


def hand():
    w = mat("FFFFFF", 0.4, lo="BFD0F2", hi="FFFFFF", cavity=0.6, coat=0.3, edge=0.2)
    fuse(w, [((0.2, 0, -0.42), (0.78, 0.42, 0.62)), ((0.14, 0, -0.75), (0.68, 0.4, 0.42))],
         [[((-0.3, 0, -0.3), 0.33), ((-0.3, 0.02, 0.5), 0.33), ((-0.28, 0.0, 1.32), 0.31)],
          [((-0.3, -0.05, -0.72), 0.27), ((-0.88, -0.14, -0.4), 0.27), ((-1.12, -0.18, 0.08), 0.24)]], 0.045, 8)
    for i, (x, z, k) in enumerate(((0.26, 0.06, 0.33), (0.68, -0.04, 0.31), (1.0, -0.24, 0.26))):  # согнутые пальцы
        fuse(w, [], [[((x - 0.02, 0.05, z + 0.02), k), ((x, -0.36, z + 0.08), k * 0.97), ((x - 0.03, -0.5, z - 0.3), k * 0.86)]], 0.045, 5)
    line = mat("7E93C8", 0.5, cavity=0, edge=0)
    for z in (0.32, 0.86):  # складки на сгибах
        tube(line, [(-0.52, -0.23, z), (-0.32, -0.325, z - 0.035), (-0.1, -0.25, z)], 0.024, taper=[0.4, 1, 0.4])
    c = mat("2F8BFF", 0.4, lo="1A48D0", hi="6FC6FF")
    turn(c, (0.18, 0, -1.6), (0.18, 0, -1.02), [(0, 0.76), (0.12, 0.84), (0.4, 0.8), (0.88, 0.8), (1, 0.72)], squash=0.66)
    turn(white(), (0.18, 0, -1.14), (0.18, 0, -0.98), [(0, 0.8), (0.3, 0.87), (0.7, 0.87), (1, 0.78)], squash=0.66)
    turn(gold(), (0.18, 0, -1.66), (0.18, 0, -1.5), [(0, 0.8), (0.3, 0.87), (0.7, 0.87), (1, 0.8)], squash=0.66)
    slab(gold(), star(0.2, 0.09), 0.1, 0.03, (0.18, -0.57, -1.33), inset=-0.02)


def gem():
    N = 8
    light = ["14A2F0", "5FE0FF", "28BCFF", "C0F6FF", "1272E0", "8AEEFF", "1C98F5", "D4FBFF"]
    m = mat("59DCFF", 0.05, glow=0.06, cavity=0, edge=0.5, coat=1, pattern=facets(light))
    rings = [(0.02, -1.5, 0.0), (0.86, -0.55, 0.5), (1.52, 0.3, 0.0), (1.52, 0.42, 0.0), (1.22, 0.76, 0.5), (0.84, 1.0, 0.0)]
    verts = [(r * math.cos((k + s) / N * TAU + 0.2), r * math.sin((k + s) / N * TAU + 0.2), z) for r, z, s in rings for k in range(N)]
    faces = []
    for i in range(len(rings) - 1):
        for k in range(N):
            j = (k + 1) % N
            a, b, c, d = i * N + k, i * N + j, (i + 1) * N + j, (i + 1) * N + k
            if rings[i][2] == rings[i + 1][2]:
                faces.append((a, b, c, d))
            elif rings[i][2] < rings[i + 1][2]:
                faces += [(a, b, d), (b, c, d)]
            else:
                faces += [(a, c, d), (a, b, c)]
    faces.append(tuple((len(rings) - 1) * N + k for k in range(N)))
    o = mesh(m, verts, faces, smooth=False)
    a = o.data.attributes.new("f", "FLOAT", "FACE")
    rng = random.Random(5)
    vals, last = [], 0
    for _ in o.data.polygons:
        pick = rng.choice([i for i in range(len(light)) if i != last])
        last = pick
        vals.append((pick + 0.5) / len(light))
    vals[-1] = 0.94
    a.data.foreach_set("value", vals)
    w = mat("FFFFFF", 0.3, glow=0.6, cavity=0, edge=0)
    G.id += 1
    G.hold = True
    for i in range(len(rings) - 1):  # рёбра светятся
        for k in range(N):
            p, q = Vector(verts[i * N + k]), Vector(verts[(i + 1) * N + k])
            if i:
                tube(w, [p, q], 0.014)
    for i in (2, 5):
        tube(w, [Vector(verts[i * N + k]).lerp(Vector(verts[i * N + (k + 1) % N]), t) for k in range(N) for t in (0.02, 0.98)], 0.018, True)
    G.hold = False
    s = mat("FFFFFF", 0.1, glow=0.9, cavity=0)
    spark(s, (-0.95, -1.5, 0.75), 0.46)
    spark(s, (1.2, -1.4, -0.5), 0.3)
    tilt(12, 0, 0)


def clover():
    leaf, edge_ = mat("2FD14E", 0.22, lo="0B9A46", hi="7CF25E", coat=0.8, edge=0.2), mat("0F8F42", 0.3, lo="066A3C", hi="1FB24C")
    vein = mat("C8FF8A", 0.3, lo="8AEB5E", cavity=0)
    tube(mat("22A845", 0.35, lo="0A7038", hi="5EE05E"), [(0, 0.16, 0.1), (0.1, 0.18, -0.7), (0.36, 0.16, -1.25), (0.72, 0.12, -1.6)], 0.14, taper=[0.8, 0.9, 1.1, 1.4])
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        c, s = math.cos(a), math.sin(a)

        def spin(p, c=c, s=s):
            return (p[0] * c - p[1] * s, p[0] * s + p[1] * c)

        h = [(x, z + 0.92) for x, z in heart(0.78, 56)]
        z0 = 0.22
        y = -0.03 * (i % 2)
        slab(edge_, [spin(p) for p in h], 0.18, 0.08, (0, 0.08 + y, z0), inset=-0.04)
        puff(leaf, [spin(p) for p in h], 0.26, (0, -0.06 + y, z0), center=spin((0, 0.95)), back=False)
        with one():
            u = lambda x, z: Vector((*[(q := spin((x, z)))[0], -0.3 + y], q[1] + z0))  # noqa: E731
            tube(vein, [u(0, 0.22), u(0, 0.7), u(0, 1.12)], 0.045, taper=[1.3, 1, 0.4])
            for sg in (-1, 1):
                for z in (0.5, 0.8):
                    tube(vein, [u(0, z), u(0.17 * sg, z + 0.16), u(0.33 * sg, z + 0.26)], 0.032, taper=[1, 0.9, 0.3])
    ball(leaf, (0, -0.2, 0.22), (0.16, 0.12, 0.16))
    # Капля росы.
    dew = mat("8FE4FF", 0.03, lo="2F9CFF", hi="E8FCFF", glow=0.1, coat=1, edge=0)
    ball(dew, (0.72, -0.42, 0.98), (0.3, 0.2, 0.32))
    ball(mat("FFFFFF", 0.1, glow=1, cavity=0, edge=0), (0.63, -0.6, 1.08), (0.08, 0.04, 0.09))
    # Божья коровка.
    at = Vector((-0.72, -0.36, -0.5))
    ball(dark(), at + Vector((-0.2, -0.02, 0.14)), (0.15, 0.12, 0.15))
    ball(mat("FF3A34", 0.12, lo="C8102E", hi="FF7A5E"), at, (0.28, 0.2, 0.25), (0, 0.6, 0))
    for x, z in ((0.0, 0.1), (0.13, -0.05), (-0.06, -0.12)):
        ball(dark(), at + Vector((x, -0.18, z)), (0.06, 0.04, 0.06))


FLAME = [(0.12, 1.62), (0.42, 1.1), (0.6, 0.72), (0.78, 0.92), (0.92, 1.12), (1.14, 0.5), (1.24, -0.2), (1.08, -0.9), (0.6, -1.38), (0, -1.5), (-0.6, -1.38), (-1.08, -0.9), (-1.24, -0.2), (-1.1, 0.42), (-0.92, 0.78), (-0.7, 0.4), (-0.52, 0.5), (-0.42, 0.95), (-0.16, 1.34)]


def flame():
    def layer(kx, kz, dz, sway=0.0):
        pts = [(p.x, p.z) for p in smooth_path([(x * kx + sway * max(0, z), 0, (z + 1.5) * kz - 1.5 + dz) for x, z in FLAME + FLAME[:1]], 110)][:-1]
        return pts

    slab(mat("E8261A", 0.3, lo="B80E2C", hi="FF5A1E", glow=0.1), layer(1.04, 1.03, -0.02), 0.5, 0.1, inset=-0.03)
    puff(mat("FF5A1C", 0.18, lo="F02E1C", hi="FF9A2A", glow=0.15, edge=0), layer(0.94, 0.95, 0.04), 0.4, (0, -0.24, 0), center=(0, -0.5), back=False, rings=16)
    slab(mat("FFA21E", 0.2, lo="FF6E14", hi="FFD23C", glow=0.25), layer(0.68, 0.7, 0.1, -0.05), 0.12, 0.08, (0.02, -0.66, 0))
    slab(mat("FFDC3C", 0.2, lo="FFB020", hi="FFF27A", glow=0.35), layer(0.48, 0.5, 0.16, 0.06), 0.1, 0.07, (0.0, -0.8, 0))
    slab(mat("FFFFE2", 0.2, lo="FFF08A", hi="FFFFFF", glow=0.6, cavity=0.1), layer(0.27, 0.3, 0.24), 0.08, 0.05, (0.0, -0.92, 0))
    ember = mat("FFB02A", 0.2, lo="FF7A14", hi="FFE86A", glow=0.4)
    for x, z, k in ((-0.62, 1.36, 0.17), (0.72, 1.5, 0.13), (-1.2, 0.98, 0.12), (1.3, 0.94, 0.15)):
        puff(ember, [(0, k * 1.5), (k, 0), (0, -k * 1.5), (-k, 0)], k, (x, -0.2, z), (0, x * 0.3, 0), power=1)


def egg():
    def prof(k=1.0):
        out = []
        for i in range(33):
            t = i / 32
            w = t * math.pi
            out.append((0.5 - 0.5 * math.cos(w), max(0.01, math.sin(w) * 1.08 * (1 - 0.2 * (0.5 - 0.5 * math.cos(w) - 0.35))) * k))
        return out

    shell = mat("5A3BE8", 0.18, lo="3416A8", hi="9A6BFF", pattern=noise("7A4CFF", 3, 0.6))
    turn(shell, (0, 0, -1.35), (0, 0, 1.45), prof(), 64)
    P = prof()

    def on(w, t):
        x = t * 32
        i = min(31, int(x))
        a, b = P[i], P[i + 1]
        f = x - i
        h, r = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
        d = Vector((math.cos(w), math.sin(w), 0))
        n = (d * (b[0] - a[0]) * 2.8 - Vector((0, 0, b[1] - a[1]))).normalized()
        return d * r + Vector((0, 0, -1.35 + 2.8 * h)), n

    front = -math.pi / 2
    # Пояс волной и пятна с кольцом.
    band = mat("25E0C8", 0.2, lo="0FA0C0", hi="9CFFD8", glow=0.12)
    for t0, amp in ((0.42, 0.03),):
        line = []
        for k in range(72):
            w = k / 72 * TAU
            p, n = on(w, t0 + amp * math.sin(w * 9))
            line.append(p + n * 0.01)
        tube(band, line, 0.085, True)
    spot, core = mat("FFB62A", 0.2, lo="F0701A", hi="FFE66A"), mat("FF5A8A", 0.15, lo="D82468", hi="FF9CB8")
    for w, t, k in ((-0.42, 0.56, 0.27), (0.3, 0.68, 0.24), (0.85, 0.53, 0.2), (-0.98, 0.7, 0.18), (-0.1, 0.82, 0.16), (-0.62, 0.3, 0.2), (0.22, 0.29, 0.24), (0.95, 0.33, 0.16)):
        p, n = on(front + w, t)
        q = n.to_track_quat("Z", "Y").to_euler()
        ball(spot, p, (k, k, 0.075), q)
        ball(core, p + n * 0.045, (k * 0.58, k * 0.58, 0.07), q)
    horn = mat("FFF0CC", 0.25, lo="E8A860")
    for w, t in ((-1.25, 0.8), (1.25, 0.8), (-0.55, 0.93), (0.6, 0.92)):  # шипы
        p, n = on(front + w, t)
        turn(horn, p - n * 0.05, p + n * 0.36, [(0, 0.15), (0.4, 0.1), (1, 0.015)], 20)
    # Щупальца обнимают яйцо снизу.
    ten = mat("22C98C", 0.2, lo="0A7E78", hi="7CF2A0")
    suck = mat("FFC0D8", 0.3, lo="FF86B4")
    for s in (-1, 1):
        path = smooth_path([(0.1 * s, -0.75, -1.42), (0.62 * s, -0.86, -1.3), (1.15 * s, -0.55, -1.12), (1.42 * s, -0.4, -0.62), (1.3 * s, -0.45, -0.16), (1.0 * s, -0.62, -0.12), (0.98 * s, -0.7, -0.4)], 40)
        rad = [1.2 - 0.95 * i / 40 for i in range(41)]
        tube(ten, path, 0.25, taper=rad)
        with one():
            for i in range(3, 36, 4):
                r = 0.25 * rad[i]
                ball(suck, path[i] + Vector((-0.1 * s * r / 0.25, -r * 0.93, r * 0.2)), (r * 0.42, r * 0.25, r * 0.42))


def star_icon():
    slab(mat("FF9E14", 0.25, 0.08, lo="F06A0A", hi="FFCB38", edge=0.7), soft(star(1.66, 0.8), 2), 0.42, 0.12, inset=-0.08)
    pts = dense(star(1.5, 0.7), 5)
    puff(mat("FFD62A", 0.14, 0.06, lo="FFB81C", hi="FFEF6A", edge=0.6), pts, 0.62, (0, -0.24, 0), power=1, back=False)
    puff(mat("FFF6A8", 0.12, 0.1, lo="FFDC3E", hi="FFFFFF", edge=0.3), dense(star(0.78, 0.37), 5), 0.42, (0, -0.56, 0), power=1, back=False)
    for i in range(5):  # заклёпки между лучами
        w = -math.pi / 2 + i / 5 * TAU
        ball(gold2(), (0.62 * math.cos(w) * 1.02, -0.34, 0.62 * math.sin(w) * 1.02), (0.09, 0.07, 0.09))
    w = mat("FFFFFF", 0.1, glow=0.9, cavity=0)
    spark(w, (-0.52, -1.1, 0.52), 0.4)
    spark(w, (0.98, -0.6, -0.78), 0.28)


def check():
    slab(gold(), [(r * math.cos(w), r * math.sin(w)) for i in range(48) for r, w in ((1.5 + (0.07 if i % 2 else 0), i / 48 * TAU),)], 0.4, 0.06)
    torus(gold2(), (0, -0.24, 0), 1.33, 0.12, FRONT)
    slab(mat("16B84C", 0.2, lo="067E46", hi="3FE066"), circle(1.24, 64), 0.12, 0.04, (0, -0.26, 0))
    torus(mat("0A8A44", 0.3, edge=0.1), (0, -0.34, 0), 1.04, 0.035, FRONT)
    tick = [(-1.02, 0.08), (-0.62, 0.5), (-0.2, 0.08), (0.98, 1.3), (1.44, 0.86), (-0.2, -0.86)]
    slab(mat("A9E8C0", 0.3, lo="52C98A", hi="E0FFE6"), tick, 0.26, 0.08, (0, -0.5, -0.04), inset=-0.07)
    slab(mat("FFFFFF", 0.18, lo="D2FFE0", hi="FFFFFF", cavity=0.35), tick, 0.16, 0.08, (0, -0.7, -0.04), inset=0.05)
    spark(gold2(), (-0.94, -0.6, 1.02), 0.34)


def pin():
    # Кусок карты: три складки, море, суша и пунктир.
    sea, land = mat("5FD0FF", 0.5, lo="2F9BEB", hi="A6ECFF", coat=0.2), mat("8BE05A", 0.5, lo="4FB84A", coat=0.2)
    paper = mat("FFF0CC", 0.6, lo="E9BE80", coat=0.1)
    X = (-1.35, -0.45, 0.45, 1.35)
    Y = (0.0, -0.22, 0.05, -0.18)

    def ground(x):
        for i in range(3):
            if x <= X[i + 1] or i == 2:
                t = (x - X[i]) / 0.9
                return Y[i] + (Y[i + 1] - Y[i]) * t
        return 0.0

    def plate(m, pts, lift, thick=0.05):
        n = len(pts)
        v = [(x, y, -1.38 + ground(x) + lift + k) for k in (0, thick) for x, y in pts]
        f = [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        mesh(m, v, f, 0.012, 1)

    G.id += 1
    G.hold = True
    for i in range(3):
        plate(paper, [(X[i], -0.95), (X[i + 1], -0.95), (X[i + 1], 0.75), (X[i], 0.75)], 0, 0.1)
    G.hold = False
    with one():
        for i in range(3):
            a, b = X[i] + (0.1 if i == 0 else 0), X[i + 1] - (0.1 if i == 2 else 0)
            plate(sea, [(a, -0.85), (b, -0.85), (b, 0.65), (a, 0.65)], 0.09)
    plate(land, [(-1.25, -0.1), (-0.9, -0.2), (-0.62, 0.15), (-0.5, 0.65), (-1.25, 0.65)], 0.14)
    plate(land, [(0.62, -0.85), (1.25, -0.85), (1.25, -0.1), (0.95, -0.25)], 0.14)
    dash = mat("FF4A4A", 0.4, cavity=0)
    for x, y in ((-0.98, -0.62), (-0.7, -0.68), (-0.36, -0.66), (0.36, -0.5), (0.66, -0.3)):
        plate(dash, [(x - 0.09, y - 0.05), (x + 0.09, y - 0.03), (x + 0.09, y + 0.05), (x - 0.09, y + 0.03)], 0.15)
    ball(mat("1C4E8C", 0.5, cavity=0, edge=0), (0, -0.05, -1.4), (0.36, 0.26, 0.04))
    # Булавка.
    prof = [(0, 0.03), (0.12, 0.13), (0.3, 0.42), (0.45, 0.72), (0.58, 0.94), (0.7, 1.0), (0.82, 0.92), (0.92, 0.68), (0.98, 0.34), (1, 0.03)]
    line = smooth_path([(t, 0, r) for t, r in prof], 40)
    turn(mat("FF2F3E", 0.1, lo="C80E3C", hi="FF6E5E", coat=1, edge=0), (0, 0, -1.4), (0, 0, 1.5), [(p.x, max(0.02, p.z)) for p in line], 56)
    torus(gold(), (0, -0.98, 0.62), 0.64, 0.11, FRONT)
    slab(white(), circle(0.62), 0.36, 0.03, (0, -0.83, 0.62))
    puff(mat("FF8A1F", 0.2, lo="F0501A", hi="FFC848"), dense(fishmark(0.58), 3), 0.16, (0.02, -1.06, 0.62), center=(-0.1, 0))
    ball(dark(), (-0.29, -1.18, 0.69), (0.06, 0.04, 0.06))
    ball(mat("FFFFFF", 0.1, glow=0.8, cavity=0, edge=0), (-0.55, -0.72, 1.18), (0.16, 0.05, 0.09), (0, 0.7, 0))


def alert():
    pts = []
    for i in range(24):
        r = 1.68 if i % 2 == 0 else 1.32
        pts.append((r * math.cos(i / 24 * TAU + 0.13), r * math.sin(i / 24 * TAU + 0.13)))
    slab(mat("D8152F", 0.28, lo="98083A", hi="FF4A34", edge=0.6), pts, 0.36, 0.08, inset=-0.02)
    slab(mat("FF4632", 0.2, lo="E81C36", hi="FF8A3C"), circle(1.2, 64), 0.12, 0.08, (0, -0.28, 0))
    torus(gold(), (0, -0.36, 0), 1.13, 0.075, FRONT)
    bar = [(-0.36, 1.1), (0.36, 1.1), (0.21, -0.2), (-0.21, -0.2)]
    slab(mat("FFB41E", 0.25, 0.2, lo="F0780E"), soft(bar, 2), 0.34, 0.08, (0, -0.56, 0.06), inset=-0.1)
    slab(mat("FFFFFF", 0.15, lo="FFE98A", hi="FFFFFF", cavity=0.3), soft(bar, 2), 0.16, 0.08, (0, -0.82, 0.06), inset=0.03)
    ball(mat("FFB41E", 0.25, 0.2, lo="F0780E"), (0, -0.58, -0.68), (0.36, 0.26, 0.36))
    ball(mat("FFFFFF", 0.15, lo="FFE98A", cavity=0.3), (0, -0.72, -0.68), (0.27, 0.24, 0.27))
    for w in (0.5, 1.2, 1.94, 2.64, 3.64, 5.78):
        ball(gold2(), (0.92 * math.cos(w), -0.4, 0.92 * math.sin(w)), (0.075, 0.06, 0.075))


def timer():
    g, c = gold(), chrome()
    turn(g, (0, 0.34, -0.2), (0, -0.3, -0.2), [(0, 1.12), (0.15, 1.3), (0.85, 1.34), (1, 1.22)], 72)
    torus(gold2(), (0, -0.3, -0.2), 1.2, 0.13, FRONT)
    slab(white(), circle(1.1, 64), 0.08, 0.02, (0, -0.28, -0.2))
    # Прошедшее время — цветной сектор.
    sector = [(0, 0)] + [(0.82 * math.sin(w), 0.82 * math.cos(w)) for w in np.linspace(0, 2.05, 24)]
    slab(mat("3FD8FF", 0.3, lo="1CA4F2", hi="8CF2FF", cavity=0.2), sector[::-1], 0.04, 0.01, (0, -0.33, -0.2))
    d = dark()
    G.id += 1
    G.hold = True
    for k in range(12):
        w = k / 12 * TAU
        big = k % 3 == 0
        a = Vector((math.sin(w), 0, math.cos(w)))
        tube(d, [a * (0.76 if big else 0.88) + Vector((0, -0.36, -0.2)), a * 0.98 + Vector((0, -0.36, -0.2))], 0.055 if big else 0.032)
    G.hold = False
    red = mat("FF3346", 0.2, lo="D0103C")
    a = Vector((math.sin(2.05), 0, math.cos(2.05)))
    tube(red, [Vector((0, -0.46, -0.2)) - a * 0.24, Vector((0, -0.46, -0.2)) + a * 0.82], 0.065, taper=[1.4, 0.7])
    tube(d, [(0, -0.42, -0.2), (0, -0.42, 0.42)], 0.07, taper=[1.3, 0.8])
    turn(g, (0, -0.36, -0.2), (0, -0.56, -0.2), [(0, 0.17), (0.6, 0.17), (1, 0.1)])
    # Кнопки и кольцо.
    turn(c, (0, 0, 1.05), (0, 0, 1.32), [(0, 0.17), (1, 0.17)])
    turn(red, (0, 0, 1.28), (0, 0, 1.6), [(0, 0.28), (0.15, 0.33), (0.8, 0.33), (1, 0.27)], 48, cut=lambda w, t: 1 - 0.06 * (int(w / TAU * 48 / 2) % 2))
    for s in (-1, 1):
        v = Vector((0.72 * s, 0, 0.7)).normalized()
        o = Vector((0, 0, -0.2))
        turn(c, o + v * 1.28, o + v * 1.5, [(0, 0.12), (1, 0.12)])
        turn(red if s > 0 else mat("2F8BFF", 0.25, lo="1A55E0"), o + v * 1.46, o + v * 1.68, [(0, 0.17), (0.2, 0.21), (0.8, 0.21), (1, 0.16)])
    tube(mat("FFFFFF", 0.1, glow=0.6, cavity=0, edge=0), [(-0.8 * math.cos(w), -0.42, -0.2 + 0.8 * math.sin(w)) for w in np.linspace(0.45, 1.1, 8)], 0.055, taper=[0.4, 1, 1, 1, 1, 1, 1, 0.4])


def swap():
    def arrow(m, m2, base):
        R1, R2, h = 1.55, 1.0, 0.36
        a0, a1 = base + 0.42, base + 2.4
        out = [(R1 * math.cos(w), R1 * math.sin(w)) for w in np.linspace(a0, a1, 20)]
        ins = [(R2 * math.cos(w), R2 * math.sin(w)) for w in np.linspace(a1, a0, 20)]
        mid = (R1 + R2) / 2
        head = [((R1 + h) * math.cos(a1), (R1 + h) * math.sin(a1)), (mid * math.cos(a1 + 0.62), mid * math.sin(a1 + 0.62)), ((R2 - h) * math.cos(a1), (R2 - h) * math.sin(a1))]
        pts = out + head + ins
        slab(m, pts, 0.42, 0.08, inset=-0.05)
        slab(m2, pts, 0.1, 0.06, (0, -0.32, 0), inset=0.1)

    arrow(mat("16A84A", 0.25, lo="067444", hi="34D65E", edge=0.6), mat("52F060", 0.18, lo="1CCB58", hi="C2FF74"), 0.1)
    arrow(mat("1C62E8", 0.25, lo="123AA8", hi="3E95FF", edge=0.6), mat("4CC0FF", 0.18, lo="2490FA", hi="B4F0FF"), 0.1 + math.pi)
    # Рыбка в середине.
    y = -0.42
    puff(mat("FF8A1F", 0.15, lo="F0501A", hi="FFC848"), dense(fishmark(0.82), 3), 0.34, (0.0, y, 0), center=(-0.14, 0))
    ray = mat("FFE27A", 0.3)
    fan(mat("FFC21F", 0.25, lo="FF8A18"), [((-0.24 + 0.12 * k, y - 0.02, 0.33), (-0.08 + 0.15 * k, y - 0.02, 0.66 - 0.05 * k)) for k in range(4)], None, 0.08, 0.035, mray=ray)
    tube(mat("D8441A", 0.3, edge=0), [(-0.28, y - 0.3, 0.26), (-0.19, y - 0.34, 0), (-0.28, y - 0.3, -0.26)], 0.04)
    eye((-0.46, y - 0.2, 0.1), 0.17, (-0.1, 0), "2C8CFF", (-0.2, -1, 0))


def gift():
    b, lid = mat("9A4DFF", 0.3, lo="5E1FD0", hi="C890FF"), mat("B56BFF", 0.28, lo="7A34EA", hi="E0B4FF")
    y, y2 = mat("FFCB24", 0.25, lo="F58A12", hi="FFF07A"), mat("F0900E", 0.3, lo="C8600A")
    box(b, (0, 0, -0.72), (1.12, 1.12, 0.8), bevel=0.1)
    box(lid, (0, 0, 0.24), (1.28, 1.28, 0.26), bevel=0.11)
    for a, s in (((0, 0, -0.72), (0.27, 1.17, 0.82)), ((0, 0, -0.72), (1.17, 0.27, 0.82)), ((0, 0, 0.25), (0.29, 1.33, 0.29)), ((0, 0, 0.25), (1.33, 0.29, 0.29))):
        box(y, a, s, bevel=0.05)
    dot = mat("E9CCFF", 0.35, cavity=0.2)
    for x in (-0.72, 0.72):  # узор: звёздочки на боках
        for z in (-0.4, -1.08):
            slab(dot, star(0.2, 0.09), 0.04, 0.02, (x, -1.13, z), inset=-0.015)
            slab(dot, star(0.2, 0.09), 0.04, 0.02, (1.13, x, z), (math.pi / 2, 0, math.pi / 2), inset=-0.015)
    # Бант.
    for s in (-1, 1):
        loop = [(0.0, 0.0), (0.45, 0.52), (0.95, 0.66), (1.12, 0.36), (0.85, 0.05), (0.4, -0.04)]
        pts = [(p.x * s, p.z) for p in smooth_path([(x, 0, z) for x, z in loop + loop[:1]], 40)][:-1]
        puff(y, pts, 0.36, (0.05 * s, -0.12, 0.62), center=(0.6 * s, 0.32))
        puff(y2, [((x - 0.62 * s) * 0.45 + 0.68 * s, (z - 0.32) * 0.45 + 0.34) for x, z in pts], 0.16, (0.05 * s, -0.4, 0.62), center=(0.68 * s, 0.34))
        slab(y, [(0, 0), (0.36 * s, -0.1), (0.72 * s, -0.42), (0.6 * s, -0.5), (0.5 * s, -0.66), (0.14 * s, -0.28)][:: -s], 0.08, 0.04, (0.02 * s, -0.95, 0.66), (math.pi / 2 - 0.5, 0, 0), inset=-0.03)
    ball(y, (0, -0.3, 0.72), (0.27, 0.27, 0.25))
    spark(white(), (-1.2, -1.2, 1.0), 0.32)
    tilt(0, 0, 24)


def power():
    skin = mat("FFB26B", 0.35, lo="E8743A", hi="FFDDA0", coat=0.45, edge=0.15, cavity=0.85)
    # Согнутая рука: плечо, бицепс, предплечье, кулак.
    fuse(skin, [((-0.02, -0.05, -0.05), (0.64, 0.5, 0.5)), ((0.1, 0.05, -0.85), (0.72, 0.42, 0.34))],
         [[((-1.15, 0, -0.72), 0.52), ((-0.5, 0, -0.55), 0.46), ((0.35, 0, -0.66), 0.42), ((0.92, 0, -0.66), 0.4)],
          [((0.92, 0, -0.66), 0.4), ((1.02, 0, -0.1), 0.42), ((0.94, 0, 0.42), 0.32), ((0.88, 0, 0.66), 0.27)]], 0.05, 7)
    fuse(skin, [((0.76, 0, 1.12), (0.44, 0.4, 0.4))], [[((0.86, 0, 0.75), 0.28), ((0.82, 0, 1.0), 0.32)]], 0.05, 5)
    for i in range(4):  # пальцы сжаты
        z = 1.4 - i * 0.2
        fuse(skin, [], [[((0.72, -0.3, z), 0.13), ((0.42, -0.34, z), 0.135), ((0.3, -0.1, z - 0.01), 0.13)]], 0.035, 4)
    fuse(skin, [], [[((0.98, -0.32, 0.98), 0.15), ((0.78, -0.48, 1.16), 0.145), ((0.55, -0.5, 1.2), 0.125)]], 0.035, 4)
    line = mat("C85A2A", 0.4, cavity=0, edge=0)
    tube(line, [(-0.52, -0.42, 0.22), (-0.3, -0.5, 0.0), (-0.32, -0.5, -0.22)], 0.035, taper=[0.4, 1, 0.3])
    tube(line, [(0.38, -0.46, 0.1), (0.52, -0.44, -0.16), (0.48, -0.42, -0.4)], 0.03, taper=[0.3, 1, 0.3])
    # Напульсник и рукав.
    red, wh = mat("FF3346", 0.45, lo="C2103C", hi="FF7A6E", coat=0.2), white()
    turn(red, (0.88, 0, 0.36), (0.88, 0, 0.8), [(0, 0.38), (0.15, 0.43), (0.85, 0.42), (1, 0.36)])
    turn(wh, (0.88, 0, 0.5), (0.88, 0, 0.66), [(0, 0.42), (0.2, 0.445), (0.8, 0.445), (1, 0.42)])
    slv = mat("2F7BFF", 0.45, lo="1743C8", hi="6FC0FF", coat=0.2)
    turn(slv, (-1.62, 0, -0.78), (-0.82, 0, -0.62), [(0, 0.5), (0.3, 0.62), (0.85, 0.63), (1, 0.56)])
    turn(gold(), (-0.98, 0, -0.65), (-0.8, 0, -0.615), [(0, 0.62), (0.3, 0.67), (0.7, 0.67), (1, 0.6)])
    e = mat("FFE23C", 0.15, lo="FFB414", hi="FFFFB0", glow=0.4)
    for x, z, k in ((-0.62, 0.82, 0.42), (-0.08, 1.1, 0.34), (-1.12, 0.42, 0.3)):  # всплески силы
        d = Vector((x + 0.0, 0, z + 0.25)).normalized()
        p = Vector((x, -0.1, z))
        tube(e, [p, p + d * k], 0.11, taper=[0.55, 1.1])


MAKE = {name: globals()[name] for names in ATLAS.values() for name in names if name in globals() and callable(globals()[name])}
MAKE["heart"], MAKE["star"] = heart_icon, star_icon

# --- Сцена и рендер ----------------------------------------------------------------------


def stage():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    G.id, G.hold = 0, False
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = int(os.environ.get("SAMPLES", "64"))
    sc.cycles.use_denoising = True
    sc.render.threads_mode, sc.render.threads = "FIXED", 8
    sc.render.resolution_x = sc.render.resolution_y = BIG
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    t = w.node_tree
    # Небо для отражений: сверху белое, по горизонту голубое, снизу тёмное.
    co, sep, ramp = t.nodes.new("ShaderNodeTexCoord"), t.nodes.new("ShaderNodeSeparateXYZ"), t.nodes.new("ShaderNodeValToRGB")
    span = t.nodes.new("ShaderNodeMapRange")
    span.inputs["From Min"].default_value = -1
    t.links.new(co.outputs["Generated"], sep.inputs[0])
    t.links.new(sep.outputs["Z"], span.inputs["Value"])
    t.links.new(span.outputs[0], ramp.inputs[0])
    e = ramp.color_ramp.elements
    e[0].color, e[1].color = (0.2, 0.22, 0.42, 1), (1, 1, 1, 1)
    e.new(0.48).color = (0.42, 0.5, 0.75, 1)
    e.new(0.56).color = (0.85, 0.93, 1, 1)
    bg = t.nodes["Background"]
    t.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.85
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.location = (-1.6, -9, 2.3)
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    for at, power_, size, color in (
        ((-4, -6, 6), 430, 2.5, (1, 0.96, 0.88)),
        ((5, -5, 1), 90, 4, (0.75, 0.85, 1)),
        ((3.5, 4.5, 4), 620, 2.5, (0.7, 0.88, 1)),
        ((-5, 3.5, 0), 260, 2.5, (1, 0.75, 0.9)),
    ):
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size, la.color = power_, size, color
        o = bpy.data.objects.new("l", la)
        o.location = at
        o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)


def frame():
    """Камера вплотную к фигуре: вместе с контуром она занимает клетку до полей."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    cam = bpy.context.scene.camera
    inv = np.array(cam.matrix_world.inverted())
    lo, hi = np.full(2, 1e9), np.full(2, -1e9)
    for o in bpy.context.scene.objects:
        if o.type in ("MESH", "CURVE"):
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            co = np.c_[co.reshape(-1, 3), np.ones(len(me.vertices))] @ (inv @ np.array(ev.matrix_world)).T
            lo, hi = np.minimum(lo, co[:, :2].min(0)), np.maximum(hi, co[:, :2].max(0))
            ev.to_mesh_clear()
    room = CELL - 2 * (MARGIN + RIM + EDGE + 0.5)
    cam.data.ortho_scale = float(max(hi - lo)) * CELL / room
    cam.location = cam.matrix_world @ Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, 0))


def ids_material():
    m = bpy.data.materials.new("ids")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    info, cam = t.nodes.new("ShaderNodeObjectInfo"), t.nodes.new("ShaderNodeCameraData")
    mix, em, out = t.nodes.new("ShaderNodeCombineColor"), t.nodes.new("ShaderNodeEmission"), t.nodes.new("ShaderNodeOutputMaterial")
    t.links.new(info.outputs["Object Index"], mix.inputs[0])
    t.links.new(cam.outputs["View Z Depth"], mix.inputs[1])
    t.links.new(mix.outputs[0], em.inputs[0])
    t.links.new(em.outputs[0], out.inputs[0])
    return m


def render(path, kind):
    sc = bpy.context.scene
    s = sc.render.image_settings
    s.file_format, s.color_mode, s.color_depth = kind, "RGBA", "32" if kind == "OPEN_EXR" else "8"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def spread(mask, r):
    """Расстояние до ближайшей точки маски (не дальше r) и её номер."""
    h, w = mask.shape
    cols = np.arange(w)
    left = np.where(mask, cols, -(10**6))
    left = np.maximum.accumulate(left, 1)
    right = np.where(mask, cols, 10**6)
    right = np.minimum.accumulate(right[:, ::-1], 1)[:, ::-1]
    near = np.where(cols - left <= right - cols, left, right)
    dx = np.minimum(np.abs(cols - near), 10**5).astype(np.float64)
    best = np.full((h, w), 1e10)
    at = np.zeros((h, w), np.int64)
    R = int(r) + 2
    for dy in range(-R, R + 1):
        a, b = max(0, -dy), min(h, h - dy)
        d = dx[a + dy : b + dy] ** 2 + dy * dy
        better = d < best[a:b]
        best[a:b][better] = d[better]
        idx = (np.arange(a + dy, b + dy)[:, None] * w + np.clip(near[a + dy : b + dy], 0, w - 1))
        at[a:b][better] = idx[better]
    return np.sqrt(best), at


def inner_lines(ids, r):
    """Тёмная линия на той детали, что лежит глубже: мелкие детали сверху не худеют."""
    num, z = np.round(ids[..., 0]), ids[..., 1]
    solid = ids[..., 3] > 0.5
    out = np.zeros(num.shape, np.float32)
    R = int(r) + 1
    for dy in range(-R, R + 1):
        for dx in range(-R, R + 1):
            k = min(1.0, r + 0.5 - math.hypot(dx, dy))
            if k <= 0 or (dx == 0 and dy == 0):
                continue
            n2, z2, s2 = (np.roll(np.roll(x, dy, 0), dx, 1) for x in (num, z, solid))
            hit = solid & s2 & (n2 != num) & (z2 < z - 0.004)
            out = np.maximum(out, hit * k)
    return out


def sticker(img, ids):
    """Линии между деталями, светлый кант, тёмный контур, уменьшение до клетки."""
    a = img[..., 3]
    rgb = img[..., :3].copy()
    grey = rgb @ np.array([0.3, 0.59, 0.11], np.float32)
    rgb = np.clip(grey[..., None] + (rgb - grey[..., None]) * 1.12, 0, 1)
    line = inner_lines(ids, LINE * UP)[..., None]
    rgb = rgb * (1 - line * 0.72) + (rgb * 0.18 + INK * 0.5) * line * 0.72
    d, at = spread(a > 0.5, (RIM + EDGE) * UP)
    near = rgb.reshape(-1, 3)[at.ravel()].reshape(rgb.shape)
    rim = np.clip(near * 0.35 + 0.65, 0, 1)
    k_rim = np.clip(RIM * UP + 0.5 - d, 0, 1)[..., None]
    k_edge = np.clip((RIM + EDGE) * UP + 0.5 - d, 0, 1)
    under = INK * (1 - k_rim) + rim * k_rim
    a3 = a[..., None]
    out = np.dstack([rgb * a3 + under * (1 - a3), np.maximum(k_edge, a)]).astype(np.float32)
    out = shrink(out, CELL, CELL)
    # Прозрачные точки — цвета контура: иначе в Roblox по краю белая кайма.
    out[out[..., 3] < 0.004] = (*INK, 0)
    return out


def draw(name):
    stage()
    MAKE[name]()
    frame()
    sc = bpy.context.scene
    os.makedirs(CELLS, exist_ok=True)
    tmp = os.path.join(CELLS, "_" + name)
    render(tmp + ".png", "PNG")
    img = pixels(tmp + ".png")
    bpy.context.view_layer.material_override = ids_material()
    sc.cycles.samples, sc.cycles.use_denoising = 1, False
    sc.cycles.pixel_filter_type = "BOX"
    sc.cycles.filter_width = 0.01
    render(tmp + ".exr", "OPEN_EXR")
    cell = sticker(img, pixels(tmp + ".exr"))
    for ext in (".png", ".exr"):
        os.remove(tmp + ext)
    save(cell, os.path.join(CELLS, name + ".png"))
    print("ICON", name, flush=True)


def over(cell, color):
    a = cell[..., 3:]
    return np.dstack([cell[..., :3] * a + np.array(color, np.float32) * (1 - a), np.ones(a.shape[:2], np.float32)])


def atlas():
    where = {}
    show = []
    for key, names in ATLAS.items():
        sheet = np.zeros((1024, 1024, 4), np.float32)
        sheet[..., :3] = INK
        for i, name in enumerate(names):
            path = os.path.join(CELLS, name + ".png")
            if not os.path.exists(path):
                print("НЕТ", name)
                continue
            cell = pixels(path)
            col, row = i % 4, i // 4
            sheet[1024 - (row + 1) * CELL : 1024 - row * CELL, col * CELL : (col + 1) * CELL] = cell
            where[name] = {"atlas": key, "x": col * CELL, "y": row * CELL}
            show.append(cell)
        save(sheet, os.path.join(HERE, f"icons3d_{key}.png"))
    with open(os.path.join(HERE, "icons3d.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(where, f, indent=1)
        f.write("\n")
    # Проверка мелкого вида: 48 точек на цветах кнопок игры, ниже — 30 точек.
    cols, step = 7, 60
    rows = math.ceil(len(show) / cols)
    small = np.ones((rows * (step + 40), cols * step, 4), np.float32)
    small[..., :3] = (0.1, 0.11, 0.16)
    colors = [(0.96, 0.12, 0.4), (0.4, 0.75, 0.98), (0.56, 0.2, 0.95), (0.1, 0.12, 0.18), (0.2, 0.75, 0.3), (0.98, 0.7, 0.2), (0.93, 0.93, 0.95)]
    for i, cell in enumerate(show):
        r, c = i // cols, i % cols
        for size, top in ((48, 4), (30, 62)):
            y = small.shape[0] - r * (step + 40) - top - size
            x = c * step + (step - size) // 2
            small[y - 3 : y + size + 3, x - 3 : x + size + 3, :3] = colors[(i + r) % len(colors)]
            small[y : y + size, x : x + size] = over(shrink(cell, size, size), colors[(i + r) % len(colors)])
    save(small, os.path.join(HERE, "icons3d_small.png"))
    print("АТЛАС", len(show))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else list(MAKE) + ["atlas"]
    for arg in args:
        atlas() if arg == "atlas" else draw(arg)
