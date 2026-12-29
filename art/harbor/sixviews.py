"""Шесть видов готовой модели из GLB: борта, нос, хвост, верх, низ и общий вид.

/opt/homebrew/bin/blender -b --factory-startup -P art/harbor/sixviews.py -- ИМЯ glb[@x,y,z] glb[@x,y,z] …
Картинки ложатся в art/harbor/renders/six_ИМЯ.jpg и six_ИМЯ_hero.jpg.
"""

import math
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Vector

from harborkit import HERE, TO_BLENDER, rgb

NAMES = [("left", (-1, 0, 0)), ("right", (1, 0, 0)), ("front", (0, 0, -1)), ("back", (0, 0, 1)), ("top", (0, 1, 0)), ("bottom", (0, -1, 0))]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    title, parts = args[0], args[1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for part in parts:
        name, _, at = part.partition("@")
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", name + ".glb"))
        for o in set(bpy.data.objects) - before:
            if at and o.parent is None:
                o.location += TO_BLENDER @ Vector([float(v) for v in at.split(",")])
            for slot in o.material_slots if "banner" in name else ():  # изнанка невидима, как в Roblox
                t = slot.material.node_tree
                end = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL")
                mix, geo, clear = [t.nodes.new(k) for k in ("ShaderNodeMixShader", "ShaderNodeNewGeometry", "ShaderNodeBsdfTransparent")]
                t.links.new(geo.outputs["Backfacing"], mix.inputs[0])
                t.links.new(end.inputs[0].links[0].from_socket, mix.inputs[1])
                t.links.new(clear.outputs[0], mix.inputs[2])
                t.links.new(mix.outputs[0], end.inputs[0])
    bpy.context.view_layer.update()
    pts = np.array([o.matrix_world @ v.co for o in bpy.data.objects if o.type == "MESH" for v in o.data.vertices])
    lo, hi = pts.min(0), pts.max(0)
    mid, size = Vector((lo + hi) / 2), hi - lo

    s = bpy.context.scene
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    bg = s.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value, bg.inputs[1].default_value = rgb(196, 220, 240), 0.62
    for energy, turn in ((2.1, (42, 8, 140)), (0.7, (60, 0, -40)), (0.6, (160, 0, 20))):
        sun = bpy.data.lights.new("s", "SUN")
        sun.energy, sun.angle = energy * float(os.environ.get("LIGHT", "1")), 0.05
        o = bpy.data.objects.new("s", sun)
        o.rotation_euler = [math.radians(v) for v in turn]
        s.collection.objects.link(o)
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", int(os.environ.get("SAMPLES", "40")), True
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.file_format = "PNG"
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(cam)
    s.camera = cam
    cam.data.clip_end = 5000
    out = tempfile.mkdtemp()

    def shoot(name, way, wide, tall, scale=None):
        d = (TO_BLENDER @ Vector(way)).normalized()
        cam.location = mid + d * float(np.linalg.norm(size)) * (3 if scale else 1.55)
        up = "Y"
        cam.rotation_euler = (-d).to_track_quat("-Z", up).to_euler()
        if scale:
            cam.data.type, cam.data.ortho_scale = "ORTHO", scale
        else:
            cam.data.type, cam.data.lens = "PERSP", 50
        s.render.resolution_x, s.render.resolution_y = wide, tall
        s.render.filepath = f"{out}/{name}.png"
        bpy.ops.render.render(write_still=True)

    W, H = 960, 600
    if os.environ.get("WIDE"):  # длинная вещь: борта во всю ширину, остальное снизу
        for name, way in NAMES[:2]:
            shoot(name, way, 1920, 470, size[1] * 1.03)
        for name, way in NAMES[2:]:
            shoot(name, way, 480, 600, max(size[0], (size[2] if way[1] == 0 else size[1])) * 1.06)
    for name, way in NAMES if not os.environ.get("WIDE") else ():
        across = {"left": size[1], "right": size[1], "front": size[0], "back": size[0], "top": size[0], "bottom": size[0]}[name]
        tall = size[2] if name not in ("top", "bottom") else size[1]
        shoot(name, way, W, H, max(across, tall * W / H) * 1.08)
    hero = tuple(float(v) for v in os.environ.get("HERO", "1,0.22,-0.9").split(","))
    shoot("hero", hero, 1920, 1080)
    order = ["left", "right", "front", "back", "top", "bottom"]
    grid = [f"-i {out}/{n}.png" for n in order]
    lay = "|".join(f"{(i % 2) * W}_{(i // 2) * H}" for i in range(6))
    if os.environ.get("WIDE"):
        lay = "0_0|0_470|0_940|480_940|960_940|1440_940"
    target = os.path.join(HERE, "renders", f"six_{title}")
    subprocess.run(f"ffmpeg -v error -y {' '.join(grid)} -filter_complex 'xstack=inputs=6:layout={lay}' -q:v 3 -update 1 '{target}.jpg'", shell=True, check=True)
    subprocess.run(f"ffmpeg -v error -y -i {out}/hero.png -q:v 3 -update 1 '{target}_hero.jpg'", shell=True, check=True)
    print("СНЯТО", target)


main()
