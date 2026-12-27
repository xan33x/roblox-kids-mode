"""Картинки берега: накат волны (три вида), мокрый песок и следы краба.

/opt/homebrew/bin/blender -b -P art/harbor/shore.py -- surf_a surf_b surf_c wet_sand crab_track
Край волны — у верхней кромки картинки, море — у нижней. По бокам волна сходит на нет: берег
собирает client/Controllers/Surf из таких лоскутов, и каждый живёт сам по себе.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import bpy
from lagoon import cells, fractal, noise, smooth

HERE = os.path.dirname(os.path.abspath(__file__))


def save(name, rgba, pad=False):
    if pad:  # снизу пусто: в игре картинку двигают по берегу, и повтор не должен быть виден
        tail = np.repeat(rgba[-1:], rgba.shape[0], 0)
        tail[..., 3] = 0
        rgba = np.concatenate([rgba, tail], 0)
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.clip(rgba, 0, 1)[::-1].astype(np.float32).ravel())
    img.filepath_raw = os.path.join(HERE, "textures", name + ".png")
    img.file_format = "PNG"
    img.save()


def field(w, h):
    x, y = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    return x, y  # y растёт вниз, к морю


def spot(x, y, sx, sy, z):
    return np.stack([x * sx, y * sy, 0 * x + z], -1)


def edge(x, seed, rough):
    """Насколько край отстаёт от верхней кромки: языки, мелкая рябь и сход на нет по бокам."""
    lobes = 0.13 * noise(spot(x, 0 * x, 3.2, 1, seed), 1) + 0.06 * noise(spot(x, 0 * x, 9, 1, seed + 3), 2)
    fine = 0.016 * fractal(spot(x, 0 * x, 34, 1, seed + 5), 3, 3)
    side = np.abs(x * 2 - 1)
    return 0.17 + (lobes + fine) * rough + 0.62 * smooth(0.55, 1.0, side) ** 1.6


def surf(name, seed, holes):
    x, y = field(1024, 512)
    wide = 4.0  # лоскут во столько раз длиннее, чем глубже: ячейки пены круглые
    d = y - edge(x, seed, 1.0)  # 0 — край, больше — в сторону моря
    p = spot(x, y, 11 * wide, 11, seed + 0.5)
    p[..., 0] += 0.5 * noise(p * 0.6, 7)
    p[..., 1] += 0.5 * noise(p * 0.6, 8)
    d1, d2, _, _ = cells(p * holes, 5)
    q = p * holes * 2.3 + 9
    e1, e2, _, _ = cells(q, 6)
    # Кружево: стенки пузырей. У края они толстые и сливаются, к морю редеют и рвутся.
    near = np.exp(-np.clip(d, 0, None) / 0.13)
    patch = smooth(-0.25, 0.35, fractal(spot(x, y, 14, 3.5, seed + 2), 4, 9))
    lace = smooth(0.06 + 0.34 * near, 0.0, d2 - d1) * (0.3 + 0.7 * patch)
    fine = smooth(0.05 + 0.3 * near, 0.0, e2 - e1) * (0.25 + 0.6 * near)
    lip = smooth(0.034 + 0.02 * noise(spot(x, 0 * x, 24, 1, seed), 11), 0.006, d)
    foam = np.clip(np.maximum(np.maximum(lace, fine) * (0.35 + 0.65 * np.exp(-np.clip(d, 0, None) / 0.3)), lip), 0, 1)
    # Гуща пены сразу за краем: клочья разной ширины с дырками.
    clump = fractal(spot(x, y, 26, 9, seed + 7), 5, 21, gain=0.6) + 0.55 - np.clip(d, 0, None) / (0.1 + 0.07 * noise(spot(x, 0 * x, 5, 1, seed), 23))
    foam = np.maximum(foam, 0.9 * smooth(0.05, 0.45, clump) * (0.55 + 0.45 * smooth(0.0, 0.25, d2 - d1)))
    inside = smooth(0.0, 0.006, d)
    back = smooth(0.96, 0.4, y + 0.16 * noise(spot(x, y, 7, 2, seed + 9), 27))  # к морю сходит на нет
    side = smooth(1.0, 0.8, np.abs(x * 2 - 1))
    # Вода на песке: у края прозрачная плёнка, к морю гуще и синее — кромка моря под ней не видна.
    deep = smooth(0.02, 0.24, d + 0.03 * noise(spot(x, y, 16, 4, seed + 4), 25))
    film = 0.3 * smooth(0.0, 0.06, d) + 0.52 * deep
    alpha = inside * back * side * (film + (0.96 - film) * foam)
    water = np.array((0.48, 0.68, 0.67)) + (np.array((0.12, 0.44, 0.54)) - np.array((0.48, 0.68, 0.67))) * deep[..., None]
    white = np.array((0.97, 0.985, 1.0))
    shade = 1 - 0.12 * smooth(0.2, 0.9, foam) * smooth(0.0, 0.2, d)
    mix = (foam * 0.96 / (film + (0.96 - film) * foam + 1e-6))[..., None]
    save(name, np.concatenate([(water + (white - water) * np.clip(mix, 0, 1)) * shade[..., None], alpha[..., None]], -1), True)


def surf_a():
    surf("surf_a", 3.0, 0.9)


def surf_b():
    surf("surf_b", 21.0, 0.62)


def surf_c():
    surf("surf_c", 47.0, 1.15)


def wet_sand():
    """Мокрый песок: тёмный, край рваный, но мягкий, внутри следы стока."""
    x, y = field(1024, 512)
    d = y - edge(x, 11.0, 0.9) + 0.02 * fractal(spot(x, y, 40, 10, 2.0), 3, 5)
    rills = fractal(spot(x + 0.03 * noise(spot(x, y, 12, 5, 1.0), 3), y, 60, 4, 6.0), 4, 14)
    grain = fractal(spot(x, y, 160, 40, 8.0), 2, 17)
    line = smooth(0.03, 0.0, np.abs(d - 0.012))  # у самого края вода оставляет тёмную каёмку
    alpha = smooth(0.0, 0.05, d) * smooth(1.0, 0.7, y) * smooth(1.0, 0.75, np.abs(x * 2 - 1))
    alpha = alpha * np.clip(0.68 + 0.05 * rills + 0.07 * grain + 0.12 * line, 0, 1)
    c = np.array((0.36, 0.26, 0.17)) * (1 + 0.04 * rills + 0.1 * grain)[..., None]
    save("wet_sand", np.concatenate([c, alpha[..., None]], -1), True)


def crab_track():
    """След краба: два ряда уколов от ног. Тёмная ямка и светлый валик песка."""
    x, y = field(256, 256)
    dark, light = np.zeros_like(x), np.zeros_like(x)
    r = np.random.default_rng(5)
    for row, (cx, lean) in enumerate(((0.16, 0.5), (0.84, -0.5))):
        for k in range(4):
            px, py = cx + r.uniform(-0.05, 0.05), 0.13 + 0.245 * k + r.uniform(-0.03, 0.03)
            u, v = x - px, y - py
            a = lean + r.uniform(-0.25, 0.25)
            u, v = u * np.cos(a) + v * np.sin(a), v * np.cos(a) - u * np.sin(a)
            q = np.sqrt((u / 0.075) ** 2 + (v / 0.026) ** 2)
            dark = np.maximum(dark, smooth(1.1, 0.4, q))
            q = np.sqrt((u / 0.1) ** 2 + ((v - 0.022) / 0.042) ** 2)
            light = np.maximum(light, smooth(1.1, 0.5, q))
    light = light * (1 - dark)
    c = np.array((0.99, 0.9, 0.72)) * light[..., None] + np.array((0.34, 0.24, 0.14)) * dark[..., None]
    a = np.clip(light * 0.4 + dark * 0.75, 0, 1)
    save("crab_track", np.concatenate([c / np.clip(light + dark, 1e-3, None)[..., None], a[..., None]], -1))


if __name__ == "__main__":
    for name in sys.argv[sys.argv.index("--") + 1:]:
        globals()[name]()
