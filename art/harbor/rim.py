"""Логово Кракена: каменный обод с песком, лепестки люка и замок.

Обод — одна четверть круга, в игре их четыре: так на камень хватает мелкой фактуры. Высота, цвет,
шероховатость и металл считаются для каждой точки картинки сразу, без запекания.

/opt/homebrew/bin/blender -b -P art/harbor/rim.py -- den_rim den_collar den_petal den_lock
y = 0 — верх стекла люка. Угол растёт от +X к +Z.
"""

import json
import math
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lagoon import HERE, blur, cells, chance, fast, fractal, noise, smooth  # noqa: E402

QUARTER = math.pi / 2
SAND = np.array((0.885, 0.785, 0.605))  # подогнан по снимкам к песку пляжа
NAVY, BRASS, STEEL = np.array((0.07, 0.125, 0.30)), np.array((0.83, 0.63, 0.26)), np.array((0.47, 0.49, 0.52))


def mix(a, b, k):
    k = np.clip(k, 0, 1)
    return a + (b - a) * (k[..., None] if np.ndim(a) > np.ndim(k) or np.ndim(b) > np.ndim(k) else k)


def rise(x, k):
    """Мягкий максимум: песок подходит к камню без ступеньки."""
    return np.maximum(x, k) + 0.006 * np.exp(-np.abs(x - k) / 0.012)


# --- Обод: функция от радиуса q и доли четверти u ---------------------------------------------


class Ring:
    def __init__(self, rows, top, metal, lamps, dust, drift, seed):
        self.rows, self.top, self.metal, self.lamps = rows, top, metal, lamps
        self.dust, self.drift, self.seed = dust, drift, seed
        self.mid = (rows[0][0] + rows[-1][1]) / 2

    def p(self, q, u, freq, z=0.5):
        """Точка для шума: freq — волн на студ; узор сходится на стыке четвертей."""
        n = max(1, round(self.mid * QUARTER * freq))
        return np.stack([u * n, q * freq, np.full_like(q, z)], -1), (n, 4096, 4096)

    def f(self, q, u, freq, octaves, salt, gain=0.55):
        p, wrap = self.p(q, u, freq)
        return fractal(p, octaves, self.seed + salt, wrap, gain)

    def stones(self, q, u):
        """Верх камней без песка, до ближнего шва, случайные числа камня."""
        s = self.seed
        # Швы неровные: крупная волна и мелкие сколы.
        wob = self.f(q, u, 0.7, 2, 1) * 0.09 + self.f(q, u, 3.2, 3, 2) * 0.05
        qq, h = q + wob, np.full_like(q, -9.0)
        seam, luck, luck2 = np.full_like(q, 9.0), np.zeros_like(q), np.zeros_like(q)
        for r, (r0, r1, count) in enumerate(self.rows):
            cuts = np.array([(k + 0.22 * (chance(np.array([k, r, 3]), s) - 0.5) * 2 + 0.5 * (r % 2)) / count for k in range(count)])
            t = np.mod(u + (self.f(q, u, 0.9, 2, 20 + r) * 0.08 + self.f(q, u, 3.4, 3, 24 + r) * 0.045) / (q * QUARTER) - cuts[0], 1.0)
            c = np.append(cuts - cuts[0], 1.0)
            k = np.clip(np.searchsorted(c, t, "right") - 1, 0, count - 1)
            arc = q * QUARTER
            side = np.minimum(t - c[k], c[k + 1] - t) * arc
            along = np.minimum(qq - r0, r1 - qq)
            # Скруглённые углы: у углов шов шире.
            d = -np.hypot(np.minimum(side - 0.2, 0), np.minimum(along - 0.2, 0)) + np.minimum(0.2, np.maximum(0, np.minimum(side, along)))
            here = (qq >= r0) & (qq < r1)
            key = np.stack([k, np.full_like(k, r), np.full_like(k, 7)], -1)
            a, b, e = chance(key, s), chance(key, s + 1), chance(key, s + 2)
            tilt = (a - 0.5) * 0.05 * (t - (c[k] + c[k + 1]) / 2) * arc + (b - 0.5) * 0.045 * (q - (r0 + r1) / 2)
            one = self.top(q) + (e - 0.6) * 0.075 + tilt
            h, seam = np.where(here, one, h), np.where(here, d, seam)
            luck, luck2 = np.where(here, a, luck), np.where(here, b, luck2)
        seam = np.where(h < -8, -0.5, seam)
        # Кромки обиты: где шире, где уже.
        worn = 0.1 + 0.16 * smooth(-0.1, 0.5, self.f(q, u, 1.6, 3, 5))
        h = h - 0.13 * (1 - np.clip(seam / worn, 0, 1)) ** 2 - 0.42 * smooth(0.035, -0.03, seam)
        # Порода: пласты, рваная корка, оспины и трещины.
        coarse, fine = self.f(q, u, 0.8, 5, 6), self.f(q, u, 5.0, 5, 7, 0.62)
        crust = 1 - np.abs(self.f(q, u, 2.3, 5, 8)) * 2
        pits = smooth(0.4, 0.75, self.f(q, u, 7.0, 2, 9))
        p, wrap = self.p(q, u, 0.85)
        p[..., :2] += np.stack([self.f(q, u, 1.4, 3, 10), self.f(q, u, 1.4, 3, 11)], -1) * 0.35
        d1, d2, _, _ = cells(p, s + 12, wrap)
        crack = smooth(0.055, 0.0, d2 - d1) * smooth(0.52, 0.62, luck2) * smooth(-0.25, 0.1, self.f(q, u, 0.5, 2, 13))
        flake = np.floor((coarse + 1.2) * 4 + fine * 0.5) / 4  # слоистые сколы ступеньками
        h = h + flake * 0.028 + fine * 0.016 + crust * 0.02 - pits * 0.03 - crack * 0.075
        return h, seam, luck, luck2, dict(coarse=coarse, fine=fine, crust=crust, pits=pits, crack=crack)

    def paint(self, q, u):
        stone, seam, luck, luck2, k = self.stones(q, u)
        lump, soft = self.f(q, u, 0.32, 3, 30), self.f(q, u, 0.9, 4, 31)
        ripple = np.sin((q * 5.2 + self.f(q, u, 0.45, 3, 32) * 5)) * smooth(-0.2, 0.4, lump)
        grain = self.f(q, u, 14, 2, 33, 0.8)
        # Песок: всегда в швах, языками — на плитах, к краю сплошь.
        edge = smooth(self.drift[0], self.drift[1], q + lump * 1.7 + soft * 0.5)
        sand = self.top(q) - 0.125 + 0.05 * soft + 0.13 * smooth(0.0, 0.6, lump + 0.25 * soft) + self.dust * edge
        sand = sand + ripple * 0.012 * smooth(0, 0.5, edge + lump) + grain * 0.004
        h = rise(stone, sand)
        cover = smooth(-0.012, 0.02, sand - stone)
        # Присыпка: отдельные песчинки, гуще рядом с наносом и в ямках.
        speck = self.f(q, u, 22, 2, 34, 0.9)
        near = smooth(-0.13, 0.0, sand - stone) * 0.75 + 0.35 * smooth(0.1, 0.6, soft) + 0.4 * k["pits"]
        dusty = np.clip(near * 1.15 + speck * 0.75 - 0.35, 0, 1) * 0.85
        # Три породы: сизый сланец, тёплый известняк, тёмный базальт.
        tone = np.where((luck < 0.45)[..., None], np.array((0.43, 0.44, 0.455)), np.where((luck < 0.8)[..., None], np.array((0.54, 0.495, 0.425)), np.array((0.33, 0.335, 0.345))))
        c = tone * (0.86 + 0.3 * luck2)[..., None]
        c = mix(c, np.array((0.56, 0.44, 0.29)), 0.4 * smooth(0.15, 0.6, self.f(q, u, 0.5, 4, 40)))  # охра
        c = mix(c, np.array((0.63, 0.63, 0.6)), 0.4 * smooth(0.25, 0.6, self.f(q, u, 1.1, 5, 41, 0.62)))  # соль
        lichen = smooth(0.42, 0.58, self.f(q, u, 1.3, 5, 42, 0.62)) * smooth(0.1, 0.25, seam)
        c = mix(c, np.array((0.47, 0.5, 0.27)), 0.5 * lichen)
        c = c * (0.94 + 0.34 * k["fine"] + 0.14 * k["crust"])[..., None] * (1 - 0.35 * k["pits"] - 0.6 * k["crack"])[..., None]
        c = mix(c, c * 1.35 + 0.04, 0.6 * smooth(0.0, 0.12, seam) * smooth(0.3, 0.14, seam))  # обитая кромка светлее
        s = SAND * (1 + 0.05 * soft + 0.09 * grain + 0.04 * ripple)[..., None]
        c = mix(c, s * 0.97, dusty)
        c = mix(c, s, cover)
        rough = mix(mix(0.72 + 0.1 * k["fine"], np.float64(0.95), dusty), np.float64(1.0), cover)
        metal = np.zeros_like(q)
        for piece in (self.band, self.frames):
            h, c, rough, metal = piece(q, u, h, c, rough, metal, soft, speck)
        return h, c, rough, metal

    def aged(self, q, u, color, seam, amount=1.0):
        """Старый металл: царапины, потёртые кромки, тёмный налёт в углах."""
        a, b = self.f(q, u, 1.2, 5, 50, 0.6), self.f(q, u, 6, 4, 51, 0.6)
        c = color * (0.9 + 0.22 * a + 0.12 * b)[..., None]
        c = mix(c, color * 0.35 + 0.02, 0.8 * amount * smooth(0.09, 0.0, seam + b * 0.04))
        c = mix(c, np.array((0.3, 0.42, 0.36)), 0.5 * amount * smooth(0.3, 0.6, a))
        return c, np.clip(0.36 + 0.25 * a + 0.12 * b, 0.2, 0.9)

    def band(self, q, u, h, c, rough, metal, soft, speck):
        if not self.metal:
            return h, c, rough, metal
        yq = np.array([(14.75, -0.06), (14.82, 0.05), (14.95, 0.1), (15.2, 0.1), (15.28, 0.035), (15.38, 0.06), (16.78, 0.06), (16.86, 0.03), (16.95, 0.12), (17.2, 0.12), (17.3, 0.0)])
        on = q < 17.3
        y = np.interp(q, yq[:, 0], yq[:, 1])
        count = 12
        t = np.mod(u * count + 0.5, 1) - 0.5
        big = np.where(np.mod(np.floor(u * count + 0.5), 3) == 0, 0.3, 0.2)
        d = np.hypot(q - 16.08, t * QUARTER / count * q)
        dome = np.sqrt(np.clip(1 - (d / big) ** 2, 0, 1)) * big * 0.42
        groove = smooth(0.07, 0.0, np.abs(d - big - 0.05))
        # Стыки секций обруча.
        joint = smooth(0.035, 0.0, np.abs(np.mod(u * 4 + 0.375, 1) - 0.5) * QUARTER / 4 * q) * (q > 15.3) * (q < 16.9)
        trim = (q < 15.28) | (q > 16.86)
        edge = np.minimum(np.abs(q - 15.28), np.abs(q - 16.86))
        edge = np.where(trim, np.minimum(edge, np.abs(q - 17.28)), np.minimum(edge, np.abs(d - big)))
        brass, r1 = self.aged(q, u, BRASS, edge)
        navy, r2 = self.aged(q, u, NAVY, edge, 0.5)
        chip = smooth(0.34, 0.42, self.f(q, u, 1.7, 5, 52, 0.62)) * (~trim)  # краска облупилась
        navy = mix(navy, STEEL * 0.75, chip)
        gold = trim | (d < big)
        col = np.where(gold[..., None], brass, navy) * (1 - 0.5 * groove - 0.6 * joint)[..., None]
        dust = np.clip(smooth(0.05, 0.6, soft) * 0.9 + speck * 0.6 - 0.35, 0, 1) * 0.7 + 0.5 * smooth(0.12, 0.0, 17.3 - q)
        col = mix(col, SAND, dust)
        y = y + dome - 0.02 * groove - 0.03 * joint + 0.004 * self.f(q, u, 3, 3, 53)
        m = np.where(gold, 0.85, 0.35 + 0.5 * chip) * (1 - np.clip(dust, 0, 1))
        r = mix(np.where(gold, r1, r2), np.float64(0.95), dust)
        return np.where(on, y, h), np.where(on[..., None], col, c), np.where(on, r, rough), np.where(on, m, metal)

    def frames(self, q, u, h, c, rough, metal, soft, speck):
        if not self.lamps:
            return h, c, rough, metal
        # Две оправы светильников на четверть (стёкла ставит игра).
        t = (np.mod(u * 2, 1) - 0.5) * QUARTER / 2 * q
        a, b = np.abs(q - 18.8), np.abs(t)
        d = np.maximum(a - 0.56, b - 1.22)
        inner = np.maximum(a - 0.3, b - 0.97)
        y = self.top(q) + 0.09 * smooth(0.0, -0.09, d) - 0.1 * smooth(0.02, -0.03, inner)
        for sa in (-1, 1):
            for sb in (-1, 1):
                k = np.hypot(q - 18.8 - sa * 0.43, t - sb * 1.09)
                y = y + 0.05 * np.sqrt(np.clip(1 - (k / 0.085) ** 2, 0, 1))
        brass, r = self.aged(q, u, BRASS, np.minimum(-d, np.abs(inner)))
        brass = np.where((inner < 0)[..., None], np.array((0.03, 0.1, 0.12)), brass)
        dust = np.clip(smooth(0.1, 0.7, soft) * 0.8 + speck * 0.6 - 0.4, 0, 1) * 0.7
        on = d < 0
        shade = smooth(0.3, 0.0, d) * (d > 0)
        c = c * (1 - 0.45 * shade)[..., None]
        return (np.where(on, y, h), np.where(on[..., None], mix(brass, SAND, dust), c), np.where(on, mix(r, np.float64(0.95), dust), rough), np.where(on, 0.85 * (1 - dust), metal))


# --- Сохранение -------------------------------------------------------------------------------


def picture(name, a, data=True):
    h, w = a.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    full = np.ones((h, w, 4), np.float32)
    full[..., :3] = np.clip(a, 0, 1)
    img.pixels.foreach_set(full.ravel())  # строка 0 — v = 0
    img.pack()
    return img


def softer(a, r, wrap):
    """Размытие; по v край не заворачиваем."""
    pad = min(a.shape[0], int(r * 4) + 2)
    b = np.pad(a, ((pad, pad), (0, 0) if wrap else (pad, pad)), "edge")
    b = blur(b, r)
    return b[pad:-pad] if wrap else b[pad:-pad, pad:-pad]


def material(name, h, c, rough, metal, du, dv, wrap, coarse):
    """h — высоты в студах, du и dv — студов в пикселе. coarse — что уже есть в самой сетке (пикс.)."""
    detail = h - softer(h, coarse, wrap) * 0.75
    gx = (np.roll(detail, -1, 1) - np.roll(detail, 1, 1)) / (2 * du)
    gy = np.gradient(detail, axis=0) / dv
    if not wrap:
        gx[:, 0] = gx[:, -1] = 0
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    cave = sum(np.clip(softer(h, r, wrap) - h, 0, 0.3) * k for r, k in ((3, 3.0), (10, 2.6), (30, 1.6)))
    light = np.clip((c.min(-1) - 0.42) / 0.12, 0, 1)  # песок рассеивает свет: ямки в нём бледнее
    c = c * (1 - np.clip(cave, 0, 0.72) * (1 - 0.6 * light))[..., None]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t, link = m.node_tree.nodes, m.node_tree.links.new
    b = t["Principled BSDF"]
    one, two, three = t.new("ShaderNodeTexImage"), t.new("ShaderNodeTexImage"), t.new("ShaderNodeTexImage")
    one.image = picture(name + "_color", c, False)
    two.image = picture(name + "_normal", n * 0.5 + 0.5)
    three.image = picture(name + "_orm", np.stack([1 - np.clip(cave, 0, 0.7), rough, metal], -1))
    bump, split = t.new("ShaderNodeNormalMap"), t.new("ShaderNodeSeparateColor")
    link(one.outputs[0], b.inputs["Base Color"]), link(two.outputs[0], bump.inputs["Color"]), link(bump.outputs[0], b.inputs["Normal"])
    link(three.outputs[0], split.inputs[0]), link(split.outputs[1], b.inputs["Roughness"]), link(split.outputs[2], b.inputs["Metallic"])
    return m


def build(name, verts, faces, uv, mat, category="nature"):
    """verts — координаты игры; грани — против часовой стрелки, если смотреть снаружи."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([(x, -z, y) for x, y, z in verts], [], faces)
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.array(uv)[[l.vertex_index for l in me.loops]].ravel())
    me.materials.append(mat)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(50))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "models", name + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_image_format="AUTO")
    v = np.array(verts)
    lo, hi = v.min(0), v.max(0)
    path = os.path.join(HERE, "models", "manifest.json")
    with open(path) as f:
        data = json.load(f)
    data[name] = {"category": category, "size": [round(float(x), 3) for x in hi - lo], "center": [round(float(x), 3) for x in (hi + lo) / 2]}
    with open(path, "w") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    print("ROCK", name, sum(len(f) - 2 for f in faces), lo.round(2), hi.round(2))
    return o


def grid(rows, cols, start=0):
    """Квадраты сетки; строки идут наружу, столбцы — по росту угла."""
    return [(start + i * cols + j, start + i * cols + j + 1, start + (i + 1) * cols + j + 1, start + (i + 1) * cols + j) for i in range(rows - 1) for j in range(cols - 1)]


def shot(name, copies, eye, at, lens=35, extra=None):
    s = bpy.context.scene
    s.render.engine, s.cycles.samples = "CYCLES", 32
    fast()
    for o, count in copies:
        for k in range(1, count):
            c = o.copy()
            c.rotation_euler = (0, 0, -k * 2 * math.pi / count)
            s.collection.objects.link(c)
    if extra is not None:
        bpy.ops.mesh.primitive_plane_add(size=160, location=(0, 0, extra))
        m = bpy.data.materials.new("beach")
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*(SAND**2.2), 1)
        bpy.context.object.data.materials.append(m)
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.7, 0.95, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    bpy.ops.object.light_add(type="SUN", rotation=(0.8, 0.25, 0.7))
    bpy.context.object.data.energy, bpy.context.object.data.angle = 3.2, 0.02
    bpy.ops.object.camera_add(location=eye)
    cam = bpy.context.object
    from mathutils import Vector

    cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    s.camera = cam
    s.view_settings.view_transform = "Standard"
    s.render.resolution_x, s.render.resolution_y = 1400, 800
    s.render.image_settings.file_format = "JPEG"
    s.render.filepath = os.path.join(HERE, "renders", name + ".jpg")
    bpy.ops.render.render(write_still=True)


def ring(name, r, q0, q1, radii, cols, size, skirt, view):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    w, tall = size
    # Середины пикселей: стык четвертей сходится точно.
    u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(tall) + 0.5) / tall)
    q = q0 + v * (q1 - q0)
    # Каждая точка считается сама по себе, поэтому делим картинку между ядрами.
    with ThreadPoolExecutor(8) as pool:
        parts = list(pool.map(lambda a: r.paint(*a), zip(np.array_split(q, 24), np.array_split(u, 24))))
    h, c, rough, metal = (np.concatenate(one) for one in zip(*parts))
    mid = (q0 + q1) / 2
    mat = material(name, h, c, rough, metal, mid * QUARTER / w, (q1 - q0) / tall, True, w / cols * 0.6)
    smoothed = softer(h, w / cols * 0.45, True)
    exact = h
    radii = np.array(radii)
    su, sq = np.meshgrid(np.linspace(0, 1, cols), radii)
    fx, fy = np.mod(su * w - 0.5, w), np.clip((sq - q0) / (q1 - q0) * tall - 0.5, 0, tall - 1.001)
    ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
    ax, ay = fx - ix, fy - iy
    lift = np.where((sq < 17.32) & r.metal, 1.0, 0.0)
    y = 0
    for a, k in ((smoothed, 1 - lift), (exact, lift)):
        y = y + k * ((a[iy, ix % w] * (1 - ax) + a[iy, (ix + 1) % w] * ax) * (1 - ay) + (a[iy + 1, ix % w] * (1 - ax) + a[iy + 1, (ix + 1) % w] * ax) * ay)
    y[:, -1] = y[:, 0]
    ang = su * QUARTER
    verts = np.stack([np.cos(ang) * sq, y, np.sin(ang) * sq], -1).reshape(-1, 3).tolist()
    uv = np.stack([su, (sq - q0) / (q1 - q0)], -1).reshape(-1, 2).tolist()
    faces = grid(len(radii), cols)
    # Юбка вниз с обеих сторон.
    for row, low, flip in ((0, skirt[0], False), (len(radii) - 1, skirt[1], True)):
        base = len(verts)
        for j in range(cols):
            x, _, z = verts[row * cols + j]
            verts.append([x, low, z]), uv.append([uv[row * cols + j][0], 0.004 if row == 0 else 0.996])
        for j in range(cols - 1):
            f = (row * cols + j, row * cols + j + 1, base + j + 1, base + j)
            faces.append(f if flip else tuple(reversed(f)))
    o = build(name, verts, faces, uv, mat)
    shot(name, [(o, 4)], *view)


def den_rim():
    # Край уходит под песок пляжа: кромки модели не видно.
    top = lambda q: 0.03 - 0.65 * np.clip((q - 17.2) / 7.4, 0, 1) - 0.75 * smooth(23.0, 25.4, q)
    r = Ring([(17.3, 20.2, 7), (20.2, 22.8, 9), (22.8, 25.0, 11)], top, True, True, 0.19, (21.5, 25.3), 5)
    radii = [14.75, 14.82, 14.95, 15.2, 15.28, 15.38, 15.6, 15.78, 15.93, 16.08, 16.23, 16.38, 16.56, 16.78, 16.86, 16.95, 17.2, 17.3]
    radii += list(np.linspace(17.42, 25.4, 48))
    ring("den_rim", r, 14.75, 25.4, radii, 113, (2048, 768), (-1.7, -1.5), ((4, -31, 13), (3, -14, 0), 34, -0.35))


def den_collar():
    """Скат вокруг площадки появления — та же кладка."""
    top = lambda q: 0.37 - 0.5 * np.clip((q - 5.3) / 3.1, 0, 1) - 0.4 * smooth(8.0, 8.7, q)
    r = Ring([(5.2, 6.8, 5), (6.8, 8.45, 7)], top, False, False, 0.17, (6.9, 8.6), 9)
    ring("den_collar", r, 5.2, 8.7, list(np.linspace(5.2, 8.7, 27)), 57, (1024, 384), (-0.6, -0.8), ((2, -13, 6.5), (1, -4, 0), 34, 0.02))


# --- Люк --------------------------------------------------------------------------------------

HALF = math.pi / 8  # половина лепестка
INNER, OUTER = 2.0, 14.72


def paint_metal(x, z, seam, gold, salt):
    p = np.stack([x, z, np.full_like(x, 0.5)], -1)
    a, b = fractal(p * 0.9, 5, salt, None, 0.6), fractal(p * 6, 4, salt + 9, None, 0.6)
    brush = noise(np.stack([x * 2.0, z * 30, 0 * x], -1), salt + 3) * 0.5
    chip = smooth(0.3, 0.38, fractal(p * 1.5 + 7, 5, salt + 5, None, 0.62)) * ~gold
    navy = mix(NAVY * (0.92 + 0.3 * a + 0.1 * b + 0.08 * brush)[..., None], STEEL * 0.75, chip)
    brass = BRASS * (0.92 + 0.25 * a + 0.1 * b + 0.1 * brush)[..., None]
    brass = mix(brass, np.array((0.3, 0.42, 0.36)), 0.45 * smooth(0.32, 0.6, a))
    c = np.where(gold[..., None], brass, navy)
    c = mix(c, c * 0.3, 0.8 * smooth(0.06, 0.0, seam + b * 0.02))
    metal = np.where(gold, 0.85, 0.3 + 0.55 * chip)
    return c, np.clip(0.34 + 0.2 * a + 0.1 * b, 0.2, 0.9), metal, chip


def den_petal():
    """Лепесток люка: восьмая часть круга вдоль +X. Рама; стекло в неё вставляет игра."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    x0, x1, z1 = 1.6, 15.0, 5.9
    w, tall = 1024, 1024
    side = lambda x, z: np.hypot(x, z) * np.sin(np.clip(HALF - np.abs(np.arctan2(z, x)), -1, 1))
    BAR, RIB, HUB, ARC = 0.52, (8.3, 9.0), 3.3, 13.75

    def frame(x, z):
        """Насколько точка внутри рамы: больше нуля — металл."""
        q, d = np.hypot(x, z), side(x, z)
        bar = np.minimum(d, BAR - d)
        rib = np.minimum(q - RIB[0], RIB[1] - q)
        arc = np.minimum(q - ARC, OUTER - q)
        hub = np.minimum(q - INNER, HUB - q)
        return np.maximum.reduce([bar, np.minimum(rib, d), np.minimum(arc, d), np.minimum(hub, d)]), q, d

    def height(x, z):
        e, q, d = frame(x, z)
        y = 0.05 * smooth(0.0, 0.07, e) - 0.05 + 0.05 * smooth(0.13, 0.17, e) * smooth(0.0, 0.2, e)
        for k in range(9):  # заклёпки вдоль боков
            qq = 4.1 + k * 1.18
            if abs(qq - 8.65) < 0.5:
                continue
            t = np.hypot(q - qq, d - BAR / 2)
            y = y + 0.06 * np.sqrt(np.clip(1 - (t / 0.1) ** 2, 0, 1))
        for k in range(-2, 3):  # и крупные по дуге
            a = np.arctan2(z, x) - k * 0.135
            t = np.hypot(q - (ARC + OUTER) / 2, a * q)
            y = y + 0.1 * np.sqrt(np.clip(1 - (t / 0.2) ** 2, 0, 1))
        return y

    u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(tall) + 0.5) / tall)
    x, z = x0 + u * (x1 - x0), -z1 + v * 2 * z1
    e, q, d = frame(x, z)
    gold = (e < 0.15) | (np.abs(q - (ARC + OUTER) / 2) < 0) | (height(x, z) > 0.055)
    c, rough, metal, _ = paint_metal(x, z, np.minimum(np.abs(e - 0.15), e + 0.05), gold, 300)
    mat = material("den_petal", height(x, z), c, rough, metal, (x1 - x0) / w, 2 * z1 / tall, False, 6)
    verts, uv, faces = [], [], []

    def patch(points, cols, over=0.0):
        """points — (x, z, вниз); строки поперёк, столбцы вдоль. over — чуть выше соседней полосы."""
        start = len(verts)
        for px, pz, low in points:
            y = float(height(np.array([px]), np.array([pz]))[0]) + over if low is None else low
            verts.append([px, y, pz]), uv.append([(px - x0) / (x1 - x0), (pz + z1) / (2 * z1)])
        got = grid(len(points) // cols, cols, start)
        a, b, k = (np.array(verts[i]) for i in got[len(got) // 2][:3])
        up = np.cross(b - a, k - a)[1] > 0
        faces.extend(got if up else [tuple(reversed(f)) for f in got])

    across = [(0.0, -0.42), (0.0, None), (0.07, None), (0.14, None), (0.18, None), (0.26, None), (0.34, None), (0.38, None), (0.45, None), (0.52, None), (0.52, -0.42)]
    for s in (-1, 1):
        qs = np.linspace(INNER, OUTER, 40)
        pts = []
        for dd, low in across:
            for r in qs:
                a = s * (HALF - math.asin(min(1, dd / r)))
                pts.append((r * math.cos(a), r * math.sin(a), low))
        patch(pts, len(qs), 0.006)
    for r0, r1, n in ((RIB[0], RIB[1], 14), (ARC, OUTER, 34), (INNER, HUB, 12)):
        m = [0, 0.07, 0.14, 0.18]
        qs = [(r0, -0.42), *[(r0 + k, None) for k in m], ((r0 + r1) / 2, None), *[(r1 - k, None) for k in reversed(m)], (r1, -0.42)]
        if r1 - r0 > 0.9:
            qs[6:6] = [((r0 + r1) / 2 - 0.13 + 0.26 * k, None) for k in (0, 1)]
            qs = sorted(set(qs[1:-1]))
            qs = [(r0, -0.42), *qs, (r1, -0.42)]
        pts = [(r * math.cos(a), r * math.sin(a), low) for r, low in qs for a in np.linspace(-HALF, HALF, n)]
        patch(pts, n)
    o = build("den_petal", verts, faces, uv, mat, "nature")
    shot("den_petal", [(o, 8)], (2, -22, 14), (0, -2, 0), 34)


def den_lock():
    """Замок посередине люка: диск радиусом 3.1 с зубцами, дужками и гнездом под лампу."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    w, size = 512, 3.3
    u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(w) + 0.5) / w)
    x, z = (u - 0.5) * 2 * size, (v - 0.5) * 2 * size

    def shape(x, z):
        q, a = np.hypot(x, z), np.arctan2(z, x)
        tooth = np.cos(a * 8)
        edge = 2.82 + 0.26 * smooth(-0.25, 0.25, tooth)
        y = 0.24 * smooth(0.0, 0.12, edge - q) + 0.1 * smooth(2.42, 2.34, q) - 0.12 * smooth(1.36, 1.3, q)
        y = y + 0.09 * smooth(1.8, 1.74, q) * smooth(1.3, 1.36, q)
        # Восемь щупалец-дужек завиваются к лампе.
        swirl = np.mod(a + (q - 1.8) * 1.1, math.pi / 4) - math.pi / 8
        arm = np.abs(swirl) * q
        y = y + 0.1 * np.sqrt(np.clip(1 - (arm / (0.1 + 0.16 * (q - 1.75) / 0.6)) ** 2, 0, 1)) * smooth(1.74, 1.8, q) * smooth(2.4, 2.3, q)
        k = np.hypot(np.mod(a, math.pi / 4) - math.pi / 8, 0) * q
        t = np.hypot(k, q - 2.6)
        return y + 0.09 * np.sqrt(np.clip(1 - (t / 0.13) ** 2, 0, 1)), q, edge, arm, t

    y, q, edge, arm, t = shape(x, z)
    gold = (q > 2.36) & (t > 0.13) | (q < 1.8) | ((arm < 0.1 + 0.16 * (q - 1.75) / 0.6) & (q < 2.36))
    seam = np.minimum.reduce([np.abs(q - 2.36), np.abs(q - 1.8), np.abs(q - 1.33), np.abs(t - 0.13)])
    c, rough, metal, _ = paint_metal(x, z, seam, gold, 330)
    c = np.where((q < 1.3)[..., None], np.array((0.03, 0.1, 0.12)), c)
    mat = material("den_lock", y, c, rough, metal, 2 * size / w, 2 * size / w, False, 4)
    n = 160
    radii = [0.0, 1.28, 1.37, 1.55, 1.72, 1.82, 1.93, 2.05, 2.17, 2.29, 2.34, 2.43, 2.5, 2.6, 2.7]
    verts, uv = [], []
    for r in [*radii, "a", "b", "c"]:
        for j in range(n + 1):
            a = j / n * 2 * math.pi
            if isinstance(r, float) and r > 1.72:  # сетка закручена вместе с дужками
                a -= (min(r, 2.34) - 1.8) * 1.1 * (1 if r < 2.4 else 0)
            e = 2.82 + 0.26 * float(smooth(-0.25, 0.25, np.array(math.cos(a * 8))))
            rr = r if isinstance(r, float) else e - (0.1 if r == "a" else 0.0)
            px, pz = rr * math.cos(a), rr * math.sin(a)
            yy = -0.5 if r == "c" else float(shape(np.array(px), np.array(pz))[0])
            verts.append([px, yy, pz]), uv.append([px / 2 / size + 0.5, pz / 2 / size + 0.5])
    faces = [tuple(reversed(f)) for f in grid(len(radii) + 3, n + 1)]
    faces = [f for i, f in enumerate(faces) if i >= n] + [tuple(reversed((0, n + 1 + j, n + 2 + j))) for j in range(n)][::1]
    fixed = []
    for f in faces:  # середина — веером, обход тот же
        p = [np.array(verts[i]) for i in f[:3]]
        up = np.cross(p[1] - p[0], p[2] - p[0])
        out = up[1] if abs(up[1]) > 1e-6 else np.dot(up, p[0] * (1, 0, 1))
        fixed.append(f if out > 0 else tuple(reversed(f)))
    o = build("den_lock", verts, fixed, uv, mat, "nature")
    shot("den_lock", [(o, 1)], (1, -7, 5.5), (0, 0, 0), 40)


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
