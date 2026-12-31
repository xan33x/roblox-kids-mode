"""Набор для первых двух биомов погружения: камень из общих листов и мелочь на своей развёртке.

Камень (сетки Rock, Turf, Sand) своей картинки не имеет: в игре его красят варианты материала SeaRockPier,
SeaTurfPier, SeaRockReef, SeaTurfReef и SeaSand (default.project.json, рисунок — searock.py), одна
картинка на все стены, около 100 точек на студ. Тени под козырьками и оттенки глубины лежат в цветах вершин.
Всё остальное — цветы, кораллы, находки — печётся в свою картинку, как раньше (dive.py).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit
import numpy as np
from dive import BACK, CORALS, GLOW, NEST_VIEW, SHELF_VIEW, TAU, UP, WALL_VIEW, Dive, bed, ledges, mound, perch  # noqa: F401
from harborkit import MATERIALS, TO_BLENDER, BVHTree, Matrix, Vector, bmesh, bpy, flat, noise, rgb

HERE = os.path.dirname(os.path.abspath(__file__))
TILE = 20.0
SKINS = {
    "pier": {"Rock": "rock_pier", "Turf": "turf_pier", "Sand": "sand_sea"},
    "reef": {"Rock": "rock_reef", "Turf": "turf_reef", "Sand": "sand_sea"},
}
# Низ тонет в цвете воды, верх светлее; у рифа песок розовее.
SHADE = {"pier": ((0.50, 0.60, 0.78), (1.0, 0.99, 0.95)), "reef": ((0.52, 0.50, 0.86), (1.0, 0.97, 0.99))}


# --- Краски ------------------------------------------------------------------------------


def petal_paint(root, mid, tip, vein, dots=None):
    """Лепесток: lp = (вдоль, поперёк −1…1, ряд). Жилки веером, крапинки у края, тёмный зев."""
    def make(n):
        t, x = n.axis(n.lp, 0), n.axis(n.lp, 1)
        c = n.mix(n.step(0.0, 0.45, t), rgb(*root), rgb(*mid))
        c = n.mix(n.step(0.55, 1.0, t), c, rgb(*tip))
        fan = n.math("ABSOLUTE", n.math("SINE", n.math("MULTIPLY", x, 11.0)))
        line = n.math("MULTIPLY", n.step(0.28, 0.02, fan), n.step(0.95, 0.35, t))
        c = n.mix(n.math("MULTIPLY", line, 0.6), c, rgb(*vein))
        edge = n.step(0.8, 1.0, n.math("ABSOLUTE", x))
        c = n.mix(n.math("MULTIPLY", edge, 0.5), c, rgb(*tip))
        h = n.math("SUBTRACT", 1.0, line)
        if dots:
            s = n.math("MULTIPLY", n.step(0.3, 0.2, n.voronoi(n.pos, 7.0)), n.step(0.3, 0.6, t))
            c = n.mix(s, c, rgb(*dots))
            h = n.math("ADD", h, s)
        return c, 0.42, 0.0, h, 0.03
    return make


# Раскраски цветов: у каждой свой зев, край, жилки и крапинки.
BLOOMS = {
    "rose": ((150, 22, 84), (246, 82, 146), (255, 214, 226), (255, 240, 160), None),
    "sky": ((24, 58, 170), (60, 156, 246), (206, 246, 255), (240, 255, 255), (255, 255, 255)),
    "sun": ((206, 74, 14), (255, 178, 36), (255, 246, 160), (222, 60, 40), None),
    "violet": ((64, 22, 140), (150, 84, 240), (240, 214, 255), (255, 170, 236), None),
    "poppy": ((92, 10, 34), (236, 46, 50), (255, 150, 110), (60, 10, 40), (255, 236, 190)),
    "mint": ((8, 96, 104), (40, 206, 170), (224, 255, 206), (255, 250, 150), None),
    "peach": ((214, 70, 70), (255, 150, 112), (255, 234, 206), (255, 255, 230), (222, 62, 104)),
    "cream": ((226, 120, 150), (255, 236, 224), (255, 190, 214), (240, 120, 160), None),
    "lime": ((40, 110, 30), (150, 214, 60), (244, 255, 170), (255, 255, 210), (226, 60, 120)),
    "indigo": ((250, 190, 60), (66, 62, 190), (124, 190, 255), (255, 220, 120), None),
}
for _k, _v in BLOOMS.items():
    MATERIALS["b_" + _k] = petal_paint(*_v)


def grained(light, dark, spot=None, rough=0.6, scale=3.0, grow=0.45):
    """Вещь, что долго лежит в воде: пятна выцветания, царапины и зелёный налёт сверху."""
    def make(n):
        big, fine = n.noise(n.pos, scale * 0.4, 5), n.noise(n.pos, scale * 4, 5, 0.7)
        c = n.mix(n.step(0.32, 0.68, n.math("ADD", big, n.math("MULTIPLY", n.math("SUBTRACT", fine, 0.5), 0.5))), rgb(*dark), rgb(*light))
        scratch = n.step(0.62, 0.7, n.noise(n.scale(n.pos, (9, 1.2, 2.5)), scale, 4, 0.7))
        c = n.mix(n.math("MULTIPLY", scratch, 0.35), c, rgb(*(spot or [min(255, v + 40) for v in light])))
        up = n.step(-0.1, 0.8, n.axis(n.normal, 2))
        slime = n.math("MULTIPLY", n.math("ADD", 0.2, up), n.step(1.0 - grow, 1.12 - grow, n.noise(n.pos, scale * 0.6, 6)))
        c = n.mix(n.math("MULTIPLY", slime, 0.85), c, n.mix(n.noise(n.pos, 7, 4), rgb(40, 96, 62), rgb(150, 190, 84)))
        barn = n.step(0.16, 0.08, n.voronoi(n.pos, scale * 0.9))
        c = n.mix(n.math("MULTIPLY", barn, 0.7), c, rgb(240, 232, 214))
        h = n.math("ADD", n.math("ADD", n.math("MULTIPLY", fine, 0.4), n.math("MULTIPLY", slime, 0.6)), barn)
        return c, n.math("ADD", rough * 0.7, n.math("MULTIPLY", slime, 0.4)), 0.0, h, 0.03
    return make


def weave(light, dark, grow=0.42, thread=16.0):
    """Ткань рюкзака и мешка: переплетение, выцветшие места, водоросли."""
    def make(n):
        a = n.math("SINE", n.math("MULTIPLY", n.math("ADD", n.axis(n.pos, 0), n.axis(n.pos, 1)), thread))
        b = n.math("SINE", n.math("MULTIPLY", n.math("SUBTRACT", n.axis(n.pos, 2), n.math("MULTIPLY", n.axis(n.pos, 1), 0.3)), thread))
        w = n.math("MULTIPLY", a, b)
        fade = n.noise(n.pos, 0.8, 6, 0.62)
        c = n.mix(n.step(0.34, 0.66, fade), rgb(*dark), rgb(*light))
        c = n.mix(n.math("MULTIPLY", n.step(-0.2, 0.9, w), 0.16), c, rgb(255, 250, 236))
        up = n.step(-0.3, 0.8, n.axis(n.normal, 2))
        slime = n.math("MULTIPLY", n.math("ADD", 0.3, up), n.step(1 - grow, 1.1 - grow, n.noise(n.pos, 1.3, 6, 0.62)))
        c = n.mix(n.math("MULTIPLY", slime, 0.88), c, n.mix(n.noise(n.pos, 9, 4), rgb(34, 88, 56), rgb(156, 190, 78)))
        return c, 0.86, 0.0, n.math("ADD", n.math("MULTIPLY", w, 0.35), n.math("MULTIPLY", slime, 0.9)), 0.035
    return make


def scaly_gold(n):
    """Чеканное золото: узор из завитков, тёмная патина в углублениях."""
    v = n.voronoi(n.pos, 2.6)
    ring = n.math("ABSOLUTE", n.math("SINE", n.math("MULTIPLY", v, 17.0)))
    f = n.noise(n.pos, 6, 4)
    c = n.mix(n.step(0.1, 0.55, ring), rgb(150, 84, 20), rgb(255, 206, 66))
    c = n.mix(n.math("MULTIPLY", n.step(0.8, 1.0, ring), 0.7), c, rgb(255, 246, 176))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.75, f), 0.3), c, rgb(214, 130, 40))
    return c, n.math("ADD", 0.2, n.math("MULTIPLY", f, 0.2)), 0.85, ring, 0.05


MATERIALS.update({
    "gold_carved": scaly_gold,
    "gold_rich": lambda n: shiny_metal(n, (255, 212, 74), (196, 116, 22)),
    "silver_rich": lambda n: shiny_metal(n, (232, 238, 246), (120, 130, 150)),
    "wet_sand_castle": lambda n: castle_sand(n),
    "plastic_red": grained((238, 70, 60), (190, 38, 46), None, 0.35, 2.0, 0.3),
    "plastic_blue": grained((62, 142, 236), (34, 88, 190), None, 0.35, 2.0, 0.3),
    "plastic_yellow": grained((255, 214, 66), (230, 160, 30), None, 0.35, 2.0, 0.28),
    "plastic_teal": grained((60, 200, 186), (24, 130, 140), None, 0.35, 2.0, 0.3),
    "plastic_white": grained((246, 246, 240), (206, 214, 220), None, 0.35, 2.0, 0.3),
    "plastic_dark": grained((58, 62, 76), (34, 36, 46), (130, 136, 150), 0.35, 2.0, 0.22),
    "rusty": grained((186, 104, 62), (92, 52, 44), (232, 160, 96), 0.75, 2.4, 0.34),
    "brass_old": lambda n: old_brass(n),
    "bag": weave((206, 132, 116), (120, 96, 126)),
    "bag_dark": weave((132, 100, 92), (74, 66, 84), 0.36),
    "strap": weave((96, 84, 80), (54, 50, 62), 0.4, 24.0),
    "cavity": lambda n: flat(n, rgb(20, 16, 28), 1.0, 0, 0),
    "paper": grained((250, 236, 200), (216, 184, 134), (170, 120, 70), 0.9, 3.0, 0.1),
    "glass_green": lambda n: bottle(n),
    "cork": lambda n: harborkit.stone(n, rgb(214, 166, 116), rgb(140, 96, 62), 0.0, 5.0),
    "lens": lambda n: flat(n, rgb(40, 62, 92), 0.05, 0.0, 0.02),
})


def globe_old(n):
    """Старый глобус: выцветшее море, суша островами, меридианы."""
    c, rough, metal, h, depth = harborkit.flat(n, rgb(70, 150, 176), 0.4, 0, 0.3)
    land = n.step(0.52, 0.535, n.noise(n.pos, 0.55, 6, 0.6))
    shore = n.math("MULTIPLY", n.step(0.49, 0.52, n.noise(n.pos, 0.55, 6, 0.6)), n.math("SUBTRACT", 1.0, land))
    c = n.mix(n.math("MULTIPLY", shore, 0.7), c, rgb(176, 226, 214))
    c = n.mix(land, c, n.mix(n.noise(n.pos, 1.8, 5), rgb(176, 122, 58), rgb(238, 206, 128)))
    line = n.step(0.07, 0.03, n.math("ABSOLUTE", n.math("SINE", n.math("MULTIPLY", n.height(), 4.0))))
    c = n.mix(n.math("MULTIPLY", line, 0.5), c, rgb(110, 70, 50))
    return c, 0.45, 0.0, land, 0.03


MATERIALS["globe_old"] = globe_old


def shiny_metal(n, light, dark):
    f, big = n.noise(n.pos, 5, 5, 0.65), n.noise(n.pos, 1.1, 3)
    c = n.mix(n.step(0.3, 0.7, n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.12))), rgb(*dark), rgb(*light))
    c = n.mix(n.math("MULTIPLY", n.step(0.58, 0.74, f), 0.35), c, rgb(255, 250, 214))
    dent = n.step(0.2, 0.05, n.voronoi(n.pos, 3.4))
    c = n.mix(n.math("MULTIPLY", dent, 0.45), c, rgb(*[v * 0.7 for v in dark]))
    return c, n.math("ADD", 0.16, n.math("MULTIPLY", f, 0.22)), 0.85, n.math("SUBTRACT", f, dent), 0.02


def old_brass(n):
    c, rough, metal, h, depth = shiny_metal(n, (226, 176, 84), (128, 82, 40))
    g = n.step(0.5, 0.62, n.noise(n.pos, 1.6, 6, 0.62))
    c = n.mix(n.math("MULTIPLY", g, 0.85), c, n.mix(n.noise(n.pos, 6, 4), rgb(46, 134, 122), rgb(128, 214, 186)))
    return c, n.math("ADD", 0.3, n.math("MULTIPLY", g, 0.5)), 0.6, n.math("ADD", h, g), 0.025


def bottle(n):
    c = n.mix(n.step(0.3, 0.75, n.noise(n.pos, 0.9, 3)), rgb(22, 110, 84), rgb(96, 206, 150))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.62, n.noise(n.pos, 3.0, 6)), 0.6), c, rgb(224, 240, 214))
    return c, 0.12, 0.0, n.noise(n.pos, 3, 3), 0.01


def castle_sand(n):
    """Слепленный мокрый песок: песчинки, следы лопатки, осыпавшиеся кромки, вкрапления ракушек."""
    grain, big = n.noise(n.pos, 22, 3, 0.8), n.noise(n.pos, 0.7, 5)
    rows = n.math("SINE", n.math("ADD", n.math("MULTIPLY", n.height(), 5.2), n.math("MULTIPLY", n.noise(n.pos, 0.5, 3), 5.0)))
    c = n.mix(n.step(0.3, 0.7, big), rgb(214, 158, 96), rgb(252, 214, 146))
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 1.0, rows), 0.22), c, rgb(176, 118, 70))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.8, grain), 0.45), c, rgb(255, 242, 206))
    c = n.mix(n.math("MULTIPLY", n.step(0.45, 0.25, grain), 0.3), c, rgb(150, 100, 66))
    bit = n.step(0.1, 0.05, n.voronoi(n.pos, 1.9))
    c = n.mix(bit, c, n.mix(n.step(0.4, 0.6, n.noise(n.pos, 1.7, 2)), rgb(255, 250, 240), rgb(240, 130, 130)))
    return c, 0.92, 0.0, n.math("ADD", n.math("ADD", grain, n.math("MULTIPLY", rows, 0.25)), bit), 0.04


# --- Модель --------------------------------------------------------------------------------


class Sea(Dive):
    def __init__(self, name, zone="pier", tex=1024, seed=1, bevel=0.05):
        super().__init__(name, tex, seed, bevel)
        self.zone = zone
        self.stones = []  # (вершины Blender, грани, вид: Rock, Turf, Sand или None — решит наклон)
        self.dim = SHADE[zone]

    def settle(self, kind=None):
        """Всё, что собрано сейчас, становится камнем с общим листом."""
        self.bm.verts.index_update()
        self.stones.append(([v.co.copy() for v in self.bm.verts], [tuple(v.index for v in f.verts) for f in self.bm.faces], kind))
        self.bm.clear()
        layers = self.bm.verts.layers
        self.lp = layers.float_vector.get("lp") or layers.float_vector.new("lp")
        self.tint = layers.float.get("tint") or layers.float.new("tint")
        self.puff = layers.float_vector.get("puff") or layers.float_vector.new("puff")
        self.mats, self.two_sided = [], set()

    def rocky(self, tris, layers=0.35, lumps=0.7, chips=0.25, voxel=0.45, seed=0.0, kind=None):
        """Сплавляет глыбы в один обкатанный камень и отдаёт его общим листам."""
        self.carve("stone", tris, layers, lumps, chips, voxel, seed)
        self.settle(kind)

    def sight(self):
        self.bm.verts.index_update()
        verts = [v.co.copy() for v in self.bm.verts]
        faces = [tuple(v.index for v in f.verts) for f in self.bm.faces]
        for v, f, _ in self.stones:
            base = len(verts)
            verts += v
            faces += [tuple(i + base for i in q) for q in f]
        self.tree = BVHTree.FromPolygons(verts, faces)

    # Камень ------------------------------------------------------------------------------------

    def finish(self, view=(0.45, 0.4, 1.2), angle=50):
        self.rocks = self._rocks()
        super().finish(view, angle)

    def _rocks(self):
        made = []
        for k, (verts, faces, kind) in enumerate(self.stones):
            me = bpy.data.meshes.new(f"stone{k}")
            me.from_pydata(verts, [], faces)
            me.validate()
            me.shade_smooth()
            me.set_sharp_from_angle(angle=math.radians(52))
            o = bpy.data.objects.new(f"stone{k}", me)
            bpy.context.scene.collection.objects.link(o)
            made.append((o, kind))
        return made

    def _tone(self, o, kind):
        """Цвет вершин: тень в щелях, пятна тепла и холода, низ уходит в цвет воды."""
        me = o.data
        layer = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        me.color_attributes.active_color = layer
        scene = bpy.context.scene
        scene.cycles.samples = 64
        scene.world = scene.world or bpy.data.worlds.new("World")
        scene.world.light_settings.distance = 5.0
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        me.materials.append(bpy.data.materials.new("plain"))
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        ao = np.array([c.color[0] for c in layer.data], np.float32)
        co = np.array([BACK @ v.co for v in me.vertices], np.float32)
        up = np.array([(BACK @ v.normal).y for v in me.vertices], np.float32)
        low, high = (np.array(c, np.float32) for c in self.dim)
        k = np.clip(np.clip(ao * 1.2, 0, 1) ** 0.85 * (0.90 + 0.12 * up), 0, 1)[:, None]
        c = low * 0.42 * (1 - k) + high * k
        spot = np.array([noise.fractal(Vector(p) * 0.13, 1.0, 2.0, 4) for p in co.tolist()], np.float32)[:, None]
        c = c * (1 + np.clip(spot, -1, 0.35) * np.array((0.16, 0.22, 0.30), np.float32))
        if kind == "Sand" and self.zone == "reef":
            c = c * np.array((1.0, 0.90, 0.92), np.float32)
        rgba = np.ones((len(co), 4), np.float32)
        rgba[:, :3] = np.clip(c, 0.02, 1)
        layer.data.foreach_set("color", rgba.ravel())

    def _split(self):
        """Делит камень на отвесный и верхний: у каждого свой лист."""
        parts = {}
        for o, kind in self.rocks:
            self._tone(o, kind)
            me = o.data
            normals = [Vector(n.vector) for n in me.corner_normals]
            colors = [tuple(c.color) for c in me.color_attributes["Col"].data]
            soft = {}
            if kind is None:  # граница пятен дёрна рваная, а не по линейке
                for p in me.polygons:
                    c = BACK @ p.center
                    soft[p.index] = (BACK @ p.normal).y + 0.12 * noise.noise(c * 0.6) > 0.66
            for p in me.polygons:
                name = kind or ("Turf" if soft[p.index] else "Rock")
                verts, faces, cols, nor, index = parts.setdefault(name, ([], [], [], [], {}))
                ids = []
                for li, vi in zip(p.loop_indices, p.vertices):
                    key = (o.name, vi)
                    if key not in index:
                        index[key] = len(verts)
                        verts.append(me.vertices[vi].co.copy())
                        cols.append(colors[vi])
                    ids.append(index[key])
                    nor.append(normals[li])
                faces.append(tuple(ids))
            bpy.data.objects.remove(o)
        self.shown = []
        for name, (verts, faces, cols, nor, _) in parts.items():
            me = bpy.data.meshes.new(name)
            me.from_pydata(verts, [], faces)
            layer = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
            me.color_attributes.active_color = layer
            layer.data.foreach_set("color", np.array(cols, np.float32).ravel())
            me.shade_smooth()
            me.normals_split_custom_set([tuple(v) for v in nor])
            o = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(o)
            me.materials.append(self._plain(name))
            self.shown.append((o, name))
            self.extras.append(o)

    def _plain(self, name):
        """Для экспорта: только цвет вершин."""
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        t = m.node_tree
        col = t.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Col"
        t.links.new(col.outputs[0], t.nodes["Principled BSDF"].inputs["Base Color"])
        return m

    def _dress(self, name):
        """Для рендера: лист в мировых координатах, как его кладёт Roblox."""
        m = bpy.data.materials.new(name + "Look")
        m.use_nodes = True
        t = m.node_tree
        bsdf = t.nodes["Principled BSDF"]
        geo = t.nodes.new("ShaderNodeNewGeometry")
        at = t.nodes.new("ShaderNodeVectorMath")
        at.operation = "SCALE"
        at.inputs["Scale"].default_value = 1 / TILE
        t.links.new(geo.outputs["Position"], at.inputs[0])

        def tex(kind):
            q = t.nodes.new("ShaderNodeTexImage")
            q.image = bpy.data.images.load(os.path.join(HERE, "sheets", f"{SKINS[self.zone][name]}_{kind}.png"), check_existing=True)
            q.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            q.projection, q.projection_blend = "BOX", 0.25
            t.links.new(at.outputs[0], q.inputs[0])
            return q.outputs[0]

        col = t.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Col"
        mul = t.nodes.new("ShaderNodeMix")
        mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
        mul.inputs[0].default_value = 1
        t.links.new(tex("color"), mul.inputs[6])
        t.links.new(col.outputs[0], mul.inputs[7])
        t.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.8
        nm = t.nodes.new("ShaderNodeNormalMap")
        nm.space = "TANGENT"
        nm.inputs["Strength"].default_value = 0.0
        t.links.new(nm.outputs[0], bsdf.inputs["Normal"])
        return m

    def _export(self, obj, view):
        self._split()
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        for o, _ in self.shown:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obj
        quiet = os.environ.get("SKIP_RENDER")
        os.environ["SKIP_RENDER"] = "1"
        super()._export(obj, view)
        if quiet:
            return
        del os.environ["SKIP_RENDER"]
        for o, name in self.shown:
            o.data.materials.clear()
            o.data.materials.append(self._dress(name))
        whole = [obj, *self.extras]
        co = np.array([v.co for o in whole for v in o.data.vertices])
        lo, hi = co.min(0), co.max(0)
        harborkit.render(self.name, np.array((lo[0], lo[2], -hi[1])), np.array((hi[0], hi[2], -lo[1])), view)

    # Цветы и мелочь ------------------------------------------------------------------------------

    def bloom(self, at, normal, size, look, petals=9, rows=2, cup=0.5, stem=0.0, heart="pearl", fine=True):
        """Подводный цветок: лепестки лодочкой в два ряда, тычинки, стебелёк. fine=False — для стен вдали."""
        steps = 3 if fine else 2
        petals, rows = (min(petals, 8), rows) if fine else (6, 1)
        r, at, d = self.rng, Vector(at), Vector(normal).normalized()
        d = (d * 0.6 + UP * 0.5 + Vector((r.uniform(-0.2, 0.2), 0, 0.25))).normalized()
        side = d.cross(Vector((0.31, 0.2, 0.93))).normalized()
        if stem:
            top = at + UP * stem * 0.5 + d * stem * 0.5
            self.tube([at - UP * 0.2, at + UP * stem * 0.5, top], [size * 0.12, size * 0.09, size * 0.11], "weed", 6)
            at = top
        for row in range(rows):
            far, lift = size * (1 - 0.3 * row), cup + 0.55 * row
            for k in range(petals):
                q = Matrix.Rotation((k + 0.5 * row) / petals * TAU + r.uniform(-0.08, 0.08), 3, d) @ side
                across = d.cross(q).normalized()
                verts, local = [], []
                for i in range(steps + 1):
                    t = i / steps
                    c = at + q * far * (0.12 + 0.88 * t) + d * far * (lift * t - 0.55 * lift * t * t * (1.25 if row == 0 else 0.7)) + d * 0.02 * row
                    w = far * 2.6 / petals * (math.sin((0.12 + t * 0.8) * math.pi) ** 0.8 + 0.05)
                    for s in (-1, 0, 1):
                        verts.append(c + across * s * w - d * (0.0 if s else 0.12 * w))
                        local.append((t, s, row))
                faces = [(a * 3 + b, a * 3 + b + 1, a * 3 + b + 4, a * 3 + b + 3) for a in range(steps) for b in range(2)]
                self.add(verts, faces, "b_" + look, local, 0.0)
        self.two_sided.add("b_" + look)
        self.blob(at + d * size * 0.16, (size * 0.17,) * 3, heart, 1)
        for k in range(5 if fine else 0):
            q = Matrix.Rotation(k / 5 * TAU, 3, d) @ side
            p = at + d * size * 0.36 + q * size * 0.2
            self.tube([at + d * size * 0.1, p, p + d * size * 0.09], [size * 0.02, size * 0.02, size * 0.05], "gold", 3)

    def posy(self, at, normal, size, looks, count=5, spread=1.5, fine=True):
        """Букетик: несколько цветков разного роста и раскраски."""
        r = self.rng
        for k in range(count):
            a = k * 2.4
            off = Vector((math.cos(a), 0, math.sin(a) * 0.8)) * size * spread * math.sqrt(k / count)
            got = self.hit(Vector(at) + off + UP * 3, (0, -1, 0)) if getattr(self, "tree", None) else None
            p = got[0] if got and abs(got[0].y - at[1]) < size * 1.6 else Vector(at) + off
            self.bloom(p, normal, size * r.uniform(0.7, 1.1), looks[k % len(looks)], r.choice((7, 8, 9)), 2, r.uniform(0.35, 0.8), size * r.uniform(0.4, 1.5), fine=fine)


def model(view, seed, zone="pier", tex=1024):
    """Обёртка: имя модели — имя функции."""
    def wrap(build):
        def run():
            m = Sea(build.__name__, zone, tex, seed)
            build(m, m.rng)
            m.finish(view=view)
        run.__name__ = build.__name__
        ALL.append(run)
        return run
    return wrap


ALL = []


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for build in ALL:
        if not want or build.__name__ in want or any(w.endswith("*") and build.__name__.startswith(w[:-1]) for w in want):
            build()
