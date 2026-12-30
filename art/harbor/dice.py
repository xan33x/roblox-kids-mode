"""Кубики удачи: серый, золотой, радужный и королевский. Сторона 2 студа, числа выпуклые. Собирает client/Dice.

blender --background --factory-startup --python-exit-code 1 --python art/harbor/dice.py -- [кадр.png | icons]

Числа и порядок граней — как Config.Dice.Kinds: +X, +Y, +Z, −Z, −Y, −X в осях игры.
Детали (цвет и материал задаёт игра):
  Body — кубик; Panel (у радужного Panel1…6, каждая грань своего цвета) — плашка грани;
  Trim — рамки граней; Corner — уголки: заклёпки, рубины или звёзды;
  Edge — тёмная подложка числа; Number — само число.
"""

import glob
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\Versions\*\content\fonts\Montserrat-Black.ttf"))[0]
FACES = {
    "gray": (1, 2, 3, 4, 5, 6),
    "gold": (2, 4, 6, 8, 10, 12),
    "rainbow": (5, 10, 15, 20, 25, 30),
    "royal": (10, 20, 30, 40, 50, 60),
}
DIRS = [(1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, -1), (0, -1, 0), (-1, 0, 0)]


def up_of(d):
    """Верх числа на грани; так же считает client/Dice."""
    return Vector((0, 1, 0)) if d[1] == 0 else Vector((0, 0, -d[1]))


def to_blender(v):
    return Vector((v[0], -v[2], v[1]))


def frame(d):
    """Матрица грани: X вправо, Y вверх, Z наружу."""
    out, up = to_blender(d), to_blender(up_of(d))
    right = up.cross(out)
    return Matrix((right, up, out)).transposed().to_4x4()


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
font = bpy.data.fonts.load(FONT)
material = bpy.data.materials.new("Dice")


def finish(obj, matrix=Matrix()):
    """Модификаторы и кривые — в сетку, поворот — в вершины."""
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    bpy.data.objects.remove(obj)
    mesh.transform(matrix)
    mesh.materials.clear()
    mesh.materials.append(material)
    return mesh


def link(data, name="tmp"):
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    return obj


def join(name, meshes, angle=40):
    """Одна деталь из нескольких сеток; острее angle градусов — видимая грань."""
    bm = bmesh.new()
    for mesh in meshes:
        bm.from_mesh(mesh)
    whole = bpy.data.meshes.new(name)
    bm.to_mesh(whole)
    bm.free()
    whole.materials.append(material)
    whole.shade_smooth()
    whole.set_sharp_from_angle(angle=math.radians(angle))
    return link(whole, name)


def box(size, bevel, segments, at=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    obj = bpy.context.object
    obj.data.transform(Matrix.Diagonal((*size, 1)))
    mod = obj.modifiers.new("b", "BEVEL")
    mod.width, mod.segments, mod.limit_method = bevel, segments, "NONE"
    return finish(obj, Matrix.Translation(at))


def ring(half, r, depth, flat, lift):
    """Рамка: скруглённый квадрат с круглым сечением, приплюснутый к грани."""
    curve = bpy.data.curves.new("ring", "CURVE")
    curve.dimensions, curve.bevel_depth, curve.bevel_resolution = "3D", depth, 2
    pts = []
    for q in range(4):
        cx, cy = [(1, 1), (-1, 1), (-1, -1), (1, -1)][q]
        for k in range(5):
            a = math.pi / 2 * (q + k / 4)
            pts.append((cx * (half - r) + math.cos(a) * r, cy * (half - r) + math.sin(a) * r, 0, 1))
    line = curve.splines.new("POLY")
    line.points.add(len(pts) - 1)
    for p, v in zip(line.points, pts):
        p.co = v
    line.use_cyclic_u = True
    return finish(link(curve), Matrix.Translation((0, 0, lift)) @ Matrix.Diagonal((1, 1, flat, 1)))


def plate(half, r, thick, lift, sides=5):
    """Плашка грани: скруглённый квадрат с фаской."""
    curve = bpy.data.curves.new("plate", "CURVE")
    curve.dimensions, curve.fill_mode = "2D", "BOTH"
    curve.extrude, curve.bevel_depth, curve.bevel_resolution = thick, 0.03, 1
    line = curve.splines.new("POLY")
    pts = []
    for q in range(4):
        cx, cy = [(1, 1), (-1, 1), (-1, -1), (1, -1)][q]
        for k in range(sides):
            a = math.pi / 2 * (q + k / max(1, sides - 1))
            pts.append((cx * (half - r) + math.cos(a) * r, cy * (half - r) + math.sin(a) * r, 0, 1))
    line.points.add(len(pts) - 1)
    for p, v in zip(line.points, pts):
        p.co = v
    line.use_cyclic_u = True
    return finish(link(curve), Matrix.Translation((0, 0, lift)))


def digits(value, grow, thick, bevel, lift):
    """Число по центру грани; grow — насколько жирнее (подложка)."""
    text = bpy.data.curves.new("text", "FONT")
    text.body, text.font, text.align_x, text.align_y = str(value), font, "CENTER", "CENTER"
    text.size, text.resolution_u, text.space_character = 1, 2, 1.02
    text.extrude, text.bevel_depth, text.bevel_resolution = 0.001, 0, 0
    probe = finish(link(text.copy()))
    xs, ys = [v.co.x for v in probe.vertices], [v.co.y for v in probe.vertices]
    k = min(1.16 / (max(xs) - min(xs)), 0.92 / (max(ys) - min(ys)))
    mid = Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0))
    text.extrude, text.offset = thick / k, grow / k
    text.bevel_depth, text.bevel_resolution = bevel / k, 1 if bevel > 0.02 else 0
    return finish(link(text), Matrix.Translation((0, 0, lift)) @ Matrix.Scale(k, 4) @ Matrix.Translation(-mid))


def star(r, thick):
    """Пухлая звезда с гранями."""
    verts = [(0, 0, thick), (0, 0, -thick)]
    for k in range(10):
        a, q = math.pi / 2 + k * math.pi / 5, r if k % 2 == 0 else r * 0.52
        verts.append((math.cos(a) * q, math.sin(a) * q, 0))
    polys = []
    for k in range(10):
        a, b = 2 + k, 2 + (k + 1) % 10
        polys += [(0, a, b), (1, b, a)]
    mesh = bpy.data.meshes.new("star")
    mesh.from_pydata(verts, [], polys)
    return mesh


def corners(make):
    out = []
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                way = Vector((x, y, z)).normalized()
                turn = way.to_track_quat("Z", "Y").to_matrix().to_4x4()
                out.append((Vector((x, y, z)), way, turn, make()))
    return out


def around(make):
    out = []
    for d in DIRS:
        mesh = make()
        mesh.transform(frame(d))
        out.append(mesh)
    return out


def placed(items, spread):
    for corner, way, turn, mesh in items:
        mesh.transform(Matrix.Translation(corner * spread) @ turn)
    return [mesh for *_, mesh in items]


dice = {}
for kind, values in FACES.items():
    parts = {}
    if kind == "gray":  # камень в стальной оправе с заклёпками
        parts["Body"] = join("Body", [box((2, 2, 2), 0.26, 5)])
        parts["Panel"] = join("Panel", around(lambda: plate(0.72, 0.2, 0.02, 1.0)))
        caps = [box((0.56, 0.56, 0.56), 0.16, 3, Vector(c) * 0.77) for c in
                [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]]
        parts["Corner"] = join("Corner", caps)
        parts["Trim"] = join("Trim", around(lambda: ring(0.76, 0.22, 0.05, 0.9, 1.0)))
    elif kind == "gold":  # слиток с толстой рамкой и рубинами
        parts["Body"] = join("Body", [box((2, 2, 2), 0.3, 6)])
        parts["Panel"] = join("Panel", around(lambda: plate(0.7, 0.3, 0.015, 0.995)))
        parts["Trim"] = join("Trim", around(lambda: ring(0.76, 0.32, 0.095, 0.95, 1.0))
                             + around(lambda: ring(0.6, 0.22, 0.025, 1, 1.03)))

        def ruby():
            bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.2, radius2=0.1, depth=0.14)
            return finish(bpy.context.object, Matrix.Translation((0, 0, 0.02)))

        parts["Corner"] = join("Corner", placed(corners(ruby), 0.875), 10)
    elif kind == "royal":  # мраморные плашки в золоте, волна вокруг числа, на углах короны-кристаллы
        parts["Body"] = join("Body", [box((2, 2, 2), 0.34, 6)])
        parts["Panel"] = join("Panel", around(lambda: plate(0.68, 0.34, 0.02, 1.0, 7)))

        def wave():
            curve = bpy.data.curves.new("wave", "CURVE")
            curve.dimensions, curve.bevel_depth, curve.bevel_resolution = "3D", 0.028, 0
            line = curve.splines.new("POLY")
            line.points.add(47)
            for k, p in enumerate(line.points):
                a = k / 48 * math.tau
                q = 0.6 * (abs(math.cos(a)) ** 4 + abs(math.sin(a)) ** 4) ** -0.25 + 0.032 * math.cos(a * 12)
                p.co = (math.cos(a) * q, math.sin(a) * q, 0, 1)
            line.use_cyclic_u = True
            return finish(link(curve), Matrix.Translation((0, 0, 1.03)))

        parts["Trim"] = join("Trim", around(lambda: ring(0.76, 0.36, 0.1, 0.95, 1.0)) + around(wave))

        def crown():
            bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.27, radius2=0.0, depth=0.46)
            top = finish(bpy.context.object, Matrix.Translation((0, 0, 0.1)))
            return top

        parts["Corner"] = join("Corner", placed(corners(crown), 0.84), 10)
    else:  # огранённый кристалл: шесть светящихся граней и звёзды на углах
        parts["Body"] = join("Body", [box((2, 2, 2), 0.36, 1)], 10)
        for i, d in enumerate(DIRS, 1):
            mesh = plate(0.64, 0.2, 0.03, 1.0, 2)
            mesh.transform(frame(d))
            parts[f"Panel{i}"] = join(f"Panel{i}", [mesh], 10)
        parts["Trim"] = join("Trim", around(lambda: ring(0.67, 0.2, 0.055, 0.9, 1.0)))
        parts["Corner"] = join("Corner", placed(corners(lambda: star(0.36, 0.13)), 0.765), 5)
    for name, args in (("Edge", (0.055, 0.03, 0.015, 1.05)), ("Number", (0, 0.05, 0.028, 1.09))):
        meshes = []
        for value, d in zip(values, DIRS):
            mesh = digits(value, *args)
            mesh.transform(frame(d))
            meshes.append(mesh)
        parts[name] = join(name, meshes, 35)
    dice[kind] = parts

listing = os.path.join(HERE, "models", "manifest.json")
data = json.load(open(listing, encoding="utf-8"))
for kind, parts in dice.items():
    for obj in scene.objects:
        obj.select_set(obj in parts.values())
    for name, obj in parts.items():
        obj.name = name
        obj.data.name = name
    path = os.path.join(HERE, "models", f"die_{kind}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True)
    for name, obj in parts.items():
        obj.name = f"{kind}_{name}"  # имена следующего кубика не должны получить .001
        obj.data.name = obj.name
    tris = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in parts.items()}
    size = [round(v, 3) for v in parts["Body"].dimensions]
    print(kind, sum(tris.values()), tris)
    data[f"die_{kind}"] = {**data.get(f"die_{kind}", {}), "category": "dice", "size": size, "center": [0, 0, 0]}
with open(listing, "w") as f:  # как в harborkit
    json.dump(dict(sorted(data.items())), f, indent=1)

if sys.argv[-1].endswith(".png") or sys.argv[-1] == "icons":
    LOOK = {
        "gray": {"Body": (96, 104, 122), "Panel": (150, 160, 178), "Trim": (206, 214, 226), "Corner": (188, 196, 210)},
        "gold": {"Body": (255, 176, 24), "Panel": (214, 120, 10), "Trim": (255, 214, 80), "Corner": (230, 30, 70)},
        "rainbow": {"Body": (70, 50, 140), "Trim": (255, 255, 255), "Corner": (255, 240, 120),
                    **{f"Panel{i + 1}": c for i, c in enumerate([(255, 70, 90), (255, 170, 40), (90, 220, 80), (50, 200, 255), (110, 110, 255), (255, 90, 220)])}},
        "royal": {"Body": (24, 150, 140), "Panel": (250, 246, 232), "Trim": (255, 190, 30), "Corner": (60, 250, 205), "Number": (232, 142, 0)},
    }
    for k, (kind, parts) in enumerate(dice.items()):
        spin = Matrix.Translation((k * 3.3, 0, 0)) @ Matrix.Rotation(0.42, 4, "X") @ Matrix.Rotation(0.6, 4, "Z")
        for name, obj in parts.items():
            c = LOOK[kind].get(name, (27, 35, 72) if name == "Edge" else (255, 255, 255))
            m = bpy.data.materials.new(name)
            m.diffuse_color = (*((v / 255) ** 2.2 for v in c), 1)
            m.metallic, m.roughness = (0.4, 0.35)
            obj.data.materials[0] = m
            obj.matrix_world = spin
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 13.8
    cam.location, cam.rotation_euler = (4.95, -20, 0), (math.pi / 2, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.08, 0.3, 0.42)
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.background_type = "STUDIO", "WORLD"
    shading.show_cavity = shading.show_shadows = shading.show_specular_highlight = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.7
    if sys.argv[-1] == "icons":  # значки для магазина и шкалы: art/ui/dice.png, четыре клетки по 256
        import numpy as np

        sys.path.insert(0, os.path.join(HERE, "..", "ui"))
        from paint import outline, pixels, save

        scene.render.film_transparent = True
        scene.render.resolution_x = scene.render.resolution_y = 768
        cam.data.ortho_scale = 3.65
        scene.view_settings.exposure = 1.1
        cells = []
        for k, parts in enumerate(dice.values()):
            for obj in scene.objects:
                obj.hide_render = obj not in parts.values()
            cam.location.x = k * 3.3
            scene.render.filepath = os.path.join(bpy.app.tempdir, f"die{k}.png")
            bpy.ops.render.render(write_still=True)
            shot = pixels(scene.render.filepath)
            shot[..., :3] = np.clip(shot[..., :3] * 1.62, 0, 1) ** 0.9  # сочнее, чем в студийном свете
            cells.append(outline(shot, 20))
        save(np.concatenate(cells, 1), os.path.join(HERE, "..", "ui", "dice.png"))
        sys.exit()
    scene.render.resolution_x, scene.render.resolution_y = 1500, 520
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
