"""Плитка со штырьками для кнопок и окон в стиле Stud UI. Картинка автора скила в нашей игре
не загружается, поэтому штырьки свои. 128×128, 4×4 штырька, бесшовная; цвет даёт сама кнопка.

blender --background --factory-startup --python-exit-code 1 --python art/ui/stud.py
"""

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from paint import save  # noqa: E402

K, CELL, COUNT = 8, 32, 4


def box(x, y, half=8.0, r=2.6):
    """Расстояние до края скруглённого квадрата, минус — внутри."""
    dx, dy = np.abs(x) - (half - r), np.abs(y) - (half - r)
    return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - r


def fill(d, soft=0.6):
    return np.clip(0.5 - d / soft, 0, 1)


y, x = np.mgrid[0 : CELL * K, 0 : CELL * K].astype(np.float32)
x, y = (x + 0.5) / K - CELL / 2, (y + 0.5) / K - CELL / 2
body = fill(box(x, y))
shadow = fill(box(x - 2.0, y - 2.4), 2.6) * (1 - body)  # падает вправо-вниз
top = body * (1 - fill(box(x - 1.4, y - 1.4)))
low = body * (1 - fill(box(x + 1.4, y + 1.4)))
light = np.maximum(body * 0.16, top * 0.78)
dark = np.maximum(shadow * 0.45, low * 0.42)
alpha = light + dark * (1 - light)
white = np.where(alpha > 0, light / np.maximum(alpha, 1e-6), 0)
cell = np.dstack([white * alpha] * 3 + [alpha])
cell = cell.reshape(CELL, K, CELL, K, 4).mean((1, 3))
cell[..., :3] /= np.maximum(cell[..., 3:], 1e-6)
tile = np.tile(cell, (COUNT, COUNT, 1))[::-1]  # Blender хранит строки снизу вверх
save(tile, os.path.join(HERE, "studs.png"))
back = np.array([60, 166, 255]) / 255
demo = np.tile(tile, (1, 3, 1))
demo = demo[..., :3] * demo[..., 3:] + back * (1 - demo[..., 3:])
demo = np.dstack([demo, np.ones(demo.shape[:2])]).repeat(3, 0).repeat(3, 1)
save(demo, sys.argv[-1] if sys.argv[-1].endswith(".png") else os.path.join(HERE, "studs_demo.png"))
