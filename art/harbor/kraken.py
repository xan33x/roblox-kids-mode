"""Кракен под стеклом: щупальце со скелетом, голова, глаз и веко.

kraken_tentacle — сетка на 23 костях Arm1…Arm23 и трёх в завитке Tip1…Tip3. В покое щупальце стоит прямо вдоль +Y, основание
в нуле, присоски смотрят в −Z, кончик завёрнут. Позу задаёт игра (client/Controllers/Kraken).
Светящиеся пятна — вторая сетка KrakenTentacleGlow на тех же костях: в игре она неоновая.

Запуск: blender -b --factory-startup --python art/harbor/kraken.py -- kraken_tentacle
POSE=1 — ещё кадр renders/kraken_pose.jpg: шесть рук, выгнутых так же, как в игре.
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit  # noqa: E402
import listing  # noqa: E402
import numpy as np  # noqa: E402
from harborkit import HERE, MATERIALS, TO_BLENDER, Matrix, Model, Vector, flat, polyp, rgb  # noqa: E402

TAU = math.tau
LENGTH = 44.0
# Двенадцать звеньев, которыми управляет игра (client/KrakenBody); к кончику они короче. Костей
# вдвое больше: каждое звено, кроме последнего, поделено пополам, и рука гнётся дугой, без колен.
_raw = [5.0 - 2.65 * i / 11 for i in range(12)]
_heads = [sum(_raw[:i]) * LENGTH / sum(_raw) for i in range(13)]
HEADS = [v for i in range(11) for v in (_heads[i], (_heads[i] + _heads[i + 1]) / 2)] + _heads[11:]
BONES = len(HEADS) - 1
LENS = [HEADS[i + 1] - HEADS[i] for i in range(BONES)]
TIPS = [_heads[11] + v for v in (2.2, 4.2, 6.2)]  # кости завитка: он разжимается и сжимается


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def fast():
    """Считает на видеокарте, если она есть: быстрее и компьютер меньше греется."""
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == "METAL"
        bpy.context.scene.cycles.device = "GPU"
        return "GPU"
    except (KeyError, TypeError):
        return "CPU"


# --- Материалы ------------------------------------------------------------------------


def fill(a, flat_=None):
    """Пустые точки большого листа — одним средним цветом: по краям островов Blender уже оставил запас."""
    empty = a[..., 0] < -0.5
    a[empty] = flat_ if flat_ is not None else a[~empty].mean(0)
    return a


def warp(n, vec, scale, amp):
    """Сдвигает координаты шумом: узоры перестают быть ровными, как с обоев."""
    noise = n.t.nodes.new("ShaderNodeTexNoise")
    n.put(noise.inputs["Vector"], vec)
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 3
    out = None
    for op, first, second in (("SUBTRACT", noise.outputs[1], (0.5, 0.5, 0.5)), ("SCALE", None, amp), ("ADD", None, vec)):
        v = n.t.nodes.new("ShaderNodeVectorMath")
        v.operation = op
        n.put(v.inputs[0], out or first)
        if op == "SCALE":
            v.inputs["Scale"].default_value = second
        else:
            n.put(v.inputs[1], second)
        out = v.outputs[0]
    return out


def chance(n, vec, scale):
    """Случайное число 0..1, своё у каждой ячейки того же узора voronoi."""
    v = n.t.nodes.new("ShaderNodeTexVoronoi")
    n.put(v.inputs["Vector"], vec)
    v.inputs["Scale"].default_value = scale
    return n.axis(v.outputs["Color"], 0)


def kraken_skin(n, crease=None):
    """Мокрая кожа глубоководного зверя: крупные и мелкие ячейки, бородавки, вены, рубцы и светящиеся
    кольца, как у синекольчатого осьминога. lp = (высота, насколько брюхо 0..1, толщина руки).
    crease — где кожа собрана в складки (вокруг глаз и пасти), 0..1."""
    mul, add = (lambda a, b: n.math("MULTIPLY", a, b)), (lambda a, b: n.math("ADD", a, b))
    belly, along = n.axis(n.lp, 1), n.axis(n.lp, 0)
    q = warp(n, n.pos, 0.6, 0.8)
    fine = warp(n, warp(n, n.pos, 1.6, 0.4), 7.0, 0.16)
    big, mid, grit = n.noise(q, 0.32, 4), n.noise(q, 1.2, 5, 0.6), n.noise(n.pos, 11, 4, 0.7)
    back = n.step(0.55, 0.3, belly)
    # Цвет: чернильно-синий, пятнами индиго и фиолетовый, на буграх лазурный отлив.
    c = n.mix(n.step(0.36, 0.62, big), rgb(16, 24, 98), rgb(32, 84, 206))
    c = n.mix(mul(n.step(0.5, 0.66, n.noise(q, 0.45, 4)), 0.85), c, rgb(116, 40, 190))
    c = n.mix(mul(n.step(0.52, 0.72, mid), 0.6), c, rgb(46, 146, 236))
    c = n.mix(mul(n.step(0.48, 0.3, mid), 0.4), c, rgb(12, 12, 66))
    c = n.mix(mul(n.step(24, 46, along), 0.6), c, rgb(150, 44, 190))
    c = n.mix(mul(n.step(16, 0, along), 0.35), c, rgb(8, 14, 66))
    c = n.mix(mul(n.step(0.5, 0.78, belly), 0.92), c, n.mix(mid, rgb(178, 62, 142), rgb(250, 164, 200)))
    # Чешуйчатые ячейки: крупные и внутри них мелкие, в щелях темно, верх светлее.
    edge1, edge2 = n.voronoi(q, 1.25, "DISTANCE_TO_EDGE"), n.voronoi(fine, 4.6, "DISTANCE_TO_EDGE")
    gap1, gap2 = n.step(0.075, 0.0, edge1), n.step(0.09, 0.0, edge2)
    puff1, puff2 = n.step(0.0, 0.3, edge1), n.step(0.0, 0.26, edge2)
    tone = chance(n, fine, 4.6)
    c = n.mix(mul(mul(puff2, tone), 0.24), c, rgb(120, 170, 250))
    c = n.mix(mul(n.step(0.35, 0.0, tone), 0.16), c, rgb(10, 8, 60))
    c = n.mix(mul(gap2, 0.42), c, rgb(10, 8, 56))
    c = n.mix(mul(gap1, 0.55), c, rgb(8, 5, 44))
    # Бородавки местами россыпью: светлая макушка.
    wart = mul(n.step(0.3, 0.1, n.voronoi(fine, 2.7)), n.step(0.5, 0.6, n.noise(n.pos, 0.6, 3)))
    c = n.mix(mul(wart, 0.55), c, rgb(140, 120, 236))
    # Кольца: тёмная клякса, в ней бирюзовое кольцо и точка. Есть не в каждой ячейке.
    far = add(n.voronoi(q, 0.72), mul(n.math("SUBTRACT", mid, 0.5), 0.2))
    some = mul(n.step(0.4, 0.46, chance(n, q, 0.72)), back)
    blot = mul(n.step(0.46, 0.36, far), some)
    ring = mul(mul(n.step(0.17, 0.215, far), n.step(0.32, 0.275, far)), some)
    core = mul(n.step(0.09, 0.05, far), some)
    c = n.mix(mul(blot, 0.86), c, rgb(8, 8, 46))
    c = n.mix(mul(ring, 0.95), c, n.mix(grit, rgb(20, 156, 220), rgb(120, 250, 255)))
    c = n.mix(mul(core, 0.8), c, rgb(110, 236, 255))
    # Вены под кожей и старые рубцы.
    web = n.voronoi(n.scale(q, (1, 1, 0.4)), 0.8, "DISTANCE_TO_EDGE")
    vein = mul(mul(n.step(0.05, 0.0, web), n.step(0.5, 0.62, n.noise(n.pos, 0.42, 3))), n.math("SUBTRACT", 1.0, blot))
    c = n.mix(mul(vein, 0.62), c, rgb(176, 52, 196))
    cut = mul(n.step(0.012, 0.0, n.voronoi(n.scale(q, (0.9, 0.9, 0.22)), 0.62, "DISTANCE_TO_EDGE")), n.step(0.6, 0.66, n.noise(n.pos, 0.36, 2)))
    c = n.mix(mul(cut, 0.75), c, rgb(206, 170, 226))
    h = add(mul(puff1, 0.5), mul(puff2, 0.3))
    h = add(h, add(mul(wart, 0.45), mul(grit, 0.07)))
    h = add(h, add(mul(ring, 0.25), add(mul(vein, 0.35), mul(cut, -0.4))))
    if crease is not None:
        # Морщины идут вдоль глаз, бровей и губ: это линии равной складчатости.
        line = n.math("SINE", add(mul(crease, 44.0), mul(mid, 5.0)))
        deep = mul(n.step(0.2, -0.9, line), n.step(0.08, 0.4, crease))
        c = n.mix(mul(deep, 0.6), c, rgb(8, 4, 40))
        c = n.mix(mul(crease, 0.42), c, rgb(34, 6, 66))
        h = add(h, mul(deep, -0.75))
    rough = add(0.13, add(mul(mid, 0.16), mul(gap2, 0.2)))
    return c, rough, 0.0, h, 0.2


def kraken_sucker(n):
    """lp = (доля радиуса 0..1, угол, 0). Светлый валик, тёмно-розовая чашка с лучами."""
    r = n.axis(n.lp, 0)
    ray = n.step(-0.2, 0.9, n.math("SINE", n.math("MULTIPLY", n.axis(n.lp, 1), 14.0)))
    f = n.noise(n.pos, 5, 3)
    c = n.mix(n.step(0.86, 0.66, r), n.mix(f, rgb(255, 196, 212), rgb(246, 140, 184)), rgb(196, 48, 120))
    c = n.mix(n.math("MULTIPLY", n.math("MULTIPLY", ray, n.step(0.8, 0.5, r)), 0.45), c, rgb(255, 150, 190))
    c = n.mix(n.step(0.3, 0.1, r), c, rgb(110, 18, 74))
    c = n.mix(n.step(1.0, 1.12, r), c, rgb(150, 62, 160))
    return c, 0.2, 0.0, n.math("MULTIPLY", ray, 0.5), 0.04


def kraken_eyeball(n):
    """lp — точка на единичном шаре, взгляд в −Z: белок с венами, радужка лучами, щель зрачка."""
    x, y = n.axis(n.lp, 0), n.axis(n.lp, 1)
    front = n.step(0.1, -0.1, n.axis(n.lp, 2))
    r = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", x, x), n.math("MULTIPLY", y, y)))
    a = n.math("ARCTAN2", y, x)
    wob = n.noise(n.lp, 2.2, 4)
    streak = n.noise(n.scale(n.lp, (9, 9, 1)), 1.6, 5, 0.7)
    ray = n.step(-0.6, 0.9, n.math("SINE", n.math("ADD", n.math("MULTIPLY", a, 34.0), n.math("MULTIPLY", wob, 9.0))))
    web = n.voronoi(n.lp, 3.4, "DISTANCE_TO_EDGE")
    c = n.mix(n.math("MULTIPLY", n.step(0.05, 0.0, web), 0.8), n.mix(wob, rgb(250, 236, 176), rgb(236, 196, 110)), rgb(206, 60, 40))
    iris = n.math("MULTIPLY", n.step(0.72, 0.69, r), front)
    k = n.mix(n.step(0.12, 0.66, r), rgb(255, 236, 90), rgb(255, 112, 16))
    k = n.mix(n.math("MULTIPLY", ray, n.math("MULTIPLY", n.step(0.15, 0.4, r), 0.6)), k, rgb(176, 36, 12))
    k = n.mix(n.math("MULTIPLY", n.step(0.55, 0.8, streak), 0.6), k, rgb(255, 246, 170))
    k = n.mix(n.step(0.58, 0.68, r), k, rgb(74, 10, 26))
    c = n.mix(iris, c, k)
    # Вертикальная щель: уже к концам.
    yy = n.math("DIVIDE", y, 0.62)
    half = n.math("MULTIPLY", 0.17, n.math("SQRT", n.math("MAXIMUM", n.math("SUBTRACT", 1.0, n.math("MULTIPLY", yy, yy)), 0.0)))
    slit = n.math("MULTIPLY", n.step(0.015, -0.015, n.math("SUBTRACT", n.math("ABSOLUTE", x), half)), front)
    c = n.mix(slit, c, rgb(6, 4, 12))
    return c, 0.05, 0.0, n.math("MULTIPLY", ray, n.math("MULTIPLY", iris, 0.25)), 0.02


MATERIALS.update({
    "k_skin": kraken_skin,
    "k_sucker": kraken_sucker,
    "k_eyeball": kraken_eyeball,
    "k_knob": lambda n: polyp(n, rgb(74, 42, 160), rgb(90, 226, 240), rgb(34, 24, 104), 2.4),
    "k_barnacle": lambda n: harborkit.stone(n, rgb(236, 226, 204), rgb(150, 130, 120), 0.0, 3.0),
    "k_hole": lambda n: flat(n, rgb(48, 30, 52), 0.6),
    "k_shine": lambda n: flat(n, rgb(255, 255, 255), 0.05, 0, 0),
    "k_lash": lambda n: flat(n, rgb(34, 14, 74), 0.3, 0, 0.1),
})


# --- Щупальце --------------------------------------------------------------------------


def radius(s):
    """Толщина руки на расстоянии s от основания."""
    t = min(1, max(0, s / (LENGTH + 5)))
    return 0.07 + 2.05 * (1 - t) ** 1.05 + 0.4 * smooth(7, 0, s)


def rest_path(step=0.5):
    """Точки оси: прямо вверх до последней кости, дальше завиток к присоскам (−Z)."""
    path, p, s = [], Vector((0, -1.3, 0)), -1.3
    end = LENGTH + 6.4
    while s <= end:
        turn = 7.6 * (max(0, s - HEADS[-2] - 0.4) / (end - HEADS[-2] - 0.4)) ** 1.25
        d = Vector((0, math.cos(turn), -math.sin(turn)))
        path.append((s, p.copy(), d))
        ds = step * (1.7 if s < 30 else 1.7 if s < HEADS[-2] else 0.8)
        p = p + d * ds
        s += ds
    return path


def bone_name(i):
    return f"Arm{i + 1}" if i < BONES else f"Tip{i - BONES + 1}"


def bone_weights(y):
    """Вес костей на расстоянии y вдоль оси. Линейно между серединами: изгиб ровный по всей длине."""
    marks = HEADS[:-1] + TIPS + [LENGTH + 6.4]
    count = BONES + len(TIPS)
    mids = [(marks[i] + marks[i + 1]) / 2 for i in range(count)]
    if y <= mids[0]:
        return {0: 1.0}
    if y >= mids[-1]:
        return {count - 1: 1.0}
    for i in range(count - 1):
        if y <= mids[i + 1]:
            w = (y - mids[i]) / (mids[i + 1] - mids[i])
            return {i: 1 - w, i + 1: w}


class Quick(Model):
    """Обычная модель, но запекает на видеокарте: на процессоре лист 2048 идёт минуты."""

    def _bake(self, *args):
        fast()
        return super()._bake(*args)


class Rigged(Model):
    """Модель со скелетом: своя развёртка (длинная рука режется на куски) и экспорт с костями.

    tint детали — высота, по которой ей дают вес: присоска целиком едет за своим местом руки.
    """

    def _fill(self, a, flat_=None):
        return fill(a, flat_)

    OWN = -999.0  # вес по собственной высоте вершины

    def chunk_unwrap(self, me):
        skin = self.mats.index("k_skin")
        bpy.ops.object.mode_set(mode="OBJECT")
        rings = me.attributes["cut"].data
        for e in me.edges:
            a, b = (round(rings[v].value) for v in e.vertices)
            # cut: 1 — вершина на линии вдоль спины, +2 — на кольце разреза.
            e.use_seam = (a & 1 and b & 1) or (a & 2 and b & 2) and abs(me.vertices[e.vertices[0]].co.z - me.vertices[e.vertices[1]].co.z) < 0.02
        for p in me.polygons:
            p.select = p.material_index == skin
        me.uv_layers.new(name="UVMap") if not me.uv_layers else None
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.004)
        bpy.ops.mesh.select_all(action="INVERT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(80), island_margin=0.004, margin_method="FRACTION")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.average_islands_scale()
        bpy.ops.uv.pack_islands(rotate=True, margin=0.003, margin_method="FRACTION")
        bpy.ops.object.mode_set(mode="OBJECT")

    def finish(self, view=(1, 0.3, -1), angle=50):
        me = bpy.data.meshes.new("KrakenTentacle")
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new("KrakenTentacle", me)
        scene = bpy.context.scene
        scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        me.set_sharp_from_angle(angle=math.radians(angle))
        shaders = {}
        for mat in self.mats:
            shaders[mat] = self._material(mat)
            me.materials.append(shaders[mat]["mat"])
        self.chunk_unwrap(me)
        scene.render.engine = "CYCLES"
        fast()
        maps = {}
        for kind, samples in (("color", 4), ("rough", 1), ("metal", 1), ("normal", 16), ("ao", 48)):
            maps[kind] = self._bake(kind, samples, shaders)
        maps["color"][..., :3] *= 0.42 + 0.58 * np.clip(maps["ao"][..., :1] * 1.08, 0, 1)
        self._final(obj, maps)
        self._rig(obj)

    def _rig(self, obj):
        me = obj.data
        own = np.empty(len(me.vertices), np.float32)
        me.attributes["tint"].data.foreach_get("value", own)
        for i in range(BONES + len(TIPS)):
            obj.vertex_groups.new(name=bone_name(i))
        for v in me.vertices:
            y = v.co.z if own[v.index] < -900 else float(own[v.index])
            for bone, w in bone_weights(y).items():
                if w > 0.004:
                    obj.vertex_groups[bone].add([v.index], w, "REPLACE")
        for name in ("lp", "tint", "cut"):
            me.attributes.remove(me.attributes[name])
        rig = bpy.data.objects.new("KrakenTentacleRig", bpy.data.armatures.new("KrakenTentacleRig"))
        bpy.context.scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        last = rig.data.edit_bones.new("Root")
        last.head, last.tail = (0, 0, -1), (0, 0, 0)
        for i in range(BONES):
            b = rig.data.edit_bones.new(f"Arm{i + 1}")
            b.head, b.tail = (0, 0, HEADS[i]), (0, 0, HEADS[i + 1])
            b.parent = last
            last = b
        path = rest_path(0.05)
        for i, s in enumerate(TIPS):
            at = TO_BLENDER @ min(path, key=lambda q: abs(q[0] - s))[1]
            b = rig.data.edit_bones.new(bone_name(BONES + i))
            b.head, b.tail = at, at + Vector((0, 0, 0.6))
            b.parent = last
            last = b
        bpy.ops.object.mode_set(mode="OBJECT")
        glow = self.glow_mesh()
        for o in (obj, glow):
            assert all(1 <= len(v.groups) <= 4 for v in o.data.vertices), f"вершины без костей: {o.name}"
            assert all(abs(sum(g.weight for g in v.groups) - 1) < 0.02 for v in o.data.vertices), o.name
            o.parent = rig
            o.modifiers.new("Armature", "ARMATURE").object = rig
        bpy.ops.object.select_all(action="DESELECT")
        for o in (obj, glow, rig):
            o.select_set(True)
        path = os.path.join(HERE, "models", self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                                  export_image_format="JPEG", export_image_quality=92)
        tris, co = 0, []
        for o in (obj, glow):
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
            co += [v.co for v in o.data.vertices]
        co = np.array(co)
        lo, hi = co.min(0), co.max(0)
        lo, hi = np.array((lo[0], lo[2], -hi[1])), np.array((hi[0], hi[2], -lo[1]))
        listing.register(self.name, {
            "category": self.category,
            "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2],
            "triangles": tris,
        })
        print("ГОТОВО", self.name, tris, os.path.getsize(path) // 1024, "КБ", flush=True)
        self.obj, self.glow, self.rig = obj, glow, rig

    def glow_mesh(self):
        """Светящиеся бугорки: низкие купола на спине и боках. Без текстуры, в игре — Neon."""
        verts, faces, own = [], [], []
        for at, nrm, axis, r, y in self.spots:
            side = nrm.cross(axis).normalized()
            sides = 7 if r > 0.3 else 6 if r > 0.16 else 5
            base = len(verts)
            for k, up in ((1.0, -0.12), (0.72, 0.3)):
                for i in range(sides):
                    a = i / sides * TAU
                    verts.append(at + (side * math.cos(a) + axis * math.sin(a) * 1.25) * r * k + nrm * r * up)
            verts.append(at + nrm * r * 0.42)
            for i in range(sides):
                j = (i + 1) % sides
                faces.append((base + i, base + j, base + sides + j, base + sides + i))
                faces.append((base + sides + i, base + sides + j, base + 2 * sides))
            own += [y] * (2 * sides + 1)
        me = bpy.data.meshes.new("KrakenTentacleGlow")
        me.from_pydata([TO_BLENDER @ v for v in verts], [], faces)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = True
        mat = bpy.data.materials.new("KrakenGlow")
        mat.use_nodes = True
        b = mat.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = rgb(80, 240, 255)
        b.inputs["Roughness"].default_value = 0.4
        me.materials.append(mat)
        o = bpy.data.objects.new("KrakenTentacleGlow", me)
        bpy.context.scene.collection.objects.link(o)
        for i in range(BONES + len(TIPS)):
            o.vertex_groups.new(name=bone_name(i))
        for v, y in zip(me.vertices, own):
            for bone, w in bone_weights(y).items():
                if w > 0.004:
                    o.vertex_groups[bone].add([v.index], w, "REPLACE")
        return o


def frame(d, belly):
    """Ось руки d и сторона присосок -> (вбок, к присоскам)."""
    b = (belly - d * belly.dot(d)).normalized()
    return d.cross(b), b


def kraken_tentacle():
    """Рука кракена длиной 50: толстое основание, два ряда присосок, шипы на спине, ракушки, завиток."""
    m = Rigged("sea", "kraken_tentacle", 2048, seed=121, bevel=0.03)
    m.spots = []
    r = m.rng
    path = rest_path()
    cut = m.bm.verts.layers.float.new("cut")
    seg = 18
    chunk = [2, 9, 16, 23, 30, 37, 44]
    verts, local, tints, cuts, faces = [], [], [], [], []
    rings = len(path)
    marks = {min(range(rings), key=lambda i: abs(path[i][0] - c)) for c in chunk}

    frames = []
    for i, (s, p, d) in enumerate(path):
        # Присоски всегда по внутренней стороне завитка: поворачиваем −Z вместе с осью.
        turn = 7.6 * (max(0, s - HEADS[-2] - 0.4) / (LENGTH + 6.4 - HEADS[-2] - 0.4)) ** 1.25
        b = Vector((0, -math.sin(turn), -math.cos(turn)))
        frames.append((d.cross(b), b))
        for k in range(seg):
            a = k / seg * TAU
            c = math.cos(a)
            rr = radius(s) * (1 + 0.035 * math.sin(s * 2.6) * (1 if s < 38 else 0.3))
            shape = 1.0 - 0.12 * max(0, c) ** 2 + 0.12 * max(0, -c) ** 6 + 0.05 * abs(math.sin(a)) ** 3
            side, bb = frames[-1]
            verts.append(p + (side * math.sin(a) + bb * c) * rr * shape)
            local.append((s, max(0, c), rr))
            tints.append(s)
            cuts.append((1 if k == seg // 2 else 0) + (2 if i in marks else 0))
    for i in range(rings - 1):
        for k in range(seg):
            q = (k + 1) % seg
            faces.append((i * seg + k, i * seg + q, (i + 1) * seg + q, (i + 1) * seg + k))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple((rings - 1) * seg + k for k in range(seg)))
    # Проверяем сторону граней по первой: нормаль должна смотреть наружу.
    f = faces[0]
    nrm = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]])
    if nrm.dot(verts[f[0]] - path[0][1]) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    made = m.add(verts, faces, "k_skin", local, 0)
    for bv, t, cc in zip(made, tints, cuts):
        bv[m.tint] = t
        bv[cut] = cc

    def at(s):
        """Место на оси в точке s: середина, ось, вбок, к присоскам, толщина."""
        i = min(range(rings - 1), key=lambda i: abs((path[i][0] + path[i + 1][0]) / 2 - s))
        t = min(1, max(0, (s - path[i][0]) / (path[i + 1][0] - path[i][0])))
        side, b = frames[i][0].lerp(frames[i + 1][0], t).normalized(), frames[i][1].lerp(frames[i + 1][1], t).normalized()
        d = path[i][2].lerp(path[i + 1][2], t).normalized()
        return path[i][1].lerp(path[i + 1][1], t), d, side, b, radius(s), s

    # Присоски: крупные у основания, к кончику мельче и проще.
    s, row = 0.6, 0
    while s < LENGTH + 5.6:
        p, d, side, b, rr, own = at(s)
        w = 0.41 * rr + 0.035
        sg = 1 if row % 2 else -1
        ang = 0.56
        nrm = (b * math.cos(ang) + side * sg * math.sin(ang)).normalized()
        across = nrm.cross(d).normalized()
        base = p + nrm * rr * 0.86
        sides = 10 if w > 0.55 else 8 if w > 0.33 else 6 if w > 0.2 else 5
        profile = [(1.14, -0.10), (0.98, 0.26), (0.80, 0.36), (0.44, 0.08), (0.1, 0.03)]
        if w <= 0.33:
            profile = [(1.12, -0.10), (0.95, 0.30), (0.62, 0.26), (0.25, 0.03)]
        if w <= 0.2:
            profile = [(1.1, -0.1), (0.85, 0.32), (0.3, 0.1)]
        sv, sl, sf = [], [], []
        for kr, up in profile:
            for i in range(sides):
                a = i / sides * TAU
                sv.append(base + (across * math.cos(a) + d * math.sin(a)) * w * kr + nrm * w * up)
                sl.append((kr, 1 - abs(2 * i / sides - 1), 0))
        for i in range(len(profile) - 1):
            for k in range(sides):
                q = (k + 1) % sides
                sf.append((i * sides + k, i * sides + q, (i + 1) * sides + q, (i + 1) * sides + k))
        sf.append(tuple((len(profile) - 1) * sides + k for k in range(sides)))
        if (across.cross(d)).dot(nrm) < 0:
            sf = [tuple(reversed(x)) for x in sf]
        m.add(sv, sf, "k_sucker", sl, own)
        s += w * 1.3
        row += 1

    # Гребень на спине: мягкие шипы, наклонённые к кончику.
    s = 2.2
    while s < 40:
        p, d, side, b, rr, own = at(s)
        h = rr * 0.6 + 0.06
        base = p - b * rr * 1.0
        m.tube([base, base - b * h * 0.55 + d * h * 0.3, base - b * h * 0.95 + d * h * 0.95], [rr * 0.4, rr * 0.27, rr * 0.05],
               "k_knob", 6 if rr > 0.9 else 5, tint=own)
        s += rr * 1.35 + 0.25
    # Светящиеся бугорки по бокам от гребня и россыпью.
    s, k = 1.8, 0
    while s < 42:
        p, d, side, b, rr, own = at(s)
        for sg in (-1, 1):
            ang = math.pi - sg * (0.75 + 0.22 * math.sin(k * 1.9))
            nrm = (b * math.cos(ang) + side * math.sin(ang)).normalized()
            m.spots.append((p + nrm * rr * 1.03, nrm, d, rr * r.uniform(0.17, 0.25), own))
            if rr > 0.75 and k % 2 == (sg > 0):
                ang = math.pi - sg * r.uniform(1.35, 1.6)
                nrm = (b * math.cos(ang) + side * math.sin(ang)).normalized()
                m.spots.append((p + d * rr * 0.4 + nrm * rr * 1.03, nrm, d, rr * r.uniform(0.09, 0.14), own))
        s += rr * 1.35 + 0.35
        k += 1
    # Ракушки у основания, пучками.
    for s0, a0 in ((3.4, 2.1), (6.2, -2.4), (9.5, 1.7), (13.0, -1.8)):
        for j in range(4):
            p, d, side, b, rr, own = at(s0 + r.uniform(-0.8, 0.8))
            a = a0 + r.uniform(-0.4, 0.4)
            nrm = (b * math.cos(a) + side * math.sin(a)).normalized()
            w = r.uniform(0.2, 0.42)
            q = p + nrm * rr * 0.96
            tip = nrm + Vector((r.uniform(-0.3, 0.3), r.uniform(-0.2, 0.3), r.uniform(-0.3, 0.3)))
            m.tube([q - nrm * 0.1, q + tip * w * 0.6, q + tip * w * 1.05, q + tip * w * 0.7], [w, w * 0.74, w * 0.46, w * 0.3], "k_barnacle", 6, tint=own)
    m.finish()
    return m


# --- Голова и глаз -----------------------------------------------------------------------


def shell(m, R, mat, lat0, lat1, rows, cols, lon=TAU, start=0.0, thick=0.0, squash=(1, 1, 1)):
    """Кусок шара вокруг −Z: lat — угол от взгляда."""
    verts, faces, local = [], [], []
    for i in range(rows + 1):
        a = lat0 + (lat1 - lat0) * i / rows
        for k in range(cols + (0 if lon == TAU else 1)):
            b = start + lon * k / cols
            v = Vector((math.sin(a) * math.cos(b), math.sin(a) * math.sin(b), -math.cos(a)))
            verts.append(Vector((v.x * squash[0], v.y * squash[1], v.z * squash[2])) * R)
            local.append(tuple(v))
    n = cols if lon == TAU else cols + 1
    for i in range(rows):
        for k in range(cols):
            q = (k + 1) % n
            faces.append((i * n + k, i * n + q, (i + 1) * n + q, (i + 1) * n + k))
    m.add(verts, faces, mat, local, 0)


def kraken_eye():
    """Глаз диаметром 4: шар с радужкой и щелью, блики, мясистый валик глазницы. Смотрит в −Z."""
    m = Quick("sea", "kraken_eye", 2048, seed=122, bevel=0.01)
    shell(m, 2.0, "k_eyeball", 0.001, 2.2, 18, 28)
    # Роговица чуть выпуклая — кольцо вокруг радужки.
    ring = [Vector((math.cos(i / 26 * TAU) * 1.47, math.sin(i / 26 * TAU) * 1.47, -1.38)) for i in range(26)]
    m.tube(ring, 0.07, "k_lash", 6, closed=True)
    for x, y, s in ((-0.62, 0.72, 0.34), (0.52, -0.62, 0.17), (-0.2, 0.98, 0.12)):
        z = -math.sqrt(4.0 - x * x - y * y)
        c = Vector((x, y, z))
        q = c.normalized()
        side = q.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(q)
        verts = [c * 1.012] + [c * 1.006 + (side * math.cos(i / 12 * TAU) * s * 0.8 + up * math.sin(i / 12 * TAU) * s) for i in range(12)]
        verts = [v.normalized() * 2.025 for v in verts]
        f = [(0, 1 + (i + 1) % 12, 1 + i) for i in range(12)]
        nrm = (verts[f[0][1]] - verts[f[0][0]]).cross(verts[f[0][2]] - verts[f[0][1]])
        m.add(verts, f if nrm.dot(q) > 0 else [tuple(reversed(x)) for x in f], "k_shine", verts, 0)
    # Глазница: два складчатых валика и бугорки.
    for R, z, t, mat in ((2.12, 0.15, 0.42, "k_skin"), (2.55, 0.62, 0.5, "k_skin")):
        pts = [Vector((math.cos(i / 24 * TAU) * R * (1 + 0.03 * math.sin(i * 2.3)), math.sin(i / 24 * TAU) * R, z + 0.08 * math.sin(i * 1.7))) for i in range(24)]
        m.tube(pts, [t * (1 + 0.12 * math.sin(i * 1.3)) for i in range(24)], mat, 9, closed=True)
    for i in range(11):
        a = i / 11 * TAU + 0.2
        m.blob((math.cos(a) * 2.5, math.sin(a) * 2.5, 0.2), (0.2, 0.2, 0.2), "k_knob", 1)
    m.finish(view=(0.35, 0.25, -1), angle=60)


def kraken_lid():
    """Веко: половина оболочки глаза. Закрыто при нулевом повороте, открывается вокруг оси X."""
    m = Quick("sea", "kraken_lid", 1024, seed=123, bevel=0.01)
    rows, cols, R = 8, 16, 2.13
    verts, faces, local = [], [], []
    for i in range(rows + 1):
        lat = -0.04 + (math.pi * 0.56) * i / rows  # от края века вверх и назад
        for k in range(cols + 1):
            lon = -1.62 + 3.24 * k / cols
            fold = 0.05 * math.sin(lat * 9) * (1 if i else 0)
            v = Vector((math.sin(lon) * math.cos(lat * 0.98), math.sin(lat), -math.cos(lon) * math.cos(lat * 0.98)))
            verts.append(v * (R + fold))
            local.append((v.y * 3, 0.05, 1))
    n = cols + 1
    for i in range(rows):
        for k in range(cols):
            faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    f = faces[len(faces) // 2]
    nrm = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]])
    if nrm.dot(verts[f[0]]) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    m.add(verts, faces, "k_skin", local, 0)
    m.two_sided.add("k_skin")
    edge = [Vector((math.sin(-1.62 + 3.24 * k / 18), -0.04, -math.cos(-1.62 + 3.24 * k / 18))) * (R + 0.02) for k in range(19)]
    m.tube(edge, [0.06 + 0.09 * math.sin(k / 18 * math.pi) for k in range(19)], "k_lash", 7)
    for k in range(5):
        lon = -0.9 + 0.45 * k
        v = Vector((math.sin(lon) * math.cos(0.75), math.sin(0.75), -math.cos(lon) * math.cos(0.75)))
        m.tube([v * R, v * (R + 0.22) + Vector((0, 0.16, 0))], [0.2, 0.05], "k_knob", 6)
    m.finish(view=(0.4, 0.35, -1), angle=60)


def kraken_head():
    """Голова кракена, радиус около 10: лежит на дне колодца и смотрит вверх. Глазницы пустые:
    глаза kraken_eye ставит игра в точки (±4.1, 6.1, −3.4) взглядом вверх и вперёд."""
    m = Quick("sea", "kraken_head", 1024, seed=124, bevel=0.04)
    r = m.rng
    eyes = [Vector((s * 4.1, 6.1, -3.4)) for s in (-1, 1)]
    look = Vector((0, 0.86, -0.5)).normalized()
    blobs = [((0, 0.6, 0.6), (8.4, 6.6, 8.0)), ((0, 3.6, 3.6), (5.6, 5.2, 5.4)), ((0, 5.0, -2.0), (3.0, 2.2, 3.4))]
    for e in eyes:
        blobs.append((e - look * 1.7, (3.0, 2.7, 3.0)))
        blobs.append((e + Vector((-0.1 * e.x / 4, 0.9, 2.5)), (2.9, 1.5, 1.2)))  # бровь
    tubes = []
    for k in range(6):  # корни рук
        a = (k + 1) / 6 * TAU
        c, s = math.cos(a), math.sin(a)
        tubes.append([(Vector((c * 5.5, 0.5, s * 5.5)), 2.9), (Vector((c * 9.0, -1.2, s * 9.0)), 2.5), (Vector((c * 9.6, -4.0, s * 9.6)), 2.3)])
    m.fuse("k_skin", blobs, tubes, 0.34, 6, 2300)
    # Материал кожи читает «брюхо» из второй координаты: у головы всюду спина.
    for v in m.bm.verts:
        v[m.lp] = Vector((v.co.z, 0.0, 1))
    for i in range(46):  # бородавки и шипы на темени
        a, d = r.uniform(0, TAU), r.uniform(0.6, 7.4)
        o = Vector((math.cos(a) * d, 20, 2.2 + math.sin(a) * d))
        if min((Vector((o.x, 0, o.z)) - Vector((e.x, 0, e.z))).length for e in eyes) < 2.9:
            continue
        p, nrm = m.surface(o, (0, -1, 0))
        w = r.uniform(0.22, 0.6)
        m.tube([p - nrm * 0.1, p + nrm * w * 0.7, p + nrm * w * 1.3 + Vector((0, 0.1, 0.2))], [w, w * 0.62, w * 0.12], "k_knob", 6)
    for i in range(12):
        a = r.uniform(0, TAU)
        p, nrm = m.surface((math.cos(a) * 7.4, 20, math.sin(a) * 7.4), (0, -1, 0))
        w = r.uniform(0.3, 0.6)
        m.tube([p - nrm * 0.1, p + nrm * w * 0.6, p + nrm * w * 1.0, p + nrm * w * 0.65], [w, w * 0.74, w * 0.46, w * 0.3], "k_barnacle", 6)
    m.finish(view=(0.25, 1.1, -1), angle=60)


# --- Проверка позы ------------------------------------------------------------------------


def chain(theta, phi, radial, side):
    """Та же цепочка, что в игре: углы -> точки и оси костей (Controllers/Kraken)."""
    up = Vector((0, 1, 0))
    p, out = Vector((0, 0, 0)), []
    for i in range(BONES):
        s = (HEADS[i] + HEADS[i + 1]) / 2
        th, ph = theta(s), phi(s)
        plane = up * math.cos(th) + radial * math.sin(th)
        d = plane * math.cos(ph) + side * math.sin(ph)
        nrm = radial * math.cos(th) - up * math.sin(th)
        out.append((p.copy(), d, nrm))
        p = p + d * LENS[i]
    return out


def pose_render(m):
    scene = bpy.context.scene
    from harborkit import camera, studio
    studio(24)
    b = m.glow.data.materials[0].node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = rgb(80, 240, 255)
    b.inputs["Emission Strength"].default_value = 3
    back = TO_BLENDER.to_4x4()
    for arm in range(6):
        a = (arm + 1) / 6 * TAU
        radial = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-radial.z, 0, radial.x))
        slam = arm % 2
        if slam:
            theta = lambda s: 2.15 * smooth(19, 29, s) - 0.55 * smooth(29, 36, s)  # noqa: E731
            phi = lambda s: 0.25 * math.sin(s * 0.2)  # noqa: E731
        else:
            theta = lambda s, arm=arm: 0.12 + 1.5 * smooth(20, 46, s) + 0.5 * math.sin(s * 0.16 + arm)  # noqa: E731
            phi = lambda s, arm=arm: 0.55 * math.sin(s * 0.17 - arm * 1.7) * smooth(8, 30, s)  # noqa: E731
        links = chain(theta, phi, radial, side)
        root = radial * 9 + Vector((0, -16, 0))
        rig = m.rig.copy()
        scene.collection.objects.link(rig)
        for o in (m.obj, m.glow):
            c = o.copy()
            scene.collection.objects.link(c)
            c.parent = rig
            c.modifiers[0].object = rig
        bpy.context.view_layer.update()
        for i, (p, d, nrm) in enumerate(links):
            right = d.cross(-nrm)
            f = Matrix((right, d, -nrm)).transposed().to_4x4()
            f.translation = root + p
            world = back @ f @ back.inverted()
            rest = m.rig.data.bones[f"Arm{i + 1}"].matrix_local
            rig.pose.bones[f"Arm{i + 1}"].matrix = world @ rest.to_3x3().to_4x4()
            bpy.context.view_layer.update()
    for o in (m.obj, m.glow, m.rig):
        o.hide_render = True
    bpy.ops.mesh.primitive_torus_add(major_radius=19, minor_radius=3.4, location=(0, 0, 0), major_segments=48)
    bpy.context.object.scale.z = 0.4
    bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, -20))
    scene.render.resolution_x, scene.render.resolution_y = 1200, 900
    for name, eye, target in (("kraken_pose", (30, 22, -52), (0, 9, 0)), ("kraken_pose_near", (2, 7, -36), (6, 9, 0))):
        camera(eye, target, 35)
        scene.render.filepath = os.path.join(HERE, "renders", name + ".jpg")
        bpy.ops.render.render(write_still=True)


ALL = [kraken_tentacle, kraken_head, kraken_eye, kraken_lid]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            made = build()
            if made and os.environ.get("SKIP_RENDER") != "1":
                pose_render(made)
