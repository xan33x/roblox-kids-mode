"""Позы птиц для birds.py: те же углы, что в client/Bird.luau, и лист рендеров, чтобы их проверить."""

import math
import os

import bpy
from mathutils import Euler, Matrix, Vector

import harborkit
from harborkit import HERE, TO_BLENDER

LIFT = 4.0


def rot(axis, a):
    return Matrix.Rotation(math.radians(a), 3, axis)


def yaw_of(a, b):
    return math.degrees(math.atan2(-(b[2] - a[2]), b[0] - a[0]))


# Крыло: углы в градусах. arm, fore, hand — куда смотрит звено (0 — вбок, 90 — вперёд, −90 — назад);
# up — подъём плеча, twist — нос крыла вверх, bend — кисть вверх, fan — раскрытие пальцев.
def wing(s, side, fold=0.0, flex=0.0, up=6.0, twist=0.0, bend=0.0, sweep=0.0, fan=1.0, sink=(0, 0, 0)):
    a = s["arm"]
    rest = [yaw_of(a[i], a[i + 1]) for i in range(3)]
    shut = s["shut"]
    # Полусогнутое крыло: плечо назад, предплечье вперёд, кисть назад.
    bent = [rest[0] - 26 * flex, rest[1] + 24 * flex, rest[2] - 34 * flex]
    want = [bent[i] + (shut["bones"][i] - bent[i]) * fold + sweep * (1 - fold) for i in range(3)]
    k = 1 if side == "R" else -1

    def turn(y, x=0.0, z=0.0):
        return rot("Z", z * k) @ rot("X", x) @ rot("Y", y * k)

    move = [want[i] - rest[i] for i in range(3)]
    out = {}
    out["Arm" + side] = (turn(move[0], twist, up * (1 - fold) + shut["roll"] * fold), Vector((sink[0] * k, sink[1], sink[2])) * fold)
    out["Fore" + side] = (turn(move[1] - move[0]), None)
    out["Hand" + side] = (turn(move[2] - move[1], 0, bend * (1 - fold)), None)
    for key, letter, i in (("tertials", "T", 0), ("secondaries", "S", 1), ("primaries", "P", 2)):
        for n, (_, yaw, *_) in enumerate(s[key]):
            # Перо почти не поворачивается вслед за звеном: веер складывается.
            follow = {"T": 0.1, "S": 0.12, "P": 0.62}[letter]
            aim = yaw + move[i] * follow if fold == 0 else (yaw + (bent[i] - rest[i]) * follow) * (1 - fold) + shut[letter][n] * fold
            if letter == "P":
                aim += (1 - fan) * (-60 - aim) * 0.35 * (1 - fold)
            out[f"{letter}{n + 1}{side}"] = (turn(aim - yaw - move[i], 0, bend * 0.12 * n * (1 - fold) if letter == "P" else 0), None)
    return out


def shield(out, shut):
    a = 90 * (1 - shut)
    out["ShieldA"] = (rot("Z", a), Vector((0, -LIFT, 0)))
    out["ShieldB"] = (rot("Z", -a), Vector((0, -LIFT, 0)))


def neck(out, s, lean, pitch, yaw=None, jaw=0.0):
    """Наклон и поворот каждого звена шеи относительно горизонта: корпус качается, а голова держит уровень."""
    before = rot("X", lean)
    for i, (name, _) in enumerate(s["neck"]):
        now = rot("Y", yaw[i] if yaw else 0) @ rot("X", pitch[i])
        out[name] = (before.transposed() @ now, None)
        before = now
    out["Jaw"] = (rot("X", -jaw), None)


def legs(out, lean=0.0, crouch=0.0, tuck=0.0, toes=0.0, reach=0.0):
    """lean — наклон корпуса: лапы стоят отвесно; tuck — поджаты назад; reach — вытянуты вперёд."""
    for side in "RL":
        out["Leg" + side] = (rot("X", (-lean - crouch) * (1 - tuck) - 62 * tuck + reach), None)
        out["Shank" + side] = (rot("X", 2 * crouch * (1 - tuck) - 46 * tuck - reach * 0.3), None)
        out["Foot" + side] = (rot("X", -crouch * (1 - tuck) - 62 * tuck + toes), None)


def tail(out, s, pitch=0.0, spread=0.0):
    out["Tail"] = (rot("X", pitch), None)
    for i in range(6):
        out[f"Tail{i + 1}"] = (rot("Y", (2.5 - i) * spread), None)


SHUT = {
    "bird_gull": dict(bones=(-86, 92, -92), roll=-98, T=(-98, -98, -98), S=(-106, -106, -105, -104, -103), P=(-101, -101.5, -102, -102.5, -103, -103.5, -104), sink=(-0.055, -0.16, 0.21)),
    "bird_pelican": dict(bones=(-86, 92, -92), roll=-98, T=(-98, -98, -98), S=(-108, -108, -107, -106, -105, -104), P=(-101, -101.5, -102, -102.5, -103, -103.5, -104), sink=(-0.11, -0.20, 0.30)),
}


def flying(s, name, **w):
    out = {}
    for side in "RL":
        out.update(wing(s, side, **w))
    shield(out, 0)
    legs(out, tuck=1)
    tail(out, s, 0, 0)
    neck(out, s, 0, (-14, -22, 2) if name == "bird_gull" else (96, 130, 74, 0, 4))
    return out


def poses(s, name):
    gull = name == "bird_gull"
    s["shut"] = SHUT[name]
    sit = {}
    for side in "RL":
        sit.update(wing(s, side, fold=1, sink=SHUT[name]["sink"]))
    shield(sit, 1)
    lean = 14 if gull else 30
    legs(sit, lean=lean)
    tail(sit, s, -4 if gull else -8, -3)
    neck(sit, s, lean, (40, 50, 0) if gull else (78, 100, 66, 26, -26))
    preen = dict(sit)
    if gull:
        neck(preen, s, lean, (62, 70, -48), (40, 95, 160))
    else:
        neck(preen, s, lean, (88, 112, 100, 70, -58), (15, 45, 80, 120, 165))
    flare = flying(s, name, up=34, flex=0.12, twist=26, bend=6, sweep=16)
    tail(flare, s, -28, 9)
    legs(flare, lean=52, reach=34, toes=26)
    neck(flare, s, 52, (30, 16, 2) if gull else (72, 82, 42, 2, -8))
    return [
        ("glide", 0, flying(s, name)),
        ("top", 0, flying(s, name, up=42, bend=2, twist=0, flex=0.05)),
        ("down", 0, flying(s, name, up=4, bend=9, twist=-7, sweep=5)),
        ("bottom", 0, flying(s, name, up=-28, bend=6, twist=-3, sweep=8)),
        ("rise", 0, flying(s, name, up=2, bend=-34, twist=13, flex=0.8, sweep=-5, fan=0.7)),
        ("flare", 52, flare),
        ("sit", lean, sit),
        ("preen", lean, preen),
    ]


def sheet(name, s):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "models", name + ".glb"))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    scene = bpy.context.scene
    harborkit.studio(24)
    big = 1.0 if name == "bird_gull" else 1.75
    own = rig.matrix_world.to_3x3()
    root = bpy.data.objects.new("root", None)
    scene.collection.objects.link(root)
    rig.parent = root
    T = TO_BLENDER.to_4x4()
    scene.render.resolution_x, scene.render.resolution_y = 520, 400
    shots = []
    for label, lean, pose in poses(s, name):
        if os.environ.get("ONLY") and label not in os.environ["ONLY"]:
            continue
        for b in rig.pose.bones:
            b.matrix_basis = Matrix.Identity(4)
        for bone, (r, move) in pose.items():
            b = rig.pose.bones[bone]
            base = (own @ b.bone.matrix_local.to_3x3()).normalized()
            m = (TO_BLENDER @ r @ TO_BLENDER.transposed())
            basis = (base.inverted() @ m @ base).to_4x4()
            if move:
                basis.translation = base.inverted() @ (TO_BLENDER @ move)
            b.matrix_basis = basis
        root.matrix_world = T @ rot("X", lean).to_4x4() @ T.inverted()
        views = [(1.0, 0.45, -0.9), (0, 0.25, -1), (1, 0.05, 0.02)] if label in ("sit", "flare") else [(0.8, 0.6, -0.9), (0.05, 0.12, -1)] if label != "glide" else [(0.01, 1, 0.0), (0.8, 0.6, -0.9)]
        for i, v in enumerate(views):
            wide = 3.4 if label in ("sit", "preen") else 6.4
            harborkit.camera(Vector(v).normalized() * wide * big, Vector((0, 0.05 * big, -0.1 * big)), 60)
            scene.render.filepath = os.path.join(bpy.app.tempdir, f"{name}_{len(shots):02d}.jpg")
            bpy.ops.render.render(write_still=True)
            shots.append(scene.render.filepath)
    import subprocess
    cmd = ["ffmpeg", "-y", "-v", "error"]
    for p in shots:
        cmd += ["-i", p]
    cols = 5
    lay = "|".join(f"{(i % cols) * 520}_{(i // cols) * 400}" for i in range(len(shots)))
    cmd += ["-filter_complex", "".join(f"[{i}]" for i in range(len(shots))) + f"xstack=inputs={len(shots)}:layout={lay}:fill=gray", "-q:v", "3", os.path.join(HERE, "renders", name + "_poses.jpg")]
    subprocess.run(cmd, check=True)
    print("ПОЗЫ", name, len(shots), flush=True)
