"""Взрыв огненного патрона: симуляция огня и дыма (Mantaflow) → лист кадров с прозрачностью.

blender -b -P art/harbor/blast.py -- sim <папка> [seed]      — посчитать симуляцию (кэш в папке)
blender -b -P art/harbor/blast.py -- render <папка> [кадр]   — нарисовать все кадры или один для пробы
blender -b -P art/harbor/blast.py -- sheet <папка> <имя>     — собрать textures/<имя>.png, 8×8 кадров

Кадры идут по строкам слева направо. В игре — client/KrakenBlast.
"""

import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

FRAMES, CELL = 64, 256
LAST = 74  # кадров симуляции
SIZE = 4.6  # сторона объёма


def scene(folder, seed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.frame_start, s.frame_end = 1, LAST
    s.render.fps = 30
    rng = np.random.default_rng(seed)

    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, SIZE * 0.08))
    box = bpy.context.object
    box.name = "Domain"
    box.scale = (SIZE, SIZE, SIZE * 1.08)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.modifier_add(type="FLUID")
    box.modifiers[0].fluid_type = "DOMAIN"
    d = box.modifiers[0].domain_settings
    d.domain_type = "GAS"
    d.resolution_max = int(os.environ.get("RES", "88"))
    d.use_adaptive_timesteps = True
    d.cfl_condition = 3
    d.timesteps_max = 5
    d.alpha, d.beta = 0.3, 0.42  # дым тяжелее, жар тянет вверх
    d.vorticity = 0.2
    d.burning_rate = 0.36
    d.flame_smoke = 4.5
    d.flame_vorticity = 0.3
    d.flame_max_temp, d.flame_ignition = 3.4, 1.2
    d.flame_smoke_color = (0.06, 0.05, 0.045)
    d.use_dissolve_smoke = True
    d.dissolve_speed, d.use_dissolve_smoke_log = 150, True
    d.use_noise = "NOISE" in os.environ
    d.noise_scale = 2
    d.noise_strength = 1.6
    d.cache_directory = os.path.join(folder, "cache")
    d.cache_frame_start, d.cache_frame_end = 1, LAST
    d.cache_type = "ALL"
    for side in ("top", "bottom", "left", "right", "front", "back"):
        setattr(d, "use_collision_border_" + side, False)

    # Заряд: комки топлива разной величины летят от середины и вспыхивают не все сразу.
    for i in range(22):
        a, up = i * 2.39996, 1 - 1.75 * (i + 0.5) / 22
        way = np.array([math.cos(a) * math.sqrt(1 - up * up), math.sin(a) * math.sqrt(1 - up * up), up])
        r = 0.5 if i == 0 else rng.uniform(0.2, 0.36)
        at = way * (0 if i == 0 else rng.uniform(0.35, 0.7))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r, location=at)
        o = bpy.context.object
        bpy.ops.object.modifier_add(type="FLUID")
        o.modifiers[0].fluid_type = "FLOW"
        f = o.modifiers[0].flow_settings
        f.flow_type, f.flow_behavior = "BOTH", "INFLOW"
        f.fuel_amount = 2.6
        f.temperature = 3.0
        f.density = 0.7
        f.surface_distance = 0.6
        f.smoke_color = (0.07, 0.06, 0.05)
        f.use_initial_velocity = True
        speed = rng.uniform(3, 7) if i else 0
        f.velocity_normal = 2.5
        f.velocity_coord = tuple(way * speed)
        stop = int(rng.integers(3, 7))
        for frame, on in ((1, True), (stop, True), (stop + 1, False)):
            f.use_inflow = on
            f.keyframe_insert("use_inflow", frame=frame)
        o.hide_render = True
    return s, box


def look(s, box):
    m = bpy.data.materials.new("Blast")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    out = t.nodes.new("ShaderNodeOutputMaterial")
    vol = t.nodes.new("ShaderNodeVolumePrincipled")
    t.links.new(vol.outputs[0], out.inputs["Volume"])

    def attr(name):
        n = t.nodes.new("ShaderNodeAttribute")
        n.attribute_name = name
        return n.outputs["Fac"]

    def math_(op, a, b):
        n = t.nodes.new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                t.links.new(v, n.inputs[i])
        return n.outputs[0]

    smoke, flame = attr("density"), attr("flame")
    vol.inputs["Color"].default_value = (0.115, 0.095, 0.08, 1)
    vol.inputs["Density Attribute"].default_value = ""
    vol.inputs["Anisotropy"].default_value = 0.2
    # Дым рвётся клочьями: тонкий слой прозрачен, плотный — глухой.
    thick = math_("MULTIPLY", math_("POWER", math_("MINIMUM", smoke, 3.0), 1.4), 26.0)
    t.links.new(thick, vol.inputs["Density"])
    ramp = t.nodes.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.35, 0.012, 0.0, 1)
    e[1].position, e[1].color = 1.0, (1.0, 0.82, 0.42, 1)
    for p, c in ((0.28, (0.9, 0.09, 0.006, 1)), (0.55, (1.0, 0.3, 0.03, 1)), (0.8, (1.0, 0.58, 0.14, 1))):
        e.new(p).color = c
    t.links.new(math_("MULTIPLY", math_("POWER", flame, 1.5), 0.66), ramp.inputs["Fac"])
    t.links.new(ramp.outputs["Color"], vol.inputs["Emission Color"])
    t.links.new(math_("MULTIPLY", math_("POWER", flame, 3.0), 46.0), vol.inputs["Emission Strength"])
    box.data.materials.clear()
    box.data.materials.append(m)

    bpy.ops.object.camera_add(location=(0, -20, SIZE * 0.08), rotation=(math.pi / 2, 0, 0))
    s.camera = bpy.context.object
    s.camera.data.type = "ORTHO"
    s.camera.data.ortho_scale = SIZE
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy, sun.angle, sun.color = 5.5, 0.2, (1.0, 0.95, 0.88)
    o = bpy.data.objects.new("Sun", sun)
    o.rotation_euler = (0.7, -0.5, 0)
    s.collection.objects.link(o)
    w = bpy.data.worlds.new("World")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.6, 0.85, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    s.render.engine = "CYCLES"
    s.cycles.samples = 48
    s.cycles.use_denoising = True
    s.cycles.volume_step_rate = 1.0
    s.cycles.volume_bounces = 2
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = CELL
    s.render.image_settings.file_format = "OPEN_EXR"
    s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "Raw"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for dev in prefs.devices:
            dev.use = True
        s.cycles.device = "GPU"
    except Exception as e:  # noqa: BLE001
        print("без видеокарты:", e)


def when(i):
    """Кадр симуляции для кадра листа: начало подробнее, хвост реже."""
    return 1 + round((LAST - 2) * (i / (FRAMES - 1)) ** 1.12)


def sheet(folder, name):
    from globe import png

    big = np.zeros((CELL * 8, CELL * 8, 4), np.float32)
    y, x = np.mgrid[0:CELL, 0:CELL] / (CELL - 1) * 2 - 1
    edge = np.clip((1.0 - np.maximum(np.abs(x), np.abs(y))) / 0.1, 0, 1)  # края кадра пустые
    for i in range(FRAMES):
        img = bpy.data.images.load(f"{folder}/f{i:02d}.exr")
        a = np.empty(CELL * CELL * 4, np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape(CELL, CELL, 4)[::-1]
        c, cover = a[..., :3], np.clip(a[..., 3], 0, 1)
        # Свет огня складывается с фоном, а картинка умеет только закрывать его: свечение тоже закрывает.
        peak = c.max(-1)
        c = c * (1 / (1 + peak * 0.32))[..., None] * 1.18  # мягкая засветка: жар не выбеливает всё в кашу
        cover = np.clip(np.maximum(cover, np.clip(c.max(-1), 0, 1) ** 0.8), 0, 1)
        flat = c / np.maximum(cover, 0.02)[..., None]
        flat = np.clip(flat, 0, 1)
        srgb = np.where(flat < 0.0031308, flat * 12.92, 1.055 * flat ** (1 / 2.4) - 0.055)
        fade = 1 - max(0, (i - 46) / (FRAMES - 1 - 46)) ** 1.4
        r, q = divmod(i, 8)
        big[r * CELL:(r + 1) * CELL, q * CELL:(q + 1) * CELL] = np.concatenate([srgb, (cover * edge * fade)[..., None]], -1)
    # Под прозрачным — цвет соседей, иначе по краям дыма светлая кайма.
    dark = big[..., 3:] < 0.004
    big[..., :3] = np.where(dark, np.array([0.16, 0.12, 0.1]), big[..., :3])
    # Четыре листа 4 × 4: картинку больше 1024² Roblox ужимает сам.
    for k in range(4):
        part = np.concatenate([big[(k * 2 + j) * CELL:(k * 2 + j + 1) * CELL] for j in range(2)], 0)
        rows = part.reshape(2, CELL, 2, CELL * 4, 4).transpose(0, 2, 1, 3, 4).reshape(CELL * 4, CELL * 4, 4)
        path = os.path.join(HERE, "textures", f"{name}_{k + 1}.png")
        png(path, rows)
    half = big.reshape(CELL * 4, 2, CELL * 4, 2, 4)
    w = half[..., 3:]
    small = np.concatenate([(half[..., :3] * w).sum((1, 3)) / np.maximum(w.sum((1, 3)), 1e-4), w.mean((1, 3))], -1)
    small[..., :3] = np.where(small[..., 3:] < 0.004, np.array([0.16, 0.12, 0.1]), small[..., :3])
    png(os.path.join(HERE, "textures", name + "_small.png"), small)
    print("ГОТОВО", path, os.path.getsize(path) // 1024, "КБ", flush=True)


args = sys.argv[sys.argv.index("--") + 1:]
if args[0] == "sheet":
    sheet(args[1], args[2])
else:
    seed = int(args[2]) if args[0] == "sim" and len(args) > 2 else 4
    os.makedirs(args[1], exist_ok=True)
    if args[0] == "sim":
        s, box = scene(args[1], seed)
        bpy.context.view_layer.objects.active = box
        with bpy.context.temp_override(object=box, active_object=box):
            bpy.ops.fluid.bake_all()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(args[1], "blast.blend"))
    else:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(args[1], "blast.blend"))
        s = bpy.context.scene
        look(s, bpy.data.objects["Domain"])
        which = [int(k) for k in args[2].split(",")] if len(args) > 2 else range(FRAMES)
        for i in which:
            s.frame_set(when(i))
            s.render.filepath = f"{args[1]}/f{i:02d}.exr"
            bpy.ops.render.render(write_still=True)
    print("ГОТОВО", args, flush=True)
