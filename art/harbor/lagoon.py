"""Скалы лагуны: лепные блоки в 15–20 тысяч треугольников без своих текстур.

Мелкую фактуру даёт материал Roblox (вариант SeaCliff*, он повторяется и не мылится вблизи),
а тени в трещинах, мох на полках и мокрый низ лежат в цвете вершин.

/opt/homebrew/bin/blender -b -P art/harbor/lagoon.py -- lagoon_cliff_a …
Лицо блока — к −Z. Высоты: y = 0 — вода, у lagoon_falls y = 0 — кромка водопада.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TO_BLENDER = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # y вверх -> z вверх
BACK = TO_BLENDER.transposed()


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --- Шум сразу для всех вершин: по одной это минуты ------------------------------------------


def chance(i, salt=0, wrap=None):
    """Случайные числа 0…1 по целым координатам (N×3). wrap — период, тогда узор повторяется."""
    i = i.astype(np.int64)
    if wrap is not None:
        i = np.mod(i, wrap)
    h = (i[..., 0] * 374761393 + i[..., 1] * 668265263 + i[..., 2] * 2147483647 + salt * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
    return ((h ^ (h >> 15)) & 0xFFFFFF) / 0xFFFFFF


def noise(p, salt=0, wrap=None):
    """Плавный шум −1…1."""
    p = np.asarray(p, dtype=np.float64)
    cell = np.floor(p)
    f = p - cell
    u = f * f * f * (f * (f * 6 - 15) + 10)
    total = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                o = np.array((dx, dy, dz))
                g = np.stack([chance(cell + o, salt + k, wrap) * 2 - 1 for k in range(3)], -1)
                w = np.prod(np.where(o, u, 1 - u), -1)
                total = total + w * np.sum(g * (f - o), -1)
    return total * 1.5


def fractal(p, octaves=4, salt=0, wrap=None, gain=0.5):
    total, amp = 0, 1.0
    for k in range(octaves):
        total = total + noise(np.asarray(p) * 2**k, salt + k * 7, None if wrap is None else np.asarray(wrap) * 2**k) * amp
        amp *= gain
    return total


def cells(p, salt=0, wrap=None):
    """Ячейки Вороного: до ближней, до второй, номер ячейки, место внутри неё."""
    base = np.floor(p)
    d1, d2 = np.full(p.shape[:-1], 9e9), np.full(p.shape[:-1], 9e9)
    best, rel = np.zeros_like(p), np.zeros_like(p)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = base + (dx, dy, dz)
                at = c + 0.08 + 0.84 * np.stack([chance(c, salt + k, wrap) for k in range(3)], -1)
                v = p - at
                d = np.sqrt(np.sum(v * v, -1))
                new = d < d1
                d2 = np.where(new, d1, np.minimum(d2, d))
                d1 = np.where(new, d, d1)
                best = np.where(new[..., None], c, best)
                rel = np.where(new[..., None], v, rel)
    return d1, d2, best, rel


def chips(p, salt=0, wrap=None):
    """Рубленый камень: у каждой ячейки своя высота и свой наклон грани. Второе — щель между ними."""
    d1, d2, c, rel = cells(p, salt, wrap)
    lean = np.stack([chance(c, salt + 11 + k, wrap) - 0.5 for k in range(3)], -1)
    return (chance(c, salt + 5, wrap) - 0.5) + np.sum(rel * lean, -1) * 1.5, d2 - d1


def to_roblox(v):
    return np.stack([v[:, 0], v[:, 2], -v[:, 1]], -1)


def fast():
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for one in prefs.devices:
        one.use = True
    bpy.context.scene.cycles.device = "GPU"


class Rock:
    def __init__(self, name, seed, dip=0.12):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name, self.rng, self.seed, self.dip = name, random.Random(seed), seed * 7.31, dip
        self.bm = bmesh.new()

    def block(self, center, size, turn=0.0, tilt=0.0, jag=0.22):
        """Рубленая глыба: коробка со сбитыми углами."""
        r, tmp = self.rng, bmesh.new()
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    tmp.verts.new([s * (1 - r.uniform(0, jag)) for s in (sx, sy, sz)])
        for _ in range(7):
            p = [r.uniform(-0.7, 0.7) for _ in range(3)]
            p[r.randrange(3)] = r.choice((-1, 1)) * r.uniform(0.95, 1.12)
            tmp.verts.new(p)
        bmesh.ops.convex_hull(tmp, input=tmp.verts[:])
        bmesh.ops.delete(tmp, geom=[v for v in tmp.verts if not v.link_faces], context="VERTS")
        q = Matrix.Rotation(turn, 3, "Y") @ Matrix.Rotation(tilt, 3, "Z")
        tmp.verts.index_update()
        made = []
        for v in tmp.verts:
            p = Vector([v.co[i] * size[i] / 2 for i in range(3)])
            made.append(self.bm.verts.new(TO_BLENDER @ (Vector(center) + q @ p)))
        for f in tmp.faces:
            self.bm.faces.new([made[v.index] for v in f.verts])
        tmp.free()

    def columns(self, x0, x1, low, top, front, back=6.0, count=6, rough=2.2):
        """Стена из столбов разной ширины. front(x) — насколько столб выступает, top(x) — его верх."""
        r, x = self.rng, x0
        while x < x1:
            w = (x1 - x0) / count * r.uniform(0.6, 1.45)
            c, y = x + w / 2, low
            lid = top(c)
            while y < lid - 1:
                h = min(r.uniform(9, 17), lid - y + 0.5)
                # Верхние глыбы отступают: стена не отвесная.
                z = front(c) + r.uniform(-rough, rough) - 3.0 * smooth(low, lid, y + h)
                self.block((c, y + h / 2, (back - z) / 2), (w * 1.3, h * 1.12, back + z), r.uniform(-0.25, 0.25), r.uniform(-0.09, 0.09))
                y += h * 0.93
            x += w * 0.92

    def sculpt(self, voxel=0.42, bite=1.0):
        """Сплав глыб и три слоя сколов: пласты, крупные блоки, мелкие осколки."""
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(me)
        o = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(o)
        self.obj = o
        self._mod("REMESH", mode="VOXEL", voxel_size=voxel)
        self._mod("SMOOTH", factor=0.5, iterations=4)
        me, s = o.data, self.seed
        n = len(me.vertices)
        co, no = np.empty(n * 3, np.float32), np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co), me.vertices.foreach_get("normal", no)
        co, no = co.reshape(-1, 3).astype(np.float64), no.reshape(-1, 3).astype(np.float64)
        p, d = to_roblox(co), to_roblox(no)
        side = 1 - np.abs(d[:, 1])
        y = p[:, 1] + p[:, 0] * self.dip + noise(p * 0.07 + (s, 0, 0)) * 2.4
        # Пласт: твёрдые торчат полкой, мягкие выветрены.
        w = y / 3.1 + noise(np.stack([y * 0.21, 0 * y + s, 0 * y], -1)) * 0.9
        k = np.floor(w)
        f = w - k
        hard = chance(np.stack([k + int(s), 0 * k, 0 * k], -1))
        push = side * (np.minimum(1, f * 7) * np.minimum(1, (1 - f) * 2.2) * (0.35 + 1.1 * hard) - 0.45) * 1.0
        # Блоки: у каждого свой выступ и наклон, между ними щели.
        for i, (size, amp, gap) in enumerate(((0.13, 3.0, 1.2), (0.3, 1.0, 0.4), (0.75, 0.22, 0.08))):
            q = np.stack([p[:, 0] * size + s, y * size * 0.62, p[:, 2] * size], -1)
            q = q + 0.2 * np.stack([noise(q * 1.3, 31 + j) for j in range(3)], -1)
            high, far = chips(q, i * 40)
            push += high * amp - smooth(0.12, 0.0, far) * gap
        push += fractal(p * 0.9 + (0, s, 0), 3) * 0.16
        me.vertices.foreach_set("co", (co + no * (push * bite)[:, None]).ravel().astype(np.float32))
        me.update()
        # Ещё один сплав убирает места, где сколы проткнули друг друга.
        self._mod("REMESH", mode="VOXEL", voxel_size=voxel * 0.9)

    def _mod(self, kind, **values):
        mod = self.obj.modifiers.new("m", kind)
        for k, v in values.items():
            setattr(mod, k, v)
        bpy.context.view_layer.update()
        new = bpy.data.meshes.new_from_object(self.obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        self.obj.modifiers.clear()
        self.obj.data = new

    def finish(self, tris=19000, wet=4.0, water=0.0, moss=0.55, cut=None, view=(0.5, 0.25, -1.3), halves=None):
        o = self.obj
        if cut:  # спина и низ никому не видны
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if cut(BACK @ f.calc_center_median(), BACK @ f.normal)], context="FACES")
            loose = [v for v in bm.verts if not v.link_faces]
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
            bm.to_mesh(o.data)
            bm.free()
        count = sum(len(p.vertices) - 2 for p in o.data.polygons)
        self._mod("DECIMATE", ratio=min(1, tris / count))
        self._mod("TRIANGULATE")
        me = o.data
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(38))
        layer = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        me.color_attributes.active_color = layer
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 48
        fast()
        scene.world = bpy.data.worlds.new("World")
        scene.world.light_settings.distance = 5.0
        m = bpy.data.materials.new("rock")
        m.use_nodes = True
        me.materials.append(m)
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        ao = [c.color[0] for c in layer.data]
        n = len(me.vertices)
        ao = np.array(ao)
        co, no = np.empty(n * 3, np.float32), np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co), me.vertices.foreach_get("normal", no)
        co, no = co.reshape(-1, 3).astype(np.float64), no.reshape(-1, 3).astype(np.float64)
        e = np.empty(len(me.edges) * 2, np.int32)
        me.edges.foreach_get("vertices", e)
        e = e.reshape(-1, 2)
        # Излом: выпуклые кромки светлее, впадины темнее.
        way = co[e[:, 1]] - co[e[:, 0]]
        way /= np.linalg.norm(way, axis=1)[:, None] + 1e-9
        bulge, count = np.zeros(n), np.zeros(n)
        np.add.at(bulge, e[:, 0], -np.sum(way * no[e[:, 0]], 1)), np.add.at(count, e[:, 0], 1)
        np.add.at(bulge, e[:, 1], np.sum(way * no[e[:, 1]], 1)), np.add.at(count, e[:, 1], 1)
        bulge = np.clip(bulge / np.maximum(1, count), -0.35, 0.35)
        p, d, s = to_roblox(co), to_roblox(no), self.seed
        shade = (0.3 + 0.7 * np.clip(ao, 0, 1) ** 1.2) * (1 + bulge * 0.7)
        c = np.tile((0.9, 0.87, 0.81), (n, 1))

        def blend(color, amount):
            return c + (np.array(color) - c) * np.clip(amount, 0, 1)[:, None]

        tone = fractal(p * 0.06 + (s, 9, 0), 3)
        c = blend((0.84, 0.71, 0.54), smooth(0.0, 0.5, tone))
        streak = noise(np.stack([p[:, 0] * 0.55, p[:, 1] * 0.035, p[:, 2] * 0.55 + s], -1))
        c = blend((0.5, 0.5, 0.48), 0.75 * smooth(0.05, 0.45, streak) * smooth(0.6, 0.1, d[:, 1]))
        grown = fractal(p * 0.32 + (3, s, 1), 4)
        c = blend((0.36, 0.5, 0.17), 1.5 * moss * smooth(0.42, 0.8, d[:, 1] + grown * 0.45))
        damp = smooth(wet + 1.5 * tone, wet * 0.35, p[:, 1] - water)
        c = blend((0.3, 0.36, 0.27), 0.8 * damp)
        rgba = np.ones((n, 4), np.float32)
        rgba[:, :3] = np.clip(c * shade[:, None], 0, 1)
        layer.data.foreach_set("color", rgba.ravel())
        # Больше 20 тысяч треугольников в одну сетку Roblox не берёт: большую скалу режем по x.
        for part, side in (("", 0),) if halves is None else (("_a", -1), ("_b", 1)):
            one = o
            if side:
                one = o.copy()
                one.data = me.copy()
                scene.collection.objects.link(one)
                bm = bmesh.new()
                bm.from_mesh(one.data)
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.calc_center_median().x - halves) * side < 0], context="FACES")
                bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
                bm.to_mesh(one.data)
                bm.free()
            bpy.ops.object.select_all(action="DESELECT")
            one.select_set(True)
            bpy.context.view_layer.objects.active = one
            out = os.path.join(HERE, "models", self.name + part + ".glb")
            bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE", export_materials="PLACEHOLDER", export_yup=True)
            lo = [min((BACK @ v.co)[i] for v in one.data.vertices) for i in range(3)]
            hi = [max((BACK @ v.co)[i] for v in one.data.vertices) for i in range(3)]
            self.note(self.name + part, lo, hi)
            print("ROCK", self.name + part, len(one.data.polygons), [round(x, 1) for x in lo], [round(x, 1) for x in hi])
            if side:
                bpy.data.objects.remove(one)
        lo = [min((BACK @ v.co)[i] for v in me.vertices) for i in range(3)]
        hi = [max((BACK @ v.co)[i] for v in me.vertices) for i in range(3)]
        self.picture(m, lo, hi, view)

    def note(self, name, lo, hi):
        """Размер и центр — в общий список моделей (sync.py)."""
        path = os.path.join(HERE, "models", "manifest.json")
        with open(path) as f:
            data = json.load(f)
        data[name] = {
            "category": "lagoon",
            "size": [round(b - a, 3) for a, b in zip(lo, hi)],
            "center": [round((a + b) / 2, 3) for a, b in zip(lo, hi)],
        }
        with open(path, "w") as f:
            json.dump(data, f, indent=1)

    def picture(self, m, lo, hi, view):
        t = m.node_tree
        col = t.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Col"
        skin = os.path.join(HERE, "textures", "cliff_color.png")
        if os.path.exists(skin):
            pos = t.nodes.new("ShaderNodeNewGeometry")
            size = t.nodes.new("ShaderNodeVectorMath")
            size.operation = "SCALE"
            size.inputs["Scale"].default_value = 1 / 16
            t.links.new(pos.outputs["Position"], size.inputs[0])
            tex, nrm = t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(skin)
            high = skin.replace("color", "height")  # остаётся после texture(), в репозитории его нет
            nrm.image = bpy.data.images.load(high if os.path.exists(high) else skin)
            for one in (tex, nrm):
                one.projection, one.projection_blend = "BOX", 0.3
                t.links.new(size.outputs[0], one.inputs[0])
            nrm.image.colorspace_settings.name = "Non-Color"
            mul = t.nodes.new("ShaderNodeMix")
            mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
            mul.inputs[0].default_value = 1
            t.links.new(tex.outputs[0], mul.inputs[6]), t.links.new(col.outputs[0], mul.inputs[7])
            bump = t.nodes.new("ShaderNodeBump")
            bump.inputs["Distance"].default_value = 0.5
            t.links.new(nrm.outputs[0], bump.inputs["Height"])
            t.links.new(bump.outputs[0], t.nodes["Principled BSDF"].inputs["Normal"])
            t.links.new(mul.outputs[2], t.nodes["Principled BSDF"].inputs["Base Color"])
        else:
            t.links.new(col.outputs[0], t.nodes["Principled BSDF"].inputs["Base Color"])
        t.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
        scene = bpy.context.scene
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.4
        sun.rotation_euler = (0.75, 0.25, 0.5)
        scene.collection.objects.link(sun)
        scene.world.use_nodes = True
        scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.65, 0.85, 1)
        mid = Vector([(a + b) / 2 for a, b in zip(lo, hi)])
        size = max(b - a for a, b in zip(lo, hi))
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        at = TO_BLENDER @ (mid + Vector(view).normalized() * size * 1.75)
        cam.location = at
        cam.rotation_euler = (TO_BLENDER @ mid - at).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(cam)
        scene.camera = cam
        scene.cycles.samples = 24
        scene.render.resolution_x = scene.render.resolution_y = 720
        scene.render.image_settings.file_format = "JPEG"
        scene.render.filepath = os.path.join(HERE, "renders", self.name + ".jpg")
        bpy.ops.render.render(write_still=True)


def behind(limit, lid):
    """Спину срезаем только внизу, где за ней порода (Bay, засыпка). Верх закрыт со всех сторон: на
    уступ за скалой можно залезть, и оттуда была видна изнанка."""
    return lambda p, d: p.z > limit and d.z > -0.2 and p.y < lid(p.x) - 11


def lagoon_cliff_a():
    """Стена 46×46 с двумя выступами и нишей."""
    m = Rock("lagoon_cliff_a", 3)
    front = lambda x: 4.5 + 3.5 * math.sin(x * 0.19 + 1.0)
    lid = lambda x: 40 + 5 * math.sin(x * 0.16)
    m.columns(-23, 22, -9, lid, front, count=7)
    m.block((-12, 13, -5), (12, 5, 9), 0.1)
    m.block((9, 25, -3), (13, 4, 9), -0.15)
    for x, s in ((-19, 6), (-3, 8), (6, 5), (17, 7)):
        m.block((x, -1, -10), (s, s * 1.1, s), x)
    m.sculpt()
    m.finish(tris=19600, cut=behind(2.5, lid))


def lagoon_cliff_b():
    """Невысокая широкая стена с нависающей полкой."""
    m = Rock("lagoon_cliff_b", 11, dip=-0.1)
    lid = lambda x: 24 + 4 * math.sin(x * 0.24 + 2)
    m.columns(-20, 19, -9, lid, lambda x: 3.5 + 3 * math.cos(x * 0.23), count=5)
    m.block((-4, 21, -5), (24, 6, 11), 0.05)
    m.block((13, 12, -5), (11, 5, 9), -0.2)
    for x, s in ((-16, 8), (-7, 5), (3, 7), (14, 9)):
        m.block((x, -1.5, -9), (s, s, s), x)
    m.sculpt()
    m.finish(tris=18500, cut=behind(2.5, lid))


def lagoon_stack():
    """Отдельный столб: морская игла и скалы-осколки в воде."""
    m = Rock("lagoon_stack", 23)
    y, r = -10.0, 11.0
    while y < 52:
        h = m.rng.uniform(8, 13)
        for k in range(3):
            a = k * 2.1 + m.rng.uniform(-0.4, 0.4) + y
            m.block((math.cos(a) * r * 0.36, y + h / 2, math.sin(a) * r * 0.36), (r * 1.45, h * 1.15, r * 1.45), a, m.rng.uniform(-0.1, 0.1))
        y += h * 0.88
        r *= 0.86
    m.block((10, -1, -6), (9, 12, 9), 0.6)
    m.block((-9, -2, -8), (8, 9, 8), 1.2)
    m.sculpt()
    m.finish(cut=lambda p, d: p.y < -8.5)


def lagoon_arch():
    """Арка у левого берега. x — вдоль гребня от берега в воду (0 — середина), лица с обеих сторон.
    Размеры — как у archSolid в Game/Bay: проём с центром x = 6, шириной 27 и высотой 33."""
    m = Rock("lagoon_arch", 59, dip=0.06)
    r = m.rng

    def pile(x0, x1, low, top, deep):
        y = low
        while y < top - 1:
            h = min(r.uniform(8, 14), top - y + 1)
            w = (x1 - x0) * r.uniform(0.96, 1.12)
            m.block(((x0 + x1) / 2 + r.uniform(-1, 1), y + h / 2, r.uniform(-1.4, 1.4)), (w, h * 1.15, deep * r.uniform(0.92, 1.15)), r.uniform(-0.08, 0.08), r.uniform(-0.06, 0.06), 0.14)
            y += h * 0.92

    pile(-41, -26, -10, 60, 24)
    pile(-29, -8, -10, 58, 21)
    pile(20, 33, -10, 50, 19)
    pile(24, 36, -10, 26, 22)
    # Свод: клинья сходятся над проёмом, снизу он круглый.
    for i in range(9):
        a = math.pi * (i + 0.5) / 9
        m.block((6 - math.cos(a) * 18.5, 14 + math.sin(a) * 24.5, r.uniform(-1, 1)), (13, 11, 19 * r.uniform(0.92, 1.1)), 0, math.pi / 2 - a, 0.16)
    for x, y, w in ((-6, 49, 17), (7, 48, 18), (19, 45, 15)):
        m.block((x, y, r.uniform(-1, 1)), (w, 15, 18 * r.uniform(0.95, 1.1)), 0.05, r.uniform(-0.08, 0.04))
    for x, z, s in ((-20, -13, 9), (-12, 12, 8), (27, -12, 8), (33, 10, 9), (-30, 14, 8), (18, -9, 5)):
        m.block((x, -1.5, z), (s, s, s), x)
    m.sculpt(voxel=0.5, bite=0.9)
    m.finish(tris=35500, wet=5, moss=0.75, cut=lambda p, d: p.y < -8, halves=-7.0)


def lagoon_rocks():
    """Россыпь валунов у воды."""
    m = Rock("lagoon_rocks", 31)
    for x, z, w, h in ((-7, 0, 9, 9), (2, 2, 11, 12), (9, -2, 7, 7), (-2, -6, 6, 5), (12, -8, 4, 4), (-12, -5, 4, 4)):
        m.block((x, h * 0.2 - 1, z), (w, h, w * 0.9), x, 0.15)
    m.sculpt(voxel=0.25, bite=0.62)
    m.finish(tris=13000, wet=2.4, cut=lambda p, d: p.y < -4.5)


def lagoon_falls():
    """Скала ближнего водопада: каменные плечи, полка посередине, на ней вода делится валуном."""
    m = Rock("lagoon_falls", 47, dip=0.05)
    m.columns(-25, -7, -60, lambda x: 7 - 0.18 * (x + 16) ** 2 * 0.5, lambda x: 6.5 + 3 * math.sin(x * 0.5), count=3)
    m.columns(6, 24, -60, lambda x: 3 - 0.1 * (x - 14) ** 2, lambda x: 8 + 2.5 * math.sin(x * 0.45 + 1), count=3)
    m.columns(-9, 9, -60, lambda x: -2.6, lambda x: 2.0, count=3, rough=0.8)
    m.block((-1, -34, -4), (21, 14, 14), 0.06, 0.03)  # полка
    m.block((-1.5, -46, -6), (17, 16, 13), -0.05)
    m.block((9, -48, -9), (12, 15, 14), 0.2)  # нижняя ступень справа
    m.block((0.8, -25, -8.5), (5.5, 7, 5.5), 0.7, 0.2)  # валун делит воду
    m.block((-10.5, -24.5, -7), (5, 8, 6), 0.3)
    m.block((-4.6, -1.0, 1), (3, 4, 6), 0.4)
    for x, z, s in ((-14, -14, 8), (-3, -17, 5), (3.5, -19, 6), (17, -15, 9), (-20, -10, 7), (12, -21, 4)):
        m.block((x, -53, z), (s, s, s), x)
    m.sculpt(bite=0.85)
    m.finish(tris=19800, wet=7, water=-52, moss=0.7, cut=lambda p, d: (p.z > 3.5 and d.z > -0.2 and p.y < -14) or p.y < -58)


def save(name, a):
    h, w = a.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    full = np.ones((h, w, 4), np.float32)
    full[..., :3] = a if a.ndim == 3 else a[..., None]
    img.pixels.foreach_set(np.clip(full, 0, 1)[::-1].ravel())
    img.filepath_raw = os.path.join(HERE, "textures", name + ".png")
    img.file_format = "PNG"
    img.save()


def blur(a, r):
    """Размытие с заворотом через край: текстура остаётся бесшовной."""
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (math.pi * r) ** 2 * (fx**2 + fy**2))))


def texture(name, make, size=1024, strength=26.0):
    """Бесшовная текстура: make(u, v) -> высота 0…1, цвет, шероховатость. u, v идут 0…1."""
    os.makedirs(os.path.join(HERE, "textures"), exist_ok=True)
    v, u = np.meshgrid(np.arange(size) / size, np.arange(size) / size, indexing="ij")
    h, color, rough = make(u, v)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    # Тень в щелях: насколько точка ниже соседей на трёх размерах.
    cave = sum(np.clip(blur(h, r) - h, 0, 1) * k for r, k in ((2, 3.0), (8, 2.2), (28, 1.2)))
    edge = np.clip(h - blur(h, 3), 0, 1) * 3.0
    color = color * (1 - np.clip(cave, 0, 0.8))[..., None] * (1 + np.clip(edge, 0, 0.35))[..., None]
    save(name + "_color", color)
    save(name + "_normal", n * 0.5 + 0.5)
    save(name + "_rough", np.clip(rough + cave * 0.1, 0, 1))
    save(name + "_height", h)


def crust(u, v, salt, base=8, octaves=6):
    """Рваная каменная корка: гребни вместо мягких холмов."""
    total, amp = 0, 1.0
    for k in range(octaves):
        n = base * 2**k
        total = total + (1 - np.abs(noise(at(u, v, n, n)[0], salt + k, (n, n, 1024))) * 2.2) * amp
        amp *= 0.55
    return total / 2.2


def at(u, v, nx, ny, z=0.5):
    return np.stack([u * nx, v * ny, np.full_like(u, z)], -1), (nx, ny, 1024)


def cliff():
    """Слоистый известняк: тонкие пласты, рубленые плитки, трещины, оспины и лишайник."""

    def make(u, v):
        bend = fractal(*[at(u, v, 3, 3)[0]], octaves=4, wrap=(3, 3, 1024)) * 0.055
        y = v + bend
        h = np.zeros_like(u)
        for n, amp, salt in ((9, 0.2, 1), (23, 0.1, 2)):
            w = y * n + noise(at(u, v, 4, n)[0], salt, (4, n, 1024)) * 0.5
            k = np.floor(w)
            f = w - k
            hard = chance(np.stack([k, 0 * k, 0 * k], -1), salt, (n, 1, 1))
            h += (np.minimum(1, f * 9) * np.minimum(1, (1 - f) * 2.5) * (0.35 + 0.65 * hard)) * amp
        for (nx, ny), amp, gap, salt in (((4, 7), 0.3, 0.3, 10), ((11, 19), 0.2, 0.16, 20), ((29, 43), 0.1, 0.06, 30)):
            p = np.stack([u * nx, y * ny, 0 * u + 0.5], -1)
            wrap = (nx, ny, 1024)
            p[..., 0] += noise(p * 1.0, salt + 60, wrap) * 0.3
            p[..., 1] += noise(p * 1.0, salt + 61, wrap) * 0.3
            high, far = chips(p, salt, wrap)
            # Трещина не обводит плитку целиком: местами она забита и пропадает.
            open_ = smooth(-0.05, 0.4, fractal(at(u, v, nx, ny, 0.3)[0], 3, salt + 80, wrap))
            wide = 0.05 + 0.1 * open_
            h += high * amp - np.clip(1 - far / wide, 0, 1) ** 1.6 * gap * open_
        q, wrap = at(u, v, 12, 12)
        grain = fractal(q, 6, 70, wrap, 0.66)
        h += grain * 0.1 + crust(u, v, 200) * 0.3
        pits = noise(at(u, v, 70, 70)[0], 80, (70, 70, 1024))
        h -= smooth(0.42, 0.75, pits) * 0.05
        h = (h - h.min()) / (h.max() - h.min())
        big = fractal(at(u, v, 2, 3)[0], 4, 90, (2, 3, 1024))
        c = np.array((0.60, 0.565, 0.50)) + (np.array((0.70, 0.67, 0.61)) - np.array((0.60, 0.565, 0.50))) * smooth(0.25, 0.8, h)[..., None]
        c = c + (np.array((0.60, 0.50, 0.37)) - c) * (0.55 * smooth(0.1, 0.5, big))[..., None]
        c = c + (np.array((0.42, 0.42, 0.42)) - c) * (0.5 * smooth(0.1, 0.5, fractal(at(u, v, 7, 2)[0], 4, 95, (7, 2, 1024))))[..., None]
        lichen = smooth(0.4, 0.62, fractal(at(u, v, 9, 9)[0], 5, 99, (9, 9, 1024), 0.6)) * smooth(0.35, 0.6, h)
        c = c + (np.array((0.62, 0.62, 0.42)) - c) * (0.35 * lichen)[..., None]
        c = c * (0.86 + 0.34 * h + grain * 0.2)[..., None]
        return h, c * 1.12, 0.88 - 0.1 * h

    texture("cliff", make)


def wall():
    """Те же камни для рельефа: сам цвет — в краске рельефа (Game/Bay), а картинка лишь светлее и
    темнее вокруг единицы. Пока она не загрузилась, стена остаётся каменной, а не белой."""
    for name, keep in (("cliff", 0.74), ("wetrock", 0.62)):
        img = bpy.data.images.load(os.path.join(HERE, "textures", name + "_color.png"))
        img.colorspace_settings.name = "Non-Color"
        w, h = img.size
        a = np.empty(w * h * 4, np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)[::-1, :, :3].astype(np.float64)
        mean = a.reshape(-1, 3).mean(0)
        rel = a / mean
        out = np.clip(keep * (1 + (rel - 1) * 1.25), 0.05, 1)
        save(name + "_wall", out)
        print("WALL", name, (mean * 255).round(), "tint", (mean / keep * 255).round(), "clipped", float((out >= 1).mean()))


def wetrock():
    """Мокрый камень у воды: тёмный, с водорослями и ракушками."""

    def make(u, v):
        h = np.zeros_like(u)
        for (nx, ny), amp, gap, salt in (((5, 6), 0.4, 0.2, 110), ((13, 15), 0.2, 0.08, 120), ((33, 36), 0.08, 0.03, 130)):
            p = np.stack([u * nx, v * ny, 0 * u + 0.5], -1)
            wrap = (nx, ny, 1024)
            p[..., 0] += noise(p * 1.0, salt + 60, wrap) * 0.35
            p[..., 1] += noise(p * 1.0, salt + 61, wrap) * 0.35
            high, far = chips(p, salt, wrap)
            open_ = smooth(-0.05, 0.4, fractal(at(u, v, nx, ny, 0.3)[0], 3, salt + 80, wrap))
            h += high * amp - np.clip(1 - far / (0.05 + 0.1 * open_), 0, 1) ** 1.6 * gap * open_
        grain = fractal(at(u, v, 12, 12)[0], 6, 170, (12, 12, 1024), 0.66)
        h += grain * 0.1 + crust(u, v, 210) * 0.32
        h = (h - h.min()) / (h.max() - h.min())
        weed = smooth(0.0, 0.3, fractal(at(u, v, 4, 4)[0], 5, 180, (4, 4, 1024), 0.6) + (0.5 - h) * 0.4)
        fuzz = fractal(at(u, v, 60, 60)[0], 3, 185, (60, 60, 1024), 0.7)
        h = np.clip(h + weed * (0.05 + fuzz * 0.07), 0, 1)
        c = np.array((0.27, 0.275, 0.265)) * (1 + 0.5 * (h - 0.4) + grain * 0.3)[..., None]
        green = np.array((0.2, 0.24, 0.11)) * (1 + fuzz * 0.6)[..., None]
        c = c + (green - c) * (0.85 * weed)[..., None]
        d1, _, k, _ = cells(at(u, v, 46, 46)[0], 190, (46, 46, 1024))
        shell = smooth(0.3, 0.16, d1) * smooth(0.05, 0.4, noise(at(u, v, 5, 5)[0], 195, (5, 5, 1024))) * (chance(k, 191, (46, 46, 1024)) > 0.45) * (1 - weed)
        h = np.clip(h + shell * 0.09, 0, 1)
        c = c + (np.array((0.72, 0.7, 0.62)) - c) * (0.8 * shell)[..., None]
        return h, c, 0.46 + 0.3 * weed + 0.2 * shell

    texture("wetrock", make)


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
