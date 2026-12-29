"""Чайка и бурый пеликан на скелете: корпус, шея, клюв, лапы и крылья из отдельных маховых перьев.

/opt/homebrew/bin/blender -b -P art/harbor/birds.py -- bird_gull bird_pelican
POSES=1 — вместо сборки по готовому .glb рисует позы (взмах, торможение, сидит): renders/<имя>_poses.jpg.

Ноль — середина корпуса, клюв смотрит в −Z, размеры в студах. Исходная поза — планирование: крылья
раскрыты, лапы опущены. Своя кость у каждого махового пера, поэтому одно и то же крыло машет,
складывается в локте и запястье и ложится вдоль корпуса. Углы поз повторяет client/Bird.luau.

Сложенное крыло закрывает «щиток» — кроющие перья сидящей птицы. Его точки висят поровну на двух
костях ShieldA и ShieldB: разведёшь их вокруг оси корпуса на ±90° — щиток схлопнется в ось и исчезнет.
В исходной позе он поднят на LIFT, чтобы не бросать тень на корпус при запекании.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector

import listing
import harborkit
from harborkit import HERE, MATERIALS, TO_BLENDER, Model, flat, rgb
from heli import Shape, Wrap, step, wrap

LIFT = 4.0
TAU = math.tau


def deg(yaw):
    """Направление в плоскости крыла: 0 — вбок (+X), 90 — вперёд (−Z), −90 — назад."""
    a = math.radians(yaw)
    return Vector((math.cos(a), 0, -math.sin(a)))


GULL = dict(
    body=[
        (-0.965, 0.292, 0.02, 0.02, 0.02, 2.0), (-0.95, 0.292, 0.060, 0.052, 0.050, 2.0), (-0.90, 0.298, 0.100, 0.092, 0.080, 2.0),
        (-0.82, 0.300, 0.132, 0.122, 0.112, 2.0), (-0.73, 0.284, 0.144, 0.128, 0.140, 2.0), (-0.62, 0.226, 0.152, 0.140, 0.170, 2.0),
        (-0.48, 0.140, 0.190, 0.165, 0.210, 2.0), (-0.32, 0.066, 0.245, 0.195, 0.262, 2.0), (-0.10, 0.012, 0.282, 0.222, 0.292, 2.1),
        (0.12, 0.000, 0.278, 0.216, 0.284, 2.1), (0.34, 0.022, 0.228, 0.172, 0.224, 2.0), (0.54, 0.052, 0.158, 0.118, 0.140, 2.0),
        (0.72, 0.074, 0.085, 0.066, 0.066, 2.0), (0.84, 0.082, 0.02, 0.015, 0.015, 2.0),
    ],
    shield=[
        (-0.45, 0.10, 0.195, 0.150, 0.14, 2.0), (-0.34, 0.075, 0.268, 0.205, 0.18, 2.0), (-0.12, 0.03, 0.322, 0.236, 0.2, 2.1),
        (0.16, 0.02, 0.318, 0.226, 0.2, 2.1), (0.42, 0.045, 0.262, 0.182, 0.17, 2.0), (0.68, 0.085, 0.178, 0.120, 0.12, 2.0),
        (0.92, 0.115, 0.095, 0.068, 0.07, 2.0), (1.06, 0.125, 0.03, 0.03, 0.03, 2.0),
    ],
    low=[(0, 0.42), (0.08, 0.30), (0.25, 0.20), (0.5, 0.185), (0.75, 0.25), (0.92, 0.33), (1, 0.45)],
    neck=[("Neck1", (0, 0.07, -0.40)), ("Neck2", (0, 0.18, -0.56)), ("Head", (0, 0.27, -0.70))],
    jaw=(0, 0.268, -0.90),
    arm=[(0.16, 0.12, -0.30), (0.62, 0.16, -0.17), (1.22, 0.19, -0.44), (1.62, 0.17, -0.31)],
    chord=(0.34, 0.30, 0.25, 0.10), thick=(0.085, 0.07, 0.05, 0.022), lead=(0.09, 0.08, 0.05, 0.02),
    primaries=[(0.02, -80, 0.60, 0.21), (0.2, -69, 0.68, 0.20), (0.38, -57, 0.77, 0.19), (0.56, -45, 0.86, 0.18), (0.72, -34, 0.94, 0.17), (0.87, -24, 1.0, 0.155), (0.98, -15, 1.02, 0.14)],
    secondaries=[(0.04, -89, 0.60, 0.25), (0.27, -88, 0.59, 0.25), (0.5, -87, 0.585, 0.25), (0.73, -86, 0.58, 0.25), (0.96, -84, 0.585, 0.24)],
    tertials=[(0.1, -92, 0.56, 0.27), (0.42, -91, 0.60, 0.27), (0.76, -90, 0.61, 0.27)],
    tail=(0, 0.075, 0.62), tail_long=0.60, tail_wide=0.21, tail_spread=5.5,
    leg=[(0.115, -0.19, 0.06), (0.115, -0.42, 0.155), (0.115, -0.655, 0.06)], leg_r=(0.05, 0.022, 0.02), toe=0.2, ground=-0.68,
)

PELICAN = dict(
    body=[
        (-1.00, 0.10, 0.03, 0.03, 0.03, 2.0), (-0.95, 0.10, 0.155, 0.150, 0.150, 2.0), (-0.80, 0.09, 0.255, 0.230, 0.250, 2.0),
        (-0.52, 0.045, 0.370, 0.310, 0.365, 2.0), (-0.12, 0.00, 0.435, 0.345, 0.425, 2.1), (0.26, 0.01, 0.410, 0.310, 0.390, 2.1),
        (0.62, 0.06, 0.300, 0.225, 0.270, 2.0), (0.92, 0.11, 0.185, 0.140, 0.150, 2.0), (1.14, 0.135, 0.09, 0.07, 0.07, 2.0), (1.26, 0.14, 0.02, 0.015, 0.015, 2.0),
    ],
    shield=[
        (-0.78, 0.13, 0.265, 0.20, 0.16, 2.0), (-0.62, 0.11, 0.38, 0.285, 0.24, 2.0), (-0.28, 0.05, 0.475, 0.355, 0.3, 2.1),
        (0.16, 0.03, 0.475, 0.345, 0.3, 2.1), (0.58, 0.07, 0.39, 0.265, 0.26, 2.0), (0.98, 0.13, 0.26, 0.170, 0.18, 2.0),
        (1.32, 0.17, 0.14, 0.095, 0.1, 2.0), (1.5, 0.18, 0.04, 0.04, 0.04, 2.0),
    ],
    low=[(0, 0.42), (0.08, 0.28), (0.25, 0.17), (0.5, 0.155), (0.75, 0.22), (0.92, 0.32), (1, 0.45)],
    neck=[("Neck1", (0, 0.13, -0.84)), ("Neck2", (0, 0.33, -1.03)), ("Neck3", (0, 0.54, -1.21)), ("Neck4", (0, 0.74, -1.38)), ("Head", (0, 0.88, -1.50))],
    jaw=(0, 0.86, -1.60),
    arm=[(0.27, 0.20, -0.46), (1.05, 0.27, -0.18), (1.98, 0.33, -0.62), (2.52, 0.30, -0.42)],
    chord=(0.54, 0.47, 0.40, 0.16), thick=(0.13, 0.11, 0.08, 0.035), lead=(0.13, 0.11, 0.08, 0.03),
    primaries=[(0.02, -82, 0.86, 0.31), (0.2, -70, 0.95, 0.29), (0.38, -57, 1.05, 0.27), (0.56, -44, 1.14, 0.25), (0.72, -31, 1.2, 0.23), (0.87, -19, 1.22, 0.21), (0.98, -8, 1.18, 0.19)],
    secondaries=[(0.03, -90, 0.80, 0.34), (0.22, -89, 0.80, 0.34), (0.41, -88, 0.80, 0.34), (0.6, -87, 0.80, 0.34), (0.79, -86, 0.81, 0.34), (0.97, -84, 0.83, 0.33)],
    tertials=[(0.08, -93, 0.74, 0.40), (0.40, -92, 0.79, 0.40), (0.74, -91, 0.80, 0.40)],
    tail=(0, 0.13, 1.02), tail_long=0.52, tail_wide=0.25, tail_spread=7,
    leg=[(0.19, -0.29, 0.16), (0.19, -0.56, 0.27), (0.19, -0.83, 0.16)], leg_r=(0.085, 0.042, 0.036), toe=0.34, ground=-0.87,
)
BIRDS = {"bird_gull": GULL, "bird_pelican": PELICAN}


def curve(points, x):
    xs, ys = zip(*points)
    return float(np.interp(x, xs, ys))


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


# --- Кости ---------------------------------------------------------------------------------


def bones(s):
    out = {"Body": ((0, 0, 0), None)}
    last = "Body"
    for name, at in s["neck"]:
        out[name] = (at, last)
        last = name
    out["Jaw"] = (s["jaw"], "Head")
    axis = (0, 0.06 + LIFT, 0)
    out["ShieldA"], out["ShieldB"] = (axis, "Body"), (axis, "Body")
    out["Tail"] = (s["tail"], "Body")
    for i in range(6):
        out[f"Tail{i + 1}"] = (s["tail"], "Tail")
    for side, k in (("R", 1), ("L", -1)):
        def put(p):
            return (p[0] * k, p[1], p[2])

        a = [Vector(p) for p in s["arm"]]
        out["Arm" + side] = (put(a[0]), "Body")
        out["Fore" + side] = (put(a[1]), "Arm" + side)
        out["Hand" + side] = (put(a[2]), "Fore" + side)
        for key, letter, i, parent in (("tertials", "T", 0, "Arm"), ("secondaries", "S", 1, "Fore"), ("primaries", "P", 2, "Hand")):
            for n, (t, *_) in enumerate(s[key]):
                out[f"{letter}{n + 1}{side}"] = (put(a[i].lerp(a[i + 1], t)), parent + side)
        out["Leg" + side] = (put(s["leg"][0]), "Body")
        out["Shank" + side] = (put(s["leg"][1]), "Leg" + side)
        out["Foot" + side] = (put(s["leg"][2]), "Shank" + side)
    return out


class Bird(Model):
    """Модель, у каждой точки которой записан вес костей: w — номер строки в self.how."""

    def __init__(self, name, spec, seed):
        super().__init__("harbor", name, 1024, seed=seed, bevel=0.004)
        self.w = self.bm.verts.layers.int.new("w")
        self.lp = self.bm.verts.layers.float_vector["lp"]
        self.tint = self.bm.verts.layers.float["tint"]
        self.spec, self.how = spec, []

    def add(self, verts, faces, mat, local, tint=None, smooth=True, bone="Body"):
        made = super().add(verts, faces, mat, local, 0, smooth)
        for i, v in enumerate(made):
            w = bone(Vector(verts[i])) if callable(bone) else {bone: 1.0} if isinstance(bone, str) else bone[i]
            v[self.w] = len(self.how)
            self.how.append(w)
        return made

    def on(self, bone, build):
        """Всё, что соберёт build, повиснет на одной кости."""
        plain = self.add
        self.add = lambda *a, **k: plain(*a, **{**k, "bone": bone})
        build()
        self.add = plain

    def _export(self, obj, view):
        s, all_bones = self.spec, bones(self.spec)
        ids = np.empty(len(obj.data.vertices), np.int32)
        obj.data.attributes["w"].data.foreach_get("value", ids)
        rig = bpy.data.objects.new("BirdRig", bpy.data.armatures.new("BirdRig"))
        bpy.context.scene.collection.objects.link(rig)
        for name in all_bones:
            obj.vertex_groups.new(name=name)
        for v in obj.data.vertices:
            for bone, value in self.how[ids[v.index]].items():
                if value > 0.01:
                    obj.vertex_groups[bone].add([v.index], value, "REPLACE")
        for name in ("lp", "tint", "w"):
            obj.data.attributes.remove(obj.data.attributes[name])
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (at, parent) in all_bones.items():
            b = rig.data.edit_bones.new(name)
            b.head = TO_BLENDER @ Vector(at)
            b.tail = b.head + Vector((0, 0, 0.1))
            if parent:
                b.parent = rig.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.parent = rig
        obj.modifiers.new("Armature", "ARMATURE").object = rig
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        rig.select_set(True)
        path = os.path.join(HERE, "models", self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                                  export_image_format="JPEG", export_image_quality=92)
        obj.data.calc_loop_triangles()
        co = np.array([TO_BLENDER.transposed() @ v.co for v in obj.data.vertices])
        lo, hi = co.min(0), co.max(0)
        listing.register(self.name, {
            "category": self.category, "size": [round(float(v), 3) for v in hi - lo],
            "center": [round(float(v), 3) for v in (hi + lo) / 2], "triangles": len(obj.data.loop_triangles),
        })
        print("ГОТОВО", self.name, "костей", len(all_bones), "треугольников", len(obj.data.loop_triangles), lo, hi, os.path.getsize(path) // 1024, "КБ", flush=True)
        self.obj, self.rig = obj, rig


# --- Краска --------------------------------------------------------------------------------


def scales(u, v, size, wide):
    """Черепица из перьев: u — к хвосту, v — вокруг. Возвращает высоту и тень под краем."""
    row = np.floor(u / size)
    a = u / size - row
    b = v / wide + 0.5 * (row % 2)
    b = b - np.round(b)
    f = a + (2 * b) ** 2 * 0.42
    under = f > 1
    shade = np.where(under, np.exp(-(f - 1) / 0.10), 0)
    lift = np.where(under, f - 1, f)
    return lift, shade


def paint_plumage(name, shape, colors, wide=2048, tall=1024, seed=5):
    """colors(w, x, y, z, away) красит пятна; здесь — сами перья: черепица и бородки."""
    x, y, z, around = shape.grid(wide, tall)
    q = ((np.arange(tall, dtype=np.float32) + 0.5) / tall)[:, None]
    w = Wrap(x, y, z, 1 / 600, seed)
    size = colors(w, x, y, z, np.abs(q - 0.5) * around)
    wob = (w.noise(24, 12, 3) - 0.5) * 0.05
    lift, shade = scales(z + wob, (q - 0.5) * around + wob, size, size * 1.15)
    ink = w.c.mean(-1)
    deep = np.where(ink > 0.75, 0.10, 0.26) * step(0.03, 0.06, size)
    barbs = w.noise(420, 180, 2) - 0.5
    w.c *= (1 - shade * deep + (lift - 0.5) * deep * 0.35 + barbs * 0.10)[..., None]
    w.h += (lift - 0.5) * 0.35 - shade * 0.3 + barbs * 0.25
    w.r[:] = 0.78
    w.c = np.clip(w.c, 0, 1)
    w.save(name)


BANDS = {}  # имя -> список полос; полоса — функция (t, v, w) -> цвет


def paint_feathers(name, bands):
    """Лист маховых перьев: полоса на перо, слева очин, справа конец. v от −1 (передняя кромка) до 1."""
    wide, tall = 1024, 96
    BANDS[name] = len(bands)
    t = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide)[None], (tall, wide))
    v = np.broadcast_to(((np.arange(tall, dtype=np.float32) + 0.5) / tall * 2 - 1)[:, None], (tall, wide))
    sheets = []
    for i, band in enumerate(bands):
        w = Wrap(t, v, t, 1 / 600, 20 + i)
        band(w, t, v)
        quill = v + 0.22
        # Бородки расходятся от стержня к концу пера.
        run = t * 90 - np.abs(quill) * 16
        grain = np.sin(run * TAU + w.noise(40, 6, 2) * 9) * 0.5 + (w.noise(300, 20, 2) - 0.5)
        w.c *= (1 + grain * 0.045 - 0.10 * step(0.72, 1.0, np.abs(v)) * (v > 0))[..., None]
        shaft = np.clip(1.3 - np.abs(quill) / (0.075 * (1.05 - t)), 0, 1)
        tone = w.c.mean(-1, keepdims=True)
        w.c += (np.where(tone > 0.5, w.c * 0.80, w.c * 0.6 + 0.10) - w.c) * shaft[..., None]
        w.h += shaft * 0.35 + grain * 0.06 + (v * 0.12)
        w.r[:] = 0.70
        sheets.append(w)
    whole = sheets[0]
    for key in "crmh":
        setattr(whole, key, np.clip(np.concatenate([getattr(w, key) for w in sheets], 0), 0, 1))
    whole.save(name)


def mix(w, a, color):
    w.fill(a, color)


# --- Перья и крыло ---------------------------------------------------------------------------


def feather(m, root, yaw, long, wide, bone, top, low, side=1, lift=0.0, tilt=0.0, droop=0.05, tip=0.72, mat="b_feather", sharp=1.0):
    """Перо: два листа с зазором 0 на кромке. top и low — номера полос краски."""
    rows, cols = 7, 4
    along, across = deg(yaw), deg(yaw - 90)  # across — к задней кромке
    ts = [0.0, 0.12, 0.32, 0.55, 0.76, 0.9, 0.97, 1.0]
    n = BANDS["feather" if mat == "b_feather" else mat]
    for up in (1, -1):
        verts, local, faces = [], [], []
        for t in ts:
            w = wide / 2 * (0.42 + 0.58 * smooth(0, 0.3, t)) * (1 if t <= tip else math.sqrt(max(0, 1 - ((t - tip) / (1 - tip)) ** 2 * sharp)))
            for c in range(cols + 1):
                v = c / cols * 2 - 1
                p = Vector(root) + along * (t * long) + across * (v * w)
                bow = (1 - v * v) * 0.006 * up * (1.2 - t)
                p.y += lift + bow - droop * long * t * t - v * w * math.tan(tilt) - abs(v) * w * 0.05
                verts.append(Vector((p.x * side, p.y, p.z)))
                local.append((min(max(t, 0.004), 0.996), ((top if up > 0 else low) + 0.5 + v * 0.47) / n, 0))
        k = cols + 1
        for i in range(len(ts) - 1):
            for c in range(cols):
                f = (i * k + c, i * k + c + 1, (i + 1) * k + c + 1, (i + 1) * k + c)
                faces.append(f if (up > 0) == (side < 0) else tuple(reversed(f)))
        m.add(verts, faces, mat, local, bone=bone)


def arm(m, s, side):
    """Плечо, предплечье и кисть с кроющими перьями: сплошная шкурка с плавными весами в суставах."""
    a = [Vector(p) for p in s["arm"]]
    a[0] = a[0] - Vector((0.07, 0, 0))
    spots, total = [], sum((a[i + 1] - a[i]).length for i in range(3))
    run = 0
    for i in range(3):
        for k in range(6 if i < 2 else 5):
            t = k / (6 if i < 2 else 4)
            spots.append((i, t, a[i].lerp(a[i + 1], t), run + (a[i + 1] - a[i]).length * t))
        run += (a[i + 1] - a[i]).length
    names = ["Arm" + side, "Fore" + side, "Hand" + side]
    k = 1 if side == "R" else -1
    # Профиль: u — от передней кромки к задней, h — доля толщины. Верх длиннее низа.
    prof = [(1.0, 0.03), (0.82, 0.16), (0.6, 0.32), (0.36, 0.46), (0.16, 0.5), (0.04, 0.36), (0, 0.05), (0.04, -0.28), (0.18, -0.4), (0.4, -0.34), (0.62, -0.2), (0.80, -0.05)]
    verts, local, faces, w = [], [], [], []
    for i, t, p, at in spots:
        f = i + t
        chord, thick, lead = (np.interp(f, range(4), s[key]) for key in ("chord", "thick", "lead"))
        if i == 2 and t == 1:
            chord, thick = chord * 0.5, thick * 0.4
        aft = deg(np.interp(f, [0, 1, 2, 3], [-91, -89, -82, -50]))
        near = {names[i]: 1.0}
        if i > 0 and t < 0.34:
            b = 0.5 - 0.5 * smooth(-0.34, 0.34, t) * 1.0
            b = 0.5 * (1 - t / 0.34)
            near = {names[i]: 1 - b, names[i - 1]: b}
        elif i < 2 and t > 0.66:
            b = 0.5 * (t - 0.66) / 0.34
            near = {names[i]: 1 - b, names[i + 1]: b}
        for j, (u, h) in enumerate(prof):
            q = p + aft * (u * chord - lead) + Vector((0, h * thick + (0.012 if h > 0 else -0.012) * u, 0))
            q.y -= 0.05 * chord * u * u
            verts.append(Vector((q.x * k, q.y, q.z)))
            local.append((at / total, (j + 0.5) / len(prof), 0))
            w.append(near)
    n = len(prof)
    for i in range(len(spots) - 1):
        for j in range(n - 1):
            f = (i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j)
            faces.append(f if k < 0 else tuple(reversed(f)))
    last = (len(spots) - 1) * n
    faces.append(tuple(last + j for j in (range(n) if k > 0 else reversed(range(n)))))
    m.add(verts, faces, "b_arm", local, bone=w)


def wings(m, s, top, low):
    a = [Vector(p) for p in s["arm"]]
    for side, k in (("R", 1), ("L", -1)):
        arm(m, s, side)
        row = 0
        for key, letter, i in (("tertials", "T", 0), ("secondaries", "S", 1), ("primaries", "P", 2)):
            for n, (t, yaw, long, wide) in enumerate(s[key]):
                root = a[i].lerp(a[i + 1], t)
                feather(m, root, yaw, long, wide, f"{letter}{n + 1}{side}", top[letter][min(n, len(top[letter]) - 1)], low[letter][min(n, len(low[letter]) - 1)],
                        k, lift=-0.004 * (row % 3), tilt=math.radians(5), droop=0.07 if letter != "P" else 0.03, tip=0.8 if letter != "P" else 0.6, sharp=1.0)
                row += 1


def tail(m, s, top, low):
    for i in range(6):
        yaw = -90 + (2.5 - i) * s["tail_spread"]
        root = Vector(s["tail"]) + Vector(((i - 2.5) * 0.012, 0, 0))
        feather(m, root, yaw, s["tail_long"] * (1 - 0.02 * abs(i - 2.5)), s["tail_wide"], f"Tail{i + 1}", top, low, 1, lift=0.02 - 0.006 * abs(i - 2.5), droop=0.02, tip=0.86)


def shield(m, s, shape):
    """Сложенное крыло снаружи: кроющие и третьестепенные перья от плеча до хвоста."""
    z0, z1 = shape.z[0], shape.z[-1]
    rows, cols = 22, 9
    for k in (1, -1):
        verts, local, faces, w = [], [], [], []
        for i in range(rows + 1):
            u = i / rows
            z = z0 + (z1 - z0) * u
            low = curve(s["low"], u)
            for j in range(cols + 1):
                q = low + (0.5 - low) * max(0, j - 1) / (cols - 1)
                p = shape.at(z, q)
                if j == 0:  # подвёрнутая кромка: крыло не лист, у него есть толщина
                    p = Vector((p.x * 0.82, p.y - 0.004, p.z))
                verts.append(Vector((p.x * k, p.y + LIFT, p.z)))
                local.append((u, q if k > 0 else 1 - q, 0))
                w.append({"ShieldA": 0.5, "ShieldB": 0.5})
        n = cols + 1
        for i in range(rows):
            for j in range(cols):
                f = (i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j)
                faces.append(f if k > 0 else tuple(reversed(f)))
        m.add(verts, faces, "b_shield", local, bone=w)


def legs(m, s, skin, web, thigh):
    a = [Vector(p) for p in s["leg"]]
    r0, r1, r2 = s["leg_r"]
    toe, ground = s["toe"], s["ground"]
    for side, k in (("R", 1), ("L", -1)):
        def f(p):
            return Vector((p[0] * k, p[1], p[2]))

        up, ankle, foot = (f(p) for p in a)
        # Оперённая голень уходит в живот, ниже — голая цевка с утолщённым суставом.
        m.tube([up + Vector((0, 0.05, 0)), up.lerp(ankle, 0.3), up.lerp(ankle, 0.62), up.lerp(ankle, 0.72)], [r0 * 1.7, r0 * 1.35, r0 * 0.8, r1], thigh, 9)
        self_w = {"Leg" + side: 1.0}
        for v in range(len(m.how) - 36, len(m.how)):
            m.how[v] = self_w
        start = len(m.how)
        m.tube([up.lerp(ankle, 0.55), up.lerp(ankle, 0.9), ankle, ankle.lerp(foot, 0.12), ankle.lerp(foot, 0.55), foot], [r1, r1 * 1.05, r1 * 1.35, r1 * 1.1, r2, r2 * 1.15], skin, 7)
        for n in range(6):
            w = {"Leg" + side: 1.0} if n < 2 else {"Leg" + side: 0.5, "Shank" + side: 0.5} if n == 2 else {"Shank" + side: 1.0} if n < 5 else {"Foot" + side: 0.5, "Shank" + side: 0.5}
            for v in range(7):
                m.how[start + n * 7 + v] = w
        base = Vector((foot.x, ground + r2 * 0.9, foot.z))

        def build():
            tips = []
            for ang, long in ((-24, 0.92), (2, 1.0), (30, 0.9)):
                d = Vector((math.sin(math.radians(ang)) * k, 0, -math.cos(math.radians(ang))))
                tip = base + d * toe * long
                tip.y = ground + r2 * 0.42
                mid = base.lerp(tip, 0.5)
                mid.y += r2 * 0.25
                m.tube([foot, base, mid, tip], [r2 * 1.1, r2 * 0.95, r2 * 0.72, r2 * 0.5], skin, 6)
                m.tube([tip, tip + d * toe * 0.12 + Vector((0, -r2 * 0.25, 0))], [r2 * 0.42, r2 * 0.08], "b_claw", 5)
                tips.append((mid, tip))
            back = base + Vector((0.02 * k, 0, toe * 0.28))
            m.tube([base, back], [r2 * 0.7, r2 * 0.3], skin, 5)
            for (m0, t0), (m1, t1) in zip(tips, tips[1:]):
                hollow = (t0 + t1) / 2 + (base - (t0 + t1) / 2) * 0.16
                pts = [base, m0, t0, hollow, t1, m1]
                for up_ in (1, -1):
                    vs = [p + Vector((0, 0.003 * up_, 0)) for p in pts]
                    face = [(0, 1, 2, 3), (0, 3, 4, 5)]
                    flip = (up_ > 0) == (k > 0)
                    m.add(vs, [f if flip else tuple(reversed(f)) for f in face], web, [((p - base).length / toe, 0.3 * n, 0) for n, p in enumerate(pts)])

        m.on("Foot" + side, build)


def neck_weights(s):
    """Веса вдоль шеи по расстоянию до ломаной из костей."""
    pts = [Vector((0, 0.02, -0.0))] + [Vector(at) for _, at in s["neck"]]
    names = ["Body"] + [n for n, _ in s["neck"]]

    def of(p):
        p = Vector((0, p.y, p.z))
        # Место на ломаной: номер кости плюс доля до следующей.
        best, spot = 1e9, 0
        ends = pts + [pts[-1] + (pts[-1] - pts[-2]).normalized() * 0.5]
        for i in range(len(ends) - 1):
            d = ends[i + 1] - ends[i]
            t = min(max((p - ends[i]).dot(d) / d.length_squared, 0), 1)
            e = (ends[i] + d * t - p).length
            if e < best - 1e-6:
                best, spot = e, i + t
        w = {}
        for i, name in enumerate(names):
            # Кость i ведёт от своей точки до следующей; у сустава — пополам, переход во всю длину звена.
            a = smooth(i - 0.5, i + 0.5, spot) if i else 1.0
            b = 1 - smooth(i + 0.5, i + 1.5, spot) if i < len(names) - 1 else 1.0
            if a * b > 0.01:
                w[name] = a * b
        total = sum(w.values())
        return {n: v / total for n, v in w.items()}

    return of


def eye(m, shape, z, y, r, iris, sunk=0.45):
    for k in (1, -1):
        p = shape.side(z, y, k)
        out = Vector((k, 0.10, -0.28)).normalized()
        c = p - out * r * sunk

        def build():
            m.blob(c, (r, r, r), iris, 3)
            m.blob(c + out * r * 0.52, (r * 0.62, r * 0.62, r * 0.62), "b_pupil", 3)
            m.blob(c + out * r * 0.98 + Vector((0, r * 0.28, -r * 0.2)), (r * 0.16,) * 3, "b_glint", 1)

        m.on("Head", build)


# --- Чайка ----------------------------------------------------------------------------------

WHITE, GREY, BLACK = (243, 243, 240), (150, 160, 171), (26, 27, 30)


def gull_paint(body, cover):
    def coat(w, x, y, z, away):
        rag = (w.noise(60, 30, 3) - 0.5) * 0.05
        w.fill(np.ones(w.shape, np.float32), WHITE)
        w.fill(step(0.05, -0.32, y) * step(-0.5, 0.0, z) * 0.35, (206, 211, 216))
        edge = np.interp(z, [-0.46, -0.36, -0.2, 0.2, 0.46, 0.60], [-0.02, 0.12, 0.19, 0.20, 0.13, -0.02])
        w.fill(step(0.02, -0.02, away - edge + rag), GREY)
        # Кольцо у глаза и лёгкая тень щеки.
        d = np.hypot(z + 0.835, y - 0.332)
        w.fill(step(0.039, 0.033, d), (206, 120, 52))
        w.fill(step(0.085, 0.045, d) * 0.22, (150, 150, 152))
        return np.interp(z, [-0.9, -0.55, -0.2, 0.7], [0.028, 0.045, 0.085, 0.10]).astype(np.float32)

    paint_plumage("gull_body", body, coat)

    def fold(w, x, y, z, away):
        u = (z - z.min()) / (z.max() - z.min())
        rag = (w.noise(50, 30, 3) - 0.5) * 0.04
        w.fill(np.ones(w.shape, np.float32), GREY)
        w.fill(step(0.70, 0.74, u + rag) * step(0.84, 0.80, u + rag) * step(0.02, 0.05, away) * 0.9, WHITE)  # полумесяц третьестепенных
        w.fill(step(0.80, 0.86, u + rag), (74, 78, 84))
        rim = (0.5 - np.interp(u, *zip(*GULL["low"]))) * 1.35 - away  # до нижнего края щитка
        w.fill(step(0.07, 0.035, rim + rag * 0.5) * step(0.2, 0.3, u) * step(0.8, 0.7, u) * 0.9, (228, 230, 230))  # светлый край второстепенных
        return np.interp(u, [0, 0.3, 0.7, 1], [0.05, 0.085, 0.15, 0.2]).astype(np.float32)

    paint_plumage("gull_shield", cover, fold, seed=9)

    def primary(i, under):
        start = [1.2, 0.93, 0.80, 0.66, 0.52, 0.40, 0.30][i]
        base = (222, 226, 230) if under else (156, 166, 177)

        def band(w, t, v):
            w.fill(np.ones(w.shape, np.float32), base)
            w.fill(step(start - 0.05, start + 0.05, t + v * 0.05), (58, 60, 64) if under else BLACK)
            w.fill(step(0.95, 0.965, t + 0.01 * v), WHITE)
            if i >= 5:
                w.fill(step(0.74, 0.76, t) * step(0.88, 0.86, t) * (0.95 if i == 6 else 0.8), WHITE)
        return band

    def grey(w, t, v):
        w.fill(np.ones(w.shape, np.float32), (154, 164, 175))
        w.fill(step(0.78, 0.84, t + 0.03 * v * v), WHITE)

    def pale(w, t, v):
        w.fill(np.ones(w.shape, np.float32), (232, 235, 237))
        w.fill(step(0.7, 0.2, t) * 0.4, (208, 214, 220))

    def white(w, t, v):
        w.fill(np.ones(w.shape, np.float32), (246, 246, 243))

    paint_feathers("feather", [*[primary(i, False) for i in range(7)], *[primary(i, True) for i in range(7)], grey, pale, white])
    paint_arm("gull_arm", GREY, (238, 240, 240), WHITE, (0.045, 0.075))


def paint_arm(name, top, low, edge, size):
    wide, tall = 1024, 512
    s = np.broadcast_to(((np.arange(wide, dtype=np.float32) + 0.5) / wide)[None], (tall, wide))
    a = np.broadcast_to(((np.arange(tall, dtype=np.float32) + 0.5) / tall * 12 - 0.5)[:, None], (tall, wide))
    # Номер точки профиля → доля хорды: 6 — передняя кромка, меньше — верх, больше — низ.
    u = np.interp(a, range(12), [1.0, 0.82, 0.6, 0.36, 0.16, 0.04, 0, 0.04, 0.18, 0.4, 0.62, 0.80]).astype(np.float32)
    w = Wrap(s, u, s, 1 / 600, 31)
    under = a > 6
    w.fill(np.ones(w.shape, np.float32), top)
    w.fill(under * 1.0, low)
    w.fill(step(0.09, 0.03, u + (w.noise(60, 30, 2) - 0.5) * 0.06), edge)
    big = (size[0] + (size[1] - size[0]) * step(0.2, 0.8, u)).astype(np.float32)
    lift, shade = scales(u * 0.42 + (w.noise(30, 20, 2) - 0.5) * 0.02, s * 1.9, big, big)
    deep = np.where(w.c.mean(-1) > 0.75, 0.10, 0.24)
    barbs = w.noise(420, 180, 2) - 0.5
    w.c = np.clip(w.c * (1 - shade * deep + (lift - 0.5) * deep * 0.35 + barbs * 0.1)[..., None], 0, 1)
    w.h += (lift - 0.5) * 0.35 - shade * 0.3 + barbs * 0.2
    w.r[:] = 0.76
    w.save(name)


def bill_node(n, main, tip_color, spot, at, tip_at):
    """Клюв: lp — (z, y, x). К концу темнее или желтее, у нижней челюсти пятно."""
    z = n.axis(n.lp, 0)
    c = n.mix(n.step(tip_at[0], tip_at[1], z), main, tip_color)
    if spot:
        c = n.mix(n.step(0.035, 0.02, n.math("ABSOLUTE", n.math("SUBTRACT", z, at))), c, spot)
    grain = n.noise(n.scale(n.lp, (12, 60, 60)), 3.0, 3)
    c = n.mix(n.math("MULTIPLY", grain, 0.28), c, rgb(120, 92, 60))
    return c, 0.42, 0, grain, 0.004


MATERIALS.update({
    "b_pupil": lambda n: flat(n, rgb(8, 8, 9), 0.08, 0, 0),
    "b_glint": lambda n: flat(n, rgb(255, 255, 255), 0.1, 0, 0),
    "b_claw": lambda n: flat(n, rgb(34, 30, 30), 0.5, 0, 0.2),
    "b_gape": lambda n: flat(n, rgb(70, 26, 20), 0.6, 0, 0.2),
})


def loft(m, rows, mat, bone, rings=9, seg=10):
    shape = Shape(rows, 200, 360)
    verts, local, faces = [], [], []
    zs = np.linspace(rows[0][0], rows[-1][0], rings)
    for z in zs:
        for k in range(seg):
            p = shape.at(float(z), k / seg)
            verts.append(p)
            local.append((p.z, p.y, p.x))
    for i in range(rings - 1):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple(range((rings - 1) * seg, rings * seg)))
    m.add(verts, faces, mat, local, bone=bone)
    return shape


def body_mesh(m, s, shape, mat, weights, seg=22):
    z0, z1 = shape.z[0], shape.z[-1]
    zs = [z0, *np.linspace(z0 + 0.012, z1 - 0.03, 30), z1]
    verts, local, faces, w = [], [], [], []
    for z in zs:
        for k in range(seg + 1):
            p = shape.at(float(z), k / seg)
            verts.append(p)
            local.append(((z - z0) / (z1 - z0), k / seg, 0))
            w.append(weights(p))
    n = seg + 1
    for i in range(len(zs) - 1):
        for k in range(seg):
            faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    m.add(verts, faces, mat, local, bone=w)


def bird_gull():
    s = GULL
    body, cover = Shape(s["body"]), Shape(s["shield"])
    gull_paint(body, cover)
    MATERIALS.update({
        "b_body": wrap("gull_body"), "b_shield": wrap("gull_shield"), "b_feather": wrap("feather"), "b_arm": wrap("gull_arm"),
        "b_iris": lambda n: flat(n, rgb(232, 214, 130), 0.12, 0, 0),
        "b_bill": lambda n: bill_node(n, rgb(236, 178, 52), rgb(240, 196, 84), None, 0, (-1.10, -1.2)),
        "b_bill_low": lambda n: bill_node(n, rgb(232, 172, 50), rgb(236, 190, 84), rgb(206, 44, 26), -1.105, (-1.14, -1.2)),
        "b_leg": lambda n: flat(n, rgb(222, 154, 146), 0.55, 0, 0.35),
        "b_web": lambda n: flat(n, rgb(214, 138, 130), 0.6, 0, 0.4),
        "b_thigh": lambda n: flat(n, rgb(238, 238, 236), 0.8, 0, 0.12),
    })
    m = Bird("bird_gull", s, 144)
    body_mesh(m, s, body, "b_body", neck_weights(s))
    # Клюв: верх с крючком, низ с углом у красного пятна.
    loft(m, [(-1.225, 0.238, 0.004, 0.004, 0.012, 2), (-1.21, 0.252, 0.012, 0.012, 0.020, 2), (-1.17, 0.272, 0.021, 0.022, 0.016, 2),
             (-1.10, 0.282, 0.026, 0.026, 0.012, 2), (-1.0, 0.286, 0.034, 0.034, 0.012, 2), (-0.92, 0.288, 0.045, 0.048, 0.014, 2)], "b_bill", "Head")
    loft(m, [(-1.19, 0.262, 0.006, 0.004, 0.006, 2), (-1.15, 0.262, 0.016, 0.006, 0.018, 2), (-1.115, 0.264, 0.021, 0.008, 0.030, 2),
             (-1.05, 0.268, 0.025, 0.008, 0.026, 2), (-0.92, 0.270, 0.038, 0.010, 0.034, 2)], "b_bill_low", "Jaw")
    for k in (1, -1):  # ноздря
        m.on("Head", lambda: m.blob((0.029 * k, 0.296, -1.045), (0.004, 0.005, 0.022), "b_pupil", 1))
    eye(m, body, -0.835, 0.332, 0.030, "b_iris")
    wings(m, s, {"P": list(range(7)), "S": [14], "T": [14]}, {"P": list(range(7, 14)), "S": [15], "T": [15]})
    tail(m, s, 16, 16)
    shield(m, s, cover)
    legs(m, s, "b_leg", "b_web", "b_thigh")
    m.finish()
    return m


# --- Пеликан ---------------------------------------------------------------------------------

SILVER, UMBER, COAL, CREAM, NAPE = (142, 136, 128), (92, 78, 66), (40, 36, 34), (238, 232, 214), (96, 52, 32)


def pelican_paint(body, cover, head):
    def coat(w, x, y, z, away):
        w.fill(np.ones(w.shape, np.float32), (74, 62, 54))
        w.fill(step(-0.05, 0.12, y) * step(-0.9, -0.6, z), SILVER)
        streak = w.noise(26, 150, 3)
        w.fill(step(0.45, 0.75, streak) * 0.45, (176, 168, 156))
        w.fill(step(0.55, 0.25, streak) * 0.35, UMBER)
        w.fill(step(-0.78, -0.95, z), NAPE)
        return np.interp(z, [-0.95, -0.4, 1.2], [0.06, 0.11, 0.15]).astype(np.float32)

    paint_plumage("pel_body", body, coat)

    def fold(w, x, y, z, away):
        u = (z - z.min()) / (z.max() - z.min())
        w.fill(np.ones(w.shape, np.float32), SILVER)
        streak = w.noise(24, 160, 3)
        w.fill(step(0.45, 0.7, streak) * 0.6, (186, 178, 166))
        w.fill(step(0.55, 0.3, streak) * 0.4, UMBER)
        w.fill(step(0.7, 0.92, u) * 0.8, (84, 74, 66))
        return np.interp(u, [0, 0.3, 0.7, 1], [0.08, 0.13, 0.22, 0.3]).astype(np.float32)

    paint_plumage("pel_shield", cover, fold, seed=9)

    def crown(w, x, y, z, away):
        w.fill(np.ones(w.shape, np.float32), CREAM)
        w.fill(step(0.10, 0.02, away) * step(-1.66, -1.56, z), (232, 200, 104))  # жёлтый лоб
        w.fill(step(-1.45, -1.36, z) * step(0.09, 0.05, away), NAPE)
        d = np.hypot((z + 1.615) * 0.8, y - 0.965)
        w.fill(step(0.062, 0.048, d), (128, 112, 108))  # голая кожа у глаза
        w.fill(step(0.040, 0.034, d), (178, 92, 92))
        return np.full(w.shape, 0.045, np.float32)

    paint_plumage("pel_head", head, crown, 1024, 512, seed=12)

    def quill(dark, light, at):
        def band(w, t, v):
            w.fill(np.ones(w.shape, np.float32), light)
            w.fill(step(at, at + 0.35, t + v * 0.12), dark)
        return band

    paint_feathers("feather", [
        quill((30, 28, 28), (70, 62, 58), 0.05), quill((62, 56, 52), (128, 120, 112), 0.1),  # первостепенные
        quill((72, 62, 54), (138, 130, 120), 0.35), quill((104, 96, 88), (150, 142, 132), 0.3),  # второстепенные
        quill((92, 84, 76), (140, 132, 122), 0.3), quill((104, 96, 88), (128, 120, 112), 0.4),  # хвост
    ])
    paint_arm("pel_arm", (150, 142, 132), (150, 138, 124), (112, 98, 84), (0.05, 0.10))


def neck_coat(n):
    """Шея: каштановая сзади, светлая спереди; lp = (длина, половина обвода, доля)."""
    half = n.axis(n.lp, 1)
    c = n.mix(n.step(0.52, 0.72, n.math("ADD", half, n.math("MULTIPLY", n.noise(n.pos, 9.0, 3), 0.12))), rgb(*NAPE), rgb(*CREAM))
    fine = n.noise(n.scale(n.lp, (30, 60, 30)), 3.0, 4)
    c = n.mix(n.math("MULTIPLY", fine, 0.35), c, rgb(110, 84, 64))
    return c, 0.82, 0, fine, 0.008


def pouch(n):
    """Горловой мешок: складки вдоль, тёмная олива с красным отливом."""
    fold = n.noise(n.scale(n.lp, (2.2, 34, 34)), 2.0, 3)
    c = n.mix(fold, rgb(84, 66, 52), rgb(136, 96, 72))
    c = n.mix(n.step(-1.95, -2.35, n.axis(n.lp, 0)), c, rgb(150, 136, 112))
    return c, 0.5, 0, fold, 0.012


def bird_pelican():
    s = PELICAN
    body, cover = Shape(s["body"]), Shape(s["shield"])
    head_rows = [(-1.76, 0.905, 0.03, 0.03, 0.03, 2), (-1.74, 0.908, 0.080, 0.068, 0.062, 2), (-1.66, 0.925, 0.112, 0.100, 0.092, 2), (-1.56, 0.925, 0.126, 0.112, 0.112, 2),
                 (-1.46, 0.895, 0.118, 0.100, 0.122, 2), (-1.37, 0.845, 0.096, 0.075, 0.105, 2), (-1.33, 0.82, 0.05, 0.04, 0.05, 2), (-1.32, 0.815, 0.006, 0.005, 0.006, 2)]
    head = Shape(head_rows)
    pelican_paint(body, cover, head)
    MATERIALS.update({
        "b_body": wrap("pel_body"), "b_shield": wrap("pel_shield"), "b_feather": wrap("feather"), "b_arm": wrap("pel_arm"), "b_head": wrap("pel_head"),
        "b_neck": neck_coat, "b_pouch": pouch,
        "b_iris": lambda n: flat(n, rgb(226, 214, 176), 0.12, 0, 0),
        "b_bill": lambda n: bill_node(n, rgb(176, 160, 134), rgb(206, 150, 84), None, 0, (-2.25, -2.6)),
        "b_leg": lambda n: flat(n, rgb(48, 46, 48), 0.6, 0, 0.35),
        "b_web": lambda n: flat(n, rgb(56, 53, 54), 0.65, 0, 0.35),
        "b_thigh": lambda n: flat(n, rgb(82, 70, 60), 0.85, 0, 0.3),
    })
    m = Bird("bird_pelican", s, 148)
    of = neck_weights(s)
    body_mesh(m, s, body, "b_body", of)
    path = [(0, 0.05, -0.74), (0, 0.13, -0.86), (0, 0.23, -0.95), (0, 0.33, -1.04), (0, 0.44, -1.13), (0, 0.54, -1.215), (0, 0.64, -1.30), (0, 0.74, -1.385), (0, 0.82, -1.45), (0, 0.88, -1.51), (0, 0.91, -1.56)]
    m.tube(path, [0.19, 0.172, 0.150, 0.130, 0.115, 0.106, 0.102, 0.102, 0.106, 0.108, 0.09], "b_neck", 14)
    for i in range(len(path) * 14):
        ring = len(m.how) - len(path) * 14 + i
        m.how[ring] = of(Vector(path[i // 14]))
    verts, local, faces = [], [], []
    seg, zs = 16, np.linspace(-1.76, -1.32, 13)
    for z in zs:
        for k in range(seg + 1):
            verts.append(head.at(float(z), k / seg))
            local.append(((z + 1.76) / 0.44, k / seg, 0))
    for i in range(len(zs) - 1):
        for k in range(seg):
            n = seg + 1
            faces.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    m.add(verts, faces, "b_head", local, bone="Head")
    # Длинный плоский клюв с крючком и мешок под ним.
    loft(m, [(-2.80, 0.800, 0.008, 0.006, 0.03, 2), (-2.785, 0.822, 0.030, 0.012, 0.034, 2), (-2.72, 0.848, 0.048, 0.016, 0.012, 2.4), (-2.5, 0.858, 0.054, 0.018, 0.010, 2.4),
             (-2.1, 0.870, 0.048, 0.024, 0.012, 2.2), (-1.85, 0.886, 0.052, 0.038, 0.014, 2), (-1.68, 0.905, 0.074, 0.064, 0.02, 2)], "b_bill", "Head", 14, 12)
    loft(m, [(-2.74, 0.832, 0.010, 0.006, 0.008, 2), (-2.6, 0.832, 0.040, 0.008, 0.026, 2), (-2.3, 0.838, 0.046, 0.010, 0.070, 1.9), (-2.0, 0.846, 0.050, 0.012, 0.115, 1.8),
             (-1.78, 0.856, 0.062, 0.014, 0.130, 1.8), (-1.6, 0.862, 0.070, 0.02, 0.09, 1.9), (-1.5, 0.862, 0.05, 0.02, 0.05, 2)], "b_pouch", "Jaw", 14, 12)
    eye(m, head, -1.615, 0.965, 0.030, "b_iris")
    # Хохолок на затылке.
    for i in range(5):
        a = Vector((0.018 * (i - 2), 0.985 - 0.012 * i, -1.44 + 0.02 * i))
        m.on("Head", lambda: m.tube([a, a + Vector((0.01 * (i - 2), -0.02, 0.07)), a + Vector((0.016 * (i - 2), -0.07, 0.13))], [0.016, 0.012, 0.002], "b_neck", 5))
    wings(m, s, {"P": [0], "S": [2], "T": [2]}, {"P": [1], "S": [3], "T": [3]})
    tail(m, s, 4, 5)
    shield(m, s, cover)
    legs(m, s, "b_leg", "b_web", "b_thigh")
    m.finish()
    return m


if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BIRDS)
    for name in names:
        if os.environ.get("POSES") != "1":
            {"bird_gull": bird_gull, "bird_pelican": bird_pelican}[name]()
        from bird_poses import sheet
        sheet(name, BIRDS[name])
