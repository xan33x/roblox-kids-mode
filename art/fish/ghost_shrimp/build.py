"""Ghost Shrimp — Причал, Secret. Призрачная креветка: бледная, внутри горит бирюзовая жилка, длинные усы.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ghost_shrimp/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#DDF3FF", "Light": "#FFFFFF", "Iris": "#23E0FF"}
kit = fishkit.Kit("ghost_shrimp", COLORS, OUT, 15000)


def spine(t):
    """Дуга спины: голова впереди, хвост подогнут вниз."""
    a = 2.75 - t * 3.0
    return Vector((0, -math.cos(a) * 0.72 * (1 if a > 1.57 else 0.92) * -1, math.sin(a) * 0.62 - 0.15))


N = 9
AXIS = [spine(k / (N - 1)) for k in range(N)]
for k, at in enumerate(AXIS):  # членики
    t = k / (N - 1)
    r = 0.3 - 0.17 * t
    kit.blob(at, (r * 0.86, r * 0.92, r))
head = AXIS[0] + Vector((0, -0.14, 0.04))
kit.blob(head, (0.29, 0.36, 0.28))
for s in (-1, 1):
    kit.blob(head + Vector((s * 0.13, -0.18, -0.06)), (0.15, 0.16, 0.13))
kit.tube([(head + Vector((0, -0.24, 0.17)), 0.085), (head + Vector((0, -0.46, 0.3)), 0.045), (head + Vector((0, -0.6, 0.42)), 0.02)])  # рог
end, prev = AXIS[-1], AXIS[-2]
d = (end - prev).normalized()
for a in (-0.75, -0.3, 0.3, 0.75):  # хвостовой веер
    q = Vector((math.sin(a), d.y * math.cos(a), d.z * math.cos(a)))
    kit.tube([(end, 0.09), (end + q * 0.2, 0.1), (end + q * 0.36, 0.05)])
for k in range(5):  # ножки
    base = AXIS[1].lerp(AXIS[4], k / 4)
    inward = (Vector((0, 0.02, -0.25)) - base).normalized()
    for s in (-1, 1):
        kit.tube([(base + inward * 0.2 + Vector((s * 0.12, 0, 0)), 0.045), (base + inward * 0.42 + Vector((s * 0.24, -0.05, 0)), 0.036),
                  (base + inward * 0.56 + Vector((s * 0.2, -0.12, -0.04)), 0.02)])
for s in (-1, 1):
    kit.tube([(head + Vector((s * 0.14, -0.26, -0.12)), 0.05), (head + Vector((s * 0.26, -0.5, -0.2)), 0.045), (head + Vector((s * 0.2, -0.66, -0.1)), 0.06), (head + Vector((s * 0.16, -0.78, -0.02)), 0.02)])
    whisk = [head + Vector((s * 0.1, -0.3, 0.06)), head + Vector((s * 0.34, -0.62, 0.34)), head + Vector((s * 0.62, -0.5, 0.74)), head + Vector((s * 0.8, 0.05, 0.98)), head + Vector((s * 0.86, 0.6, 0.98))]
    soft = []
    for i in range(17):  # сплайн через точки: ус изгибается плавно
        f = i / 16 * (len(whisk) - 1)
        k = min(int(f), len(whisk) - 2)
        f -= k
        a, b, c, e = whisk[max(k - 1, 0)], whisk[k], whisk[k + 1], whisk[min(k + 2, len(whisk) - 1)]
        soft.append((0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - e) * f * f + (3 * b - a - 3 * c + e) * f**3), 0.036 - 0.0012 * i))
    kit.tube(soft)
body = kit.fuse("Body", tris=8200, voxel=0.0155, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, tuple(head + Vector((0, 0, 0.05))), {s: (s * 0.82, -0.62, 0.12) for s in (-1, 1)}, (0.13, 0.15, 0.055))

BONES = {
    "Root": (None, (0, 0, -0.3), (0, 0, 0)),
    "Body": ("Root", tuple(AXIS[0]), tuple(AXIS[4])),
    "Tail": ("Body", tuple(AXIS[4]), tuple(AXIS[-1])),
}


def weights(co):
    k = fishkit.smooth(0.05, 0.7, co.y) if co.z < 0.75 and abs(co.x) < 0.45 else 0
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    axis = np.array([tuple(a) for a in AXIS], np.float32)
    best, along = np.full(len(p), 9.0, np.float32), np.zeros(len(p), np.float32)
    for k in range(len(axis) - 1):
        a, b = axis[k], axis[k + 1]
        ab = b - a
        t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
        dist = np.linalg.norm((p - a - t[:, None] * ab)[:, 1:], axis=1)
        closer = dist < best
        best, along = np.where(closer, dist, best), np.where(closer, k + t, along)
    trunk = step(0.36, 0.28, best) * step(0.34, 0.28, np.abs(x))
    color = mix(color, rgb("#9AC8F5"), step(0.0, -0.5, n[:, 2]) * 0.5)
    band = np.abs(along - np.round(along))
    seam = pk.glowline(0.5 - band, 0.06) * trunk * step(0.6, 0.9, along)
    color = mix(color, rgb("#7FB4EE"), seam * 0.8)
    height -= seam * 0.012
    vein = pk.glowline(best, 0.045) * trunk
    color = mix(color, rgb("#19E6FF"), np.clip(vein * 1.1, 0, 1))
    color = mix(color, rgb("#F2FFFF"), pk.glowline(best, 0.016) * trunk)
    dots = pk.freckles(p, 0.1, 6, 0.35) * trunk * step(0.08, 0.14, best)
    color = mix(color, rgb("#5CF0FF"), dots * 0.85)
    limbs = 1 - np.clip(trunk + step(0.42, 0.3, np.linalg.norm(p - np.array(tuple(head), np.float32), axis=1)), 0, 1)
    color = mix(color, rgb("#A9E6FF"), limbs * 0.7)
    fan = step(0.6, 1.1, along * 0.14) * limbs
    color = mix(color, rgb("#8F7BFF"), fan * 0.7)
    color = pk.blush(color, p, (0.24, float(head.y) - 0.2, float(head.z) - 0.1), 0.09, 0.75, "#FF9FD0")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
