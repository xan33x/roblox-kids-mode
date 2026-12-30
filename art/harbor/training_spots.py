"""Места тренировки после ведра: четыре пруда, четыре разлома и четыре фонтана, категория training.
Ноль модели — середина на земле, радиус не больше 5,3 (дальше начинается круг игрока).
Без текстур: цвет и материал каждой детали задаёт игра (Systems/Training, SPOT_LOOKS).

blender --background --factory-startup --python-exit-code 1 --python art/harbor/training_spots.py -- [имя …] [кадр.jpg]
С именами (fountain_2) собирает только их, без имён — все.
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
from toykit import ball, bevel, box, cone, curve, flat, gem, lathe, mesh_of, part, scene, torus, tube  # noqa: E402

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


# Фонтаны ---------------------------------------------------------------------------------
# Чаша одна на всех: вода на высоте POOL, внутри радиус 4. Спереди (−Z) только низкий борт,
# над серединой пусто: там леска и предметы. Статуи и колонны стоят сзади.
POOL = 0.62


def place(meshes, at, yaw=0.0, size=1.0):
    """Переставить готовые сетки: собраны у нуля лицом в −Z."""
    move = Matrix.Translation(Vector((at[0], -at[2], at[1]))) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(size, 4)
    for mesh in meshes:
        mesh.transform(move)
    return meshes


def wedge(r0, r1, y0, y1, a0, a1, steps=3, soft=0.0):
    """Дуга кладки: брусок, согнутый по кругу."""
    verts, faces = [], []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        verts += [(math.cos(a) * r, y, math.sin(a) * r) for r, y in ((r0, y0), (r1, y0), (r1, y1), (r0, y1))]
    for i in range(steps):
        faces += [(4 * i + k, 4 * i + (k + 1) % 4, 4 * i + 4 + (k + 1) % 4, 4 * i + 4 + k) for k in range(4)]
    faces += [(0, 1, 2, 3), tuple(4 * steps + k for k in range(4))]
    return bevel(mesh_of(verts, faces), soft, 1) if soft else mesh_of(verts, faces)


def hoop(profile, sides):
    """Обод любого сечения: профиль замкнут, середина пустая."""
    n, verts, faces = len(profile), [], []
    for k in range(sides):
        a = math.tau * k / sides
        verts += [(math.cos(a) * r, y, math.sin(a) * r) for r, y in profile]
    for k in range(sides):
        j = (k + 1) % sides
        faces += [(k * n + i, k * n + (i + 1) % n, j * n + (i + 1) % n, j * n + i) for i in range(n)]
    return mesh_of(verts, faces)


def swirl(at, side, up, r, thin, turns=1.5, sides=7):
    """Завиток волюты."""
    at, side, up = Vector(at), Vector(side).normalized(), Vector(up).normalized()
    n = round(turns * 13)
    pts = [at + (side * math.cos(math.tau * turns * k / n) + up * math.sin(math.tau * turns * k / n)) * r * (1 - 0.8 * k / n) for k in range(n + 1)]
    return tube(pts, lambda u: thin * (1 - 0.4 * u), sides)


def column(at, r, h, flutes=10):
    """Колонна: база, желобчатый ствол, капитель. Возвращает камень и золото."""
    x, y, z = at
    sides, verts, faces = flutes * 4, [], []
    levels = ((0.1, 1.0), (0.5, 0.97), (0.9, 0.84))
    for u, w in levels:
        for k in range(sides):
            a, q = math.tau * k / sides, r * w * (1 - 0.13 * abs(math.sin(math.pi * k / 4)))
            verts.append((x + math.cos(a) * q, y + h * u, z + math.sin(a) * q))
    for i in range(2):
        faces += [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for k in range(sides)]
    turn = math.degrees(math.atan2(x, z)) if x or z else 0
    marble = [mesh_of(verts, faces), box((r * 2.9, h * 0.05, r * 2.9), (x, y + h * 0.025, z), turn, 0.03, "y"), box((r * 2.9, h * 0.045, r * 2.9), (x, y + h * 0.978, z), turn, 0.03, "y")]
    marble.append(lathe([(r * 1.3, h * 0.05), (r * 1.36, h * 0.07), (r * 1.2, h * 0.085), (r * 1.02, h * 0.105)], 20, at))
    marble.append(lathe([(r * 0.84, h * 0.89), (r * 0.98, h * 0.915), (r * 1.3, h * 0.955)], 20, at))
    gold = [torus(r * 1.0, r * 0.12, (x, y + h * 0.88, z), 20, 6), torus(r * 1.16, r * 0.12, (x, y + h * 0.1, z), 20, 6)]
    side = Vector((z, 0, -x)).normalized() if x or z else Vector((1, 0, 0))
    face = Vector((-x, 0, -z)).normalized() * r * 1.12
    gold += [swirl(Vector((x, y + h * 0.93, z)) + side * r * 1.1 * s + face, side * s, (0, 1, 0), r * 0.52, r * 0.13) for s in (-1, 1)]
    return marble, gold


def spout_fish():
    """Рыба-статуя: морда вперёд, хвост кверху. Тело, плавники, глаза, зрачки. Рот — SPOUT."""
    path = curve([(0, 0.62, -0.92), (0, 0.66, -0.55), (0, 0.66, -0.1), (0, 0.86, 0.42), (0, 1.42, 0.66), (0, 1.98, 0.42)], 4)
    fat = ((0.2, 0.18), (0.4, 0.38), (0.52, 0.5), (0.52, 0.5), (0.4, 0.38), (0.24, 0.24), (0.13, 0.15))

    def width(u):
        f = u * (len(fat) - 1)
        i = min(int(f), len(fat) - 2)
        return tuple(fat[i][c] + (fat[i + 1][c] - fat[i][c]) * (f - i) for c in (0, 1))
    body = [tube(path, width, 18)]
    body += [tube(curve([(math.cos(a) * 0.17, 0.62 + math.sin(a) * 0.15, -0.95) for a in [math.tau * k / 12 for k in range(13)]], 1), lambda u: 0.065, 7)]
    fins = []
    for s in (-1, 1):  # хвост — два веера, грудные плавники
        for w, h, d in ((0.32, 0.6, 0.3), (0.62, 0.46, 0.24), (0.78, 0.18, 0.18)):
            tip = Vector((s * w, 1.94 + h, 0.3 - d * 0.5))
            fins.append(tube([Vector((s * 0.02, 1.9, 0.44)), Vector((s * 0.02, 1.9, 0.44)).lerp(tip, 0.55), tip], lambda u: ((0.09, 0.05), (0.17, 0.05), (0.03, 0.02))[round(u * 2)], 6))
        for k in range(3):
            fins.append(cone(0.13, 0.62 - 0.12 * k, (s * 0.42, 0.52 - 0.04 * k, -0.02 + 0.13 * k), (s * 1.0, -0.12 - 0.22 * k, 0.5), 6, 0.04))
    for i in range(6, len(path) - 5, 2):  # гребень
        way = (path[i + 1] - path[i - 1]).normalized()
        out = Vector((0, way.z, -way.y))
        fins.append(cone(0.11, 0.3, path[i] + out * (width(i / (len(path) - 1))[1] - 0.05), out + way * 0.6, 6, 0.02))
    eyes = [ball(0.17, (s * 0.34, 0.9, -0.44), 1, 14, 9) for s in (-1, 1)]
    dots = [ball(0.095, (s * 0.44, 0.93, -0.535), 1, 10, 7) for s in (-1, 1)]
    return body, fins, eyes, dots


SPOUT = Vector((0, 0.62, -0.95))


def fish_at(at, yaw=0.0, size=1.0):
    """Рыба на месте и точка, где у неё рот."""
    groups = spout_fish()
    for g in groups:
        place(g, at, yaw, size)
    p = Vector((SPOUT.x * math.cos(yaw) + SPOUT.z * math.sin(yaw), SPOUT.y, SPOUT.z * math.cos(yaw) - SPOUT.x * math.sin(yaw)))
    return groups, Vector(at) + p * size


def jet(a, b, lift, r=0.1):
    """Струя дугой из a в воду у b, внизу — всплеск."""
    a, b = Vector(a), Vector((b[0], POOL, b[1]))
    pts = [a.lerp(b, u) + Vector((0, lift * 4 * u * (1 - u), 0)) for u in [k / 12 for k in range(13)]]
    out = [tube(pts, lambda u: r * (0.75 + 0.75 * u), 9)]
    out.append(lathe([(r * 1.4, 0.16), (r * 2.4, 0.08), (r * 3.6, 0.03), (r * 4.4, 0.0)], 16, b))
    for k in range(7):
        t = math.tau * k / 7 + b.x
        out.append(sphere(r * (0.42 if k % 2 else 0.6), b + Vector((math.cos(t) * r * 3.2, 0.16 + 0.1 * (k % 3), math.sin(t) * r * 3.2))))
    return out


def shell(r, at, yaw=0.0, lean=0.35, ribs=9):
    """Раковина веером: рёбра, загнутый край."""
    rows, cols, verts, faces = 7, ribs * 2 + 1, [], []
    for back in (0, 1):
        for i in range(rows):
            t = i / (rows - 1)
            for k in range(cols):
                a = (k / (cols - 1) - 0.5) * 2.75
                q = r * (0.1 + 0.9 * t) * (1 + 0.07 * (k % 2) * t)
                deep = r * (0.3 * math.sin(math.pi * min(1, t * 0.85)) - 0.06 * (k % 2) * t) + back * r * 0.1
                verts.append((math.sin(a) * q, math.cos(a) * q * math.cos(lean) + deep * math.sin(lean), deep * math.cos(lean) + math.cos(a) * q * math.sin(lean) * -0.6))
    n = rows * cols
    for i in range(rows - 1):
        for k in range(cols - 1):
            q = (i * cols + k, i * cols + k + 1, (i + 1) * cols + k + 1, (i + 1) * cols + k)
            faces += [q, tuple(v + n for v in q)]
    edge = [k for k in range(cols)] + [i * cols + cols - 1 for i in range(1, rows)] + [(rows - 1) * cols + k for k in range(cols - 2, -1, -1)] + [i * cols for i in range(rows - 2, 0, -1)]
    faces += [(a, b, b + n, a + n) for a, b in zip(edge, edge[1:] + edge[:1])]
    return place([mesh_of(verts, faces)], at, yaw)


def surf(h, at, yaw, face):
    """Мраморная волна: гребень загибается к +X, с него летят языки пены. Волна и светящиеся жилы."""
    path = curve([(-0.2, -0.05, 0), (-0.34, 0.36, 0), (-0.27, 0.8, 0), (0.04, 1.1, 0), (0.42, 1.06, 0), (0.62, 0.8, 0), (0.54, 0.56, 0), (0.36, 0.52, 0)], 4)
    path = [p * h for p in path]
    n = len(path) - 1
    wide = lambda u: h * (0.36 * (1 - u) ** 0.6 + 0.05)
    thick = lambda u: h * (0.27 * (1 - u) ** 0.8 + 0.02)
    body, lines = [tube(path, lambda u: (wide(u), thick(u)), 14)], []
    for k, d, size in ((9, 0.12, 0.8), (12, -0.12, 1), (15, 0.1, 1.15), (18, -0.08, 1.1), (21, 0.06, 0.9), (24, 0, 0.7)):
        way = (path[k + 1] - path[k - 1]).normalized()
        out = Vector((-way.y, way.x, 0))
        root = path[k] + out * thick(k / n) * 0.6 + Vector((0, 0, d * h))
        body.append(cone(h * 0.085 * size, h * 0.36 * size, root, out * 0.62 + way, 7, 0.02, -out * h * 0.12, 4))
    for shift, thin in ((0, 0.024), (0.5, 0.014)):  # жилы бегут по лицу волны, обращённому к игроку
        pts = []
        for k in range(1, n):
            way = (path[k + 1] - path[k - 1]).normalized()
            pts.append(path[k] + Vector((-way.y, way.x, 0)) * thick(k / n) * shift + Vector((0, 0, face * wide(k / n) * math.sqrt(1 - shift * shift) * 0.99)))
        lines.append(tube(pts, lambda u, t=thin: h * t * (1 - 0.6 * u), 5))
    return place(body, at, yaw), place(lines, at, yaw)


def coin(at, tilt=0.0, turn=0.0, r=0.17):
    out = Vector((math.cos(turn) * tilt, 1, math.sin(turn) * tilt)).normalized()
    return cone(r, 0.05, Vector(at), out, 9, r * 0.94)


def bowl(steps, sides=64):
    """Чаша с бортом: steps — профиль снаружи снизу вверх, дальше гладкая внутренняя стенка и дно."""
    return lathe([*steps, (4.02, steps[-1][1]), (3.96, POOL - 0.2), (3.7, 0.14), (0.02, 0.1)], sides)


def back(count, spread, r):
    """Точки дугой сзади: (x, z, угол)."""
    for k in range(count):
        a = math.pi / 2 + (k / max(1, count - 1) - 0.5) * spread
        yield math.cos(a) * r, math.sin(a) * r, a


def fountain(grade):
    parts = {key: [] for key in ("Stone", "Bed", "Moss", "Gold", "Tile", "Jet", "Dark", "Accent", "Glow")}
    add = lambda key, meshes: parts[key].extend(meshes)
    if grade == 1:  # старый каменный: кладка вразнобой, мох, рыба на столбе
        parts["Bed"].append(bowl([(4.5, -0.1), (4.5, 0.62)], 40))
        for k in range(17):
            a, w = math.tau * k / 17, math.tau / 17
            tall = 0.62 + rng.uniform(-0.05, 0.05)
            parts["Stone"].append(wedge(4.02, 4.85 + rng.uniform(-0.08, 0.06), -0.1, tall, a + 0.012, a + w - 0.012, 2, 0.06))
            if k != 11:  # один камень борта выпал и лежит рядом
                b = a + w / 2 + rng.uniform(-0.03, 0.03)
                parts["Stone"].append(wedge(3.9, 4.98 + rng.uniform(-0.05, 0.05), tall, tall + rng.uniform(0.2, 0.28), b + 0.016, b + w - 0.016, 2, 0.055))
        parts["Stone"].append(rock(0.4, (3.0, 0.1, -4.0), 0.6))
        add("Stone", ringed(22, 5.05, lambda x, z, a, k: [rock(rng.uniform(0.16, 0.3), (x, 0.02, z), 0.6)], 0.12))
        for y, w, h in ((0.45, 1.75, 1.0), (1.25, 1.45, 0.66), (1.85, 1.62, 0.5)):  # столб из трёх глыб
            parts["Stone"].append(box((w, h, w * 0.82), (rng.uniform(-0.04, 0.04), y, 4.32), rng.uniform(-5, 5), 0.09, "y"))
        (body, fins, eyes, dots), mouth = fish_at((0, 1.95, 4.3), 0, 1.12)
        add("Stone", body + fins + eyes)
        add("Dark", dots)
        add("Jet", jet(mouth, (0, 2.0), 0.35, 0.13))
        for x, z, a in back(2, 1.5, 4.45):  # обломки колонн по бокам
            marble, _ = column((x, 0.8, z), 0.36, 2.3 if x > 0 else 1.5)
            add("Stone", marble[:2] + marble[3:4])
            parts["Stone"].append(rock(0.36, (x, 2.86 if x > 0 else 2.14, z), 0.45))
        for a in (0.35, 1.0, 1.28, 2.0, 2.45, 2.95, 3.7, 4.5, 5.5):
            q = rng.uniform(4.3, 4.6)
            parts["Moss"].append(ball(rng.uniform(0.34, 0.5), (math.cos(a) * q, 0.86, math.sin(a) * q), 0.3, 14, 8, (1.35, 1, 1)))
        add("Moss", [ball(0.42, (-0.35, 2.13, 4.0), 0.32, 14, 8, (1.3, 1, 1)), ball(0.3, (0.5, 1.6, 3.75), 0.4, 12, 8), ball(0.26, (0.1, 3.0, 4.5), 0.4, 12, 8)])
        for a in (0.2, 0.9, 2.2, 2.7, 3.45, 4.2, 4.95, 5.7):  # мох ползёт по стенке
            parts["Moss"] += [ball(rng.uniform(0.17, 0.28), (math.cos(a + d) * 4.86, y, math.sin(a + d) * 4.86), 1, 10, 7, (1, 0.8, 1)) for d, y in ((0, 0.12), (0.07, 0.3), (-0.06, 0.05))]
        for x, z, a in back(16, 3.0, 5.0):
            parts["Moss"].append(blade(rng.uniform(0.7, 1.7), 0.09, (x, 0, z), rng.uniform(0.1, 0.5), rng.uniform(0, 6.3)))
        for x0, y0, z0 in ((-0.75, 2.05, 3.95), (0.72, 1.55, 3.9), (2.78, 2.95, 2.94)):  # плющ
            path = curve([(x0, y0, z0), (x0 * 1.03, y0 - 0.5, z0 - 0.06), (x0 * 0.98, y0 - 1.05, z0 - 0.04)], 4)
            parts["Moss"].append(tube(path, lambda u: 0.035, 5))
            parts["Moss"] += [ball(0.13, p + Vector((0.09 * (-1) ** i, 0, -0.06)), 0.45, 8, 5) for i, p in enumerate(path)]
        add("Accent", [ball(0.09, (math.cos(a) * 4.45, 1.04, math.sin(a) * 4.45), 0.7, 8, 5) for a in (1.0, 1.05, 2.45, 2.52, 0.35, 3.7, 5.5)])
    elif grade == 2:  # мраморный: колоннада, раковины, три струи
        parts["Bed"].append(bowl([(4.3, -0.1), (4.3, 0.7)], 48))
        parts["Stone"].append(hoop([(5.25, -0.1), (5.25, 0.14), (5.18, 0.2), (4.86, 0.2), (4.72, 0.26), (4.6, 0.36), (4.6, 0.66), (4.72, 0.74), (4.9, 0.78), (4.96, 0.88), (4.9, 0.98), (4.1, 0.98), (4.0, 0.9), (4.0, 0.3), (3.9, 0.12)], 64))
        for k in range(20):  # пояс из выпуклых плит с золотой бусиной
            a = math.tau * k / 20
            parts["Stone"].append(wedge(4.5, 4.7, 0.34, 0.64, a - 0.11, a + 0.11, 2, 0.03))
            parts["Gold"].append(sphere(0.075, (math.cos(a) * 4.7, 0.49, math.sin(a) * 4.7)))
        parts["Gold"].append(torus(4.88, 0.055, (0, 0.77, 0), 64, 6))
        top = 4.3
        for x, z, a in back(4, 2.1, 4.5):
            marble, gold = column((x, 0.96, z), 0.33, top - 0.96)
            add("Stone", marble)
            add("Gold", gold)
        add("Stone", [wedge(4.1, 4.9, top, top + 0.22, math.pi / 2 - 1.2, math.pi / 2 + 1.2, 18), wedge(4.18, 4.82, top + 0.22, top + 0.5, math.pi / 2 - 1.17, math.pi / 2 + 1.17, 18), wedge(4.0, 5.0, top + 0.5, top + 0.66, math.pi / 2 - 1.22, math.pi / 2 + 1.22, 18)])
        add("Accent", [sphere(0.09, (math.cos(a) * 4.17, top + 0.36, math.sin(a) * 4.17)) for a in [math.pi / 2 + (k - 7) * 0.15 for k in range(15)]])
        parts["Stone"] += shell(0.95, (0, top + 0.62, 4.5), 0, 0.2)
        parts["Accent"].append(ball(0.24, (0, top + 0.95, 4.2), 1, 18, 12))
        for (x, z, a), lift in zip(back(3, 1.4, 4.42), (0.7, 1.0, 0.7)):  # раковины на тумбах льют воду
            h = 1.5 if x * x < 0.1 else 1.1
            yaw = math.pi / 2 - a
            parts["Stone"].append(lathe([(0.42, 0.9), (0.42, 1.0), (0.3, 1.1), (0.27, 0.9 + h * 0.7), (0.4, 0.9 + h)], 18, (x, 0, z)))
            parts["Stone"] += shell(0.72, (x, 0.95 + h, z), yaw, 0.5)
            parts["Gold"].append(ball(0.13, (x * 0.95, 1.05 + h, z * 0.95), 1, 12, 8))
            add("Jet", jet((x * 0.93, 1.1 + h, z * 0.93), (x * 0.42, z * 0.42), lift, 0.12))
        for s in (-1, 1):  # вазы с пеной по краям борта
            parts["Stone"].append(lathe([(0.24, 0.96), (0.24, 1.02), (0.1, 1.12), (0.36, 1.4), (0.42, 1.6), (0.36, 1.66), (0.02, 1.6)], 18, (s * 4.45, 0, 0.5)))
            add("Moss", [ball(0.2, (s * 4.45 + math.cos(t) * 0.18, 1.74, 0.5 + math.sin(t) * 0.18), 0.8, 10, 7) for t in (0.4, 2.0, 3.6, 5.2)])
    elif grade == 3:  # золотой: три рыбы-статуи, мозаика, монеты
        parts["Bed"].append(bowl([(4.3, -0.1), (4.3, 0.7)], 48))
        parts["Stone"].append(hoop([(5.28, -0.1), (5.28, 0.12), (5.2, 0.18), (4.9, 0.18), (4.7, 0.26), (4.62, 0.4), (4.66, 0.7), (4.9, 0.8), (4.96, 0.9), (4.9, 1.0), (4.1, 1.0), (4.0, 0.92), (4.0, 0.3), (3.9, 0.12)], 64))
        for k in range(72):  # мозаика по верху борта в два ряда: бирюза, коралл, золото
            a = math.tau * k / 72
            for row, (r0, r1) in enumerate(((4.18, 4.47), (4.5, 4.79))):
                key = ("Tile", "Tile", "Accent", "Tile", "Tile", "Gold")[(k + 3 * row) % 6]
                parts[key].append(wedge(r0, r1, 0.97, 1.05, a + 0.006, a + math.tau / 72 - 0.006, 1))
        for k in range(22):  # ромбы на стенке
            a = math.tau * k / 22
            d = Vector((math.cos(a), 0, math.sin(a)))
            s = 0.15
            parts["Tile" if k % 2 else "Gold"].append(flat([(-s, 0), (0, -s * 1.1), (s, 0), (0, s * 1.1)], 0.09, d * 4.65 + Vector((0, 0.44, 0)), (-d.z, 0, d.x), (0, 1, 0)))
        parts["Gold"].append(hoop([(4.6, 0.6), (4.8, 0.68), (4.98, 0.8), (5.05, 0.9), (4.98, 1.0), (4.84, 1.05), (4.8, 0.9)], 64))
        parts["Gold"] += shell(0.7, (0, 0.38, -5.14), 0, 0.0)  # герб на борту перед игроком
        parts["Accent"].append(gem(0.15, (0, 0.48, -5.2), (0, 0, -1)))
        parts["Gold"] += [torus(4.72, 0.07, (0, 0.26, 0), 64, 6), torus(4.05, 0.07, (0, 1.0, 0), 56, 6), torus(5.2, 0.05, (0, 0.2, 0), 64, 6)]
        for (x, z, a), h, size in zip(back(3, 1.95, 4.15), (0.9, 1.9, 0.9), (1.1, 1.45, 1.1)):
            yaw = math.pi / 2 - a
            r = 0.72 * size / 1.1
            parts["Stone"].append(lathe([(r * 1.1, 0.9), (r * 1.1, 1.06), (r * 0.86, 1.14), (r * 0.8, 0.86 + h * 0.86), (r, 0.9 + h * 0.93), (r, 1.0 + h)], 24, (x, 0, z)))
            parts["Gold"] += [torus(r * 0.98, 0.07, (x, 0.97 + h, z), 24, 6), torus(r * 0.94, 0.07, (x, 1.12, z), 24, 6)]
            (body, fins, eyes, dots), mouth = fish_at((x, 0.92 + h, z), yaw, size)
            add("Gold", body + fins)
            add("Tile", eyes)
            add("Dark", dots)
            add("Jet", jet(mouth, (x * 0.4, z * 0.42), 0.6 if h > 1 else 0.45, 0.13))
        for _ in range(42):  # монеты на дне у бортов и горки по бокам
            a, q = rng.uniform(0, math.tau), rng.uniform(2.6, 3.8)
            parts["Gold"].append(coin((math.cos(a) * q, 0.62 + rng.uniform(0, 0.03), math.sin(a) * q), rng.uniform(0, 0.25), rng.uniform(0, 6)))
        for s in (-1, 1):
            for k in range(20):
                u = rng.uniform(0, 1) ** 0.7
                t = rng.uniform(0, math.tau)
                parts["Gold"].append(coin((s * 4.42 + math.cos(t) * 0.42 * u, 1.05 + 0.42 * (1 - u), 0.75 + math.sin(t) * 0.55 * u), rng.uniform(0.1, 0.9), t, 0.16))
            parts["Gold"].append(ball(0.4, (s * 4.42, 1.02, 0.75), 0.8, 14, 8))
            parts["Accent"] += [crystal(0.13, 0.42, (s * 4.42, 1.3, 0.75), (s * 0.3, 1, -0.3))]
        parts["Glow"] += [sphere(0.1, (math.cos(a) * 4.88, 1.04, math.sin(a) * 4.88)) for a in [math.tau * k / 16 + 0.1 for k in range(16)]]
    else:  # посейдон: трезубец на раковине, волны-статуи, светящаяся вода
        parts["Bed"].append(bowl([(4.3, -0.1), (4.3, 0.7)], 48))
        parts["Stone"].append(hoop([(5.3, -0.1), (5.3, 0.16), (5.12, 0.2), (5.08, 0.36), (4.92, 0.4), (4.7, 0.44), (4.62, 0.56), (4.66, 0.8), (4.88, 0.9), (4.95, 1.0), (4.88, 1.1), (4.1, 1.1), (4.0, 1.02), (4.0, 0.3), (3.9, 0.12)], 72))
        parts["Gold"] += [torus(5.27, 0.055, (0, 0.18, 0), 60, 5), torus(4.93, 0.08, (0, 0.99, 0), 60, 5), torus(4.06, 0.075, (0, 1.1, 0), 56, 5)]
        parts["Glow"] += [torus(5.07, 0.05, (0, 0.39, 0), 60, 5), torus(3.92, 0.05, (0, POOL + 0.06, 0), 64, 6)]
        for k in range(20):  # волны-завитки по борту и камни
            a = math.tau * (k + 0.5) / 20
            d, t = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
            parts["Gold"].append(swirl(d * 4.72 + Vector((0, 0.67, 0)), t, (0, 1, 0), 0.17, 0.04, 1.2, 5))
            if k % 2:
                parts["Accent"].append(gem(0.17, d * 4.48 + Vector((0, 1.13, 0)), (0, 1, 0)))
        # Трон из ступеней, раковина и большой трезубец
        parts["Stone"] += [box((3.3, 0.5, 1.5), (0, 1.25, 4.5), 0, 0.05), box((2.5, 0.5, 1.25), (0, 1.72, 4.55), 0, 0.05), box((1.7, 0.5, 1.0), (0, 2.18, 4.6), 0, 0.05)]
        parts["Gold"] += [box((3.36, 0.09, 1.54), (0, 1.46, 4.5), 0, 0.02), box((2.56, 0.09, 1.29), (0, 1.93, 4.55), 0, 0.02), box((1.76, 0.09, 1.04), (0, 2.4, 4.6), 0, 0.02)]
        parts["Stone"] += shell(1.75, (0, 2.35, 4.55), 0, 0.12, 11)
        parts["Gold"] += place(trident(), (0, 2.3, 4.28), 0, 1.0)
        parts["Accent"] += place([gem(0.34, (0, 2.42, -0.12), (0, 0, -1))], (0, 2.3, 4.28))
        for k in range(5):  # вода сбегает по ступеням струйками
            parts["Jet"].append(cascade((k - 2) * 0.27, 0.15 + 0.02 * (k % 2), (2.44, 4.05), (1.96, 3.9), (1.5, 3.74), (POOL, 3.4 - 0.06 * (k % 2))))
        parts["Jet"] += [ball(rng.uniform(0.1, 0.2), (rng.uniform(-0.8, 0.8), POOL + 0.03, 3.3 + rng.uniform(-0.2, 0.1)), 0.7, 8, 5) for _ in range(12)]
        parts["Gold"] += shell(0.74, (0, 0.4, -5.14), 0, 0.0)  # герб на борту перед игроком
        parts["Accent"].append(gem(0.16, (0, 0.5, -5.2), (0, 0, -1)))
        for s in (-1, 1):
            for h, x, z in ((2.75, 3.62, 2.35), (1.9, 4.05, 1.15), (1.15, 4.42, 0.25)):  # три волны, к игроку ниже
                wave, lines = surf(h, (s * x, 1.05, z), 0 if s < 0 else math.pi, s)
                add("Stone", wave)
                add("Glow", lines)
            marble, gold = column((s * 2.45, 1.05, 4.15), 0.3, 3.1)
            add("Stone", marble)
            add("Gold", gold)
            parts["Gold"].append(lathe([(0.2, 4.13), (0.16, 4.2), (0.42, 4.42), (0.46, 4.52), (0.02, 4.44)], 18, (s * 2.45, 0, 4.15)))
            parts["Glow"].append(ball(0.36, (s * 2.45, 4.78, 4.15), 1, 18, 12))
            (body, fins, eyes, dots), mouth = fish_at((s * 1.28, 1.46, 3.72), s * 0.12, 0.82)
            add("Gold", body + fins)
            add("Accent", eyes)
            add("Dark", dots)
            add("Jet", jet(mouth, (s * 1.5, 1.7), 0.55, 0.1))
    return parts


def cascade(x, r, *steps):
    """Струйка по ступеням: (высота, z) каждой."""
    pts = []
    for (y0, z0), (y1, z1) in zip(steps, steps[1:]):
        pts += [(x, y0 + 0.08, z0), (x, y0 + 0.02, z1 - 0.02), (x * 1.04, y1 + 0.2, z1 - 0.1)]
    pts.append((x * 1.1, steps[-1][0], steps[-1][1] - 0.08))
    return tube(curve(pts, 2), lambda u: (r * (1 + 0.25 * u), 0.09), 8)


def trident():
    """Большой трезубец: древко, лира, гранёные наконечники. Стоит на нуле."""
    out = [tube([(0, 0, 0), (0, 3.9, 0)], lambda u: 0.17 - 0.02 * u, 12), torus(0.21, 0.06, (0, 1.75, 0), 18, 6), torus(0.21, 0.06, (0, 2.0, 0), 18, 6)]
    for s in (-1, 1):
        out.append(tube(curve([(0, 2.25, 0), (s * 0.5, 2.24, 0), (s * 0.95, 2.62, 0), (s * 0.92, 3.15, 0), (s * 0.78, 3.55, 0)], 5), lambda u: 0.17 - 0.045 * u, 10))
        out.append(swirl((s * 0.78, 2.14, 0), (s, 0, 0), (0, 1, 0), 0.32, 0.08))
    for x, y, q in ((-0.76, 3.5, 0.75), (0, 3.85, 0.95), (0.76, 3.5, 0.75)):
        out.append(tube([(x, y - 0.12, 0), (x, y, 0), (x, y + 0.26 * q, 0), (x, y + q, 0)], lambda u, k=q: ((0.08, 0.08), (0.42 * k, 0.15 * k), (0.27 * k, 0.16 * k), (0.01, 0.01))[round(u * 3)], 4))
    return out


for grade in (1, 2, 3, 4):
    models[f"pond_{grade}"] = pond(grade)
    models[f"rift_{grade}"] = rift(grade)
for grade in (1, 2, 3, 4):  # после старых мест: их случайные числа не сбиваются
    rng = random.Random(880 + grade)
    models[f"fountain_{grade}"] = fountain(grade)
wanted = [a for a in sys.argv if a in models]
models = {name: groups for name, groups in models.items() if not wanted or name in wanted}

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
    TINT = {"pond_1": (150, 120, 70), "pond_2": (60, 170, 230), "pond_3": (90, 255, 190), "pond_4": (200, 150, 255), "rift_1": (255, 140, 60), "rift_2": (255, 70, 70), "rift_3": (190, 60, 255), "rift_4": (60, 255, 255), "fountain_1": (150, 200, 170), "fountain_2": (90, 235, 225), "fountain_3": (255, 205, 70), "fountain_4": (60, 255, 200)}
    LOOK = {"Bed": (150, 128, 92), "Stone": (150, 150, 146), "Moss": (92, 158, 62), "Reed": (112, 170, 70), "Wood": (112, 76, 48), "Ground": (58, 52, 62), "Rock": (76, 68, 82), "Gold": (255, 196, 52), "Tile": (30, 186, 196), "Jet": (170, 240, 250), "Dark": (34, 36, 52)}
    for name, made in ready.items():
        kind, grade = name.split("_")
        x, y = (int(grade) - 1) * 12.5, {"pond": 0, "rift": -14, "fountain": -28}[kind]
        for key, obj in made.items():
            m = bpy.data.materials.new(name + key)
            if kind == "fountain" and key in ("Stone", "Bed"):
                m.diffuse_color = (0.93, 0.92, 0.86, 1) if key == "Stone" and grade > "1" else (0.32, 0.31, 0.27, 1) if key == "Stone" else (0.03, 0.42, 0.45, 1)
                obj.data.materials[0], obj.matrix_world = m, Matrix.Translation((x, y, 0))
                continue
            c = LOOK.get(key) or (TINT[name] if key == "Glow" else tuple((v + 255) // 2 for v in TINT[name]))
            m.diffuse_color = (*((v / 255) ** 2.2 for v in c), 1)
            obj.data.materials[0] = m
            obj.matrix_world = Matrix.Translation((x, y, 0))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 52
    cam.location = (18.75, 60, 46)
    cam.rotation_euler = (Vector((18.75, -17.5, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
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
    scene.render.resolution_x, scene.render.resolution_y = 1700, 1000
    scene.render.image_settings.file_format = "PNG" if sys.argv[-1].endswith(".png") else "JPEG"
    scene.render.filepath = os.path.abspath(sys.argv[-1])
    bpy.ops.render.render(write_still=True)
