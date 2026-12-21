"""Ткань мишки: развёртка и три карты (цвет, рельеф, шероховатость), нарисованные кодом.

Каждая точка текстуры знает своё место на модели в размерах игры, поэтому швы, ворс,
румянец и подушечки задаются координатами на самом мишке, а не на развёртке.
"""

import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

SIZE = 2048
PASSES = 1  # 4 — сглаживание: каждую точку рисуем 4 раза с малым сдвигом и берём среднее
STRIP = SIZE // 16  # нижняя полоса: образцы ровных цветов и глаз
FLAT = ("Confetti", "EyeShine", "Lash", "Mouth")  # красятся одним цветом
SKIN = ("Body", "LidR", "LidL")


def rgb(hex_color):
    return np.array([int(hex_color[i : i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(color, other, k):
    return color + (other - color) * np.asarray(k, np.float32)[..., None]


def noise(p, seed=0):
    """Гладкий шум от -1 до 1 в точках p."""
    cell = np.floor(p).astype(np.int64)
    f = (p - cell).astype(np.float32)
    f = f * f * (3 - 2 * f)
    total = np.zeros(len(p), np.float32)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = (cell[:, 0] + dx) * 374761393 + (cell[:, 1] + dy) * 668265263
                h = (h + (cell[:, 2] + dz) * 2147483647 + seed * 974711) & 0xFFFFFFFF
                h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
                value = ((h ^ (h >> 16)) & 0xFFFF).astype(np.float32) / 32767.5 - 1
                wx = f[:, 0] if dx else 1 - f[:, 0]
                wy = f[:, 1] if dy else 1 - f[:, 1]
                wz = f[:, 2] if dz else 1 - f[:, 2]
                total += value * wx * wy * wz
    return total


def fleece(p, size, seed=0):
    """Мягкие завитки ворса от 0 до 1: тонкие изогнутые волоски размером 1/size."""
    bend = np.stack([noise(p * size * 0.35, seed + k) for k in (11, 12, 13)], 1) * 0.9
    return 1 - np.abs(noise(p * size + bend, seed)) * 1.6


def shade(mesh, extra, solid):
    """Мягкая тень в складках: доля неба, закрытая соседними частями, для каждой вершины.

    solid — какие грани отбрасывают тень: плоские нашивки и посыпка её не дают.
    """
    verts = [v.co.copy() for v in mesh.vertices]
    faces = [tuple(p.vertices) for p in mesh.polygons if solid[p.index]]
    base = len(verts)
    tree = BVHTree.FromPolygons(
        verts + [v.co.copy() for v in extra.vertices],
        faces + [tuple(i + base for i in p.vertices) for p in extra.polygons],
    )
    rays = []
    for i in range(40):
        z = math.sqrt((i + 0.5) / 40)
        a, r = i * 2.39996, math.sqrt(1 - z * z)
        rays.append((r * math.cos(a), r * math.sin(a), z))
    dark = np.zeros(base, np.float32)
    for v in mesh.vertices:
        n = v.normal
        right = n.orthogonal().normalized()
        up = n.cross(right)
        start = v.co + n * 0.015
        hits = 0.0
        for x, y, z in rays:
            far = tree.ray_cast(start, right * x + up * y + n * z, 0.45)[3]
            if far is not None:
                hits += 1 - far / 0.45
        dark[v.index] = hits / len(rays)
    return dark


def rasterize(uv, tris, corners, values):
    """Раскладывает значения вершин по точкам текстуры."""
    out = np.zeros((SIZE, SIZE, values.shape[1]), np.float32)
    owner = np.full((SIZE, SIZE), -1, np.int32)
    for index, (loops, verts) in enumerate(zip(tris, corners)):
        t = uv[loops] * SIZE - 0.5
        lo = np.maximum(np.floor(t.min(0)).astype(int), 0)
        hi = np.minimum(np.ceil(t.max(0)).astype(int), SIZE - 1)
        e1, e2 = t[1] - t[0], t[2] - t[0]
        area = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(area) < 1e-9:
            continue
        x = np.arange(lo[0], hi[0] + 1) - t[0, 0]
        y = (np.arange(lo[1], hi[1] + 1) - t[0, 1])[:, None]
        b = (x * e2[1] - y * e2[0]) / area
        c = (y * e1[0] - x * e1[1]) / area
        inside = (b >= -0.001) & (c >= -0.001) & (b + c <= 1.001)
        if not inside.any():
            continue
        iy, ix = np.nonzero(inside)
        w = np.stack([1 - b[iy, ix] - c[iy, ix], b[iy, ix], c[iy, ix]], 1)
        out[iy + lo[1], ix + lo[0]] = w @ values[verts]
        owner[iy + lo[1], ix + lo[0]] = index
    return out, owner


def seam(d, along, on):
    """Шов: канавка и короткие стежки в тон меха. Возвращает (глубина, стежок) от 0 до 1."""
    groove = np.exp(-((d / 0.013) ** 2)) * on
    beat = np.abs((along / 0.06) % 1 - 0.5) * 0.06
    thread = step(0.011, 0.006, beat) * step(0.024, 0.018, np.abs(d)) * on
    return groove, thread


def paint(names, part, p, n, dark, edge, info, colors):
    """Цвет, высота рельефа и шероховатость для точек модели."""
    count = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    side = np.where(x < 0, -1, 1)
    main, light = rgb(colors["Main"]), rgb(colors["Light"])
    thread_color = rgb("#FF8FB9")
    color = np.zeros((count, 3), np.float32)
    height = np.zeros(count, np.float32)
    rough = np.full(count, 0.85, np.float32)

    # Короткий плюшевый ворс: мелкие прядки сверху вниз и крупные «потёртости».
    strands = noise(p * (58, 58, 20), 1) * 0.6 + noise(p * (110, 110, 42), 2) * 0.4
    tufts = noise(p * (13, 13, 8), 3)
    fur = strands * 0.0026 + tufts * 0.0026  # при свете Roblox рельеф заметнее, чем в Blender
    tone = strands * 0.035 + tufts * 0.03 + noise(p * 2.6, 4) * 0.025

    which = {name: part == i for i, name in enumerate(names)}
    skin = np.zeros(count, bool)
    for name in SKIN:
        skin |= which[name]
    pale = ~skin & ~which["Nose"]
    color[skin], color[pale] = main, light
    height += fur
    height[pale] *= 0.75

    dark = np.where(which["LidR"] | which["LidL"], 0, dark)  # веки спрятаны в голове, тень там ложная

    # --- Розовый мех ---
    body = which["Body"]
    color = np.where(skin[:, None], mix(color, rgb("#FF9CC0"), step(0.1, 1, n[:, 2]) * 0.3), color)

    groove = np.zeros(count, np.float32)
    thread = np.zeros(count, np.float32)

    def sew(d, along, on):
        g, t = seam(d, along, on * body)
        np.maximum(groove, g, out=groove)
        np.maximum(thread, t, out=thread)

    sew(x, z, step(0.82, 0.9, z) * step(2.1, 2.0, z) * step(0.5, 0.6, n[:, 1]))  # спинка
    sew(x, z, step(2.1, 2.2, z) * step(0.1, 0.2, y))  # затылок
    sew(y - 0.02, z, step(0.2, 0.27, z) * step(1.0, 0.92, z) * step(0.35, 0.5, n[:, 0] * side)
        * (np.abs(x) < 0.85))
    for s, label in ((-1, "R"), (1, "L")):
        shoulder, elbow = info["arms"][label]
        along = np.array((elbow - shoulder).normalized(), np.float32)
        out = np.array((s * abs(along[2]), 0, abs(along[0])), np.float32)
        t = (p - np.array(shoulder, np.float32)) @ along
        sew(y - 0.04, t, step(0.04, 0.12, t) * step(0.74, 0.68, t) * step(0.35, 0.5, n @ out)
            * (side == s) * (z < 2.05))

    # Подушечки на ладошках и ступнях. Только снизу: на кончиках пальцев они похожи на когти.
    for paws, reach, size in ((info["feet"], 0.255, 0.052), (info["hands"], 0.16, 0.04)):
        for center, rot in paws.values():
            q = p - np.array(center, np.float32)
            lx, ly, facing = (q @ np.array(rot.col[0]), q @ np.array(rot.col[1]), n @ np.array(rot.col[2]))
            near = (np.abs(q @ np.array(rot.col[2])) < 0.24) & body
            for angle in (-38, 0, 38):
                a = math.radians(angle)
                bx, by = math.sin(a) * 0.85 * reach, math.cos(a) * reach
                r = np.hypot((lx - bx) / size, (ly - by) / (size * 1.15))
                bean = step(1.05, 0.93, r) * step(0.72, 0.86, facing) * near
                color = mix(color, light, bean)
                height += bean * 0.012 * np.sqrt(np.clip(1 - r * r * 0.8, 0, 1))
                ring = np.exp(-(((r - 1.08) / 0.14) ** 2)) * step(0.72, 0.86, facing) * near
                color = mix(color, main * 0.72, ring * 0.5)

    # Личико: румянец, бровки, ямка вокруг глаза и канавка вокруг мордочки.
    ahead = step(0.15, 0.45, -n[:, 1]) * skin * (z > 2.1)
    for s in (-1, 1):
        cx, cz = info["head"]((s * 0.64, 0, 2.03))
        blush = np.exp(-(((x - cx) / 0.15) ** 2 + ((z - cz) / 0.105) ** 2) ** 1.3)
        color = mix(color, rgb("#FF3D78"), blush * ahead * 0.62)
        (ex, _, ez), (rx, rz) = info["eyes"][s]
        r = np.hypot((x - ex) / rx, (z - ez) / rz)
        color = mix(color, rgb("#B8346F"), step(1.4, 1.0, r) * ahead * body * 0.22)
        bx, bz = info["head"]((s * 0.415, 0, 2.6))
        t = (x - bx) / 0.085
        brow = np.abs(z - (bz - 0.022 * t * t - 0.016 * t * s)) - 0.017 * np.sqrt(np.clip(1 - t * t * 0.75, 0, 1))
        brow = step(0.005, -0.005, brow) * step(1.06, 0.96, np.abs(t)) * ahead * body
        color = mix(color, rgb("#C23A74"), brow)
        height += brow * (0.007 + 0.003 * np.sin((x * s * 0.8 + z) * 420))
    mc, ms = info["muzzle"]
    r = np.sqrt((((p - np.array(mc)) / np.array(ms)) ** 2).sum(1))
    rim = np.exp(-(((r - 1.0) / 0.07) ** 2)) * body
    color = mix(color, main * 0.75, rim * 0.4)

    height = height * (1 - 0.8 * np.maximum(groove, thread)) - groove * 0.016 + thread * 0.011
    color = mix(color, rgb("#D04A84"), groove * 0.45)
    color = mix(color, thread_color, thread * 0.9)

    # --- Светлые детали ---
    muzzle = which["Muzzle"]
    color = mix(color, rgb("#FFE3EC"), muzzle * step(0.1, 0.9, -n[:, 1]) * 0.6)
    for s in (-1, 1):
        for fx, fz in ((0.235, 2.0), (0.3, 1.94), (0.25, 1.89)):
            cx, cz = info["head"]((s * fx, 0, fz))
            dot = step(0.0125, 0.0085, np.hypot(x - cx, z - cz)) * muzzle * (n[:, 1] < 0)
            color = mix(color, rgb("#E98BAF"), dot)
            height -= dot * 0.005
    for name in names:
        if name.startswith("EarInner"):
            ear = which[name]
            if ear.any():
                middle = p[ear].mean(0)
                r = np.hypot(x - middle[0], z - middle[2]) / 0.15
                color = mix(color, rgb("#FF9DBF"), step(1.1, 0.0, r) * ear * 0.55)
        if "Heart" in name:  # нашивка: строчка по краю
            on = which[name] & (edge[:, 0] > 0)
            turn = np.arctan2(edge[:, 2], edge[:, 1]) / (2 * math.pi)
            dashes = 34 if name.startswith("Belly") else 20
            beat = np.abs((turn * dashes) % 1 - 0.5)
            width = 0.035 if name.startswith("Belly") else 0.06
            line = np.abs(edge[:, 0] - 0.84)
            dash = step(width, width * 0.6, line) * step(0.36, 0.3, beat) * on
            ditch = np.exp(-((line / (width * 1.8)) ** 2)) * on
            height += dash * 0.008 - ditch * 0.007
            color = mix(color, rgb("#FF9CC0"), ditch * 0.45)
            color = mix(color, rgb("#F4699B"), dash)
            color = mix(color, rgb("#FFDCE8"), step(0.7, 0.0, edge[:, 0]) * on * 0.6)

    # --- Носик: гладкий леденец ---
    nose = which["Nose"]
    color[nose] = mix(np.tile(rgb("#7446D6"), (nose.sum(), 1)), rgb("#B48CFF"),
                      step(-0.3, 0.9, n[nose, 2]))
    height[nose] = 0
    tone[nose] = 0
    rough[nose] = 0.2

    color = color * (1.05 + tone)[:, None]
    depth = step(0.02, 0.62, dark)[:, None]
    color = color * (1 - depth * np.array([0.22, 0.44, 0.32], np.float32))
    rough[skin | pale] += (strands * 0.05)[skin | pale]
    return np.clip(color, 0, 1), height, np.clip(rough, 0.05, 1)


def spread(image, filled, steps=10):
    """Растягивает края кусочков наружу, чтобы на стыках не было тёмных линий."""
    image, filled = image.copy(), filled.copy()
    for _ in range(steps):
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(filled, shift, axis) & ~filled
            image[near] = np.roll(image, shift, axis)[near]
            filled |= near
    return image


def save(name, pixels, folder, plain):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width, height)
    if plain:
        image.colorspace_settings.name = "Non-Color"
    full = np.ones((height, width, 4), np.float32)
    full[..., :3] = pixels
    image.pixels.foreach_set(full.ravel())
    image.filepath_raw = f"{folder}/{name}.png"
    image.file_format = "PNG"
    image.save()
    return image


def dress(o, part_names, extra, info, colors, painter=None, title="Mishka"):
    """Разворачивает модель, рисует карты и надевает их одним материалом.

    painter — чем раскрасить другую модель (по умолчанию мишка), title — имя карт и материала.
    """
    me = o.data
    part = np.zeros(len(me.polygons), np.int32)
    me.attributes["part"].data.foreach_get("value", part)
    flat_parts = [i for i, name in enumerate(part_names) if name.startswith(FLAT) or name == "Eyes"]
    plain = np.isin(part, flat_parts)

    # Развёртка: ткань — на весь лист, ровные цвета — в образцы снизу.
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    me.polygons.foreach_set("select", ~plain)
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.0025, area_weight=0.3)
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = me.uv_layers["UVMap"]
    uv = np.zeros(len(me.loops) * 2, np.float32)
    layer.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    low = (STRIP + 8) / SIZE
    uv[:, 1] = low + uv[:, 1] * (1 - low)

    position = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", position)
    position = position.reshape(-1, 3)
    normal = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("normal", normal)
    normal = normal.reshape(-1, 3)
    names = sorted(colors)
    for poly in me.polygons:
        if not plain[poly.index]:
            continue
        name = part_names[part[poly.index]]
        for loop in poly.loop_indices:
            co = position[me.loops[loop].vertex_index]
            if name == "Eyes":
                (ex, _, ez), (rx, rz) = info["eyes"][-1 if co[0] < 0 else 1]
                a, b = np.clip([(co[0] - ex) / rx, (co[2] - ez) / rz], -1, 1) * 0.47 + 0.5
                uv[loop] = ((SIZE - STRIP + a * STRIP) / SIZE, b * STRIP / SIZE)
            else:
                key = info["flat"](name)
                uv[loop] = ((names.index(key) + 0.5) * 64 / SIZE, 32 / SIZE)
    layer.data.foreach_set("uv", uv.ravel())

    me.calc_loop_triangles()
    tri_poly = np.array([t.polygon_index for t in me.loop_triangles])
    keep = ~plain[tri_poly]
    tris = np.array([t.loops[:] for t in me.loop_triangles])[keep]
    corners = np.array([t.vertices[:] for t in me.loop_triangles])[keep]
    tri_part = part[tri_poly][keep]
    edge = np.zeros((len(me.vertices), 3), np.float32)
    for i, key in enumerate(("edge", "turn_x", "turn_y")):
        column = np.zeros(len(me.vertices), np.float32)
        if key in me.attributes:
            me.attributes[key].data.foreach_get("value", column)
        edge[:, i] = column
    shadeless = FLAT + info.get("shadeless", ())
    cast = [not (name.startswith(shadeless) or "Heart" in name) for name in part_names]
    dark = shade(me, extra, np.array(cast)[part])
    values = np.hstack([position, normal, dark[:, None], edge])
    field, owner = rasterize(uv, tris, corners, values)
    filled = owner >= 0

    def draw(field, owner, where):
        data = field[where]
        n = data[:, 3:6] / np.maximum(np.linalg.norm(data[:, 3:6], axis=1, keepdims=True), 1e-6)
        color, height, rough = (painter or paint)(part_names, tri_part[owner[where]], data[:, :3], n, data[:, 6],
                                                    data[:, 7:10], info, colors)
        return np.hstack([color, height[:, None], rough[:, None]]).astype(np.float32)

    if PASSES == 1:
        drawn = draw(field, owner, filled)
    else:
        total, times = np.zeros((SIZE, SIZE, 5), np.float32), np.zeros((SIZE, SIZE, 1), np.float32)
        for k in range(PASSES):
            shift = np.array([(k + 0.5) / PASSES - 0.5, ((k * 2 + 1) % (PASSES + 1)) / (PASSES + 1) - 0.4], np.float32)
            some, whose = rasterize(uv + shift / SIZE, tris, corners, values)
            where = filled & (whose >= 0)
            total[where] += draw(some, whose, where)
            times[where] += 1
        lost = filled & (times[..., 0] == 0)
        if lost.any():
            total[lost], times[lost] = draw(field, owner, lost), 1
        drawn = total[filled] / times[filled]
        del total, times
    color, height, rough = drawn[:, :3], drawn[:, 3], drawn[:, 4]

    # Высоту превращаем в наклон поверхности вдоль осей развёртки.
    tall = np.zeros((SIZE, SIZE), np.float32)
    tall[filled] = height
    place = field[..., :3]
    bump = np.zeros((SIZE, SIZE, 3), np.float32)
    for axis, channel in ((1, 0), (0, 1)):
        ahead, back = np.roll(place, -1, axis), np.roll(place, 1, axis)
        run = np.linalg.norm(ahead - back, axis=2)
        whole = filled & np.roll(filled, -1, axis) & np.roll(filled, 1, axis)
        usual = np.median(run[whole])
        whole &= (run > usual * 0.1) & (run < usual * 4)
        rise = np.roll(tall, -1, axis) - np.roll(tall, 1, axis)
        bump[..., channel][whole] = -rise[whole] / run[whole]
    bump = np.clip(bump, -1.2, 1.2)
    bump[..., 2] = 1
    bump /= np.linalg.norm(bump, axis=2, keepdims=True)

    sheet = np.tile(rgb(colors["Main"]), (SIZE, SIZE, 1))
    sheet[filled] = color
    gloss = np.full((SIZE, SIZE, 1), 0.85, np.float32)
    gloss[filled, 0] = rough
    sheet, gloss = spread(sheet, filled), spread(gloss, filled)
    bump = spread(bump, filled) * 0.5 + 0.5
    for i, name in enumerate(names):  # образцы ровных цветов
        cell = (slice(0, 64), slice(i * 64, i * 64 + 64))
        sheet[cell] = rgb(colors[name])
        gloss[cell] = 0.15 if name in ("Shine", "Eye") else 0.75 if name == "Mouth" else 0.4
    # Глаз: тёмный верх, снизу тёплое малиновое свечение и тонкий светлый ободок.
    at = (np.arange(STRIP) + 0.5) / STRIP * 2 - 1
    ex, ez = np.meshgrid(at / 0.94, at / 0.94)
    r = np.hypot(ex, ez)
    eye = np.tile(rgb("#220B1C"), (STRIP, STRIP, 1))
    glow = step(0.25, -0.85, ez) * step(0.98, 0.72, r)
    eye = mix(eye, rgb("#8E2C62"), glow)
    eye = mix(eye, rgb("#F0659F"), step(-0.3, -0.95, ez) * step(0.93, 0.7, r) * 0.75)
    eye = mix(eye, rgb("#220B1C"), step(0.5, 0.36, np.hypot(ex, ez - 0.06)))
    cell = (slice(0, STRIP), slice(SIZE - STRIP, SIZE))
    sheet[cell] = eye
    gloss[cell] = 0.08

    half = gloss.reshape(SIZE // 2, 2, SIZE // 2, 2, 1).mean((1, 3))
    orm = np.concatenate([np.ones_like(half), half, np.zeros_like(half)], 2)
    folder = bpy.app.tempdir
    maps = [
        save(title + "Color", sheet, folder, False),
        save(title + "Normal", bump, folder, True),
        save(title + "Rough", orm, folder, True),
    ]
    material = bpy.data.materials.new(title + "Fabric")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    bsdf = nodes["Principled BSDF"]
    color_node, normal_node, rough_node = (nodes.new("ShaderNodeTexImage") for _ in maps)
    for node, image in zip((color_node, normal_node, rough_node), maps):
        node.image = image
    links.new(color_node.outputs["Color"], bsdf.inputs["Base Color"])
    tilt = nodes.new("ShaderNodeNormalMap")
    links.new(normal_node.outputs["Color"], tilt.inputs["Color"])
    links.new(tilt.outputs["Normal"], bsdf.inputs["Normal"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(rough_node.outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
    links.new(split.outputs["Blue"], bsdf.inputs["Metallic"])
    me.materials.clear()
    me.materials.append(material)
    for name in ("part", "edge", "turn_x", "turn_y"):
        if name in me.attributes:
            me.attributes.remove(me.attributes[name])
    print("FABRIC заполнено", round(float(filled.mean()), 2), "точка", round(float(usual) / 2, 4))
