"""Склеивает кадры рендера в один лист: в репозитории хранятся только сводные листы.

Запуск: blender --background --python art/sheet.py -- <папка renders> <лист.png> <кадр1> <кадр2> ...
Кадры — имена png без расширения, ставятся в ряд слева направо.
"""

import os
import sys

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1 :]
folder, out, frames = os.path.abspath(args[0]), args[1], args[2:]
row = []
for name in frames:
    image = bpy.data.images.load(os.path.join(folder, name + ".png"))
    w, h = image.size
    pixels = np.array(image.pixels[:], np.float32).reshape(h, w, 4)
    row.append(pixels)
sheet = np.concatenate(row, axis=1)
h, w = sheet.shape[:2]
result = bpy.data.images.new("sheet", w, h, alpha=True)
result.pixels.foreach_set(sheet.ravel())
result.filepath_raw = os.path.join(folder, out)
result.file_format = "PNG"
result.save()
print("SHEET", out, w, h)
