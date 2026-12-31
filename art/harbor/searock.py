"""Листы камня и дна для первых двух биомов погружения: одни на все стены, уступы и гнёзда.

/opt/homebrew/bin/blender -b --factory-startup -P art/harbor/searock.py [-- rock_pier turf_pier rock_reef turf_reef card]

Лист 2048 точек на 20 студов — около 100 точек на студ, в восемь раз плотнее прежних стен. Края сшиты,
сетки (reefkit.py) кладут его в мировых координатах, поэтому шва между деталями не видно.
rock_* — отвесный камень, V идёт вверх; turf_* — верх уступов: песок, дёрн, ракушки.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import sheets
from sheets import HERE, N, OUT, Sheet, blur, fbm, rgb, step, value_noise

TAU = math.tau
YY, XX = np.meshgrid(np.arange(N, dtype=np.float32) + 0.5, np.arange(N, dtype=np.float32) + 0.5, indexing="ij")


def voronoi(rng, nx, ny, wx=0.0, wy=0.0, jitter=0.9):
    """Клетки без шва: расстояния до ближайшей и второй точки (в долях клетки), номер, сдвиг от точки."""
    px, py = rng.random((ny, nx)).astype(np.float32), rng.random((ny, nx)).astype(np.float32)
    px, py = 0.5 + (px - 0.5) * jitter, 0.5 + (py - 0.5) * jitter
    u, v = ((XX + wx) / N * nx).astype(np.float32), ((YY + wy) / N * ny).astype(np.float32)
    iu, iv = np.floor(u).astype(np.int32), np.floor(v).astype(np.int32)
    f1 = np.full((N, N), 9, np.float32)
    f2, best = f1.copy(), np.zeros((N, N), np.int32)
    ox, oy = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = (iu + dx) % nx, (iv + dy) % ny
            ax, ay = u - iu - dx - px[cy, cx], v - iv - dy - py[cy, cx]
            d = np.sqrt(ax * ax + ay * ay)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            best, ox, oy = np.where(near, cy * nx + cx, best), np.where(near, ax, ox), np.where(near, ay, oy)
            f1 = np.where(near, d, f1)
    return f1, f2, best, ox, oy


def paint(s, a, color):
    a = np.clip(a, 0, 1)[..., None]
    s.c = s.c * (1 - a) + np.asarray(color, np.float32) * a


def ramp(t, stops):
    """Цвет по числу 0…1: stops — [(место, цвет)]."""
    out = np.zeros(t.shape + (3,), np.float32)
    xs = [q[0] for q in stops]
    for k in range(3):
        out[..., k] = np.interp(t, xs, [q[1][k] for q in stops])
    return out


# --- Мелочи поверх камня ----------------------------------------------------------------


def shade(s, ix, d, wide, power=0.5):
    """Мягкая тень вокруг детали: d — расстояние от её края наружу."""
    s.c[ix] *= (1 - power * np.exp(-(np.maximum(d, 0) / wide) ** 2) * (d > 0))[..., None]


def lay(s, ix, a, h, color, rough):
    """Кладёт деталь: a — где она есть, h — высота над камнем, color — цвет точек."""
    base = blur_local(s.h[ix])
    s.h[ix] = s.h[ix] * (1 - a) + (base + h) * a
    s.c[ix] = s.c[ix] * (1 - a[..., None]) + color * a[..., None]
    s.r[ix] = s.r[ix] * (1 - a) + rough * a


def blur_local(q):
    return np.full_like(q, float(np.median(q)))


def barnacle(s, x, y, r, tone):
    ix, gx, gy = s.area(x, y, 2 * r, 2 * r, r * 0.5)
    d, a = np.hypot(gx, gy), np.arctan2(gy, gx)
    k = int(s.rng.integers(6, 9))
    p = s.rng.uniform(0, 6)
    edge = r * (1 + 0.1 * np.cos(a * k + p) + 0.04 * np.cos(a * 3 * k))
    q = d / edge
    on = step(1.03, 0.95, q)
    rim = 0.42
    h = np.where(q > rim, (1 - q) / (1 - rim), (q / rim) ** 2 * 1.0 - 0.25) * r * 0.75
    rib = 0.5 + 0.5 * np.cos(a * k * 2 + p)
    c = tone * (0.72 + 0.34 * np.clip(1.1 - q, 0, 1) + 0.1 * rib)[..., None]
    c = np.where((q < rim * 0.86)[..., None], rgb(48, 40, 46), c)
    beak = (np.abs(np.sin(a + p)) < 0.22) & (q < rim * 0.7)
    c = np.where(beak[..., None], rgb(196, 176, 164), c)
    shade(s, ix, d - edge, r * 0.35, 0.55)
    lay(s, ix, on, h + rib * r * 0.07 * (q > rim), c, 0.7)


def limpet(s, x, y, r, tone):
    ix, gx, gy = s.area(x, y, 2 * r, 2 * r, r * 0.5)
    d, a = np.hypot(gx, gy * 1.15), np.arctan2(gy, gx)
    k = int(s.rng.integers(14, 22))
    q = d / (r * (1 + 0.04 * np.cos(a * k)))
    rib, ring = np.cos(a * k), np.sin(q * 17)
    c = tone * (0.7 + 0.36 * (1 - np.clip(q, 0, 1)) + 0.12 * rib + 0.07 * ring)[..., None]
    c = np.where((q < 0.16)[..., None], rgb(250, 240, 222), c)
    shade(s, ix, d - r, r * 0.35, 0.55)
    lay(s, ix, step(1.03, 0.95, q), (1 - np.clip(q, 0, 1) ** 1.6) * r * 0.55 + rib * r * 0.03 * q, c, 0.5)


def fan(s, x, y, r, turn, tone, edge):
    """Створка гребешка: веер рёбер."""
    ix, gx, gy = s.area(x, y, 2.4 * r, 2.4 * r, 8)
    ca, sa = math.cos(turn), math.sin(turn)
    u, v = gx * ca + gy * sa, -gx * sa + gy * ca + r * 0.72
    d, a = np.hypot(u, v), np.arctan2(u, v)
    k = 9
    far = r * 1.62 * (1 - 0.16 * (a / 1.05) ** 2) + r * 0.05 * np.cos(a * k * 2.85)
    side = (1.05 - np.abs(a)) * d
    out = np.maximum(d - far, -side)
    q = np.clip(d / far, 0, 1)
    rib = 0.5 + 0.5 * np.cos(a * k * 2.85)
    band = 0.5 + 0.5 * np.sin(q * 15)
    c = (tone * (1 - q)[..., None] + edge * q[..., None]) * (0.74 + 0.2 * rib + 0.12 * band)[..., None]
    shade(s, ix, out, r * 0.28, 0.6)
    lay(s, ix, step(1.2, -0.6, out), np.sqrt(np.clip(1 - (q * 1.7 - 0.8) ** 2 * 0.55, 0, 1)) * r * 0.42 + rib * r * 0.07, c, 0.35)


def mussel(s, x, y, r, turn):
    ix, gx, gy = s.area(x, y, 2.4 * r, 2.4 * r, 6)
    ca, sa = math.cos(turn), math.sin(turn)
    u, v = gx * ca + gy * sa, -gx * sa + gy * ca
    wide = 0.46 * r * np.clip(1.15 + 0.35 * v / r, 0.3, 1.5)
    q = np.hypot(u / wide, v / r)
    ring = 0.5 + 0.5 * np.sin(np.hypot(u, v + r * 0.8) * 34 / r)
    c = rgb(38, 46, 84) * (0.7 + 0.5 * ring)[..., None] + rgb(116, 132, 178) * (np.exp(-((u / wide + 0.35) / 0.2) ** 2) * 0.55)[..., None]
    shade(s, ix, (q - 1) * r * 0.5, r * 0.25, 0.6)
    lay(s, ix, step(1.04, 0.94, q), np.sqrt(np.clip(1 - q * q, 0, 1)) * r * 0.5 + ring * 0.6, c, 0.22)


def star(s, x, y, r, turn, tone, dots):
    ix, gx, gy = s.area(x, y, 2.2 * r, 2.2 * r, 8)
    d, a = np.hypot(gx, gy), np.arctan2(gy, gx) + turn
    a = (a + math.pi / 5) % (TAU / 5) - math.pi / 5  # один луч
    along, across = d * np.cos(a), np.abs(d * np.sin(a))
    wide = r * (0.31 - 0.25 * np.clip(along / r, 0, 1.1)) + r * 0.03
    out = np.maximum(across - wide, along - r)
    k = np.clip(-out / (r * 0.2), 0, 1)
    c = tone * (0.72 + 0.4 * k)[..., None]
    seam = np.exp(-(across / (r * 0.035)) ** 2)
    bead = step(0.2, 0.6, np.cos(along * TAU / (r * 0.11))) * seam
    mesh = step(0.55, 0.9, np.cos(along * TAU / (r * 0.12)) * np.cos((across - r * 0.03) * TAU / (r * 0.12)))
    c = c * (1 - 0.8 * (bead + mesh * 0.6)[..., None].clip(0, 1)) + dots * 0.8 * (bead + mesh * 0.6)[..., None].clip(0, 1)
    shade(s, ix, out, r * 0.13, 0.6)
    lay(s, ix, step(1.0, -0.8, out), np.sqrt(k) * r * 0.2 + (bead + mesh) * 1.6, c, 0.55)


def bloom(s, x, y, r, tone, tip, heart):
    """Маленькая актиния сверху: два венца щупалец."""
    ix, gx, gy = s.area(x, y, 2.3 * r, 2.3 * r, 8)
    d, a = np.hypot(gx, gy), np.arctan2(gy, gx)
    c, h, on = np.zeros(d.shape + (3,), np.float32), np.zeros_like(d), np.zeros_like(d)
    for row, (far, k) in enumerate(((1.0, 18), (0.72, 13), (0.45, 9))):
        p = s.rng.uniform(0, 6)
        w = np.abs(np.sin((a + 0.25 * np.sin(d / r * 3 + p) + p) * k / 2))
        lim = far * r * (0.9 + 0.12 * np.sin(np.floor((a + p) * k / TAU) * 5.1))
        finger = step(0.95, 0.75, w) * step(lim + 1, lim - 2, d)
        q = np.clip(d / lim, 0, 1)
        col = tone * (0.55 + 0.5 * q)[..., None] * (1 - step(0.72, 0.95, q))[..., None] + tip * step(0.72, 0.95, q)[..., None]
        col = col * (1.05 - 0.45 * w)[..., None]
        c = c * (1 - finger[..., None]) + col * finger[..., None]
        h = np.where(finger > 0.4, r * (0.14 + 0.13 * row) + (1 - w) * r * 0.12, h)
        on = np.maximum(on, finger)
    core = step(0.24 * r, 0.18 * r, d)
    c = c * (1 - core[..., None]) + heart * (0.6 + 0.5 * step(0.05 * r, 0.16 * r, d))[..., None] * core[..., None]
    h = np.where(core > 0.5, r * 0.36, h)
    shade(s, ix, d - r, r * 0.25, 0.45)
    s.c[ix] *= (1 - 0.6 * (d < r) * (1 - on))[..., None]
    lay(s, ix, np.maximum(on, core), h, c, 0.4)


def blade(s, x, y, long, wide, turn, bend, root, tip, lift=3.0):
    """Травинка: дуга, что сужается к кончику."""
    size = long * 1.15
    ix, gx, gy = s.area(x, y, 2 * size, 2 * size, 2)
    ca, sa = math.cos(turn), math.sin(turn)
    u, v = gx * ca + gy * sa, -gx * sa + gy * ca
    t = np.clip(v / long, 0, 1)
    mid = bend * long * t * t
    w = wide * (1 - t) ** 0.6 * (0.55 + 0.45 * np.minimum(1, t * 5)) + 0.35
    out = np.abs(u - mid) - w
    on = step(0.8, -0.6, out) * (v > 0) * (v < long)
    s.c[ix] *= (1 - 0.3 * np.exp(-(np.maximum(out, 0) / 3) ** 2) * (v > 0) * (v < long))[..., None]
    vein = np.exp(-((u - mid) / (w * 0.28)) ** 2)
    c = root * (1 - t)[..., None] + tip * t[..., None]
    c = c * (0.86 + 0.24 * vein + 0.12 * np.sign(u - mid) * (1 - vein))[..., None]
    s.h[ix] += on * (lift * (0.4 + t) + vein * 1.2)
    s.c[ix] = s.c[ix] * (1 - on[..., None]) + c * on[..., None]
    s.r[ix] = s.r[ix] * (1 - on) + 0.5 * on


def tuft(s, x, y, size, pal, count=14, up=math.pi, open_=0.9):
    r = s.rng
    for _ in range(count):
        root, tip = pal[int(r.integers(len(pal)))]
        k = r.uniform(0.75, 1.15)
        blade(s, x + r.normal() * size * 0.16, y + r.normal() * size * 0.1, size * r.uniform(0.55, 1.1), size * r.uniform(0.035, 0.065),
              up + r.uniform(-open_, open_), r.uniform(-0.35, 0.35), root * k, tip * k)


def pebble(s, x, y, r, tone):
    ix, gx, gy = s.area(x, y, 2.4 * r, 2.4 * r, 5)
    a = np.arctan2(gy, gx)
    p, q0 = s.rng.uniform(0, 6), s.rng.uniform(0.7, 1)
    d = np.hypot(gx, gy / q0) / (1 + 0.1 * np.cos(a * 2 + p) + 0.06 * np.cos(a * 3 + p * 2))
    q = np.clip(d / r, 0, 1)
    band = np.exp(-(((gx * math.cos(p) + gy * math.sin(p)) / r - 0.2) / 0.09) ** 2) * (p > 3.6)
    c = tone * (0.75 + 0.3 * np.sqrt(1 - q * q) - 0.1 * gx / r)[..., None]
    c = c * (1 - 0.55 * band[..., None]) + rgb(244, 238, 226) * 0.55 * band[..., None]
    shade(s, ix, d - r, r * 0.35, 0.55)
    lay(s, ix, step(r + 0.8, r - 0.8, d), np.sqrt(1 - q * q) * r * 0.55, c, 0.45)


def clusters(rng, groups, per, spread):
    """Точки горстками."""
    for _ in range(groups):
        cx, cy = rng.uniform(0, N, 2)
        for _ in range(int(rng.integers(per // 2, per + 1))):
            yield cx + rng.normal() * spread, cy + rng.normal() * spread * 0.7


def finish(s, name, crack=0.7, edge=0.3, bump=0.55):
    """Тени в щелях и свет на кромках из высоты: три радиуса — крупная форма, камень, мелочь."""
    fine, mid, wide = blur(s.h, 1.6), blur(s.h, 7), blur(s.h, 34)
    dent = np.clip((mid - fine) / 5, 0, 1) * 0.6 + np.clip((wide - mid) / 16, 0, 1) * 0.7
    top = np.clip((fine - mid) / 5, 0, 1)
    s.c *= (1 - crack * np.clip(dent, 0, 0.95))[..., None]
    s.c = s.c * (1 - 0.35 * dent[..., None]) + s.c * rgb(150, 176, 226) * 0.35 * dent[..., None]
    s.c = s.c + (np.minimum(s.c * 1.5, 1) - s.c) * edge * top[..., None]
    s.r = np.clip(s.r, 0.12, 0.95)
    s.save(name, bump)


# --- Камень мелководья --------------------------------------------------------------------


def stones(s, big=(5, 11), small=(16, 34), layers=9):
    """Слоистый камень: пласты, глыбы с наклоном граней, трещины, выбоины. Возвращает маски."""
    r = s.rng
    warp = (fbm(r, 3, 5) - 0.5) * N
    wob = (fbm(r, 14, 4) - 0.5) * 60
    f1, f2, cell, ox, oy = voronoi(r, big[0], big[1], warp * 0.16 + wob, warp * 0.1 + wob * 0.6)
    tilt = r.normal(0, 1, (big[0] * big[1], 3)).astype(np.float32)
    s.h += (ox * tilt[cell, 0] * 34 + oy * tilt[cell, 1] * 26 + tilt[cell, 2] * 16)
    gap = f2 - f1
    jag = 1 + 1.6 * (fbm(r, 70, 4, 0.7) - 0.5)  # трещина то тоньше, то шире
    s.h -= 44 * np.exp(-(gap / (0.026 * jag)) ** 2) + 9 * np.exp(-(gap / 0.1) ** 2)
    g1, g2, chip, px, py = voronoi(r, small[0], small[1], warp * 0.16 + wob * 1.6, warp * 0.1 + wob)
    lean = r.normal(0, 1, (small[0] * small[1], 3)).astype(np.float32)
    s.h += (px * lean[chip, 0] * 13 + py * lean[chip, 1] * 10 + lean[chip, 2] * 4)
    rift = g2 - g1
    some = step(0.42, 0.6, fbm(r, 5, 3))
    s.h -= 13 * np.exp(-(rift / (0.034 * jag)) ** 2) * (0.25 + 0.75 * some)
    t1, t2, _, _, _ = voronoi(r, big[0] * 9, big[1] * 6, warp * 0.16 + wob * 2, wob)
    hair = np.exp(-((t2 - t1) / 0.045) ** 2) * step(0.5, 0.62, fbm(r, 9, 4))  # волосяные трещинки
    s.h -= 6 * hair
    # Пласты: ступенька наружу, под ней тень.
    w = YY / N * layers + (warp * 0.16 + wob * 0.5) / N * layers * 1.4
    row = np.floor(w).astype(int) % layers
    f = w - np.floor(w)
    hard = r.uniform(0.35, 1.0, layers).astype(np.float32)[row]
    s.h += 30 * hard * step(0.0, 0.1, f) * (1 - f) ** 0.7
    thin = 0.5 + 0.5 * np.sin(w * TAU * 5 + (fbm(r, 20, 3) - 0.5) * 9)
    s.h += thin * 3.2 * step(0.3, 0.7, fbm(r, 6, 3))
    grain, rough = fbm(r, 180, 4, 0.7), fbm(r, 40, 5, 0.65)
    s.h += (grain - 0.5) * 7 + (rough - 0.5) * 20
    hole, _, who, _, _ = voronoi(r, 96, 96)
    pits = step(0.3, 0.16, hole / (0.4 + 0.9 * r.random(96 * 96).astype(np.float32)[who])) * step(0.54, 0.64, fbm(r, 9, 4))
    s.h -= pits * 8
    return dict(cell=cell, chip=chip, row=row, f=f, gap=gap, rift=rift, thin=thin, grain=grain, rough=rough, pits=pits, hair=hair, gap2=np.exp(-(gap / (0.02 * jag)) ** 2), r=r)


def tint(s, k, stops, tones, spread=0.16):
    r = k["r"]
    t = 0.5 + (r.random(k["cell"].max() + 1)[k["cell"]] - 0.5) * 0.5 + (r.random(k["chip"].max() + 1)[k["chip"]] - 0.5) * 0.3
    t = t + (r.random(k["row"].max() + 1)[k["row"]] - 0.5) * 0.4 + (k["rough"] - 0.5) * 0.9 + (k["grain"] - 0.5) * 0.7 + (k["thin"] - 0.5) * 0.1
    s.c = ramp(np.clip(t, 0, 1), stops)
    for color, freq, lo, hi, power in tones:
        a = step(lo, hi, fbm(r, freq, 6, 0.62)) * power
        paint(s, a, s.c * color * 1.55)
    fine = r.random((N, N)).astype(np.float32)
    speck = (fine + np.roll(fine, 1, 0) + np.roll(fine, 1, 1)) / 3 - 0.5
    s.c *= (1 + 0.42 * speck + 0.34 * (fbm(r, 128, 4, 0.8) - 0.5))[..., None]
    s.c *= (1 - 0.45 * k["pits"] - 0.3 * k["hair"])[..., None].clip(0.2)
    s.c *= (1 - 0.6 * k["gap2"])[..., None]
    s.r[:] = 0.78 + (k["grain"] - 0.5) * 0.3


GREENS = ((rgb(28, 76, 40), rgb(136, 190, 62)), (rgb(38, 92, 46), rgb(182, 214, 84)), (rgb(22, 70, 58), rgb(84, 178, 108)))
REDS = ((rgb(96, 24, 44), rgb(226, 86, 92)), (rgb(110, 40, 30), rgb(240, 132, 88)))


def rock_pier():
    s = Sheet(11, (0.6, 0.5, 0.4), 0.78)
    k = stones(s)
    r = s.rng
    tint(s, k, [(0.0, rgb(112, 84, 70)), (0.25, rgb(164, 122, 90)), (0.5, rgb(206, 164, 116)), (0.75, rgb(234, 202, 150)), (1.0, rgb(254, 236, 196))],
         [(rgb(206, 140, 104), 4, 0.52, 0.68, 0.5), (rgb(150, 168, 190), 5, 0.55, 0.7, 0.5), (rgb(220, 176, 90), 9, 0.56, 0.7, 0.5)])
    # Розовая известковая корка и зелёный налёт на полках пластов.
    crust = step(0.585, 0.605, fbm(r, 9, 6, 0.6)) * step(0.45, 0.55, fbm(r, 30, 3))
    paint(s, crust * 0.8, rgb(216, 118, 132) * (0.8 + 0.4 * k["grain"])[..., None])
    s.h += crust * 3
    shelf = np.exp(-(k["f"] / 0.16) ** 2)
    film = np.clip(shelf * 1.1 + step(0.5, 0.68, fbm(r, 6, 6, 0.6)) * 0.9, 0, 1) * step(0.36, 0.56, fbm(r, 26, 5, 0.66))
    green = ramp(np.clip(fbm(r, 90, 4, 0.7) * 1.5 - 0.25, 0, 1), [(0, rgb(38, 78, 42)), (0.5, rgb(92, 142, 58)), (1, rgb(180, 206, 96))])
    s.c = s.c * (1 - 0.82 * film[..., None]) + green * 0.82 * film[..., None]
    s.h += film * (fbm(r, 200, 3, 0.8) - 0.3) * 9
    for x, y in clusters(r, 26, 7, 34):
        pebble(s, x, y, r.uniform(7, 15), (rgb(190, 176, 160), rgb(150, 120, 104), rgb(226, 206, 176))[int(r.integers(3))])
    for x, y in clusters(r, 30, 14, 30):
        barnacle(s, x, y, r.uniform(7, 17), rgb(236, 226, 206) * r.uniform(0.85, 1.05))
    for x, y in clusters(r, 12, 10, 30):
        mussel(s, x, y, r.uniform(16, 27), r.uniform(-1.2, 1.2))
    for x, y in clusters(r, 20, 3, 60):
        limpet(s, x, y, r.uniform(15, 26), (rgb(226, 190, 140), rgb(196, 150, 128), rgb(214, 208, 190))[int(r.integers(3))])
    for _ in range(80):
        tuft(s, *r.uniform(0, N, 2), r.uniform(40, 84), GREENS if r.random() < 0.8 else REDS, 13)
    for _ in range(9):
        fan(s, *r.uniform(0, N, 2), r.uniform(26, 38), r.uniform(-0.8, 0.8), *((rgb(255, 214, 196), rgb(238, 120, 118)), (rgb(255, 236, 200), rgb(240, 164, 76)), (rgb(236, 224, 255), rgb(150, 116, 214)))[int(r.integers(3))])
    for q in range(8):
        star(s, *r.uniform(0, N, 2), r.uniform(44, 66), r.uniform(0, 6), *((rgb(236, 104, 44), rgb(255, 214, 140)), (rgb(150, 72, 176), rgb(244, 190, 255)), (rgb(222, 58, 74), rgb(255, 206, 190)))[q % 3])
    for q in range(16):
        bloom(s, *r.uniform(0, N, 2), r.uniform(26, 44), *((rgb(236, 92, 140), rgb(255, 222, 232), rgb(255, 214, 90)), (rgb(76, 176, 170), rgb(226, 255, 240), rgb(240, 120, 160)), (rgb(250, 156, 60), rgb(255, 244, 190), rgb(180, 60, 90)))[q % 3])
    finish(s, "rock_pier", 0.5, 0.34)


def dune(s, stops, ripple=26, high=9.0):
    """Песок с рябью: песчинки, крупинки ракушек."""
    r = s.rng
    warp = (fbm(r, 4, 4) - 0.5) * 420 + (fbm(r, 18, 3) - 0.5) * 60
    wave = 0.5 + 0.5 * np.sin((YY + warp + 0.4 * (value_noise(r, 3) - 0.5) * N) / N * TAU * ripple)
    calm = step(0.35, 0.6, fbm(r, 3, 3))
    s.h += wave ** 1.4 * high * calm + fbm(r, 5, 5) * 40
    grain = r.random((N, N)).astype(np.float32)
    grain = (grain + np.roll(grain, 1, 0) + np.roll(grain, 1, 1) + np.roll(np.roll(grain, 1, 0), 1, 1)) / 4
    t = np.clip(0.5 + (wave - 0.5) * 0.35 * calm + (grain - 0.5) * 0.9 + (fbm(r, 6, 6) - 0.5) * 1.3, 0, 1)
    s.c = ramp(t, stops)
    s.h += (grain - 0.5) * 2.4
    bits = r.random((N // 4, N // 4)).repeat(4, 0).repeat(4, 1)
    paint(s, (bits > 0.994) * 0.8, rgb(255, 246, 230))
    paint(s, (bits < 0.005) * 0.6, rgb(120, 82, 74))
    s.r[:] = 0.86


def turf_pier():
    s = Sheet(12, (0.8, 0.7, 0.5), 0.85)
    r = s.rng
    dune(s, [(0, rgb(178, 138, 88)), (0.4, rgb(224, 188, 126)), (0.7, rgb(246, 218, 158)), (1, rgb(255, 242, 204))])
    # Дёрн из коротких водорослей: островами, края рваные.
    isle = fbm(r, 5, 6, 0.6)
    lawn = step(0.47, 0.53, isle)
    fuzz = fbm(r, 220, 3, 0.8)
    green = ramp(np.clip(fbm(r, 60, 5, 0.7) * 1.7 - 0.35, 0, 1), [(0, rgb(34, 78, 42)), (0.45, rgb(84, 138, 56)), (0.75, rgb(146, 186, 72)), (1, rgb(206, 222, 112))])
    s.c = s.c * (1 - lawn[..., None]) + green * lawn[..., None]
    s.h += lawn * (10 + fuzz * 16)
    for _ in range(2600):
        x, y = r.uniform(0, N, 2)
        q = isle[int(y) % N, int(x) % N]
        if q > 0.465:
            root, tip = GREENS[int(r.integers(3))]
            blade(s, x, y, r.uniform(16, 40), r.uniform(1.6, 3.0), r.uniform(0, TAU), r.uniform(-0.5, 0.5), root * 1.1, tip * r.uniform(0.85, 1.15), 2.0)
    for x, y in clusters(r, 46, 8, 46):
        pebble(s, x, y, r.uniform(7, 20), (rgb(196, 182, 168), rgb(142, 128, 128), rgb(232, 206, 176), rgb(176, 122, 100), rgb(120, 140, 150))[int(r.integers(5))])
    for _ in range(40):
        fan(s, *r.uniform(0, N, 2), r.uniform(18, 36), r.uniform(0, TAU), *((rgb(255, 220, 206), rgb(240, 126, 126)), (rgb(255, 240, 206), rgb(242, 170, 84)), (rgb(240, 230, 255), rgb(156, 126, 220)), (rgb(255, 252, 240), rgb(214, 196, 176)))[int(r.integers(4))])
    for _ in range(18):
        limpet(s, *r.uniform(0, N, 2), r.uniform(14, 24), rgb(226, 196, 150))
    for q in range(11):
        star(s, *r.uniform(0, N, 2), r.uniform(42, 74), r.uniform(0, 6), *((rgb(240, 110, 48), rgb(255, 218, 146)), (rgb(156, 78, 184), rgb(246, 196, 255)), (rgb(226, 64, 80), rgb(255, 210, 196)), (rgb(56, 132, 206), rgb(190, 236, 255)))[q % 4])
    pal = ((rgb(238, 96, 146), rgb(255, 226, 236), rgb(255, 214, 90)), (rgb(80, 180, 176), rgb(230, 255, 244), rgb(240, 120, 160)), (rgb(252, 164, 66), rgb(255, 246, 196), rgb(190, 66, 96)), (rgb(140, 96, 226), rgb(236, 220, 255), rgb(255, 220, 110)))
    for q in range(56):
        bloom(s, *r.uniform(0, N, 2), r.uniform(18, 40), *pal[q % 4])
    finish(s, "turf_pier", 0.6, 0.25)


def sand_sea():
    """Чистый песок гнёзд: рябь, галька, ракушки. Розовым на рифе его делает цвет вершин."""
    s = Sheet(13, (0.9, 0.8, 0.7), 0.88)
    r = s.rng
    dune(s, [(0, rgb(196, 160, 116)), (0.4, rgb(236, 206, 156)), (0.7, rgb(252, 230, 184)), (1, rgb(255, 248, 222))], 30, 7)
    for x, y in clusters(r, 34, 8, 50):
        pebble(s, x, y, r.uniform(6, 15), (rgb(214, 202, 188), rgb(150, 136, 134), rgb(236, 212, 184), rgb(186, 134, 112), rgb(132, 150, 158))[int(r.integers(5))])
    for _ in range(46):
        fan(s, *r.uniform(0, N, 2), r.uniform(15, 32), r.uniform(0, TAU), *((rgb(255, 222, 208), rgb(240, 126, 126)), (rgb(255, 242, 208), rgb(242, 170, 84)), (rgb(240, 230, 255), rgb(156, 126, 220)), (rgb(255, 252, 240), rgb(214, 196, 176)))[int(r.integers(4))])
    for _ in range(16):
        limpet(s, *r.uniform(0, N, 2), r.uniform(12, 20), rgb(226, 196, 150))
    for q in range(5):
        star(s, *r.uniform(0, N, 2), r.uniform(36, 56), r.uniform(0, 6), *((rgb(240, 110, 48), rgb(255, 218, 146)), (rgb(226, 64, 80), rgb(255, 210, 196)))[q % 2])
    finish(s, "sand_sea", 0.5, 0.25)


# --- Камень рифа --------------------------------------------------------------------------

SKIN = {
    # вид корки: (тёмный, средний, светлый)
    "polyp": ((rgb(20, 92, 110), rgb(38, 186, 176), rgb(214, 255, 226)), (rgb(150, 54, 24), rgb(246, 132, 52), rgb(255, 232, 150)), (rgb(96, 28, 120), rgb(186, 88, 226), rgb(250, 206, 255)), (rgb(138, 24, 74), rgb(240, 80, 134), rgb(255, 214, 220))),
    "brain": ((rgb(40, 98, 60), rgb(122, 196, 88), rgb(230, 250, 160)), (rgb(150, 78, 36), rgb(244, 184, 78), rgb(255, 240, 176)), (rgb(30, 84, 150), rgb(84, 168, 226), rgb(206, 244, 255))),
    "crust": ((rgb(150, 44, 96), rgb(230, 104, 150), rgb(255, 196, 206)), (rgb(84, 50, 150), rgb(148, 104, 220), rgb(222, 200, 255)), (rgb(176, 60, 44), rgb(244, 118, 88), rgb(255, 206, 176))),
    "sponge": ((rgb(150, 30, 30), rgb(238, 72, 54), rgb(255, 170, 120)), (rgb(170, 120, 20), rgb(252, 206, 62), rgb(255, 246, 180))),
}


def crusts(s, seed, cover, cells=(7, 7), vivid=1.0):
    """Живые корки кораллов: у каждого пятна свой вид, цвет и приподнятый край."""
    r = np.random.default_rng(seed)
    wx, wy = (fbm(r, 6, 6, 0.62) - 0.5) * 460, (fbm(r, 6, 6, 0.62) - 0.5) * 460
    f1, f2, cell, ox, oy = voronoi(r, *cells, wx, wy)
    kinds = list(SKIN)
    count = cells[0] * cells[1]
    pick = [(kinds[k % 4], SKIN[kinds[k % 4]][int(r.integers(len(SKIN[kinds[k % 4]])))]) if r.random() < cover else None for k in r.permutation(count)]
    # Полипы: домики с венчиком и ротиком.
    p1, p2, pid, px, py = voronoi(r, 78, 78, wx * 0.2, wy * 0.2)
    ang = np.arctan2(py, px)
    ray = 0.5 + 0.5 * np.cos(ang * 9 + pid % 7)
    dome = np.clip(1 - (p1 / 0.56) ** 2, 0, 1)
    ph = np.sqrt(dome) * 13 - 9 * np.exp(-(p1 / 0.13) ** 2) + ray * 2.2 * (p1 > 0.16) * dome
    pt = np.clip(0.25 + 0.75 * np.exp(-((p1 - 0.27) / 0.13) ** 2) * (0.6 + 0.4 * ray) - 0.3 * np.exp(-(p1 / 0.1) ** 2) + 0.12 * (r.random(78 * 78)[pid] - 0.5), 0, 1)
    # Мозговик: извилистые гребни.
    maze = np.abs(np.sin((fbm(r, 11, 3, 0.45) * 11 + (fbm(r, 5, 2) * 5)) * math.pi))
    mh, mt = step(0.15, 0.62, maze) * 13, np.clip(step(0.12, 0.5, maze) * 0.62 + step(0.7, 1.0, maze) * 0.3, 0, 1)
    # Корка: гладкая, с бугорками. Губка: поры.
    q1, _, _, _, _ = voronoi(r, 120, 120)
    ch, ct = np.sqrt(np.clip(1 - (q1 / 0.42) ** 2, 0, 1)) * 5, np.clip(0.4 + 0.45 * np.exp(-(q1 / 0.22) ** 2) + (fbm(r, 30, 4) - 0.5) * 0.7, 0, 1)
    o1, o2, _, _, _ = voronoi(r, 44, 44, wx * 0.1, wy * 0.1)
    hole = np.exp(-(o1 / 0.26) ** 2)
    sh, st = -16 * hole + 5 * np.exp(-((o1 - 0.36) / 0.1) ** 2) + (fbm(r, 200, 3) - 0.5) * 6, np.clip(0.55 + 0.4 * np.exp(-((o1 - 0.36) / 0.1) ** 2) - 0.75 * hole + (fbm(r, 90, 3) - 0.5) * 0.4, 0, 1)
    look = {"polyp": (ph, pt), "brain": (mh, mt), "crust": (ch, ct), "sponge": (sh, st)}
    gap = f2 - f1
    live = step(0.035, 0.075, gap)
    whole = np.zeros((N, N), np.float32)
    for k, what in enumerate(pick):
        if not what:
            continue
        kind, (dark, mid, light) = what
        a = (cell == k) * live
        h, t = look[kind]
        col = ramp(t, [(0, dark), (0.5, mid), (1, light)])
        rim = np.exp(-((gap - 0.09) / 0.035) ** 2)
        col = col * (1 - 0.45 * rim[..., None]) + light * 0.45 * rim[..., None]
        col = col * vivid + (col.mean(-1, keepdims=True) * 0.6 + s.c * 0.4) * (1 - vivid)  # пятна сидят в общем тоне стены
        s.c = s.c * (1 - a[..., None]) + col * a[..., None]
        s.h += a * (h + 16 * step(0.03, 0.2, gap) + 5 * rim)
        s.r = s.r * (1 - a) + 0.52 * a
        whole = np.maximum(whole, a)
    return whole


def rock_reef():
    s = Sheet(21, (0.6, 0.5, 0.5), 0.78)
    k = stones(s, (6, 9), (18, 28), 6)
    r = s.rng
    tint(s, k, [(0.0, rgb(78, 58, 92)), (0.25, rgb(126, 92, 124)), (0.5, rgb(172, 132, 150)), (0.75, rgb(212, 176, 176)), (1.0, rgb(246, 220, 206))],
         [(rgb(206, 110, 150), 4, 0.5, 0.68, 0.6), (rgb(120, 150, 210), 5, 0.54, 0.7, 0.6), (rgb(230, 160, 110), 8, 0.56, 0.7, 0.5)])
    crusts(s, 31, 0.36, (8, 8), 0.8)
    for x, y in clusters(r, 20, 12, 28):
        barnacle(s, x, y, r.uniform(7, 15), rgb(246, 226, 226) * r.uniform(0.85, 1.05))
    for x, y in clusters(r, 12, 3, 60):
        limpet(s, x, y, r.uniform(15, 25), (rgb(236, 180, 160), rgb(190, 170, 226))[int(r.integers(2))])
    pal = ((rgb(60, 196, 186), rgb(234, 255, 240), rgb(250, 110, 160)), (rgb(250, 96, 146), rgb(255, 232, 236), rgb(255, 220, 90)), (rgb(255, 178, 60), rgb(255, 250, 206), rgb(200, 60, 110)), (rgb(138, 98, 236), rgb(232, 220, 255), rgb(255, 170, 90)), (rgb(120, 206, 82), rgb(240, 255, 190), rgb(230, 80, 120)))
    for q in range(44):
        bloom(s, *r.uniform(0, N, 2), r.uniform(26, 54), *pal[q % 5])
    for q in range(34):
        tuft(s, *r.uniform(0, N, 2), r.uniform(36, 66), REDS if q % 3 else GREENS, 12)
    for q in range(8):
        star(s, *r.uniform(0, N, 2), r.uniform(46, 70), r.uniform(0, 6), *((rgb(44, 104, 214), rgb(170, 226, 255)), (rgb(246, 124, 48), rgb(255, 226, 150)), (rgb(214, 52, 90), rgb(255, 206, 200)))[q % 3])
    finish(s, "rock_reef", 0.5, 0.32)


def turf_reef():
    s = Sheet(22, (0.9, 0.8, 0.8), 0.85)
    r = s.rng
    dune(s, [(0, rgb(206, 160, 150)), (0.4, rgb(244, 210, 190)), (0.7, rgb(255, 234, 214)), (1, rgb(255, 250, 240))])
    crusts(s, 32, 0.24, (9, 9), 0.8)
    for x, y in clusters(r, 60, 9, 44):  # обломки кораллов и галька
        pebble(s, x, y, r.uniform(6, 17), (rgb(255, 236, 226), rgb(240, 150, 150), rgb(206, 180, 226), rgb(250, 200, 140), rgb(150, 206, 206))[int(r.integers(5))])
    for _ in range(34):
        fan(s, *r.uniform(0, N, 2), r.uniform(18, 34), r.uniform(0, TAU), *((rgb(255, 226, 216), rgb(246, 120, 140)), (rgb(255, 244, 214), rgb(250, 176, 86)), (rgb(232, 236, 255), rgb(110, 150, 232)))[int(r.integers(3))])
    pal = ((rgb(60, 196, 186), rgb(234, 255, 240), rgb(250, 110, 160)), (rgb(250, 96, 146), rgb(255, 232, 236), rgb(255, 220, 90)), (rgb(255, 178, 60), rgb(255, 250, 206), rgb(200, 60, 110)), (rgb(138, 98, 236), rgb(232, 220, 255), rgb(255, 170, 90)))
    for q in range(60):
        bloom(s, *r.uniform(0, N, 2), r.uniform(20, 48), *pal[q % 4])
    for q in range(26):
        tuft(s, *r.uniform(0, N, 2), r.uniform(34, 60), REDS if q % 2 else GREENS, 12, r.uniform(0, 6), 3.0)
    for q in range(12):
        star(s, *r.uniform(0, N, 2), r.uniform(42, 74), r.uniform(0, 6), *((rgb(44, 104, 214), rgb(170, 226, 255)), (rgb(246, 124, 48), rgb(255, 226, 150)), (rgb(214, 52, 90), rgb(255, 206, 200)))[q % 3])
    finish(s, "turf_reef", 0.55, 0.25)


def card():
    # Двумя файлами: Roblox принимает не больше 20 МБ за раз.
    sheets.card(("rock_pier", "turf_pier", "sand_sea"), "dive_sheets_1")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sheets.card(("rock_reef", "turf_reef"), "dive_sheets_2")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["rock_pier", "turf_pier", "rock_reef", "turf_reef", "sand_sea", "card"]
    for name in want:
        globals()[name]()
