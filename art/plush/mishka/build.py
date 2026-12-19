"""Мишка-Глазурька: сборка модели, экспорт GLB и рендеры.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/plush/mishka/build.py
SKIP_RENDER=1 — только модель, без рендеров.
Мишка смотрит в сторону -Y, вверх — Z.
"""

import math
import os
import subprocess

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.dirname(os.path.abspath(__file__))

COLORS = {
    "Main": "#F96D9F",  # мех: розовый потемнее
    "Light": "#FFC4DA",  # мордочка, ушки, сердечки, хвостик
    "Nose": "#8A5BE0",  # носик: сиреневый леденец
    "Claw": "#FFF6EE",
    "Mouth": "#A8325F",
    "Eye": "#35142B",
    "Shine": "#FFFFFF",
    "Glaze": "#FFF3E2",  # глазурь: ванильная
    "ConfettiYellow": "#FFD23F",
    "ConfettiMint": "#3FE0B0",
    "ConfettiBlue": "#45B8FF",
    "ConfettiLilac": "#A56BFF",
    "ConfettiOrange": "#FF9A3D",
}
# Три цвета одной модели: в игре перекрашивается только часть Glaze.
GLAZE_VARIANTS = {"vanilla": "#FFF3E2", "mint": "#A8F0DA", "lilac": "#CDB2FF"}
GLOSSY = {"Nose", "Eye", "Claw", "Glaze"}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
Z = Vector((0, 0, 1))
FRONT = Vector((0, -1, 0))


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgba(hex_color):
    return (*(linear(int(hex_color[i : i + 2], 16) / 255) for i in (1, 3, 5)), 1)


MATS = {}
for mat_name, hex_color in COLORS.items():
    m = bpy.data.materials.new(mat_name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba(hex_color)
    bsdf.inputs["Roughness"].default_value = 0.15 if mat_name in GLOSSY else 0.6
    if mat_name == "Shine":
        bsdf.inputs["Emission Color"].default_value = (1, 1, 1, 1)
        bsdf.inputs["Emission Strength"].default_value = 1
    MATS[mat_name] = m


def make(name, verts, faces, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.materials.append(MATS[mat])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


def basis(n, up):
    """Матрица 3x3: x — вправо, y — вверх, z — наружу."""
    n = n.normalized()
    right = up.cross(n).normalized()
    return Matrix((right, n.cross(right), n)).transposed()


def ellipsoid(name, center, scale, mat, rot=None, seg=24, rings=12):
    rot = rot or Matrix.Identity(3)
    center = Vector(center)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    verts = [center + rot @ Vector([v.co[i] * scale[i] for i in range(3)]) for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return make(name, verts, faces, mat)


def capsule(a, b, ra, rb, steps=8):
    a, b = Vector(a), Vector(b)
    for i in range(steps + 1):
        t = i / steps
        r = ra + (rb - ra) * t
        ellipsoid("_part", a.lerp(b, t), (r, r, r), "Main")


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = name
    return objs[0]


def bvh(o):
    return BVHTree.FromPolygons(
        [v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons]
    )


def project(tree, p, n):
    hit = tree.ray_cast(p + n * 1.5, -n)[0]
    return hit if hit is not None else tree.find_nearest(p)[0]


def heart_outline(count=36):
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append(Vector((x / 16, (y + 2) / 16)))
    for _ in range(6):  # скругляем острый кончик
        pts = [(pts[i - 1] + pts[i] * 2 + pts[(i + 1) % count]) / 4 for i in range(count)]
    return pts


def puff(name, tree, origin, rot, outline, height, mat, rings=6):
    """Выпуклая нашивка, которая повторяет форму поверхности под ней."""
    n = rot.col[2]
    count = len(outline)

    def place(q, r):
        p = origin + rot.col[0] * q.x + rot.col[1] * q.y
        return project(tree, p, n) + n * (height * (1 - r**2) ** 0.55 - 0.012)

    verts = [place(Vector((0, 0)), 0)]
    faces = []
    for k in range(1, rings + 1):
        r = math.sin(k / rings * math.pi / 2)
        verts += [place(q * r, r) for q in outline]
    for i in range(count):
        j = (i + 1) % count
        faces.append((0, 1 + i, 1 + j))
        for k in range(rings - 1):
            a, b = 1 + k * count, 1 + (k + 1) * count
            faces.append((a + i, b + i, b + j, a + j))
    return make(name, verts, faces, mat)


def heart_solid(name, center, rot, size, depth, mat, rings=8):
    """Объёмное пухлое сердечко."""
    outline = heart_outline()
    count = len(outline)
    center = Vector(center)
    verts, faces = [], []
    for side in (1, -1):
        base = len(verts)
        verts.append(center + rot.col[2] * depth * side)
        for k in range(1, rings + 1):
            r = math.sin(k / rings * math.pi / 2)
            h = depth * side * max(0, 1 - r**2) ** 0.5
            verts += [center + rot @ Vector((q.x * r * size, q.y * r * size, h)) for q in outline]
        for i in range(count):
            j = (i + 1) % count
            faces.append((base, base + 1 + i, base + 1 + j))
            for k in range(rings - 1):
                a, b = base + 1 + k * count, base + 1 + (k + 1) * count
                faces.append((a + i, b + i, b + j, a + j))
    o = make(name, verts, faces, mat)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return o


def stroke(name, tree, points, radius, mat="Mouth"):
    """Вышитая линия на мордочке. Точки — (x, z)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 1
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, (x, z) in enumerate(points):
        sp.points[i].co = (*(project(tree, Vector((x, -1, z)), FRONT) + FRONT * 0.006), 1)
    o = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(o)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    me.materials.clear()
    me.materials.append(MATS[mat])
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bind(o, weights):
    """Привязка к костям: weights(точка) -> {кость: вес}, не больше 4 костей на вершину."""
    for v in o.data.vertices:
        top = sorted(weights(v.co).items(), key=lambda kv: -kv[1])[:4]
        top = [(bone, w) for bone, w in top if w > 0.02]
        total = sum(w for _, w in top)
        for bone, w in top:
            group = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
            group.add([v.index], w / total, "REPLACE")


def hair_weights(p):
    k = smooth(3.08, 3.3, p.z)
    return {"Head": 1 - k, "Hair": k}


# --- Тело: простые формы сливаются в одну мягкую фигуру ---------------------
ellipsoid("_part", (0, 0.02, 0.92), (0.82, 0.72, 0.86), "Main", seg=40, rings=24)
ellipsoid("_part", (0, -0.05, 2.2), (0.98, 0.84, 0.84), "Main", seg=40, rings=24)

FEET, HANDS = {}, {}
for s, side in ((-1, "R"), (1, "L")):
    ellipsoid("_part", (s * 0.71, -0.04, 2.88), (0.35, 0.2, 0.35), "Main")
    capsule((s * 0.42, -0.3, 0.4), (s * 0.6, -0.95, 0.4), 0.36, 0.32)
    foot_rot = basis(Vector((s * 0.12, -1, 0.12)), Z)
    foot = Vector((s * 0.62, -1.06, 0.45))
    ellipsoid("_part", foot, (0.4, 0.44, 0.24), "Main", foot_rot)
    FEET[side] = (foot, foot_rot)

    shoulder, hand = Vector((s * 0.6, -0.12, 1.4)), Vector((s * 1.24, -0.32, 1.46))
    capsule(shoulder, hand, 0.27, 0.25)
    along = (hand - shoulder).normalized()
    hand_rot = basis(FRONT - along * FRONT.dot(along), along)
    ellipsoid("_part", hand, (0.3, 0.32, 0.23), "Main", hand_rot)
    HANDS[side] = (hand, hand_rot)

body = join([o for o in scene.objects if o.name.startswith("_part")], "Body")
for kind, opts in (
    ("REMESH", {"mode": "VOXEL", "voxel_size": 0.035, "use_smooth_shade": True}),
    ("SMOOTH", {"factor": 0.5, "iterations": 14}),
    ("DECIMATE", {"ratio": 0.1}),
):
    mod = body.modifiers.new(kind, kind)
    for key, value in opts.items():
        setattr(mod, key, value)
    bpy.ops.object.modifier_apply(modifier=mod.name)
body.data.polygons.foreach_set("use_smooth", [True] * len(body.data.polygons))
skin = bvh(body)

# --- Светлые детали ---------------------------------------------------------
heart = heart_outline()
front = basis(FRONT, Z)

puff("BellyHeart", skin, Vector((0, -1, 1.0)), front, [p * 0.36 for p in heart], 0.07, "Light")
heart_solid("Tail", (0, 0.74, 0.52), basis(Vector((0, 1, 0.25)), Z), 0.25, 0.17, "Light", rings=6)

for s, side in ((-1, "R"), (1, "L")):
    hit = project(skin, Vector((s * 0.74, -1, 2.94)), FRONT)
    ellipsoid("EarInner" + side, hit + FRONT * -0.015, (0.2, 0.2, 0.06), "Light", front, 20, 8)

# --- Конфетти на ушках ------------------------------------------------------
confetti = {name: [] for name in COLORS if name.startswith("Confetti")}
for s, side in ((-1, "R"), (1, "L")):
    ear_at = Vector((s * 0.71, -0.04, 2.88))
    inner = bvh(bpy.data.objects["EarInner" + side])
    count = 34
    for i in range(count):
        z = 1 - 2 * (i + 0.5) / count
        a = i * 2.39996 + (0.6 if s > 0 else 0)
        flat = math.sqrt(1 - z * z)
        q = Vector((flat * math.cos(a) * 0.35, z * 0.2, flat * math.sin(a) * 0.35))
        start = ear_at + q * 2
        at, normal, _, _ = skin.ray_cast(start, -q)
        if at is None or inner.find_nearest(at)[3] < 0.05:
            continue  # серединку ушка посыпаем отдельно
        rel = at - Vector((0, -0.05, 2.2))
        if (rel.x / 0.98) ** 2 + (rel.y / 0.84) ** 2 + (rel.z / 0.84) ** 2 < 1.16:
            continue  # это уже голова, а не ушко
        spin = Vector((math.cos(i * 1.9), 0.3, math.sin(i * 1.9)))
        name = list(confetti)[i % len(confetti)]
        size = (0.024, 0.046, 0.016) if i % 3 else (0.032, 0.032, 0.016)
        bit = ellipsoid("_bit", at, size, name, basis(normal, spin), seg=6, rings=3)
        bind(bit, lambda _: {"Ear" + side: 1})
        confetti[name].append(bit)
    middle = sum((v.co for v in bpy.data.objects["EarInner" + side].data.vertices), Vector())
    middle /= len(bpy.data.objects["EarInner" + side].data.vertices)
    for i in range(10):
        radius, a = 0.165 * math.sqrt((i + 0.4) / 10), i * 2.39996 * s
        start = middle + Vector((radius * math.cos(a), -1, radius * math.sin(a)))
        at, normal, _, _ = inner.ray_cast(start, -FRONT)
        if at is None:
            continue
        spin = Vector((math.cos(i * 1.9), 0, math.sin(i * 1.9)))
        name = list(confetti)[(i * 2 + (s > 0)) % len(confetti)]
        size = (0.02, 0.04, 0.014) if i % 3 else (0.027, 0.027, 0.014)
        bit = ellipsoid("_bit", at, size, name, basis(normal, spin), seg=6, rings=3)
        bind(bit, lambda _: {"Ear" + side: 1})
        confetti[name].append(bit)

# --- Глазурь: шапочка с подтёками и завиток ---------------------------------
HEAD, HEAD_R = Vector((0, -0.05, 2.2)), Vector((0.98, 0.84, 0.84))
# (угол от лица, длина подтёка, полуширина) в градусах
DRIPS = [(-40, 13, 11), (-15, 19, 10), (9, 10, 9), (32, 17, 10), (78, 24, 12), (-82, 18, 12)]
DRIPS += [(115, 16, 13), (146, 30, 12), (178, 17, 12), (-152, 27, 12), (-120, 20, 12)]


def glaze_edge(a):
    drip = 0
    for at_deg, length, width in DRIPS:
        delta = (a - at_deg + 180) % 360 - 180
        drip = max(drip, length * math.exp(-(abs(delta / width) ** 2.6)))
    return 37 + drip, drip


def head_point(a, theta, height):
    a, theta = math.radians(a), math.radians(theta)
    d = Vector((math.sin(theta) * math.sin(a), -math.sin(theta) * math.cos(a), math.cos(theta)))
    normal = Vector([d[i] / HEAD_R[i] for i in range(3)]).normalized()
    return HEAD + Vector([d[i] * HEAD_R[i] for i in range(3)]) + normal * height


SECTORS, RINGS = 120, 11
verts, faces = [head_point(0, 0, 0.07)], []
for k in range(1, RINGS + 1):
    t = math.sin(k / RINGS * math.pi / 2)
    for i in range(SECTORS):
        a = 360 * i / SECTORS
        edge, drip = glaze_edge(a)
        height = (0.07 + 0.0015 * drip * t**4) * max(0, 1 - t**8) ** 0.5
        verts.append(head_point(a, edge * t, height - (0.03 if k == RINGS else 0)))
for i in range(SECTORS):
    j = (i + 1) % SECTORS
    faces.append((0, 1 + i, 1 + j))
    for k in range(RINGS - 1):
        u, w = 1 + k * SECTORS, 1 + (k + 1) * SECTORS
        faces.append((u + i, w + i, w + j, u + j))
cap = make("_glaze", verts, faces, "Glaze")
mod = cap.modifiers.new("Decimate", "DECIMATE")
mod.ratio = 0.42
bpy.context.view_layer.objects.active = cap
bpy.ops.object.modifier_apply(modifier=mod.name)

cu = bpy.data.curves.new("_swirl", "CURVE")
cu.dimensions = "3D"
cu.bevel_depth = 1
cu.bevel_resolution = 2
cu.use_fill_caps = True
sp = cu.splines.new("POLY")
TURNS = 44
sp.points.add(TURNS)
for i in range(TURNS + 1):
    t = i / TURNS
    a = math.pi + t * 2.1 * 2 * math.pi  # начало завитка сзади
    sink = 0.2 * max(0, 1 - t / 0.16) ** 1.5  # и спрятано в глазурь
    ring = 0.23 * (1 - t) ** 0.85
    tip = max(0, t - 0.8) * 0.5  # кончик завитка наклонён вперёд
    point = (ring * math.sin(a), -0.12 - ring * math.cos(a) - tip, 3.06 + 0.4 * t**0.95 - sink)
    sp.points[i].co = (*point, 1)
    sp.points[i].radius = 0.165 * (1 - t) ** 0.7 + 0.035
swirl = bpy.data.objects.new("_swirl", cu)
scene.collection.objects.link(swirl)
me = bpy.data.meshes.new_from_object(swirl.evaluated_get(bpy.context.evaluated_depsgraph_get()))
bpy.data.objects.remove(swirl)
me.materials.clear()
me.materials.append(MATS["Glaze"])
me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
swirl = bpy.data.objects.new("_swirl", me)
scene.collection.objects.link(swirl)
bpy.context.view_layer.objects.active = swirl
for kind, opts in (  # сплавляем витки, чтобы завиток был мягким, как подтаявший крем
    ("REMESH", {"mode": "VOXEL", "voxel_size": 0.022, "use_smooth_shade": True}),
    ("SMOOTH", {"factor": 0.5, "iterations": 16}),
    ("DECIMATE", {"ratio": 0.11}),
):
    mod = swirl.modifiers.new(kind, kind)
    for key, value in opts.items():
        setattr(mod, key, value)
    bpy.ops.object.modifier_apply(modifier=mod.name)
glaze = join([cap, swirl], "Glaze")
icing = bvh(glaze)
count = 260
for i in range(count):
    z = 1 - 2 * (i + 0.5) / count
    theta, a = math.degrees(math.acos(z)), (i * 137.508) % 360
    a = (a + 180) % 360 - 180
    if theta > glaze_edge(a)[0] - 9:
        continue
    out = (head_point(a, theta, 1) - HEAD).normalized()
    at, normal, _, _ = icing.ray_cast(HEAD + out * 3, -out)
    if at is None:
        continue
    over = skin.ray_cast(HEAD + out * 3, -out)[0]
    if over is not None and (over - HEAD).length > (at - HEAD).length - 0.02:
        continue  # здесь ушко выше глазури
    spin = Vector((math.cos(i * 1.9), math.sin(i * 1.9), 0.2))
    name = list(confetti)[i % len(confetti)]
    size = (0.024, 0.046, 0.016) if i % 3 else (0.032, 0.032, 0.016)
    bit = ellipsoid("_bit", at, size, name, basis(normal, spin), seg=6, rings=3)
    bind(bit, lambda _, spot=at: hair_weights(spot))
    confetti[name].append(bit)
for name, bits in confetti.items():
    join(bits, name)

# --- Лапки: большое сердечко и 5 коготков -----------------------------------
for limb, paws, k, size in (("Foot", FEET, 1.0, 0.27), ("Hand", HANDS, 0.72, 0.2)):
    for side, (center, rot) in paws.items():
        at = center - rot.col[1] * 0.03  # верхушка сердечка смотрит на коготки
        pad = [p * size for p in heart]
        puff(limb + "Heart" + side, skin, at, rot, pad, 0.05, "Light", rings=4)
        claws = []
        for i in range(5):
            a = math.radians(90 + (i - 2) * 27)
            d = rot.col[0] * math.cos(a) + rot.col[1] * math.sin(a)
            d = (d + rot.col[2] * 0.3).normalized()
            hit = skin.ray_cast(center + d * 1.2, -d)[0]
            claw_rot = basis(d, rot.col[2])
            size3 = (0.052 * k, 0.05 * k, 0.072 * k)
            claws.append(ellipsoid("_claw", hit + d * 0.02, size3, "Claw", claw_rot, 7, 5))
        join(claws, limb + "Claws" + side)

# --- Мордочка ---------------------------------------------------------------
muzzle = ellipsoid("Muzzle", (0, -0.8, 1.98), (0.44, 0.3, 0.32), "Light", seg=28, rings=14)
face = bvh(muzzle)
nose_at = project(face, Vector((0, -1, 2.16)), FRONT)
ellipsoid("Nose", nose_at, (0.15, 0.085, 0.105), "Nose")

mouth = [stroke("_mouth", face, [(0, 2.08), (0, 2.02), (0, 1.96)], 0.016)]
for s in (-1, 1):
    arc = []
    for i in range(13):
        a = math.pi * 0.93 * i / 12
        arc.append((s * 0.11 * (1 - math.cos(a)), 1.96 - 0.095 * math.sin(a)))
    mouth.append(stroke("_mouth", face, arc, 0.016))
    ex, ez = arc[-1]
    tick = [(ex + s * t * 0.04, ez + 0.012 - t * 0.022) for t in (-1, 0, 1)]
    mouth.append(stroke("_mouth", face, tick, 0.016))
join(mouth, "Mouth")

# --- Глаза: большие, глянцевые, с двумя бликами -----------------------------
eyes, shines = [], []
LID_OPEN = {}  # сдвиг, который прячет веко внутрь головы
for s in (-1, 1):
    hit, normal, _, _ = skin.ray_cast(Vector((s * 0.4, -3, 2.36)), -FRONT)
    rot = basis((normal + FRONT).normalized(), Z)
    eyes.append(ellipsoid("_eye", hit, (0.125, 0.165, 0.07), "Eye", rot, 20, 10))
    for dx, dy, r in ((0.04, 0.065, 0.042), (-0.045, -0.06, 0.022)):
        depth = 0.07 * math.sqrt(1 - (dx / 0.125) ** 2 - (dy / 0.165) ** 2)
        at = hit + rot @ Vector((dx, dy, depth))
        shines.append(ellipsoid("_shine", at, (r, r, 0.012), "Shine", rot, 10, 4))
    # Веко лепим закрытым, потом прячем: в покое глаза открыты.
    side = "R" if s < 0 else "L"
    lid = ellipsoid("Lid" + side, hit, (0.146, 0.188, 0.1), "Main", rot, 18, 10)
    cover = bvh(lid)
    lash_line = [(s * 0.4 + k * 0.026, 2.3 + 0.045 * (k / 4) ** 2) for k in range(-4, 5)]
    lash = stroke("Lash" + side, cover, lash_line, 0.014, "Eye")
    LID_OPEN[side] = rot @ Vector((0, 0.1, -0.16))
    for o in (lid, lash):
        for v in o.data.vertices:
            v.co += LID_OPEN[side]
    print("LID", side, [round(c, 4) for c in LID_OPEN[side]])
join(eyes, "Eyes")
join(shines, "EyeShine")

# --- Скелет -----------------------------------------------------------------
def to_ellipsoid(p, center, scale, rot=None):
    q = p - center
    q = rot.transposed() @ q if rot else q
    k0 = Vector([q[i] / scale[i] for i in range(3)]).length
    k1 = Vector([q[i] / scale[i] ** 2 for i in range(3)]).length
    return k0 * (k0 - 1) / k1 if k1 > 1e-6 else -min(scale)


def along_limb(p, a, b):
    return max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))


def to_capsule(p, a, b, ra, rb):
    t = along_limb(p, a, b)
    return (p - a.lerp(b, t)).length - (ra + (rb - ra) * t)


SHOULDERS = {side: Vector((s, -0.12, 1.4)) for side, s in (("R", -0.6), ("L", 0.6))}
HIPS = {side: Vector((s, -0.3, 0.4)) for side, s in (("R", -0.42), ("L", 0.42))}


def arm_weights(p, side):
    k = smooth(0.45, 0.8, along_limb(p, SHOULDERS[side], HANDS[side][0]))
    return {"Arm" + side: 1 - k, "Hand" + side: k}


def leg_weights(p, side):
    k = smooth(0.4, 0.75, along_limb(p, HIPS[side], FEET[side][0]))
    return {"Leg" + side: 1 - k, "Foot" + side: k}


def torso_weights(p):
    k = smooth(0.6, 1.25, p.z)
    return {"Body": 1 - k, "Chest": k}


def skin_weights(p):
    """Вес кости тем больше, чем ближе точка к форме, из которой слеплена эта часть тела."""
    near = {
        "Body": to_ellipsoid(p, Vector((0, 0.02, 0.92)), (0.82, 0.72, 0.86)),
        "Head": to_ellipsoid(p, HEAD, HEAD_R),
    }
    for side, s in (("R", -1), ("L", 1)):
        hand, hand_rot = HANDS[side]
        foot, foot_rot = FEET[side]
        near["Ear" + side] = to_ellipsoid(p, Vector((s * 0.71, -0.04, 2.88)), (0.35, 0.2, 0.35))
        near["Arm" + side] = min(
            to_capsule(p, SHOULDERS[side], hand, 0.27, 0.25),
            to_ellipsoid(p, hand, (0.3, 0.32, 0.23), hand_rot),
        )
        near["Leg" + side] = min(
            to_capsule(p, HIPS[side], Vector((s * 0.6, -0.95, 0.4)), 0.36, 0.32),
            to_ellipsoid(p, foot, (0.4, 0.44, 0.24), foot_rot),
        )
    best = min(near.values())
    weights = {bone: math.exp(-(((d - best) / 0.07) ** 2)) for bone, d in near.items()}
    for side in "RL":
        arm = weights.pop("Arm" + side)
        weights |= {bone: w * arm for bone, w in arm_weights(p, side).items()}
        leg = weights.pop("Leg" + side)
        weights |= {bone: w * leg for bone, w in leg_weights(p, side).items()}
    torso = weights.pop("Body")
    weights |= {bone: w * torso for bone, w in torso_weights(p).items()}
    return weights


bind(body, skin_weights)
bind(glaze, hair_weights)
bind(bpy.data.objects["BellyHeart"], torso_weights)
RIGID = {"Tail": "Tail", "EarInnerR": "EarR", "EarInnerL": "EarL"}
RIGID |= {name: "Head" for name in ("Muzzle", "Nose", "Mouth", "Eyes", "EyeShine")}
for side in "RL":
    RIGID |= {"HandClaws" + side: "Hand" + side}
    RIGID |= {"FootClaws" + side: "Foot" + side, "FootHeart" + side: "Foot" + side}
    RIGID |= {"Lid" + side: "Lid" + side, "Lash" + side: "Lid" + side}
    bind(bpy.data.objects["HandHeart" + side], lambda p, side=side: arm_weights(p, side))
for name, bone in RIGID.items():
    bind(bpy.data.objects[name], lambda _, bone=bone: {bone: 1})

BONES = {  # кость: (родитель, начало, конец)
    "Root": (None, (0, 0, 0), (0, 0, 0.3)),
    "Body": ("Root", (0, 0, 0.35), (0, 0, 0.85)),
    "Chest": ("Body", (0, 0, 0.85), (0, 0, 1.45)),
    "Head": ("Chest", (0, -0.02, 1.5), (0, -0.02, 2.9)),
    "Hair": ("Head", (0, -0.12, 3.05), (0, -0.12, 3.5)),
    "Tail": ("Body", (0, 0.62, 0.52), (0, 0.95, 0.56)),
}
for side, s in (("R", -1), ("L", 1)):
    elbow = SHOULDERS[side].lerp(HANDS[side][0], 0.6)
    BONES["Ear" + side] = ("Head", (s * 0.55, -0.04, 2.7), (s * 0.85, -0.04, 3.05))
    BONES["Arm" + side] = ("Chest", SHOULDERS[side], elbow)
    BONES["Hand" + side] = ("Arm" + side, elbow, HANDS[side][0])
    ankle = HIPS[side].lerp(FEET[side][0], 0.6)
    BONES["Leg" + side] = ("Body", HIPS[side], ankle)
    BONES["Foot" + side] = ("Leg" + side, ankle, FEET[side][0])
    BONES["Lid" + side] = ("Head", (s * 0.4, -0.6, 2.36), (s * 0.4, -0.6, 2.5))

parts = [o for o in scene.objects if o.type == "MESH"]
rig = bpy.data.objects.new("MishkaRig", bpy.data.armatures.new("MishkaRig"))
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, (parent, start, end) in BONES.items():
    bone = rig.data.edit_bones.new(name)
    bone.head, bone.tail = start, end
    if parent:
        bone.parent = rig.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
for o in parts:
    assert all(v.groups for v in o.data.vertices), f"вершины без костей: {o.name}"
    o.parent = rig
    o.modifiers.new("Armature", "ARMATURE").object = rig

# --- Экспорт ----------------------------------------------------------------
total = 0
for o in sorted(parts, key=lambda x: x.name):
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    total += tris
    print(f"PART {o.name}: {tris}")
print("TOTAL TRIS", total, "BONES", len(BONES))

# Для Roblox — всего две части: Mishka (цвета из палитры) и Glaze (белая, красится в игре).
CELL, GRID = 32, 4
image = bpy.data.images.new("MishkaPalette", CELL * GRID, CELL * GRID)
pixels = [1.0] * (CELL * GRID) ** 2 * 4
cells = {}
for index, (mat_name, hex_color) in enumerate(COLORS.items()):
    col, row = index % GRID, index // GRID
    cells[mat_name] = ((col + 0.5) / GRID, (row + 0.5) / GRID)
    rgb = [int(hex_color[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    for y in range(row * CELL, (row + 1) * CELL):
        for x in range(col * CELL, (col + 1) * CELL):
            at = (y * CELL * GRID + x) * 4
            pixels[at : at + 3] = rgb
image.pixels = pixels
image.filepath_raw = os.path.join(bpy.app.tempdir, "palette.png")
image.file_format = "PNG"
image.save()
image.pack()
palette = bpy.data.materials.new("MishkaPalette")
palette.use_nodes = True
tex = palette.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = image
bsdf = palette.node_tree.nodes["Principled BSDF"]
palette.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
white = bpy.data.materials.new("GlazeWhite")


def flat_copy(sources, name, material):
    copies = []
    for source in sources:
        o = source.copy()
        o.data = source.data.copy()
        scene.collection.objects.link(o)
        uv = o.data.uv_layers.new(name="UVMap") if not o.data.uv_layers else o.data.uv_layers[0]
        uv.name = "UVMap"
        spot = cells[o.data.materials[0].name]
        for loop in uv.data:
            loop.uv = spot
        o.data.materials.clear()
        o.data.materials.append(material)
        copies.append(o)
    joined = join(copies, name)
    assert sum(len(p.vertices) - 2 for p in joined.data.polygons) < 20000, "предел Roblox"
    return joined


glaze.name = glaze.data.name = "GlazeSource"
flat = [
    flat_copy([o for o in parts if o != glaze], "Mishka", palette),
    flat_copy([glaze], "Glaze", white),
]
bpy.ops.object.select_all(action="DESELECT")
for o in [*flat, rig]:
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "mishka.glb"), use_selection=True, export_animations=False
)
for o in flat:
    bpy.data.objects.remove(o)
if os.environ.get("SKIP_RENDER"):
    print("BUILD OK (без рендеров)")
    raise SystemExit(0)


def pose(turns, moves=None):
    """turns: {кость: [(ось, градусы), ...]} — поворот вокруг начала кости в осях мира."""
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    for name in BONES:  # родители идут раньше детей
        if name in turns or (moves and name in moves):
            pb = rig.pose.bones[name]
            spin = Matrix.Identity(4)
            for axis, deg in turns.get(name, []):
                spin = Matrix.Rotation(math.radians(deg), 4, axis) @ spin
            at = Matrix.Translation(pb.head.copy())
            shift = Matrix.Translation(Vector((moves or {}).get(name, (0, 0, 0))))
            pb.matrix = shift @ at @ spin @ at.inverted() @ pb.matrix
            bpy.context.view_layer.update()


def wave(t):
    """Взмах левой лапкой, t от 0 до 1 — один цикл."""
    k = math.sin(2 * math.pi * t)
    return {
        "Body": [("Y", 2 * k)],
        "Head": [("Y", -8 + 2 * k)],
        "Hair": [("Y", -9 * k)],
        "EarL": [("Y", 5 * k)],
        "EarR": [("Y", 5 * k)],
        "ArmL": [("Y", -20 - 11 * k), ("Z", -10)],
        "HandL": [("Y", -14 - 16 * k)],
        "ArmR": [("Y", -18)],
        "LegL": [("X", -3 * k)],
        "LegR": [("X", 3 * k)],
    }


HUG = {
    "Body": [("X", 6)],
    "Head": [("X", 4), ("Y", 8)],
    "ArmL": [("Z", -48)],
    "HandL": [("Z", -35)],
    "ArmR": [("Z", 48)],
    "HandR": [("Z", 35)],
}

# Проверочные позы скелета: RIG_TEST=1
STAND = {"LegL": [("X", 88), ("Z", 6)], "LegR": [("X", 88), ("Z", -6)]}
STAND |= {"ArmL": [("Y", 50)], "ArmR": [("Y", -50)]}
SHUT = {"Lid" + side: tuple(-LID_OPEN[side]) for side in "RL"}
RIG_TESTS = [
    (STAND, {}, 0),
    (STAND, SHUT, 40),
    (STAND, {}, 90),
    ({**STAND, "LegL": [("X", 60)], "LegR": [("X", 116)], "FootL": [("X", 15)]}, {}, 60),
    ({"Body": [("X", -24)], "ArmL": [("Y", 62), ("Z", 75)], "ArmR": [("Y", -62), ("Z", -75)],
      "LegL": [("X", 24)], "LegR": [("X", 24)]}, {}, 60),
    ({**STAND, "ArmL": [("Z", -100), ("X", 12)], "HandL": [("Z", -40)],
      "ArmR": [("Z", 100), ("X", 22)], "HandR": [("Z", 40)], "Chest": [("Y", 8)],
      "Head": [("Y", 10), ("X", 8)]}, SHUT, 15),
    ({**STAND, "ArmL": [("Y", 40), ("Z", -80)], "HandL": [("Z", -50)]}, {"LidR": SHUT["LidR"]}, 15),
    (STAND, {"Chest": (0, 0, -0.16), "Head": (0, 0, -0.1), "LegL": (0.05, 0, 0.1)}, 0),
]

# --- Рендеры ----------------------------------------------------------------
world = bpy.data.worlds.new("World")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (1, 0.93, 0.9, 1)
bg.inputs["Strength"].default_value = 0.75
scene.world = world
for rot, energy in (((0.75, 0.1, -0.5), 2.0), ((0.9, 0, 2.6), 1.2)):
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy = energy
    light.angle = 0.6
    lamp = bpy.data.objects.new("Sun", light)
    lamp.rotation_euler = rot
    scene.collection.objects.link(lamp)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.lens = 70
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = 720
scene.view_settings.view_transform = "Standard"
target = Vector((0, -0.1, 1.72))
if os.environ.get("RIG_TEST"):
    scene.render.resolution_x = scene.render.resolution_y = 420
    scene.cycles.samples = 12
    target.z = 1.45
    for i, (turns, moves, yaw) in enumerate(RIG_TESTS):
        y = math.radians(yaw)
        d = Vector((math.sin(y), -math.cos(y), 0.1)).normalized()
        cam.location = target + d * 9.4
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        pose(turns, moves)
        scene.render.filepath = os.path.join(os.environ["RIG_TEST"], f"rig_{i}.png")
        bpy.ops.render.render(write_still=True)
    raise SystemExit(0)
views = {"front": (0, 8), "three_quarter": (35, 14), "side": (90, 8), "back": (155, 14)}
shots = [(view, *angles, COLORS["Glaze"]) for view, angles in views.items()]
shots += [("glaze_" + name, 20, 12, color) for name, color in GLAZE_VARIANTS.items()]
shots += [("pose_wave", 0, 8, COLORS["Glaze"]), ("pose_hug", 25, 10, COLORS["Glaze"])]
POSES = {"pose_wave": wave(0.25), "pose_hug": HUG}


def aim(yaw, pitch):
    y, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))
    cam.location = target + d * 8.6
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


for view, yaw, pitch, glaze_color in shots:
    bsdf = MATS["Glaze"].node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba(glaze_color)
    aim(yaw, pitch)
    pose(POSES.get(view, {}))
    scene.render.filepath = os.path.join(OUT, "renders", view + ".png")
    bpy.ops.render.render(write_still=True)

scene.render.resolution_x = scene.render.resolution_y = 480
scene.cycles.samples = 16
aim(12, 8)
FRAMES = 20
for i in range(FRAMES):
    pose(wave(i / FRAMES))
    scene.render.filepath = os.path.join(bpy.app.tempdir, f"wave_{i:02d}.png")
    bpy.ops.render.render(write_still=True)
subprocess.run(
    ["ffmpeg", "-v", "error", "-y", "-stream_loop", "3", "-framerate", "20"]
    + ["-i", os.path.join(bpy.app.tempdir, "wave_%02d.png"), "-pix_fmt", "yuv420p"]
    + [os.path.join(OUT, "renders", "wave.mp4")],
    check=True,
)
print("BUILD OK")
