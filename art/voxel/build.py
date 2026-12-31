"""Собрать рыб из кубиков.

blender --background --factory-startup --python-exit-code 1 --python art/voxel/build.py -- sardine crab …

Кладёт art/voxel/out/<вид>.glb. Что у рыбы светится и сильно ли рассыпается хвост — looks.json.
«sardine:shoal» — лёгкая копия <вид>_shoal.glb для косяков в море: кубики крупнее, без серого тела.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import numpy as np  # noqa: E402
import voxkit as vk  # noqa: E402

LOOKS = json.load(open(os.path.join(HERE, "looks.json"), encoding="utf-8"))
OUT = os.path.join(HERE, "out")
BUDGET = 12000  # треугольников на рыбу без серой версии
SHOAL = 22  # кубиков в длину у рыбы из косяка: их в море семь десятков, и видно их издалека


def count(faces):
    return sum(len(f[0]) - 2 for f in faces)


def make(fish, shoal=False):
    look = LOOKS.get(fish, {})
    if shoal:
        look = {**look, "size": SHOAL, "scatter": 0}
    src = vk.Source(os.path.join(HERE, "..", "fish", fish, fish + ".glb"))
    n = look.get("size", 52)
    while True:
        raw, eyes, cube = src.grid(n)
        art = vk.shade(raw, eyes, look.get("colors", 11))
        glow = vk.hues(art, eyes, look.get("glow", []), look.get("sat", 0.5), look.get("value", 0.72))
        whole = art
        art, bits = vk.scatter(art, eyes, look.get("scatter", 0))
        full = vk.filled(art)
        air = vk.seen(full, max(1, round(n / 52)), round(3 * n / 52))
        body, shine, look_eyes = (
            vk.seam(src, vk.quads(art, own, air), cube) for own in (full & ~eyes & ~glow, glow, eyes)
        )
        body += vk.loose(bits[::2])
        shine += vk.loose(bits[1::2])
        tris = count(body) + count(shine) + count(look_eyes)
        if tris <= BUDGET or n <= 40:
            break
        n -= 2
    # Серое тело для мутаций: яркость рыбы без её цвета, самые тёмные места подняты.
    grey = art.copy()
    lum = np.nan_to_num(whole) @ np.array([0.3, 0.55, 0.15])
    top = np.percentile(lum[full & ~eyes], 92)
    grey[full] = (np.round(np.clip(0.6 + 0.4 * lum / top, 0, 1) * 14) / 14)[full][:, None]
    clay = vk.seam(src, vk.quads(grey, full & ~eyes, air), cube) + vk.loose([(a, np.full(3, 0.9), s) for a, _, s in bits])
    for old in src.meshes:
        old.name = old.data.name = "Smooth"
    objects = [
        vk.build(src, src.name + kind, faces, cube, kind == "Glow")
        for kind, faces in (("", body), ("Glow", shine), ("Eyes_", look_eyes), ("Clay", [] if shoal else clay))
    ]
    for old in src.meshes:
        bpy.data.objects.remove(old)
    mat = bpy.data.materials.new("Vox")
    for ob in objects:
        if ob:
            ob.name = ob.data.name = ob.name.replace("Eyes_", "Eyes")
            ob.data.materials.append(mat)
    for o in list(bpy.context.scene.objects):
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [src.rig, *[o for o in objects if o]]:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, fish + ("_shoal" if shoal else "") + ".glb"),
        use_selection=True,
        export_animations=False,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True,
    )
    print("VOX", fish, "cubes", n, "tris", tris, "body", count(body), "glow", count(shine), "eyes", count(look_eyes), "clay", count(clay))


names = sys.argv[sys.argv.index("--") + 1 :]
if "tile" in names:
    vk.tile_image(os.path.join(HERE, "tile.png"))
for one in names:
    if one != "tile":
        make(one.removesuffix(":shoal"), one.endswith(":shoal"))
