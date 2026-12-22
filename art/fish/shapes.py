"""Общие формы для art/fish/<вид>/build.py: туловища, плавники, змеи, щупальца и их разметка."""

import math

import fishkit
import numpy as np
from fishkit import mix, rgb, step
from mathutils import Vector

TAU = math.tau


def spline(points, count):
    """Плавная кривая Катмулла — Рома через точки."""
    pts = [Vector(p) for p in points]
    out = []
    for i in range(count):
        f = i / (count - 1) * (len(pts) - 1)
        k = min(int(f), len(pts) - 2)
        f -= k
        a, b, c, d = pts[max(k - 1, 0)], pts[k], pts[k + 1], pts[min(k + 2, len(pts) - 1)]
        out.append(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f**3))
    return out


def trunk(kit, nose, stem, base, belly, taper, wide=0.8, lift=0.0, early=0.1, power=0.85, n=19):
    """Туловище вдоль Y: base — толщина концов, belly — прибавка в середине, taper — сужение к хвосту."""
    for k in range(n):
        t = k / (n - 1)
        h = base + belly * math.sin(math.pi * min(1, (t + early) / (1 + early * 0.6))) ** power * (1 - taper * t)
        kit.blob((0, nose + 0.15 + t * (stem - nose - 0.15), lift * math.sin(math.pi * t)), (h * wide, 0.19, h))


def fin(kit, a, b, r0, r1, thick=0.034, axis=0, n=7, puff=0.0, group="Body"):
    """Плавник от a к b: радиус r0 → r1, puff — вздутие в середине."""
    a, b = Vector(a), Vector(b)
    kit.fin([(a.lerp(b, k / (n - 1)), r0 + (r1 - r0) * k / (n - 1) + puff * math.sin(math.pi * k / (n - 1))) for k in range(n)], thick, axis, group)


def pair(kit, a, b, r0, r1, thick=0.036, axis=2, n=7, puff=0.0):
    for s in (-1, 1):
        fin(kit, (s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), r0, r1, thick, axis, n, puff)


def bones(front=-0.7, mid=0.15, end=1.15, z=0.0):
    return {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, front, z), (0, mid, z)), "Tail": ("Body", (0, mid, z), (0, end, z))}


def bend(a, b):
    """Вес хвоста растёт по Y от a до b."""
    def weights(co):
        k = fishkit.smooth(a, b, co.y)
        return {"Body": 1 - k, "Tail": k}
    return weights


def still(_):
    return {"Body": 1.0}


def follow(kit, o, weights):
    """Дополнительная сетка гнётся так же, как тело."""
    for v in o.data.vertices:
        for bone, w in weights(v.co).items():
            if w > 0.01:
                (o.vertex_groups.get(bone) or o.vertex_groups.new(name=bone)).add([v.index], w, "REPLACE")


class Spine:
    """Разметка вдоль оси змеи: где точка по длине, сверху или снизу и далеко ли от оси."""

    def __init__(self, p, axis, rad):
        a, r = np.array([tuple(q) for q in axis], np.float32), np.array(rad, np.float32)
        n = len(a)
        k = np.argmin(((p[:, None] - a[None]) ** 2).sum(2), axis=1)
        nxt, prv = a[np.minimum(k + 1, n - 1)], a[np.maximum(k - 1, 0)]
        d = nxt - prv
        gap = np.linalg.norm(d, axis=1, keepdims=True)
        d = d / gap
        self.k, self.off = k, p - a[k]
        self.along = k + (self.off * d).sum(1) / (gap[:, 0] / 2)
        flat = self.off - (self.off * d).sum(1)[:, None] * d
        self.dist = np.linalg.norm(flat, axis=1) / r[k]
        side = np.stack([d[:, 1], -d[:, 0], np.zeros(len(p))], 1)
        side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-4)
        up = np.cross(side, d)
        self.lift = (flat * up).sum(1) / r[k]
        self.side = (flat * side).sum(1) / r[k]


def tentacles(kit, count, root, reach, drop, r0, curl=0.34, center=(0, 0), start=0.5, width=1.0, sway=0.1, tip=0.036):
    """Щупальца кругом: вниз, в стороны и завиток вверх. Возвращает их оси для присосок."""
    arms = []
    for k in range(count):
        a = (k + start) / count * TAU
        out = Vector((math.cos(a) * width, math.sin(a), 0))
        side = Vector((-math.sin(a), math.cos(a), 0)) * (1 if k % 2 else -1)
        far, pts = reach * (1 + 0.1 * (k % 3)), []
        for i in range(16):
            t = i / 15
            at = Vector((center[0], center[1], root)) + out * (0.3 + far * t**0.85) - Vector((0, 0, drop * math.sin(min(1, t * 1.45) * math.pi / 2)))
            if t > 0.62:
                q = (t - 0.62) / 0.38
                at += Vector((0, 0, curl * q * q + 0.06 * q)) - out * 0.26 * q**2.5 + side * 0.2 * q
            pts.append((at + side * sway * math.sin(t * 5), r0 * (1 - t) ** 0.72 + tip))
        kit.tube(pts)
        arms.append((a, pts))
    return arms


def suckers(p, n, arms, color, height, mask, light, ring, hole, pitch=0.13):
    """Светлый низ щупалец и два ряда присосок в шахматном порядке."""
    best, along = np.full(len(p), 9.0, np.float32), np.zeros(len(p), np.float32)
    down, side = np.zeros(len(p), np.float32), np.zeros(len(p), np.float32)
    for a0, pts in arms:
        lat = np.array((-math.sin(a0), math.cos(a0), 0), np.float32)
        run = 0.0
        for (a, _), (b, _) in zip(pts, pts[1:]):
            a, b = np.array(tuple(a), np.float32), np.array(tuple(b), np.float32)
            ab = b - a
            length = float(np.linalg.norm(ab))
            t = np.clip(((p - a) @ ab) / (length * length), 0, 1)
            dist = np.linalg.norm(p - a - t[:, None] * ab, axis=1)
            under = np.cross(lat, ab / length)
            closer = dist < best
            best = np.where(closer, dist, best)
            along = np.where(closer, run + t * length, along)
            down = np.where(closer, n @ under, down)
            side = np.where(closer, n @ lat, side)
            run += length
    color = mix(color, rgb(light), mask * step(0.0, 0.3, down) * 0.92)
    u = np.mod(along / pitch + np.where(side > 0, 0.0, 0.5), 1.0) - 0.5
    v = (np.abs(side) - 0.42) * np.maximum(best, 0.05) / pitch
    cup = np.hypot(u, v)
    disc = step(0.36, 0.3, cup) * step(0.35, 0.5, down) * mask
    color = mix(color, rgb(ring), disc)
    color = mix(color, rgb(hole), step(0.19, 0.13, cup) * disc)
    height += disc * step(0.1, 0.2, cup) * 0.014
    return color, height


def shade(color, rel, back, belly, top=(0.05, 0.3), low=(-0.04, -0.18)):
    """Тёмная спина и светлое брюшко — у большинства рыб."""
    return mix(mix(color, rgb(back), step(top[0], top[1], rel)), rgb(belly), step(low[0], low[1], rel))


def stripes(color, height, fins, phase, base, bright, depth=0.005):
    """Плавники: свой цвет и лучики."""
    ray = 0.5 + 0.5 * np.cos(phase)
    height += fins * ray * depth
    return mix(mix(color, rgb(base), fins * 0.92), rgb(bright), fins * ray * 0.5)


def teeth(kit, skin, row, size=(0.022, 0.018, 0.045), name="Teeth"):
    """Зубки: row — точки (x, z) на мордочке спереди."""
    made = []
    for x, z in row:
        at = fishkit.project(skin, Vector((x, -2.4, z)), fishkit.FRONT, 0.2)
        made.append(kit.ellipsoid("_tooth", at + Vector((0, -0.012, 0)), size, "Shine", None, 7, 4))
    kit.rigid(kit.join(made, name), "Body")


def white(which, name, color, height, hex_color="#FFFFFF"):
    color[which[name]] = rgb(hex_color)
    height[which[name]] = 0


def grin(half, z, curve, tilt=0.0):
    """Точки улыбки: полуширина, высота, кривизна."""
    return [(half * k / 3, z + curve * (half * k / 3) ** 2 + tilt * k) for k in range(-3, 4)]
