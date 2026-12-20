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
from fabric import fleece, mix, noise, rgb, step  # noqa: E402

fabric.SIZE, fabric.STRIP, fabric.PASSES = 2048, 64, 4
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


def disc(name, outline, at, dent=0.0, swell=None):
    """Плоский срез по контуру (y, z) с чуть выпуклой серединой; swell(y, z) — выступ, например косточка."""
    count, rings = len(outline), 16
    middle = Vector((0, sum(p[0] for p in outline) / count, sum(p[1] for p in outline) / count))
    verts, faces = [middle + Vector((dent - (swell(middle.y, middle.z) if swell else 0), 0, 0))], []
    for k in range(1, rings + 1):
        for y, z in outline:
            q = middle.lerp(Vector((0, y, z)), k / rings)
            q.x = dent * (1 - (k / rings) ** 2) - (swell(q.y, q.z) if swell else 0)
            verts.append(q)
    for i in range(count):
        j = (i + 1) % count
        faces.append((0, 1 + i, 1 + j))
        for k in range(rings - 1):
            a, b = 1 + k * count, 1 + (k + 1) * count
            faces.append((a + i, b + i, b + j, a + j))
    o = make(name, verts, faces, at)
    # Доля пути от середины до края — по ней рисуем кожуру на срезе.
    share = {(round(v.y, 3), round(v.z, 3)): max(0, i - 1) // count + (i > 0) for i, v in enumerate(verts)}
    value = [share[(round(v.co.y, 3), round(v.co.z, 3))] / rings for v in o.data.vertices]
    o.data.attributes.new("edge", "FLOAT", "POINT").data.foreach_set("value", value)
    if sum(p.normal.x for p in o.data.polygons) > 0:
        o.data.flip_normals()
    return o


def turned(kind, profile, seg=28, lobes=0.0, swell=None):
    """Половинка тела вращения: profile(t) -> (радиус, высота), t от низа к верху.

    lobes — мягкие доли у верхушки и донышка; их 4, чтобы половинки сходились.
    """
    rows = 32
    verts, faces = [], []
    for i in range(rows + 1):
        r, z = profile(i / rows)
        for j in range(seg + 1):
            a = math.pi * j / seg - math.pi / 2
            f = 1 + lobes * math.cos(4 * a) * abs(2 * i / rows - 1) ** 2
            verts.append((f * r * math.cos(a), f * r * math.sin(a), z))
    for i in range(rows):
        for j in range(seg):
            u, w = i * (seg + 1), (i + 1) * (seg + 1)
            faces.append((u + j, w + j, w + j + 1, u + j + 1))
    make(kind + "Skin", verts, faces, PLACE[kind])
    half = [profile(i / rows) for i in range(rows + 1)]
    half = [(r * (1 + lobes * abs(2 * i / rows - 1) ** 2), z) for i, (r, z) in enumerate(half)]
    outline = [(r, z) for r, z in half] + [(-r, z) for r, z in reversed(half[1:-1])]
    disc(kind + "Cut", outline, PLACE[kind], -0.02, swell)


def apple(t):
    a = math.pi * t
    r = 0.5 * math.sin(a) ** 0.92 * (0.88 + 0.16 * t)
    z = -0.45 * math.cos(a) - 0.2 * math.exp(-(((1 - t) / 0.15) ** 2)) + 0.07 * math.exp(-((t / 0.09) ** 2))
    return max(r, 0.0), z


def peach(t):
    a = math.pi * t
    z = -0.4 * math.cos(a) - 0.09 * math.exp(-(((1 - t) / 0.13) ** 2)) - 0.05 * math.exp(-((t / 0.1) ** 2))
    return max(0.44 * math.sin(a) ** 0.9, 0.0), z


def stone(y, z):
    """Косточка персика выступает из среза."""
    return 0.075 * math.sqrt(max(0, 1 - (y / 0.14) ** 2 - (z / 0.18) ** 2))


turned("Apple", apple, lobes=0.05)
turned("Peach", peach, lobes=0.02, swell=stone)
turned("Melon", lambda t: (max(0.0, 0.82 * math.sin(math.pi * t)), -0.92 * math.cos(math.pi * t)), 28)

# Банан: дуга в плоскости XZ, срез посередине.
verts, faces, SEG, ROWS = [], [], 30, 32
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
        faces.append((k * 7 + 6, k * 7, (k + 1) * 7, (k + 1) * 7 + 6))  # плоская сторона
    make(name, verts, faces, PLACE[name[:-4]])


twig("AppleStem", 0.2, 0.6, 0.042)
twig("PeachStem", 0.27, 0.44, 0.045)
for kind, z, size in (("Apple", 0.43, 0.4), ("Peach", 0.37, 0.36)):  # листик
    verts, faces, LONG, ROUND = [], [], 16, 12
    for i in range(LONG + 1):
        t = i / LONG
        w = 0.15 * math.sin(math.pi * min(1, t * 1.0) ** 0.8) ** 0.9 + 0.003
        rise = z + 0.15 * math.sin(t * 2.5) - 0.02
        for j in range(ROUND):
            q = 2 * math.pi * j / ROUND
            side = math.cos(q)
            fold = 0.3 * w * abs(side) ** 1.5  # лист сложен лодочкой
            verts.append((0.02 + size * t, side * w, rise + fold + 0.016 * math.sin(q)))
    for i in range(LONG):
        for j in range(ROUND):
            n = (j + 1) % ROUND
            faces.append((i * ROUND + j, i * ROUND + n, (i + 1) * ROUND + n, (i + 1) * ROUND + j))
    make(kind + "Leaf", verts, faces, PLACE[kind])


def paint(names, part, p, n, dark, edge, info, colors):
    count = len(p)
    which = {name: part == i for i, name in enumerate(names)}
    kind = np.clip(np.round(p[:, 0] / 4), 0, 3).astype(int)
    x, y, z = p[:, 0] - kind * 4, p[:, 1], p[:, 2]
    q = np.stack([x, np.abs(y), z], 1)  # половинки сходятся зеркально: узор чётный по y
    height = np.zeros(count, np.float32)
    color = np.tile(rgb("#F4D7A0"), (count, 1))
    rough = np.full(count, 0.8, np.float32)
    tone = noise(q * 3, 4) * 0.02
    fine, wave = noise(q * 55, 1), noise(q * 4, 5)
    lon = np.abs(np.arctan2(y, np.maximum(x, 1e-4)))  # 0 — середина кожуры, 90° — у среза

    def fill(name, hex_color, shine):
        color[which[name]] = rgb(hex_color)
        rough[which[name]] = shine
        return which[name]

    def specks(size, big, seed, often=1.0):
        """Редкие круглые крапинки разной величины; у самого среза их нет, чтобы половинки сошлись."""
        at = p * size
        cell = np.floor(at)
        luck = [np.abs(np.sin(cell @ np.array(k) + seed) * 43758.5) % 1 for k in ((12.9, 78.2, 37.7), (39.3, 11.1, 83.2), (73.2, 52.2, 9.2))]
        centre = np.stack([0.3 + 0.4 * v for v in luck], 1)
        far = np.linalg.norm(at - cell - centre, axis=1)
        return step(big, big * 0.7, far) * step(0.015, 0.05, x) * (luck[0] < often)

    def rays(angle, r, times, seed):
        """Волокна от середины к краю."""
        return noise(np.stack([np.cos(angle) * times, np.sin(angle) * times, r * 5], 1), seed)

    # --- Яблоко: глянцевое, румяные штрихи по золотистой кожуре, светлые точки ---
    on = fill("AppleSkin", "#E01B2B", 0.3)
    streak = noise(np.stack([np.cos(lon) * 22, np.sin(lon) * 22, z * 2.2], 1), 6)
    warm = step(-0.1, 0.95, noise(q * 1.9, 7) * 0.75 + streak * 0.35 + 0.25 * x)
    color = mix(color, rgb("#FF8A2B"), on * warm * 0.8)
    color = mix(color, rgb("#FFC94A"), on * step(0.45, 1, warm) * 0.65)
    color = mix(color, rgb("#A90B22"), on * step(0.25, 0.8, -streak) * 0.45)
    top = np.hypot(x, y)
    color = mix(color, rgb("#D9C24A"), on * step(0.21, 0.07, top) * (z > 0) * 0.85)
    color = mix(color, rgb("#8E1020"), on * step(0.15, 0.04, top) * (z < 0) * 0.6)
    dots = specks(11, 0.17, 1) * step(0.45, 0.3, np.abs(z))
    color = mix(color, rgb("#FFE3A0"), on * dots * 0.6)

    # --- Персик: бархатный, с румянцем и бороздкой ---
    on = fill("PeachSkin", "#FFB458", 0.85)
    blush = step(0.0, 0.55, x * 0.9 + z * 0.35 + wave * 0.16)
    color = mix(color, rgb("#FF7A5C"), on * blush * 0.85)
    color = mix(color, rgb("#DE3D5B"), on * step(0.45, 1.0, blush + noise(q * 8, 9) * 0.22) * 0.6)
    color = mix(color, rgb("#FFE08A"), on * step(-0.1, -0.4, z) * 0.5)
    crease = np.exp(-((y / 0.016) ** 2)) * on * step(-0.4, -0.2, z)
    color = mix(color, rgb("#B93A4C"), np.maximum(crease * 0.6, np.exp(-((y / 0.06) ** 2)) * on * 0.25))
    velvet = fleece(q, 85, 10)
    height += on * velvet * 0.001 - crease * 0.016
    tone += on * (velvet - 0.5) * 0.035

    # --- Банан: грани, зеленца у кончика, веснушки ---
    on = fill("BananaSkin", "#FFD42E", 0.45)
    bend = np.arctan2(x, 0.8 - z)  # путь вдоль дуги
    centre = np.hypot(x, 0.8 - z)
    ring = np.arctan2(y, 0.95 - centre)
    facet = np.cos(5 * ring)
    color = mix(color, rgb("#FFE978"), on * step(0.1, 1, facet) * 0.55)
    color = mix(color, rgb("#D99A12"), on * step(0.93, 1.0, -facet) * 0.4)
    color = mix(color, rgb("#A9C23C"), on * step(0.5, 0.74, bend + wave * 0.04) * 0.6)
    color = mix(color, rgb("#5C3F1E"), on * step(0.83, 0.88, bend + wave * 0.02))
    spots = specks(8, 0.2, 2, 0.3)
    color = mix(color, rgb("#8A5A1E"), on * spots * 0.75)
    strings = noise(np.stack([np.cos(ring) * 9, np.abs(np.sin(ring)) * 9, bend * 2], 1), 13)
    tone += on * strings * 0.035
    height += on * (facet * 0.003 + strings * 0.0015)

    # --- Арбуз: рваные тёмные полосы по светлой корке с прожилками ---
    on = fill("MelonSkin", "#6CC04A", 0.35)
    jag = noise(q * 4, 7) * 0.9 + noise(q * 11, 14) * 0.55 + noise(q * 26, 15) * 0.25
    stripes = np.cos(lon * 10 + noise(q * 2.5, 16) * 0.5) + jag * 0.5
    net = 1 - np.abs(noise(q * 9, 17)) * 4
    color = mix(color, rgb("#3F9A38"), on * step(0.2, 1, net) * 0.16)
    color = mix(color, rgb("#A5DB6B"), on * step(-0.45, -1.2, stripes) * 0.6)
    color = mix(color, rgb("#1F7A34"), on * step(-0.28, 0.0, stripes))
    color = mix(color, rgb("#0D4A26"), on * step(0.2, 0.75, stripes) * 0.9)
    color = mix(color, rgb("#D9D58A"), on * step(0.1, 0.02, top) * 0.8)
    height += on * (step(-0.28, 0.2, stripes) * 0.003 + wave * 0.002)

    for name in ("AppleStem", "PeachStem"):
        on = fill(name, "#7A4A28", 0.75)
        bark = noise(np.stack([x * 70, np.abs(y) * 70, z * 9], 1), 18)
        color = mix(color, rgb("#4A2A16"), on * step(0.1, -0.7, bark) * 0.7)
        color = mix(color, rgb("#B98550"), on * step(0.5, 0.62, z + 0.05 + bark * 0.02) * 0.6)
        height += on * bark * 0.005
    for name in ("AppleLeaf", "PeachLeaf"):  # прожилки
        on = fill(name, "#43AE3E", 0.42)
        color = mix(color, rgb("#1F7A34"), on * step(0.12, 0.03, np.abs(y)) * 0.35)
        rib = np.exp(-((y / 0.0075) ** 2))
        branch = np.abs(((x - np.abs(y) * 0.9) / 0.062) % 1 - 0.5) * 0.062
        veins = np.maximum(rib, step(0.008, 0.003, branch) * 0.7) * on
        color = mix(color, rgb("#C4EE8A"), veins * 0.75)
        color = mix(color, rgb("#8FDC5C"), on * step(0.1, 0.15, np.abs(y)) * 0.5)
        height -= veins * 0.005

    # --- Срезы: сочные, с волокнами ---
    on = fill("AppleCut", "#FFF4CF", 0.32)
    angle, r = np.arctan2(z, y), np.hypot(y / 0.5, z / 0.45)
    fiber = rays(angle, r, 12, 20)
    color = mix(color, rgb("#FFE39A"), on * (step(0.55, 0.95, r) * 0.6 + np.clip(fiber, 0, 1) * 0.2))
    line = np.exp(-(((np.hypot(y / 0.27, (z + 0.02) / 0.28) - 1 + 0.02 * np.cos(angle * 5)) / 0.03) ** 2))
    color = mix(color, rgb("#D6D98E"), on * line * 0.5)
    color = mix(color, rgb("#F4E27A"), on * step(0.93, 0.955, edge[:, 0]))
    color = mix(color, rgb("#D01828"), on * step(0.955, 0.972, edge[:, 0]))
    core = np.hypot(y / 0.135, (z + 0.02) / 0.19)
    color = mix(color, rgb("#F0D48C"), on * step(1.15, 0.8, core) * 0.9)
    for s in (-1, 1):  # два гнезда с семечками
        pod = np.hypot((y - s * 0.06) / 0.048, (z + 0.02) / 0.115)
        color = mix(color, rgb("#C99A4E"), on * step(1.08, 0.9, pod) * 0.85)
        height -= on * step(1.1, 0.7, pod) * 0.014
        pip = np.hypot((y - s * 0.06) / 0.027, (z + 0.035) / (0.066 - 0.25 * np.clip(z + 0.035, -0.05, 0.05)))
        color = mix(color, rgb("#54240F"), on * step(1.08, 0.94, pip))
        color = mix(color, rgb("#C9763C"), on * step(0.5, 0.1, np.hypot((y - s * 0.06 + 0.007) / 0.02, (z + 0.015) / 0.035)))
        height += on * 0.024 * np.sqrt(np.clip(1 - pip**2, 0, 1))
    stalk = np.exp(-((y / 0.014) ** 2)) * step(0.16, 0.2, z) * on
    color = mix(color, rgb("#B58B4A"), stalk * 0.7)
    height += on * fiber * 0.0015

    on = fill("PeachCut", "#FFB545", 0.3)
    angle, r = np.arctan2(z, y), np.hypot(y / 0.45, z / 0.42)
    fiber = rays(angle, r, 14, 21)
    color = mix(color, rgb("#FFD672"), on * np.clip(fiber + 0.25, 0, 1) * 0.6)
    around = np.hypot(y / 0.14, z / 0.18)  # косточка
    glow = step(2.35, 1.0, around + fiber * 0.75)
    color = mix(color, rgb("#E5334B"), on * glow * 0.85)
    color = mix(color, rgb("#FF8A4C"), on * step(0.86, 0.96, r) * 0.7)
    color = mix(color, rgb("#E0503E"), on * step(0.95, 0.975, edge[:, 0]))
    wood = on * step(1.03, 0.97, around)
    color = mix(color, rgb("#9A5730"), wood)
    grooves = np.abs(noise(np.stack([y * 32 + wave, z * 8, x * 0], 1), 22))
    color = mix(color, rgb("#4F2613"), wood * step(0.2, 0.03, grooves) * 0.85)
    color = mix(color, rgb("#CF8A52"), wood * step(0.35, 0.8, grooves) * 0.6)
    height += wood * (step(0, 0.3, grooves) - 1) * 0.016 + on * (1 - wood) * fiber * 0.003
    color = mix(color, rgb("#7E1830"), on * np.exp(-(((around - 1.06) / 0.05) ** 2)) * 0.75)
    rough[which["PeachCut"] & (around < 1)] = 0.7

    on = fill("BananaCut", "#FFF3C9", 0.42)
    cy, cz = y, z + 0.15
    angle, r = np.arctan2(cy, cz), np.hypot(cy, cz) / 0.215
    fiber = rays(angle, r, 11, 23)
    color = mix(color, rgb("#F6DD96"), on * np.clip(fiber + 0.1, 0, 1) * 0.5)
    color = mix(color, rgb("#FFD42E"), on * step(0.87, 0.91, r))
    color = mix(color, rgb("#FFFBE8"), on * np.exp(-(((r - 0.83) / 0.035) ** 2)) * 0.9)
    lobe = r / (0.36 + 0.1 * np.cos(3 * angle))  # серединка трилистником
    color = mix(color, rgb("#E9C67A"), on * step(1.15, 0.75, lobe) * 0.75)
    arm = np.exp(-((np.sin(1.5 * angle) * r / 0.045) ** 2)) * step(0.5, 0.35, r)
    color = mix(color, rgb("#B98A42"), on * arm * 0.55)
    for k in range(6):
        a = (k // 2) * 2 * math.pi / 3 + (0.32 if k % 2 else -0.32)
        pip = np.hypot(cy / 0.215 - 0.25 * math.sin(a), cz / 0.215 - 0.25 * math.cos(a)) / 0.042
        color = mix(color, rgb("#5A3A1C"), on * step(1.1, 0.8, pip) * 0.9)
        height -= on * step(1.2, 0.6, pip) * 0.004
    height += on * fiber * 0.0015

    on = fill("MelonCut", "#F5283F", 0.26)
    angle, r = np.arctan2(z / 0.92, y / 0.82), np.hypot(y / 0.82, z / 0.92)
    fiber = rays(angle, r, 16, 24)
    fiber = fiber * step(0.08, 0.5, r)  # к середине волокна сходят на нет
    grain = noise(q * 38, 25)  # сахаристая мякоть
    color = mix(color, rgb("#FF6B6E"), on * np.clip(fiber * 0.8 + grain * 0.5, 0, 1) * 0.65)
    color = mix(color, rgb("#D4142F"), on * step(0.5, 0.0, r) * 0.5)
    color = mix(color, rgb("#FFA59A"), on * step(0.74, 0.86, r + fiber * 0.02) * 0.85)
    color = mix(color, rgb("#FFF6E0"), on * step(0.85, 0.89, r + fiber * 0.008))
    color = mix(color, rgb("#CFEB9A"), on * step(0.905, 0.945, r))
    color = mix(color, rgb("#2C8A3A"), on * step(0.952, 0.968, r))
    height += on * step(0.88, 0.8, r) * (grain * 0.003 + fiber * 0.004)
    for ring, pips, shift in ((0.33, 6, 0.0), (0.6, 11, 0.2)):
        place = angle / (2 * math.pi) * pips + shift
        which_pip = np.floor(place)
        jitter = np.sin(which_pip * 12.9 + ring * 40)
        turn = ((place % 1) - 0.5 + jitter * 0.1) / pips * 2 * math.pi * ring
        far = (r - ring - jitter * 0.03) / 0.062
        pip = np.hypot(turn / (0.036 * (1 + 0.35 * np.clip(far, -1, 1))), far)  # капелька носиком внутрь
        color = mix(color, rgb("#B00E26"), on * step(1.6, 1.0, pip) * 0.6)
        color = mix(color, rgb("#24100F"), on * step(1.05, 0.95, pip))
        shine = np.hypot((turn + 0.01) / 0.009, (far - 0.3) / 0.35)
        color = mix(color, rgb("#B98A72"), on * step(1.1, 0.4, shine) * 0.8)
        height += on * (0.022 * np.sqrt(np.clip(1 - pip**2, 0, 1)) - step(1.6, 1.0, pip) * 0.006)

    tone += fine * 0.012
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

if os.environ.get("SKIP_RENDER"):
    print("BUILD OK (без рендеров)")
    raise SystemExit(0)

# Фото: целые и разрезанные — отдельными кадрами, на светлом столе.
whole_shot, cut_shot = [], []
STAND = {"Apple": 0.46, "Banana": 0.38, "Peach": 0.47, "Melon": 0.93}  # насколько середина выше стола
LEFT = {"Apple": -2.75, "Banana": -1.15, "Peach": 0.5, "Melon": 2.3}


def put(source, spot, kind, spin, shots):
    o = source.copy()
    scene.collection.objects.link(o)
    base = PLACE[kind]
    o.rotation_euler = (0, 0, spin)
    o.location = spot - Vector((base.x * math.cos(spin), base.x * math.sin(spin), 0))
    shots.append(o)


for index, o in enumerate(halves):
    kind = KINDS[index]
    spot = Vector((LEFT[kind], 0, STAND[kind]))
    for spin in (0.35, 0.35 + math.pi):
        put(o, spot, kind, spin, whole_shot)
    wide = 0.82 if kind == "Melon" else 0.45
    if kind == "Banana":
        put(o, spot + Vector((-0.1, 0, 0)), kind, 2.5, cut_shot)
        put(o, spot + Vector((0.16, -0.3, 0)), kind, 0.75, cut_shot)
    else:
        put(o, spot + Vector((-wide * 0.6, 0.25, 0)), kind, 1.6, cut_shot)  # срезом к камере
        put(o, spot + Vector((wide * 0.7, -0.35 - wide * 0.2, 0)), kind, 2.2, cut_shot)
    o.hide_render = True
bpy.ops.mesh.primitive_plane_add(size=900)
table = bpy.context.object
paper = bpy.data.materials.new("Table")
paper.use_nodes = True
paper.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.55, 0.68, 1)
paper.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
table.data.materials.append(paper)
world = bpy.data.worlds.new("World")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")
out = world.node_tree.nodes.get("World Output") or world.node_tree.nodes.new("ShaderNodeOutputWorld")
world.node_tree.links.new(bg.outputs["Background"], out.inputs["Surface"])
bg.inputs["Color"].default_value = (0.93, 0.95, 1, 1)
bg.inputs["Strength"].default_value = 0.6
scene.world = world
for turn_by, energy in (((0.75, 0.1, -0.5), 1.7), ((0.9, 0, 0.9), 0.7)):
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy, light.angle = energy, 0.5
    lamp = bpy.data.objects.new("Sun", light)
    lamp.rotation_euler = turn_by
    scene.collection.objects.link(lamp)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (0.15, -9, 2.9)
cam.rotation_euler = (Vector((0.15, 0, 0.6)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 43
scene.render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1600, 760
scene.view_settings.view_transform = "Standard"
for name, shots in (("whole", whole_shot), ("cut", cut_shot)):
    for o in whole_shot + cut_shot:
        o.hide_render = o not in shots
    scene.render.filepath = os.path.join(OUT, "renders", name + ".png")
    bpy.ops.render.render(write_still=True)
print("BUILD OK")
