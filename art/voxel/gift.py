"""Подарки ×2 из кубиков: их ловят тапом, пока крючок идёт вниз и вверх (client/GiftCatch).

blender --background --factory-startup --python-exit-code 1 --python art/voxel/gift.py

Кладёт art/voxel/out/gift_luck.glb (вниз: удача) и gift_cash.glb (вверх: деньги). На каждом боку
«×2»; gift_luck_3 и gift_cash_3 — для удочек, у которых подарок ×3: коробка золотая. Крышка с лентой и бантом. Лента, бант и цифры — отдельная светящаяся сетка <Имя>Glow.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import numpy as np  # noqa: E402
import voxkit as vk  # noqa: E402

OUT = os.path.join(HERE, "out")
SIDE, BODY, LID, TALL = 20, 15, 4, 27  # кубиков: ширина, высота коробки, крышки и всего с бантом
UNIT = 1 / SIDE  # подарок шириной в студ, размер задаёт игра
TWO = [
    ".......#####..",
    "......##...##.",
    "##..##.....##.",
    ".####.....###.",
    "..##.....###..",
    ".####...###...",
    "##..##.##.....",
    "......##......",
    "......#######.",
]
THREE = [
    "......######..",
    "...........##.",
    "##..##.....##.",
    ".####......##.",
    "..##....####..",
    ".####......##.",
    "##..##.....##.",
    "...........##.",
    "......######..",
]
LOOKS = {
    "gift_luck": {"box": (0.62, 0.24, 0.96), "dark": (0.47, 0.15, 0.80), "lid": (0.78, 0.36, 1.0), "tape": (1.0, 0.80, 0.16)},
    "gift_cash": {"box": (0.16, 0.76, 0.30), "dark": (0.09, 0.58, 0.24), "lid": (0.36, 0.92, 0.40), "tape": (1.0, 0.80, 0.16)},
    "gift_luck_3": {"box": (1.0, 0.70, 0.10), "dark": (0.86, 0.48, 0.04), "lid": (1.0, 0.82, 0.24), "tape": (0.74, 0.30, 1.0), "art": THREE},
    "gift_cash_3": {"box": (1.0, 0.70, 0.10), "dark": (0.86, 0.48, 0.04), "lid": (1.0, 0.82, 0.24), "tape": (0.12, 0.86, 0.40), "art": THREE},
}


def grid(look):
    """Цвет каждого кубика (x, y, z) или NaN; второе — какие светятся."""
    paint = np.full((SIDE, SIDE, TALL, 3), np.nan)
    glow = np.zeros((SIDE, SIDE, TALL), bool)
    box, dark, lid, tape = (np.array(look[k]) for k in ("box", "dark", "lid", "tape"))
    paint[1:-1, 1:-1, :BODY] = box
    # Шахматка на боках: по ней видны кубики. Рёбра темнее, низ в тени.
    x, y, z = np.indices(glow.shape)
    paint[(~np.isnan(paint[..., 0])) & ((x // 2 + y // 2 + z // 2) % 2 == 0)] = box * 0.6 + dark * 0.4
    edge = ((x < 3) | (x > SIDE - 4)).astype(int) + ((y < 3) | (y > SIDE - 4)) + (z < 1)
    paint[(~np.isnan(paint[..., 0])) & (edge >= 2)] = dark
    # Крышка шире коробки на кубик.
    paint[:, :, BODY : BODY + LID] = lid
    paint[:, :, BODY] = lid * 0.75
    top = BODY + LID - 1
    # Лента крест-накрест по крышке, спускается по её бокам.
    half = SIDE // 2
    for a, b in ((slice(half - 2, half + 2), slice(None)), (slice(None), slice(half - 2, half + 2))):
        paint[a, b, BODY : top + 1] = tape
        glow[a, b, BODY : top + 1] = True
    # Бант: две петли, узел и хвостики.
    c = half - 0.5
    u, v, w = x - c, y - c, z - top
    for sign in (-1, 1):
        ring = ((np.abs(u) - 5.2) / 4.6) ** 2 + ((w - 4.2) / 3.4) ** 2
        loop = (ring < 1) & (ring > 0.24) & (np.abs(v) < 2.1) & (u * sign > 0) & (w > 0)
        paint[loop], glow[loop] = tape, True
        shade = loop & (np.abs(v) < 1.1) & (ring > 0.62)
        paint[shade] = tape * np.array([1, 0.86, 0.6])
    knot = (np.abs(u) < 2.1) & (np.abs(v) < 2.6) & (w > 0) & (w < 5)
    paint[knot], glow[knot] = tape * np.array([1, 0.9, 0.7]), True
    # Число на четырёх боках: читается слева направо, если смотреть снаружи.
    art = look.get("art", TWO)
    high, wide = len(art), len(art[0])
    for row, line in enumerate(art):
        for col, dot in enumerate(line):
            if dot != "#":
                continue
            h = 3 + (high - 1 - row)
            i = (SIDE - wide) // 2 + col
            for at in ((i, 1), (SIDE - 2, i), (SIDE - 1 - i, SIDE - 2), (1, SIDE - 1 - i)):
                paint[at[0], at[1], h] = (1, 1, 1)
                glow[at[0], at[1], h] = True
    return paint, glow


def mesh(name, faces, neon):
    points, index, polys = [], {}, []
    for corners, _, _ in faces:
        ring = []
        for c in corners:
            k = tuple(c)
            if k not in index:
                index[k] = len(points)
                points.append(((c[0] - SIDE / 2) * UNIT, (c[1] - SIDE / 2) * UNIT, (c[2] - TALL / 2) * UNIT))
            ring.append(index[k])
        polys.append(ring)
    me = bpy.data.meshes.new(name)
    me.from_pydata(points, [], polys)
    colors = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    c = np.ones((len(faces) * 4, 4))
    paint = np.array([f[2] for f in faces])
    c[:, :3] = np.repeat(paint**1.4 if neon else paint, 4, 0)
    colors.data.foreach_set("color", c.ravel())
    me.color_attributes.render_color_index = 0
    me.uv_layers.new(name="UV").data.foreach_set("uv", np.array([p for f in faces for p in f[1]], float).ravel())
    me.materials.append(bpy.data.materials.new("Vox"))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


os.makedirs(OUT, exist_ok=True)
for name, look in LOOKS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint, glow = grid(look)
    air = np.isnan(paint[..., 0])
    title = "".join(p.title() for p in name.split("_"))
    body = vk.quads(paint, ~air & ~glow, air, 20)
    shine = vk.quads(paint, glow, air, 20)
    mesh(title, body, False)
    mesh(title + "Glow", shine, True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"),
        use_selection=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True,
    )
    print("GIFT", name, "tris", 2 * (len(body) + len(shine)), "high", TALL * UNIT)
