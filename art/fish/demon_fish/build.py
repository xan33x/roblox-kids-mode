"""Demon Fish — награда за Кракена, Legendary. Рыба-демон: рога, крылья летучей мыши, хвост со стрелкой и клыкастая ухмылка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/demon_fish/build.py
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
kit = fishkit.Kit("demon_fish", {"Main": "#D91F3C", "Light": "#FFB38A", "Iris": "#FFE02E", "Horn": "#2A1236"}, OUT, 15000)
sh.trunk(kit, -0.92, 0.62, 0.2, 0.42, 0.62, 0.84, 0.02, 0.18)
kit.blob((0, -0.66, 0.02), (0.4, 0.32, 0.4))
kit.blob((0, -0.8, -0.22), (0.33, 0.24, 0.15))  # тяжёлая челюсть
sh.cheeks(kit, 0.27, -0.76, -0.1, 0.17)
for s in (-1, 1):  # злые брови
    kit.tube([((s * 0.1, -0.96, 0.2), 0.06), ((s * 0.26, -0.88, 0.3), 0.075), ((s * 0.42, -0.68, 0.38), 0.055)])
    # Крыло: плечо, кисть и три пальца, между ними перепонка.
    root, wrist = Vector((s * 0.34, -0.12, 0.14)), Vector((s * 0.86, -0.06, 0.62))
    tips = [Vector((s * 1.42, 0.18, 0.66)), Vector((s * 1.34, 0.34, 0.2)), Vector((s * 0.98, 0.42, -0.14)), Vector((s * 0.46, 0.36, -0.02))]
    kit.tube([(root, 0.1), (root.lerp(wrist, 0.5) + Vector((0, -0.04, 0.05)), 0.075), (wrist, 0.07)])
    for tip in tips[:3]:
        kit.tube([(wrist, 0.055), (wrist.lerp(tip, 0.5) + Vector((0, 0, 0.03)), 0.045), (tip, 0.03)])

    def skin_of(u, v):
        """u — от кисти к телу через пальцы, v — от кости к зубчатому краю."""
        k = min(int(u * 3), 2)
        f = u * 3 - k
        a, b = tips[k], tips[k + 1]
        edge = a.lerp(b, f) + (wrist.lerp(root, 0.6) - a.lerp(b, f)) * 0.42 * math.sin(math.pi * f) * 0.8
        start = wrist.lerp(root, max(0, u * 3 - 2)) if k == 2 else wrist
        return start.lerp(edge, v)

    sh.sheet(kit, skin_of, 36, 13, 0.034)
for k in range(6):  # гребень-пламя
    y = -0.36 + 0.17 * k
    z = 0.42 - 0.28 * ((y + 0.1) / 0.8) ** 2 - (0.05 if k > 3 else 0)
    kit.tube([((0, y, z - 0.05), 0.09), ((0, y + 0.1, z + 0.14 + 0.05 * math.sin(k * 1.3)), 0.045), ((0, y + 0.2, z + 0.22 + 0.06 * math.sin(k * 1.3)), 0.02)])
TAIL = sh.curve(kit, [(0, 0.5, 0.0), (0, 0.84, 0.0), (0.05, 1.12, 0.12), (-0.02, 1.26, 0.38), (0, 1.2, 0.6)], 0.2, 0.05, 14)
top = TAIL[-1]
sh.sheet(kit, lambda u, v: top + Vector((0, (2 * u - 1) * 0.25 * (1 - v), 0.38 * v - 0.13 * abs(2 * u - 1) * (1 - v))), 14, 12, 0.042)  # стрелка
body = kit.fuse("Body", tris=11800, voxel=0.0215, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.08), {s: (s * 0.68, -0.72, 0.06) for s in (-1, 1)}, (0.15, 0.15, 0.058))
arc = sh.grin(0.25, -0.2, 1.5)
kit.smile(skin, arc, 0.02)
row = []
for x, L in ((-0.2, 0.09), (-0.12, 0.15), (0.12, 0.15), (0.2, 0.09)):
    at = fishkit.project(skin, Vector((x, -1, -0.19 + 1.5 * x * x)), fishkit.FRONT)
    row.append((at + Vector((0, -0.008, 0)), (0, -0.12, -1), L))
for x in (-0.05, 0.05):
    at = fishkit.project(skin, Vector((x, -1, -0.21)), fishkit.FRONT)
    row.append((at + Vector((0, -0.008, 0)), (0, -0.1, 1), 0.08))
kit.rigid(sh.spikes(kit, row, 0.03), "Body")
for s in (-1, 1):
    pts = sh.spline([(s * 0.2, -0.52, 0.36), (s * 0.4, -0.46, 0.6), (s * 0.5, -0.54, 0.86), (s * 0.4, -0.74, 1.04)], 10)
    kit.tube([(q, 0.115 * (1 - i / 9) ** 0.75 + 0.02) for i, q in enumerate(pts)], "Horn")
kit.rigid(kit.fuse("Horn", tris=1300, voxel=0.019, smooth_iterations=2, group="Horn", mat="Horn"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    color = mix(color, rgb("#7A0F3F"), step(0.0, 0.42, z + noise(p * 3, 4) * 0.08) * 0.85)
    cell = sh.scales(y, z, 0.115)
    scale = step(0.42, 0.62, cell) * step(0.4, 0.34, ax) * step(-0.5, -0.35, y) * step(0.7, 0.55, y)
    color = mix(color, rgb("#5A0A38"), scale * 0.5)
    height -= scale * 0.006
    belly = step(-0.1, -0.26, z) * step(0.42, 0.36, ax) * step(0.62, 0.45, y)
    color = mix(color, rgb(colors["Light"]), belly * 0.9)
    flame = step(0.0, 0.12, 0.1 * np.sin(y * 17) + 0.05 * np.sin(y * 31) - (z - 0.02)) * step(-0.2, -0.05, z) * step(-0.35, -0.15, y) * step(0.36, 0.3, ax) * step(0.6, 0.45, y)
    color = mix(color, rgb("#FF8A1F"), flame * 0.75)
    wing = step(0.44, 0.54, ax) * step(-0.3, -0.18, y)
    tone = mix(sh.flat(p, "#3A1450"), rgb("#8F2FA8"), step(0.6, 1.4, ax))
    tone = mix(tone, rgb("#FF4F7F"), pk.glowline(noise(p * 4.5, 7), 0.07) * 0.5)
    color = color * (1 - wing[:, None]) + tone * wing[:, None]
    spine = np.clip(step(0.03, 0.12, z - (0.42 - 0.28 * ((y + 0.1) / 0.8) ** 2)) * step(0.1, 0.07, ax) * step(-0.4, -0.3, y) * step(0.8, 0.7, y), 0, 1)
    color = mix(color, rgb("#FF9A2E"), spine)
    arrow = step(0.56, 0.66, z) * step(0.85, 0.95, y)
    color = mix(color, rgb("#3A1450"), arrow)
    brow = step(0.24, 0.3, z) * step(-0.62, -0.74, y) * step(0.46, 0.5, 1 - ax)
    color = mix(color, rgb("#5A0A38"), brow * 0.7)
    color = pk.blush(color, p, (0.36, -0.82, -0.08), 0.09, 0.8, "#FF7F5F")
    tone = mix(sh.flat(p, "#2A1236"), rgb("#7A4FB8"), step(0.2, 0.9, n[:, 0] * 0.5 + n[:, 2] * 0.6))
    ring = pk.glowline(np.mod(z * 9 + ax * 4, 1) - 0.5, 0.14)
    tone = mix(tone, rgb("#FF7F2E"), step(0.8, 1.02, z) * 0.9)
    sh.tint(mix(tone, rgb("#120518"), ring * 0.7), which, "Horn", color, height, rough, 0.12, (-0.006 * ring).astype(np.float32))
    sh.white(which, "Teeth", color, height, "#FFFBEA")
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.2), sh.bend(0.3, 0.95), paint, body)
