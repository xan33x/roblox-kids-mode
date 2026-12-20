"""Хинкаль-Ниндзя: сборка модели, экспорт GLB и рендеры.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/plush/hinkal/build.py
SKIP_RENDER=1 — только модель, VIEWS=front,back — только нужные ракурсы.
Смотрит в сторону -Y, вверх — Z, всё сразу в размерах игры (студах).
Ткань рисует fabric.py мишки, раскраска — здесь, в paint.
Опорные точки (JOINT, SWORD) должны совпадать с src/client/Plush/Hinkal.luau.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(OUT), "mishka"))
import fabric  # noqa: E402
from fabric import fleece, mix, noise, rgb, step  # noqa: E402

fabric.PASSES = int(os.environ.get("PASSES", 4))

COLORS = {
    "Main": "#F1E4CC",  # тесто
    "Band": "#D8232E",  # повязка
    "Eye": "#FFFFFF",
    "Blade": "#A3A5AD",
    "Gold": "#F6B92B",
    "Guard": "#C9AE93",
    "Strap": "#4A3C38",
}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
Z = Vector((0, 0, 1))
FRONT = Vector((0, -1, 0))
DEEP = 0.93  # тело чуть площе спереди назад
ARM = math.radians(58)

JOINT = {}
for _side, _s in (("R", -1), ("L", 1)):
    _along = Vector((_s * math.sin(ARM), 0, -math.cos(ARM)))
    _a = Vector((_s * 1.0, -0.04, 1.36))
    JOINT[_side] = {
        "arm": [_a, _a + _along * 0.46, _a + _along * 0.82, _a + _along * 1.02],
        "along": _along,
        "foot": Vector((_s * 0.66, -0.5, 0.2)),
    }

# Катана за спиной: рукоять над правым плечом, остриё слева внизу. Начало — середина рукояти.
SWORD_DIR = Vector((0.74, 0.0, -0.67)).normalized()
SWORD_AT = Vector((-1.06, 1.1, 2.42))
SWORD_FLAT = Vector((0, 1, 0))


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def make(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


def mark(o, edge, turn):
    """Для строчек: edge — 0 в середине детали, 1 у края; turn — путь вдоль края в оборотах."""
    for key, values in (
        ("edge", edge),
        ("turn_x", [math.cos(2 * math.pi * a) for a in turn]),
        ("turn_y", [math.sin(2 * math.pi * a) for a in turn]),
    ):
        o.data.attributes.new(key, "FLOAT", "POINT").data.foreach_set("value", values)


def basis(n, up):
    n = n.normalized()
    right = up.cross(n).normalized()
    return Matrix((right, n.cross(right), n)).transposed()


def ellipsoid(name, center, scale, rot=None, seg=24, rings=12):
    rot = rot or Matrix.Identity(3)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    verts = [Vector(center) + rot @ Vector([v.co[i] * scale[i] for i in range(3)]) for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return make(name, verts, faces)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = name
    return objs[0]


def modify(o, *steps):
    bpy.context.view_layer.objects.active = o
    for kind, opts in steps:
        mod = o.modifiers.new(kind, kind)
        for key, value in opts.items():
            setattr(mod, key, value)
        bpy.ops.object.modifier_apply(modifier=mod.name)


def bvh(o):
    return BVHTree.FromPolygons(
        [v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons]
    )


# --- Тело: мешочек теста, собранный складками в хвостик ----------------------
PROFILE = [
    (0.07, 0.0), (0.07, 0.42), (0.11, 0.74), (0.28, 1.02), (0.56, 1.18), (0.88, 1.235),
    (1.22, 1.215), (1.56, 1.135), (1.9, 1.0), (2.18, 0.82), (2.4, 0.61), (2.54, 0.46),
    (2.62, 0.4), (2.69, 0.4), (2.8, 0.45), (2.92, 0.52), (3.03, 0.54), (3.1, 0.47),
    (3.08, 0.36), (2.97, 0.22), (2.91, 0.0),
]


def catmull(points, t):
    i = min(int(t), len(points) - 2)
    f = t - i
    p = [points[max(0, min(len(points) - 1, i + k))] for k in (-1, 0, 1, 2)]
    return [
        0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f**3)
        for a, b, c, d in zip(*p)
    ]


fine = [catmull(PROFILE, i / 40) for i in range((len(PROFILE) - 1) * 40 + 1)]


def radius(z):
    """Радиус тела без складок на высоте z (до хвостика)."""
    side = [(h, r) for h, r in fine if 0.1 < h < 2.6 and r > 0.4]
    return min(side, key=lambda q: abs(q[0] - z))[1]


# Складки: углы неровные, как защипнули пальцами.
CREASES = [i * 360 / 12 + 6 * math.sin(i * 2.4) for i in range(12)]


def crease(angle):
    """1 — на самом дне складки, 0 — на гребне."""
    near = min(abs((angle - c + 180) % 360 - 180) for c in CREASES)
    return math.exp(-((near / 5.2) ** 2)) * 0.75 + math.exp(-((near / 10.5) ** 2)) * 0.25


SECTORS, RINGS = 112, 46
walk = [0]
for a, b in zip(fine, fine[1:]):
    # У хвостика и складок колец больше, чем на гладком пузике.
    walk.append(walk[-1] + math.dist(a, b) * (1 + 1.1 * smooth(2.0, 2.5, b[0])))
ring_at = []
k = 0
for i in range(1, RINGS):
    while walk[k] < walk[-1] * i / RINGS:
        k += 1
    ring_at.append((k / len(fine), *fine[k]))
verts, faces = [Vector((0, 0, fine[0][0]))], []
for path, z, r in ring_at:
    top = path > 0.86  # внутренняя сторона хвостика
    inner = smooth(0.93, 0.99, path)
    for j in range(SECTORS):
        a = 360 * j / SECTORS
        fold = crease(a)
        depth = 0.03 * smooth(1.95, 2.2, z) + 0.2 * smooth(2.2, 2.62, z)
        wave = 0.05 * math.sin(math.radians(a) * 5 + 1) * smooth(2.75, 3.05, z)
        rr = r * (1 - depth * fold * (1 - inner)) + (wave if r > 0.1 else 0) * (1 - inner)
        zz = z - 0.09 * fold * smooth(2.95, 3.12, z) * (1 - inner)
        zz += 0.035 * math.sin(math.radians(a) * 3 + 0.5) * smooth(2.9, 3.1, z) * (1 - inner)
        q = math.radians(a)
        verts.append(Vector((rr * math.sin(q), -rr * math.cos(q) * DEEP, zz)))
verts.append(Vector((0, 0, fine[-1][0])))
last = len(verts) - 1
rows = len(ring_at)
for j in range(SECTORS):
    n = (j + 1) % SECTORS
    faces.append((0, 1 + j, 1 + n))
    for i in range(rows - 1):
        u, w = 1 + i * SECTORS, 1 + (i + 1) * SECTORS
        faces.append((u + j, w + j, w + n, u + n))
    faces.append((1 + (rows - 1) * SECTORS + j, last, 1 + (rows - 1) * SECTORS + n))
body = make("Body", verts, faces)


def on_body(angle, z, height):
    q = math.radians(angle)
    r = radius(z) + height
    return Vector((r * math.sin(q), -r * math.cos(q) * DEEP, z))


# --- Повязка-маска ------------------------------------------------------------
def band_edges(angle):
    a = (angle + 180) % 360 - 180
    front = 1 - smooth(60, 110, abs(a))
    nose = math.exp(-((a / 9) ** 2))
    low = 1.56 - 0.05 * front * math.exp(-(((abs(a) - 28) / 16) ** 2)) + 0.07 * nose * front
    high = 2.1 + 0.02 * front - 0.02 * nose
    back = smooth(120, 175, abs(a))
    return low + 0.07 * back, high - 0.06 * back


BAND, ACROSS = 112, 8
verts, faces, edge, turn = [], [], [], []
for j in range(BAND):
    a = 360 * j / BAND
    low, high = band_edges(a)
    for i in range(ACROSS + 1):
        v = 0.5 - 0.5 * math.cos(math.pi * i / ACROSS)
        e = abs(2 * v - 1)
        wrinkle = 0.008 * math.sin(math.radians(a) * 11 + v * 5) * smooth(70, 120, abs((a + 180) % 360 - 180))
        puffed = 0.075 * max(0, 1 - e**6) ** 0.5 - (0.03 if e > 0.99 else 0) + wrinkle
        verts.append(on_body(a, low + (high - low) * v, puffed))
        edge.append(e)
        turn.append(j / BAND)
for j in range(BAND):
    n = (j + 1) % BAND
    for i in range(ACROSS):
        faces.append(
            (j * (ACROSS + 1) + i, n * (ACROSS + 1) + i, n * (ACROSS + 1) + i + 1, j * (ACROSS + 1) + i + 1)
        )
band = make("Band", verts, faces)
mark(band, edge, turn)
cloth = bvh(band)
# Тело под повязкой не видно: убираем, чтобы не тратить на него треугольники.
bm = bmesh.new()
bm.from_mesh(body.data)
covered = set()
for v in bm.verts:
    low, high = band_edges(math.degrees(math.atan2(v.co.x, -v.co.y / DEEP)))
    if low + 0.07 < v.co.z < high - 0.07:
        covered.add(v)
hidden = [f for f in bm.faces if all(v in covered for v in f.verts)]
bmesh.ops.delete(bm, geom=hidden, context="FACES")
bm.to_mesh(body.data)
bm.free()


# --- Глаза: белые нашивки с прищуром и веки, спрятанные внутри ------------------
EYE = [(0.17, -0.075), (0.45, 0.055), (0.75, 0.185), (0.8, 0.1), (0.765, -0.03), (0.67, -0.14),
       (0.53, -0.195), (0.37, -0.175)]


def closed(points, count):
    n = len(points)
    out = []
    for i in range(count * 8):
        t = n * i / (count * 8)
        k, f = int(t), t - int(t)
        p = [points[(k + d) % n] for d in (-1, 0, 1, 2)]
        out.append(Vector([
            0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f**3)
            for a, b, c, d in zip(*p)
        ]))
    walked = [0]
    for a, b in zip(out, out[1:] + out[:1]):
        walked.append(walked[-1] + (b - a).length)
    result, k = [], 0
    for i in range(count):
        while walked[k] < walked[-1] * i / count:
            k += 1
        result.append(out[k % len(out)])
    return result


def patch(name, s, outline, height, rings=5):
    """Выпуклая нашивка поверх повязки."""
    middle = sum(outline, Vector((0, 0))) / len(outline)
    count = len(outline)
    verts, faces, edge, turn = [], [], [], []

    def place(q, r):
        hit, normal, _, _ = cloth.ray_cast(Vector((s * q.x, -3, 1.84 + q.y)), -FRONT)
        verts.append(hit + normal * (height * max(0, 1 - r**2) ** 0.5 - 0.01))
        edge.append(r)

    place(middle, 0)
    turn.append(0)
    for k in range(1, rings + 1):
        r = math.sin(k / rings * math.pi / 2)
        for i, q in enumerate(outline):
            place(middle.lerp(q, r), r)
            turn.append(i / count)
    for i in range(count):
        j = (i + 1) % count
        faces.append((0, 1 + i, 1 + j))
        for k in range(rings - 1):
            a, b = 1 + k * count, 1 + (k + 1) * count
            faces.append((a + i, b + i, b + j, a + j))
    o = make(name, verts, faces)
    mark(o, edge, turn)
    if o.data.polygons[0].normal.y > 0:
        o.data.flip_normals()
    return o, middle


LID_HIDE = {}
for s, side in ((-1, "R"), (1, "L")):
    outline = closed(EYE, 34)
    _, middle = patch("Eye" + side, s, outline, 0.04)
    bigger = [middle + (q - middle) * 1.13 for q in outline]
    lid, _ = patch("Lid" + side, s, bigger, 0.085, 4)
    _, normal, _, _ = cloth.ray_cast(Vector((s * middle.x, -3, 1.84 + middle.y)), -FRONT)
    LID_HIDE[side] = normal * -0.3
    for v in lid.data.vertices:
        v.co += LID_HIDE[side]

# --- Узел и два хвоста повязки --------------------------------------------------
KNOT = on_body(180, 1.83, 0.1)
ellipsoid("Knot", KNOT, (0.17, 0.12, 0.155), None, 18, 10)
TAILS = {}
for s, side in ((-1, "R"), (1, "L")):
    root = KNOT + Vector((s * 0.07, 0.02, -0.03))
    end = Vector((s * 0.6, 0.0, 1.0))
    end = Vector((end.x, on_body(180 - s * 30, 1.0, 0.0).y + 0.16, end.z))
    middle = root.lerp(end, 0.5) + Vector((s * 0.05, 0.07, 0.04))
    TAILS[side] = (root, middle, end)
    verts, faces, edge, turn = [], [], [], []
    ALONG, ROUND = 12, 14
    for i in range(ALONG + 1):
        t = i / ALONG
        at = root * (1 - t) ** 2 + middle * 2 * t * (1 - t) + end * t * t
        way = ((middle - root) * (1 - t) + (end - middle) * t).normalized()
        wide = Vector((0, 1, 0)).cross(way).normalized()
        wide = (wide + Vector((0, 0.25 * math.sin(t * 5), 0))).normalized()
        thick = way.cross(wide).normalized()
        w = 0.07 + 0.17 * smooth(0, 0.8, t)
        h = 0.05 * (0.25 if i == ALONG else 1)
        for j in range(ROUND):
            q = 2 * math.pi * j / ROUND
            c, d = math.cos(q), math.sin(q)
            c = math.copysign(abs(c) ** 0.6, c)
            slant = way * (0.1 * c * s * t * t)  # край срезан наискосок
            point = at + wide * w * c + thick * h * d + slant
            # Лента лежит поверх клинка, а не режет его.
            way_off = point - SWORD_AT
            off = math.hypot(way_off.x, way_off.z) ** 2 - (way_off.x * SWORD_DIR.x + way_off.z * SWORD_DIR.z) ** 2
            over = smooth(0.46, 0.2, math.sqrt(max(0, off)))
            point.y += over * max(0, 1.29 - at.y)
            verts.append(point)
            edge.append(abs(c))
            turn.append(t)
    for i in range(ALONG):
        for j in range(ROUND):
            n = (j + 1) % ROUND
            faces.append((i * ROUND + j, i * ROUND + n, (i + 1) * ROUND + n, (i + 1) * ROUND + j))
    faces.append(tuple(ALONG * ROUND + j for j in range(ROUND)))
    tail = make("Tail" + side, verts, faces)
    mark(tail, edge, turn)

# --- Лапки --------------------------------------------------------------------
PAWS = {}
for s, side in ((-1, "R"), (1, "L")):
    shoulder, elbow, wrist, tip = JOINT[side]["arm"]
    along = JOINT[side]["along"]
    palm = Vector((-s * math.cos(ARM), 0, -math.sin(ARM)))
    rot = basis(palm, along)
    pieces = []
    for i in range(13):
        t = i / 12
        at = shoulder.lerp(wrist, t)
        pieces.append(ellipsoid("_arm", at, [0.25 - 0.03 * math.sin(math.pi * t * 0.9)] * 3))
    hand = wrist + along * 0.1
    pieces.append(ellipsoid("_arm", hand, (0.27, 0.26, 0.23), rot))
    for angle in (-40, 0, 40):
        a = math.radians(angle)
        at = hand + (rot.col[0] * math.sin(a) * 0.9 + rot.col[1] * math.cos(a)) * 0.2
        pieces.append(ellipsoid("_arm", at, (0.11, 0.115, 0.11), rot))
    arm = join(pieces, "Arm" + side)
    modify(
        arm,
        ("REMESH", {"mode": "VOXEL", "voxel_size": 0.032, "use_smooth_shade": True}),
        ("SMOOTH", {"factor": 0.5, "iterations": 9}),
    )
    for v in arm.data.vertices:  # ложбинки между пальчиками
        q = v.co - hand
        x, y = q.dot(rot.col[0]), q.dot(rot.col[1])
        push = 0
        for angle in (-20, 20):
            a = math.radians(angle)
            down, off = x * math.sin(a) + y * math.cos(a), x * math.cos(a) - y * math.sin(a)
            push += math.exp(-((off / 0.03) ** 2)) * smooth(0.1, 0.22, down)
        if push > 0.01:
            v.co -= q.normalized() * 0.05 * min(push, 1)
    bm = bmesh.new()
    bm.from_mesh(arm.data)
    buried = [v for v in bm.verts if (v.co - shoulder).dot(along) < -0.3]
    bmesh.ops.delete(bm, geom=buried, context="VERTS")  # спрятано в теле
    bm.to_mesh(arm.data)
    bm.free()
    modify(arm, ("DECIMATE", {"ratio": 1250 / (2 * len(arm.data.polygons))}))
    arm.data.polygons.foreach_set("use_smooth", [True] * len(arm.data.polygons))
    PAWS[side] = (hand, rot)

    foot = JOINT[side]["foot"]
    out = basis(Z, Vector((s * 0.3, -1, 0)).normalized())
    o = ellipsoid("Foot" + side, foot, (0.33, 0.43, 0.215), out, 26, 14)
    for v in o.data.vertices:
        v.co.z = max(v.co.z, 0.0)

# --- Катана: мягкая, из серого плюша ---------------------------------------------
HANDLE, BLADE = 0.46, 2.45  # от середины рукояти до гарды и до острия
SWORD = Matrix((SWORD_FLAT.cross(SWORD_DIR) * -1, SWORD_DIR, SWORD_FLAT)).transposed()
SWORD.col[0] = SWORD.col[1].cross(SWORD.col[2])  # x — режущая сторона, y — к острию, z — плоскость


def sword(x, y, z):
    return SWORD_AT + SWORD @ Vector((x, y, z))


def rod(name, sections, count=18, power=1.0):
    """Труба из сечений (y, сдвиг x, полуширина x, полутолщина z)."""
    verts, faces = [], []
    for y, shift, w, h in sections:
        for j in range(count):
            q = 2 * math.pi * j / count
            c, d = math.cos(q), math.sin(q)
            c, d = math.copysign(abs(c) ** power, c), math.copysign(abs(d) ** power, d)
            verts.append(sword(shift + w * c, y, h * d))
    for i in range(len(sections) - 1):
        for j in range(count):
            n = (j + 1) % count
            faces.append((i * count + j, i * count + n, (i + 1) * count + n, (i + 1) * count + j))
    faces.append(tuple(range(count)))
    faces.append(tuple((len(sections) - 1) * count + j for j in range(count)))
    return make(name, verts, faces)


def ends(y0, y1, w, h, soft=0.05):
    """Скруглённый с двух сторон валик."""
    out = [(y0 + soft * (1 - math.cos(a)), 0, w * max(0.02, math.sin(a)), h * max(0.02, math.sin(a)))
           for a in (0, 0.4, 0.8, 1.2, 1.57)]
    back = [(y0 + y1 - y, s, a, b) for y, s, a, b in reversed(out)]
    return out + back


rod("Handle", [(-0.44 + 0.9 * i / 8, 0, 0.135, 0.12) for i in range(9)])
rod("Cap", ends(-0.58, -0.4, 0.15, 0.135, 0.09))
rod("Collar", ends(0.42, 0.56, 0.15, 0.13, 0.04))
rod("Guard", ends(0.5, 0.62, 0.29, 0.26, 0.05), 22)
blade = []
for i in range(17):
    t = i / 16
    y = 0.58 + (BLADE - 0.58) * t
    sweep = -0.13 * t * t  # лёгкий изгиб
    tip = max(0.03, 1 - smooth(0.84, 1.0, t) ** 1.5)
    blade.append((y, sweep - 0.1 * (1 - tip), 0.13 * tip, 0.07 * max(0.15, tip)))
rod("Blade", blade, 16)
for number, y in enumerate((1.0, 1.75)):  # две петли держат клинок на спине
    t = (y - 0.58) / (BLADE - 0.58)
    shift = -0.13 * t * t
    rod(f"Strap{number}", [(y - 0.085, shift, 0.165, 0.1), (y - 0.07, shift, 0.185, 0.12),
                           (y + 0.07, shift, 0.185, 0.12), (y + 0.085, shift, 0.165, 0.1)], 18, 0.8)

# --- Кости ----------------------------------------------------------------------
def bind(o, weights):
    for v in o.data.vertices:
        own = {bone: w for bone, w in weights(v.co).items() if w > 0.02}
        total = sum(own.values())
        for bone, w in own.items():
            group = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
            group.add([v.index], w / total, "REPLACE")


def soft(p):
    top, hair = smooth(0.55, 1.45, p.z), smooth(2.5, 2.8, p.z)
    return {"Body": 1 - top, "Top": top * (1 - hair), "Hair": hair}


def arm_weights(side):
    joints = JOINT[side]["arm"]

    def weights(p):
        result = {"Arm" + side: 1.0}
        for at, bone, width in ((joints[1], "Fore", 0.13), (joints[2], "Hand", 0.1)):
            k = smooth(-width, width, (p - at).dot(JOINT[side]["along"]))
            for other in result:
                result[other] *= 1 - k
            result[bone + side] = k
        return result

    return weights


def tail_weights(side):
    root, _, end = TAILS[side]

    def weights(p):
        t = (p - root).dot(end - root) / (end - root).length_squared
        k = smooth(0.3, 0.7, t)
        return {"Knot" + side: 1 - k, "Tip" + side: k}

    return weights


rigid = {"Band": "Top", "Knot": "Top", "Strap0": "Top", "Strap1": "Top"}
rigid |= {name: "Katana" for name in ("Handle", "Cap", "Collar", "Guard", "Blade")}
for side in "RL":
    rigid |= {"Eye" + side: "Top", "Lid" + side: "Lid" + side, "Foot" + side: "Foot" + side}
    bind(bpy.data.objects["Arm" + side], arm_weights(side))
    bind(bpy.data.objects["Tail" + side], tail_weights(side))
bind(body, soft)
for name, bone in rigid.items():
    bind(bpy.data.objects[name], lambda _, bone=bone: {bone: 1})

BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.3)),
    "Body": ("Root", (0, 0, 0.6), (0, 0, 1.0)),
    "Top": ("Body", (0, 0, 1.0), (0, 0, 2.0)),
    "Hair": ("Top", (0, 0, 2.6), (0, 0, 3.1)),
    "Katana": ("Root", SWORD_AT, SWORD_AT + SWORD_DIR * 0.5),
}
for side, s in (("R", -1), ("L", 1)):
    arm, tail = JOINT[side]["arm"], TAILS[side]
    foot = JOINT[side]["foot"]
    BONES["Lid" + side] = ("Top", (s * 0.5, -0.8, 1.84), (s * 0.5, -0.8, 2.0))
    BONES["Arm" + side] = ("Top", arm[0], arm[1])
    BONES["Fore" + side] = ("Arm" + side, arm[1], arm[2])
    BONES["Hand" + side] = ("Fore" + side, arm[2], arm[3])
    BONES["Foot" + side] = ("Root", foot, foot + Vector((0, -0.3, 0)))
    middle = tail[0].lerp(tail[2], 0.5)
    BONES["Knot" + side] = ("Top", tail[0], middle)
    BONES["Tip" + side] = ("Knot" + side, middle, tail[2])


def game(p):
    """Оси Blender -> оси игры."""
    return tuple(round(c, 4) for c in (-p[0], p[2], p[1]))


for name, (_, start, _) in BONES.items():
    print("BONE", name, game(start))
for side in "RL":
    print("LID", side, game(-LID_HIDE[side]))
print("SWORD x", game(SWORD.col[0]), "y", game(SWORD.col[1]), "z", game(SWORD.col[2]))

parts = sorted((o for o in scene.objects if o.type == "MESH"), key=lambda o: o.name)
part_names = [o.name for o in parts]
for index, o in enumerate(parts):
    assert all(v.groups for v in o.data.vertices), f"вершины без костей: {o.name}"
    o.data.attributes.new("part", "INT", "FACE").data.foreach_set("value", [index] * len(o.data.polygons))
    print("PART", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))


# --- Раскраска --------------------------------------------------------------------
def waves(u, v, width):
    """Узор «волны»: ряды чешуек из трёх дуг. Возвращает 1 на линии."""
    size, rise = width / 2, width / 4
    line, free = np.zeros(len(u), np.float32), np.ones(len(u), bool)
    first = np.ceil((v - size) / rise)
    for k in range(5):
        row = first + k
        across = (u / width + (row % 2) * 0.5 + 0.5) % 1 - 0.5
        r = np.hypot(across * width, v - row * rise) / size
        inside = free & (r < 1)
        arcs = np.max([np.exp(-(((r - at) / 0.055) ** 2)) for at in (0.93, 0.62, 0.31)], 0)
        line[inside] = arcs[inside]
        free &= ~inside
    return line


def paint(names, part, p, n, dark, edge, info, colors):
    count = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    which = {name: part == i for i, name in enumerate(names)}

    def group(*starts):
        on = np.zeros(count, bool)
        for name in names:
            if name.startswith(starts):
                on |= which[name]
        return on

    color = np.zeros((count, 3), np.float32)
    height = np.zeros(count, np.float32)
    rough = np.full(count, 0.9, np.float32)
    tone = np.zeros(count, np.float32)
    body, dough = which["Body"], group("Body", "Arm", "Foot")
    red = group("Band", "Knot", "Tail", "Lid")

    # --- Тесто: мягкий велюр, сверху сливочный, снизу и на кончиках тёплый ---
    curls = fleece(p, 48, 1) * 0.5 + fleece(p, 84, 2) * 0.5
    soft_spots = noise(p * 1.7, 4)
    color[dough] = rgb("#F6E6CB")
    color = mix(color, rgb("#FFF9EE"), dough * step(-0.35, 0.9, n[:, 2] + soft_spots * 0.12) * 0.85)
    color = mix(color, rgb("#EDBE8E"), dough * step(-0.25, -1, n[:, 2]) * 0.45)
    height += dough * (curls * 0.0017 + noise(p * 5, 3) * 0.002)
    tone += dough * ((curls - 0.5) * 0.035 + soft_spots * 0.012)
    color = mix(color, rgb("#EFC08C"), body * step(2.93, 3.1, z) * 0.5)  # подрумяненный край защипа

    # Складки у хвостика: глубокие тёплые заломы и тонкие морщинки между ними.
    angle = np.degrees(np.arctan2(x, -y / DEEP)) % 360
    wide = np.hypot(x, y / DEEP)
    turned = np.sort(np.array(CREASES) % 360)
    between = (turned + np.roll(turned, -1) + np.where(np.roll(turned, -1) < turned, 360, 0)) / 2

    def near(lines):
        best = np.full(count, 999, np.float32)
        for c in lines:
            best = np.minimum(best, np.abs((angle - c + 180) % 360 - 180))
        return wide * np.radians(best)

    reach = near(turned)
    tall = step(1.86, 2.35, z) * step(3.16, 3.06, z) * body
    line, halo = np.exp(-((reach / 0.02) ** 2)) * tall, np.exp(-((reach / 0.07) ** 2)) * tall
    color = mix(color, rgb("#E3B482"), halo * 0.5)
    color = mix(color, rgb("#A87748"), line * 0.6)
    thin = np.exp(-((near(between) / 0.012) ** 2)) * step(2.2, 2.45, z) * step(3.0, 2.85, z) * body
    color = mix(color, rgb("#D6A878"), thin * 0.4)
    height -= line * 0.016 + halo * 0.006 + thin * 0.006

    # Тень от повязки на тесте: ровная, по её краю.
    a = np.abs((angle + 180) % 360 - 180)
    front, nose, back = 1 - step(60, 110, a), np.exp(-((a / 9) ** 2)), step(120, 175, a)
    low = 1.56 - 0.05 * front * np.exp(-(((a - 28) / 16) ** 2)) + 0.07 * nose * front + 0.07 * back
    high = 2.1 + 0.02 * front - 0.02 * nose - 0.06 * back
    under = np.where(z < 1.83, np.exp(-np.maximum(0, low - z) / 0.075) * 0.6, np.exp(-np.maximum(0, z - high) / 0.035) * 0.4)
    color = mix(color, rgb("#B98A5C"), np.clip(under, 0, 0.7) * body)

    # Ложбинки между пальчиками.
    for side, (hand, rot) in PAWS.items():
        q = p - np.array(hand, np.float32)
        hx, hy = q @ np.array(rot.col[0], np.float32), q @ np.array(rot.col[1], np.float32)
        for turn_by in (-20, 20):
            a = math.radians(turn_by)
            down, off = hx * math.sin(a) + hy * math.cos(a), hx * math.cos(a) - hy * math.sin(a)
            on = which["Arm" + side] * step(0.1, 0.2, down)
            cut = np.exp(-((off / 0.013) ** 2)) * on
            color = mix(color, rgb("#DFAE7C"), np.exp(-((off / 0.04) ** 2)) * on * 0.25)
            color = mix(color, rgb("#B98A5C"), cut * 0.4)
            height -= cut * 0.006
        color = mix(color, rgb("#F2BE94"), which["Arm" + side] * step(0.12, 0.34, hy) * 0.35)
    color = mix(color, rgb("#F2BE94"), group("Foot") * step(-0.6, -0.92, y) * 0.35)

    # Швы: канавка, выпуклые стежки и сборка ткани вокруг.
    groove = np.zeros(count, np.float32)
    thread = np.zeros(count, np.float32)

    def sew(d, along, on):
        nonlocal height
        g, t = fabric.seam(d, along, on)
        np.maximum(groove, g, out=groove)
        np.maximum(thread, t, out=thread)
        height += np.cos(along / 0.06 * math.pi) * np.exp(-np.abs(d) / 0.05) * on * 0.004

    sew(x, z, step(0.16, 0.24, z) * step(0.95, 0.85, z) * step(0.4, 0.6, -n[:, 1]) * body)
    sew(x, z, step(0.16, 0.24, z) * step(1.5, 1.42, z) * step(0.4, 0.6, n[:, 1]) * body)
    for name in ("FootR", "FootL"):
        sew(z - 0.15, np.arctan2(x - np.sign(x) * 0.66, y + 0.5) * 0.38, which[name] * 1.0)
    height = height * (1 - 0.8 * np.maximum(groove, thread)) - groove * 0.016 + thread * 0.012
    color = mix(color, rgb("#B98C5C"), groove * 0.55)
    color = mix(color, rgb("#FFF8E8"), thread * 0.9)

    # --- Повязка: плотная саржа с узором «волны», подгибом и прострочкой ---
    band = which["Band"]
    color[red] = rgb(colors["Band"])
    around = np.radians(angle) * 1.15
    u = np.where(band, around, x)
    rib = np.sin((u + z) * 2 * math.pi / 0.03)
    fuzz = noise(p * 60, 5)
    height += red * (rib * 0.0013 + fuzz * 0.0008 + noise(p * 6, 6) * 0.003)
    tone += red * (rib * 0.022 + fuzz * 0.03 + noise(p * 2.4, 7) * 0.05)
    color = mix(color, rgb("#F03A40"), red * step(0.1, 1, n[:, 2]) * 0.45)
    color = mix(color, rgb("#A90F1E"), red * step(-0.1, -0.9, n[:, 2]) * 0.5)
    pattern = waves(around, z, 2 * math.pi * 1.15 / 34) * band * step(0.68, 0.6, edge[:, 0])
    color = mix(color, rgb("#A80F1D"), pattern * 0.42)
    height += pattern * 0.0022

    def stitches(on, at, width, dashes, dark_color, thread_color):
        turn = np.arctan2(edge[:, 2], edge[:, 1]) / (2 * math.pi)
        beat = np.abs((turn * dashes) % 1 - 0.5)
        d = np.abs(edge[:, 0] - at)
        dash = step(width, width * 0.6, d) * step(0.37, 0.32, beat) * on
        ditch = np.exp(-((d / (width * 1.6)) ** 2)) * on
        return dash, ditch, mix(mix(color, rgb(dark_color), ditch * 0.4), rgb(thread_color), dash * 0.92)

    hem = np.exp(-(((edge[:, 0] - 0.7) / 0.018) ** 2)) * band  # край подгиба
    color = mix(color, rgb("#7E0A16"), hem * 0.6)
    height += band * step(0.69, 0.73, edge[:, 0]) * 0.006
    dash, ditch, color = stitches(band, 0.84, 0.042, 92, "#8E0F1B", "#FFB0A6")
    height += dash * 0.008 - ditch * 0.005
    dash, ditch, color = stitches(group("Tail"), 0.86, 0.045, 14, "#8E0F1B", "#FFB0A6")
    height += dash * 0.007 - ditch * 0.005
    knot = which["Knot"]  # узел затянут: складки сходятся к середине
    q = p - np.array(KNOT, np.float32)
    pull = np.sin(np.arctan2(q[:, 2], q[:, 0]) * 9 + noise(p * 9, 8)) * step(0.02, 0.12, np.hypot(q[:, 0], q[:, 2]))
    color = mix(color, rgb("#8E0F1B"), knot * step(0.2, -0.9, pull) * 0.4)
    height += knot * pull * 0.007
    lids = group("Lid")
    color = mix(color, rgb("#7A0C17"), lids * step(0.1, 0.03, np.abs(z - info["lid"](x))) * 0.9)

    # --- Глаза: гладкий атлас, край обшит гладью, снаружи тёмный кант ---
    eyes = group("Eye")
    rim = edge[:, 0]
    turn = np.arctan2(edge[:, 2], edge[:, 1])
    color[eyes] = rgb("#FFFFFF")
    color = mix(color, rgb("#D5DEF2"), eyes * step(1.8, 1.98, z) * 0.55)
    satin = np.sin(turn * 75) * step(0.72, 0.76, rim) * step(0.93, 0.9, rim) * eyes
    height += satin * 0.0035 + eyes * step(0.7, 0.76, rim) * 0.006
    color = mix(color, rgb("#C3CBDD"), np.maximum(0, -satin) * 0.45)
    color = mix(color, rgb("#AEB8CE"), eyes * np.exp(-(((rim - 0.72) / 0.022) ** 2)) * 0.6)
    color = mix(color, rgb("#4B0710"), eyes * step(0.9, 0.93, rim))
    rough[eyes] = 0.6

    # --- Катана: координаты вдоль клинка ---
    q = p - np.array(SWORD_AT, np.float32)
    sx, sy, sz = (q @ np.array(SWORD.col[i], np.float32) for i in range(3))
    steel = which["Blade"]
    sweep = -0.13 * np.clip((sy - 0.58) / (BLADE - 0.58), 0, 1) ** 2
    across = sx - sweep
    brushed = noise(np.stack([sy * 5, across * 130, sz * 40], 1), 9)
    color[steel] = rgb("#8C96AB")
    color = mix(color, rgb("#667089"), steel * step(-0.04, -0.12, across) * 0.8)
    color = mix(color, rgb("#B7C1D4"), steel * step(-0.03, 0.04, across) * 0.8)
    # Линия закалки: волна вдоль лезвия, за ней — светлая заточка.
    temper = 0.05 + 0.012 * np.sin(sy * 24) + 0.007 * np.sin(sy * 51 + 1)
    color = mix(color, rgb("#F3F6FC"), steel * step(-0.008, 0.012, across - temper) * 0.95)
    color = mix(color, rgb("#FFFFFF"), steel * np.exp(-(((across - temper) / 0.008) ** 2)) * 0.7)
    ridge = np.exp(-(((across + 0.005) / 0.008) ** 2)) * steel
    color = mix(color, rgb("#E6ECF7"), ridge * 0.8)
    fuller = np.exp(-(((across + 0.06) / 0.014) ** 2)) * steel * step(0.7, 0.8, sy) * step(2.15, 2.0, sy)
    color = mix(color, rgb("#4B546B"), fuller * 0.75)
    height += ridge * 0.004 - fuller * 0.01
    tone += steel * brushed * 0.035
    rough[steel] = 0.34

    gold, hot, deep = rgb("#F3B02A"), rgb("#FFE28A"), rgb("#A8650F")
    metal = group("Cap", "Collar")
    color[metal] = gold
    color = mix(color, hot, metal * step(0.1, 0.9, n[:, 2]) * 0.7)
    color = mix(color, deep, metal * step(0, -0.9, n[:, 2]) * 0.5)
    rings = np.exp(-(((sy % 0.07 - 0.035) / 0.007) ** 2)) * metal
    color = mix(color, deep, rings * 0.55)
    height -= rings * 0.006
    guard = which["Guard"]
    r = np.hypot(sx / 0.29, sz / 0.26)
    theta = np.arctan2(sz, sx)
    color[guard] = rgb("#B98E62")
    color = mix(color, rgb("#E4C39A"), guard * step(0.0, 0.9, n[:, 2]) * 0.6)
    petal = np.abs(r - (0.66 + 0.13 * np.cos(theta * 8)))
    carve = np.exp(-((petal / 0.03) ** 2)) * guard * step(0.95, 0.85, r)
    color = mix(color, rgb("#5E3B1E"), carve * 0.75)
    color = mix(color, gold, guard * step(0.86, 0.92, r))
    color = mix(color, deep, guard * np.exp(-(((r - 0.87) / 0.025) ** 2)) * 0.6)
    height -= carve * 0.008
    rough[metal | guard] = 0.36

    # Рукоять: кожа ската в ромбах, поверх — плетёный шнур крест-накрест.
    grip = which["Handle"]
    turn = np.arctan2(sz / 0.12, sx / 0.135) / math.pi
    cell = np.abs((sy / 0.215 + 0.5) % 1 - 0.5) * 2
    beside = np.abs(np.abs(turn) - 0.5) * 2
    diamond = cell + beside * 1.5
    color[grip] = rgb("#C81F2C")
    braid = np.sin(sy * 2 * math.pi / 0.03 + np.sin(turn * math.pi * 14) * 1.6)
    cord = grip * step(0.62, 0.68, diamond)
    color = mix(color, rgb("#7E0A16"), cord * step(0.1, -0.9, braid) * 0.55)
    color = mix(color, rgb("#F4595C"), cord * step(0.3, 1, braid) * 0.3)
    height += cord * (0.016 + braid * 0.003)
    inside = grip * step(0.66, 0.58, diamond)
    color = mix(color, rgb("#FFC846"), inside)
    pearls = np.cos(sy * 2 * math.pi / 0.032) * np.cos(turn * math.pi * 26)
    color = mix(color, rgb("#FFF0B8"), inside * step(0.2, 0.8, pearls) * 0.8)
    color = mix(color, rgb("#B8731A"), inside * step(-0.1, -0.8, pearls) * 0.4)
    height += inside * pearls * 0.004
    color = mix(color, rgb("#5A0710"), np.exp(-(((diamond - 0.66) / 0.04) ** 2)) * grip * 0.75)

    # Кожаные петли: прострочка по краям и заклёпка.
    leather = group("Strap")
    middle = np.where(sy > 1.37, 1.75, 1.0)
    lane = np.abs(sy - middle)
    phi = np.arctan2(sz, across)
    color[leather] = rgb("#5B3A2A")
    color = mix(color, rgb("#8A5C40"), leather * step(0.05, 0.0, lane) * 0.55)
    color = mix(color, rgb("#2E1A12"), leather * step(0.062, 0.08, lane) * 0.8)
    grain = noise(p * 55, 10)
    tone += leather * grain * 0.07
    dash = step(0.008, 0.004, np.abs(lane - 0.052)) * step(0.36, 0.28, np.abs((phi * 4.5) % 1 - 0.5)) * leather
    color = mix(color, rgb("#F0CF9A"), dash)
    height += dash * 0.006 + leather * grain * 0.0015
    stud = np.hypot(sy - middle, across) / 0.032
    stud_on = leather * step(1.1, 0.9, stud) * (np.abs(sz) > 0.08)
    color = mix(color, gold, stud_on)
    color = mix(color, hot, stud_on * step(0.6, 0.1, stud))
    height += stud_on * 0.014 * np.sqrt(np.clip(1 - stud**2, 0, 1))
    rough[leather] = 0.55

    color = color * (1.0 + tone)[:, None]
    depth = step(0.03, 0.62, np.where(lids | eyes | group("Arm", "Handle", "Cap", "Collar", "Guard", "Blade"), 0, dark))
    depth = depth[:, None]
    tint = np.where(red[:, None], np.array([0.42, 0.55, 0.45]), np.array([0.2, 0.36, 0.5])).astype(np.float32)
    color = color * (1 - depth * tint)
    return np.clip(color, 0, 1), height, np.clip(rough, 0.05, 1)


EMPTY = bpy.data.meshes.new("Empty")
flat = join(parts, "Hinkal")
tris = sum(len(p.vertices) - 2 for p in flat.data.polygons)
print("MESH Hinkal", tris)
assert tris < 20000, "предел Roblox"
# Подвижные части не оставляют нарисованной тени: она осталась бы пятном, когда они сдвинутся.
MOVING = ("Band", "Eye", "Lid", "Arm", "Foot", "Tail", "Strap", "Handle", "Cap", "Collar", "Guard", "Blade")
# Линия сомкнутого века: наклон как у глаза.
info = {"eyes": {}, "flat": lambda name: "Main", "lid": lambda x: 1.74 + (np.abs(x) - 0.5) * 0.28, "shadeless": MOVING}
fabric.dress(flat, part_names, EMPTY, info, COLORS, paint, "Hinkal")

rig = bpy.data.objects.new("HinkalRig", bpy.data.armatures.new("HinkalRig"))
scene.collection.objects.link(rig)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, (parent, start, end) in BONES.items():
    bone = rig.data.edit_bones.new(name)
    bone.head, bone.tail = start, end
    if parent:
        bone.parent = rig.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
flat.parent = rig
flat.modifiers.new("Armature", "ARMATURE").object = rig
for o in (flat, rig):
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "hinkal.glb"), use_selection=True, export_animations=False,
    export_image_format="JPEG", export_image_quality=93,
)
if os.environ.get("SKIP_RENDER"):
    print("BUILD OK (без рендеров)")
    raise SystemExit(0)

# --- Рендеры ------------------------------------------------------------------------
for side, s in (("R", -1), ("L", 1)):
    pb = rig.pose.bones["Arm" + side]
    bpy.context.view_layer.update()
    at = Matrix.Translation(pb.head.copy())
    pb.matrix = at @ Matrix.Rotation(math.radians(s * 24), 4, "Y") @ at.inverted() @ pb.matrix
world = bpy.data.worlds.new("World")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.93, 0.95, 1, 1)
bg.inputs["Strength"].default_value = 0.7
scene.world = world
for turn_by, energy in (((0.75, 0.1, -0.5), 1.8), ((0.9, 0, 2.6), 1.1)):
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy, light.angle = energy, 0.6
    lamp = bpy.data.objects.new("Sun", light)
    lamp.rotation_euler = turn_by
    scene.collection.objects.link(lamp)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = int(os.environ.get("PIXELS", 720))
scene.view_settings.view_transform = "Standard"
VIEWS = {"front": (0, 8), "side": (-90, 8), "left": (90, 8), "back": (180, 8), "three_quarter": (35, 14), "face": (18, 6)}
for view, (yaw, pitch) in VIEWS.items():
    if os.environ.get("VIEWS") and view not in os.environ["VIEWS"].split(","):
        continue
    a, b = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b)))
    cam.location = Vector((0, 0, 2.05 if view == "face" else 1.6)) + d * 9
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 130 if view == "face" else 72
    scene.render.filepath = os.path.join(OUT, "renders", view + ".png")
    bpy.ops.render.render(write_still=True)
print("BUILD OK")
