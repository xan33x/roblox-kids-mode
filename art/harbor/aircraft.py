"""Небо над бухтой: дирижабль «SEA MONSTERS» и гидросамолёт, который тянет баннер (banner.py).

/opt/homebrew/bin/blender -b --factory-startup -P art/harbor/aircraft.py -- airship_hull airship_cabin airship_prop plane_body plane_prop
Нос смотрит в −Z. Места винтов — AIR_PROP и PLANE_PROP, буксирный крюк самолёта — HOOK.
Обшивка нарисована тем же способом, что у вертолёта: классы Shape и Wrap из heli.py.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Matrix, Vector

from harborkit import MATERIALS, Model, bare_metal, flat, rgb
from heli import Shape, Wrap, poly, rect, step, wrap
from ships import blade, spline

TAU = math.tau
AIR_PROP = (5.5, -9.5, 2.0)
PLANE_PROP = (0, 0.2, -8.35)
HOOK = (0, 0.95, 10.1)

PEARL, NAVY, TEAL, CORAL = (238, 240, 240), (16, 44, 84), (28, 158, 160), (240, 98, 36)
INK, GLASS = (28, 32, 38), (14, 24, 36)

MATERIALS.update({
    "a_hull": wrap("hull"), "a_fin": wrap("airfin"), "a_cabin": wrap("cabin"),
    "a_pearl": lambda n: flat(n, rgb(*PEARL), 0.36, 0, 0.25),
    "a_navy": lambda n: flat(n, rgb(*NAVY), 0.34, 0, 0.2),
    "a_coral": lambda n: flat(n, rgb(*CORAL), 0.36, 0, 0.25),
    "a_teal": lambda n: flat(n, rgb(*TEAL), 0.36, 0, 0.2),
    "a_warm": lambda n: flat(n, rgb(255, 214, 130), 0.2, 0, 0),
    "a_chrome": lambda n: bare_metal(n, rgb(206, 210, 216), rgb(120, 122, 126)),
    "a_blade": lambda n: flat(n, rgb(40, 43, 48), 0.5, 0.1, 0.2),
    "p_body": wrap("pbody"), "p_wing": wrap("pwing"), "p_tail": wrap("ptail"), "p_fin": wrap("pfin"), "p_float": wrap("pfloat"),
    "p_yellow": lambda n: flat(n, rgb(246, 178, 22), 0.3, 0, 0.25),
    "p_red": lambda n: flat(n, rgb(202, 30, 26), 0.3, 0, 0.25),
    "p_white": lambda n: flat(n, rgb(242, 240, 232), 0.32, 0, 0.25),
})


# --- Общее --------------------------------------------------------------------------------


def solid(m, verts, faces, mat, local):
    """Замкнутое тело: грани разворачиваются наружу по знаку объёма."""
    vol = 0.0
    for f in faces:
        a = verts[f[0]]
        for i in range(1, len(f) - 1):
            vol += a.dot(verts[f[i]].cross(verts[f[i + 1]]))
    if vol < 0:
        faces = [tuple(reversed(f)) for f in faces]
    m.add(verts, faces, mat, local, 0)


def plate(m, pts, place, half, mat, box, inset=0.86, edge=0.35):
    """Киль или руль: контур pts в своей плоскости (a, b); place(a, b, h) ставит точку; box — рамка картинки."""
    a0, a1, b0, b1 = box
    mid = (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))
    n, verts, local, faces = len(pts), [], [], []
    for s in (-1, 1):
        for k, h in ((1.0, half * edge), (inset, half)):
            for a, b in pts:
                u, v = mid[0] + (a - mid[0]) * k, mid[1] + (b - mid[1]) * k
                verts.append(Vector(place(u, v, s * h)))
                local.append(((u - a0) / (a1 - a0), (v - b0) / (b1 - b0), 0))
    for j in (0, 1):
        o = j * 2 * n
        for i in range(n):
            k = (i + 1) % n
            f = (o + i, o + k, o + n + k, o + n + i)
            faces.append(f if j else tuple(reversed(f)))
        cap = tuple(o + n + i for i in range(n))
        faces.append(cap if j else tuple(reversed(cap)))
    for i in range(n):
        k = (i + 1) % n
        faces.append((i, k, 2 * n + k, 2 * n + i))
    solid(m, verts, faces, mat, local)


def ring(m, at, profile, mat, seg=28):
    """Кольцо вокруг оси Z: profile — замкнутый контур (радиус, z)."""
    c, n = Vector(at), len(profile)
    verts, local, faces = [], [], []
    for k in range(seg):
        a = k / seg * TAU
        for r, z in profile:
            verts.append(c + Vector((math.cos(a) * r, math.sin(a) * r, z)))
            local.append((a * r, z, 0))
    for k in range(seg):
        q = (k + 1) % seg
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, q * n + j, q * n + i))
    solid(m, verts, faces, mat, local)


def flat_wrap(a0, a1, b0, b1, wide, seed):
    """Картинка для плоской детали: a вправо, b вверх, в студах."""
    tall = int(wide * (b1 - b0) / (a1 - a0))
    a = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide * (a1 - a0) + a0)[None], (tall, wide))
    b = np.broadcast_to(((np.arange(tall, dtype=np.float32) + 0.5) / tall * (b1 - b0) + b0)[:, None], (tall, wide))
    return Wrap(a, b, a, (a1 - a0) / wide, seed), a, b


def tendril(w, u, v, pts, r0, r1, color, dark, light, flip=1, rim=0.14, soft=0.03):
    """Щупальце в плоскости (u, v): тело с объёмом, тёмный контур и присоски вдоль одного края."""
    line = np.array(spline(pts, 150), np.float32)
    along = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    t = along / along[-1]
    wide = r0 + (r1 - r0) * t**0.8
    best = np.full(u.shape, 9.0, np.float32)
    off = np.zeros(u.shape, np.float32)
    reach = r0 + 0.6
    for i in range(len(line) - 1):
        a, b = line[i], line[i + 1]
        near = (u > min(a[0], b[0]) - reach) & (u < max(a[0], b[0]) + reach) & (v > min(a[1], b[1]) - reach) & (v < max(a[1], b[1]) + reach)
        jj, ii = np.nonzero(near.any(1))[0], np.nonzero(near.any(0))[0]
        if not len(jj):
            continue
        cut = (slice(jj[0], jj[-1] + 1), slice(ii[0], ii[-1] + 1))
        e = b - a
        px, py = u[cut] - a[0], v[cut] - a[1]
        k = np.clip((px * e[0] + py * e[1]) / max(float(e @ e), 1e-9), 0, 1)
        dx, dy = px - e[0] * k, py - e[1] * k
        r = wide[i] + (wide[i + 1] - wide[i]) * k
        d = np.hypot(dx, dy)
        gain = d - r
        side = np.sign(e[0] * dy - e[1] * dx) * d / r * flip
        better = gain < best[cut]
        best[cut] = np.where(better, gain, best[cut])
        off[cut] = np.where(better, side, off[cut])
    w.fill(w.ink(best - rim, soft), dark)
    body = w.ink(best, soft)
    shade = np.clip(0.5 + off * 0.5, 0, 1)
    c = (np.array(dark, np.float32) + (np.array(color, np.float32) - dark) * step(0.0, 0.45, shade)[..., None]) / 255
    c = c + (np.array(light, np.float32) / 255 - c) * (step(0.62, 0.92, shade) * 0.8)[..., None]
    w.c += (c - w.c) * body[..., None]
    # Присоски.
    at = 0.4
    while at < along[-1] - 0.3:
        i = min(int(np.searchsorted(along, at)), len(line) - 2)
        r = float(wide[i])
        d = line[i + 1] - line[i]
        d = d / max(float(np.hypot(*d)), 1e-6)
        c = line[i] + np.array((d[1], -d[0])) * r * 0.5 * flip
        s = r * 0.34
        e = np.hypot(u - c[0], v - c[1])
        w.fill(w.ink(e - s, soft), (250, 206, 150))
        w.fill(w.ink(np.abs(e - s) - rim / 4, soft), dark)
        w.fill(w.ink(e - s * 0.45, soft), (206, 120, 84))
        at += max(s * 2.5, rim * 1.6)
    return best


# --- Дирижабль ------------------------------------------------------------------------------
ENVELOPE = [
    (-35.0, 0, 0.05, 0.05, 0.05, 2.0), (-34.7, 0, 1.15, 1.15, 1.15, 2.0), (-33.6, 0, 2.6, 2.6, 2.6, 2.0), (-31.0, 0, 4.4, 4.4, 4.4, 2.0),
    (-27.0, 0, 6.05, 6.05, 6.05, 2.0), (-21.0, 0, 7.35, 7.35, 7.35, 2.0), (-13.0, 0, 8.05, 8.05, 8.05, 2.0), (-5.0, 0, 8.2, 8.2, 8.2, 2.0),
    (5.0, 0, 7.8, 7.8, 7.8, 2.0), (14.0, 0, 6.75, 6.75, 6.75, 2.0), (22.0, 0, 5.15, 5.15, 5.15, 2.0), (29.0, 0, 3.2, 3.2, 3.2, 2.0),
    (33.4, 0, 1.6, 1.6, 1.6, 2.0), (34.8, 0, 0.7, 0.7, 0.7, 2.0), (35.1, 0, 0.05, 0.05, 0.05, 2.0),
]
GORES = 20
RINGS = [-30.6, -26.2, -21.6, -16.8, -12.0, -7.2, -2.4, 2.4, 7.2, 12.0, 16.6, 21.0, 25.0, 28.6, 31.6]


def paint_hull(shape):
    wide, tall = 4096, 3072
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 58, 21)
    right = q < 0.5
    v = np.where(right, q - 0.25, 0.75 - q) * around  # дуга от середины борта, вверх больше нуля
    read = np.where(right, -z, z)
    w.fill(np.ones(w.shape, np.float32), PEARL, 0.34)

    # Синее брюхо с волной и двумя полосами над ней.
    lift = -4.7 + 0.55 * np.sin(z * 0.30 + 0.6) + 5.6 * step(12, 31, z) - 2.4 * step(-24, -34, z)
    d = v - lift
    soft = 0.03
    w.fill(w.ink(np.abs(d - 1.0) - 0.13, soft), CORAL)
    w.fill(w.ink(np.abs(d - 0.45) - 0.26, soft), TEAL)
    w.fill(w.ink(d, soft), NAVY)
    # Нос: коралловый колпак.
    w.fill(w.ink(z + 32.3, soft), CORAL)
    w.fill(w.ink(np.abs(z + 32.0) - 0.16, soft), NAVY)

    # Щупальца тянутся от хвоста вперёд по обоим бортам.
    arm, dark, light = (30, 150, 150), (8, 54, 74), (122, 226, 204)
    tendril(w, z, v, [(35, 0.6), (30, 2.6), (24, 5.2), (17, 6.0), (10, 7.6), (3, 9.6), (-3, 10.2), (-6.2, 8.8), (-5.2, 7.2), (-3.2, 7.9), (-3.8, 8.9)], 1.5, 0.22, arm, dark, light)
    tendril(w, z, v, [(35, -1.0), (29, -1.4), (22, -3.2), (14, -4.2), (6, -6.0), (-3, -5.6), (-11, -7.2), (-18, -6.0), (-21.6, -7.4), (-19.8, -9.0), (-17.8, -8.0), (-18.8, -7.4)], 1.7, 0.2, arm, dark, light, -1)
    tendril(w, z, v, [(35, -0.2), (29, 0.6), (23, 1.6), (17.5, 1.0), (13.2, 2.4), (13.0, 4.2), (14.8, 4.6), (15.2, 3.4), (14.3, 3.1)], 1.35, 0.18, arm, dark, light)

    # Название.
    for s, here in ((1, right), (-1, ~right)):
        flank = here & (np.abs(v) < 9)
        for color, dx, dy in ((CORAL, 0.16, -0.18), (NAVY, 0, 0)):
            w.text("SEA MONSTERS", read, v, (-s * -9.4 + dx, 0.55 + dy), 4.1, color, flank, font="LuckiestGuy-Regular.ttf")
        w.text("CAST FOR", read, v, (-s * -9.4, 4.25), 1.7, CORAL, flank, font="LuckiestGuy-Regular.ttf")

    # Полотнища: продольные швы, поперечные кольца; между швами ткань чуть надута.
    g = q * GORES
    seam = (g - np.round(g)) / GORES * around
    w.groove(seam, 0.05, 0.42, 0.22)
    w.h += 0.10 * np.sin(np.pi * (g - np.floor(g)))
    for at in RINGS:
        w.groove(z - at, 0.05, 0.3, 0.18)
        w.c += (np.clip(1.2 - np.abs(z - at - 0.16) / 0.1, 0, 1) * 0.03)[..., None]
    # Накладки под тросы, клапаны, люк.
    under = np.minimum(q, 1 - q) * around
    for cz in (-29.0, -24.0, -18.0, 6.0, 12.0):
        e = np.hypot(z - cz, v + 0.36 * around * 0.5) - 0.42
        w.fill(w.ink(e, 0.03) * (0.7), (214, 220, 224))
        w.groove(e, 0.04, 0.3, 0.4)
    for cz in (8.6, 11.0):
        e = np.hypot(z - cz, under) - 0.75
        w.fill(w.ink(e, 0.03), (70, 76, 84), 0.6)
        w.fill(w.ink(np.abs(e + 0.2) - 0.06, 0.03), (150, 156, 164))
        w.groove(e, 0.05, 0.5)
    # Время: лёгкая пыль и потёки, без грязи.
    streak = step(0.5, 0.85, w.noise(260, 8, 4)) * step(0.4, 0.7, w.noise(18, 5, 3))
    dirt = np.clip(streak * 0.07 + step(0.45, 0.85, w.noise(20, 14, 4)) * 0.06, 0, 0.3)
    w.c *= 1 - dirt[..., None] * np.array([0.6, 0.55, 0.5], np.float32)
    w.r = np.clip(w.r + dirt * 0.8 + (w.noise(60, 40, 3) - 0.5) * 0.08, 0.1, 1)
    w.c *= (1 + (w.noise(16, 12, 3) - 0.5) * 0.05)[..., None]
    w.h += (w.noise(14, 20, 3) - 0.5) * 0.10
    w.save("hull")


FIN = [(16.5, 4.6), (18.4, 7.0), (21.2, 9.6), (23.0, 10.7), (24.4, 11.05), (27.8, 11.1), (27.8, 2.6)]
RUDDER = [(28.05, 2.9), (28.05, 11.1), (29.6, 11.0), (30.5, 10.3), (30.9, 8.0), (30.9, 3.4), (30.2, 2.9)]
FIN_BOX = (16.0, 31.4, 2.2, 11.6)


def paint_airfin():
    w, z, r = flat_wrap(*FIN_BOX, 1800, 22)
    w.fill(np.ones(w.shape, np.float32), CORAL, 0.36)
    rudder = z > 27.92
    w.fill(rudder * 1.0, NAVY)
    lean = z - 0.72 * r
    w.fill(w.ink(np.abs(np.where(rudder, 9, lean - 15.9)) - 0.42, 0.02), PEARL)
    w.fill(w.ink(np.abs(np.where(rudder, 9, lean - 17.0)) - 0.16, 0.02), NAVY)
    w.fill(w.ink(np.abs(np.where(rudder, r - 10.0, 9)) - 0.4, 0.02), CORAL)
    for at in np.arange(3.4, 11, 0.95):
        w.groove(r - at, 0.035, 0.3, 0.35)
        w.rivets(r - at, z, 0.26, 0.11, 0.03)
    for at in (19.6, 22.4, 25.2):
        w.groove(np.where(rudder, 9, z - at), 0.035, 0.3, 0.35)
        w.rivets(np.where(rudder, 9, z - at), r, 0.26, 0.11, 0.03)
    dirt = step(0.42, 0.8, w.noise(12, 9, 5)) * 0.16 + step(0.55, 0.8, w.noise(9, 90, 4)) * 0.12
    w.c *= 1 - dirt[..., None] * np.array([0.6, 0.62, 0.66], np.float32)
    w.r = np.clip(w.r + dirt * 0.6, 0.1, 1)
    w.save("airfin")


def airship_hull():
    """Оболочка длиной 70 с оперением, причальным конусом и тросами."""
    hull = Shape(ENVELOPE)
    m = Model("sea", "airship_hull", int(os.environ.get("TEX", "2048")), seed=401, bevel=0.03)
    paint_hull(hull)
    paint_airfin()
    stations = [-35, -34.85, -34.7, -34.2, -33.4, -32.3, *np.linspace(-31, -17, 9), *np.linspace(-14.5, 22, 15), *np.linspace(24.5, 33, 6), 34, 34.7, 35, 35.1]
    hull.skin(m, "a_hull", stations, 60)

    # Причальный конус и рейки носа.
    m.tube([(0, 0, -34.6), (0, 0, -35.0), (0, 0, -35.5), (0, 0, -35.9)], [1.0, 0.92, 0.42, 0.3], "a_chrome", 20)
    m.tube([(math.cos(i / 16 * TAU) * 0.3, math.sin(i / 16 * TAU) * 0.3, -36.05) for i in range(16)], 0.09, "k_steel", 6, closed=True)
    for k in range(GORES):
        a = (k + 0.5) / GORES
        path = [hull.at(z, a, 0.05) for z in (-34.6, -33.8, -32.4, -30.6, -28.8)]
        m.tube(path, [0.12, 0.13, 0.13, 0.11, 0.05], "a_pearl", 6)
    m.tube([hull.at(-31.3, i / 40, 0.05) for i in range(40)], 0.09, "a_pearl", 6, closed=True)

    # Оперение крестом: киль, рули, петли, растяжки.
    for k in range(4):
        turn = Matrix.Rotation(k * TAU / 4, 3, "Z")
        place = lambda a, b, h, turn=turn: turn @ Vector((h, b, a))
        plate(m, FIN, place, 0.34, "a_fin", FIN_BOX, 0.88)
        plate(m, RUDDER, place, 0.26, "a_fin", FIN_BOX, 0.86)
        for b in (4.6, 7.0, 9.6):
            m.tube([place(27.6, b, 0), place(28.25, b, 0)], 0.3, "k_steel", 8)
        for s in (-1, 1):
            a = place(23.6, 9.4, s * 0.3)
            for z, q in ((21.0, 0.085), (26.0, 0.085)):
                r = float(np.interp(z, hull.z, hull.round)) / TAU
                ang = q * TAU
                foot = turn @ Vector((s * math.sin(ang) * r, math.cos(ang) * r, z))
                m.tube([a, foot], 0.045, "k_cable", 4)
            m.box(place(25.8, 10.2, s * 0.36), (0.3, 0.3, 0.3), "k_steel", turn, chamfer=0.06)
        m.blob(place(26.6, 11.2, 0), (0.17, 0.17, 0.26), "k_red_lens" if k != 2 else "k_lens", 2)

    # Тросы причальной команды, воздухозаборник баллонетов, огни.
    for s in (-1, 1):
        a = hull.side(-29.0, -2.6, s, 0.0)
        m.tube([a, a + Vector((s * 0.05, -2.6, 0.5)), a + Vector((0, -5.4, 1.7)), a + Vector((-s * 0.1, -7.6, 3.4))], 0.07, "rope", 5)
        m.blob(a, (0.2, 0.2, 0.2), "k_steel", 2)
    a = hull.at(6.2, 0.0)
    m.tube([a + Vector((0, 0.4, 1.4)), a + Vector((0, -0.45, 0.5)), a + Vector((0, -0.75, -0.3)), a + Vector((0, -0.8, -0.9))], [0.35, 0.7, 0.85, 0.85], "a_navy", 16, caps=False)
    m.tube([a + Vector((0, -0.8, -0.88)), a + Vector((0, -0.75, -0.2))], [0.76, 0.3], "k_black", 16)
    for z in (-10, 14):
        a = hull.at(z, 0.5)
        m.lathe(a - Vector((0, 0.05, 0)), [(0.3, 0), (0.3, 0.12), (0.18, 0.2)], "k_ink", 12)
        m.blob(a + Vector((0, 0.28, 0)), (0.18, 0.2, 0.18), "k_red_lens", 2)
    m.finish(view=(1, 0.05, -0.8), angle=40)


CABIN = [
    (-15.6, -10.0, 0.05, 0.05, 0.05, 2.0), (-15.35, -10.0, 0.8, 0.5, 0.55, 2.2), (-14.5, -9.95, 1.55, 1.25, 1.0, 2.5), (-13.0, -9.95, 2.05, 2.1, 1.35, 2.9),
    (-10.5, -9.95, 2.3, 2.6, 1.5, 3.2), (-1.5, -9.95, 2.3, 2.6, 1.5, 3.2), (1.5, -9.7, 2.0, 2.4, 1.25, 3.0), (4.2, -9.2, 1.25, 1.9, 0.8, 2.6),
    (6.0, -8.7, 0.45, 1.1, 0.4, 2.2), (6.3, -8.6, 0.05, 0.05, 0.05, 2.0),
]


def paint_cabin(shape):
    wide, tall = 3072, 1536
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 140, 23)
    side = (np.abs(x) > 0.15) & (np.abs(q - 0.5) > 0.07)
    read = np.where(q < 0.5, -z, z)
    w.fill(np.ones(w.shape, np.float32), PEARL, 0.3)
    d = y + 10.35 - 0.5 * step(0, 5, z) - 0.12 * step(-13, -15.5, z)
    w.fill(w.ink(d), NAVY)
    w.fill(w.ink(np.abs(d - 0.2) - 0.09), CORAL)
    # Стёкла: лобовое в три ряда переплётов, большие боковые, круглые в корме.
    panes = [poly(z, y, [(-15.25, -9.88), (-15.25, -8.9), (-14.2, -7.7), (-13.72, -8.0), (-13.72, -9.86)], 0.06),
             poly(z, y, [(-13.45, -9.86), (-13.45, -8.42), (-12.35, -8.2), (-12.35, -9.86)], 0.06)]
    panes += [rect(z, y, a, a + 1.55, -9.86, -8.35, 0.26) for a in (-12.0, -10.2, -8.4, -4.4, -2.6)]
    panes += [np.hypot(z - c, y + 9.05) - 0.42 for c in (0.2, 1.7)]
    door = np.where(side, rect(z, y, -6.55, -4.75, -11.15, -7.95, 0.3), 9)
    panes.append(rect(z, y, -6.3, -5.0, -9.86, -8.35, 0.24))
    front = np.minimum(panes[0], panes[1])  # лобовое идёт через нос без разрыва, переплёт рисуем отдельно
    bars = np.minimum(np.abs(np.abs(x) - 0.72), np.abs(x))
    front = np.where(z < -13.8, np.maximum(front, 0.05 - bars), front)
    glass = np.where(z < -12.3, front, np.where(side, np.min(panes, 0), 9))
    w.fill(w.ink(glass - 0.09), INK, 0.6)
    a = w.ink(glass)
    glow = 0.5 + 0.5 * np.sin(z * 1.3 + y * 2.2)
    shade = np.array(GLASS, np.float32) / 255 * (1.3 + 1.6 * step(-9.9, -8.3, y) + 0.7 * step(0.7, 0.98, glow))[..., None]
    w.c += (shade - w.c) * a[..., None]
    w.r += (0.05 - w.r) * a
    w.m += (0.25 - w.m) * a
    w.h -= a * 0.18
    w.h += np.clip(1 - np.abs(glass - 0.05) / 0.05, 0, 1) * 0.14
    w.free = 1 - w.ink(glass - 0.12)
    w.groove(door, 0.034, 0.75, 0.8)
    for at in (-13.55, -12.2, -8.55 + 1.75, -0.6, 2.6, 4.2):
        w.groove(z - at, 0.022, 0.4, 0.5)
        w.rivets(z - at, q * around, 0.2, 0.085, 0.024)
    for lev in (-10.95, -8.02):
        e = np.where(side & (z > -12.1), y - lev, 9)
        w.groove(e)
        w.rivets(e, z, 0.2, 0.085, 0.024)
    for s, here in ((1, side & (q < 0.5)), (-1, side & (q >= 0.5))):
        w.text("MONSTER PATROL", read, y, (-s * -10.2, -10.85 + 0.18), 0.3, PEARL, here)
        w.text("SM-85", read, y, (-s * 1.0, -10.5), 0.42, PEARL, here)
        w.text("PUSH", read, y, (-s * -5.1, -10.0), 0.09, INK, here)
        w.text("KEEP CLEAR OF PROPELLER", read, y, (-s * 0.95, -8.35), 0.13, CORAL, here)
    dirt = step(0.42, 0.8, w.noise(22, 12, 5)) * (0.08 + 0.2 * step(-10.6, -11.4, y)) + step(0.55, 0.8, w.noise(260, 8, 4)) * 0.08
    w.c *= 1 - (dirt * w.free)[..., None] * np.array([0.6, 0.62, 0.66], np.float32)
    w.r = np.clip(w.r + dirt * 0.5 * w.free, 0.04, 1)
    w.save("cabin")


def airship_cabin():
    """Гондола под оболочкой: окна, дверь, трап, колесо, моторы в кольцах."""
    cabin = Shape(CABIN)
    m = Model("sea", "airship_cabin", int(os.environ.get("TEX", "2048")), seed=402, bevel=0.02)
    paint_cabin(cabin)
    cabin.skin(m, "a_cabin", [-15.6, -15.5, -15.35, -15.0, -14.5, -13.8, -13.0, -11.8, -10.5, -7.5, -4.5, -1.5, 0, 1.5, 2.9, 4.2, 5.2, 6.0, 6.2, 6.3], 48)
    for s in (-1, 1):
        # Поручень, подножка, ручка двери, дождевой желоб.
        m.tube([cabin.side(z, -10.08, s, 0.1) for z in np.linspace(-12.2, -7.0, 6)], 0.05, "a_chrome", 6)
        for z in (-12.2, -9.6, -7.0):
            m.tube([cabin.side(z, -10.08, s, 0), cabin.side(z, -10.08, s, 0.1)], 0.045, "a_chrome", 6)
        m.tube([cabin.side(z, -7.95, s, 0.03) for z in np.linspace(-13.4, 2.0, 8)], 0.06, "a_navy", 6)
        p = cabin.side(-5.65, -11.2, s)
        m.box(p + Vector((s * 0.32, -0.1, 0)), (0.7, 0.09, 1.7), "k_ink", chamfer=0.02)
        m.box(cabin.side(-4.98, -10.1, s, 0.05), (0.08, 0.1, 0.34), "a_chrome", chamfer=0.02)
        # Мотор: пилон, капот, кольцо, стойки.
        px, py, pz = s * AIR_PROP[0], AIR_PROP[1], AIR_PROP[2]
        blade(m, (s * 1.9, -9.5, -0.6), (px, py, -0.6), 2.0, 1.7, 0.42, "a_pearl")
        m.tube([(s * 2.0, -8.0, -0.4), (px * 0.93, py + 0.3, -0.5)], 0.11, "a_chrome", 8)
        m.tube([(px, py, z) for z in (-3.0, -2.85, -2.3, -1.2, 0.4, 1.2, 1.7)], [0.25, 0.5, 0.74, 0.86, 0.82, 0.6, 0.34], "a_coral", 20)
        m.tube([(px, py, -2.2), (px, py, -1.95)], [0.80, 0.84], "a_pearl", 20)
        m.tube([(px, py - 0.55, -2.75), (px, py - 0.62, -2.2)], [0.3, 0.34], "k_black", 12)
        for i in range(4):
            m.box((px + s * 0.80, py + 0.2, -1.2 + i * 0.3), (0.12, 0.42, 0.1), "k_black", chamfer=0.01)
        m.tube([(px - s * 0.4, py - 0.72, -0.4), (px - s * 0.45, py - 1.0, 0.2), (px - s * 0.45, py - 1.05, 0.9)], [0.13, 0.13, 0.15], "k_burnt", 10)
        lip = [(2.02, 1.2), (2.12, 1.05), (2.26, 1.02), (2.36, 1.15), (2.34, 2.2), (2.2, 2.95), (2.1, 2.98), (2.03, 2.5)]
        ring(m, (px, py, 0), lip, "a_navy", 32)
        ring(m, (px, py, 0), [(2.355, 1.55), (2.385, 1.6), (2.385, 1.85), (2.355, 1.9)], "a_coral", 32)
        for k in range(4):
            d = Vector((math.cos(k * TAU / 4 + 0.785), math.sin(k * TAU / 4 + 0.785), 0))
            m.tube([Vector((px, py, 0.9)) + d * 0.6, Vector((px, py, 1.25)) + d * 2.1], 0.08, "a_chrome", 6)
        m.blob((px + s * 2.36, py, 1.7), (0.12, 0.16, 0.22), "k_red_lens" if s < 0 else "k_green_lens", 2)
        # Фары.
        a = cabin.side(-14.6, -10.65, s)
        m.tube([a + Vector((0, 0, 0.1)), a + Vector((s * 0.05, -0.05, -0.35))], [0.2, 0.25], "k_ink", 12)
        m.tube([a + Vector((s * 0.05, -0.05, -0.34)), a + Vector((s * 0.05, -0.05, -0.4))], [0.21, 0.18], "a_warm", 12)
    # Колесо на стойке, антенны, прожектор, верёвочный трап.
    m.tube([(0, -11.3, -7.8), (0, -12.4, -7.6)], [0.2, 0.15], "a_chrome", 10)
    for s in (-1, 1):
        m.tube([(s * 0.35, -12.3, -7.6), (s * 0.35, -12.95, -7.4)], 0.07, "k_steel", 6)
    m.tube([(-0.35, -12.35, -7.6), (0.35, -12.35, -7.6)], 0.09, "k_steel", 6)
    m.tube([(-0.24, -12.95, -7.4), (-0.18, -12.95, -7.4), (0.18, -12.95, -7.4), (0.24, -12.95, -7.4)], [0.5, 0.62, 0.62, 0.5], "k_rubber", 20)
    m.tube([(-0.38, -12.95, -7.4), (0.38, -12.95, -7.4)], 0.13, "a_chrome", 10)
    m.lathe((0, -11.85, -11.6), [(0.1, 0), (0.42, 0.12), (0.46, 0.35), (0.3, 0.5)], "k_ink", 16)
    m.tube([(0, -11.7, -11.95), (0, -11.72, -12.1)], [0.3, 0.27], "a_warm", 14)
    for z in (-3.4, -1.6):
        a = cabin.at(z, 0.0)
        m.box(a + Vector((0, -0.28, 0)), (0.05, 0.6, 0.3), "a_pearl", Matrix.Rotation(0.35, 3, "X"), chamfer=0.02)
    m.finish(view=(1, 0.1, -0.8), angle=40)


def airship_prop():
    """Винт дирижабля: четыре лопасти, радиус 1.9, ось Z, кок смотрит назад (+Z)."""
    m = Model("sea", "airship_prop", 512, seed=403, bevel=0.02)
    m.tube([(0, 0, -0.2), (0, 0, 0.1), (0, 0, 0.45), (0, 0, 0.75)], [0.34, 0.36, 0.26, 0.04], "a_pearl", 16)
    for k in range(4):
        d = Vector((math.cos(k / 4 * TAU), math.sin(k / 4 * TAU), 0))
        blade(m, d * 0.25, d * 1.92, 0.46, 0.42, 0.11, "a_blade", 0.6, (0, 0, 1), "a_coral")
    m.finish(view=(0.5, 0.2, 1), angle=42)


# --- Гидросамолёт ----------------------------------------------------------------------------
YELLOW, RED, CREAM = (248, 180, 20), (200, 28, 26), (244, 242, 234)
FUSELAGE = [
    (-7.55, 0.2, 1.46, 1.46, 1.46, 2.0), (-7.2, 0.2, 1.57, 1.57, 1.57, 2.0), (-5.55, 0.2, 1.57, 1.58, 1.57, 2.0), (-5.45, 0.2, 1.49, 1.50, 1.49, 2.05),
    (-4.1, 0.25, 1.50, 1.58, 1.50, 2.2), (-2.75, 0.3, 1.51, 2.24, 1.50, 2.7), (-0.4, 0.3, 1.50, 2.30, 1.50, 2.7), (1.6, 0.4, 1.32, 1.98, 1.30, 2.5),
    (3.4, 0.58, 1.04, 1.40, 1.02, 2.3), (6.0, 0.95, 0.70, 0.78, 0.66, 2.2), (8.6, 1.30, 0.36, 0.44, 0.36, 2.1), (9.45, 1.40, 0.16, 0.20, 0.16, 2.0), (9.6, 1.41, 0.03, 0.03, 0.03, 2.0),
]
FLOAT = [
    (-6.95, -3.05, 0.05, 0.05, 0.05, 2.0), (-6.8, -3.06, 0.24, 0.16, 0.18, 2.0), (-6.0, -3.26, 0.52, 0.34, 0.52, 2.1), (-3.8, -3.5, 0.75, 0.44, 0.88, 2.2),
    (-0.2, -3.5, 0.75, 0.44, 0.88, 2.2), (0.05, -3.5, 0.73, 0.44, 0.62, 2.2), (2.6, -3.38, 0.50, 0.38, 0.44, 2.1), (4.6, -3.22, 0.22, 0.22, 0.22, 2.0), (4.8, -3.2, 0.04, 0.04, 0.04, 2.0),
]
WING_BOX = (-12.0, 12.0, -3.5, 0.6)
TAIL_BOX = (-4.4, 4.4, 6.7, 9.7)
PFIN = [(6.4, 1.6), (7.6, 2.35), (8.5, 4.3), (8.85, 4.75), (9.3, 4.9), (9.3, 1.5)]
PRUDDER = [(9.42, 1.55), (9.42, 4.92), (9.95, 4.85), (10.3, 4.45), (10.42, 3.2), (10.3, 1.9), (10.0, 1.5)]
PFIN_BOX = (6.2, 10.6, 1.3, 5.1)


def weather(w, amount, seed_x=20, seed_y=12):
    """Пыль, мелкие потёки и разный тон листов — чтобы краска не казалась пластиком."""
    dirt = step(0.42, 0.8, w.noise(seed_x, seed_y, 5)) * amount + step(0.55, 0.8, w.noise(seed_x * 10, 9, 4)) * amount * 0.6
    w.c *= 1 - (dirt * w.free)[..., None] * np.array([0.56, 0.64, 0.74], np.float32)
    w.c *= (1 + (w.noise(seed_x + 9, seed_y + 5, 3) - 0.5) * 0.10 * w.free)[..., None]
    w.r = np.clip(w.r + dirt * 0.6 * w.free + (w.noise(80, 50, 3) - 0.5) * 0.08 * w.free, 0.04, 1)
    w.h += (w.noise(26, 18, 2) - 0.5) * 0.08 * w.free


def paint_fuselage(shape):
    wide, tall = 3584, 2048
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 200, 31)
    right = q < 0.5
    away = np.abs(q - 0.5) * around
    side = np.minimum(np.abs(q - 0.5), np.minimum(q, 1 - q)) > 0.06
    read = np.where(right, -z, z)
    w.fill(np.ones(w.shape, np.float32), YELLOW, 0.28)
    # Красная полоса: у носа широкая, к хвосту поднимается и сходит в киль; по краям белая кайма.
    mid = -0.18 + 0.14 * (z + 5) * step(-2, 6, z) * 0.9
    half = 0.52 - 0.034 * (z + 7)
    d = np.where(side, np.abs(y - mid) - half, 9)
    w.fill(w.ink(d - 0.13), CREAM)
    w.fill(w.ink(d), RED)
    w.fill(w.ink(np.abs(d + 0.13) - 0.028), (244, 190, 60))
    w.fill(w.ink(z + 6.95), RED)
    w.fill(w.ink(np.abs(z + 6.88) - 0.07), CREAM)
    w.fill(w.ink(rect(z, away, -6.7, -3.95, -1, 0.72, 0.2)), INK, 0.75)  # матовая накладка от бликов

    # Стёкла.
    panes = [np.where(side, poly(z, y, p, 0.09), 9) for p in (
        [(-3.35, 1.0), (-2.78, 1.62), (-2.78, 0.95)], [(-2.45, 0.92), (-2.45, 2.02), (-1.28, 2.02), (-1.28, 0.92)],
        [(-0.88, 0.95), (-0.88, 2.02), (0.18, 1.98), (0.18, 0.95)], [(0.56, 1.0), (0.56, 1.92), (1.2, 1.78), (1.55, 1.42), (1.55, 1.0)])]
    screen = np.maximum(rect(z, away, -3.86, -2.72, -1, 1.28, 0.14), 0.045 - away)
    panes += [screen, np.where(side, np.hypot(z - 2.35, y - 1.22) - 0.2, 9)]
    glass = np.min(panes, 0)
    w.fill(w.ink(glass - 0.08), INK, 0.6)
    a = w.ink(glass)
    glow = 0.5 + 0.5 * np.sin(z * 2.1 + y * 2.8)
    shade = np.array((18, 34, 50), np.float32) / 255 * (1.2 + 1.5 * step(0.8, 2.3, y) + 0.8 * step(0.72, 0.98, glow))[..., None]
    w.c += (shade - w.c) * a[..., None]
    w.r += (0.05 - w.r) * a
    w.m += (0.25 - w.m) * a
    w.h -= a * 0.16
    w.h += np.clip(1 - np.abs(glass - 0.045) / 0.045, 0, 1) * 0.14
    w.free = 1 - w.ink(glass - 0.1)
    # Двери, капот, стыки, заклёпки.
    door = np.minimum(np.where(side, rect(z, y, -2.62, -1.1, -0.95, 2.18, 0.2), 9), np.where(side, rect(z, y, -1.0, 0.36, -0.85, 2.18, 0.2), 9))
    w.groove(door, 0.026, 0.75, 0.8)
    keep, w.free = w.free, w.free * (1 - w.ink(door - 0.04))
    for at in (-6.6, -5.0, -3.98, -2.7, 0.44, 1.9, 3.1, 4.4, 5.7, 7.0, 8.2):
        w.groove(z - at, 0.018, 0.4, 0.5)
        w.rivets(z - at, q * around, 0.15, 0.065, 0.018)
    for k in (0.10, 0.27, 0.73, 0.90, 0.5):
        e = np.where(z > 0.5, (q - k) * around, 9)
        w.groove(e, 0.018, 0.4, 0.5)
        w.rivets(e, z, 0.15, 0.065, 0.018)
    for i in range(7):  # жалюзи капота
        e = np.where(side, rect(z, y, -5.42 + 0.0, -5.0, 0.55 + i * 0.11, 0.61 + i * 0.11, 0.02), 9)
        w.fill(w.ink(e), (22, 22, 24), 0.8)
        w.h -= w.ink(e) * 0.4
    for z0, z1, y0, y1 in ((-6.3, -5.7, 0.6, 1.0), (2.8, 3.5, 0.0, 0.35), (4.6, 5.2, 0.95, 1.2), (-4.7, -4.2, -0.95, -0.6)):
        e = np.where(side, rect(z, y, z0, z1, y0, y1, 0.05), 9)
        w.groove(e, 0.014, 0.3, 0.45)
    w.free = keep
    for s, here in ((1, side & right), (-1, side & ~right)):
        w.text("MONSTER AIR", read, y, (-s * -4.75, -0.16), 0.36, CREAM, here & (z < -2.7), font="LuckiestGuy-Regular.ttf")
        w.text("SM-07", read, y, (-s * 3.95, 1.36), 0.42, RED, here, font="LuckiestGuy-Regular.ttf")
        w.text("NO STEP", read, y, (-s * -5.9, 1.2), 0.1, INK, here)
        w.text("RESCUE", read, y, (-s * -1.86, 0.72), 0.1, INK, here)
        w.text("FUEL", read, y, (-s * -4.45, -1.08), 0.1, INK, here)
    # Копоть за выхлопом и масло у капота.
    soot = step(-5.0, -4.2, z) * step(1.5, -3.5, z) * step(0.5, 0.0, np.abs(y + 0.95 + 0.02 * z)) * (0.35 + 0.65 * w.noise(50, 14, 4)) * side
    w.c += (np.array([0.07, 0.06, 0.05], np.float32) - w.c) * (np.clip(soot * 0.75, 0, 0.75) * w.free)[..., None]
    weather(w, 0.14)
    chips = step(0.675, 0.70, w.noise(260, 150, 4)) * step(-6.4, -7.4, z)
    w.fill(chips * 0.8, (168, 170, 168), 0.5, 0.6)
    w.save("pbody")


def paint_planes():
    """Крыло и стабилизатор: в картинке нижняя половина — вид снизу, верхняя — вид сверху."""
    x0, x1, z0, z1 = WING_BOX
    wide, tall = 3600, 1240
    X = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide * (x1 - x0) + x0)[None], (tall, wide))
    f = ((np.arange(tall, dtype=np.float32) + 0.5) / tall * 2)[:, None]
    upper = np.broadcast_to(f >= 1, (tall, wide))
    Z = np.broadcast_to((f % 1) * (z1 - z0) + z0, (tall, wide))
    w = Wrap(X, Z, X, 1 / 150, 32)
    ax = np.abs(X)
    w.fill(np.ones(w.shape, np.float32), YELLOW, 0.3)
    lean = ax + 0.35 * (Z + 1.5)
    w.fill(w.ink(8.15 - lean, 0.02), CREAM)
    w.fill(w.ink(8.6 - lean, 0.02), RED)
    w.fill(w.ink(np.abs(lean - 7.85) - 0.09, 0.02), RED)
    w.fill(w.ink(Z + 2.72, 0.02) * (lean < 7.7), RED)
    for at in np.arange(1.0, 11.6, 0.95):
        w.groove(ax - at, 0.018, 0.35, 0.4)
        w.rivets(ax - at, Z, 0.16, 0.07, 0.018)
    w.groove(Z + 2.5, 0.018, 0.35, 0.4)
    w.rivets(Z + 2.5, X, 0.16, 0.07, 0.018)
    for a0, a1 in ((1.5, 5.8), (5.95, 10.9)):
        w.groove(np.where(ax > a0 - 0.1, rect(ax, Z, a0, a1, -0.62, 2.0, 0.04), 9), 0.03, 0.8, 0.85)
    w.text("SM-07", X, np.where(upper, -Z, 9), (4.6, 1.65), 1.25, RED, upper, font="LuckiestGuy-Regular.ttf")
    w.text("SEA", -X, np.where(upper, 9, -Z), (6.35, 1.6), 1.2, RED, ~upper, font="LuckiestGuy-Regular.ttf")
    w.text("AIR", -X, np.where(upper, 9, -Z), (-6.35, 1.6), 1.2, RED, ~upper, font="LuckiestGuy-Regular.ttf")
    w.text("NO STEP", X, np.where(upper, -Z, 9), (-3.6, 0.25), 0.2, INK, upper)
    weather(w, 0.13, 30, 10)
    w.save("pwing")

    x0, x1, z0, z1 = TAIL_BOX
    wide, tall = 1500, 1020
    X = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide * (x1 - x0) + x0)[None], (tall, wide))
    f = ((np.arange(tall, dtype=np.float32) + 0.5) / tall * 2)[:, None]
    Z = np.broadcast_to((f % 1) * (z1 - z0) + z0, (tall, wide))
    w = Wrap(X, Z, X, 1 / 170, 33)
    ax = np.abs(X)
    w.fill(np.ones(w.shape, np.float32), YELLOW, 0.3)
    w.fill(w.ink(2.7 - ax, 0.02), CREAM)
    w.fill(w.ink(2.95 - ax, 0.02), RED)
    for at in np.arange(0.7, 4.2, 0.7):
        w.groove(ax - at, 0.018, 0.35, 0.4)
        w.rivets(ax - at, Z, 0.15, 0.07, 0.018)
    w.groove(Z - 8.62, 0.03, 0.8, 0.85)
    weather(w, 0.13, 12, 8)
    w.save("ptail")

    w, z, y = flat_wrap(*PFIN_BOX, 1200, 34)
    w.fill(np.ones(w.shape, np.float32), RED, 0.3)
    w.fill(w.ink(np.abs(y - 4.42) - 0.11), CREAM)
    w.fill(w.ink(np.abs(y - 4.2) - 0.04), (244, 190, 60))
    tendril(w, z, y, [(10.5, 1.7), (9.9, 2.0), (9.2, 2.1), (8.75, 2.7), (9.1, 3.45), (9.75, 3.6), (10.0, 3.15), (9.7, 2.85), (9.45, 3.05)], 0.34, 0.08, (34, 150, 150), (8, 40, 60), (150, 232, 214), rim=0.05, soft=0.012)
    for at in (2.0, 2.7, 3.4, 4.05):
        w.groove(y - at, 0.016, 0.35, 0.35)
        w.rivets(y - at, z, 0.15, 0.065, 0.017)
    weather(w, 0.13, 10, 10)
    w.save("pfin")


def paint_float(shape):
    wide, tall = 2400, 1000
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 200, 35)
    away = np.abs(q - 0.5) * around
    side = np.minimum(np.abs(q - 0.5), np.minimum(q, 1 - q)) > 0.05
    w.fill(np.ones(w.shape, np.float32), CREAM, 0.3)
    d = np.where(side, np.abs(y + 3.42 - 0.03 * z) - 0.17 + 0.012 * (z + 7), 9)
    w.fill(w.ink(d), RED)
    w.fill(w.ink(np.abs(d - 0.09) - 0.025), (244, 190, 60))
    w.fill(w.ink(z + 6.35), RED)
    w.fill(w.ink(rect(z, away, -5.0, 1.6, -1, 0.24, 0.05)), (54, 58, 64), 0.9)  # дорожка от скольжения
    for at in (-5.6, -4.4, -3.2, -2.0, -0.8, 0.1, 1.4, 2.6, 3.7):
        w.groove(z - at, 0.018, 0.4, 0.45)
        w.rivets(z - at, q * around, 0.14, 0.06, 0.017)
    e = np.where(side, y + 3.72, 9)
    w.groove(e, 0.018, 0.4, 0.45)
    w.rivets(e, z, 0.14, 0.06, 0.017)
    # Ватерлиния: зеленоватый налёт и соль.
    line = -3.86 + 0.07 * (w.noise(30, 4, 3) - 0.5)
    slime = step(line + 0.12, line - 0.12, y) * (0.35 + 0.4 * w.noise(40, 14, 4))
    w.c += (np.array((104, 116, 84), np.float32) / 255 - w.c) * (slime * 0.45)[..., None]
    w.c += (np.array((250, 250, 244), np.float32) / 255 - w.c) * (np.clip(1 - np.abs(y - line - 0.1) / 0.05, 0, 1) * 0.4)[..., None]
    w.r = np.clip(w.r + slime * 0.4, 0.05, 1)
    weather(w, 0.09)
    w.save("pfloat")


def foil(m, rows, mat, box):
    """Крыло целиком от конца до конца: rows — (x, y, z середины, хорда, толщина). Верх и низ — свои половины картинки."""
    x0, x1, z0, z1 = box
    top = [(-0.5, 0.0), (-0.485, 0.17), (-0.44, 0.31), (-0.34, 0.45), (-0.16, 0.52), (0.1, 0.43), (0.32, 0.22), (0.5, 0.02)]
    low = [(-0.5, 0.0), (-0.485, -0.14), (-0.42, -0.26), (-0.25, -0.34), (0.1, -0.28), (0.5, -0.02)]
    for shape, up in ((top, 1), (low, 0)):
        verts, local, faces = [], [], []
        n = len(shape)
        for x, y, z, chord, thick in rows:
            for u, v in shape:
                p = Vector((x, y + v * thick, z + u * chord))
                verts.append(p)
                local.append(((x - x0) / (x1 - x0), ((p.z - z0) / (z1 - z0) * 0.996 + 0.002 + up) / 2, 0))
        for i in range(len(rows) - 1):
            for k in range(n - 1):
                f = (i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k)
                nrm = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]])
                faces.append(f if (nrm.y > 0) == bool(up) else tuple(reversed(f)))
        m.add(verts, faces, mat, local, 0)


def plane_body():
    """Самолёт: длина 18, размах 23, поплавки, звездообразный мотор."""
    body, pontoon = Shape(FUSELAGE), Shape(FLOAT)
    m = Model("sea", "plane_body", int(os.environ.get("TEX", "2048")), seed=411, bevel=0.02)
    paint_fuselage(body)
    paint_planes()
    paint_float(pontoon)
    body.skin(m, "p_body", [-7.55, -7.4, -7.2, -6.4, -5.55, -5.45, -4.8, -4.1, -3.65, -3.2, -2.75, -2.0, -1.2, -0.4, 0.6, 1.6, 2.5, 3.4, 4.7, 6.0, 7.3, 8.6, 9.1, 9.45, 9.6], 44)

    # Мотор в кольце капота: картер, девять цилиндров с рёбрами, толкатели, выхлоп.
    c = Vector((0, 0.2, 0))
    ring(m, c, [(1.24, -7.45), (1.24, -7.62), (1.32, -7.76), (1.45, -7.76), (1.56, -7.62), (1.585, -7.3), (1.5, -7.2)], "p_red", 40)
    m.tube([c + Vector((0, 0, -7.0)), c + Vector((0, 0, -7.12))], [1.5, 1.5], "k_black", 28)
    m.tube([c + Vector((0, 0, z)) for z in (-7.1, -7.5, -7.75, -8.0, -8.12)], [0.62, 0.58, 0.44, 0.3, 0.2], "a_chrome", 18)
    for i in range(9):
        a = i / 9 * TAU + 0.17
        d = Vector((math.cos(a), math.sin(a), 0))
        path = [c + d * (0.5 + 0.07 * j) + Vector((0, 0, -7.38)) for j in range(11)]
        m.tube(path, [0.2 if j % 2 else 0.15 for j in range(10)] + [0.13], "k_steel", 10)
        for s in (-1, 1):
            t = Vector((-d.y, d.x, 0)) * 0.075 * s
            m.tube([c + d * 0.5 + t + Vector((0, 0, -7.58)), c + d * 1.14 + t * 1.4 + Vector((0, 0, -7.55))], 0.025, "a_chrome", 5)
        m.box(c + d * 1.17 + Vector((0, 0, -7.45)), (0.2, 0.2, 0.26), "k_ink", Matrix.Rotation(a, 3, "Z"), chamfer=0.03)
    for s in (-1, 1):
        m.tube([(s * 1.1, -0.85, -5.9), (s * 1.36, -1.08, -5.5), (s * 1.5, -1.22, -4.9), (s * 1.54, -1.27, -4.35)], [0.17, 0.18, 0.19, 0.2], "k_burnt", 14, caps=False)
        m.tube([(s * 1.54, -1.27, -4.38), (s * 1.5, -1.22, -4.8)], [0.17, 0.1], "k_black", 12)
        # Ручки дверей, поручни, подножки, зеркало воздуха.
        for z in (-1.3, 0.12):
            m.box(body.side(z, 0.62, s, 0.03), (0.05, 0.07, 0.26), "a_chrome", chamfer=0.015)
        m.tube([body.side(-3.0, -0.95, s, 0), body.side(-3.0, -0.95, s, 0.28) + Vector((0, -0.2, 0)), body.side(-2.6, -0.95, s, 0.28) + Vector((0, -0.2, 0)), body.side(-2.6, -0.95, s, 0)], 0.035, "a_chrome", 6)
    m.tube([(0.5, -1.2, -5.0), (0.5, -1.45, -4.9), (0.5, -1.45, -3.9), (0.5, -1.2, -3.8)], [0.2, 0.3, 0.3, 0.2], "k_ink", 12)  # маслорадиатор

    # Крыло: одно целое над кабиной, обтекатель, подкосы с перемычками.
    span = [-11.55, -11.4, -11.0, -9.8, -7.8, -5.2, -2.4, 0, 2.4, 5.2, 7.8, 9.8, 11.0, 11.4, 11.55]
    chord = [0.9, 1.7, 2.3, 2.62, 2.86, 3.02, 3.16, 3.2, 3.16, 3.02, 2.86, 2.62, 2.3, 1.7, 0.9]
    foil(m, [(x, 2.6 + 0.03 * abs(x), -1.45, k, 0.02 if k < 1 else 0.52 * min(1, 0.35 + k / 3.4)) for x, k in zip(span, chord)], "p_wing", WING_BOX)
    m.box((0, 2.42, -1.35), (2.2, 0.36, 2.7), "p_yellow", chamfer=0.12)
    for s in (-1, 1):
        ends = []
        for z0, z1 in ((-2.35, -2.35), (-0.55, -0.75)):
            a, b = Vector((s * 1.42, -0.75, z0)), Vector((s * 6.0, 2.66, z1))
            ends.append((a, b))
            blade_strut(m, a, b, 0.36, 0.13, "p_yellow")
            for p in (a, b):
                m.blob(p, (0.16, 0.16, 0.24), "a_chrome", 2)
        p, r = ends[0][0].lerp(ends[0][1], 0.55), ends[1][0].lerp(ends[1][1], 0.55)
        m.tube([p, r], 0.05, "a_chrome", 6)
        for q in (p, r):
            m.tube([q, Vector((q.x + s * 0.25, 2.62, q.z))], 0.05, "a_chrome", 6)
        m.blob((s * 11.5, 2.95, -1.5), (0.13, 0.13, 0.26), "k_green_lens" if s > 0 else "k_red_lens", 2)
        m.tube([(s * 3.4, 2.68, -2.85), (s * 3.4, 2.68, -3.12)], [0.25, 0.2], "a_chrome", 14)
        m.tube([(s * 3.4, 2.68, -3.1), (s * 3.4, 2.68, -3.16)], [0.18, 0.14], "a_warm", 14)
        for x in (2.6, 5.0, 7.4, 9.6):  # петли закрылков
            m.box((s * x, 2.5 + 0.03 * x, -0.5), (0.07, 0.16, 0.6), "p_yellow", chamfer=0.02)
        # Стойки поплавков, растяжки, ступени.
        for z in (-4.5, -0.5):
            blade_strut(m, Vector((s * 1.05, -0.95, z + 0.5)), Vector((s * 2.7, -3.1, z)), 0.34, 0.14, "p_white")
        for a, b in (((s * 1.05, -0.95, -4.0), (s * 2.7, -3.1, -0.7)), ((s * 1.05, -0.95, 0.0), (s * 2.7, -3.1, -4.3))):
            m.tube([a, b], 0.03, "a_chrome", 5)
        for k in (0.35, 0.65):
            p = Vector((s * 1.05, -0.95, 0.0)).lerp(Vector((s * 2.7, -3.1, -0.5)), k)
            m.box(p + Vector((s * 0.12, 0, 0)), (0.5, 0.05, 0.22), "k_ink", chamfer=0.01)
        # Поплавок.
        verts, local, faces, seg = [], [], [], 28
        stations = [-6.95, -6.88, -6.8, -6.4, -6.0, -5.0, -3.8, -2.0, -0.2, 0.05, 1.3, 2.6, 3.7, 4.6, 4.8]
        for z in stations:
            for k in range(seg + 1):
                verts.append(pontoon.at(z, k / seg) + Vector((s * 2.7, 0, 0)))
                local.append(((z - FLOAT[0][0]) / (FLOAT[-1][0] - FLOAT[0][0]), k / seg, 0))
        for i in range(len(stations) - 1):
            for k in range(seg):
                o = seg + 1
                faces.append((i * o + k, i * o + k + 1, (i + 1) * o + k + 1, (i + 1) * o + k))
        m.add(verts, faces, "p_float", local, 0)
        m.blob((s * 2.7, -3.06, -6.92), (0.2, 0.2, 0.14), "k_rubber", 2)
        for z in (-5.4, -2.4, 1.9):
            for k in (-1, 1):
                m.tube([(s * 2.7 + k * 0.3, -3.1, z), (s * 2.7 + k * 0.3, -2.95, z)], 0.035, "a_chrome", 5)
            m.tube([(s * 2.7 - 0.4, -2.94, z), (s * 2.7 + 0.4, -2.94, z)], 0.04, "a_chrome", 6)
        m.box((s * 2.7, -3.35, 4.95), (0.06, 0.75, 0.42), "p_red", chamfer=0.02)  # водяной руль
        m.tube([(s * 2.7, -2.95, 4.85), (s * 2.7, -3.7, 4.85)], 0.045, "a_chrome", 6)
        m.tube([(s * 2.7, -2.95, 4.85), (s * 0.5, -0.3, 3.4)], 0.015, "k_cable", 4)
    for z in (-4.5, -0.5):
        m.tube([(-2.7, -3.22, z), (2.7, -3.22, z)], 0.09, "a_chrome", 8)

    # Хвост: стабилизатор с подкосами, киль, руль, буксирный крюк, тяги, антенна.
    span = [-4.2, -4.1, -3.8, -2.6, -1.2, 0, 1.2, 2.6, 3.8, 4.1, 4.2]
    chord = [0.7, 1.1, 1.42, 1.75, 2.0, 2.1, 2.0, 1.75, 1.42, 1.1, 0.7]
    foil(m, [(x, 1.72 + 0.02 * abs(x), 8.25, k, 0.01 if k < 0.8 else 0.28 * min(1, 0.4 + k / 2.6)) for x, k in zip(span, chord)], "p_tail", TAIL_BOX)
    place = lambda a, b, h: Vector((h, b, a))
    plate(m, PFIN, place, 0.15, "p_fin", PFIN_BOX, 0.86)
    plate(m, PRUDDER, place, 0.12, "p_fin", PFIN_BOX, 0.84)
    for s in (-1, 1):
        m.tube([(s * 0.35, 1.05, 8.1), (s * 2.0, 1.68, 8.2)], 0.05, "a_chrome", 6)
        m.tube([(s * 0.14, 3.9, 8.8), (s * 2.2, 1.85, 8.2)], 0.018, "k_cable", 4)
        m.tube([(s * 0.75, 1.0, 5.4), (s * 0.12, 2.0, 9.5)], 0.014, "k_cable", 4)
    m.blob((0, 5.0, 9.3), (0.1, 0.14, 0.16), "k_red_lens", 2)
    m.tube([(0, 1.25, 8.9), (0, 1.0, 9.6), HOOK], [0.09, 0.08, 0.07], "k_steel", 8)
    m.tube([Vector(HOOK) + Vector((0, math.sin(i / 14 * TAU) * 0.17, 0.16 + math.cos(i / 14 * TAU) * 0.17)) for i in range(14)], 0.045, "k_steel", 6, closed=True)
    m.tube([(0, 2.75, 0.2), (0, 3.45, 0.5)], [0.05, 0.03], "k_ink", 6)
    m.tube([(0, 3.4, 0.48), (0, 4.88, 9.0)], 0.014, "k_cable", 4)
    m.lathe((0, 2.8, -1.3), [(0.16, 0), (0.16, 0.1), (0.08, 0.2)], "k_red_lens", 12)
    m.tube([(-7.0, 2.7, -2.7), (-7.0, 2.55, -2.9), (-7.0, 2.55, -3.6)], [0.05, 0.04, 0.025], "a_chrome", 6)
    m.finish(view=(1, 0.3, -0.85), angle=40)


def blade_strut(m, a, b, chord, thick, mat):
    """Подкос каплевидного сечения: хорда вдоль Z."""
    d = (b - a).normalized()
    up = Vector((0, 0, 1)).cross(d).normalized()
    shape = [(-0.5, 0), (-0.3, 0.45), (0.0, 0.5), (0.5, 0), (0.0, -0.5), (-0.3, -0.45)]
    verts = [p + Vector((0, 0, 1)) * u * chord + up * v * thick for p in (a, b) for u, v in shape]
    local = [(j * (b - a).length, u, v) for j in (0, 1) for u, v in shape]
    faces = [(k, (k + 1) % 6, 6 + (k + 1) % 6, 6 + k) for k in range(6)] + [tuple(reversed(range(6))), tuple(range(6, 12))]
    solid(m, verts, faces, mat, local)


def plane_prop():
    """Трёхлопастный винт самолёта, радиус 2.25, ось Z, кок в −Z."""
    m = Model("sea", "plane_prop", 512, seed=412, bevel=0.02)
    m.tube([(0, 0, z) for z in (0.2, 0.0, -0.3, -0.62, -0.85, -0.93)], [0.42, 0.46, 0.42, 0.29, 0.13, 0.02], "p_red", 20)
    m.tube([(0, 0, 0.02), (0, 0, -0.06)], [0.475, 0.475], "p_white", 20)
    for k in range(3):
        a = k / 3 * TAU + 0.5
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(m, d * 0.25, d * 2.25, 0.5, 0.42, 0.13, "a_blade", 0.55, (0, 0, 1), "p_yellow")
    m.finish(view=(0.5, 0.2, -1), angle=42)


ALL = [airship_hull, airship_cabin, airship_prop, plane_body, plane_prop]
if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for build in ALL:
        if not names or build.__name__ in names:
            build()
