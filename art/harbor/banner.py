"""Баннер за самолётом: ткань 76 × 12.5 студов с названием игры и двумя персонажами по краям (duo2d.py).

/opt/homebrew/bin/blender -b --factory-startup -P art/harbor/banner.py
Начало — буксирное кольцо в нуле, полотно тянется в +Z от POLE. Обе стороны читаются слева направо,
поэтому рисунок один, а развёртка второй стороны зеркальная. Силуэты персонажей выступают за край ткани.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Vector

import listing
from aircraft import flat_wrap, tendril
from globe import png
from harborkit import HERE, TO_BLENDER
from heli import step

TAU = math.tau
L, H = 76.0, 19.0  # весь рисунок в студах
LOW, TOP = 2.0, 14.4  # края ткани
POLE = 24.0  # от буксирного кольца до древка
MID = 8.6  # эта высота рисунка висит на уровне кольца
W = 4096
K = W / L
FONT = "LuckiestGuy-Regular.ttf"
NAVY, WHITE, CORAL = (12, 34, 70), (252, 252, 250), (244, 100, 34)


def grow(a, r):
    """Раздувает силуэт на r точек."""
    out = a.copy()
    for ring in (1.0, 0.55):
        for i in range(40):
            dx, dy = round(math.cos(i / 40 * TAU) * r * ring), round(math.sin(i / 40 * TAU) * r * ring)
            out = np.maximum(out, np.roll(a, (dy, dx), (0, 1)))
    return out


def load(name, wide):
    """Персонаж в нужном размере: доли RGB и прозрачность, нижний ряд первый."""
    img = bpy.data.images.load(os.path.join(HERE, "banner", f"duo_{name}.png"))
    img.scale(wide, wide)
    a = np.empty(wide * wide * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(wide, wide, 4)


def picture():
    w, u, v = flat_wrap(0, L, 0, H, W, 51)
    cloth = (v > LOW) & (v < TOP)
    # Море: сверху светлое, вниз темнеет; лучи расходятся от середины, снизу волны.
    t = np.clip((v - LOW) / (TOP - LOW), 0, 1)[..., None]
    a, b, c = [np.array(q, np.float32) / 255 for q in ((10, 46, 104), (14, 128, 176), (74, 206, 214))]
    w.c = np.where(t < 0.5, a + (b - a) * t * 2, b + (c - b) * (t - 0.5) * 2)
    ang = np.arctan2(v - 3.5, u - L / 2)
    w.fill(step(-0.15, 0.15, np.sin(ang * 26)) * 0.13 * step(2, 14, np.hypot(u - L / 2, (v - 3.5) * 1.6)), (220, 255, 255))
    for base, tall, color, ph in ((4.9, 0.55, (24, 150, 186), 0.0), (4.0, 0.5, (16, 104, 156), 2.0), (3.1, 0.42, (10, 62, 118), 4.2)):
        y = base + tall * np.abs(np.sin(u * 0.36 + ph)) ** 0.8 * 1.3
        w.fill(w.ink(np.abs(v - y) - 0.09, 0.04), (226, 250, 252))
        w.fill(w.ink(v - y, 0.04), color)
    rng = np.random.default_rng(4)
    for _ in range(46):
        x, y, r = rng.uniform(17, 59), rng.uniform(5.5, 13.4), rng.uniform(0.1, 0.34)
        e = np.hypot(u - x, v - y)
        w.fill(w.ink(np.abs(e - r) - 0.035, 0.03) * 0.6, (226, 252, 255))
        w.fill(w.ink(np.hypot(u - x + r * 0.35, v - y - r * 0.35) - r * 0.22, 0.03) * 0.7, (255, 255, 255))
    # Щупальца обнимают «CAST FOR» с двух сторон.
    arm, dark, light = (226, 66, 74), (96, 14, 44), (255, 150, 120)
    for s in (-1, 1):
        pts = [(L / 2 + s * p, q) for p, q in ((24.5, 1.0), (23.6, 5.0), (21.6, 9.4), (17.6, 11.6), (14.0, 12.6), (12.0, 11.4), (13.2, 10.1), (14.8, 10.8), (14.2, 11.7))]
        tendril(w, u, v, pts, 1.35, 0.2, arm, dark, light, s)

    # Название: две строки, жёлто-оранжевый градиент, толстый синий контур и белая кромка.
    ink = np.zeros(w.shape, np.float32)
    keep = w.c
    for body, at, tall in (("CAST FOR", (L / 2, 11.35), 3.2), ("SEA MONSTERS", (L / 2, 6.35), 5.0)):
        w.c = np.zeros_like(keep)
        w.text(body, u, v, at, tall, (255, 255, 255), font=FONT)
        ink = np.maximum(ink, w.c[..., 0])
    w.c = keep
    edge = grow(ink, 0.42 * K)
    thick = edge.copy()
    for i in range(1, 7):  # объём вниз
        thick = np.maximum(thick, np.roll(edge, -round(i * 0.11 * K), 0))
    w.fill(grow(thick, 0.2 * K), WHITE)
    w.fill(thick, NAVY)
    w.fill(edge, (18, 52, 104))
    row = np.where(v > 9.2, (v - 9.75) / 3.2, (v - 3.85) / 5.0)
    grad = np.clip(row, 0, 1)[..., None]
    lo, hi = np.array((255, 122, 18), np.float32) / 255, np.array((255, 226, 62), np.float32) / 255
    fill = lo + (hi - lo) * step(0.1, 0.75, grad)
    top_white = np.array((255, 255, 255), np.float32) / 255
    line = (v > 9.2)[..., None]
    fill = np.where(line, np.array((214, 244, 252), np.float32) / 255 + (top_white - np.array((214, 244, 252), np.float32) / 255) * grad, fill)
    w.c += (fill - w.c) * ink[..., None]
    shine = np.clip(ink - np.roll(ink, -round(0.13 * K), 0), 0, 1)
    w.fill(shine * 0.85, (255, 252, 214))

    # Кайма ткани: коралловая с белой нитью и люверсами.
    d = np.minimum(np.minimum(v - LOW, TOP - v), np.minimum(u, L - u))
    w.fill(w.ink(d - 0.62, 0.03), CORAL)
    w.fill(w.ink(np.abs(d - 0.70) - 0.08, 0.03), WHITE)
    dash = (np.sin((u + v) * 9) > -0.3)
    w.fill(w.ink(np.abs(d - 0.3) - 0.03, 0.02) * dash, (255, 214, 170))
    # Лёгкие складки полотна.
    fold = 0.5 + 0.5 * np.sin(u * 0.83 + 0.5 * np.sin(v * 0.4))
    w.c *= (0.94 + 0.07 * fold)[..., None]
    w.c[~cloth] = np.array(WHITE, np.float32) / 255

    # Персонажи: белая наклейка с синим контуром.
    alpha = np.zeros(w.shape, np.float32)
    paint = np.zeros_like(w.c)
    size = int(19.0 * K)
    for name, mid in (("dark", 9.0), ("light", L - 9.0)):
        a = load(name, size)
        x0, y0 = int(mid * K - size / 2), int(-0.36 * K)
        ys, xs = max(0, -y0), max(0, -x0)
        ye, xe = min(size, w.shape[0] - y0), min(size, W - x0)
        cut = (slice(y0 + ys, y0 + ye), slice(x0 + xs, x0 + xe))
        part = a[ys:ye, xs:xe]
        alpha[cut] = np.maximum(alpha[cut], part[..., 3])
        paint[cut] += part[..., :3] * (part[..., 3:] > 0)
    rim = grow(alpha, 0.30 * K)
    w.fill(grow(rim, 0.13 * K), NAVY)
    w.fill(rim, WHITE)
    w.c += (np.clip(paint, 0, 1) - w.c) * alpha[..., None]
    # Образцы для древка и тросов — в пустом месте над тканью.
    for x, color in ((30, (206, 210, 216)), (34, (240, 98, 36)), (38, (196, 160, 104)), (42, (60, 60, 64))):
        w.fill(((np.abs(u - x) < 1.6) & (v > 16)) * 1.0, color)
    solid = np.maximum(rim, cloth * 1.0) > 0.5
    solid[v > 15.6] &= (rim > 0.5)[v > 15.6]
    return w, solid


def cloth_at(z, y):
    """Волна ткани: у древка туго, к концу сильнее."""
    k = 0.25 + 0.75 * z / L
    return 0.55 * k * math.sin(z * 0.27 + 0.35) + 0.22 * k * math.sin(z * 0.61 + 1.3 + y * 0.12)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    w, solid = picture()
    os.makedirs(os.path.join(HERE, "banner"), exist_ok=True)
    full = w.c[::-1]
    png(os.path.join(HERE, "banner", "banner.png"), full)
    half = W // 2
    sheet = np.concatenate([full[:, :half], full[:, half:]], 0)  # левая половина сверху, правая снизу
    path = os.path.join(HERE, "banner", "banner_sheet.png")
    png(path, sheet)

    # Края по столбцам. У каждой стороны свой контур: изнанку Roblox не рисует, лишнего не видно.
    cols = 228
    x = np.linspace(0, L, cols + 1)
    ys = (np.arange(w.shape[0]) + 0.5) / K
    top, low = [], []
    for q in x:
        i0, i1 = max(0, int((q - 0.17) * K)), min(W, int((q + 0.17) * K) + 1)
        rows = np.nonzero(solid[:, i0:i1].any(1))[0]
        low.append(ys[rows[0]])
        top.append(ys[rows[-1]])
    verts, faces, uvs = [], [], []

    def uv(px, y):
        a = px / L
        eps = 0.6 / half
        if a <= 0.5:
            return (min(max(a * 2, eps), 1 - eps), 0.5 + y / H / 2)
        return (min(max(a * 2 - 1, eps), 1 - eps), y / H / 2)

    steps = 5
    for s in (1, -1):
        if s > 0:  # с правого борта рисунок читается от хвоста к самолёту
            low, top = low[::-1], top[::-1]
        else:
            low, top = low[::-1], top[::-1]
        for i in range(cols):
            z0, z1 = x[i], x[i + 1]
            for j in range(steps):
                quad, coords = [], []
                for zz, k in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                    y = low[zz] + (top[zz] - low[zz]) * k / steps
                    quad.append(Vector((cloth_at(x[zz], y) + s * 0.05, y - MID, POLE + x[zz])))
                    p = L - x[zz] if s > 0 else x[zz]
                    middle = L - (z0 + z1) / 2 if s > 0 else (z0 + z1) / 2
                    if abs(p - L / 2) < 1e-6:  # на стыке половин берём свою
                        p += -1e-7 if middle < L / 2 else 1e-4
                    coords.append(uv(p, y))
                o = len(verts)
                verts += quad
                f = [o, o + 1, o + 2, o + 3]
                nrm = (quad[1] - quad[0]).cross(quad[2] - quad[1])
                if nrm.x * s < 0:
                    f, coords = f[::-1], coords[::-1]
                faces.append(tuple(f))
                uvs += coords

    def tube(path, r, swatch, seg=8):
        pts = [Vector(p) for p in path]
        o = len(verts)
        ref = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = d.cross(Vector((1, 0, 0))).normalized() if ref is None else (ref - d * ref.dot(d)).normalized()
            side = d.cross(ref)
            for k in range(seg):
                a = k / seg * TAU
                verts.append(p + (ref * math.cos(a) + side * math.sin(a)) * r)
        made = []
        for i in range(len(pts) - 1):
            for k in range(seg):
                q = (k + 1) % seg
                made.append((o + i * seg + k, o + i * seg + q, o + (i + 1) * seg + q, o + (i + 1) * seg + k))
        made += [tuple(reversed(range(o, o + seg))), tuple(range(len(verts) - seg, len(verts)))]
        for f in made:
            faces.append(f)
            uvs.extend([uv(swatch, 17.5)] * len(f))

    y0, y1 = LOW - MID, TOP - MID
    lead = cloth_at(0, MID)
    tube([(lead, y0 - 0.9, POLE), (lead, 0, POLE), (lead, y1 + 0.9, POLE)], 0.22, 30, 10)
    for y in (y0 - 1.0, y1 + 1.0):
        tube([(lead, y - 0.22, POLE), (lead, y + 0.22, POLE)], 0.36, 34, 10)
    ring = Vector((0, 0, POLE - 10.5))
    for y in (y0 - 0.4, y0 * 0.42, y1 * 0.42, y1 + 0.4):
        tube([(lead, y, POLE - 0.1), ring], 0.07, 38, 5)
    tube([ring + Vector((0, math.sin(i / 12 * TAU) * 0.4, math.cos(i / 12 * TAU) * 0.4)) for i in range(13)], 0.11, 30, 6)
    tube([ring, (0, -0.35, ring.z * 0.5), (0, 0, 0)], 0.07, 38, 6)

    me = bpy.data.meshes.new("plane_banner")
    me.from_pydata([tuple(TO_BLENDER @ v) for v in verts], [], faces)
    layer = me.uv_layers.new(name="UVMap")
    for loop, c in zip(layer.data, uvs):
        loop.uv = c
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new("plane_banner", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = bpy.data.materials.new("plane_banner")
    m.use_nodes = True
    m.use_backface_culling = True
    n = m.node_tree.nodes.new("ShaderNodeTexImage")
    n.image = bpy.data.images.load(path)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = 0.72, 0
    m.node_tree.links.new(n.outputs[0], b.inputs["Base Color"])
    me.materials.append(m)
    out = os.path.join(HERE, "models", "plane_banner.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_image_format="JPEG", export_image_quality=93, export_yup=True, export_animations=False)
    co = np.array([v for v in verts])
    lo, hi = co.min(0), co.max(0)
    me.calc_loop_triangles()
    info = {"category": "sea", "size": [round(float(q), 3) for q in hi - lo], "center": [round(float(q), 3) for q in (hi + lo) / 2], "triangles": len(me.loop_triangles)}
    listing.register("plane_banner", info)
    print("ГОТОВО plane_banner", info, os.path.getsize(out) // 1024, "КБ", flush=True)


build()
