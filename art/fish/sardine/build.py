"""Sardine (Причал, Common) для Cast For Sea Monsters: модель, экспорт GLB и рендеры.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sardine/build.py
SKIP_RENDER=1 — только модель. SAMPLES — качество рендера (по умолчанию 48).

Рыба мультяшная и добрая: большие блестящие глаза, улыбка, румянец, круглое брюшко.
Плывёт в сторону -Y, вверх — Z. Размеры — в студах игры, длина около 2,3.
Одна модель на вид: мутации в игре делаются материалом, поэтому ткань — одна текстура.
Скелет из трёх костей (Root, Body, Tail), чтобы рыба виляла хвостом в аквариуме.
Ткань рисует fabric.dress из art/plush/mishka/fabric.py с раскраской fish_paint ниже.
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
sys.path.insert(0, os.path.join(OUT, "..", "..", "plush", "mishka"))
import fabric  # noqa: E402
from fabric import mix, noise, rgb, step  # noqa: E402

fabric.SIZE = 1024  # рыб в аквариуме много: текстура вдвое меньше, чем у плюша
fabric.STRIP = fabric.SIZE // 16
TARGET_TRIS = 3600

COLORS = {
    "Main": "#4F8FE8",  # бок: голубой
    "Light": "#F4F8FF",  # брюшко
    "Back": "#2D5FB8",  # спинка: синяя
    "Fin": "#7FC0FF",  # плавники
    "Mouth": "#3A2A55",
    "Eye": "#18203A",
    "Shine": "#FFFFFF",
}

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
    n = n.normalized()
    right = up.cross(n).normalized()
    return Matrix((right, n.cross(right), n)).transposed()


def ellipsoid(name, center, scale, mat="Main", rot=None, seg=24, rings=12):
    rot = rot or Matrix.Identity(3)
    center = Vector(center)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    verts = [center + rot @ Vector([v.co[i] * scale[i] for i in range(3)]) for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return make(name, verts, faces, mat)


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
    return BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])


def project(tree, p, n, far=1.5):
    hit = tree.ray_cast(p + n * far, -n)[0]
    return hit if hit is not None else tree.find_nearest(p)[0]


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def fin(points, thickness, normal_axis):
    """Плавник: цепочка плоских овалов от корня к краю. points — [(центр, радиус)]."""
    for at, r in points:
        scale = [r, r, r]
        scale[normal_axis] = thickness
        ellipsoid("_part", at, scale, seg=20, rings=10)


# --- Тело: груша от носа к хвостовому стеблю ------------------------------------
NOSE_Y, TAIL_Y = -1.02, 0.78
SPINE = []
for k in range(16):
    t = k / 15
    y = NOSE_Y + 0.14 + t * (TAIL_Y - NOSE_Y - 0.14)
    h = 0.13 + 0.3 * math.sin(math.pi * min(1, (t + 0.08) / 0.95)) ** 0.9 * (1 - 0.45 * t)
    w = h * (0.78 - 0.18 * t)  # чуть сплюснута с боков, но круглая и мягкая
    zc = -0.03 * math.sin(math.pi * t)  # брюшко ниже спинки
    SPINE.append((Vector((0, y, zc)), w, h))
    ellipsoid("_part", (0, y, zc), (w, 0.2, h), seg=28, rings=14)

# Хвост-«ласточка»: две лопасти, мягкие и широкие.
for sz in (1, -1):
    chain = []
    for k in range(9):
        t = k / 8
        at = Vector((0, TAIL_Y - 0.04 + 0.42 * t, sz * (0.02 + 0.3 * t**0.9)))
        r = 0.07 + 0.09 * math.sin(math.pi * min(1, t * 1.05)) ** 0.8
        chain.append((at, r))
    fin(chain, 0.035, 0)

# Спинной плавник — парусок; грудные — маленькие «ручки» по бокам.
# Парусок поднимается к хвосту и всей длиной сидит на спине (без просвета).
fin([(Vector((0, -0.24 + 0.4 * t, 0.3 + 0.1 * t)), 0.11 - 0.03 * t) for t in [k / 7 for k in range(8)]], 0.03, 0)
for s in (-1, 1):
    fin([(Vector((s * (0.2 + 0.14 * t), -0.5 + 0.16 * t, -0.12 - 0.08 * t)), 0.06 + 0.04 * math.sin(math.pi * t))
         for t in [k / 5 for k in range(6)]], 0.03, 2)

body = join([o for o in scene.objects if o.name.startswith("_part")], "Body")
for kind, opts in (
    ("REMESH", {"mode": "VOXEL", "voxel_size": 0.022, "use_smooth_shade": True}),
    ("SMOOTH", {"factor": 0.5, "iterations": 6}),
):
    mod = body.modifiers.new(kind, kind)
    for key, value in opts.items():
        setattr(mod, key, value)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_apply(modifier=mod.name)
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
mod = body.modifiers.new("DECIMATE", "DECIMATE")
mod.ratio = min(1, TARGET_TRIS / tris)
bpy.ops.object.modifier_apply(modifier=mod.name)
body.data.polygons.foreach_set("use_smooth", [True] * len(body.data.polygons))
skin = bvh(body)

# --- Глаза: большие, по бокам головы, чуть вперёд --------------------------------
EYES = {}
eyes, shines = [], []
for s in (-1, 1):
    look = Vector((s * 0.78, -0.62, 0.08)).normalized()
    start = Vector((0, -0.66, 0.1)) + look * 1.5
    hit = skin.ray_cast(start, -look)[0]
    rot = basis(look, Z)
    EYES[s] = hit
    eyes.append(ellipsoid("_eye", hit + look * 0.01, (0.13, 0.15, 0.06), "Eye", rot, 20, 10))
    for dx, dy, r in ((0.045, 0.06, 0.042), (-0.04, -0.055, 0.02)):
        depth = 0.06 * math.sqrt(max(0, 1 - (dx / 0.13) ** 2 - (dy / 0.15) ** 2))
        shines.append(ellipsoid("_shine", hit + look * 0.01 + rot @ Vector((dx, dy, depth)), (r, r, 0.012), "Shine", rot, 10, 4))
join(eyes, "EyeBalls")
join(shines, "EyeShine")

# --- Улыбка: вышитая линия на кончике мордочки ------------------------------------
cu = bpy.data.curves.new("_mouth", "CURVE")
cu.dimensions = "3D"
cu.bevel_depth = 0.016
cu.bevel_resolution = 1
cu.use_fill_caps = True
sp = cu.splines.new("POLY")
arc = [(0.11 * math.cos(a), -0.1 - 0.045 * math.sin(a)) for a in [math.pi * (0.15 + 0.7 * i / 10) for i in range(11)]]
sp.points.add(len(arc) - 1)
for i, (x, z) in enumerate(arc):
    sp.points[i].co = (*(project(skin, Vector((x, -1, z)), FRONT) + FRONT * 0.006), 1)
mouth_obj = bpy.data.objects.new("_mouth", cu)
scene.collection.objects.link(mouth_obj)
me = bpy.data.meshes.new_from_object(mouth_obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
bpy.data.objects.remove(mouth_obj)
me.materials.clear()
me.materials.append(MATS["Mouth"])
mouth = bpy.data.objects.new("Mouth", me)
scene.collection.objects.link(mouth)

# --- Скелет: тело и хвост ---------------------------------------------------------
BONES = {
    "Root": (None, (0, 0, -0.3), (0, 0, 0)),
    "Body": ("Root", (0, -0.7, 0), (0, 0.15, 0)),
    "Tail": ("Body", (0, 0.15, 0), (0, 1.2, 0)),
}


def fish_weights(co):
    k = smooth(-0.05, 0.55, co.y)
    return {"Body": 1 - k, "Tail": k} if k > 0.02 else {"Body": 1.0}


def bind(o, weights):
    for v in o.data.vertices:
        for bone, w in weights(v.co).items():
            group = o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)
            group.add([v.index], w, "REPLACE")


bind(body, fish_weights)
for name in ("EyeBalls", "EyeShine", "Mouth"):
    bind(bpy.data.objects[name], lambda _: {"Body": 1.0})

parts = [o for o in scene.objects if o.type == "MESH"]
rig = bpy.data.objects.new("SardineRig", bpy.data.armatures.new("SardineRig"))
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

# --- Раскраска -------------------------------------------------------------------
TAIL_ROOT = TAIL_Y - 0.06


def fish_paint(names, part, p, n, dark, edge, info, colors):
    count = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    which = {name: part == i for i, name in enumerate(names)}
    body_mask = which["Body"]
    eyes = which["EyeBalls"]
    color = np.tile(rgb(colors["Main"]), (count, 1))
    height = np.zeros(count, np.float32)
    rough = np.full(count, 0.45, np.float32)  # чешуя чуть блестит

    # Спинка → бок → брюшко: мягкие границы, слегка неровные.
    wobble = noise(p * 4, 1) * 0.03
    zc = -0.03 * np.sin(np.pi * np.clip((y - NOSE_Y) / (TAIL_Y - NOSE_Y), 0, 1))
    rel = z - zc + wobble
    color = mix(color, rgb(colors["Back"]), step(0.06, 0.24, rel))
    color = mix(color, rgb(colors["Light"]), step(-0.02, -0.16, rel))
    # Серебристый отблеск посередине бока.
    color = mix(color, rgb("#BFE0FF"), np.exp(-((rel - 0.0) / 0.05) ** 2) * 0.35)

    # Плавники: хвост, спинной и грудные — светлее, с лучами.
    tail = step(TAIL_ROOT, TAIL_ROOT + 0.1, y)
    dorsal = step(0.3, 0.36, z) * step(0.25, 0.15, np.abs(y + 0.02))
    pect = step(0.24, 0.3, np.abs(x)) * step(-0.05, -0.1, z)
    fins = np.clip(tail + dorsal + pect, 0, 1) * body_mask
    angle = np.arctan2(z, y - TAIL_ROOT) * tail + np.arctan2(z - 0.3, y + 0.2) * dorsal * (1 - tail)
    rays = 0.5 + 0.5 * np.cos(angle * 26)
    color = mix(color, rgb(colors["Fin"]), fins * 0.85)
    color = mix(color, rgb("#4F8FE8"), fins * rays * 0.35)
    height += fins * rays * 0.004
    # Кончик хвоста светлый, как будто просвечивает.
    color = mix(color, rgb("#D8EEFF"), tail * step(TAIL_ROOT + 0.25, TAIL_ROOT + 0.42, y) * 0.7)

    # Мягкая чешуя: ряды полукружий на боках.
    u, v = y * 11, (z - zc) * 11
    v = v + (np.floor(u) % 2) * 0.5
    d = np.hypot(u - np.floor(u) - 0.5, v - np.floor(v) - 0.5)
    scale_edge = step(0.36, 0.48, d) * (1 - fins) * body_mask * step(-0.16, 0.0, rel) * step(TAIL_ROOT, NOSE_Y + 0.35, y)
    color = mix(color, rgb(colors["Back"]), scale_edge * 0.18)
    height -= scale_edge * 0.003

    # Ряд тёмных пятнышек вдоль бока — примета сардины.
    for k in range(5):
        cy = -0.42 + k * 0.2
        for s in (-1, 1):
            spot = np.exp(-(((y - cy) / 0.045) ** 2 + ((z - 0.13) / 0.04) ** 2)) * (np.sign(x) == s)
            color = mix(color, rgb("#1F3F86"), spot * body_mask * (1 - fins) * 0.8)

    # Румянец под глазами.
    for s in (-1, 1):
        ex, ey, ez = info["eyes"][s]
        blush = np.exp(-(((y - (ey + 0.12)) / 0.09) ** 2 + ((z - (ez - 0.16)) / 0.06) ** 2)) * (np.sign(x) == s)
        color = mix(color, rgb("#FF8FB2"), blush * body_mask * 0.7)

    # Глаза: глубокий тёмно-синий, снизу тёплый отсвет.
    glow = step(0.2, -0.9, n[:, 2])
    color[eyes] = mix(np.tile(rgb(colors["Eye"]), (eyes.sum(), 1)), rgb("#3B66C8"), glow[eyes] * 0.6)
    rough[eyes] = 0.08
    height[eyes] = 0

    depth = step(0.02, 0.6, dark)[:, None]
    color = color * (1 - depth * np.array([0.3, 0.26, 0.18], np.float32))
    return np.clip(color, 0, 1), height, np.clip(rough, 0.05, 1)


# --- Экспорт: одна часть Sardine с картами ткани -------------------------------------
part_names = sorted(o.name for o in parts)
copies = []
for source in parts:
    o = source.copy()
    o.data = source.data.copy()
    scene.collection.objects.link(o)
    ids = o.data.attributes.new("part", "INT", "FACE").data
    ids.foreach_set("value", [part_names.index(source.name)] * len(o.data.polygons))
    copies.append(o)
fish = join(copies, "Sardine")
total = sum(len(p.vertices) - 2 for p in fish.data.polygons)
print("TOTAL TRIS", total)
assert total < 20000, "предел Roblox"
empty = bpy.data.meshes.new("_none")
info = {
    "eyes": {s: tuple(EYES[s]) for s in (-1, 1)},
    "flat": lambda name: {"EyeShine": "Shine", "Mouth": "Mouth"}.get(name, name),
}
fabric.dress(fish, part_names, empty, info, COLORS, painter=fish_paint, title="Sardine")
for o in parts:
    bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="DESELECT")
for o in (fish, rig):
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "sardine.glb"), use_selection=True, export_animations=False,
    export_image_format="JPEG", export_image_quality=92,
)
if os.environ.get("SKIP_RENDER"):
    print("BUILD OK (без рендеров)")
    raise SystemExit(0)

# --- Рендеры ----------------------------------------------------------------------
world = bpy.data.worlds.new("World")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.86, 0.95, 1, 1)
bg.inputs["Strength"].default_value = 0.8
scene.world = world
for rot, energy in (((0.75, 0.1, -0.5), 2.2), ((0.9, 0, 2.6), 1.2)):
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
target = Vector((0, 0.05, 0))


def aim(yaw, pitch, dist=5.2):
    yv, pv = math.radians(yaw), math.radians(pitch)
    d = Vector((math.sin(yv) * math.cos(pv), -math.cos(yv) * math.cos(pv), math.sin(pv)))
    cam.location = target + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


def bend(deg):
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    if deg:
        rig.pose.bones["Tail"].rotation_mode = "XYZ"
        rig.pose.bones["Tail"].rotation_euler = (0, 0, math.radians(deg))
    bpy.context.view_layer.update()


views = {"side": (90, 6, 0), "three_quarter": (40, 14, 0), "front": (0, 6, 0), "top": (70, 55, 0), "swim": (60, 10, 22)}
wanted = os.environ.get("VIEWS")
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
for view, (yaw, pitch, tail_bend) in views.items():
    if wanted and view not in wanted.split(","):
        continue
    aim(yaw, pitch)
    bend(tail_bend)
    scene.render.filepath = os.path.join(OUT, "renders", view + ".png")
    bpy.ops.render.render(write_still=True)
print("BUILD OK")
