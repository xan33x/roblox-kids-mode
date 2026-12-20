"""Мишка-Глазурька: сборка модели, экспорт GLB и рендеры.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/plush/mishka/build.py
SKIP_RENDER=1 — только модель, без рендеров.
Мишка смотрит в сторону -Y, вверх — Z. Лепится стоя, лапки разведены на ARM: посередине между «вниз» и «вверх».
Голова лепится в своём масштабе, тело — в размерах игры (P), в конце всё приводит F.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, OUT)
import fabric  # noqa: E402

COLORS = {
    "Main": "#F96D9F",  # мех: розовый потемнее
    "Light": "#FFC4DA",  # мордочка, ушки, сердечки, хвостик
    "Nose": "#8A5BE0",  # носик: сиреневый леденец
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
GLOSSY = {"Nose", "Eye", "Glaze"}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
Z = Vector((0, 0, 1))
K = 0.77  # во сколько раз голова меньше, чем слеплена
ARM = math.radians(68)
Z0 = 2.2 - 2.75 / K  # центр головы в игре — на высоте 2.75


def P(x, y, z):
    """Точка тела: размеры игры -> размеры лепки."""
    return Vector((x, y, z)) / K + Vector((0, 0, Z0))


def F(v):
    """Обратно: размеры лепки -> размеры игры."""
    return (Vector(v) - Vector((0, 0, Z0))) * K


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


def project(tree, p, n, far=1.5):
    hit = tree.ray_cast(p + n * far, -n)[0]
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


def puff(name, tree, origin, rot, outline, height, mat, rings=6, far=1.5):
    """Выпуклая нашивка, которая повторяет форму поверхности под ней."""
    n = rot.col[2]
    count = len(outline)

    def place(q, r):
        p = origin + rot.col[0] * q.x + rot.col[1] * q.y
        return project(tree, p, n, far) + n * (height * (1 - r**2) ** 0.55 - 0.012)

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
    o = make(name, verts, faces, mat)
    walk = [0]  # длина пути вдоль края: по ней ровно ложатся стежки
    for i in range(count):
        walk.append(walk[-1] + (outline[(i + 1) % count] - outline[i]).length)
    edge = [0.0] + [math.sin(k / rings * math.pi / 2) for k in range(1, rings + 1) for _ in outline]
    angle = [0.0] + [2 * math.pi * walk[i] / walk[-1] for _ in range(rings) for i in range(count)]
    for key, values in (
        ("edge", edge),
        ("turn_x", [math.cos(a) for a in angle]),
        ("turn_y", [math.sin(a) for a in angle]),
    ):
        o.data.attributes.new(key, "FLOAT", "POINT").data.foreach_set("value", values)
    return o


def crumb(at, size, mat, rot):
    """Кондитерская посыпка: без донышка, его всё равно не видно."""
    o = ellipsoid("_bit", at, size, mat, rot, 6, 3)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    n = rot.col[2]
    hidden = [f for f in bm.faces if f.normal.dot(n) < -0.5]
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    return o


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


def bind(o, weights, soften=0):
    """Привязка к костям: weights(точка) -> {кость: вес}, не больше 4 костей на вершину.

    soften — сколько раз усреднить веса с соседями, чтобы ни одна вершина не выбивалась.
    """
    every = [weights(v.co) for v in o.data.vertices]
    around = [[] for _ in every]
    for edge in o.data.edges:
        a, b = edge.vertices
        around[a].append(b)
        around[b].append(a)
    for _ in range(soften):
        mixed = []
        for own, near in zip(every, around):
            total = {bone: w * 0.5 for bone, w in own.items()}
            for i in near:
                for bone, w in every[i].items():
                    total[bone] = total.get(bone, 0) + w * 0.5 / len(near)
            mixed.append(total)
        every = mixed
    for v, own in zip(o.data.vertices, every):
        top = sorted(own.items(), key=lambda kv: -kv[1])[:4]
        top = [(bone, w) for bone, w in top if w > 0.02]
        total = sum(w for _, w in top)
        for bone, w in top:
            group = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
            group.add([v.index], w / total, "REPLACE")


def hair_weights(p):
    k = smooth(3.08, 3.3, p.z)
    return {"Head": 1 - k, "Hair": k}


# --- Тело: простые формы сливаются в одну мягкую фигуру ---------------------
def blob(center, scale, rot=None):
    ellipsoid("_part", P(*center), [c / K for c in scale], "Main", rot, 40, 24)


def toe_blobs(center, rot, reach, size):
    """Три пухлых пальчика по краю лапки."""
    for angle in (-38, 0, 38):
        a = math.radians(angle)
        at = center + (rot.col[0] * math.sin(a) * 0.85 + rot.col[1] * math.cos(a)) * reach
        blob(at, (size, size, size * 0.95), rot)


def carve_toes(center, rot, start, depth):
    """Две ложбинки между пальчиками вдавлены прямо в лапку."""
    for v in body.data.vertices:
        q = F(v.co) - center
        if q.length > 0.6:
            continue
        x, y = q.dot(rot.col[0]), q.dot(rot.col[1])
        push = 0
        for angle in (-19, 19):
            a = math.radians(angle)
            along = x * math.sin(a) + y * math.cos(a)
            off = x * math.cos(a) - y * math.sin(a)
            push += math.exp(-((off / 0.032) ** 2)) * smooth(start, start + 0.12, along)
        if push > 0.01:
            v.co -= q.normalized() * depth * min(push, 1) / K


BELLY, BELLY_R = Vector((0, 0.0, 1.18)), Vector((0.7, 0.62, 0.56))
CHEST, CHEST_R = Vector((0, 0.04, 1.72)), Vector((0.5, 0.44, 0.44))
TORSO = [(BELLY.lerp(CHEST, t / 6), BELLY_R.lerp(CHEST_R, t / 6)) for t in range(7)]
for center, scale in TORSO:  # цельная груша без талии
    blob(center, scale)
NECK = Vector((0, 0.03, 1.9)), Vector((0, 0.01, 2.35))
capsule(P(*NECK[0]), P(*NECK[1]), 0.4 / K, 0.36 / K)
ellipsoid("_part", (0, -0.05, 2.2), (0.98, 0.84, 0.84), "Main", seg=40, rings=24)

# Суставы в размерах игры. Бедро, колено и щиколотка — на одной вертикали под телом.
JOINTS, FEET, HANDS = {}, {}, {}
for s, side in ((-1, "R"), (1, "L")):
    ellipsoid("_part", (s * 0.71, -0.04, 2.88), (0.35, 0.2, 0.35), "Main")
    hip, knee, ankle = [Vector((s * 0.35, 0.02, z)) for z in (0.98, 0.59, 0.2)]
    capsule(P(*hip), P(*knee), 0.33 / K, 0.28 / K)
    capsule(P(*knee), P(*ankle), 0.28 / K, 0.25 / K)
    toes = Vector((s * 0.16, -1, 0)).normalized()
    foot_rot = basis(-Z, toes)  # наружу — подошва
    foot = ankle + toes * 0.15 + Vector((0, 0, -0.02))
    blob(foot, (0.3, 0.4, 0.22), foot_rot)
    toe_blobs(foot, foot_rot, 0.3, 0.14)
    FEET[side] = (P(*foot), foot_rot)

    shoulder = Vector((s * 0.47, 0.04, 1.8))
    along = Vector((s * math.sin(ARM), 0, -math.cos(ARM)))
    elbow, wrist = shoulder + along * 0.4, shoulder + along * 0.72
    blob(shoulder, (0.24, 0.25, 0.24))
    blob(shoulder + Vector((-s * 0.16, 0, 0.07)), (0.27, 0.27, 0.25))  # покатое плечо
    capsule(P(*shoulder), P(*elbow), 0.23 / K, 0.205 / K)
    capsule(P(*elbow), P(*wrist), 0.205 / K, 0.19 / K)
    palm = Vector((-s * math.cos(ARM), 0, -math.sin(ARM)))  # ладонь смотрит на бедро
    hand_rot = basis(palm, along)
    hand = wrist + along * 0.13
    blob(hand, (0.24, 0.25, 0.18), hand_rot)
    toe_blobs(hand, hand_rot, 0.17, 0.105)
    HANDS[side] = (P(*hand), hand_rot)
    JOINTS[side] = {"arm": [shoulder, elbow, wrist, hand + along * 0.2]}
    JOINTS[side] |= {"leg": [hip, knee, ankle, ankle - Z * 0.2], "foot": foot, "hand": hand}

body = join([o for o in scene.objects if o.name.startswith("_part")], "Body")
for kind, opts in (
    ("REMESH", {"mode": "VOXEL", "voxel_size": 0.035, "use_smooth_shade": True}),
    ("SMOOTH", {"factor": 0.5, "iterations": 10}),
    ("DECIMATE", {"ratio": 0.176, "vertex_group": "plain", "vertex_group_factor": 1.0}),
):
    if kind == "DECIMATE":  # плоская подошва, чтобы мишка твёрдо стоял
        for v in body.data.vertices:
            v.co.z = max(v.co.z, Z0)
        for side in "RL":
            carve_toes(F(FEET[side][0]), FEET[side][1], 0.16, 0.065)
            carve_toes(F(HANDS[side][0]), HANDS[side][1], 0.07, 0.05)
        # Лапкам оставляем больше деталей, чем гладкому туловищу.
        plain = body.vertex_groups.new(name="plain")
        paws = [F(center) for center, _ in (*FEET.values(), *HANDS.values())]
        for v in body.data.vertices:
            near = min((F(v.co) - center).length for center in paws)
            head = 1 - 0.2 * smooth(2.0, 2.2, F(v.co).z)  # силуэт головы самый заметный
            plain.add([v.index], max(0.5, min(smooth(0.2, 0.5, near) * 0.5 + 0.5, head)), "REPLACE")
    mod = body.modifiers.new(kind, kind)
    for key, value in opts.items():
        setattr(mod, key, value)
    bpy.ops.object.modifier_apply(modifier=mod.name)
body.vertex_groups.clear()


def creased(bm):
    """Треугольники, которые при упрощении сетки вывернулись против соседей."""
    bm.normal_update()
    return [f for f in bm.faces if min(f.normal.dot(v.normal) for v in f.verts) < 0.35]


# Вывернутый треугольник виден на гладкой лапке как тёмная крошка: стягиваем его в точку.
bm = bmesh.new()
bm.from_mesh(body.data)
mended = []
for _ in range(40):
    bad = creased(bm)
    if not bad:
        break
    edge = min(bad[0].edges, key=lambda e: e.calc_length())
    spot = (edge.verts[0].co + edge.verts[1].co) / 2
    mended.append(spot)
    bmesh.ops.collapse(bm, edges=[edge])
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    if abs(spot.x) > 1.1:  # на гладкой руке убираем и след починки
        near = [v for v in bm.verts if (v.co - spot).length < 0.13]
        for _ in range(4):
            bmesh.ops.smooth_vert(
                bm, verts=near, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True
            )
left = creased(bm)
print("MENDED", [tuple(round(x, 2) for x in spot) for spot in mended])
print("CREASED", len(left), [tuple(round(x, 2) for x in f.calc_center_median()) for f in left])
assert not left, "в сетке остались вывернутые треугольники"
bm.to_mesh(body.data)
bm.free()
body.data.polygons.foreach_set("use_smooth", [True] * len(body.data.polygons))
skin = bvh(body)

# --- Светлые детали ---------------------------------------------------------
heart = heart_outline()
front = basis(FRONT, Z)

puff("BellyHeart", skin, P(0, -0.8, 1.34), front, [p * 0.36 for p in heart], 0.06, "Light")
heart_solid("Tail", P(0, 0.66, 1.02), basis(Vector((0, 1, 0.3)), Z), 0.24, 0.17, "Light", rings=6)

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
        bit = crumb(at, size, name, basis(normal, spin))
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
        bit = crumb(at, size, name, basis(normal, spin))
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
        height = (0.07 + 0.0024 * drip * t**5) * max(0, 1 - t**8) ** 0.5
        verts.append(head_point(a, edge * t, height - (0.03 if k == RINGS else 0)))
for i in range(SECTORS):
    j = (i + 1) % SECTORS
    faces.append((0, 1 + i, 1 + j))
    for k in range(RINGS - 1):
        u, w = 1 + k * SECTORS, 1 + (k + 1) * SECTORS
        faces.append((u + i, w + i, w + j, u + j))
cap = make("_glaze", verts, faces, "Glaze")
mod = cap.modifiers.new("Decimate", "DECIMATE")
mod.ratio = 0.75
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
    ("DECIMATE", {"ratio": 0.16}),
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
    bit = crumb(at, size, name, basis(normal, spin))
    bind(bit, lambda _, spot=at: hair_weights(spot))
    confetti[name].append(bit)
for name, bits in confetti.items():
    join(bits, name)

# --- Лапки: сердечки на ладошках и ступнях -------------------------------------
for limb, paws, size in (("Foot", FEET, 0.24), ("Hand", HANDS, 0.18)):
    for side, (center, rot) in paws.items():
        at = center - rot.col[1] * (0.1 if limb == "Foot" else 0.06)
        pad = [p * size for p in heart]
        height = 0.045 if limb == "Hand" else 0.02
        puff(limb + "Heart" + side, skin, at, rot, pad, height, "Light", 4, 0.3)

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
EYES = {}
LID_OPEN = {}  # сдвиг, который прячет веко внутрь головы
for s in (-1, 1):
    hit, normal, _, _ = skin.ray_cast(Vector((s * 0.4, -3, 2.36)), -FRONT)
    rot = basis((normal + FRONT).normalized(), Z)
    EYES[s] = (F(hit), (0.125 * K, 0.165 * K))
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
    print("LID", side, [round(c * K, 4) for c in LID_OPEN[side]])
join(eyes, "Eyes")
join(shines, "EyeShine")

for name in ("Eyes", "EyeShine", "Muzzle", "Nose", "EarInnerR", "EarInnerL"):
    o = bpy.data.objects[name]  # задние половинки утоплены в голову: их никто не увидит
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y > 0.75], context="FACES")
    bm.to_mesh(o.data)
    bm.free()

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


def chain(p, joints, bones, width):
    """Вес вдоль цепочки суставов: сгиб узкий, поэтому лапка гнётся в локте, а не дугой."""
    weights = {bones[0]: 1.0}
    for i in range(1, len(bones)):
        before, at = joints[i - 1], joints[i]
        k = smooth(-width, width, (p - at).dot((at - before).normalized()))
        for bone in list(weights):
            weights[bone] *= 1 - k
        weights[bones[i]] = k
    return weights


def arm_weights(p, side):
    return chain(F(p), JOINTS[side]["arm"], ["Arm" + side, "Fore" + side, "Hand" + side], 0.1)


def leg_weights(p, side):
    q = F(p)
    weights = chain(q, JOINTS[side]["leg"], ["Leg" + side, "Shin" + side, "Foot" + side], 0.1)
    # Верх ступни перед щиколоткой выше сустава, но гнётся вместе со ступнёй.
    ahead = q - JOINTS[side]["leg"][2]
    k = smooth(-0.04, 0.12, ahead.dot(FEET[side][1].col[1]) * 0.75 - ahead.z * 0.65 - 0.06)
    foot = max(weights["Foot" + side], k)
    rest = weights["Leg" + side] + weights["Shin" + side]
    scale = (1 - foot) / rest if rest > 1e-6 else 0
    return {
        "Leg" + side: weights["Leg" + side] * scale,
        "Shin" + side: weights["Shin" + side] * scale,
        "Foot" + side: foot,
    }


def torso_weights(p):
    z = F(p).z
    chest, head = smooth(1.2, 1.6, z), smooth(2.04, 2.26, z)
    return {"Body": 1 - chest, "Chest": chest * (1 - head), "Head": chest * head}


def skin_weights(raw):
    """Вес кости тем больше, чем ближе точка к форме, из которой слеплена эта часть тела."""
    p = F(raw)
    near = {
        "Body": min(
            *(to_ellipsoid(p, center, scale) for center, scale in TORSO),
            to_capsule(p, *NECK, 0.4, 0.36),
        ),
        "Head": to_ellipsoid(p, F(HEAD), HEAD_R * K),
    }
    for side, s in (("R", -1), ("L", 1)):
        shoulder, elbow, wrist, _ = JOINTS[side]["arm"]
        hip, knee, ankle, _ = JOINTS[side]["leg"]
        ear = F((s * 0.71, -0.04, 2.88))
        near["Ear" + side] = to_ellipsoid(p, ear, (0.35 * K, 0.2 * K, 0.35 * K))
        near["Shoulder" + side] = (p - shoulder).length - 0.24
        near["Arm" + side] = min(
            to_capsule(p, shoulder.lerp(elbow, 0.4), elbow, 0.22, 0.205),
            to_capsule(p, elbow, wrist, 0.205, 0.19),
            to_ellipsoid(p, JOINTS[side]["hand"], (0.24, 0.25, 0.18), HANDS[side][1]),
        )
        near["Leg" + side] = min(
            to_capsule(p, hip.lerp(knee, 0.3), knee, 0.315, 0.28),
            to_capsule(p, knee, ankle, 0.28, 0.25),
            to_ellipsoid(p, JOINTS[side]["foot"], (0.3, 0.4, 0.22), FEET[side][1]),
        )
    best = min(near.values())
    weights = {bone: math.exp(-(((d - best) / 0.09) ** 2)) for bone, d in near.items()}
    for side in "RL":
        for limb, split in (("Arm", arm_weights), ("Leg", leg_weights)):
            whole = weights.pop(limb + side)
            if limb == "Arm":
                # Всё, что лежит на самом туловище, за рукой не тянется: ни бок, ни грудь.
                shoulder, elbow = JOINTS[side]["arm"][:2]
                whole += weights["Shoulder" + side]
                kept = whole * smooth(0.0, 0.14, near["Body"])
                weights["Body"] += whole - kept
                k = smooth(-0.12, 0.2, (p - shoulder).dot((elbow - shoulder).normalized()))
                weights["Shoulder" + side] = kept * (1 - k)
                whole = kept * k
            weights |= {bone: w * whole for bone, w in split(raw, side).items()}
    torso = weights.pop("Body")
    for bone, w in torso_weights(raw).items():
        weights[bone] = weights.get(bone, 0) + w * torso
    total = sum(weights.values())
    return {bone: w / total for bone, w in weights.items()}


bind(body, skin_weights, 2)
bind(glaze, hair_weights)
bind(bpy.data.objects["BellyHeart"], torso_weights)
RIGID = {"Tail": "Tail", "EarInnerR": "EarR", "EarInnerL": "EarL"}
RIGID |= {name: "Head" for name in ("Muzzle", "Nose", "Mouth", "Eyes", "EyeShine")}
for side in "RL":
    RIGID |= {"HandHeart" + side: "Hand" + side, "FootHeart" + side: "Foot" + side}
    RIGID |= {"Lid" + side: "Lid" + side, "Lash" + side: "Lid" + side}
for name, bone in RIGID.items():
    bind(bpy.data.objects[name], lambda _, bone=bone: {bone: 1})

for o in scene.objects:  # всё готово: переводим модель в размеры игры
    if o.type == "MESH":
        for v in o.data.vertices:
            v.co = F(v.co)
        o.data.update()

BONES = {  # кость: (родитель, начало, конец)
    "Root": (None, (0, 0, 0), (0, 0, 0.3)),
    "Body": ("Root", (0, 0.02, 1.05), (0, 0.02, 1.38)),
    "Chest": ("Body", (0, 0.02, 1.38), (0, 0.02, 2.05)),
    "Head": ("Chest", (0, 0.02, 2.14), (0, 0, 3.25)),
    "Hair": ("Head", F((0, -0.12, 3.05)), F((0, -0.12, 3.5))),
    "Tail": ("Body", (0, 0.57, 1.0), (0, 0.8, 1.04)),
}
for side, s in (("R", -1), ("L", 1)):
    arm, leg = JOINTS[side]["arm"], JOINTS[side]["leg"]
    BONES["Ear" + side] = ("Head", F((s * 0.55, -0.04, 2.7)), F((s * 0.85, -0.04, 3.05)))
    BONES["Lid" + side] = ("Head", F((s * 0.4, -0.6, 2.36)), F((s * 0.4, -0.6, 2.5)))
    BONES["Shoulder" + side] = ("Chest", (s * 0.14, 0.04, 1.8), arm[0])
    BONES["Arm" + side] = ("Shoulder" + side, arm[0], arm[1])
    BONES["Fore" + side] = ("Arm" + side, arm[1], arm[2])
    BONES["Hand" + side] = ("Fore" + side, arm[2], arm[3])
    BONES["Leg" + side] = ("Body", leg[0], leg[1])
    BONES["Shin" + side] = ("Leg" + side, leg[1], leg[2])
    BONES["Foot" + side] = ("Shin" + side, leg[2], leg[3])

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

# Для Roblox — всего две части: Mishka (ткань) и Glaze (белая, красится в игре).
white = bpy.data.materials.new("GlazeWhite")
white.use_nodes = True
white.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.15
part_names = sorted(o.name for o in parts if o != glaze)


def flat_copy(sources, name):
    copies = []
    for source in sources:
        o = source.copy()
        o.data = source.data.copy()
        scene.collection.objects.link(o)
        index = part_names.index(source.name) if source.name in part_names else 0
        ids = o.data.attributes.new("part", "INT", "FACE").data
        ids.foreach_set("value", [index] * len(o.data.polygons))
        copies.append(o)
    joined = join(copies, name)
    tris = sum(len(p.vertices) - 2 for p in joined.data.polygons)
    print("MESH", name, tris)
    assert tris < 20000, "предел Roblox"
    return joined


def flat_color(name):
    return {"EyeShine": "Shine", "Mouth": "Mouth"}.get(name, "Eye" if "Lash" in name else name)


glaze.name = glaze.data.name = "GlazeSource"
flat = [flat_copy([o for o in parts if o != glaze], "Mishka"), flat_copy([glaze], "Glaze")]
flat[1].data.materials.clear()
flat[1].data.materials.append(white)
flat[1].data.attributes.remove(flat[1].data.attributes["part"])
info = {
    "arms": {side: JOINTS[side]["arm"][:2] for side in "RL"},
    "feet": {side: (F(center), rot) for side, (center, rot) in FEET.items()},
    "hands": {side: (F(center), rot) for side, (center, rot) in HANDS.items()},
    "eyes": EYES,
    "head": lambda p: (F(p).x, F(p).z),
    "muzzle": (F((0, -0.8, 1.98)), [c * K for c in (0.44, 0.3, 0.32)]),
    "flat": flat_color,
}
fabric.dress(flat[0], part_names, flat[1].data, info, COLORS)
bpy.ops.object.select_all(action="DESELECT")
for o in [*flat, rig]:
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "mishka.glb"), use_selection=True, export_animations=False,
    export_image_format="JPEG", export_image_quality=93,
)
for o in parts:  # дальше на рендерах — ровно то, что уходит в игру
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


STAND = {"ArmL": [("Y", 48)], "ArmR": [("Y", -48)]}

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
scene.cycles.samples = int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = 720
scene.view_settings.view_transform = "Standard"
target = Vector((0, 0, 1.9))
if os.environ.get("POSES"):  # позы, снятые с игры: {имя: {кость: 12 чисел в осях модели}}
    axes = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
    scene.render.resolution_x = scene.render.resolution_y = 520
    with open(os.environ["POSES"]) as f:
        tests = json.load(f)
    for shot, (yaw, bones) in tests.items():
        for pb in rig.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)
        for name, n in bones.items():
            pb = rig.pose.bones[name]
            turn = axes.transposed() @ Matrix((n[3:6], n[6:9], n[9:12])) @ axes
            move = (Matrix.Translation(axes.transposed() @ Vector(n[:3])) @ turn.to_4x4())
            rest = pb.bone.matrix_local.to_3x3().to_4x4()
            pb.matrix_basis = rest.inverted() @ move @ rest
        y = math.radians(yaw)
        d = Vector((math.sin(y), -math.cos(y), 0.1)).normalized()
        cam.location = Vector((0, 0, 1.95)) + d * 10
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(os.path.dirname(os.environ["POSES"]), f"p_{shot}.png")
        bpy.ops.render.render(write_still=True)
    raise SystemExit(0)
views = {"face": (22, 6), "front": (0, 8), "three_quarter": (35, 14), "side": (90, 8), "back": (155, 14)}
shots = [(view, *angles, COLORS["Glaze"]) for view, angles in views.items()]
shots += [("glaze_" + name, 20, 12, color) for name, color in GLAZE_VARIANTS.items()]


if os.environ.get("VIEWS"):  # только нужные ракурсы: VIEWS=front,side
    shots = [shot for shot in shots if shot[0] in os.environ["VIEWS"].split(",")]

def aim(yaw, pitch):
    y, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))
    cam.location = target + d * 9
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


for view, yaw, pitch, glaze_color in shots:
    bsdf = white.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba(glaze_color)
    aim(yaw, pitch)
    cam.data.lens = 150 if view == "face" else 70
    if view == "face":
        cam.location += Vector((0, 0, 0.75))
    pose(STAND)
    scene.render.filepath = os.path.join(OUT, "renders", view + ".png")
    bpy.ops.render.render(write_still=True)
print("BUILD OK")
