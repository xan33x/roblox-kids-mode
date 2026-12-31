"""Стенд LEADERBOARD на песке у пирса: сваи с канатом, экран 13×10, табличка, золотой кубок, фонари.
Ноль — середина низа на земле, лицо к −Z, как у order_board. Цвета и материалы задаёт игра, образец — LOOK.

blender --background --factory-startup --python-exit-code 1 --python art/harbor/leaderboard.py -- [render]
render — ещё и картинки спереди, сбоку, сзади и сводная renders/leaderboard.jpg.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import register  # noqa: E402
from toykit import ball, bevel, box, curve, flat, lathe, mesh_of, part, scene, spot, torus, tube  # noqa: E402

NAME = "leaderboard"
LOOK = {
    "Wood": (128, 84, 50), "Planks": (202, 148, 92), "Gold": (255, 196, 40), "Rope": (226, 200, 150),
    "Iron": (52, 66, 92), "Screen": (16, 34, 78), "Sign": (24, 60, 128), "Lamps": (255, 226, 140),
    "Tentacle": (142, 78, 200), "Cream": (255, 240, 214), "Coral": (255, 104, 84), "Waves": (40, 176, 214),
}  # fmt: skip

# Экран и табличка: ширина, высота, середина по высоте, плоскость лица.
SCREEN = (13.0, 10.0, 7.6, -0.4)
SIGN = (11.0, 1.9, 13.93, -1.2)
PILE = 7.55  # сваи стоят на ±PILE
R = 0.7

SOFT = {"Screen": 10, "Sign": 10, "Rope": 80, "Cream": 80, "Coral": 80, "Lamps": 80}  # угол сглаживания

bag = {key: [] for key in LOOK}


def add(key, *meshes):
    bag[key] += meshes


def bar(size, at, soft=0.06):
    """Брусок с одной фаской: втрое легче box."""
    return bevel(box(size, at, 0, 0), soft, 1)


def star(r, at, turn=0.0, out=-1):
    """Пухлая морская звезда лицом к out по Z."""
    pts, n = [], 10
    for k in range(n):
        a = math.tau * k / n + math.radians(turn)
        q = r if k % 2 == 0 else r * 0.5
        pts.append((math.sin(a) * q, math.cos(a) * q))
    mesh = flat(pts, 0.42, at, (1, 0, 0), (0, 1, 0))
    return bevel(mesh, 0.13, 1)


def scallop(r, at):
    """Ракушка-гребешок веером вверх, лицом к −Z: рёбра — трубки, сходящиеся к замку."""
    x, y, z = at
    ribs = []
    for k in range(7):
        a = math.radians(-66 + 22 * k)
        size = r * (1 - 0.1 * abs(k - 3) / 3)
        tip = (x + math.sin(a) * size, y + math.cos(a) * size, z)
        mid = (x + math.sin(a) * size * 0.55, y + math.cos(a) * size * 0.55, z - 0.16)
        ribs.append(tube(curve([(x, y, z), mid, tip], 2), lambda u: (0.08 + 0.17 * r * math.sin(min(u * 1.75, 2.4)), 0.16), 6))
    ribs.append(box((r * 0.75, 0.24, 0.26), (x, y + 0.02, z - 0.02), 0, 0.08))
    return ribs


# --- Ноги: сваи, лежни на песке, раскосы, канат -----------------------------------------------
for s in (-1, 1):
    x = s * PILE
    add("Wood", lathe([(R + 0.08, -0.6), (R + 0.04, 1.0), (R, 6.0), (R - 0.02, 13.45), (R - 0.12, 13.6)], 16, (x, 0, 0)))
    add("Planks", box((1.15, 0.95, 4.0), (x, -0.125, 0), 0, 0.12))
    for f in (-1, 1):
        a, b = Vector((x, 0.25, f * 1.55)), Vector((x, 2.15, f * 0.45))
        add("Wood", box((0.5, (b - a).length + 0.3, 0.42), (a + b) / 2, -f * 30, 0.08, "x"))
    for y in (0.62, 0.9, 1.18):
        add("Rope", torus(R + 0.08, 0.16, (x, y, 0), 14, 5))
    for y in (12.55, 12.83, 13.11):
        add("Rope", torus(R + 0.04, 0.16, (x, y, 0), 14, 5))
    # Фонарь на свае: золотой воротник, стекло, прутья, крышка с шариком.
    add("Gold", lathe([(0.74, 13.5), (0.86, 13.58), (0.86, 13.82), (0.7, 13.92)], 18, (x, 0, 0)))
    add("Lamps", lathe([(0.42, 13.9), (0.6, 14.1), (0.66, 14.6), (0.58, 15.1), (0.44, 15.3)], 16, (x, 0, 0)))
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        way = [(x + math.cos(a) * q, y, math.sin(a) * q) for q, y in ((0.62, 13.85), (0.74, 14.25), (0.76, 14.75), (0.62, 15.3))]
        add("Iron", tube(way, lambda u: 0.07, 5))
    add("Iron", lathe([(0.86, 15.2), (0.9, 15.32), (0.66, 15.55), (0.34, 15.82), (0.16, 15.92)], 18, (x, 0, 0)))
    add("Gold", ball(0.2, (x, 16.05, 0), 1, 8, 6))

# --- Экран, рама, золотой кант ------------------------------------------------------------------
W, H, MID, FACE = SCREEN
LOW, TOP = MID - H / 2, MID + H / 2
add("Screen", box((W, H, 0.2), (0, MID, FACE + 0.1), 0, 0))
for s in (-1, 1):
    add("Gold", bar((0.2, H + 0.4, 0.42), (s * (W / 2 + 0.1), MID, FACE), 0.05))
    add("Gold", bar((W + 0.04, 0.2, 0.42), (0, MID + s * (H / 2 + 0.1), FACE), 0.05))
    add("Planks", bar((0.62, H + 1.7, 0.9), (s * (W / 2 + 0.49), MID, -0.3), 0.12))
    add("Planks", bar((W + 0.5, 0.74, 0.9), (0, MID + s * (H / 2 + 0.55), -0.3), 0.12))

# Спина: доски, две стойки, верхняя и нижняя перекладины до свай, спасательный круг.
for i in range(6):
    add("Planks", bar((14.2, 1.78, 0.24), (0, 2.2 + 0.9 + i * 1.8, 0.16 + 0.04 * (i % 2)), 0.06))
for s in (-1, 1):
    add("Wood", bar((0.8, 13.0, 0.42), (s * 3.9, 8.35, 0.34), 0.09))
    add("Wood", bar((14.9, 0.6, 0.46), (0, MID + s * 4.1, 0.4), 0.09))
RING = (0, MID, 0.62)
for k in range(8):
    a0, a1 = math.tau * (k - 0.5) / 8, math.tau * (k + 0.5) / 8
    way = [(RING[0] + math.sin(a0 + (a1 - a0) * i / 3) * 1.75, RING[1] + math.cos(a0 + (a1 - a0) * i / 3) * 1.75, RING[2]) for i in range(4)]
    add("Coral" if k % 2 else "Cream", tube(way, lambda u: 0.44, 8))
way = [(math.sin(a) * 2.32, MID + math.cos(a) * 2.32, 0.66) for a in (math.tau * i / 24 for i in range(25))]
add("Rope", tube(way, lambda u: 0.08, 5))
for k in range(4):  # перехваты каната на круге
    a = math.tau * (k + 0.5) / 4
    c = Vector((math.sin(a) * 1.75, MID + math.cos(a) * 1.75, 0.62))
    o = Vector((math.sin(a), math.cos(a), 0))
    add("Rope", tube([c + o * math.cos(q) * 0.5 + Vector((0, 0, math.sin(q) * 0.5)) for q in (math.tau * i / 10 for i in range(11))], lambda u: 0.1, 5))
add("Wood", bar((0.3, 0.3, 0.75), (0, MID + 1.22, 0.55), 0.06))  # колышек, на котором висит круг

# --- Табличка над экраном ----------------------------------------------------------------------
SW, SH, SY, SF = SIGN
add("Sign", box((SW, SH, 0.2), (0, SY, SF + 0.1), 0, 0))
add("Wood", bar((SW + 0.3, SH + 0.3, 0.5), (0, SY, SF + 0.42), 0.08))
for s in (-1, 1):
    add("Gold", bar((0.22, SH + 0.44, 0.44), (s * (SW / 2 + 0.11), SY, SF + 0.12), 0.06))
    add("Gold", bar((SW + 0.04, 0.22, 0.44), (0, SY + s * (SH / 2 + 0.11), SF + 0.12), 0.06))
    add("Gold", ball(0.27, (s * (SW / 2 + 0.11), SY + SH / 2 + 0.11, SF + 0.1), 1, 8, 6), ball(0.27, (s * (SW / 2 + 0.11), SY - SH / 2 - 0.11, SF + 0.1), 1, 8, 6))
SHELF = SY + SH / 2 + 0.36
add("Planks", bar((SW + 0.5, 0.3, 1.5), (0, SHELF - 0.15, -0.42), 0.08))

# --- Кубок: чаша с зубцами короны, ручки, рыбка на боку ---------------------------------------
CZ = -0.42
before = {key: len(meshes) for key, meshes in bag.items()}
add("Wood", lathe([(0.95, 0), (0.95, 0.2), (0.86, 0.28)], 24, (0, SHELF - 0.02, CZ)))
cup = [(0.74, 0.24), (0.76, 0.34), (0.5, 0.46), (0.24, 0.62), (0.22, 0.74), (0.36, 0.84), (0.8, 1.02), (1.1, 1.32), (1.22, 1.75), (1.26, 2.1), (1.36, 2.18), (1.36, 2.32), (1.24, 2.36), (1.1, 2.2), (0.5, 2.0)]
add("Gold", lathe(cup, 20, (0, SHELF, CZ)))
TEETH = 9
verts, faces = [], []
for k in range(TEETH * 2):  # зубчатый обруч короны
    a = math.pi * k / TEETH
    top, lean = (2.98, 0.12) if k % 2 == 0 else (2.42, 0.0)
    for q, y in ((1.33, 2.2), (1.33 + lean, top), (1.21 + lean, top), (1.21, 2.2)):
        verts.append((math.sin(a) * q, SHELF + y, CZ - math.cos(a) * q))
    j = (k + 1) % (TEETH * 2)
    faces += [(k * 4 + i, k * 4 + (i + 1) % 4, j * 4 + (i + 1) % 4, j * 4 + i) for i in range(4)]
    if k % 2 == 0:
        add("Coral", ball(0.17, (math.sin(a) * 1.39, SHELF + 3.06, CZ - math.cos(a) * 1.39), 1, 8, 6))
add("Gold", mesh_of(verts, faces))
for s in (-1, 1):
    way = [(s * 1.18, SHELF + 2.0, CZ), (s * 1.75, SHELF + 2.12, CZ), (s * 1.98, SHELF + 1.66, CZ), (s * 1.6, SHELF + 1.2, CZ), (s * 0.72, SHELF + 1.22, CZ)]
    add("Gold", tube(curve(way, 3), lambda u: 0.14, 6))
FY, FZ = SHELF + 1.66, CZ - 1.2
add("Waves", ball(0.5, (0.12, FY, FZ), 1, 16, 10, (1.0, 0.68, 0.36)))
tail = [(0, 0), (0.42, 0.34), (0.36, 0), (0.42, -0.34)]
add("Waves", bevel(flat([(-0.3 - x, y) for x, y in tail], 0.18, (0, FY, FZ + 0.03), (1, 0, 0), (0, 1, 0)), 0.04, 1))
add("Cream", ball(0.12, (0.36, FY + 0.09, FZ - 0.15), 1, 8, 5))
add("Iron", ball(0.06, (0.38, FY + 0.09, FZ - 0.255), 1, 8, 6))
shrink = Matrix.Translation(spot(0, SHELF, CZ)) @ Matrix.Diagonal((1.0, 1.0, 0.82, 1)) @ Matrix.Translation(-spot(0, SHELF, CZ))
for key, start in before.items():
    for mesh in bag[key][start:]:
        mesh.transform(shrink)

# Волны по бокам кубка: гребни с пеной, к краям мельче.
CREST = [(-1.0, 0), (-0.72, 0.5), (-0.2, 1.0), (0.42, 1.12), (0.9, 0.82), (0.98, 0.42), (0.74, 0.3), (0.62, 0.56), (0.3, 0.62), (0.16, 0.34), (0.4, 0.0)]
for s in (-1, 1):
    for x, k, z in ((2.95, 1.05, 0.0), (4.35, 0.8, -0.14)):
        line = [(v.x, v.y) for v in curve([(px, py, 0) for px, py in CREST], 2)]
        base = (s * x, SHELF - 0.04, CZ + z)
        out = [(s * px * k, py * k) for px, py in line]
        add("Waves", bevel(flat(out, 0.62 * k, base, (1, 0, 0), (0, 1, 0)), 0.09, 1))
        foam = [Vector(base) + Vector((s * px * k, py * k + 0.02, 0)) for px, py in line[2:12]]
        add("Cream", tube(foam, lambda u, k=k: ((0.1 + 0.08 * math.sin(math.pi * u)) * k, 0.36 * k), 5))

# --- Морской декор -----------------------------------------------------------------------------
add("Coral", star(0.78, (6.6, 13.3, -0.96), 14), star(0.78, (-6.6, 13.3, -0.96), -14))
add("Cream", *scallop(0.95, (0, 1.42, -0.9)))
# Канат с поплавками под экраном: от ракушки к сваям.
for s in (-1, 1):
    way = [(s * 0.35, 1.5, -0.66), (s * 2.2, 1.0, -0.62), (s * 4.0, 0.88, -0.58), (s * 5.7, 1.08, -0.5), (s * 7.2, 1.75, -0.4)]
    line = curve(way, 3)
    add("Rope", tube(line, lambda u: 0.1, 5))
    for i, key in ((3, "Coral"), (6, "Cream"), (9, "Waves")):
        add(key, ball(0.34, line[i], 1, 10, 6))

# Щупальце: из песка, вокруг лица сваи, кончик завитком. Экран не задевает.
way = [(8.75, -0.6, 0.35), (8.75, 0.5, -0.1), (8.7, 1.7, -0.75), (8.45, 2.75, -1.2), (7.55, 3.6, -1.28), (7.12, 4.7, -1.18), (7.5, 5.75, -1.1), (8.2, 6.5, -1.02), (8.5, 7.4, -0.95), (8.15, 8.05, -0.95), (7.65, 7.85, -1.0), (7.72, 7.42, -1.04), (8.02, 7.45, -1.06)]
way = [(x - 0.2 if x > 7.4 else x, y, z) for x, y, z in way]
line = curve(way, 3)
thick = lambda u: 0.48 * (1 - u) ** 0.8 + 0.1  # noqa: E731
add("Tentacle", tube(line, thick, 10))
n = len(line) - 1
for i in range(4, n - 5, 2):  # присоски по лицу, в два ряда
    u = i / n
    way1 = (line[i + 1] - line[i - 1]).normalized()
    side = way1.cross(Vector((0, 0, -1))).normalized()
    out = side.cross(way1).normalized()
    if out.z > 0:
        out = -out
    r = thick(u)
    for s in (-1, 1):
        d = (out * 0.86 + side * s * 0.5).normalized()
        add("Cream", ball(r * 0.32, line[i] + d * r * 0.93, 1, 6, 4))

# Якорь висит на другой свае на канатной петле.
AX, AZ = -PILE - 0.1, -1.0
add("Iron", tube([(AX, 3.5, AZ), (AX, 6.5, AZ)], lambda u: 0.2 - 0.04 * u, 10))
add("Iron", bar((1.6, 0.26, 0.26), (AX, 6.0, AZ), 0.08))
add("Iron", ball(0.2, (AX - 0.8, 6.0, AZ), 1, 8, 5), ball(0.2, (AX + 0.8, 6.0, AZ), 1, 8, 5))
way = [(AX + x, y, AZ) for x, y in ((-0.9, 4.4), (-0.7, 3.72), (0, 3.35), (0.7, 3.72), (0.9, 4.4))]
add("Iron", tube(curve(way, 3), lambda u: 0.13 + 0.12 * math.sin(math.pi * u), 10))
for s in (-1, 1):
    add("Iron", bevel(flat([(-0.32, -0.12), (0.32, -0.12), (0, 0.5)], 0.24, (AX + s * 0.82, 4.34, AZ), (1, s * 0.25, 0), (-s * 0.25, 1, 0)), 0.05, 1))
eye = [(AX + math.sin(q) * 0.32, 6.82 + math.cos(q) * 0.32, AZ) for q in (math.tau * i / 12 for i in range(13))]
add("Iron", tube(eye, lambda u: 0.09, 6))
for y in (6.95, 7.2):  # верхняя обвязка проходит сквозь кольцо
    add("Rope", torus(R + 0.1, 0.13, (-PILE, y, -0.06), 14, 5))
for y in (4.9, 5.14):  # нижняя охватывает и сваю, и веретено
    loop = [(-PILE - 0.03 + math.sin(q) * 0.82, y, -0.24 + math.cos(q) * 1.05) for q in (math.tau * i / 14 for i in range(15))]
    add("Rope", tube(loop, lambda u: 0.12, 5))

# --- Сборка и выгрузка -------------------------------------------------------------------------
parts = {key: part(key, meshes, SOFT.get(key, 40)) for key, meshes in bag.items()}
for key, obj in parts.items():
    m = bpy.data.materials.new(key)
    m.diffuse_color = (*((v / 255) ** 2.2 for v in LOOK[key]), 1)
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = m.diffuse_color
    shader.inputs["Roughness"].default_value = 0.3 if key in ("Gold", "Iron", "Tentacle") else 0.65
    obj.data.materials[0] = m
corners = [v.co for o in parts.values() for v in o.data.vertices]
lo = [min(c[i] for c in corners) for i in range(3)]
hi = [max(c[i] for c in corners) for i in range(3)]
size = [round(hi[0] - lo[0], 3), round(hi[2] - lo[2], 3), round(hi[1] - lo[1], 3)]
center = [round((hi[0] + lo[0]) / 2, 3), round((hi[2] + lo[2]) / 2, 3), round(-(hi[1] + lo[1]) / 2, 3)]
tris = 0
for key, obj in parts.items():
    count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    tris += count
    ys = [v.co for v in obj.data.vertices]
    print("PART", key, count, [tuple(round(f(v[i] for v in ys), 3) for f in (min, max)) for i in range(3)])
print("MODEL", NAME, tris, size, center)
assert tris <= 15000, tris
# Перед экраном внутри его прямоугольника не должно быть ничего.
for key, obj in parts.items():
    if key != "Screen":
        bad = [v.co for v in obj.data.vertices if abs(v.co.x) < W / 2 - 0.001 and LOW + 0.001 < v.co.z < TOP - 0.001 and v.co.y > -FACE - 0.001]
        assert not bad, (key, bad[:3])

for obj in scene.objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "models", f"{NAME}.glb"), export_format="GLB", export_yup=True, use_selection=True)
register(NAME, {"category": "social", "size": size, "center": center, "triangles": tris})

if "render" in sys.argv:
    LOOK_AT = Vector((0, 0, 8.6))
    m = bpy.data.materials.new("Sand")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.78, 0.6, 0.36, 1)
    bpy.ops.mesh.primitive_plane_add(size=200)
    bpy.context.object.data.materials.append(m)
    glow = parts["Lamps"].data.materials[0].node_tree.nodes["Principled BSDF"].inputs
    glow["Emission Color"].default_value, glow["Emission Strength"].default_value = (1, 0.7, 0.25, 1), 0.7
    scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"].inputs
    sky["Color"].default_value, sky["Strength"].default_value = (0.42, 0.72, 0.95, 1), 0.75
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.2, 0.1
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 60
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 16
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "JPEG"
    scene.render.resolution_x = scene.render.resolution_y = 1000
    # Лицо смотрит на +Y Blender.
    views = {"": (-13, 34, 11), "_front": (0, 38, 8.6), "_side": (36, 5, 10), "_back": (12, -34, 11)}
    for tag, at in views.items():
        cam.location = at
        cam.rotation_euler = (LOOK_AT - cam.location).to_track_quat("-Z", "Y").to_euler()
        s = 1 if at[1] > 0 else -1
        sun.rotation_euler = Vector((-0.45 * s, -0.7 * s, -0.9)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(HERE, "renders", f"{NAME}{tag}.jpg")
        bpy.ops.render.render(write_still=True)
