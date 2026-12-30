"""Затонувший город (Sunken City) для погружения (client/DiveScene): стены, уступы, выступы,
места яйца и достопримечательности. Помощники и меры — из dive.py и depths.py.

Запуск: blender -b --factory-startup -P art/harbor/atlantis.py -- [имя …]
Лицо в +Z, верх уступа и гнезда y = 0, яйцо лежит в нуле. Стена 40×34 — этаж дворца: снизу цоколь,
сверху карниз, поэтому стены a и b встают друг на друга в любом порядке.
"""

import math
import os
import sys
from contextlib import contextmanager

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dive import GLOW, MATERIALS, NEST_VIEW, SHELF_VIEW, TAU, UP, WALL_VIEW, Dive, Matrix, Vector, bmesh, edges, flat, mound, reefy, rgb
from depths import LAND_VIEW, chest, coins, ground
from props import plate, ring, spin

SEA, SUN = (72, 255, 206), (255, 210, 104)  # бирюзовый свет города и тёплый свет окон
GLOW.update({
    "dive_cliff_atlantis_a": SEA, "dive_cliff_atlantis_b": SUN,
    "dive_shelf_atlantis_a": SEA, "dive_shelf_atlantis_b": SEA,
    "dive_spur_atlantis_1": SUN, "dive_spur_atlantis_2": SUN, "dive_spur_atlantis_3": SEA,
    "dive_nest_atlantis": SEA, "dive_nest_atlantis_1": SEA, "dive_nest_atlantis_3": SEA,
    "dive_land_atlantis_1": SUN, "dive_land_atlantis": SEA, "dive_land_atlantis_3": SEA,
})
CORAL = ("r_pink", "r_orange", "r_teal", "r_red", "r_yellow")
ALL = []


# --- Материалы ----------------------------------------------------------------------------


def marble(n, light, dark, vein, algae=0.55, rough=0.34):
    """Мрамор: облака двух тонов, бирюзовые прожилки, светлые кромки, сверху пятна налёта."""
    big = n.math("ADD", n.noise(n.pos, 0.35, 5), n.math("MULTIPLY", n.tint, 0.1))
    c = n.mix(n.step(0.3, 0.68, big), rgb(*dark), rgb(*light))
    for scale, wide, power in ((0.17, 0.013, 0.75), (0.4, 0.006, 0.4)):
        line = n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.pos, scale, 5, 0.55, 1.1), 0.5))
        c = n.mix(n.math("MULTIPLY", n.step(wide, wide * 0.15, line), power), c, rgb(*vein))
    c = n.mix(n.math("MULTIPLY", n.step(0.0, -0.9, n.axis(n.normal, 2)), 0.45), c, rgb(66, 132, 136))
    c = n.mix(n.math("MULTIPLY", edges(n, 0.12), 0.6), c, rgb(255, 254, 246))
    h = n.math("MULTIPLY", big, 0.4)
    if algae:
        g = n.math("MULTIPLY", n.step(0.45, 0.85, n.axis(n.normal, 2)), n.step(0.55, 0.68, n.noise(n.pos, 0.8, 6)))
        c = n.mix(n.math("MULTIPLY", g, algae), c, n.mix(n.noise(n.pos, 4, 3), rgb(58, 150, 116), rgb(150, 208, 120)))
        h = n.math("ADD", h, n.math("MULTIPLY", g, 0.5))
    return c, rough, 0.0, h, 0.05


def sandstone(n):
    """Затонувший песчаник: тёплые слои, бирюзовый низ, сверху водоросли, пятнами кораллы."""
    big, fine = n.noise(n.pos, 0.22, 5), n.noise(n.pos, 1.8, 6, 0.62)
    wob = n.math("ADD", n.math("MULTIPLY", n.noise(n.pos, 0.2, 3), 6.0), n.math("MULTIPLY", fine, 1.6))
    layer = n.step(-0.35, 0.35, n.math("SINE", n.math("ADD", n.math("MULTIPLY", n.height(), 3.4), wob)))
    t = n.math("ADD", n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.1)), n.math("MULTIPLY", n.math("SUBTRACT", layer, 0.5), 0.2))
    t = n.math("ADD", t, n.math("MULTIPLY", n.math("SUBTRACT", fine, 0.5), 0.8))
    c = n.mix(n.step(0.18, 0.46, t), rgb(118, 122, 106), rgb(218, 170, 112))
    c = n.mix(n.step(0.5, 0.8, t), c, rgb(255, 222, 156))
    for k, color in enumerate(((240, 132, 120), (54, 182, 164))):
        spot = n.step(0.6, 0.67, n.noise(n.pos, 0.36 + 0.16 * k, 5, 0.6))
        c = n.mix(n.math("MULTIPLY", spot, 0.6), c, rgb(*color))
    up = n.axis(n.normal, 2)
    c = n.mix(n.math("MULTIPLY", n.step(0.2, -0.8, up), 0.65), c, rgb(26, 96, 104))
    c = n.mix(n.math("MULTIPLY", edges(n, 0.18), 0.6), c, rgb(255, 246, 214))
    g = n.math("MULTIPLY", n.step(0.25, 0.65, up), n.step(0.44, 0.56, n.math("ADD", n.noise(n.pos, 0.7, 6), n.math("MULTIPLY", up, 0.1))))
    c = n.mix(g, c, n.mix(n.noise(n.pos, 3.0, 4), rgb(40, 140, 108), rgb(150, 212, 124)))
    h = n.math("ADD", n.math("MULTIPLY", layer, 0.25), n.math("ADD", n.math("MULTIPLY", fine, 0.6), n.math("MULTIPLY", g, 0.6)))
    return c, 0.82, 0.0, h, 0.14


def old_metal(n, light, dark, patina, amount, rough=0.3):
    """Старое золото и бронза: тёплые переливы, местами бирюзовая патина."""
    big = n.noise(n.pos, 1.1, 5)
    c = n.mix(n.step(0.32, 0.66, n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.1))), rgb(*dark), rgb(*light))
    c = n.mix(n.math("MULTIPLY", edges(n, 0.1), 0.7), c, rgb(255, 240, 170))
    spot = n.math("MULTIPLY", n.step(0.56, 0.68, n.noise(n.pos, 1.6, 6, 0.65)), amount)
    c = n.mix(spot, c, rgb(*patina))
    metal = n.math("SUBTRACT", 0.85, n.math("MULTIPLY", spot, 0.7))
    return c, n.math("ADD", rough, n.math("MULTIPLY", spot, 0.4)), metal, n.math("ADD", n.math("MULTIPLY", big, 0.3), spot), 0.03


def mosaic(n, tile, paints):
    """Мозаика: квадратные плитки вдоль поверхности, у каждой свой цвет, швы светлые.
    paints — [(доля от 0 до 1, цвет)] по возрастанию."""
    cells, gaps = [], None
    for i in range(3):
        along = n.step(0.75, 0.65, n.math("ABSOLUTE", n.axis(n.normal, i)))  # 0 — ось смотрит из поверхности
        p = n.math("MULTIPLY", n.math("DIVIDE", n.axis(n.pos, i), tile), n.math("GREATER_THAN", along, 0.5))
        cells.append(n.math("FLOOR", p))
        far = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", p), 0.5))
        gap = n.math("MULTIPLY", n.step(0.42, 0.47, far), n.math("GREATER_THAN", along, 0.5))
        gaps = gap if gaps is None else n.math("MAXIMUM", gaps, gap)
    join = n.t.nodes.new("ShaderNodeCombineXYZ")
    for s, v in zip(join.inputs, cells):
        n.put(s, v)
    dice = n.t.nodes.new("ShaderNodeTexWhiteNoise")
    n.t.links.new(join.outputs[0], dice.inputs["Vector"])
    c = rgb(*paints[0][1])
    for start, paint in paints[1:]:
        c = n.mix(n.math("GREATER_THAN", dice.outputs["Value"], start), c, rgb(*paint))
    c = n.mix(n.math("MULTIPLY", n.step(0.45, 0.75, n.noise(n.pos, 0.7, 5)), 0.25), c, rgb(30, 100, 104))
    c = n.mix(n.math("MULTIPLY", gaps, 0.85), c, rgb(236, 226, 196))
    return c, n.math("ADD", 0.22, n.math("MULTIPLY", gaps, 0.5)), 0.0, n.math("SUBTRACT", 1.0, gaps), 0.05


def scales(n, light, dark, rim, size=0.62):
    """Чешуя рядами: lp.x — вдоль тела, lp.y — вокруг (0…1)."""
    row = n.math("DIVIDE", n.axis(n.lp, 0), size)
    odd = n.math("MULTIPLY", n.math("MODULO", n.math("FLOOR", row), 2.0), 0.5)
    u = n.math("SUBTRACT", n.math("FRACT", n.math("ADD", n.math("MULTIPLY", n.axis(n.lp, 1), 7.0), odd)), 0.5)
    v = n.math("FRACT", row)
    far = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", n.math("MULTIPLY", u, u), 2.6), n.math("MULTIPLY", v, v)))
    c = n.mix(n.step(0.1, 0.8, far), rgb(*dark), rgb(*light))
    c = n.mix(n.math("MULTIPLY", n.step(0.72, 0.86, far), 0.8), c, rgb(*rim))
    return c, 0.24, 0.0, n.step(0.95, 0.5, far), 0.06


def tiled_roof(n, light, dark):
    """Глазурованная черепица: ряды с тёмными швами."""
    a = n.step(0.0, 0.16, n.math("FRACT", n.math("DIVIDE", n.axis(n.lp, 0), 0.8)))
    b = n.step(0.0, 0.14, n.math("FRACT", n.math("DIVIDE", n.axis(n.lp, 1), 0.9)))
    k = n.math("MULTIPLY", a, b)
    c = n.mix(n.step(0.35, 0.65, n.noise(n.pos, 0.9, 4)), rgb(*dark), rgb(*light))
    return n.mix(k, rgb(16, 78, 88), c), 0.26, 0.0, k, 0.08


def striped(n, one, two, wide=0.9):
    """Полосатый навес рыночной лавки: полосы по X."""
    s = n.step(0.24, 0.26, n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("DIVIDE", n.axis(n.lp, 0), wide * 2)), 0.5)))
    c = n.mix(s, rgb(*one), rgb(*two))
    return n.mix(n.math("MULTIPLY", n.step(0.5, 0.75, n.noise(n.pos, 1.2, 5)), 0.2), c, rgb(60, 130, 124)), 0.8, 0.0, n.noise(n.pos, 5, 3), 0.03


def gilt_shell(n):
    """Золотая раковина трона: lp.x — от замка к краю, lp.y — номер ребра."""
    f = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.axis(n.lp, 1)), 0.5))
    c = n.mix(n.step(0.05, 0.45, f), rgb(186, 104, 26), rgb(255, 208, 84))
    c = n.mix(n.math("MULTIPLY", n.step(0.8, 1.0, n.axis(n.lp, 0)), 0.6), c, rgb(255, 244, 190))
    c = n.mix(n.math("MULTIPLY", n.step(0.35, 0.0, n.axis(n.lp, 0)), 0.5), c, rgb(170, 84, 24))
    return c, 0.26, 0.75, f, 0.06


def hedge(n):
    """Стриженый куст: мелкие листья, светлые сверху."""
    v = n.voronoi(n.pos, 3.2)
    c = n.mix(n.step(0.55, 0.1, v), rgb(18, 98, 66), rgb(74, 190, 92))
    c = n.mix(n.math("MULTIPLY", n.step(0.0, 1.0, n.axis(n.normal, 2)), 0.45), c, rgb(190, 236, 112))
    return c, 0.7, 0.0, n.step(0.5, 0.0, v), 0.14


BLUES = ((0, (28, 156, 164)), (0.3, (62, 206, 192)), (0.55, (16, 104, 126)), (0.72, (36, 168, 122)), (0.86, (246, 236, 206)), (0.94, (255, 198, 72)))
CREAMS = ((0, (246, 234, 206)), (0.42, (230, 208, 166)), (0.66, (70, 196, 186)), (0.8, (250, 246, 232)), (0.93, (244, 150, 128)))
MATERIALS.update({
    "a_marble": lambda n: marble(n, (255, 250, 236), (226, 214, 190), (62, 180, 176)),
    "a_cream": lambda n: marble(n, (248, 228, 190), (214, 184, 142), (96, 176, 160), 0.7, 0.5),
    "a_teal": lambda n: marble(n, (54, 178, 168), (18, 112, 122), (190, 248, 226), 0.2, 0.26),
    "a_statue": lambda n: marble(n, (255, 246, 228), (240, 222, 196), (222, 226, 208), 0.0, 0.42),
    "a_robe": lambda n: marble(n, (56, 190, 184), (20, 122, 138), (74, 198, 192), 0.0, 0.4),
    "a_gold": lambda n: old_metal(n, (255, 206, 76), (238, 158, 46), (92, 190, 158), 0.22),
    "a_bronze": lambda n: old_metal(n, (220, 150, 84), (138, 82, 46), (70, 180, 158), 0.8, 0.36),
    "a_mosaic": lambda n: mosaic(n, 0.72, BLUES),
    "a_floor": lambda n: mosaic(n, 0.72, CREAMS),
    "a_scales": lambda n: scales(n, (70, 214, 196), (14, 112, 134), (232, 255, 222)),
    "a_roof": lambda n: tiled_roof(n, (52, 190, 176), (20, 130, 142)),
    "a_awning": lambda n: striped(n, (255, 128, 112), (255, 246, 222)),
    "a_gshell": gilt_shell,
    "a_velvet": lambda n: flat(n, rgb(150, 44, 112), 0.7, 0.0, 0.25),
    "a_dark": lambda n: flat(n, rgb(14, 58, 72), 0.8, 0.0, 0.3),
    "a_wave": reefy((10, 104, 132), (40, 192, 196), (246, 255, 250), 9.0),
    "a_foam": reefy((120, 196, 206), (206, 240, 236), (255, 255, 255), 9.0),
    "c_atlantis": sandstone,
    "a_hedge": hedge,
})


def model(view, seed, tex=1024):
    """Обёртка: имя модели — имя функции, в функцию приходят модель и её случайные числа."""
    def wrap(build):
        def run():
            m = Dive(build.__name__, tex, seed)
            build(m, m.rng)
            m.finish(view=view)
        run.__name__ = build.__name__
        ALL.append(run)
        return run
    return wrap


# --- Каменное дело ----------------------------------------------------------------------------


@contextmanager
def at(m, x=0.0, y=0.0, z=0.0, turn=0.0, tilt=0.0, lean=0.0, s=1.0):
    """Своя система координат: место, поворот вокруг Y, наклон вперёд (X) и вбок (Z), размер."""
    keep = m.at
    q = Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Y") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(lean, 4, "Z") @ Matrix.Scale(s, 4)
    m.at = keep @ q if keep is not None else q
    yield
    m.at = keep


def solid(m, verts, faces, mat, local=None, tint=None):
    """Тело из граней: сторону обхода исправляет сам."""
    tmp = bmesh.new()
    vs = [tmp.verts.new(v) for v in verts]
    for f in faces:
        tmp.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    tmp.verts.index_update()
    made = [tuple(v.index for v in f.verts) for f in tmp.faces]
    tmp.free()
    m.add(verts, made, mat, local or verts, tint)


def smooth(rows, steps=3):
    """Сглаживает ряды чисел: между соседними по steps шагов."""
    p = [rows[0], *rows, rows[-1]]
    out = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t**3) for a, b, c, d in zip(*p[i - 1 : i + 3])))
    return [*out, tuple(p[-2])]


def band(m, pts, normal, w, d, mat, closed=False):
    """Плоская лента по точкам с ровными углами: узоры, рамы, линии мозаики. normal — вектор или
    список по точкам; лента утоплена на 0.1 и выступает на d."""
    p = [Vector(v) for v in pts]
    k = len(p)
    nrm = [Vector(v).normalized() for v in normal] if isinstance(normal, list) else [Vector(normal).normalized()] * k
    verts, faces = [], []
    for i in range(k):
        a = (p[i] - p[i - 1]) if (i or closed) else (p[1] - p[0])
        b = (p[(i + 1) % k] - p[i]) if (i < k - 1 or closed) else a
        s0, s1 = nrm[i].cross(a).normalized(), nrm[i].cross(b).normalized()
        s = (s0 + s1).normalized() if (s0 + s1).length > 0.1 else s1
        s = s * (w / 2 / max(0.45, s.dot(s1)))
        verts += [p[i] - s - nrm[i] * 0.1, p[i] - s + nrm[i] * d, p[i] + s + nrm[i] * d, p[i] + s - nrm[i] * 0.1]
    for i in range(k if closed else k - 1):
        j = (i + 1) % k
        faces += [(i * 4 + q, j * 4 + q, j * 4 + (q + 1) % 4, i * 4 + (q + 1) % 4) for q in range(4)]
    if not closed:
        faces += [(0, 1, 2, 3), tuple((k - 1) * 4 + q for q in range(4))]
    solid(m, verts, faces, mat)


def keys(m, place, long, size, mat="glow", d=0.08, rails=True):
    """Греческий меандр длиной long и высотой size. place(u, v) -> (точка, наружу)."""
    count = max(1, round(long / (size * 1.35)))
    step, u, w = long / count, size / 4, size * 0.1

    def line(row):
        got = [place(*q) for q in row]
        band(m, [g[0] for g in got], [g[1] for g in got], w, d, mat)

    for k in range(count):
        x = k * step + step * 0.12
        q = step * 0.76
        line([(x, 0.0), (x, u * 3.2), (x + q, u * 3.2), (x + q, u * 1.2), (x + q * 0.42, u * 1.2), (x + q * 0.42, u * 2.2)])
    if rails:
        n = max(2, count + 1)
        line([(long * i / (n - 1), 0.0) for i in range(n)])


def facing(x, y, z):
    """Место для узора на стене, что смотрит на зрителя."""
    return lambda u, v: (Vector((x + u, y + v, z)), Vector((0, 0, 1)))


def rounded(r, y, a0, z=0.0, squash=1.0):
    """Место для узора на круглой стенке радиуса r, от угла a0."""
    def place(u, v):
        a = a0 - u / r
        return Vector((math.cos(a) * r, y + v, z + math.sin(a) * r * squash)), Vector((math.cos(a), 0, math.sin(a)))
    return place


def shaft(m, h, r, mat="a_marble", broken=0.0, flutes=9, low=1.0, high=0.84):
    """Ствол колонны с желобками; broken — насколько рваный верх."""
    n, verts, local = flutes * 3, [], []
    rows = ((0, low), (0.36, low * 0.985), (0.72, low * 0.35 + high * 0.6), (1, high))
    turn = m.rng.uniform(0, 6)
    for i, (t, k) in enumerate(rows):
        for j in range(n):
            a = j / n * TAU
            q = r * k * (0.86 if j % 3 == 2 else 1.0)
            y = h * t
            if broken and i == 3:
                y += broken * (math.sin(a + turn) * 0.9 + m.rng.uniform(-0.45, 0.45))
            verts.append((math.cos(a) * q, y, math.sin(a) * q))
            local.append((math.cos(a) * q, y, math.sin(a) * q))
    faces = [(i * n + j, (i + 1) * n + j, (i + 1) * n + (j + 1) % n, i * n + (j + 1) % n) for i in range(3) for j in range(n)]
    faces += [tuple(range(n)), tuple(reversed(range(3 * n, 4 * n)))]
    m.add(verts, faces, mat, local, None)


def capital(m, y, r, mat="a_marble", trim="a_gold"):
    """Капитель: золотое кольцо, подушка, завитки по бокам и плита."""
    m.lathe((0, y - r * 0.06, 0), [(r * 0.8, 0), (r * 0.98, r * 0.1), (r * 0.98, r * 0.22), (r * 0.84, r * 0.3)], trim, 14)
    m.lathe((0, y + r * 0.2, 0), [(r * 0.84, 0), (r * 1.12, r * 0.34), (r * 1.2, r * 0.55)], mat, 14)
    for s in (-1, 1):
        spin(m, (s * r * 1.02, y + r * 0.5, -r * 1.12), (0, 0, 1), [(r * 0.4, 0), (r * 0.44, r * 0.2), (r * 0.36, r * 1.12), (r * 0.44, r * 2.04), (r * 0.4, r * 2.24)], mat, 10)
        for z in (-1, 1):
            spin(m, (s * r * 1.02, y + r * 0.5, z * r * 1.08), (0, 0, z), [(r * 0.2, 0), (r * 0.2, r * 0.1), (r * 0.08, r * 0.16)], trim, 7)
    m.box((0, y + r * 0.96, 0), (r * 2.7, r * 0.34, r * 2.5), mat, chamfer=r * 0.07)
    return y + r * 1.13


def column(m, h, r, mat="a_marble", broken=0.0, trim="a_gold"):
    """Колонна высотой h от пола: плита, кольцо, ствол, капитель. Сломанная — без капители."""
    m.box((0, r * 0.17, 0), (r * 2.8, r * 0.54, r * 2.8), mat, chamfer=r * 0.08)
    m.lathe((0, r * 0.4, 0), [(r * 1.26, 0), (r * 1.34, r * 0.16), (r * 1.2, r * 0.34), (r * 1.06, r * 0.4)], trim if not broken else mat, 14)
    top = h if broken else h - r * 1.13
    with at(m, y=r * 0.7):
        shaft(m, top - r * 0.7, r, mat, broken * r)
    if not broken:
        capital(m, top, r, mat, trim)


def drum(m, x, y, z, r, long, turn, roll=0.0, mat="a_marble"):
    """Упавший барабан колонны: лежит на боку."""
    with at(m, x, y, z, turn, roll, math.pi / 2):
        with at(m, y=-long / 2):
            shaft(m, long, r, mat, 0.12 * r, 9, 1.0, 0.96)


def arch(m, rin, rout, deep, count, mat="a_marble", a0=0.0, a1=math.pi, skip=(), key="a_gold", squash=1.0):
    """Арка из клиньев лицом к зрителю, центр в нуле; key — цвет замкового камня."""
    wide = (a1 - a0) / count
    for k in range(count):
        if k in skip:
            continue
        a = a0 + wide * (k + 0.5)
        mid = key and k == count // 2 and count % 2
        far = (rin + rout) / 2 + (0.18 if mid else 0)
        m.box((math.cos(a) * far, math.sin(a) * far * squash, 0), (rout - rin + (0.4 if mid else m.rng.uniform(-0.05, 0.12)), wide * rout * 1.0, deep + (0.5 if mid else m.rng.uniform(-0.1, 0.1))), key if mid else mat, Matrix.Rotation(a, 3, "Z"), chamfer=0.1)


def blocks(m, x0, x1, y, h, deep, front, mat, wide=(3.6, 6.4), jut=0.3, gap=0.0):
    """Ряд тёсаных камней от x0 до x1: у каждого своя длина и выступ."""
    r, x = m.rng, x0
    while x < x1 - 0.05:
        w = r.uniform(*wide)
        if x1 - x - w < wide[0] * 0.6:
            w = x1 - x
        z = front + r.uniform(-jut, jut)
        m.box((x + w / 2, y + h / 2, z - deep / 2), (w - gap, h - gap, deep), mat if r.random() > 0.2 else "a_marble", chamfer=0.16)
        x += w


def paving(m, x0, x1, z0, z1, step, y, mats, keep=0.86, high=0.95, round_=None):
    """Плиты пола: стоят почти ровно, часть пропала. round_ — радиус круглой площадки."""
    r = m.rng
    nx, nz = max(1, round((x1 - x0) / step)), max(1, round((z1 - z0) / step))
    dx, dz = (x1 - x0) / nx, (z1 - z0) / nz
    for i in range(nx):
        for j in range(nz):
            x, z = x0 + dx * (i + 0.5), z0 + dz * (j + 0.5)
            if r.random() > keep or round_ and math.hypot(x, z) > round_:
                continue
            q = Matrix.Rotation(r.uniform(-0.03, 0.03), 3, "X") @ Matrix.Rotation(r.uniform(-0.03, 0.03), 3, "Z") @ Matrix.Rotation(r.uniform(-0.05, 0.05), 3, "Y")
            m.box((x, y - high / 2 + r.uniform(-0.06, 0.06), z), (dx * 0.95, high, dz * 0.95), mats[(i + j) % len(mats)], q, chamfer=0.08)


def steps(m, x, z, wide, deep, count, y=0.0, rise=0.7, mat="a_marble", run=0.9):
    """Лестница: верхняя ступень глубиной deep от z назад, остальные спускаются к зрителю."""
    for k in range(count):
        m.box((x, y + rise * (count - k - 0.5), z - deep / 2 + run * k / 2), (wide + k * run * 1.1, rise * 1.02, deep + run * k), mat, chamfer=0.1)
    return y + rise * count


# --- Утварь и статуи --------------------------------------------------------------------------


def amphora(m, s=1.0, mat="clay"):
    """Амфора: пузатая, с двумя ручками. Стоит в нуле."""
    with at(m, s=s):
        m.lathe((0, 0, 0), [(0.42, 0), (0.4, 0.2), (1.05, 0.95), (1.32, 2.0), (1.0, 3.1), (0.46, 3.8), (0.46, 4.4), (0.76, 4.7), (0.72, 4.86), (0.4, 4.8), (0.34, 4.3)], mat, 16)
        for q in (-1, 1):
            m.tube([(q * 1.02, 3.0, 0), (q * 1.5, 3.6, 0), (q * 1.24, 4.3, 0), (q * 0.44, 4.36, 0)], 0.15, mat, 6)


def flame(m, y, s):
    """Бирюзовый огонь: крупный язык и три поменьше."""
    with m.glow():
        m.lathe((0, y, 0), [(s * 0.42, 0), (s * 0.66, s * 0.4), (s * 0.5, s * 1.0), (s * 0.2, s * 1.6), (s * 0.02, s * 2.1)], "glow", 9)
        for k in range(3):
            a = k / 3 * TAU + 0.7
            d = Vector((math.cos(a), 0, math.sin(a))) * s
            m.tube([d * 0.36 + UP * y, d * 0.66 + UP * (y + s * 0.5), d * 0.52 + UP * (y + s * 1.0), d * 0.74 + UP * (y + s * 1.4)], [s * 0.24, s * 0.26, s * 0.15, s * 0.02], "glow", 6)


def brazier(m, x, z, h, s=1.0, y=0.0):
    """Жаровня: золотая чаша на трёх гнутых ногах, в ней бирюзовый огонь."""
    with at(m, x, y, z):
        for k in range(3):
            a = k / 3 * TAU + 0.5
            d = Vector((math.cos(a), 0, math.sin(a))) * s
            m.tube([d * 1.05 - UP * 0.35, d * 0.78 + UP * 0.2, d * 0.34 + UP * h * 0.5, d * 0.7 + UP * h], [0.2 * s, 0.13 * s, 0.13 * s, 0.17 * s], "a_gold", 6)
        ring(m, (0, h * 0.5, 0), (0, 1, 0), 0.36 * s, 0.1 * s, "a_gold", 10, 5)
        m.lathe((0, h - 0.12 * s, 0), [(0.3 * s, 0), (0.86 * s, 0.24 * s), (1.16 * s, 0.66 * s), (1.26 * s, 0.98 * s), (1.0 * s, 0.98 * s), (0.8 * s, 0.7 * s)], "a_gold", 14)
        flame(m, h + 0.5 * s, s * 0.92)


def trident(m, h, r=0.24, mat="a_gold", gem=True):
    """Трезубец остриём вверх: стоит в нуле, высота h."""
    k = h * 0.24
    y = h - k * 1.32
    m.tube([(0, 0, 0), (0, y + k * 0.2, 0)], [r, r * 0.92], mat, 9)
    for t in (0.14, 0.4, 0.66):
        m.lathe((0, y * t, 0), [(r, 0), (r * 1.5, r * 0.3), (r * 1.5, r * 0.8), (r, r * 1.1)], mat, 9)
    m.lathe((0, y - k * 0.16, 0), [(r, 0), (r * 2.1, k * 0.1), (r * 1.7, k * 0.22), (r, k * 0.32)], mat, 10)
    for s in (-1, 1):
        m.creep([(0, y + k * 0.02, 0), (s * k * 0.36, y + k * 0.04, 0), (s * k * 0.52, y + k * 0.36, 0), (s * k * 0.44, y + k * 0.86, 0)], r * 1.1, r * 0.8, mat, 7, 0.0)
        spin(m, (s * k * 0.44, y + k * 0.76, 0), (0, 1, 0), [(r * 0.6, 0), (r * 2.1, k * 0.04), (r * 1.1, k * 0.2), (0.01, k * 0.42)], mat, 4, False)
    m.tube([(0, y, 0), (0, y + k * 0.98, 0)], [r * 1.1, r * 0.8], mat, 8)
    spin(m, (0, y + k * 0.86, 0), (0, 1, 0), [(r * 0.6, 0), (r * 2.5, k * 0.05), (r * 1.3, k * 0.24), (0.01, k * 0.48)], mat, 4, False)
    if gem:
        with m.glow():
            m.blob((0, y + k * 0.08, r * 0.8), (r * 1.25,) * 3, "glow", 2)


def fin(m, root, u, v, r, a0, a1, lobes, mat, thick=0.2):
    """Плавник-веер от root: складки гармошкой в плоскости (u, v) от угла a0 до a1, край волной."""
    root, u, v = Vector(root), Vector(u).normalized(), Vector(v).normalized()
    v = (v - u * v.dot(u)).normalized()
    w, n = u.cross(v), lobes * 2 + 1
    verts = []
    for side in (1, -1):
        verts.append(root + w * side * thick)
        for i in range(n):
            a = a0 + (a1 - a0) * i / (n - 1)
            d, far = u * math.cos(a) + v * math.sin(a), 1.0 if i % 2 else 0.88
            fold = w * thick * (0.75 if i % 2 else -0.75)
            verts.append(root + d * r * 0.62 * far + fold + w * side * thick * 0.6)
            verts.append(root + d * r * far + fold * 0.6 + w * side * thick * 0.25)
    k = n * 2 + 1
    faces = []
    for q in (0, k):
        faces += [(q, q + 1 + 2 * i, q + 3 + 2 * i) for i in range(n - 1)]
        faces += [(q + 1 + 2 * i, q + 2 + 2 * i, q + 4 + 2 * i, q + 3 + 2 * i) for i in range(n - 1)]
    rim = [0, 1] + [2 + 2 * i for i in range(n)] + [2 * n - 1]
    faces += [(x, y, y + k, x + k) for x, y in zip(rim, rim[1:] + rim[:1])]
    solid(m, verts, faces, mat)


# Рыба-страж: путь от губ через голову, грудь и живот к хвосту: высота, вперёд, полуширина, полутолщина.
GUARD = [(6.05, 3.95, 0.85, 0.5), (6.2, 3.5, 1.2, 0.9), (6.5, 2.6, 1.55, 1.45), (6.6, 1.5, 1.85, 1.85), (5.9, 0.5, 1.95, 2.0), (4.6, 0.0, 1.95, 2.0), (3.1, -0.1, 1.75, 1.85), (1.75, -0.7, 1.4, 1.45), (1.15, -1.9, 1.0, 1.05), (1.45, -3.1, 0.7, 0.75), (2.7, -3.95, 0.5, 0.6), (4.3, -4.0, 0.32, 0.6)]


def guardian(m, body="a_scales", trim="a_gold", seg=14, fine=2, crown=True):
    """Рыба-страж высотой около 9: сидит на хвосте, грудь колесом, большие глаза, золотые плавники."""
    rows = smooth(GUARD, fine)
    verts, local, long = [], [], 0.0
    spine = [Vector((0, y, z)) for y, z, _, _ in rows]
    outs = []
    for i, (p, (_, _, w, h)) in enumerate(zip(spine, rows)):
        d = (spine[min(i + 1, len(rows) - 1)] - spine[max(i - 1, 0)]).normalized()
        out = d.cross(Vector((1, 0, 0)))  # к спине
        outs.append(out)
        long += (p - spine[i - 1]).length if i else 0
        for k in range(seg):
            a = k / seg * TAU
            verts.append(p + Vector((math.cos(a) * w, 0, 0)) + out * math.sin(a) * h)
            local.append((long, abs(2 * k / seg - 1), i / len(rows)))
    n = len(rows)
    faces = [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for i in range(n - 1) for k in range(seg)]
    faces += [tuple(range(seg)), tuple((n - 1) * seg + k for k in range(seg))]
    solid(m, verts, faces, body, local, 0.0)
    back = 1 if outs[n // 3].z < 0 else -1
    for k, i in enumerate(range(int(n * 0.3), int(n * 0.8), max(1, fine))):  # гребень по спине
        o = outs[i] * back
        m.shard(spine[i] + o * rows[i][3] * 0.8, o + UP * 0.5, 0.42, 2.1 - 0.2 * abs(k - 1), trim, 5, 0.5)
    fin(m, (0, 4.0, -4.0), (0, 1, -0.2), (0, 0.2, 1), 4.2, -1.05, 1.05, 5, trim, 0.3)
    for s in (-1, 1):
        fin(m, (s * 1.6, 4.5, 0.6), (s * 1, 0.1, -0.5), (0, 1, 0), 3.4, -0.75, 0.8, 4, trim, 0.26)
        fin(m, (s * 1.1, 2.0, 0.6), (s * 1, -0.2, 0.7), (0, 1, 0.3), 2.0, -0.6, 0.6, 3, trim, 0.24)
        c, d = Vector((s * 1.36, 7.1, 2.35)), Vector((s * 0.8, 0.14, 0.72)).normalized()
        ring(m, c, d, 0.72, 0.17, trim, 14, 6)
        with m.glow():
            m.blob(c, (0.64, 0.68, 0.64), "glow", 2)
        m.blob(c + d * 0.5, (0.26, 0.36, 0.26), "a_dark", 2)
        m.tube([(s * 1.62, 7.8, 0.6), (s * 2.0, 6.6, 0.3), (s * 1.9, 5.4, 0.9)], [0.1, 0.2, 0.1], trim, 6)  # жабры
    line = [k / 14 * TAU for k in range(14)]  # улыбка: губы загнуты вверх по краям
    m.tube([(math.cos(a) * 0.98, 5.86 + math.sin(a) * 0.36 + 0.34 * math.cos(a) ** 2, 4.02 - 0.45 * math.cos(a) ** 2) for a in line], 0.2, trim, 6, closed=True)
    m.blob((0, 5.96, 3.86), (0.86, 0.36, 0.28), "a_dark", 2)
    if crown:
        with at(m, 0, 8.0, 1.3, 0, -0.12):
            m.lathe((0, 0, 0), [(1.0, 0), (1.14, 0.7), (0.9, 0.7), (0.8, 0.3)], trim, 14)
            for k in range(6):
                a = k / 6 * TAU + math.pi / 6
                m.shard((math.cos(a) * 1.04, 0.45, math.sin(a) * 1.04), (math.cos(a) * 0.3, 1, math.sin(a) * 0.3), 0.26, 1.3, trim, 5, 0.3)


def gear(m, r, teeth, thick, mat="a_bronze", spokes=5):
    """Бронзовая шестерня лицом к зрителю: зубцы, окошки, ступица."""
    line = []
    for k in range(teeth):
        a, w = k / teeth * TAU, TAU / teeth
        for t, q in ((0.0, 0.86), (0.2, 1.0), (0.48, 1.0), (0.68, 0.86)):
            line.append((math.cos(a + w * t) * r * q, math.sin(a + w * t) * r * q, 0))
    plate(m, line, (0, 0, 1), thick, mat)
    ring(m, (0, 0, thick), (0, 0, 1), r * 0.76, r * 0.05, mat, 24, 5)
    for k in range(spokes):
        a = k / spokes * TAU + 0.3
        spin(m, (math.cos(a) * r * 0.48, math.sin(a) * r * 0.48, thick - 0.05), (0, 0, 1), [(r * 0.19, 0), (r * 0.19, 0.1)], "a_dark", 10)
    spin(m, (0, 0, thick - 0.05), (0, 0, 1), [(r * 0.22, 0), (r * 0.22, r * 0.12), (r * 0.12, r * 0.2)], "a_gold", 12)


def garden(m, count, box, size=(2.0, 3.2), gap=2.6, far=None):
    """Кораллы и трава по верху: пучками, не гуще gap."""
    m.sight()
    r = m.rng
    for k, (p, d) in enumerate(m.above(count, box, gap, -2.5, 0.6)):
        if p.y > 1.6 or far and math.hypot(p.x, p.z) < far:
            continue
        if k % 3 == 0:
            m.tuft(p - UP * 0.25, "weed", 7, r.uniform(2.6, 4.4), 0.5, 1.4)
        else:
            m.bush(p - UP * 0.1, d, r.uniform(*size), CORAL[k % 5], 5, 1, 0.13, 4)


# --- Стены ------------------------------------------------------------------------------------


LOW, HIGH = -14.2, 12.4  # между цоколем и карнизом


def storey(m, holes):
    """Этаж дворца: цоколь, ряды камней с проёмами holes [(x0, x1, y0, y1)], пояс узора и карниз."""
    m.box((0, 0, -8.2), (42, 34, 5), "c_atlantis")
    blocks(m, -21, 21, -17, 1.5, 7.5, 2.0, "a_cream", (4, 7), 0.12)
    blocks(m, -21, 21, -15.5, 1.3, 6.8, 1.3, "a_cream", (4, 7), 0.1)
    rows = 7
    h = (HIGH - LOW) / rows
    for i in range(rows):
        y, x = LOW + i * h, -21.0
        for x0, x1, y0, y1 in sorted(holes):
            if y0 < y + h * 0.5 < y1:
                blocks(m, x, x0, y, h, 6.4, 0.0, "a_cream", (3.4 + i % 2, 6.2))
                x = x1
        blocks(m, x, 21, y, h, 6.4, 0.0, "a_cream", (3.4 + i % 2, 6.2))
    blocks(m, -21, 21, HIGH, 1.1, 7.4, 1.2, "a_marble", (7, 10), 0.05)
    m.box((0, 14.7, -2.8), (42, 2.4, 7), "a_teal")
    keys(m, facing(-20.6, 13.8, 0.72), 41.2, 1.6, "a_gold")
    for k in range(21):  # зубчики под карнизом
        m.box((-20 + k * 2, 15.55, 0.9), (0.95, 0.6, 1.6), "a_marble")
    blocks(m, -21, 21, 15.8, 1.2, 9, 3.0, "a_marble", (6, 9), 0.1)


def niche(m, x, y, wide, tall):
    """Ниша: дно из мозаики, арка сверху, полочка снизу. Проём под неё оставляет storey."""
    r = wide / 2
    m.box((x, y + tall / 2, -5.0), (wide + 1, tall + 1, 1.4), "a_mosaic")
    with at(m, x, y + tall - r, -1.9):
        arch(m, r * 0.98, r * 1.5, 5.6, 9)
    m.box((x, y - 0.2, -0.6), (wide + 1.4, 0.9, 5.6), "a_marble", chamfer=0.14)


def rubble(m, spots):
    """Скала прорастает сквозь кладку: [(x, y, размер, выступ)]."""
    r = m.rng
    for x, y, s, out in spots:
        for k in range(3):
            a = k * 2.4 + x
            m.crag((x + math.cos(a) * s * 0.3, y + math.sin(a) * s * 0.3, out - 3.2 + 0.4 * k), (s * r.uniform(0.7, 1), s * r.uniform(0.6, 0.9), 6.4), "c_atlantis", r.uniform(-0.4, 0.4), (r.uniform(-0.15, 0.15), r.uniform(-0.3, 0.3)), 0.32)


def reef_up(m, count, box, clear=(), size=(2.6, 4.0), gap=3.4):
    """Кораллы и актинии на стене; clear — где их быть не должно [(x0, x1, y0, y1)]."""
    m.sight()
    r = m.rng
    spots = [q for q in m.front(count * 3, box, -0.3, gap) if not any(x0 < q[0].x < x1 and y0 < q[0].y < y1 for x0, x1, y0, y1 in clear)]
    for k, (p, d) in enumerate(spots[:count]):
        if k % 4 == 3:
            m.whorl(p, d, 2.4, "r_teal" if k % 8 == 3 else "r_pink", 11)
        else:
            m.bush(p, d, r.uniform(*size), CORAL[(k * 3) % 5], 5, 1, 0.13, 4)


@model(WALL_VIEW, 401)
def dive_cliff_atlantis_a(m, r):
    """Стена дворца: ниша с рыбой-стражем между колонн, мозаика со светящейся рыбой, балкон."""
    storey(m, [(-12.6, -4.4, LOW + 1.4, 5.4), (2.6, 14.4, -10.6, 0.8)])
    niche(m, -8.5, LOW + 1.8, 7.4, 17.4)
    with at(m, -8.5, LOW + 2.2, 0.2):
        m.box((0, 0.5, -0.4), (5.0, 1.5, 4.4), "a_marble", chamfer=0.14)
        with at(m, 0, 0.9, -0.2, 0.62, s=1.12):
            guardian(m, seg=12, fine=1)
    for x in (-15.0, -2.0):
        with at(m, x, LOW, 1.0):
            column(m, HIGH - LOW, 1.6)
    # Мозаичная картина: рыба из светлых линий и волны.
    m.box((8.5, -4.9, -2.6), (12.4, 12.0, 4.4), "a_mosaic")
    band(m, [(2.7, -10.7, 0), (14.3, -10.7, 0), (14.3, 0.9, 0), (2.7, 0.9, 0)], (0, 0, 1), 0.7, 0.5, "a_gold", True)
    face = -0.42
    with m.glow():
        body = [(8.2 + 3.7 * math.cos(a), -4.4 + 2.3 * math.sin(a) * (1 - 0.12 * math.cos(a)), face) for a in [0.42 + (TAU - 0.84) * k / 22 for k in range(23)]]
        band(m, body + [(13.2, -6.6, face), (12.4, -4.4, face), (13.2, -2.2, face)], (0, 0, 1), 0.34, 0.16, "glow", True)
        m.tube([(6.4 + math.cos(k / 10 * TAU) * 0.5, -3.7 + math.sin(k / 10 * TAU) * 0.5, face + 0.08) for k in range(10)], 0.16, "glow", 5, closed=True)
        for y in (-8.0, -9.2):
            band(m, [(3.4 + k * 0.51, y + 0.36 * math.sin(k * 1.05), face) for k in range(21)], (0, 0, 1), 0.28, 0.16, "glow")
    # Балкон с амфорой и садом.
    for x in (3.6, 8.4, 13.2):
        m.box((x, 2.4, 1.2), (1.1, 2.0, 3.2), "a_marble", Matrix.Rotation(0.3, 3, "X"), chamfer=0.12)
    m.box((8.4, 3.8, 1.6), (13.0, 1.0, 6.6), "a_marble", chamfer=0.16)
    with at(m, 5.4, 4.2, 3.0, 0.4):
        amphora(m, 0.95)
    with at(m, 11.4, 4.9, 2.9, 0.4, 0, 1.36):
        amphora(m, 0.72, "clay_plain")
    m.bush((8.4, 4.2, 3.2), UP, 4.0, "r_pink", 6, 1, 0.125, 5)
    m.bush((13.6, 4.2, 2.8), UP, 2.8, "r_orange", 6, 1, 0.12, 5)
    rubble(m, ((18.4, 8.6, 6.4, 1.9), (19.2, -13.0, 7.4, 2.4), (-19.4, -9.0, 5.6, 1.8)))
    reef_up(m, 7, (-20, 20, -16, 12), ((1.5, 15.5, -12, 9), (-13, -4, -14, 6)))
    for x in (0.4, 6.0, 17.0):
        m.ribbon((x, 16.1, 2.9), -r.uniform(5, 9), 0.9, "weed", (0, 0.4), 0.5)


@model(WALL_VIEW, 402)
def dive_cliff_atlantis_b(m, r):
    """Стена с морскими часами: бронзовые шестерни в круглом проёме, пилястры, малая ниша."""
    storey(m, [(-5.6, 9.6, -7.8, 7.4), (12.2, 18.0, -12.0, -1.0)])
    c = Vector((2.0, -0.4, 0))
    m.box((2.0, -0.6, -4.2), (15.6, 18.6, 4.4), "a_cream")
    # Круглые часы: мозаичный диск в каменном кольце, на нём шестерни и светящийся трезубец.
    with at(m, c.x, c.y, -1.6):
        spin(m, (0, 0, -3), (0, 0, 1), [(8.6, 0), (8.6, 3.2)], "a_mosaic", 32)
        arch(m, 7.0, 9.6, 5.2, 24, "a_marble", 0, TAU, key=None)
        ring(m, (0, 0, 2.5), (0, 0, 1), 7.2, 0.34, "a_gold", 32, 6)
        with m.glow():
            ring(m, (0, 0, 0.3), (0, 0, 1), 6.2, 0.2, "glow", 32, 5)
            for k in range(12):
                a = k / 12 * TAU
                d = Vector((math.cos(a), math.sin(a), 0))
                m.tube([d * 5.0 + Vector((0, 0, 0.26)), d * (5.7 if k % 3 else 6.0) + Vector((0, 0, 0.26))], 0.2, "glow", 5)
        with at(m, -1.5, 1.0, 0.1):
            gear(m, 3.5, 18, 0.9)
        with at(m, 2.6, -1.7, 0.1, lean=0.12):
            gear(m, 2.3, 12, 1.2, "a_gold", 4)
        with at(m, 1.9, 3.1, 0.1, lean=0.2):
            gear(m, 1.6, 9, 0.8, "a_bronze", 3)
        for a, long, w in ((2.2, 5.0, 0.42), (0.5, 3.6, 0.5)):  # стрелки
            d = Vector((math.cos(a), math.sin(a), 0))
            band(m, [Vector((-1.5, 1.0, 1.55)) - d * 0.8, Vector((-1.5, 1.0, 1.55)) + d * long * 0.8, Vector((-1.5, 1.0, 1.55)) + d * long], (0, 0, 1), w, 0.2, "a_gold")
    for x in (-18.0, -10.6):
        with at(m, x, LOW, 1.0):
            column(m, HIGH - LOW, 1.5)
    with at(m, -14.3, 0.2, 0.0):  # знак города между колонн
        m.box((0, 0, 0.1), (4.4, 7.4, 0.8), "a_teal", chamfer=0.14)
        with at(m, 0, -3.1, 0.62):
            trident(m, 6.2, 0.2, gem=False)
    niche(m, 15.1, -11.8, 5.2, 10.4)
    with at(m, 15.1, -11.6, 0.0):
        amphora(m, 1.35)
    with m.glow():
        for k in range(5):
            m.blob((13.4 + k * 0.85, -11.35 - 0.08 * (k % 2), 1.4), (0.3,) * 3, "glow", 1)
    m.box((14.6, 5.6, 0.3), (8.2, 4.6, 1.4), "a_marble", chamfer=0.2)  # фриз с волной
    band(m, [(10.7, 3.5, 1.0), (18.5, 3.5, 1.0), (18.5, 7.7, 1.0), (10.7, 7.7, 1.0)], (0, 0, 1), 0.4, 0.3, "a_gold", True)
    for k in range(3):
        x = 12.3 + k * 2.3
        band(m, [(x - 1.1, 4.5, 1.0)] + [(x + math.cos(a) * q, 5.6 + math.sin(a) * q, 1.0) for a, q in [(-2.2 + t * 0.62, 1.15 - 0.1 * t) for t in range(9)]], (0, 0, 1), 0.36, 0.3, "a_teal")
    rubble(m, ((-18.4, -12.4, 7.0, 2.3), (19.0, 10.2, 5.6, 1.7), (3.0, -14.0, 6.6, 2.2)))
    m.box((-14.3, -10.4, 1.4), (5.6, 1.0, 6.0), "a_marble", chamfer=0.16)
    m.bush((-15.4, -10.0, 3.0), UP, 3.8, "r_orange", 6, 1, 0.125, 5)
    m.bush((-12.8, -10.0, 3.2), UP, 2.8, "r_pink", 6, 1, 0.12, 5)
    reef_up(m, 6, (-20, 20, -16, 12), ((-7.5, 11.5, -10, 9), (10, 20, 2, 9), (11, 19, -13, 0), (-17, -11.4, -5, 6)))
    for x in (-14.0, 11.0):
        m.ribbon((x, 16.1, 2.9), -r.uniform(5, 8), 0.9, "weed", (0, 0.4), 0.5)


# --- Уступы -----------------------------------------------------------------------------------


@model(SHELF_VIEW, 403)
def dive_shelf_atlantis_a(m, r):
    """Уступ со сломанными колоннами: одна упала, рядом капитель и амфоры."""
    m.shelf(18, 11, "c_atlantis")
    paving(m, -6.2, 6.6, 0.6, 9.0, 2.1, 0.3, ("a_floor", "a_marble"), 0.84)
    with at(m, -5.0, 0.2, 2.8, 0.2, 0, 0.03):
        column(m, 12.5, 1.25)
    with at(m, 0.0, 0.2, 2.5, 0.5):
        column(m, 12.6, 1.25)
    with at(m, 5.4, 0.2, 2.8, 0.9, 0, -0.05):
        column(m, 6.0, 1.25, broken=0.8)
    m.box((-2.2, 13.1, 2.7), (9.8, 1.3, 2.7), "a_marble", Matrix.Rotation(0.03, 3, "Z"), chamfer=0.14)  # обломок балки
    with m.glow():
        keys(m, lambda u, v: (Vector((-6.9 + u, 12.5 + v + 0.03 * u, 4.02)), Vector((0, 0, 1))), 9.4, 1.0)
    drum(m, 1.2, 1.2, 6.6, 1.15, 3.4, 0.22)
    drum(m, 5.0, 1.2, 6.0, 1.1, 2.6, -0.35)
    with at(m, 6.6, 0.5, 8.0, 0.4, 0.24, 0.16):
        capital(m, -0.4, 0.95)
    with at(m, *ground(m, -5.4, 6.2, 0.1), 0.4):
        amphora(m, 0.8)
    with at(m, -2.6, ground(m, -3.4, 7.6).y + 0.85, 7.6, 0.5, 0, 1.42):
        amphora(m, 0.68)
    m.bush((-2.4, 0.2, 4.8), UP, 2.8, "r_pink", 6, 1, 0.125, 5)
    m.bush((3.0, 0.2, 4.6), UP, 3.2, "r_orange", 6, 1, 0.125, 5)
    for x, z, h in ((-7.4, 3.6, 5.0), (2.0, 1.4, 6.0), (7.0, 1.8, 5.0)):
        m.tuft(ground(m, x, z, 0.3), "weed", 8, h, 0.55, 1.5)
    m.sight()
    for k, (p, d) in enumerate(m.front(6, (-8, 8, -7.5, -1), -0.5, 3)):
        m.bush(p, d, r.uniform(1.8, 2.6), CORAL[k % 5], 5, 1, 0.12, 5)


def tholos(m, r0, h, count, wide, dome="a_roof", ribs=8):
    """Круглая беседка: ступени, колонны по кругу, кольцо с узором и купол."""
    for k in range(2):
        m.lathe((0, k * 0.55 - 0.2, 0), [(r0 * 1.42 - k * 0.7, 0), (r0 * 1.42 - k * 0.7, 0.66), (r0 * 1.38 - k * 0.7, 0.75)], "a_marble", 24)
    m.lathe((0, 0.95, 0), [(r0 * 1.1, 0), (r0 * 1.1, 0.16)], "a_mosaic", 24)
    for k in range(count):
        a = math.pi / 2 + (k + 0.5) / count * TAU
        with at(m, math.cos(a) * r0, 0.9, math.sin(a) * r0, math.pi / 2 - a):
            column(m, h, wide)
    y = 0.9 + h
    m.lathe((0, y - 0.06, 0), [(r0 * 0.8, 0), (r0 * 1.24, 0), (r0 * 1.24, 1.2), (r0 * 1.36, 1.3), (r0 * 1.36, 1.7), (r0 * 1.0, 1.75)], "a_marble", 24)
    with m.glow():
        keys(m, rounded(r0 * 1.24, y + 0.12, math.pi), math.pi * r0 * 1.24, 1.05)
    top = [(r0 * 1.12, 0), (r0 * 1.04, r0 * 0.36), (r0 * 0.78, r0 * 0.74), (r0 * 0.42, r0 * 0.98), (r0 * 0.1, r0 * 1.08)]
    m.lathe((0, y + 1.6, 0), top, dome, 24)
    for k in range(ribs):
        a = k / ribs * TAU + 0.2
        m.tube([(math.cos(a) * q, y + 1.6 + v, math.sin(a) * q) for q, v in top], [0.17, 0.17, 0.15, 0.13, 0.1], "a_gold", 5)
    m.lathe((0, y + 1.55 + r0 * 1.05, 0), [(r0 * 0.16, 0), (r0 * 0.2, 0.3), (0.12, 0.7), (0.1, 1.0)], "a_gold", 10)
    m.blob((0, y + 2.9 + r0 * 1.05, 0), (0.5,) * 3, "pearl", 2)


@model(SHELF_VIEW, 404)
def dive_shelf_atlantis_b(m, r):
    """Уступ с беседкой: под куполом бьёт светящийся фонтан."""
    m.shelf(19, 11, "c_atlantis")
    with at(m, -0.6, 0.1, 4.6):
        tholos(m, 3.7, 7.0, 7, 0.55)
        m.lathe((0, 1.0, 0), [(1.0, 0), (0.5, 0.5), (0.42, 1.3), (1.4, 2.0), (1.7, 2.4), (1.5, 2.45), (1.2, 2.2)], "a_gold", 16)
        with m.glow():
            m.lathe((0, 3.1, 0), [(1.3, 0), (1.4, 0.14), (0.3, 0.24), (0.24, 1.2), (0.44, 1.7), (0.06, 2.1)], "glow", 12)
            for k in range(5):
                a = k / 5 * TAU + 0.3
                d = Vector((math.cos(a), 0, math.sin(a)))
                m.tube([d * 0.2 + UP * 4.9, d * 0.8 + UP * 5.3, d * 1.3 + UP * 4.6, d * 1.5 + UP * 3.2], [0.16, 0.16, 0.13, 0.05], "glow", 5)
    with at(m, *ground(m, 6.8, 6.0, 0.15), 0.4):
        amphora(m, 0.7)
    with at(m, -7.0, -0.2, 6.2, 0.2):
        column(m, 3.4, 0.8, broken=0.6)
    m.bush((7.6, -0.2, 3.4), UP, 3.8, "r_pink", 7, 1, 0.12, 5)
    m.bush((-7.8, -0.4, 3.6), UP, 3.4, "r_orange", 6, 1, 0.125, 5)
    m.whorl(ground(m, 4.8, 8.4, 0.2), UP, 2.0, "r_teal", 14)
    m.sight()
    for k, (p, d) in enumerate(m.front(6, (-8, 8, -7.5, -1), -0.5, 3)):
        m.bush(p, d, r.uniform(1.8, 2.6), CORAL[k % 5], 5, 1, 0.12, 5)


# --- Выступы ----------------------------------------------------------------------------------


def lamp(m, x, y, z, s):
    """Висячий фонарь: светлый шар в золотых дугах, вверх уходит цепочка."""
    with at(m, x, y, z):
        with m.glow():
            m.blob((0, 0, 0), (s * 0.62, s * 0.74, s * 0.62), "glow", 2)
        for k in range(2):
            a = k * math.pi / 2 + 0.4
            m.tube([(math.cos(a) * math.sin(t / 10 * TAU) * s * 0.68, math.cos(t / 10 * TAU) * s * 0.82, math.sin(a) * math.sin(t / 10 * TAU) * s * 0.68) for t in range(10)], s * 0.09, "a_gold", 5, closed=True)
        m.lathe((0, s * 0.72, 0), [(s * 0.36, 0), (s * 0.3, s * 0.2), (s * 0.08, s * 0.42)], "a_gold", 8)
        m.tube([(0, s * 1.0, 0), (0, s * 2.2, 0)], s * 0.06, "a_gold", 5)


@model(SHELF_VIEW, 405)
def dive_spur_atlantis_1(m, r):
    """Окраина города: сломанная арка на ступенях, в ней фонарь."""
    m.shelf(15, 9, "c_atlantis", 7, 6)
    top = steps(m, -0.8, 5.0, 9.6, 4.6, 3, -0.2, 0.55)
    for s, h in ((-1, 5.6), (1, 5.6)):
        x = -0.8 + s * 3.3
        for k in range(4):
            m.box((x + r.uniform(-0.06, 0.06), top + h * (k + 0.5) / 4, 2.8), (1.8, h / 4 * 1.01, 2.3), "a_cream" if k % 2 else "a_marble", chamfer=0.12)
        m.box((x, top + h + 0.25, 2.8), (2.4, 0.6, 2.8), "a_gold", chamfer=0.1)
    with at(m, -0.8, top + 6.0, 2.8):
        arch(m, 2.5, 4.2, 2.3, 9, skip=(0, 1, 2))
    lamp(m, -0.8, top + 6.6, 2.8, 0.95)
    for x, y, z, t, l in ((5.4, 0.6, 4.6, 0.6, 0.2), (3.6, 0.5, 7.0, -0.3, 1.3), (-5.8, 0.4, 6.0, 0.9, 0.1)):
        m.box((x, y, z), (1.7, 1.5, 1.9), "a_marble", Matrix.Rotation(t, 3, "Y") @ Matrix.Rotation(l, 3, "Z"), chamfer=0.12)
    with at(m, 5.6, 0, 2.2, 0.3):
        column(m, 4.0, 0.8, broken=0.7)
    m.bush((-5.8, -0.1, 3.6), UP, 3.6, "r_pink", 6, 1, 0.125, 5)
    m.bush((5.6, 0.0, 6.4), UP, 2.0, "r_orange", 6, 1, 0.12, 5)
    m.tuft(ground(m, 3.9, 3.6, 0.3), "weed", 8, 3.6, 0.5, 1.4)
    m.star(ground(m, -2.6, 7.2, 0.0), 0.9, "star_orange", tris=260)


@model(SHELF_VIEW, 406)
def dive_spur_atlantis_2(m, r):
    """Рынок: лавка под полосатым навесом, амфоры, золотая рыба на мозаичном полу."""
    m.shelf(16, 9, "c_atlantis", 7, 6)
    paving(m, -6.6, 6.6, 0.4, 7.8, 1.9, 0.3, ("a_floor", "a_mosaic"), 0.94)
    with at(m, 3.2, 0.2, 5.2):  # золотая рыба
        m.lathe((0, 0, 0), [(1.7, 0), (1.7, 0.5), (1.3, 0.6), (1.2, 1.7), (1.5, 1.8), (1.5, 2.2)], "a_marble", 16)
        with at(m, 0, 2.0, 0.3, -0.62, s=0.72):
            guardian(m, "a_gold", "gold_light", 12, 1)
    with at(m, -3.0, 0.2, 2.8, 0.14):  # лавка
        m.box((0, 1.3, 0.9), (5.8, 2.6, 1.7), "a_marble", chamfer=0.12)
        m.box((0, 2.75, 0.9), (6.4, 0.4, 2.3), "a_teal", chamfer=0.1)
        for x in (-2.9, 2.9):
            for z, h in ((-1.2, 8.2), (1.9, 6.6)):
                m.tube([(x, -0.2, z), (x, h, z)], 0.17, "a_gold", 7)
        rows = [[Vector((-3.4 + 6.8 * j / 12, 8.3 - 2.0 * t - 0.32 * math.sin(t * math.pi), -1.5 + 4.1 * t)) for j in range(13)] for t in (0, 0.33, 0.66, 1)]
        rows.append([p + Vector((0, -0.95 if j % 2 else -0.45, 0.12)) for j, p in enumerate(rows[-1])])
        m.add([p for row in rows for p in row], [(i * 13 + j, i * 13 + j + 1, i * 13 + j + 14, i * 13 + j + 13) for i in range(4) for j in range(12)], "a_awning", [(p.x + 3.4, p.y, p.z) for row in rows for p in row], 0.0)
        m.two_sided.add("a_awning")
        for k in range(3):  # товар: жемчуг, раковины, самоцветы
            m.lathe((-2.0 + 2.0 * k, 2.9, 0.95), [(0.5, 0), (0.85, 0.4), (0.7, 0.42)], "a_bronze", 10)
            for q in range(5):
                a = q * 2.4
                p = (-2.0 + 2.0 * k + math.cos(a) * 0.36, 3.42 + 0.14 * (q == 0), 0.95 + math.sin(a) * 0.36)
                m.blob(p, (0.3,) * 3, "pearl", 1) if k != 1 else m.gem(p, 0.34, ("ruby", "gem_green", "gem_blue")[q % 3])
        for x in (-2.9, 2.9):
            lamp(m, x, 5.0, 2.45, 0.55)
            m.tube([(x, 6.2, 1.8), (x, 6.2, 2.5)], 0.08, "a_gold", 5)
    for x, z, s, a in ((-6.4, 5.4, 0.7, 0.2), (-4.9, 6.6, 0.56, 0.9), (0.4, 1.4, 0.8, 0.3)):
        with at(m, x, 0.15, z, a):
            amphora(m, s, "clay" if s > 0.6 else "clay_plain")
    m.bush(ground(m, 6.8, 3.0, 0.1), UP, 3.0, "r_pink", 6, 1, 0.125, 5)
    m.tuft(ground(m, 5.2, 1.4, 0.3), "weed", 8, 4.4, 0.5, 1.4)


@model(SHELF_VIEW, 407)
def dive_spur_atlantis_3(m, r):
    """Дворцовый сад: золотой трезубец в клумбе, жаровни с бирюзовым огнём."""
    m.shelf(16, 9, "c_atlantis", 7, 6)
    paving(m, -6.8, 6.8, 0.4, 7.8, 1.9, 0.25, ("a_marble", "a_floor"), 0.92)
    with at(m, 0, 0.1, 3.6):
        m.lathe((0, 0, 0), [(3.0, 0), (3.1, 0.9), (2.9, 1.1), (2.5, 1.1), (2.4, 0.7)], "a_marble", 22)
        with m.glow():
            keys(m, rounded(3.05, 0.08, math.pi), math.pi * 3.05, 0.82)
        m.lathe((0, 0.6, 0), [(1.1, 0), (1.0, 1.0), (1.25, 1.2), (1.25, 1.6), (0.8, 1.7)], "a_teal", 14)
        with at(m, 0, 2.0, 0, 0.2):
            trident(m, 12.0, 0.34)
        for k in range(9):
            a = k / 9 * TAU
            m.bush((math.cos(a) * 1.8, 0.65, math.sin(a) * 1.8), Vector((math.cos(a), 1, math.sin(a))), 1.9, ("r_pink", "r_orange", "r_yellow")[k % 3], 5, 1, 0.13, 4)
    for x, z in ((-5.4, 5.0), (5.4, 5.0)):
        m.box((x, 0.5, z), (2.2, 1.0, 2.2), "a_marble", chamfer=0.12)
        brazier(m, x, z, 2.6, 1.0, 1.0)
    for x, h, s in ((-5.2, 4.6, 0.7), (5.2, 4.2, 0.7)):  # стриженые кусты в вазонах
        m.lathe((x, 0.1, 1.7), [(0.6, 0), (1.0, 1.1), (1.1, 1.3), (0.8, 1.3)], "a_bronze", 12)
        m.tube([(x, 1.2, 1.7), (x, h, 1.7)], 0.17, "root", 6)
        for y, q in ((2.6, 1.15), (4.2, 0.95), (5.5, 0.7)):
            m.blob((x, y, 1.7), (q, q * 0.92, q), "a_hedge", 2, 0.16)
    m.star(ground(m, 1.6, 7.2, 0.0), 0.8, "star_violet", tris=240)


# --- Гнёзда -----------------------------------------------------------------------------------


def base(m, deck="a_floor"):
    """Скала гнезда и круглая площадка: верх около −0.35, середину занимает подставка яйца."""
    with at(m, y=-0.35):
        mound(m, "c_atlantis")
    m.lathe((0, -1.6, 0), [(10.4, 0), (10.4, 1.0), (10.1, 1.2)], "a_cream", 32)
    m.lathe((0, -0.45, 0), [(9.7, 0), (9.6, 0.12)], deck, 32)


@model(NEST_VIEW, 411)
def dive_nest_atlantis(m, r):
    """Яйцо в кольце мраморного алтаря, позади полукруг колонн."""
    base(m)
    m.lathe((0, -0.6, 0), [(6.6, 0), (6.6, 0.5), (6.4, 0.62)], "a_marble", 32)
    m.lathe((0, -0.1, 0), [(5.4, 0), (5.5, 0.85), (5.3, 1.05), (3.7, 1.05), (3.4, 0.8), (3.0, 0.25), (0.05, 0.05)], "a_marble", 32)
    m.lathe((0, -0.3, 0), [(3.0, 0), (2.9, 0.46), (0.05, 0.32)], "a_mosaic", 26)
    ring(m, (0, 0.92, 0), (0, 1, 0), 4.5, 0.2, "a_gold", 36, 6)
    with m.glow():
        keys(m, rounded(5.44, 0.0, math.pi * 1.1), math.pi * 1.2 * 5.44, 0.84)
    tops = []
    for k in range(7):
        a = math.pi * (1.02 + 0.96 * k / 6)
        x, z = math.cos(a) * 9.0, math.sin(a) * 7.6
        whole = k in (1, 2, 4, 5)
        with at(m, x, -0.55, z, 0.3 * k):
            column(m, 11.6 if whole else (5.0, 0, 0, 8.2, 0, 0, 3.6)[k], 0.95, broken=0 if whole else 0.7)
        tops.append(Vector((x, 11.6, z)))
    for a, b in ((1, 2), (4, 5)):  # балки на целых колоннах
        p, q = tops[a], tops[b]
        d = q - p
        turn = math.atan2(-d.z, d.x)
        m.box((p + q) / 2, (d.length + 2.6, 1.3, 2.2), "a_marble", Matrix.Rotation(turn, 3, "Y"), chamfer=0.14)
        m.box((p + q) / 2 + UP * 0.8, (d.length + 3.2, 0.4, 2.7), "a_gold", Matrix.Rotation(turn, 3, "Y"), chamfer=0.08)
    for x in (-8.4, 8.4):
        brazier(m, x, 3.0, 2.6, 1.15, -0.5)
    drum(m, 10.6, 0.3, -0.4, 0.9, 2.4, 1.2)
    with at(m, -10.2, -0.6, 0.0, 0.5):
        amphora(m, 0.8)
    m.bush(ground(m, 11.4, 2.8, 0.2), UP, 3.0, "r_orange", 6, 1, 0.125, 5)
    m.bush(ground(m, -11.6, 3.0, 0.2), UP, 3.2, "r_pink", 6, 1, 0.125, 5)
    m.bush(ground(m, -4.6, -7.4, 0.2), UP, 4.4, "r_red", 7, 2, 0.1, 5)
    m.star(ground(m, 4.4, 7.4, 0.0), 1.1, "star_orange", tris=300)
    for x, z in ((3.2, -8.0), (-12.2, -1.2), (12.4, -1.6)):
        m.tuft(ground(m, x, z, 0.3), "weed", 8, r.uniform(4, 6), 0.55, 1.5)


@model(NEST_VIEW, 412)
def dive_nest_atlantis_1(m, r):
    """Яйцо на дне пустого фонтана: мозаика, стенка с рыбьими мордами, из них капает свет."""
    base(m, "a_marble")
    m.lathe((0, -0.6, 0), [(7.0, 0), (7.1, 1.0), (7.3, 1.1), (7.3, 1.55), (6.2, 1.55), (6.0, 1.2), (5.6, 0.6), (0.05, 0.3)], "a_marble", 36)
    m.lathe((0, -0.1, 0), [(5.8, 0), (5.7, 0.36), (4.4, 0.24), (0.05, 0.1)], "a_mosaic", 36)
    ring(m, (0, 0.96, 0), (0, 1, 0), 6.75, 0.17, "a_gold", 40, 6)
    for q in (3.0, 4.6):
        ring(m, (0, 0.14 + 0.04 * q - 0.04, 0), (0, 1, 0), q, 0.13, "a_gold", 30, 4)
    # Стенка: три арки, в средней — раковина.
    m.box((0, 4.0, -8.4), (15.0, 9.4, 1.6), "a_cream", chamfer=0.2)
    m.box((0, 8.9, -8.2), (16.2, 0.9, 2.6), "a_marble", chamfer=0.14)
    with m.glow():
        keys(m, facing(-6.3, 7.0, -7.62), 12.6, 1.2)
    for x in (-7.4, 7.4):
        with at(m, x, -0.5, -7.4):
            column(m, 9.4, 0.85)
    m.scallop(Matrix.Translation((0, 9.0, -8.0)) @ Matrix.Rotation(-1.45, 4, "X"), 4.8, "a_gshell", "a_gshell", 11, 0.24, 0.06, 2.6, 6, 0.05, 4)
    m.blob((0, 9.9, -7.2), (0.85,) * 3, "pearl", 3)
    for x, s in ((-4.6, 0.85), (0, 1.1), (4.6, 0.85)):
        with at(m, x, 2.6, -7.5):
            arch(m, 1.7 * s, 2.4 * s, 0.9, 9, key="a_gold")
            m.box((0, -1.0, 0.0), (3.4 * s, 2.2, 0.3), "a_mosaic")
            spin(m, (0, 0, -0.1), (0, 0, 1), [(1.7 * s, 0), (1.7 * s, 0.25)], "a_mosaic", 18)
        with at(m, x, 2.7, -7.1, s=s):  # рыбья морда
            m.fuse("a_gold", [((0, 0, 0), (1.15, 1.0, 0.9)), ((0, -0.2, 0.9), (0.72, 0.55, 0.7)), ((-1.1, 0.1, -0.1), (0.5, 0.8, 0.25)), ((1.1, 0.1, -0.1), (0.5, 0.8, 0.25)), ((0, 1.0, -0.1), (0.35, 0.7, 0.4))], (), 0.12, 4, 420)
            for q in (-1, 1):
                m.blob((q * 0.62, 0.42, 0.72), (0.3, 0.32, 0.24), "v_white", 2)
                m.blob((q * 0.66, 0.42, 0.93), (0.15, 0.18, 0.1), "a_dark", 1)
            m.blob((0, -0.25, 1.56), (0.36, 0.26, 0.14), "a_dark", 2)
        with m.glow():  # последние капли
            z = -4.4 if x == 0 else -3.0
            m.tube([(x, 2.4, -5.6), (x, 2.3, (z - 5.6) / 2), (x, 1.4, z - 0.3), (x, 0.1, z)], [0.18, 0.24, 0.2, 0.14], "glow", 6)
            m.blob((x, 0.16, z), (0.9, 0.12, 0.6), "glow", 2)
    for s in (-1, 1):  # рыбы на бортике
        with at(m, s * 9.6, -0.5, -1.4):
            m.lathe((0, 0, 0), [(1.7, 0), (1.7, 0.5), (1.3, 0.7), (1.3, 1.8), (1.6, 1.9), (1.6, 2.3)], "a_marble", 14)
            with at(m, 0, 2.0, 0.4, -s * 0.75, s=0.7):
                guardian(m, seg=10, fine=1, crown=False)
    for k in range(7):  # монетки на удачу
        a = 0.25 + k * 0.42
        q = 4.0 + 0.8 * (k % 2)
        m.coin((math.cos(a) * q, 0.03 * q + 0.03, math.sin(a) * q), (r.uniform(-0.2, 0.2), 1, r.uniform(-0.2, 0.2)), 0.36, "gold_light", 9)
    m.star(ground(m, -8.6, 4.6, 0.0), 1.2, "star_violet", tris=300)
    m.bush(ground(m, 10.6, 2.8, 0.2), UP, 3.2, "r_orange", 6, 1, 0.125, 5)
    m.bush(ground(m, -11.4, 2.2, 0.2), UP, 3.0, "r_pink", 6, 1, 0.125, 5)
    m.tuft(ground(m, 11.8, -3.0, 0.3), "weed", 8, 5.0, 0.55, 1.5)
    m.tuft(ground(m, -12.0, -2.6, 0.3), "weed", 8, 5.4, 0.55, 1.5)


@model(NEST_VIEW, 413)
def dive_nest_atlantis_3(m, r):
    """Яйцо на царской подушке в троне-раковине Посейдона, вокруг сокровища."""
    base(m, "a_mosaic")
    m.lathe((0, -0.6, 0), [(6.4, 0), (6.4, 0.45), (6.1, 0.6)], "a_marble", 32)
    # Подушка: пухлая, с ямкой под яйцо, по углам кисти.
    n, rows = 32, ((0.86, -0.3), (1.0, 0.1), (1.0, 0.5), (0.9, 0.85), (0.7, 0.95), (0.45, 0.55), (0.25, 0.2), (0.02, 0.08))
    verts = []
    for q, y in rows:
        for k in range(n):
            a = k / n * TAU
            w = 4.3 / max(abs(math.cos(a)) ** 5 + abs(math.sin(a)) ** 5, 1e-6) ** 0.2 * (1 + 0.05 * math.cos(4 * a + math.pi) * q)
            verts.append((math.cos(a) * w * q, y - 0.12 * math.cos(4 * a) * (q > 0.6), math.sin(a) * w * q * 0.94))
    faces = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(rows) - 1) for k in range(n)] + [tuple(range(n)), tuple((len(rows) - 1) * n + k for k in range(n))]
    solid(m, verts, faces, "a_velvet", None, 0.0)
    m.tube([Vector(verts[n + k]) * 1.02 + UP * 0.2 for k in range(n)], 0.17, "gold_light", 6, closed=True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = Vector((sx * 3.85, 0.25, sz * 3.6))
            m.blob(c, (0.42,) * 3, "a_gold", 2)
            m.lathe(c + Vector((sx * 0.35, -0.95, sz * 0.35)), [(0.42, 0), (0.34, 0.5), (0.12, 0.8)], "gold_light", 9)
    # Спинка трона: золотая раковина с жемчугом по краю.
    q = Matrix.Translation((0, -0.4, -4.4)) @ Matrix.Rotation(-1.36, 4, "X")
    m.scallop(q, 12.6, "a_gshell", "a_gshell", 11, 0.2, 0.05, 1.9, 8, 0.04, 4)
    for k in range(12):
        a = ((k + 0.5) / 12 - 0.5) * 1.9
        m.blob(q @ (Vector((math.sin(a), 0.02, math.cos(a))) * 12.6 * (1 - 0.16 * abs(a) / 1.9 * 2) * 1.0), (0.55,) * 3, "pearl", 2)
    for s in (-1, 1):  # подлокотники: валик с жемчужиной на торце
        m.box((s * 6.1, 0.7, -1.9), (1.5, 2.6, 5.0), "a_marble", chamfer=0.14)
        spin(m, (s * 6.1, 2.3, -4.6), (0, 0, 1), [(0.8, 0), (0.86, 0.3), (0.86, 5.4), (1.05, 5.5), (1.05, 5.9), (0.8, 6.0)], "a_gold", 14)
        with m.glow():
            m.blob((s * 6.1, 2.3, 1.45), (0.5,) * 3, "glow", 2)
    with at(m, 9.4, -0.6, -4.2, -0.2, 0, -0.1):
        trident(m, 15.5, 0.36)
    coins(m, (-8.8, -0.7, -0.6), 3.0, 2.2, 26)
    coins(m, (9.2, -0.7, 1.4), 2.4, 1.6, 16)
    chest(m, (-9.6, 0.4, -4.4), 0.5, 2.0)
    with at(m, -8.6, 1.35, -0.2, 0.3, 0.3, 0.3):  # корона на горке золота
        m.lathe((0, 0, 0), [(1.0, 0), (1.12, 0.7), (0.95, 0.72), (0.86, 0.3)], "gold_light", 16)
        for k in range(8):
            a = k / 8 * TAU
            m.shard((math.cos(a) * 1.04, 0.5, math.sin(a) * 1.04), (math.cos(a) * 0.25, 1, math.sin(a) * 0.25), 0.24, 1.2, "gold_light", 5, 0.3)
            m.gem((math.cos(a) * 1.08, 0.36, math.sin(a) * 1.08), 0.17, ("ruby", "sea_gem")[k % 2])
    for x, y, z, k in ((8.4, 0.9, 2.2, 0), (9.8, 0.8, 1.8, 1), (-7.2, 0.6, 1.4, 2), (7.6, 0.1, 3.2, 3), (-9.8, 0.4, 1.6, 0)):
        m.gem(ground(m, x, z, -0.25), 0.6, ("ruby", "sea_gem", "gem_blue", "gem_green")[k])
    with at(m, 10.6, -0.6, -0.8, 0.4):
        amphora(m, 0.85)
    m.bush(ground(m, -11.8, 2.2, 0.2), UP, 3.0, "r_pink", 6, 1, 0.125, 5)
    m.bush(ground(m, 12.0, 3.0, 0.2), UP, 2.6, "r_orange", 6, 1, 0.125, 5)


# --- Достопримечательности ----------------------------------------------------------------------


def window(m, x, y, z, w, h):
    """Окно с арочным верхом: светится, в мраморной раме."""
    with at(m, x, y, z):
        with m.glow():
            m.box((0, h * 0.35, 0), (w, h * 0.7, 0.3), "glow")
            spin(m, (0, h * 0.7, -0.15), (0, 0, 1), [(w / 2, 0), (w / 2, 0.3)], "glow", 12)
        n = 6
        line = [(-w * 0.58, 0, 0.0), (-w * 0.58, h * 0.7, 0.0)] + [(-math.cos(math.pi * k / n) * w * 0.58, h * 0.7 + math.sin(math.pi * k / n) * w * 0.58, 0.0) for k in range(1, n)] + [(w * 0.58, h * 0.7, 0.0), (w * 0.58, 0, 0.0)]
        band(m, line, (0, 0, 1), w * 0.2, 0.3, "a_gold")
        m.box((0, -0.1, 0.15), (w * 1.5, 0.3, 0.7), "a_marble")


def dome(m, x, y, z, r, mat="a_roof", tall=1.0, ribs=8, seg=18):
    """Купол с золотыми рёбрами и шпилем."""
    prof = [(r, 0), (r * 0.98, r * 0.3 * tall), (r * 0.8, r * 0.64 * tall), (r * 0.46, r * 0.9 * tall), (r * 0.08, r * 1.04 * tall)]
    if mat == "glow":
        with m.glow():
            m.lathe((x, y, z), prof, "glow", seg)
    else:
        m.lathe((x, y, z), prof, mat, seg)
    for k in range(ribs):
        a = k / ribs * TAU + math.pi / ribs
        m.tube([(x + math.cos(a) * q, y + v, z + math.sin(a) * q) for q, v in prof], [r * 0.055, r * 0.055, r * 0.05, r * 0.045, r * 0.04], "a_gold", 5)
    m.lathe((x, y - r * 0.06, z), [(r * 1.08, 0), (r * 1.12, r * 0.1), (r * 1.02, r * 0.16)], "a_gold", seg)
    m.lathe((x, y + r * 1.0 * tall, z), [(r * 0.16, 0), (r * 0.18, r * 0.12), (r * 0.05, r * 0.3), (r * 0.02, r * 0.62)], "a_gold", 8)


@model(LAND_VIEW, 421)
def dive_land_atlantis_1(m, r):
    """Ворота города: башни с арками, по сторонам две огромные рыбы-стражи."""
    m.shelf(40, 16, "c_atlantis", 13, 12)
    paving(m, -4.4, 4.4, 5.0, 14.0, 2.2, 0.2, ("a_floor", "a_marble"), 0.95)
    for s in (-1, 1):
        x = s * 7.4
        m.box((x, 0.9, 3.4), (7.0, 2.2, 7.0), "a_cream", chamfer=0.2)
        for k in range(5):  # башня: ряды камня
            m.box((x + r.uniform(-0.05, 0.05), 3.4 + k * 3.0, 3.2), (5.9, 3.04, 5.9), "a_cream" if k % 2 else "a_marble", chamfer=0.16)
        m.box((x, 17.4, 3.2), (6.8, 1.0, 6.8), "a_teal", chamfer=0.12)
        with m.glow():
            keys(m, facing(x - 3.1, 17.0, 6.62), 6.2, 0.86)
        for dx in (-1, 0, 1):
            for dz in (-1, 1):
                m.box((x + dx * 2.7, 18.5, 3.2 + dz * 2.7), (1.3, 1.4, 1.3), "a_marble", chamfer=0.1)
        m.lathe((x, 17.8, 3.2), [(2.3, 0), (2.3, 2.2)], "a_marble", 16)
        dome(m, x, 19.9, 3.2, 2.5)
        window(m, x, 11.4, 6.1, 1.7, 3.2)
        window(m, x, 5.6, 6.1, 1.7, 3.2)
    with at(m, 0, 8.2, 3.4):  # арка и проход
        arch(m, 4.4, 6.6, 5.0, 13)
    m.box((0, 15.6, 3.2), (9.4, 1.6, 4.6), "a_marble", chamfer=0.14)
    m.box((0, 16.7, 3.2), (9.4, 0.7, 5.4), "a_gold", chamfer=0.1)
    with at(m, 0, 16.8, 3.6):
        trident(m, 10.4, 0.42)
    # За воротами: улица, дом и храм со светом в окнах.
    m.box((0, 1.0, -0.6), (9.0, 2.0, 3.0), "a_marble", chamfer=0.12)
    for x, w, h, z in ((-2.9, 3.0, 7.0, -1.6), (2.8, 3.2, 6.0, -1.4), (0.0, 3.4, 10.4, -3.0)):
        m.box((x, h / 2, z), (w, h, 2.6), "a_cream", chamfer=0.12)
        window(m, x, h * 0.55, z + 1.28, w * 0.4, h * 0.26)
        dome(m, x, h - 0.1, z, w * 0.46, "a_roof", 1.0, 6, 12)
    for s in (-1, 1):  # стражи
        x = s * 14.8
        m.box((x, 0.9, 8.6), (7.8, 2.4, 8.2), "a_marble", chamfer=0.2)
        m.box((x, 2.4, 8.6), (6.8, 0.9, 7.2), "a_teal", chamfer=0.14)
        with at(m, x + s * 0.4, 2.5, 8.4, -s * 0.8, s=1.72):
            guardian(m, seg=16, fine=2)
    garden(m, 10, (-18, 18, 11, 15), (2.0, 3.0), 2.6)


@model(LAND_VIEW, 422)
def dive_land_atlantis(m, r):
    """Большой храм: лестница, шесть колонн, фронтон с трезубцем, светящийся купол."""
    m.shelf(40, 16, "c_atlantis", 13, 12)
    y = steps(m, 0, 10.4, 21.0, 12.0, 4, -0.2, 0.62)
    m.box((0, y + 5.4, 1.6), (18.6, 11.0, 8.0), "a_cream", chamfer=0.2)  # зал
    with at(m, 0, y, 5.7):  # двери
        with m.glow():
            m.box((0, 3.2, 0), (3.2, 6.4, 0.5), "glow")
        band(m, [(-1.9, 0, 0.1), (-1.9, 6.8, 0.1), (1.9, 6.8, 0.1), (1.9, 0, 0.1)], (0, 0, 1), 0.6, 0.4, "a_gold")
        for x in (-0.8, 0.8):
            for h in (1.6, 4.6):
                band(m, [(x - 0.55, h - 1.2, 0.2), (x + 0.55, h - 1.2, 0.2), (x + 0.55, h + 1.2, 0.2), (x - 0.55, h + 1.2, 0.2)], (0, 0, 1), 0.18, 0.2, "a_bronze", True)
    for x in (-6.2, 6.2):
        window(m, x, y + 3.0, 5.7, 1.8, 4.4)
    for k in range(6):
        with at(m, -9.0 + 3.6 * k, y - 0.1, 9.0):
            column(m, 11.2, 0.98)
    top = y + 11.1
    m.box((0, top + 0.6, 5.2), (21.4, 1.3, 9.8), "a_marble", chamfer=0.14)
    m.box((0, top + 1.9, 5.2), (21.0, 1.5, 9.4), "a_teal", chamfer=0.1)
    with m.glow():
        keys(m, facing(-10.1, top + 1.3, 9.92), 20.2, 1.25)
    m.box((0, top + 2.8, 5.4), (23.0, 0.6, 10.8), "a_marble", chamfer=0.12)
    # Фронтон.
    f = top + 3.0
    plate(m, [(-10.6, f, 9.2), (10.6, f, 9.2), (0, f + 5.2, 9.2)], (0, 0, 1), 0.7, "a_teal")
    for s in (-1, 1):
        a = math.atan2(5.4, 11.2)
        m.box((s * 5.6, f + 2.75, 5.4), (12.8, 0.7, 10.8), "a_roof", Matrix.Rotation(-s * a, 3, "Z"), chamfer=0.1)
        m.box((s * 5.6, f + 2.85, 10.5), (13.0, 0.9, 0.9), "a_gold", Matrix.Rotation(-s * a, 3, "Z"), chamfer=0.1)
        fin(m, (s * 11.0, f + 0.3, 10.4), (s * 0.35, 1, 0), (1, 0, 0), 2.4, -1.1, 1.1, 4, "a_gold", 0.24)
    m.box((0, f + 5.6, 10.5), (1.5, 1.3, 1.2), "a_gold", chamfer=0.12)
    fin(m, (0, f + 5.9, 10.5), (0, 1, 0), (1, 0, 0), 2.8, -1.1, 1.1, 5, "a_gold", 0.26)
    with at(m, 0, f + 0.1, 10.05):
        trident(m, 5.2, 0.24, gem=False)
    for s in (-1, 1):  # волны по бокам трезубца
        for k in range(3):
            q, w = 2.5 + 2.1 * k, 1.0 - 0.24 * k
            band(m, [(s * (q - 1.0), f + 0.6, 9.9)] + [(s * (q + math.cos(a) * w * c), f + 0.6 + w + math.sin(a) * w * c, 9.9) for a, c in [(-1.6 + t * 0.62, 1 - 0.08 * t) for t in range(9)]], (0, 0, 1), 0.3, 0.25, "a_gold")
    # Барабан с окнами и светящийся купол.
    d = f + 1.6
    m.lathe((0, d - 1.2, 0.4), [(6.4, 0), (6.4, 2.6), (6.0, 2.8), (6.0, 6.0), (6.5, 6.2), (6.5, 6.8)], "a_marble", 28)
    for k in range(9):
        a = math.pi * (0.08 + 0.84 * k / 8)
        with at(m, math.cos(a) * 5.95, d + 1.9, 0.4 + math.sin(a) * 5.95, math.pi / 2 - a):
            window(m, 0, 0, 0.02, 0.95, 2.4)
    dome(m, 0, d + 5.7, 0.4, 5.9, "glow", 1.0, 12, 24)
    for q, v in ((0.985, 0.3), (0.82, 0.64)):
        ring(m, (0, d + 5.7 + 5.9 * v, 0.4), (0, 1, 0), 5.9 * q, 0.22, "a_gold", 24, 5)
    # Крылья: низкие башни с куполами.
    for s in (-1, 1):
        x = s * 15.0
        m.box((x, 3.6, 5.0), (6.2, 7.6, 6.6), "a_cream", chamfer=0.18)
        m.box((x, 7.7, 5.0), (7.0, 0.8, 7.4), "a_marble", chamfer=0.12)
        m.lathe((x, 8.0, 5.0), [(2.6, 0), (2.6, 1.8)], "a_marble", 16)
        dome(m, x, 9.7, 5.0, 2.8, "a_roof", 1.05, 8, 16)
        window(m, x - 1.3, 2.4, 8.3, 1.3, 3.2)
        window(m, x + 1.3, 2.4, 8.3, 1.3, 3.2)
        m.box((s * 11.4, 1.4, 12.0), (2.2, 3.4, 3.0), "a_marble", chamfer=0.14)
        brazier(m, s * 11.4, 12.0, 1.7, 0.95, 3.2)
    garden(m, 8, (-18, 18, 11.4, 15), (1.8, 2.8), 3.0)


def lock(m, root, way, long, r, turn, mat, sag=0.0, sides=5):
    """Прядь-волна: течёт от root по way и закручивается гребнем; turn — в какую сторону (±1)."""
    root, way = Vector(root), Vector(way).normalized()
    out = Vector((0, 0, 1))
    side = (way.cross(out) * -turn).normalized()
    pts = []
    for i in range(6):
        t = i / 5
        pts.append(root + way * long * t * 0.72 + side * long * 0.09 * math.sin(t * math.pi) * -1 + out * sag * math.sin(t * math.pi * 0.9))
    c = pts[-1] + side * long * 0.15
    q0 = -side
    for i in range(1, 8):  # гребень
        a = i / 7 * 4.6
        q = long * 0.15 * (1 - 0.075 * i)
        pts.append(c + (q0 * math.cos(a) + way * math.sin(a)) * q + out * 0.05 * i * r)
    n = len(pts)
    m.tube(pts, [r * (0.72 + 0.4 * math.sin(min(1, i / n * 1.5) * math.pi * 0.62)) * (1 - 0.55 * max(0, i / (n - 1) - 0.5) * 2) for i in range(n)], mat, sides, tint=0.0)


@model((0.24, 0.1, 1.3), 423)
def dive_land_atlantis_3(m, r):
    """Посейдон на троне: борода из волн, добрые светящиеся глаза, золотой трезубец."""
    m.shelf(38, 16, "c_atlantis", 13, 12)
    steps(m, 0, 12.6, 20.0, 13.0, 3, -0.2, 0.75)
    with m.glow():
        keys(m, facing(-9.6, 0.6, 13.5), 19.2, 0.66)
    # Трон: сиденье, подлокотники с завитками, спинка-раковина.
    m.box((0, 5.2, 3.4), (12.6, 6.6, 8.6), "a_teal", chamfer=0.25)
    m.box((0, 8.3, 3.6), (13.2, 0.8, 9.2), "a_gold", chamfer=0.16)
    q = Matrix.Translation((0, 7.0, -0.6)) @ Matrix.Rotation(-1.46, 4, "X")
    m.scallop(q, 21.0, "a_gshell", "a_gshell", 13, 0.12, 0.035, 2.2, 7, 0.03, 4)
    for k in range(13):
        a = ((k + 0.5) / 13 - 0.5) * 2.2
        m.blob(q @ (Vector((math.sin(a), 0.02, math.cos(a))) * 20.7 * (1 - 0.16 * abs(a) / 2.2 * 2)), (0.95,) * 3, "pearl", 1)
    for s in (-1, 1):
        m.box((s * 7.6, 6.4, 4.2), (2.4, 9.2, 8.4), "a_marble", chamfer=0.2)
        m.box((s * 7.6, 11.2, 4.4), (3.0, 0.9, 9.4), "a_gold", chamfer=0.16)
        spin(m, (s * 7.6 - 1.6, 10.6, 9.0), (1, 0, 0), [(1.2, 0), (1.35, 0.4), (1.35, 2.8), (1.2, 3.2)], "a_gold", 14)
    # Тело.
    m.fuse("a_statue", [
        ((0, 13.0, 3.6), (4.6, 4.6, 3.2)), ((0, 17.4, 3.8), (5.7, 3.6, 3.3)), ((0, 10.6, 4.4), (5.4, 2.6, 4.0)),
        ((-5.6, 18.6, 3.6), (2.4, 2.3, 2.3)), ((5.6, 18.6, 3.6), (2.4, 2.3, 2.3)), ((0, 21.0, 3.8), (2.4, 2.4, 2.3)),
        ((-11.0, 16.9, 9.3), (1.7, 1.55, 1.6)), ((9.3, 13.2, 10.6), (1.75, 0.95, 1.8)),
        ((-3.4, 2.7, 12.0), (1.5, 0.95, 2.4)), ((3.4, 2.7, 12.0), (1.5, 0.95, 2.4)),
    ], [
        [((-6.0, 18.4, 3.6), 2.0), ((-9.8, 13.8, 5.4), 1.65), ((-10.9, 16.4, 8.8), 1.25)],
        [((6.0, 18.4, 3.6), 2.0), ((9.2, 13.4, 5.0), 1.65), ((9.2, 13.0, 9.6), 1.25)],
        [((-2.8, 10.4, 5.4), 2.7), ((-3.6, 10.0, 10.2), 2.3), ((-3.3, 3.2, 10.8), 1.45)],
        [((2.8, 10.4, 5.4), 2.7), ((3.6, 10.0, 10.2), 2.3), ((3.3, 3.2, 10.8), 1.45)],
    ], 0.36, 5, 2500)
    for k in range(4):  # пальцы на древке
        y = 15.8 + 0.72 * k
        m.tube([(-12.2, y, 9.8), (-11.7, y + 0.05, 11.1), (-10.6, y + 0.05, 11.2), (-10.0, y, 10.2)], [0.42, 0.44, 0.42, 0.36], "a_statue", 7)
    with at(m, -11.0, 1.8, 10.2):
        trident(m, 32.0, 0.46)
    with m.glow():  # жемчужина на ладони
        m.blob((9.3, 15.4, 10.8), (1.55,) * 3, "glow", 3)
    # Накидка: складки по груди, подол между колен.
    m.sight()
    for k in range(6):
        pts = []
        for i in range(8):
            t = i / 7
            x = 6.4 - 10.6 * t + 0.35 * k * (1 - t)
            y = 20.4 - 9.0 * t - 0.85 * k * (0.7 + 0.5 * t)
            got = m.hit((x, y, 40), (0, 0, -1))
            if got:
                pts.append(got[0] + Vector((0, 0, 0.1)))
        if len(pts) > 4:
            m.tube(pts, 0.62, "a_robe", 7)
    rows = []
    for i in range(9):
        t = i / 8
        y = 12.7 - 9.6 * max(0, t - 0.28) / 0.72
        z = 5.0 + 8.5 * min(1, t / 0.28) + 0.5 * math.sin(t * 3)
        rows.append([Vector((-6.0 + 12.0 * j / 20, y + 0.5 * math.cos((j / 10 - 1) * math.pi) * (t < 0.3) - 0.5 * abs(j / 10 - 1) ** 2, z + 0.42 * math.sin(j * 1.9) * min(1, t * 2) - 0.9 * abs(j / 10 - 1) ** 3)) for j in range(21)])
    m.sheet(rows, "a_robe")
    m.tube(rows[-1], 0.28, "a_gold", 6)
    # Голова: добрые щёки, нос картошкой, глаза-огни под мягкими веками.
    m.fuse("a_statue", [
        ((0, 25.6, 4.4), (4.1, 4.5, 4.0)), ((-2.2, 24.7, 7.1), (1.6, 1.25, 1.2)), ((2.2, 24.7, 7.1), (1.6, 1.25, 1.2)),
        ((0, 25.8, 8.0), (0.7, 1.5, 0.9)), ((0, 25.0, 8.7), (1.05, 0.85, 0.95)), ((-0.75, 24.8, 8.3), (0.6, 0.55, 0.6)), ((0.75, 24.8, 8.3), (0.6, 0.55, 0.6)),
        ((-1.8, 28.0, 7.3), (1.6, 0.55, 0.8)), ((1.8, 28.0, 7.3), (1.6, 0.55, 0.8)),
    ], (), 0.24, 4, 1500)
    for s in (-1, 1):
        eye = Vector((s * 1.8, 26.5, 7.75))
        with m.glow():
            m.blob(eye, (1.16, 1.14, 0.66), "glow", 2)
        m.blob(eye + Vector((-s * 0.16, -0.12, 0.46)), (0.56, 0.7, 0.28), "a_dark", 2)
        with m.glow():
            m.blob(eye + Vector((0.12, 0.2, 0.7)), (0.13, 0.15, 0.08), "glow", 1)
        m.blob(eye + Vector((s * 0.05, 1.02, 0.02)), (1.26, 0.5, 0.84), "a_statue", 2)  # верхнее веко
        m.blob(eye + Vector((s * 0.1, -1.18, 0.1)), (1.12, 0.36, 0.68), "a_statue", 1)  # нижнее: глаза улыбаются
        m.tube([eye + Vector((-s * 1.2, 1.75, 0.8)), eye + Vector((-s * 0.3, 2.15, 0.95)), eye + Vector((s * 0.9, 1.85, 0.6)), eye + Vector((s * 2.0, 0.85, -0.5))], [0.3, 0.56, 0.52, 0.14], "a_wave", 7)
    m.tube([(-1.7, 23.95, 7.9), (-0.9, 23.15, 8.6), (0, 22.9, 8.8), (0.9, 23.15, 8.6), (1.7, 23.95, 7.9)], [0.14, 0.38, 0.46, 0.38, 0.14], "a_velvet", 7)  # улыбка
    # Борода: три ряда волн, сверху белые усы.
    for row, (count, wide, y, z, long, rad) in enumerate(((9, 4.0, 24.6, 5.0, 11.4, 1.05), (8, 3.3, 23.4, 6.8, 9.4, 0.98), (5, 2.0, 22.5, 7.9, 6.4, 0.86))):
        for k in range(count):
            t = k / (count - 1) * 2 - 1
            s = 1 if t > 0.02 else -1 if t < -0.02 else 1
            if row == 1:
                s = -s
            lock(m, (t * wide, y + 1.4 * t * t, z - 1.6 * t * t), (t * 0.36, -1, 0.05 - 0.03 * row), long * (1 - 0.3 * t * t), rad, s, "a_wave", 0.9 - 0.2 * row)
    for s in (-1, 1):
        lock(m, (s * 0.3, 24.25, 8.9), (s * 1, -0.3, -0.06), 5.0, 0.6, s, "a_foam", 0.2)
    # Волосы: волнами вниз из-под венца, за плечи.
    for s in (-1, 1):
        for k, (x, y, z, way, long) in enumerate(((3.3, 28.6, 5.0, (0.55, -0.85, 0.02), 6.4), (3.7, 28.2, 4.0, (0.8, -0.6, 0.0), 7.6), (3.6, 28.0, 2.6, (0.62, -0.8, 0.0), 10.0), (3.0, 27.4, 1.6, (0.42, -1, 0.0), 12.0), (3.7, 26.0, 3.2, (0.34, -1, 0.02), 9.0))):
            lock(m, (s * x, y, z), (s * way[0], way[1], way[2]), long, 1.12, s, "a_wave", 0.2)
    # Венец: обруч с зубцами и самоцветами.
    m.blob((0, 28.4, 3.8), (4.2, 2.6, 4.0), "a_wave", 2)
    m.lathe((0, 29.3, 4.2), [(4.0, 0), (4.35, 0.3), (4.45, 1.4), (4.6, 1.7), (4.1, 1.7), (3.8, 0.4)], "a_gold", 24)
    for k in range(9):
        a = math.pi / 2 + k / 9 * TAU
        d = Vector((math.cos(a), 0, math.sin(a)))
        big = 1.5 if k == 0 else 1.0
        m.shard(Vector((0, 30.5, 4.2)) + d * 4.3, UP + d * 0.22, 0.86 * big ** 0.5, 2.9 * big, "a_gold", 6, 0.35)
        m.blob(Vector((0, 30.5, 4.2)) + d * 4.36 + (UP + d * 0.22).normalized() * 2.9 * big, (0.4,) * 3, "pearl", 1)
        if k:
            m.gem(Vector((0, 30.1, 4.2)) + d * 4.45, 0.5, ("ruby", "sea_gem")[k % 2])
    with m.glow():
        m.blob((0, 30.3, 8.65), (0.8, 0.95, 0.45), "glow", 2)
    # Подножие: жаровни, кораллы, рыбка-друг у ног.
    for s in (-1, 1):
        m.box((s * 14.4, 0.0, 9.0), (4.6, 1.8, 4.6), "a_marble", chamfer=0.16)
        brazier(m, s * 14.4, 9.0, 3.2, 1.5, 1.1)
    with at(m, 7.4, 2.0, 12.2, -0.5, s=0.36):
        guardian(m, seg=8, fine=1, crown=False)
    garden(m, 4, (-18, 18, 9, 15), (2.2, 3.2), 4.0)


if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if a.startswith("dive_")]
    for build in ALL:
        if not names or build.__name__ in names:
            try:
                build()
            except Exception as error:  # одна модель не должна остановить остальные
                import traceback
                traceback.print_exc()
                print("СЛОМАЛАСЬ", build.__name__, error, flush=True)
