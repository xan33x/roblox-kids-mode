"""Сборная сцена из моделей на координатах игры (World.luau): проверка раскладки и вид для показа.

Запуск: python art/harbor/preview.py [pier|aquarium|waterfront|beach]  ->  renders/preview_<вид>.jpg
"""

import math
import os
import sys

import bpy
from harborkit import HERE, TO_BLENDER, Matrix, Vector, camera, rgb, studio

M4 = TO_BLENDER.to_4x4()
CACHE = {}


def place(name, at, yaw=0.0, scale=1.0, frame=None):
    if name not in CACHE:
        bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", name + ".glb"))
        o = bpy.context.selected_objects[0]
        o.data.transform(o.matrix_world)
        CACHE[name] = o.data
        bpy.data.objects.remove(o)
    o = bpy.data.objects.new(name, CACHE[name])
    bpy.context.scene.collection.objects.link(o)
    rob = (frame or Matrix.Identity(4)) @ Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Scale(scale, 4)
    o.matrix_world = M4 @ rob @ M4.inverted()
    return o


def simple(name, color, rough=0.5, metal=0.0, alpha=1.0, emit=0.0, transmission=0.0, bump=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]
    for k, v in {"Base Color": rgb(*color), "Roughness": rough, "Metallic": metal, "Alpha": alpha,
                 "Transmission Weight": transmission, "Emission Color": rgb(*color), "Emission Strength": emit}.items():
        b.inputs[k].default_value = v
    if bump:
        n, bp = t.nodes.new("ShaderNodeTexNoise"), t.nodes.new("ShaderNodeBump")
        g = t.nodes.new("ShaderNodeNewGeometry")
        t.links.new(g.outputs["Position"], n.inputs["Vector"])
        n.inputs["Scale"].default_value = 0.28
        n.inputs["Detail"].default_value = 5
        bp.inputs["Distance"].default_value = bump
        t.links.new(n.outputs[0], bp.inputs["Height"])
        t.links.new(bp.outputs[0], b.inputs["Normal"])
    return m


def block(center, size, mat, frame=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.matrix_world = M4 @ (frame or Matrix.Identity(4)) @ Matrix.Translation(center) @ Matrix.Diagonal((*size, 1)) @ M4.inverted()
    o.data.materials.append(mat)
    return o


def ball(center, d, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=d / 2, location=TO_BLENDER @ Vector(center))
    bpy.context.object.data.materials.append(mat)


def ground():
    block((0, -0.4, 500), (3000, 0.4, 1000), simple("Water", (22, 128, 158), 0.06, bump=0.5))
    sand = simple("SandLand", (226, 204, 156), 0.95, bump=0.15)
    block((0, -4, -410), (3000, 11, 796), sand)
    slope = Matrix.Translation((0, 1.5, -12)) @ Matrix.Rotation(math.atan2(6.5, 46), 4, "X")  # пляж под воду
    block((0, -2, 40), (3000, 4, 80), sand, slope)


def pier():
    top, bar_z = 2.5, 20
    q = math.pi / 2
    for k in range(2):
        place("pier_deck", (0, top, -1 + 10 * k), math.pi * k)
        for s in (-1, 1):
            place("pier_rail", (s * 5.65, top, -1 + 10 * k))
    for k in range(4, 16):
        place("pier_deck", (-95 + 10 * k, top, bar_z), q + math.pi * (k % 2))
    lamp = simple("Bulb", (255, 226, 160), emit=6)
    for i in range(13):
        x = -97 + 15 * i
        for dz in (-6.45, 6.45):
            if -62 < x < 62 and not (dz < 0 and abs(x) < 7):
                place("pier_pile", (x, 0, bar_z + dz), i * 1.9 + dz)
    for x in (-57, -22, 13, 48):
        place("pier_lamp", (x, top, bar_z - 5.2))
        ball((x, top + 7.3, bar_z - 5.2), 1.4, lamp)
    for x in (-25, 25):
        place("bollard", (x, top, bar_z + 4.6), q)
    for i, (x, z) in enumerate(((-26, 60), (26, 100), (-26, 130))):
        place("buoy", (x, 0, z), i * 1.3)
        ball((x, 5.2, z), 1.2, lamp)
    for i, x in enumerate((-55, 55, -78)):
        place("palm", (x, 1.5, -9), 0 if x < 0 else math.pi)
    for k in range(5):
        place("fence", (-46 + 8 * k, 1.5, -14), math.pi)
    ground()
    camera((-34, 13, -24), (6, 3.5, 26), 26)


def aquarium():
    f = Matrix.Translation((0, 1.5, -60)) @ Matrix.Rotation(math.pi, 4, "Y")  # входом (-Z) к пирсу (+z)
    q = math.pi / 2
    place("aquarium_base", (0, 0, 0), frame=f)
    for sx in (-15, 15):
        for sz in (-15, 15):
            place("aquarium_column", (sx, 1, sz), frame=f)
    for y in (2, 45.5):
        for s in (-1, 1):
            place("aquarium_rim", (s * 15, y, 0), q, frame=f)
            if s == 1 or y > 2:
                place("aquarium_rim", (0, y, s * 15), frame=f)
    place("aquarium_door", (0, 1.5, -15), frame=f)
    for name, x, z, yaw, scale in (
        ("rock", -10, 10.5, 0.4, 1), ("rock", 11, 8, 2.2, 0.8), ("rock", 10.5, -10, 4, 0.6),
        ("coral_branch", -6, 11.5, 0, 1.1), ("coral_branch", 12, 2.5, 2, 0.8), ("coral_brain", 6, 11, 1, 1),
        ("coral_brain", -12, -8, 3, 0.8), ("coral_tube", 1, 12, 0.5, 1.1), ("coral_tube", -12, 3, 2.6, 0.9),
        ("kelp", -12.5, 12.5, 0, 1.5), ("kelp", 12.5, 12.5, 1.2, 1.7), ("kelp", -12.5, -3, 2.4, 1.1), ("kelp", 12.5, -5, 3.6, 1.2),
    ):
        place(name, (x, 1.85, z), yaw, scale, f)
    block((0, 1.7, 0), (30, 0.4, 30), simple("Sand", (240, 220, 170), 0.95, bump=0.2), f)
    glass = simple("Glass", (185, 230, 255), 0.02, alpha=0.16)
    for c, s in (((0, 23.5, 15), (30, 44, 0.6)), ((-15, 23.5, 0), (0.6, 44, 30)), ((15, 23.5, 0), (0.6, 44, 30)),
                 ((-9.5, 23.5, -15), (11, 44, 0.6)), ((9.5, 23.5, -15), (11, 44, 0.6)), ((0, 28.5, -15), (8, 34, 0.6))):
        block(c, s, glass, f)
    block((0, 22, 0), (29, 41, 29), simple("Inner", (40, 140, 220), 0.1, alpha=0.1), f)
    neon = simple("Neon", (90, 220, 255), emit=5)
    for x in (-4, 4):
        block((x, 6.5, -15), (0.5, 10, 0.8), neon, f)
    block((0, 11.5, -15), (8.5, 0.5, 0.8), neon, f)
    if os.path.exists(os.path.join(HERE, "..", "fish", "sardine", "sardine.glb")):
        for i in range(7):
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "..", "fish", "sardine", "sardine.glb"))
            new = [o for o in bpy.data.objects if o not in before]
            for o in [o for o in new if o.parent is None]:
                a = i * 0.9
                o.matrix_world = (Matrix.Translation(TO_BLENDER @ Vector((math.cos(a) * 8, 9 + (i * 5) % 17, -60 + math.sin(a) * 8)))
                                  @ Matrix.Rotation(a, 4, "Z") @ Matrix.Scale(1.8, 4) @ o.matrix_world)
    for x, yaw in ((-31, 0), (34, 2.5)):
        place("palm", (x, 1.5, -58), yaw)
    for k in range(10):
        place("fence", (-40 + 8 * k, 1.5, -90), math.pi)
    ground()
    camera((-27, 11, 2), (0, 19, -60), 30)


def words(text, center, height, colors):
    """Надпись лицом в −Z: в игре её рисует SurfaceGui, здесь — для вида."""
    font = [bpy.data.materials.get("T%d" % i) or simple("T%d" % i, c, 0.6) for i, c in enumerate(colors)]
    cu = bpy.data.curves.new("text", "FONT")
    cu.body, cu.align_x, cu.align_y, cu.size = text, "CENTER", "CENTER", height
    cu.extrude, cu.offset = 0.01, 0.035
    n = 0
    for i, ch in enumerate(text):
        cu.body_format[i].material_index = n % len(colors)
        n += ch != " "
    o = bpy.data.objects.new("text", cu)
    for m in font:
        cu.materials.append(m)
    bpy.context.scene.collection.objects.link(o)
    o.matrix_world = M4 @ Matrix.Translation(center) @ Matrix.Rotation(math.pi, 4, "Y")


def waterfront():
    rainbow = [(230, 60, 60), (255, 150, 30), (240, 200, 30), (60, 180, 90), (40, 140, 230), (150, 80, 210)]
    place("pier_arch", (0, 1.5, -7))
    words("MONSTER PIER", (0, 14.2, -7.22), 2.1, rainbow)
    place("rod_barrel", (-10, 1.5, -14))
    place("kiosk", (17, 1.5, -15))
    words("TACKLE SHOP", (17, 11.7, -17.75), 1.45, rainbow[:1])
    place("merchant", (16.5, 2, -14.4))
    warm = simple("Bulb", (255, 226, 160), emit=6)
    for x, y, z in ((-4.2, 10.7, -7), (4.2, 10.7, -7), (13.3, 8.15, -19.3), (20.7, 8.15, -19.3)):
        ball((x, y, z), 0.36, warm)
    light = bpy.data.lights.new("Inside", "POINT")
    light.energy, light.color, light.shadow_soft_size = 700, (1, 0.8, 0.5), 0.5
    lo = bpy.data.objects.new("Inside", light)
    lo.location = TO_BLENDER @ Vector((17, 8.6, -17.2))
    bpy.context.scene.collection.objects.link(lo)
    for k in range(2):
        place("pier_deck", (0, 2.5, -1 + 10 * k), math.pi * k)
        for s in (-1, 1):
            place("pier_rail", (s * 5.65, 2.5, -1 + 10 * k))
    for k in range(-3, 6):
        place("pier_deck", (-5 + 10 * k, 2.5, 20), math.pi / 2)
        place("pier_pile", (-3 + 10 * k, 0, 26.45), k)
    for x in (-22, 13):
        place("pier_lamp", (x, 2.5, 14.8))
        ball((x, 9.8, 14.8), 1.4, warm)
    place("palm", (-23, 1.2, -9))
    place("palm", (33, 1.2, -8), math.pi)
    place("buoy", (-14, 0, 60))
    for x, y, z, yaw, flap in ((-12, 21, 0, 1.0, 0.5), (4, 25, 20, 1.9, -0.15), (13, 22, 8, 0.6, 0.35)):
        f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Rotation(0.25, 4, "Z") @ Matrix.Scale(1.5, 4)
        place("gull_body", (0, 0, 0), frame=f)
        place("gull_wing", (0, 0, 0), frame=f @ Matrix.Translation((0.2, 0.12, -0.15)) @ Matrix.Rotation(flap, 4, "Z"))
        place("gull_wing", (0, 0, 0), frame=f @ Matrix.Translation((-0.2, 0.12, -0.15)) @ Matrix.Rotation(math.pi - flap, 4, "Z"))
    ground()
    camera((3, 8, -46), (6, 9.5, 0), 30)


def beach():
    place("spawn_plaza", (0, 1.5, -24))
    place("sand_castle", (-13, 1.5, -20), 0.5)
    place("sand_bucket", (-8.4, 1.5, -25.5), 0.4)
    place("beach_crab", (-7.4, 1.5, -21), 0.5)
    place("beach_crab", (-19, 1.3, -11), 2.4)
    place("starfish", (-10.5, 1.5, -27.6), 1)
    place("starfish", (9, 1.5, -26), 0.3)
    place("rock", (-24, 1.4, -15), 1, 0.4)
    place("parasol", (13, 1.5, -20))
    for s in (-1, 1):
        place("lounger", (13 + s * 2.4, 1.5, -20), math.pi + s * 0.12)
    for name, x, z, yaw, y in (("flamingo", -12, 9, 2.6, 0), ("dog_kayak", 5, 13, 2.1, 0), ("donut_ring", -3, 5, 0, 0),
                               ("swim_ring", 14, 8, 0, 0), ("beach_ball", -20, 6, 0, 0), ("donut_ring", 24, 22, 0, 0), ("buoy", 2, 45, 0, 0)):
        place(name, (x, y, z), yaw)
    place("palm", (-27, 1.2, -11))
    place("palm", (27, 1.2, -12), math.pi)
    ground()
    camera((-6, 10.5, -46), (0, 2.2, -8), 28)


VIEWS = ["pier", "aquarium", "waterfront", "beach"]
if __name__ == "__main__":
    for view in [a for a in sys.argv[1:] if a in VIEWS] or VIEWS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        CACHE.clear()
        studio(int(os.environ.get("SAMPLES", "64")))
        globals()[view]()
        scene = bpy.context.scene
        scene.objects["Sun"].rotation_euler = (math.radians(52), 0, math.radians(200 if view in ("waterfront", "beach") else -35))
        scene.render.resolution_x, scene.render.resolution_y = 1600, 900
        scene.render.filepath = os.path.join(HERE, "renders", f"preview_{view}.jpg")
        bpy.ops.render.render(write_still=True)
