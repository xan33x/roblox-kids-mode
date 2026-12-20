"""Плюшевые фрукты для трюка Хинкаля-Ниндзя: яблоко, банан, персик, арбуз — по половинке.

  blender --background --python-exit-code 1 --python art/props/fruits/build.py
Целый фрукт — две одинаковые половинки, вторая повёрнута на 180° вокруг вертикали.
Срез смотрит в сторону -X (в игре это +X), вверх — Z.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, "..", "..", "plush", "mishka"))
import fabric  # noqa: E402
from fabric import mix, noise, rgb, step  # noqa: E402

fabric.SIZE, fabric.STRIP = 1024, 64
COLORS = {"Main": "#F4D7A0"}
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
KINDS = ("Apple", "Banana", "Peach", "Melon")
PLACE = {kind: Vector((i * 4, 0, 0)) for i, kind in enumerate(KINDS)}


def make(name, verts, faces, at):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(Vector(v) + at) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


def disc(name, outline, at, dent=0.0):
    """Плоский срез по контуру (y, z) с чуть выпуклой серединой."""
    count, rings = len(outline), 7
    middle = Vector((0, sum(p[0] for p in outline) / count, sum(p[1] for p in outline) / count))
    verts, faces = [middle + Vector((dent, 0, 0))], []
    for k in range(1, rings + 1):
        for y, z in outline:
            q = middle.lerp(Vector((0, y, z)), k / rings)
            q.x = dent * (1 - (k / rings) ** 2)
            verts.append(q)
    for i in range(count):
        j = (i + 1) % count
        faces.append((0, 1 + i, 1 + j))
        for k in range(rings - 1):
            a, b = 1 + k * count, 1 + (k + 1) * count
            faces.append((a + i, b + i, b + j, a + j))
    o = make(name, verts, faces, at)
    if sum(p.normal.x for p in o.data.polygons) > 0:
        o.data.flip_normals()
    return o


def turned(kind, profile, seg=18):
    """Половинка тела вращения: profile(t) -> (радиус, высота), t от низа к верху."""
    rows = 20
    verts, faces = [], []
    for i in range(rows + 1):
        r, z = profile(i / rows)
        for j in range(seg + 1):
            a = math.pi * j / seg - math.pi / 2
            verts.append((r * math.cos(a), r * math.sin(a), z))
    for i in range(rows):
        for j in range(seg):
            u, w = i * (seg + 1), (i + 1) * (seg + 1)
            faces.append((u + j, w + j, w + j + 1, u + j + 1))
    make(kind + "Skin", verts, faces, PLACE[kind])
    half = [profile(i / rows) for i in range(rows + 1)]
    outline = [(r, z) for r, z in half] + [(-r, z) for r, z in reversed(half[1:-1])]
    disc(kind + "Cut", outline, PLACE[kind], -0.02)


def apple(t):
    a = math.pi * t
    r = 0.47 * math.sin(a) ** 0.85 * (1 + 0.1 * t)
    z = -0.42 * math.cos(a) - 0.17 * math.exp(-(((1 - t) / 0.16) ** 2)) + 0.09 * math.exp(-((t / 0.12) ** 2))
    return max(r, 0.0), z


def peach(t):
    a = math.pi * t
    z = -0.4 * math.cos(a) - 0.09 * math.exp(-(((1 - t) / 0.13) ** 2)) - 0.05 * math.exp(-((t / 0.1) ** 2))
    return max(0.44 * math.sin(a) ** 0.9, 0.0), z


turned("Apple", apple)
turned("Peach", peach)
turned("Melon", lambda t: (max(0.0, 0.82 * math.sin(math.pi * t)), -0.92 * math.cos(math.pi * t)), 28)

# Банан: дуга в плоскости XZ, срез посередине.
verts, faces, SEG, ROWS = [], [], 18, 18
for i in range(ROWS + 1):
    t = i / ROWS
    a = 0.95 * t
    at = Vector((0.95 * math.sin(a), 0, 0.95 * (1 - math.cos(a)) - 0.15))
    out = Vector((-math.sin(a), 0, math.cos(a)))
    r = 0.215 * (1 - 0.25 * t * t) * (1 - fabric.step(0.74, 0.93, t) * 0.68)
    if i == ROWS:
        r = 0.002
    for j in range(SEG):
        q = 2 * math.pi * j / SEG
        rr = r * (1 + 0.05 * math.cos(5 * q))
        verts.append(at + out * rr * math.cos(q) + Vector((0, rr * math.sin(q), 0)))
for i in range(ROWS):
    for j in range(SEG):
        n = (j + 1) % SEG
        faces.append((i * SEG + j, i * SEG + n, (i + 1) * SEG + n, (i + 1) * SEG + j))
make("BananaSkin", verts, faces, PLACE["Banana"])
disc("BananaCut", [(v.y, v.z) for v in verts[:SEG]], PLACE["Banana"], -0.02)


def twig(name, at, top, r, squash=1.0):
    """Черенок: половинка, чтобы у целого фрукта он был один."""
    verts, faces = [], []
    for k, (f, w) in enumerate(((0, 1), (0.5, 0.8), (1, 1), (1.02, 0.05))):
        for j in range(7):
            a = math.pi * j / 6 - math.pi / 2
            verts.append((r * w * math.cos(a), r * w * math.sin(a), at + (top - at) * f))
    for k in range(3):
        for j in range(6):
            faces.append((k * 7 + j, k * 7 + j + 1, (k + 1) * 7 + j + 1, (k + 1) * 7 + j))
    make(name, verts, faces, PLACE[name[:-4]])


twig("AppleStem", 0.2, 0.56, 0.035)
twig("PeachStem", 0.27, 0.42, 0.04)
for kind, z, size in (("Apple", 0.44, 0.3), ("Peach", 0.38, 0.28)):  # листик
    verts, faces = [], []
    for i in range(9):
        t = i / 8
        w = 0.1 * math.sin(math.pi * min(1, t * 1.02)) ** 0.8 + 0.002
        for side, lift in ((-1, 0.02), (0, 0), (1, 0.02), (0, -0.025)):
            verts.append((0.03 + size * t, side * w, z + 0.12 * math.sin(t * 2.4) + lift))
    for i in range(8):
        for j in range(4):
            n = (j + 1) % 4
            faces.append((i * 4 + j, i * 4 + n, (i + 1) * 4 + n, (i + 1) * 4 + j))
    make(kind + "Leaf", verts, faces, PLACE[kind])


def paint(names, part, p, n, dark, edge, info, colors):
    count = len(p)
    which = {name: part == i for i, name in enumerate(names)}
    kind = np.clip(np.round(p[:, 0] / 4), 0, 3).astype(int)
    x, y, z = p[:, 0] - kind * 4, p[:, 1], p[:, 2]
    q = np.stack([x, np.abs(y), z], 1)  # половинки сходятся зеркально: узор чётный по y
    strands = noise(p * 48, 1) * 0.6 + noise(p * 96, 2) * 0.4
    height = strands * 0.0028 + noise(p * 12, 3) * 0.0022
    tone = strands * 0.03 + noise(p * 9, 4) * 0.03
    color = np.tile(rgb("#F4D7A0"), (count, 1))
    rough = np.full(count, 0.8, np.float32)

    def fill(name, hex_color):
        color[which[name]] = rgb(hex_color)
        return which[name]

    wave = noise(q * 4, 5)
    on = fill("AppleSkin", "#E4262F")
    color = mix(color, rgb("#FFB43C"), on * step(0.15, 0.75, noise(q * 2.2, 6) * 0.6 + z) * 0.55)
    on = fill("PeachSkin", "#FFA24A")
    color = mix(color, rgb("#F2546A"), on * step(0.05, 0.42, x + z * 0.3 + wave * 0.12) * 0.75)
    on = fill("BananaSkin", "#FFD93B")
    color = mix(color, rgb("#7A5A2B"), on * step(0.7, 0.76, x))
    on = fill("MelonSkin", "#2F9E44")
    stripes = np.cos(np.arctan2(y, np.maximum(x, 1e-4)) * 10 + noise(q * 5, 7) * 1.3)
    color = mix(color, rgb("#12602B"), on * step(0.0, 0.5, stripes))
    for name in ("AppleStem", "PeachStem"):
        fill(name, "#7B4A2A")
    for name in ("AppleLeaf", "PeachLeaf"):
        fill(name, "#4DB847")

    # Срезы.
    on = fill("AppleCut", "#FFF1C9")
    r = np.hypot(y / 0.5, z / 0.44)
    color = mix(color, rgb("#E4262F"), on * step(0.9, 0.95, r) * 0.9)
    core = np.hypot(y / 0.13, z / 0.2)
    color = mix(color, rgb("#EBCF8E"), on * step(1.1, 0.8, core))
    seed = np.hypot((np.abs(y) - 0.055) / 0.026, z / 0.055)
    color = mix(color, rgb("#5B2E17"), on * step(1.1, 0.85, seed))
    on = fill("PeachCut", "#FFC063")
    r = np.hypot(y / 0.44, z / 0.42)
    color = mix(color, rgb("#F2644F"), on * np.maximum(step(0.9, 0.97, r), step(0.55, 0.38, r) * 0.8))
    stone = np.hypot(y / 0.13, z / 0.17)
    color = mix(color, rgb("#8A4B2C"), on * step(1.06, 0.94, stone))
    height += on * step(1, 0.6, stone) * (0.01 + wave * 0.01)
    on = fill("BananaCut", "#FFF3C4")
    r = np.hypot(y, z + 0.15) / 0.215
    color = mix(color, rgb("#FFD93B"), on * step(0.86, 0.92, r))
    color = mix(color, rgb("#D9B36A"), on * step(0.3, 0.2, r) * 0.7)
    on = fill("MelonCut", "#FF4056")
    r = np.hypot(y / 0.82, z / 0.92)
    color = mix(color, rgb("#FFE9D6"), on * step(0.85, 0.89, r))
    color = mix(color, rgb("#2F9E44"), on * step(0.93, 0.96, r))
    angle = np.arctan2(z / 0.92, y / 0.82)
    for ring, pips, shift in ((0.36, 7, 0.0), (0.62, 12, 0.2)):
        turn = ((angle / (2 * math.pi) * pips + shift) % 1 - 0.5) / pips * 2 * math.pi * ring
        pip = np.hypot(turn / 0.032, (r - ring) / 0.055)
        color = mix(color, rgb("#2A1418"), on * step(1.1, 0.85, pip))
        height += on * step(1.1, 0.5, pip) * 0.008
    return np.clip(color * (1 + tone)[:, None], 0, 1), height, rough


parts = sorted((o for o in scene.objects if o.type == "MESH"), key=lambda o: o.name)
names = [o.name for o in parts]
for index, o in enumerate(parts):
    o.data.attributes.new("part", "INT", "FACE").data.foreach_set("value", [index] * len(o.data.polygons))
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
whole = parts[0]
fabric.dress(whole, names, bpy.data.meshes.new("Empty"), {"eyes": {}, "flat": lambda _: "Main"}, COLORS, paint, "Fruit")

halves = []
for index, kind in enumerate(KINDS):  # снова по отдельности, но на одной текстуре
    o = whole.copy()
    o.data = whole.data.copy()
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    other = [v for v in bm.verts if round(v.co.x / 4) != index]
    bmesh.ops.delete(bm, geom=other, context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.name = o.data.name = kind
    halves.append(o)
    box = [[f(v.co[i] for v in o.data.vertices) for f in (min, max)] for i in range(3)]
    # Где середина половинки относительно середины целого фрукта, в осях игры.
    c = [(a + b) / 2 for a, b in box]
    c[0] -= index * 4
    print("HALF", kind, len(o.data.polygons), "center", [round(v, 4) for v in (-c[0], c[2], c[1])])
bpy.data.objects.remove(whole)
bpy.ops.object.select_all(action="DESELECT")
for o in halves:
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "fruits.glb"), use_selection=True, export_animations=False,
    export_image_format="JPEG", export_image_quality=92,
)

# Рендер: сверху целые, снизу разрезанные.
for index, o in enumerate(halves):
    at = Vector((index * 2.2 - 3.3, 0, 1.2))
    o.location = at - PLACE[KINDS[index]]
    other = o.copy()
    scene.collection.objects.link(other)
    other.rotation_euler = (0, 0, math.pi)
    other.location = at + PLACE[KINDS[index]]
    for source, spin, x in ((o, 1.9, -0.45), (other, 2.4, 0.5)):
        cut = source.copy()
        scene.collection.objects.link(cut)
        cut.rotation_euler = (0, 0, spin)
        c, d = math.cos(spin), math.sin(spin)
        base = PLACE[KINDS[index]]
        cut.location = Vector((at.x + x - base.x * c, 0.3 * x - base.x * d, -1.1))
world = bpy.data.worlds.new("World")
world.use_nodes = True
(world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")).inputs[
    "Strength"].default_value = 0.8
scene.world = world
light = bpy.data.lights.new("Sun", "SUN")
light.energy = 2
lamp = bpy.data.objects.new("Sun", light)
lamp.rotation_euler = (0.8, 0.2, -0.4)
scene.collection.objects.link(lamp)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (0, -13, 1)
cam.rotation_euler = (math.radians(86), 0, 0)
cam.data.lens = 48
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1100, 620
scene.view_settings.view_transform = "Standard"
scene.render.filepath = os.path.join(OUT, "renders", "fruits.png")
bpy.ops.render.render(write_still=True)
print("BUILD OK")
