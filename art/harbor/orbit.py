"""Орбитальный удар и лёд на Кракене: ожог, корка на голове и руках (станция — station.py).

/opt/homebrew/bin/blender -b -P art/harbor/orbit.py -- scorch kraken_ice arm_ice
Корка головы — в осях
модели kraken_titan, корка руки — вдоль Y вокруг трубки радиусом 1. Каждый кусок льда — своя сетка.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector, noise

from harborkit import HERE, MATERIALS, bare_metal, flat, painted_metal, rgb
from shells import BACK, TAU, Kit, Shards, ice


def foil(n):
    """Золотая плёнка спутника: мятая, с бликами."""
    big = n.noise(n.pos, 1.7, 6, 0.72, 0.8)
    fold = n.voronoi(n.pos, 2.6, "DISTANCE_TO_EDGE")
    c = n.mix(n.step(0.3, 0.7, big), rgb(196, 122, 30), rgb(255, 206, 96))
    h = n.math("ADD", big, n.math("MULTIPLY", n.step(0.0, 0.3, fold), 0.5))
    return c, n.math("ADD", 0.16, n.math("MULTIPLY", big, 0.2)), 1.0, h, 0.13


def cells(n):
    """Солнечная батарея: тёмно-синие плитки с тонкими серебристыми дорожками."""
    x, y = n.math("MULTIPLY", n.axis(n.lp, 0), 2.0), n.math("MULTIPLY", n.axis(n.lp, 1), 2.0)
    fx = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", x), 0.5))
    fy = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", y), 0.5))
    edge = n.math("MAXIMUM", n.step(0.45, 0.475, fx), n.step(0.45, 0.475, fy))
    thin = n.step(0.42, 0.47, n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", y, 5)), 0.5)))
    shade = n.noise(n.pos, 0.7, 3)
    c = n.mix(shade, rgb(10, 26, 84), rgb(30, 78, 176))
    c = n.mix(n.math("MULTIPLY", thin, 0.35), c, rgb(130, 160, 210))
    c = n.mix(edge, c, rgb(206, 214, 226))
    return c, n.math("ADD", 0.12, n.math("MULTIPLY", edge, 0.3)), 0.55, n.math("MULTIPLY", edge, -0.4), 0.03


def world(n):
    """Планета с орбиты: тёмный океан, материки с горами и отмелями, облачные фронты с рваными краями."""
    land = n.noise(n.pos, 0.055, 13, 0.62, 0.35)
    relief = n.noise(n.pos, 0.42, 10, 0.68)
    wet = n.noise(n.pos, 0.09, 6, 0.6)
    c = n.mix(n.step(0.3, 0.54, land), rgb(5, 22, 62), rgb(12, 62, 116))
    c = n.mix(n.step(0.525, 0.55, land), c, rgb(44, 150, 170))
    green = n.mix(relief, rgb(22, 58, 30), rgb(86, 108, 58))
    dry = n.mix(relief, rgb(112, 84, 54), rgb(190, 158, 112))
    ground = n.mix(n.step(0.46, 0.58, wet), green, dry)
    ground = n.mix(n.step(0.6, 0.72, relief), ground, rgb(104, 92, 82))
    c = n.mix(n.step(0.549, 0.558, land), c, ground)
    front = n.noise(n.scale(n.pos, (1, 1.7, 1)), 0.05, 6, 0.58, 1.3)
    fluff = n.noise(n.pos, 0.33, 14, 0.7, 0.9)
    cloud = n.step(0.655, 0.93, n.math("ADD", n.math("MULTIPLY", front, 0.62), n.math("MULTIPLY", fluff, 0.72)))
    c = n.mix(n.math("MULTIPLY", cloud, 0.96), c, rgb(246, 249, 253))
    h = n.math("ADD", n.math("MULTIPLY", cloud, 0.9), n.math("MULTIPLY", n.step(0.55, 0.62, land), n.math("MULTIPLY", relief, 0.4)))
    return c, n.math("ADD", 0.4, n.math("MULTIPLY", cloud, 0.5)), 0.0, h, 0.3


def burnt(n):
    """Ожог: обугленная корка, в трещинах тлеет."""
    cell = n.voronoi(n.pos, 1.1, "DISTANCE_TO_EDGE")
    small = n.voronoi(n.pos, 2.9, "DISTANCE_TO_EDGE")
    ash = n.noise(n.pos, 3.0, 6, 0.7)
    hot = n.noise(n.pos, 0.6, 3)
    c = n.mix(ash, rgb(14, 11, 13), rgb(58, 46, 48))
    glow = n.math("MULTIPLY", n.step(0.075, 0.012, cell), n.step(0.36, 0.6, hot))
    c = n.mix(n.math("MULTIPLY", n.step(0.05, 0.01, small), 0.4), c, rgb(150, 40, 16))
    c = n.mix(glow, c, rgb(255, 122, 24))
    h = n.math("SUBTRACT", n.math("MULTIPLY", ash, 0.5), n.math("MULTIPLY", n.step(0.12, 0.0, cell), 0.9))
    return c, n.math("SUBTRACT", 0.85, n.math("MULTIPLY", glow, 0.4)), 0.0, h, 0.12


MATERIALS.update({
    "o_foil": foil,
    "o_cells": cells,
    "o_white": lambda n: painted_metal(n, rgb(232, 236, 242), 0.12),
    "o_grey": lambda n: painted_metal(n, rgb(120, 128, 142), 0.15),
    "o_world": world,
    "o_burnt": burnt,
    "k_ice": lambda n: ice(n, rgb(40, 128, 200), rgb(176, 226, 250), 0.42),
    "a_ice": lambda n: ice(n, rgb(48, 138, 206), rgb(184, 230, 252), 1.1),
})


def scorch():
    """Ожог поперечником 7: неровная лепёшка, низ утоплен в кожу. Наружу — +Y."""
    m = Kit("scorch", 1024, 334, 1.0, 0.03, "orbit")
    rings, seg, verts, faces = 9, 44, [Vector((0, 0.34, 0))], []
    off = m.shift()
    for i in range(1, rings + 1):
        t = i / rings
        for k in range(seg):
            a = k / seg * TAU
            d = Vector((math.cos(a), 0, math.sin(a)))
            edge = 3.1 * (1 + 0.3 * noise.fractal(d * 1.6 + off, 1.0, 2.0, 4))
            p = d * edge * t
            up = 0.42 * (1 - t ** 2.2) + 0.2 * noise.fractal(p * 0.9 + off, 1.0, 2.0, 4) * (1 - t * 0.6)
            verts.append(Vector((p.x, up - (0.75 if i == rings else 0), p.z)))
    faces += [(0, 1 + (k + 1) % seg, 1 + k) for k in range(seg)]
    for i in range(rings - 1):
        for k in range(seg):
            j = (k + 1) % seg
            a, b = 1 + i * seg, 1 + (i + 1) * seg
            faces.append((a + k, a + j, b + j, b + k))
    m.add(verts, faces, "o_burnt", verts, 0.0)
    m.finish(view=(0.4, 1.0, -0.8))


def lo_top(verts):
    """Высота макушки: чуть ниже самой верхней точки, чтобы было вокруг чего обводить."""
    return max(v[1] for v in verts) - 1.0


def kraken_ice():
    """Корка на голове Кракена: повторяет kraken_titan в покое, глаза и пасть открыты, с бровей сосульки."""
    m = Shards("kraken_ice", 2048, 335, 1.0, 0.05, "orbit")
    r = m.rng
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", "kraken_titan.glb"))
    fresh = [o for o in bpy.data.objects if o not in before]
    verts, faces = [], []
    for o in fresh:  # только череп и морда: по тонким плавникам и усам корка рвётся в клочья
        if o.type == "MESH" and o.data.name.split(".")[0] in ("KrakenTitan", "KrakenTitanFace"):
            base = len(verts)
            verts += [BACK @ (o.matrix_world @ v.co) for v in o.data.vertices]
            faces += [tuple(i + base for i in p.vertices) for p in o.data.polygons]
    lo = [min(v[i] for v in verts) for i in range(3)]
    hi = [max(v[i] for v in verts) for i in range(3)]
    print("голова", lo, hi, flush=True)
    for o in fresh:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(verts, faces)
    # Голова — открытая сетка, корке нужна замкнутая: обводим её коконом, ряд за рядом лучами снаружи.
    seg, rows, y0, y1 = 80, 44, -6.6, lo_top(verts)
    ring, axis = [], []
    for i in range(rows + 1):
        y = y0 + (y1 - y0) * i / rows
        near = [v for v in verts if abs(v[1] - y) < 0.9]
        z = (min(v[2] for v in near) + max(v[2] for v in near)) / 2
        axis.append(z)
        row = []
        for k in range(seg):
            a = k / seg * TAU
            way = Vector((math.sin(a), 0, -math.cos(a)))
            at, _, _, _ = tree.ray_cast(Vector((0, y, z)) + way * 40, -way)
            row.append((at - Vector((0, y, z))).length if at else None)
        known = [q for q in row if q is not None] or [0.6]
        for k in range(seg):
            if row[k] is None:
                row[k] = min((abs(d), row[(k + d) % seg]) for d in range(-seg // 2, seg // 2) if row[(k + d) % seg] is not None)[1] if len(known) > 1 else known[0]
        ring.append(row)
    for _ in range(2):
        ring = [[(ring[i][k] * 2 + ring[i][k - 1] + ring[i][(k + 1) % seg] + ring[max(0, i - 1)][k] + ring[min(rows, i + 1)][k]) / 6 for k in range(seg)] for i in range(rows + 1)]
    verts, faces = [], []
    for i in range(rows + 1):
        y = y0 + (y1 - y0) * i / rows
        verts += [Vector((math.sin(k / seg * TAU) * ring[i][k], y, axis[i] - math.cos(k / seg * TAU) * ring[i][k])) for k in range(seg)]
    for i in range(rows):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k))
    faces += [tuple(reversed(range(seg))), tuple(range(rows * seg, rows * seg + seg))]
    tree = BVHTree.FromPolygons(verts, faces)
    cones = []

    def hit(a, y):
        o = Vector((math.sin(a) * 40, y, 2 - math.cos(a) * 40))
        at, nrm, _, _ = tree.ray_cast(o, (Vector((0, y, 2)) - o).normalized())
        return at, nrm

    for k in range(46):  # сосульки свисают
        at, nrm = hit(r.uniform(-1.9, 1.9), r.uniform(-1, 15))
        if at:
            base = at + nrm * 0.75
            cones.append((base, base + Vector((0, -r.uniform(1.0, 3.4), 0)) + nrm * 0.25, r.uniform(0.28, 0.6)))
    for k in range(40):  # друзы наружу
        at, nrm = hit(r.uniform(-3, 3), r.uniform(4, 22))
        if at:
            way = (nrm + Vector((r.uniform(-0.6, 0.6), r.uniform(-0.1, 0.8), r.uniform(-0.6, 0.6)))).normalized()
            cones.append((at + way * 0.3, at + way * r.uniform(1.9, 3.6), r.uniform(0.35, 0.75)))
    eye = Vector((4.3, 6.9, -5.5))

    def keep(p):
        if p.y < -6.5:
            return False
        q = Vector((abs(p.x), p.y, p.z))
        if (q - eye).length < 2.75:
            return False
        if abs(p.x) < 3.6 and -2.6 < p.y < 4.4 and p.z < -5.2:
            return False  # пасть
        return noise.noise(p * 0.32 + Vector((9, 2, 5))) > -0.5

    seeds = []
    for k in range(400):
        at, nrm = hit(r.uniform(-math.pi, math.pi), r.uniform(-6, 24))
        if at and all((at - s).length > 5.6 for s in seeds):
            seeds.append(at)
    print("кусков", len(seeds), flush=True)
    m.crust(verts, faces, seeds, "k_ice", 0.36, 0.42, 0.5, 0.42, 11000, keep, 0.22, cones, 2)
    m.finish(view=(-0.35, 0.15, -1.2))


def arm_ice():
    """Муфта льда на щупальце: трубка радиусом 1 и длиной 5 вдоль Y, 6 кусков, сосульки в одну сторону (−X)."""
    m = Shards("arm_ice", 1024, 336, 1.0, 0.03, "orbit")
    r = m.rng
    seg, rows = 28, 16
    verts, faces = [], []
    for i in range(rows + 1):
        y = -2.5 + 5 * i / rows
        fat = 1 + 0.12 * math.sin(i * 1.3) - 0.3 * (abs(y) / 2.5) ** 6
        verts += [Vector((math.cos(k / seg * TAU) * fat, y, math.sin(k / seg * TAU) * fat)) for k in range(seg)]
    for i in range(rows):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + j, i * seg + j))
    faces += [tuple(range(seg)), tuple(reversed(range(rows * seg, rows * seg + seg)))]
    cones = []
    for k in range(9):
        y, z = r.uniform(-2.1, 2.1), r.uniform(-0.5, 0.5)
        cones.append((Vector((-0.8, y, z)), Vector((-0.9 - r.uniform(0.6, 1.5), y + r.uniform(-0.1, 0.1), z)), r.uniform(0.14, 0.26)))
    for k in range(12):
        a, y = r.uniform(0, TAU), r.uniform(-2.2, 2.2)
        d = Vector((math.cos(a), r.uniform(-0.5, 0.5), math.sin(a))).normalized()
        b = Vector((math.cos(a) * 0.8, y, math.sin(a) * 0.8))
        cones.append((b, b + d * r.uniform(0.6, 1.0), r.uniform(0.16, 0.3)))
    keep = lambda p: abs(p.y) < 2.34 and noise.noise(p * 0.9 + Vector((4, 1, 8))) > -0.4
    seeds = [Vector((math.cos(a) * 0.9, y, math.sin(a) * 0.9)) for y, a in ((-1.6, 0.4), (-1.5, 3.4), (0.1, 1.9), (0.0, 5.0), (1.6, 0.2), (1.5, 3.2))]
    m.crust(verts, faces, seeds, "a_ice", 0.11, 0.1, 0.13, 0.14, 1700, keep, 0.9, cones, 2)
    m.finish(view=(-0.8, 0.2, -1.2))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
