"""Набор для живности погружения на скелете: осьминог, черепаха, скат, морские коньки, рыбки, акулёнок.

Ноль — середина тела, лицо смотрит в −Z, вверх — +Y, размеры в студах. Кости без собственного поворота:
их оси совпадают с осями модели, поэтому углы в client/DiveActors пишутся в осях модели.
Краска печётся в исходной позе 2048 точек: чешуя, пятна и жилки — узлами, как у остальных моделей гавани.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import aquarium_decor  # noqa: F401 — его краски (водоросли, звёзды, золото) нужны пассажирам черепахи
import harborkit
import listing
import numpy as np
from harborkit import HERE, MATERIALS, TO_BLENDER, Matrix, Model, Vector, bmesh, flat, noise, rgb  # noqa: F401

TAU = math.tau
UP = Vector((0, 1, 0))


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def curve(points, x):
    xs, ys = zip(*points)
    return float(np.interp(x, xs, ys))


def spline(points, steps=6):
    """Плавная линия через точки (Катмулл — Ром)."""
    p = [Vector(v) for v in points]
    p = [p[0] * 2 - p[1], *p, p[-1] * 2 - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1 : i + 3]
        for s in range(steps):
            t = s / steps
            out.append(0.5 * (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t**3))
    return [*out, p[-2]]


def chain(names, spots):
    """Вес вдоль цепочки костей: spots — где на пути 0…1 стоит сустав. Между суставами — плавно."""
    def at(s, k=1.0):
        out = {}
        for i, name in enumerate(names):
            left = spots[i - 1] if i else -1
            mid = spots[i]
            right = spots[i + 1] if i + 1 < len(spots) else 9
            # Кость ведёт отрезок [mid, right], у суставов вес делится пополам.
            half0, half1 = 0.5 * min(mid - left, right - mid, 0.12), 0.5 * min(right - mid, 0.12)
            w = 1.0
            if i:
                w *= smooth(mid - half0, mid + half0, s)
            if i + 1 < len(names):
                w *= 1 - smooth(right - half1, right + half1, s)
            if w > 0.004:
                out[name] = w * k
        total = sum(out.values()) or 1
        return {b: v / total * k for b, v in out.items()}
    return at


def blend(*parts):
    """Смешивает веса: [(доля, веса)]."""
    out = {}
    for share, w in parts:
        for b, v in w.items():
            out[b] = out.get(b, 0) + v * share
    return out


def _brow(p, pts, side):
    n = len(pts) - 1
    i = min(range(n + 1), key=lambda j: (Vector(pts[j]) - p).length)
    t = smooth(0, 1, i / n)
    return {"BrowA" + side: 1 - t, "BrowB" + side: t}


def live_bones(bones, side, c, parent, brow=None):
    """Кости мимики для live_eye."""
    c = tuple(c)
    for name in ("Eye", "Shine", "Lid", "Low"):
        bones[name + side] = (c, parent)
    bones["Pup" + side] = (c, "Eye" + side)
    if brow:
        bones["BrowA" + side] = (tuple(brow[0][0]), parent)
        bones["BrowB" + side] = (tuple(brow[0][-1]), parent)


class Critter(Model):
    """Модель на скелете: bones — {имя: (точка, родитель)}, у каждой точки сетки свой вес костей."""

    def __init__(self, name, bones, tex=2048, seed=1, bevel=0.01):
        super().__init__("dive", name, tex, seed=seed, bevel=bevel)
        self.w = self.bm.verts.layers.int.new("w")
        self.lp = self.bm.verts.layers.float_vector["lp"]
        self.tint = self.bm.verts.layers.float["tint"]
        self.bones, self.how, self.bone = bones, [], next(iter(bones))

    def add(self, verts, faces, mat, local, tint=0.0, smooth=True, bone=None):
        made = super().add(verts, faces, mat, local, tint or 0.0, smooth)
        bone = bone or self.bone
        for i, v in enumerate(made):
            w = bone(Vector(verts[i])) if callable(bone) else {bone: 1.0} if isinstance(bone, str) else bone[i]
            v[self.w] = len(self.how)
            self.how.append(w)
        return made

    def loft(self, rows, seg, mat, bone=None, shape=None, local=None, closed=True, tint=0.0):
        """Тело по сечениям: rows — [(центр, вбок, вверх, полуширина, полувысота верх, полувысота низ, степень)].
        shape(p, u, a) двигает точку, local(p, u, a) — координаты для краски; u — номер сечения 0…1, a — угол."""
        verts, loc, faces = [], [], []
        n = len(rows)
        for i, (c, side, up, rx, top, low, power) in enumerate(rows):
            c, side, up = Vector(c), Vector(side).normalized(), Vector(up).normalized()
            for k in range(seg):
                a = k / seg * TAU
                x, y = math.sin(a), math.cos(a)
                x, y = math.copysign(abs(x) ** (2 / power), x), math.copysign(abs(y) ** (2 / power), y)
                p = c + side * x * rx + up * y * (top if y > 0 else low)
                u = i / (n - 1)
                if shape:
                    p = shape(p, u, a)
                verts.append(p)
                loc.append(local(p, u, a) if local else (u, 0.5 + 0.5 * math.cos(a), abs(math.sin(a))))
        for i in range(n - 1):
            for k in range(seg):
                q = (k + 1) % seg
                faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
        if closed:
            faces.append(tuple(reversed(range(seg))))
            faces.append(tuple((n - 1) * seg + k for k in range(seg)))
        self.facing(verts, faces)
        self.add(verts, faces, mat, loc, tint, bone=bone)

    @staticmethod
    def facing(verts, faces):
        """Разворачивает все грани, если тело вывернуто наизнанку."""
        c = sum((Vector(v) for v in verts), Vector()) / len(verts)
        out = 0.0
        for f in faces:
            a, b, d = (Vector(verts[f[i]]) for i in (0, 1, 2))
            nrm = (b - a).cross(d - a)
            out += nrm.dot(a - c)
        if out < 0:
            faces[:] = [tuple(reversed(f)) for f in faces]

    def plate(self, outline, thick, mat, bone=None, local=None, rows=1, tint=0.0):
        """Плавник: сетка точек outline[ряд][столбец], две стороны, толщина сходит на нет к краю.
        thick(i, j) — половина толщины, ряд 0 — у тела."""
        r, c = len(outline), len(outline[0])
        grid = [[Vector(p) for p in row] for row in outline]
        for side in (1, -1):
            verts, loc = [], []
            for i in range(r):
                for j in range(c):
                    a = grid[min(i + 1, r - 1)][j] - grid[max(i - 1, 0)][j]
                    b = grid[i][min(j + 1, c - 1)] - grid[i][max(j - 1, 0)]
                    nrm = a.cross(b)
                    nrm = nrm.normalized() if nrm.length > 1e-9 else UP
                    verts.append(grid[i][j] + nrm * side * thick(i / (r - 1), j / (c - 1)))
                    loc.append(local(i / (r - 1), j / (c - 1), side) if local else (i / (r - 1), j / (c - 1), side))
            faces = [(i * c + j, (i + 1) * c + j, (i + 1) * c + j + 1, i * c + j + 1) for i in range(r - 1) for j in range(c - 1)]
            if side < 0:
                faces = [tuple(reversed(f)) for f in faces]
            self.add(verts, faces, mat, loc, tint, bone=bone if not isinstance(bone, list) else bone)

    def ball(self, center, scale, mat, sub=2, bone=None, turn=None, look=(0, 0, -1)):
        """Глаз и прочие шары: lp — направление точки в осях взгляда (z вперёд)."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1)
        f = Vector(look).normalized()
        s = UP.cross(f).normalized()
        u = f.cross(s)
        c, k = Vector(center), Vector(scale) if not isinstance(scale, (int, float)) else Vector((scale,) * 3)
        verts, loc = [], []
        for v in tmp.verts:
            d = Vector((v.co.x * k.x, v.co.y * k.y, v.co.z * k.z))
            p = c + s * d.x + u * d.y + f * d.z
            verts.append(p)
            loc.append((v.co.x, v.co.y, v.co.z))
        tmp.verts.index_update()
        faces = [tuple(v.index for v in q.verts) for q in tmp.faces]
        tmp.free()
        self.facing(verts, faces)
        self.add(verts, faces, mat, loc, 0.0, bone=bone)

    def lid(self, center, r, look, mat, bone, cover=0.5, seg=12, rings=5, low=False, behind=0.25):
        """Веко: кусок скорлупы над глазом. В исходной позе убрано вверх, кость поворачивает его вниз."""
        f = Vector(look).normalized()
        s = UP.cross(f).normalized()
        u = f.cross(s) * (-1 if low else 1)
        c = Vector(center)
        verts, loc, faces = [], [], []
        for lay, k in ((0, r * 1.07), (1, r * 1.0)):
            for i in range(rings + 1):
                t = mix(-behind, cover, i / rings) * math.pi  # от затылка вперёд через макушку
                for j in range(seg + 1):
                    a = (j / seg - 0.5) * math.pi
                    d = s * math.sin(a) + (u * math.cos(t - 0.0) + f * math.sin(t)) * math.cos(a)
                    verts.append(c + d * k)
                    loc.append((i / rings, j / seg, lay))
        w = seg + 1
        n = (rings + 1) * w
        for i in range(rings):
            for j in range(seg):
                q = (i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1)
                faces.append(q)
                faces.append(tuple(reversed([v + n for v in q])))
        for j in range(seg):  # кромка века
            q = rings * w + j
            faces.append((q, q + n, q + n + 1, q + 1))
        test = (Vector(verts[faces[0][1]]) - Vector(verts[faces[0][0]])).cross(Vector(verts[faces[0][2]]) - Vector(verts[faces[0][0]]))
        if test.dot(Vector(verts[faces[0][0]]) - c) < 0:
            faces = [tuple(reversed(q)) for q in faces]
        self.add(verts, faces, mat, loc, 0.0, bone=bone)

    def live_eye(self, side, c, r, look, iris, skin, brow=None, sub=3, cover=(0.15, 0.08), glint=1.0):
        """Живой глаз: радужка (Eye), зрачок на своей кости (Pup) — выдвигается и становится шире, блики (Shine)
        остаются на месте, пока глаз поворачивается, два века (Lid, Low). brow — точки брови: внутренний
        край ведёт BrowA, внешний — BrowB. Кости заводит live_bones."""
        c, f = Vector(c), Vector(look).normalized()
        s = UP.cross(f).normalized()
        u = f.cross(s)
        self.ball(c, r, iris, sub, "Eye" + side, look=look)
        # Купол зрачка: шар поменьше, выглядывает из глаза.
        seg, rings, verts, loc, faces = 22, 5, [], [], []
        for i in range(rings + 1):
            t = i / rings * 1.12
            for j in range(seg):
                a = j / seg * TAU
                d = (s * math.cos(a) + u * math.sin(a)) * math.sin(t) + f * math.cos(t)
                verts.append(c + (f * 0.335 + d * 0.72) * r)
                loc.append((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), 0))
        for i in range(rings):
            for j in range(seg):
                q = (j + 1) % seg
                faces.append((i * seg + j, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + j))
        n0 = (Vector(verts[faces[-1][1]]) - Vector(verts[faces[-1][0]])).cross(Vector(verts[faces[-1][2]]) - Vector(verts[faces[-1][0]]))
        if n0.dot(f) < 0:
            faces = [q[::-1] for q in faces]
        self.add(verts, faces, "pupil", loc, 0.0, bone="Pup" + side)
        # Блики: большой сверху, два поменьше снизу. На обоих глазах — с одной стороны.
        for x, y, k in ((-0.23, 0.30, 0.215), (0.25, -0.22, 0.105), (-0.10, -0.38, 0.055)):
            d = (Vector((-x, 0, 0)) - Vector((-x, 0, 0)).project(f)).normalized() * abs(x) + u * y
            d = (d + f * math.sqrt(1 - d.length_squared)).normalized()
            self.ball(c + d * r * 1.03, (k * r * glint, k * r * glint, k * r * 0.24), "glint", 2, "Shine" + side, look=d)
        self.lid(c, r * 1.065, look, skin, "Lid" + side, cover[0], 18, 7, behind=0.42)
        self.lid(c, r * 1.055, look, skin, "Low" + side, cover[1], 18, 6, low=True, behind=0.36)
        if brow:
            pts, radii, mat = brow
            n = len(pts) - 1
            self.bone = lambda p: _brow(p, pts, side)
            self.tube(pts, radii, mat, 8)

    def _export(self, obj, view):
        ids = np.empty(len(obj.data.vertices), np.int32)
        obj.data.attributes["w"].data.foreach_get("value", ids)
        rig = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        bpy.context.scene.collection.objects.link(rig)
        for name in self.bones:
            obj.vertex_groups.new(name=name)
        for v in obj.data.vertices:
            near = sorted(self.how[ids[v.index]].items(), key=lambda q: -q[1])[:4]
            total = sum(q[1] for q in near)
            for bone, value in near:
                if value / total > 0.01:
                    obj.vertex_groups[bone].add([v.index], value / total, "REPLACE")
        for name in ("lp", "tint", "w"):
            obj.data.attributes.remove(obj.data.attributes[name])
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (at, parent) in self.bones.items():
            b = rig.data.edit_bones.new(name)
            b.head = TO_BLENDER @ Vector(at)
            b.tail = b.head + Vector((0, 0, 0.1))
            if parent:
                b.parent = rig.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.parent = rig
        obj.modifiers.new("Armature", "ARMATURE").object = rig
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        rig.select_set(True)
        path = os.path.join(HERE, "models", self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                                  export_image_format="JPEG", export_image_quality=92)
        obj.data.calc_loop_triangles()
        co = np.array([TO_BLENDER.transposed() @ v.co for v in obj.data.vertices])
        lo, hi = co.min(0), co.max(0)
        listing.register(self.name, {
            "category": self.category, "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2], "triangles": len(obj.data.loop_triangles),
        })
        print("ГОТОВО", self.name, "костей", len(self.bones), "треугольников", len(obj.data.loop_triangles), np.round(lo, 2), np.round(hi, 2), os.path.getsize(path) // 1024, "КБ", flush=True)
        if os.environ.get("SKIP_RENDER") != "1":
            pose = getattr(self, "pose", None)
            if pose:
                bpy.context.view_layer.objects.active = rig
                for name, (axis, angle) in pose.items():
                    b = rig.pose.bones[name]
                    b.rotation_mode = "QUATERNION"
                    # Оси костей лежат по миру: вращение пишем прямо в осях модели.
                    turn = Matrix.Rotation(angle, 3, TO_BLENDER @ Vector(axis))
                    rest = b.bone.matrix_local.to_3x3()
                    b.rotation_quaternion = (rest.inverted() @ turn @ rest).to_quaternion()
                bpy.context.view_layer.update()
            harborkit.render(self.name, np.array(lo), np.array(hi), view)


# --- Общие краски ------------------------------------------------------------------------------


def eye(iris, deep, slit=0.0, white=(250, 246, 236), size=0.80, live=False):
    """Глаз: lp — направление от центра, z — взгляд. slit > 0 — зрачок лежачей чертой, как у осьминога."""
    def make(n):
        x, y, z = (n.axis(n.lp, i) for i in range(3))
        r = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", x, x), n.math("MULTIPLY", y, y)))
        r = n.math("ADD", r, n.math("MULTIPLY", n.step(0.0, -0.05, z), 2.0))
        c = n.mix(n.step(0.9, 1.3, r), rgb(*white), rgb(214, 190, 190))
        a = n.math("ARCTAN2", y, x)
        ray = n.noise(n.scale(n.lp, (1, 1, 0.2)), 9, 3)
        fan = n.math("ADD", n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", a, 38.0)), 0.18), ray)
        tone = n.mix(n.step(0.25, 0.8, fan), rgb(*deep), rgb(*iris))
        tone = n.mix(n.math("MULTIPLY", n.step(size * 0.55, size * 0.95, r), 0.75), tone, rgb(*[v * 0.35 for v in deep]))
        c = n.mix(n.step(size + 0.03, size - 0.03, r), c, tone)
        if live:  # зрачок и блики — отдельные детали на костях, см. live_eye
            return n.mix(n.step(size * 0.3, size * 0.75, r), n.mix(0.45, c, rgb(*iris)), c), 0.05, 0.0, 0.0, 0.0
        if slit:
            d = n.math("ADD", n.math("POWER", n.math("ABSOLUTE", n.math("DIVIDE", x, size * 0.72)), 4.0), n.math("POWER", n.math("ABSOLUTE", n.math("DIVIDE", y, slit)), 4.0))
            c = n.mix(n.step(1.25, 0.8, d), c, rgb(14, 10, 22))
        else:
            c = n.mix(n.step(size * 0.62, size * 0.56, r), c, rgb(14, 10, 22))
        for px, py, k in ((-0.26, 0.34, 0.17), (0.24, -0.26, 0.085)):
            q = n.math("SQRT", n.math("ADD", n.math("POWER", n.math("ABSOLUTE", n.math("SUBTRACT", x, px)), 2.0), n.math("POWER", n.math("ABSOLUTE", n.math("SUBTRACT", y, py)), 2.0)))
            c = n.mix(n.math("MULTIPLY", n.step(k, k * 0.75, q), n.step(0, 0.1, z)), c, rgb(255, 255, 255))
        return c, 0.06, 0.0, 0.0, 0.0
    return make


MATERIALS["dark"] = lambda n: flat(n, rgb(24, 14, 24), 0.7, 0, 0.1)
MATERIALS["pupil"] = lambda n: (n.mix(n.step(0.2, -0.75, n.axis(n.lp, 1)), rgb(16, 10, 34), rgb(52, 34, 112)), 0.04, 0.0, 0.0, 0.0)
MATERIALS["glint"] = lambda n: flat(n, rgb(255, 255, 255), 0.12, 0, 0.0)
ALL = []


def critter(build):
    ALL.append(build)
    return build


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for build in ALL:
        if not want or build.__name__ in want:
            build()
