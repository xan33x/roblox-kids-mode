"""Общие формы для art/fish/<вид>/build.py: туловища, плавники, змеи, щупальца и их разметка."""

import math

import fishkit
import numpy as np
from fishkit import mix, rgb, step
from mathutils import Matrix, Vector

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


def tentacles(kit, count, root, reach, drop, r0, curl=0.34, center=(0, 0), start=0.5, width=1.0, sway=0.1, tip=0.036, skip=()):
    """Щупальца кругом: вниз, в стороны и завиток вверх. Возвращает их оси для присосок."""
    arms = []
    for k in range(count):
        if k in skip:
            continue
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


# --- Ещё формы: щёчки, раковины, кристаллы, осьминоги --------------------------------------


def cheeks(kit, x, y, z, r=0.17):
    for s in (-1, 1):
        kit.blob((s * x, y, z), (r, r * 1.1, r * 0.95))


def forked(kit, stem, reach, spread, r0=0.12, r1=0.06, z=0.0, power=1.4, thick=0.036):
    """Раздвоенный хвост."""
    for s in (1, -1):
        kit.fin([((0, stem + reach * t**power, z + s * spread * t), r0 + (r1 - r0) * t) for t in [k / 8 for k in range(9)]], thick, 0)


def fan(kit, stem, reach, spread, r0=0.09, r1=0.13, z=0.0, thick=0.036, rows=3):
    """Хвост-веер из нескольких лопастей."""
    for j in range(rows):
        s = -1 + 2 * j / (rows - 1)
        kit.fin([((0, stem + reach * t, z + s * spread * t), r0 + (r1 - r0) * t) for t in [k / 6 for k in range(7)]], thick, 0)


def scales(y, z, size):
    """Расстояние до середины чешуйки: 0 в центре, около 0.7 на стыках."""
    u, v = y / size, z / size + (np.floor(y / size) % 2) * 0.5
    return np.hypot(np.mod(u, 1) - 0.5, np.mod(v, 1) - 0.5)


def crystal(kit, at, d, length, r, mat="Ice"):
    """Гранёный кристалл: шестигранная призма с остриём."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0.23, 1, 0.17))).normalized()
    up = side.cross(d)
    verts = []
    for along, k in ((-0.15, 0.82), (0.55, 1.0)):
        for i in range(6):
            a = i / 6 * TAU
            verts.append(Vector(at) + d * length * along + (side * math.cos(a) + up * math.sin(a)) * r * k)
    verts.append(Vector(at) + d * length)
    faces = [tuple(range(6))] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(6 + i, 6 + (i + 1) % 6, 12) for i in range(6)]
    o = kit.make("_crystal", verts, faces, mat)
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    return o


def coil(kit, center, size, turns=2.4, group="Shell", wide=1.0, flip=1, n=44, cone=0.0, start=0.0, tube=0.42):
    """Раковина-спираль в плоскости YZ: растёт от центра к устью. cone — вытянутость вбок.
    Возвращает [(точка, радиус, доля пути)] — по ним раковину красят."""
    path = []
    for i in range(n):
        t = i / (n - 1)
        grow = math.exp(-2.1 * (1 - t))
        a = start + flip * t * turns * TAU
        r = size * grow * 0.58
        path.append((Vector(center) + Vector((cone * size * (1 - t), math.cos(a) * r, math.sin(a) * r)), size * grow * tube, t))
    for at, r, _ in path:
        kit.blob(at, (r * wide, r, r), None, group)
    return path


def on_path(p, path):
    """Для каждой точки: доля пути по спирали и расстояние до оси в радиусах."""
    a = np.array([tuple(q[0]) for q in path], np.float32)
    r = np.array([q[1] for q in path], np.float32)
    t = np.array([q[2] for q in path], np.float32)
    d = np.linalg.norm(p[:, None] - a[None], axis=2) / r[None]
    k = np.argmin(d, axis=1)
    return t[k], d[np.arange(len(p)), k]


def octo_bones():
    return {"Root": (None, (0, 0, 0), (0, 0, 0.2)), "Body": ("Root", (0, 0, 0.1), (0, 0.2, 1.1)), "Tail": ("Body", (0, 0, 0.1), (0, 0, -0.7))}


def octo_weights(co):
    r = math.hypot(co.x, co.y)
    k = fishkit.smooth(0.4, 1.0, r) * (1 - fishkit.smooth(0.2, 0.45, co.z)) * 0.55
    return {"Body": 1 - k, "Tail": k}


JOINTS = (0.16, 0.38, 0.6, 0.8)  # где на щупальце стоят кости, доля длины


def arm_rig(arms, base, rest):
    """Скелет с живыми щупальцами: по четыре кости LimbK_1…4 на каждое, оси костей — как у модели.

    base — кости тела, rest(co) — их веса. Кости щупалец качает client через FishModel.animate."""
    bones = {name: one for name, one in base.items() if name != "Tail"}
    axes = []
    for k, (_, pts) in enumerate(arms):
        spots = [Vector(p) for p, _ in pts]
        run = [0.0]
        for a, b in zip(spots, spots[1:]):
            run.append(run[-1] + (b - a).length)
        last = "Body"
        for j, t in enumerate(JOINTS):
            i = min(range(len(run)), key=lambda i: abs(run[i] - t * run[-1]))
            name = f"Limb{k + 1}_{j + 1}"
            bones[name] = (last, tuple(spots[i]), tuple(spots[i] + Vector((0, 0, 0.1))))
            last = name
        axes.append((spots, [r for _, r in pts], run))

    def near(co):
        best = (9.0, 0, 0.0, 1.0)
        for k, (spots, radii, run) in enumerate(axes):
            for i in range(len(spots) - 1):
                ab = spots[i + 1] - spots[i]
                t = max(0.0, min(1.0, (co - spots[i]).dot(ab) / ab.length_squared))
                r = radii[i] + (radii[i + 1] - radii[i]) * t
                far = (co - spots[i] - ab * t).length - r
                if far < best[0]:
                    best = (far, k, (run[i] + t * ab.length) / run[-1], r)
        return best

    def weights(co):
        far, k, t, r = near(co)
        hold = fishkit.smooth(0.12, 0.34, t) * (1 - fishkit.smooth(0.35, 1.1, far / r))
        body = rest(co)
        total = sum(body.values())
        out = {}
        for name, w in body.items():
            name = "Body" if name == "Tail" else name
            out[name] = out.get(name, 0) + w / total * (1 - hold)
        if hold > 0.01:
            marks = list(JOINTS) + [1.0]
            mids = [(marks[j] + marks[j + 1]) / 2 for j in range(4)]
            if t <= mids[0]:
                parts = {0: 1.0}
            elif t >= mids[3]:
                parts = {3: 1.0}
            else:
                j = max(j for j in range(3) if t >= mids[j])
                w = (t - mids[j]) / (mids[j + 1] - mids[j])
                parts = {j: 1 - w, j + 1: w}
            for j, w in parts.items():
                out[f"Limb{k + 1}_{j + 1}"] = w * hold
        return out

    return bones, weights


def stand(low=-0.4, high=0.6):
    """Скелет без хвоста — для крабов, моллюсков и великанов."""
    return {"Root": (None, (0, 0, low - 0.2), (0, 0, low)), "Body": ("Root", (0, 0, low), (0, 0, high))}


def tint(tone, which, name, color, height, rough, r=0.4, relief=0.0):
    """Готовый цвет отдельной сетки."""
    m = which[name]
    color[m], rough[m] = tone[m], r
    height[m] = relief[m] if isinstance(relief, np.ndarray) else relief


# --- Монстры Кракена: доски, полотна, ресницы ------------------------------------------------


def flat(p, hex_color):
    """Ровный цвет для всех точек."""
    return np.tile(rgb(hex_color), (len(p), 1))


def box(kit, center, half, rot=None, group="Body"):
    """Брусок: при сплавлении края скругляются сами."""
    rot = rot or Matrix.Identity(3)
    verts = [Vector(center) + rot @ Vector((x * half[0], y * half[1], z * half[2])) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    return kit.make("_" + group, verts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], "Main")


def sheet(kit, f, nu, nv, r, group="Body"):
    """Полотно толщиной 2r: f(u, v) → точка или None (дыра), u и v от 0 до 1."""
    for i in range(nu + 1):
        for j in range(nv + 1):
            at = f(i / nu, j / nv)
            if at is not None:
                kit.ellipsoid("_" + group, at, (r, r, r), "Main", None, 10, 6)


def curve(kit, points, r0, r1, n=10, group="Body", power=1.0):
    """Трубка по плавной кривой: толщина r0 → r1. Возвращает точки оси."""
    pts = spline(points, n)
    kit.tube([(q, r1 + (r0 - r1) * (1 - i / (n - 1)) ** power) for i, q in enumerate(pts)], group)
    return pts


def spikes(kit, row, size, name="Teeth", mat="Shine", seg=8):
    """Зубы, шипы, ресницы: row — [(основание, направление, длина)], size — полутолщина у основания."""
    made = []
    for at, d, length in row:
        d = Vector(d).normalized()
        side = d.cross(Vector((0.31, 0.2, 0.93)) if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
        up = side.cross(d)
        verts = [Vector(at) + d * length * k + (side * math.cos(i / seg * TAU) + up * math.sin(i / seg * TAU)) * size * w
                 for k, w in ((-0.15, 0.9), (0.25, 1.0), (0.7, 0.55)) for i in range(seg)] + [Vector(at) + d * length]
        faces = [tuple(range(seg))] + [(seg * j + i, seg * j + (i + 1) % seg, seg * j + seg + (i + 1) % seg, seg * j + seg + i) for j in range(2) for i in range(seg)]
        faces += [(2 * seg + i, 2 * seg + (i + 1) % seg, 3 * seg) for i in range(seg)]
        made.append(kit.make("_spike", verts, faces, mat))
    return kit.join(made, name)


def lashes(kit, sides, length=0.12, size=0.018):
    """Ресницы у внешнего края глаз. Цвет — материал Lash."""
    row = []
    for s in sides:
        at, look, rx, ry = kit.eyes_info[s]
        at, look = Vector(at), Vector(look)
        right = Vector((0, 0, 1)).cross(look).normalized()
        up = look.cross(right)
        for a in (0.35, 0.8, 1.25):
            d = right * math.cos(a) * s + up * math.sin(a)
            row.append((at + right * math.cos(a) * rx * 0.95 * s + up * math.sin(a) * ry * 0.95 + look * 0.01, d + look * 0.35, length))
    kit.rigid(spikes(kit, row, size, "Lash", "Lash", 6), "Body")
