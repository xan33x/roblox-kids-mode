"""Яйцо, которое вытаскивают из воды: гладкая форма настоящего яйца, но из множества мелких
кубиков. Высота 6 студов, 44 кубика. Собирает client/Egg, цвета там же.

blender --background --factory-startup --python-exit-code 1 --python art/harbor/egg.py -- [кадр.png]

Детали модели (цвет каждой задаёт игра):
  ShellA, ShellB — скорлупа двух близких оттенков, чтобы кубики читались;
  Gems — круглые пятна цвета редкости, у редких яиц они светятся;
  Pattern1…7 и Deco1…7 — узор и украшения биома, порядок — Config.Zones: волны и морская
    звезда, кораллы, листья, огни глубины, снег и лёд, лава и обсидиан, меандр затонувшего
    города с золотыми трезубцами и лавровым венцом;
  Crack1…Crack3 — трещины, появляются по очереди, чуть выступают над скорлупой.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
TALL, HEIGHT = 44, 6.0
CUBE = HEIGHT / TALL
WIDE = 0.385  # наибольший радиус в долях высоты

bpy.ops.wm.read_factory_settings(use_empty=True)
MARGIN = 11  # сколько кубиков оставить вокруг яйца под украшения
half = int(TALL * WIDE) + MARGIN
rng = np.random.default_rng(12)


def radius(y):
    """Радиус яйца на высоте y (0 — низ, TALL — верх), в кубиках: низ шире, макушка острее."""
    s = 2 * y / TALL - 1
    return 0 if abs(s) >= 1 else TALL * WIDE * math.sqrt(1 - s * s) * (1 - 0.16 * s) * 1.01


SHAPE = (2 * half + 2, TALL + 2 * MARGIN, 2 * half + 2)
solid = np.zeros(SHAPE, bool)
for y in range(TALL):
    r = radius(y + 0.5)
    for x in range(-half, half):
        for z in range(-half, half):
            solid[x + half + 1, y + MARGIN, z + half + 1] = math.hypot(x + 0.5, z + 0.5) <= r

SIDES = [
    ((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]),
    ((-1, 0, 0), [(0, 0, 1), (0, 1, 1), (0, 1, 0), (0, 0, 0)]),
    ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]),
    ((0, -1, 0), [(0, 0, 1), (0, 0, 0), (1, 0, 0), (1, 0, 1)]),
    ((0, 0, 1), [(1, 0, 1), (1, 1, 1), (0, 1, 1), (0, 0, 1)]),
    ((0, 0, -1), [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)]),
]


def saw(v):
    v = v % 1
    return abs(v * 2 - 1)


def spread(count, seed=0.0):
    """Точки, ровно разложенные по шару: { поворот 0…1, высота 0…1 }."""
    out = []
    for k in range(count):
        s = 1 - 2 * (k + 0.5) / count
        out.append(((k * 0.61803 + seed) % 1, (s * 0.94 + 1) / 2))
    return out


def point(turn, high):
    """Место на скорлупе и направление наружу, в кубиках от середины яйца."""
    y = high * TALL
    r, a = radius(y), turn * math.tau - math.pi
    lean = (radius(y - 0.5) - radius(y + 0.5)) if 1 < y < TALL - 1 else math.copysign(3, high - 0.5)
    at = Vector((math.cos(a) * r, y - TALL / 2, math.sin(a) * r))
    return at, Vector((math.cos(a), lean, math.sin(a))).normalized()


def crack(turn, y):
    """Номер трещины 1…3 или 0. Ломаная по кругу и ветви вверх и вниз от неё."""
    main = TALL * 0.54 + (saw(turn * 9) - 0.5) * 7 + (saw(turn * 4 + 0.3) - 0.5) * 4
    if abs(y - main) < 1.1:
        return 1
    for k, (at, up) in enumerate(((0.06, 1), (0.31, 1), (0.55, 1), (0.8, 1), (0.18, -1), (0.43, -1), (0.68, -1), (0.93, -1))):
        far = (y - main) * up
        if 0 < far < 13:
            bend = at + (saw(far / 6 + k * 0.37) - 0.5) * 0.045
            gap = abs((turn - bend + 0.5) % 1 - 0.5) * math.tau * radius(y)
            if gap < 1.15 - far * 0.05:
                return 2 if up > 0 else 3
    return 0


# Пятна редкости: одни и те же у всех яиц.
GEMS = [point(turn, high)[0] for turn, high in spread(15, 0.12)]


def gem(at):
    return min((at - g).length for g in GEMS) < 3.0


def cells(count, seed, width):
    """Сетка трещин: линии между ячейками вокруг случайных точек."""
    seeds = [point(t, h)[0] for t, h in spread(count, seed)]
    seeds = [v + Vector(rng.uniform(-3, 3, 3)) for v in seeds]

    def test(at, turn, y):
        near = sorted((at - v).length for v in seeds)[:2]
        return near[1] - near[0] < width

    return test


def waves(at, turn, y):
    s = math.sin(turn * math.tau * 7)
    return any(abs(y - base - s * 1.7) < wide for base, wide in ((10, 1.3), (15, 0.8), (31, 1.3), (36, 0.8)))


def vines(at, turn, y):
    return any(abs((turn * 1.0 + k / 3 - y / TALL * 1.35 + 0.06 * math.sin(y * 0.5)) % 1 - 0.5) * radius(y) * 6 < 1.15 for k in range(3))


STARS = [(point(t, h)[0], 0.75 + 1.1 * (k % 4 == 0)) for k, (t, h) in enumerate(spread(64, 0.4))]


def stars(at, turn, y):
    return any((at - v).length < r for v, r in STARS)


def snow(at, turn, y):
    edge = 30 + 5 * saw(turn * 7) + 2.5 * saw(turn * 17 + 0.3)
    return y > edge or y < 5 + 2.5 * saw(turn * 11)


# Один завиток меандра, сверху вниз; по кругу яйца их KEYS, клетка рисунка — примерно кубик.
KEY = ("#######.", "#.....#.", "#.###.#.", "#.#...#.", "#.#####.", "#.......", "########")
KEYS = 12


def meander(at, turn, y):
    """Греческий меандр поясом по широкому месту, тонкие полосы у макушки и у низа."""
    row = 21 - math.floor(y)
    if 0 <= row < len(KEY):
        return KEY[row][int(turn * KEYS * 8) % 8] == "#"
    return math.floor(y) in (12, 24, 35, 38) or math.floor(y) == 9 and int(turn * KEYS * 4) % 2 == 0


PATTERNS = [waves, cells(26, 0.3, 2.0), vines, stars, snow, cells(18, 0.7, 1.7), meander]


# --- Украшения: кубики снаружи скорлупы -------------------------------------------------


def stroke(grid, start, way, long, thick, bend=Vector((0, 0, 0))):
    """Ветка или шип от точки наружу; thick(u) — радиус на доле длины u."""
    at = start.copy()
    for k in range(int(long * 2) + 1):
        u = k / (long * 2)
        r = thick(u)
        for x, y, z in np.ndindex(5, 5, 5):
            v = Vector((math.floor(at.x) + x - 2, math.floor(at.y) + y - 2, math.floor(at.z) + z - 2))
            if (v + Vector((0.5, 0.5, 0.5)) - at).length <= max(r, 0.6):
                i = (int(v.x) + half + 1, int(v.y + TALL / 2) + MARGIN, int(v.z) + half + 1)
                if all(0 <= c < n for c, n in zip(i, SHAPE)):
                    grid[i] = True
        at += (way + bend * u).normalized() * 0.5


def starfish(grid):
    for turn, high in ((0.62, 0.62), (0.12, 0.36), (0.36, 0.7), (0.87, 0.33)):
        at, out = point(turn, high)
        side = out.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(out)
        for k in range(5):
            a = k * math.tau / 5 + turn * 9
            way = side * math.cos(a) + up * math.sin(a) - out * 0.16
            stroke(grid, at + out * 0.5, way.normalized(), 5.2, lambda u: 1.35 - 0.75 * u)


def corals(grid):
    for k, (turn, high) in enumerate(spread(13, 0.55)):
        at, out = point(turn, high)
        up = Vector((0, 1, 0))
        stroke(grid, at, (out + up * 0.35).normalized(), 5.5, lambda u: 1.25 - 0.35 * u)
        for side in (-1, 1):
            across = out.cross(up).normalized() * side
            stroke(grid, at + out * 2.2, (out * 0.7 + across + up * 0.5).normalized(), 3.6, lambda u: 0.95)


def leaves(grid):
    for k, (turn, high) in enumerate(spread(17, 0.2)):
        at, out = point(turn, high)
        across = out.cross(Vector((0, 1, 0))).normalized() * (1 if k % 2 else -1)
        stroke(grid, at, (out * 0.45 + across * 0.8 + Vector((0, 0.5, 0))).normalized(), 7,
               lambda u: 0.5 + 1.25 * math.sin(math.pi * min(1, u * 1.05)), Vector((0, -0.9, 0)))


def lights(grid):
    for turn, high in spread(9, 0.77):
        at, out = point(turn, high)
        way = (out + Vector((0, 0.45, 0))).normalized()
        stroke(grid, at, way, 4.5, lambda u: 0.55)
        stroke(grid, at + way * 5.4, way, 0.5, lambda u: 1.7)


def ice(grid):
    for k, (turn, high) in enumerate(spread(16, 0.33)):
        at, out = point(turn, high)
        for j in range(2 if k % 2 else 1):
            tilt = Vector(rng.uniform(-0.5, 0.5, 3))
            stroke(grid, at, (out + tilt + Vector((0, 0.25, 0))).normalized(), 7.5 - 3 * j, lambda u: 1.6 * (1 - u) + 0.45)


def spikes(grid):
    for turn, high in spread(19, 0.9):
        at, out = point(turn, high)
        stroke(grid, at, (out + Vector((0, 0.3, 0))).normalized(), 5.5, lambda u: 1.9 * (1 - u) + 0.4)


def regalia(grid):
    """Лавровый венец вокруг макушки и четыре трезубца на боках."""
    up = Vector((0, 1, 0))
    for k in range(22):  # венец: листья ёлочкой, вверх и вниз
        at, out = point(k / 22, 0.8)
        across = out.cross(up).normalized()
        stroke(grid, at + out * 0.4, across, 2.2, lambda u: 0.6)
        stroke(grid, at + out * 0.4, (out * 0.75 + across * 0.55 + up * (0.75 if k % 2 else -0.35)).normalized(), 4.4,
               lambda u: 0.5 + 0.85 * math.sin(math.pi * min(1, u * 1.05)))

    def dot(turn, high, thick):
        at, out = point(turn, high)
        stroke(grid, at + out * 0.9, out, 0.5, lambda u: thick)

    wide = math.tau * radius(TALL * 0.5)
    for k in range(4):
        turn = (k + 0.5) / 4 + 0.03
        for q in range(20):  # древко
            dot(turn, 0.24 + q * 0.0135, 0.75)
        for x in range(-9, 10):  # перекладина
            dot(turn + x * 0.5 / wide, 0.5, 0.75)
        for x, top in ((-9, 0.64), (0, 0.7), (9, 0.64)):  # зубья с остриём
            for q in range(int((top - 0.5) / 0.0135)):
                left = top - 0.5 - q * 0.0135
                dot(turn + x * 0.5 / wide, 0.5 + q * 0.0135, 0.75 if left > 0.075 else 0.6 + 14 * left)


faces = {"ShellA": [], "ShellB": [], "Gems": []}
for k in range(1, 8):
    faces[f"Pattern{k}"] = []
    faces[f"Deco{k}"] = []
for k in range(1, 4):
    faces[f"Crack{k}"] = []


def outside(grid, x, y, z):
    return [(n, c) for n, c in SIDES if not grid[x + n[0], y + n[1], z + n[2]]]


for x, y, z in np.argwhere(solid):
    sides = outside(solid, x, y, z)
    if not sides:
        continue
    px, py, pz = x - half - 1, y - MARGIN, z - half - 1
    at = Vector((px + 0.5, py + 0.5 - TALL / 2, pz + 0.5))
    turn, high = (math.atan2(at.z, at.x) + math.pi) / math.tau, py + 0.5
    cube = (px, py, pz, sides)
    faces["ShellB" if rng.random() < 0.34 else "ShellA"].append((*cube, 0.0))
    if gem(at):
        faces["Gems"].append((*cube, 0.12))
    else:
        for k, test in enumerate(PATTERNS, 1):
            if test(at, turn, high):
                faces[f"Pattern{k}"].append((*cube, 0.06))
    line = crack(turn, high)
    if line:
        faces[f"Crack{line}"].append((*cube, 0.2))
for k, build in enumerate((starfish, corals, leaves, lights, ice, spikes, regalia), 1):
    grid = np.zeros(SHAPE, bool)
    build(grid)
    grid &= ~solid
    grid[[0, -1]] = grid[:, [0, -1]] = grid[:, :, [0, -1]] = False
    both = grid | solid
    for x, y, z in np.argwhere(grid):
        sides = outside(both, x, y, z)
        if sides:
            faces[f"Deco{k}"].append((x - half - 1, y - MARGIN, z - half - 1, sides, 0.0))

material = bpy.data.materials.new("Egg")
made = []
for name, cubes in faces.items():
    verts, polys = [], []
    for px, py, pz, sides, grow in cubes:
        for _, corners in sides:
            first = len(verts)
            for cx, cy, cz in corners:
                p = [px + cx + (cx * 2 - 1) * grow, py + cy + (cy * 2 - 1) * grow - TALL / 2, pz + cz + (cz * 2 - 1) * grow]
                verts.append((p[0] * CUBE, -p[2] * CUBE, p[1] * CUBE))
            polys.append((first, first + 1, first + 2, first + 3))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], polys)
    mesh.materials.append(material)
    mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    made.append(obj)
    print(name, len(cubes), "кубиков,", len(polys) * 2, "треугольников")

path = os.path.join(HERE, "models", "egg.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True)
lo = np.min([np.array(o.bound_box).min(0) for o in made[:2]], 0)
hi = np.max([np.array(o.bound_box).max(0) for o in made[:2]], 0)
size = [round(float(v), 3) for v in (hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1])]
listing = os.path.join(HERE, "models", "manifest.json")
data = json.load(open(listing, encoding="utf-8"))
data["egg"] = {**data.get("egg", {}), "category": "egg", "size": size, "center": [0, 0, 0]}
with open(listing, "w", encoding="utf-8", newline="\n") as f:  # как в listing.py
    json.dump(dict(sorted(data.items())), f, indent=1)
    f.write("\n")

if sys.argv[-1].endswith(".png"):  # лист для проверки: все яйца, цвета — как BIOMES в client/Egg
    LOOK = [  # скорлупа, её тень, узор, украшения, пятна
        ((255, 226, 158), (246, 208, 132), (52, 196, 214), (255, 122, 74), (120, 220, 110)),
        ((255, 150, 158), (246, 128, 142), (255, 214, 206), (190, 70, 200), (80, 160, 255)),
        ((116, 178, 86), (98, 158, 74), (48, 104, 52), (168, 230, 72), (170, 90, 255)),
        ((38, 74, 166), (30, 60, 146), (96, 236, 255), (110, 250, 230), (255, 180, 40)),
        ((176, 224, 250), (156, 208, 242), (250, 253, 255), (120, 206, 255), (255, 70, 120)),
        ((66, 52, 56), (54, 42, 46), (255, 120, 26), (30, 26, 32), (255, 40, 40)),
        ((250, 240, 218), (232, 216, 184), (30, 188, 180), (255, 196, 62), (170, 90, 255)),
    ]
    scene = bpy.context.scene
    for o in made:
        o.hide_render = True
    by = {o.name: o for o in made}
    for k, look in enumerate(LOOK):
        for name, color in zip(("ShellA", "ShellB", f"Pattern{k + 1}", f"Deco{k + 1}", "Gems"), look):
            m = bpy.data.materials.new(name)
            m.diffuse_color = (*((c / 255) ** 2.2 for c in color), 1)
            copy = by[name].copy()
            copy.data = by[name].data.copy()
            copy.data.materials[0] = m
            copy.location = ((k % 4) * 8.4, 0, -(k // 4) * 8.4)
            copy.rotation_euler = (0, 0, 0.5)
            copy.hide_render = False
            scene.collection.objects.link(copy)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 34
    cam.location = (12.6, -40, 6)
    cam.rotation_euler = (Vector((12.6, 0, -4.2)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.08, 0.3, 0.42)
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.background_type = "STUDIO", "WORLD"
    shading.show_cavity = shading.show_shadows = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 1.0
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1000
    scene.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
