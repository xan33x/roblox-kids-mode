"""Общее для картинок интерфейса: чтение рендера, контур, уменьшение, сборка атласа 4×4."""

import math

import bpy
import numpy as np

CELL = 256
INK = np.array([27, 35, 72], np.float32) / 255  # Ui.INK


def pixels(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    a = np.array(im.pixels[:], np.float32).reshape(im.size[1], im.size[0], 4)
    bpy.data.images.remove(im)
    return a


def grow(a, r):
    """Наибольшее значение в круге радиуса r: силуэт становится толще."""
    h, w = a.shape
    a = np.pad(a, r)  # иначе сдвиг переносит край картинки на другую сторону
    out = a.copy()
    for dy in range(-r, r + 1):
        half = int(math.sqrt(r * r - dy * dy))
        for dx in range(-half, half + 1, 2):
            out = np.maximum(out, np.roll(np.roll(a, dy, 0), dx, 1))
    return out[r : r + h, r : r + w]


def shrink(a, width, height):
    """Уменьшение усреднением по площади, с учётом прозрачности: края остаются гладкими."""
    pm = np.dstack([a[..., :3] * a[..., 3:4], a[..., 3:4]])

    def axis(x, n):
        old = x.shape[0]
        total = np.concatenate([np.zeros((1, *x.shape[1:]), x.dtype), np.cumsum(x, 0, dtype=np.float64)])
        at = np.linspace(0, old, n + 1)
        i = np.minimum(at.astype(int), old - 1)
        f = (at - i).reshape(-1, 1, 1)
        s = total[i] * (1 - f) + total[i + 1] * f
        return (s[1:] - s[:-1]) * (n / old)

    pm = axis(pm, height)
    pm = axis(pm.transpose(1, 0, 2), width).transpose(1, 0, 2)
    return np.dstack([pm[..., :3] / np.maximum(pm[..., 3:4], 1e-4), pm[..., 3:4]]).astype(np.float32)


def outline(a, r, height=CELL):
    """Тёмный контур толщиной r точек вокруг фигуры; r = 0 — только уменьшить до клетки."""
    al = a[..., 3]
    if r:
        edge = grow(al, r)
        rgb = a[..., :3] * al[..., None] + INK * (1 - al[..., None])
        a = np.dstack([rgb, np.maximum(edge, al)])
    return shrink(a, CELL, height)


def save(a, path):
    im = bpy.data.images.new("out", a.shape[1], a.shape[0], alpha=True)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    im.filepath_raw, im.file_format = path, "PNG"
    im.save()
    bpy.data.images.remove(im)


def atlas_save(cells, path):
    tall = cells[0].shape[0]
    atlas = np.zeros((tall * 4, CELL * 4, 4), np.float32)
    atlas[..., :3] = INK
    for i, cell in enumerate(cells):
        row, col = 3 - i // 4, i % 4
        atlas[row * tall : (row + 1) * tall, col * CELL : (col + 1) * CELL] = cell
    save(atlas, path)
