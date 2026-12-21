"""Процедурные текстуры гавани: бесшовные, степени двойки, PNG.

Запуск: python3 art/textures/make_textures.py  (нужны numpy и Pillow)
Результат кладётся рядом, в art/textures/<имя>/.

Эффекты (одна карта, для Texture / Beam / ParticleEmitter):
  caustics     — светлые линии каустики для дна аквариума и мелководья (белое на чёрном, 512)
  lightrays    — вертикальные лучи для Beam сверху в воде (256×512, альфа)
  foam         — полоса пены прибоя, бесшовная по горизонтали (512×128, альфа)
  bubble       — пузырёк с бликом (128, альфа)
  sparkle      — четырёхлучевая искра (128, альфа)
  glow         — мягкое круглое свечение для ореолов (256, альфа)

Материалы PBR для SurfaceAppearance (color / normal / roughness / metalness):
  planks       — доски настила пирса с щелями, волокнами, сучками и гвоздями (1024)
  frame_metal  — крашеный металл рамы аквариума с потёртостями и царапинами (512)
  sand         — песок пляжа и дна (512)
"""

import math
import os

import numpy as np
from PIL import Image

OUT = os.path.dirname(os.path.abspath(__file__))
RNG = np.random.default_rng(20261221)


# --- Шум ---------------------------------------------------------------------------


def tile_noise(size, cells, rng=RNG, aspect=(1, 1)):
    """Бесшовный value-noise: случайная сетка cells×cells, плавная интерполяция."""
    h, w = size
    cy, cx = cells * aspect[0], cells * aspect[1]
    grid = rng.random((cy, cx))
    y = np.linspace(0, cy, h, endpoint=False)
    x = np.linspace(0, cx, w, endpoint=False)
    yi, xi = np.floor(y).astype(int), np.floor(x).astype(int)
    yf, xf = y - yi, x - xi
    yf = yf * yf * (3 - 2 * yf)
    xf = xf * xf * (3 - 2 * xf)
    y0, y1 = yi % cy, (yi + 1) % cy
    x0, x1 = xi % cx, (xi + 1) % cx
    a = grid[np.ix_(y0, x0)]
    b = grid[np.ix_(y0, x1)]
    c = grid[np.ix_(y1, x0)]
    d = grid[np.ix_(y1, x1)]
    xf2, yf2 = xf[None, :], yf[:, None]
    return (a * (1 - xf2) + b * xf2) * (1 - yf2) + (c * (1 - xf2) + d * xf2) * yf2


def fbm(size, base=4, octaves=5, rng=RNG, aspect=(1, 1)):
    total = np.zeros(size)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        total += amp * tile_noise(size, base * 2**o, rng, aspect)
        norm += amp
        amp *= 0.5
    return total / norm


def normalize(a):
    lo, hi = a.min(), a.max()
    return (a - lo) / (hi - lo + 1e-9)


def normal_from_height(height, strength):
    """Карта нормалей (OpenGL, +Y вверх) из высоты, бесшовно."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    n = np.stack([-dx, dy, np.ones_like(height)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(name, file, array, mode=None):
    folder = os.path.join(OUT, name)
    os.makedirs(folder, exist_ok=True)
    if array.dtype != np.uint8:
        array = (np.clip(array, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(array, mode).save(os.path.join(folder, file), optimize=True)


def gray(a):
    return np.clip(a, 0, 1)


def rgba_white(alpha):
    h, w = alpha.shape
    out = np.ones((h, w, 4))
    out[..., 3] = np.clip(alpha, 0, 1)
    return out


# --- Эффекты ------------------------------------------------------------------------


def caustics(size=512, points=28):
    """Каустика: яркие линии по границам ячеек Вороного на торе, слегка искривлённые."""
    pts = RNG.random((points, 2)) * size
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    warp = (fbm((size, size), 3, 4) - 0.5) * size * 0.14
    yy, xx = yy + warp, xx + np.roll(warp, size // 3, axis=0)
    d1 = np.full((size, size), 1e9)
    d2 = np.full((size, size), 1e9)
    for py, px in pts:
        for oy in (-size, 0, size):
            for ox in (-size, 0, size):
                d = np.hypot(yy - (py + oy), xx - (px + ox))
                closer = d < d1
                d2 = np.where(closer, d1, np.minimum(d2, d))
                d1 = np.where(closer, d, d1)
    edge = d2 - d1
    lines = np.exp(-edge / 9.0)
    # Мягкое размытие по соседям: свет на дне расплывчатый, а не нарисованный пером.
    for _ in range(2):
        lines = (lines * 4 + np.roll(lines, 1, 0) + np.roll(lines, -1, 0) + np.roll(lines, 1, 1) + np.roll(lines, -1, 1)) / 8
    return gray(normalize(lines) ** 1.6)


def lightrays(w=256, h=512):
    x = np.linspace(0, 1, w)
    rays = np.zeros(w)
    for _ in range(14):
        c, width, power = RNG.random(), RNG.uniform(0.01, 0.05), RNG.uniform(0.3, 1)
        rays += power * np.exp(-((x - c) ** 2) / (2 * width**2))
    rays = normalize(rays)
    fade = np.linspace(1, 0, h) ** 1.6
    edge = np.minimum(x, 1 - x) * 6
    alpha = np.clip(rays[None, :] * fade[:, None] * np.clip(edge, 0, 1)[None, :], 0, 1) * 0.85
    return rgba_white(alpha)


def foam(w=512, h=128):
    n = fbm((h, w), 6, 5, aspect=(1, 4))
    n2 = fbm((h, w), 16, 3, aspect=(1, 4))
    y = np.linspace(0, 1, h)[:, None]
    band = np.exp(-((y - 0.45) ** 2) / 0.05)
    alpha = np.clip((n * 0.7 + n2 * 0.5) * band * 1.8 - 0.45, 0, 1)
    return rgba_white(alpha)


def radial(size):
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    c = (size - 1) / 2
    return np.hypot(yy - c, xx - c) / c, yy, xx


def bubble(size=128):
    r, yy, xx = radial(size)
    rim = np.exp(-((r - 0.82) ** 2) / 0.006)
    body = np.clip(0.18 * (1 - r), 0, 1)
    c = (size - 1) / 2
    hl = np.exp(-(((yy - c * 0.55) ** 2 + (xx - c * 0.6) ** 2) / (size * 0.06) ** 2))
    alpha = np.clip(rim * 0.9 + body + hl, 0, 1) * (r < 1)
    return rgba_white(alpha)


def sparkle(size=128):
    r, yy, xx = radial(size)
    c = (size - 1) / 2
    ax = np.abs(xx - c) / c
    ay = np.abs(yy - c) / c
    star = np.exp(-ax * 18) * np.exp(-ay * 2.2) + np.exp(-ay * 18) * np.exp(-ax * 2.2)
    core = np.exp(-(r**2) / 0.02)
    return rgba_white(np.clip(star + core, 0, 1))


def glow(size=256):
    r, _, _ = radial(size)
    return rgba_white(np.clip((1 - r), 0, 1) ** 2.2)


# --- Материалы -------------------------------------------------------------------------


def planks(size=1024, boards=6):
    """Доски вдоль оси X: волокна, щели, сучки, гвозди; бесшовно."""
    h = w = size
    board_h = h // boards
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    board = (yy // board_h).astype(int)
    shade = np.zeros((h, w))
    for b in range(boards):
        shade[board == b] = RNG.uniform(-0.08, 0.08)
    grain = fbm((h, w), 8, 5, aspect=(1, 1))
    lines = np.sin((yy / h * 90 + grain * 6) * math.pi) * 0.5 + 0.5
    within = (yy % board_h) / board_h
    gap = np.clip(1 - np.minimum(within, 1 - within) * board_h / 3.0, 0, 1)
    height = 0.6 + 0.15 * lines + 0.1 * grain - 0.8 * gap
    knots = np.zeros((h, w))
    for _ in range(10):
        ky, kx = RNG.random() * h, RNG.random() * w
        for oy in (-h, 0, h):
            for ox in (-w, 0, w):
                d = np.hypot((yy - ky - oy) * 1.6, xx - kx - ox)
                knots += np.exp(-(d**2) / (2 * 14**2))
    height -= knots * 0.2
    nails = np.zeros((h, w))
    for b in range(boards):
        for nx in (w * 0.12, w * 0.62):
            for dy in (0.25, 0.75):
                cy, cx = b * board_h + board_h * dy, nx
                d = np.hypot(yy - cy, xx - cx)
                nails += (d < size / 170).astype(float)
    base = np.array([0.58, 0.42, 0.28])
    dark = np.array([0.36, 0.25, 0.16])
    t = np.clip(0.55 + 0.35 * (lines - 0.5) + shade[..., None][..., 0] + 0.2 * (grain - 0.5), 0, 1)
    color = dark + (base - dark) * t[..., None]
    color = color * (1 - 0.6 * gap[..., None]) * (1 - 0.35 * knots[..., None].clip(0, 1))
    color = np.where(nails[..., None] > 0, np.array([0.32, 0.3, 0.3]), color)
    rough = np.clip(0.75 + 0.15 * (grain - 0.5) + 0.2 * gap - 0.4 * nails, 0, 1)
    metal = np.clip(nails, 0, 1)
    height = np.where(nails > 0, height + 0.15, height)
    return color, normal_from_height(height, 4.0), rough, metal


def frame_metal(size=512):
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    brushed = fbm((size, size), 64, 2, aspect=(1, 1))
    brushed = np.roll(brushed, 0, axis=1)
    streak = normalize(tile_noise((size, size), 4, aspect=(1, 32)))
    wear = np.clip((fbm((size, size), 12, 4) - 0.68) * 8, 0, 1)
    scratches = np.zeros((size, size))
    for _ in range(40):
        y0, x0 = RNG.random() * size, RNG.random() * size
        ang = RNG.uniform(0, math.pi)
        length = RNG.uniform(20, 90)
        t = np.linspace(0, 1, 200)
        ys = (y0 + np.sin(ang) * length * t).astype(int) % size
        xs = (x0 + np.cos(ang) * length * t).astype(int) % size
        scratches[ys, xs] = 1
    paint = np.array([0.18, 0.22, 0.32])
    bare = np.array([0.62, 0.63, 0.66])
    mix = np.clip(wear + scratches, 0, 1)[..., None]
    color = paint * (0.92 + 0.08 * streak[..., None]) * (1 - mix) + bare * mix
    rough = np.clip(0.55 - 0.3 * mix[..., 0] + 0.1 * (brushed - 0.5), 0, 1)
    metal = np.clip(0.15 + 0.85 * mix[..., 0], 0, 1)
    height = 0.5 - 0.3 * scratches + 0.1 * wear
    return color, normal_from_height(height, 2.0), rough, metal


def sand(size=512):
    grains = tile_noise((size, size), 128)
    ripples_n = fbm((size, size), 3, 3)
    yy = np.mgrid[0:size, 0:size][0].astype(float)
    ripples = np.sin((yy / size * 24 + ripples_n * 3) * math.pi * 2) * 0.5 + 0.5
    height = 0.6 * ripples + 0.4 * grains
    base = np.array([0.93, 0.84, 0.64])
    color = base * (0.88 + 0.12 * ripples[..., None]) * (0.92 + 0.08 * grains[..., None])
    rough = np.full((size, size), 0.92) - 0.05 * grains
    return color, normal_from_height(height, 1.6), rough, np.zeros((size, size))


def save_material(name, maps):
    color, normal, rough, metal = maps
    save(name, f"{name}_color.png", color)
    save(name, f"{name}_normal.png", normal)
    save(name, f"{name}_roughness.png", gray(rough))
    save(name, f"{name}_metalness.png", gray(metal))


def main():
    save("caustics", "caustics.png", caustics())
    save("lightrays", "lightrays.png", lightrays())
    save("foam", "foam.png", foam())
    save("bubble", "bubble.png", bubble())
    save("sparkle", "sparkle.png", sparkle())
    save("glow", "glow.png", glow())
    save_material("planks", planks())
    save_material("frame_metal", frame_metal())
    save_material("sand", sand())
    print("готово:", OUT)


if __name__ == "__main__":
    main()
