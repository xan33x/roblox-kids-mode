"""Аквариум 52×20×30 по частям: основание, угловая стойка ×4, обод (длинный и короткий), рама входа;
декор дна. До 23.12.2026 был 30×44×30: высокий и узкий.

Стекло, вода, силовое поле и неоновая рамка остаются деталями из World.luau — модели
закрывают собой только непрозрачные части. Запуск: python art/harbor/aquarium.py [имя …]
"""

import math
import sys

from harborkit import Matrix, Model, Vector


WIDE, DEEP, TALL = 52, 30, 20


def aquarium_base():
    """56×1.5×34, верх y = 1.5: каменные плиты, металлический пояс, решётки фильтров."""
    m = Model("aquarium", "aquarium_base", 1024, seed=21, bevel=0.07)
    r = m.rng
    W, D = WIDE + 4, DEEP + 4
    m.box((0, 0.55, 0), (W - 0.8, 1.1, D - 0.8), "stone")
    nx, nz = 10, 6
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
            n = 5 if long < 40 else 8
            for k in range(n):
                x = -long / 2 + 2.6 + k * (long - 5.2) / (n - 1)
                m.nail(q @ Vector((x, 0.72, s * (out - 0.16))), q @ Vector((0, 0, s)), 0.15, "brass")
            for x in ((-10, 10) if long < 40 else (-19, 19)):  # решётка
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
    """Боковая балка 28.6 (X), центр в нуле: короб, ряд заклёпок, латунная кромка, кронштейны."""
    rim("aquarium_rim", DEEP - 1.4, 23)


def aquarium_rim_long():
    """Такая же балка для широкой стороны, 50.6."""
    rim("aquarium_rim_long", WIDE - 1.4, 25)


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


def branches(m, mat, start, direction, length, radius, depth, spread):
    r = m.rng
    path, d, p = [Vector(start)], Vector(direction).normalized(), Vector(start)
    for _ in range(3):
        d = (d + Vector([r.uniform(-spread, spread) * 0.35 for _ in range(3)]) + Vector((0, 0.12, 0))).normalized()
        p = p + d * length / 3
        path.append(p.copy())
    tips = [radius, radius * 0.86, radius * 0.74, radius * 0.62]
    if depth == 0:
        path.append(p + d * radius * 0.45)
        tips.append(radius * 0.25)
    m.tube(path, tips, mat, 5, caps=True, tip=(1 - (depth + 1) / 3, 1 - depth / 3), jitter=0.06)
    if depth:
        for k in range(3 if depth > 1 else 2):
            nd = d + Vector((r.uniform(-1, 1), r.uniform(0.1, 0.7), r.uniform(-1, 1))) * spread
            branches(m, mat, path[-1] if k else path[2], nd, length * 0.74, radius * 0.66, depth - 1, spread)


def coral_branch():
    """Ветвистый коралл высотой около 4.5. Низ y = 0."""
    m = Model("aquarium", "coral_branch", 512, seed=31, bevel=0.02)
    m.blob((0, 0.05, 0), (1.3, 0.55, 1.2), "rock", 2, 0.35, 1.3, flat_below=0)
    for k in range(5):
        a = k / 5 * math.tau + 0.3
        branches(m, "coral_pink", (math.cos(a) * 0.3, 0.35, math.sin(a) * 0.3), (math.cos(a) * 0.75, 1, math.sin(a) * 0.75), 1.7, 0.3, 2, 0.75)
    m.finish()


def coral_brain():
    """Мозговой коралл на камне, ширина около 4."""
    m = Model("aquarium", "coral_brain", 512, seed=32, bevel=0.02)
    m.blob((0, 0.2, 0), (2.0, 0.7, 1.8), "rock", 3, 0.35, 1.2, flat_below=0)
    m.blob((0.1, 1.1, 0), (1.65, 1.35, 1.5), "coral_brain", 4, 0.1, 0.9)
    m.blob((-1.35, 0.75, 0.9), (0.8, 0.65, 0.75), "coral_brain", 3, 0.1, 1.0)
    m.finish()


def coral_tube():
    """Трубчатые губки разной высоты."""
    m = Model("aquarium", "coral_tube", 512, seed=33, bevel=0.03)
    r = m.rng
    m.blob((0, 0.05, 0), (1.7, 0.5, 1.5), "rock", 2, 0.35, 1.3, flat_below=0)
    for k in range(9):
        a, d = k * 2.4, 0.25 + k * 0.12
        x, z, h, w = math.cos(a) * d, math.sin(a) * d, r.uniform(1.8, 4.4) * (1 - k * 0.055), r.uniform(0.26, 0.42)
        lean = Vector((x, 0, z)) * 0.45
        base = Vector((x, 0.2, z))
        path = [base, base + lean * 0.4 + Vector((0, h * 0.5, 0)), base + lean + Vector((0, h, 0)),
                base + lean + Vector((0, h + 0.08, 0)), base + lean + Vector((0, h - 0.05, 0)), base + lean + Vector((0, h - 0.7, 0))]
        m.tube(path, [w * 0.7, w * 0.92, w * 1.1, w * 0.95, w * 0.72, w * 0.55], "coral_violet", 10, jitter=0.05,
               tip=(0.2, 0.95), axis=lean * 0.6 + Vector((0, h, 0)))
    m.finish()


def rock():
    """Группа камней для дна и берега, ширина около 6."""
    m = Model("aquarium", "rock", 1024, seed=34, bevel=0.08)
    m.blob((0, 0.9, 0), (2.4, 1.9, 1.9), "rock", 3, 0.5, 0.8, flat_below=0)
    m.blob((2.1, 0.5, 0.9), (1.3, 1.0, 1.1), "rock", 3, 0.5, 0.9, flat_below=0)
    m.blob((-1.9, 0.4, 1.1), (1.0, 0.8, 1.1), "rock", 3, 0.5, 0.9, flat_below=0)
    m.blob((1.2, 0.25, -1.7), (0.7, 0.5, 0.6), "rock", 2, 0.4, 1.0, flat_below=0)
    m.finish()


def kelp():
    """Куст водорослей высотой около 9: волнистые ленты, на клиенте качаются целиком."""
    m = Model("aquarium", "kelp", 512, seed=35, bevel=0.01)
    r = m.rng
    m.blob((0, 0.0, 0), (0.7, 0.3, 0.7), "rock", 2, 0.35, 1.3, flat_below=0)
    for k in range(9):
        a, h = k * 2.4, r.uniform(5, 9)
        x, z, lean, ph = math.cos(a) * 0.3, math.sin(a) * 0.3, r.uniform(0.3, 1.3), r.uniform(0, 6)
        pts, widths = [], []
        for i in range(12):
            t = i / 11
            w = math.sin(t * 5 + ph) * 0.32 * t
            pts.append((x + math.cos(a) * lean * t + math.sin(a) * w, 0.1 + h * t, z + math.sin(a) * lean * t - math.cos(a) * w))
            widths.append(0.85 * math.sin((t * 0.86 + 0.12) * math.pi) ** 0.6 * (1 + 0.16 * math.sin(i * 2.6 + ph)) + 0.04)
        m.strip(pts, widths, (math.cos(a), 0.05, math.sin(a)), "kelp", cup=0.1)
    m.finish(view=(1, 0.3, -1.2))


ALL = [aquarium_base, aquarium_column, aquarium_rim, aquarium_rim_long, aquarium_door, coral_branch, coral_brain, coral_tube, rock, kelp]
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-") and a.isidentifier()]
    for build in ALL:
        if not names or build.__name__ in names:
            build()
