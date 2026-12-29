"""Два рисованных персонажа для баннера самолёта: 2D-мультстиль, чёткая обводка, плоские тени.

python3 art/harbor/duo2d.py [dark light]   → art/harbor/banner/duo_<имя>.svg и .png (1520×1520, фон прозрачный)
Картинку из SVG делает Chrome без окна, со своим временным профилем.
"""
import math
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "banner")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
SIZE = 1520
INK = "#16203f"
PEN = 11
count = 0


# ---------- линии ----------
def curve(pts, closed=True):
    """Гладкая линия через точки; точка с третьим числом — острый угол."""
    n = len(pts)
    p = [(q[0], q[1]) for q in pts]
    hard = [len(q) > 2 for q in pts]

    def tangent(i):
        if hard[i] or (not closed and i in (0, n - 1)):
            return None
        a, b = p[(i - 1) % n], p[(i + 1) % n]
        return b[0] - a[0], b[1] - a[1]

    out = f"M{p[0][0]:.1f},{p[0][1]:.1f}"
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        a, b = p[i], p[j]
        far = math.hypot(b[0] - a[0], b[1] - a[1])
        ends = []
        for k, s, at in ((i, 1, a), (j, -1, b)):
            t = tangent(k)
            if t:
                long = math.hypot(*t) or 1
                ends.append((at[0] + s * t[0] / long * far * 0.36, at[1] + s * t[1] / long * far * 0.36))
            else:
                ends.append(None)
        c1 = ends[0] or (a[0] + (b[0] - a[0]) * 0.3, a[1] + (b[1] - a[1]) * 0.3)
        c2 = ends[1] or (b[0] + (a[0] - b[0]) * 0.3, b[1] + (a[1] - b[1]) * 0.3)
        out += f"C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {b[0]:.1f},{b[1]:.1f}"
    return out + ("Z" if closed else "")


def along(pts, n=24):
    """Точки вдоль плавной линии (Катмулл — Ром)."""
    q = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(len(pts) - 1):
        a, b, c, d = q[i:i + 4]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * b[m] + (c[m] - a[m]) * t + (2 * a[m] - 5 * b[m] + 4 * c[m] - d[m]) * t * t + (3 * b[m] - a[m] - 3 * c[m] + d[m]) * t**3) for m in (0, 1)))
    return out + [tuple(pts[-1][:2])]


def tube(pts, widths, start=0.0, end=1.0, shift=0.0, scale=1.0, caps=True):
    """Рукав, штанина, палец, прядь: линия с переменной толщиной."""
    line = along(pts)
    n = len(line)
    left, right = [], []
    for i in range(round(start * (n - 1)), round(end * (n - 1)) + 1):
        t = i / (n - 1) * (len(widths) - 1)
        k = min(int(t), len(widths) - 2) if len(widths) > 1 else 0
        w = widths[k] + (widths[k + 1] - widths[k]) * (t - k) if len(widths) > 1 else widths[0]
        a, b = line[max(i - 1, 0)], line[min(i + 1, n - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
        nx, ny = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
        x, y, h = line[i][0] + nx * shift * w, line[i][1] + ny * shift * w, w / 2 * scale
        left.append((x + nx * h, y + ny * h, h, nx, ny))
        right.append((x - nx * h, y - ny * h, h, nx, ny))
    out = "M" + "L".join(f"{q[0]:.1f},{q[1]:.1f}" for q in left)
    r = left[-1][2]
    out += (f"A{r:.1f},{r:.1f} 0 0 0 " if caps else "L") + f"{right[-1][0]:.1f},{right[-1][1]:.1f}"
    out += "L" + "L".join(f"{q[0]:.1f},{q[1]:.1f}" for q in right[::-1])
    r = left[0][2]
    return out + (f"A{r:.1f},{r:.1f} 0 0 0 {left[0][0]:.1f},{left[0][1]:.1f}" if caps else "") + "Z"


def ring(x, y, rx, ry=None):
    ry = ry or rx
    return f"M{x - rx},{y}a{rx},{ry} 0 1 0 {2 * rx},0a{rx},{ry} 0 1 0 {-2 * rx},0Z"


# ---------- закраска ----------
def fill(d, color, more=""):
    return f'<path d="{d}" fill="{color}" {more}/>'


def pen(d, color=INK, w=PEN, more=""):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" {more}/>'


def form(shapes, color, inside=(), w=PEN):
    """Одна или несколько слитых фигур: заливка, рисунок внутри по контуру, обводка снаружи."""
    global count
    shapes = [shapes] if isinstance(shapes, str) else shapes
    count += 1
    d = " ".join(shapes)
    out = "".join(pen(s, INK, w * 2) for s in shapes)
    out += f'<clipPath id="c{count}">' + "".join(f'<path d="{s}"/>' for s in shapes) + "</clipPath>"
    out += "".join(fill(s, color) + pen(s, color, 1) for s in shapes)
    return out + f'<g clip-path="url(#c{count})">' + "".join(inside) + "</g>" + (pen(d, INK, 3) if len(shapes) == 1 else "")


def group(body, x=0, y=0, turn=0, flip=1, scale=1):
    return f'<g transform="translate({x},{y}) rotate({turn}) scale({flip * scale},{scale})">{"".join(body)}</g>'


# ---------- кисти и сапоги ----------
def hand(kind, skin, dark):
    """Кисть пальцами вверх, запястье в точке (0, 0), большой палец справа."""
    palm = curve([(-38, 14), (-46, -40), (-40, -84), (0, -94), (40, -84), (46, -38), (36, 14)])
    line = lambda *p, w=7: pen(curve(p, False), dark, w)
    if kind == "open":
        out = [palm, tube([(-28, -70), (-46, -122), (-58, -160)], [30, 30, 27]), tube([(-8, -76), (-13, -136), (-15, -182)], [31, 31, 28]), tube([(14, -76), (22, -134), (29, -176)], [31, 31, 28]), tube([(32, -66), (54, -112), (70, -146)], [30, 29, 26]), tube([(26, -14), (72, -42), (96, -80)], [36, 33, 29])]
        return form(out, skin, [line((30, -8), (14, -34), (22, -60))])
    if kind == "victory":
        up = [palm, tube([(-20, -70), (-36, -132), (-50, -188)], [34, 33, 29]), tube([(14, -70), (30, -132), (50, -186)], [34, 33, 29])]
        out = form(up, skin)
        out += form(tube([(38, -74), (42, -50), (28, -34)], [30, 30, 28]), skin, w=8)
        out += form(tube([(12, -72), (17, -46), (4, -28)], [30, 31, 28]), skin, w=8)
        return out + form(tube([(-42, -22), (-22, -46), (12, -44)], [32, 33, 29]), skin, w=8)
    # Кулак: большой палец вверх с лёгким изгибом назад, четыре пальца согнуты к ладони.
    fist = curve([(-46, 14), (-60, -34), (-56, -84), (-16, -104), (44, -104), (68, -72), (62, -20), (42, 14)])
    thumb = curve([(-58, -50), (-54, -100), (-42, -134), (-46, -176), (-34, -208), (-6, -214), (14, -192), (12, -156), (18, -122), (34, -96), (10, -60), (-30, -36)])
    out = form([fist, thumb], skin, [fill(curve([(-70, 0), (0, -10), (70, -2), (70, 40), (-70, 40)]), dark), fill(curve([(14, -230, 1), (-4, -190), (-2, -150), (8, -112), (20, -86, 1), (60, -96, 1), (40, -230, 1)]), dark, 'opacity=".55"'),
                                     line((-34, -142), (-20, -136), (-8, -140), w=6)])
    for y, x, w in ((6, 50, 27), (-22, 60, 30), (-51, 65, 32), (-82, 62, 33)):
        out += form(tube([(x, y), (24, y - 3), (-14 + (y + 82) * 0.06, y + 1)], [w, w, w - 3]), skin, [fill(tube([(x + 6, y + w * 0.42), (24, y + w * 0.38), (-20, y + w * 0.42)], [9, 9, 7]), dark, 'opacity=".7"')], 7)
    return out + pen(curve([(-30, -92), (-38, -58), (-28, -26)], False), dark, 7)


def boot(color, dark, light):
    """Резиновый сапог носком вправо, пятка в точке (0, 0)."""
    d = curve([(-66, -190, 1), (-60, -100), (-66, -30), (-66, 6, 1), (128, 6, 1), (126, -40), (92, -74), (62, -92), (62, -190, 1)])
    out = form(d, color, [fill(curve([(-80, -10), (20, -22), (140, -14), (140, 20), (-80, 20)]), dark), fill(curve([(24, -200, 1), (30, -110), (20, -40), (40, 20, 1), (-90, 20, 1), (-66, -30), (-40, -60), (-34, -200, 1)]), dark, 'opacity="0"'),
                          fill(curve([(-66, -200, 1), (-66, 10, 1), (-34, 10, 1), (-42, -90), (-40, -200, 1)]), dark), pen(curve([(36, -160), (36, -110), (62, -80), (92, -58)], False), light, 13)])
    out += form(curve([(-76, 0, 1), (136, 0, 1), (138, 34, 1), (-76, 34, 1)]), "#ffffff", [fill("M-90,20H150V50H-90Z", "#cfd9ea")])
    return out + form(curve([(-76, -204, 1), (74, -204, 1), (72, -168, 1), (-74, -168, 1)]), "#ffffff", [fill("M-90,-180H90V-160H-90Z", "#cfd9ea")])


# ---------- лица ----------
def eye(x, y, iris, deep, side, tall=1.0, look=0):
    """Глаз: белок, радужка, блики, верхнее веко."""
    white = curve([(x - side * 40, y + 8, 1), (x - side * 22, y - 26 * tall), (x + side * 12, y - 32 * tall), (x + side * 40, y - 6, 1), (x + side * 22, y + 24 * tall), (x - side * 14, y + 27 * tall)])
    inside = [fill(ring(x + look, y - 1, 24, 27), deep), fill(ring(x + look, y + 3, 19, 21), iris), fill(ring(x + look, y, 11, 13), "#0e1428"), fill(ring(x + look - 9, y - 11, 8), "#fff"), fill(ring(x + look + 9, y + 11, 4), "#fff"), fill(f"M{x - 50},{y - 50}H{x + 50}V{y - 20 * tall:.0f}Q{x},{y - 30 * tall:.0f} {x - 50},{y - 14 * tall:.0f}Z", "#b9c8e4", 'opacity=".75"')]
    out = fill(white, "#fff") + form(white, "#fff", inside, 3)
    lid = tube([(x - side * 41, y + 9), (x - side * 23, y - 26 * tall), (x + side * 12, y - 33 * tall), (x + side * 46, y - 10)], [5, 12, 14, 7])
    return out + fill(lid, INK)


def ear(x, skin, dark, side, scale=1.0):
    return group([form(curve([(x, -34), (x + side * 26, -44), (x + side * 38, -10), (x + side * 24, 34), (x, 36)]), skin, [pen(curve([(x + side * 6, -14), (x + side * 22, -20), (x + side * 18, 10)], False), dark, 8)])], x * (1 - scale), 0, 0, 1, scale)


def face_dark():
    skin, dark = "#e9a878", "#cb8155"
    face = curve([(-136, -60), (-134, 26), (-112, 98), (-62, 152), (4, 170), (68, 150), (114, 96), (134, 24), (136, -60), (100, -170), (-100, -170)])
    out = ear(-132, skin, dark, -1) + ear(132, skin, dark, 1)
    out += form(face, skin, [fill(curve([(-150, -200, 1), (150, -200, 1), (150, -50, 1), (100, -72), (40, -62), (-20, -86), (-90, -58), (-150, -40, 1)]), dark), fill(curve([(150, -80, 1), (112, 20), (78, 104), (10, 156), (-60, 158), (0, 200, 1), (160, 200, 1)]), dark),
                             fill(ring(-88, 56, 30, 19), "#ef8a6a", 'opacity=".6"'), fill(ring(98, 56, 26, 19), "#ef7f60", 'opacity=".6"')])
    out += eye(-50, -4, "#2fa36f", "#145c43", -1, 1.0, 7) + eye(66, -4, "#2fa36f", "#145c43", 1, 1.0, 7)
    out += fill(tube([(-104, -50), (-60, -76), (-14, -60)], [9, 20, 15]), INK) + fill(tube([(34, -64), (78, -82), (116, -54)], [15, 20, 8]), INK)
    out += pen(curve([(14, 16), (26, 42), (6, 48)], False), "#a8623c", 8)
    mouth = curve([(-58, 74, 1), (8, 88), (76, 66, 1), (58, 118), (12, 138), (-36, 118)])
    out += form(mouth, "#7a1f2c", [fill(ring(14, 138, 36, 22), "#f0736f"), fill(curve([(-70, 60, 1), (90, 50, 1), (72, 88), (8, 106), (-52, 94)]), "#fff")], 5)
    return out + pen(curve([(-66, 66), (-60, 74), (-60, 82)], False), INK, 7) + pen(curve([(76, 56), (78, 66), (84, 72)], False), INK, 7)


def curls():
    """Пышные чёрные кудри: силуэт из завитков, внутри дуги-блики. Возвращает (сзади, спереди)."""
    base, dark, light = "#2b2d3d", "#1a1b29", "#555b78"
    back = [ring(round(math.cos(math.radians(a)) * 178), round(-66 + math.sin(math.radians(a)) * 186), 62 + 10 * ((i * 7) % 3 - 1)) for i, a in enumerate(range(118, 423, 24))]
    back.append(ring(0, -60, 180, 160))
    spots = [(-150, 40), (-196, -30), (-178, -120), (178, 40), (206, -40), (184, -130), (-150, 90), (160, 92)]
    hind = form(back, base, [fill(curve([(-300, 10, 1), (-190, 60), (190, 60), (300, 10, 1), (300, 200, 1), (-300, 200, 1)]), dark)] + [spiral(x, y, 30, light if y < 20 else "#41465f", i) for i, (x, y) in enumerate(spots)])
    front = [ring(x, y, r) for x, y, r in ((-128, -112, 50), (-92, -156, 58), (-34, -148, 50), (22, -140, 50), (74, -150, 54), (122, -112, 50), (-60, -216, 62), (20, -222, 66), (92, -204, 58), (-142, -66, 32), (140, -66, 32), (-8, -112, 34), (52, -108, 32))]
    marks = [(-128, -118, 26), (-84, -164, 34), (-28, -142, 28), (32, -130, 26), (80, -156, 32), (126, -112, 26), (-60, -226, 34), (18, -232, 38), (92, -214, 32)]
    fore = form(front, base, [spiral(x, y, r, light, i) for i, (x, y, r) in enumerate(marks)])
    return hind, fore


def spiral(x, y, r, color, i):
    """Завиток: дуга, закрученная внутрь."""
    s, a0 = (1 if i % 2 else -1), 200 + (i * 53) % 90
    pts = [(x + math.cos(math.radians(a0 + s * t * 330)) * r * (1 - 0.72 * t), y + math.sin(math.radians(a0 + s * t * 330)) * r * (1 - 0.72 * t)) for t in [k / 9 for k in range(10)]]
    return fill(tube(pts, [5, 10, 9, 4]), color)


def face_light():
    skin, dark = "#fbd3b8", "#eaaa8b"
    face = curve([(-126, -60), (-122, 28), (-98, 104), (-48, 158), (0, 172), (48, 158), (98, 104), (122, 28), (126, -60), (96, -176), (-96, -176)])
    out = ear(-120, skin, dark, -1, 0.84) + ear(120, skin, dark, 1, 0.84)
    out += form(face, skin, [fill(curve([(-150, -200, 1), (150, -200, 1), (150, -60, 1), (108, -92), (50, -124), (-20, -130), (-80, -116), (-112, -70), (-150, -40, 1)]), dark), fill(curve([(150, -80, 1), (104, 20), (72, 104), (16, 156), (-50, 164), (0, 200, 1), (160, 200, 1)]), dark),
                             fill(ring(-80, 58, 27, 16), "#f79c88", 'opacity=".32"'), fill(ring(80, 58, 25, 16), "#f08f7a", 'opacity=".32"')])
    out += eye(-60, 0, "#7fa9c4", "#3d617f", -1, 0.84, -5) + eye(52, 0, "#7fa9c4", "#3d617f", 1, 0.84, -5)
    out += fill(tube([(-108, -42), (-66, -60), (-22, -48)], [8, 17, 14]), "#8a6236") + fill(tube([(16, -50), (60, -64), (102, -44)], [14, 17, 7]), "#8a6236")
    out += pen(curve([(-10, 14), (-20, 46), (2, 52)], False), "#cf8468", 8)
    out += form(curve([(-44, 92, 1), (0, 100), (56, 80, 1), (34, 112), (4, 120), (-24, 112)]), "#fff", [fill("M-60,110H70V130H-60Z", "#c9d6ea")], 5)
    out += pen(curve([(-50, 88), (0, 100), (62, 74)], False), INK, 8)
    return out + pen(curve([(-10, 138), (6, 141), (20, 136)], False), "#dd9077", 7)


def quiff():
    """Светлая укладка по фото: пробор левее середины, мягкие пряди в обе стороны, кончики у верха ушей."""
    base, dark, light = "#d9ab62", "#ad7f40", "#f6dc9c"
    strand = lambda p, w, c: fill(tube(p, w), c)
    back = form(curve([(-118, -10), (-148, -90), (-116, -200), (0, -232), (116, -200), (148, -90), (118, -10)]), dark)
    # Левая прядь: короче, уходит за ухо.
    left = curve([(-26, -204, 1), (-40, -238), (-92, -238), (-140, -204), (-164, -146), (-164, -84), (-154, -40), (-166, -14, 1), (-132, -20), (-112, -52), (-104, -88), (-84, -124), (-54, -154)])
    out = form(left, base, [
        fill(curve([(-20, -196, 1), (-60, -160), (-96, -120), (-118, -70), (-126, -10, 1), (-90, -10, 1), (-40, -120, 1)]), dark),
        strand([(-36, -210), (-86, -196), (-126, -150), (-142, -84)], [2, 9, 10, 2], dark),
        strand([(-44, -224), (-94, -216), (-136, -170), (-150, -110)], [2, 15, 16, 2], light),
        strand([(-46, -196), (-84, -166), (-112, -124), (-124, -80)], [2, 8, 9, 2], light)])
    # Правая прядь: пышная волна через лоб к уху.
    right = curve([(-34, -196, 1), (-34, -236), (8, -262), (70, -260), (128, -230), (164, -176), (174, -112), (162, -56), (176, -18, 1), (140, -18), (118, -46), (106, -96, 1), (86, -72, 1), (66, -116), (26, -150), (-6, -166)])
    out += form(right, base, [
        fill(curve([(-40, -190, 1), (10, -176), (60, -146), (96, -112), (122, -60), (140, 0, 1), (60, 0, 1), (-20, -120, 1)]), dark),
        fill(curve([(150, -230, 1), (156, -160), (148, -90), (152, -10, 1), (210, -10, 1), (210, -230, 1)]), dark, 'opacity=".6"'),
        strand([(-22, -206), (44, -206), (104, -166), (134, -92)], [2, 11, 12, 2], dark),
        strand([(-14, -230), (54, -240), (118, -200), (150, -126)], [2, 9, 10, 2], dark),
        strand([(-18, -218), (46, -226), (112, -186), (142, -110)], [2, 17, 18, 2], light),
        strand([(-10, -190), (42, -182), (88, -146), (116, -96)], [2, 9, 10, 2], light),
        strand([(0, -246), (58, -252), (112, -226), (146, -182)], [2, 7, 8, 2], light)])
    return back, out


# ---------- персонажи ----------
def sleeve(pts, w, color, dark, bands):
    d = tube(pts, w, caps=False)
    out = [fill(tube(pts, w, shift=0.34, scale=0.5, caps=False), dark)]
    for a, b, c in bands:
        out.append(fill(tube(pts, w, a, b, scale=1.3, caps=False), c))
        out.append(fill(tube(pts, w, a, b, shift=0.34, scale=0.5, caps=False), INK, 'opacity=".2"'))
    return form([d, ring(*pts[0], w[0] / 2)], color, out)


def leg(pts, w):
    return form(tube(pts, w), "#2f5597", [fill(tube(pts, w, shift=-0.32, scale=0.5), "#213f78")])


def dark():
    """Слева: чёрные кудри, жёлтый рыбацкий дождевик, тельняшка, красные сапоги, знак V."""
    yellow, amber, navy, deep = "#ffc629", "#ec9a12", "#2a4a8c", "#1c3468"
    skin, shade = "#e9a878", "#cb8155"
    red = ("#ec4438", "#b9252c", "#ff9a86")
    out = []
    out.append(form(curve([(700, 960, 1), (960, 960, 1), (1000, 1160), (900, 1205), (740, 1210), (560, 1170, 1)]), deep))
    out.append(leg([(872, 960), (880, 1100), (878, 1240)], [140, 124, 104]))
    out.append(group([boot(*red)], 872, 1400, 0, -1))
    out.append(leg([(772, 960), (806, 1100), (912, 1230)], [146, 130, 106]))
    out.append(group([boot(*red)], 1010, 1370, -36))
    out.append(form(tube([(836, 540), (828, 670)], [96, 104]), skin, [fill("M760,540H920V612Q840,650 760,600Z", shade)]))
    hood = form(curve([(676, 660), (712, 596), (780, 574), (836, 610), (900, 574), (968, 598), (996, 664), (920, 700), (740, 700)]), yellow, [fill(curve([(720, 660), (836, 612), (960, 660), (900, 720), (760, 720)]), deep)])
    out.insert(1, hood)
    # Руки: кисть под манжетой.
    out.append(group([hand("open", skin, shade)], 1236, 706, 62, 1, 1.0))
    out.append(sleeve([(948, 712), (1084, 778), (1236, 704)], [124, 122, 116], yellow, amber, [(0.84, 1.0, navy)]))
    out.append(group([hand("victory", skin, shade)], 536, 656, -8, 1, 1.05))
    out.append(sleeve([(712, 716), (574, 850), (536, 646)], [126, 134, 118], yellow, amber, [(0.86, 1.0, navy)]))
    tee = curve([(728, 664, 1), (784, 648), (830, 682), (884, 646), (930, 660, 1), (934, 990, 1), (722, 990, 1)])
    out.append(form(tee, "#ffffff", [pen(curve([(700, 716 + 58 * i), (826, 730 + 58 * i), (960, 712 + 58 * i)], False), navy, 26, 'stroke-linecap="butt"') for i in range(5)] + [fill("M880,640H960V1000H900Z", "#8fa3cc", 'opacity=".45"')]))
    # Полы плаща.
    left = curve([(766, 610, 1), (690, 650), (664, 780), (668, 930), (612, 1080), (520, 1196, 1), (590, 1200), (668, 1178, 1), (740, 1080), (768, 960), (752, 820), (762, 700), (792, 650, 1)])
    inner = [(792, 640), (762, 700), (752, 820), (768, 960), (740, 1080), (664, 1190)]
    out.append(form(left, yellow, [fill(curve([(700, 760, 1), (716, 900), (690, 1040), (600, 1210, 1), (700, 1210, 1), (790, 1000), (780, 800)]), amber), pen(curve(inner, False), navy, 54), pen(curve([(505, 1196), (590, 1206), (680, 1180)], False), navy, 56)]))
    right = curve([(888, 606, 1), (968, 648), (990, 780), (994, 960), (1012, 1184, 1), (950, 1204), (900, 1196, 1), (908, 1000), (900, 820), (894, 700), (868, 650, 1)])
    out.append(form(right, yellow, [fill(curve([(1020, 700, 1), (966, 800), (964, 1000), (980, 1220, 1), (1040, 1220, 1)]), amber), pen(curve([(866, 640), (894, 700), (900, 820), (908, 1000), (900, 1200)], False), navy, 54), pen(curve([(890, 1198), (950, 1206), (1020, 1184)], False), navy, 56)]))
    for y in (756, 846, 936):
        out.append(form(ring(722 - (y - 756) * 0.02, y, 13), "#fff", w=6))
    out.append(form(curve([(934, 930, 1), (986, 926, 1), (990, 1020, 1), (936, 1024, 1)]), yellow, [fill("M960,900H1000V1040H960Z", amber)], 7) + form(curve([(928, 914, 1), (988, 910, 1), (988, 944, 1), (928, 948, 1)]), navy, w=7))
    hind, fore = curls()
    head = group([face_dark(), fore], 850, 420, 6, 1, 1.06)
    out.insert(0, group([hind], 850, 420, 6, 1, 1.06))
    return out + [head]


def light():
    """Справа: короткая светлая стрижка по фото владельца, белая ветровка, коралловая футболка с якорем, большой палец вверх."""
    white, grey, coral, brick, navy = "#ffffff", "#c9d6ea", "#f9603c", "#cf3d24", "#2a4a8c"
    skin, shade = "#fbd3b8", "#eaaa8b"
    sun = ("#ffc629", "#ec9a12", "#fff0ae")
    out = []
    out.append(form(curve([(536, 660), (566, 598), (632, 572), (690, 610), (752, 572), (818, 598), (850, 660), (780, 700), (600, 700)]), white, [fill(curve([(570, 660), (690, 612), (820, 660), (760, 720), (620, 720)]), brick)]))
    out.append(form("M560,900H860V1010H560Z", brick))
    out.append(leg([(626, 960), (566, 1100), (548, 1200)], [148, 130, 100]))
    out.append(group([boot(*sun)], 498, 1350, 16, -1))
    out.append(leg([(768, 960), (786, 1110), (790, 1240)], [146, 128, 106]))
    out.append(group([boot(*sun)], 792, 1400, 0, 1))
    out.append(form(tube([(688, 540), (694, 670)], [90, 98]), skin, [fill("M620,540H780V606Q700,650 620,604Z", shade)]))
    stripes = [(0.88, 1.0, coral), (0.79, 0.835, coral), (0.73, 0.755, navy)]
    out.append(group([hand("open", skin, shade)], 288, 706, -62, -1, 1.0))
    out.append(sleeve([(574, 712), (438, 778), (288, 704)], [122, 120, 114], white, grey, stripes))
    out.append(group([hand("thumb", skin, shade)], 1060, 634, 10, 1, 1.16))
    out.append(sleeve([(806, 714), (960, 850), (1046, 660)], [124, 128, 114], white, grey, stripes))
    tee = curve([(588, 664, 1), (644, 648), (692, 680), (742, 646), (800, 660, 1), (806, 990, 1), (584, 990, 1)])
    anchor = pen("M694,756V880M660,790H728M632,836Q640,888 694,890Q748,888 756,836", "#fff", 17) + pen(ring(694, 736, 18), "#fff", 13)
    out.append(form(tee, coral, [fill("M750,640H830V1000H770Z", brick), anchor]))
    left = curve([(630, 608, 1), (556, 648), (528, 780), (530, 900), (516, 1012, 1), (580, 1028), (626, 1020, 1), (630, 900), (618, 780), (626, 700), (652, 650, 1)])
    out.append(form(left, white, [fill(curve([(570, 760, 1), (586, 880), (570, 1040, 1), (660, 1040, 1), (650, 760)]), grey), pen(curve([(650, 640), (626, 700), (618, 780), (630, 900), (624, 1030)], False), coral, 50), pen(curve([(506, 1014), (580, 1030), (636, 1020)], False), coral, 54)]))
    right = curve([(748, 606, 1), (826, 648), (856, 780), (860, 890), (892, 1000, 1), (836, 1026), (770, 1022, 1), (768, 900), (770, 780), (758, 700), (732, 650, 1)])
    out.append(form(right, white, [fill(curve([(900, 700, 1), (826, 800), (820, 900), (840, 1040, 1), (930, 1040, 1)]), grey), pen(curve([(730, 640), (758, 700), (770, 780), (768, 900), (770, 1030)], False), coral, 50), pen(curve([(760, 1024), (836, 1030), (904, 998)], False), coral, 54)]))
    out.append(pen("M572,900L590,964", INK, 22) + pen("M572,900L590,964", coral, 10) + pen("M826,896L812,960", INK, 22) + pen("M826,896L812,960", coral, 10))
    for x, y in ((644, 690), (742, 690)):
        out.append(pen(f"M{x},{y}V{y + 86}", INK, 18) + pen(f"M{x},{y}V{y + 86}", white, 8) + form(f"M{x - 9},{y + 82}h18v34h-18Z", sun[0], w=6))
    hind, fore = quiff()
    out.insert(1, group([hind], 684, 432, -5, 1, 1.1))
    return out + [group([face_light(), fore], 684, 432, -5, 1, 1.1)]


def save(build):
    name = build.__name__
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">{"".join(build())}</svg>'
    base = os.path.join(OUT, f"duo_{name}")
    with open(base + ".svg", "w") as f:
        f.write(svg)
    with tempfile.TemporaryDirectory() as tmp:
        page = os.path.join(tmp, "p.html")
        with open(page, "w") as f:
            f.write(f"<style>body{{margin:0;background:transparent}}svg{{display:block}}</style>{svg}")
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars", "--force-device-scale-factor=1", f"--user-data-dir={tmp}/u", "--default-background-color=00000000", f"--window-size={SIZE},{SIZE}", f"--screenshot={base}.png", "file://" + page], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
    print("НАРИСОВАНО", name, flush=True)


if __name__ == "__main__":
    for build in (dark, light):
        if not sys.argv[1:] or build.__name__ in sys.argv[1:]:
            save(build)
