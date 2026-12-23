"""Наши значки, которых нет в библиотеке скила Stud UI, с такой же толстой тёмной обводкой.
Берёт готовый атлас icons.png, пишет stickers.png: 512×512, клетки по 256 — удочка, рыба,
якорь, гантель (порядок — STICKERS в client/Ui).

blender --background --factory-startup --python-exit-code 1 --python art/ui/stickers.py
"""

import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import save  # noqa: E402

CELL, RING, SHRINK = 256, 11, 0.86
INK = np.array([18, 20, 44]) / 255
im = bpy.data.images.load(os.path.join(HERE, "icons.png"))
im.colorspace_settings.name = "Non-Color"
src = np.array(im.pixels[:], np.float32).reshape(1024, 1024, 4)[::-1]


def cell(index):
    row, col = index // 4, index % 4
    return src[row * CELL : (row + 1) * CELL, col * CELL : (col + 1) * CELL]


def shrink(a):
    """Меньше и по центру: вокруг нужно место для обводки."""
    a = a.copy()
    a[..., :3] *= a[..., 3:]
    c = (np.arange(CELL) + 0.5 - CELL / 2) / SHRINK + CELL / 2 - 0.5
    lo = np.clip(np.floor(c).astype(int), 0, CELL - 2)
    f = np.clip(c - lo, 0, 1).astype(np.float32)
    ok = ((c >= 0) & (c <= CELL - 1)).astype(np.float32)
    a = a[lo] * (1 - f)[:, None, None] + a[lo + 1] * f[:, None, None]
    a = a[:, lo] * (1 - f)[None, :, None] + a[:, lo + 1] * f[None, :, None]
    return a * ok[:, None, None] * ok[None, :, None]


def grow(alpha):
    out = np.zeros_like(alpha)
    pad = np.pad(alpha, RING + 1)
    for dy in range(-RING - 1, RING + 2):
        for dx in range(-RING - 1, RING + 2):
            k = np.clip(RING + 0.5 - np.hypot(dx, dy), 0, 1)
            if k > 0:
                part = pad[RING + 1 + dy : RING + 1 + dy + CELL, RING + 1 + dx : RING + 1 + dx + CELL]
                out = np.maximum(out, part * k)
    return out


atlas = np.zeros((512, 512, 4), np.float32)
for i, index in enumerate((4, 6, 3, 2)):
    icon = shrink(cell(index))
    ring = grow(icon[..., 3])
    alpha = icon[..., 3] + ring * (1 - icon[..., 3])
    color = icon[..., :3] + INK * (ring * (1 - icon[..., 3]))[..., None]
    out = np.dstack([color / np.maximum(alpha, 1e-6)[..., None], alpha])
    out[alpha < 1e-4, :3] = INK
    row, col = i // 2, i % 2
    atlas[row * CELL : (row + 1) * CELL, col * CELL : (col + 1) * CELL] = out
save(atlas[::-1], os.path.join(HERE, "stickers.png"))
