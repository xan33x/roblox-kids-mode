"""Мультяшные 3D-значки интерфейса: один атлас 1024×1024, 4×4 клетки.

blender --background --factory-startup --python-exit-code 1 --python art/ui/icons.py

Каждый значок лепится из простых округлых форм, рендерится с прозрачным фоном, а тёмный
контур одинаковой толщины добавляется уже к картинке. Порядок клеток — список ICONS,
он же в src/client/Ui.luau (Ui.ICONS).
"""

import math
import os

import sys

import bpy
import numpy as np
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import CELL, atlas_save, outline, pixels, save, shrink  # noqa: E402

BIG = CELL * 3
ONLY = os.environ.get("ONLY", "").split(",") if os.environ.get("ONLY") else None


def lin(h):
    def f(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return tuple(f(int(h[i : i + 2], 16)) for i in (0, 2, 4)) + (1,)


def mat(color, rough=0.28, metal=0.0, glow=0.0):
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = lin(color)
    nt = m.node_tree
    geo, sep = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    span = nt.nodes.new("ShaderNodeMapRange")
    span.inputs["From Min"].default_value, span.inputs["From Max"].default_value = -1.6, 1.5
    ramp.color_ramp.elements[0].color = tuple(x**1.35 * 0.86 for x in c[:3]) + (1,)
    ramp.color_ramp.elements[1].color = tuple(min(1, x * 1.12 + 0.04) for x in c[:3]) + (1,)
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], span.inputs["Value"])
    nt.links.new(span.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = 0.6
    b.inputs["Coat Roughness"].default_value = 0.12
    if glow:
        b.inputs["Emission Color"].default_value = lin(color)
        b.inputs["Emission Strength"].default_value = glow
    return m


def done(o, m, bevel=0.0, smooth=True):
    o.data.materials.append(m)
    if bevel:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method = bevel, 6, "ANGLE"
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
        if bevel:
            o.modifiers.new("w", "WEIGHTED_NORMAL")
    return o


def ball(m, at=(0, 0, 0), s=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, location=at, rotation=rot)
    o = bpy.context.object
    o.scale = s
    return done(o, m)


def box(m, at=(0, 0, 0), s=(1, 1, 1), rot=(0, 0, 0), bevel=0.2):
    bpy.ops.mesh.primitive_cube_add(size=2, location=at, rotation=rot)
    o = bpy.context.object
    o.scale = s
    bpy.ops.object.transform_apply(location=False, rotation=False)
    return done(o, m, bevel)


def cyl(m, at=(0, 0, 0), r=1.0, h=1.0, rot=(0, 0, 0), bevel=0.08, r2=None, n=64):
    bpy.ops.mesh.primitive_cone_add(
        vertices=n, radius1=r, radius2=r if r2 is None else r2, depth=h, location=at, rotation=rot
    )
    return done(bpy.context.object, m, bevel)


def torus(m, at=(0, 0, 0), R=1.0, r=0.2, rot=(0, 0, 0), s=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=R, minor_radius=r, major_segments=72, minor_segments=20, location=at, rotation=rot
    )
    o = bpy.context.object
    o.scale = s
    return done(o, m)


def tube(m, pts, r, closed=False, taper=None):
    c = bpy.data.curves.new("c", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps = "3D", r, 8, True
    s = c.splines.new("BEZIER")
    s.bezier_points.add(len(pts) - 1)
    for i, (p, q) in enumerate(zip(s.bezier_points, pts)):
        p.co = q
        p.handle_left_type = p.handle_right_type = "AUTO"
        p.radius = taper[i] if taper else 1
    s.use_cyclic_u = closed
    o = bpy.data.objects.new("c", c)
    bpy.context.collection.objects.link(o)
    c.materials.append(m)
    return o


def slab(m, pts, depth=0.5, bevel=0.12, at=(0, 0, 0), rot=(math.pi / 2, 0, 0)):
    """Плоская фигура по контуру (x, y), толщиной depth, с мягкими краями."""
    c = bpy.data.curves.new("s", "CURVE")
    c.dimensions, c.fill_mode = "2D", "BOTH"
    c.extrude, c.bevel_depth, c.bevel_resolution = depth / 2, bevel, 6
    s = c.splines.new("POLY")
    s.points.add(len(pts) - 1)
    for p, q in zip(s.points, pts):
        p.co = (*q, 0, 1)
    s.use_cyclic_u = True
    o = bpy.data.objects.new("s", c)
    bpy.context.collection.objects.link(o)
    o.location, o.rotation_euler = at, rot
    c.materials.append(m)
    return o


def star(R, r, n=5, turn=math.pi / 2):
    return [
        ((R if i % 2 == 0 else r) * math.cos(turn + i * math.pi / n), (R if i % 2 == 0 else r) * math.sin(turn + i * math.pi / n))
        for i in range(2 * n)
    ]


X90 = (math.pi / 2, 0, 0)

# --- Значки. Камера смотрит вдоль +Y, вверх — Z, фигура примерно в кубе ±1,6. ---


def coin():
    g, d = mat("FFC928", 0.22, 0.25), mat("FFE68A", 0.25, 0.2)
    cyl(g, r=1.5, h=0.5, rot=X90, bevel=0.14)
    torus(d, at=(0, -0.24, 0), R=1.22, r=0.13, rot=X90)
    slab(d, star(0.78, 0.36), 0.24, 0.06, at=(0, -0.3, -0.03))


def cash():
    g, d, w, p = mat("3FD467"), mat("1F9E4B"), mat("FFE9A8"), mat("C9F7CF")
    tilt = (0.62, 0, 0.32)
    m = Euler(tilt).to_matrix()
    for i in range(3):  # пачка: три толстых слоя, у верхнего — рамка и медальон
        box(d if i == 1 else g, at=m @ Vector((0.05 * i, 0.03 * i, -0.62 + 0.44 * i)), s=(1.55, 0.98, 0.2), rot=tilt, bevel=0.12)
    top = 0.48
    box(p, at=m @ Vector((0.1, 0.06, top)), s=(1.3, 0.74, 0.03), rot=tilt, bevel=0.03)
    box(g, at=m @ Vector((0.1, 0.06, top + 0.02)), s=(1.18, 0.62, 0.03), rot=tilt, bevel=0.03)
    box(w, at=m @ Vector((-0.42, 0.05, -0.12)), s=(0.3, 1.04, 0.68), rot=tilt, bevel=0.08)
    y, l = mat("FFC21F", 0.2, 0.25), mat("FFE98C", 0.22, 0.2)
    for x, z, k in ((0.72, -0.72, 0.8), (1.42, -0.2, 0.58)):
        at = Vector((x, -1.35, z))
        cyl(y, at=at, r=k, h=0.3, rot=(1.45, 0, 0.12), bevel=0.09)
        torus(l, at=at + Vector((0, -0.15, 0.01)), R=k * 0.8, r=0.07, rot=(1.45, 0, 0.12))
        slab(l, star(k * 0.5, k * 0.24), 0.12, 0.04, at=at + Vector((0, -0.2, 0)), rot=(1.45, 0, 0.12))


def dumbbell():
    r, r2, m = mat("FF5D5D"), mat("E03B4F"), mat("DCE6F5", 0.2, 0.5)
    o = (0, math.radians(58), 0)
    ax = Vector((math.sin(o[1]), 0, math.cos(o[1])))
    cyl(m, r=0.2, h=3.0, rot=o, bevel=0.05)
    for s in (-1, 1):
        cyl(r, at=ax * 0.82 * s, r=0.98, h=0.46, rot=o, bevel=0.15)
        cyl(r2, at=ax * 1.24 * s, r=0.68, h=0.4, rot=o, bevel=0.13)


def anchor():
    b, w = mat("2F9BFF"), mat("FFE2B0", 0.55)
    cyl(b, at=(0, 0, 0.05), r=0.24, h=2.3, bevel=0.08)
    torus(b, at=(0, 0, 1.3), R=0.34, r=0.17, rot=X90)
    box(b, at=(0, 0, 0.72), s=(0.86, 0.19, 0.19), bevel=0.14)
    pts = [(1.25 * math.sin(a), 0, -0.05 - 1.1 * math.cos(a)) for a in np.linspace(-1.35, 1.35, 9)]
    tube(b, pts, 0.26)
    for s in (-1, 1):
        cyl(b, at=(1.24 * s, 0, 0.05), r=0.5, h=0.72, rot=(0, -0.2 * s, 0), r2=0.04, bevel=0.05, n=32)
    # Канат обвивает веретено.
    rope = [(0.36 * math.cos(t), 0.36 * math.sin(t), 0.45 - t * 0.075) for t in np.linspace(0, 4.6 * math.pi, 40)]
    tube(w, rope, 0.1)


def rod():
    w, g, m, r = mat("FFA629"), mat("5B3420", 0.5), mat("E4ECFA", 0.18, 0.4), mat("FF4340")
    tube(w, [(-1.25, 0, -1.25), (-0.2, 0, -0.12), (0.75, 0, 1.0), (1.42, 0, 1.32)], 0.23, taper=[1.35, 1.1, 0.75, 0.5])
    tube(g, [(-1.5, 0, -1.52), (-0.82, 0, -0.79)], 0.36)
    for x, z in ((-0.05, 0.06), (0.62, 0.86)):
        torus(m, at=(x, 0, z), R=0.24, r=0.08, rot=(0, math.radians(42), 0))
    cyl(m, at=(-0.28, -0.42, -0.8), r=0.6, h=0.5, rot=X90, bevel=0.14)
    cyl(r, at=(-0.28, -0.72, -0.8), r=0.34, h=0.2, rot=X90, bevel=0.08)
    ball(m, at=(-0.28, -0.86, -0.8), s=(0.13, 0.1, 0.13))
    tube(mat("FFFFFF"), [(1.4, 0, 1.28), (1.38, 0, 0.6), (1.36, 0, -0.05)], 0.065)
    ball(r, at=(1.36, 0, -0.45), s=(0.46, 0.46, 0.46))
    ball(mat("FFFFFF"), at=(1.36, -0.03, -0.62), s=(0.465, 0.465, 0.3))


def book():
    c, d, p = mat("8B52FF"), mat("6A33E0"), mat("FFF6DC")
    y, t = mat("FFC21F", 0.2, 0.25), mat("35D6E8")
    a = (0, 0, -0.32)
    m = Euler(a).to_matrix()
    box(d, at=(0, 0.1, 0), s=(1.2, 0.42, 1.46), rot=a, bevel=0.18)
    box(p, at=m @ Vector((0.12, 0.02, 0)), s=(1.16, 0.32, 1.3), rot=a, bevel=0.05)
    box(c, at=m @ Vector((0, -0.38, 0)), s=(1.22, 0.12, 1.48), rot=a, bevel=0.11)
    front = (math.pi / 2, 0, -0.32)
    for sx in (-1, 1):  # золотые уголки
        for sz in (-1, 1):
            k = [(0, 0), (-0.5 * sx, 0), (0, -0.5 * sz)]
            slab(y, k if sx * sz > 0 else k[::-1], 0.1, 0.05, at=m @ Vector((1.1 * sx, -0.52, 1.36 * sz)), rot=front)
    cyl(y, at=m @ Vector((0, -0.5, 0.1)), r=0.82, h=0.16, rot=front, bevel=0.06)
    cyl(d, at=m @ Vector((0, -0.58, 0.1)), r=0.66, h=0.1, rot=front, bevel=0.03)
    ball(t, at=m @ Vector((-0.1, -0.68, 0.1)), s=(0.42, 0.14, 0.28), rot=a)
    slab(t, [(0, 0), (0.34, 0.28), (0.34, -0.28)], 0.12, 0.06, at=m @ Vector((0.2, -0.68, 0.1)), rot=front)
    ball(mat("FFFFFF"), at=m @ Vector((-0.28, -0.81, 0.16)), s=(0.09, 0.05, 0.09))
    slab(mat("FF4D6D"), [(-0.17, 0), (0.17, 0), (0.17, -0.62), (0, -0.44), (-0.17, -0.62)], 0.08, 0.03, at=m @ Vector((0.72, -0.2, -1.35)), rot=front)


def fish():
    o, w, k, y = mat("FF8A24"), mat("FFF4E0"), mat("10163A", 0.1), mat("FFC93A")
    ball(o, at=(-0.2, 0, 0), s=(1.28, 0.74, 0.98))
    ball(w, at=(-0.3, -0.14, -0.36), s=(1.02, 0.64, 0.6))
    for x, rr in ((0.12, 0.98), (0.62, 0.72)):  # белые полоски
        torus(w, at=(x, 0, 0), R=rr * 0.93, r=0.1, rot=(0, math.pi / 2, 0), s=(1, 0.76, 1))
    for s in (-1, 1):
        ball(y, at=(1.35, 0, 0.5 * s), s=(0.62, 0.16, 0.34), rot=(0, -0.72 * s, 0))
    ball(y, at=(-0.1, 0, 1.0), s=(0.62, 0.15, 0.36), rot=(0, 0.18, 0))
    ball(y, at=(0.12, -0.72, -0.28), s=(0.42, 0.14, 0.24), rot=(0, 0.5, 0))
    ball(mat("FFFFFF"), at=(-0.78, -0.52, 0.28), s=(0.4, 0.22, 0.42))
    ball(k, at=(-0.86, -0.7, 0.26), s=(0.25, 0.12, 0.28))
    ball(mat("FFFFFF", glow=1), at=(-0.95, -0.81, 0.38), s=(0.09, 0.05, 0.09))
    ball(mat("FF7F8F"), at=(-0.62, -0.68, -0.22), s=(0.17, 0.06, 0.11))
    tube(k, [(-1.32, -0.42, -0.2), (-1.18, -0.56, -0.32), (-0.98, -0.64, -0.3)], 0.045)


def flame():
    def drop(k, w):
        out = []
        for i in range(48):
            t = i / 48 * 2 * math.pi
            y = -math.cos(t)
            x = math.sin(t) * (1 - (y + 1) / 2) ** 0.62 * 1.35
            out.append((x * w + 0.16 * k * max(0, y) ** 2, y * 1.5 * k))
        return out

    slab(mat("FF5A2E", glow=0.15), drop(1, 0.95), 0.5, 0.2)
    slab(mat("FFA22E", glow=0.2), drop(0.68, 0.66), 0.4, 0.14, at=(0, -0.42, -0.42))
    slab(mat("FFE76A", glow=0.3), drop(0.38, 0.4), 0.3, 0.1, at=(0, -0.72, -0.78))


def clover():
    g, d = mat("35D15A"), mat("9BF29A")
    heart = []
    for i in range(48):
        if i in (0, 1, 47, 24):  # острые точки сердечка дают шипы на фаске
            continue
        t = i / 48 * 2 * math.pi
        heart.append((0.052 * 16 * math.sin(t) ** 3, 0.052 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) + 0.9))
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        slab(g, [(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)) for x, y in heart], 0.3, 0.17, at=(0, 0, 0.25))
        u = Vector((-math.sin(a), 0, math.cos(a)))
        tube(d, [Vector((0, -0.33, 0.25)) + u * 0.25, Vector((0, -0.35, 0.25)) + u * 0.95], 0.06)
    tube(mat("1F9E4B"), [(0, 0.12, 0.1), (0.12, 0.12, -0.8), (0.55, 0.12, -1.55)], 0.17)


def trophy():
    g, d = mat("FFC928", 0.2, 0.3), mat("FFE68A", 0.25, 0.2)
    cyl(g, at=(0, 0, 0.62), r=0.62, r2=1.02, h=1.3, bevel=0.12)
    torus(d, at=(0, 0, 1.24), R=0.98, r=0.12)
    for s in (-1, 1):
        torus(g, at=(0.98 * s, 0, 0.72), R=0.42, r=0.12, rot=X90)
    cyl(g, at=(0, 0, -0.35), r=0.2, h=0.8, bevel=0.04)
    cyl(d, at=(0, 0, -0.75), r=0.5, h=0.22, bevel=0.08)
    box(mat("7A4B2B"), at=(0, 0, -1.15), s=(0.82, 0.6, 0.3), bevel=0.12)
    slab(d, star(0.42, 0.2), 0.16, 0.05, at=(0, -0.95, 0.66), rot=(math.pi / 2 - 0.25, 0, 0))


def lock():
    y, m, k = mat("FFC23B", 0.25, 0.15), mat("D5DEEE", 0.2, 0.5), mat("3A2A1C")
    tube(m, [(-0.62, 0, -0.1), (-0.62, 0, 0.75), (0, 0, 1.35), (0.62, 0, 0.75), (0.62, 0, -0.1)], 0.2)
    box(y, at=(0, 0, -0.55), s=(1.1, 0.5, 0.88), bevel=0.26)
    ball(k, at=(0, -0.5, -0.42), s=(0.24, 0.1, 0.24))
    box(k, at=(0, -0.5, -0.75), s=(0.1, 0.08, 0.3), bevel=0.06)


def hand():
    w, c = mat("FFFFFF", 0.4), mat("4C9BFF")
    tube(w, [(-0.25, 0, -0.2), (-0.25, 0, 0.6), (-0.25, 0, 1.35)], 0.34)
    ball(w, at=(-0.25, 0, 1.35), s=(0.34, 0.34, 0.34))
    box(w, at=(0.18, 0, -0.45), s=(0.82, 0.42, 0.62), bevel=0.36)
    for i, (x, z) in enumerate(((0.34, 0.22), (0.72, 0.08))):
        ball(w, at=(x, -0.22, z), s=(0.31, 0.36, 0.36))
    ball(w, at=(0.98, -0.12, -0.22), s=(0.27, 0.33, 0.33))
    tube(w, [(-0.45, -0.1, -0.75), (-0.98, -0.2, -0.3), (-1.12, -0.2, 0.12)], 0.27)
    ball(w, at=(-1.12, -0.2, 0.12), s=(0.27, 0.27, 0.27))
    box(c, at=(0.18, 0, -1.28), s=(0.86, 0.48, 0.28), bevel=0.2)


def bolt():
    slab(
        mat("FFD52E", glow=0.12),
        [(0.35, 1.5), (-0.95, -0.15), (-0.12, -0.15), (-0.5, -1.5), (0.98, 0.35), (0.12, 0.35), (0.85, 1.5)],
        0.5,
        0.16,
    )


def bag():
    r, d, w = mat("FF6B9A"), mat("E84A80"), mat("FFFFFF")
    box(r, at=(0, 0, -0.4), s=(1.2, 0.55, 1.0), bevel=0.24)
    box(d, at=(0, -0.02, 0.42), s=(1.24, 0.6, 0.2), bevel=0.12)
    tube(w, [(-0.5, -0.1, 0.5), (-0.45, -0.1, 1.15), (0, -0.1, 1.42), (0.45, -0.1, 1.15), (0.5, -0.1, 0.5)], 0.13)
    slab(w, star(0.5, 0.24), 0.16, 0.06, at=(0, -0.6, -0.5))


def gem():
    c = mat("59DCFF", 0.08)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=1.45, radius2=0.02, depth=1.6, location=(0, 0, -0.55), rotation=(math.pi, 0, 0.39))
    done(bpy.context.object, c, 0.05, False)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=1.45, radius2=0.85, depth=0.62, location=(0, 0, 0.56), rotation=(0, 0, 0.39))
    done(bpy.context.object, mat("A6F0FF", 0.08), 0.05, False)


def crown():
    g, r = mat("FFC928", 0.2, 0.3), mat("FF4D6D", 0.1)
    slab(g, [(-1.3, -0.75), (-1.45, 0.75), (-0.68, 0.05), (0, 1.15), (0.68, 0.05), (1.45, 0.75), (1.3, -0.75)], 0.5, 0.14)
    for x, z in ((-1.45, 0.9), (0, 1.32), (1.45, 0.9)):
        ball(g, at=(x, 0, z), s=(0.24, 0.24, 0.24))
    for x in (-0.75, 0, 0.75):
        ball(r, at=(x, -0.4, -0.42), s=(0.2, 0.14, 0.22))


ICONS = [coin, cash, dumbbell, anchor, rod, book, fish, flame, clover, trophy, lock, hand, bolt, bag, gem, crown]


def frame():
    """Камера вплотную к фигуре: все значки занимают клетку одинаково."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    cam = bpy.context.scene.camera
    inv = cam.matrix_world.inverted()
    pts = []
    for o in bpy.context.scene.objects:
        if o.type in ("MESH", "CURVE"):
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            pts += [inv @ (o.matrix_world @ v.co) for v in me.vertices]
            ev.to_mesh_clear()
    xs, ys = [p.x for p in pts], [p.y for p in pts]
    cam.data.ortho_scale = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.12
    cam.location = cam.matrix_world @ Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0))


def stage():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = BIG
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.86, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.95
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type, cam.data.ortho_scale = "ORTHO", 4.1
    cam.location = (-1.6, -9, 2.3)
    cam.rotation_euler = (Vector((0, 0, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    for at, power, size in (((-4, -5, 6), 400, 3), ((5, -3, 2), 90, 4), ((1.5, 5, 5), 460, 3)):
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size = power, size
        o = bpy.data.objects.new("l", la)
        o.location = at
        o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)


cells = []
for make in ICONS:
    if ONLY and make.__name__ not in ONLY:
        continue
    stage()
    make()
    frame()
    path = os.path.join(HERE, "_tmp.png")
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    cells.append(outline(pixels(path), 21))
    os.remove(path)
    print("ICON", make.__name__, flush=True)
atlas_save(cells, os.path.join(os.environ.get("OUT", HERE), "try.png" if ONLY else "icons.png"))
# Мелкая копия, клетки по 96: Roblox при уменьшении берёт картинку вдвое меньше, поэтому
# значку 48 и 24 точки нужен свой точный размер (Ui.socket).
if not ONLY:
    small = np.zeros((384, 384, 4), np.float32)
    small[..., :3] = np.array([27, 35, 72]) / 255
    for i, cell in enumerate(cells):
        row, col = 3 - i // 4, i % 4
        small[row * 96 : row * 96 + 96, col * 96 : col * 96 + 96] = shrink(cell, 96, 96)
    save(small, os.path.join(HERE, "icons_small.png"))
