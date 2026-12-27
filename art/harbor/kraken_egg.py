"""Яйцо Кракена: кожистая скорлупа в бляшках, пять щупалец обвивают её снизу, спереди глазница.

Скорлупа, щупальца и валики глазницы — одна сетка с текстурой. Отдельные сетки без текстуры, цвет
им даёт игра (client/Egg): Gems — светящиеся пузыри цвета редкости, Crack1…3 — трещины.
Глаз и веки игра ставит сама: те же kraken_eye и kraken_lid, уменьшенные, в точку EYE.
Ноль модели — середина яйца, лицо в −Z. Высота скорлупы 6, как у обычных яиц (egg.py).

Запуск: blender -b --factory-startup --python art/harbor/kraken_egg.py
"""

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kraken  # noqa: E402, F401 — материалы Кракена
from harborkit import MATERIALS, TO_BLENDER, Vector, rgb  # noqa: E402
from kraken import Quick, chance, warp  # noqa: E402

TAU = math.tau
TALL, WIDE = 6.0, 0.385
EYE = Vector((0, 0.55, -2.02))


def radius(y):
    s = max(-1, min(1, 2 * y / TALL))
    return TALL * WIDE * math.sqrt(max(0, 1 - s * s)) * (1 - 0.16 * s)


def shell_point(y, a, lift=0.0):
    """Точка на скорлупе на высоте y под углом a и нормаль. a = −90° — лицо."""
    r = radius(y)
    slope = (radius(min(2.99, y + 0.02)) - radius(max(-2.99, y - 0.02))) / 0.04
    n = Vector((math.cos(a), -slope, math.sin(a))).normalized()
    return Vector((math.cos(a) * r, y, math.sin(a) * r)) + n * lift, n


def egg_shell(n):
    """Мокрая кожа в бляшках: снизу почти чёрная, вверху бирюзовая, в щелях светится вода."""
    mul, add = (lambda a, b: n.math("MULTIPLY", a, b)), (lambda a, b: n.math("ADD", a, b))
    y = n.axis(n.pos, 2)
    q = warp(n, n.pos, 1.1, 0.35)
    big, grit = n.noise(q, 0.8, 5, 0.6), n.noise(n.pos, 16, 4, 0.7)
    edge, small = n.voronoi(q, 1.7, "DISTANCE_TO_EDGE"), n.voronoi(warp(n, q, 5, 0.08), 6.5, "DISTANCE_TO_EDGE")
    tone = chance(n, q, 1.7)
    tall = add(y, mul(n.math("SUBTRACT", big, 0.5), 2.4))
    c = n.mix(n.step(-2.6, 0.2, tall), rgb(22, 10, 58), rgb(88, 38, 160))
    c = n.mix(n.step(0.2, 2.6, tall), c, rgb(34, 150, 176))
    c = n.mix(mul(n.step(0.4, 0.9, tone), 0.35), c, rgb(186, 96, 220))
    c = n.mix(mul(n.step(0.0, 0.34, edge), 0.3), c, rgb(170, 210, 255))
    gap, fine = n.step(0.07, 0.0, edge), n.step(0.05, 0.0, small)
    c = n.mix(mul(fine, 0.35), c, rgb(14, 6, 46))
    c = n.mix(mul(gap, 0.9), c, rgb(12, 4, 38))
    fleck = mul(n.step(0.16, 0.06, n.voronoi(q, 3.4)), n.step(0.5, 0.62, n.noise(n.pos, 0.9, 3)))
    c = n.mix(mul(fleck, 0.85), c, rgb(255, 214, 120))
    h = add(mul(n.step(0.0, 0.2, edge), 0.8), add(mul(n.step(0.0, 0.2, small), 0.18), mul(grit, 0.08)))
    h = add(h, mul(fleck, 0.25))
    return c, add(0.12, add(mul(big, 0.14), mul(gap, 0.3))), 0.0, h, 0.1


MATERIALS["egg_shell"] = egg_shell


class EggModel(Quick):
    def __init__(self):
        super().__init__("egg", "kraken_egg", int(os.environ.get("TEX", "2048")), 77, 0.03)
        self.extras, self.plain = [], {}

    def patch(self, name, verts, faces):
        got = self.plain.setdefault(name, ([], []))
        base = len(got[0])
        got[0].extend(verts)
        got[1].extend(tuple(base + i for i in f) for f in faces)

    def _export(self, obj, view):
        tones = {"Gems": rgb(120, 240, 255), "Crack1": rgb(255, 240, 200), "Crack2": rgb(255, 240, 200), "Crack3": rgb(255, 240, 200)}
        for name, (verts, faces) in self.plain.items():
            me = bpy.data.meshes.new(name)
            me.from_pydata([TO_BLENDER @ v for v in verts], [], faces)
            m = bpy.data.materials.new(name)
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Base Color"].default_value = tones[name]
            b.inputs["Emission Color"].default_value = tones[name]
            b.inputs["Emission Strength"].default_value = 1.6
            me.materials.append(m)
            me.shade_smooth()
            o = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(o)
            o.select_set(True)
            o.hide_render = name.startswith("Crack") and "CRACKS" not in os.environ
            self.extras.append(o)
        super()._export(obj, view)


m = EggModel()
r = m.rng

# Скорлупа: гладкая форма, в глазнице вдавлена.
rows, cols = 34, 42
verts, faces = [Vector((0, -TALL / 2, 0))], []
for i in range(1, rows):
    y = -math.cos(i / rows * math.pi) * TALL / 2
    for k in range(cols):
        p, nrm = shell_point(y, k / cols * TAU)
        q = math.hypot(p.x, (p.y - EYE.y) * 0.95)
        if p.z < 0:
            p = p - nrm * 0.5 * max(0, 1 - (q / 1.15) ** 2)
        verts.append(p)
verts.append(Vector((0, TALL / 2, 0)))
for k in range(cols):
    j = (k + 1) % cols
    faces.append((0, 1 + k, 1 + j))
    for i in range(rows - 2):
        a, b = 1 + i * cols, 1 + (i + 1) * cols
        faces.append((a + k, b + k, b + j, a + j))
    top = 1 + (rows - 2) * cols
    faces.append((top + k, len(verts) - 1, top + j))
m.add(verts, faces, "egg_shell", verts, 0)

# Глазница: два мясистых валика, как у большого Кракена, и бугорки над ними.
_, look = shell_point(EYE.y, -math.pi / 2)
side = Vector((1, 0, 0))
up = side.cross(look) * -1
up = up if up.y > 0 else -up
for R, out, t in ((1.05, 0.16, 0.19), (1.3, -0.02, 0.2)):
    ring = [EYE + side * math.cos(i / 26 * TAU) * R + up * math.sin(i / 26 * TAU) * R * 0.94
            + look * (out - 0.13 * (math.cos(i / 26 * TAU) * R) ** 2) for i in range(26)]
    start = len(m.bm.verts)
    m.tube(ring, [t * (1 + 0.16 * math.sin(i * 1.9)) for i in range(26)], "k_skin", 9, closed=True)
    m.bm.verts.ensure_lookup_table()
    for v in m.bm.verts[start:]:
        v[m.lp] = Vector((20, 0.0, 0.4))
for k in range(5):
    a = math.pi * (0.2 + 0.15 * k)
    p = EYE + side * math.cos(a) * 1.42 + up * math.sin(a) * 1.36 + look * -0.16
    s = 0.2 - 0.03 * abs(k - 2)
    m.tube([p, p + (look + up * 0.8) * s * 1.6, p + (look * 0.8 + up * 1.7) * s * 2.2], [s, s * 0.6, s * 0.12], "k_knob", 7)


def wrap(start, turn, high, thick, seed):
    """Щупальце: растёт из-под яйца, обвивает его и отгибает кончик завитком."""
    path = []
    steps = 36
    for i in range(steps + 1):
        u = i / steps
        y = -2.86 + (high + 2.86) * u ** 0.9
        a = start + turn * u + 0.12 * math.sin(u * 9 + seed)
        rr = thick * (1 - u) ** 0.8 + 0.07
        p, n = shell_point(y, a, rr * 0.62)
        path.append((p, n, rr))
    # Завиток: кончик отлипает и закручивается наружу.
    p, n, rr = path[-1]
    d = (path[-1][0] - path[-2][0]).normalized()
    for i in range(1, 17):
        bend = 0.12 + 0.024 * i
        d2 = (d * math.cos(bend) + n * math.sin(bend)).normalized()
        n = (n * math.cos(bend) - d * math.sin(bend)).normalized()
        d = d2
        p = p + d * 0.115
        path.append((p, n, 0.07 - 0.0025 * i))
    seg, verts, faces, local, run = 9, [], [], [], 0.0
    for i, (p, n, rr) in enumerate(path):
        ahead = (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]).normalized()
        nn = (n - ahead * n.dot(ahead)).normalized()
        across = ahead.cross(nn)
        run += (p - path[i - 1][0]).length if i else 0
        for k in range(seg):
            a = k / seg * TAU
            verts.append(p + (nn * math.cos(a) + across * math.sin(a)) * rr)
            local.append((run * 4, max(0, -math.cos(a)) * 0.9, rr))
        path[i] = (p, nn, rr, ahead, across)
    for i in range(len(path) - 1):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append((i * seg + k, (i + 1) * seg + k, (i + 1) * seg + j, i * seg + j))
    faces.append(tuple(range(seg)))
    faces.append(tuple(reversed([(len(path) - 1) * seg + k for k in range(seg)])))
    f = faces[0]
    nrm = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[1]])
    if nrm.dot(verts[f[0]] - path[0][0]) < 0:
        faces = [tuple(reversed(x)) for x in faces]
    m.add(verts, faces, "k_skin", local, 0)
    # Присоски — рядом по одному боку: их видно и снаружи.
    gone, last = 0.0, path[0][0]
    for i, (p, n, rr, ahead, across) in enumerate(path[3:-6]):
        gone += (p - last).length
        last = p
        if gone < rr * 1.02:
            continue
        gone = 0.0
        out = (across * (1 if turn > 0 else -1) * 0.9 + n * 0.42).normalized()
        w = rr * 0.44 + 0.012
        u1 = ahead
        u2 = out.cross(u1).normalized()
        base, sv, sl, sf = p + out * rr * 0.86, [], [], []
        profile = [(1.12, -0.1), (0.86, 0.34), (0.3, 0.04)]
        for kr, h in profile:
            for k in range(7):
                a = k / 7 * TAU
                sv.append(base + (u1 * math.cos(a) + u2 * math.sin(a)) * w * kr + out * w * h)
                sl.append((kr, 1 - abs(2 * k / 7 - 1), 0))
        for a in range(len(profile) - 1):
            for k in range(7):
                j = (k + 1) % 7
                sf.append((a * 7 + k, a * 7 + j, (a + 1) * 7 + j, (a + 1) * 7 + k))
        sf.append(tuple((len(profile) - 1) * 7 + k for k in range(7)))
        if u1.cross(u2).dot(out) < 0:
            sf = [tuple(reversed(x)) for x in sf]
        m.add(sv, sf, "k_sucker", sl, 0)


FRONT = -math.pi / 2
wrap(FRONT + 0.95, 1.5, 1.75, 0.5, 1)
wrap(FRONT - 1.0, -1.3, 2.05, 0.5, 2)
wrap(FRONT + 0.1, 1.15, -0.95, 0.46, 3)
wrap(FRONT + 2.5, 1.2, 1.2, 0.52, 4)
wrap(FRONT + 3.7, -1.25, 0.5, 0.48, 5)

# Макушка: венчик мягких шипов и два плавничка-ушка.
for k in range(7):
    a = k / 7 * TAU + 0.3
    p, n = shell_point(2.72, a, -0.03)
    tip = n * 0.5 + Vector((0, 0.45, 0))
    m.tube([p, p + tip * 0.5, p + tip * 0.95 + n * 0.12], [0.15, 0.1, 0.02], "k_knob", 7)
for s in (-1, 1):
    fan = []
    for k in range(7):
        t = k / 6
        p, n = shell_point(2.35 - 1.15 * t, FRONT + s * (0.95 + 0.12 * t), -0.05)
        fan.append((p, p + (n * 0.75 + Vector((s * 0.35, 0.42 - 0.5 * t, 0.1))) * (0.95 - 0.45 * abs(t - 0.35)) * (1 if k % 2 == 0 else 0.7)))
    m.sheet([[a.lerp(b, q) for q in (0, 0.5, 1)] for a, b in fan], "k_lash")
    for a, b in fan[::2]:
        m.tube([a, a.lerp(b, 0.5), b], [0.07, 0.05, 0.015], "k_knob", 6)

# Пузыри: светящиеся овалы на скорлупе между щупальцами. Мимо щупалец — луч с поверхности.
m.bm.verts.ensure_lookup_table()
m.bm.faces.ensure_lookup_table()
from mathutils.bvhtree import BVHTree  # noqa: E402

tree = BVHTree.FromBMesh(m.bm)
spots = []
for _ in range(1600):
    y, a = r.uniform(-1.9, 2.4), r.uniform(0, TAU)
    p, n = shell_point(y, a, 0.0)
    size = r.choice((0.3, 0.22, 0.22, 0.15, 0.15, 0.11))
    hit = tree.ray_cast(TO_BLENDER @ (p + n * 3), TO_BLENDER @ -n)
    if hit[0] is None or abs((TO_BLENDER @ (p + n * 3) - hit[0]).length - 3) > 0.09:
        continue
    if (p - EYE).length < 1.75 or any((p - q).length < size + s + 0.12 for q, _, s in spots):
        continue
    spots.append((p, n, size))
    if len(spots) >= 46:
        break
for p, n, size in spots:
    u1 = n.cross(Vector((0.1, 1, 0.2))).normalized()
    u2 = n.cross(u1)
    vs, fs = [], []
    for kr, h in ((1.0, -0.06), (0.86, 0.26), (0.5, 0.46)):
        for k in range(10):
            a = k / 10 * TAU
            vs.append(p + (u1 * math.cos(a) + u2 * math.sin(a) * 1.18) * size * kr + n * size * h)
    vs.append(p + n * size * 0.52)
    for i in range(2):
        for k in range(10):
            j = (k + 1) % 10
            fs.append((i * 10 + k, i * 10 + j, (i + 1) * 10 + j, (i + 1) * 10 + k))
    fs += [(20 + k, 20 + (k + 1) % 10, 30) for k in range(10)]
    if u1.cross(u2).dot(n) < 0:
        fs = [tuple(reversed(f)) for f in fs]
    m.patch("Gems", vs, fs)
    # Кожаный ободок вокруг пузыря.
    m.tube([p + (u1 * math.cos(k / 9 * TAU) + u2 * math.sin(k / 9 * TAU) * 1.18) * size * 1.08 + n * 0.01 for k in range(9)],
           size * 0.17, "k_lash", 4, closed=True)


def crack(name, y, a, heading, length, width, branch=2):
    """Ломаная щель: узкая лента чуть над скорлупой, с ответвлениями."""
    pts, d = [(y, a)], heading
    for i in range(max(2, int(length / 0.26))):
        d = heading + r.uniform(-0.85, 0.85)
        y = max(-2.5, min(2.6, y + math.sin(d) * 0.26))
        a += math.cos(d) * 0.26 / max(0.5, radius(y))
        pts.append((y, a))
        if branch and i % 3 == 1:
            crack(name, y, a, heading + r.choice((-1, 1)) * 0.9, length * 0.4, width * 0.6, branch - 1)
    vs, fs = [], []
    for i, (y, a) in enumerate(pts):
        p, n = shell_point(y, a, 0.035)
        q, _ = shell_point(*pts[min(i + 1, len(pts) - 1)], 0.035)
        o, _ = shell_point(*pts[max(i - 1, 0)], 0.035)
        across = n.cross((q - o).normalized()).normalized()
        w = width * (1 - i / len(pts)) ** 0.7 * r.uniform(0.7, 1.2) + 0.008
        vs += [p - across * w, p + n * w * 0.5, p + across * w]
    for i in range(len(pts) - 1):
        for k in range(2):
            x = i * 3 + k
            f = (x, x + 1, x + 4, x + 3)
            fs.append(f)
    f = fs[0]
    nrm = (vs[f[1]] - vs[f[0]]).cross(vs[f[2]] - vs[f[1]])
    if nrm.dot(vs[f[0]]) < 0:
        fs = [tuple(reversed(x)) for x in fs]
    m.patch(name, vs, fs)


crack("Crack1", 1.9, FRONT + 0.5, 1.2, 1.7, 0.07)
crack("Crack1", 1.7, FRONT - 0.8, 2.4, 1.6, 0.06)
crack("Crack2", -0.6, FRONT - 0.9, 3.6, 2.2, 0.08)
crack("Crack2", -0.8, FRONT + 0.7, 5.4, 2.0, 0.08)
crack("Crack2", 2.2, FRONT + 2.4, 5.0, 2.4, 0.08)
crack("Crack3", 0.4, FRONT + 1.2, 0.1, 2.8, 0.1)
crack("Crack3", 0.6, FRONT - 1.3, 3.1, 2.8, 0.1)
crack("Crack3", -0.9, FRONT, 4.7, 1.8, 0.1)
m.finish(view=(0.5, 0.25, -1), angle=60)
