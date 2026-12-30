"""Портреты рыб для карточек: атласы 1024×768, 4×4 клетки по 256×192, по 16 видов.

SHEET=1 blender --background --factory-startup --python-exit-code 1 --python art/ui/portraits.py

На лист — две картинки:
  fish_N.png — рыба в своих красках с тёмным контуром;
  clay_N.png — то же тело белой глиной, без глаз. Игра красит глину цветом мутации и кладёт
  поверх первой картинки: глаза и контур остаются видны, а облик меняется без новых рендеров.
В игре портрет показывают 128×96 или 256×192: при другом уменьшении Roblox берёт копию
вдвое мельче, и рыба мылится.
Рыбы — из кубиков: сначала собери их модели, art/voxel/build.py (art/README.md).
Порядок видов — SHEETS, он же в src/client/FishArt.luau. ONLY=crab,tuna — пробный рендер.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import CELL, atlas_save, outline, pixels  # noqa: E402

FISH = os.path.join(HERE, "..", "voxel", "out")
TILE = os.path.join(HERE, "..", "voxel", "tile.png")
SHEETS = [
    "sardine crab pufferfish seahorse jellyfish baby_shark ghost_shrimp dock_kraken "
    "clownfish starfish sea_turtle lionfish manta_ray reef_dragon rainbow_eel coral_golem",
    "mudskipper catfish piranha electric_eel gator_gar swamp_serpent bog_hydra mangrove_titan "
    "tuna flying_fish swordfish hammerhead orca sea_serpent storm_whale leviathan",
    "ice_cod penguin walrus narwhal frost_shark ice_kraken aurora_whale glacier_leviathan "
    "lava_eel magma_crab obsidian_ray fire_angler phoenix_fish molten_megalodon volcano_kraken rift_titan",
    "anchovy hermit_crab flounder sea_snail octopus stingray parrotfish golden_koi treasure_clam "
    "damselfish cleaner_shrimp angelfish sea_slug moray_eel triggerfish cuttlefish",
    "nautilus crystal_octopus tadpole perch newt crayfish axolotl snapping_turtle archerfish "
    "giant_frog moss_crocodile herring mackerel squid barracuda sunfish",
    "dolphin mako_shark blue_whale thunder_manta krill arctic_char snow_crab seal_pup beluga "
    "sea_otter ice_angler crystal_seahorse yeti_crab ember_guppy ash_shrimp coal_urchin",
    "cinder_snail lava_turtle salamander blaze_barracuda obsidian_octopus inferno_dragon",
    "blobfish kissy_batfish knight_isopod gulper rattlebones mimic_chest vampire_squid demon_fish "
    "ghost_captain twin_shark cyclops_urchin baby_kraken shipwreck_turtle abyss_angel kraken_queen",
    "marble_minnow column_crab mosaic_guppy coin_fish temple_shrimp amphora_eel statue_seahorse harp_fish "
    "scroll_ray laurel_koi gladiator_crab bronze_turtle medusa_jelly hippocampus clockwork_crab siren_fish",
    "golden_dolphin triton_guard sphinx_ray mosaic_whale minotaur_shark royal_hydra pegasus_seahorse "
    "oracle_octopus poseidon_colossus",
]
ASPECT, TALL = 4 / 3, 192
YAW, PITCH = 38, 13
ROLL = 9  # морда чуть вверх: рыба смотрит бодро
# Кому нужен свой ракурс: (поворот, наклон, крен).
POSE = {
    "manta_ray": (34, 30, 0),
    "obsidian_ray": (34, 30, 0),
    "starfish": (20, 24, 0),
    "sea_turtle": (38, 22, 6),
    "stingray": (34, 30, 0),
    "thunder_manta": (34, 30, 0),
    "flounder": (38, 26, 4),
    "twin_shark": (32, 24, 5),
    "shipwreck_turtle": (38, 16, 3),
    "sphinx_ray": (34, 26, 0),
    "scroll_ray": (34, 28, 0),
}
UPRIGHT = "crab seahorse jellyfish dock_kraken coral_golem bog_hydra mangrove_titan penguin ice_kraken magma_crab volcano_kraken rift_titan "
UPRIGHT += "octopus crystal_octopus obsidian_octopus hermit_crab snow_crab yeti_crab crystal_seahorse giant_frog "
UPRIGHT += "coal_urchin sea_otter treasure_clam nautilus squid sea_snail cinder_snail "
UPRIGHT += "kissy_batfish knight_isopod mimic_chest vampire_squid ghost_captain cyclops_urchin "
UPRIGHT += "baby_kraken abyss_angel kraken_queen "
UPRIGHT += "column_crab temple_shrimp statue_seahorse gladiator_crab medusa_jelly clockwork_crab "
UPRIGHT += "triton_guard royal_hydra pegasus_seahorse oracle_octopus poseidon_colossus"


def scene_new():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 40
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = int(CELL * 2 * ASPECT), CELL * 2
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.72, 0.86, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    return sc


def light(sc, at, power, size, color=(1, 1, 1)):
    la = bpy.data.lights.new("l", "AREA")
    la.energy, la.size, la.color = power, size, color
    o = bpy.data.objects.new("l", la)
    o.location = at
    o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)


def cubes(nodes, links, color, into):
    """Рисунок граней поверх краски: без него кубики на маленькой картинке сливаются."""
    tile, mix = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeVectorMath")
    tile.image = bpy.data.images.load(TILE, check_existing=True)
    tile.interpolation = "Closest"
    mix.operation = "MULTIPLY"
    if color:
        links.new(color, mix.inputs[0])
    else:
        mix.inputs[0].default_value = (0.82, 0.82, 0.82)
    links.new(tile.outputs["Color"], mix.inputs[1])
    links.new(mix.outputs[0], into)


def paint(glow):
    """Краска кубиков: цвет вершин на рисунок грани; у светящихся — ещё и свет."""
    m = bpy.data.materials.new("cubes")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    b = nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.45
    # Цвета в модели записаны как в Roblox (sRGB), а Blender считает их линейными. Точный
    # перевод — 2.2; чуть меньше, чтобы тёмные рыбы читались на маленькой карточке.
    color, gamma = nodes.new("ShaderNodeVertexColor"), nodes.new("ShaderNodeGamma")
    gamma.inputs["Gamma"].default_value = 1.7
    links.new(color.outputs["Color"], gamma.inputs["Color"])
    if glow:
        links.new(gamma.outputs["Color"], b.inputs["Base Color"])
        links.new(gamma.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 0.9
        return m
    cubes(nodes, links, gamma.outputs["Color"], b.inputs["Base Color"])
    return m


def load(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(FISH, name + ".glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and o not in meshes:
            bpy.data.objects.remove(o)
    plain, bright = paint(False), paint(True)
    for o in meshes:
        o.data.materials.clear()
        o.data.materials.append(bright if o.name.endswith("Glow") else plain)
        o.hide_render = o.name.endswith("Clay")
    return meshes


def points(meshes):
    dg = bpy.context.evaluated_depsgraph_get()
    out = []
    for o in meshes:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        m = np.array(o.matrix_world)
        out.append(co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3])
        ev.to_mesh_clear()
    return np.concatenate(out)


def clay():
    m = bpy.data.materials.new("clay")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    cubes(m.node_tree.nodes, m.node_tree.links, None, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.4
    return m


def holdout():
    m = bpy.data.materials.new("hold")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out, h = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeHoldout")
    nt.links.new(h.outputs[0], out.inputs["Surface"])
    return m


def shot(sc, path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    a = pixels(path)
    os.remove(path)
    return a


def portrait(name):
    sc = scene_new()
    meshes = load(name)
    bpy.context.view_layer.update()
    eyes = [o for o in meshes if "Eyes" in o.name]
    white_body = [o for o in meshes if o.name.endswith("Clay")]
    pts = points(meshes)
    mid = (pts.min(0) + pts.max(0)) / 2
    # Где морда — подсказывают глаза.
    front = -1 if not eyes or points(eyes)[:, 1].mean() < mid[1] else 1
    yaw, pitch, roll = POSE.get(name, (YAW, PITCH, 0 if name in UPRIGHT.split() else ROLL))
    a, p = math.radians(yaw), math.radians(pitch)
    away = Vector((-math.sin(a) * math.cos(p) * -front, front * math.cos(a) * math.cos(p), math.sin(p)))
    size = float(np.linalg.norm(pts.max(0) - pts.min(0)))
    turn = away.to_track_quat("Z", "Y") @ Quaternion((0, 0, 1), math.radians(-roll))
    m = np.array(turn.to_matrix())
    flat = (pts - mid) @ m  # x — вправо, y — вверх в кадре
    lo, hi = flat.min(0), flat.max(0)
    w, h = hi[0] - lo[0], hi[1] - lo[1]
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w, h * ASPECT) * 1.13  # запас на контур
    shift = Vector(m @ np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, 0]))
    cam.matrix_world = Matrix.Translation(Vector(mid) + shift + away * size * 4) @ turn.to_matrix().to_4x4()
    cam.data.clip_end = size * 20
    sc.camera = cam
    # Свет привязан к камере: ключевой сверху слева, холодный блик по спине.
    r = turn.to_matrix()
    k = size**2
    rig = bpy.data.objects.new("rig", None)
    sc.collection.objects.link(rig)
    for at, power, soft, color in (
        ((-3, 4, 4), 70, 2.2, (1, 0.97, 0.9)),
        ((4, 0.5, 3), 24, 3, (0.8, 0.9, 1)),
        ((1.5, 4, -4), 95, 2, (0.75, 0.92, 1)),
    ):
        v = r @ Vector(at)
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size, la.color = power * k, soft * size, color
        o = bpy.data.objects.new("l", la)
        o.location = Vector(mid) + v * size
        o.rotation_euler = (-v).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    tmp = os.path.join(HERE, f"_{name}.png")
    color = shot(sc, tmp)
    c, hold = clay(), holdout()
    for o in meshes:
        o.hide_render = o not in white_body and o not in eyes
        o.data.materials[0] = hold if o in eyes else c
    white = shot(sc, tmp)
    return color, white


def vivid(a):
    """Чуть сочнее: картинка маленькая, бледные краски на ней теряются."""
    grey = a[..., :3].mean(-1, keepdims=True)
    a[..., :3] = np.clip(grey + (a[..., :3] - grey) * 1.16, 0, 1) ** 0.94
    return a


def neutral(a):
    """Глина без оттенка и почти белая: на неё ложится любой цвет мутации."""
    grey = a[..., :3].mean(-1)
    top = np.percentile(grey[a[..., 3] > 0.9], 92)
    a[..., :3] = (np.clip(grey / top * 1.03, 0, 1) ** 1.3)[..., None]
    return a


names = SHEETS[int(os.environ.get("SHEET", "1")) - 1].split()
sheet = os.environ.get("SHEET", "1")
only = os.environ.get("ONLY")
if only:
    names, sheet = only.split(","), "try"
fish_cells, clay_cells = [], []
for name in names:
    color, white = portrait(name)
    fish_cells.append(outline(vivid(color), 9, TALL))
    clay_cells.append(outline(neutral(white), 0, TALL))
    print("PORTRAIT", name, flush=True)
out = os.environ.get("OUT", HERE)
atlas_save(fish_cells, os.path.join(out, f"fish_{sheet}.png"))
atlas_save(clay_cells, os.path.join(out, f"clay_{sheet}.png"))
