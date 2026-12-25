"""Портреты рыб для карточек: атласы 1024×768, 4×4 клетки по 256×192, по 16 видов.

SHEET=1 blender --background --factory-startup --python-exit-code 1 --python art/ui/portraits.py

На лист — две картинки:
  fish_N.png — рыба в своих красках с тёмным контуром;
  clay_N.png — то же тело белой глиной, без глаз. Игра красит глину цветом мутации и кладёт
  поверх первой картинки: глаза и контур остаются видны, а облик меняется без новых рендеров.
В игре портрет показывают 128×96 или 256×192: при другом уменьшении Roblox берёт копию
вдвое мельче, и рыба мылится.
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

FISH = os.path.join(HERE, "..", "fish")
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
}
UPRIGHT = "crab seahorse jellyfish dock_kraken coral_golem bog_hydra mangrove_titan penguin ice_kraken magma_crab volcano_kraken rift_titan "
UPRIGHT += "octopus crystal_octopus obsidian_octopus hermit_crab snow_crab yeti_crab crystal_seahorse giant_frog "
UPRIGHT += "coal_urchin sea_otter treasure_clam nautilus squid sea_snail cinder_snail "
UPRIGHT += "kissy_batfish knight_isopod mimic_chest vampire_squid ghost_captain cyclops_urchin "
UPRIGHT += "baby_kraken abyss_angel kraken_queen"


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


def load(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(FISH, name, name + ".glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and o not in meshes:
            bpy.data.objects.remove(o)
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
    b.inputs["Base Color"].default_value = (0.82, 0.82, 0.82, 1)
    b.inputs["Roughness"].default_value = 0.22
    b.inputs["Coat Weight"].default_value = 0.8
    b.inputs["Coat Roughness"].default_value = 0.08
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
    body = [o for o in meshes if o not in eyes]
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
    for o in body:
        for s in o.material_slots:
            s.material = c
    for o in eyes:
        for s in o.material_slots:
            s.material = hold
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
    top = np.percentile(grey[a[..., 3] > 0.9], 80)
    a[..., :3] = (np.clip(grey / top * 0.86, 0, 1) ** 1.15)[..., None]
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
