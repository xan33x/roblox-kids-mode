"""Места тренировки после ведра: четыре пруда и четыре разлома, категория training.
Ноль модели — середина на земле, радиус не больше 5,3 (дальше начинается круг игрока).
Без текстур: цвет и материал каждой детали задаёт игра (Systems/Training, SPOT_LOOKS).

blender --background --factory-startup --python-exit-code 1 --python art/harbor/training_spots.py -- [кадр.jpg]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import listing  # noqa: E402
from toykit import ball, cone, curve, lathe, mesh_of, part, scene, torus, tube  # noqa: E402

rng = random.Random(77)


def sphere(r, at, squash=1.0):
    """Мелкий шарик: точка на шляпке, огонёк."""
    return ball(r, at, squash, 8, 5)


def rock(r, at, squash=0.7, rough=0.2, turn=None):
    """Окатанный камень: шар, помятый шумом, с плоскими сколами."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3 if r > 0.6 else 2, radius=1)
    obj = bpy.context.object
    mesh = obj.data
    bpy.data.objects.remove(obj)
    seed = Vector((rng.uniform(0, 99), rng.uniform(0, 99), rng.uniform(0, 99)))
    cuts = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized(), rng.uniform(0.72, 0.9)) for _ in range(7)]
    for v in mesh.vertices:
        p = v.co.normalized()
        d = 1 + noise.noise(p * 1.3 + seed) * rough * 1.6 + noise.noise(p * 3.5 + seed) * rough * 0.5
        q = p * d
        for way, far in cuts:
            over = q.dot(way) - far
            if over > 0:
                q -= way * over * 0.85
        v.co = q
    a = rng.uniform(0, math.tau) if turn is None else turn
    stretch = Matrix.Diagonal((r * rng.uniform(0.9, 1.25), r * rng.uniform(0.85, 1.05), r * squash, 1))
    mesh.transform(Matrix.Translation(Vector((at[0], -at[2], at[1]))) @ Matrix.Rotation(a, 4, "Z") @ stretch)
    return mesh


def crystal(r, h, at, out=(0, 1, 0)):
    """Гранёный кристалл с острой макушкой."""
    way = Vector(out).normalized()
    pts = [Vector(at) - way * 0.3, Vector(at) + way * h * 0.7, Vector(at) + way * h * 0.72, Vector(at) + way * h]
    size = [r * 0.8, r, r * 0.98, 0.02]
    return tube(pts, lambda u: size[round(u * 3)], 6)


def blade(h, w, at, lean, turn):
    """Лист осоки: плоский, сужается и клонится."""
    side = Vector((math.cos(turn), 0, math.sin(turn)))
    fall = Vector((-math.sin(turn), 0, math.cos(turn)))
    pts = [Vector(at) + Vector((0, h * u, 0)) + fall * lean * h * u * u for u in (0, 0.3, 0.6, 0.85, 1)]
    return tube(pts, lambda u: (max(0.012, w * (1 - u ** 2.2)), 0.02), 4)


def ringed(count, r, make, wobble=0.12, phase=0.0):
    out = []
    for k in range(count):
        a = math.tau * k / count + phase + rng.uniform(-0.4, 0.4) / count * 2
        q = r + rng.uniform(-wobble, wobble)
        out += make(math.cos(a) * q, math.sin(a) * q, a, k)
    return out


def pool(r, y, waves=0.16):
    """Чаша пруда: неровный берег, дно ниже земли видно сквозь воду."""
    sides, verts, faces = 48, [], []
    rings = ((1.24, -0.12), (1.12, 0.14), (1.0, 0.24), (0.93, 0.12), (0.84, -0.1), (0.5, -0.16), (0.02, -0.18))
    for q, h in rings:
        for k in range(sides):
            a = math.tau * k / sides
            w = 1 + waves * noise.noise(Vector((math.cos(a) * 1.4, math.sin(a) * 1.4, r)))
            verts.append((math.cos(a) * r * q * w, h + y, math.sin(a) * r * q * w))
    for i in range(len(rings) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces.append(tuple(range((len(rings) - 1) * sides, len(rings) * sides)))
    return mesh_of(verts, faces)


def pad(r, at, turn):
    """Лист кувшинки с вырезом и загнутым краем."""
    n, verts = 22, [(at[0], at[1] + 0.02, at[2])]
    for q, h in ((0.55, 0.0), (0.92, 0.01), (1.0, 0.07)):
        for k in range(n):
            a = turn + 0.24 + (math.tau - 0.48) * k / (n - 1)
            verts.append((at[0] + math.cos(a) * r * q, at[1] + h, at[2] + math.sin(a) * r * q))
    faces = [(0, 1 + k, 2 + k) for k in range(n - 1)]
    for i in range(2):
        faces += [(1 + i * n + k, 1 + (i + 1) * n + k, 2 + (i + 1) * n + k, 2 + i * n + k) for k in range(n - 1)]
    return mesh_of(verts, faces)


def lotus(r, at):
    out = []
    for ring, (count, lift, size) in enumerate(((8, 0.35, 1.0), (7, 0.8, 0.85), (5, 1.3, 0.6))):
        for k in range(count):
            a = math.tau * k / count + ring * 0.4
            way = Vector((math.cos(a), lift, math.sin(a))).normalized()
            pts = [Vector(at) + way * r * size * u + Vector((0, 0.12 * r * u * u, 0)) for u in (0, 0.35, 0.7, 1)]
            out.append(tube(pts, lambda u, s=size: (max(0.015, r * 0.27 * s * math.sin(math.pi * min(0.97, 0.18 + u * 0.8))), 0.03), 6))
    return out


def mushroom(r, h, at, lean=0.0, turn=0.0):
    top = (at[0] + math.cos(turn) * lean, at[1] + h, at[2] + math.sin(turn) * lean)
    stem = tube(curve([at, (at[0] + math.cos(turn) * lean * 0.3, at[1] + h * 0.55, at[2] + math.sin(turn) * lean * 0.3), top], 3), lambda u: r * (0.34 - 0.12 * u), 10)
    cap = lathe([(r * 0.3, -r * 0.05), (r * 0.98, -r * 0.12), (r, 0.02 * r), (r * 0.86, r * 0.34), (r * 0.5, r * 0.58), (0.02, r * 0.66)], 18, top)
    dots = [sphere(r * rng.uniform(0.09, 0.16), (top[0] + math.cos(a) * r * 0.66, top[1] + r * 0.46, top[2] + math.sin(a) * r * 0.66), 0.6) for a in (0.3, 1.7, 2.9, 4.1, 5.4)]
    return stem, cap, dots


def cattail(h, at, lean, turn):
    tip = (at[0] + math.cos(turn) * lean, at[1] + h, at[2] + math.sin(turn) * lean)
    stem = tube(curve([at, (at[0] + math.cos(turn) * lean * 0.35, at[1] + h * 0.5, at[2] + math.sin(turn) * lean * 0.35), tip], 3), lambda u: 0.055 - 0.02 * u, 6)
    head = tube([(tip[0], tip[1] - 0.75, tip[2]), (tip[0], tip[1] - 0.7, tip[2]), (tip[0], tip[1] - 0.1, tip[2]), (tip[0], tip[1], tip[2]), (tip[0], tip[1] + 0.35, tip[2])], lambda u: (0.05, 0.15, 0.15, 0.05, 0.015)[round(u * 4)], 10)
    return stem, head


def ground(r, height, cracks, seed):
    """Вспученная плита с трещинами: вершины у трещин проваливаются, там светится лава."""
    n, rings, verts, faces = 76, 22, [(0, 0, 0)], []

    def near(x, z):
        best = max(0, math.hypot(x, z) - 0.85)  # колодец посередине: сюда уходит леска
        for path in cracks:
            for (ax, az), (bx, bz) in zip(path, path[1:]):
                dx, dz = bx - ax, bz - az
                t = max(0, min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
                best = min(best, math.hypot(x - ax - dx * t, z - az - dz * t))
        return best

    def lift(x, z):
        q = math.hypot(x, z) / r
        base = height * (1 - q ** 3) + 0.14 * noise.noise(Vector((x * 0.8, z * 0.8, seed))) + 0.1 * noise.noise(Vector((x * 2.6, z * 2.6, seed)))
        d = near(x, z)
        edge = max(0, 1 - abs(d - 0.62) / 0.5)
        sink = max(0, 1 - d / 0.46)
        fade = min(1, (1 - q) * 9)
        return (base + 0.3 * edge * fade - 1.1 * sink ** 0.6 * fade) if q < 0.99 else -0.14

    verts[0] = (0, lift(0, 0), 0)
    for i in range(1, rings + 1):
        for k in range(n):
            a = math.tau * k / n
            q = r * i / rings * (1 + (0.07 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, seed))) if i > rings - 3 else 0))
            x, z = math.cos(a) * q, math.sin(a) * q
            verts.append((x, lift(x, z), z))
    faces = [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]
    for i in range(rings - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((1 + i * n + k, 1 + (i + 1) * n + k, 1 + (i + 1) * n + j, 1 + i * n + j))
    return mesh_of(verts, faces)


def zigzag(a, b, steps, wild):
    pts = [a]
    for i in range(1, steps):
        u = i / steps
        pts.append((a[0] + (b[0] - a[0]) * u + rng.uniform(-wild, wild), a[1] + (b[1] - a[1]) * u + rng.uniform(-wild, wild)))
    return [*pts, b]


def spikes(count, r, tall, thick):
    out = []
    for k in range(count):
        a = math.tau * k / count + rng.uniform(-0.2, 0.2)
        q, h = r + rng.uniform(-0.25, 0.15), tall * rng.uniform(0.55, 1.15)
        way = (math.cos(a) * 0.42, 1, math.sin(a) * 0.42)
        out.append(cone(thick * rng.uniform(0.8, 1.2), h, (math.cos(a) * q, -0.2, math.sin(a) * q), way, 6, 0.04, (0, 0, 0), 1))
        out.append(rock(thick * 1.1, (math.cos(a + 0.12) * (q + 0.1), 0, math.sin(a + 0.12) * (q + 0.1)), 0.7))
    return out


models = {}


def pond(grade):
    parts = {"Bed": [pool(4.2, 0)], "Stone": [], "Moss": [], "Reed": [], "Accent": [], "Glow": [], "Wood": []}
    wide = lambda x, z, a, k: [rock(rng.uniform(0.62, 0.95), (x, 0.16, z), 0.62)]
    parts["Stone"] += ringed(19, 4.45, wide, 0.16)
    parts["Stone"] += ringed(24, 4.95, lambda x, z, a, k: [rock(rng.uniform(0.2, 0.36), (x, 0.03, z), 0.6)], 0.22)
    parts["Moss"] += ringed(9, 4.5, lambda x, z, a, k: [ball(0.42, (x, 0.5, z), 0.32, 14, 8, (1.3, 1, 1))], 0.2, 0.3)
    # Осока и рогоз сзади (+Z): спереди стоит игрок.
    for k in range(30 if grade < 4 else 12):
        a = math.pi / 2 + rng.uniform(-1.5, 1.5)
        x, z = math.cos(a) * rng.uniform(4.0, 4.9), math.sin(a) * rng.uniform(4.0, 4.9)
        parts["Reed"].append(blade(rng.uniform(1.1, 2.5), 0.085, (x, 0, z), rng.uniform(0.1, 0.45), rng.uniform(0, 6.3)))
    if grade <= 2:
        for k in range(6 if grade == 1 else 4):
            a = math.pi / 2 + rng.uniform(-1.2, 1.2)
            stem, head = cattail(rng.uniform(2.3, 3.3), (math.cos(a) * 4.3, 0, math.sin(a) * 4.3), rng.uniform(0.1, 0.4), a)
            parts["Reed"].append(stem)
            parts["Wood"].append(head)
    if grade == 1:  # грязный: коряга, пень, кочки
        log = curve([(-4.6, 0.1, 2.0), (-3.2, 0.65, 2.7), (-1.4, 0.55, 3.2), (0.4, 0.95, 3.5)], 5)
        parts["Wood"] += [tube(log, lambda u: 0.42 - 0.14 * u, 12), cone(0.16, 1.0, (-2.2, 0.8, 2.9), (0.1, 1, 0.4), 8, 0.05, (0.3, 0, 0), 3)]
        parts["Wood"] += [lathe([(0.95, -0.1), (0.7, 0.25), (0.6, 0.85), (0.64, 1.0), (0.52, 1.0), (0.5, 0.92)], 14, (3.9, 0, 2.5))]
        parts["Accent"] += ringed(5, 2.7, lambda x, z, a, k: [ball(0.3, (x, 0.2, z), 0.5, 12, 8)], 0.6)
        parts["Moss"] += [pad(0.62, (1.9, 0.3, 1.6), 0.4), pad(0.5, (-2.3, 0.3, 0.6), 2.0)]
    elif grade == 2:  # чистый: кувшинки, лотосы, мостик-камень
        for x, z, r in ((-2.2, 1.7, 0.8), (-1.1, 2.6, 0.6), (2.4, 1.5, 0.75), (1.4, 2.7, 0.55), (-3.0, 0.2, 0.55), (3.1, -0.2, 0.5)):
            parts["Moss"].append(pad(r, (x, 0.3, z), rng.uniform(0, 6)))
        for x, z, r in ((-2.0, 1.8, 0.72), (2.5, 1.6, 0.62), (1.3, 2.75, 0.42)):
            parts["Accent"] += lotus(r, (x, 0.36, z))
            parts["Glow"].append(sphere(r * 0.2, (x, 0.5, z)))
    elif grade == 3:  # светящийся: грибы, руны на камнях, огоньки
        for x, z, r, h in ((-4.3, 2.2, 0.85, 1.9), (-3.6, 3.2, 0.55, 1.2), (4.3, 1.8, 0.95, 2.2), (3.5, 3.1, 0.6, 1.3), (0.6, 4.5, 0.7, 1.5), (-1.2, 4.6, 0.45, 0.9)):
            stem, cap, dots = mushroom(r, h, (x, 0, z), 0.25, rng.uniform(0, 6))
            parts["Accent"].append(stem)
            parts["Glow"].append(cap)
            parts["Accent"] += dots
        for x, z, r in ((-2.0, 1.7, 0.7), (2.2, 1.9, 0.62), (0.4, 2.8, 0.5)):
            parts["Moss"].append(pad(r, (x, 0.3, z), rng.uniform(0, 6)))
        parts["Glow"] += [sphere(0.1, (math.cos(a) * 4.45, 0.72, math.sin(a) * 4.45)) for a in (0.2, 1.1, 2.5, 3.6, 4.4, 5.6)]
    else:  # хрустальный: друзы кристаллов вокруг
        for k in range(13):
            a = math.tau * k / 13 + 0.12
            front = math.sin(a) < -0.55
            for j in range(2 if front else 5):
                b, q = a + rng.uniform(-0.16, 0.16), 4.55 + rng.uniform(-0.3, 0.35)
                tall = rng.uniform(0.5, 0.9) if front else rng.uniform(1.0, 3.1)
                way = (math.cos(b) * rng.uniform(0.1, 0.5), 1, math.sin(b) * rng.uniform(0.1, 0.5))
                parts["Glow" if (k + j) % 3 == 0 else "Accent"].append(crystal(0.2 + tall * 0.12, tall, (math.cos(b) * q, 0.1, math.sin(b) * q), way))
    return parts


def rift(grade):
    r = 4.9
    main = zigzag((-4.0, -0.6), (4.0, 0.7), 7, 0.75)
    cracks = [main]
    for k in range(1 + grade):  # чем выше грейд, тем больше трещин
        start = main[1 + (k * 2) % (len(main) - 2)]
        side = 1 if k % 2 else -1
        cracks.append(zigzag(start, (start[0] * 0.8 + rng.uniform(-1, 1), side * rng.uniform(2.8, 3.9)), 4, 0.4))
    parts = {"Ground": [ground(r, 0.8, cracks, 3.0 + grade)], "Rock": [], "Glow": [], "Accent": []}
    parts["Glow"].append(lathe([(4.15, -0.1), (4.15, 0.09), (0.02, 0.17)], 40))  # лава под трещинами, выше травы
    parts["Rock"] += ringed(17, 4.75, lambda x, z, a, k: [rock(rng.uniform(0.32, 0.6), (x, 0.05, z), 0.75)], 0.15)
    back = lambda meshes_r, tall, thick, count: [m for k in range(count) for m in one_spike(meshes_r, tall, thick, k, count)]

    def one_spike(q0, tall, thick, k, count):
        a = math.pi / 2 + (k / max(1, count - 1) - 0.5) * 3.3 + rng.uniform(-0.08, 0.08)
        q, h = q0 + rng.uniform(-0.2, 0.2), tall * rng.uniform(0.6, 1.15)
        at = (math.cos(a) * q, -0.2, math.sin(a) * q)
        return [cone(thick * rng.uniform(0.8, 1.2), h, at, (math.cos(a) * 0.35, 1, math.sin(a) * 0.35), 7, 0.05, (-math.cos(a) * 0.5, 0, -math.sin(a) * 0.5), 4), rock(thick * 1.2, (at[0], 0, at[2]), 0.7)]

    parts["Rock"] += back(4.5, (1.3, 2.4, 2.9, 2.2)[grade - 1], (0.34, 0.48, 0.52, 0.46)[grade - 1], (6, 9, 9, 8)[grade - 1])
    if grade == 1:
        parts["Accent"] += ringed(9, 3.4, lambda x, z, a, k: [rock(0.2, (x, 0.5, z), 0.8)], 0.7)
    elif grade == 2:  # светящиеся жилы на клыках и угли
        parts["Glow"] += ringed(12, 3.9, lambda x, z, a, k: [rock(0.17, (x, 0.42, z), 0.9)], 0.5)
        parts["Accent"] += ringed(8, 4.3, lambda x, z, a, k: [rock(0.42, (x, 0.3, z), 0.8)], 0.3)
    elif grade == 3:  # бездна: щупальца и глаз из трещины
        for x, z, h, turn in ((-3.3, 2.6, 2.9, 0.6), (3.4, 2.4, 3.3, 2.6), (-0.3, 3.7, 2.4, 1.4)):
            path = curve([(x, -0.4, z), (x + math.cos(turn) * 0.2, h * 0.45, z), (x + math.cos(turn) * 1.1, h * 0.9, z - 0.2), (x + math.cos(turn) * 1.7, h * 0.72, z - 0.6), (x + math.cos(turn) * 1.35, h * 0.5, z - 0.75)], 6)
            parts["Accent"].append(tube(path, lambda u: 0.46 * (1 - u) ** 0.75 + 0.05, 12))
            for i in range(3, len(path) - 3, 2):
                u = i / len(path)
                parts["Glow"].append(sphere(0.13 * (1 - u) + 0.04, tuple(path[i] + Vector((0, 0, -1)) * (0.42 * (1 - u) ** 0.75 + 0.04))))
    else:  # пустота: летающие осколки и кольца
        for x, y, z, s in ((-3.6, 2.7, 2.6, 0.62), (3.5, 3.1, 2.7, 0.7), (0.2, 3.9, 3.8, 0.55), (-1.9, 3.5, 3.6, 0.35), (2.0, 4.3, 3.3, 0.32), (-4.2, 1.5, 0.9, 0.36), (4.2, 1.7, 0.9, 0.34)):
            parts["Rock"].append(rock(s, (x, y, z), 1.15, 0.3))
            parts["Accent"].append(crystal(s * 0.32, s * 1.5, (x, y + s * 0.6, z)))
        parts["Glow"] += [torus(3.1, 0.06, (0, 1.5, 0), 56, 6), torus(2.5, 0.05, (0, 2.2, 0), 48, 6)]
        for k in range(7):
            a = math.pi / 2 + (k - 3) * 0.42
            parts["Accent"].append(crystal(0.3, rng.uniform(1.2, 2.3), (math.cos(a) * 4.3, 0, math.sin(a) * 4.3), (math.cos(a) * 0.4, 1, math.sin(a) * 0.4)))
    return parts


for grade in (1, 2, 3, 4):
    models[f"pond_{grade}"] = pond(grade)
    models[f"rift_{grade}"] = rift(grade)

ready = {}
for name, groups in models.items():
    made = {key: part(f"{name}_{key}", meshes, 32) for key, meshes in groups.items() if meshes}
    ready[name] = made
    for obj in scene.objects:
        obj.select_set(obj in made.values())
    for key, obj in made.items():
        obj.name = obj.data.name = key
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "models", f"{name}.glb"), export_format="GLB", export_yup=True, use_selection=True)
    corners = [Vector(c) for o in made.values() for c in o.bound_box]
    lo = [min(c[i] for c in corners) for i in range(3)]
    hi = [max(c[i] for c in corners) for i in range(3)]
    for key, obj in made.items():
        obj.name = obj.data.name = f"{name}_{key}"
    size = [round(hi[0] - lo[0], 3), round(hi[2] - lo[2], 3), round(hi[1] - lo[1], 3)]
    center = [round((hi[0] + lo[0]) / 2, 3), round((hi[2] + lo[2]) / 2, 3), round(-(hi[1] + lo[1]) / 2, 3)]
    tris = {key: sum(len(p.vertices) - 2 for p in o.data.polygons) for key, o in made.items()}
    listing.register(name, {"category": "training", "size": size, "center": center, "triangles": sum(tris.values())})
    print("MODEL", name, sum(tris.values()), tris, size)

if sys.argv[-1].endswith((".png", ".jpg")):
    TINT = {"pond_1": (150, 120, 70), "pond_2": (60, 170, 230), "pond_3": (90, 255, 190), "pond_4": (200, 150, 255), "rift_1": (255, 140, 60), "rift_2": (255, 70, 70), "rift_3": (190, 60, 255), "rift_4": (60, 255, 255)}
    LOOK = {"Bed": (150, 128, 92), "Stone": (150, 150, 146), "Moss": (92, 158, 62), "Reed": (112, 170, 70), "Wood": (112, 76, 48), "Ground": (58, 52, 62), "Rock": (76, 68, 82)}
    for i, (name, made) in enumerate(ready.items()):
        x, y = (i // 2) * 12.5, -(i % 2) * 14
        for key, obj in made.items():
            m = bpy.data.materials.new(name + key)
            c = LOOK.get(key) or (TINT[name] if key == "Glow" else tuple((v + 255) // 2 for v in TINT[name]))
            m.diffuse_color = (*((v / 255) ** 2.2 for v in c), 1)
            obj.data.materials[0] = m
            obj.matrix_world = Matrix.Translation((x, y, 0))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 52
    cam.location = (18.75, 60, 46)
    cam.rotation_euler = (Vector((18.75, -7, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.08, 0.3, 0.42)
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.background_type = "STUDIO", "WORLD"
    shading.show_cavity = shading.show_shadows = shading.show_specular_highlight = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.9
    scene.render.resolution_x, scene.render.resolution_y = 1700, 900
    scene.render.image_settings.file_format = "PNG" if sys.argv[-1].endswith(".png") else "JPEG"
    scene.render.filepath = os.path.abspath(sys.argv[-1])
    bpy.ops.render.render(write_still=True)
