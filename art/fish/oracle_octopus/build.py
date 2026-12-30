"""Oracle Octopus — Затонувший город, Secret. Мудрый осьминог: третий глаз горит, покрывало с золотой каймой, вокруг парят таблички с рунами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/oracle_octopus/build.py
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
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("oracle_octopus", {"Main": "#8A5CF6", "Light": "#FFB8EC", "Iris": "#FFC21F", "Gold": "#FFAE22", "Veil": "#FFF6E4", "Slab": "#F2ECDC", "Third": "#22E6CC"}, OUT, 15000)
kit.blob((0, 0.08, 0.72), (0.48, 0.48, 0.52))
kit.blob((0, 0.0, 0.32), (0.4, 0.37, 0.27))
sh.cheeks(kit, 0.23, -0.27, 0.42, 0.16)
ARMS = sh.tentacles(kit, 8, 0.16, 0.58, 0.4, 0.155, curl=0.36, tip=0.05, sway=0.07)
body = kit.fuse("Body", tris=6000, voxel=0.0215, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.0, 0.58), {s: (s * 0.66, -0.76, 0.0) for s in (-1, 1)}, (0.155, 0.18, 0.06))
kit.smile(skin, sh.grin(0.09, 0.37, 2.2), 0.017)


def veil(u, v):
    """Покрывало: шапкой по голове, сзади спадает и расходится."""
    a = (u - 0.5) * (4.05 - 0.35 * v)
    phi = 0.1 + 1.6 * min(1, v / 0.7)
    fall = max(0.0, v - 0.7) / 0.3
    r = 0.5 * math.sin(phi) + 0.12 * fall
    return Vector((math.sin(a) * r, 0.08 + math.cos(a) * r, 0.72 + 0.54 * math.cos(phi) - 0.3 * fall))


sh.sheet(kit, veil, 32, 18, 0.06, "Veil")
kit.rigid(kit.fuse("Veil", tris=2200, voxel=0.0215, smooth_iterations=2, group="Veil", mat="Veil"), "Body")
BONES, WEIGHTS = sh.arm_rig(ARMS, sh.octo_bones(), sh.octo_weights)
for _, pts in ARMS:  # кольца на щупальцах
    (a, ra), (b, _) = pts[6], pts[7]
    d = (b - a).normalized()
    side = d.cross(Vector((0.1, 0.2, 1))).normalized()
    up = side.cross(d)
    kit.tube([(a + (side * math.cos(q) + up * math.sin(q)) * ra * 1.12, 0.045) for q in [k / 12 * TAU for k in range(13)]], "Gold")
rings = kit.fuse("Rings", tris=1500, voxel=0.019, smooth_iterations=1, group="Gold", mat="Gold")
sh.follow(kit, rings, WEIGHTS)
look = Vector((0, -0.94, 0.42)).normalized()  # третий глаз
at = skin.ray_cast(Vector((0, 0.08, 0.82)) + look * 2, -look)[0]
rot = fishkit.basis(look, fishkit.Z)
frame = [kit.ellipsoid("_t", at + look * 0.005, (0.17, 0.22, 0.06), "Gold", rot, 20, 8)]
for k in range(7):  # лучи вокруг глаза
    q = 0.35 + k / 6 * (math.pi - 0.7)
    frame.append(kit.ellipsoid("_t", at + rot @ Vector((math.cos(q) * 0.2, math.sin(q) * 0.25, 0)), (0.035, 0.035, 0.06), "Gold", rot, 8, 5))
kit.rigid(kit.join(frame, "Frame"), "Body")
kit.rigid(kit.ellipsoid("Third", at + look * 0.045, (0.125, 0.165, 0.05), "Third", rot, 18, 8), "Body")
SLABS = [Vector(q) for q in ((-0.8, -0.22, 0.66), (0.8, -0.22, 0.66), (-0.62, -0.1, 1.22), (0.62, -0.1, 1.22))]
slabs = []
for q in SLABS:  # таблички парят у головы
    o = sh.box(kit, q, (0.17, 0.05, 0.23), fishkit.Matrix.Rotation(-0.25 * math.copysign(1, q.x), 3, "Z"), "Slab")
    o.data.polygons.foreach_set("use_smooth", [False] * 6)
    o.data.materials[0] = kit.mats["Slab"]
    slabs.append(o)
kit.rigid(kit.join(slabs, "Slab"), "Body")
RUNES = [np.array([[c == "#" for c in row] for row in rune.split()], np.float32) for rune in ("#.# #.# ### .#. .#.", ".#. #.# .#. #.# .#.", "### ..# .## .#. ###", ".#. ### .#. #.# #.#")]


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#6A35E0"), step(0.3, 0.05, z))
    arms = step(0.24, 0.08, z) * step(0.3, 0.4, np.hypot(x, y))
    out = np.hypot(x, y) - 0.55
    color = mix(color, rgb(colors["Light"]), arms * step(0.15, 0.24, out + 0.4 * np.clip(z + 0.1, 0, 1)))
    color = pk.blush(color, p, (0.33, -0.4, 0.43), 0.09, 0.85, "#FF6FB8")
    a, r = np.arctan2(x, y - 0.08), np.hypot(x, y - 0.08)
    hem = np.maximum(step(0.46, 0.44, z), step(1.66, 1.72, np.abs(a) + 0.15 * step(0.7, 0.4, z)) * step(0.16, 0.2, r))
    cloth = mix(sh.flat(p, colors["Veil"]), rgb("#1C78D8"), step(0.6, 0.58, z))
    cloth = mix(cloth, rgb("#FFAE22"), hem)
    sh.tint(cloth, which, "Veil", color, height, rough, 0.5)
    gold = sh.flat(p, colors["Gold"])
    sh.tint(gold, which, "Rings", color, height, rough, 0.1)
    sh.tint(gold, which, "Frame", color, height, rough, 0.1)
    q = (p - np.array(tuple(at), np.float32)) @ np.array(rot, np.float32)
    eye = mix(sh.flat(p, "#22E6CC"), rgb("#1A1050"), step(1.0, 0.8, np.hypot(q[:, 0] / 0.036, q[:, 1] / 0.09)))
    sh.tint(eye, which, "Third", color, height, rough, 0.04)
    slab = sh.flat(p, colors["Slab"])
    for k, at_slab in enumerate(SLABS):
        c = math.copysign(0.25, at_slab.x)
        u = (x - at_slab.x) * math.cos(c) - (y - at_slab.y) * math.sin(c)
        i, j = np.floor((at_slab.z + 0.2 - z) / 0.08).astype(int), np.floor((u + 0.12) / 0.08).astype(int)
        on = (i >= 0) & (i < 5) & (j >= 0) & (j < 3) & (np.abs(u) < 0.2) & (n[:, 1] < -0.5)
        slab = mix(slab, rgb("#22E6CC"), np.where(on, RUNES[k][np.clip(i, 0, 4), np.clip(j, 0, 2)], 0))
    sh.tint(slab, which, "Slab", color, height, rough, 0.5)
    return color, height, rough


kit.finish(BONES, WEIGHTS, paint, body)
