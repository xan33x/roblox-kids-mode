"""Подводный мир погружения (client/DiveScene): шесть биомов, у каждого две скальные стены, два
уступа с живностью, гнездо под яйцо и достопримечательность вдали. Категория dive.

Запуск: python art/harbor/dive.py [имя …]

Всё смотрит на зрителя: лицо в +Z. Стена 40×34 — ноль посередине, ярусы стыкуются по высоте 34.
Уступ — ноль там, где он выходит из стены, верх y = 0. Гнездо — верх y = 0, яйцо лежит в нуле.
Свечение (лава, грибы, жилы) — отдельная сетка Glow: цвет и неон ей даёт игра.
"""

import math
import os
import sys
from contextlib import contextmanager
from itertools import product

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit
from harborkit import MATERIALS, TO_BLENDER, BVHTree, Matrix, Model, Vector, bmesh, bpy, flat, noise, rgb, stone
from aquarium_decor import Deco, dune_sand, sunken, tint_leaf
from nature import Plant
from props import crystal

TAU = math.tau
UP = Vector((0, 1, 0))
BACK = TO_BLENDER.transposed()
NEAR = (0.45, 0.4, 1.2)


# --- Материалы ----------------------------------------------------------------------------


def edges(n, radius):
    """Рёбра граней: там скруглённая нормаль расходится с настоящей."""
    bev = n.t.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = radius
    geo = n.t.nodes.new("ShaderNodeNewGeometry")
    dot = n.t.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    n.t.links.new(bev.outputs[0], dot.inputs[0])
    n.t.links.new(geo.outputs["True Normal"], dot.inputs[1])
    return n.step(0.004, 0.1, n.math("SUBTRACT", 1.0, dot.outputs["Value"]))


def crag(n, light, mid, dark, edge, top=None, bottom=None, coat=(), strata=0.0, cover=0.45, rough=0.82, rim=0.42):
    """Рубленая скала: пятна трёх тонов, тонкие трещины, светлые кромки, налёт сверху, тёмный низ.
    top — пара цветов налёта, coat — цветные корки (кораллы, водоросли) пятнами."""
    big, fine = n.noise(n.pos, 0.2, 5), n.noise(n.pos, 1.9, 6, 0.66)
    t = n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.15))
    t = n.math("ADD", t, n.math("MULTIPLY", n.math("SUBTRACT", fine, 0.5), 0.55))
    if strata:
        wob = n.math("MULTIPLY", n.noise(n.pos, 0.25, 3), 5.0)
        t = n.math("ADD", t, n.math("MULTIPLY", n.math("SINE", n.math("ADD", n.math("MULTIPLY", n.height(), 4.2), wob)), strata))
    c = n.mix(n.step(0.22, 0.55, t), rgb(*dark), rgb(*mid))
    c = n.mix(n.step(0.5, 0.85, t), c, rgb(*light))
    for k, color in enumerate(coat):
        spot = n.step(0.57, 0.64, n.noise(n.scale(n.pos, (1, 1, 1.3 + 0.2 * k)), 0.42 + 0.17 * k, 5, 0.6, 0.3))
        c = n.mix(n.math("MULTIPLY", spot, 0.75), c, rgb(*color))
    line = n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.pos, 0.42, 4, 0.5, 0.8), 0.5))
    crack = n.step(0.014, 0.003, line)
    c = n.mix(n.math("MULTIPLY", crack, 0.75), c, rgb(*[v * 0.45 for v in dark]))
    up = n.axis(n.normal, 2)
    c = n.mix(n.math("MULTIPLY", n.step(0.1, -0.8, up), 0.6), c, rgb(*(bottom or [v * 0.6 for v in dark])))
    worn = n.math("MULTIPLY", edges(n, rim), n.step(0.3, 0.55, n.noise(n.pos, 1.1, 4)))
    c = n.mix(n.math("MULTIPLY", worn, 0.8), c, rgb(*edge))
    h = n.math("SUBTRACT", n.math("ADD", n.math("MULTIPLY", big, 0.6), n.math("MULTIPLY", fine, 0.7)), n.math("MULTIPLY", crack, 0.8))
    if top:
        patch = n.step(cover, cover + 0.12, n.math("ADD", n.noise(n.pos, 0.7, 6), n.math("MULTIPLY", up, 0.12)))
        g = n.math("MULTIPLY", n.step(0.2, 0.62, up), patch)
        c = n.mix(g, c, n.mix(n.noise(n.pos, 3.4, 4), rgb(*top[0]), rgb(*top[1])))
        h = n.math("ADD", h, n.math("MULTIPLY", g, 0.7))
    return c, rough, 0.0, h, 0.16


def ice(n, light, mid, deep, snow=True):
    """Лёд: тон зависит от наклона грани, внутри белые жилы и пузыри, кромки светятся."""
    up, side = n.axis(n.normal, 2), n.axis(n.normal, 0)
    t = n.math("ADD", n.math("MULTIPLY", up, 0.35), n.math("MULTIPLY", side, 0.22))
    t = n.math("ADD", n.math("ADD", t, 0.42), n.math("MULTIPLY", n.tint, 0.16))
    t = n.math("ADD", t, n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.pos, 0.35, 5), 0.5), 0.9))
    c = n.mix(n.step(0.1, 0.5, t), rgb(*deep), rgb(*mid))
    c = n.mix(n.step(0.45, 0.95, t), c, rgb(*light))
    vein = n.step(0.02, 0.004, n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.scale(n.pos, (1, 1, 0.5)), 0.5, 3, 0.5, 1.2), 0.5)))
    c = n.mix(n.math("MULTIPLY", vein, 0.6), c, rgb(240, 252, 255))
    c = n.mix(n.math("MULTIPLY", edges(n, 0.3), 0.85), c, rgb(246, 254, 255))
    h = n.math("MULTIPLY", n.noise(n.pos, 0.9, 3), 0.5)
    rough = 0.16
    if snow:
        g = n.math("MULTIPLY", n.step(0.35, 0.7, up), n.step(0.36, 0.5, n.noise(n.pos, 0.8, 5)))
        c = n.mix(g, c, n.mix(n.noise(n.pos, 2.0, 3), rgb(222, 238, 252), rgb(255, 255, 255)))
        h = n.math("ADD", h, g)
        rough = n.math("ADD", 0.16, n.math("MULTIPLY", g, 0.7))
    return c, rough, 0.0, h, 0.1


def reefy(low, mid, tip, grain=6.0):
    """Коралл из трубок: lp.z — от корня к кончику, поверхность в полипах."""
    def make(n):
        end = n.math("ADD", n.axis(n.lp, 2), n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.pos, 1.4, 4), 0.5), 0.5))
        v = n.voronoi(n.pos, grain)
        c = n.mix(n.step(0.0, 0.55, end), rgb(*low), rgb(*mid))
        c = n.mix(n.step(0.6, 1.0, end), c, rgb(*tip))
        c = n.mix(n.math("MULTIPLY", n.step(0.4, 0.1, v), 0.45), c, rgb(*tip))
        return c, 0.5, 0.0, n.step(0.55, 0.0, v), 0.06
    return make


def ridged(base, groove, rim):
    """Мозговик и настольный коралл: извилины, светлый край."""
    def make(n):
        w = n.noise(n.pos, 0.9, 1, 0.3, 0.7)
        ridge = n.step(0.08, 0.32, n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", w, 9.0)), 0.5)))
        c = n.mix(ridge, rgb(*groove), rgb(*base))
        c = n.mix(n.math("MULTIPLY", n.step(0.0, 0.9, n.axis(n.normal, 2)), 0.4), c, rgb(*rim))
        return c, 0.5, 0.0, ridge, 0.12
    return make


def bone(n):
    f, big = n.noise(n.pos, 2.6, 6, 0.65), n.noise(n.pos, 0.5, 4)
    c = n.mix(n.step(0.3, 0.7, big), rgb(178, 176, 166), rgb(238, 232, 212))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.72, f), 0.5), c, rgb(116, 118, 122))
    c = n.mix(n.math("MULTIPLY", n.step(0.0, -0.8, n.axis(n.normal, 2)), 0.6), c, rgb(70, 80, 112))
    return c, 0.6, 0.0, f, 0.08


def root(n, light, dark, moss):
    f = n.noise(n.scale(n.lp, (0.5, 4, 1)), 2.0, 6, 0.6)
    c = n.mix(n.step(0.3, 0.7, n.math("ADD", f, n.math("MULTIPLY", n.tint, 0.1))), rgb(*dark), rgb(*light))
    g = n.math("MULTIPLY", n.step(0.0, 0.7, n.axis(n.normal, 2)), n.step(0.4, 0.55, n.noise(n.pos, 0.8, 5)))
    c = n.mix(n.math("MULTIPLY", g, 0.9), c, n.mix(n.noise(n.pos, 4, 3), rgb(*moss[0]), rgb(*moss[1])))
    return c, 0.8, 0.0, n.math("ADD", f, n.math("MULTIPLY", g, 0.5)), 0.12


MOSS = ((44, 104, 48), (150, 192, 70))
MATERIALS.update({
    "c_pier": lambda n: crag(n, (250, 222, 166), (214, 172, 116), (148, 104, 82), (255, 244, 208), ((92, 150, 76), (182, 206, 96)), (96, 70, 84), ((186, 118, 108),), 0.16, 0.5, rim=0.16),
    "c_reef": lambda n: crag(n, (226, 200, 186), (170, 136, 146), (98, 76, 118), (255, 236, 214), ((226, 92, 138), (255, 176, 130)), (56, 48, 96), ((226, 86, 132), (48, 178, 168), (240, 168, 72)), 0.05, 0.44, rim=0.18),
    "c_mangrove": lambda n: crag(n, (150, 160, 124), (96, 112, 92), (46, 62, 62), (206, 212, 158), MOSS, (24, 40, 48), ((92, 122, 58),), 0.0, 0.34, rim=0.16),
    "c_ocean": lambda n: crag(n, (112, 134, 190), (62, 80, 134), (28, 38, 82), (170, 196, 246), ((36, 116, 150), (80, 180, 190)), (14, 18, 48), ((84, 64, 156),), 0.0, 0.56, 0.6),
    "c_volcanic": lambda n: crag(n, (112, 92, 96), (66, 52, 60), (30, 24, 32), (186, 132, 116), ((74, 62, 66), (128, 112, 112)), (56, 18, 18), ((112, 44, 38),), 0.0, 0.5, 0.62),
    "c_frozen": lambda n: ice(n, (232, 248, 255), (138, 204, 244), (54, 112, 190)),
    "ice_clear": lambda n: ice(n, (226, 250, 255), (110, 206, 250), (36, 108, 214), False),
    "ice_violet": lambda n: ice(n, (240, 230, 255), (168, 160, 250), (84, 72, 200), False),
    "snow": lambda n: flat(n, rgb(246, 251, 255), 0.85, 0, 0.12),
    "obsidian": crystal(86, 66, 104, (255, 186, 148)),
    "r_red": reefy((150, 20, 66), (250, 74, 96), (255, 222, 196)),
    "r_orange": reefy((186, 52, 26), (255, 134, 44), (255, 238, 150)),
    "r_purple": reefy((70, 32, 156), (158, 84, 240), (246, 200, 255)),
    "r_teal": reefy((14, 98, 126), (40, 206, 190), (224, 255, 226)),
    "r_yellow": reefy((190, 116, 20), (255, 206, 60), (255, 250, 200)),
    "r_pink": reefy((160, 28, 120), (252, 92, 178), (255, 222, 236)),
    "r_white": reefy((120, 132, 190), (206, 218, 250), (255, 255, 255)),
    "r_ember": reefy((60, 20, 30), (160, 44, 40), (255, 150, 70)),
    "t_brain": ridged((250, 190, 84), (168, 84, 44), (255, 236, 168)),
    "t_green": ridged((126, 206, 96), (34, 112, 88), (228, 250, 160)),
    "t_table": ridged((92, 176, 226), (34, 88, 168), (210, 244, 255)),
    "t_pink": ridged((250, 128, 160), (176, 44, 104), (255, 220, 214)),
    "inside": lambda n: flat(n, rgb(64, 26, 86), 0.8, 0, 0.3),
    "bone": bone,
    "root": lambda n: root(n, (170, 126, 84), (72, 50, 42), MOSS),
    "root_dark": lambda n: root(n, (112, 84, 66), (48, 36, 38), MOSS),
    "leaf_deep": lambda n: tint_leaf(n, rgb(48, 168, 84), rgb(10, 84, 66), rgb(178, 226, 84)),
    "leaf_kelp": lambda n: tint_leaf(n, rgb(150, 172, 52), rgb(56, 88, 34), rgb(238, 214, 92)),
    "leaf_blue": lambda n: tint_leaf(n, rgb(60, 120, 220), rgb(24, 40, 120), rgb(120, 236, 240)),
    "sandy": dune_sand,
    "ash": lambda n: stone(n, rgb(96, 84, 88), rgb(52, 44, 50), 0.0, 2.0),
    "plank": lambda n: sunken(n, rgb(184, 122, 74), rgb(88, 52, 38)),
    "horn": lambda n: stone(n, rgb(206, 178, 146), rgb(96, 66, 62), 0.0, 1.2),
    "glow": lambda n: (rgb(255, 220, 120), 0.5, 0.0, 0.0, 0.0),
})


# --- Набор --------------------------------------------------------------------------------


class Dive(Deco, Plant):
    def __init__(self, name, tex=int(os.environ.get("TEX", "1024")), seed=1, bevel=0.07):
        Model.__init__(self, "dive", name, tex, seed, bevel)
        self.puff = self.bm.verts.layers.float_vector.new("puff")
        self.light, self.extras = None, []
        self.spread = 0.45

    @contextmanager
    def glow(self):
        """Всё, что добавлено внутри, уходит в сетку Glow."""
        keep = (self.bm, self.lp, self.tint, self.puff, self.mats, self.two_sided)
        if self.light is None:
            bm = bmesh.new()
            layers = bm.verts.layers
            layers.float_vector.new("lp"), layers.float.new("tint"), layers.float_vector.new("puff")
            self.light = bm
        self.bm = self.light
        layers = self.bm.verts.layers
        self.lp, self.tint, self.puff = layers.float_vector["lp"], layers.float["tint"], layers.float_vector["puff"]
        self.mats, self.two_sided = [], set()
        yield
        self.bm, self.lp, self.tint, self.puff, self.mats, self.two_sided = keep

    def finish(self, view=NEAR, angle=50):
        super().finish(view, angle)

    def _export(self, obj, view):
        if self.light is not None:
            me = bpy.data.meshes.new("Glow")
            bmesh.ops.recalc_face_normals(self.light, faces=self.light.faces[:])
            self.light.to_mesh(me)
            self.light.free()
            for name in ("lp", "tint", "puff"):
                me.attributes.remove(me.attributes[name])
            m = bpy.data.materials.new("Glow")
            m.use_nodes = True
            bsdf = m.node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Base Color"].default_value = rgb(*GLOW.get(self.name, (120, 240, 255)))
            bsdf.inputs["Emission Color"].default_value = rgb(*GLOW.get(self.name, (120, 240, 255)))
            bsdf.inputs["Emission Strength"].default_value = 2.2
            me.materials.append(m)
            me.polygons.foreach_set("material_index", [0] * len(me.polygons))
            me.shade_smooth()
            o = bpy.data.objects.new("Glow", me)
            bpy.context.scene.collection.objects.link(o)
            o.select_set(True)
            self.extras.append(o)
        Plant._export(self, obj, view)

    # Скалы ---------------------------------------------------------------------------------

    def crag(self, center, size, mat, turn=0.0, tilt=(0.0, 0.0), jag=0.26, taper=0.12, bevel=0.075, extra=6, tint=None):
        """Рубленая глыба: коробка со сбитыми углами и сколами."""
        r = self.rng
        tmp = bmesh.new()
        for sx, sy, sz in product((-1, 1), repeat=3):
            k = 1 - (taper * r.uniform(0.4, 1.6) if sy > 0 else 0)
            tmp.verts.new((sx * (1 - r.uniform(0, jag)) * k, sy * (1 - r.uniform(0, jag * 0.7)), sz * (1 - r.uniform(0, jag)) * k))
        for _ in range(extra):
            p = [r.uniform(-0.72, 0.72) for _ in range(3)]
            p[r.randrange(3)] = r.choice((-1, 1)) * r.uniform(0.94, 1.1)
            tmp.verts.new(p)
        bmesh.ops.convex_hull(tmp, input=tmp.verts[:])
        bmesh.ops.delete(tmp, geom=[v for v in tmp.verts if not v.link_faces], context="VERTS")
        bmesh.ops.dissolve_limit(tmp, angle_limit=0.16, verts=tmp.verts[:], edges=tmp.edges[:])
        s = Vector(size) / 2
        for v in tmp.verts:
            v.co = Vector([v.co[i] * s[i] for i in range(3)])
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel * min(size), segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.triangulate(tmp, faces=tmp.faces[:])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        q = Matrix.Rotation(turn, 3, "Y") @ Matrix.Rotation(tilt[0], 3, "X") @ Matrix.Rotation(tilt[1], 3, "Z")
        verts = [Vector(center) + q @ v.co for v in tmp.verts]
        tmp.verts.index_update()
        faces = [tuple(v.index for v in f.verts) for f in tmp.faces]
        tmp.free()
        self.add(verts, faces, mat, verts, tint)

    def carve(self, mat, tris, layers=0.0, lumps=0.7, chips=0.5, voxel=0.62, seed=0.0):
        """Сплавляет всё, что собрано, в одну породу: слои, вымоины и сколы вместо отдельных глыб.
        layers — сила слоёв, lumps — крупные наплывы, chips — мелкие сколы."""
        me = bpy.data.meshes.new("carve")
        self.bm.to_mesh(me)
        o = bpy.data.objects.new("carve", me)
        bpy.context.scene.collection.objects.link(o)
        mod = o.modifiers.new("v", "REMESH")
        mod.mode, mod.voxel_size = "VOXEL", voxel
        me = self._apply(o, me)
        me.update()
        normals = [v.normal.copy() for v in me.vertices]
        for v, d in zip(me.vertices, normals):
            p = BACK @ v.co
            side = 1 - abs((BACK @ d).y)
            big = noise.fractal(p * 0.11 + Vector((seed, 3, 7)), 1.0, 2.0, 3)
            cut = noise.voronoi(Vector((p.x * 0.24 + seed, p.y * 0.15, p.z * 0.24)))[0]
            push = big * lumps * 2.0 - max(0.0, 0.34 - (cut[1] - cut[0])) * chips * 3.2
            if layers:
                w = p.y * 0.36 + noise.noise(p * 0.09 + Vector((seed, 0, 0))) * 2.2
                f = w - math.floor(w)
                hard = 0.55 + 0.45 * math.sin(math.floor(w) * 2.4 + seed)
                push += side * layers * ((min(1.0, f * 4) * min(1.0, (1 - f) * 1.7)) ** 0.7 * hard - 0.35)
            v.co = v.co + d * push
        mod = o.modifiers.new("d", "DECIMATE")
        mod.ratio = min(1, tris / max(1, len(me.polygons) * 2))
        me = self._apply(o, me)
        verts = [v.co.copy() for v in me.vertices]
        # Упрощение сетки изредка оставляет две одинаковые грани: берём одну.
        faces = list({frozenset(q.vertices): tuple(q.vertices) for q in me.polygons}.values())
        bpy.data.objects.remove(o)
        self.bm.clear()
        layers_ = self.bm.verts.layers
        self.lp = layers_.float_vector.get("lp") or layers_.float_vector.new("lp")
        self.tint = layers_.float.get("tint") or layers_.float.new("tint")
        self.puff = layers_.float_vector.get("puff") or layers_.float_vector.new("puff")
        self.mats = []
        back = [BACK @ v for v in verts]
        # Кромки: материал светлеет на изломах, тон меняется пятнами через шум.
        self.add(back, faces, mat, back, 0.0)

    def buttress(self, mat, seed_shift=0.0, count=6, deep=5.0, lean=0.1, wide=1.25, tall=(9, 17), jag=0.3):
        """Заготовка обрыва: столбы разной ширины и выступа, каждый из нескольких высоких глыб."""
        r = self.rng
        self.box((0, 0, -9.5), (44, 38, 4), mat)
        x = -20.0
        k = 0
        while x < 19:
            w = 40 / count * r.uniform(0.65, 1.4)
            out = deep * (0.5 + 0.5 * math.sin(k * 2.3 + seed_shift)) - 1.0
            y = -19.0
            while y < 17:
                h = r.uniform(*tall)
                z = out + r.uniform(-1.6, 1.6)
                self.crag((x + w / 2 + r.uniform(-0.8, 0.8), y + h / 2, -6 + z / 2), (w * wide * r.uniform(0.8, 1.15), h * 1.1, 6 + z + 3), mat, r.uniform(-0.3, 0.3), (r.uniform(-lean, lean), r.uniform(-lean, lean)), jag, 0.22, 0.04)
                y += h * 0.92
            x += w * 0.92
            k += 1

    def shard(self, at, way, r, length, mat, sides=6, neck=0.8, tint=None):
        """Кристалл, сосулька или шип: гранёный столбик с остриём."""
        at, d = Vector(at), Vector(way).normalized()
        self.tube([at, at + d * length * 0.1, at + d * length * neck, at + d * length], [r * 0.86, r, r * 0.8, r * 0.04], mat, sides, tint=tint, jitter=0.07)

    def cluster(self, at, way, r, length, mat, count=7, spread=0.6, sides=6):
        """Друза: крупный кристалл и мельче вокруг."""
        rng, d = self.rng, Vector(way).normalized()
        side = d.cross(Vector((0.3, 0.2, 0.9))).normalized()
        self.shard(at, d, r, length, mat, sides)
        for k in range(count):
            q = Matrix.Rotation(k / count * TAU + rng.uniform(-0.3, 0.3), 3, d) @ side
            size = rng.uniform(0.35, 0.72)
            self.shard(Vector(at) + q * r * 0.9, d + q * spread * rng.uniform(0.6, 1.4), r * size, length * size, mat, sides)

    def sight(self):
        self.bm.normal_update()  # с Blender 5.3 луч берёт готовые нормали, а у новых граней они нулевые
        self.tree = BVHTree.FromBMesh(self.bm)

    def hit(self, origin, way):
        at, normal, _, _ = self.tree.ray_cast(TO_BLENDER @ Vector(origin), TO_BLENDER @ Vector(way).normalized())
        return None if at is None else (BACK @ at, BACK @ normal)

    def front(self, count, box, lift=-1.0, gap=0.0):
        """Точки на лице модели: луч из +Z. lift — самый крутой уклон вниз, gap — не ближе друг к другу."""
        r, found = self.rng, []
        for _ in range(count * 30):
            if len(found) >= count:
                break
            got = self.hit((r.uniform(box[0], box[1]), r.uniform(box[2], box[3]), 60), (0, 0, -1))
            if got and got[1].y >= lift and all((got[0] - p).length > gap for p, _ in found):
                found.append(got)
        return found

    def above(self, count, box, gap=0.0, low=-3.0, flat_=0.5):
        """Точки сверху: луч вниз в прямоугольник (x0, x1, z0, z1)."""
        r, found = self.rng, []
        for _ in range(count * 30):
            if len(found) >= count:
                break
            got = self.hit((r.uniform(box[0], box[1]), 40, r.uniform(box[2], box[3])), (0, -1, 0))
            if got and got[1].y > flat_ and got[0].y > low and all((got[0] - p).length > gap for p, _ in found):
                found.append(got)
        return found

    # Живность ------------------------------------------------------------------------------

    def bush(self, at, normal, size, mat, arms=6, depth=2, thick=0.13, sides=6):
        """Ветвистый коралл: круглые кончики, светлее к концу."""
        r = self.rng
        up = (Vector(normal) * 0.7 + UP * 0.6).normalized()

        def grow(p, d, length, rad, left, start):
            pts, radii = [p], [rad]
            for i in range(3):
                d = (d + Vector((r.uniform(-1, 1), r.uniform(-0.2, 0.8), r.uniform(-1, 1))) * 0.2).normalized()
                p = p + d * length / 3
                pts.append(p)
                radii.append(rad * (1 - 0.09 * (i + 1)))
            stop = start + (1 - start) * (0.55 if left else 1)
            if not left:
                pts += [p + d * rad * 0.5, p + d * rad * 0.75]
                radii += [rad * 0.62, rad * 0.15]
            self.tube(pts, radii, mat, sides, caps=not left, tip=(start, stop), tint=0.0)
            if left:
                side = d.cross(Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1)))).normalized()
                for s in (-1, 1):
                    grow(p, (d + side * s * r.uniform(0.45, 0.8)).normalized(), length * 0.78, rad * 0.8, left - 1, stop)

        side = up.cross(Vector((0.2, 0.1, 0.97))).normalized()
        for k in range(arms):
            q = Matrix.Rotation(k / arms * TAU + r.uniform(-0.3, 0.3), 3, up) @ side
            lean = 0.0 if k == 0 else r.uniform(0.5, 1.0)
            grow(Vector(at) - up * size * 0.05 + q * size * 0.08, (up + q * lean).normalized(), size * r.uniform(0.38, 0.5), size * thick, depth - (k % 2), 0.0)

    def table(self, at, r, mat, height=1.0, lean=(0.0, 0.0), sides=18):
        """Настольный коралл: ножка и волнистая тарелка."""
        rng, off = self.rng, self.rng.uniform(0, 9)
        q = Matrix.Rotation(lean[0], 3, "X") @ Matrix.Rotation(lean[1], 3, "Z")
        c = Vector(at)
        prof = [(0.2, 0), (0.13, height * 0.45), (0.3, height * 0.8), (0.72, height * 0.98), (1.0, height * 1.16), (0.97, height * 1.24), (0.6, height * 1.1), (0.12, height * 1.02)]
        verts, faces = [], []
        for rad, y in prof:
            for k in range(sides):
                a = k / sides * TAU
                wave = 1 + rad * (0.09 * math.sin(a * 3 + off) + 0.06 * math.sin(a * 7 + off * 2))
                verts.append(c + q @ Vector((math.cos(a) * rad * r * wave, y + rad * 0.07 * r * math.sin(a * 5 + off), math.sin(a) * rad * r * wave)))
        for i in range(len(prof) - 1):
            for k in range(sides):
                j = (k + 1) % sides
                faces.append((i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j, i * sides + j))
        faces += [tuple(range(sides)), tuple(reversed([(len(prof) - 1) * sides + k for k in range(sides)]))]
        self.add(verts, faces, mat, verts, None)

    def pipes(self, at, normal, size, mat, count=6, inner="inside"):
        """Трубчатые губки: пучок труб с тёмным нутром и отогнутым краем."""
        r = self.rng
        up = (Vector(normal) * 0.4 + UP).normalized()
        for k in range(count):
            a = k * 2.4 + r.uniform(-0.3, 0.3)
            o = Vector((math.cos(a), 0, math.sin(a)))
            h, w = size * r.uniform(0.5, 1.0) * (1.15 if k == 0 else 1), size * r.uniform(0.13, 0.18)
            base = Vector(at) + o * size * 0.2 * (k > 0)
            d = (up + o * 0.32 * (k > 0)).normalized()
            self.tube([base, base + d * h * 0.35, base + d * h * 0.85, base + d * h, base + d * h * 0.99, base + d * h * 0.7],
                      [w * 0.72, w * 0.92, w, w * 1.18, w * 0.78, w * 0.6], mat, 9, caps=False, tip=(0, 1.0), axis=d)
            self.tube([base + d * h * 0.7, base + d * h * 0.72], w * 0.66, inner, 9, axis=d)

    def fan(self, at, normal, size, mat, sides=5):
        """Морской веер: плоская сетка веток лицом к зрителю."""
        r = self.rng

        def grow(p, a, length, rad, left, start):
            d = Vector((math.sin(a), math.cos(a), 0.12 * math.sin(a * 3)))
            q = p + d * length
            stop = start + (1 - start) * 0.4
            self.tube([p, p.lerp(q, 0.5) + Vector((0, 0, r.uniform(-0.05, 0.05) * size)), q], [rad, rad * 0.86, rad * 0.72], mat, sides, caps=left == 0, tip=(start, stop), tint=0.0)
            if left:
                for s in (-1, 1) if left < 4 else (-1, 0, 1):
                    grow(q, a + s * r.uniform(0.28, 0.5), length * 0.8, rad * 0.72, left - 1, stop)

        grow(Vector(at) - UP * 0.1, 0.0, size * 0.26, size * 0.05, 4, 0.0)

    def whorl(self, at, normal, size, mat, arms=16, tip=None):
        """Актиния: стебель и венец щупалец; tip — сетка Glow получает светлые кончики."""
        r = self.rng
        up = (Vector(normal) * 0.6 + UP * 0.6).normalized()
        side = up.cross(Vector((0.2, 0.1, 0.97))).normalized()
        at = Vector(at)
        self.tube([at - up * size * 0.1, at + up * size * 0.25, at + up * size * 0.5, at + up * size * 0.52], [size * 0.3, size * 0.24, size * 0.34, size * 0.1], mat, 10, tip=(0, 0.35))
        for k in range(arms):
            q = Matrix.Rotation(k * 2.4, 3, up) @ side
            far = math.sqrt((k + 0.5) / arms)
            p0 = at + up * size * 0.48 + q * size * 0.27 * far
            d = (up + q * far * 1.1).normalized()
            p1 = p0 + d * size * 0.32
            p2 = p1 + (d + q * 0.25 * far + side * r.uniform(-0.3, 0.3) + UP * 0.2).normalized() * size * 0.3
            self.tube([p0, p1, p2], [size * 0.065, size * 0.055, size * 0.045], mat, 5, tip=(0.35, 1.0), tint=0.0)
            if tip:
                with self.glow():
                    self.blob(p2, (size * 0.075,) * 3, "glow", 1)

    def ribbon(self, at, height, width, mat, lean=(0.0, 0.0), sway=0.6, steps=9, phase=None):
        """Длинная лента ламинарии с волной; height < 0 — свисает."""
        ph = self.rng.uniform(0, 6) if phase is None else phase
        pts, widths = [], []
        for i in range(steps):
            t = i / (steps - 1)
            wave = math.sin(t * 5 + ph) * sway * t
            pts.append(Vector(at) + Vector((lean[0] * t * t + wave, height * t, lean[1] * t * t + math.cos(t * 4 + ph) * sway * 0.6 * t)))
            widths.append(width * (math.sin((t * 0.9 + 0.08) * math.pi) ** 0.55 * (0.85 + 0.15 * math.cos(i * math.pi)) + 0.03))
        self.strip(pts, widths, (math.sin(ph) * 0.5, 0.05, 1), mat, cup=0.14)

    def creep(self, pts, r0, r1, mat, sides=8, knots=0.12):
        """Корень или жила через точки: сглажен, с утолщениями."""
        p = [Vector(v) for v in pts]
        p = [p[0] * 2 - p[1], *p, p[-1] * 2 - p[-2]]
        path = []
        for i in range(1, len(p) - 2):
            for s in range(4):
                t = s / 4
                a, b, c, d = p[i - 1 : i + 3]
                path.append(0.5 * (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t**3))
        path.append(p[-2])
        n = len(path) - 1
        self.tube(path, [(r0 + (r1 - r0) * i / n) * (1 + knots * math.sin(i * 1.9)) for i in range(n + 1)], mat, sides, jitter=0.06)
        return path

    def caps(self, at, normal, size, count=5, stalk="r_white", spread=1.0):
        """Светящиеся грибы-медузки: белые ножки, шляпки в сетке Glow."""
        r = self.rng
        for k in range(count):
            a = k * 2.4 + r.uniform(-0.4, 0.4)
            h = size * r.uniform(0.5, 1.0)
            base = Vector(at) + Vector((math.cos(a), 0, math.sin(a) * 0.7)) * size * 0.42 * spread * math.sqrt(k / count)
            top = base + (UP + Vector(normal) * 0.35 + Vector((math.cos(a), 0, math.sin(a))) * 0.3).normalized() * h
            self.tube([base - UP * 0.1, base.lerp(top, 0.5) + Vector(normal) * h * 0.08, top], [h * 0.09, h * 0.065, h * 0.075], stalk, 6)
            w = h * 0.36
            with self.glow():
                self.lathe(top - UP * w * 0.25, [(w * 0.3, 0.0), (w, -w * 0.1), (w * 0.96, w * 0.22), (w * 0.62, w * 0.62), (w * 0.12, w * 0.78)], "glow", 9)

    def shelf(self, wide, deep, mat, low=9.0, count=7):
        """Уступ, выходящий из стены: верх y = 0, книзу сужается."""
        r = self.rng
        self.crag((0, -1.4, deep * 0.36), (wide * 0.72, 3.0, deep * 1.15), mat, 0.05, (0.03, 0.0), 0.18, 0.05, extra=8)
        for k in range(count):
            s = (k / (count - 1) - 0.5) * 2
            z = deep * (0.62 - 0.4 * s * s) + r.uniform(-0.6, 0.6)
            h = r.uniform(2.2, 3.6)
            self.crag((s * wide * 0.43, -h / 2 - r.uniform(0.0, 0.7) - abs(s) * 0.5, z * 0.72), (wide / count * r.uniform(1.6, 2.2), h, deep * r.uniform(0.5, 0.72)), mat, r.uniform(-0.4, 0.4), (r.uniform(-0.08, 0.08), r.uniform(-0.08, 0.08)))
        for k in range(5):
            t = (k + 1) / 5
            self.crag((r.uniform(-0.22, 0.22) * wide * (1 - t * 0.5), -2 - low * t * 0.8, deep * 0.3 * (1 - t * 0.8)), (wide * (0.62 - 0.4 * t), low * 0.42, deep * (0.95 - 0.55 * t)), mat, r.uniform(-0.3, 0.3), (0.12, 0.0), 0.32, -0.25)


def bed(m, r, h, mat, wide=1.0, bowl=3.4):
    """Подушка гнезда: песок или пепел, в середине ямка под яйцо."""
    verts, faces = [], []
    rings, sides, off = 9, 30, m.rng.uniform(0, 50)
    for i in range(rings + 1):
        q = i / rings
        for k in range(sides):
            a = k / sides * TAU
            rad = r * q * (1 + 0.08 * math.sin(a * 3 + off) + 0.05 * math.sin(a * 5 + off * 2))
            x, z = math.cos(a) * rad * wide, math.sin(a) * rad
            y = h * (1 - q**2.6) - h
            y -= 0.7 * math.exp(-((rad / bowl) ** 4))
            y += 0.22 * math.exp(-(((rad - bowl * 1.25) / 1.0) ** 2)) + noise.noise(Vector((x * 0.3, z * 0.3, off))) * 0.35 * q
            verts.append((x, y - (2.6 if i == rings else 0), z))
    for i in range(rings):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    m.add(verts, faces, mat, verts, 0.0)


def mound(m, mat, wide=17.0, deep=12.0, low=13.0):
    """Скала под гнездом: рваный край из глыб, книзу уходит в глубину."""
    r = m.rng
    for k in range(15):
        a = k / 15 * TAU + r.uniform(-0.1, 0.1)
        x, z = math.cos(a) * wide * 0.72, math.sin(a) * deep * 0.72
        h = r.uniform(4.5, 7.5)
        top = -0.75 + r.uniform(-0.45, 0.45) + (1.5 if math.sin(a) < -0.3 else 0)
        m.crag((x, top - h / 2, z), (r.uniform(5.5, 8.5), h, r.uniform(5, 7.5)), mat, -a + r.uniform(-0.5, 0.5), (r.uniform(-0.1, 0.1), r.uniform(-0.1, 0.1)), 0.3)
    for k in range(9):
        a = k / 9 * TAU + 0.3
        m.crag((math.cos(a) * wide * 0.44, -5.6 - r.uniform(0, 3), math.sin(a) * deep * 0.46), (wide * 0.62, 9, deep * 0.62), mat, r.uniform(-1, 1), (0.1, 0.1), 0.3, -0.2)
    m.crag((0, -low, 0), (wide * 0.95, 11, deep * 0.95), mat, 0.3, (0, 0), 0.35, -0.5)


GLOW = {
    "dive_cliff_mangrove_a": (196, 255, 96), "dive_cliff_mangrove_b": (120, 255, 170),
    "dive_shelf_mangrove_a": (196, 255, 96), "dive_shelf_mangrove_b": (255, 206, 84),
    "dive_nest_mangrove": (190, 255, 100), "dive_land_mangrove": (120, 255, 150),
    "dive_cliff_ocean_a": (64, 226, 255), "dive_cliff_ocean_b": (190, 110, 255),
    "dive_shelf_ocean_a": (255, 96, 214), "dive_shelf_ocean_b": (84, 255, 226),
    "dive_nest_ocean": (72, 232, 255), "dive_land_ocean": (150, 120, 255),
    "dive_shelf_frozen_a": (150, 240, 255), "dive_nest_frozen": (150, 240, 255), "dive_land_frozen": (120, 220, 255),
    **{f"dive_{k}": (255, 112, 28) for k in ("cliff_volcanic_a", "cliff_volcanic_b", "shelf_volcanic_a", "shelf_volcanic_b", "nest_volcanic", "land_volcanic")},
}
CORALS = ("r_red", "r_orange", "r_purple", "r_teal", "r_yellow", "r_pink")
FACE = (-17.5, 17.5, -16, 16)
WALL_VIEW, SHELF_VIEW, NEST_VIEW = (0.35, 0.12, 1.3), (0.45, 0.4, 1.2), (0.28, 0.34, 1.2)


# --- 1. Солнечное мелководье --------------------------------------------------------------------


def ledges(m, mat, spots):
    """Козырьки на обрыве: [(x, y, ширина, вылет)]."""
    for x, y, w, out in spots:
        m.crag((x, y, out / 2 - 3), (w, 3.4, out + 7), mat, m.rng.uniform(-0.15, 0.15), (0.05, m.rng.uniform(-0.06, 0.06)), 0.3, 0.0, 0.05)


def perch(m, spots, count=5):
    """Точки на козырьках, ближе к краю: там растения видны целиком."""
    r, found = m.rng, []
    for x, y, w, out in spots:
        row = []
        for k in range(count):
            for back in (0.8, 1.8, 2.8):
                got = m.hit((x + (k / (count - 1) - 0.5) * w * 0.78, y + 7, out - back + r.uniform(-0.4, 0.3)), (0, -1, 0))
                if got and got[1].y > 0.4 and abs(got[0].y - y) < 4.5:
                    row.append(got)
                    break
        found.append(row)
    return found


def shoreline(m, spots):
    """Жизнь мелководья на стене: водоросли, морские звёзды, жёлуди, мелкие кораллы."""
    m.sight()
    r = m.rng
    m.barnacles(m.front(26, FACE), 0.5)
    for k, (p, d) in enumerate(m.front(4, (-14, 14, -13, 13), -0.4, 7)):
        q = d.to_track_quat("Y", "X").to_matrix()
        m.star(p + d * 0.05, 1.7, ("star_orange", "star_violet")[k % 2], q, tris=240)
    for i, row in enumerate(perch(m, spots, 7)):  # садики на козырьках
        for k, (p, d) in enumerate(row):
            if k % 3 == 1:
                m.bush(p, d, r.uniform(3.6, 5.2), CORALS[(i * 2 + k) % 6], 7, 1, 0.115, 5)
            elif k == 5 and i % 2:
                m.pipes(p, d, 4.4, "r_yellow", 5)
            else:
                m.tuft(p - UP * 0.3, "weed" if (k + i) % 3 else "weed_red", 8, r.uniform(4.5, 7.5), 0.85, 2.2)
    for k, (p, d) in enumerate(m.front(8, FACE, -0.2, 6)):
        m.bush(p + d * 0.2, d, r.uniform(2.8, 3.8), CORALS[(k * 5) % 6], 6, 1, 0.125, 5)
    for p, d in m.front(3, FACE, 0.1, 8):
        m.whorl(p, d, 2.8, "r_pink", 14)


def dive_cliff_pier_a():
    m = Dive("dive_cliff_pier_a", seed=101)
    spots = ((-11, -8, 13, 7), (6, -1, 15, 8), (-7, 9, 12, 6.5), (13, 12, 11, 6))
    m.buttress("c_pier", 0.4, 6)
    ledges(m, "c_pier", spots)
    m.carve("c_pier", 4000, 1.3, 0.6, 0.5)
    shoreline(m, spots)
    m.finish(view=WALL_VIEW)


def dive_cliff_pier_b():
    m = Dive("dive_cliff_pier_b", seed=102)
    spots = ((10, -10, 13, 7.5), (-9, -2, 14, 7), (8, 6, 11, 6), (-12, 13, 12, 7))
    m.buttress("c_pier", 2.2, 5)
    ledges(m, "c_pier", spots)
    m.carve("c_pier", 4000, 1.3, 0.6, 0.5, seed=4.0)
    shoreline(m, spots)
    m.finish(view=WALL_VIEW)


def sandtop(m, wide, deep, y=0.0):
    m.boulder((0, y - 0.35, deep * 0.4), (wide * 0.4, 0.75, deep * 0.42), "sandy", 3, 0, 0.12, 0.0)


def dive_shelf_pier_a():
    """Уступ с морской травой, ракушками и якорем."""
    m = Dive("dive_shelf_pier_a", seed=103)
    r = m.rng
    m.shelf(18, 11, "c_pier")
    sandtop(m, 18, 11)
    anchor = Matrix.Translation((-2.6, 0.3, 5.0)) @ Matrix.Rotation(-0.42, 4, "Z") @ Matrix.Rotation(-0.2, 4, "X") @ Matrix.Scale(1.7, 4)
    m.at = anchor
    m.tube([(0, 0.2, 0), (0, 3.6, 0)], [0.22, 0.17], "iron", 8)
    m.tube([(math.cos(t) * 1.4, 0.9 - math.sin(t) * 0.95, 0) for t in [k / 10 * math.pi for k in range(11)]], [0.05, 0.16, 0.18, 0.2, 0.22, 0.24, 0.22, 0.2, 0.18, 0.16, 0.05], "iron", 7)
    for s in (-1, 1):
        m.box((s * 1.36, 1.15, 0), (0.6, 0.75, 0.16), "iron", Matrix.Rotation(s * 0.5, 3, "Z"), chamfer=0.05)
    m.tube([(-0.95, 3.0, 0), (0.95, 3.0, 0)], 0.13, "iron", 7)
    m.tube([(math.cos(k / 12 * TAU) * 0.42, 3.95 + math.sin(k / 12 * TAU) * 0.42, 0) for k in range(12)], 0.1, "iron", 6, closed=True)
    m.at = None
    pts = [Vector((0.3, 6.6, 3.6)), Vector((2.6, 3.6, 5.2)), Vector((4.4, 0.7, 6.6)), Vector((6.4, 0.35, 5.4)), Vector((7.2, -1.6, 7.4)), Vector((7.0, -5.0, 7.8))]
    m.creep(pts, 0.17, 0.17, "rope", 6, 0.0)
    m.sight()
    for k, (p, _) in enumerate(m.above(13, (-7.5, 7.5, 0.5, 8.5), 1.6)):
        m.tuft(p - UP * 0.2, "weed" if k % 4 else "weed_red", 7, r.uniform(2.4, 5.0), 0.46, 1.2)
    for k, (p, d) in enumerate(m.above(4, (-7, 7, 4, 9), 2.4)):
        m.bush(p, d, r.uniform(2.0, 3.0), ("r_orange", "r_pink", "r_yellow")[k % 3], 6, 1)
    m.star(Vector((2.4, 0.42, 8.0)), 1.05, "star_orange", tris=300)
    m.scallop(Matrix.Translation((-5.6, 0.3, 7.4)) @ Matrix.Rotation(-0.5, 4, "X"), 1.3, "shell_pink", "shell_inner")
    m.barnacles(m.front(22, (-8, 8, -8, 0)), 0.36)
    m.finish(view=SHELF_VIEW)


def dive_shelf_pier_b():
    """Уступ под клад: песок, сваи старого причала с сетью, губки."""
    m = Dive("dive_shelf_pier_b", seed=104)
    r = m.rng
    m.shelf(20, 12, "c_pier")
    sandtop(m, 20, 12)
    for x, z, h, a in ((-7.4, 3.4, 9.5, 0.1), (-4.6, 2.2, 7.0, -0.07), (7.2, 2.6, 8.4, -0.12)):
        q = Matrix.Rotation(a, 3, "Z")
        base = Vector((x, -0.6, z))
        m.tube([base, base + q @ Vector((0, h * 0.5, 0)), base + q @ Vector((0, h, 0)), base + q @ Vector((0, h + 0.4, 0))], [0.78, 0.72, 0.68, 0.4], "plank", 11, jitter=0.05)
        for y in (0.45, 0.52, 0.59):
            m.tube([base + q @ Vector((math.cos(k / 14 * TAU) * 0.8, h * y, math.sin(k / 14 * TAU) * 0.8)) for k in range(14)], 0.12, "rope", 5, closed=True)
    grid = [[Vector((-7.3 + 2.7 * j / 5, 7.2 - i * 1.05 - 0.9 * math.sin(j / 5 * math.pi), 3.6 - 1.2 * j / 5 + 0.7 * math.sin(i * 0.8))) for j in range(6)] for i in range(6)]
    for row in grid:
        m.tube(row, 0.055, "rope", 4)
    for j in range(6):
        m.tube([row[j] for row in grid], 0.055, "rope", 4)
    m.sight()
    for k, (p, _) in enumerate(m.above(9, (-8.5, 8.5, 0.5, 4), 1.8, flat_=0.7)):
        m.tuft(p - UP * 0.2, "weed", 7, r.uniform(2.6, 4.6), 0.46, 1.2)
    m.pipes((6.2, 0.1, 6.6), UP, 3.4, "r_yellow", 6)
    m.bush((-6.4, 0.0, 7.2), UP, 3.0, "r_red", 7, 2, 0.1)
    m.blob((3.9, 0.2, 8.6), (1.2, 0.95, 1.1), "t_brain", 3, 0.06)
    m.barnacles(m.front(24, (-9, 9, -8, 6)), 0.36)
    m.finish(view=SHELF_VIEW)


def dive_nest_pier():
    """Гнездо мелководья: песок, венец из окатанных камней, ракушки и трава."""
    m = Dive("dive_nest_pier", seed=105)
    r = m.rng
    mound(m, "c_pier")
    bed(m, 10.2, 1.1, "sandy", 1.22)
    for k in range(13):
        a = k / 13 * TAU + 0.12
        s = r.uniform(0.95, 1.5) * (0.8 if math.sin(a) > 0.4 else 1.15)
        m.boulder((math.cos(a) * 4.7, 0.15, math.sin(a) * 4.3), (s * 1.15, s * 0.95, s), "pebble", 3, 7, 0.18)
    m.sight()
    for k in range(10):
        a = math.pi + (k + 0.5) / 10 * math.pi
        p = Vector((math.cos(a) * r.uniform(6.6, 9.6), 0, math.sin(a) * r.uniform(6.0, 7.6)))
        m.tuft(p - UP * 0.5, "weed" if k % 3 else "weed_red", 8, r.uniform(3.4, 6.2), 0.55, 1.5)
    m.bush((-8.6, -0.2, -1.0), UP, 4.2, "r_red", 6, 2, 0.095, 8)
    m.bush((9.4, -0.3, -0.4), UP, 3.8, "r_orange", 6, 2, 0.1, 8)
    m.pipes((7.4, -0.2, -4.4), UP, 4.6, "r_purple", 7)
    m.table((-7.0, -0.3, -4.8), 3.0, "t_table", 2.6, (0.1, 0.1))
    m.blob((10.6, -0.2, 3.4), (1.7, 1.3, 1.6), "t_brain", 3, 0.06)
    m.whorl((-10.4, -0.4, 3.0), UP, 2.4, "r_pink", 20)
    for x, z, a, s, mat in ((-6.2, 5.6, 0.5, 1.5, "shell_pink"), (6.4, 5.8, -0.7, 1.3, "shell_orange"), (-3.4, 7.4, 1.6, 0.9, "shell_violet")):
        m.scallop(Matrix.Translation((x, -0.2, z)) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Rotation(-0.45, 4, "X"), s, mat, "shell_inner")
    m.star(Vector((3.2, -0.05, 7.0)), 1.25, "star_orange", tris=420)
    m.star(Vector((-8.8, -0.2, 5.6)), 0.9, "star_violet", tris=300)
    m.spiral((8.6, 0.1, 6.0), 1.0, "shell_blue", Matrix.Rotation(1.35, 3, "X"))
    for k in range(4):
        m.blob((-1.6 + k * 1.15, -0.05, 7.6 - 0.4 * (k % 2)), (0.24,) * 3, "pearl", 2)
    m.barnacles(m.front(30, (-13, 13, -10, -1)), 0.4)
    m.finish(view=NEST_VIEW)


def dive_land_pier():
    """Широкая терраса под обломок корабля: песок, бочки, сломанные шпангоуты, лес травы."""
    m = Dive("dive_land_pier", seed=106)
    r = m.rng
    m.shelf(34, 17, "c_pier", 13, 11)
    sandtop(m, 34, 17)
    m.sight()
    for x, a, h in ((-14.2, 0.5, 6.5), (-11.6, 0.36, 8.0), (13.2, -0.4, 7.2)):
        m.creep([(x, -0.6, 7), (x + a * 2.5, h * 0.4, 7.4), (x + a * 1.6, h * 0.8, 6.8), (x - a * 1.4, h, 6)], 0.46, 0.24, "plank", 6)
    for x, z, a in ((-10.4, 12.4, 0.4), (10.8, 12.0, 1.2)):
        m.at = Matrix.Translation((x, 1.1, z)) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Rotation(1.35, 4, "Z") @ Matrix.Scale(1.5, 4)
        m.lathe((0, -0.95, 0), [(0.58, 0), (0.7, 0.5), (0.75, 0.95), (0.7, 1.4), (0.58, 1.9), (0.5, 1.9), (0.5, 1.75)], "plank", 14)
        for y in (-0.62, 0.62):
            m.tube([(0, y - 0.09, 0), (0, y + 0.09, 0)], 0.72, "iron", 14)
        m.at = None
    for k, (p, _) in enumerate(m.above(20, (-15, 15, 1, 14), 2.0)):
        m.tuft(p - UP * 0.3, "weed" if k % 4 else "weed_red", 7, r.uniform(3.0, 6.0), 0.55, 1.5)
    for k, (p, d) in enumerate(m.above(6, (-15, 15, 8, 15), 4)):
        m.bush(p, d, r.uniform(2.6, 3.8), CORALS[k], 6, 1)
    m.finish(view=SHELF_VIEW)


# --- 2. Коралловый риф ------------------------------------------------------------------------


def reef_wall(m, seed_shift, spots):
    r = m.rng
    m.buttress("c_reef", seed_shift, 6, 5.5, 0.16, 1.3, (7, 12), 0.36)
    ledges(m, "c_reef", spots)
    m.carve("c_reef", 3800, 0.0, 1.15, 0.8, seed=seed_shift)
    m.sight()
    for i, row in enumerate(perch(m, spots, 5)):
        for k, (p, d) in enumerate(row):
            if k == 1:
                m.table(p - UP * 0.4, r.uniform(3.4, 4.4), ("t_table", "t_pink", "t_green")[i % 3], 3.0, (0.16, 0.1), 16)
            elif k == 3:
                m.pipes(p, d, r.uniform(5.0, 6.6), ("r_yellow", "r_purple", "r_teal")[(i + int(seed_shift)) % 3], 5)
            else:
                m.bush(p, d, r.uniform(4.6, 6.4), CORALS[(k + i * 2 + int(seed_shift)) % 6], 7, 1, 0.11, 5)
    for k, (p, d) in enumerate(m.front(17, FACE, -0.3, 4.2)):
        kind = k % 6
        if kind in (0, 3):
            m.bush(p, d, r.uniform(3.4, 4.8), CORALS[(k * 5 + int(seed_shift)) % 6], 6, 1, 0.125, 5)
        elif kind == 1:
            m.blob(p, (r.uniform(1.7, 2.5),) * 3, ("t_brain", "t_green")[k % 4 // 2], 2, 0.06)
        elif kind == 2:
            m.fan(p + d * 0.2, d, r.uniform(4.6, 6.2), ("r_pink", "r_purple", "r_orange")[k % 3], 4)
        elif kind == 4:
            m.whorl(p, d, 3.0, "r_pink" if k % 4 else "r_teal", 14)
        else:
            m.table(p - UP * 0.4 + d * 1.2, r.uniform(2.4, 3.4), ("t_table", "t_pink")[k % 2], 1.3, (0.2, 0.0), 14)


def dive_cliff_reef_a():
    m = Dive("dive_cliff_reef_a", seed=111)
    reef_wall(m, 0.0, ((-10, -9, 13, 7), (9, -3, 13, 7.5), (-8, 7, 12, 6.5)))
    m.finish(view=WALL_VIEW)


def dive_cliff_reef_b():
    m = Dive("dive_cliff_reef_b", seed=112)
    reef_wall(m, 2.3, ((9, -11, 13, 7), (-9, -1, 13, 7.5), (10, 9, 12, 6.5)))
    m.finish(view=WALL_VIEW)


def dive_shelf_reef_a():
    """Лестница настольных кораллов и ветвистые кусты."""
    m = Dive("dive_shelf_reef_a", seed=113)
    r = m.rng
    m.shelf(18, 11, "c_reef")
    for x, z, rad, h, mat in ((-4.6, 3.6, 4.0, 3.2, "t_table"), (-1.4, 2.4, 3.4, 5.6, "t_pink"), (-6.4, 6.4, 2.6, 1.6, "t_green"), (1.0, 6.8, 2.2, 1.3, "t_table")):
        m.table((x, -0.2, z), rad, mat, h, (r.uniform(-0.1, 0.12), r.uniform(-0.1, 0.1)), 22)
    m.bush((5.0, -0.2, 3.6), UP, 5.2, "r_red", 9, 2, 0.085)
    m.bush((7.2, -0.6, 6.4), UP, 3.4, "r_yellow", 7, 2, 0.1)
    m.bush((3.6, -0.3, 8.0), UP, 2.6, "r_purple", 7, 1)
    m.whorl((-2.4, -0.3, 8.8), UP, 2.4, "r_pink", 20)
    m.sight()
    for k, (p, d) in enumerate(m.front(8, (-8, 8, -7.5, -1), -0.5, 2.6)):
        m.bush(p, d, r.uniform(1.8, 2.8), CORALS[k % 6], 5, 1, 0.12, 5)
    m.finish(view=SHELF_VIEW)


def dive_shelf_reef_b():
    """Трубчатые губки, мозговик и морской веер."""
    m = Dive("dive_shelf_reef_b", seed=114)
    r = m.rng
    m.shelf(19, 11, "c_reef")
    m.pipes((-5.0, -0.3, 4.0), UP, 7.2, "r_purple", 9)
    m.pipes((-7.8, -0.5, 6.6), UP, 3.6, "r_teal", 6)
    m.blob((1.0, 0.2, 5.4), (2.9, 2.2, 2.6), "t_brain", 4, 0.05)
    m.blob((4.4, -0.1, 7.6), (1.5, 1.1, 1.4), "t_green", 3, 0.06)
    m.fan((5.6, -0.3, 3.0), UP, 8.0, "r_orange", 5)
    m.fan((-0.8, -0.3, 1.6), UP, 7.0, "r_pink", 5)
    m.bush((8.0, -0.6, 5.8), UP, 3.2, "r_yellow", 7, 2, 0.1)
    m.whorl((-2.4, -0.4, 8.2), UP, 2.3, "r_teal", 18)
    m.sight()
    for k, (p, d) in enumerate(m.front(8, (-8, 8, -7.5, -1), -0.5, 2.6)):
        m.bush(p, d, r.uniform(1.8, 2.8), CORALS[(k + 3) % 6], 5, 1, 0.12, 5)
    m.finish(view=SHELF_VIEW)


def dive_nest_reef():
    """Гнездо рифа: живой венец из кораллов, сзади настоящий сад."""
    m = Dive("dive_nest_reef", seed=115)
    r = m.rng
    mound(m, "c_reef")
    bed(m, 10.2, 1.1, "sandy", 1.22)
    for k in range(16):
        a = k / 16 * TAU + 0.1
        front = math.sin(a) > 0.35
        p = Vector((math.cos(a) * 4.8, -0.25, math.sin(a) * 4.4))
        if k % 4 == 2:
            m.blob(p, (1.15, 0.9, 1.1), ("t_brain", "t_green")[k % 8 // 4], 3, 0.06)
        elif k % 4 == 0:
            m.table(p, 1.35, ("t_pink", "t_table")[k % 8 // 4], 0.8 if front else 1.4, (0.1 * math.sin(a), 0), 16)
        else:
            m.bush(p, Vector((math.cos(a), 0.6, math.sin(a))), 1.5 if front else 2.5, CORALS[k % 6], 4, 1, 0.14, 6)
    m.table((-8.8, -0.4, -3.2), 4.2, "t_table", 4.2, (0.12, 0.1), 24)
    m.table((-10.6, -0.6, 0.6), 3.0, "t_pink", 2.2, (0.1, 0.12), 20)
    m.bush((8.8, -0.4, -2.6), UP, 6.4, "r_red", 8, 2, 0.08, 8)
    m.pipes((5.6, -0.3, -6.4), UP, 6.4, "r_purple", 7)
    m.fan((-3.6, -0.4, -7.2), UP, 9.0, "r_pink", 4)
    m.fan((11.6, -0.8, -3.8), UP, 7.0, "r_orange", 4)
    m.bush((11.0, -0.8, 2.6), UP, 3.8, "r_yellow", 6, 2, 0.1, 8)
    m.blob((-8.4, -0.4, 5.2), (1.9, 1.4, 1.8), "t_brain", 3, 0.06)
    m.whorl((8.2, -0.5, 6.0), UP, 2.8, "r_teal", 16)
    m.whorl((-11.4, -0.9, 4.2), UP, 2.2, "r_pink", 12)
    m.star(Vector((-3.4, -0.1, 7.2)), 1.2, "star_violet", tris=400)
    m.scallop(Matrix.Translation((4.4, -0.2, 7.4)) @ Matrix.Rotation(-0.4, 4, "Y") @ Matrix.Rotation(-0.45, 4, "X"), 1.4, "shell_orange", "shell_inner")
    m.finish(view=NEST_VIEW)


def dive_land_reef():
    """Коралловая арка: сквозь неё видна вода, на своде сад."""
    m = Dive("dive_land_reef", seed=116)
    r = m.rng
    for k in range(17):
        a = -0.35 + (math.pi + 0.7) * k / 16
        thick = 6.2 - 2.0 * math.sin(max(0, min(math.pi, a)))
        m.crag((math.cos(a) * 11.5, math.sin(a) * 12.5, 4 + r.uniform(-0.6, 0.6)), (thick * 1.25, thick * 1.1, 8), "c_reef", r.uniform(-0.3, 0.3), (r.uniform(-0.15, 0.15), a), 0.34, 0.05, 0.11)
    for s in (-1, 1):
        for k in range(5):
            m.crag((s * (12 + r.uniform(-2, 3)), -6 - k * 4, 1.5 + r.uniform(-1, 1)), (11 - k, 7, 11 - k), "c_reef", r.uniform(-0.5, 0.5), (0.1, 0), 0.32)
    m.sight()
    for k, (p, d) in enumerate(m.front(28, (-18, 18, -16, 18), -0.6, 2.8)):
        kind = k % 7
        if kind in (0, 3):
            m.bush(p, d, r.uniform(3.0, 4.6), CORALS[k % 6], 6, 1, 0.11, 5)
        elif kind == 1:
            m.table(p + d * 0.9, r.uniform(2.2, 3.4), ("t_table", "t_pink", "t_green")[k % 3], 1.4, (0.2, 0.1), 16)
        elif kind == 2:
            m.pipes(p, d, r.uniform(3.0, 4.4), ("r_purple", "r_yellow")[k % 2], 5)
        elif kind == 4:
            m.fan(p, d, r.uniform(4, 5.6), ("r_pink", "r_orange")[k % 2], 4)
        elif kind == 5:
            m.blob(p, (r.uniform(1.4, 2.0),) * 3, "t_brain", 2, 0.06)
        else:
            m.whorl(p, d, 2.4, "r_teal", 14)
    for k, (p, d) in enumerate(m.above(6, (-9, 9, 0, 8), 3, low=6)):
        m.bush(p, d, r.uniform(3.4, 5.0), CORALS[(k * 2 + 1) % 6], 5, 2, 0.085, 5)
    for k in range(9):
        x = -7 + k * 1.75
        got = m.hit((x, 4, 5), (0, 1, 0))
        if got:
            m.ribbon(got[0] + UP * 0.2, -r.uniform(3, 6), 0.55, "weed", sway=0.4)
    m.finish(view=(0.3, 0.1, 1.3))


# --- 3. Джунгли из водорослей ------------------------------------------------------------------


def jungle_wall(m, seed_shift):
    r = m.rng
    m.buttress("c_mangrove", seed_shift, 7, 6.0, 0.08, 1.2, (12, 20), 0.26)
    spots = ((-10 + seed_shift * 9, -8, 13, 7.5), (9 - seed_shift * 9, 5, 13, 7.5))
    ledges(m, "c_mangrove", spots)
    m.carve("c_mangrove", 3800, 0.5, 0.7, 0.9, seed=seed_shift)
    m.sight()
    for k in range(6):  # корни ползут по стене
        x0, pts = -15 + k * 6 + r.uniform(-1.5, 1.5), []
        for i in range(7):
            y = 18 - i * 6
            got = m.hit((x0 + 3.4 * math.sin(i * 0.9 + k + seed_shift), y, 60), (0, 0, -1))
            if got:
                pts.append(got[0] + Vector((0, 0, 0.35)))
        if len(pts) > 3:
            path = m.creep(pts, r.uniform(1.0, 1.5), 0.5, "root", 6)
            for j in (6, 18):
                if j < len(path) - 1:
                    p = path[j]
                    m.creep([p, p + Vector((r.uniform(-2, 2), -2, 0.7)), p + Vector((r.uniform(-3.5, 3.5), -4.6, 0.3))], 0.34, 0.1, "root", 5)
    for i, row in enumerate(perch(m, spots, 7)):
        for k, (p, d) in enumerate(row):
            if k % 2:
                m.tuft(p - UP * 0.3, "leaf_deep", 9, r.uniform(4.5, 6.5), 1.15, 2.6)
            else:
                m.ribbon(p, r.uniform(8, 13), 1.3, "leaf_kelp", (r.uniform(-1.5, 1.5), 1.0), 0.9, 9)
    for k, (p, d) in enumerate(m.front(14, FACE, 0.0, 3.4)):
        p = p + Vector((0, 0, 0.5))
        if k % 3 == 0:
            m.caps(p, d, r.uniform(2.6, 4.0), 6, "r_yellow")
        elif k % 3 == 1:
            m.tuft(p, "leaf_deep", 8, r.uniform(4.0, 6.0), 1.0, 2.4)
        else:
            for _ in range(3):
                m.ribbon(p + Vector((r.uniform(-1, 1), 0, 0.3)), -r.uniform(5, 11), 0.95, "leaf_kelp", (0, 0.8), 0.5)


def dive_cliff_mangrove_a():
    m = Dive("dive_cliff_mangrove_a", seed=121)
    jungle_wall(m, 0.0)
    m.finish(view=WALL_VIEW)


def dive_cliff_mangrove_b():
    m = Dive("dive_cliff_mangrove_b", seed=122)
    jungle_wall(m, 1.8)
    m.finish(view=WALL_VIEW)


def dive_shelf_mangrove_a():
    """Лес ламинарии на мшистом уступе."""
    m = Dive("dive_shelf_mangrove_a", seed=123)
    r = m.rng
    m.shelf(18, 11, "c_mangrove")
    m.sight()
    for k, (p, _) in enumerate(m.above(15, (-7.5, 7.5, 0.5, 8), 1.3)):
        for j in range(2):
            m.ribbon(p - UP * 0.3 + Vector((r.uniform(-0.5, 0.5), 0, r.uniform(-0.5, 0.5))), r.uniform(9, 17), r.uniform(0.9, 1.4), "leaf_kelp" if k % 3 else "leaf_deep", (r.uniform(-2, 2), r.uniform(0, 2)), 1.0, 12)
    for k, (p, _) in enumerate(m.above(8, (-8, 8, 5, 9.5), 1.6)):
        m.tuft(p - UP * 0.2, "leaf_deep", 8, r.uniform(2.0, 3.4), 0.7, 1.6)
    for x, z in ((-5.2, 8.0), (3.6, 8.6)):
        m.caps((x, -0.2, z), Vector((0, 0, 1)), 2.6, 6, "r_yellow")
    m.finish(view=SHELF_VIEW)


def dive_shelf_mangrove_b():
    """Пень мангра обнимает уступ корнями, в дупле свет."""
    m = Dive("dive_shelf_mangrove_b", seed=124)
    r = m.rng
    m.shelf(19, 11, "c_mangrove")
    m.tube([(0, -0.5, 4), (0.2, 2, 4), (0.4, 4.6, 3.8), (0.2, 7.0, 3.6), (0, 7.6, 3.6), (0, 6.4, 3.6)], [3.0, 2.3, 2.1, 2.4, 2.0, 1.7], "root_dark", 14, jitter=0.07)
    for k in range(11):
        a = k / 11 * TAU + 0.2
        d = Vector((math.cos(a), 0, math.sin(a)))
        far = r.uniform(5.5, 8.5)
        m.creep([Vector((0, 3.4 + r.uniform(-1, 1), 4)) + d * 1.6, Vector((0, 2.6, 4)) + d * 3.4, Vector((0, 0.4, 4)) + d * far * 0.75, Vector((0, -1.6 if d.z > 0 else 0, 4)) + d * far, Vector((0, -5.5 if d.z > 0 else -0.4, 3.6)) + d * far * 1.02], r.uniform(0.7, 0.95), 0.22, "root", 7)
    for k in range(5):
        a = k / 5 * TAU
        m.creep([(math.cos(a) * 1.8, 6.6, 3.6 + math.sin(a) * 1.8), (math.cos(a) * 2.8, 8.6, 3.6 + math.sin(a) * 2.6), (math.cos(a) * 2.4, 11 + r.uniform(-1, 1.5), 3.6 + math.sin(a) * 2.2)], 0.62, 0.12, "root_dark", 6)
    with m.glow():
        m.blob((0.3, 3.2, 5.9), (0.95, 1.4, 0.5), "glow", 3)
    m.sight()
    for k, (p, d) in enumerate(m.above(7, (-8, 8, 1, 9), 2.4, flat_=0.35)):
        if k % 2:
            m.caps(p, d, r.uniform(1.8, 2.8), 5, "r_yellow")
        else:
            m.tuft(p, "leaf_deep", 8, 3.2, 0.75, 1.7)
    for k in range(7):
        m.ribbon((-7 + k * 2.3, -1.5, 8.2), -r.uniform(4, 8), 0.8, "leaf_kelp", (0, 0.6), 0.5)
    m.finish(view=SHELF_VIEW)


def dive_nest_mangrove():
    """Гнездо джунглей: сплетено из корней, вокруг папоротники и светящиеся грибы."""
    m = Dive("dive_nest_mangrove", seed=125)
    r = m.rng
    mound(m, "c_mangrove")
    bed(m, 10.2, 1.1, "sandy", 1.22)
    for k in range(9):  # венок из корней: каждый обходит гнездо по своей дуге
        a0, y = k * 2.4, 0.0 + 0.32 * (k % 4)
        rad = 4.6 + 0.35 * (k % 3)
        pts = [(math.cos(a0 + t) * rad * (1 + 0.05 * math.sin(t * 3 + k)), y + 0.35 * math.sin(t * 2.2 + k) - (0.35 if math.sin(a0 + t) > 0.3 else 0), math.sin(a0 + t) * rad * 0.93) for t in [i * 0.55 for i in range(8)]]
        m.creep(pts, 0.52, 0.26, "root" if k % 2 else "root_dark", 7)
    for a, h in ((2.6, 11), (3.5, 14), (4.4, 12), (5.6, 13), (0.3, 9)):  # большие корни уходят вверх
        d = Vector((math.cos(a) * 1.25, 0, -abs(math.sin(a)) if a > 1 else 0.2))
        m.creep([d * 5, d * 8 + UP * 1.4, d * 9.6 + UP * h * 0.5, d * 9 + UP * h], 1.25, 0.6, "root", 8)
    m.sight()
    for k in range(11):
        a = math.pi * (0.92 + 1.16 * (k + 0.5) / 11)
        p = Vector((math.cos(a) * r.uniform(7, 11), -0.6, math.sin(a) * r.uniform(6, 8)))
        if k % 2:
            m.tuft(p, "leaf_deep", 9, r.uniform(3.4, 5.4), 0.95, 2.4)
        else:
            m.ribbon(p, r.uniform(9, 15), 1.3, "leaf_kelp", (r.uniform(-2, 2), 0.5), 1.0, 12)
            m.ribbon(p + Vector((0.8, 0, 0.4)), r.uniform(7, 11), 1.1, "leaf_deep", (r.uniform(-2, 2), 0.5), 1.0, 11)
    for x, z, s in ((-7.6, 4.6, 2.8), (8.0, 4.2, 3.2), (-9.6, 0.6, 3.8), (10.4, -0.8, 3.6), (4.2, 7.4, 1.7)):
        m.caps((x, -0.4, z), Vector((0, 0, 0.4)), s, 7, "r_yellow")
    m.tuft((-4.4, -0.3, 7.0), "leaf_deep", 8, 1.9, 0.7, 1.6)
    m.spiral((0.6, 0.0, 7.6), 0.95, "shell_orange", Matrix.Rotation(1.4, 3, "X"))
    for k in range(9):
        m.ribbon((-11 + k * 2.7, -2.0, 8.6 - abs(k - 4) * 0.6), -r.uniform(4, 9), 0.85, "leaf_kelp", (0, 0.6), 0.5)
    m.finish(view=NEST_VIEW)


def dive_land_mangrove():
    """Каменный идол-рыба, заросший корнями: глаза и рот светятся."""
    m = Dive("dive_land_mangrove", seed=126)
    r = m.rng
    m.shelf(32, 15, "c_mangrove", 13, 10)
    for y, w, h in ((3.2, 17, 6.6), (9.6, 15.5, 7.0), (15.6, 13.0, 6.0)):
        m.crag((0, y, 5), (w, h, 11), "c_mangrove", 0.0, (0, 0), 0.12, 0.06, 0.07, 3)
    m.crag((0, 19.8, 4.6), (8.5, 3.6, 7.5), "c_mangrove", 0.0, (0, 0), 0.12, 0.2)
    for s in (-1, 1):  # глаза в каменных кольцах, брови, плавники-уши
        c = Vector((s * 3.7, 11.6, 10.5))
        m.tube([c + Vector((math.cos(k / 16 * TAU) * 2.1, math.sin(k / 16 * TAU) * 2.1, 0.1)) for k in range(16)], 0.62, "c_mangrove", 7, closed=True)
        with m.glow():
            m.blob(c, (1.55, 1.55, 0.6), "glow", 3)
        m.crag(c + Vector((s * 0.2, 2.9, 0.5)), (5.4, 1.5, 2.2), "c_mangrove", 0, (0, s * 0.24), 0.12)
        for j in range(4):
            m.crag((s * (8.8 + j * 0.75), 13.2 - j * 3.0, 4.6), (4.6 - j * 0.5, 2.6, 2.4), "c_mangrove", 0, (0, s * (0.55 - j * 0.28)), 0.15, 0.1)
    with m.glow():
        m.box((0, 4.9, 10.1), (8.2, 2.3, 0.5), "glow")
    for k in range(7):  # зубы
        x = -3.6 + k * 1.2
        m.crag((x, 5.9 if k % 2 else 3.9, 10.6), (1.05, 1.9, 1.1), "c_mangrove", 0, (0, 0), 0.12, 0.3 if k % 2 == 0 else -0.3, 0.1, 2)
    m.crag((0, 7.0, 10.8), (11.0, 1.3, 2.0), "c_mangrove", 0, (0, 0), 0.1)
    m.crag((0, 2.8, 10.8), (10.6, 1.3, 2.2), "c_mangrove", 0, (0, 0), 0.1)
    m.sight()
    for k in range(7):
        x0, pts = -9 + k * 3 + r.uniform(-0.6, 0.6), []
        for i in range(7):
            got = m.hit((x0 + 1.3 * math.sin(i * 1.1 + k * 2), 20.5 - i * 3.4, 60), (0, 0, -1))
            if got:
                pts.append(got[0] + Vector((0, 0, 0.25)))
        if len(pts) > 3 and k not in (2, 4):
            m.creep(pts, 0.7, 0.24, "root", 6)
    for k, (p, d) in enumerate(m.above(14, (-14, 14, 2, 13), 2.4)):
        if k % 3 == 0:
            m.caps(p, d, r.uniform(2.4, 3.8), 6, "r_yellow")
        elif k % 3 == 1:
            m.tuft(p, "leaf_deep", 8, r.uniform(3, 5), 0.9, 2.0)
        else:
            m.ribbon(p, r.uniform(8, 14), 1.2, "leaf_kelp", (r.uniform(-2, 2), 0), 1.0, 11)
    m.finish(view=(0.3, 0.14, 1.3))


# --- 4. Тёмная глубина --------------------------------------------------------------------------


def basalt(m, x0, x1, y0, y1, r=2.2, z=-5.0, wave=2.4, seed_shift=0.0, mat="c_ocean", rows=(0, 1, 2)):
    """Базальтовые столбы: шестигранники рядами, каждый обломан на своей высоте."""
    rng = m.rng
    dx, dz = r * 1.72, r * 1.5
    for j in rows:
        k = 0
        x = x0 + (j % 2) * dx / 2
        while x < x1:
            y = y0 - rng.uniform(0, 4)
            zz = z + (j - 1) * dz + wave * math.sin(x * 0.33 + seed_shift)
            while y < y1:
                # Передний ряд редкий и короткий: между обломками видны задние столбы.
                h = rng.uniform(5, 11) if j < 2 else rng.uniform(2.5, 6)
                if j < 2 or rng.random() < 0.55:
                    a = rng.uniform(-0.08, 0.08)
                    c = Vector((x, y, zz + rng.uniform(-0.5, 0.5)))
                    path = [c, c + UP * 0.18, c + UP * (h - 0.25), c + UP * h]
                    radii = [r * 0.86, r * 1.02, r * 1.0, r * 0.84]
                    verts, faces = [], []
                    for p, rad in zip(path, radii):
                        for q in range(6):
                            t = q / 6 * TAU + math.pi / 6 + a
                            verts.append(p + Vector((math.cos(t) * rad, 0, math.sin(t) * rad)))
                    for i in range(3):
                        for q in range(6):
                            w = (q + 1) % 6
                            faces.append((i * 6 + q, (i + 1) * 6 + q, (i + 1) * 6 + w, i * 6 + w))
                    faces += [tuple(range(6)), tuple(reversed(range(18, 24)))]
                    m.add(verts, faces, mat, verts, None)
                y += h
            x += dx
            k += 1


def abyss_wall(m, seed_shift):
    r = m.rng
    m.box((0, 0, -9), (42, 34, 2), "c_ocean")
    basalt(m, -21, 21, -17, 16, 2.5, -5.4, 2.4, seed_shift, rows=(1, 2))
    m.sight()
    for k in range(4):  # светящиеся жилы
        x0, pts = -13 + k * 8.5, []
        for i in range(9):
            got = m.hit((x0 + 2.4 * math.sin(i * 1.3 + k * 1.7), 16 - i * 4, 60), (0, 0, -1))
            if got:
                pts.append(got[0] + Vector((0, 0, 0.02)))
        if len(pts) > 4:
            with m.glow():
                m.creep(pts, 0.16, 0.16, "glow", 5, 0.5)
    for k, (p, d) in enumerate(m.front(15, FACE, 0.0, 3.2)):
        if k % 3 == 0:
            m.caps(p, d, r.uniform(3.0, 4.8), 4)
        elif k % 3 == 1:
            m.whorl(p, d, r.uniform(2.6, 3.6), "r_purple", 13, True)
        else:
            m.tuft(p, "leaf_blue", 7, r.uniform(3.6, 5.6), 0.6, 1.8)


def dive_cliff_ocean_a():
    m = Dive("dive_cliff_ocean_a", seed=131)
    abyss_wall(m, 0.0)
    m.finish(view=WALL_VIEW)


def dive_cliff_ocean_b():
    m = Dive("dive_cliff_ocean_b", seed=132)
    abyss_wall(m, 2.1)
    m.finish(view=WALL_VIEW)


def dive_shelf_ocean_a():
    """Поляна огромных светящихся грибов-медуз."""
    m = Dive("dive_shelf_ocean_a", seed=133)
    r = m.rng
    m.shelf(18, 11, "c_ocean")
    for x, z, h in ((-3.6, 3.4, 9.5), (1.6, 2.6, 12.5), (5.4, 4.6, 7.4), (-6.8, 5.8, 5.0), (0.0, 7.2, 4.2), (3.4, 8.2, 2.8)):
        top = Vector((x + r.uniform(-1, 1), h, z + r.uniform(-0.5, 1)))
        m.creep([(x, -0.4, z), (x + r.uniform(-0.5, 0.5), h * 0.4, z + 0.3), top], h * 0.06, h * 0.045, "r_white", 8, 0.06)
        w = h * 0.3
        m.lathe(top - UP * w * 0.1, [(w * 0.14, -w * 0.3), (w * 0.5, -w * 0.12), (w * 0.94, -w * 0.1)], "r_purple", 18)
        with m.glow():
            m.lathe(top, [(w * 0.9, -w * 0.22), (w * 1.04, -w * 0.12), (w * 0.96, w * 0.16), (w * 0.66, w * 0.46), (w * 0.3, w * 0.62), (w * 0.05, w * 0.66)], "glow", 20)
            for k in range(8):
                a = k / 8 * TAU
                p = top + Vector((math.cos(a) * w * 0.8, -w * 0.2, math.sin(a) * w * 0.8))
                m.tube([p, p + Vector((0.1, -w * 0.4, 0)), p + Vector((-0.05, -w * r.uniform(0.6, 1.0), 0))], [0.09, 0.06, 0.03], "glow", 4)
    m.sight()
    for k, (p, d) in enumerate(m.above(8, (-8, 8, 2, 9.5), 1.8)):
        m.tuft(p, "leaf_blue", 7, r.uniform(1.8, 3.2), 0.42, 1.3)
    m.finish(view=SHELF_VIEW)


def dive_shelf_ocean_b():
    """Трубчатые черви и светящиеся актинии на столбах."""
    m = Dive("dive_shelf_ocean_b", seed=134)
    r = m.rng
    m.shelf(19, 11, "c_ocean")
    basalt(m, -8, 8.5, -2, 3, 1.5, 2.6, 0.8, 0.6)
    for k in range(16):
        x, z = -6.5 + (k * 5 % 16) * 0.85, 5.0 + (k % 4) * 0.95
        h = r.uniform(3.2, 7.0)
        lean = Vector((r.uniform(-1, 1), 0, r.uniform(-0.2, 1)))
        p = Vector((x, -0.4, z))
        m.tube([p, p + UP * h * 0.5 + lean * 0.3, p + UP * h + lean], [0.36, 0.3, 0.36], "r_white", 7)
        with m.glow():
            top = p + UP * h + lean
            for j in range(6):
                a = j / 6 * TAU
                d = Vector((math.cos(a), 1.5, math.sin(a))).normalized()
                m.tube([top, top + d * 0.7, top + d * 1.0 + Vector((math.cos(a), -0.1, math.sin(a))) * 0.5], [0.13, 0.13, 0.03], "glow", 4)
    m.whorl((-7.2, -0.3, 7.6), UP, 3.0, "r_purple", 22, True)
    m.whorl((7.0, -0.4, 7.8), UP, 2.6, "r_purple", 18, True)
    m.finish(view=SHELF_VIEW)


def dive_nest_ocean():
    """Гнездо глубины: венец из рёбер и клыков, вокруг светящийся сад."""
    m = Dive("dive_nest_ocean", seed=135)
    r = m.rng
    mound(m, "c_ocean")
    basalt(m, -15, 16, -6, 1, 1.9, -8.0, 0.8, 0.4)
    bed(m, 10.2, 1.1, "ash", 1.22)
    for k in range(14):  # рёбра обнимают яйцо, спереди низкие
        a = k / 14 * TAU + 0.11
        d = Vector((math.cos(a), 0, math.sin(a) * 0.94))
        h = 1.5 if d.z > 0.3 else 3.4 + 0.8 * (k % 2)
        m.creep([d * 4.4 - UP * 0.8, d * 5.7 + UP * h * 0.35, d * 5.6 + UP * h * 0.75, d * 4.5 + UP * h], 0.52, 0.1, "bone", 7, 0.04)
    for x, z, h in ((-9.0, -3.4, 9.0), (9.6, -3.0, 8.0), (-11.6, 0.4, 5.6), (12.0, 1.0, 5.0)):
        top = Vector((x * 0.96, h, z + 0.6))
        m.creep([(x, -0.8, z), (x * 1.04, h * 0.5, z), top], h * 0.06, h * 0.045, "r_white", 8, 0.06)
        w = h * 0.3
        with m.glow():
            m.lathe(top, [(w * 0.5, -w * 0.12), (w * 1.04, -w * 0.12), (w * 0.96, w * 0.16), (w * 0.62, w * 0.48), (w * 0.05, w * 0.64)], "glow", 20)
    for x, z, s in ((-7.8, 4.6, 2.8), (8.2, 4.8, 3.0), (-3.6, 7.4, 1.8), (4.8, 7.6, 1.6)):
        m.whorl((x, -0.5, z), UP, s, "r_purple", 16, True)
    m.sight()
    for k, (p, d) in enumerate(m.front(6, (-13, 13, -7, -1.5), -0.2, 3)):
        m.caps(p, d, r.uniform(1.6, 2.6), 5)
    for k in range(8):
        a = math.pi * (1 + (k + 0.5) / 8)
        m.tuft((math.cos(a) * 9, -0.6, math.sin(a) * 6.4), "leaf_blue", 8, r.uniform(3, 5), 0.5, 1.6)
    # Мелкие косточки и ракушка у входа.
    for x, z, a in ((-1.2, 7.4, 0.4), (1.6, 7.0, -0.5)):
        q = Matrix.Rotation(a, 3, "Y")
        p = Vector((x, -0.05, z))
        m.tube([p - q @ Vector((0.9, 0, 0)), p - q @ Vector((0.7, 0, 0)), p, p + q @ Vector((0.7, 0, 0)), p + q @ Vector((0.9, 0, 0))], [0.26, 0.17, 0.12, 0.17, 0.26], "bone", 7)
    m.finish(view=NEST_VIEW)


def dive_land_ocean():
    """Скелет древнего кита: череп, хребет и рёбра-арки, внутри светится сад."""
    m = Dive("dive_land_ocean", seed=136)
    r = m.rng
    m.shelf(38, 16, "c_ocean", 13, 12)

    def spine(t):
        return Vector((-15 + 33 * t, 9.6 + 2.6 * math.sin(t * 2.6) - 6.5 * max(0, t - 0.55) ** 1.3 * 2, 6.5 - 1.5 * t))

    for k in range(20):
        t = 0.16 + 0.84 * k / 19
        p, s = spine(t), 1.0 - 0.6 * max(0, t - 0.4)
        d = (spine(t + 0.02) - spine(t - 0.02)).normalized()
        m.tube([p - d * 0.62 * s, p - d * 0.35 * s, p + d * 0.35 * s, p + d * 0.62 * s], [1.05 * s, 0.78 * s, 0.78 * s, 1.05 * s], "bone", 9)
        m.shard(p + UP * 0.6 * s, UP + d * 0.5, 0.42 * s, 2.3 * s, "bone", 5, 0.6)
    for k in range(9):  # рёбра
        t = 0.2 + 0.052 * k
        p = spine(t)
        big = math.sin((k + 1.2) / 10.5 * math.pi)
        for s in (-1, 1):
            m.creep([p + Vector((0, 0, s * 0.5)), p + Vector((0.2, 0.3 - big * 1.2, s * 4.4 * big)), p + Vector((0.5, -big * 5.2, s * 5.2 * big)), p + Vector((0.2, -big * 9.2, s * 3.0 * big))], 0.62, 0.2, "bone", 7, 0.03)
    # Череп: свод, морда, челюсть, глазницы.
    c = Vector((-15.5, 7.8, 7))
    m.fuse("bone", [(c, (4.0, 3.0, 3.4)), (c + Vector((-4.2, -1.0, 0)), (3.8, 1.7, 2.3)), (c + Vector((-7.2, -1.7, 0)), (2.8, 1.0, 1.5))], (), 0.3, 6, 1500)
    for s in (-1, 1):
        m.creep([c + Vector((1.5, -2.6, s * 2.9)), c + Vector((-3, -4.6, s * 2.6)), c + Vector((-8.6, -4.2, s * 0.8))], 0.8, 0.42, "bone", 7, 0.03)
        eye = c + Vector((-1.0, 0.5, s * 3.0))
        m.blob(eye, (1.0, 0.9, 0.6), "inside", 3)
        with m.glow():
            m.blob(eye + Vector((-0.1, 0, s * 0.32)), (0.5, 0.5, 0.4), "glow", 2)
        for j in range(8):
            x = -2.6 - j * 0.75
            m.shard(c + Vector((x, -2.2 - 0.05 * j, s * (2.0 - 0.14 * j))), (0, -1, 0), 0.22, 1.1, "bone", 5, 0.4)
    m.sight()
    for k, (p, d) in enumerate(m.above(26, (-16, 17, 1, 13), 2.2, low=-2.5)):
        if p.y > 2:
            continue
        if k % 3 == 0:
            m.caps(p, d, r.uniform(2.4, 4.2), 7)
        elif k % 3 == 1:
            m.whorl(p, d, r.uniform(2.0, 3.0), "r_purple", 15, True)
        else:
            m.tuft(p, "leaf_blue", 8, r.uniform(2.6, 4.6), 0.5, 1.5)
    m.finish(view=(-0.25, 0.16, 1.3))


# --- 5. Ледяная впадина --------------------------------------------------------------------------


def ice_wall(m, seed_shift):
    r = m.rng
    m.box((0, 0, -10), (41, 33.6, 4), "ice_clear")
    for j in range(3):  # призмы растут снизу вверх, задние выше и толще
        for i in range(8 - j):
            x = -19 + i * (5.4 + j * 0.8) + (j % 2) * 2.4 + r.uniform(-0.8, 0.8)
            for y in (-21, -6, 9):
                rad = r.uniform(2.6, 4.0) * (1 - 0.12 * j)
                way = Vector((r.uniform(-0.14, 0.14) + 0.1 * math.sin(i + seed_shift), 1, r.uniform(-0.02, 0.1)))
                m.shard((x, y + r.uniform(-3, 3), -8.6 + j * 2.5 + 1.4 * math.sin(i * 1.9 + j + seed_shift)), way, rad, (r.uniform(13, 22) - j * 2) * (0.62 if y > 0 else 1), ("c_frozen", "c_frozen", "ice_clear", "ice_violet")[(i * 3 + j) % 4], 6, r.uniform(0.7, 0.86))
    ledges(m, "c_frozen", ((-9 + seed_shift * 8, -7, 13, 6.5), (8 - seed_shift * 8, 6, 13, 6.5)))
    m.sight()
    for k, (p, d) in enumerate(m.front(9, FACE, -0.4, 6)):
        way = Vector((d.x + r.uniform(-0.5, 0.5), r.uniform(0.2, 1.0), 0.9))
        m.cluster(p - way.normalized() * 0.8, way, r.uniform(0.8, 1.3), r.uniform(5, 8), ("ice_clear", "ice_clear", "ice_violet")[k % 3], 6, 0.6)
    for k, (p, d) in enumerate(m.front(10, FACE, -1, 4)):  # сосульки гроздьями под козырьками
        for q in range(4):
            m.shard(p + Vector((q * 0.9 - 1.4, 0.2, 0.3)), (r.uniform(-0.06, 0.06), -1, 0.05), r.uniform(0.28, 0.5), r.uniform(2.4, 5.5), "ice_clear", 6, 0.35)
    for k, (p, d) in enumerate(m.front(9, FACE, 0.3, 4)):
        m.blob(p + UP * 0.1, (r.uniform(1.8, 3.0), r.uniform(0.55, 0.9), r.uniform(1.4, 2.0)), "snow", 2, 0.12)


def dive_cliff_frozen_a():
    m = Dive("dive_cliff_frozen_a", seed=141)
    ice_wall(m, 0.0)
    m.finish(view=WALL_VIEW)


def dive_cliff_frozen_b():
    m = Dive("dive_cliff_frozen_b", seed=142)
    ice_wall(m, 2.0)
    m.finish(view=WALL_VIEW)


def snowtop(m, wide, deep):
    m.boulder((0, -0.4, deep * 0.4), (wide * 0.42, 0.95, deep * 0.44), "snow", 3, 0, 0.16, 0.0)


def dive_shelf_frozen_a():
    """Друза огромных кристаллов со светом внутри."""
    m = Dive("dive_shelf_frozen_a", seed=143)
    r = m.rng
    m.shelf(18, 11, "c_frozen")
    snowtop(m, 18, 11)
    m.cluster((-0.5, -0.6, 3.6), (0.05, 1, 0.12), 2.0, 14, "ice_clear", 9, 0.55)
    m.cluster((-5.4, -0.6, 5.0), (-0.35, 1, 0.25), 1.2, 8, "ice_violet", 7, 0.6)
    m.cluster((5.2, -0.6, 4.6), (0.4, 1, 0.3), 1.4, 9, "ice_clear", 7, 0.6)
    with m.glow():
        for x, z, h, a in ((1.7, 6.0, 5.0, 0.3), (-3.0, 6.8, 3.8, -0.3), (3.6, 7.6, 2.8, 0.5), (-1.0, 7.4, 2.4, 0.1)):
            m.shard((x, -0.3, z), (a, 1, 0.3), 0.5, h, "glow", 6)
    for k in range(9):
        m.shard((-7 + k * 1.75, -2.2, 7.6 - abs(k - 4) * 0.5), (0, -1, 0), r.uniform(0.35, 0.6), r.uniform(3, 6.5), "ice_clear", 6, 0.35)
    m.finish(view=SHELF_VIEW)


def dive_shelf_frozen_b():
    """Ледяная арка в снегу, белые кораллы."""
    m = Dive("dive_shelf_frozen_b", seed=144)
    r = m.rng
    m.shelf(19, 11, "c_frozen")
    snowtop(m, 19, 11)
    for k in range(9):
        a = math.pi * k / 8
        m.crag((math.cos(a) * 5.4 - 1, math.sin(a) * 6.8, 3.6), (3.2, 3.6, 3.4), "c_frozen", r.uniform(-0.2, 0.2), (0, a), 0.3, 0.05, 0.06, 4)
    for k in range(7):
        a = math.pi * (0.2 + 0.6 * k / 6)
        m.shard((math.cos(a) * 4.4 - 1, math.sin(a) * 5.6, 3.8), (0, -1, 0), 0.34, r.uniform(1.6, 3.6), "ice_clear", 6, 0.35)
    m.bush((6.4, 0.0, 5.4), UP, 4.4, "r_white", 9, 2, 0.085)
    m.bush((-7.4, 0.0, 6.6), UP, 3.0, "r_white", 7, 2, 0.095)
    m.cluster((3.2, -0.2, 7.8), (0.2, 1, 0.4), 0.7, 4.2, "ice_violet", 6)
    m.whorl((-2.6, 0.2, 7.6), UP, 2.4, "r_teal", 18)
    for k in range(9):
        m.shard((-7.5 + k * 1.85, -2.2, 7.6 - abs(k - 4) * 0.5), (0, -1, 0), r.uniform(0.35, 0.6), r.uniform(3, 6.5), "ice_clear", 6, 0.35)
    m.finish(view=SHELF_VIEW)


def dive_nest_frozen():
    """Ледяное гнездо: корона кристаллов, снежная подушка, сосульки по краю."""
    m = Dive("dive_nest_frozen", seed=145)
    r = m.rng
    mound(m, "c_frozen")
    bed(m, 10.2, 1.2, "snow", 1.22)
    for k in range(18):
        a = k / 18 * TAU
        d = Vector((math.cos(a), 0, math.sin(a) * 0.94))
        low = d.z > 0.3
        size = (r.uniform(1.6, 2.2) if low else r.uniform(3.0, 4.8)) * (1 if k % 2 else 0.75)
        m.shard(d * 4.7 - UP * 0.6, d * 0.55 + UP, 0.55 if low else 0.8, size, "ice_clear" if k % 3 else "ice_violet", 6, 0.7)
    m.cluster((-8.8, -0.8, -3.4), (-0.3, 1, 0.05), 1.7, 11.5, "ice_clear", 9, 0.55)
    m.cluster((9.2, -0.8, -3.2), (0.32, 1, 0.05), 1.5, 10, "ice_violet", 8, 0.6)
    m.cluster((2.2, -0.8, -7.6), (0.08, 1, 0), 1.6, 9.5, "ice_clear", 8, 0.6)
    m.cluster((-11.6, -0.8, 1.4), (-0.6, 1, 0.3), 1.0, 5.4, "ice_violet", 6)
    m.cluster((11.8, -0.9, 1.8), (0.6, 1, 0.3), 1.0, 5.0, "ice_clear", 6)
    with m.glow():
        for x, z, h, a in ((-6.6, 3.2, 2.6, -0.5), (6.8, 3.0, 3.0, 0.5), (-6.4, -4.4, 5.2, -0.2), (6.0, -5.4, 5.6, 0.25), (-8.4, 5.0, 1.6, -0.3), (8.8, 4.8, 1.8, 0.3)):
            m.shard((x, -0.6, z), (a, 1, 0.15), 0.5, h, "glow", 6)
    m.bush((-4.0, -0.2, 6.8), UP, 1.9, "r_white", 7, 1)
    m.bush((9.4, -0.6, 5.4), UP, 2.6, "r_white", 8, 1)
    m.star(Vector((3.4, 0.0, 6.9)), 1.05, "star_violet", tris=400)
    m.sight()
    for k in range(26):
        x = -12.5 + k
        got = m.hit((x, -1.9 - r.uniform(0, 0.8), 60), (0, 0, -1))
        if got:
            m.shard(got[0] + Vector((0, 0.3, 0.1)), (r.uniform(-0.05, 0.05), -1, 0.1), r.uniform(0.26, 0.5), r.uniform(1.8, 5.0), "ice_clear", 6, 0.35)
    m.finish(view=NEST_VIEW)


def dive_land_frozen():
    """Ледяной дворец: башни-кристаллы, врата со светом, снег на уступах."""
    m = Dive("dive_land_frozen", seed=146)
    r = m.rng
    m.shelf(34, 15, "c_frozen", 13, 10)
    snowtop(m, 34, 15)
    for x, z, rad, h in ((-9.5, 4, 2.6, 21), (9.5, 4, 2.6, 19), (-4.6, 2.4, 2.4, 26), (4.6, 2.4, 2.4, 24), (0, 1.2, 3.0, 32), (-13.8, 6, 1.7, 12), (13.8, 6, 1.7, 11)):
        m.shard((x, -1, z), (x * 0.012, 1, 0), rad, h, "ice_clear" if abs(x) != 9.5 else "ice_violet", 6, 0.68)
        for k in range(6):
            a = k / 6 * TAU + 0.4
            d = Vector((math.cos(a), 0, math.sin(a)))
            m.shard(Vector((x, -0.8, z)) + d * rad * 0.8, UP + d * 0.28, rad * 0.42, h * r.uniform(0.22, 0.42), "ice_clear", 6, 0.7)
        m.tube([(x, h * 0.45, z), (x, h * 0.45 + 0.3, z), (x, h * 0.45 + 0.9, z), (x, h * 0.45 + 1.2, z)], [rad * 0.95, rad * 1.3, rad * 1.3, rad * 0.9], "snow", 12)
    for k in range(9):  # врата
        a = math.pi * k / 8
        m.crag((math.cos(a) * 3.6, 2.2 + math.sin(a) * 4.6, 6.6), (1.9, 2.1, 2.2), "c_frozen", 0, (0, a), 0.18, 0.0, 0.07, 2)
    with m.glow():
        m.blob((0, 3.0, 6.9), (2.9, 4.0, 0.5), "glow", 3)
        for x in (-7.0, 7.0):
            m.shard((x, 0, 8.6), (0, 1, 0.1), 0.6, 4.6, "glow", 6)
    for x in range(-14, 15, 2):
        m.shard((x, -2.4, 9.5 - abs(x) * 0.2), (0, -1, 0), r.uniform(0.4, 0.7), r.uniform(4, 8), "ice_clear", 6, 0.35)
    for x, z, h in ((-11, 10, 4), (11.4, 10, 4.4)):
        m.bush((x, -0.2, z), UP, h, "r_white", 9, 2, 0.085)
    m.finish(view=(0.3, 0.14, 1.3))


# --- 6. Вулканический разлом -----------------------------------------------------------------------


def crust(m, mat, count, gap, seed_shift):
    """Треснувшая корка: неровные многоугольники (ячейки Вороного), каждый выступает по-своему."""
    r = m.rng
    seeds = []
    while len(seeds) < count:
        p = Vector((r.uniform(-21, 21), r.uniform(-19, 19)))
        if all((p - q).length > 3.6 + 2.6 * (len(seeds) % 3 == 0) for q in seeds) or r.random() < 0.004:
            seeds.append(p)
    for k, c in enumerate(seeds):
        poly = [Vector((-23, -19.5)), Vector((23, -19.5)), Vector((23, 19.5)), Vector((-23, 19.5))]
        for q in seeds:
            if q is c:
                continue
            d = (q - c).normalized()
            far = (q - c).length / 2 - gap * r.uniform(0.35, 1.25)
            cut = []
            for a, b in zip(poly, poly[1:] + poly[:1]):
                da, db = (a - c).dot(d) - far, (b - c).dot(d) - far
                if da <= 0:
                    cut.append(a)
                if da * db < 0:
                    cut.append(a.lerp(b, da / (da - db)))
            poly = cut
            if len(poly) < 3:
                break
        if len(poly) < 3:
            continue
        out = 1.6 + 2.6 * (0.5 + 0.5 * math.sin(c.x * 0.31 + seed_shift)) * (0.5 + 0.5 * math.cos(c.y * 0.23 + seed_shift * 2)) + r.uniform(-0.6, 1.6)
        sx, sy = r.uniform(-0.16, 0.16), r.uniform(-0.2, 0.12)
        verts, n = [], len(poly)
        for size, z in ((1.0, -7.0), (1.0, out - 1.1), (0.93, out - 0.35), (0.76, out)):
            for p in poly:
                q = c + (p - c) * size
                bump = r.uniform(-0.22, 0.22) if z > 0 else 0
                verts.append((q.x, q.y, z - 0.4 + (q.x - c.x) * sx + (q.y - c.y) * sy + bump))
        mid = c + Vector((r.uniform(-0.8, 0.8), r.uniform(-0.8, 0.8)))
        verts.append((mid.x, mid.y, out + r.uniform(0.0, 0.7) - 0.4))
        faces = [(i * n + a, i * n + (a + 1) % n, (i + 1) * n + (a + 1) % n, (i + 1) * n + a) for i in range(3) for a in range(n)]
        faces += [(3 * n + a, 3 * n + (a + 1) % n, 4 * n) for a in range(n)]
        m.add(verts, faces, mat, verts, None)


def lava_wall(m, seed_shift):
    r = m.rng
    with m.glow():  # огонь за глыбами: виден только в щелях
        rows, cols = 9, 11
        verts = [(-19 + 38 * j / (cols - 1), -17.5 + 35 * i / (rows - 1), -2.6 + 1.5 * math.sin(j * 0.9 + seed_shift) + 0.8 * math.sin(i * 1.4)) for i in range(rows) for j in range(cols)]
        faces = [(i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j) for i in range(rows - 1) for j in range(cols - 1)]
        m.add(verts, faces, "glow", verts, 0.0)
    crust(m, "c_volcanic", 34, 0.42, seed_shift)
    m.sight()
    for k, (p, d) in enumerate(m.front(9, FACE, -0.5, 5)):
        way = Vector((d.x * 0.6 + r.uniform(-0.4, 0.4), r.uniform(0.1, 0.8), 1))
        m.cluster(p - way.normalized() * 0.6, way, r.uniform(1.0, 1.6), r.uniform(5, 8.5), "obsidian", 5, 0.6, 5)
    for k, (p, d) in enumerate(m.front(5, FACE, -0.2, 7)):
        m.bush(p, d, r.uniform(3.4, 4.6), "r_ember", 7, 1, 0.12, 5)
    with m.glow():  # потёки
        for k, (p, d) in enumerate(m.front(4, (-15, 15, -4, 15), -0.3, 6)):
            pts = []
            for i in range(6):
                got = m.hit((p.x + 0.5 * math.sin(i * 1.7 + k), p.y - i * 2.0, 60), (0, 0, -1))
                if got:
                    pts.append(got[0] + Vector((0, 0, 0.05)))
            if len(pts) > 3:
                m.creep(pts, 0.62, 0.3, "glow", 7, 0.25)


def dive_cliff_volcanic_a():
    m = Dive("dive_cliff_volcanic_a", seed=151)
    lava_wall(m, 0.0)
    m.finish(view=WALL_VIEW)


def dive_cliff_volcanic_b():
    m = Dive("dive_cliff_volcanic_b", seed=152)
    lava_wall(m, 2.2)
    m.finish(view=WALL_VIEW)


def smoker(m, x, z, h, w):
    """Чёрный курильщик: бугристая труба с огненным жерлом."""
    r = m.rng
    n = 9
    pts = [(x + 0.4 * math.sin(i * 1.1 + x), h * i / (n - 1) - 0.6, z + 0.3 * math.cos(i * 1.3)) for i in range(n)]
    radii = [w * (1.25 - 0.62 * i / (n - 1)) * r.uniform(0.86, 1.16) for i in range(n)]
    m.tube(pts + [pts[-1]], radii + [radii[-1] * 0.6], "c_volcanic", 11, jitter=0.12, axis=(0, 1, 0))
    with m.glow():
        m.blob(Vector(pts[-1]) - UP * 0.05, (radii[-1] * 0.72, 0.35, radii[-1] * 0.72), "glow", 2)


def dive_shelf_volcanic_a():
    """Чёрные курильщики с огненными жерлами."""
    m = Dive("dive_shelf_volcanic_a", seed=153)
    m.shelf(18, 11, "c_volcanic")
    for x, z, h, w in ((-3.2, 3.2, 12.5, 1.7), (1.8, 2.4, 9.0, 1.5), (5.4, 4.4, 6.4, 1.25), (-6.4, 5.4, 5.2, 1.1), (-0.4, 6.4, 3.6, 0.95)):
        smoker(m, x, z, h, w)
    m.cluster((3.4, -0.4, 7.6), (0.2, 1, 0.5), 0.8, 4.4, "obsidian", 7, 0.6, 5)
    m.bush((-3.6, -0.3, 8.4), UP, 2.6, "r_ember", 7, 1)
    m.bush((7.6, -0.8, 7.0), UP, 2.2, "r_ember", 7, 1)
    m.finish(view=SHELF_VIEW)


def dive_shelf_volcanic_b():
    """Лавовое озеро переливается через край."""
    m = Dive("dive_shelf_volcanic_b", seed=154)
    r = m.rng
    m.shelf(19, 11, "c_volcanic")
    with m.glow():
        m.blob((0.4, -0.05, 5.0), (4.6, 0.42, 3.4), "glow", 3)
        for x, w, h in ((-1.6, 1.0, 9), (0.9, 1.5, 12), (3.0, 0.7, 7)):
            m.tube([(x, 0.05, 7.2), (x, 0.1, 8.9), (x + 0.1, -1.2, 9.9), (x, -h * 0.5, 9.8), (x - 0.1, -h, 9.4)], [w * 0.7, w, w, w * 0.75, w * 0.15], "glow", 9)
    for k in range(13):
        a = k / 13 * TAU
        if 0.9 < a < 2.2:
            continue
        m.crag((0.4 + math.cos(a) * 5.4, 0.1, 5.0 + math.sin(a) * 4.0), (2.6, r.uniform(1.6, 2.8), 2.3), "c_volcanic", -a, (0, 0), 0.3)
    m.cluster((-6.4, -0.3, 3.4), (-0.35, 1, 0.1), 1.3, 9.0, "obsidian", 8, 0.55, 5)
    m.cluster((6.8, -0.3, 3.0), (0.35, 1, 0.1), 1.1, 7.4, "obsidian", 7, 0.6, 5)
    m.finish(view=SHELF_VIEW)


def dive_nest_volcanic():
    """Гнездо разлома: корона обсидиана, вокруг ров лавы, по краям лавопады."""
    m = Dive("dive_nest_volcanic", seed=155)
    r = m.rng
    mound(m, "c_volcanic")
    bed(m, 10.2, 1.1, "ash", 1.22)
    with m.glow():
        ring = [(math.cos(k / 36 * TAU) * (7.1 + 0.4 * math.sin(k * 1.1)), -0.12, math.sin(k / 36 * TAU) * (6.5 + 0.35 * math.sin(k * 0.8))) for k in range(36)]
        m.tube(ring, 0.62, "glow", 6, closed=True)
        for a, w, h in ((0.7, 0.9, 9), (1.25, 0.6, 7), (2.05, 1.1, 11), (2.6, 0.7, 8)):
            d = Vector((math.cos(a) * 1.22, 0, math.sin(a)))
            m.tube([d * 6.4 - UP * 0.1, d * 8.8 + UP * 0.05, d * 10.6 - UP * 1.4, d * 10.9 - UP * h * 0.6, d * 10.4 - UP * h], [w * 0.7, w, w, w * 0.8, w * 0.15], "glow", 8)
    for k in range(17):
        a = k / 17 * TAU
        d = Vector((math.cos(a), 0, math.sin(a) * 0.94))
        low = d.z > 0.3
        size = (r.uniform(1.5, 2.1) if low else r.uniform(3.0, 4.6)) * (1 if k % 2 else 0.75)
        m.shard(d * 4.6 - UP * 0.6, d * 0.5 + UP, 0.6 if low else 0.85, size, "obsidian", 5, 0.62)
    m.cluster((-9.8, -0.8, -3.2), (-0.35, 1, 0.05), 1.6, 11, "obsidian", 9, 0.55, 5)
    m.cluster((10.2, -0.8, -3.0), (0.35, 1, 0.05), 1.5, 9.6, "obsidian", 8, 0.6, 5)
    for x, z, h, w in ((-4.4, -8.4, 9.0, 1.5), (3.4, -8.8, 11.5, 1.7), (7.0, -7.4, 6.4, 1.1)):
        smoker(m, x, z, h, w)
    m.bush((-10.8, -0.8, 3.6), UP, 3.0, "r_ember", 8, 1)
    m.bush((11.2, -0.8, 3.4), UP, 2.8, "r_ember", 8, 1)
    for x, z, a in ((-9.0, 5.8, 0.4), (9.4, 5.4, -0.5)):
        m.shard((x, -0.9, z), (a * 0.6, 1, 0.3), 0.6, 2.8, "horn", 7, 0.3)
    m.finish(view=NEST_VIEW)


def dive_land_volcanic():
    """Череп лавового дракона: рога, глаза-угли, из пасти льётся лава."""
    m = Dive("dive_land_volcanic", seed=156)
    r = m.rng
    m.shelf(34, 13, "c_volcanic", 13, 10)
    for x, y, s in ((-13, 5, 9), (13, 5, 9), (-9, 13, 9), (9, 13, 9), (0, 16, 11), (-15, -2, 8), (15, -2, 8)):
        m.crag((x, y, 1.5), (s, s * 1.2, 8), "c_volcanic", r.uniform(-0.3, 0.3), (0, r.uniform(-0.2, 0.2)), 0.3)
    c = Vector((0, 9.0, 8.0))
    m.fuse("bone", [(c + Vector((0, 1.4, -1.0)), (5.6, 4.4, 4.6)), (c + Vector((0, -0.6, 3.6)), (3.5, 2.4, 4.2)), (c + Vector((0, -1.2, 6.8)), (2.7, 1.7, 2.4)),
                    (c + Vector((-4.0, -0.2, 0.8)), (2.0, 1.7, 2.6)), (c + Vector((4.0, -0.2, 0.8)), (2.0, 1.7, 2.6))], (), 0.32, 5, 2200)
    m.fuse("bone", [(Vector((0, 1.6, 12.4)), (2.7, 0.95, 3.0)), (Vector((-2.9, 2.2, 9.6)), (1.0, 1.0, 3.4)), (Vector((2.9, 2.2, 9.6)), (1.0, 1.0, 3.4))], (), 0.3, 5, 1000)
    for s in (-1, 1):
        m.creep([c + Vector((s * 3.6, 4.2, -1)), c + Vector((s * 7.6, 6.4, -1.4)), c + Vector((s * 10.2, 10.4, -0.4)), c + Vector((s * 8.8, 14.6, 1.2))], 1.45, 0.16, "horn", 11, 0.09)
        m.creep([c + Vector((s * 5.0, 0.8, -0.6)), c + Vector((s * 8.2, 0.6, 0.2)), c + Vector((s * 10.4, 2.6, 1.6))], 0.95, 0.12, "horn", 9, 0.09)
        eye = c + Vector((s * 2.7, 1.5, 3.1))
        m.blob(eye, (1.35, 1.05, 0.9), "inside", 3)
        m.crag(eye + Vector((s * 0.2, 1.2, 0.4)), (3.6, 1.1, 1.8), "bone", 0, (0, s * 0.42), 0.15)
        with m.glow():
            m.blob(eye + Vector((s * 0.1, -0.05, 0.62)), (0.85, 0.6, 0.5), "glow", 3)
        m.blob(c + Vector((s * 1.0, 0.1, 8.5)), (0.5, 0.42, 0.5), "inside", 2)
        for j in range(6):
            z = 8.6 - j * 1.15
            big = 1.6 if j == 0 else 1.05
            m.shard(c + Vector((s * (1.5 + 0.28 * j), -2.0, z)), (0, -1, 0.1), 0.34, big, "bone", 6, 0.3)
            m.shard(Vector((s * (1.5 + 0.28 * j), 2.0, 14.4 - j * 1.1)), (0, 1, 0.1), 0.3, big * 0.8, "bone", 6, 0.3)
    with m.glow():
        m.tube([(0, 5.0, 8.0), (0, 3.6, 11.4), (0, 2.6, 14.6), (0, 0.4, 16.4), (0, -5, 16.8), (0, -13, 16.2)], [1.5, 1.8, 1.8, 1.7, 1.5, 0.3], "glow", 11)
        for x in (-10.5, 10.5):
            m.tube([(x, 12, 5.0), (x, 8, 6.4), (x * 1.04, 0, 7.0), (x * 1.02, -9, 9.0)], [0.6, 0.9, 0.8, 0.12], "glow", 8)
    m.cluster((-13.4, -0.6, 8.0), (-0.3, 1, 0.3), 1.3, 8, "obsidian", 7, 0.6, 5)
    m.cluster((13.4, -0.6, 8.0), (0.3, 1, 0.3), 1.3, 7, "obsidian", 7, 0.6, 5)
    m.finish(view=(0.3, 0.12, 1.3))


ALL = [f for name, f in list(globals().items()) if name.startswith("dive_") and callable(f)]

if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
