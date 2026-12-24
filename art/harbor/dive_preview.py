"""Ущелье погружения глазами камеры: раскладка та же, что в client/DiveScene, вода — дымка по
расстоянию. Запуск: python art/harbor/dive_preview.py pier|reef|… [nest|fly]"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from harborkit import HERE, Matrix, Vector, camera, rgb, studio
from preview import M4

FOG = {"pier": (52, 158, 196), "reef": (20, 128, 142), "mangrove": (26, 84, 58), "ocean": (6, 24, 66), "frozen": (84, 146, 188), "volcanic": (52, 12, 8)}
SUN = {"pier": 2.6, "reef": 2.2, "mangrove": 1.6, "ocean": 0.9, "frozen": 1.6, "volcanic": 1.0}
zone, shot = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()][:2]

names = {}
bpy.ops.wm.read_factory_settings(use_empty=True)


def put(name, at, yaw=0.0, scale=1.0):
    if name not in names:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", f"dive_{name}.glb"))
        found = []
        for o in set(bpy.data.objects) - before:
            if o.type == "MESH":
                o.data.transform(o.matrix_world)
                found.append(o.data)
            bpy.data.objects.remove(o)
        names[name] = found
    for me in names[name]:
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        o.matrix_world = M4 @ Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Scale(scale, 4) @ M4.inverted()


BAND = 34
for i in range(-3, 4):
    y = i * BAND
    a, b = ("a", "b") if i % 2 else ("b", "a")
    for s in (-1, 1):
        v = a if s < 0 else b
        put(f"cliff_{zone}_{v}", (s * 41, y, 6), -s * 1.42)
        put(f"cliff_{zone}_{'b' if v == 'a' else 'a'}", (s * 33, y + 6, -34), -s * 0.95)
        put(f"shelf_{zone}_{v}", (s * 37, y - 6 + s * 8, 2 - s * 4), -s * 1.2, 1.15)
    put(f"cliff_{zone}_{a}", (0, y + 3, -84), 0, 1.5)
    if i % 2 == 0:
        put(f"land_{zone}", (0, y - 10, -74), 0, 1.25)
if shot == "nest":
    put(f"nest_{zone}", (0, -13.5, 0))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=(0, 0, -10.2))
    bpy.context.object.scale = (2.3, 2.3, 3.1)

fog = rgb(*FOG[zone])
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    t = m.node_tree
    out = next((n for n in t.nodes if n.type == "OUTPUT_MATERIAL"), None)
    if not out or not out.inputs[0].links:
        continue
    src = out.inputs[0].links[0].from_socket
    cam, ramp = t.nodes.new("ShaderNodeCameraData"), t.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = 14, 135
    t.links.new(cam.outputs["View Distance"], ramp.inputs["Value"])
    mix, emit = t.nodes.new("ShaderNodeMixShader"), t.nodes.new("ShaderNodeEmission")
    emit.inputs[0].default_value = fog
    t.links.new(ramp.outputs[0], mix.inputs[0])
    t.links.new(src, mix.inputs[1])
    t.links.new(emit.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], out.inputs[0])
studio(int(os.environ.get("SAMPLES", "16")))
scene = bpy.context.scene
bg = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = fog
bg.inputs[1].default_value = 1.0
sun = bpy.data.lights["Sun"]
sun.energy = SUN[zone]
bpy.data.objects["Sun"].rotation_euler = (math.radians(38), math.radians(10), math.radians(20))
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
if shot == "nest":
    camera((6, -1.5, 21), (0, -5.9, 0), 24 / math.tan(math.radians(26)) * 0.75)
else:
    camera((3, 5, 34), (0, 0, 0), 24 / math.tan(math.radians(37)) * 0.75)
scene.render.resolution_x, scene.render.resolution_y = 1120, 630
scene.render.filepath = os.path.join(HERE, "renders", f"preview_dive_{zone}_{shot}.jpg")
bpy.ops.render.render(write_still=True)
print("ГОТОВО", scene.render.filepath)
