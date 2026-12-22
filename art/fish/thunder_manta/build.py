"""Thunder Manta — Глубокая синева, Mythic. Грозовая манта: зубчатые крылья-молнии, шлейф из туч и заряд на рогах.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/thunder_manta/build.py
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
kit = fishkit.Kit("thunder_manta", {"Main": "#2F2A6F", "Light": "#FFF2A8", "Iris": "#FFE83A", "Cloud": "#C8D0F0", "Orb": "#FFF27A"}, OUT, 15000)
kit.blob((0, -0.1, 0.0), (0.4, 0.62, 0.22))
kit.blob((0, -0.4, 0.04), (0.36, 0.38, 0.22))
sh.cheeks(kit, 0.22, -0.56, -0.05, 0.14)
for s in (-1, 1):
    for k in range(17):  # крыло с зубцами по задней кромке
        t = k / 16
        lead = -0.5 + 0.34 * t**1.3
        saw = 0.2 * (1 - np.mod(t * 3.2, 1.0))
        trail = 0.42 - 0.34 * t + float(saw) * (1 - 0.4 * t)
        c = (lead + trail) / 2
        kit.blob((s * (0.2 + 1.08 * t), c, 0.03 + 0.24 * t**1.7), (0.07, max(0.05, (trail - lead) / 2), 0.1 * (1 - t) + 0.034))
    kit.tube([((s * 0.2, -0.66, 0.0), 0.09), ((s * 0.28, -0.9, 0.05), 0.065), ((s * 0.2, -1.06, 0.14), 0.05)])
kit.tube([((0, 0.44, 0.0), 0.1), ((0, 0.8, 0.02), 0.06), ((0, 1.06, 0.03), 0.05)])
for a, b in (((0, 1.04, 0.03), (0, 1.2, 0.16)), ((0, 1.2, 0.16), (0, 1.22, 0.02)), ((0, 1.22, 0.02), (0, 1.46, 0.14))):  # хвост-молния
    kit.tube([(a, 0.06), (b, 0.05)])
sh.fin(kit, (0, 0.24, 0.16), (0, 0.46, 0.4), 0.1, 0.035)
body = kit.fuse("Body", tris=7600, voxel=0.019, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.42, 0.06), {s: (s * 0.72, -0.62, 0.3) for s in (-1, 1)}, (0.13, 0.145, 0.055))
kit.smile(skin, sh.grin(0.15, -0.06, 1.0), 0.016)
rnd = np.random.default_rng(6)
for s in (-1, 1):  # тучки на крыльях
    for i in range(9):
        t = 0.24 + 0.5 * rnd.random()
        x, y = s * (0.2 + 1.08 * t), 0.02 + 0.22 * rnd.random() - 0.1 * t
        r = 0.085 + 0.05 * rnd.random()
        kit.blob((x, y, 0.13 + 0.24 * t**1.7), (r, r, r * 0.8), None, "Cloud")
for i in range(8):
    y = 0.5 + 0.055 * i
    r = 0.12 - 0.008 * i
    kit.blob(((rnd.random() - 0.5) * 0.12, y, 0.03 + (rnd.random() - 0.5) * 0.07), (r, r, r * 0.85), None, "Cloud")
cloud = kit.fuse("Cloud", tris=2500, voxel=0.0185, smooth_iterations=2, group="Cloud", mat="Cloud")
WEIGHTS = lambda co: (lambda k: {"Body": 1 - k, "Tail": k})(fishkit.smooth(0.42, 0.9, co.y) if abs(co.x) < 0.3 else 0.0)  # noqa: E731
sh.follow(kit, cloud, WEIGHTS)
orbs = [kit.ellipsoid("_orb", (s * 0.18, -1.1, 0.2), (0.095, 0.095, 0.095), "Orb", None, 14, 9) for s in (-1, 1)]
kit.rigid(kit.join(orbs, "Orbs"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    top = step(-0.2, 0.15, n[:, 2])
    color = mix(color, rgb("#5F3FD0"), step(0.4, 1.15, ax) * 0.85)
    color = mix(color, rgb("#141238"), step(0.0, 0.6, noise(p * 3, 3)) * 0.6)
    t = np.clip((ax - 0.2) / 1.08, 0, 1)
    zig = (np.abs(np.mod(t * 4.2, 1) - 0.5) - 0.25) * 0.5
    for off, w in ((-0.2, 0.017), (0.06, 0.013)):  # молнии вдоль крыла
        d = np.abs(y - off - 0.26 * t - zig * (0.7 + 0.5 * t))
        bolt = pk.glowline(d, w * 2.6) * step(0.06, 0.16, t) * step(1.0, 0.92, t) * top
        color = mix(color, rgb("#FFD21F"), bolt * 0.75)
        color = mix(color, rgb("#FFFFE0"), np.clip(pk.glowline(d, w) * 1.4, 0, 1) * step(0.06, 0.16, t) * step(1.0, 0.92, t) * top)
    under = (1 - top) * step(0.6, 0.4, y)
    color = mix(color, rgb("#8F9AE8"), under * 0.8)
    color = mix(color, rgb("#FFE83A"), np.clip(step(1.16, 1.24, ax) + step(1.0, 1.06, y) + step(0.3, 0.38, z) * step(0.3, 0.2, ax) * step(0.2, 0.26, y), 0, 1))
    color = mix(color, rgb("#FFE83A"), step(-0.84, -0.98, y) * step(0.1, 0.14, ax))
    color = pk.blush(color, p, (0.31, -0.64, -0.03), 0.08, 0.75, "#FF7FC0")
    tone = mix(np.tile(rgb("#E8ECFF"), (len(p), 1)), rgb("#6F74B0"), step(0.2, -0.7, n[:, 2]) * 0.9)
    tone = mix(tone, rgb("#FFF08A"), step(0.3, 0.7, noise(p * 6, 8)) * step(0.3, -0.4, n[:, 2]) * 0.7)
    sh.tint(tone, which, "Cloud", color, height, rough, 0.85)
    tone = mix(np.tile(rgb("#FFFFF0"), (len(p), 1)), rgb("#FFE03A"), step(0.6, 0.0, n[:, 2] * 0.5 - n[:, 1] * 0.5))
    sh.tint(tone, which, "Orbs", color, height, rough, 0.05)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.4, 1.4), WEIGHTS, paint, body)
