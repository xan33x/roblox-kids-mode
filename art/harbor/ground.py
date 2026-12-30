"""Что летит из-под ног: клуб пыли (симуляция дыма) и листы кусочков поверхности. Для client/GroundFx.

blender -b -P art/harbor/ground.py -- bits [имя …]        — листы 4 × 4: в каждой клетке свой кусочек
blender -b -P art/harbor/ground.py -- sim <папка>          — посчитать пыль
blender -b -P art/harbor/ground.py -- render <папка> [кадр]
blender -b -P art/harbor/ground.py -- sheet <папка>        — textures/ground_dust.png, 8 × 8 кадров

Щепки, трава и капли — в своём цвете. Камень, песок и пыль светло-серые: цвет даёт земля под ногами.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from globe import png  # noqa: E402

FRAMES, CELL = 64, 128
LAST, SIZE = 58, 4.0


def cycles(s, w, samples):
    s.render.engine = "CYCLES"
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = w
    s.render.image_settings.file_format = "OPEN_EXR"
    s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "Raw"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for dev in prefs.devices:
            dev.use = True
        s.cycles.device = "GPU"
    except Exception as e:  # noqa: BLE001
        print("без видеокарты:", e)


def sun(s, energy, sky, turn=(0.75, -0.55, 0)):
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy, light.angle, light.color = energy, 0.15, (1.0, 0.96, 0.9)
    o = bpy.data.objects.new("Sun", light)
    o.rotation_euler = turn
    s.collection.objects.link(o)
    w = bpy.data.worlds.new("World")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.72, 0.84, 1.0, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = sky


def camera(s, at, turn, scale):
    bpy.ops.object.camera_add(location=at, rotation=turn)
    s.camera = bpy.context.object
    s.camera.data.type = "ORTHO"
    s.camera.data.ortho_scale = scale


def load(path, n):
    img = bpy.data.images.load(path)
    a = np.empty(n * n * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(n, n, 4)[::-1]


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c < 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def bleed(rgba, back):
    """Под прозрачным — цвет самих кусочков: иначе по краю каёмка."""
    rgba[..., :3] = np.where(rgba[..., 3:] < 0.02, np.array(back, np.float32), rgba[..., :3])
    return rgba


# Кусочки ----------------------------------------------------------------------------------------


def node(t, kind, **sets):
    n = t.nodes.new(kind)
    for key, v in sets.items():
        n.inputs[key.replace("_", " ")].default_value = v
    return n


def material(name, low, high, scale, rough=0.8, stretch=(1, 1, 1), bump=0.35):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    p = t.nodes["Principled BSDF"]
    p.inputs["Roughness"].default_value = rough
    co = t.nodes.new("ShaderNodeTexCoord")
    mp = t.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    t.links.new(co.outputs["Object"], mp.inputs["Vector"])
    tex = node(t, "ShaderNodeTexNoise", Scale=scale, Detail=6.0, Roughness=0.65)
    t.links.new(mp.outputs[0], tex.inputs["Vector"])
    ramp = t.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.36, (*low, 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.64, (*high, 1)
    t.links.new(tex.outputs[0], ramp.inputs["Fac"])
    t.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
    b = node(t, "ShaderNodeBump", Strength=bump, Distance=0.05)
    t.links.new(tex.outputs[0], b.inputs["Height"])
    t.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return m


def put(bm, name, mat, at, turn, smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for f in me.polygons:
        f.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(mat)
    o.location, o.rotation_euler = at, turn
    bpy.context.scene.collection.objects.link(o)
    return o


def splinter(rng, at, mats, long, wide):
    """Щепка: пучок волокон разной длины, оба конца рваные, плоская."""
    mat = mats[rng.integers(len(mats))]
    turn = (rng.uniform(-0.5, 0.5), rng.uniform(-0.6, 0.6), rng.uniform(0, math.tau))
    bend = rng.uniform(-0.25, 0.25)
    n = int(rng.integers(3, 7))
    bm = bmesh.new()
    for i in range(n):
        u = (i + 0.5) / n - 0.5
        a, b = -long * rng.uniform(0.55, 1.0) / 2, long * rng.uniform(0.55, 1.0) / 2
        rows = 7
        rings = []
        for k in range(rows):
            v = k / (rows - 1)
            x = a + (b - a) * v
            thin = 1 - 0.92 * abs(v * 2 - 1) ** rng.uniform(3, 6)
            w = wide / n * 0.75 * thin
            h = wide * 0.16 * thin * rng.uniform(0.7, 1.2)
            y = u * wide * (1 - 0.25 * abs(v * 2 - 1)) + rng.normal() * wide * 0.015
            z = bend * (x / long) ** 2 * long + rng.normal() * wide * 0.02
            rings.append([bm.verts.new((x, y + dy * w, z + dz * h)) for dy, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        for r, q in zip(rings, rings[1:]):
            for j in range(4):
                bm.faces.new((r[j], r[(j + 1) % 4], q[(j + 1) % 4], q[j]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bm.normal_update()
    put(bm, "Splinter", mat, at, turn)


def chip(rng, at, mat, size):
    """Осколок камня: угловатый, со сколотыми гранями."""
    bm = bmesh.new()
    pts = []
    for _ in range(int(rng.integers(10, 16))):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        pts.append(bm.verts.new(d * size * np.array([1, rng.uniform(0.6, 0.9), rng.uniform(0.4, 0.7)]) * rng.uniform(0.75, 1)))
    hull = bmesh.ops.convex_hull(bm, input=pts)
    bmesh.ops.delete(bm, geom=[g for g in hull["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=size * 0.05, segments=1, affect="EDGES")
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True)
    for v in bm.verts:
        v.co += v.co.normalized() * noise.noise(v.co * 5 / size + Vector(at)) * size * 0.06
    put(bm, "Chip", mat, at, tuple(rng.uniform(0, math.tau, 3)))


def grain(rng, at, mat, size):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
    for v in bm.verts:
        v.co *= rng.uniform(0.7, 1.15)
    put(bm, "Grain", mat, at, tuple(rng.uniform(0, math.tau, 3)))


def blade(rng, at, mat, long):
    """Травинка: узкая лента, сужается к концу, согнута и подкручена."""
    bm = bmesh.new()
    wide, bend, curl = long * rng.uniform(0.05, 0.08), rng.uniform(-1.3, 1.3), rng.uniform(-1.4, 1.4)
    x = y = 0.0
    a = 0.0
    rows, last = 14, None
    for k in range(rows):
        v = k / (rows - 1)
        w = wide * (0.55 + 0.45 * math.sin(min(1, v * 2.4) * math.pi / 2)) * (1 - v**2.4)
        c, s_ = math.cos(a), math.sin(a)
        r = curl * v
        side = Vector((-s_ * math.cos(r), c * math.cos(r), math.sin(r)))
        mid = Vector((x, y, 0))
        fold = Vector((0, 0, -w * 0.35))
        row = [bm.verts.new(mid - side * w), bm.verts.new(mid + fold), bm.verts.new(mid + side * w)]
        if last:
            bm.faces.new((last[0], last[1], row[1], row[0]))
            bm.faces.new((last[1], last[2], row[2], row[1]))
        last = row
        x += c * long / rows
        y += s_ * long / rows
        a += bend / rows
    mid = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    for v in bm.verts:
        v.co -= mid
    put(bm, "Blade", mat, at, (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0, math.tau)), True)


def drop(rng, at, mat, size, tail):
    """Капля в полёте: круглая голова, хвост тянется и рвётся на мелкие."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=28, radius=size)
    for v in bm.verts:
        k = max(0, v.co.y / size)
        v.co.x *= 1 - 0.75 * k**1.3 * min(1, tail)
        v.co.z *= 1 - 0.75 * k**1.3 * min(1, tail)
        v.co.y *= 1 + tail * k
        v.co += v.co.normalized() * noise.noise(v.co * 0.9 / size + Vector(at)) * size * 0.12
    put(bm, "Drop", mat, at, (0, 0, rng.uniform(-0.3, 0.3)), True)


def bits(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    rng = np.random.default_rng(sum(map(ord, name)))
    back = (0.5, 0.5, 0.5)
    if name == "wood":
        mats = [
            material("Wood%d" % i, lo, hi, 3.0, 0.75, (0.6, 9, 9), 0.6)
            for i, (lo, hi) in enumerate(
                [((0.19, 0.08, 0.03), (0.5, 0.27, 0.11)), ((0.36, 0.19, 0.08), (0.78, 0.53, 0.28)), ((0.09, 0.045, 0.02), (0.3, 0.15, 0.065))]
            )
        ]
        back = (0.55, 0.36, 0.2)
    elif name == "stone":
        mats = [material("Stone%d" % i, (c * 0.55,) * 3, (c,) * 3, 4.0, 0.9) for i, c in enumerate((0.85, 0.7, 0.95))]
        back = (0.75,) * 3
    elif name == "sand":
        mats = [material("Sand%d" % i, (c * 0.8,) * 3, (c,) * 3, 9.0, 0.6) for i, c in enumerate((0.95, 0.72, 0.5))]
        back = (0.85,) * 3
    elif name == "grass":
        mats = [
            material("Grass%d" % i, lo, hi, 2.0, 0.5, (1, 6, 6), 0.2)
            for i, (lo, hi) in enumerate([((0.05, 0.2, 0.02), (0.16, 0.45, 0.05)), ((0.1, 0.3, 0.03), (0.33, 0.62, 0.1)), ((0.25, 0.32, 0.06), (0.55, 0.6, 0.18))])
        ]
        soil = material("Soil", (0.035, 0.018, 0.009), (0.16, 0.085, 0.04), 5.0, 0.95)
        back = (0.3, 0.5, 0.15)
    else:
        m = bpy.data.materials.new("Water")
        m.use_nodes = True
        p = m.node_tree.nodes["Principled BSDF"]
        p.inputs["Base Color"].default_value = (0.55, 0.85, 0.95, 1)
        p.inputs["Roughness"].default_value = 0.04
        p.inputs["Specular IOR Level"].default_value = 1.0
        mats = [m]
        back = (0.8, 0.95, 1)
    for i in range(16):
        cx, cy = i % 4 - 1.5, 1.5 - i // 4
        big = i < 6  # первые клетки — крупные куски, остальные мельче и кучкой
        if name == "wood":
            for k in range(1 if big else int(rng.integers(1, 4))):
                o = (0, 0) if big else rng.uniform(-0.17, 0.17, 2)
                long = rng.uniform(0.62, 0.78) if big else rng.uniform(0.2, 0.42)
                splinter(rng, (cx + o[0], cy + o[1], k * 0.1), mats, long, long * rng.uniform(0.09, 0.24))
        elif name == "stone":
            for k in range(1 if big else int(rng.integers(2, 5))):
                o = (0, 0) if big else rng.uniform(-0.24, 0.24, 2)
                chip(rng, (cx + o[0], cy + o[1], 0), mats[rng.integers(3)], rng.uniform(0.28, 0.38) if big else rng.uniform(0.05, 0.13))
        elif name == "sand":
            # Плеснули горстью: у одного края густо, к другому редеет.
            turn, wide = rng.uniform(0, math.tau), rng.uniform(0.1, 0.17)
            for _ in range(190 if big else 90):
                u = rng.beta(1.3, 2.2)
                p = np.array([-0.33 + 0.72 * u, rng.normal() * wide * (0.35 + 0.9 * u)])
                p = np.array([p[0] * math.cos(turn) - p[1] * math.sin(turn), p[0] * math.sin(turn) + p[1] * math.cos(turn)])
                if np.hypot(*p) < 0.44:
                    grain(rng, (cx + p[0], cy + p[1], rng.uniform(-0.1, 0.1)), mats[rng.integers(3)], rng.uniform(0.007, 0.02) * (1.25 - 0.5 * u))
        elif name == "grass":
            if i % 4 == 3:
                for k in range(int(rng.integers(3, 6))):
                    o = rng.uniform(-0.16, 0.16, 2)
                    chip(rng, (cx + o[0], cy + o[1], 0), soil, rng.uniform(0.05, 0.12))
            for k in range(int(rng.integers(1, 4))):
                o = rng.uniform(-0.1, 0.1, 2)
                blade(rng, (cx + o[0], cy + o[1], 0.15 + k * 0.05), mats[rng.integers(3)], rng.uniform(0.42, 0.72))
        else:
            for k in range(1 if big else int(rng.integers(3, 6))):
                o = (0, -0.1) if big else rng.uniform(-0.24, 0.24, 2)
                drop(rng, (cx + o[0], cy + o[1], 0), mats[0], rng.uniform(0.13, 0.17) if big else rng.uniform(0.03, 0.075), rng.uniform(0.7, 1.7) if big else rng.uniform(0, 1))
    sun(s, 3.6 if name != "water" else 5.0, 0.75)
    camera(s, (0, 0, 10), (0, 0, 0), 4.0)
    cycles(s, 1024, 64)
    s.render.filepath = os.path.join(bpy.app.tempdir, name + ".exr")
    bpy.ops.render.render(write_still=True)
    a = load(s.render.filepath, 1024)
    cover = np.clip(a[..., 3:], 0, 1)
    flat = a[..., :3] / np.maximum(cover, 0.02)
    if name == "water":
        # Вода прозрачна в середине, видна кромкой и бликом.
        bright = flat.max(-1, keepdims=True)
        cover = cover * np.clip(0.3 + 0.9 * bright, 0, 1)
        flat = np.clip(flat * 1.35 + 0.08, 0, 1)
    img = np.concatenate([srgb(flat), cover], -1)
    # 1024 → 512: каждая клетка 128 точек.
    q = img.reshape(512, 2, 512, 2, 4)
    w = q[..., 3:]
    small = np.concatenate([(q[..., :3] * w).sum((1, 3)) / np.maximum(w.sum((1, 3)), 1e-4), w.mean((1, 3))], -1)
    path = os.path.join(HERE, "textures", f"ground_{name}.png")
    png(path, bleed(small, back))
    print("ГОТОВО", path, os.path.getsize(path) // 1024, "КБ", flush=True)


# Пыль -------------------------------------------------------------------------------------------


def sim(folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.frame_start, s.frame_end = 1, LAST
    s.render.fps = 30
    rng = np.random.default_rng(8)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, SIZE / 2 - 0.35))
    box = bpy.context.object
    box.name = "Domain"
    box.scale = (SIZE, SIZE * 0.7, SIZE)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.modifier_add(type="FLUID")
    box.modifiers[0].fluid_type = "DOMAIN"
    d = box.modifiers[0].domain_settings
    d.domain_type = "GAS"
    d.resolution_max = 80
    d.use_adaptive_timesteps = True
    d.alpha, d.beta = 0.02, 0.0
    d.vorticity = 0.28
    d.use_dissolve_smoke = True
    d.dissolve_speed, d.use_dissolve_smoke_log = 40, True
    d.cache_directory = os.path.join(folder, "cache")
    d.cache_frame_start, d.cache_frame_end = 1, LAST
    d.cache_type = "ALL"
    for side in ("top", "left", "right", "front", "back"):
        setattr(d, "use_collision_border_" + side, False)
    d.use_collision_border_bottom = True
    # Стопа ударила: пыль выдавило из-под неё во все стороны, сильнее к краям кадра.
    for i in range(16):
        a = i * 2.39996
        way = np.array([math.cos(a), math.sin(a) * 0.7, rng.uniform(0.3, 1.0)])
        at = way * np.array([0.3, 0.3, 0.12]) * rng.uniform(0.6, 1.3) + np.array([0, 0, -0.18])
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=rng.uniform(0.1, 0.19), location=at)
        o = bpy.context.object
        bpy.ops.object.modifier_add(type="FLUID")
        o.modifiers[0].fluid_type = "FLOW"
        f = o.modifiers[0].flow_settings
        f.flow_type, f.flow_behavior = "SMOKE", "INFLOW"
        f.density, f.temperature = 1.0, 0.0
        f.use_initial_velocity = True
        f.velocity_coord = tuple(way * rng.uniform(1.8, 4.2))
        stop = int(rng.integers(3, 6))
        for frame, on in ((1, True), (stop, True), (stop + 1, False)):
            f.use_inflow = on
            f.keyframe_insert("use_inflow", frame=frame)
        o.hide_render = True
    bpy.context.view_layer.objects.active = box
    with bpy.context.temp_override(object=box, active_object=box):
        bpy.ops.fluid.bake_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(folder, "dust.blend"))


def render(folder, which):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(folder, "dust.blend"))
    s = bpy.context.scene
    box = bpy.data.objects["Domain"]
    m = bpy.data.materials.new("Dust")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    out = t.nodes.new("ShaderNodeOutputMaterial")
    vol = t.nodes.new("ShaderNodeVolumePrincipled")
    t.links.new(vol.outputs[0], out.inputs["Volume"])
    vol.inputs["Color"].default_value = (0.93, 0.93, 0.93, 1)
    vol.inputs["Density Attribute"].default_value = ""
    vol.inputs["Anisotropy"].default_value = 0.1
    a = t.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "density"
    k = t.nodes.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    k.inputs[1].default_value = 11.0
    t.links.new(a.outputs["Fac"], k.inputs[0])
    t.links.new(k.outputs[0], vol.inputs["Density"])
    box.data.materials.clear()
    box.data.materials.append(m)
    sun(s, 4.2, 0.9)
    camera(s, (0, -20, SIZE / 2 - 0.35), (math.pi / 2, 0, 0), SIZE)
    cycles(s, CELL * 2, 40)
    s.cycles.volume_bounces = 3
    for i in which:
        s.frame_set(2 + round((LAST - 3) * (i / (FRAMES - 1)) ** 1.15))
        s.render.filepath = f"{folder}/f{i:02d}.exr"
        bpy.ops.render.render(write_still=True)


def sheet(folder):
    n = CELL * 2
    big = np.zeros((CELL * 8, CELL * 8, 4), np.float32)
    y, x = np.mgrid[0:CELL, 0:CELL] / (CELL - 1) * 2 - 1
    edge = np.clip((1.0 - np.maximum(np.abs(x), np.abs(y))) / 0.14, 0, 1)
    for i in range(FRAMES):
        a = load(f"{folder}/f{i:02d}.exr", n).reshape(CELL, 2, CELL, 2, 4).mean((1, 3))
        cover = np.clip(a[..., 3:], 0, 1)
        flat = srgb(a[..., :3] / np.maximum(cover, 0.02) * 1.05)
        fade = 1 - max(0, (i - 40) / (FRAMES - 41)) ** 1.3
        r, q = divmod(i, 8)
        big[r * CELL : (r + 1) * CELL, q * CELL : (q + 1) * CELL] = np.concatenate([flat, cover * edge[..., None] * fade], -1)
    path = os.path.join(HERE, "textures", "ground_dust.png")
    png(path, bleed(big, (0.86, 0.86, 0.86)))
    print("ГОТОВО", path, os.path.getsize(path) // 1024, "КБ", flush=True)


args = sys.argv[sys.argv.index("--") + 1 :]
if args[0] == "bits":
    for one in args[1:] or ("wood", "stone", "sand", "grass", "water"):
        bits(one)
elif args[0] == "sim":
    sim(args[1])
elif args[0] == "render":
    render(args[1], [int(k) for k in args[2].split(",")] if len(args) > 2 else range(FRAMES))
else:
    sheet(args[1])
