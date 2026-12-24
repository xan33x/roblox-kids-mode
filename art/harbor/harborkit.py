"""Общий набор для моделей гавани: детали, процедурные материалы, запекание PBR, GLB и рендер.

Координаты в скриптах — как в Roblox: X вправо, Y вверх, Z на зрителя, размеры в студах
(числа можно брать прямо из src/server/Game/World.luau). В Blender они переводятся сами.

  m = Model("harbor", "pier_deck", tex=1024)
  m.box((0, 0, 0), (12, 0.4, 0.9), "wood")   — детали складываются в одну сетку
  m.finish()                                  — развёртка, запекание, GLB, рендер

Каждая деталь несёт атрибуты: lp — свои координаты (волокна дерева идут вдоль длинной стороны
при любом повороте) и tint — случайный оттенок. Материалы читают их и запекаются в одну
развёртку: цвет с тенью в щелях, нормали со скруглёнными кромками, шероховатость, металл.

Переменные окружения: SKIP_RENDER=1 — без рендера; SAMPLES — качество рендера (48).
"""

import json
import math
import os
import random
import tempfile

import bpy  # раньше bmesh: при запуске через pip-модуль bpy остальные модули появляются после него
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
TO_BLENDER = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Roblox (x, y, z) -> Blender (x, -z, y)


import listing  # лежит рядом, путь уже добавил тот, кто подключил harborkit


def lin(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(r, g, b):
    return (lin(r), lin(g), lin(b), 1)


# --- Материалы ----------------------------------------------------------------------


class Nodes:
    """Короткая запись узлов шейдера."""

    def __init__(self, tree):
        self.t = tree
        self.lp = self.attr("lp", 1)
        self.tint = self.attr("tint", 2)
        geo = tree.nodes.new("ShaderNodeNewGeometry")
        self.pos = geo.outputs["Position"]
        self.normal = geo.outputs["Normal"]

    def attr(self, name, out):
        n = self.t.nodes.new("ShaderNodeAttribute")
        n.attribute_name = name
        return n.outputs[out]

    def put(self, socket, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.t.links.new(value, socket)
        else:
            socket.default_value = value

    def math(self, op, a, b=0.0, c=0.0):
        n = self.t.nodes.new("ShaderNodeMath")
        n.operation = op
        for s, v in zip(n.inputs, (a, b, c)):
            self.put(s, v)
        return n.outputs[0]

    def scale(self, vec, xyz):
        n = self.t.nodes.new("ShaderNodeVectorMath")
        n.operation = "MULTIPLY"
        self.put(n.inputs[0], vec)
        n.inputs[1].default_value = xyz
        return n.outputs[0]

    def noise(self, vec, scale, detail=4.0, rough=0.55, distort=0.0):
        n = self.t.nodes.new("ShaderNodeTexNoise")
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distort
        return n.outputs[0]

    def voronoi(self, vec, scale, feature="F1"):
        n = self.t.nodes.new("ShaderNodeTexVoronoi")
        n.feature = feature
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        return n.outputs[0]

    def wave(self, vec, scale, distort=0.0, axis="X"):
        n = self.t.nodes.new("ShaderNodeTexWave")
        n.bands_direction = axis
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Distortion"].default_value = distort
        n.inputs["Detail"].default_value = 2
        return n.outputs[1]

    def step(self, a, b, x):
        """Плавный переход 0→1, когда x идёт от a к b (a может быть больше b)."""
        n = self.t.nodes.new("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        flip = a > b
        self.put(n.inputs["Value"], x)
        n.inputs["From Min"].default_value = min(a, b)
        n.inputs["From Max"].default_value = max(a, b)
        n.inputs["To Min"].default_value = 1 if flip else 0
        n.inputs["To Max"].default_value = 0 if flip else 1
        return n.outputs[0]

    def mix(self, fac, a, b):
        n = self.t.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        self.put(n.inputs[0], fac)
        self.put(n.inputs[6], a)
        self.put(n.inputs[7], b)
        return n.outputs[2]

    def axis(self, vec, i):
        n = self.t.nodes.new("ShaderNodeSeparateXYZ")
        self.put(n.inputs[0], vec)
        return n.outputs[i]

    def height(self):
        return self.axis(self.pos, 2)


def wood(n, light, dark, grey=0.25, wet=False):
    grain = n.noise(n.scale(n.lp, (0.35, 5, 5)), 2.2, 6, 0.6, 0.4)
    fiber = n.noise(n.scale(n.lp, (0.5, 26, 26)), 2.0, 3)
    knots = n.step(0.16, 0.02, n.voronoi(n.scale(n.lp, (0.35, 0.9, 0.9)), 0.7))
    cracks = n.step(0.63, 0.72, n.noise(n.scale(n.lp, (0.18, 9, 9)), 1.7, 2, 0.4))
    tone = n.math("ADD", grain, n.math("MULTIPLY", n.tint, 0.12))
    color = n.mix(n.step(0.25, 0.8, tone), dark, light)
    color = n.mix(n.math("MULTIPLY", n.step(0.4, 0.75, fiber), 0.35), color, dark)
    worn = n.step(0.5, 0.75, n.noise(n.pos, 0.35, 5))
    color = n.mix(n.math("MULTIPLY", worn, grey), color, rgb(168, 152, 132))
    color = n.mix(n.math("MULTIPLY", knots, 0.75), color, rgb(58, 36, 22))
    color = n.mix(n.math("MULTIPLY", cracks, 0.7), color, rgb(40, 26, 18))
    rough = n.math("ADD", 0.68, n.math("MULTIPLY", fiber, 0.22))
    h = n.math("ADD", n.math("MULTIPLY", grain, 0.35), n.math("MULTIPLY", fiber, 0.3))
    h = n.math("SUBTRACT", h, n.math("MULTIPLY", cracks, 0.7))
    if wet:  # у воды дерево темнее, зеленее и блестит
        wob = n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.pos, 1.1, 4), 0.5), 2.6)
        y = n.math("ADD", n.height(), wob)
        damp = n.step(2.6, 0.9, y)
        algae = n.math("MULTIPLY", n.step(1.6, 0.2, y), n.step(0.44, 0.66, n.noise(n.pos, 2.6, 6)))
        color = n.mix(n.math("MULTIPLY", damp, 0.65), color, rgb(48, 38, 30))
        color = n.mix(n.math("MULTIPLY", algae, 0.7), color, rgb(78, 98, 52))
        rough = n.math("SUBTRACT", rough, n.math("MULTIPLY", damp, 0.42))
        h = n.math("ADD", h, n.math("MULTIPLY", algae, 0.5))
    return color, rough, 0.0, h, 0.09


def painted_metal(n, paint, rust=0.5):
    big = n.noise(n.pos, 0.9, 6, 0.65)
    fine = n.noise(n.lp, 14, 3)
    chips = n.step(0.60, 0.66, n.math("ADD", big, n.math("MULTIPLY", n.math("SUBTRACT", fine, 0.5), 0.22)))
    chips = n.math("MULTIPLY", chips, rust)
    streak = n.noise(n.scale(n.pos, (3, 3, 0.25)), 1.6, 4)
    color = n.mix(n.math("MULTIPLY", streak, 0.45), paint, tuple(c * 0.55 for c in paint[:3]) + (1,))
    color = n.mix(chips, color, n.mix(fine, rgb(120, 62, 32), rgb(176, 104, 58)))
    rough = n.math("ADD", n.math("ADD", 0.34, n.math("MULTIPLY", streak, 0.2)), n.math("MULTIPLY", chips, 0.4))
    metal = n.math("SUBTRACT", 0.75, n.math("MULTIPLY", chips, 0.6))
    h = n.math("SUBTRACT", n.math("MULTIPLY", fine, 0.12), n.math("MULTIPLY", chips, 0.35))
    return color, rough, metal, h, 0.04


def bare_metal(n, color, dirt):
    big = n.noise(n.pos, 1.7, 5)
    brushed = n.noise(n.scale(n.lp, (1, 24, 24)), 2, 2)
    c = n.mix(n.step(0.42, 0.72, big), color, dirt)
    rough = n.math("ADD", 0.24, n.math("ADD", n.math("MULTIPLY", big, 0.25), n.math("MULTIPLY", brushed, 0.12)))
    return c, rough, 0.95, n.math("MULTIPLY", brushed, 0.15), 0.02


def rope(n):
    x = n.axis(n.lp, 0)
    a = n.axis(n.lp, 1)  # угол вокруг троса, 0..1
    strands = n.math("SINE", n.math("ADD", n.math("MULTIPLY", x, 22.0), n.math("MULTIPLY", a, math.tau * 3)))
    s = n.step(-1, 0.6, strands)
    f = n.noise(n.lp, 18, 3)
    c = n.mix(s, rgb(104, 76, 44), rgb(214, 182, 128))
    c = n.mix(n.math("MULTIPLY", f, 0.4), c, rgb(138, 108, 70))
    return c, 0.9, 0.0, n.math("ADD", s, n.math("MULTIPLY", f, 0.3)), 0.06


def stone(n, light, dark, moss=0.0, scale=1.0):
    big = n.noise(n.pos, 0.55 * scale, 7, 0.62)
    fine = n.noise(n.pos, 6 * scale, 5, 0.7)
    pits = n.step(0.18, 0.05, n.voronoi(n.pos, 3.2 * scale))
    t = n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.16))
    c = n.mix(n.step(0.3, 0.72, t), dark, light)
    c = n.mix(n.math("MULTIPLY", fine, 0.35), c, dark)
    c = n.mix(n.math("MULTIPLY", pits, 0.5), c, dark)
    if moss:
        up = n.step(0.1, 0.8, n.axis(n.normal, 2))
        g = n.math("MULTIPLY", n.math("MULTIPLY", up, n.step(0.45, 0.62, n.noise(n.pos, 1.3, 5))), moss)
        c = n.mix(g, c, rgb(86, 128, 62))
    h = n.math("SUBTRACT", n.math("ADD", big, n.math("MULTIPLY", fine, 0.5)), n.math("MULTIPLY", pits, 0.6))
    return c, n.math("ADD", 0.62, n.math("MULTIPLY", fine, 0.3)), 0.0, h, 0.12


def polyp(n, base, tip, dark, scale):
    """Живой коралл: зернистая поверхность из полипов, кончики светлее."""
    v = n.voronoi(n.pos, scale)
    big = n.noise(n.pos, 1.2, 4)
    end = n.axis(n.lp, 2)  # 0 у основания, 1 на кончике
    c = n.mix(n.step(0.35, 0.7, big), base, dark)
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 1.0, end), 0.85), c, tip)
    c = n.mix(n.math("MULTIPLY", n.step(0.45, 0.1, v), 0.5), c, tip)
    return c, 0.55, 0.0, n.step(0.6, 0.0, v), 0.07


def brain(n, base, groove):
    w = n.noise(n.pos, 1.3, 1, 0.3, 0.7)
    line = n.math("ABSOLUTE", n.math("SUBTRACT", n.math("FRACT", n.math("MULTIPLY", w, 8.0)), 0.5))
    ridge = n.step(0.08, 0.34, line)
    f = n.noise(n.pos, 16, 2)
    c = n.mix(ridge, groove, base)
    c = n.mix(n.math("MULTIPLY", f, 0.25), c, groove)
    return c, 0.5, 0.0, ridge, 0.14


def leaf(n, light, dark):
    along = n.axis(n.lp, 0)
    across = n.math("ABSOLUTE", n.axis(n.lp, 1))
    vein = n.step(0.12, 0.0, across)
    streak = n.noise(n.scale(n.lp, (0.6, 14, 1)), 2, 3)
    t = n.math("ADD", streak, n.math("MULTIPLY", n.tint, 0.3))
    c = n.mix(n.step(0.25, 0.8, t), dark, light)
    c = n.mix(n.math("MULTIPLY", vein, 0.45), c, rgb(206, 214, 120))
    c = n.mix(n.math("MULTIPLY", n.step(0.8, 1.0, along), 0.5), c, rgb(178, 150, 70))
    return c, 0.48, 0.0, n.math("SUBTRACT", streak, n.math("MULTIPLY", vein, 0.5)), 0.03


def bark(n):
    z = n.axis(n.lp, 2)
    rings = n.wave(n.scale(n.pos, (0.05, 0.05, 1)), 0.9, 1.6, "Z")
    f = n.noise(n.scale(n.pos, (5, 5, 1.2)), 2, 5)
    c = n.mix(n.step(0.2, 0.8, rings), rgb(92, 66, 46), rgb(176, 140, 100))
    c = n.mix(n.math("MULTIPLY", f, 0.5), c, rgb(112, 88, 66))
    del z
    return c, 0.88, 0.0, n.math("ADD", rings, n.math("MULTIPLY", f, 0.5)), 0.1


def flat(n, color, rough=0.5, metal=0.0, dirt=0.25):
    d = n.step(0.5, 0.75, n.noise(n.pos, 1.4, 5))
    c = n.mix(n.math("MULTIPLY", d, dirt), color, tuple(c * 0.45 for c in color[:3]) + (1,))
    return c, n.math("ADD", rough, n.math("MULTIPLY", d, 0.2)), metal, d, 0.01


def cloth(n, light, dark, weave=26.0):
    w = n.math("MULTIPLY", n.wave(n.pos, weave, 0.3, "X"), n.wave(n.pos, weave, 0.3, "Z"))
    folds = n.noise(n.pos, 1.6, 4, 0.5, 0.6)
    dirt = n.step(0.55, 0.8, n.noise(n.pos, 2.4, 5))
    c = n.mix(n.step(0.3, 0.7, folds), dark, light)
    c = n.mix(n.math("MULTIPLY", dirt, 0.3), c, dark)
    return c, 0.9, 0.0, n.math("ADD", n.math("MULTIPLY", w, 0.25), folds), 0.05


def plaid(n):
    """Клетчатая рубашка: светлые полосы по X и по высоте, в пересечениях ярче."""
    c, rough, metal, h, depth = cloth(n, rgb(204, 58, 48), rgb(160, 38, 36))
    for axis, k in ((0, 13.0), (2, 13.0)):
        line = n.step(0.45, 0.62, n.math("SINE", n.math("MULTIPLY", n.axis(n.pos, axis), k)))
        c = n.mix(n.math("MULTIPLY", line, 0.5), c, rgb(246, 214, 190))
    return c, rough, metal, h, depth


def skin(n):
    blush = n.step(0.42, 0.7, n.noise(n.pos, 2.2, 3))
    c = n.mix(n.math("MULTIPLY", blush, 0.45), rgb(240, 184, 144), rgb(226, 140, 108))
    return c, 0.52, 0.0, n.noise(n.pos, 22, 3), 0.008


def tentacle(n):
    big = n.noise(n.pos, 1.4, 5)
    spots = n.step(0.3, 0.14, n.voronoi(n.pos, 1.7))
    c = n.mix(n.step(0.3, 0.7, big), rgb(34, 92, 118), rgb(72, 58, 150))
    c = n.mix(n.math("MULTIPLY", spots, 0.75), c, rgb(96, 224, 206))
    return c, 0.22, 0.0, n.math("ADD", n.math("MULTIPLY", n.noise(n.pos, 9, 3), 0.4), spots), 0.05


def feather(n, light, dark, tip=None):
    along = n.axis(n.lp, 0)
    f = n.noise(n.scale(n.lp, (1.5, 12, 12)), 2, 4)
    c = n.mix(n.math("MULTIPLY", n.step(0.35, 0.75, f), 0.5), light, dark)
    if tip:
        c = n.mix(n.step(0.74, 0.84, along), c, tip)
    return c, 0.7, 0.0, f, 0.03


def wet_sand(n):
    grain = n.noise(n.pos, 24, 3, 0.7)
    big = n.noise(n.pos, 1.8, 5)
    c = n.mix(n.step(0.3, 0.7, big), rgb(206, 170, 112), rgb(236, 206, 150))
    c = n.mix(n.math("MULTIPLY", grain, 0.35), c, rgb(170, 134, 84))
    return c, 0.95, 0.0, n.math("ADD", grain, n.math("MULTIPLY", big, 0.6)), 0.05


def vinyl(r, g, b):
    """Гладкий пластик надувных игрушек и ведёрок."""
    return lambda n: flat(n, rgb(r, g, b), 0.24, 0.0, 0.08)


def fur(n):
    strands = n.noise(n.scale(n.pos, (9, 9, 3)), 2.4, 5, 0.65)
    c = n.mix(n.step(0.3, 0.7, strands), rgb(176, 108, 52), rgb(232, 170, 96))
    return c, 0.85, 0.0, strands, 0.05


def glass(n):
    """Тёмное стекло окон: отражает небо, внутрь не видно."""
    sky = n.step(-0.2, 1.0, n.axis(n.normal, 2))
    c = n.mix(n.math("MULTIPLY", n.noise(n.pos, 0.5, 2), 0.5), rgb(24, 44, 66), rgb(74, 118, 150))
    return n.mix(n.math("MULTIPLY", sky, 0.4), c, rgb(120, 170, 200)), 0.08, 0.2, 0.0, 0.0


MATERIALS = {
    "glass": glass,
    "v_navy": vinyl(34, 58, 112),
    "orange_metal": lambda n: painted_metal(n, rgb(236, 124, 40), 0.35),
    "grey_paint": lambda n: painted_metal(n, rgb(136, 144, 156), 0.25),
    "steel_blue": lambda n: painted_metal(n, rgb(158, 170, 186), 0.1),
    "old_paint": lambda n: painted_metal(n, rgb(168, 178, 176), 1.0),
    "asphalt": lambda n: stone(n, rgb(78, 82, 90), rgb(52, 54, 62)),
    "lamp": lambda n: flat(n, rgb(255, 206, 110), 0.3, 0, 0),
    "wet_sand": wet_sand,
    "fur": fur,
    "fur_light": lambda n: cloth(n, rgb(252, 232, 200), rgb(232, 200, 158), 9),
    "v_red": vinyl(230, 52, 48),
    "v_yellow": vinyl(255, 206, 44),
    "v_blue": vinyl(48, 132, 230),
    "v_teal": vinyl(48, 200, 190),
    "v_pink": vinyl(255, 104, 168),
    "v_rose": vinyl(255, 168, 204),
    "v_orange": vinyl(255, 132, 40),
    "v_white": vinyl(250, 250, 248),
    "v_dough": vinyl(226, 164, 92),
    "v_crab": lambda n: polyp(n, rgb(236, 84, 48), rgb(255, 176, 112), rgb(200, 48, 36), 9),
    "feather": lambda n: feather(n, rgb(250, 250, 248), rgb(212, 218, 226)),
    "wing": lambda n: feather(n, rgb(196, 204, 214), rgb(148, 158, 172), rgb(38, 40, 48)),
    "beak": lambda n: flat(n, rgb(248, 176, 44), 0.35, 0, 0.1),
    "plaid": plaid,
    "skin": skin,
    "tentacle": tentacle,
    "sucker": lambda n: flat(n, rgb(244, 170, 190), 0.3),
    "vest": lambda n: cloth(n, rgb(132, 142, 98), rgb(90, 100, 66)),
    "khaki": lambda n: cloth(n, rgb(198, 178, 128), rgb(150, 130, 88)),
    "trousers": lambda n: cloth(n, rgb(126, 108, 80), rgb(84, 70, 52)),
    "cloth_red": lambda n: cloth(n, rgb(224, 58, 50), rgb(178, 36, 36), 14),
    "cloth_white": lambda n: cloth(n, rgb(248, 242, 230), rgb(214, 204, 186), 14),
    "leather": lambda n: stone(n, rgb(142, 90, 52), rgb(86, 52, 30), 0.0, 2.5),
    "rubber": lambda n: flat(n, rgb(66, 100, 68), 0.32),
    "hair": lambda n: wood(n, rgb(120, 74, 42), rgb(62, 36, 22), 0.0),
    "eye": lambda n: flat(n, rgb(250, 250, 250), 0.12, 0, 0),
    "iris": lambda n: flat(n, rgb(128, 78, 38), 0.1, 0, 0),
    "black": lambda n: flat(n, rgb(18, 18, 24), 0.12, 0, 0),
    "wood_red": lambda n: wood(n, rgb(214, 54, 46), rgb(160, 32, 32), 0.2),
    "oak": lambda n: wood(n, rgb(214, 166, 108), rgb(150, 102, 60), 0.12),
    "blue": lambda n: painted_metal(n, rgb(52, 140, 222), 0.25),
    "yellow": lambda n: painted_metal(n, rgb(246, 200, 48), 0.25),
    "green": lambda n: painted_metal(n, rgb(68, 176, 92), 0.25),
    "purple": lambda n: painted_metal(n, rgb(146, 84, 208), 0.25),
    "bass": lambda n: polyp(n, rgb(98, 142, 72), rgb(206, 216, 160), rgb(48, 84, 46), 9),
    "wood": lambda n: wood(n, rgb(196, 146, 96), rgb(116, 76, 46)),
    "wood_dark": lambda n: wood(n, rgb(142, 100, 66), rgb(76, 50, 32)),
    "wood_wet": lambda n: wood(n, rgb(150, 110, 74), rgb(82, 56, 38), 0.3, True),
    "wood_white": lambda n: wood(n, rgb(240, 234, 220), rgb(196, 184, 164), 0.35),
    "navy": lambda n: painted_metal(n, rgb(44, 66, 104), 0.35),
    "iron": lambda n: painted_metal(n, rgb(48, 52, 62), 0.5),
    "red": lambda n: painted_metal(n, rgb(214, 48, 40), 0.45),
    "white": lambda n: painted_metal(n, rgb(236, 236, 230), 0.45),
    "steel": lambda n: bare_metal(n, rgb(186, 190, 198), rgb(104, 104, 108)),
    "brass": lambda n: bare_metal(n, rgb(232, 184, 92), rgb(132, 92, 44)),
    "rope": rope,
    "stone": lambda n: stone(n, rgb(206, 202, 194), rgb(142, 140, 138)),
    "rock": lambda n: stone(n, rgb(150, 146, 144), rgb(74, 74, 84), 0.7),
    "barnacle": lambda n: stone(n, rgb(226, 220, 204), rgb(142, 132, 120), 0.0, 3.0),
    "coral_pink": lambda n: polyp(n, rgb(244, 96, 118), rgb(255, 208, 200), rgb(196, 48, 92), 7),
    "coral_violet": lambda n: polyp(n, rgb(150, 92, 214), rgb(226, 188, 255), rgb(92, 48, 160), 8),
    "coral_brain": lambda n: brain(n, rgb(238, 176, 78), rgb(150, 82, 44)),
    "kelp": lambda n: leaf(n, rgb(120, 176, 62), rgb(44, 96, 44)),
    "palm": lambda n: leaf(n, rgb(118, 178, 60), rgb(38, 98, 44)),
    "bark": bark,
    "coconut": lambda n: flat(n, rgb(110, 74, 44), 0.7),
}


# --- Модель ---------------------------------------------------------------------------


class Model:
    def __init__(self, category, name, tex=1024, seed=1, bevel=0.05):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.category, self.name, self.tex, self.bevel = category, name, tex, bevel
        self.rng = random.Random(seed)
        self.bm = bmesh.new()
        self.lp = self.bm.verts.layers.float_vector.new("lp")
        self.tint = self.bm.verts.layers.float.new("tint")
        self.mats = []
        self.two_sided = set()

    # Каждая деталь: вершины в Roblox-координатах, грани, координаты материала.
    def add(self, verts, faces, mat, local, tint=None, smooth=True):
        if mat not in self.mats:
            self.mats.append(mat)
        index = self.mats.index(mat)
        tint = self.rng.uniform(-1, 1) if tint is None else tint
        made = []
        for v, l in zip(verts, local):
            bv = self.bm.verts.new(TO_BLENDER @ Vector(v))
            bv[self.lp] = Vector(l)
            bv[self.tint] = tint
            made.append(bv)
        for f in faces:
            face = self.bm.faces.new([made[i] for i in f])
            face.material_index = index
            face.smooth = smooth
        return made

    def shift(self):
        return Vector([self.rng.uniform(-50, 50) for _ in range(3)])

    def box(self, center, size, mat, rot=None, chamfer=0.0, warp=0.0, tint=None):
        """Брусок; волокна вдоль самой длинной стороны. chamfer — снятая фаска, warp — кривизна."""
        size = Vector(size)
        rot = (rot or Matrix.Identity(3)).to_3x3()
        long = max(range(3), key=lambda i: size[i])
        others = [i for i in range(3) if i != long]
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1)
        for v in tmp.verts:
            v.co = Vector([v.co[i] * size[i] for i in range(3)])
        if warp:
            edges = [e for e in tmp.edges if abs((e.verts[0].co - e.verts[1].co)[long]) > size[long] * 0.9]
            bmesh.ops.subdivide_edges(tmp, edges=edges, cuts=2, use_grid_fill=False)
        if chamfer:
            sharp = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle() > 1]
            bmesh.ops.bevel(tmp, geom=sharp, offset=chamfer, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        off, phase = self.shift(), self.rng.uniform(0, 6)
        verts, local = [], []
        for v in tmp.verts:
            c = v.co.copy()
            local.append(Vector((c[long], c[others[0]], c[others[1]])) + off)
            if warp:
                c[others[0]] += math.sin(c[long] / size[long] * 4 + phase) * warp
                c[others[1]] += math.cos(c[long] / size[long] * 3 + phase) * warp
            verts.append(Vector(center) + rot @ c)
        tmp.verts.index_update()
        faces = [[v.index for v in f.verts] for f in tmp.faces]
        tmp.free()
        self.add(verts, faces, mat, local, tint)

    def tube(self, path, radii, mat, seg=8, caps=True, closed=False, tint=None, tip=(0.0, 1.0), jitter=0.0, axis=None):
        """Трубка по точкам: трос, ветка коралла, труба. radii — число или список.
        axis — общая ось колец, если путь заворачивает внутрь (край губки)."""
        pts = [Vector(p) for p in path]
        n = len(pts)
        radii = [radii] * n if isinstance(radii, (int, float)) else list(radii)
        verts, local, faces = [], [], []
        ref, length = None, 0.0
        for i, p in enumerate(pts):
            a = pts[i - 1] if (i or closed) else p
            b = pts[(i + 1) % n] if (i < n - 1 or closed) else p
            d = Vector(axis).normalized() if axis else (b - a).normalized()
            if ref is None:
                ref = d.cross(Vector((0, 1, 0)))
                if ref.length < 0.05:
                    ref = Vector((1, 0, 0))
            ref = (ref - d * ref.dot(d)).normalized()
            side = d.cross(ref)
            if i:
                length += (p - pts[i - 1]).length
            for k in range(seg):
                ang = k / seg * math.tau
                r = radii[i] * (1 + (self.rng.uniform(-jitter, jitter) if jitter else 0))
                verts.append(p + (ref * math.cos(ang) + side * math.sin(ang)) * r)
                # угол складываем туда-обратно, чтобы не было шва
                local.append((length, 1 - abs(2 * k / seg - 1), tip[0] + (tip[1] - tip[0]) * i / max(1, n - 1)))
        rings = n if closed else n - 1
        for i in range(rings):
            j = (i + 1) % n
            for k in range(seg):
                q = (k + 1) % seg
                faces.append((i * seg + k, i * seg + q, j * seg + q, j * seg + k))
        if caps and not closed:
            faces.append(tuple(reversed(range(seg))))
            faces.append(tuple((n - 1) * seg + k for k in range(seg)))
        self.add(verts, faces, mat, local, tint)

    def lathe(self, center, profile, mat, seg=16, tint=None):
        """Тело вращения вокруг вертикали: profile — [(радиус, высота)] снизу вверх."""
        c = Vector(center)
        verts, local, faces = [], [], []
        for r, y in profile:
            for k in range(seg):
                a = k / seg * math.tau
                verts.append(c + Vector((math.cos(a) * r, y, math.sin(a) * r)))
                local.append((y, k / seg * r * 6, a))
        for i in range(len(profile) - 1):
            for k in range(seg):
                q = (k + 1) % seg
                faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + q, i * seg + q))
        faces.append(tuple(range(seg)))
        faces.append(tuple(reversed([(len(profile) - 1) * seg + k for k in range(seg)])))
        self.add(verts, faces, mat, local, tint)

    def blob(self, center, scale, mat, sub=3, rough=0.0, freq=1.0, flat_below=None, tint=None):
        """Камень или шар: икосфера с шумом."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1)
        c, s, off = Vector(center), Vector(scale), self.shift()
        verts = []
        for v in tmp.verts:
            d = 1 + (noise.fractal(v.co * freq + off, 1.0, 2.0, 4) * rough if rough else 0)
            p = c + Vector([v.co[i] * s[i] * d for i in range(3)])
            if flat_below is not None:
                p.y = max(p.y, flat_below)
            verts.append(p)
        tmp.verts.index_update()
        faces = [[v.index for v in f.verts] for f in tmp.faces]
        local = [v.co * 2 + off for v in tmp.verts]
        tmp.free()
        self.add(verts, faces, mat, local, tint)

    def bolt(self, at, normal, r=0.14, mat="steel", seg=6):
        """Головка болта: невысокий усечённый конус."""
        at, nrm = Vector(at), Vector(normal).normalized()
        self.tube([at - nrm * 0.02, at + nrm * r * 0.5, at + nrm * r * 0.8], [r, r * 0.95, r * 0.55], mat, seg)

    def nail(self, at, normal, r=0.09, mat="iron"):
        at, nrm = Vector(at), Vector(normal).normalized()
        self.tube([at - nrm * 0.02, at + nrm * r * 0.6], [r, r * 0.7], mat, 5)

    def strip(self, points, widths, normal, mat, tint=None, cup=0.0, flat=False):
        """Двусторонняя лента: лист пальмы или водоросль. cup — жёлоб вдоль середины,
        flat — плоская лента без средней линии, вдвое меньше треугольников."""
        across = (-1, 1) if flat else (-1, 0, 1)
        cols = len(across)
        pts = [Vector(p) for p in points]
        verts, local, faces = [], [], []
        up = Vector(normal)
        for i, (p, w) in enumerate(zip(pts, widths)):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = d.cross(up).normalized()
            n2 = side.cross(d).normalized()
            t = i / (len(pts) - 1)
            for s in across:
                verts.append(p + side * s * w / 2 + n2 * (cup * w if s else 0))
                local.append((t, s, 0))
        for i in range(len(pts) - 1):
            for k in range(cols - 1):
                a = i * cols + k
                faces.append((a, a + 1, a + cols + 1, a + cols))
        self.add(verts, faces, mat, local, tint)
        self.two_sided.add(mat)

    def sheet(self, grid, mat, tint=0.0):
        """Двусторонняя ткань: grid — ряды точек, соседние точки соединяются."""
        rows, cols = len(grid), len(grid[0])
        verts = [Vector(p) for row in grid for p in row]
        faces = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c)
                 for r in range(rows - 1) for c in range(cols - 1)]
        self.add(verts, faces, mat, [tuple(v) for v in verts], tint)
        self.two_sided.add(mat)

    def fuse(self, mat, blobs=(), tubes=(), voxel=0.06, soften=5, tris=1500, cuts=(), drop=None, shell=0.0):
        """Сплавляет овалы и трубки в одну мягкую форму (тело, рука, одежда).

        blobs — [(центр, полуоси)], tubes — [[(точка, радиус), …]]. cuts — плоскости (точка, нормаль)
        для ровных разрезов, drop(центр грани) -> True удаляет грань, shell — толщина оставшейся ткани.
        """
        bm = bmesh.new()

        def ball(c, s):
            made = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1)["verts"]
            for v in made:
                v.co = Vector(c) + Vector([v.co[i] * s[i] for i in range(3)])

        for c, s in blobs:
            ball(c, s)
        for path in tubes:
            for (a, ra), (b, rb) in zip(path, path[1:]):
                a, b = Vector(a), Vector(b)
                steps = max(1, int((b - a).length / (min(ra, rb) * 0.35)))
                for k in range(steps + 1):
                    t = k / steps
                    r = ra + (rb - ra) * t
                    ball(a.lerp(b, t), (r, r, r))
        me = bpy.data.meshes.new("fuse")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("fuse", me)
        bpy.context.scene.collection.objects.link(o)
        mod = o.modifiers.new("v", "REMESH")
        mod.mode, mod.voxel_size = "VOXEL", voxel
        mod = o.modifiers.new("s", "SMOOTH")
        mod.factor, mod.iterations = 0.5, soften
        me = self._apply(o, me)
        mod = o.modifiers.new("d", "DECIMATE")
        mod.ratio = min(1, tris / max(1, len(me.polygons) * 2))
        me = self._apply(o, me)
        if cuts or drop:
            bm = bmesh.new()
            bm.from_mesh(me)
            for co, no in cuts:
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
            if drop:
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if drop(f.calc_center_median())], context="FACES")
            bm.to_mesh(me)
            bm.free()
            if shell:
                mod = o.modifiers.new("t", "SOLIDIFY")
                mod.thickness, mod.offset = shell, -1
                me = self._apply(o, me)
        verts = [v.co.copy() for v in me.vertices]
        self.add(verts, [tuple(p.vertices) for p in me.polygons], mat, verts, 0.0)
        bpy.data.objects.remove(o)

    def _apply(self, o, me):
        bpy.context.view_layer.update()
        new = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        o.modifiers.clear()
        o.data = new
        return new

    def surface(self, origin, direction):
        """Точка и нормаль на уже собранной модели по лучу — чтобы посадить глаз или карман на форму."""
        self.bm.faces.ensure_lookup_table()
        tree = BVHTree.FromBMesh(self.bm)
        at, normal, _, _ = tree.ray_cast(TO_BLENDER @ Vector(origin), (TO_BLENDER @ Vector(direction)).normalized())
        back = TO_BLENDER.transposed()
        return back @ at, back @ normal

    # --- Запекание ------------------------------------------------------------------
    def finish(self, view=(1.0, 0.55, -1.3), angle=40):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, me)
        scene = bpy.context.scene
        scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        me.set_sharp_from_angle(angle=math.radians(angle))
        shaders = {}
        for mat in self.mats:
            shaders[mat] = self._material(mat)
            me.materials.append(shaders[mat]["mat"])

        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        me.uv_layers.new(name="UVMap") if not me.uv_layers else None
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, margin_method="FRACTION")
        bpy.ops.object.mode_set(mode="OBJECT")
        if getattr(self, "spread", 0):
            self._spread(me)

        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        maps = {}
        for kind, samples in (("color", 4), ("rough", 1), ("metal", 1), ("normal", 16), ("ao", 48)):
            maps[kind] = self._bake(kind, samples, shaders)
        # Тень в щелях слегка вмешана в цвет: у SurfaceAppearance нет отдельной карты AO.
        ao = maps["ao"][..., :1]
        maps["color"][..., :3] *= 0.38 + 0.62 * np.clip(ao * 1.08, 0, 1)
        self._final(obj, maps)
        if self.two_sided:
            self._double(obj)
        self._export(obj, view)

    def _material(self, name):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        n = Nodes(t)
        color, rough, metal, height, depth = MATERIALS[name](n)
        out = t.nodes.new("ShaderNodeOutputMaterial")
        bsdf = t.nodes.new("ShaderNodeBsdfPrincipled")
        emit = t.nodes.new("ShaderNodeEmission")
        bev = t.nodes.new("ShaderNodeBevel")
        bev.samples = 6
        bev.inputs["Radius"].default_value = self.bevel
        bump = t.nodes.new("ShaderNodeBump")
        bump.inputs["Distance"].default_value = depth
        bump.inputs["Strength"].default_value = 0.8
        n.put(bump.inputs["Height"], height)
        t.links.new(bev.outputs[0], bump.inputs["Normal"])
        t.links.new(bump.outputs[0], bsdf.inputs["Normal"])
        img = t.nodes.new("ShaderNodeTexImage")
        t.nodes.active = img
        return dict(mat=m, tree=t, n=n, color=color, rough=rough, metal=metal, out=out, bsdf=bsdf, emit=emit, img=img)

    def _bake(self, kind, samples, shaders):
        img = bpy.data.images.new("bake_" + kind, self.tex, self.tex, float_buffer=True, alpha=False)
        img.colorspace_settings.name = "Non-Color"
        for s in shaders.values():
            s["img"].image = img
            if kind in ("color", "rough", "metal"):
                v = s[kind]
                target = s["emit"].inputs["Color"]
                for link in list(target.links):
                    s["tree"].links.remove(link)
                if isinstance(v, (int, float)):
                    v = (v, v, v, 1)
                s["n"].put(target, v)
                s["tree"].links.new(s["emit"].outputs[0], s["out"].inputs[0])
            else:
                s["tree"].links.new(s["bsdf"].outputs[0], s["out"].inputs[0])
        scene = bpy.context.scene
        scene.cycles.samples = samples
        bake = {"normal": "NORMAL", "ao": "AO"}.get(kind, "EMIT")
        if scene.world is None:
            scene.world = bpy.data.worlds.new("World")
        scene.world.light_settings.distance = 2.5
        # Граням мельче пикселя не достаётся ни одной точки: они остались бы чёрными. Пустые
        # точки помечены минусом и берут цвет соседей.
        img.pixels.foreach_set(np.full(self.tex * self.tex * 4, -1, dtype=np.float32))
        bpy.ops.object.bake(type=bake, margin=8, use_clear=False)
        a = np.empty(self.tex * self.tex * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        bpy.data.images.remove(img)
        a = a.reshape(self.tex, self.tex, 4)
        return self._fill(a, (0.5, 0.5, 1, 1) if kind == "normal" else None)

    def _spread(self, me):
        """Делит текстуру честнее: крупные глыбы ужимает, мелочь растягивает хотя бы до 4 точек.
        Иначе тонкие веточки мельче пикселя, а полкартинки занимает камень."""
        from bpy_extras.mesh_utils import mesh_linked_uv_islands

        uv = me.uv_layers.active.data
        co = np.empty(len(me.loops) * 2, dtype=np.float32)
        uv.foreach_get("uv", co)
        co = co.reshape(-1, 2)
        loops = [np.concatenate([np.arange(me.polygons[f].loop_start, me.polygons[f].loop_start + me.polygons[f].loop_total) for f in island])
                 for island in mesh_linked_uv_islands(me)]
        for turn in range(2):
            for ids in loops:
                q = co[ids]
                lo, hi = q.min(0), q.max(0)
                size = np.maximum(hi - lo, 1e-7)
                k = np.ones(2)
                if turn == 0:
                    k *= (0.03 / math.sqrt(size[0] * size[1])) ** self.spread
                k = np.maximum(k, 4.0 / self.tex / size)
                co[ids] = (q - (lo + hi) / 2) * np.minimum(k, 4000) + (lo + hi) / 2
            uv.foreach_set("uv", co.ravel())
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.select_all(action="SELECT")
            bpy.ops.uv.pack_islands(margin=0.002, margin_method="FRACTION", rotate=False)
            bpy.ops.object.mode_set(mode="OBJECT")
            uv = me.uv_layers.active.data
            uv.foreach_get("uv", flat := np.empty(len(me.loops) * 2, dtype=np.float32))
            co = flat.reshape(-1, 2)

    def _fill(self, a, flat_=None):
        """Закрашивает пустые точки (−1) цветом ближайших занятых."""
        empty = a[..., 0] < -0.5
        if flat_ is not None:
            a[empty] = flat_
            return a
        for _ in range(64):
            if not empty.any() or empty.all():
                break
            total, count = np.zeros_like(a), np.zeros(empty.shape, dtype=np.float32)
            for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
                near, blank = np.roll(a, step, axis), np.roll(empty, step, axis)
                total += near * ~blank[..., None]
                count += ~blank
            now = empty & (count > 0)
            a[now] = total[now] / count[now][:, None]
            empty = empty & ~now
        a[empty] = 0
        return a

    def _final(self, obj, maps):
        srgb = np.clip(maps["color"], 0, 1)
        srgb = np.where(srgb <= 0.0031308, srgb * 12.92, 1.055 * srgb ** (1 / 2.4) - 0.055)
        maps["color"] = srgb
        m = bpy.data.materials.new(self.name)
        m.use_nodes = True
        t = m.node_tree
        bsdf = t.nodes["Principled BSDF"]
        tmp = tempfile.mkdtemp()

        def image(kind, data):
            img = bpy.data.images.new(f"{self.name}_{kind}", self.tex, self.tex, alpha=False)
            img.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            data = data.copy()
            data[..., 3] = 1
            img.pixels.foreach_set(np.clip(data, 0, 1).astype(np.float32).ravel())
            img.filepath_raw = os.path.join(tmp, img.name + ".png")
            img.file_format = "PNG"
            img.save()
            node = t.nodes.new("ShaderNodeTexImage")
            node.image = img
            return node

        t.links.new(image("color", maps["color"]).outputs[0], bsdf.inputs["Base Color"])
        # glTF: шероховатость в зелёном канале, металл в синем — одной картинкой.
        mr = np.zeros_like(maps["rough"])
        mr[..., 1] = maps["rough"][..., 0]
        mr[..., 2] = maps["metal"][..., 0]
        sep = t.nodes.new("ShaderNodeSeparateColor")
        t.links.new(image("metalrough", mr).outputs[0], sep.inputs[0])
        t.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
        t.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
        nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(image("normal", maps["normal"]).outputs[0], nm.inputs["Color"])
        t.links.new(nm.outputs[0], bsdf.inputs["Normal"])
        self.two_faces = [p.index for p in obj.data.polygons if self.mats[p.material_index] in self.two_sided]
        obj.data.materials.clear()
        obj.data.materials.append(m)
        obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))

    def _double(self, obj):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.faces.ensure_lookup_table()
        geom = [bm.faces[i] for i in self.two_faces]
        new = bmesh.ops.duplicate(bm, geom=geom)["geom"]
        back = [g for g in new if isinstance(g, bmesh.types.BMFace)]
        # Изнанка чуть отстоит от лица: совпадающие грани мерцают и чернеют.
        bm.normal_update()
        for v in [g for g in new if isinstance(g, bmesh.types.BMVert)]:
            v.co -= v.normal * 0.02
        bmesh.ops.reverse_faces(bm, faces=back)
        bm.to_mesh(obj.data)
        bm.free()

    def _export(self, obj, view):
        for name in ("lp", "tint"):
            obj.data.attributes.remove(obj.data.attributes[name])
        os.makedirs(os.path.join(HERE, "models"), exist_ok=True)
        path = os.path.join(HERE, "models", f"{self.name}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True, export_image_format="JPEG",
            export_image_quality=92, export_yup=True, export_apply=True, export_animations=False,
        )
        # extras — сетки без текстуры в той же модели (свечение у dive.py): они тоже входят в габарит.
        whole = [obj, *getattr(self, "extras", [])]
        for o in whole:
            o.data.calc_loop_triangles()
        tris = sum(len(o.data.loop_triangles) for o in whole)
        co = np.array([v.co for o in whole for v in o.data.vertices])
        lo, hi = co.min(0), co.max(0)
        lo, hi = np.array((lo[0], lo[2], -hi[1])), np.array((hi[0], hi[2], -lo[1]))  # обратно в Roblox
        info = {
            "category": self.category,
            "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2],
            "triangles": tris,
        }
        listing.register(self.name, info)
        print("ГОТОВО", self.name, info, os.path.getsize(path) // 1024, "КБ", flush=True)
        if os.environ.get("SKIP_RENDER") != "1":
            render(self.name, lo, hi, view)


def studio(samples):
    scene = bpy.context.scene
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    t = world.node_tree
    bg = next(n for n in t.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = rgb(168, 206, 236)
    bg.inputs[1].default_value = 0.75
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy, sun.angle, sun.color = 3.6, 0.03, (1, 0.93, 0.82)
    so = bpy.data.objects.new("Sun", sun)
    so.rotation_euler = (math.radians(48), math.radians(8), math.radians(150))
    scene.collection.objects.link(so)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 90


def camera(eye, target, lens=50):
    cam = bpy.data.cameras.new("Cam")
    cam.lens = lens
    cam.clip_end = 2000
    o = bpy.data.objects.new("Cam", cam)
    e, g = TO_BLENDER @ Vector(eye), TO_BLENDER @ Vector(target)
    o.location = e
    o.rotation_euler = (g - e).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)
    bpy.context.scene.camera = o


def render(name, lo, hi, view):
    scene = bpy.context.scene
    studio(int(os.environ.get("SAMPLES", "48")))
    size = float(np.linalg.norm(hi - lo))
    bpy.ops.mesh.primitive_plane_add(size=size * 30, location=(0, 0, float(lo[1])))
    floor = bpy.data.materials.new("floor")
    floor.use_nodes = True
    floor.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = rgb(196, 204, 210)
    bpy.context.object.data.materials.append(floor)
    mid = Vector(((lo + hi) / 2).tolist())
    camera(mid + Vector(view).normalized() * size * 1.65, mid, 55)
    scene.render.resolution_x = scene.render.resolution_y = 720
    os.makedirs(os.path.join(HERE, "renders"), exist_ok=True)
    scene.render.filepath = os.path.join(HERE, "renders", name + ".jpg")
    bpy.ops.render.render(write_still=True)
