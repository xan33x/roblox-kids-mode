"""Простые фигуры для моделей без текстур: цвет и материал каждой детали задаёт игра.
Координаты — в осях игры: Y вверх, перёд смотрит в −Z. Общее для social.py и lures.py."""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
material = bpy.data.materials.new("Plain")


def spot(x, y, z):
    """Оси игры (Y вверх, −Z вперёд) → оси Blender."""
    return Vector((x, -z, y))


def mesh_of(verts, faces):
    mesh = bpy.data.meshes.new("m")
    mesh.from_pydata([spot(*v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def bevel(mesh, width, segments=2):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.bevel(bm, geom=[*bm.edges], offset=width, segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def box(size, at, turn=0.0, soft=0.06, axis="z"):
    """Брусок; turn — поворот в градусах вокруг оси игры axis."""
    x, y, z = (s / 2 for s in size)
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    verts = []
    for px, py, pz in ((a, b, d) for a in (-x, x) for b in (-y, y) for d in (-z, z)):
        if axis == "z":
            px, py = px * c - py * s, px * s + py * c
        elif axis == "y":
            px, pz = px * c + pz * s, -px * s + pz * c
        else:
            py, pz = py * c - pz * s, py * s + pz * c
        verts.append((px + at[0], py + at[1], pz + at[2]))
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return bevel(mesh_of(verts, faces), soft) if soft else mesh_of(verts, faces)


def lathe(profile, sides=28, at=(0, 0, 0)):
    """Точёная фигура: профиль — пары (радиус, высота) снизу вверх."""
    verts, faces = [], []
    for r, y in profile:
        for k in range(sides):
            a = math.tau * k / sides
            verts.append((math.cos(a) * r + at[0], y + at[1], math.sin(a) * r + at[2]))
    n = len(profile)
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces.append(tuple(range(sides)))
    faces.append(tuple(range((n - 1) * sides, n * sides)))
    return mesh_of(verts, faces)


def torus(r, thick, at, sides=24, ring=8):
    verts, faces = [], []
    for k in range(sides):
        a = math.tau * k / sides
        for j in range(ring):
            b = math.tau * j / ring
            q = r + math.cos(b) * thick
            verts.append((math.cos(a) * q + at[0], math.sin(b) * thick + at[1], math.sin(a) * q + at[2]))
    for k in range(sides):
        for j in range(ring):
            faces.append((k * ring + j, k * ring + (j + 1) % ring, ((k + 1) % sides) * ring + (j + 1) % ring, ((k + 1) % sides) * ring + j))
    return mesh_of(verts, faces)


def sphere(r, at, squash=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=r)
    obj = bpy.context.object
    mesh = obj.data
    bpy.data.objects.remove(obj)
    mesh.transform(Matrix.Translation(spot(*at)) @ Matrix.Diagonal((1, 1, squash, 1)))
    return mesh


def gem(r, at, out):
    """Огранённый камень, смотрит вдоль out (оси игры)."""
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=r, radius2=r * 0.55, depth=r * 0.7)
    obj = bpy.context.object
    mesh = obj.data
    bpy.data.objects.remove(obj)
    turn = spot(*out).to_track_quat("Z", "Y").to_matrix().to_4x4()
    mesh.transform(Matrix.Translation(spot(*at)) @ turn)
    return mesh


def heart(size, depth, at, around=56, rings=9):
    """Пухлое сердце лицом вдоль Z."""
    outline = []
    for k in range(around):
        t = math.tau * k / around
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        outline.append((x / 17, (y + 2.5) / 17))
    verts, faces = [], []
    for i in range(rings + 1):
        p = -math.pi / 2 + math.pi * i / rings
        q, z = math.cos(p) ** 0.72 if 0 < i < rings else 0, math.sin(p)
        for x, y in outline:
            verts.append((x * q * size + at[0], y * q * size + at[1], z * depth + at[2]))
    for i in range(rings):
        for k in range(around):
            j = (k + 1) % around
            faces.append((i * around + k, i * around + j, (i + 1) * around + j, (i + 1) * around + k))
    return mesh_of(verts, faces)


def part(name, meshes, angle=35):
    bm = bmesh.new()
    for mesh in meshes:
        bm.from_mesh(mesh)
    whole = bpy.data.meshes.new(name)
    bm.to_mesh(whole)
    bm.free()
    whole.materials.append(material)
    whole.shade_smooth()
    whole.set_sharp_from_angle(angle=math.radians(angle))
    obj = bpy.data.objects.new(name, whole)
    scene.collection.objects.link(obj)
    return obj


def ball(r, at, squash=1.0, segments=28, rings=18, scale=(1, 1, 1)):
    """Гладкий шар; scale — растяжение по осям игры."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=r)
    obj = bpy.context.object
    mesh = obj.data
    bpy.data.objects.remove(obj)
    mesh.transform(Matrix.Translation(spot(*at)) @ Matrix.Diagonal((scale[0], scale[2], scale[1] * squash, 1)))
    return mesh


def cone(r, h, at, out=(0, 1, 0), sides=12, tip=0.02, bend=(0, 0, 0), steps=1):
    """Шип, рог или веточка: основание в at, растёт вдоль out; bend сгибает к концу."""
    pts = []
    way = Vector(out).normalized()
    for i in range(steps + 1):
        u = i / steps
        pts.append(Vector(at) + way * h * u + Vector(bend) * u * u)
    return tube(pts, lambda u: r + (tip - r) * u, sides)


def tube(points, radius, sides=10, twist=0.0):
    """Труба вдоль точек; radius(u) — толщина на доле длины, может вернуть пару (вширь, ввысь)."""
    verts, faces = [], []
    n = len(points)
    pts = [Vector(p) for p in points]
    ref = None
    for i, p in enumerate(pts):
        way = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        if ref is None:
            ref = Vector((1, 0, 0)) if abs(way.x) < 0.8 else Vector((0, 0, 1))
        side = (ref - way * ref.dot(way)).normalized()
        ref = side
        up = way.cross(side)
        r = radius(i / (n - 1))
        wide, high = r if isinstance(r, tuple) else (r, r)
        for k in range(sides):
            a = math.tau * k / sides + twist * i
            verts.append(tuple(p + side * math.cos(a) * wide + up * math.sin(a) * high))
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces.append(tuple(range(sides)))
    faces.append(tuple(range((n - 1) * sides, n * sides)))
    return mesh_of(verts, faces)


def curve(points, steps=5):
    """Гладкая кривая Катмулла — Рома через точки."""
    p = [Vector(v) for v in points]
    p = [p[0] * 2 - p[1], *p, p[-1] * 2 - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            a, b, c, d = p[i - 1 : i + 3]
            out.append(0.5 * (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t**3))
    out.append(p[-2])
    return out


def around(count, make, phase=0.0):
    """Детали по кругу вокруг вертикали: make(угол, номер)."""
    return [make(math.tau * k / count + phase, k) for k in range(count)]


def flat(outline, thick, at, right, up):
    """Плоская фигура толщиной thick: контур (x, y) в осях right, up вокруг точки at."""
    right, up = Vector(right).normalized(), Vector(up).normalized()
    out = right.cross(up)
    verts = [tuple(Vector(at) + right * x + up * y + out * z) for z in (thick / 2, -thick / 2) for x, y in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(range(n, 2 * n))] + [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)]
    return mesh_of(verts, faces)
