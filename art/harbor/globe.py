"""Текстуры планеты из снимков NASA (общественное достояние): день, облака за сутки, ночные огни.

1. Скачать в одну папку (все — с серверов nasa.gov):
   day.jpg    assets.science.nasa.gov/content/dam/science/esd/eo/images/bmng/bmng-topography-bathymetry/july/world.topo.bathy.200407.3x21600x10800.jpg
   night.jpg  assets.science.nasa.gov/content/dam/science/esd/eo/images/imagerecords/144000/144898/BlackMarble_2016_3km.jpg
   cloud.jpg  wvs.earthdata.nasa.gov/api/v1/snapshot?REQUEST=GetSnapshot&CRS=EPSG:4326&WRAP=DAY&FORMAT=image/jpeg&LAYERS=VIIRS_SNPP_CorrectedReflectance_TrueColor&TIME=<день>&BBOX=-50,-90,90,150&WIDTH=6144&HEIGHT=3584
2. Вырезать долготы −90…150 и широты 90…−50 в сырые кадры 7200×4200 rgb24 (ffmpeg crop, scale):
   day.raw, night.raw, cloud.raw.
3. Набросок кадра: <питон Blender> globe.py <папка> view cloud.raw
   Модели planet и planet_air: blender -b -P art/harbor/globe.py -- <папка> cloud.raw

Шапка сферы смотрит на камеру верхом (+Y): вправо на экране — +X, вверх — −Z. Развёртка — круг
«равные расстояния от середины», разрезан на четыре плитки, чтобы вблизи было резко.
"""

import math
import sys

import numpy as np

W, H, PER = 7200, 4200, 30.0
EDGE = math.radians(62)
CENTER = (30.0, 46.0)  # широта и долгота середины шапки
ROLL = math.radians(-24)  # на сколько север отклонён от «вверх» на экране
SUN = (-0.8, 0.62, -0.03)  # откуда солнце: вправо, вверх, к камере


def frame():
    lat, lon = map(math.radians, CENTER)
    out = np.array([math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat)])
    east = np.array([-math.sin(lon), math.cos(lon), 0.0])
    north = np.cross(out, east)
    c, s = math.cos(ROLL), math.sin(ROLL)
    return east * c + north * s, north * c - east * s, out


def load(folder, name):
    return np.memmap(f"{folder}/{name}", np.uint8, "r", shape=(H, W, 3))


def sample(img, x, y):
    """Билинейно, числа 0…1."""
    x, y = np.clip(x, 0, W - 1.001), np.clip(y, 0, H - 1.001)
    i, j = x.astype(np.int32), y.astype(np.int32)
    u, v = (x - i)[..., None].astype(np.float32), (y - j)[..., None].astype(np.float32)
    a = img[j, i] * (1 - u) + img[j, i + 1] * u
    b = img[j + 1, i] * (1 - u) + img[j + 1, i + 1] * u
    return (a * (1 - v) + b * v).astype(np.float32) / 255


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if t.ndim < np.ndim(a) or t.ndim == 2 else t
    return a * (1 - t) + b * t


def look(p, src):
    """p — точки единичной сферы в осях экрана (…×3). Цвет и высота облаков."""
    right, up, out = frame()
    q = p[..., 0:1] * right + p[..., 1:2] * up + p[..., 2:3] * out
    q = q.astype(np.float32)

    def where(v):
        lat = np.degrees(np.arcsin(np.clip(v[..., 2], -1, 1)))
        lon = np.degrees(np.arctan2(v[..., 1], v[..., 0]))
        lon = np.where(lon < -90, lon + 360, lon)
        return (lon + 90) * PER, (90 - lat) * PER

    sun = np.array(SUN) / np.linalg.norm(SUN)
    far = sun[0] * right + sun[1] * up + sun[2] * out
    x, y = where(q)
    day = sample(src["day"], x, y)
    lum = day.mean(-1)
    # Цвет: у снимка глухие тени и бледный песок, океан почти чёрный.
    sea = step(0.02, 0.16, day[..., 2] - day[..., 0]) * step(0.36, 0.2, day[..., 0])
    # Рельеф резче: каждая точка дальше уходит от среднего по округе (около четверти градуса).
    near = sum(sample(src["day"], x + a, y + b) for a, b in ((-7, 0), (7, 0), (0, -7), (0, 7), (-4, -4), (4, 4), (-4, 4), (4, -4))) / 8
    crisp = np.clip(day + (day - near) * 1.1, 0, 1)
    ground = np.clip((crisp - 0.045) * 1.2, 0, 1) ** 0.96
    ground = np.clip(ground.mean(-1, keepdims=True) + (ground - ground.mean(-1, keepdims=True)) * 1.28, 0, 1)
    water = np.clip(crisp * np.array([0.7, 0.98, 0.95], np.float32) + np.array([0.0, 0.01, 0.022], np.float32), 0, 1)
    c = mix(ground, water, sea)

    def cover(v):
        a, b = where(v)
        s = sample(src["cloud"], a, b)
        low = s.min(-1)
        return np.clip((low - 0.36) / 0.58, 0, 1) ** 0.95 * step(0.34, 0.5, low)

    cloud = cover(q)
    shade = cover(q + far * 0.0045)  # тень облака падает от солнца
    c = c * (1 - 0.5 * shade * (1 - cloud))[..., None]
    white = np.array([0.93, 0.955, 1.0], np.float32) * np.clip(0.62 + 0.42 * cloud + 1.1 * (cloud - shade), 0.5, 1.0)[..., None]
    c = mix(c, white, cloud * 0.97)

    high = (q @ far.astype(np.float32))
    lit = step(-0.04, 0.4, high)
    dusk = np.exp(-(((high - 0.07) / 0.085) ** 2))
    warm = c * np.array([1.25, 0.72, 0.45], np.float32)
    bright = mix(c, warm, dusk * 0.75) * lit[..., None]
    # Ночь: лунный свет на суше и облаках.
    moon = (c * 0.05 + lum[..., None] * 0.02) * np.array([0.6, 0.8, 1.4], np.float32) + np.array([0.002, 0.004, 0.012], np.float32)
    # Солнце в игре яркое: на полную силу облака выгорали бы добела.
    c = bright * 0.74 + moon * (1 - 0.7 * lit)[..., None]
    # Огни: у снимка синеватый фон, лампы тёплые.
    lamp = sample(src["night"], x, y)
    glow = np.clip((lamp[..., 0] - 0.12) / 0.8, 0, 1) ** 0.85
    glow = glow * step(0.13, -0.05, high) * (1 - 0.3 * cloud)
    tone = mix(np.array([1.0, 0.5, 0.14], np.float32) * np.ones_like(c), np.array([1.0, 0.86, 0.62], np.float32), step(0.35, 1.0, glow))
    c = np.clip(c + tone * (np.clip(glow * 1.5, 0, 1))[..., None], 0, 1)
    # Дымка у края диска.
    rim = step(0.68, 0.50, p[..., 2]) * lit
    c = mix(c, np.array([0.36, 0.6, 0.98], np.float32) * np.ones_like(c), rim * 0.42)
    return c, cloud * lit


def cap(u, v):
    """Развёртка 0…1 → точка сферы в осях экрана; v вниз."""
    a, b = (u - 0.5) * 2, (0.5 - v) * 2
    r = np.hypot(a, b)
    t = np.minimum(r, 1.45) * EDGE
    k = np.where(r > 1e-6, np.sin(t) / np.maximum(r, 1e-6), EDGE)
    return np.stack([a * k, b * k, np.cos(t)], -1)


def png(path, img):
    import struct
    import zlib

    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    if a.ndim == 2:
        a = a[..., None]
    h, w, n = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], 1).tobytes()

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    kind = {1: 0, 3: 2, 4: 6}[n]
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, kind, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def view(src, path, w=1100, h=550):
    """Кадр катсцены: та же камера, что в KrakenOrbit на середине пролёта."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    t = math.tan(math.radians(31))
    d = np.stack([(x / w * 2 - 1) * t * w / h + 0.03, (1 - y / h * 2) * t + 0.02, -np.ones_like(x)], -1)
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    mid, r = np.array([-138.0, -124.0, -276.0]), 207.0
    b = d @ mid
    disc = b * b - (mid @ mid - r * r)
    hit = disc > 0
    p = (d * (b - np.sqrt(np.maximum(disc, 0)))[..., None] - mid) / r
    out = -mid / np.linalg.norm(mid)
    right = np.cross(-out, [0, 1.0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(out, right)
    local = np.stack([p @ right, p @ up, p @ out], -1)
    local /= np.linalg.norm(local, axis=-1, keepdims=True)
    c, _ = look(local, src)
    png(path, np.where(hit[..., None], c, 0.01))


TILE, PAD, GRID = 2048, 6, 40


def bake(src, folder):
    """Четыре плитки: цвет и рельеф облаков. Огни — в цвете: светящуюся маску импорт Roblox портит."""
    for tile in range(4):
        n = TILE
        k = (np.arange(n, dtype=np.float32) - PAD) / (n - 1 - 2 * PAD) * 0.5
        u, v = np.meshgrid(k + 0.5 * (tile % 2), k + 0.5 * (tile // 2))
        rows = [look(cap(u[i : i + 256], v[i : i + 256]), src) for i in range(0, n, 256)]
        c, high = (np.concatenate([row[j] for row in rows]) for j in range(2))
        dy, dx = np.gradient(high * 2.2 + c.mean(-1) * 0.8)
        normal = np.stack([-dx, dy, np.ones_like(dx)], -1)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        half = lambda a: (a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4
        png(f"{folder}/t{tile}_c.png", c)
        png(f"{folder}/t{tile}_n.png", half(normal) * 0.5 + 0.5)
    png(f"{folder}/matte.png", np.array([0.0, 1.0, 0.0]) * np.ones((64, 64, 3)))
    # Сияние воздуха: вдоль — круг (0 — вправо, дальше вверх), поперёк — от края диска наружу.
    a = np.linspace(0, math.tau, 1024)[None]
    t = np.clip(np.linspace(1.15, -0.1, 128), 0, 1)[:, None]  # по краям запас: картинка не повторится
    sun = np.array(SUN) / np.linalg.norm(SUN)
    day = step(-0.25, 0.5, np.cos(a) * sun[0] + np.sin(a) * sun[1])
    fade = (1 - t) ** 3 * np.exp(-t * 3) * (0.1 + 0.9 * day)
    tint = np.array([0.32, 0.6, 1.0]) * np.ones((128, 1024, 3)) + np.exp(-t * 26)[..., None] * np.array([0.5, 0.33, 0.0])
    png(f"{folder}/air.png", np.concatenate([np.clip(tint, 0, 1), fade[..., None]], -1))


def build(folder):
    """Собирает planet (4 плитки) и planet_air (кольцо радиусом 40…44 лицом вверх) в models/*.glb."""
    import os

    import bpy

    here = os.path.dirname(os.path.abspath(__file__))
    sys.path.insert(0, here)
    import listing

    def cloth(name, color, normal=None, clear=False):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        t = m.node_tree
        skin = t.nodes["Principled BSDF"]
        skin.inputs["Roughness"].default_value = 0.8

        def image(path, data=False):
            node = t.nodes.new("ShaderNodeTexImage")
            node.image = bpy.data.images.load(f"{folder}/{path}")
            if not clear:  # больше 20 МБ Roblox не принимает
                node.image.file_format = "JPEG"
                node.image.save(filepath=f"{folder}/{path[:-4]}.jpg", quality=92)
                node.image = bpy.data.images.load(f"{folder}/{path[:-4]}.jpg")
            if data:
                node.image.colorspace_settings.name = "Non-Color"
            return node

        base = image(color)
        t.links.new(base.outputs["Color"], skin.inputs["Base Color"])
        if clear:
            t.links.new(base.outputs["Alpha"], skin.inputs["Alpha"])
        if normal:
            bump = t.nodes.new("ShaderNodeNormalMap")
            t.links.new(image(normal, True).outputs["Color"], bump.inputs["Color"])
            t.links.new(bump.outputs["Normal"], skin.inputs["Normal"])
            # Матовая целиком: без этой картинки солнце кладёт на ночную сторону серый блик.
            split = t.nodes.new("ShaderNodeSeparateColor")
            t.links.new(image("matte.png", True).outputs["Color"], split.inputs["Color"])
            t.links.new(split.outputs["Green"], skin.inputs["Roughness"])
            t.links.new(split.outputs["Blue"], skin.inputs["Metallic"])
        return m

    def mesh(name, points, uvs, faces, material):
        """Точки в осях Roblox, развёртка с v вниз."""
        data = bpy.data.meshes.new(name)
        data.from_pydata([(x, -z, y) for x, y, z in points], [], faces)
        layer = data.uv_layers.new()
        for loop in data.loops:
            u, v = uvs[loop.vertex_index]
            layer.data[loop.index].uv = (u, 1 - v)
        for f in data.polygons:
            f.use_smooth = True
        data.materials.append(material)
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        return obj

    def export(name, parts):
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        path = os.path.join(here, "models", f"{name}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True, export_image_format="AUTO",
            export_yup=True, export_apply=True, export_animations=False,
        )
        co = np.array([(v.co[0], v.co[2], -v.co[1]) for o in parts for v in o.data.vertices])
        lo, hi = co.min(0), co.max(0)
        info = {
            "category": "orbit",
            "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2],
            "triangles": sum(len(f.vertices) - 2 for o in parts for f in o.data.polygons),
        }
        listing.register(name, info)
        print("ГОТОВО", name, info, os.path.getsize(path) // 1024, "КБ", flush=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for tile in range(4):
        points, uvs, faces = [], [], []
        for j in range(GRID + 1):
            for i in range(GRID + 1):
                s, t = i / GRID, j / GRID
                u, v = s * 0.5 + 0.5 * (tile % 2), t * 0.5 + 0.5 * (tile // 2)
                x, y, z = cap(np.array(u), np.array(v))
                points.append((x * 40, z * 40, -y * 40))
                uvs.append(tuple((PAD + q * (TILE - 1 - 2 * PAD) + 0.5) / TILE for q in (s, t)))
        for j in range(GRID):
            for i in range(GRID):
                a = j * (GRID + 1) + i
                quad = (a, a + GRID + 1, a + GRID + 2, a + 1)
                if min(points[q][1] for q in quad) > 40 * math.cos(EDGE * 1.04):
                    faces.append(quad)
        used = sorted({q for f in faces for q in f})
        back = {q: n for n, q in enumerate(used)}
        parts.append(mesh(
            f"planet{tile}", [points[q] for q in used], [uvs[q] for q in used],
            [tuple(back[q] for q in f) for f in faces],
            cloth(f"planet{tile}", f"t{tile}_c.png", f"t{tile}_n.png"),
        ))
    export("planet", parts)
    points, uvs, faces, seg = [], [], [], 128
    for i in range(seg + 1):
        a = i / seg * math.tau
        for r, v in ((39.9, 0.92), (44.5, 0.12)):
            points.append((math.cos(a) * r, 0, -math.sin(a) * r))
            uvs.append((i / seg, v))
    faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(seg)]
    export("planet_air", [mesh("planet_air", points, uvs, faces, cloth("planet_air", "air.png", clear=True))])


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    folder = args[0]
    src = {"day": load(folder, "day.raw"), "night": load(folder, "night.raw")}
    if args[1] == "view":
        for name in args[2:]:
            src["cloud"] = load(folder, name)
            view(src, f"{folder}/view_{name[:-4]}.png")
    else:
        src["cloud"] = load(folder, args[1])
        bake(src, folder)
        build(folder)
