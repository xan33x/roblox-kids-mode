"""Sphinx Ray — Затонувший город, Legendary. Скат-сфинкс: львиные лапы вперёд, полосатый золотисто-синий платок, крылья с узором.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sphinx_ray/build.py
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
from fishkit import mix, rgb, step  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("sphinx_ray", {"Main": "#FFB43A", "Light": "#FFF0CC", "Iris": "#18C8B4", "Nemes": "#2456D8", "Gem": "#22E6CC"}, OUT, 15000)
kit.blob((0, 0.0, 0), (0.44, 0.66, 0.22))
kit.blob((0, -0.34, 0.1), (0.32, 0.3, 0.26))
kit.blob((0, -0.6, 0.36), (0.33, 0.3, 0.33))  # голова
kit.blob((0, -0.84, 0.25), (0.19, 0.12, 0.12))
sh.cheeks(kit, 0.13, -0.8, 0.24, 0.13)
kit.blob((0, -0.93, 0.33), (0.07, 0.05, 0.05))
for s in (-1, 1):
    for k in range(15):  # крыло
        t = k / 14
        c = 0.68 * (1 - t) ** 0.62 + 0.08
        kit.blob((s * (0.22 + 0.98 * t), 0.08 + 0.3 * t * t + 0.05 * t, 0.02 + 0.28 * t**2), (0.12, c, 0.11 * (1 - t) + 0.045))
    kit.tube([((s * 0.24, -0.46, -0.06), 0.14), ((s * 0.25, -0.82, -0.12), 0.115), ((s * 0.25, -1.0, -0.12), 0.13)])  # лапы сфинкса
    for k in (-1, 0, 1):
        kit.blob((s * 0.25 + 0.085 * k, -1.09, -0.14), (0.055, 0.075, 0.07))
kit.tube([((0, 0.56, 0), 0.095), ((0.03, 0.86, 0.06), 0.065), ((-0.03, 1.12, 0.2), 0.055), ((0, 1.28, 0.42), 0.055)])
kit.blob((0, 1.3, 0.54), (0.11, 0.11, 0.16))  # львиная кисточка
body = kit.fuse("Body", tris=6600, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.4), {s: (s * 0.5, -0.86, 0.04) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.smile(skin, sh.grin(0.1, 0.225, 1.8), 0.016)
# Платок: купол, крылья по бокам, концы на груди, коса сзади
kit.blob((0, -0.53, 0.52), (0.4, 0.33, 0.27), None, "Nemes")
for s in (-1, 1):
    for k in range(6):
        t = k / 5
        kit.fin([((s * (0.345 + 0.17 * math.sin(math.pi * min(1, t * 1.15) * 0.62)), -0.48 + 0.05 * q, 0.58 - 0.46 * t), 0.115) for q in (0, 1)], 0.09, 1, "Nemes")
    kit.tube([((s * 0.44, -0.6, 0.12), 0.1), ((s * 0.36, -0.7, -0.02), 0.095)], "Nemes")
kit.tube([((0, -0.3, 0.52), 0.17), ((0, -0.14, 0.3), 0.12)], "Nemes")
nemes = kit.fuse("Nemes", tris=1900, voxel=0.021, smooth_iterations=2, group="Nemes", mat="Nemes")
cut = nemes.modifiers.new("cut", "BOOLEAN")  # вырез для лица
face = kit.ellipsoid("cutter", (0, -0.92, 0.32), (0.315, 0.36, 0.33), "Nemes", None, 24, 12)
cut.object, cut.operation = face, "DIFFERENCE"
fishkit.bpy.context.view_layer.objects.active = nemes
fishkit.bpy.ops.object.modifier_apply(modifier="cut")
fishkit.bpy.data.objects.remove(face)
kit.rigid(nemes, "Body")
fish = [kit.ellipsoid("_g", (0, -0.8, 0.7), (0.075, 0.075, 0.11), "Gem", None, 14, 8)]  # камень на лбу и на лапах
for s in (-1, 1):
    fish.append(kit.ellipsoid("_g", (s * 0.44, -0.12, 0.17), (0.09, 0.12, 0.05), "Gem", None, 14, 8))
kit.rigid(kit.join(fish, "Gem"), "Body")


def weights(co):
    k = fishkit.smooth(0.5, 0.95, co.y) if abs(co.x) < 0.3 else 0.0
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    top = step(-0.15, 0.2, n[:, 2])
    wing = step(0.36, 0.46, ax)
    bars = step(-0.15, 0.15, np.sin((ax - 0.42) * TAU / 0.235)) * wing
    color = mix(color, rgb("#2456D8"), bars * top * step(-0.42, -0.36, y - 0.3 * np.clip(ax - 0.22, 0, 1) ** 2))
    rim = step(1.12, 1.18, ax)
    color = mix(color, rgb("#FFE070"), rim)
    color = mix(color, rgb(colors["Light"]), (1 - top) * step(0.3, 0.36, ax) * 0.95)
    spine = pk.glowline(x, 0.1) * step(-0.12, 0.0, y) * step(0.7, 0.6, y) * top  # дорожка на спине
    color = mix(color, rgb("#D8641A"), step(0.3, 0.6, spine))
    face = pk.near(p, (0, -0.9, 0.24), (0.2, 0.2, 0.13)) * step(0.38, 0.34, z)
    color = mix(color, rgb(colors["Light"]), step(0.25, 0.4, face))
    color = mix(color, rgb("#A8401E"), pk.near(p, (0, -0.97, 0.345), (0.06, 0.06, 0.035)) > 0.45)
    toes = step(-0.98, -1.03, y) * step(0.0, -0.05, z)
    color = mix(color, rgb(colors["Light"]), toes)
    color = mix(color, rgb("#2456D8"), pk.glowline(y + 0.84, 0.04) * step(0.06, 0.0, z) * step(0.45, 0.4, ax))  # браслеты
    tuft = step(1.2, 1.24, y) * step(0.4, 0.46, z)
    color = mix(color, rgb("#2456D8"), tuft)
    color = pk.blush(color, p, (0.22, -0.84, 0.26), 0.07, 0.8, "#FF7F6F")
    a = np.where(y < -0.38, z - 0.35 * ax, z + 0.3 * y)
    cloth = mix(sh.flat(p, "#FFC03A"), rgb(colors["Nemes"]), step(-0.15, 0.15, np.sin(a * TAU / 0.17)))
    brow = step(-0.62, -0.68, y) * pk.glowline(np.hypot(x, (z - 0.32) * 0.95) - 0.34, 0.055) * step(0.4, 0.5, z)
    cloth = mix(cloth, rgb("#FFC03A"), step(0.3, 0.6, brow))
    sh.tint(cloth, which, "Nemes", color, height, rough, 0.3)
    sh.tint(sh.flat(p, colors["Gem"]), which, "Gem", color, height, rough, 0.05)
    return color, height, rough


kit.finish({"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.6, 0), (0, 0.45, 0)), "Tail": ("Body", (0, 0.45, 0), (0, 1.35, 0.2))}, weights, paint, body)
