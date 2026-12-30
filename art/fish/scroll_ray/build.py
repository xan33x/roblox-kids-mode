"""Scroll Ray — Затонувший город, Uncommon. Скат — развёрнутая карта сокровищ: края свёрнуты в свитки, на спине острова и крестик.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/scroll_ray/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402
kit = fishkit.Kit("scroll_ray", {"Main": "#FFC290", "Light": "#FFE4CC", "Iris": "#12A89A", "Rod": "#FFA41F"}, OUT, 5000)
WIDE, Y0, Y1 = 0.78, -0.5, 0.52


def wave(x):
    """Полотно чуть выгнуто горбиком: карту видно и сбоку."""
    return 0.06 - 0.2 * (x / WIDE) ** 2


sh.sheet(kit, lambda u, v: Vector(((u * 2 - 1) * WIDE, Y0 + (Y1 - Y0) * v, wave((u * 2 - 1) * WIDE))), 26, 16, 0.05)
for s in (-1, 1):  # свёрнутые края
    c = Vector((s * (WIDE + 0.04), 0, wave(WIDE) + 0.1))
    for k in range(15):
        kit.blob(c + Vector((0, Y0 - 0.04 + (Y1 - Y0 + 0.08) * k / 14, 0)), (0.135, 0.06, 0.135))
kit.blob((0, -0.36, 0.06), (0.32, 0.34, 0.17))
kit.blob((0, -0.56, 0.01), (0.24, 0.16, 0.11))
for s in (-1, 1):
    kit.blob((s * 0.18, -0.46, 0.18), (0.15, 0.15, 0.13))
    sh.fin(kit, (s * 0.12, 0.5, 0.0), (s * 0.3, 0.7, 0.0), 0.11, 0.09, 0.045, 2, 5)
kit.tube([((0, 0.46, 0.0), 0.1), ((0, 0.8, 0.02), 0.065), ((0, 1.08, 0.06), 0.055)])
for s in (-1, 1):  # кончик хвоста — ленточка
    sh.fin(kit, (0, 1.06, 0.06), (s * 0.17, 1.32, 0.09), 0.07, 0.075, 0.045, 2, 5)
body = kit.fuse("Body", tris=3500, voxel=0.0195, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.18, -0.46, 0.18), (s * 0.42, -0.78, 0.42)) for s in (-1, 1)}, (0.13, 0.145, 0.055), far=0.7)
kit.smile(skin, sh.grin(0.17, -0.02, 0.8), 0.021)
for s in (-1, 1):  # золотые палочки свитка
    c = Vector((s * (WIDE + 0.04), 0, wave(WIDE) + 0.1))
    for y, d in ((Y0 - 0.06, -1), (Y1 + 0.06, 1)):
        kit.tube([(c + Vector((0, y, 0)), 0.06), (c + Vector((0, y + d * 0.1, 0)), 0.055)], "Rod")
        kit.blob(c + Vector((0, y + d * 0.16, 0)), (0.095, 0.08, 0.095), None, "Rod")
kit.rigid(kit.fuse("Rod", tris=560, voxel=0.019, smooth_iterations=2, group="Rod", mat="Rod"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    ax = np.abs(x)
    top = step(0.1, 0.4, n[:, 2]) * step(WIDE - 0.1, WIDE - 0.14, ax) * step(Y1 + 0.02, Y1 - 0.02, y) * step(-0.52, -0.46, y)
    head = step(1.05, 0.95, np.hypot(x / 0.36, (y + 0.42) / 0.36))
    field = top * (1 - head)
    # Карта: море, острова с берегом, пунктир и крестик.
    land = np.maximum.reduce([pk.near(p * np.array((1, 1, 0), np.float32), (a, b, 0), r) for a, b, r in
                              ((-0.42, 0.2, 0.2), (-0.5, -0.16, 0.13), (0.42, 0.26, 0.24), (0.52, 0.06, 0.12), (0.0, 0.34, 0.1))]) + noise(p * 5, 3) * 0.12
    sea = np.tile(rgb("#5FD6C8"), (len(p), 1))
    chart = mix(sea, rgb("#FFE7B8"), step(0.3, 0.33, land))
    chart = mix(chart, rgb("#3DBB45"), step(0.5, 0.53, land) * step(0.2, 0.22, np.hypot(x - 0.42, y - 0.26)))
    edge = np.clip(step(WIDE - 0.24, WIDE - 0.2, ax) + step(Y1 - 0.12, Y1 - 0.08, y), 0, 1)  # поля карты
    chart = mix(chart, rgb(colors["Main"]), edge)
    path = np.abs(y - (0.16 - 0.16 * np.cos((x + 0.4) * 3.9))) / 1.2
    dots = step(0.035, 0.025, path) * step(-0.2, 0.0, np.sin((x + 0.4) * 34)) * step(-0.4, -0.36, x) * step(0.3, 0.27, x)
    u, v = np.abs((x - 0.42) - (y - 0.26)) / 1.41, np.abs((x - 0.42) + (y - 0.26)) / 1.41
    cross = step(0.044, 0.036, np.minimum(u, v)) * step(0.21, 0.19, np.maximum(u, v))
    chart = mix(chart, rgb("#E8352F"), np.maximum(dots, cross))
    color = color * (1 - field[:, None]) + chart * field[:, None]
    # Свитки: завиток на торцах и тёмная кромка.
    roll = step(WIDE - 0.14, WIDE - 0.1, ax)
    q = np.hypot(ax - WIDE - 0.04, z - wave(WIDE) - 0.1)
    end = step(0.6, 0.8, np.abs(n[:, 1])) * roll
    color = mix(color, rgb("#D98A3A"), end * step(0.0, 0.3, np.sin(q * 90 + np.arctan2(z - wave(WIDE) - 0.1, ax - WIDE))))
    color = mix(color, rgb("#F0A860"), roll * step(-0.1, -0.5, n[:, 2]))
    color = mix(color, rgb(colors["Light"]), step(-0.2, -0.5, n[:, 2]) * (1 - roll) * step(0.6, 0.5, y))
    tail = step(0.6, 0.66, y)
    color = mix(color, rgb("#F0453A"), tail)
    color = mix(color, rgb("#FFA41F"), tail * step(0.06, 0.05, np.abs(y - 1.0)))
    color = pk.blush(color, p, (0.27, -0.62, 0.04), 0.085, 0.95, "#FF7F7A")
    sh.tint(np.tile(rgb("#FFA41F"), (len(p), 1)), which, "Rod", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.bones(-0.4, 0.4, 1.2), sh.bend(0.5, 0.9), paint, body)
