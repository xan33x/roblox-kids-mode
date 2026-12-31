"""Листы обшивки станции SF-67: одни на все её части, поэтому резкие вблизи и грузятся один раз.

/opt/homebrew/bin/blender -b -P art/harbor/sheets.py            — картинки в art/harbor/sheets/ и модель station_sheets
hull  — белая броня: листы разного тона, швы, заклёпки, люки, решётки, трафареты; повторяется каждые 8 студов
tech  — тёмные механизмы: трубы, жгуты, радиаторы, приборы; тоже 8 студов
trim  — полосы: борт с надписью SF-67, солнечные батареи, краска, фольга, металлы (BANDS)
Всё рисуется высотой, цветом, шероховатостью и металлом; рельеф, грязь в щелях и потёртости на
кромках считаются из высоты.
"""

import glob
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "sheets")
N = 2048
PER = 256  # точек на студ у hull и tech
FONTS = glob.glob("/Applications/RobloxStudio.app/Contents/Resources/content/fonts/")[0]
# Полосы листа trim: { верх, низ } в точках от верхнего края. Вдоль U повторяются.
BANDS = {
    "name": (0, 512), "cells": (512, 1024), "orange": (1024, 1280), "foil": (1280, 1536),
    "steel": (1536, 1664), "copper": (1664, 1792), "brass": (1792, 1920), "dark": (1920, 2048),
}
NAME_WIDE = 1536  # надпись занимает левую часть полосы, справа от неё — круглый люк


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(r, g, b):
    return np.array((r, g, b), np.float32) / 255


def value_noise(rng, freq, fy=None):
    """Гладкий шум без шва: freq клеток на лист."""
    fy = fy or freq
    grid = rng.random((fy, freq)).astype(np.float32)

    def axis(f):
        p = (np.arange(N) + 0.5) / N * f
        i = np.floor(p).astype(int)
        t = p - i
        return i % f, (i + 1) % f, (t * t * (3 - 2 * t)).astype(np.float32)

    x0, x1, tx = axis(freq)
    y0, y1, ty = axis(fy)
    top = grid[np.ix_(y0, x0)] * (1 - tx) + grid[np.ix_(y0, x1)] * tx
    low = grid[np.ix_(y1, x0)] * (1 - tx) + grid[np.ix_(y1, x1)] * tx
    return top * (1 - ty[:, None]) + low * ty[:, None]


def fbm(rng, freq, octaves=5, gain=0.55, fy=None):
    total, amp, out = 0.0, 1.0, np.zeros((N, N), np.float32)
    fy = fy or freq
    for _ in range(octaves):
        if max(freq, fy) > N // 2:
            break
        out += value_noise(rng, freq, fy) * amp
        total, amp, freq, fy = total + amp, amp * gain, freq * 2, fy * 2
    return out / total


def blur(a, r):
    """Размытие по кругу листа (края сшиты)."""
    fx = np.fft.rfftfreq(N)[None, :]
    fy = np.fft.fftfreq(N)[:, None]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (math.pi * r) ** 2 * (fx**2 + fy**2)), s=(N, N)).astype(np.float32)


_glyphs = {}


def text_mask(body, font, tall):
    """Надпись высотой tall точек: доля закраски каждой точки. Буквы берутся из шрифта через Blender."""
    key = (body, font, tall)
    if key in _glyphs:
        return _glyphs[key]
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.font, cu.resolution_u = body, bpy.data.fonts.load(FONTS + font, check_existing=True), 6
    o = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    co = np.array([v.co[:2] for v in me.vertices])
    lo, hi = co.min(0), co.max(0)
    ss = 3
    k = tall * ss / (hi[1] - lo[1])
    co = (co - lo) * k
    co[:, 1] = tall * ss - co[:, 1]
    w = int((hi[0] - lo[0]) * k) + ss
    w += -w % ss
    a = np.zeros((tall * ss, w), bool)
    for tri in me.loop_triangles:
        p = co[list(tri.vertices)]
        x0, y0 = np.floor(p.min(0)).astype(int)
        x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1 + 1, w), min(y1 + 1, tall * ss)
        gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        e = [(p[(i + 1) % 3][0] - p[i][0]) * (gy - p[i][1]) - (p[(i + 1) % 3][1] - p[i][1]) * (gx - p[i][0]) for i in range(3)]
        a[y0:y1, x0:x1] |= ((e[0] >= 0) & (e[1] >= 0) & (e[2] >= 0)) | ((e[0] <= 0) & (e[1] <= 0) & (e[2] <= 0))
    bpy.data.objects.remove(o)
    out = a.reshape(tall, ss, w // ss, ss).mean((1, 3)).astype(np.float32)
    _glyphs[key] = out
    return out


class Sheet:
    def __init__(self, seed, color, rough=0.5, metal=0.0):
        self.rng = np.random.default_rng(seed)
        self.h = np.zeros((N, N), np.float32)  # высота в точках
        self.c = np.ones((N, N, 3), np.float32) * color
        self.r = np.full((N, N), rough, np.float32)
        self.m = np.full((N, N), metal, np.float32)
        self.paint = np.ones((N, N), np.float32)  # где краска, там она слезает
        self.glow = np.zeros((N, N), np.float32)  # грязь сюда не ложится

    # Окно листа вокруг детали: индексы (через край — с другой стороны) и координаты от её середины.
    def area(self, x, y, w, h, pad=8):
        xs = np.arange(int(x - w / 2 - pad), int(x + w / 2 + pad) + 1)
        ys = np.arange(int(y - h / 2 - pad), int(y + h / 2 + pad) + 1)
        gx, gy = np.meshgrid(xs + 0.5 - x, ys + 0.5 - y)
        return np.ix_(ys % N, xs % N), gx.astype(np.float32), gy.astype(np.float32)

    def fill(self, ix, a, color=None, rough=None, metal=None, paint=None):
        a = np.clip(a, 0, 1)
        if color is not None:
            self.c[ix] = self.c[ix] * (1 - a[..., None]) + np.asarray(color, np.float32) * a[..., None]
        for buf, v in ((self.r, rough), (self.m, metal), (self.paint, paint)):
            if v is not None:
                buf[ix] = buf[ix] * (1 - a) + v * a

    def rect(self, x, y, w, h, lift=0.0, bevel=2.0, radius=3.0, **look):
        """Плашка с фаской; lift < 0 — углубление."""
        ix, gx, gy = self.area(x, y, w, h)
        r = min(radius, w / 2, h / 2)
        qx, qy = np.abs(gx) - w / 2 + r, np.abs(gy) - h / 2 + r
        d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r
        if lift:
            self.h[ix] += lift * step(0.5, -bevel, d)
        if look:
            self.fill(ix, step(0.7, -0.7, d), **look)
        return ix, d

    def groove(self, x, y, w, h, deep=3.0, wide=3.0, radius=3.0, dark=0.55):
        """Шов по контуру прямоугольника."""
        ix, d = self.rect(x, y, w, h, 0, radius=radius)
        a = np.exp(-(d / wide) ** 2 * 1.4)
        self.h[ix] -= deep * a
        self.c[ix] *= (1 - dark * a)[..., None]

    def dot(self, x, y, r, lift=2.0, dome=True, **look):
        ix, gx, gy = self.area(x, y, 2 * r, 2 * r, 4)
        d = np.hypot(gx, gy)
        self.h[ix] += lift * (np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1)) if dome else step(r + 0.5, r - 1.5, d))
        if look:
            self.fill(ix, step(r + 0.6, r - 0.6, d), **look)
        self.c[ix] *= (1 - 0.35 * np.exp(-((d - r - 1) / 1.8) ** 2))[..., None]

    def ring(self, x, y, r, wide, lift, **look):
        ix, gx, gy = self.area(x, y, 2 * r + wide * 2, 2 * r + wide * 2, 4)
        d = np.abs(np.hypot(gx, gy) - r)
        self.h[ix] += lift * np.sqrt(np.clip(1 - (d / wide) ** 2, 0, 1))
        if look:
            self.fill(ix, step(wide + 0.6, wide - 0.6, d), **look)

    def rivets(self, x, y, w, h, gap=26, r=3.2, inset=9, lift=1.8):
        for k in range(2):
            a, b = (w, h) if k == 0 else (h, w)
            count = max(2, int((a - 2 * inset) / gap) + 1)
            for i in range(count):
                s = -a / 2 + inset + (a - 2 * inset) * i / (count - 1)
                for e in (-1, 1):
                    t = e * (b / 2 - inset)
                    px, py = (x + s, y + t) if k == 0 else (x + t, y + s)
                    self.dot(px, py, r, lift)

    def pipe(self, pts, r, lift=None, **look):
        """Труба по ломаной из точек; круглая в сечении."""
        lift = lift or r
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            ix, gx, gy = self.area((x0 + x1) / 2, (y0 + y1) / 2, abs(x1 - x0) + 2 * r, abs(y1 - y0) + 2 * r, 10)
            ax, ay = x0 - (x0 + x1) / 2, y0 - (y0 + y1) / 2
            bx, by = x1 - x0, y1 - y0
            t = np.clip(((gx - ax) * bx + (gy - ay) * by) / max(1e-6, bx * bx + by * by), 0, 1)
            d = np.hypot(gx - ax - bx * t, gy - ay - by * t)
            top = np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1)) * lift
            base = np.median(self.h[ix])
            on = d < r
            # Тень по бокам трубы.
            self.c[ix] *= (1 - 0.55 * np.exp(-(np.maximum(d - r, 0) / 5) ** 2) * ~on)[..., None]
            self.h[ix] = np.where(on, np.maximum(self.h[ix], base + top), self.h[ix])
            if look:
                self.fill(ix, step(r + 0.6, r - 0.6, d), **look)

    def text(self, x, y, body, tall, color, font="Sarpanch-Bold.ttf", wear=0.45, turn=False, lift=0.0, room=1e9):
        """room — сколько точек есть под надпись: длинная станет мельче, совсем мелкой не будет."""
        a = text_mask(body, font, tall)
        if a.shape[1] > room:
            tall = int(tall * room / a.shape[1])
            if tall < 9:
                return
            a = text_mask(body, font, tall)
        if turn:
            a = np.rot90(a)
        hh, ww = a.shape
        xs, ys = np.arange(ww) + int(x - ww / 2), np.arange(hh) + int(y - hh / 2)
        ix = np.ix_(ys % N, xs % N)
        self.stencil = getattr(self, "stencil", None)
        if self.stencil is None:
            self.stencil = fbm(np.random.default_rng(5), 48, 5, 0.7)
        q = a * step(wear - 0.08, wear + 0.04, self.stencil[ix])
        self.fill(ix, q * 0.94, color)
        self.h[ix] += lift * q

    def stripes(self, x, y, w, h, c0, c1, wide=16):
        """Косые полосы «осторожно»."""
        ix, gx, gy = self.area(x, y, w, h, 0)
        s = ((gx + gy) % (2 * wide)) / wide
        a = step(0, 0.08, s) * step(1.08, 1.0, s)
        inside = (np.abs(gx) < w / 2) & (np.abs(gy) < h / 2)
        self.fill(ix, inside * 1.0, c0)
        self.fill(ix, inside * a, c1)

    # Износ: грязь в щелях, стёртая до металла краска на кромках, потёки, царапины.
    def age(self, bare, chips=0.5, grime=0.6, streak=0.35, scratch=0.4, tone=0.12, rows=None):
        rng = self.rng
        fine, wide = blur(self.h, 2.2), blur(self.h, 9)
        edge = np.clip((self.h - fine) / 1.6, 0, 1)
        dent = np.clip((fine - self.h) / 1.6, 0, 1)
        hollow = np.clip((wide - self.h) / 4, 0, 1)
        n1, n2 = fbm(rng, 9, 7, 0.62), fbm(rng, 40, 5, 0.7)
        self.c *= (1 + tone * 2 * (n1 - 0.5))[..., None]
        run = fbm(rng, 90, 3, 0.6, 3) * fbm(rng, 6, 4)  # потёки вдоль V
        dirt = np.clip(grime * (0.75 * dent + 0.5 * hollow) + streak * step(0.27, 0.42, run) + 0.3 * grime * step(0.55, 0.75, n1), 0, 0.92) * (1 - self.glow)
        self.c = self.c * (1 - dirt[..., None]) + self.c * rgb(58, 50, 46) * dirt[..., None]
        chip = step(0.62, 0.7, edge * 0.55 * chips * 2 + n2 * 0.62) * self.paint * step(0.0, 0.25, edge)
        chip = np.maximum(chip, step(0.735, 0.77, n2 + (n1 - 0.5) * 0.35) * self.paint * chips)
        fx = fbm(rng, 5, 8, 0.8, 160)
        fy = fbm(rng, 160, 3, 0.8, 5)
        line = np.maximum(step(0.70, 0.76, fx), step(0.72, 0.78, fy)) * scratch * self.paint * (1 - self.glow)
        self.c = self.c * (1 - chip[..., None]) + bare * (0.75 + 0.5 * n2[..., None]) * chip[..., None]
        self.c = self.c * (1 - 0.6 * line[..., None]) + bare * 1.1 * 0.6 * line[..., None]
        self.c *= (1 + 0.22 * edge * (1 - chip))[..., None]
        self.h -= chip * 0.7 + line * 0.3
        self.h += (fbm(rng, 256, 3, 0.7) - 0.5) * 0.25
        self.m = self.m * (1 - chip) + 0.55 * chip
        self.r = np.clip(self.r * (1 - chip) + 0.42 * chip + 0.22 * dirt + 0.14 * (n1 - 0.5) + 0.1 * (n2 - 0.5), 0.12, 0.95)

    def save(self, name, bump=0.5):
        gx = (np.roll(self.h, -1, 1) - np.roll(self.h, 1, 1)) * 0.5 * bump
        gy = (np.roll(self.h, -1, 0) - np.roll(self.h, 1, 0)) * 0.5 * bump
        nrm = np.stack([-gx, gy, np.ones_like(gx)], -1)
        nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
        mr = np.stack([np.zeros_like(self.r), self.r, self.m], -1)
        for kind, a in (("color", self.c), ("normal", nrm * 0.5 + 0.5), ("mr", mr)):
            img = bpy.data.images.new(f"{name}_{kind}", N, N, alpha=False)
            img.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            px = np.ones((N, N, 4), np.float32)
            px[..., :3] = np.clip(a, 0, 1)[::-1]
            img.pixels.foreach_set(px.ravel())
            img.filepath_raw = os.path.join(OUT, f"{name}_{kind}.png")
            img.file_format = "PNG"
            img.save()
        print("ЛИСТ", name, flush=True)


# --- Белая броня -------------------------------------------------------------------------

WHITE, INK, ORANGE = rgb(226, 229, 232), rgb(30, 33, 40), rgb(232, 92, 20)
BARE = rgb(120, 126, 134)


def split(rng, x, y, w, h, big, small, out):
    """Делит прямоугольник на листы: сетка 32 точки."""
    if (w <= big and h <= big and rng.random() < 0.5) or (w < small * 2 and h < small * 2):
        out.append((x, y, w, h))
        return
    if (w > h * 1.2 or (w > h * 0.8 and rng.random() < 0.5)) and w >= small * 2:
        cut = int(rng.integers(small // 32, (w - small) // 32 + 1)) * 32
        split(rng, x, y, cut, h, big, small, out)
        split(rng, x + cut, y, w - cut, h, big, small, out)
    elif h >= small * 2:
        cut = int(rng.integers(small // 32, (h - small) // 32 + 1)) * 32
        split(rng, x, y, w, cut, big, small, out)
        split(rng, x, y + cut, w, h - cut, big, small, out)
    else:
        out.append((x, y, w, h))


NOTES = ("NO STEP", "CAUTION", "HATCH 04", "O2 LINE", "VENT", "SF-67", "LIFT POINT", "28V DC", "PUSH", "GROUND", "FUEL", "ACCESS 12", "LOX", "EVA RAIL")


def vent(s, x, y, w, h, gap=14):
    """Утопленная решётка."""
    s.rect(x, y, w, h, -7, 3, 5, color=rgb(18, 20, 25), rough=0.7, paint=0.2)
    count = int((h - 8) / gap)
    for i in range(count):
        s.rect(x, y - h / 2 + 4 + (h - 8) * (i + 0.5) / count, w - 12, gap * 0.52, 6, 3, 1, color=rgb(150, 156, 164), rough=0.4, metal=0.3)
    s.groove(x, y, w + 8, h + 8, 2, 2.4, 6)


def hatch(s, x, y, r, color=WHITE * 0.93):
    s.ring(x, y, r, 5, 3)
    s.dot(x, y, r - 7, 3, False, color=color)
    s.ring(x, y, r * 0.62, 2.5, -3)
    for i in range(10):
        a = i / 10 * math.tau
        s.dot(x + math.cos(a) * r * 0.8, y + math.sin(a) * r * 0.8, 4, 2.5, color=rgb(160, 166, 174), metal=0.4)
    s.rect(x, y, r * 0.75, 11, 6, 3, 5, color=ORANGE, rough=0.4)
    s.rect(x, y, 11, r * 0.75, 6, 3, 5, color=ORANGE, rough=0.4)


def plate(s, x, y, w, h):
    """Один лист брони с начинкой."""
    rng = s.rng
    cx, cy = x + w / 2, y + h / 2
    q = rng.random()
    if q < 0.72:
        tone = WHITE * rng.uniform(0.86, 1.02) * np.array((1, 1, 1 + rng.uniform(-0.03, 0.03)))
    elif q < 0.85:
        tone = rgb(138, 144, 152) * rng.uniform(0.85, 1.1)
    elif q < 0.955 or w * h > 90000:
        tone = rgb(52, 57, 66) * rng.uniform(0.85, 1.2)
    else:
        tone = ORANGE
    dark = q >= 0.85 and tone is not ORANGE
    s.rect(cx, cy, w - 5, h - 5, rng.uniform(2.5, 6.5), 2.5, 5, color=tone, rough=0.46 if not dark else 0.55)
    small = min(w, h)
    if small > 60 and rng.random() < 0.8:
        s.rivets(cx, cy, w - 6, h - 6, 28 if small > 150 else 22, 3.2)
    ink = WHITE if dark else INK
    kind = rng.random()
    if small < 90:
        if kind < 0.4 and max(w, h) > 120:
            s.text(cx, cy, NOTES[rng.integers(len(NOTES))], 13, ink, "RobotoMono-Regular.ttf", 0.3, h > w, room=max(w, h) - 34)
        elif kind < 0.7:
            s.rect(cx, cy, w * 0.5, h * 0.5, 4, 3, 4, color=rgb(70, 76, 86))
        return
    if kind < 0.2:
        vent(s, cx, cy, w * 0.66, h * 0.6)
    elif kind < 0.34 and small > 120:
        hatch(s, cx, cy, small * 0.33)
    elif kind < 0.58:  # внутренняя крышка с болтами и подписью
        iw, ih = w * rng.uniform(0.5, 0.72), h * rng.uniform(0.45, 0.7)
        s.groove(cx, cy, iw, ih, 4, 2.6, 8)
        s.rect(cx, cy, iw - 6, ih - 6, 2, 2, 8, color=tone * rng.uniform(0.8, 0.97))
        for i in (-1, 1):
            for j in (-1, 1):
                s.dot(cx + i * (iw / 2 - 14), cy + j * (ih / 2 - 14), 5, 2.5, color=BARE, metal=0.4)
        s.text(cx, cy, NOTES[rng.integers(len(NOTES))], 16, ink, "RobotoMono-Regular.ttf", 0.3, room=iw - 40)
    elif kind < 0.72:  # разъёмы и трубка
        for i in range(int(w // 60)):
            px = x + w * (i + 0.5) / int(w // 60)
            s.dot(px, cy, 12, 5, False, color=rgb(60, 64, 72))
            s.dot(px, cy, 7, -5, False, color=rgb(12, 12, 16))
            s.pipe([(px, cy), (px, y + h - 16)], 4.5, 5, color=(rgb(196, 110, 58), rgb(168, 174, 182), rgb(30, 32, 38))[i % 3], rough=0.35, metal=0.35, paint=0.3)
    elif kind < 0.82:
        s.stripes(cx, y + h - 24, w - 34, 20, rgb(236, 176, 30), INK, 11)
        s.text(cx, cy, NOTES[rng.integers(len(NOTES))], 20, ink, wear=0.38, room=w - 44)
    else:  # тонкие швы крест-накрест
        for i in range(1, int(w // 96)):
            s.rect(x + i * 96, cy, 3, h - 26, -2.5, 1, 1, color=tone * 0.55)


def hull():
    s = Sheet(11, INK, 0.5)
    plates = []
    split(s.rng, 0, 0, N, N, 460, 96, plates)
    for p in plates:
        plate(s, *p)
    # Крупные знаки поверх листов и трубы в хомутах вдоль борта.
    for y in (330, 1370):
        x0 = int(s.rng.integers(0, N))
        for k, (r, color) in enumerate(((9, rgb(196, 110, 58)), (6, rgb(170, 176, 184)), (6, INK))):
            s.pipe([(x0 + i * 120, y + k * 20) for i in range(9)], r, r, color=color, rough=0.35, metal=0.35, paint=0.4)
        for i in range(5):
            s.rect(x0 + 60 + i * 210, y + 18, 18, 66, 13, 4, 3, color=rgb(86, 92, 102))
            s.dot(x0 + 60 + i * 210, y - 9, 4, 3)
            s.dot(x0 + 60 + i * 210, y + 45, 4, 3)
    s.age(BARE, 0.62, 0.8, 0.42, 0.4, 0.13)
    s.save("hull")


# --- Механизмы ---------------------------------------------------------------------------

def tech():
    s = Sheet(23, rgb(30, 33, 40), 0.6)
    rng = s.rng
    plates = []
    split(rng, 0, 0, N, N, 330, 96, plates)
    for x, y, w, h in plates:
        cx, cy, k = x + w / 2, y + h / 2, rng.random()
        tone = rgb(62, 68, 80) * rng.uniform(0.6, 1.5)
        s.rect(cx, cy, w - 8, h - 8, rng.uniform(3, 12), 3, 6, color=tone)
        if k < 0.24:  # рёбра охлаждения
            across = w > h
            long = w if across else h
            count = int(long // 20)
            for i in range(count):
                q = -long / 2 + 14 + (long - 28) * (i + 0.5) / count
                a = (cx + q, cy, 9, h - 30) if across else (cx, cy + q, w - 30, 9)
                s.rect(*a, 9, 3, 2, color=rgb(150, 156, 166) * rng.uniform(0.75, 1.05), rough=0.38, metal=0.35)
        elif k < 0.42:  # электронный блок: ящики, разъёмы, огоньки
            for i in range(int(w // 70)):
                for j in range(int(h // 60)):
                    px, py = x + w * (i + 0.5) / int(w // 70), y + h * (j + 0.5) / int(h // 60)
                    c = (rgb(120, 126, 136), rgb(44, 48, 58), rgb(176, 180, 186), ORANGE)[rng.choice(4, p=(0.35, 0.35, 0.22, 0.08))]
                    s.rect(px, py, w / int(w // 70) - 14, h / int(h // 60) - 14, rng.uniform(4, 13), 3, 4, color=c)
                    s.dot(px - 12, py, 4, 2, color=(rgb(90, 255, 130), rgb(255, 80, 50), rgb(255, 190, 60), rgb(110, 210, 255))[rng.integers(4)])
                    s.rect(px + 8, py, 16, 5, -3, 1, 1, color=rgb(14, 15, 19))
        elif k < 0.6:
            vent(s, cx, cy, w * 0.76, h * 0.72, 18)
        elif k < 0.72 and min(w, h) > 110:  # баллон или насос
            r = min(w, h) * 0.36
            s.dot(cx, cy, r, 18, color=(rgb(214, 160, 62), rgb(188, 192, 198))[rng.integers(2)], rough=0.35, metal=0.35)
            s.ring(cx, cy, r * 0.55, 5, 6, color=rgb(60, 64, 74))
            s.dot(cx, cy, 9, 8, color=BARE)
        else:
            s.rivets(cx, cy, w - 10, h - 10, 24, 3.4)
            s.text(cx, cy, NOTES[rng.integers(len(NOTES))], 16, rgb(214, 218, 224), "RobotoMono-Regular.ttf", 0.32, room=w - 40)
    # Трубы и жгуты поверх всего, с коленами и хомутами.
    looks = ((rgb(200, 112, 60), 0.4), (rgb(178, 184, 192), 0.4), (rgb(214, 160, 62), 0.4), (ORANGE, 0.0), (rgb(22, 23, 28), 0.0), (rgb(22, 23, 28), 0.0), (rgb(196, 202, 208), 0.0))
    for _ in range(26):
        color, metal = looks[rng.integers(len(looks))]
        r = float(rng.choice((6, 8, 11, 16, 24)))
        flat = rng.random() < 0.5
        x, y = (int(rng.integers(0, 64)) * 32 for _ in range(2))
        path = [(x, y)]
        for _ in range(int(rng.integers(2, 6))):
            long = int(rng.integers(4, 20)) * 32 * (1 if rng.random() < 0.75 else -1)
            x, y, flat = (x + long, y, False) if flat else (x, y + long, True)
            path.append((x, y))
        for k in range(1 if r > 10 else int(rng.integers(1, 4))):
            shifted = [(a + k * r * 2.5, b + k * r * 2.5) for a, b in path]
            s.pipe(shifted, r, r * 1.15, color=color, rough=0.36, metal=metal, paint=0.5)
        for (ax, ay), (bx, by) in zip(path, path[1:]):
            for t in (0.25, 0.75):
                w, h = (14, r * 2 + 12) if ay == by else (r * 2 + 12, 14)
                s.rect(ax + (bx - ax) * t, ay + (by - ay) * t, w, h, r * 0.5 + 3, 3, 3, color=rgb(96, 102, 112), metal=0.3)
        for a, b in path[1:-1]:
            s.dot(a, b, r + 5, r * 0.6, color=rgb(130, 136, 146), metal=0.35)
    s.age(rgb(150, 154, 160), 0.6, 0.85, 0.3, 0.3, 0.15)
    s.save("tech", 0.42)


# --- Полосы ------------------------------------------------------------------------------

def trim():
    s = Sheet(37, rgb(40, 44, 52), 0.5)
    rng = s.rng

    def band(name, color, rough, metal, paint=1.0):
        a, b = BANDS[name]
        ix = np.ix_(np.arange(a, b), np.arange(N))
        s.fill(ix, np.ones((b - a, N), np.float32), color, rough, metal, paint)
        return a, b, ix

    # Борт с именем: тёмные листы, белые буквы под трафарет, истёртые.
    a, b, ix = band("name", rgb(40, 45, 55), 0.55, 0.0, 0.5)
    for x, w in ((0, 416), (416, 480), (896, 320), (1216, 320), (1536, 512)):
        s.rect(x + w / 2, 256, w - 6, 500, rng.uniform(3, 6), 3, 8, color=rgb(42, 47, 58) * rng.uniform(0.85, 1.25))
        s.rivets(x + w / 2, 256, w - 8, 500, 32, 4)
    for y in (22, 490):
        s.stripes(NAME_WIDE / 2, y, NAME_WIDE - 60, 16, ORANGE, rgb(28, 30, 37), 14)
    fade = fbm(np.random.default_rng(3), 26, 7, 0.72)
    word = text_mask("SF-67", "Sarpanch-Bold.ttf", 330)
    wide = min(word.shape[1], NAME_WIDE - 130)
    word = word[:, np.linspace(0, word.shape[1] - 1, wide).astype(int)]
    x0, y0 = (NAME_WIDE - wide) // 2, 240 - 165
    jx = np.ix_(np.arange(y0, y0 + 330), np.arange(x0, x0 + wide))
    lines = step(0.60, 0.70, fbm(np.random.default_rng(8), 4, 8, 0.85, 220))
    gone = np.maximum(step(0.575, 0.625, fade), lines * 0.75)  # облезло и поцарапано
    s.fill(jx, word * (1 - gone[jx]), rgb(244, 246, 248), 0.5)
    s.h[jx] += word * (1 - gone[jx]) * 1.4
    s.text(420, 440, "ORBITAL DEFENSE STATION", 26, rgb(232, 235, 240), wear=0.33)
    s.text(1180, 440, "SECTOR 7   UNIT 01", 26, rgb(232, 235, 240), wear=0.33)
    # Круглый люк справа.
    hatch(s, 1792, 280, 170, rgb(206, 210, 216))
    s.text(1792, 60, "HATCH 07", 26, rgb(236, 238, 242), wear=0.35)

    # Батареи: ячейки со срезанными углами, серебряные дорожки, по краям рамка.
    a, b, ix = band("cells", rgb(178, 184, 194), 0.35, 0.3, 0.0)
    size = 128
    for i in range(N // size):
        for j in range(4):
            x, y = (i + 0.5) * size, a + (j + 0.5) * size
            jx, gx, gy = s.area(x, y, size, size, 0)
            d = np.maximum(np.maximum(np.abs(gx), np.abs(gy)), (np.abs(gx) + np.abs(gy)) * 0.62)
            c = rgb(14, 30, 92) * rng.uniform(0.7, 1.5) + rgb(6, 14, 30) * rng.random()
            shine = 0.75 + 0.5 * ((gx + gy) / size + 0.5)
            q = step(size / 2 - 2, size / 2 - 4, d)
            s.c[jx] = s.c[jx] * (1 - q[..., None]) + (c * shine[..., None]) * q[..., None]
            s.fill(jx, q, None, 0.2, 0.25)
            for k in (-1, 0, 1):
                s.fill(jx, q * step(2.4, 1.2, np.abs(gx - k * 38)), rgb(196, 204, 216), 0.3, 0.4)
            s.fill(jx, q * step(0.75, 0.3, np.abs((gy % 8) - 4)) * 0.45, rgb(130, 150, 196))
            s.h[jx] += q * 1.5
    s.glow[a:b] = 0.75

    # Оранжевая краска с тёмными зазорами и трафаретом.
    a, b, ix = band("orange", ORANGE, 0.45, 0.0)
    for i in range(8):
        x, w = i * 256 + 128, 250
        s.rect(x, (a + b) / 2, w, b - a - 6, 4, 2.5, 5, color=ORANGE * rng.uniform(0.86, 1.05))
        s.rivets(x, (a + b) / 2, w - 4, b - a - 12, 27, 3.4)
        if i % 2:
            s.text(x, (a + b) / 2, NOTES[rng.integers(len(NOTES))], 26, rgb(250, 246, 240), wear=0.4)

    # Золотая фольга: мятые грани.
    a, b, ix = band("foil", rgb(222, 158, 54), 0.3, 0.45, 0.0)
    pts = rng.random((420, 2)) * (N, b - a)
    ys, xs = np.mgrid[0:b - a, 0:N].astype(np.float32)
    near = np.full(xs.shape, 1e9, np.float32)
    level = np.zeros(xs.shape, np.float32)
    for px, py in pts:
        dx, dy = np.abs(xs - px), np.abs(ys - py)
        dx, dy = np.minimum(dx, N - dx), np.minimum(dy, b - a - dy)
        d = dx * dx + dy * dy
        tilt = rng.uniform(-0.3, 0.3) * dx + rng.uniform(-0.3, 0.3) * dy + rng.uniform(0, 9)
        hit = d < near
        near[hit], level[hit] = d[hit], tilt[hit]
    s.h[a:b] += level * 0.8
    s.c[a:b] *= (0.62 + 0.075 * np.clip(level, 0, 9))[..., None]

    # Металлы: шлифовка вдоль, пояски и болты.
    brush = fbm(np.random.default_rng(9), 6, 6, 0.8, 300)
    for name, color, metal in (("steel", rgb(182, 188, 198), 0.4), ("copper", rgb(204, 118, 66), 0.4), ("brass", rgb(222, 172, 76), 0.4), ("dark", rgb(46, 50, 60), 0.0)):
        a, b, ix = band(name, color, 0.36 if metal else 0.55, metal, 0.35)
        s.c[ix] *= (0.72 + 0.56 * brush[ix])[..., None]
        for i in range(8):
            x = i * 256 + 40
            s.rect(x, (a + b) / 2, 22, b - a, 5, 3, 1, color=color * 0.72)
            s.rect(x + 128, (a + b) / 2, 4, b - a, -3, 1, 1, color=color * 0.35)
            for y in range(a + 16, b, 32):
                s.dot(x, y, 4, 3)
    s.age(rgb(132, 138, 146), 0.62, 0.75, 0.0, 0.4, 0.12)
    s.save("trim")


def card(names=("hull", "tech", "trim"), file="station_sheets"):
    """Модель с тремя квадратами: через неё картинки попадают в Roblox и заранее грузятся в игре."""
    for i, name in enumerate(names):
        me = bpy.data.meshes.new("sheet_" + name)
        x = (i - 1) * 1.02
        me.from_pydata([(x - 0.5, 0, -0.5), (x + 0.5, 0, -0.5), (x + 0.5, 0, 0.5), (x - 0.5, 0, 0.5)], [], [(0, 1, 2, 3)])
        uv = me.uv_layers.new(name="UVMap")
        for l, q in zip(uv.data, ((0, 0), (1, 0), (1, 1), (0, 1))):
            l.uv = q
        m = bpy.data.materials.new("sheet_" + name)
        m.use_nodes = True
        t = m.node_tree
        bsdf = t.nodes["Principled BSDF"]

        def node(kind):
            q = t.nodes.new("ShaderNodeTexImage")
            q.image = bpy.data.images.load(os.path.join(OUT, f"{name}_{kind}.png"))
            q.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
            return q.outputs[0]

        t.links.new(node("color"), bsdf.inputs["Base Color"])
        sep = t.nodes.new("ShaderNodeSeparateColor")
        t.links.new(node("mr"), sep.inputs[0])
        t.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
        t.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
        nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(node("normal"), nm.inputs["Color"])
        t.links.new(nm.outputs[0], bsdf.inputs["Normal"])
        me.materials.append(m)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("sheet_" + name, me))
    path = os.path.join(HERE, "models", file + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="JPEG", export_image_quality=95, export_yup=True, export_animations=False)
    print("ГОТОВО", os.path.getsize(path) // 1024, "КБ", flush=True)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["hull", "tech", "trim", "card"]
    for name in want:
        globals()[name]()
