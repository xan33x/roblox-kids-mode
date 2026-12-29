"""Крутящийся кубик для частиц: 4 × 4 кадра, белый с тенью на гранях, цвет задаёт игра.

blender --background --factory-startup --python-exit-code 1 --python art/voxel/cube_sheet.py
"""
import math
import os

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SIDE, GRID = 1024, 4
cell = SIDE // GRID
sheet = np.zeros((SIDE, SIDE, 4), np.float32)
sheet[..., :3] = 1
faces = [(a, s) for a in range(3) for s in (-1, 1)]
yy, xx = np.mgrid[0:cell, 0:cell]
px = (xx + 0.5) / cell * 2 - 1
py = (yy + 0.5) / cell * 2 - 1
for frame in range(GRID * GRID):
    # За 16 кадров четверть оборота: куб совпадает сам с собой, петля без шва.
    turn, lean = frame / 16 * math.pi / 2, 0.6
    ry = np.array([[math.cos(turn), 0, math.sin(turn)], [0, 1, 0], [-math.sin(turn), 0, math.cos(turn)]])
    rx = np.array([[1, 0, 0], [0, math.cos(lean), -math.sin(lean)], [0, math.sin(lean), math.cos(lean)]])
    m = rx @ ry
    col = np.zeros((cell, cell))
    alpha = np.zeros((cell, cell))
    h = 0.52
    for axis, side in faces:
        n = m[:, axis] * side
        if n[2] <= 0.01:
            continue
        a, b = [m[:, i] for i in range(3) if i != axis]
        center = n * h
        base = np.array([[a[0], b[0]], [a[1], b[1]]])
        uv = np.einsum("ij,jhw->ihw", np.linalg.inv(base), np.stack([px - center[0], py - center[1]]))
        inside = (np.abs(uv[0]) <= h) & (np.abs(uv[1]) <= h)
        light = 0.62 + 0.38 * max(0, float(n @ np.array([-0.35, 0.75, 0.56])))
        rim = np.maximum(np.abs(uv[0]), np.abs(uv[1])) > h * 0.84
        col[inside] = np.where(rim, min(1, light * 1.12), light)[inside]
        alpha[inside] = 1
    r, c = frame // GRID, frame % GRID
    y0, x0 = SIDE - (r + 1) * cell, c * cell
    sheet[y0 : y0 + cell, x0 : x0 + cell, :3] = np.where(alpha > 0, col, 1)[..., None]
    sheet[y0 : y0 + cell, x0 : x0 + cell, 3] = alpha
im = bpy.data.images.new("cube", SIDE, SIDE, alpha=True)
im.pixels.foreach_set(sheet.ravel())
im.filepath_raw, im.file_format = os.path.join(HERE, "cube_sheet.png"), "PNG"
im.save()
