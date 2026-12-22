"""Вёдра тренировки по art/training/bucket/ref: дерево, жесть, медь, золото, алмаз.

Размеры — как в src/server/Game/Buckets.luau: высота 3.2, радиус дна 1.7, верха 2.1; игрок стоит
со стороны +Z. Воды в модели нет: её ставит игра (деталь Water), иначе не будет брызг.
Запуск: python art/harbor/buckets.py [имя …]
"""

import math

from harborkit import Model, Vector
from props import TAU, arc, main, plate, ring, spin

H, RB, RT = 3.2, 1.7, 2.1


def r(y):
    return RB + (RT - RB) * y / H


def wall(a, y, out=0.0):
    """Точка на стенке: угол a от +Z вправо (+X), высота y."""
    return Vector((math.sin(a) * (r(y) + out), y, math.cos(a) * (r(y) + out)))


def shell(m, mat, outer, inner=0.14, seg=30):
    """Стенки с дном: outer — профиль снаружи снизу вверх, внутрь — ровно до дна."""
    profile = [(0.001, 0.0), *outer, (r(H) - inner, H), (r(0.3) - inner, 0.3), (0.001, 0.3)]
    spin(m, (0, 0, 0), (0, 1, 0), profile, mat, seg)


def bucket_wooden():
    m = Model("training", "bucket_wooden", 1024, seed=101, bevel=0.05)
    n = 12
    for i in range(n):
        a0, a1 = (i - 0.485) / n * TAU, (i + 0.485) / n * TAU
        ear = i in (3, 9)  # доски на ±X держат верёвку
        top = H + (0.55 if ear else 0.09 * math.sin(i * 2.6))
        s = m.shift()
        verts, local = [], []
        for y in (0.0, top):
            for d in (0.0, 0.3):
                for a in (a0, a1):
                    q = (r(min(y, H)) - d) / math.cos(math.pi / n)
                    verts.append(Vector((math.sin(a) * q, y, math.cos(a) * q)))
                    local.append(Vector((y, (a - (a0 + a1) / 2) * 2, d)) + s)
        m.add(verts, [(0, 1, 5, 4), (3, 2, 6, 7), (2, 0, 4, 6), (1, 3, 7, 5), (4, 5, 7, 6), (0, 2, 3, 1)], "wood", local, None, False)
    spin(m, (0, 0, 0), (0, 1, 0), [(0.001, 0.08), (r(0.1) - 0.2, 0.08), (r(0.3) - 0.2, 0.3), (0.001, 0.3)], "wood_dark", 12)
    for y in (0.6, 2.35):
        spin(m, (0, 0, 0), (0, 1, 0), [(r(y) - 0.02, y - 0.22), (r(y) + 0.1, y - 0.2), (r(y) + 0.13, y + 0.2), (r(y) + 0.02, y + 0.22)], "iron", 28)
        for k in range(8):
            a = (k + 0.5) / 8 * TAU
            m.bolt(wall(a, y, 0.1), (math.sin(a), 0, math.cos(a)), 0.12, "steel")
    rope = arc((0, H + 0.3, 0), RT - 0.02, 0, math.pi, 25, (1, 0, 0), Vector((0, 1, 0.12)).normalized())
    m.tube(rope, 0.12, "rope", 8)
    for s in (-1, 1):
        m.tube([(s * (RT - 0.5), H + 0.3, 0), (s * (RT + 0.42), H + 0.3, 0)], 0.12, "rope", 8)
        m.blob((s * (RT + 0.44), H + 0.3, 0), (0.22, 0.22, 0.22), "rope", 2, 0.1, 3)
    m.finish(view=(0.7, 0.75, 1.3))


def bucket_tin():
    m = Model("training", "bucket_tin", 1024, seed=102, bevel=0.03)
    ribs = []
    for y in (1.62, 1.92, 2.22):
        ribs += [(r(y - 0.12), y - 0.12), (r(y) + 0.09, y - 0.04), (r(y) + 0.09, y + 0.04), (r(y + 0.12), y + 0.12)]
    shell(m, "tin", [(RB - 0.12, 0.0), (RB + 0.1, 0.02), (RB + 0.12, 0.16), (r(0.26), 0.24), *ribs, (RT - 0.02, H - 0.16), (RT + 0.14, H - 0.13), (RT + 0.17, H - 0.02), (RT + 0.08, H + 0.05)])
    # Наклейка-рыбка: белый контур и синяя рыбка поверх.
    shape = [(-0.55, 0.0), (-0.38, 0.2), (-0.05, 0.3), (0.25, 0.24), (0.42, 0.1), (0.68, 0.3), (0.66, 0.0), (0.68, -0.3), (0.42, -0.1), (0.25, -0.24), (-0.05, -0.3), (-0.38, -0.2)]
    for k, mat, out in ((1.22, "white", 0.015), (1.0, "v_blue", 0.035)):
        rows = []
        for t in range(9):  # полосами сверху вниз, чтобы лечь на круглую стенку
            u = -0.55 + 1.23 * t / 8
            top = max([y0 + (y1 - y0) * (u - x0) / (x1 - x0) for (x0, y0), (x1, y1) in zip(shape[:7], shape[1:7]) if x0 <= u <= x1] or [0.02])
            rows.append([wall(0.5 + u * k * 0.62, 1.0 + v * max(top, 0.03) * k * 1.25, out) for v in (1, 0.33, -0.33, -1)])
        m.sheet(rows, mat)
    m.blob(wall(0.5 - 0.22, 1.09, 0.05), (0.06, 0.06, 0.06), "white", 2)
    pts = arc((0, H - 0.2, 0), RT + 0.2, 0.0, math.pi, 27, (1, 0, 0), Vector((0, 1, -0.2)).normalized())
    m.tube(pts, 0.05, "steel", 6)
    m.tube(pts[10:17], [0.13, 0.19, 0.17, 0.19, 0.17, 0.19, 0.13], "wood_red", 10)
    for s in (-1, 1):
        plate(m, [(s * (RT + 0.02), H - 0.62, 0.3 * s), (s * (RT + 0.02), H - 0.62, -0.3 * s), (s * (RT + 0.1), H - 0.1, -0.2 * s), (s * (RT + 0.1), H - 0.1, 0.2 * s)], (s, 0, 0), 0.07, "tin")
        ring(m, (s * (RT + 0.2), H - 0.2, 0), (0, 0, 1), 0.13, 0.05, "steel", 10)
        for z in (-0.17, 0.17):
            m.bolt((s * (RT + 0.1), H - 0.5, z), (s, 0, 0), 0.07, "steel")
    m.finish(view=(0.7, 0.75, 1.3))


def bucket_copper():
    m = Model("training", "bucket_copper", 1024, seed=103, bevel=0.03)
    bands = []
    for lo, hi in ((0.06, 0.62), (2.42, 2.96)):
        bands += [(r(lo), lo - 0.02), (r(lo) + 0.1, lo), (r(hi) + 0.1, hi), (r(hi), hi + 0.02)]
    shell(m, "copper", [(RB - 0.1, 0.0), *bands, (RT + 0.02, H - 0.14), (RT + 0.16, H - 0.1), (RT + 0.18, H), (RT + 0.08, H + 0.07)])
    for y in (0.34, 2.69):
        for k in range(16):
            a = (k + 0.5) / 16 * TAU
            m.bolt(wall(a, y, 0.09), (math.sin(a), 0, math.cos(a)), 0.11, "copper")
    a = -0.62  # кран
    d = Vector((math.sin(a), 0, math.cos(a)))
    at = wall(a, 0.98)
    spin(m, at - d * 0.05, d, [(0.3, 0), (0.3, 0.1), (0.16, 0.14), (0.15, 0.4), (0.21, 0.42), (0.21, 0.62), (0.14, 0.66), (0.13, 0.8)], "brass", 12)
    m.tube([at + d * 0.5, at + d * 0.78, at + d * 0.92 + Vector((0, -0.12, 0)), at + d * 0.94 + Vector((0, -0.4, 0))], [0.14, 0.14, 0.13, 0.15], "brass", 10)
    spin(m, at + d * 0.47 + Vector((0, 0.12, 0)), (0, 1, 0), [(0.13, 0), (0.09, 0.12), (0.07, 0.3), (0.12, 0.32), (0.12, 0.4)], "brass", 10)
    side = Vector((math.cos(a), 0, -math.sin(a)))
    m.tube([at + d * 0.47 + Vector((0, 0.48, 0)) + side * s for s in (-0.34, -0.2, 0.2, 0.34)], [0.1, 0.06, 0.06, 0.1], "brass", 8)
    hang = arc((0, 2.69, 0), RT + 0.34, 0.0, math.pi, 27, (1, 0, 0), Vector((0, -0.42, 1)).normalized())
    m.tube(hang, 0.1, "copper", 8)
    for s in (-1, 1):
        spin(m, (s * (RT - 0.02), 2.69, 0), (s, 0, 0), [(0.3, 0), (0.3, 0.1), (0.16, 0.16), (0.16, 0.44), (0.1, 0.48)], "brass", 12)
    m.finish(view=(-0.6, 0.75, 1.3))


def bucket_golden():
    m = Model("training", "bucket_golden", 1024, seed=104, bevel=0.04)
    shell(m, "gold", [(RB - 0.1, 0.0), (RB + 0.14, 0.03), (RB + 0.16, 0.4), (r(0.5), 0.46), (r(H - 0.55), H - 0.52), (RT + 0.14, H - 0.42), (RT + 0.24, H - 0.3), (RT + 0.24, H - 0.02), (RT + 0.12, H + 0.07)], 0.2)
    count = 7
    for k in range(count):  # волны-завитки по кругу
        a0 = k / count * TAU
        step = TAU / count
        path = [wall(a0 + step * t, 1.16 + 0.12 * math.sin(t * math.pi) + 0.5 * t ** 3, 0.03) for t in [i / 9 for i in range(9)]]
        for i in range(14):  # гребень закручивается
            q = i / 13
            ang, rad = 2.6 - q * 6.6, 0.3 * (1 - 0.78 * q)
            path.append(wall(a0 + step * 0.94 + math.cos(ang) * rad / 1.95, 1.62 + math.sin(ang) * rad, 0.04))
        m.tube(path, [0.06 + 0.045 * math.sin(math.pi * min(1, i / 18)) for i in range(len(path))], "gold_light", 7)
    for y in (0.78, 2.5):
        ring(m, (0, y, 0), (0, 1, 0), r(y) + 0.02, 0.06, "gold_light", 40)
    pts = arc((0, H - 0.1, 0), RT + 0.16, 0, math.pi, 25, (1, 0, 0), Vector((0, 1, -0.14)).normalized())
    m.tube(pts, 0.17, "gold", 9)
    m.tube(pts[9:16], [0.2, 0.27, 0.27, 0.27, 0.27, 0.27, 0.2], "gold", 12)
    top = pts[12]
    z = top.z + 0.27
    m.tube([(0, top.y + 0.14, z), (0, top.y - 0.14, z)], 0.035, "walnut", 5)  # якорёк
    m.tube([(-0.1, top.y + 0.07, z), (0.1, top.y + 0.07, z)], 0.03, "walnut", 5)
    m.tube([(-0.15, top.y - 0.03, z - 0.01), (-0.09, top.y - 0.13, z), (0, top.y - 0.16, z), (0.09, top.y - 0.13, z), (0.15, top.y - 0.03, z - 0.01)], 0.03, "walnut", 5)
    for s in (-1, 1):
        spin(m, (s * (RT + 0.02), H - 0.16, 0), (s, 0, 0), [(0.36, 0), (0.36, 0.22), (0.26, 0.3), (0.12, 0.36), (0.02, 0.38)], "gold", 14)
    for k in range(8):
        a = (k + 0.5) / 8 * TAU
        spin(m, wall(a, H - 0.16, 0.12), (math.sin(a), 0, math.cos(a)), [(0.12, 0), (0.12, 0.05), (0.06, 0.11), (0.005, 0.12)], "sea_gem", 6, False)
    m.finish(view=(0.7, 0.75, 1.3))


def bucket_diamond():
    m = Model("training", "bucket_diamond", 1024, seed=105, bevel=0.03)
    n = 12
    rows = [(0.0, -0.12, 0.0), (0.22, 0.12, 0.5), (0.62, 0.02, 0.0), (1.4, 0.05, 0.5), (2.15, 0.0, 0.0), (2.42, 0.22, 0.5), (2.86, 0.3, 0.0), (H, 0.14, 0.5)]
    verts = []
    for y, out, half in rows:
        verts += [wall((k + half) / n * TAU, y, out) for k in range(n)]
    faces = []
    for i in range(len(rows) - 1):
        shift = rows[i][2] > rows[i + 1][2]
        for k in range(n):
            q = (k + 1) % n
            a, b, c, d = i * n + k, i * n + q, (i + 1) * n + k, (i + 1) * n + q
            faces += [(a, b, d), (a, d, c)] if shift else [(a, b, c), (b, d, c)]
    faces.append(tuple(reversed(range(n))))
    m.add(verts, faces, "ice_gem", verts, 0, False)
    inner = [wall((k + 0.5) / n * TAU, H, 0.14) for k in range(n)] + [wall((k + 0.5) / n * TAU, H - 0.08, -0.26) for k in range(n)] + [wall((k + 0.5) / n * TAU, 0.3, -0.2) for k in range(n)]
    faces = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(2) for k in range(n)] + [tuple(2 * n + k for k in range(n))]
    m.add(inner, faces, "ice_gem", inner, 0, False)
    hang = arc((0, 2.62, 0), RT + 0.42, 0, math.pi, 27, (1, 0, 0), Vector((0, -0.62, 1)).normalized())
    m.tube(hang, 0.11, "tin", 8)
    m.tube(hang[9:18], [0.13, 0.17, 0.17, 0.17, 0.17, 0.17, 0.17, 0.17, 0.13], "tin", 10)
    for i, mat in ((11, "sea_gem"), (13, "violet_gem"), (15, "sea_gem")):
        d = (hang[i] - Vector((0, 2.62, 0))).normalized()
        spin(m, hang[i] + d * 0.12, d, [(0.15, 0), (0.15, 0.05), (0.08, 0.13), (0.01, 0.15)], mat, 6, False)
    for s in (-1, 1):
        spin(m, (s * (RT + 0.1), 2.62, 0), (s, 0, 0), [(0.32, 0), (0.32, 0.14), (0.2, 0.22), (0.18, 0.5), (0.1, 0.54)], "tin", 12)
    m.finish(view=(0.7, 0.75, 1.3), angle=8)  # грани острые: иначе алмаз выглядит пластиком


if __name__ == "__main__":
    main({f.__name__: f for f in (bucket_wooden, bucket_tin, bucket_copper, bucket_golden, bucket_diamond)})
