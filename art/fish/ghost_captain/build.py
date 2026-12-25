"""Ghost Captain — награда за Кракена, Legendary. Медуза-призрак утонувшего капитана: треуголка, повязка на глазу и крюк.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ghost_captain/build.py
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

TAU = math.tau
kit = fishkit.Kit("ghost_captain", {"Main": "#A6F7E4", "Light": "#F6FFFC", "Iris": "#FF8A2E", "Hat": "#232A66", "Gold": "#FFC93A"}, OUT, 15000)
for k in range(9):
    t = k / 8
    r = 0.62 * math.sin(math.pi * (0.2 + 0.32 * t))
    kit.blob((0, 0, 0.62 - 0.6 * t), (r, r * 0.95, 0.2))


def hem(u, v):
    """Подол лохмотьями: девять языков разной длины."""
    a = u * TAU
    long = 0.5 + 0.5 * math.cos(9 * a + 0.8 * math.sin(2 * a))
    r = 0.585 + 0.05 * math.cos(9 * a) * v + 0.13 * v
    return Vector((math.cos(a) * r, math.sin(a) * r * 0.95, 0.06 - v * (0.24 + 0.46 * long + 0.08 * math.sin(3 * a))))


sh.sheet(kit, hem, 90, 17, 0.044)
for k in range(5):
    a = (k + 0.3) / 5 * TAU
    c, s = math.cos(a), math.sin(a)
    sh.curve(kit, [(c * 0.26, s * 0.26, 0.0), (c * 0.36, s * 0.34, -0.4), (c * 0.22, s * 0.26, -0.72), (c * 0.36, s * 0.36, -1.06 - 0.08 * (k % 2))], 0.1, 0.03, 12)
sh.curve(kit, [(-0.5, -0.12, 0.14), (-0.82, -0.26, 0.04), (-0.96, -0.36, 0.28)], 0.12, 0.09, 8)
kit.blob((-0.97, -0.37, 0.36), (0.12, 0.1, 0.13))
kit.tube([((-0.88, -0.42, 0.36), 0.05), ((-0.8, -0.46, 0.44), 0.036)])
sh.curve(kit, [(0.5, -0.12, 0.14), (0.8, -0.24, 0.0), (0.94, -0.36, 0.16)], 0.12, 0.09, 8)
body = kit.fuse("Body", tris=9000, voxel=0.0215, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {-1: ((0, 0, 0.36), (-0.45, -0.88, 0.02))}, (0.15, 0.17, 0.06))
look = Vector((0.45, -0.88, 0.02)).normalized()  # повязка
at = skin.ray_cast(Vector((0, 0, 0.36)) + look * 2, -look)[0]
kit.rigid(kit.ellipsoid("Patch", at, (0.16, 0.17, 0.05), "Hat", fishkit.basis(look, fishkit.Z), 18, 8), "Body")
kit.smile(skin, sh.grin(0.14, 0.13, 1.5, 0.006), 0.018)
kit.blob((0.95, -0.37, 0.22), (0.12, 0.12, 0.09), None, "Hook")  # крюк
sh.curve(kit, [(0.95, -0.38, 0.28), (0.98, -0.42, 0.46), (0.88, -0.48, 0.62), (0.72, -0.5, 0.54), (0.72, -0.5, 0.42)], 0.045, 0.022, 14, "Hook")
kit.rigid(kit.fuse("Hook", tris=900, voxel=0.0155, smooth_iterations=2, group="Hook", mat="Gold"), "Body")
BASE = 0.62


def edge_of(a):
    side = 0.5 + 0.5 * np.cos(2 * a)  # 1 — концы шляпы слева и справа
    return 0.47 + 0.4 * side**1.6, side


def brim(u, v):
    a = u * TAU
    far, side = edge_of(a)
    r = 0.3 + (far - 0.3) * v
    return Vector((math.cos(a) * r, math.sin(a) * r * 0.95, BASE + (1 - side) * 0.46 * v**1.1 + side * 0.1 * v**2))


sh.sheet(kit, brim, 64, 9, 0.042, "Hat")
kit.blob((0, 0.02, BASE + 0.12), (0.4, 0.37, 0.28), None, "Hat")
kit.rigid(kit.fuse("Hat", tris=3000, voxel=0.021, smooth_iterations=2, group="Hat", mat="Hat"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    r, a = np.hypot(x, y / 0.95), np.arctan2(y / 0.95, x)
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    color = mix(color, rgb(colors["Light"]), step(0.0, 0.5, z) * step(0.0, -0.4, n[:, 1]) * 0.7)
    color = mix(color, rgb("#3FC9C9"), step(0.0, -0.5, z) * 0.85)
    color = mix(color, rgb("#2F7FC0"), step(-0.45, -1.0, z) * 0.85)
    inner = step(0.46, 0.4, r) * step(0.0, -0.1, z)
    color = mix(color, rgb("#C8A6FF"), inner * 0.8)
    folds = pk.glowline(np.sin(a * 4.5), 0.16) * step(0.12, -0.1, z) * (1 - inner)
    color = mix(color, rgb("#F6FFFC"), folds * 0.55)
    height -= folds * 0.006
    stars = pk.freckles(p, 0.12, 7, 0.4) * step(0.1, -0.05, z)
    color = mix(color, rgb("#F9FFD0"), stars * 0.9)
    strap = pk.glowline(z - (0.36 - 0.42 * (x - 0.25)), 0.024) * step(0.0, -0.1, y + 0.2 * x) * step(0.7, 0.5, r) * step(0.1, 0.16, z)
    color = mix(color, rgb("#232A66"), np.clip(strap * 1.4, 0, 1))
    color = pk.blush(color, p, (0.36, -0.44, 0.2), 0.09, 0.85, "#FF8FC0")
    sh.tint(mix(sh.flat(p, "#232A66"), rgb("#4A56B0"), step(0.3, 0.95, n[:, 2]) * 0.6), which, "Patch", color, height, rough, 0.3)
    far, side = edge_of(a)
    v = (r - 0.3) / (far - 0.3)
    tone = mix(sh.flat(p, "#232A66"), rgb("#151A44"), step(-0.1, 0.5, noise(p * 5, 3)) * 0.7)
    trim = step(0.86, 0.94, v) * step(BASE - 0.05, BASE, z)
    tone = mix(tone, rgb("#FFC93A"), trim)
    front = step(-0.25, -0.35, y)
    cx, cz = x, z - 0.88  # череп на шляпе
    skull = np.maximum(step(1.05, 0.95, np.hypot(cx / 0.105, cz / 0.095)), step(0.055, 0.048, np.abs(cx)) * step(-0.14, -0.13, cz) * step(0.0, -0.02, cz))
    holes = np.maximum(step(0.034, 0.026, np.hypot(np.abs(cx) - 0.043, cz + 0.005)), step(0.008, 0.005, np.abs(np.abs(cx) - 0.018)) * step(-0.08, -0.09, cz))
    bones = step(0.022, 0.015, np.abs(np.abs(cz + 0.03) - np.abs(cx) * 0.5)) * step(0.2, 0.19, np.abs(cx)) * step(0.1, 0.115, np.abs(cx))
    tone = mix(tone, rgb("#F6FFFC"), np.maximum(skull, bones) * front)
    tone = mix(tone, rgb("#232A66"), holes * skull * front)
    sh.tint(tone, which, "Hat", color, height, rough, 0.55)
    tone = mix(sh.flat(p, "#FFC93A"), rgb("#FFF3A8"), step(0.2, 0.9, n[:, 2]) * 0.6)
    sh.tint(tone, which, "Hook", color, height, rough, 0.1)
    return color, height, rough


def weights(co):
    k = (1 - fishkit.smooth(-0.8, 0.05, co.z)) * 0.8
    return {"Body": 1 - k, "Tail": k}


kit.finish({"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.0), (0, 0, 0.8)), "Tail": ("Body", (0, 0, 0.0), (0, 0, -1.2))}, weights, paint, body)
