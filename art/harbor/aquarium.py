"""Аквариум 52×20×38 по частям: основание, пандус входа, угловая стойка ×4, обод (длинный и
короткий), рама входа; камни, кораллы и водоросли дна. Остальные украшения — aquarium_decor.py.

Стекло, вода, силовое поле и неоновая рамка остаются деталями из World.luau — модели
закрывают собой только непрозрачные части. Запуск: python art/harbor/aquarium.py [имя …]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aquarium_decor import Deco, branches
from harborkit import Matrix, Model, Vector


WIDE, DEEP, TALL = 52, 38, 20  # Config.Harbor.Aquarium.Size


def aquarium_base():
    """56×1.5×42, верх y = 1.5: каменные плиты, металлический пояс, решётки фильтров."""
    m = Model("aquarium", "aquarium_base", 1024, seed=21, bevel=0.07)
    r = m.rng
    W, D = WIDE + 4, DEEP + 4
    m.box((0, 0.55, 0), (W - 0.8, 1.1, D - 0.8), "stone")
    nx, nz = 10, 8
    sx, sz = W / nx, D / nz
    for i in range(nx):
        for j in range(nz):
            if 1 < i < nx - 2 and 1 < j < nz - 2:
                continue  # середину закрывает песок аквариума
            m.box((-W / 2 + (i + 0.5) * sx, 1.28 + r.uniform(-0.03, 0), -D / 2 + (j + 0.5) * sz),
                  (sx - 0.09, 0.44, sz - 0.09), "stone", chamfer=0.07)
    for s in (-1, 1):
        for rot, long, out in ((0, W, D / 2), (math.pi / 2, D, W / 2)):
            q = Matrix.Rotation(rot, 3, "Y")
            m.box(q @ Vector((0, 0.72, s * (out - 0.28))), (long - 0.4, 0.3, 0.24), "navy", q, chamfer=0.05)
            n = 6 if long < 50 else 8
            for k in range(n):
                x = -long / 2 + 2.6 + k * (long - 5.2) / (n - 1)
                m.nail(q @ Vector((x, 0.72, s * (out - 0.16))), q @ Vector((0, 0, s)), 0.15, "brass")
            for x in ((-12, 12) if long < 50 else (-19, 19)):  # решётка
                m.box(q @ Vector((x, 0.3, s * (out - 0.34))), (4.2, 0.5, 0.16), "iron", q)
                for k in range(5):
                    m.box(q @ Vector((x - 1.7 + k * 0.85, 0.3, s * (out - 0.22))), (0.2, 0.42, 0.12), "steel", q)
    m.finish(view=(1, 0.6, -1.2))


def aquarium_column():
    """Стойка угла: 1.9×21×1.9, низ y = 0, центр по осям. Рёбра, накладки с болтами, латунные пояса."""
    m = Model("aquarium", "aquarium_column", 1024, seed=22, bevel=0.05)
    H = TALL + 1
    m.box((0, H / 2, 0), (1.35, H, 1.35), "navy", chamfer=0.14)
    for x in (-1, 1):
        for z in (-1, 1):
            m.box((x * 0.62, H / 2, z * 0.62), (0.34, H, 0.34), "navy", chamfer=0.06)
    for y in (0.9, H / 2, H - 0.9):
        m.box((0, y, 0), (1.86, 1.5, 1.86), "navy", chamfer=0.1)
        for dy in (-0.78, 0.78):
            m.box((0, y + dy, 0), (1.94, 0.16, 1.94), "brass")
        for ax in range(4):
            q = Matrix.Rotation(ax * math.pi / 2, 3, "Y")
            for b in (-1, 1):
                m.nail(q @ Vector((b * 0.55, y + b * 0.36, 0.93)), q @ Vector((0, 0, 1)), 0.19, "steel")
    m.finish(view=(1, 0.2, -1.4))


def rim(name, long, seed):
    m = Model("aquarium", name, 1024, seed=seed, bevel=0.05)
    m.box((0, 0, 0), (long, 1.0, 1.1), "navy", chamfer=0.1)
    for y in (-0.52, 0.52):
        m.box((0, y, 0), (long, 0.14, 1.34), "navy", chamfer=0.04)
    n = round(long / 3)
    for s in (-1, 1):
        m.box((0, 0.3, s * 0.58), (long, 0.1, 0.1), "brass", chamfer=0.03)
        for k in range(n):
            m.nail((-long / 2 + long / n * (k + 0.5), -0.08, s * 0.55), (0, 0, s), 0.16, "steel")
        for k in range(round(long / 9.5)):
            m.box((-long / 2 + long / round(long / 9.5) * (k + 0.5), 0, s * 0.6), (0.9, 1.0, 0.16), "navy", chamfer=0.05)
    m.finish(view=(0.5, 0.5, -1.2))


def aquarium_rim():
    """Боковая балка 36.6 (X), центр в нуле: короб, ряд заклёпок, латунная кромка, кронштейны."""
    rim("aquarium_rim", DEEP - 1.4, 23)


def aquarium_rim_long():
    """Такая же балка для широкой стороны, 50.6."""
    rim("aquarium_rim_long", WIDE - 1.4, 25)


def aquarium_sill():
    """Нижняя передняя балка 19.8: одна слева от входа, другая справа."""
    rim("aquarium_sill", 19.8, 27)


def aquarium_door():
    """Рама входа: проём 8×10, низ y = 0, проём по центру; место под неон остаётся свободным."""
    m = Model("aquarium", "aquarium_door", 1024, seed=24, bevel=0.05)
    for s in (-1, 1):
        m.box((s * 4.75, 5.2, 0), (0.9, 10.4, 1.5), "navy", chamfer=0.12)
        m.box((s * 4.75, 0.45, 0), (1.3, 0.9, 1.9), "stone", chamfer=0.1)
        for y in (2.2, 4.6, 7.0, 9.4):
            m.box((s * 4.75, y, 0), (1.04, 0.2, 1.64), "brass", chamfer=0.04)
        for y in (1.6, 3.4, 5.8, 8.2):
            for z in (-1, 1):
                m.bolt((s * 4.75, y, z * 0.75), (0, 0, z), 0.15, "steel")
        m.tube([(s * 5.45, 0.2, -0.3), (s * 5.45, 8.6, -0.3), (s * 5.35, 9.6, -0.3), (s * 4.9, 10.5, -0.3)], 0.13, "brass", 8)
        for y in (2.2, 7.0):
            m.box((s * 5.35, y, -0.3), (0.5, 0.16, 0.42), "steel", chamfer=0.03)
    m.box((0, 10.75, 0), (11.2, 0.9, 1.6), "navy", chamfer=0.14)
    m.box((0, 11.3, 0), (11.6, 0.2, 1.9), "brass", chamfer=0.05)
    for k in range(9):
        for z in (-1, 1):
            m.bolt((-4.8 + k * 1.2, 10.75, z * 0.8), (0, 0, z), 0.13, "steel")
    wheel = [(math.cos(i / 16 * math.tau) * 0.75, 12.35 + math.sin(i / 16 * math.tau) * 0.75, -0.3) for i in range(16)]
    m.tube(wheel, 0.12, "red", 8, closed=True)  # вентиль над входом
    for k in range(4):
        a = k / 4 * math.tau
        m.tube([(0, 12.35, -0.3), (math.cos(a) * 0.72, 12.35 + math.sin(a) * 0.72, -0.3)], 0.07, "red", 6)
    m.tube([(0, 12.35, -0.55), (0, 12.35, 0.3)], [0.2, 0.2], "brass", 8)
    m.tube([(0, 12.35, 0.3), (0, 11.4, 0.3)], [0.18, 0.24], "brass", 8)
    m.finish(view=(0.5, 0.3, -1.2))


def aquarium_ramp():
    """Пандус входа 10×9.6: ноль — земля у передней стенки, спуск в −Z. Верх 1.9 вровень с песком."""
    m = Deco("aquarium_ramp", 1024, 26, 0.04)
    L, H = 9.6, 1.9
    tilt = math.atan2(H, L)
    q = Matrix.Rotation(-tilt, 3, "X")
    long = math.hypot(L, H)

    def on(x, t, up=0.0):
        """Точка настила: t — доля пути от стекла (0) до земли (1), up — над настилом."""
        return Vector((x, H * (1 - t), -L * t)) + q @ Vector((0, up, 0))

    # Короб под настилом.
    side = [(0, 0), (-L + 0.3, 0), (-L + 0.3, 0.02), (0, H - 0.2)]
    verts = [Vector((x, y, z)) for x in (-4.9, 4.9) for z, y in side]
    m.add(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "stone", verts, 0.0, False)
    n = 10
    for k in range(n):  # доски настила со светлой полосой против скольжения
        t = (k + 0.5) / n
        w = long / n
        m.box(on(0, t, -0.1), (9.3, 0.2, w - 0.07), "wood", q, chamfer=0.04)
        for x in (-4.1, 4.1):
            m.nail(on(x, t, 0.0), q @ Vector((0, 1, 0)), 0.1, "brass")
    for s in (-1, 1):  # борта: брус, латунная кромка, заклёпки, фонарь внизу
        m.box(on(s * 5.0, 0.49, 0.02), (0.62, 0.62, long - 0.2), "navy", q, chamfer=0.1)
        m.box(on(s * 5.0, 0.49, 0.36), (0.36, 0.12, long - 0.4), "brass", q, chamfer=0.04)
        for k in range(6):
            m.bolt(on(s * 5.32, 0.08 + k * 0.155, 0.04), (s, 0, 0), 0.13, "steel")
        x, z = s * 5.0, -L + 0.1
        m.lathe((x, 0, z), [(0.52, 0), (0.56, 0.16), (0.42, 0.3), (0.36, 0.86), (0.46, 0.96), (0.46, 1.06)], "navy", 12)
        m.lathe((x, 1.06, z), [(0.34, 0), (0.42, 0.2), (0.42, 0.46), (0.3, 0.64)], "led", 12)
        m.lathe((x, 1.68, z), [(0.46, 0), (0.5, 0.08), (0.3, 0.24), (0.1, 0.3), (0.12, 0.42), (0.02, 0.5)], "brass", 12)
        for k in range(4):
            a = k / 4 * math.tau + 0.4
            m.tube([(x + math.cos(a) * 0.45, 1.04, z + math.sin(a) * 0.45), (x + math.cos(a) * 0.45, 1.72, z + math.sin(a) * 0.45)], 0.045, "brass", 5)
    m.finish(view=(0.55, 0.6, -1.2))


def rock():
    """Живые камни шириной около 6: сколы, розовая корка, мох, губки и ракушки на уступах."""
    m = Deco("rock", 1024, 34, 0.06)
    m.boulder((0, 0.95, 0.1), (2.3, 2.1, 1.75), "reef", 4, 13, 0.3)
    m.boulder((2.0, 0.55, 0.75), (1.35, 1.25, 1.15), "reef_warm", 3, 10, 0.3)
    m.boulder((-1.95, 0.45, 0.8), (1.15, 1.0, 1.1), "reef", 3, 10, 0.3)
    m.boulder((1.25, 0.3, -1.5), (0.8, 0.6, 0.7), "reef_warm", 3, 8, 0.25)
    m.boulder((-1.0, 0.2, -1.65), (0.5, 0.36, 0.45), "reef", 2, 6, 0.25)
    spots = m.on_surface(26, (-2.4, 2.6, -1.5, 1.4))
    m.barnacles(spots[:9], 0.15)
    for k, (p, d) in enumerate(spots[14:18]):  # кустики
        m.tuft(p - d * 0.08, "weed" if k % 3 else "weed_red", 4, 0.9, 0.2, 0.6, 4)
    for p, d in spots[20:24]:  # губки-рожки
        up = (d + Vector((0, 1.2, 0))).normalized()
        m.tube([p - up * 0.1, p + up * 0.36, p + up * 0.62, p + up * 0.6, p + up * 0.3], [0.13, 0.17, 0.24, 0.16, 0.12], "coral_orange", 7, axis=up)
    m.star((-1.35, 1.05, -0.62), 0.42, "star_orange", Matrix.Rotation(-0.8, 3, "X"), tris=200)
    m.finish(view=(0.4, 0.45, -1.2))


def antlers(m, mat, paths, seg=5):
    """Ветки из branches() трубками с круглыми кончиками. Сплавлять их fuse() слишком долго."""
    for path in paths:
        pts, radii = [p for p, _ in path], [w for _, w in path]
        d = (pts[-1] - pts[-2]).normalized()
        pts += [pts[-1] + d * radii[-1] * 0.7, pts[-1] + d * radii[-1] * 1.05]
        radii += [radii[-1] * 0.78, radii[-1] * 0.25]
        m.tube(pts, radii, mat, seg, jitter=0.05)


def coral_branch():
    """Ветвистый коралл высотой около 4.5: мягкие оленьи рога на живом камне. Низ y = 0."""
    m = Deco("coral_branch", 512, 31, 0.02)
    m.boulder((0, 0.1, 0), (1.5, 0.75, 1.3), "reef", 3, 7)
    tubes = []
    for k in range(5):
        a = k / 5 * math.tau + 0.3
        tubes += branches(m.rng, (math.cos(a) * 0.3, 0.35, math.sin(a) * 0.3), (math.cos(a) * 0.8, 1, math.sin(a) * 0.8), 1.75, 0.27, 2, 0.75)
    antlers(m, "coral_red", tubes)
    m.tuft((1.0, 0.45, -0.7), "weed", 4, 0.9, 0.2, 0.5, 4)
    m.finish(view=(0.4, 0.4, -1.2))


def coral_brain():
    """Мозговые кораллы на камне, ширина около 4: два шара-лабиринта и веточка сбоку."""
    m = Deco("coral_brain", 512, 32, 0.02)
    m.boulder((0, 0.2, 0), (2.0, 0.85, 1.75), "reef", 3, 8)
    m.blob((0.15, 1.05, 0.1), (1.5, 1.25, 1.4), "coral_brain", 4, 0.06, 0.9)
    m.blob((-1.3, 0.72, -0.65), (0.75, 0.62, 0.7), "coral_brain", 3, 0.06, 1.0)
    tubes = []
    for k in range(3):
        a = 0.3 + k * 0.7
        tubes += branches(m.rng, (1.25, 0.4, -0.8), (math.cos(a) * 0.7, 1, -math.sin(a) * 0.7), 0.85, 0.15, 1, 0.8)
    antlers(m, "coral_teal", tubes, 5)
    m.barnacles(m.on_surface(6, (-1.8, -0.4, 0.4, 1.5)), 0.12)
    m.finish(view=(0.4, 0.5, -1.2))


def coral_tube():
    """Трубчатые губки: широкие фиолетовые горны и оранжевая поросль у подножия."""
    m = Deco("coral_tube", 512, 33, 0.02)
    r = m.rng
    m.boulder((0, 0.1, 0), (1.7, 0.7, 1.45), "reef", 3, 7)
    for k in range(8):
        a, d = k * 2.4, 0.15 + k * 0.125
        x, z, h, w = math.cos(a) * d, math.sin(a) * d, (4.2 - k * 0.36) * r.uniform(0.88, 1.08), r.uniform(0.3, 0.42)
        lean = Vector((x, 0, z)) * 0.5
        base = Vector((x, 0.25, z))
        up = Vector((0, 1, 0))
        path = [base, base + lean * 0.25 + up * h * 0.3, base + lean * 0.6 + up * h * 0.66, base + lean * 0.9 + up * h * 0.92, base + lean + up * h,
                base + lean + up * (h + 0.07), base + lean * 0.98 + up * (h - 0.05), base + lean * 0.9 + up * h * 0.86]
        m.tube(path[:6], [w * 0.7, w * 0.98, w * 0.88, w * 1.05, w * 1.32, w * 1.2], "coral_purple", 11, jitter=0.05, axis=lean * 0.6 + up * h, caps=False)
        m.tube(path[5:], [w * 1.2, w * 0.86, w * 0.6], "sponge_in", 11, axis=lean * 0.6 + up * h)
    for k in range(9):
        a = k / 9 * math.tau
        p = Vector((math.cos(a) * 1.25, 0.42, math.sin(a) * 1.05))
        d = Vector((math.cos(a) * 0.35, 1, math.sin(a) * 0.35)).normalized()
        h = r.uniform(0.4, 0.9)
        m.tube([p, p + d * h * 0.6, p + d * h, p + d * (h + 0.07)], [0.12, 0.11, 0.14, 0.06], "coral_orange", 6)
    m.finish(view=(0.4, 0.45, -1.2))


def kelp():
    """Куст водорослей высотой около 9: волнистые ленты с пузырьками у стебля. Качаются на клиенте."""
    m = Deco("kelp", 512, 35, 0.01)
    r = m.rng
    m.boulder((0, 0.02, 0), (0.95, 0.45, 0.85), "reef", 2, 5)
    for k in range(11):
        a, h = k * 2.4, 9.0 * (1 - 0.05 * k) * r.uniform(0.82, 1.0)
        x, z, lean, ph = math.cos(a) * 0.32, math.sin(a) * 0.32, r.uniform(0.5, 1.7), r.uniform(0, 6)
        pts, widths = [], []
        for i in range(12):
            t = i / 11
            w = math.sin(t * 6 + ph) * 0.42 * t
            pts.append((x + math.cos(a) * lean * t + math.sin(a) * w, 0.1 + h * t, z + math.sin(a) * lean * t - math.cos(a) * w))
            widths.append(0.95 * math.sin((t * 0.86 + 0.12) * math.pi) ** 0.6 * (1 + 0.24 * math.sin(i * 2.6 + ph)) + 0.03)
        m.strip(pts, widths, (math.cos(a), 0.05, math.sin(a)), "weed", cup=0.16)
        for i in (3, 5, 7) if k % 3 == 0 else ():  # пузырьки, на них водоросль держится
            m.blob(Vector(pts[i]) + Vector((math.cos(a) * 0.12, 0, math.sin(a) * 0.12)), (0.15, 0.2, 0.15), "bulb", 1)
    m.tuft((0.35, 0.25, -0.4), "weed_red", 6, 2.4, 0.26)
    m.finish(view=(1, 0.3, -1.2))


ALL = [aquarium_base, aquarium_column, aquarium_rim, aquarium_rim_long, aquarium_sill, aquarium_door, aquarium_ramp, coral_branch, coral_brain, coral_tube, rock, kelp]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
