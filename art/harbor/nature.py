"""Природа гавани: пальмы, деревья, кусты, трава, камни, лианы, водопад, дорожки, каменные
кольца и облака. Категория nature, имена nature_*. Запуск: python art/harbor/nature.py [имя …]

Низ каждого растения — y = 0 (корни уходят чуть ниже), у лиан и водопада y = 0 — верхняя кромка.
Модели с _far — дешёвые копии для вершин скал: там до зрителя больше сотни студов.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit
from harborkit import MATERIALS, TO_BLENDER, BVHTree, Matrix, Model, Vector, bmesh, bpy, flat, rgb, stone, wood

TAU = math.tau
UP = Vector((0, 1, 0))


# --- Материалы -------------------------------------------------------------------------


def foliage(n, dark, mid, light, vein=(196, 222, 110)):
    """Лист: lp = (вдоль, поперёк, свет). Свет 0 — в глубине кроны, 1 — на макушке."""
    along, across, sun = n.axis(n.lp, 0), n.math("ABSOLUTE", n.axis(n.lp, 1)), n.axis(n.lp, 2)
    t = n.math("ADD", sun, n.math("MULTIPLY", n.tint, 0.17))
    t = n.math("ADD", t, n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.pos, 0.55, 3), 0.5), 0.8))
    c = n.mix(n.step(0.0, 0.55, t), rgb(*dark), rgb(*mid))
    c = n.mix(n.step(0.5, 1.1, t), c, rgb(*light))
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 0.0, across), 0.4), c, rgb(*vein))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 1.0, along), 0.3), c, rgb(*light))
    return c, 0.62, 0.0, n.math("MULTIPLY", across, 0.5), 0.02


def canopy(n, dark, mid):
    """Глубина кроны под листьями: тёмная, с пятнами листвы."""
    v = n.voronoi(n.pos, 1.9)
    c = n.mix(n.step(0.15, 0.6, v), rgb(*mid), rgb(*dark))
    return c, 0.8, 0.0, n.step(0.6, 0.1, v), 0.25


def ringed_bark(n):
    """Ствол пальмы: lp.x — путь вдоль ствола, кольца приходят из самой сетки."""
    f = n.noise(n.scale(n.pos, (6, 6, 1.4)), 2, 5)
    big = n.noise(n.pos, 0.6, 4)
    c = n.mix(n.step(0.25, 0.75, f), rgb(120, 84, 54), rgb(206, 164, 112))
    c = n.mix(n.math("MULTIPLY", n.step(0.45, 0.7, big), 0.45), c, rgb(150, 128, 104))
    low = n.step(1.8, 0.0, n.height())
    c = n.mix(n.math("MULTIPLY", low, 0.35), c, rgb(98, 104, 58))
    return c, 0.86, 0.0, f, 0.09


def tree_bark(n):
    f = n.noise(n.scale(n.pos, (4, 4, 0.8)), 1.8, 6, 0.65)
    c = n.mix(n.step(0.3, 0.7, f), rgb(74, 46, 32), rgb(154, 106, 70))
    moss = n.math("MULTIPLY", n.step(2.6, 0.2, n.height()), n.step(0.45, 0.62, n.noise(n.pos, 1.1, 4)))
    c = n.mix(n.math("MULTIPLY", moss, 0.75), c, rgb(104, 142, 58))
    return c, 0.88, 0.0, f, 0.16


def mossy(n, light, dark, amount, warm=(222, 196, 150)):
    """Валун: светлые сколы, тёплые пятна, тёмный низ, мох на том, что смотрит вверх."""
    c, rough, metal, h, depth = stone(n, rgb(*light), rgb(*dark), 0.0, 0.8)
    c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.7, n.noise(n.pos, 0.45, 3)), 0.45), c, rgb(*warm))
    up = n.step(0.35, 0.85, n.axis(n.normal, 2))
    patch = n.step(0.4, 0.52, n.noise(n.pos, 0.9, 5))
    g = n.math("MULTIPLY", n.math("MULTIPLY", up, patch), amount)
    green = n.mix(n.noise(n.pos, 4, 3), rgb(70, 118, 42), rgb(156, 190, 72))
    c = n.mix(g, c, green)
    return c, rough, metal, n.math("ADD", h, n.math("MULTIPLY", g, 0.8)), depth


def water_curtain(n):
    """Водопад: белые струи по бирюзовой воде, книзу всё белее."""
    s = n.noise(n.scale(n.pos, (1.5, 1.5, 0.07)), 1.6, 5, 0.6)
    fine = n.noise(n.scale(n.pos, (5, 5, 0.16)), 1.4, 3)
    fall = n.step(-10, -52, n.height())
    t = n.math("ADD", n.math("ADD", s, n.math("MULTIPLY", fine, 0.35)), n.math("MULTIPLY", fall, 0.3))
    c = n.mix(n.step(0.42, 0.68, t), rgb(74, 178, 214), rgb(196, 238, 248))
    c = n.mix(n.step(0.66, 0.9, t), c, rgb(255, 255, 255))
    return c, 0.25, 0.0, n.math("ADD", s, fine), 0.18


def cloud(n):
    """Облако: белая макушка, голубоватый низ с тёплой каймой."""
    up = n.axis(n.normal, 2)
    y = n.math("ADD", n.math("MULTIPLY", up, 0.45), n.math("MULTIPLY", n.height(), 0.16))
    c = n.mix(n.step(-0.55, 0.35, y), rgb(178, 200, 230), rgb(236, 240, 250))
    c = n.mix(n.step(0.1, 0.8, y), c, rgb(255, 255, 255))
    return c, 1.0, 0.0, 0.0, 0.0


GREEN = ((40, 116, 48), (88, 176, 58), (180, 224, 88))
MATERIALS.update({
    "n_palm": lambda n: foliage(n, (30, 104, 46), (74, 168, 56), (176, 222, 84)),
    "n_dry": lambda n: foliage(n, (112, 74, 40), (176, 128, 66), (222, 184, 108), (236, 208, 140)),
    "n_leaf": lambda n: foliage(n, *GREEN),
    "n_lime": lambda n: foliage(n, (44, 116, 40), (112, 182, 54), (204, 230, 96)),
    "n_big": lambda n: foliage(n, (20, 92, 60), (44, 150, 82), (128, 212, 104), (190, 236, 140)),
    "n_needle": lambda n: foliage(n, (18, 72, 56), (38, 118, 74), (112, 178, 92), (96, 168, 96)),
    "n_grass": lambda n: foliage(n, (48, 104, 36), (104, 164, 52), (188, 216, 92)),
    "n_core": lambda n: canopy(n, (36, 108, 44), (84, 164, 56)),
    "n_core_lime": lambda n: canopy(n, (56, 126, 40), (118, 180, 54)),
    "n_core_needle": lambda n: canopy(n, (20, 74, 56), (38, 116, 72)),
    "n_trunk": ringed_bark,
    "n_bark": tree_bark,
    "n_nut": lambda n: flat(n, rgb(126, 84, 48), 0.6, 0.0, 0.35),
    "n_nut_green": lambda n: flat(n, rgb(150, 178, 64), 0.45, 0.0, 0.2),
    "n_rock": lambda n: mossy(n, (214, 204, 184), (128, 122, 118), 0.95),
    "n_rock_bare": lambda n: mossy(n, (226, 214, 192), (142, 134, 126), 0.0),
    "n_pave": lambda n: mossy(n, (214, 200, 172), (142, 130, 114), 0.0, (232, 206, 160)),
    "n_pave_grey": lambda n: mossy(n, (168, 172, 178), (98, 104, 116), 0.0, (196, 188, 170)),
    "n_pave_moss": lambda n: mossy(n, (188, 180, 160), (118, 112, 102), 0.55),
    "n_drift": lambda n: wood(n, rgb(214, 200, 178), rgb(138, 120, 102), 0.45),
    "n_water": water_curtain,
    "n_foam": lambda n: flat(n, rgb(246, 252, 255), 0.6, 0.0, 0.06),
    "n_cloud": cloud,
    "n_teal": lambda n: flat(n, rgb(92, 232, 246), 0.2, 0.0, 0.0),
    "p_pink": lambda n: foliage(n, (214, 40, 116), (255, 98, 164), (255, 176, 208), (255, 226, 120)),
    "p_yellow": lambda n: foliage(n, (240, 150, 20), (255, 206, 48), (255, 240, 130), (255, 170, 40)),
    "p_blue": lambda n: foliage(n, (72, 84, 220), (120, 146, 255), (196, 214, 255), (240, 244, 255)),
    "p_white": lambda n: foliage(n, (226, 214, 228), (250, 246, 250), (255, 255, 255), (255, 220, 120)),
    "p_red": lambda n: foliage(n, (176, 20, 40), (240, 58, 56), (255, 130, 90), (255, 214, 90)),
})
LEAVES = {"n_palm", "n_dry", "n_leaf", "n_lime", "n_big", "n_needle", "n_grass"} | {k for k in MATERIALS if k.startswith("p_")}

_studio = harborkit.studio


def studio(samples):
    """Цвета рендера ближе к Roblox: AgX заметно выбеливает зелень."""
    _studio(samples)
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = -0.35


harborkit.studio = studio


# --- Набор ------------------------------------------------------------------------------


class Plant(Model):
    """Model с листьями: лист — два треугольника с изломом, свет на листве мягкий, как на шаре."""

    def __init__(self, name, tex=1024, seed=1, bevel=0.03, category="nature"):
        super().__init__(category, name, tex, seed, bevel)
        self.puff = self.bm.verts.layers.float_vector.new("puff")

    def leaf(self, base, tip, width, normal, mat, sun=0.5, tint=None, at=0.42, sag=0.0, puff=None):
        """Ромбический лист от base к tip; at — где он шире всего, sag — на сколько прогнута середина."""
        b, t = Vector(base), Vector(tip)
        d = t - b
        side = d.cross(Vector(normal))
        if side.length < 1e-4:
            side = d.cross(Vector((0.3, 0.9, 0.2)))
        side.normalize()
        up = side.cross(d).normalized()
        mid = b + d * at + up * sag
        made = self.add([b, mid - side * width / 2, t, mid + side * width / 2], [(0, 1, 3), (1, 2, 3)], mat,
                        [(0, 0, sun), (at, -1, sun), (1, 0, sun), (at, 1, sun)], tint)
        self.two_sided.add(mat)
        if puff is not None:
            for v in made:
                v[self.puff] = TO_BLENDER @ Vector(puff).normalized()

    def blade(self, pts, widths, normal, mat, suns, tint=None, puff=None):
        """Длинный лист из отрезков: последняя точка — остриё."""
        pts = [Vector(p) for p in pts]
        verts, local, faces = [], [], []
        for i, (p, w) in enumerate(zip(pts, widths)):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = d.cross(Vector(normal)).normalized()
            for s in (-1, 1):
                verts.append(p + side * s * w / 2)
                local.append((i / len(pts), s, suns[i]))
        verts.append(pts[-1])
        local.append((1, 0, suns[-1]))
        n = len(pts) - 1
        for i in range(n - 1):
            a = i * 2
            faces.append((a, a + 1, a + 3, a + 2))
        # Последний отрезок сходится в остриё.
        verts = verts[: n * 2] + verts[-1:]
        local = local[: n * 2] + local[-1:]
        faces.append((n * 2 - 2, n * 2 - 1, n * 2))
        made = self.add(verts, faces, mat, local, tint)
        self.two_sided.add(mat)
        if puff is not None:
            for v in made:
                v[self.puff] = TO_BLENDER @ Vector(puff).normalized()

    def scatter(self, count, size, mat, center, radius, low=-0.4, droop=0.5, tree=None, lift=0.3):
        """Листья по всей кроне: луч снаружи к середине, лист ложится черепицей."""
        r = self.rng
        tree = tree or BVHTree.FromBMesh(self.bm)
        back = TO_BLENDER.transposed()
        c, rad = Vector(center), Vector(radius)
        for i in range(count):
            y = 1 - (i + 0.5) / count * (1 - low)  # ровная спираль по шару
            a = i * 2.39996 + r.uniform(-0.2, 0.2)
            q = math.sqrt(max(0, 1 - y * y))
            d = Vector((q * math.cos(a), y, q * math.sin(a)))
            out = c + Vector([d[k] * rad[k] * 3 for k in range(3)])
            aim = (c - out).normalized()
            hit = tree.ray_cast(TO_BLENDER @ out, TO_BLENDER @ aim)
            if hit[0] is None:
                continue
            at, nrm = back @ hit[0], back @ hit[1]
            if nrm.dot(aim) > 0:
                nrm = -nrm
            along = Vector((r.uniform(-0.8, 0.8) + d.x, r.uniform(-0.7, 0.4) - droop, r.uniform(-0.8, 0.8) + d.z))
            along = (along - nrm * along.dot(nrm)).normalized()
            s = size * r.uniform(0.75, 1.3)
            tip = at + along * s + nrm * s * lift * r.uniform(0.6, 1.3)
            sun = 0.5 + 0.5 * (at.y - c.y) / max(0.1, rad.y)
            self.leaf(at - nrm * s * 0.1 - along * s * 0.25, tip, s * 0.8, nrm, mat, sun, at=0.5, sag=s * 0.12, puff=nrm + d * 0.8 + UP * 0.35)

    def rock(self, center, size, mat, points=14, bevel=0.12, turn=None, flat_top=0.0, seg=1):
        """Рублёный камень: выпуклая оболочка случайных точек со снятыми фасками."""
        r = self.rng
        tmp = bmesh.new()
        for _ in range(points):
            v = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
            if flat_top and v.y > flat_top:
                v.y = flat_top + r.uniform(-0.03, 0.03)
            tmp.verts.new(v)
        bmesh.ops.convex_hull(tmp, input=tmp.verts[:])
        bmesh.ops.delete(tmp, geom=[v for v in tmp.verts if not v.link_faces], context="VERTS")
        bmesh.ops.dissolve_limit(tmp, angle_limit=0.25, verts=tmp.verts[:], edges=tmp.edges[:])
        s = Vector(size)
        for v in tmp.verts:
            v.co = Vector([v.co[i] * s[i] for i in range(3)])
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel * min(s), segments=seg, affect="EDGES", clamp_overlap=True)
        bmesh.ops.triangulate(tmp, faces=tmp.faces[:])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        rot = (turn or Matrix.Rotation(r.uniform(0, TAU), 3, "Y")).to_3x3()
        c = Vector(center)
        verts = [c + rot @ v.co for v in tmp.verts]
        tmp.verts.index_update()
        faces = [tuple(v.index for v in f.verts) for f in tmp.faces]
        tmp.free()
        self.add(verts, faces, mat, verts, None)

    def grass(self, at, count, height, spread, mat="n_grass", wide=0.22):
        """Пучок травинок: наружные ниже и ложатся в стороны."""
        r = self.rng
        at = Vector(at)
        for i in range(count):
            a = i * 2.4 + r.uniform(-0.4, 0.4)
            far = math.sqrt((i + 0.4) / count)
            out = Vector((math.cos(a), 0, math.sin(a)))
            h = height * (1.15 - 0.5 * far) * r.uniform(0.8, 1.2)
            root = at + out * spread * 0.35 * far
            tip = root + out * spread * far * 0.95 + UP * h
            mid = root.lerp(tip, 0.55) + UP * h * 0.16
            self.blade([root - UP * 0.15, mid, tip], [wide * 0.8, wide, 0], out.cross(UP) + out * 0.4, mat, [0.05, 0.55, 1.0], puff=UP + out * 0.4)

    def flower(self, at, normal, size, mat, petals=5, heart="p_yellow"):
        at, nrm = Vector(at), Vector(normal).normalized()
        ref = nrm.cross(Vector((0.31, 0.2, 0.93))).normalized()
        off = self.rng.uniform(0, 1)
        for k in range(petals):
            d = Matrix.Rotation(k / petals * TAU + off, 3, nrm) @ ref
            self.leaf(at, at + d * size + nrm * size * 0.3, size * 0.85, nrm, mat, 0.75, tint=0.0, at=0.62, puff=nrm + UP * 0.5)
        # Серединка — маленькая пирамидка.
        ring = [at + (Matrix.Rotation(k / 4 * TAU, 3, nrm) @ ref) * size * 0.24 + nrm * size * 0.1 for k in range(4)]
        self.add(ring + [at + nrm * size * 0.34], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], heart, [(0, 1, 0.8)] * 5, 0)

    def _export(self, obj, view):
        me = obj.data
        import numpy as np

        n = len(me.loops)
        normals = np.empty(n * 3, dtype=np.float32)
        me.corner_normals.foreach_get("vector", normals)
        normals = normals.reshape(-1, 3)
        index = np.empty(n, dtype=np.int32)
        me.loops.foreach_get("vertex_index", index)
        puff = np.empty(len(me.vertices) * 3, dtype=np.float32)
        me.attributes["puff"].data.foreach_get("vector", puff)
        puff = puff.reshape(-1, 3)[index]
        soft = np.linalg.norm(puff, axis=1) > 0.1
        if soft.any():
            mixed = normals.copy()
            # Изнанка листа светится почти как лицо, иначе крона рябит чёрным.
            mixed[soft] = normals[soft] * 0.25 + puff[soft] * 0.9
            mixed /= np.maximum(1e-6, np.linalg.norm(mixed, axis=1, keepdims=True))
            me.normals_split_custom_set(mixed.tolist())
        me.attributes.remove(me.attributes["puff"])
        super()._export(obj, view)


def bend(start, heading, lift, length, fall, steps):
    """Дуга листа: heading — сторона, lift — начальный наклон вверх, fall — на сколько он опустится."""
    p, out = Vector(start), Vector(heading).normalized()
    pts = [p.copy()]
    for i in range(steps):
        e = lift - fall * ((i + 0.5) / steps) ** 1.25
        p = p + (out * math.cos(e) + UP * math.sin(e)) * length / steps
        pts.append(p.copy())
    return pts


def along(pts, t):
    f = min(max(t, 0), 0.9999) * (len(pts) - 1)
    i = int(f)
    return pts[i].lerp(pts[i + 1], f - i), (pts[i + 1] - pts[i]).normalized()


def frond(m, top, a, lift, length, fall, pairs, mat, sun, wide=0.5, reach=2.2, steps=6, droop=0.45):
    """Перистый лист пальмы: стержень и отдельные перья в две стороны."""
    r = m.rng
    out = Vector((math.cos(a), 0, math.sin(a)))
    pts = bend(top, out, lift, length, fall, steps)
    m.tube(pts, [0.13 - 0.1 * i / steps for i in range(steps + 1)], mat, 3, caps=False, tint=0.3, tip=(sun, sun))
    tint = r.uniform(-1, 1)
    for i in range(pairs):
        t = 0.1 + 0.9 * (i + 0.5) / pairs
        p, d = along(pts, t)
        side = d.cross(UP).normalized()
        up = side.cross(d).normalized()
        size = reach * (math.sin(min(1, 0.16 + t * 0.84) * math.pi) ** 0.5 * 0.9 + 0.22)
        for s in (-1, 1):
            k = 0.55 + 0.75 * t  # к кончику перья прижаты вперёд
            way = (side * s + d * k).normalized()
            tip = p + way * size - UP * size * droop * r.uniform(0.7, 1.25) + up * size * 0.16
            m.leaf(p, tip, wide, up, mat, sun + 0.25 * t, tint=tint + r.uniform(-0.3, 0.3), at=0.4, sag=size * 0.1, puff=up + out * 0.25 + UP * 0.5)
    m.leaf(pts[-1], pts[-1] + (pts[-1] - pts[-2]).normalized() * reach * 0.6, wide, UP, mat, sun + 0.25, tint=tint, puff=UP)


def palm_trunk(m, path, base, tip, seg=10, ridge=0.1):
    """Ствол из колец: на каждом стыке прежних листьев — уступ."""
    pts, radii = [], []
    n = len(path) - 1
    for i, p in enumerate(path):
        t = i / n
        rad = base + (tip - base) * t ** 0.7 + base * 0.55 * math.exp(-t * 16)
        if 0 < i < n:
            d = (Vector(path[i + 1]) - Vector(path[i - 1])).normalized()
            pts += [Vector(p) - d * 0.05, Vector(p) + d * 0.05]
            radii += [rad * (1 + ridge), rad * (1 - ridge * 0.6)]
        else:
            pts.append(Vector(p))
            radii.append(rad)
    m.tube(pts, radii, "n_trunk", seg, jitter=0.025, tint=0.0)


def palm_crown(m, top, fronds, length, pairs, reach, dry=4, nuts=5, wide=0.5):
    r = m.rng
    top = Vector(top)
    m.blob(top + UP * 0.05, (0.72, 0.8, 0.72), "n_trunk", 2, 0.25)
    for k in range(7):  # волокна у основания листьев
        a = k / 7 * TAU
        o = Vector((math.cos(a), 0, math.sin(a)))
        m.leaf(top + o * 0.35 - UP * 0.9, top + o * 0.95 + UP * 0.75, 0.75, o, "n_dry", 0.4)
    for k in range(fronds):
        layer = k % 3
        a = k * 2.39996 + r.uniform(-0.12, 0.12)
        lift = (1.12, 0.72, 0.28)[layer] + r.uniform(-0.08, 0.08)
        fall = (1.85, 1.75, 1.5)[layer] + r.uniform(-0.1, 0.15)
        size = length * (0.84, 1.0, 0.96)[layer] * r.uniform(0.94, 1.06)
        frond(m, top + UP * (0.45, 0.25, 0.05)[layer], a, lift, size, fall, pairs, "n_palm", (0.72, 0.45, 0.18)[layer], wide, reach)
    for k in range(dry):
        a = k / max(1, dry) * TAU + 0.5 + r.uniform(-0.3, 0.3)
        frond(m, top - UP * 0.25, a, -0.35, length * 0.62, 1.05, max(5, pairs // 2), "n_dry", 0.35, wide, reach * 0.62, 4, 0.7)
    for k in range(nuts):
        a = k / nuts * TAU + r.uniform(-0.2, 0.2)
        at = top + Vector((math.cos(a) * 0.78, -0.55 - 0.25 * (k % 2), math.sin(a) * 0.78))
        m.blob(at, (0.46, 0.54, 0.46), "n_nut" if k % 3 else "n_nut_green", 2, 0.04)


# --- Пальмы и деревья --------------------------------------------------------------------


def nature_palm_fan():
    """Низкая веерная пальма: круглые листья-веера на черешках, мохнатый ствол. Высота около 11."""
    m = Plant("nature_palm_fan", 1024, seed=52)
    r = m.rng
    path = [(0.5 * math.sin(t * 2.2), 7.2 * t - 0.3, 0.35 * math.sin(t * 3)) for t in [i / 13 for i in range(14)]]
    palm_trunk(m, path, 0.92, 0.72, 10, 0.13)
    top = Vector(path[-1])
    for k in range(18):  # старые черешки торчат из ствола
        a, y = k * 2.4, 4.2 + 2.9 * k / 18
        p, _ = along([Vector(q) for q in path], (y + 0.3) / 7.2)
        o = Vector((math.cos(a), 0, math.sin(a)))
        m.leaf(p + o * 0.5, p + o * 1.35 + UP * 0.75, 0.5, o + UP, "n_dry", 0.3)
    for k in range(17):
        a = k * 2.39996
        layer = k / 16
        lift = 1.35 - 1.45 * layer
        o = Vector((math.cos(a), 0, math.sin(a)))
        stalk = bend(top + UP * 0.2, o, lift, 2.5 + 1.0 * layer, 0.35, 3)
        m.tube(stalk, [0.1, 0.09, 0.08, 0.07], "n_palm", 3, caps=False, tip=(0.4, 0.4))
        hub, d = stalk[-1], (stalk[-1] - stalk[-2]).normalized()
        side = d.cross(UP).normalized()
        up = side.cross(d).normalized()
        tint, blades = r.uniform(-0.7, 0.7), 13
        for b in range(blades):
            w = (b / (blades - 1) * 2 - 1) * 1.95
            way = d * math.cos(w) + side * math.sin(w)
            size = (2.95 - 0.55 * abs(w)) * r.uniform(0.94, 1.06)
            tip = hub + way * size - UP * size * (0.2 + 0.12 * abs(w)) + up * 0.15
            m.leaf(hub, tip, 0.78, up, "n_palm", 0.95 - 0.75 * layer, tint=tint + (0.25 if b % 2 else -0.15), at=0.62, sag=0.22, puff=up * 0.5 + UP)
    m.finish(view=(0.7, 0.25, -1.3))


def nature_palm_lean():
    """Пальма, склонённая к воде: ствол дугой в +X на 9 студов. Высота около 13."""
    m = Plant("nature_palm_lean", 1024, seed=53)
    path = []
    for i in range(21):
        t = i / 20
        path.append((8.6 * t ** 1.25 - 0.9 * math.sin(t * math.pi), 10.6 * (1 - (1 - t) ** 1.7) - 0.3, 0.35 * math.sin(t * 4)))
    palm_trunk(m, path, 0.92, 0.42)
    palm_crown(m, path[-1], 15, 7.2, 16, 2.1, 3, 4)
    m.finish(view=(0.3, 0.2, -1.3))


def nature_palm_far():
    """Дешёвая пальма для вершин скал."""
    m = Plant("nature_palm_far", 512, seed=54)
    path = [(2.6 * t ** 1.8, 14 * t - 0.4, 0) for t in [i / 5 for i in range(6)]]
    m.tube(path, [1.15, 0.75, 0.66, 0.58, 0.52, 0.46], "n_trunk", 5, caps=False)
    top = Vector(path[-1])
    for k in range(11):
        frond(m, top, k * 2.39996, (1.05, 0.6, 0.15)[k % 3], 7.8, 1.75, 6, "n_palm", (0.8, 0.5, 0.25)[k % 3], 1.25, 2.3, 3)
    m.finish(view=(0.6, 0.15, -1.3))


def pine_tier(m, y, radius, height, points, mat, sun, turn, under=True):
    """Ярус ели: рваная юбка, концы ветвей опущены."""
    r = m.rng
    verts, local, faces = [Vector((0, y + height, 0))], [(0, 0.5, sun + 0.2)], []
    for ring, (f, h) in enumerate(((0.5, 0.42), (1.0, -0.12))):
        for k in range(points):
            a = (k + turn) / points * TAU
            long = 1.0 if k % 2 == 0 else (0.9 if ring == 0 else 0.7)
            q = radius * f * long * r.uniform(0.94, 1.06)
            drop = h * height - (0.16 * radius if ring and k % 2 == 0 else 0)
            verts.append(Vector((math.cos(a) * q, y + drop + r.uniform(-0.06, 0.06), math.sin(a) * q)))
            local.append((f, 0.6, sun + (0.3 if ring else 0.05)))
    verts.append(Vector((0, y + height * 0.12, 0)))
    local.append((0, 0.6, -0.4))
    last = len(verts) - 1
    for k in range(points):
        q = (k + 1) % points
        a, b = 1 + k, 1 + q
        c, d = 1 + points + k, 1 + points + q
        faces += [(0, b, a), (a, b, d, c)]
        if under:
            faces.append((c, d, last))
    m.add(verts, faces, mat, local, 0.0)


def pine(m, tall, tiers, wide, points, sprigs):
    r = m.rng
    m.tube([(0, -0.6, 0), (0, 0.5, 0), (0.05, 3, 0), (0, tall * 0.55, 0)], [1.05, 0.62, 0.5, 0.25], "n_bark", 8 if sprigs else 5, caps=False)
    if sprigs:
        for k in range(5):
            a = k / 5 * TAU + 0.3
            m.tube([(math.cos(a) * 0.35, 0.7, math.sin(a) * 0.35), (math.cos(a) * 1.4, -0.35, math.sin(a) * 1.4)], [0.34, 0.12], "n_bark", 5, caps=False)
    for i in range(tiers):
        t = i / (tiers - 1)
        y = 2.4 + (tall - 4.6) * t ** 0.92
        rad = wide * (1 - t) ** 0.85 + 0.75
        high = (tall - 2.4) / tiers * 1.55
        pine_tier(m, y, rad, high, points, "n_needle", 0.1 + 0.55 * t, i * 0.61)
        for k in range(int(sprigs * (0.35 + 0.65 * rad / wide))):  # лапы: торчат по краю и по верху яруса
            a = k * 2.39996 + i
            f = 0.45 + 0.55 * ((k * 0.618) % 1)
            o = Vector((math.cos(a), 0, math.sin(a)))
            base = o * rad * f * 0.8 + UP * (y + high * (0.86 - 0.9 * f) + 0.05)
            size = r.uniform(0.75, 1.15) * (0.6 + 0.4 * rad / wide)
            m.leaf(base, base + o * size + UP * size * r.uniform(-0.5, 0.05), size * 0.62, UP, "n_sprig", 0.25 + 0.55 * t + 0.25 * f, puff=o + UP * 0.8)
    top = Vector((0, tall - 0.4, 0))
    for k in range(5):
        a = k / 5 * TAU
        m.leaf(top - UP * 0.8, top + Vector((math.cos(a) * 0.4, 0.9, math.sin(a) * 0.4)), 0.4, (math.cos(a), 0.2, math.sin(a)), "n_sprig", 1.0)


MATERIALS["n_sprig"] = MATERIALS["n_needle"]


def nature_pine():
    """Ель на скалах: восемь рваных ярусов с лапами, корни. Высота около 19."""
    m = Plant("nature_pine", 1024, seed=55)
    pine(m, 19, 8, 5.4, 18, 72)
    m.finish(view=(0.6, 0.15, -1.3))


def nature_pine_far():
    m = Plant("nature_pine_far", 256, seed=56)
    pine(m, 18, 5, 5.4, 10, 0)
    m.finish(view=(0.6, 0.15, -1.3))


def nature_tree():
    """Раскидистое лиственное дерево: корни, три ветви, пышная крона из подушек. Высота около 15."""
    m = Plant("nature_tree", 1024, seed=57)
    r = m.rng
    m.tube([(0.1, -0.5, 0), (0.05, 0.6, 0), (0.3, 3.2, 0.1), (0.1, 6, 0.1), (0.2, 9, 0)], [1.5, 0.92, 0.66, 0.6, 0.3], "n_bark", 10, caps=False, jitter=0.05)
    for k in range(6):
        a = k / 6 * TAU + r.uniform(-0.2, 0.2)
        c, s = math.cos(a), math.sin(a)
        m.tube([(c * 0.5, 1.3, s * 0.5), (c * 1.2, 0.35, s * 1.2), (c * 2.3, -0.4, s * 2.3)], [0.42, 0.32, 0.1], "n_bark", 6, caps=False)
    puffs = [((0, 11, 0), (3.6, 3.0, 3.6))]
    for k, (y, q, s) in enumerate(((8.2, 3.6, 2.5), (8.8, 3.9, 2.7), (7.9, 3.5, 2.4), (8.6, 3.8, 2.6), (8.3, 3.5, 2.4), (11.6, 2.3, 2.3), (12.0, 2.2, 2.1), (12.8, 0.7, 2.0))):
        a = k * 1.2566 + (0.5 if k > 4 else 0)
        at = Vector((math.cos(a) * q, y, math.sin(a) * q))
        puffs.append((at, (s, s * 0.82, s)))
        if k < 5 and k % 2 == 0:
            m.tube([(0.2, 4.6, 0.1), at * 0.45 + UP * 3.4, at], [0.4, 0.3, 0.14], "n_bark", 6, caps=False)
    m.fuse("n_core", puffs, [], 0.34, 4, 1300)
    tree = BVHTree.FromBMesh(m.bm)
    m.scatter(720, 1.35, "n_leaf", (0, 9.6, 0), (6, 4.8, 6), -0.75, 0.5, tree)
    m.finish(view=(0.6, 0.1, -1.3))


def nature_tree_far():
    m = Plant("nature_tree_far", 512, seed=58)
    m.tube([(0, -0.6, 0), (0.1, 2, 0), (0, 7, 0)], [1.3, 0.7, 0.5], "n_bark", 5, caps=False)
    puffs = [((0, 10.4, 0), (3.8, 3.4, 3.8))]
    for k in range(5):
        a = k * 1.2566
        puffs.append(((math.cos(a) * 3.3, 7.8 + (k % 2) * 0.9, math.sin(a) * 3.3), (2.5, 2.1, 2.5)))
    m.fuse("n_core", puffs, [], 0.45, 4, 260)
    m.scatter(150, 2.4, "n_leaf", (0, 9, 0), (6, 4.8, 6), -0.5, 0.5)
    m.finish(view=(0.6, 0.1, -1.3))


# --- Кусты и трава ------------------------------------------------------------------------


def bush(m, core, leaves, count, size, tris):
    m.fuse(core, [((0, 1.2, 0), (1.75, 1.45, 1.7)), ((1.35, 0.85, 0.3), (1.2, 1.0, 1.15)), ((-1.3, 0.8, 0.45), (1.25, 1.0, 1.2)),
                  ((0.3, 0.75, -1.25), (1.3, 0.95, 1.1)), ((-0.35, 0.8, 1.3), (1.2, 0.95, 1.05))], [], 0.2, 4, tris,
           drop=lambda c: c.y < -0.15)
    m.scatter(count, size, leaves, (0, 0.9, 0), (2.3, 1.7, 2.3), -0.25, 0.3)


def nature_bush():
    """Круглый куст 5×3."""
    m = Plant("nature_bush", 512, seed=60)
    bush(m, "n_core", "n_leaf", 270, 0.95, 380)
    m.finish(view=(0.6, 0.45, -1.2))


def nature_bush_flower():
    """Куст с крупными розовыми цветами."""
    m = Plant("nature_bush_flower", 512, seed=61)
    bush(m, "n_core_lime", "n_lime", 170, 1.0, 300)
    tree, back = BVHTree.FromBMesh(m.bm), TO_BLENDER.transposed()
    for k in range(17):
        y = 0.95 - 0.95 * (k + 0.5) / 17
        a, q = k * 2.39996, math.sqrt(1 - y * y)
        d = Vector((q * math.cos(a), y, q * math.sin(a)))
        hit = tree.ray_cast(TO_BLENDER @ (Vector((0, 0.9, 0)) + d * 8), TO_BLENDER @ -d)
        if hit[0]:
            m.flower(back @ hit[0] + d * 0.12, d + UP * 0.3, 0.44, "p_pink" if k % 4 else "p_white")
    m.finish(view=(0.6, 0.45, -1.2))


def nature_bush_far():
    m = Plant("nature_bush_far", 256, seed=62)
    m.fuse("n_core", [((0, 1.2, 0), (2.1, 1.7, 2.0)), ((1.5, 0.8, 0.3), (1.3, 1.1, 1.2)), ((-1.4, 0.8, -0.4), (1.3, 1.1, 1.3))], [], 0.3, 3, 90,
           drop=lambda c: c.y < -0.1)
    m.scatter(64, 1.35, "n_leaf", (0, 0.9, 0), (2.3, 1.7, 2.3), -0.15, 0.25)
    m.finish(view=(0.6, 0.45, -1.2))


def nature_bigleaf():
    """Тропический куст: крупные рассечённые листья на черешках. Высота около 4.5."""
    m = Plant("nature_bigleaf", 512, seed=63)
    r = m.rng
    for k in range(11):
        a = k * 2.39996
        t = k / 10
        lift, long = 1.35 - 0.75 * t, 2.2 + 0.5 * r.random()
        o = Vector((math.cos(a), 0, math.sin(a)))
        stalk = bend(o * 0.15 - UP * 0.2, o, lift, long, 0.35, 3)
        m.tube(stalk, [0.13, 0.1, 0.08, 0.06], "n_big", 4, caps=False, tip=(0.0, 0.4))
        way = (stalk[-1] - stalk[-2]).normalized()
        e = math.asin(max(-1, min(1, way.y))) - 0.35
        spine = bend(stalk[-1], o, e, 3.0 * r.uniform(0.9, 1.1), 1.25, 5)
        side = o.cross(UP).normalized()
        tint = r.uniform(-0.7, 0.7)
        sun = 0.85 - 0.5 * t
        for s in (-1, 1):  # половинки листа из пяти долей с вырезами
            for j in range(5):
                f0 = j / 5
                p0, d0 = along(spine, f0)
                p1, _ = along(spine, min(0.999, f0 + 0.21))
                w = 1.5 * math.sin((0.2 + 0.72 * f0) * math.pi) ** 0.7
                tip = p0.lerp(p1, 0.9) + side * s * w + d0 * 0.45 - UP * w * 0.12
                up = side.cross(d0).normalized() * (1 if side.cross(d0).y > 0 else -1)
                made = m.add([p0, p1, tip, p0.lerp(tip, 0.55) - d0 * 0.12], [(0, 1, 2), (0, 2, 3)] if s > 0 else [(1, 0, 2), (2, 0, 3)], "n_big",
                             [(f0, 0, sun), (f0 + 0.2, 0, sun), (f0 + 0.3, 1, sun + 0.2), (f0 + 0.1, 0.8, sun)], tint)
                m.two_sided.add("n_big")
                for v in made:
                    v[m.puff] = TO_BLENDER @ (up + UP * 0.7 + side * s * 0.25).normalized()
    m.finish(view=(0.6, 0.5, -1.2))


def nature_tuft():
    """Пучок травы 2×1.5."""
    m = Plant("nature_tuft", 256, seed=64)
    m.grass((0, 0, 0), 26, 1.5, 1.15)
    m.finish(view=(0.6, 0.45, -1.2))


def nature_reed():
    """Высокая пляжная трава с метёлками: для границы песка и лужайки."""
    m = Plant("nature_reed", 256, seed=65)
    m.grass((0, 0, 0), 24, 2.9, 1.5, "n_lime", 0.2)
    for k in range(4):
        a = k * 2.4
        top = Vector((math.cos(a) * 0.7, 3.3 + 0.35 * (k % 2), math.sin(a) * 0.7))
        m.tube([(math.cos(a) * 0.12, 0, math.sin(a) * 0.12), top], [0.05, 0.03], "n_dry", 3, caps=False, tip=(0.4, 0.6))
        for j in range(3):
            o = Vector((math.cos(a + j * 2.1), 0, math.sin(a + j * 2.1)))
            m.leaf(top - UP * 0.1, top + UP * 0.95 + o * 0.18, 0.3, o, "n_dry", 0.8)
    m.finish(view=(0.6, 0.3, -1.2))


def nature_flowers():
    """Клумба полевых цветов: трава и три цвета головок."""
    m = Plant("nature_flowers", 512, seed=66)
    r = m.rng
    m.grass((0, 0, 0), 18, 0.95, 1.35)
    for k in range(9):
        a, q = k * 2.4, 1.25 * math.sqrt((k + 0.4) / 9)
        top = Vector((math.cos(a) * q, 1.25 + r.uniform(-0.25, 0.45), math.sin(a) * q))
        m.tube([(top.x * 0.45, -0.05, top.z * 0.45), top], [0.05, 0.035], "n_grass", 3, caps=False, tip=(0.2, 0.7))
        m.flower(top, Vector((top.x * 0.5, 1.4, top.z * 0.5 - 0.35)), 0.36, ("p_blue", "p_yellow", "p_white", "p_red")[k % 4], heart="p_yellow" if k % 4 != 1 else "p_red")
    m.finish(view=(0.6, 0.5, -1.2))


def nature_fern():
    """Папоротник 5×2."""
    m = Plant("nature_fern", 512, seed=67)
    r = m.rng
    for k in range(12):
        a = k * 2.39996 + r.uniform(-0.1, 0.1)
        inner = k < 4
        frond(m, (0, 0.05, 0), a, 1.35 if inner else 0.95, 2.5 if inner else 3.0, 1.35 if inner else 1.65, 10, "n_lime", 0.6 if inner else 0.3, 0.27, 0.78, 4, 0.15)
    m.finish(view=(0.6, 0.55, -1.2))


# --- Камни, коряга, лианы -----------------------------------------------------------------


def nature_driftwood():
    """Выбеленная коряга на песке, длина около 8."""
    m = Plant("nature_driftwood", 512, seed=70)
    m.tube([(-4, 0.35, 0.3), (-2.4, 0.5, 0), (-0.4, 0.62, -0.25), (1.6, 0.62, 0.1), (3.1, 0.95, 0.6), (4.1, 1.7, 0.9)], [0.3, 0.56, 0.62, 0.52, 0.36, 0.12], "n_drift", 9, jitter=0.07)
    m.tube([(0.2, 0.7, -0.2), (0.9, 1.4, -0.9), (1.9, 1.9, -1.5), (2.4, 2.6, -1.6)], [0.34, 0.24, 0.17, 0.06], "n_drift", 7, jitter=0.06)
    m.tube([(-1.8, 0.6, 0.1), (-2.2, 1.2, 0.8), (-3.0, 1.5, 1.4)], [0.28, 0.17, 0.05], "n_drift", 6, jitter=0.06)
    for k in range(6):  # вывернутый корень
        a = k / 6 * TAU
        m.tube([(-3.7, 0.4, 0.3), (-4.4, 0.55 + math.sin(a) * 0.55, 0.3 + math.cos(a) * 0.6), (-4.9, 0.6 + math.sin(a) * 1.05, 0.3 + math.cos(a) * 1.15)], [0.26, 0.16, 0.05], "n_drift", 5)
    m.rock((1.2, 0.05, 1.1), (0.6, 0.4, 0.5), "n_rock_bare", 11)
    m.grass((-1.1, 0, -0.9), 9, 1.0, 0.7)
    m.finish(view=(0.4, 0.5, -1.2))


def nature_boulder_a():
    """Большой валун 9×6 с меньшим рядом."""
    m = Plant("nature_boulder_a", 512, seed=71, bevel=0.1)
    m.rock((0, 1.9, 0), (4.2, 3.4, 3.6), "n_rock", 20, 0.13, seg=2)
    m.rock((3.6, 0.7, -1.7), (1.8, 1.5, 1.6), "n_rock", 14, 0.13)
    m.rock((-3.2, 0.4, -2.1), (1.2, 0.95, 1.1), "n_rock_bare", 12, 0.12)
    m.grass((2.0, 0.0, -3.1), 10, 1.3, 0.9)
    m.grass((-2.0, 0.0, -3.4), 8, 1.0, 0.8)
    m.finish(view=(0.6, 0.45, -1.2))


def nature_boulder_b():
    """Груда из пяти камней 10×4."""
    m = Plant("nature_boulder_b", 512, seed=72, bevel=0.1)
    for at, size in (((-1.9, 1.2, 0.3), (2.5, 2.2, 2.2)), ((1.9, 0.9, 0.5), (2.3, 1.7, 2.0)), ((0.2, 2.7, 0.8), (1.7, 1.25, 1.5)), ((0.4, 0.4, -1.9), (1.4, 1.0, 1.2)), ((4.2, 0.35, -0.5), (1.2, 0.9, 1.1))):
        m.rock(at, size, "n_rock", 14, 0.13)
    m.grass((-0.9, 0.1, -2.0), 9, 1.2, 0.8)
    m.finish(view=(0.6, 0.45, -1.2))


def nature_boulder_c():
    """Высокий осколок скалы 5×9 со ступенями."""
    m = Plant("nature_boulder_c", 512, seed=73, bevel=0.1)
    lean = Matrix.Rotation(0.14, 3, "Z")
    m.rock((0, 3.6, 0), (2.5, 5.0, 2.2), "n_rock", 18, 0.14, lean, 0.8)
    m.rock((1.9, 1.8, -0.8), (1.7, 2.9, 1.6), "n_rock", 14, 0.13, lean, 0.85)
    m.rock((-1.9, 0.8, -0.9), (1.5, 1.6, 1.4), "n_rock", 13, 0.13)
    m.rock((0.6, 0.2, -2.2), (0.9, 0.7, 0.8), "n_rock_bare", 11, 0.12)
    m.grass((-0.4, 0, -2.0), 9, 1.3, 0.8)
    m.finish(view=(0.6, 0.35, -1.2))


def nature_pebbles():
    """Россыпь гальки 5×4."""
    m = Plant("nature_pebbles", 256, seed=74)
    r = m.rng
    for k in range(13):
        a, q = k * 2.4, 2.2 * math.sqrt((k + 0.2) / 13)
        s = r.uniform(0.42, 0.62) if k < 5 else r.uniform(0.2, 0.34)
        m.rock((math.cos(a) * q, s * 0.18, math.sin(a) * q * 0.8), (s, s * 0.6, s * 0.85), ("n_rock_bare", "n_pave_grey", "n_pave")[k % 3], 9, 0.16 if k < 5 else 0.0)
    m.finish(view=(0.5, 0.7, -1.2))


def nature_vines():
    """Лианы со скалы: y = 0 — кромка, висят вниз до −13; стена позади, в +Z."""
    m = Plant("nature_vines", 512, seed=75)
    r = m.rng
    m.fuse("n_core", [((-2.4, 0.1, 0.4), (1.9, 0.8, 1.5)), ((0.3, 0.3, 0.3), (2.2, 0.9, 1.6)), ((2.8, 0.05, 0.5), (1.7, 0.75, 1.4))], [], 0.28, 3, 150)
    m.scatter(70, 1.0, "n_leaf", (0, 0, 0.2), (4.2, 1.0, 1.7), -0.7, 0.9)
    for k, long in enumerate((7.5, 11.5, 6, 13, 9, 12, 5.5, 8.5)):
        x = -3.7 + k * 1.06
        path = [(x, 0.1, -0.7), (x + r.uniform(-0.2, 0.2), -0.8, -1.35)]
        steps = 4
        for i in range(1, steps + 1):
            path.append((x + math.sin(k * 2 + i) * 0.35, -0.8 - (long - 0.8) * i / steps, -1.2 + 0.12 * math.sin(i * 2 + k)))
        m.tube(path, 0.07, "n_bark", 3, caps=False)
        pts = [Vector(p) for p in path]
        n = int(long * 1.75)
        for i in range(n):
            t = (i + 0.7) / n
            p, _ = along(pts, t)
            s = -1 if i % 2 else 1
            size = 0.95 * (1.08 - 0.45 * t) * r.uniform(0.85, 1.15)
            m.leaf(p, p + Vector((s * size * 0.75, -size * 0.75, -0.2)), size * 0.72, (0, 0.35, -1), "n_leaf", 0.85 - 0.45 * t, puff=(s * 0.3, 0.5, -1))
    m.finish(view=(0.35, 0.1, -1.3))


# --- Водопад -------------------------------------------------------------------------------


def nature_waterfall():
    """Занавес водопада 12×52: y = 0 — край обрыва, вода уходит вниз, скала позади (+Z)."""
    m = Plant("nature_waterfall", 1024, seed=76, bevel=0.0)
    r = m.rng
    cols, rows = 15, 13
    profile = [(9.0, 0.5), (5.0, 0.45), (2.0, 0.35), (0.2, -0.2), (-1.0, -1.8), (-1.6, -5)]
    profile += [(-1.9 - 0.12 * i, -5 - 47.6 * (i / 7) ** 0.94) for i in range(1, 8)]
    grid = []
    for i, (z, y) in enumerate(profile):
        row = []
        for k in range(cols):
            u = k / (cols - 1) * 2 - 1
            fan = 5.0 + 1.3 * i / rows + 0.3 * math.sin(i * 1.9)
            ridge = 0.6 * math.sin(k * 2.2 + 0.25 * i) * min(1, i / 4) - 0.9 * (1 - u * u) * min(1, i / 5)
            row.append((u * fan, y, z + ridge + 1.6 * u * u * min(1, i / 4)))
        grid.append(row)
    m.sheet(grid, "n_water")
    for k in range(3):  # отдельные струи перед занавесом
        x = (-3.4, 0.6, 3.8)[k]
        w = (1.3, 1.9, 1.1)[k]
        pts = [(x * (1 + 0.05 * i), -1.2 - 7.2 * i ** 1.06, -2.7 - 0.22 * i - 0.2 * k) for i in range(7)]
        m.strip(pts, [w * (0.5 + 0.12 * i) for i in range(7)], (0, 0, -1), "n_water", cup=0.16)
    for k in range(15):  # пена у воды
        a = k / 14 * math.pi
        q = r.uniform(4.2, 6.6)
        s = r.uniform(0.9, 1.7)
        m.blob((math.cos(a) * q, -52.2, -2.6 - math.sin(a) * q * 0.55), (s * 1.3, s * 0.6, s), "n_foam", 2, 0.25)
    for s in (-1, 1):  # мокрые камни по краям
        m.rock((s * 5.9, 0.2, 0.6), (1.5, 1.5, 2.2), "n_rock", 13)
        m.rock((s * 6.6, -51.4, -0.6), (2.0, 1.9, 1.9), "n_rock", 13)
    m.finish(view=(0.5, 0.12, -1.3))


# --- Дорожки и каменные кольца -------------------------------------------------------------


def slab(m, poly, low, high, mat, bevel=0.1, tilt=0.03):
    """Плита по многоугольнику [(x, z)]: снятая фаска, верх чуть выпуклый. high — число или f(x, z)."""
    r = m.rng
    n = len(poly)
    c = Vector((sum(p[0] for p in poly) / n, 0, sum(p[1] for p in poly) / n))
    up = high if callable(high) else (lambda x, z: high)
    sx, sz = r.uniform(-tilt, tilt), r.uniform(-tilt, tilt)
    verts = []
    for ring in range(3):
        for x, z in poly:
            p = Vector((x, 0, z))
            if ring == 0:
                p.y = low
            elif ring == 1:
                p.y = up(x, z) - bevel
            else:
                p = p + (c - p).normalized() * bevel * 1.25
                p.y = up(p.x, p.z) + sx * (p.x - c.x) + sz * (p.z - c.z)
            verts.append(p)
    verts.append(Vector((c.x, up(c.x, c.z) + bevel * 0.12, c.z)))
    faces = []
    for k in range(n):
        q = (k + 1) % n
        faces += [(k, q, n + q, n + k), (n + k, n + q, 2 * n + q, 2 * n + k), (2 * n + k, 2 * n + q, 3 * n)]
    # Обход против часовой стрелки сверху: иначе плита вывернута.
    area = sum(poly[k][0] * poly[(k + 1) % n][1] - poly[(k + 1) % n][0] * poly[k][1] for k in range(n))
    if area > 0:
        faces = [tuple(reversed(f)) for f in faces]
    m.add(verts, faces, mat, verts, None)


def flagstones(m, half_x, half_z, step, mats, high=0.13):
    """Неровные плиты в шахматном порядке: общие углы сдвинуты, поэтому швы одинаковы."""
    r = m.rng
    rows, cols = round(half_z * 2 / step), round(half_x * 2 / step)
    # Точки швов: у кромок z сдвига нет, и секции стыкуются без щели.
    grid = {}
    for j in range(rows + 1):
        for i in range(cols * 2 + 1):
            x = -half_x + i * half_x / cols
            z = -half_z + j * step
            edge_x = i in (0, cols * 2)
            x += r.uniform(-0.45, 0.25 if i == cols * 2 else 0.45) * (1 if edge_x else 0.5)
            z += 0 if j in (0, rows) else r.uniform(-0.13, 0.13)
            grid[j, i] = (x, z)
    gap = 0.09
    for j in range(rows):
        starts = list(range(-1 if j % 2 else 0, cols * 2, 2))
        for s in starts:
            a, b = max(0, s), min(cols * 2, s + 2)
            poly = [grid[j, i] for i in range(a, b + 1)] + [grid[j + 1, i] for i in range(b, a - 1, -1)]
            cx = sum(p[0] for p in poly) / len(poly)
            cz = sum(p[1] for p in poly) / len(poly)
            poly = [(x + (cx - x) / max(0.3, abs(cx - x)) * gap if abs(cx - x) > 0.05 else x, z + (cz - z) / max(0.3, abs(cz - z)) * gap) for x, z in poly]
            edge = max(abs(p[0]) for p in poly) / half_x
            slab(m, poly, -0.5, high * (1 if edge < 0.8 else 0.8) + r.uniform(-0.02, 0.02), mats[r.randrange(len(mats))], 0.09)


def nature_path():
    """Секция садовой дорожки 6 (X) × 6 (Z): плиты на 0,13 выше земли, без ступеньки."""
    m = Plant("nature_path", 1024, seed=80)
    flagstones(m, 2.9, 3.0, 1.5, ("n_pave", "n_pave", "n_pave_moss", "n_pave_grey"))
    m.finish(view=(0.3, 1, -1))


def nature_path_b():
    m = Plant("nature_path_b", 1024, seed=81)
    flagstones(m, 2.9, 3.0, 2.0, ("n_pave", "n_pave_moss", "n_pave", "n_pave_grey"))
    m.finish(view=(0.3, 1, -1))


def ring_stones(m, r0, r1, count, height, mats, low=-0.8, gap=0.05, turn=0.0, arc=3, bevel=0.09):
    """Кольцо подогнанных камней; height(r) — верх на расстоянии r от середины."""
    r = m.rng
    cuts = [(k + turn + r.uniform(-0.14, 0.14)) / count * TAU for k in range(count)]
    cuts.append(cuts[0] + TAU)
    for k in range(count):
        a0, a1 = cuts[k], cuts[k + 1]
        inner, outer = [], []
        for i in range(arc + 1):
            t = i / arc
            for q, row, s in ((r0 + gap, inner, 1), (r1 - gap, outer, -1)):
                trim = gap / q
                a = a0 + trim + (a1 - a0 - 2 * trim) * t
                row.append((math.cos(a) * q, math.sin(a) * q))
        slab(m, inner + outer[::-1], low, lambda x, z: height(math.hypot(x, z)), mats[r.randrange(len(mats))], bevel, 0.0)


def under_ring(m, profile, mat, seg=48):
    """Подложка под камни: в швах видно раствор, а не пустоту."""
    verts, faces = [], []
    for q, y in profile:
        for k in range(seg):
            a = k / seg * TAU
            verts.append((math.cos(a) * q, y, math.sin(a) * q))
    for i in range(len(profile) - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
    m.add(verts, [tuple(reversed(f)) for f in faces], mat, verts, 0)


# Обод ворот Кракена: стекло радиусом 15, верх на 0,35 выше земли (y = 0 — верх стекла).
RIM_FLAT, RIM_OUT, RIM_DROP = 17.2, 24.6, -0.62


def rim_height(q):
    """Верх обода: ровная полка у стекла, дальше плавный скат ниже земли."""
    t = max(0, min(1, (q - RIM_FLAT) / (RIM_OUT - RIM_FLAT)))
    return 0.03 + (RIM_DROP - 0.03) * t


def nature_rim():
    """Сплошной обод ворот Кракена радиусом 24.6: латунь, сталь с заклёпками, два ряда плит, скат."""
    m = Plant("nature_rim", 1024, seed=82, bevel=0.05)
    seg = 72
    # Стальной обруч с латунной кромкой у стекла.
    m.lathe_ring([(14.75, -1.2), (14.75, 0.02), (14.95, 0.1), (15.2, 0.1), (15.32, 0.03)], "brass", seg)
    m.lathe_ring([(15.32, 0.03), (15.45, 0.06), (16.75, 0.06), (16.88, 0.02)], "navy", seg)
    m.lathe_ring([(16.88, 0.02), (16.95, 0.12), (17.2, 0.12), (17.3, 0.0), (17.3, -0.5)], "brass", seg)
    for k in range(48):
        a = k / 48 * TAU
        m.bolt((math.cos(a) * 16.1, 0.06, math.sin(a) * 16.1), (0, 1, 0), 0.24 if k % 6 else 0.36, "brass")
    under_ring(m, [(17.2, -0.1), (RIM_OUT - 0.5, RIM_DROP - 0.02), (RIM_OUT, -1.2)], "n_mortar", 48)
    ring_stones(m, 17.3, 20.3, 26, rim_height, ("n_pave_grey", "n_pave_grey", "n_pave"), -0.9, 0.05, 0.0)
    ring_stones(m, 20.3, 22.9, 32, rim_height, ("n_pave", "n_pave_grey", "n_pave_moss"), -1.0, 0.05, 0.5)
    ring_stones(m, 22.9, RIM_OUT, 44, rim_height, ("n_pave_moss", "n_pave", "n_pave_moss"), -1.2, 0.05, 0.2, 2)
    # Восемь врезанных светильников в латунных оправах: стёкла светит игра.
    for k in range(8):
        a = (k + 0.5) / 8 * TAU
        c, s = math.cos(a), math.sin(a)
        rot = Matrix.Rotation(-a, 3, "Y")
        y = rim_height(18.8)
        m.box((c * 18.8, y + 0.02, s * 18.8), (0.95, 0.24, 2.3), "brass", rot, 0.06)
        m.box((c * 18.8, y + 0.1, s * 18.8), (0.55, 0.2, 1.9), "n_teal", rot, 0.05)
    m.finish(view=(0.3, 0.9, -1))


def lathe_ring(self, profile, mat, seg):
    """Открытое кольцо вращения вокруг середины: profile — [(радиус, высота)] от середины наружу."""
    verts, local, faces = [], [], []
    for q, y in profile:
        for k in range(seg):
            a = k / seg * TAU
            verts.append((math.cos(a) * q, y, math.sin(a) * q))
            local.append((a * q, q, y))
    for i in range(len(profile) - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + q, i * seg + q))
    self.add(verts, [tuple(reversed(f)) for f in faces], mat, local, 0)


Plant.lathe_ring = lathe_ring
MATERIALS["n_mortar"] = lambda n: flat(n, rgb(120, 110, 92), 0.95, 0.0, 0.3)


def nature_collar():
    """Пологий скат вокруг площадки появления: от её обода (радиус 5.25, y = 0.36) в песок."""
    m = Plant("nature_collar", 1024, seed=83)
    high = lambda q: 0.37 - 0.58 * max(0, min(1, (q - 5.3) / 3.1))
    under_ring(m, [(5.2, 0.24), (8.2, -0.3), (8.4, -0.8)], "n_mortar", 32)
    ring_stones(m, 5.28, 6.8, 18, high, ("n_pave", "n_pave_grey", "n_pave"), -0.6, 0.045)
    ring_stones(m, 6.8, 8.4, 24, high, ("n_pave", "n_pave", "n_pave_grey"), -0.8, 0.045, 0.4, 2)
    m.finish(view=(0.3, 0.9, -1))


def nature_ramp_side():
    """Бок захода на пирс длиной 10.4 (Z). y = 0 — плоскость настила, −Z — нижний край у песка.

    Одна модель на обе стороны: брус по краю, каменная подпорка под ним, столбики с канатом.
    """
    m = Plant("nature_ramp_side", 1024, seed=84, bevel=0.05)
    r = m.rng
    slope = math.asin(1.06 / 10)  # столбики стоят отвесно, хотя сама модель наклонена
    fix = Matrix.Rotation(slope, 3, "X")
    m.box((0, 0.12, 0), (0.95, 0.62, 10.4), "wood_dark", chamfer=0.1, warp=0.02)
    m.box((0, 0.5, 0), (0.62, 0.16, 10.3), "wood", chamfer=0.05)
    for z in (-3.4, 0.2, 3.8):
        m.box((0, 0.13, z), (1.03, 0.68, 0.26), "iron", chamfer=0.03)
        for s in (-1, 1):
            m.bolt((s * 0.52, 0.14, z), (s, 0, 0), 0.1)
    tops = []
    for z in (-4.95, -0.1, 4.85):
        base = Vector((0, 0, z))
        head = base + fix @ Vector((0, 1.95, 0))
        m.tube([base - UP * 1.6, base + fix @ Vector((0, 1.7, 0)), head], [0.46, 0.4, 0.34], "wood_dark", 10)
        for y in (1.15, 1.32):
            c = base + fix @ Vector((0, y, 0))
            m.tube([c + Vector((math.cos(a) * 0.45, 0, math.sin(a) * 0.45)) for a in [i / 10 * TAU for i in range(10)]], 0.09, "rope", 5, closed=True)
        m.blob(head + UP * 0.12, (0.42, 0.26, 0.42), "brass", 2)
        tops.append(base + fix @ Vector((0, 1.24, 0)))
    for a, b in zip(tops, tops[1:]):
        path = [a.lerp(b, i / 7) - UP * 0.42 * math.sin(i / 7 * math.pi) for i in range(8)]
        m.tube(path, 0.1, "rope", 6, caps=False)
    for i in range(8):  # подпорка: камни растут вместе с высотой настила
        z = -4.4 + i * 1.32
        rise = (z + 5) / 10 * 1.06
        for s in (-1, 1):
            h = 0.5 + rise * 0.55
            m.rock((s * (0.42 + r.uniform(0, 0.15)), -rise - 0.1 + h * 0.25, z + r.uniform(-0.1, 0.1)), (0.62, h, 0.78), "n_rock_bare" if i % 3 else "n_pave_grey", 11, 0.12)
    m.finish(view=(1, 0.5, -0.9))


# --- Облака --------------------------------------------------------------------------------


def cloud_model(name, seed, puffs):
    """Пухлое облако с ровным низом, ширина около 14: в игре его увеличивают."""
    m = Plant(name, 512, seed=seed, bevel=0.0)
    r = m.rng
    blobs = [((x, y, z), (s, s * 0.9, s)) for x, y, z, s in puffs]
    for x, y, z, s in puffs:  # мелкие клубы поверх крупных: силуэт как у цветной капусты
        for k in range(5):
            a, up = k * 2.4 + r.uniform(-0.4, 0.4), r.uniform(0.05, 0.95)
            q = math.sqrt(1 - up * up)
            d = Vector((math.cos(a) * q, up * 0.9, math.sin(a) * q))
            f = s * r.uniform(0.34, 0.5)
            blobs.append((Vector((x, y, z)) + d * s * 0.82, (f, f * 0.95, f)))
    m.fuse("n_cloud", blobs, [], 0.16, 2, 1480)
    for v in m.bm.verts:  # низ приплюснут: так облако читается облаком
        if v.co.z < 0:
            v.co.z *= 0.3
    m.finish(view=(0.2, 0.05, -1.3), angle=180)


def nature_cloud_a():
    cloud_model("nature_cloud_a", 90, [(0, 1.7, 0, 2.7), (-2.8, 1.1, 0.3, 2.1), (2.9, 1.2, -0.2, 2.2), (-5.0, 0.6, 0, 1.5), (5.2, 0.6, 0.2, 1.6), (1.4, 3.1, 0.5, 1.8),
                                       (-1.4, 2.7, -0.7, 1.6), (0.6, 0.7, -2.0, 1.7), (-1.6, 0.6, 1.9, 1.7), (3.6, 0.5, 1.6, 1.4), (6.7, 0.3, 0, 1.0), (-6.4, 0.3, 0.2, 0.9)])


def nature_cloud_b():
    cloud_model("nature_cloud_b", 91, [(-2.2, 1.9, 0, 2.6), (0.6, 1.3, 0.4, 2.2), (3.2, 0.8, 0, 1.8), (5.4, 0.45, 0.2, 1.3), (-4.6, 1.0, 0.1, 1.9), (-6.4, 0.4, 0, 1.2),
                                       (-1.4, 3.3, 0.3, 1.6), (-3.2, 3.0, -0.4, 1.4), (-0.6, 0.6, -1.9, 1.6), (1.8, 0.5, 1.7, 1.4), (7.0, 0.2, 0, 0.8)])


def nature_cloud_c():
    cloud_model("nature_cloud_c", 92, [(0, 1.0, 0, 1.9), (2.0, 0.8, 0.3, 1.6), (-2.1, 0.8, -0.2, 1.7), (0.7, 2.0, -0.1, 1.4), (-3.8, 0.4, 0, 1.1), (3.8, 0.4, 0.1, 1.1), (-0.8, 0.4, 1.3, 1.2), (0.9, 0.4, -1.4, 1.1)])


ALL = [f for name, f in list(globals().items()) if name.startswith("nature_") and callable(f)]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
