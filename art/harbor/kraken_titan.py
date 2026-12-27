"""Голова Кракена для боя: пасть с зубами, брови, мантия, плавники, борода из щупалец, язык.

Вся на костях, поэтому в игре (client/KrakenHead) она дышит, рычит, хмурится и болтает бородой.
Ноль — середина люка на уровне воды, лицо в −Z. Под стеклом живёт прежняя kraken_head (kraken.py).
Три сетки на одних костях: KrakenTitan с текстурой, KrakenTitanGlow (пятна и жилы) и
KrakenTitanThroat (глотка): последние две в игре неоновые.
Глаза kraken_eye с веками ставит игра в точки EYE и ведёт их за костью Skull.

Запуск: blender -b --factory-startup --python art/harbor/kraken_titan.py
"""

import math
import os
import sys
import time

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit  # noqa: E402
import listing  # noqa: E402
import numpy as np  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
from harborkit import HERE, MATERIALS, TO_BLENDER, Model, Vector, flat, polyp, rgb  # noqa: E402
import kraken  # noqa: E402
from kraken import fast, fill, smooth  # noqa: E402

TAU = math.tau
BACK = TO_BLENDER.transposed()
EYE = Vector((4.3, 6.9, -5.5))  # правый глаз; левый зеркально
LOOK = Vector((0.26, 0.04, -1)).normalized()
MOUTH = Vector((0, 1.3, -7.5))
MW, MH = 4.1, 2.35  # полуоси пасти
BEARD = [(1.5, -1.9, 1.0), (3.7, -1.5, 1.15), (5.7, 0.2, 0.95)]  # x, y, толщина

BONES = {  # имя: (точка, родитель)
    "Skull": ((0, 0, 1), None),
    "Mantle1": ((0, 9.5, 2.2), "Skull"),
    "Mantle2": ((0, 14.5, 4.4), "Mantle1"),
    "Mantle3": ((0, 18.8, 7.6), "Mantle2"),
    "BulgeL": ((-4.6, 13, 3.6), "Mantle1"),
    "BulgeR": ((4.6, 13, 3.6), "Mantle1"),
    "BrowL": ((-4.4, 10.0, -6.2), "Skull"),
    "BrowR": ((4.4, 10.0, -6.2), "Skull"),
    "JawTop": ((0, 3.6, -7.4), "Skull"),
    "JawLow": ((0, -0.8, -5.5), "Skull"),
    "CheekL": ((-5.0, 1.8, -6.0), "Skull"),
    "CheekR": ((5.0, 1.8, -6.0), "Skull"),
    "Tongue1": ((0, 0.3, -2.0), "JawLow"),
    "Tongue2": ((0, 0.2, -4.6), "Tongue1"),
    "Tongue3": ((0, 0.0, -6.6), "Tongue2"),
}
for s, n in ((-1, "L"), (1, "R")):
    BONES[f"Fin{n}1"] = ((s * 6.0, 9.6, 1.4), "Mantle1")
    BONES[f"Fin{n}2"] = ((s * 9.4, 11.4, 3.4), f"Fin{n}1")


def beard_path(k, s):
    """Ус бороды: из-под губы вперёд и вниз, кончик загнут вверх и наружу."""
    x, y, w = BEARD[k]
    p, d, out = Vector((s * x, y, -6.6 + 0.32 * x)), Vector((s * 0.12 * x, -0.5, -0.8)).normalized(), []
    long, steps = 9.4 - 0.9 * k, 14
    for i in range(steps + 1):
        t = i / steps
        out.append((p.copy(), w * (1 - t) ** 0.85 * 0.92 + 0.07))
        pitch = -0.95 - 0.55 * math.sin(t * 3.1) + 2.9 * t ** 2.4
        yaw = s * (0.12 * x + 0.5 * t)
        d = Vector((math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)))
        p = p + d * long / steps
    return out


for k in range(3):
    for s, n in ((-1, "L"), (1, "R")):
        path = beard_path(k, s)
        last = "JawLow" if k < 2 else "Skull"
        for j, i in enumerate((0, 4, 8, 11)):
            name = f"Beard{n}{k + 1}{'abcd'[j]}"
            BONES[name] = (tuple(path[i][0]), last)
            last = name
NAMES = list(BONES)
# Сетка → сторона её текстуры. Лицо бывает во весь экран, ему больше всех.
SHEETS = {"KrakenTitanFace": 4096, "KrakenTitan": 2048, "KrakenTitanParts": 2048}


def titan_skin(n):
    """Кожа как у щупалец; третья координата lp — где она собрана в складки: у глаз, бровей и пасти."""
    return kraken.kraken_skin(n, n.axis(n.lp, 2))


def maw(n):
    """lp = (глубина 0..1, угол, 0): мокрая красная плоть с поперечными рубцами, к глотке чернеет."""
    d = n.axis(n.lp, 0)
    f = n.noise(n.pos, 1.4, 4)
    ridge = n.step(-0.3, 0.8, n.math("SINE", n.math("MULTIPLY", d, 40.0)))
    c = n.mix(f, rgb(150, 18, 52), rgb(210, 52, 84))
    c = n.mix(n.math("MULTIPLY", ridge, 0.45), c, rgb(86, 6, 34))
    c = n.mix(n.step(0.35, 1.0, d), c, rgb(26, 2, 16))
    return c, 0.12, 0.0, ridge, 0.1


def tooth(n):
    t = n.axis(n.lp, 2)
    f = n.noise(n.pos, 2.4, 4)
    c = n.mix(n.step(0.0, 0.55, t), rgb(140, 92, 60), rgb(238, 222, 176))
    c = n.mix(n.step(0.6, 1.0, t), c, rgb(255, 252, 236))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.75, f), 0.35), c, rgb(150, 110, 70))
    return c, 0.18, 0.0, f, 0.03


def scar(n):
    """Заросший рубец: светлая натянутая кожа с поперечными стяжками."""
    f = n.noise(n.pos, 3.0, 4)
    band = n.step(-0.2, 0.9, n.math("SINE", n.math("ADD", n.math("MULTIPLY", n.height(), 26.0), n.math("MULTIPLY", f, 8.0))))
    c = n.mix(f, rgb(150, 60, 130), rgb(232, 150, 186))
    return n.mix(n.math("MULTIPLY", band, 0.5), c, rgb(112, 34, 104)), 0.22, 0.0, band, 0.06


MATERIALS.update({
    "t_skin": titan_skin,
    "t_maw": maw,
    "t_tooth": tooth,
    "t_horn": lambda n: polyp(n, rgb(28, 18, 66), rgb(120, 236, 240), rgb(12, 8, 34), 1.7),
    "t_web": lambda n: polyp(n, rgb(66, 30, 140), rgb(236, 96, 190), rgb(30, 14, 84), 1.1),
    "t_scar": scar,
    "t_tongue": lambda n: polyp(n, rgb(190, 40, 96), rgb(255, 120, 160), rgb(120, 16, 60), 1.6),
    "t_rust": lambda n: flat(n, rgb(120, 72, 48), 0.6, 0.6, 0.6),
})


def segment(p, a, b):
    t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
    return (p - a - (b - a) * t).length


def field(p):
    """Вес костей у точки кожи: всё, что не взяли подвижные места, делят череп и мантия."""
    x, y, z = p
    w = {}
    side = "R" if x > 0 else "L"
    q = Vector((abs(x), y, z))
    brow = segment(q, Vector((7.4, 10.8, -4.4)), Vector((1.4, 8.3, -8.0)))
    w["Brow" + side] = 0.95 * smooth(3.0, 0.9, brow) * smooth(-0.4, 1.2, abs(x))
    if z < -2.5:
        front = smooth(-2.5, -5.5, z)
        off = Vector((x / MW, (y - MOUTH.y) / MH))
        r = off.length
        near = smooth(2.5, 1.05, r) * front
        up = off.y / max(r, 0.01)
        w["JawTop"] = near * max(0, up) * 0.85
        w["JawLow"] = near * max(0, -up) * 0.95
        w["Cheek" + side] = near * (1 - abs(up)) * 0.9
        if y < -1:
            w["JawLow"] = max(w["JawLow"], front * smooth(-5.5, -1.5, y) * smooth(6.5, 3, abs(x)) * 0.8)
    if y > 8 and z > -3:
        w["Bulge" + side] = 0.62 * smooth(1.2, 5.2, abs(x)) * smooth(7.5, 11, y) * smooth(18.5, 14.5, y)
    total = sum(w.values())
    if total > 0.97:
        w = {k: v * 0.97 / total for k, v in w.items()}
        total = 0.97
    rest = 1 - total
    back = y + 0.25 * max(0, z - 3)
    m1, m2, m3 = smooth(7.5, 11.5, back), smooth(12, 16.5, back), smooth(17, 21, back)
    for name, v in (("Skull", 1 - m1), ("Mantle1", m1 - m2), ("Mantle2", m2 - m3), ("Mantle3", m3)):
        w[name] = w.get(name, 0) + v * rest
    return w


class Titan(Model):
    """over — чьи веса у детали: номер (слой tint) → готовый словарь костей; −1 — считать по месту."""

    def __init__(self, *args, **kw):
        super().__init__(*args, **kw)
        self.over = []

    def _fill(self, a, flat_=None):
        return fill(a, flat_)

    def own(self, weights):
        self.over.append(weights)
        return float(len(self.over) - 1)

    def at(self, p):
        return self.own(field(Vector(p)))

    def finish(self, glow, throat):
        me = bpy.data.meshes.new("KrakenTitan")
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new("KrakenTitan", me)
        scene = bpy.context.scene
        scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        me.set_sharp_from_angle(angle=math.radians(55))
        shaders = {}
        for mat in self.mats:
            shaders[mat] = self._material(mat)
            me.materials.append(shaders[mat]["mat"])
        if os.environ.get("LOOK"):
            for s in shaders.values():
                for key, socket in (("color", "Base Color"), ("rough", "Roughness"), ("metal", "Metallic")):
                    v = s[key]
                    s["n"].put(s["bsdf"].inputs[socket], (v, v, v, 1) if socket == "Base Color" and isinstance(v, float) else v)
                s["tree"].links.new(s["bsdf"].outputs[0], s["out"].inputs[0])
            return
        sheets = self.split(obj)
        scene.render.engine = "CYCLES"
        start = time.time()
        name = self.name
        for o in sheets:
            for other in sheets:
                other.select_set(other == o)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            o.data.uv_layers.new(name="UVMap") if not o.data.uv_layers else None
            bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003, margin_method="FRACTION")
            # Плотнее: острова входят друг в друга, пустого места на листе меньше.
            bpy.ops.uv.select_all(action="SELECT")
            bpy.ops.uv.average_islands_scale()
            bpy.ops.uv.pack_islands(rotate=True, margin=0.002, margin_method="FRACTION", shape_method="CONCAVE")
            bpy.ops.object.mode_set(mode="OBJECT")
            self.tex = SHEETS[o.name]
            print(o.name, "точек на студ:", round(self.density(o)), "граней", len(o.data.polygons), flush=True)
        if os.environ.get("UV"):
            sys.exit()
        for o in sheets:
            for other in sheets:
                other.select_set(other == o)
            bpy.context.view_layer.objects.active = o
            self.name = f"{name}_{o.name[len('KrakenTitan'):].lower() or 'body'}"
            maps, self.tex = {}, SHEETS[o.name]
            for kind, samples in (("color", 4), ("rough", 1), ("metal", 1), ("normal", 8), ("ao", 32)):
                fast()
                maps[kind] = self._bake(kind, samples, shaders)
                if kind != "color":
                    maps[kind] = maps[kind].astype(np.float16)  # вдвое меньше памяти
                print(o.name, kind, round(time.time() - start), "с", flush=True)
            maps["color"][..., :3] *= 0.4 + 0.6 * np.clip(maps.pop("ao")[..., :1] * 1.08, 0, 1)
            maps["color"] = maps["color"].astype(np.float16)
            self.done = getattr(self, "done", []) + [(o, maps)]
        for o, maps in self.done:
            self.name = f"{name}_{o.name[len('KrakenTitan'):].lower() or 'body'}"
            self.tex = SHEETS[o.name]
            self._final(o, maps)
            if self.two_faces:
                self._double(o)
            else:
                self.smooth_seam(o)
        self.name = name
        obj = sheets[0]
        whole = []
        for o in sheets:
            own = np.empty(len(o.data.vertices), np.float32)
            o.data.attributes["tint"].data.foreach_get("value", own)
            whole.append((o, own))
        whole += [self.plain(*x) for x in (glow, throat)]
        rig = bpy.data.objects.new("KrakenTitanRig", bpy.data.armatures.new("KrakenTitanRig"))
        scene.collection.objects.link(rig)
        for o, ids in whole:
            for name in NAMES:
                o.vertex_groups.new(name=name)
            for v in o.data.vertices:
                w = field(BACK @ v.co) if ids[v.index] < 0 else self.over[round(ids[v.index])]
                best = sorted(w.items(), key=lambda kv: -kv[1])[:4]
                total = sum(k[1] for k in best)
                for bone, value in best:
                    if value / total > 0.01:
                        o.vertex_groups[bone].add([v.index], value / total, "REPLACE")
            for name in ("lp", "tint", "sheet", "seam"):
                if name in o.data.attributes:
                    o.data.attributes.remove(o.data.attributes[name])
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (at, parent) in BONES.items():
            b = rig.data.edit_bones.new(name)
            b.head = TO_BLENDER @ Vector(at)
            b.tail = b.head + Vector((0, 0, 1))
            if parent:
                b.parent = rig.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        for o, _ in whole:
            o.parent = rig
            o.modifiers.new("Armature", "ARMATURE").object = rig
        bpy.ops.object.select_all(action="DESELECT")
        for o in [o for o, _ in whole] + [rig]:
            o.select_set(True)
        path = os.path.join(os.environ.get("OUT") or os.path.join(HERE, "models"), "kraken_titan.glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                                  export_image_format="JPEG", export_image_quality=86)
        tris, co = {}, []
        for o, _ in whole:
            o.data.calc_loop_triangles()
            tris[o.name] = len(o.data.loop_triangles)
            co += [BACK @ v.co for v in o.data.vertices]
        co = np.array(co)
        lo, hi = co.min(0), co.max(0)
        listing.register(self.name, {
            "category": self.category,
            "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2],
            "triangles": sum(tris.values()),
        })
        print("ГОТОВО", self.name, tris, lo, hi, os.path.getsize(path) // 1024, "КБ", flush=True)
        self.obj, self.rig = obj, rig

    def split(self, obj):
        """Режет голову на три сетки, у каждой своя текстура: лицо крупнее всех, оно бывает во весь экран."""
        me = obj.data
        me.name = obj.name = "Whole"
        skins = {i for i, m in enumerate(self.mats) if m == "t_skin"}
        near = {i for i, m in enumerate(self.mats) if m == "t_scar"}
        own = [d.value for d in me.attributes["tint"].data]
        kind = me.attributes.new("sheet", "INT", "FACE")
        for p in me.polygons:
            c = BACK @ p.center
            front = c.z < -3.0 and -3.6 < c.y < 12.6 and abs(c.x) < 8.6
            beard = p.material_index in skins and own[p.vertices[0]] >= 0 and c.y < -1.6
            kind.data[p.index].value = 0 if p.material_index in near or (front and p.material_index in skins and not beard) else 1 if p.material_index in skins and not beard else 2
        seam = me.attributes.new("seam", "FLOAT_VECTOR", "CORNER")
        for i, n in enumerate(me.corner_normals):
            seam.data[i].vector = n.vector
        made = []
        for k, name in enumerate(SHEETS):
            part = me.copy()
            part.name = name
            bm = bmesh.new()
            bm.from_mesh(part)
            layer = bm.faces.layers.int["sheet"]
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != k], context="FACES")
            bm.to_mesh(part)
            bm.free()
            o = bpy.data.objects.new(name, part)
            bpy.context.scene.collection.objects.link(o)
            made.append(o)
        bpy.data.objects.remove(obj)
        return made

    def smooth_seam(self, o):
        """На стыке сеток нормали те же, что у целой головы: шва не видно."""
        o.data.normals_split_custom_set([tuple(d.vector) for d in o.data.attributes["seam"].data])

    def density(self, o):
        area = sum(p.area for p in o.data.polygons)
        uv = o.data.uv_layers.active.data
        used = 0
        for p in o.data.polygons:
            q = [uv[i].uv for i in p.loop_indices]
            used += abs(sum(a.x * b.y - b.x * a.y for a, b in zip(q, q[1:] + q[:1]))) / 2
        return math.sqrt(used / area) * self.tex

    def plain(self, name, color, verts, faces, ids):
        me = bpy.data.meshes.new(name)
        me.from_pydata([TO_BLENDER @ Vector(v) for v in verts], [], faces)
        for p in me.polygons:
            p.use_smooth = True
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        b = mat.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = color
        b.inputs["Emission Color"].default_value = color
        b.inputs["Emission Strength"].default_value = 2.5
        me.materials.append(mat)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o, ids


def outward(verts, faces, center):
    """Грани наружу от center."""
    out = []
    for f in faces:
        a, b, c = (verts[i] for i in f[:3])
        out.append(f if (b - a).cross(c - b).dot(a - center) > 0 else tuple(reversed(f)))
    return out


def kraken_titan():
    m = Titan("sea", "kraken_titan", 2048, seed=177, bevel=0.05)
    r = m.rng
    # Тело --------------------------------------------------------------------------------
    blobs = [
        ((0, -3.5, 1.6), (7.6, 7.0, 7.0)),
        ((0, 4.4, -0.4), (6.7, 5.6, 6.0)),
        ((0, 0.9, -2.7), (5.9, 4.7, 5.2)),  # морда
        ((0, 11.2, 2.9), (6.2, 5.6, 6.0)),
        ((0, 15.0, 4.7), (5.6, 5.2, 5.2)),
        ((0, 8.9, -5.4), (1.5, 1.6, 2.2)),  # переносица
    ]
    tubes = [[(Vector((0, 17, 5.6)), 4.3), (Vector((0, 20, 8.0)), 2.7), (Vector((0, 22, 10.6)), 1.2), (Vector((0, 22.6, 12.4)), 0.45)]]
    for s in (-1, 1):
        e, look = Vector((s * EYE.x, EYE.y, EYE.z)), Vector((s * LOOK.x, LOOK.y, LOOK.z))
        blobs.append((e - look * 2.0, (3.1, 3.0, 2.9)))
        # Тяжёлая бровь: от виска вниз к переносице — взгляд исподлобья.
        tubes.append([(Vector((s * 7.7, 11.2, -3.4)), 0.8), (Vector((s * 5.4, 10.9, -6.4)), 1.25), (Vector((s * 1.5, 8.5, -8.1)), 0.95)])
        # Скула и складка от глаза к углу пасти.
        tubes.append([(Vector((s * 6.4, 4.6, -3.6)), 1.3), (Vector((s * 5.3, 2.2, -5.4)), 1.3), (Vector((s * 4.7, -0.9, -5.6)), 1.0)])
        for k in range(3):  # жилы мантии
            a = s * (0.55 + 0.5 * k)
            tubes.append([(Vector((math.sin(a) * 5.4, 9.5, 2.6 - math.cos(a) * 5.4)), 0.8), (Vector((math.sin(a) * 5.4, 14.5, 4.6 - math.cos(a) * 5.0)), 0.85), (Vector((math.sin(a) * 2.9, 19.0, 7.0 - math.cos(a) * 2.2)), 0.5)])
    m.fuse("t_skin", blobs, tubes, 0.3, 4, 9000)

    def near(p):
        """Ближайшая точка поверхности и нормаль."""
        m.bm.faces.ensure_lookup_table()
        at, nrm, _, _ = BVHTree.FromBMesh(m.bm).find_nearest(TO_BLENDER @ Vector(p))
        return BACK @ at, BACK @ nrm

    def surf(x, y):
        try:
            return m.surface((x, y, -40), (0, 0, 1))
        except TypeError:  # луч прошёл мимо: берём ближайшее место
            return near((x, y, -3))

    # Губы: по поверхности морды, потом дыра и глотка.
    lip = []
    for i in range(28):
        a = i / 28 * TAU
        k = 1 + 0.05 * math.sin(a * 5)
        p, _ = surf(math.cos(a) * MW * k, MOUTH.y + math.sin(a) * MH * k + 0.35 * abs(math.cos(a)) ** 3)
        lip.append(p + Vector((0, 0, 0.1)))
    m.bm.faces.ensure_lookup_table()
    dead = []
    for f in m.bm.faces:
        c = BACK @ f.calc_center_median()
        if c.z < -3 and ((c.x / MW) ** 2 + ((c.y - MOUTH.y) / MH) ** 2) < 1.04:
            dead.append(f)
    bmesh.ops.delete(m.bm, geom=dead, context="FACES")
    for v in m.bm.verts:
        p = BACK @ v.co
        q = Vector((abs(p.x), p.y, p.z))
        eye = (q - EYE).length
        shade = max(1.0 * smooth(5.2, 2.6, eye), 0.35 * smooth(2.6, 1.0, segment(q, Vector((7.4, 10.8, -4.4)), Vector((1.4, 8.3, -8.0)))), 0.85 * smooth(2.2, 0.6, segment(q, Vector((5.0, 9.5, -7.0)), Vector((1.4, 7.6, -8.6)))))
        r2 = math.hypot(p.x / MW, (p.y - MOUTH.y) / MH)
        if p.z < -3:
            shade = max(shade, 0.85 * smooth(1.75, 1.05, r2))
        belly = 0.62 * smooth(0.5, -2.5, p.y) * smooth(-1, -5, p.z)
        v[m.lp] = Vector((9 + 1.1 * p.y, belly, shade))
        v[m.tint] = -1

    def lips(p):
        return m.own(field(p))

    # Сама губа — валик, каждое кольцо едет за своим местом.
    seg = 9
    verts, local, faces, ids = [], [], [], []
    for i, p in enumerate(lip):
        a = i / len(lip) * TAU
        out = Vector((math.cos(a), math.sin(a) * 0.8, 0)).normalized()
        w = 0.52 + 0.1 * math.sin(i * 2.1) + 0.12 * (i % 3 == 0)
        for k in range(seg):
            b = k / seg * TAU
            verts.append(p + out * math.cos(b) * w + Vector((0, 0, math.sin(b) * w)))
            local.append((4, 0.5, 0.62 + 0.3 * math.sin(i * 2.1)))
        ids += [lips(p)] * seg
    n = len(lip)
    for i in range(n):
        for k in range(seg):
            f = (i * seg + k, i * seg + (k + 1) % seg, ((i + 1) % n) * seg + (k + 1) % seg, ((i + 1) % n) * seg + k)
            c = lip[i]
            u, v2, w2 = (verts[j] for j in f[:3])
            faces.append(f if (v2 - u).cross(w2 - v2).dot(u - c) > 0 else tuple(reversed(f)))
    for bv, t in zip(m.add(verts, faces, "t_skin", local, 0), ids):
        bv[m.tint] = t
    # Глотка: кольца внутрь.
    verts, local, faces, ids = [], [], [], []
    deep = [(0.0, 1.0), (0.12, 1.02), (0.3, 0.96), (0.5, 0.82), (0.72, 0.62), (1.0, 0.34)]
    cols = len(lip)
    for d, k in deep:
        for i, p in enumerate(lip):
            q = Vector((p.x * k, MOUTH.y + (p.y - MOUTH.y) * k, p.z + 0.25 + 6.6 * d))
            verts.append(q)
            local.append((d, 0, 0))
            w = dict(field(p))
            ids.append(m.own({b: v * (1 - d) + (d if b == "Skull" else 0) for b, v in {"Skull": 0, **w}.items()}))
    for j in range(len(deep) - 1):
        for i in range(cols):
            q = (i + 1) % cols
            faces.append((j * cols + i, j * cols + q, (j + 1) * cols + q, (j + 1) * cols + i))
    faces = [tuple(reversed(f)) for f in outward(verts, faces, Vector((0, MOUTH.y, -4)))]
    for bv, t in zip(m.add(verts, faces, "t_maw", local, 0), ids):
        bv[m.tint] = t
    ring = verts[-cols:]
    throat = ("KrakenTitanThroat", rgb(255, 120, 30), [Vector((0, MOUTH.y, ring[0].z - 0.3))] + ring,
              [(0, 1 + i, 1 + (i + 1) % cols) for i in range(cols)], [m.own({"Skull": 1.0})] * (cols + 1))
    a, b, c = (throat[2][i] for i in throat[3][0])
    if (b - a).cross(c - b).z > 0:
        throat = (*throat[:3], [tuple(reversed(f)) for f in throat[3]], throat[4])
    # Зубы: наружный ряд — клыки разной длины, внутри второй ряд мельче.
    for row, (count, k, depth, long) in enumerate(((11, 0.97, -0.55, 1.95), (9, 0.76, 1.2, 1.1))):
        for up in (1, -1):
            for i in range(count):
                u = (i + 0.5) / count * 2 - 1
                x = u * MW * k * 0.93
                y = MOUTH.y + up * MH * k * math.sqrt(max(0.02, 1 - u * u)) * 1.03
                p, _ = surf(max(-MW * 1.25, min(MW * 1.25, x * 1.3)), MOUTH.y + up * MH * 1.6)
                base = Vector((x, y, min(p.z + 0.5, -5.0) + depth))
                fang = 1.5 if row == 0 and i in ((2, 8) if up > 0 else (1, 9)) else r.uniform(0.62, 1.0)
                h = long * fang * (0.75 + 0.35 * math.sqrt(max(0, 1 - u * u)))
                tip = Vector((-u * 0.32 + r.uniform(-0.1, 0.1), -up, -0.24 + r.uniform(-0.1, 0.1))).normalized()
                w = 0.3 + 0.16 * h
                t = m.own({("JawTop" if up > 0 else "JawLow"): 0.88, "Skull": 0.12}) if abs(u) < 0.75 else m.own(field(Vector((x, y, -7.6))))
                m.tube([base - tip * 0.12, base + tip * h * 0.45 + Vector((0, 0, -0.1 * h)), base + tip * h * 0.8 + Vector((0, 0, -0.06 * h)), base + tip * h],
                       [w * 0.86, w * 0.74, w * 0.36, w * 0.05], "t_tooth", 10, tint=t)
    # Язык.
    pts = [Vector((0, 0.1, -1.4)), Vector((0, 0.35, -3)), Vector((0, 0.3, -4.6)), Vector((0, 0.05, -6.0)), Vector((0, -0.05, -7.2)), Vector((0, 0.25, -8.3))]
    tongue = [("Tongue1", 1.0), ("Tongue1", 0.6), ("Tongue2", 0.8), ("Tongue3", 0.6), ("Tongue3", 1.0), ("Tongue3", 1.0)]
    up = {"Tongue1": "Tongue2", "Tongue2": "Tongue3", "Tongue3": "Tongue2"}
    before = len(m.bm.verts)
    m.tube(pts, [1.25, 1.35, 1.25, 1.0, 0.65, 0.12], "t_tongue", 12, tint=0)
    m.bm.verts.ensure_lookup_table()
    for i, v in enumerate(m.bm.verts[before:]):
        name, w = tongue[min(5, i // 12)]
        v[m.tint] = m.own({name: w, up[name]: 1 - w} if w < 1 else {name: 1.0})
        q = BACK @ v.co
        q.y = 0.2 + (q.y - 0.2) * 0.5  # плоский
        v.co = TO_BLENDER @ q
    # Борода ------------------------------------------------------------------------------
    for k in range(3):
        for s, side in ((-1, "L"), (1, "R")):
            path = beard_path(k, s)
            before = len(m.bm.verts)
            m.tube([p for p, _ in path], [w for _, w in path], "t_skin", 9, tint=0)
            m.bm.verts.ensure_lookup_table()
            marks = [0, 4, 8, 11]
            for i, v in enumerate(m.bm.verts[before:]):
                j = min(len(path) - 1, i // 9)
                w = {}
                for b in range(4):
                    a, z = marks[b], marks[b + 1] if b < 3 else 15
                    inn = smooth(a - 2, a + 2, j) if b else 1
                    out = smooth(z - 2, z + 2, j) if b < 3 else 0
                    if inn - out > 0.01:
                        w[f"Beard{side}{k + 1}{'abcd'[b]}"] = inn - out
                if j == 0:
                    w = dict(field(path[0][0]))
                v[m.tint] = m.own(w)
                inner = (BACK @ v.co - path[j][0]).normalized().dot(Vector((0, -0.4, 1)).normalized())
                v[m.lp] = Vector((18 + 2 * j, max(0, inner), 0.1))
            for j in range(1, 12, 2):  # присоски и шипы
                p, w = path[j]
                d = (path[j + 1][0] - path[j - 1][0]).normalized()
                b = (Vector((0, -0.4, 1)) - d * d.dot(Vector((0, -0.4, 1)))).normalized()
                t = m.own({f"Beard{side}{k + 1}{'abcd'[max(i for i, q in enumerate(marks) if q <= j)]}": 1.0})
                if w > 0.25:
                    m.tube([p + b * w * 0.8, p + b * w * 1.15], [w * 0.5, w * 0.36], "k_sucker", 7, tint=t)
                    m.tube([p - b * w * 0.8, p - b * w * 1.3 + d * w * 0.4, p - b * w * 1.5 + d * w * 1.0], [w * 0.34, w * 0.2, w * 0.03], "t_horn", 5, tint=t)
    # Рога: по бровям, гребень по темени, шипы по бокам мантии ----------------------------
    def horn(p, nrm, h, w, bend, seg=10):
        m.tube([p - nrm * w * 0.5, p + nrm * h * 0.4 + bend * h * 0.06, p + nrm * h * 0.75 + bend * h * 0.26, p + nrm * h * 0.95 + bend * h * 0.6],
               [w, w * 0.72, w * 0.4, w * 0.04], "t_horn", seg, tint=m.at(p))

    rise = Vector((0, 0.75, 0.65)).normalized()
    for s in (-1, 1):
        for x, h in ((7.0, 2.7), (5.7, 2.2), (4.3, 1.6), (2.9, 1.1)):
            line = Vector((7.7, 11.2, -3.4)).lerp(Vector((5.4, 10.9, -6.4)), (7.7 - x) / 2.3) if x > 5.4 else Vector((5.4, 10.9, -6.4)).lerp(Vector((1.5, 8.5, -8.1)), (5.4 - x) / 3.9)
            p, nrm = near((s * line.x, line.y + 1.6, line.z - 0.5))
            horn(p, (nrm + Vector((s * 0.3, 0.6, 0))).normalized(), h, 0.3 + 0.13 * h, rise)
        for y, z, h in ((11.5, 3, 1.4), (14.2, 4.4, 1.7), (17, 6, 1.3)):
            p, nrm = m.surface((s * 20, y, z), (-s, 0, 0))
            horn(p, nrm, h, 0.42, rise, 9)
    for y0, h in ((12.5, 1.5), (14.8, 2.1), (17.2, 2.4), (19.4, 1.9), (21.0, 1.2)):
        p, nrm = m.surface((0, y0 + 6, -8 + (y0 - 12) * 0.9), Vector((0, -0.62, 1)))
        horn(p, nrm, h, 0.28 + 0.12 * h, rise)
    # Плавники: перепонка на трёх спицах --------------------------------------------------
    for s, side in ((-1, "L"), (1, "R")):
        root = [Vector((s * 5.6, y, z)) for y, z in ((7.6, 0.6), (9.6, 1.2), (11.6, 2.2), (13.2, 3.2))]
        tips = [Vector((s * 9.4, 6.4, 3.4)), Vector((s * 12.4, 10.2, 4.8)), Vector((s * 12.2, 14.4, 6.2)), Vector((s * 8.8, 17.4, 7.0))]
        grid = []
        for i in range(10):
            u = i / 9 * 3
            j = min(2, int(u))
            f = u - j
            a, b = root[j].lerp(root[j + 1], f), tips[j].lerp(tips[j + 1], f)
            cut = 1 - 0.24 * math.sin(f * math.pi)  # край перепонки провисает между спицами
            grid.append([a.lerp(b, k / 5 * cut) + Vector((0, 0, 0.35 * math.sin(k / 5 * math.pi))) for k in range(6)])
        before = len(m.bm.verts)
        m.sheet(grid, "t_web")
        m.bm.verts.ensure_lookup_table()

        def fin(q):
            t = smooth(5.6, 11.5, abs(q.x))
            return {f"Fin{side}1": (1 - t) * smooth(5.2, 6.8, abs(q.x)) + 0.001, f"Fin{side}2": t, "Mantle1": smooth(6.8, 5.2, abs(q.x)) * (1 - t)}
        for v in m.bm.verts[before:]:
            q = BACK @ v.co
            v[m.lp] = Vector((q.x, q.y, smooth(6, 12, abs(q.x))))
            v[m.tint] = m.own(fin(q))
        for a, b in zip(root, tips):
            mid = a.lerp(b, 0.5) + Vector((0, 0, 0.35))
            before = len(m.bm.verts)
            m.tube([a, mid, b, b + (b - a) * 0.12], [0.42, 0.3, 0.16, 0.02], "t_horn", 6, tint=0)
            m.bm.verts.ensure_lookup_table()
            for v in m.bm.verts[before:]:
                v[m.tint] = m.own(fin(BACK @ v.co))
    # Шрамы через бровь и морду, ракушки, обломок старого гарпуна --------------------------
    for a, b, z in (((5.7, 12.2), (3.4, 9.0), -8.0), ((4.9, 12.0), (2.7, 8.8), -8.4)):
        pts = []
        for i in range(7):
            x, y = a[0] + (b[0] - a[0]) * i / 6, a[1] + (b[1] - a[1]) * i / 6
            p, nrm = near((x, y, z))
            pts.append(p + nrm * 0.02)
        before = len(m.bm.verts)
        m.tube(pts, [0.02, 0.1, 0.17, 0.2, 0.16, 0.1, 0.02], "t_scar", 8, tint=0)
        m.bm.verts.ensure_lookup_table()
        for i, v in enumerate(m.bm.verts[before:]):
            v[m.tint] = m.at(pts[min(6, i // 8)])
    for x, y in ((6.0, 1.2), (-5.7, -1.4), (-6.2, 6.4), (2.6, 14.2), (-3.8, 13.0), (5.4, 13.6)):
        for j in range(4):
            p, nrm = surf(x + r.uniform(-0.8, 0.8), y + r.uniform(-0.8, 0.8))
            w = r.uniform(0.25, 0.5)
            m.tube([p - nrm * 0.1, p + nrm * w * 0.6, p + nrm * w * 1.05, p + nrm * w * 0.7], [w, w * 0.74, w * 0.46, w * 0.3], "k_barnacle", 9, tint=m.at(p))
    p, nrm = surf(-3.2, 14.6)
    t = m.at(p)
    way = (nrm + Vector((-0.35, 0.5, 0))).normalized()
    m.tube([p - way * 0.5, p + way * 3.4], [0.17, 0.17], "t_rust", 7, tint=t)
    m.tube([p + way * 3.3, p + way * 3.5, p + way * 3.9], [0.3, 0.3, 0.1], "t_rust", 7, tint=t)
    # Свет: бугорки рядами по мантии и бокам, жилы ----------------------------------------
    gv, gf, gi = [], [], []

    def dome(p, nrm, size):
        side = nrm.cross(Vector((0, 1, 0.01))).normalized()
        up = side.cross(nrm)
        base, own = len(gv), m.at(p)
        for k, h in ((1.0, -0.15), (0.7, 0.3)):
            for i in range(12):
                a = i / 12 * TAU
                gv.append(p + (side * math.cos(a) + up * math.sin(a)) * size * k + nrm * size * h)
        gv.append(p + nrm * size * 0.45)
        fs = []
        for i in range(12):
            j = (i + 1) % 12
            fs += [(base + i, base + j, base + 12 + j, base + 12 + i), (base + 12 + i, base + 12 + j, base + 24)]
        gf.extend(outward(gv, fs, p - nrm * size))
        gi.extend([own] * 25)

    for s in (-1, 1):
        for k in range(3):
            for j in range(8):
                a = s * (0.3 + 0.5 * k + 0.12 * math.sin(j * 1.7))
                y = 9.6 + j * 1.35
                o = Vector((math.sin(a) * 30, y, 4 - math.cos(a) * 30))
                p, nrm = m.surface(o, Vector((0, y, 4.0)) - o)
                if (Vector((abs(p.x), p.y, p.z)) - EYE).length > 3.6:
                    dome(p, nrm, (0.42 - 0.03 * j) * (1.1 if (j + k) % 2 else 0.7))
        for x, y, w in ((6.6, 3.6, 0.34), (6.9, 5.0, 0.26), (6.5, 2.2, 0.24), (5.2, -1.6, 0.3), (2.2, 5.0, 0.2), (2.9, 4.6, 0.26), (1.4, 5.3, 0.16)):
            p, nrm = surf(s * min(x, 6.2), y)
            dome(p, nrm, w)
    glow = ("KrakenTitanGlow", rgb(80, 240, 255), gv, gf, gi)
    m.finish(glow, throat)
    return m


def pictures(m):
    """Кадры: в покое и с раскрытой пастью."""
    from harborkit import camera, studio
    studio(24)
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 900, 900
    ball = []
    for s in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=2, location=TO_BLENDER @ Vector((s * EYE.x, EYE.y, EYE.z)))
        o = bpy.context.object
        mat = bpy.data.materials.new("eye")
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = rgb(255, 190, 60)
        o.data.materials.append(mat)
        ball.append(o)

    def move(name, v):
        b = m.rig.pose.bones[name]
        b.location = b.bone.matrix_local.to_3x3().inverted() @ (TO_BLENDER @ Vector(v))

    for shot, pose in (("rest", {}), ("roar", {"JawLow": (0, -2.6, 0.6), "JawTop": (0, 1.1, 0), "BrowL": (0.5, -0.8, -0.3), "BrowR": (-0.5, -0.8, -0.3), "BulgeL": (-1.4, 0, 0), "BulgeR": (1.4, 0, 0)})):
        for k, v in pose.items():
            move(k, v)
        bpy.context.view_layer.update()
        for view, eye in (("front", (6, 7, -44)), ("side", (-30, 10, -32))):
            if shot == "roar" and view == "side":
                continue
            camera(eye, (0, 7, 0), 42)
            scene.render.filepath = os.path.join(HERE, "renders", f"kraken_titan_{shot}_{view}.jpg")
            bpy.ops.render.render(write_still=True)


def glance():
    """LOOK=папка: быстрый взгляд на кожу без запекания и без записи модели."""
    from harborkit import camera, studio
    kraken_titan()
    studio(20)
    print("считает", fast(), flush=True)
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 1100, 900
    for s in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=2, location=TO_BLENDER @ Vector((s * EYE.x, EYE.y, EYE.z)))
    for name, eye, at, lens in (("near", (5, 6, -26), (0, 5.5, 0), 50), ("far", (-22, 12, -34), (0, 9, 0), 42)):
        camera(eye, at, lens)
        scene.render.filepath = os.path.join(os.environ["LOOK"], f"titan_{name}.jpg")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    glance() if os.environ.get("LOOK") else pictures(kraken_titan())
