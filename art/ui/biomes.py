"""Подводные фоны для карточек рыб: по шесть биомов на лист 1024×1024, клетки 512×341 (2×3).

SHEET=1 blender --background --factory-startup --python-exit-code 1 --python art/ui/biomes.py

Середина кадра пустая и светлая — там стоит рыба. Порядок — как Config.Zones, в игре Ui.biome.
Дымка: чем дальше предмет, тем ближе его цвет к цвету воды в этой точке кадра.
"""

import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import pixels, save, shrink  # noqa: E402

W, H = 512, 341


def lin(h):
    def f(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return tuple(f(int(h[i : i + 2], 16)) for i in (0, 2, 4)) + (1,)


def water_nodes(nt, low, mid, high):
    """Цвет воды по высоте кадра."""
    tc, sep = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].color, e[1].color = lin(low), lin(high)
    e.new(0.5).color = lin(mid)
    nt.links.new(tc.outputs["Window"], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], ramp.inputs[0])
    return ramp.outputs[0]


class Biome:
    def __init__(self, low, mid, high, thick=0.055, sun=3.0):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.water, self.thick = (low, mid, high), thick
        sc = self.sc = bpy.context.scene
        sc.render.engine = "CYCLES"
        sc.cycles.samples = 48
        sc.cycles.use_denoising = True
        sc.render.resolution_x, sc.render.resolution_y = W * 2, H * 2
        sc.view_settings.view_transform = "Standard"
        w = bpy.data.worlds.new("w")
        sc.world = w
        w.use_nodes = True
        nt = w.node_tree
        # Камера видит воду, а предметы освещает ровный свет того же оттенка.
        back = nt.nodes["Background"]
        amb = nt.nodes.new("ShaderNodeBackground")
        amb.inputs[0].default_value, amb.inputs[1].default_value = lin(high), 0.75
        path, mix = nt.nodes.new("ShaderNodeLightPath"), nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(water_nodes(nt, *self.water), back.inputs[0])
        nt.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
        nt.links.new(amb.outputs[0], mix.inputs[1])
        nt.links.new(back.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], nt.nodes["World Output"].inputs[0])
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        cam.location, cam.data.lens = (0, -10, 2.4), 32
        cam.rotation_euler = (Vector((0, 0, 2.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        la = bpy.data.lights.new("sun", "SUN")
        la.energy, la.angle = sun, 0.2
        o = bpy.data.objects.new("sun", la)
        o.rotation_euler = (0.5, 0.35, 0)
        sc.collection.objects.link(o)

    def mat(self, color, glow=0.0, rough=0.5):
        m = bpy.data.materials.new("m")
        m.use_nodes = True
        nt = m.node_tree
        b, out = nt.nodes["Principled BSDF"], nt.nodes["Material Output"]
        b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = lin(color), rough
        if glow:
            b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = lin(color), glow
        cam, sub = nt.nodes.new("ShaderNodeCameraData"), nt.nodes.new("ShaderNodeMath")
        sub.operation, sub.inputs[1].default_value = "SUBTRACT", 7
        mul, exp, inv = (nt.nodes.new("ShaderNodeMath") for _ in range(3))
        mul.operation, mul.inputs[1].default_value = "MULTIPLY", -self.thick
        exp.operation, exp.inputs[0].default_value = "POWER", math.e
        inv.operation, inv.inputs[0].default_value, inv.use_clamp = "SUBTRACT", 1, True
        emit, mix = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(water_nodes(nt, *self.water), emit.inputs[0])
        for a, z in ((cam.outputs["View Distance"], sub.inputs[0]), (sub.outputs[0], mul.inputs[0]), (mul.outputs[0], exp.inputs[1]), (exp.outputs[0], inv.inputs[1])):
            nt.links.new(a, z)
        nt.links.new(inv.outputs[0], mix.inputs[0])
        nt.links.new(b.outputs[0], mix.inputs[1])
        nt.links.new(emit.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs[0])
        return m

    def add(self, o, m):
        o.data.materials.append(m)
        if o.type == "MESH":
            for p in o.data.polygons:
                p.use_smooth = True
        return o

    def floor(self, m, bump=0.5, seed=0):
        n = 90
        rnd = random.Random(seed)
        ph = [(rnd.uniform(0.25, 0.9), rnd.uniform(0.25, 0.9), rnd.uniform(0, 6)) for _ in range(5)]
        vs, fs = [], []
        for j in range(n):
            for i in range(n):
                x, y = (i / (n - 1) - 0.5) * 60, -9 + j / (n - 1) * 50
                z = sum(math.sin(x * a + y * b + c) for a, b, c in ph) * 0.12 * bump
                z += 0.055 * abs(x) * bump + max(0, y - 3) * 0.05
                vs.append((x, y, z))
        for j in range(n - 1):
            for i in range(n - 1):
                k = j * n + i
                fs.append((k, k + 1, k + n + 1, k + n))
        me = bpy.data.meshes.new("floor")
        me.from_pydata(vs, [], fs)
        o = bpy.data.objects.new("floor", me)
        self.sc.collection.objects.link(o)
        return self.add(o, m)

    def ball(self, m, at, s, rough=0.0, seed=0):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, location=at)
        o = bpy.context.object
        o.scale = s if isinstance(s, tuple) else (s, s, s)
        if rough:
            rnd = random.Random(seed)
            ax = [(Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(), rnd.uniform(1.5, 4), rnd.uniform(0, 6)) for _ in range(6)]
            for v in o.data.vertices:
                v.co *= 1 + rough * sum(math.sin(v.co.dot(a) * f + p) for a, f, p in ax) / 3
        return self.add(o, m)

    def tube(self, m, pts, r, taper=None):
        c = bpy.data.curves.new("c", "CURVE")
        c.dimensions, c.bevel_depth, c.bevel_resolution, c.use_fill_caps = "3D", r, 5, True
        s = c.splines.new("BEZIER")
        s.bezier_points.add(len(pts) - 1)
        for i, (p, q) in enumerate(zip(s.bezier_points, pts)):
            p.co, p.handle_left_type, p.handle_right_type = q, "AUTO", "AUTO"
            p.radius = taper[i] if taper else 1
        o = bpy.data.objects.new("c", c)
        self.sc.collection.objects.link(o)
        c.materials.append(m)
        return o

    def coral(self, m, at, size, rnd, depth=3):
        """Ветвистый коралл."""

        def grow(p, d, ln, r, k):
            q = p + d * ln
            self.tube(m, [p, (p + q) / 2 + Vector((rnd.uniform(-0.1, 0.1), 0, 0)) * ln, q], r, [1, 0.9, 0.8])
            if k == 0:
                self.ball(m, q, r * 1.15)
                return
            for s in (-1, 1):
                t = (d + Vector((s * rnd.uniform(0.45, 0.8), rnd.uniform(-0.3, 0.3), 0.15))).normalized()
                grow(q, t, ln * rnd.uniform(0.68, 0.85), r * 0.78, k - 1)

        grow(Vector(at), Vector((0, 0, 1)), size * 0.42, size * 0.075, depth)

    def weed(self, m, at, height, rnd, wide=0.14):
        """Лента водоросли: плоская, волнистая, к верху уже."""
        n, ph, amp = 14, rnd.uniform(0, 6), rnd.uniform(0.15, 0.35)
        vs, fs = [], []
        for i in range(n):
            t = i / (n - 1)
            x = at[0] + amp * math.sin(ph + t * 5) * t * 1.6
            w = wide * (1 - t**2.2) * (1.15 + 0.35 * math.sin(i * 1.7)) + 0.01
            vs += [(x - w, at[1] + 0.12 * math.sin(i * 1.3), at[2] + t * height), (x + w, at[1] - 0.12 * math.sin(i * 1.3), at[2] + t * height)]
        for i in range(n - 1):
            fs.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        me = bpy.data.meshes.new("weed")
        me.from_pydata(vs, [], fs)
        o = bpy.data.objects.new("weed", me)
        self.sc.collection.objects.link(o)
        o.modifiers.new("s", "SOLIDIFY").thickness = 0.05
        o.modifiers.new("d", "SUBSURF").render_levels = 2
        return self.add(o, m)

    def spike(self, m, at, r, h, lean=0.0, down=False):
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, radius2=r * 0.06, depth=h, location=(at[0], at[1], at[2] + (-h / 2 if down else h / 2)), rotation=(math.pi if down else 0, lean, r * 9))
        o = bpy.context.object
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments = r * 0.09, 2
        o.data.materials.append(m)
        return o

    def bubbles(self, n, rnd, color="FFFFFF", size=0.09, glow=0.35):
        m = self.mat(color, glow, 0.1)
        for _ in range(n):
            x = rnd.choice((-1, 1)) * rnd.uniform(1.6, 5)
            self.ball(m, (x, rnd.uniform(-3, 3), rnd.uniform(0.6, 5.4)), size * rnd.uniform(0.4, 1.3))

    def shot(self, shafts, tint):
        path = os.path.join(HERE, "_bg.png")
        self.sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        a = pixels(path)
        os.remove(path)
        h, w = a.shape[:2]
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        x, y = x / w, y / h
        add = np.zeros((h, w), np.float32)
        if shafts:  # косые лучи солнца сверху
            u = (x - 0.45) / (0.55 + (1 - y) * 0.9) + (1 - y) * 0.12
            beam = np.clip(np.sin(u * 23) * 0.6 + np.sin(u * 41 + 1.3) * 0.5, 0, 1)
            add += beam * np.clip(y * 1.25 - 0.12, 0, 1) ** 1.6 * shafts
        r = np.hypot((x - 0.5) / 0.46, (y - 0.52) / 0.5)
        add += np.clip(1 - r, 0, 1) ** 1.3 * 0.26  # светлое пятно за рыбой
        c = np.array(lin(tint)[:3]) ** (1 / 2.2)
        a[..., :3] += (c - a[..., :3]) * np.clip(add, 0, 1)[..., None]
        edge = np.clip(np.hypot((x - 0.5) / 0.72, (y - 0.5) / 0.72) - 0.62, 0, 1)
        a[..., :3] *= (1 - edge * 0.55)[..., None]
        a[..., 3] = 1
        return shrink(a, W, H)


def sides(rnd, near=2.4, far=6.5):
    return rnd.choice((-1, 1)) * rnd.uniform(near, far)


def shallows():
    b, rnd = Biome("2FB6E0", "6ADDF2", "D2FBFF", 0.05), random.Random(3)
    b.floor(b.mat("FFE0A0"), 0.7, 1)
    for i in range(9):
        b.weed(b.mat(rnd.choice(("4CCB6A", "7BE07A", "2FB07A"))), (sides(rnd, 3, 6), rnd.uniform(-2, 5), 0), rnd.uniform(1.4, 3), rnd)
    for i in range(7):
        b.ball(b.mat(rnd.choice(("C9B79A", "A9BBC6", "E2CBA4"))), (sides(rnd, 2.2, 6), rnd.uniform(-3, 5), 0.1), (rnd.uniform(0.3, 0.9), 0.5, rnd.uniform(0.25, 0.6)), 0.12, i)
    for x, y, c, t in ((-2.3, -4.6, "FF8A3C", 0.3), (2.6, -4.2, "FF6FA0", 1.1)):
        for k in range(5):
            a = t + k * 2 * math.pi / 5
            b.tube(b.mat(c), [(x, y, 0.32), (x + 0.42 * math.cos(a), y + 0.42 * math.sin(a), 0.2)], 0.13, [1.2, 0.5])
    b.coral(b.mat("FF86B4"), (4.2, 1.5, 0.1), 2.0, rnd)
    b.bubbles(14, rnd)
    return b.shot(0.42, "FFFFFF")


def reef():
    b, rnd = Biome("1390B8", "39CFCB", "B6FFF0", 0.05), random.Random(8)
    b.floor(b.mat("F6D9B0"), 1.0, 2)
    colors = ("FF5F8F", "FF9A3C", "B96BFF", "FFD24A", "FF7A6B", "5BE0C8")
    for i in range(13):
        b.coral(b.mat(rnd.choice(colors)), (sides(rnd, 2.7, 6.5), rnd.uniform(-2.5, 6), 0.1), rnd.uniform(1.5, 3.2), rnd)
    for i in range(9):
        r = rnd.uniform(0.35, 0.9)
        b.ball(b.mat(rnd.choice(colors)), (sides(rnd, 2.2, 6), rnd.uniform(-3.5, 5), r * 0.4), r, 0.07, i)
    for i in range(5):  # трубчатые губки
        x, y, m = sides(rnd, 3, 6), rnd.uniform(-1, 4), b.mat(rnd.choice(colors))
        for k in range(3):
            b.tube(m, [(x + k * 0.36, y, 0), (x + k * 0.4, y, 0.8 + 0.4 * k)], 0.19, [0.8, 1.2])
    b.bubbles(12, rnd)
    return b.shot(0.36, "F4FFF4")


def kelp():
    b, rnd = Biome("0F6A5A", "3FAE6E", "E4F9A0", 0.075), random.Random(5)
    b.floor(b.mat("7C7A48"), 1.0, 3)
    for i in range(34):
        b.weed(b.mat(rnd.choice(("4FA23A", "8CCB3E", "2E8450", "B5C93B"))), (sides(rnd, 2.2, 8), rnd.uniform(-3, 9), 0), rnd.uniform(3.5, 8), rnd, 0.24)
    for i in range(6):  # корни
        x, y = sides(rnd, 3, 6), rnd.uniform(-1, 5)
        b.tube(b.mat("6B4A2C"), [(x, y, 7), (x + 0.3, y, 3), (x + rnd.uniform(-1, 1), y - 0.5, 0)], 0.24, [1.2, 0.9, 0.5])
    for i in range(6):
        b.ball(b.mat("6F7F55"), (sides(rnd, 2, 6), rnd.uniform(-3, 4), 0.1), (0.7, 0.5, 0.45), 0.14, i)
    b.bubbles(12, rnd, "F2FFC0")
    return b.shot(0.4, "F6FFC8")


def deep():
    b, rnd = Biome("081A55", "1E50B4", "4F9CF0", 0.07, 1.6), random.Random(11)
    b.floor(b.mat("4C66A8"), 1.2, 4)
    for i in range(12):
        b.ball(b.mat(rnd.choice(("2C4488", "38549C", "24386F"))), (sides(rnd, 2.8, 8), rnd.uniform(-2, 8), 0.3), (rnd.uniform(0.7, 1.6), 0.9, rnd.uniform(0.9, 2.8)), 0.2, i)
    for i in range(9):  # светящиеся актинии
        x, y, c = sides(rnd, 2.2, 5.6), rnd.uniform(-3.5, 3), rnd.choice(("46F0FF", "B77BFF", "5CFFC4"))
        for k in range(4):
            a, h = rnd.uniform(-0.5, 0.5), rnd.uniform(0.5, 1.1)
            b.tube(b.mat("3A62B8"), [(x, y, 0), (x + a * 0.5, y, h * 0.6), (x + a, y, h)], 0.05)
            b.ball(b.mat(c, 2.2), (x + a, y, h), 0.12)
    b.bubbles(16, rnd, "8FE8FF", 0.08, 0.8)
    return b.shot(0.26, "9CD4FF")


def frozen():
    b, rnd = Biome("3A86CC", "86CDF4", "EFFCFF", 0.055), random.Random(2)
    b.floor(b.mat("F2FAFF"), 0.9, 5)
    ice = [b.mat(c, 0.08, 0.12) for c in ("9FDCFF", "C6EEFF", "78BDF2", "B7C9FF")]
    for i in range(17):
        x = sides(rnd, 2.8, 7.5)
        b.spike(rnd.choice(ice), (x, rnd.uniform(-2, 7), -0.2), rnd.uniform(0.3, 0.8), rnd.uniform(1.4, 4.2), rnd.uniform(-0.25, 0.25))
    for i in range(18):
        b.spike(rnd.choice(ice), (rnd.uniform(-7, 7), rnd.uniform(-1, 6), 6.6), rnd.uniform(0.25, 0.6), rnd.uniform(0.8, 2.3), 0, True)
    for i in range(7):
        b.ball(b.mat("FFFFFF"), (sides(rnd, 2.2, 6), rnd.uniform(-3.5, 4), 0), (rnd.uniform(0.5, 1.1), 0.6, 0.4), 0.06, i)
    b.bubbles(22, rnd, "FFFFFF", 0.07, 0.6)
    return b.shot(0.34, "FFFFFF")


def volcanic():
    b, rnd = Biome("FF7A2A", "B8323A", "3E0F2E", 0.06, 1.4), random.Random(9)
    b.floor(b.mat("5A2A34"), 1.0, 6)
    rock = [b.mat(c, 0, 0.35) for c in ("3A2230", "4B2A38", "2B1A28")]
    lava = b.mat("FF8A1E", 3.0)
    for i in range(13):
        b.ball(rnd.choice(rock), (sides(rnd, 2.8, 8), rnd.uniform(-2, 7), 0.2), (rnd.uniform(0.7, 1.5), 0.9, rnd.uniform(0.9, 3)), 0.24, i)
    for i in range(5):
        x, y, h = sides(rnd, 3.4, 6.6), rnd.uniform(1, 6), rnd.uniform(1.8, 3.2)
        b.spike(rnd.choice(rock), (x, y, -0.2), 1.3, h)
        b.ball(lava, (x, y, h - 0.42), 0.26)
        b.tube(lava, [(x, y - 0.1, h - 0.4), (x + 0.2, y - 0.75, h * 0.5), (x - 0.1, y - 1.25, 0.1)], 0.09)
    for i in range(7):  # трещины с лавой по дну
        x, y = rnd.uniform(-5, 5), rnd.uniform(-5.5, 2)
        pts = [(x + k * 0.75, y + rnd.uniform(-0.35, 0.35), 0.2 + 0.03 * abs(x)) for k in range(4)]
        b.tube(lava, pts, 0.09, [0.4, 1, 1, 0.4])
    b.bubbles(26, rnd, "FFB347", 0.06, 3)
    return b.shot(0, "FFC27A")


def city():
    b, rnd = Biome("148C8E", "34BDB0", "C8F5D8", 0.05, 3.0), random.Random(4)
    b.floor(b.mat("E8CE98"), 0.35, 7)
    marble, gold, teal = b.mat("F6F1E2", 0, 0.45), b.mat("FFC53A", 0.12, 0.3), b.mat("25B5A8", 0, 0.3)

    def column(x, y, tall, r=0.34, whole=True):
        b.tube(marble, [(x, y, 0), (x, y, tall)], r)
        b.tube(marble, [(x, y, 0.02), (x, y, 0.28)], r * 1.5)
        for k in range(7):  # желобки
            a = math.pi + k * math.pi / 6
            b.tube(b.mat("D9DCD6", 0, 0.5), [(x + math.cos(a) * r, y + math.sin(a) * r, 0.3), (x + math.cos(a) * r, y + math.sin(a) * r, tall)], r * 0.13)
        if whole:
            b.tube(gold, [(x, y, tall - 0.02), (x, y, tall + 0.14)], r * 1.25)
            b.tube(marble, [(x, y, tall + 0.14), (x, y, tall + 0.44)], r * 1.65)

    def shrine(x, y, s):  # круглая беседка под куполом
        for k in range(6):
            a = k * math.pi / 3 + 0.3
            column(x + math.cos(a) * 1.25 * s, y + math.sin(a) * 1.25 * s, 2.5 * s, 0.17 * s)
        b.tube(marble, [(x, y, 2.9 * s), (x, y, 3.2 * s)], 1.65 * s)
        up = [k * math.pi / 20 for k in range(10)]  # купол: круги всё уже кверху
        b.tube(teal, [(x, y, (3.2 + 1.25 * math.sin(a)) * s) for a in up], 1.5 * s, [math.cos(a) for a in up])
        b.tube(gold, [(x, y, 3.14 * s), (x, y, 3.3 * s)], 1.56 * s)
        b.tube(gold, [(x, y, 4.4 * s), (x, y, 4.95 * s)], 0.09 * s, [1, 0.6])
        b.ball(gold, (x, y, 4.95 * s), 0.17 * s)

    column(-3.5, -2.4, 3.3)
    column(-5.4, 0.6, 4.6)
    column(-3.7, 4.2, 4.2, 0.36)
    column(3.3, -2.7, 1.25, 0.34, False)
    shrine(5.0, 2.0, 1.0)
    shrine(-7.2, 9, 1.35)
    shrine(3.8, 11, 1.1)
    b.tube(marble, [(3.1, -4.3, 0.34), (4.7, -3.6, 0.34)], 0.33)  # упавший барабан
    for x, y, c in ((-2.5, -4.4, "D8703A"), (4.6, -1.4, "3E9AB0")):  # амфоры
        b.ball(b.mat(c), (x, y, 0.5), (0.36, 0.36, 0.46))
        b.tube(b.mat(c), [(x, y, 0.8), (x, y, 1.12)], 0.15, [1, 1.3])
        b.tube(gold, [(x, y, 0.5), (x, y, 0.62)], 0.372)
    for i in range(9):  # монеты
        x, y = rnd.uniform(-2.2, -1.5) if i % 2 else rnd.uniform(2.0, 2.8), rnd.uniform(-4.7, -3.6)
        b.tube(gold, [(x, y, 0.1), (x, y, 0.15)], 0.15)
    b.coral(b.mat("FF6F8E"), (-4.9, -2.0, 0.1), 1.3, rnd)
    b.coral(b.mat("B07BFF"), (6.0, -1.0, 0.1), 1.5, rnd)
    for x, y in ((-4.4, -0.8), (6.2, 0.4), (-6.4, 2)):
        b.weed(b.mat("3FBF7C"), (x, y, 0), 2.0, rnd)
    b.bubbles(14, rnd, "FFF3C0")
    return b.shot(0.4, "FFF2B8")


# Листы по шесть биомов: biomes.png, biomes_2.png. SHEET — какой собрать, ONLY — пробный рендер.
SHEET = int(os.environ.get("SHEET", "1"))
SHEETS = ((shallows, reef, kelp, deep, frozen, volcanic), (city,))
ONLY = os.environ.get("ONLY", "").split(",") if os.environ.get("ONLY") else None
sheet = np.zeros((1024, 1024, 4), np.float32)
sheet[..., 3] = 1
for i, make in enumerate(SHEETS[SHEET - 1]):
    if ONLY and make.__name__ not in ONLY:
        continue
    top = 1024 - (i // 2 + 1) * H
    sheet[top : top + H, i % 2 * W : i % 2 * W + W] = make()
    print("BIOME", make.__name__, flush=True)
save(sheet, os.path.join(os.environ.get("OUT", HERE), "biomes.png" if SHEET == 1 else f"biomes_{SHEET}.png"))
