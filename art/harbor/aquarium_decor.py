"""Украшения дна аквариума: клад, обломок корабля, водолазный колокол, амфора, руины замка, моллюск
с жемчужиной, актиния, морской веер, ракушки, галька, коряга. Плюс дно с барханами и живая вода.

Запуск: python art/harbor/aquarium_decor.py [имя …]; -- textures рисует картинки воды и стекла
(textures/*.png). Низ каждой модели y = 0: в игре её ставят на песок (Game/Aquariums.luau).
Форма барханов dune() повторена в src/shared/FishHabits.luau: меняешь здесь — меняй и там.
"""

import math
import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harborkit
from harborkit import HERE, MATERIALS, TO_BLENDER, Matrix, Model, Vector, bmesh, bpy, flat, noise, np, polyp, rgb, stone, wood

WIDE, DEEP = 52, 38  # Config.Harbor.Aquarium.Size
TAU = math.tau


# --- Материалы ----------------------------------------------------------------------------


def reef(n, light, dark, coat=0.8):
    """Живой камень: пятна розовой и бирюзовой корки, сверху мох."""
    c, rough, metal, h, depth = stone(n, light, dark, 0.0, 0.9)
    pink = n.step(0.54, 0.62, n.noise(n.scale(n.pos, (1, 1, 1.4)), 0.8, 5))
    teal = n.step(0.56, 0.64, n.noise(n.pos, 1.15, 5, 0.6, 0.4))
    c = n.mix(n.math("MULTIPLY", pink, 0.75 * coat), c, rgb(206, 104, 150))
    c = n.mix(n.math("MULTIPLY", teal, 0.7 * coat), c, rgb(46, 158, 150))
    up = n.step(0.35, 0.85, n.axis(n.normal, 2))
    moss = n.math("MULTIPLY", up, n.step(0.40, 0.56, n.noise(n.pos, 1.7, 6)))
    c = n.mix(n.math("MULTIPLY", moss, 0.9), c, n.mix(n.noise(n.pos, 7, 3), rgb(66, 128, 52), rgb(162, 204, 74)))
    return c, rough, metal, n.math("ADD", h, n.math("MULTIPLY", moss, 0.4)), depth


def coral(n, low, mid, tip, bottom, top, grain):
    """Коралл: тёмный у корня, светлые кончики, по всей поверхности бугорки-полипы."""
    y = n.math("ADD", n.height(), n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.pos, 1.6, 4), 0.5), 1.1))
    v = n.voronoi(n.pos, grain)
    dot = n.step(0.42, 0.1, v)
    c = n.mix(n.step(bottom, (bottom + top) / 2, y), low, mid)
    c = n.mix(n.step((bottom + top) / 2, top, y), c, tip)
    c = n.mix(n.math("MULTIPLY", dot, 0.45), c, tip)
    return c, 0.5, 0.0, n.step(0.55, 0.0, v), 0.05


def shiny(n, light, dark, rough=0.2, metal=1.0):
    big = n.noise(n.pos, 3.2, 4)
    c = n.mix(n.step(0.35, 0.7, n.math("ADD", big, n.math("MULTIPLY", n.tint, 0.14))), dark, light)
    return c, n.math("ADD", rough, n.math("MULTIPLY", big, 0.2)), metal, n.math("MULTIPLY", big, 0.2), 0.02


def sunken(n, light, dark):
    """Доски с затонувшего корабля: зелёный налёт сверху, у песка темнее."""
    c, rough, metal, h, depth = wood(n, light, dark, 0.18)
    c = n.mix(n.math("MULTIPLY", n.step(-0.2, 1.0, n.tint), 0.4), c, dark)
    up = n.step(-0.1, 0.8, n.axis(n.normal, 2))
    slime = n.math("MULTIPLY", n.math("ADD", 0.25, n.math("MULTIPLY", up, 0.75)), n.step(0.46, 0.62, n.noise(n.pos, 1.0, 6)))
    c = n.mix(n.math("MULTIPLY", slime, 0.85), c, n.mix(n.noise(n.pos, 6, 3), rgb(52, 112, 84), rgb(128, 178, 86)))
    return c, rough, metal, n.math("ADD", h, n.math("MULTIPLY", slime, 0.35)), depth


def castle(n):
    """Кирпичи замка: у каждого свой оттенок от песочного до розового, в щелях зелень."""
    c, rough, metal, h, depth = stone(n, rgb(246, 220, 172), rgb(196, 156, 112), 0.0, 1.3)
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 1.0, n.tint), 0.55), c, rgb(232, 158, 128))
    c = n.mix(n.math("MULTIPLY", n.step(-0.3, -1.0, n.tint), 0.55), c, rgb(170, 176, 178))
    up = n.step(0.2, 0.9, n.axis(n.normal, 2))
    moss = n.math("MULTIPLY", n.math("ADD", 0.2, up), n.step(0.5, 0.64, n.noise(n.pos, 1.2, 6)))
    c = n.mix(n.math("MULTIPLY", moss, 0.9), c, rgb(88, 156, 88))
    return c, rough, metal, h, depth


def clay(n):
    """Терракота с росписью: lp.x у тела вращения — высота, lp.z — угол."""
    y, a = n.axis(n.lp, 0), n.axis(n.lp, 2)
    dirt = n.step(0.48, 0.7, n.noise(n.pos, 1.9, 6))
    c = n.mix(n.step(0.3, 0.7, n.noise(n.pos, 1.1, 5)), rgb(196, 94, 50), rgb(238, 146, 84))

    def band(lo, hi):
        return n.math("MULTIPLY", n.step(lo - 0.02, lo + 0.02, y), n.step(hi + 0.02, hi - 0.02, y))

    dark, cream = rgb(54, 34, 44), rgb(250, 226, 178)
    for lo, hi, paint in ((1.02, 1.12, dark), (1.2, 1.94, cream), (2.02, 2.12, dark), (0.5, 0.62, cream), (2.62, 2.7, cream)):
        c = n.mix(band(lo, hi), c, paint)
    # Волна по светлому поясу.
    wave = n.math("ADD", 1.55, n.math("MULTIPLY", n.math("SINE", n.math("MULTIPLY", a, 9.0)), 0.2))
    line = n.step(0.12, 0.07, n.math("ABSOLUTE", n.math("SUBTRACT", y, wave)))
    c = n.mix(line, c, rgb(36, 104, 158))
    c = n.mix(n.math("MULTIPLY", dirt, 0.35), c, rgb(122, 142, 112))
    return c, n.math("ADD", 0.5, n.math("MULTIPLY", dirt, 0.4)), 0.0, dirt, 0.03


def shell(n, inside, rim, line):
    """Ракушка: lp.x — от замка к краю (0..1), lp.y — номер ребра."""
    r = n.axis(n.lp, 0)
    rings = n.wave(n.scale(n.lp, (1, 0, 0)), 2.6, 0.6, "X")
    c = n.mix(n.step(0.1, 0.95, r), inside, rim)
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.9, rings), 0.55), c, line)
    f = n.noise(n.pos, 5, 4)
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.75, f), 0.3), c, rgb(255, 246, 232))
    return c, 0.32, 0.0, n.math("ADD", rings, n.math("MULTIPLY", f, 0.4)), 0.03


def spotted(n, base, deep, spot, scale):
    s = n.step(0.34, 0.2, n.voronoi(n.pos, scale))
    c = n.mix(n.step(0.35, 0.7, n.noise(n.pos, 1.8, 4)), deep, base)
    return n.mix(n.math("MULTIPLY", s, 0.9), c, spot), 0.3, 0.0, s, 0.04


def dune_sand(n):
    """Песок: рябь в пикселях нормалей, во впадинах темнее, местами ракушечная крошка."""
    warp = n.math("MULTIPLY", n.noise(n.pos, 0.16, 3), 9.0)
    lines = n.math("SINE", n.math("ADD", n.math("MULTIPLY", n.axis(n.pos, 1), 3.4), warp))
    ripple = n.step(-1, 1, lines)
    grain = n.noise(n.pos, 9, 4, 0.75)
    big = n.noise(n.pos, 0.13, 5)
    c = n.mix(n.step(0.3, 0.7, big), rgb(226, 184, 122), rgb(250, 224, 168))
    c = n.mix(n.math("MULTIPLY", n.step(0.55, 0.0, ripple), 0.32), c, rgb(196, 148, 92))
    c = n.mix(n.math("MULTIPLY", n.step(0.5, 0.8, grain), 0.3), c, rgb(255, 242, 206))
    crumbs = n.step(0.13, 0.07, n.voronoi(n.pos, 1.5))
    c = n.mix(crumbs, c, n.mix(n.step(0.45, 0.55, n.noise(n.pos, 2.3, 2)), rgb(255, 250, 240), rgb(232, 130, 120)))
    return c, 0.92, 0.0, n.math("ADD", n.math("ADD", ripple, n.math("MULTIPLY", grain, 0.25)), crumbs), 0.07


def tint_leaf(n, light, dark, tip):
    along = n.axis(n.lp, 0)
    across = n.math("ABSOLUTE", n.axis(n.lp, 1))
    streak = n.noise(n.scale(n.lp, (0.6, 14, 1)), 2, 3)
    c = n.mix(n.step(0.2, 0.8, n.math("ADD", streak, n.math("MULTIPLY", n.tint, 0.35))), dark, light)
    c = n.mix(n.math("MULTIPLY", n.step(0.35, 1.0, along), 0.75), c, tip)
    c = n.mix(n.math("MULTIPLY", n.step(0.2, 0.0, across), 0.4), c, rgb(240, 250, 160))
    return c, 0.42, 0.0, streak, 0.03


MATERIALS.update({
    "reef": lambda n: reef(n, rgb(150, 142, 160), rgb(70, 66, 92)),
    "reef_warm": lambda n: reef(n, rgb(206, 170, 142), rgb(118, 82, 84), 0.6),
    "coral_red": lambda n: coral(n, rgb(178, 26, 72), rgb(255, 84, 104), rgb(255, 226, 206), 0.2, 4.2, 5.5),
    "coral_orange": lambda n: coral(n, rgb(206, 62, 24), rgb(255, 138, 40), rgb(255, 236, 150), 0.2, 3.0, 6),
    "coral_purple": lambda n: coral(n, rgb(74, 30, 160), rgb(160, 82, 240), rgb(246, 196, 255), 0.2, 4.0, 6),
    "coral_teal": lambda n: coral(n, rgb(12, 112, 128), rgb(40, 212, 190), rgb(220, 255, 226), 0.2, 2.4, 6),
    "coral_pinkfan": lambda n: coral(n, rgb(150, 20, 110), rgb(248, 70, 156), rgb(255, 206, 120), 0.4, 5.0, 8),
    "sponge_in": lambda n: flat(n, rgb(58, 22, 104), 0.8, 0, 0.3),
    "gold": lambda n: shiny(n, rgb(255, 214, 74), rgb(226, 140, 24)),
    "copper": lambda n: harborkit.painted_metal(n, rgb(226, 122, 62), 0.0),
    "verdigris": lambda n: harborkit.painted_metal(n, rgb(60, 176, 160), 0.4),
    "pearl": lambda n: shiny(n, rgb(255, 250, 250), rgb(236, 214, 240), 0.08, 0.0),
    "gem_red": lambda n: shiny(n, rgb(255, 64, 92), rgb(196, 10, 60), 0.05, 0.0),
    "gem_green": lambda n: shiny(n, rgb(70, 240, 140), rgb(6, 160, 90), 0.05, 0.0),
    "gem_blue": lambda n: shiny(n, rgb(80, 180, 255), rgb(20, 80, 230), 0.05, 0.0),
    "sunk": lambda n: sunken(n, rgb(184, 122, 74), rgb(88, 52, 38)),
    "sunk_red": lambda n: sunken(n, rgb(198, 70, 54), rgb(112, 34, 38)),
    "sunk_dark": lambda n: sunken(n, rgb(112, 74, 52), rgb(48, 30, 28)),
    "castle": castle,
    "castle_dark": lambda n: flat(n, rgb(40, 44, 70), 0.9, 0, 0.4),
    "roof": lambda n: sunken(n, rgb(84, 128, 206), rgb(42, 62, 136)),
    "clay": clay,
    "clay_plain": lambda n: stone(n, rgb(226, 128, 72), rgb(160, 74, 42), 0.0, 1.5),
    "sail": lambda n: harborkit.cloth(n, rgb(242, 230, 200), rgb(176, 170, 140), 10),
    "shell_pink": lambda n: shell(n, rgb(255, 150, 160), rgb(255, 224, 206), rgb(226, 92, 128)),
    "shell_blue": lambda n: shell(n, rgb(70, 110, 220), rgb(200, 232, 255), rgb(70, 70, 190)),
    "shell_violet": lambda n: shell(n, rgb(118, 62, 190), rgb(238, 206, 255), rgb(98, 46, 170)),
    "shell_inner": lambda n: shiny(n, rgb(255, 246, 240), rgb(248, 206, 220), 0.15, 0.0),
    "shell_orange": lambda n: shell(n, rgb(236, 112, 44), rgb(255, 232, 190), rgb(200, 72, 36)),
    "mantle": lambda n: spotted(n, rgb(48, 120, 236), rgb(98, 34, 190), rgb(90, 255, 226), 3.4),
    "tongue": lambda n: flat(n, rgb(255, 130, 160), 0.3, 0, 0.1),
    "star_orange": lambda n: spotted(n, rgb(255, 140, 44), rgb(236, 74, 44), rgb(255, 236, 160), 7),
    "star_violet": lambda n: spotted(n, rgb(186, 96, 246), rgb(112, 46, 196), rgb(255, 210, 250), 7),
    "anemone_body": lambda n: spotted(n, rgb(232, 72, 128), rgb(150, 24, 96), rgb(255, 190, 170), 5),
    "anemone_arm": lambda n: polyp(n, rgb(250, 96, 170), rgb(255, 246, 170), rgb(196, 40, 150), 12),
    "pebble": lambda n: pebble(n),
    "dune_sand": dune_sand,
    "sand_heap": lambda n: dune_sand(n),
    "weed": lambda n: tint_leaf(n, rgb(60, 196, 92), rgb(12, 104, 84), rgb(206, 238, 90)),
    "weed_red": lambda n: tint_leaf(n, rgb(232, 74, 92), rgb(130, 22, 78), rgb(255, 176, 96)),
    "bulb": lambda n: shiny(n, rgb(226, 214, 90), rgb(120, 168, 40), 0.25, 0.0),
    "barn": lambda n: stone(n, rgb(248, 240, 224), rgb(176, 160, 150), 0.0, 3.0),
    "hole": lambda n: flat(n, rgb(22, 18, 30), 1.0, 0, 0),
    "led": lambda n: flat(n, rgb(170, 250, 255), 0.2, 0, 0),
})


def pebble(n):
    c = n.mix(n.step(-0.8, -0.7, n.tint), rgb(74, 96, 150), rgb(206, 178, 142))
    c = n.mix(n.step(-0.5, -0.45, n.tint), c, rgb(222, 112, 84))
    c = n.mix(n.step(-0.2, -0.1, n.tint), c, rgb(246, 176, 110))
    c = n.mix(n.step(0.2, 0.3, n.tint), c, rgb(70, 170, 176))
    c = n.mix(n.step(0.6, 0.8, n.tint), c, rgb(252, 238, 214))
    c = n.mix(n.math("MULTIPLY", n.step(0.35, 0.75, n.noise(n.pos, 2.5, 4)), 0.35), c, rgb(96, 84, 96))
    vein = n.step(0.05, 0.0, n.math("ABSOLUTE", n.math("SUBTRACT", n.noise(n.lp, 0.9, 2), 0.5)))
    c = n.mix(n.math("MULTIPLY", vein, 0.35), c, rgb(255, 252, 244))
    return c, 0.35, 0.0, n.noise(n.pos, 6, 3), 0.02


# --- Фигуры -------------------------------------------------------------------------------


class Deco(Model):
    """Model с общим сдвигом: пока at задан, все детали ставятся в нём (наклонённый корабль, сундук)."""

    at = None

    def __init__(self, name, tex=512, seed=1, bevel=0.03, category="aquarium"):
        super().__init__(category, name, tex, seed, bevel)

    def add(self, verts, faces, mat, local, tint=None, smooth=True):
        if self.at is not None:
            verts = [self.at @ Vector(v) for v in verts]
        return super().add(verts, faces, mat, local, tint, smooth)

    def boulder(self, center, scale, mat, sub=4, cuts=9, rough=0.22, tint=None):
        """Валун со сколами: шар с шумом, срезанный случайными плоскостями. Низ плоский."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1)
        r, off = self.rng, self.shift()
        planes = []
        for _ in range(cuts):
            d = Vector((r.uniform(-1, 1), r.uniform(-0.25, 1), r.uniform(-1, 1))).normalized()
            planes.append((d, r.uniform(0.66, 0.9)))
        verts = []
        for v in tmp.verts:
            p = v.co * (1 + noise.fractal(v.co * 0.9 + off, 1.0, 2.0, 3) * rough)
            for d, far in planes:
                over = p.dot(d) - far
                if over > 0:
                    p = p - d * over * 0.86
            p = p * (1 + noise.noise(p * 3.1 + off) * 0.035)
            verts.append(Vector(center) + Vector((p.x * scale[0], p.y * scale[1], p.z * scale[2])))
        tmp.verts.index_update()
        low = center[1] - 0.1
        for p in verts:
            p.y = max(p.y, min(low, 0))
        self.add(verts, [[v.index for v in f.verts] for f in tmp.faces], mat, [v.co * 2 + off for v in tmp.verts], tint)
        tmp.free()

    def sweep(self, rows, mat, tint=None, caps=True):
        """Доска вдоль кривой: rows — [(точка, вбок, наружу, ширина, толщина)]."""
        verts, local, faces, length = [], [], [], 0.0
        off = self.shift()
        for i, (p, side, out, w, t) in enumerate(rows):
            p, side, out = Vector(p), Vector(side).normalized(), Vector(out).normalized()
            if i:
                length += (p - Vector(rows[i - 1][0])).length
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                verts.append(p + side * a * w / 2 + out * b * t / 2)
                local.append(Vector((length, a * w / 2, b * t / 2)) + off)
        n = len(rows)
        for i in range(n - 1):
            for k in range(4):
                q = (k + 1) % 4
                faces.append((i * 4 + k, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + k))
        if caps:
            faces.append((3, 2, 1, 0))
            faces.append(tuple((n - 1) * 4 + k for k in range(4)))
        self.add(verts, faces, mat, local, tint)

    def coin(self, center, normal, r=0.2, mat="gold", seg=9):
        c, d = Vector(center), Vector(normal).normalized()
        t = r * 0.16
        self.tube([c - d * t, c - d * t * 0.6, c + d * t * 0.6, c + d * t], [r * 0.86, r, r, r * 0.86], mat, seg)

    def gem(self, center, r, mat):
        c = Vector(center)
        q = Matrix.Rotation(self.rng.uniform(0, 6), 3, "Y") @ Matrix.Rotation(self.rng.uniform(-0.6, 0.6), 3, "X")
        ring = [q @ Vector((math.cos(k / 6 * TAU) * r, 0, math.sin(k / 6 * TAU) * r)) for k in range(6)]
        top = [q @ Vector((math.cos(k / 6 * TAU) * r * 0.6, r * 0.5, math.sin(k / 6 * TAU) * r * 0.6)) for k in range(6)]
        verts = [c + v for v in ring + top] + [c + q @ Vector((0, -r, 0))]
        faces = [(k, (k + 1) % 6, 12) for k in range(6)]
        faces += [(k + 6, (k + 1) % 6 + 6, (k + 1) % 6, k) for k in range(6)] + [(11, 10, 9, 8, 7, 6)]
        self.add(verts, faces, mat, [v * 3 for v in verts], None, False)

    def barnacles(self, spots, size=0.16):
        """Морские жёлуди по точкам [(точка, нормаль)]: кратеры с тёмной серединой."""
        for p, d in spots:
            p, d = Vector(p), Vector(d).normalized()
            r = size * self.rng.uniform(0.7, 1.3)
            self.tube([p - d * r * 0.4, p + d * r * 0.9, p + d * r * 0.55], [r, r * 0.55, r * 0.3], "barn", 6)

    def on_surface(self, count, box, down=(0, -1, 0), high=20):
        """Случайные точки на уже собранной модели: луч сверху в прямоугольник box (x0, x1, z0, z1)."""
        found = []
        for _ in range(count * 6):
            if len(found) >= count:
                break
            x, z = self.rng.uniform(box[0], box[1]), self.rng.uniform(box[2], box[3])
            try:
                at, normal = self.surface((x, high, z), down)
            except TypeError:  # луч прошёл мимо модели
                continue
            if at.y > 0.15:
                found.append((at, normal))
        return found

    def tuft(self, center, mat="weed", count=6, height=1.6, width=0.26, spread=0.7, steps=6):
        """Пучок травы: изогнутые ленты."""
        r = self.rng
        c = Vector(center)
        for k in range(count):
            a, h = k * 2.4 + r.uniform(-0.4, 0.4), height * r.uniform(0.6, 1.0)
            lean, ph = spread * r.uniform(0.4, 1.0), r.uniform(0, 6)
            pts, widths = [], []
            for i in range(steps):
                t = i / (steps - 1)
                w = math.sin(t * 4 + ph) * 0.14 * h * t * 0.5
                pts.append(c + Vector((math.cos(a) * lean * t * t + math.sin(a) * w, h * t, math.sin(a) * lean * t * t - math.cos(a) * w)))
                widths.append(width * math.sin((t * 0.84 + 0.14) * math.pi) ** 0.6 + 0.02)
            self.strip(pts, widths, (math.cos(a), 0.05, math.sin(a)), mat, cup=0.12, flat=True)

    def heap(self, center, r, h, mat="sand_heap", seg=18):
        """Намытый песок вокруг основания: пологий холмик с неровным краем."""
        c = Vector(center)
        self.boulder((c.x, c.y - 0.02, c.z), (r[0], h, r[1]), mat, 3, 0, 0.18, 0.0)

    def scallop(self, frame, size, mat, inner, ribs=9, depth=0.38, thick=0.08, open_=1.95, rows=7, wave=0.07, fine=2):
        """Створка ракушки: замок в нуле frame, раскрыта вдоль +Z, выпуклой стороной вверх (+Y)."""
        cols = ribs * fine + 1  # fine — точек на волну: 2 — острый зигзаг, 4 — мягкая волна
        outer, under, local = [], [], []
        for i in range(rows):
            r = i / (rows - 1)
            for j in range(cols):
                a = (j / (cols - 1) - 0.5) * open_
                rib = math.cos((j / fine) * TAU)
                edge = 1 + 0.045 * rib * r
                rad = r * edge * (1 - 0.16 * abs(a) / open_ * 2)
                y = depth * math.sin(min(1, r * 1.04) * math.pi) ** 0.75 * (1 - 0.35 * (2 * a / open_) ** 2) + wave * rib * r
                p = Vector((math.sin(a) * rad, y, math.cos(a) * rad)) * size
                outer.append(frame @ p)
                under.append(frame @ (p - Vector((0, thick * size * (0.6 + 0.4 * r), 0))))
                local.append((r, j / fine, 0))
        faces = [(i * cols + j, (i + 1) * cols + j, (i + 1) * cols + j + 1, i * cols + j + 1)
                 for i in range(rows - 1) for j in range(cols - 1)]
        self.add(outer, faces, mat, local, 0.0)
        # Изнанка и кромка — светлый перламутр.
        n = len(outer)
        rim = [((rows - 1) * cols + j) for j in range(cols)]
        sides = [i * cols for i in range(rows)], [i * cols + cols - 1 for i in range(rows)]
        lower = [tuple(reversed(f)) for f in faces]
        band = [(a, a + n, b + n, b) for a, b in zip(rim, rim[1:])]
        band += [(b, b + n, a + n, a) for a, b in zip(sides[0], sides[0][1:])]
        band += [(a, a + n, b + n, b) for a, b in zip(sides[1], sides[1][1:])]
        band = [tuple(f) for f in band]
        self.add(outer + under, [tuple(v + n for v in f) for f in lower] + band, inner, local + local, 0.0)

    def star(self, center, r, mat, frame=None, arms=5, tris=520):
        """Морская звезда: пять мягких лучей, чуть загнутых."""
        c = Vector(center)
        q = (frame or Matrix.Identity(3)).to_3x3()
        tubes = []
        for k in range(arms):
            a = k / arms * TAU + self.rng.uniform(-0.12, 0.12)
            d = Vector((math.cos(a), 0, math.sin(a)))
            bend = Vector((-d.z, 0, d.x)) * self.rng.uniform(-0.25, 0.25) * r
            tubes.append([(c + q @ Vector((0, r * 0.1, 0)), r * 0.3), (c + q @ (d * r * 0.5 + bend * 0.3 + Vector((0, r * 0.08, 0))), r * 0.2),
                          (c + q @ (d * r + bend + Vector((0, r * 0.03, 0))), r * 0.09)])
        self.fuse(mat, (), tubes, r * 0.07, 3, tris)

    def spiral(self, center, size, mat, frame=None, turns=3.2, seg=9):
        """Витая ракушка: трубка, которая закручивается и сужается к острию."""
        q, c = (frame or Matrix.Identity(3)).to_3x3(), Vector(center)
        pts, radii = [], []
        steps = int(turns * 11)
        for i in range(steps + 1):
            t = i / steps
            k = (1 - t) ** 1.25
            a = t * turns * TAU
            pts.append(c + q @ Vector((math.cos(a) * 0.42 * k, (1 - k) * 1.5, math.sin(a) * 0.42 * k)) * size)
            radii.append((0.4 * k + 0.02) * size)
        self.tube(pts, radii, mat, seg, axis=None)


def branches(rng, start, direction, length, radius, depth, spread, lift=0.12, flat_z=1.0):
    """Ветки коралла для fuse: список путей [(точка, радиус), …]."""
    d, p = Vector(direction).normalized(), Vector(start)
    path = [(p.copy(), radius)]
    for i in range(3):
        d = (d + Vector((rng.uniform(-1, 1), rng.uniform(-0.3, 0.6), rng.uniform(-1, 1) * flat_z)) * spread * 0.28 + Vector((0, lift, 0))).normalized()
        p = p + d * length / 3
        path.append((p.copy(), radius * (1 - 0.1 * (i + 1))))
    found = [path]
    if depth:
        turn = rng.uniform(0, TAU)
        count = 3 if depth > 1 else 2
        for k in range(count):
            a = turn + k / count * TAU
            nd = d * 0.9 + Vector((math.cos(a), 0.25, math.sin(a) * flat_z)) * spread
            found += branches(rng, path[-1][0] if k else path[2][0], nd, length * 0.74, radius * 0.76, depth - 1, spread, lift, flat_z)
    else:
        path[-1] = (path[-1][0], radius * 0.95)  # кончик круглый, как капля
    return found


# --- Клад, корабль, колокол, амфора ----------------------------------------------------------


def tank_chest():
    """Приоткрытый сундук 4×3: золото через край, жемчуг, самоцветы."""
    m = Deco("tank_chest", 1024, 71, 0.03)
    r = m.rng
    m.heap((0, 0, 0.1), (3.1, 2.4), 0.42)
    m.at = Matrix.Translation((0, 0.12, 0)) @ Matrix.Rotation(-0.1, 4, "Z") @ Matrix.Rotation(0.06, 4, "X")
    W, D, H = 3.6, 2.3, 1.7
    for s in (-1, 1):
        for k in range(4):  # доски стенок
            y = 0.24 + k * 0.42
            m.box((0, y, s * (D / 2 - 0.1)), (W - 0.12, 0.4, 0.2), "sunk", chamfer=0.04)
            m.box((s * (W / 2 - 0.1), y, 0), (0.2, 0.4, D - 0.2), "sunk", chamfer=0.04)
        for x in (-W / 2 + 0.16, W / 2 - 0.16):  # уголки
            m.box((x, H / 2 + 0.02, s * (D / 2 - 0.02)), (0.42, H + 0.12, 0.2), "gold", chamfer=0.05)
            for y in (0.3, 0.86, 1.42):
                m.nail((x, y, s * (D / 2 + 0.08)), (0, 0, s), 0.085, "gold")
        m.box((0, H - 0.04, s * (D / 2 - 0.04)), (W + 0.06, 0.2, 0.28), "gold", chamfer=0.05)
        m.box((0, 0.1, s * (D / 2 - 0.04)), (W + 0.06, 0.2, 0.28), "gold", chamfer=0.05)
        m.box((s * (W / 2 - 0.02), H - 0.04, 0), (0.24, 0.2, D), "gold", chamfer=0.05)
        ring = [(s * (W / 2 + 0.16 + 0.1 * math.sin(t / 10 * math.pi)), 1.0 - 0.34 * math.sin(t / 10 * math.pi), math.cos(t / 10 * math.pi) * 0.42) for t in range(11)]
        m.tube(ring, 0.075, "gold", 6)
    m.box((0, 0.2, 0), (W - 0.3, 0.3, D - 0.3), "sunk_dark")
    m.box((0, 1.3, -D / 2 - 0.02), (0.72, 0.8, 0.2), "gold", chamfer=0.09)  # замок
    m.tube([(0, 1.32, -D / 2 - 0.1), (0, 1.32, -D / 2 - 0.17)], [0.17, 0.15], "hole", 8)
    m.box((0, 1.14, -D / 2 - 0.125), (0.12, 0.3, 0.05), "hole")
    # Крышка: полукруглая, откинута назад.
    base = m.at
    m.at = base @ Matrix.Translation((0, H + 0.08, D / 2 - 0.08)) @ Matrix.Rotation(0.95, 4, "X") @ Matrix.Translation((0, 0, -D / 2 + 0.08))
    arc = [(-D / 2 + D * k / 6, 0) for k in range(7)]
    arc = [(math.cos(math.pi - math.pi * k / 7) * D / 2, math.sin(math.pi * k / 7) * 0.92) for k in range(8)]
    for a, b in zip(arc, arc[1:]):
        mid, d = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), (b[0] - a[0], b[1] - a[1])
        long, tilt = math.hypot(*d), math.atan2(d[1], d[0])
        q = Matrix.Rotation(-tilt, 3, "X")
        m.box((0, mid[1], mid[0]), (W - 0.1, 0.18, long + 0.05), "sunk", q, chamfer=0.04)
        for x in (-W / 2 + 0.16, 0, W / 2 - 0.16):
            m.box((x, mid[1] + 0.03, mid[0] * 1.03), (0.4, 0.26, long + 0.09), "gold", q, chamfer=0.04)
    for s in (-1, 1):
        for k, (w, y) in enumerate(((2.1, 0.16), (1.7, 0.44), (1.1, 0.7))):
            m.box((s * (W / 2 - 0.14), y, 0), (0.16, 0.28, w), "sunk_dark", chamfer=0.03)
        m.box((0, 0.02, s * (D / 2 - 0.05)), (W + 0.04, 0.18, 0.24), "gold", chamfer=0.05)
    m.at = base
    # Гора монет: горка внизу и монеты поверх неё.
    m.boulder((0, 1.25, 0), (1.6, 0.8, 0.96), "gold", 3, 0, 0.25)
    for _ in range(46):
        a, d = r.uniform(0, TAU), math.sqrt(r.uniform(0, 1))
        x, z = math.cos(a) * d * 1.5, math.sin(a) * d * 0.9
        y = 1.42 + 0.68 * (1 - d * d) + r.uniform(-0.02, 0.08)
        m.coin((x, y, z), (r.uniform(-0.7, 0.7), 1, r.uniform(-0.7, 0.7)), r.uniform(0.2, 0.28))
    for x, y, z, size, mat in ((0.7, 2.16, -0.3, 0.27, "gem_red"), (-0.55, 2.2, -0.45, 0.24, "gem_blue"), (0.1, 2.3, 0.2, 0.25, "gem_green"), (-1.1, 1.95, 0.2, 0.2, "gem_red")):
        m.gem((x, y, z), size, mat)
    # Нитка жемчуга свисает через край.
    for k in range(13):
        t = k / 12
        x = -0.95 + 0.9 * t
        z = -D / 2 - 0.2 + (0.42 if t < 0.12 or t > 0.88 else 0)
        m.blob((x, 1.84 - math.sin(t * math.pi) * 1.0, z), (0.12, 0.12, 0.12), "pearl", 1)
    for x, y, z in ((1.2, 2.0, 0.1), (0.35, 2.28, -0.2)):
        m.blob((x, y, z), (0.24, 0.24, 0.24), "pearl", 2)
    m.at = None
    for x, z in ((-1.9, -1.5), (-1.3, -1.9), (0.6, -1.75), (1.7, -1.5), (2.2, -1.0), (1.1, -2.0), (-2.3, -0.8)):
        m.coin((x, 0.34 - 0.02 * abs(x), z), (r.uniform(-0.5, 0.5), 1, r.uniform(-0.8, 0)), 0.25)
    m.gem((-0.4, 0.42, -1.95), 0.26, "gem_blue")
    m.tuft((2.0, 0.1, 0.9), "weed", 6, 2.0, 0.3)
    m.tuft((-2.1, 0.1, 0.8), "weed_red", 5, 1.5, 0.3)
    m.finish(view=(0.5, 0.55, -1.2))


def tank_wreck():
    """Нос затонувшего парусника 15×9: дырявый борт с рёбрами, сломанная мачта, рваный парус."""
    m = Deco("tank_wreck", 1024, 72, 0.04)
    r = m.rng
    m.heap((-0.6, 0, 0), (7.6, 3.4), 0.7)
    m.at = Matrix.Translation((-0.4, 0.55, 0)) @ Matrix.Rotation(0.13, 4, "Z") @ Matrix.Rotation(-0.24, 4, "X")
    L0, L1 = -5.6, 6.2

    def hull(x, u):
        """Точка обшивки: x вдоль, u от киля (0) до борта (1), для правой стороны (+Z)."""
        t = (x - L0) / (L1 - L0)
        full = max(0.0, 1 - max(0, (t - 0.45) / 0.55) ** 2.2)
        w = 2.35 * full + 0.05
        keel = 0.0 + 1.5 * max(0, (t - 0.72) / 0.28) ** 2
        top = 3.5 + 1.15 * max(0, t - 0.35) ** 1.6 * 1.6
        bulge = math.sin(min(1, u * 1.12) * math.pi / 2) ** 0.62
        return Vector((x + 0.7 * u * max(0, t - 0.6), keel + (top - keel) * u ** 1.25, w * bulge))

    def normal(x, u):
        a, b = hull(x + 0.05, u) - hull(x - 0.05, u), hull(x, min(1, u + 0.03)) - hull(x, max(0, u - 0.03))
        return a.cross(b).normalized() * -1, b.normalized()

    strakes, stations = 8, 9
    for side in (-1, 1):
        flip = Vector((1, 1, side))
        for k in range(strakes):
            u = (k + 0.55) / strakes
            wide = (hull(0, min(1, (k + 1) / strakes)) - hull(0, k / strakes)).length * 1.0
            start = L0 + r.uniform(0, 1.7) + (1.0 if k > 5 else 0)
            # Дыра в борту, обращённом к игроку: доски обрываются и начинаются снова.
            runs = [(start, L1)]
            if side == -1 and k in (2, 3, 4):
                runs = [(start, -1.6 + r.uniform(-0.5, 0.4)), (1.5 + r.uniform(-0.4, 0.6), L1)]
            if side == 1 and k in (4, 5):
                runs = [(start, 0.2 + r.uniform(-0.4, 0.4)), (2.4, L1)]
            mat = "sunk_red" if k == strakes - 2 else "sunk"
            for a, b in runs:
                if b - a < 0.6:
                    continue
                n = max(3, round((b - a) / (L1 - L0) * stations) + 1)
                rows = []
                for i in range(n):
                    x = a + (b - a) * i / (n - 1)
                    p, (out, up) = hull(x, u), normal(x, u)
                    taper = 1 - 0.35 * max(0, (x - 3.4) / 2.8)
                    rows.append((p * 1 if side == 1 else Vector((p.x, p.y, -p.z)), Vector((up.x, up.y, up.z * side)), Vector((out.x, out.y, out.z * side)), wide * taper * 0.98, 0.2))
                m.sweep(rows, mat)
    for x in (-4.9, -3.5, -2.1, -0.7, 0.7, 2.1, 3.5):  # рёбра
        for side in (-1, 1):
            rows = []
            for i in range(7):
                u = i / 6 * (1.0 if x > -3 else r.uniform(0.85, 1.12))
                p = hull(x, min(1, u))
                out, up = normal(x, min(0.97, max(0.03, u)))
                p = p - out * 0.24
                p.y += max(0, u - 1) * 3
                rows.append(((p.x, p.y, p.z * side), (1, 0, 0), (out.x, out.y, out.z * side), 0.3, 0.28))
            m.sweep(rows, "sunk_dark")
    m.sweep([(hull(x, 0) - Vector((0, 0.12, 0)), (0, 0, 1), (0, 1, 0), 0.42, 0.5) for x in (L0 - 0.5, -2, 2, 4, 5.2, L1)], "sunk_dark")
    m.sweep([(hull(L1, u) + Vector((0.12, 0, 0)), (0, 0, 1), (1, 0.4, 0), 0.46, 0.5) for u in (0, 0.25, 0.5, 0.75, 1.0, 1.14)], "sunk_dark")  # форштевень
    for side in (-1, 1):  # поручень
        m.sweep([(Vector((p.x, p.y + 0.16, p.z * side)), (0, 0, 1), (0, 1, 0), 0.4, 0.22) for p in [hull(x, 1.0) for x in (-3.2, -1, 1, 3, 4.6, 5.8)]], "sunk_red")
    for x in (0.2, 1.15, 2.1, 3.05, 3.9):  # остатки палубы
        w = hull(x, 0.86).z
        m.box((x, 3.15 + max(0, x) * 0.12, r.uniform(-0.1, 0.1)), (0.84, 0.18, w * 2 * r.uniform(0.82, 0.98)), "sunk", Matrix.Rotation(r.uniform(-0.05, 0.05), 3, "X"), chamfer=0.03)
    # Сломанная мачта с вороньим гнездом, рея и клок паруса.
    m.tube([(1.2, 0.6, 0), (1.05, 3.4, 0.05), (0.8, 5.6, 0.1), (0.62, 7.3, 0.12)], [0.36, 0.33, 0.28, 0.25], "sunk", 10)
    for k in range(5):
        a = k / 5 * TAU
        m.tube([(0.62 + math.cos(a) * 0.15, 7.1, 0.12 + math.sin(a) * 0.15), (0.58 + math.cos(a) * 0.17, 7.5 + r.uniform(0.1, 0.6), 0.12 + math.sin(a) * 0.17)], [0.12, 0.02], "sunk", 4)
    for y in (3.6, 5.2):
        m.tube([(1.02 - (y - 3.4) * 0.11, y, 0.06), (1.02 - (y - 3.4) * 0.11, y + 0.16, 0.06)], 0.38, "rope", 10)
    q = Matrix.Rotation(0.2, 3, "X")
    m.tube([q @ Vector((0.62, 5.95, -2.9)) + Vector((0, 0.2, 1.2)), q @ Vector((0.62, 5.95, 0)) + Vector((0, 0.2, 1.2)), q @ Vector((0.62, 5.95, 2.0)) + Vector((0, 0.2, 1.2))], [0.1, 0.17, 0.12], "sunk_dark", 7)
    grid = []
    for i in range(7):
        t = i / 6
        row = []
        for j in range(8):
            s = j / 7
            z = -2.7 + 4.2 * s
            drop = 2.7 * t * (1 - 0.45 * (s > 0.6) * t) * (0.86 + 0.14 * math.sin(s * 17))
            p = q @ Vector((0.4 - math.sin(t * math.pi * 0.9) * 0.55, 5.9 - drop, z)) + Vector((0, 0.2, 1.2))
            p.x += 0.1 * math.sin(s * 9 + t * 4)
            row.append(p)
        grid.append(row)
    m.sheet(grid, "sail")
    for s in (-1, 1):  # ванты
        m.tube([(0.75, 6.4, 0.1), (1.6, 5.0, s * 0.9), (2.7, 3.7, s * 2.0)], 0.05, "rope", 4)
    m.tube([(5.9, 4.2, 0), (7.2, 5.0, 0), (8.2, 5.5, 0)], [0.28, 0.22, 0.14], "sunk", 8)  # бушприт
    m.tube([(8.0, 5.4, 0), (4.5, 6.2, 0.05), (0.75, 6.6, 0.1)], 0.045, "rope", 4)
    # Иллюминаторы с латунной рамой и пушка в пробоине.
    for x in (2.9, 4.2):
        p, (out, _) = hull(x, 0.7), normal(x, 0.7)
        p, out = Vector((p.x, p.y, -p.z)), Vector((out.x, out.y, -out.z))
        m.tube([p, p + out * 0.2, p + out * 0.2, p + out * 0.1], [0.46, 0.44, 0.28, 0.27], "gold", 12, axis=out)
        m.tube([p, p + out * 0.12], 0.27, "glass", 12)
    m.tube([(0.1, 1.75, -0.3), (0.0, 1.85, -1.6), (-0.1, 1.95, -2.7), (-0.12, 1.96, -2.95), (-0.12, 1.96, -2.95), (-0.1, 1.94, -2.5)], [0.4, 0.36, 0.28, 0.36, 0.2, 0.18], "iron", 12, axis=(-0.1, 0.09, -1))
    m.at = None
    # Якорь прислонён к борту, бочка, обломки досок.
    m.tube([(4.6, 0.3, -2.3), (4.2, 2.5, -1.9)], 0.13, "iron", 7)
    m.tube([(4.6 + math.cos(t) * 0.95, 0.75 - math.sin(t) * 0.62, -2.3 + 0.1 * math.sin(t)) for t in [k / 8 * math.pi for k in range(9)]], [0.05, 0.13, 0.14, 0.15, 0.16, 0.15, 0.14, 0.13, 0.05], "iron", 6)
    m.tube([(4.2 + math.cos(k / 8 * TAU) * 0.26, 2.75 + math.sin(k / 8 * TAU) * 0.26, -1.86) for k in range(8)], 0.07, "iron", 5, closed=True)
    barrel = Matrix.Translation((-4.6, 0.62, -2.6)) @ Matrix.Rotation(1.45, 4, "Z") @ Matrix.Rotation(0.4, 4, "X")
    m.at = barrel
    m.lathe((0, -0.95, 0), [(0.58, 0), (0.7, 0.5), (0.75, 0.95), (0.7, 1.4), (0.58, 1.9), (0.5, 1.9), (0.5, 1.75)], "sunk", 12)
    for y in (-0.62, 0.62):
        m.tube([(0, y - 0.09, 0), (0, y + 0.09, 0)], 0.72, "iron", 12)
    m.at = None
    for x, z, a in ((-6.3, -1.2, 0.5), (-6.6, 0.9, -0.3), (2.2, -3.1, 0.2)):
        m.box((x, 0.4, z), (2.3, 0.16, 0.55), "sunk", Matrix.Rotation(a, 3, "Y") @ Matrix.Rotation(0.12, 3, "Z"), chamfer=0.03)
    m.barnacles(m.on_surface(16, (-4, 5, -2.6, 2.4)), 0.17)
    for x, z in ((-2.6, -3.0), (3.4, -3.0), (6.2, -1.2), (-5.4, 1.9)):
        m.tuft((x, 0.25, z), "weed", 5, 2.2, 0.32)
    m.star((1.2, 0.66, -3.05), 0.6, "star_orange", Matrix.Rotation(-0.3, 3, "X"), tris=300)
    m.finish(view=(0.45, 0.35, -1.2))


def tank_bell():
    """Старинный водолазный колокол 5×7: медный шар на лапах, круглое окно, люк, шланг."""
    m = Deco("tank_bell", 1024, 73, 0.03)
    r = m.rng
    m.heap((0, 0, 0), (3.3, 3.0), 0.45)
    m.at = Matrix.Rotation(0.1, 4, "Z") @ Matrix.Rotation(-0.05, 4, "X")
    C = 3.3
    R = 2.1
    prof = [(math.sin(k / 14 * math.pi) * R, C - math.cos(k / 14 * math.pi) * R) for k in range(1, 14)]
    m.lathe((0, 0, 0), prof, "copper", 24)
    for y, w in ((C, 0.34), (C - 1.35, 0.26), (C + 1.35, 0.26)):  # пояса с заклёпками
        rr = math.sqrt(max(0, R * R - (y - C) ** 2))
        m.tube([(0, y - w / 2, 0), (0, y - w / 2, 0), (0, y + w / 2, 0), (0, y + w / 2, 0)], [rr, rr + 0.12, rr + 0.12, rr], "verdigris", 24, axis=(0, 1, 0))
        n = 16 if y == C else 11
        for k in range(n):
            a = k / n * TAU + 0.1
            if y == C and abs(math.sin(a) + 1) < 0.35:
                continue
            m.bolt((math.cos(a) * (rr + 0.12), y, math.sin(a) * (rr + 0.12)), (math.cos(a), 0, math.sin(a)), 0.13, "gold", 6)
    for k in range(4):  # меридианы
        a = k / 4 * math.pi + math.pi / 4
        rows = []
        for i in range(17):
            t = (i / 16 - 0.5) * math.pi * 1.86
            d = Vector((math.cos(a) * math.sin(t), math.cos(t), math.sin(a) * math.sin(t)))
            side = Vector((-math.sin(a), 0, math.cos(a)))
            rows.append((Vector((0, C, 0)) + d * (R + 0.03), side, d, 0.26, 0.14))
        m.sweep(rows, "verdigris")
    # Большое окно спереди и два малых по бокам.
    for d, size in ((Vector((0, 0.04, -1)), 1.12), (Vector((1, 0.1, -0.12)), 0.72), (Vector((-1, 0.1, -0.12)), 0.72)):
        d = d.normalized()
        far = math.sqrt(R * R - size * size)
        p = Vector((0, C + 0.05, 0)) + d * (far - 0.05)
        m.tube([p, p + d * 0.42, p + d * 0.5, p + d * 0.42, p + d * 0.2], [size * 1.12, size * 1.1, size * 0.98, size * 0.84, size * 0.82], "gold", 20, axis=d)
        dome = [p + d * (0.16 + 0.3 * math.sin(k / 4 * math.pi / 2)) for k in range(5)]
        m.tube(dome, [size * 0.83 * math.cos(k / 4 * math.pi / 2) + 0.02 for k in range(5)], "glass", 18, axis=d)
        ref = d.cross(Vector((0, 1, 0))).normalized()
        up = ref.cross(d)
        for k in range(8):
            a = k / 8 * TAU + 0.2
            m.bolt(p + (ref * math.cos(a) + up * math.sin(a)) * size * 0.97 + d * 0.48, d, 0.1, "verdigris", 6)
    # Люк с вентилем, кольцо и цепь.
    top = C + R
    m.lathe((0, top - 0.15, 0), [(0.95, 0), (0.95, 0.35), (0.86, 0.45), (0.86, 0.6), (0.6, 0.78), (0.2, 0.84)], "verdigris", 16)
    m.tube([(math.cos(k / 12 * TAU) * 0.5, top + 1.05, math.sin(k / 12 * TAU) * 0.5) for k in range(12)], 0.09, "red", 6, closed=True)
    for k in range(4):
        a = k / 4 * TAU
        m.tube([(0, top + 1.02, 0), (math.cos(a) * 0.5, top + 1.05, math.sin(a) * 0.5)], 0.06, "red", 5)
    m.tube([(0, top + 0.6, 0), (0, top + 1.12, 0)], 0.11, "gold", 8)
    # Фонарь на кронштейне.
    m.tube([(0.5, C + 1.95, -0.9), (0.62, C + 2.2, -1.5), (0.62, C + 2.1, -1.8)], 0.08, "gold", 6)
    m.tube([(0.62, C + 2.1, -1.62), (0.62, C + 2.08, -1.9), (0.62, C + 2.06, -2.2), (0.62, C + 2.06, -2.16)], [0.2, 0.34, 0.4, 0.3], "gold", 12)
    m.tube([(0.62, C + 2.06, -2.1), (0.62, C + 2.06, -2.26), (0.62, C + 2.06, -2.32)], [0.32, 0.26, 0.08], "lamp", 12)
    # Лапы и балласт.
    m.lathe((0, 0.55, 0), [(1.5, 0), (1.62, 0.1), (1.62, 0.5), (1.5, 0.62)], "iron", 18)
    for k in range(4):
        a = k / 4 * TAU + math.pi / 4
        d = Vector((math.cos(a), 0, math.sin(a)))
        m.tube([d * 1.35 + Vector((0, 1.7, 0)), d * 2.0 + Vector((0, 1.2, 0)), d * 2.35 + Vector((0, 0.35, 0))], [0.17, 0.2, 0.15], "verdigris", 7)
        m.lathe(d * 2.38 + Vector((0, 0.12, 0)), [(0.46, 0), (0.46, 0.14), (0.26, 0.3)], "iron", 10)
    # Гофрированный шланг уходит в песок.
    pts = [Vector((-1.3, C + 1.5, 0.9)), Vector((-2.4, C + 1.7, 1.3)), Vector((-3.0, C + 0.3, 1.3)), Vector((-2.9, 1.3, 1.0)), Vector((-3.2, 0.35, 0.2)), Vector((-3.4, 0.16, -0.9)), Vector((-2.9, -0.2, -1.7))]
    path, radii = [], []
    for i in range(37):
        t = i / 36 * (len(pts) - 1)
        k = min(len(pts) - 2, int(t))
        f = t - k
        p0, p1, p2, p3 = pts[max(0, k - 1)], pts[k], pts[k + 1], pts[min(len(pts) - 1, k + 2)]
        path.append(0.5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3))
        radii.append(0.22 if i % 2 else 0.17)
    m.tube(path, radii, "rubber", 8)
    m.barnacles(m.on_surface(14, (-1.8, 1.8, -1.8, 1.8)), 0.15)
    m.at = None
    m.tuft((2.4, 0.2, -1.6), "weed", 6, 1.9, 0.3)
    m.tuft((-1.9, 0.2, -2.1), "weed_red", 5, 1.3, 0.28)
    m.finish(view=(0.55, 0.3, -1.2))


def tank_amphora():
    """Две древние амфоры: расписная стоит косо в песке, вторая лежит разбитая."""
    m = Deco("tank_amphora", 1024, 74, 0.02)
    prof = [(0.16, 0), (0.24, 0.12), (0.3, 0.2), (0.62, 0.62), (0.92, 1.1), (1.04, 1.55), (0.98, 1.95), (0.72, 2.32), (0.4, 2.6),
            (0.33, 2.85), (0.33, 3.15), (0.5, 3.3), (0.52, 3.42), (0.4, 3.44), (0.27, 3.3), (0.25, 2.9)]

    def jar(frame, top=len(prof), hole=True):
        m.at = frame
        m.lathe((0, 0, 0), prof[:top], "clay", 18, 0.0)
        if hole:
            m.tube([(0, 3.02, 0), (0, 3.06, 0)], 0.27, "hole", 12)
            for s in (-1, 1):
                m.tube([(s * 0.3, 3.1, 0), (s * 0.75, 3.12, 0), (s * 1.0, 2.8, 0), (s * 1.0, 2.35, 0), (s * 0.84, 2.1, 0)], [0.1, 0.12, 0.12, 0.12, 0.1], "clay_plain", 7)
        m.at = None

    m.heap((0, 0, 0), (2.7, 1.9), 0.42)
    jar(Matrix.Translation((-0.55, 0.05, 0.1)) @ Matrix.Rotation(0.26, 4, "Z") @ Matrix.Rotation(-0.12, 4, "X") @ Matrix.Scale(1.1, 4))
    jar(Matrix.Translation((0.5, 0.62, -0.75)) @ Matrix.Rotation(-1.42, 4, "Z") @ Matrix.Rotation(0.5, 4, "X") @ Matrix.Scale(0.72, 4))
    for x, z, a in ((-1.7, -1.1, 0.4), (-1.2, -1.5, 1.9), (0.3, -1.6, 2.9)):  # черепки
        m.box((x, 0.32, z), (0.55, 0.1, 0.42), "clay_plain", Matrix.Rotation(a, 3, "Y") @ Matrix.Rotation(0.3, 3, "X"), chamfer=0.04)
    for k in range(6):
        m.coin((1.75 + 0.42 * math.cos(k * 1.25) * (k > 0), 0.36 + 0.02 * k, -1.35 + 0.34 * math.sin(k * 1.25) * (k > 0)), (0.35 * math.cos(k), 1, 0.35 * math.sin(k * 2)), 0.2)
    m.barnacles(m.on_surface(9, (-1.8, 0.6, -0.8, 1)), 0.12)
    m.tuft((1.5, 0.15, 0.9), "weed", 6, 2.1, 0.3)
    m.tuft((-1.9, 0.15, 0.7), "weed", 4, 1.4, 0.26)
    m.finish(view=(0.35, 0.4, -1.2))


# --- Руины замка -------------------------------------------------------------------------------


def tank_castle():
    """Руины замка 12×10: арка между двумя башнями, одна под синей крышей, другая обвалилась."""
    m = Deco("tank_castle", 1024, 75, 0.05)
    r = m.rng
    m.heap((0, 0, 0), (6.6, 3.0), 0.6)

    def tower(cx, cz, radius, rows, per, broken=0):
        m.tube([(cx, 0, cz), (cx, rows * 0.72 - broken * 0.5, cz)], radius - 0.3, "castle_dark", 12)
        for j in range(rows):
            for k in range(per):
                a = (k + (j % 2) * 0.5) / per * TAU
                # Обвалившийся край: верхних рядов нет с одной стороны.
                if broken and j > rows - 1 - broken * (0.5 + 0.5 * math.cos(a - 0.7)) - r.uniform(0, 0.6):
                    continue
                d = Vector((math.cos(a), 0, math.sin(a)))
                if j in (4, 5) and d.z < -0.86 and not broken:
                    continue  # окно
                out = radius - 0.2 + r.uniform(-0.05, 0.08)
                wide = TAU * radius / per
                m.box(Vector((cx, 0.36 + j * 0.72, cz)) + d * out, (0.58, 0.68, wide * 0.97), "castle", Matrix.Rotation(-a, 3, "Y"))

    tower(3.9, 0.3, 1.7, 9, 11)
    tower(-3.9, 0.1, 1.55, 7, 10, 4)
    # Венец и крыша правой башни.
    top = 9 * 0.72
    m.tube([(3.9, top, 0.3), (3.9, top + 0.1, 0.3), (3.9, top + 0.42, 0.3), (3.9, top + 0.42, 0.3)], [1.75, 2.02, 2.02, 1.7], "castle", 16)
    for k in range(8):
        a = k / 8 * TAU + 0.2
        m.box((3.9 + math.cos(a) * 1.82, top + 0.76, 0.3 + math.sin(a) * 1.82), (0.46, 0.72, 0.78), "castle", Matrix.Rotation(-a, 3, "Y"), chamfer=0.06)
    for j in range(4):  # черепица рядами
        y0, y1 = top + 0.35 + j * 0.72, top + 1.2 + j * 0.72
        r0, r1 = 1.62 * (1 - j / 4.3), 1.62 * (1 - (j + 1.05) / 4.3)
        m.tube([(3.9, y0, 0.3), (3.9, y0 + 0.02, 0.3), (3.9, y1, 0.3)], [r0 * 0.7, r0 + 0.12, max(0.05, r1)], "roof", 14, axis=(0, 1, 0))
    m.tube([(3.9, top + 3.1, 0.3), (3.9, top + 4.6, 0.3)], [0.09, 0.06], "gold", 6)
    m.blob((3.9, top + 4.65, 0.3), (0.17, 0.17, 0.17), "gold", 2)
    flag = [[(3.95 + 1.5 * j / 6, top + 4.45 - 0.55 * i / 2 * (1 - 0.7 * j / 6) - 0.28 * j / 6, 0.3 + 0.16 * math.sin(j * 1.3)) for j in range(7)] for i in range(3)]
    m.sheet(flag, "cloth_red")
    # Окно башни: рама и тёмный проём.
    m.box((3.9, 3.6, -1.3), (0.9, 1.5, 0.3), "castle_dark")
    for s in (-1, 1):
        m.box((3.9 + s * 0.52, 3.55, -1.42), (0.24, 1.5, 0.36), "castle", chamfer=0.05)
    m.box((3.9, 4.42, -1.44), (1.4, 0.32, 0.42), "castle", chamfer=0.06)
    m.box((3.9, 2.72, -1.46), (1.4, 0.24, 0.48), "castle", chamfer=0.06)
    # Арка: клинья по дуге, над ней неровная кладка.
    spring, span = 2.4, 1.72
    for s in (-1, 1):
        for j in range(3):
            m.box((s * (span + 0.42), 0.4 + j * 0.8, -0.1), (0.86, 0.76, 1.5), "castle", chamfer=0.07)
    n = 9
    for k in range(n):
        a = (k + 0.5) / n * math.pi
        m.box((math.cos(a) * (span + 0.42), spring + math.sin(a) * (span + 0.42), -0.1), (0.84, 0.66 if k != 4 else 0.8, 1.62 if k != 4 else 1.86), "castle", Matrix.Rotation(a, 3, "Z"), chamfer=0.07)
    for j, (lo, hi) in enumerate(((-2.4, 2.4), (-1.9, 2.4), (-0.6, 2.4), (0.9, 2.4))):
        y = 4.95 + j * 0.64
        x = lo
        while x < hi - 0.3:
            w = min(r.uniform(0.8, 1.15), hi - x)
            m.box((x + w / 2, y, -0.1 + r.uniform(-0.05, 0.05)), (w * 0.96, 0.6, 1.24), "castle", chamfer=0.05)
            x += w
    for s, xs in ((-1, (2.0, 2.5)), (1, (2.0, 2.5))):  # кладка между аркой и башнями
        for j in range(4):
            m.box((s * 2.45, 2.75 + j * 0.62, -0.1), (0.9 - 0.12 * (3 - j) * 0.5, 0.58, 1.2), "castle", chamfer=0.05)
    # Обвал у левой башни и ступени в арке.
    for x, y, z, a in ((-5.4, 0.45, -1.3, 0.4), (-4.4, 0.4, -2.0, 1.1), (-3.3, 0.42, -1.9, 0.2), (-5.7, 0.4, 0.5, 0.8), (-4.9, 1.0, -1.5, 0.9), (-2.4, 0.4, -2.2, 0.6), (5.8, 0.4, -1.1, 0.5), (2.2, 0.4, -2.0, 1.3)):
        m.box((x, y, z), (0.95, 0.66, 0.7), "castle", Matrix.Rotation(a, 3, "Y") @ Matrix.Rotation(a * 0.5, 3, "X"), chamfer=0.07)
    m.box((0, 0.42, -0.5), (3.3, 0.3, 2.0), "castle", chamfer=0.08)
    m.box((0, 0.3, -1.3), (3.8, 0.26, 1.6), "castle", chamfer=0.08)
    for p, h in (((-2.7, 5.4, -0.75), 1.3), ((1.5, 6.9, -0.6), 1.1), ((-3.2, 0.35, -2.4), 2.2), ((5.4, 0.3, -1.7), 2.4), ((-5.9, 0.2, -0.6), 1.8)):
        m.tuft(p, "weed", 5, h, 0.28)
    for x, y, z in ((2.55, 2.2, -0.9), (-2.6, 1.3, -1.0)):
        m.star((x, y, z), 0.42, "star_violet", Matrix.Rotation(-math.pi / 2, 3, "X"), tris=220)
    m.barnacles(m.on_surface(12, (-5, 3, -1.5, 1.2)), 0.17)
    m.finish(view=(0.3, 0.3, -1.2))


# --- Живность: моллюск, актиния, веер, ракушки --------------------------------------------------


def tank_clam():
    """Гигантский моллюск 4.5: волнистые створки, синяя мантия, большая жемчужина."""
    m = Deco("tank_clam", 1024, 76, 0.02)
    m.heap((0, 0, 0), (2.7, 2.3), 0.4)
    back = Matrix.Translation((0, 0.95, 1.5)) @ Matrix.Rotation(math.pi, 4, "Y")
    low = back @ Matrix.Rotation(0.12, 4, "X") @ Matrix.Rotation(math.pi, 4, "Z")
    up = back @ Matrix.Rotation(-0.72, 4, "X")
    m.scallop(low, 3.3, "shell_violet", "shell_inner", 6, 0.26, 0.06, 2.2, 8, 0.085, 5)
    m.scallop(up, 3.3, "shell_violet", "shell_inner", 6, 0.3, 0.06, 2.2, 8, 0.085, 5)
    # Мантия: волнистый валик по краю нижней створки.
    for scale, y, rad in ((0.8, 0.98, 0.26), (0.62, 1.04, 0.3)):
        pts = []
        for k in range(43):
            a = (k / 42 - 0.5) * 2.0
            w = math.cos(k / 42 * TAU * 6)
            pts.append((math.sin(a) * 3.3 * scale * 0.95, y + 0.14 * w, 1.5 - math.cos(a) * 3.3 * scale))
        m.tube(pts, [rad * 0.5] + [rad * (1 + 0.16 * math.cos(k / 41 * TAU * 9)) for k in range(41)] + [rad * 0.5], "mantle", 8)
    m.fuse("tongue", [((0, 0.86, 0.1), (1.5, 0.34, 1.2)), ((0, 0.98, -0.5), (0.8, 0.3, 0.7))], (), 0.12, 6, 360)
    m.blob((0, 1.62, -0.5), (0.68, 0.68, 0.68), "pearl", 4)
    for x, z in ((-1.9, -1.4), (2.0, -1.2)):
        m.tuft((x, 0.15, z), "weed", 4, 1.0, 0.22)
    m.blob((1.5, 0.32, -1.75), (0.17, 0.17, 0.17), "pearl", 2)
    m.blob((-1.2, 0.34, -2.0), (0.14, 0.14, 0.14), "pearl", 2)
    m.finish(view=(0.3, 0.45, -1.2))


def anemone():
    """Две актинии: пухлые стебли и шапки щупалец со светлыми кончиками. Качаются на клиенте."""
    m = Deco("anemone", 512, 77, 0.01)
    r = m.rng
    m.boulder((0, 0.1, 0), (1.5, 0.55, 1.25), "reef", 3, 6)
    for cx, cz, k, count in ((-0.25, 0.1, 1.0, 30), (1.05, -0.55, 0.62, 16)):
        m.lathe((cx, 0.3, cz), [(0.75 * k, 0), (0.58 * k, 0.35 * k), (0.62 * k, 0.8 * k), (0.86 * k, 1.12 * k), (0.8 * k, 1.24 * k), (0.3 * k, 1.12 * k)], "anemone_body", 12)
        for i in range(count):
            t = (i + 0.5) / count
            a, d = i * 2.39996, math.sqrt(t)
            root = Vector((cx + math.cos(a) * d * 0.72 * k, 0.3 + 1.14 * k, cz + math.sin(a) * d * 0.72 * k))
            lean, h = 0.35 + 0.95 * d, r.uniform(1.0, 1.35) * k
            side = Vector((math.cos(a), 0, math.sin(a)))
            pts = [root, root + side * lean * 0.3 * k + Vector((0, h * 0.42, 0)), root + side * lean * 0.75 * k + Vector((0, h * 0.8, 0)), root + side * lean * 1.02 * k + Vector((0, h * 0.95, 0)), root + side * lean * 1.1 * k + Vector((0, h * 1.02, 0))]
            m.tube(pts, [0.14 * k, 0.12 * k, 0.1 * k, 0.15 * k, 0.05 * k], "anemone_arm", 5, tip=(0.1, 1.0))
    m.finish(view=(0.6, 0.6, -1.2))


def sea_fan():
    """Морской веер 5×5: плоская сеть веток, розовая с жёлтым краем. Качается на клиенте."""
    m = Deco("sea_fan", 512, 78, 0.01)
    r = m.rng
    m.boulder((0, 0.12, 0), (1.15, 0.6, 0.95), "reef", 3, 6)

    def grow(p, angle, length, radius, depth):
        pts, radii = [Vector(p)], [radius]
        a = angle
        for i in range(2):
            a += r.uniform(-0.1, 0.1) - angle * 0.05
            pts.append(pts[-1] + Vector((math.sin(a) * length / 2, math.cos(a) * length / 2, r.uniform(-0.05, 0.05))))
            radii.append(radius * (1 - 0.1 * (i + 1)))
        if depth == 0:
            radii[-1] = radius * 0.95
        m.tube(pts, radii, "coral_pinkfan", 5 if depth > 2 else 4 if depth > 1 else 3)
        if depth:
            for s in (-1, 1):
                grow(pts[-1] if s > 0 else pts[-1].lerp(pts[-2], 0.35), a + s * r.uniform(0.26, 0.42), length * 0.8, radius * 0.7, depth - 1)
            if depth > 2:
                grow(pts[-1], a + r.uniform(-0.1, 0.1), length * 0.85, radius * 0.72, depth - 2)

    for a in (-0.95, -0.48, 0.0, 0.48, 0.95):
        grow((a * 0.3, 0.35, 0), a, 1.3, 0.18, 4)
    m.finish(view=(0.25, 0.25, -1.2))


def tank_shells():
    """Россыпь: две морские звезды, гребешки, витая раковина, жемчужина."""
    m = Deco("tank_shells", 512, 79, 0.01)
    m.star((-0.95, 0.06, 0.2), 0.95, "star_orange", tris=620)
    m.star((0.95, 0.05, 0.85), 0.6, "star_violet", Matrix.Rotation(0.5, 3, "Y"), tris=420)
    lay = Matrix.Translation((0.35, 0.05, -0.2)) @ Matrix.Rotation(2.7, 4, "Y") @ Matrix.Rotation(-0.12, 4, "X")
    m.scallop(lay, 0.95, "shell_pink", "shell_inner", 6, 0.36, 0.06, 1.9, 5)
    lay = Matrix.Translation((-0.4, 0.05, -1.35)) @ Matrix.Rotation(0.6, 4, "Y")
    m.scallop(lay, 0.62, "shell_blue", "shell_inner", 5, 0.4, 0.07, 1.9, 5)
    m.spiral((1.55, 0.3, -0.75), 0.78, "shell_orange", Matrix.Rotation(1.0, 3, "Y") @ Matrix.Rotation(1.36, 3, "Z"))
    m.blob((0.1, 0.16, -1.05), (0.17, 0.17, 0.17), "pearl", 2)
    for x, z, s in ((1.9, 0.35, 0.16), (-1.7, -0.75, 0.2), (0.1, 1.2, 0.18), (-0.2, 0.75, 0.13)):
        m.blob((x, s * 0.4, z), (s * 1.2, s * 0.7, s), "pebble", 2, 0.15)
    m.finish(view=(0.3, 0.9, -1.1))


def tank_pebbles():
    """Пятно гальки шириной около 6: цветные окатанные камешки, крупные в середине."""
    m = Deco("tank_pebbles", 512, 80, 0.02)
    r = m.rng
    placed = []
    for k in range(400):
        if len(placed) >= 36:
            break
        big = len(placed) < 8 and k < 70
        s = r.uniform(0.4, 0.62) if big else r.uniform(0.15, 0.34)
        a, d = r.uniform(0, TAU), math.sqrt(r.uniform(0, 1)) * (1.7 if big else 3.0)
        x, z = math.cos(a) * d, math.sin(a) * d * 0.62
        if all((x - px) ** 2 + (z - pz) ** 2 > ((s + ps) * 0.88) ** 2 for px, pz, ps in placed):
            placed.append((x, z, s))
            m.at = Matrix.Translation((x, s * 0.2, z)) @ Matrix.Rotation(r.uniform(0, 6), 4, "Y") @ Matrix.Rotation(r.uniform(-0.2, 0.2), 4, "X")
            m.blob((0, 0, 0), (s * r.uniform(1.0, 1.3), s * r.uniform(0.55, 0.8), s), "pebble", 2, 0.14, 0.8, None, (-0.9, 0.0, 0.4, -0.35, 0.9, 0.05, -0.6)[len(placed) % 7])
            m.at = None
    m.finish(view=(0.3, 0.7, -1.1))


def tank_driftwood():
    """Коряга 7×4: корни и сучья, мох сверху, на ветках красная трава."""
    m = Deco("tank_driftwood", 1024, 81, 0.02)
    trunk = [((-3.2, 0.35, 0.3), 0.5), ((-1.6, 0.8, 0.1), 0.62), ((0, 1.15, 0), 0.6), ((1.5, 1.7, 0.2), 0.46), ((2.8, 2.7, 0.5), 0.3), ((3.5, 3.6, 0.4), 0.12)]
    limbs = [
        [((0.3, 1.2, 0), 0.4), ((0.7, 2.2, -0.6), 0.28), ((0.5, 3.1, -1.0), 0.2), ((0.9, 3.9, -1.3), 0.08)],
        [((-1.4, 0.8, 0), 0.42), ((-1.9, 1.8, 0.5), 0.28), ((-2.7, 2.6, 0.7), 0.17), ((-2.9, 3.4, 0.9), 0.07)],
        [((1.4, 1.6, 0.2), 0.32), ((2.4, 1.5, -0.6), 0.22), ((3.2, 1.0, -1.1), 0.14), ((3.7, 0.3, -1.3), 0.09)],
        [((-2.4, 0.6, 0.2), 0.4), ((-3.2, 0.5, -0.8), 0.25), ((-3.9, 0.1, -1.4), 0.12)],
        [((-2.8, 0.5, 0.3), 0.36), ((-3.8, 0.4, 0.9), 0.22), ((-4.4, 0.05, 1.2), 0.1)],
        [((-0.4, 0.9, 0), 0.4), ((-0.5, 0.3, -0.9), 0.26), ((-0.7, -0.1, -1.6), 0.12)],
        [((0.6, 3.0, -1.0), 0.15), ((0.0, 3.6, -1.1), 0.06)],
    ]
    m.fuse("sunk", (), [trunk] + limbs, 0.11, 4, 2100)
    m.tube([(-0.62, 1.42, -0.42), (-0.7, 1.5, -0.62), (-0.7, 1.5, -0.6), (-0.6, 1.4, -0.4)], [0.3, 0.27, 0.17, 0.16], "sunk", 9)  # дупло
    m.tube([(-0.68, 1.49, -0.58), (-0.66, 1.47, -0.55)], 0.18, "hole", 9)
    for p, h, mat in (((0.55, 2.7, -0.85), 1.0, "weed_red"), ((-2.3, 2.1, 0.6), 1.1, "weed"), ((2.2, 2.15, 0.35), 1.1, "weed_red"), ((-0.9, 1.45, 0.15), 1.0, "weed")):
        m.tuft(p, mat, 6, h, 0.24)
    m.barnacles(m.on_surface(8, (-2.5, 2, -0.6, 0.8)), 0.11)
    m.finish(view=(0.3, 0.5, -1.2))


# --- Дно и вода ------------------------------------------------------------------------------------


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def dune(x, z):
    """Высота песка над плоским дном. Та же формула — FishHabits.floor."""
    hx, hz = WIDE / 2, DEEP / 2
    side = smooth(hx - 7, hx - 0.5, abs(x)) * 0.9
    back = smooth(hz - 8, hz - 0.5, z) * 1.15
    front = smooth(hz - 5, hz - 0.5, -z) * 0.55 * smooth(7, 12, abs(x))
    ripple = 0.1 + 0.1 * math.sin(x * 0.42 + math.sin(z * 0.31) * 1.4) * math.cos(z * 0.36 - x * 0.11)
    path = 1 - smooth(9, 5, abs(x)) * smooth(-hz + 11, -hz + 5, z)  # у входа ровно
    return max(side, back, front) + ripple * path


def aquarium_sand():
    """Дно с пологими барханами, к стенкам песок намыт выше. Ноль — верх невидимой плиты Sand."""
    m = Deco("aquarium_sand", 1024, 82, 0.02)
    W, D, nx, nz = WIDE - 0.6, DEEP - 0.6, 52, 38
    # LIFT: сетка чуть выше своего нуля, в игре её опускают на столько же (SAND_LIFT в Aquariums.luau).
    LIFT = 0.15

    def point(i, j):
        x, z = -W / 2 + W * i / nx, -D / 2 + D * j / nz
        # Мелкая рябь и у входа: совсем плоский кусок развёртка теряет, и он выходит чёрным.
        return Vector((x, LIFT + dune(x, z) + 0.015 * math.sin(x * 1.9) * math.cos(z * 1.7), z))

    verts = [point(i, j) for j in range(nz + 1) for i in range(nx + 1)]
    faces = [(j * (nx + 1) + i, (j + 1) * (nx + 1) + i, (j + 1) * (nx + 1) + i + 1, j * (nx + 1) + i + 1) for j in range(nz) for i in range(nx)]
    m.add(verts, faces, "dune_sand", verts, 0.0)
    m.finish(view=(0.4, 0.7, -1.2))


def aquarium_water():
    """Гладь воды на костях: сетка 26×19 с двух сторон, 35 костей Wave… поднимает клиент (AquariumFx).
    Текстур нет: цвет и прозрачность задаёт игра."""
    import listing

    bpy.ops.wm.read_factory_settings(use_empty=True)
    W, D, nx, nz, bx, bz = WIDE - 0.7, DEEP - 0.7, 26, 19, 7, 5
    me = bpy.data.meshes.new("aquarium_water")
    grid = [(-W / 2 + W * i / nx, -D / 2 + D * j / nz) for j in range(nz + 1) for i in range(nx + 1)]
    count = len(grid)
    verts = [TO_BLENDER @ Vector((x, y, z)) for y in (0.01, -0.01) for x, z in grid]
    faces = []
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + nx + 1, a + nx + 2, a + 1))
            faces.append(tuple(reversed([count + v for v in faces[-1]])))
    me.from_pydata(verts, [], faces)
    uv = me.uv_layers.new(name="UVMap")
    for loop in me.loops:
        x, z = grid[loop.vertex_index % count]
        uv.data[loop.index].uv = (x / W + 0.5, z / D + 0.5)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    obj = bpy.data.objects.new("aquarium_water", me)
    mat = bpy.data.materials.new("water")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = rgb(120, 220, 250)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.08
    me.materials.append(mat)
    scene = bpy.context.scene
    scene.collection.objects.link(obj)
    rig = bpy.data.objects.new("WaterRig", bpy.data.armatures.new("WaterRig"))
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    root = rig.data.edit_bones.new("Root")
    root.head, root.tail = (0, 0, 0), (0, 0, 1)
    for j in range(bz):
        for i in range(bx):
            b = rig.data.edit_bones.new(f"Wave{j * bx + i + 1}")
            p = TO_BLENDER @ Vector((-W / 2 + W * i / (bx - 1), 0, -D / 2 + D * j / (bz - 1)))
            b.head, b.tail, b.parent = p, p + Vector((0, 0, 1)), root
    bpy.ops.object.mode_set(mode="OBJECT")
    groups = [obj.vertex_groups.new(name=f"Wave{k + 1}") for k in range(bx * bz)]
    for v in range(count * 2):
        x, z = grid[v % count]
        fx, fz = (x / W + 0.5) * (bx - 1), (z / D + 0.5) * (bz - 1)
        i, j = min(bx - 2, int(fx)), min(bz - 2, int(fz))
        u, w = smooth(0, 1, fx - i), smooth(0, 1, fz - j)
        for di, dj, k in ((0, 0, (1 - u) * (1 - w)), (1, 0, u * (1 - w)), (0, 1, (1 - u) * w), (1, 1, u * w)):
            if k > 0.001:
                groups[(j + dj) * bx + i + di].add([v], k, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("Armature", "ARMATURE").object = rig
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    rig.select_set(True)
    path = os.path.join(HERE, "models", "aquarium_water.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
    info = {"category": "aquarium", "size": [round(W, 3), 0.02, round(D, 3)], "center": [0.0, 0.0, 0.0], "triangles": len(faces) * 2}
    listing.register("aquarium_water", info)
    print("ГОТОВО aquarium_water", info, os.path.getsize(path) // 1024, "КБ", flush=True)


# --- Картинки воды и стекла --------------------------------------------------------------------------


def save_png(name, rgba):
    """rgba — массив 0..1 (высота, ширина, 4), строки сверху вниз."""
    data = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = data.shape[:2]
    raw = b"".join(b"\0" + data[y].tobytes() for y in range(h))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    os.makedirs(os.path.join(HERE, "textures"), exist_ok=True)
    path = os.path.join(HERE, "textures", name + ".png")
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print("ГОТОВО", path, w, h, os.path.getsize(path) // 1024, "КБ", flush=True)


def tiled_noise(size, cells, rng):
    """Бесшовный гладкий шум: случайная решётка cells×cells со сглаживанием."""
    g = rng.random((cells, cells))
    t = np.arange(size) / size * cells
    i, f = t.astype(int) % cells, t - np.floor(t)
    f = f * f * (3 - 2 * f)
    a = g[i][:, i] * (1 - f)[None, :] + g[i][:, (i + 1) % cells] * f[None, :]
    b = g[(i + 1) % cells][:, i] * (1 - f)[None, :] + g[(i + 1) % cells][:, (i + 1) % cells] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def textures():
    rng = np.random.default_rng(7)
    S = 512
    v, u = np.meshgrid(np.arange(S) / S, np.arange(S) / S, indexing="ij")

    def web(count, warp, width):
        """Сетка бликов: граница между ближайшими точками, искривлённая шумом. Бесшовная."""
        pts = rng.random((count, 2))
        x = u + (tiled_noise(S, 5, rng) - 0.5) * warp
        y = v + (tiled_noise(S, 5, rng) - 0.5) * warp
        first, second = np.full((S, S), 9.0), np.full((S, S), 9.0)
        for px, py in pts:
            dx, dy = np.abs(x - px) % 1, np.abs(y - py) % 1
            d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy))
            second = np.where(d < first, first, np.minimum(second, d))
            first = np.minimum(first, d)
        return np.exp(-(second - first) / width)

    light = np.clip(web(26, 0.16, 0.016) * 0.85 + web(60, 0.1, 0.01) * 0.4, 0, 1)
    light *= 0.45 + 0.75 * tiled_noise(S, 4, rng)
    out = np.ones((S, S, 4))
    out[..., 3] = np.clip(light, 0, 1) ** 1.15
    save_png("caustics", out)

    # Стекло: широкие разводы, тонкие потёки, прилипшие пузырьки с бликом.
    smear = np.clip((tiled_noise(S, 4, rng) * 0.6 + tiled_noise(S, 9, rng) * 0.4 - 0.45) * 2.4, 0, 1)
    wipe = 0.5 + 0.5 * np.sin((u * 3 + v * 2 + (tiled_noise(S, 6, rng) - 0.5) * 0.25) * TAU * 3)
    alpha = 0.04 + smear * (0.09 + 0.09 * wipe)
    drips = np.clip(tiled_noise(S, 64, rng)[0][None, :] - 0.72, 0, 1) * 0.6 * np.clip(tiled_noise(S, 3, rng) * 2 - 0.7, 0, 1)
    alpha = np.maximum(alpha, drips)
    shade = np.ones((S, S))
    for _ in range(54):
        px, py = rng.random(2)
        r = 0.004 + 0.016 * rng.random() ** 2.5
        dx, dy = (u - px + 0.5) % 1 - 0.5, (v - py + 0.5) % 1 - 0.5
        d = np.hypot(dx, dy) / r
        ring = np.clip(1 - np.abs(d - 0.86) / 0.2, 0, 1) * 0.75 * (0.65 + 0.35 * np.clip(-(dx + dy) / r, -1, 1))
        body = (d < 0.9) * 0.1
        glint = np.clip(1 - np.hypot(dx / r + 0.36, dy / r + 0.38) / 0.26, 0, 1)
        shadow = np.clip(1 - np.abs(d - 1.12) / 0.16, 0, 1) * 0.16
        alpha = np.maximum(alpha, np.maximum(ring, np.maximum(body, glint)))
        shade = np.where(shadow > alpha, 0.35, shade)
        alpha = np.maximum(alpha, shadow)
    out = np.ones((S, S, 4))
    out[..., :3] = shade[..., None]
    out[..., 3] = alpha
    save_png("aquarium_glass", out)

    # Один пузырёк для частиц.
    S = 128
    v, u = np.meshgrid((np.arange(S) + 0.5) / S * 2 - 1, (np.arange(S) + 0.5) / S * 2 - 1, indexing="ij")
    d = np.hypot(u, v) / 0.92
    ring = np.exp(-((d - 0.88) / 0.075) ** 2) * (0.7 + 0.3 * np.clip(-(u + v), -1, 1))
    body = np.clip(1 - d, 0, 1) ** 0.2 * (d < 1) * (0.1 + 0.16 * d ** 3)
    glint = np.exp(-(np.hypot((u + 0.38) * 1.0, (v + 0.42) * 1.3) / 0.17) ** 2) + 0.6 * np.exp(-(np.hypot(u - 0.42, v - 0.46) / 0.1) ** 2)
    out = np.ones((S, S, 4))
    out[..., 3] = np.clip(np.maximum(ring, body) + glint, 0, 1) * (d < 1.05)
    save_png("bubble", out)

    # Пена у стенки: полоса, бесшовная по ширине; сверху рваный край с пузырями.
    W, H = 512, 128
    v, u = np.meshgrid((np.arange(H) + 0.5) / H, np.arange(W) / W, indexing="ij")
    edge = 0.34 + 0.16 * np.sin(u * TAU * 3 + 0.6) * np.sin(u * TAU * 5) + 0.05 * np.sin(u * TAU * 17)
    band = np.clip((v - edge) / 0.05, 0, 1) * np.clip((0.86 - v) / 0.3, 0, 1)
    alpha = band * 0.7
    for _ in range(170):
        px, r = rng.random(), 0.01 + 0.03 * rng.random() ** 2
        py = 0.42 + rng.normal(0, 0.14)
        d = np.hypot((u - px + 0.5) % 1 - 0.5, (v - py) * H / W) / r
        alpha = np.maximum(alpha, np.clip(1 - np.abs(d - 0.8) / 0.28, 0, 1) * 0.95)
        alpha = np.where(d < 0.6, np.maximum(alpha * 0.75, 0.3), alpha)
    out = np.ones((H, W, 4))
    out[..., 3] = alpha
    save_png("foam_line", out)


ALL = [tank_chest, tank_wreck, tank_bell, tank_amphora, tank_castle, tank_clam, anemone, sea_fan, tank_shells, tank_pebbles, tank_driftwood, aquarium_sand, aquarium_water, textures]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
