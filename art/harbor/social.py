"""Доска заказов торговца, стойка с сердцем для лайков и корона лучшего аквариума.
Ноль каждой модели — середина низа. Цвета и материалы задаёт игра (Waterfront, World, LikesFx).

blender --background --factory-startup --python-exit-code 1 --python art/harbor/social.py -- [кадр.png]
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from toykit import box, gem, heart, lathe, mesh_of, part, scene, sphere, torus  # noqa: E402

models = {}

# Доска заказов: столбы с канатом, дощатый щит, двускатная крыша, три листа на кнопках.
planks = [box((6.5, 0.82, 0.3), (0, 2.05 + 0.86 * i, 0.02 * (i % 2)), 0.25 * (-1) ** i) for i in range(5)]
wood = [box((0.62, 7.4, 0.62), (s * 3.55, 3.7, 0.1), 0, 0.12) for s in (-1, 1)]
wood += [box((7.7, 0.36, 0.5), (0, y, 0.05), 0, 0.08) for y in (1.46, 6.1)]
wood += [box((0.16, 0.7, 0.16), (s * 1.5, 7.95, 0.02), 0, 0.03) for s in (-1, 1)]  # подвесы таблички
wood.append(box((4.3, 1.24, 0.24), (0, 7.12, 0.02), 0, 0.1))
wood += [lathe([(0.62, 0), (0.62, 0.35), (0.5, 0.5)], 16, (s * 3.55, 0, 0.1)) for s in (-1, 1)]
roof = []
for s in (-1, 1):
    for i in range(3):
        for k in range(5):  # черепица рядами, верхний ряд лежит на нижнем
            x = s * (0.72 + i * 1.42)
            roof.append(box((1.62, 0.2, 0.52), (x, 8.62 - i * 0.56 + 0.05 * (k % 2), -0.98 + k * 0.52), -s * 21.5, 0.06))
roof.append(box((0.5, 0.42, 2.9), (0, 8.98, 0.06), 45, 0.08))
rope = [torus(0.43, 0.09, (s * 3.55, y, 0.1), 20, 6) for s in (-1, 1) for y in (5.0, 5.17, 5.34, 1.0, 1.17)]
board = {"Planks": part("Planks", planks), "Wood": part("Wood", wood), "Roof": part("Roof", roof), "Rope": part("Rope", rope, 60)}
pins = []
for i, x in enumerate((-2.12, 0, 2.12)):
    board[f"Paper{i + 1}"] = part(f"Paper{i + 1}", [box((1.92, 3.1, 0.07), (x, 3.78, -0.24), 0, 0.02)])
    pins += [sphere(0.15, (x, 5.18, -0.33)), lathe([(0.05, 0), (0.05, 0.1)], 8, (x, 5.12, -0.3))]
board["Sign"] = part("Sign", [box((4.0, 0.96, 0.1), (0, 7.12, -0.12), 0, 0.03)])
board["Pins"] = part("Pins", pins, 60)
models["order_board"] = board

# Стойка для лайков: камень, точёный столб с канатом, табличка и сердце.
stand = {
    "Stone": part("Stone", [lathe([(1.5, 0), (1.55, 0.12), (1.5, 0.34), (1.36, 0.42)], 32), lathe([(1.16, 0.4), (1.2, 0.5), (1.14, 0.72), (0.98, 0.8)], 32)]),
    "Post": part("Post", [lathe([(0.7, 0.78), (0.74, 0.92), (0.5, 1.1), (0.4, 1.5), (0.36, 2.4), (0.42, 3.2), (0.62, 3.45), (0.95, 3.62), (1.0, 3.76), (0.9, 3.86)], 24)]),
    "Rope": part("Rope", [torus(0.45, 0.09, (0, y, 0), 22, 6) for y in (1.3, 1.47, 1.64)] + [torus(0.46, 0.08, (0, 3.12, 0), 22, 6)], 60),
    "Frame": part("Frame", [box((3.0, 1.7, 0.3), (0, 2.42, -0.62), 0, 0.12)]),
    "Plate": part("Plate", [box((2.7, 1.4, 0.12), (0, 2.42, -0.76), 0, 0.03)]),
    "Heart": part("Heart", [heart(1.15, 0.62, (0, 5.05, 0))], 80),
}
models["like_stand"] = stand

# Корона: обруч, пять зубцов с шариками, камни и бархат внутри.
gold, stones, velvet = [], [], []
SIDES, R = 60, 2.0
verts, faces = [], []
for k in range(SIDES):
    a = math.tau * k / SIDES
    wave = abs(((k / SIDES * 5) % 1) - 0.5) * 2  # 1 — зубец, 0 — впадина
    top = 1.0 + 1.25 * wave ** 1.25
    for r, y in ((R, 0.1), (R * (1.02 + 0.09 * wave), top), (R * (0.94 + 0.09 * wave), top), (R * 0.92, 0.1)):
        verts.append((math.sin(a) * r, y, math.cos(a) * r))
for k in range(SIDES):
    j = (k + 1) % SIDES
    for i in range(4):
        faces.append((k * 4 + i, k * 4 + (i + 1) % 4, j * 4 + (i + 1) % 4, j * 4 + i))
gold.append(mesh_of(verts, faces))
gold += [torus(R * 0.98, 0.17, (0, 0.17, 0), 48, 10), torus(R * 1.0, 0.1, (0, 0.78, 0), 48, 8)]
for k in range(5):
    a = math.tau * k / 5
    gold.append(sphere(0.27, (math.sin(a) * R * 1.09, 2.42, math.cos(a) * R * 1.09)))
    b = a + math.pi / 5
    for q, r, name in ((a, 0.26, "A"), (b, 0.17, "B")):
        out = (math.sin(q), 0, math.cos(q))
        stones.append((name, gem(r, (out[0] * R * 1.02, 0.47, out[2] * R * 1.02), out)))
velvet.append(lathe([(1.82, 0.2), (1.84, 0.9), (1.62, 1.45), (1.1, 1.78), (0.4, 1.9), (0.02, 1.92)], 32))
models["crown"] = {
    "Gold": part("Gold", gold, 40),
    "Ruby": part("Ruby", [m for n, m in stones if n == "A"], 10),
    "Sapphire": part("Sapphire", [m for n, m in stones if n == "B"], 10),
    "Velvet": part("Velvet", velvet, 60),
}

listing = os.path.join(HERE, "models", "manifest.json")
data = json.load(open(listing, encoding="utf-8"))
for name, parts in models.items():
    for obj in scene.objects:
        obj.select_set(obj in parts.values())
    for key, obj in parts.items():
        obj.name = obj.data.name = key
    path = os.path.join(HERE, "models", f"{name}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True)
    corners = [Vector(c) for o in parts.values() for c in o.bound_box]
    lo = [min(c[i] for c in corners) for i in range(3)]
    hi = [max(c[i] for c in corners) for i in range(3)]
    for key, obj in parts.items():
        obj.name = obj.data.name = f"{name}_{key}"
    # Размер и центр — в осях игры.
    size = [round(hi[0] - lo[0], 3), round(hi[2] - lo[2], 3), round(hi[1] - lo[1], 3)]
    center = [round((hi[0] + lo[0]) / 2, 3), round((hi[2] + lo[2]) / 2, 3), round(-(hi[1] + lo[1]) / 2, 3)]
    tris = sum(len(p.vertices) - 2 for o in parts.values() for p in o.data.polygons)
    data[name] = {**data.get(name, {}), "category": "social", "size": size, "center": center}
    print("MODEL", name, tris, size, center)
with open(listing, "w") as f:  # как в harborkit
    json.dump(dict(sorted(data.items())), f, indent=1)

if sys.argv[-1].endswith(".png"):
    LOOK = {
        "Planks": (196, 142, 88), "Wood": (128, 84, 50), "Roof": (214, 58, 52), "Rope": (226, 200, 150), "Pins": (235, 40, 60), "Sign": (255, 244, 214),
        "Paper1": (255, 244, 214), "Paper2": (255, 244, 214), "Paper3": (255, 244, 214),
        "Stone": (206, 200, 188), "Post": (160, 108, 64), "Frame": (128, 84, 50), "Plate": (255, 244, 214), "Heart": (255, 60, 96),
        "Gold": (255, 196, 40), "Ruby": (240, 30, 70), "Sapphire": (50, 140, 255), "Velvet": (170, 24, 60),
    }
    place = {"order_board": (0, 0), "like_stand": (7.6, 0), "crown": (12.6, 1.5)}
    for name, parts in models.items():
        x, y = place[name]
        for key, obj in parts.items():
            m = bpy.data.materials.new(key)
            m.diffuse_color = (*((v / 255) ** 2.2 for v in LOOK[key]), 1)
            obj.data.materials[0] = m
            scale = 1.25 if name != "order_board" else 1
            obj.matrix_world = Matrix.Translation((x, 0, y)) @ Matrix.Rotation(-0.35, 4, "Z") @ Matrix.Scale(scale, 4)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 21
    # Игра смотрит на переднюю сторону с −Z, это +Y в Blender.
    cam.location = (5, 30, 9)
    cam.rotation_euler = (Vector((5, 0, 4)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.08, 0.3, 0.42)
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.background_type = "STUDIO", "WORLD"
    shading.show_cavity = shading.show_shadows = shading.show_specular_highlight = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.9
    scene.render.resolution_x, scene.render.resolution_y = 1500, 760
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
