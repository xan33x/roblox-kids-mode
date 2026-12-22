"""Общий набор для рыб Cast For Sea Monsters: лепка, глаза, скелет, ткань, экспорт и рендеры.

Скрипт рыбы (art/fish/<id>/build.py) описывает только форму и раскраску, остальное здесь:
  kit = fishkit.Kit("sardine", colors)
  kit.blob(...), kit.fin(...)         — простые формы, из которых лепится тело
  body = kit.fuse("Body", tris=7500)  — всё сплавляется в одну мягкую сетку
  kit.eyes(...), kit.smile(...)       — большие глаза с радужкой и вышитая улыбка
  kit.finish(bones, weights, paint)   — скелет, ткань, GLB и рендеры (обычные, редкости, мутации)

Рыба плывёт в сторону -Y, вверх — Z, размеры — в студах игры. Ткань рисует
art/common/fabric.py: развёртка, ворс/чешуя, тень в складках, одна текстура на рыбу —
мутации в игре делаются материалом поверх неё.

Переменные окружения: SKIP_RENDER=1 — без рендеров; SAMPLES — качество (по умолчанию 40);
VIEWS=side,front — только эти кадры; SHOWCASE=1 — ещё листы редкостей и мутаций.
"""

import math
import os
import sys

import bpy  # раньше bmesh: иначе набор не запускается из pip-модуля bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "common"))
import fabric  # noqa: E402
from fabric import mix, noise, rgb, step  # noqa: E402

fabric.SIZE = 1024  # рыб в аквариуме много: текстура вдвое меньше, чем у плюша
fabric.STRIP = fabric.SIZE // 16

Z = Vector((0, 0, 1))
FRONT = Vector((0, -1, 0))

# Цвета редкостей — как в src/shared/Config.luau (Rarities).
RARITIES = [
    ("Common", (200, 205, 215)),
    ("Uncommon", (110, 220, 120)),
    ("Rare", (80, 160, 255)),
    ("Epic", (170, 90, 255)),
    ("Legendary", (255, 180, 40)),
    ("Mythic", (255, 70, 120)),
    ("Secret", (40, 40, 40)),
    ("Monster", (255, 40, 40)),
]
MUTATIONS = ["Normal", "Gold", "Diamond", "Rainbow", "Abyssal"]


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgba(hex_color):
    return (*(linear(int(hex_color[i : i + 2], 16) / 255) for i in (1, 3, 5)), 1)


def lin3(c255):
    return tuple(linear(c / 255) for c in c255)


def basis(n, up):
    """Матрица 3x3: x — вправо, y — вверх, z — наружу (по n)."""
    n = n.normalized()
    right = up.cross(n).normalized()
    return Matrix((right, n.cross(right), n)).transposed()


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bvh(o):
    return BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])


def project(tree, p, n, far=1.5):
    hit = tree.ray_cast(p + n * far, -n)[0]
    return hit if hit is not None else tree.find_nearest(p)[0]


def read_png(path):
    image = bpy.data.images.load(path)
    w, h = image.size
    pixels = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(h, w, 4), image


def blur(a, radius):
    """Размытие: три прохода скользящего среднего по строкам и столбцам."""
    for _ in range(3):
        for axis in (0, 1):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (radius + 1, radius)
            total = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis, dtype=np.float64)
            n, step_ = a.shape[axis], 2 * radius + 1
            a = np.take(total, range(step_, step_ + n), axis) - np.take(total, range(n), axis)
            a = (a / step_).astype(np.float32)
    return a


class Kit:
    def __init__(self, fish_id, colors, out_dir, budget=5000):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.id = fish_id
        self.title = "".join(part.capitalize() for part in fish_id.split("_"))
        self.out = out_dir
        self.colors = dict(colors)
        self.colors.setdefault("Shine", "#FFFFFF")
        self.colors.setdefault("Mouth", "#3A2A55")
        self.colors.setdefault("Eye", "#18203A")
        self.scene = bpy.context.scene
        self.mats = {}
        for name, hex_color in self.colors.items():
            m = bpy.data.materials.new(name)
            m.use_nodes = True
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = rgba(hex_color)
            self.mats[name] = m
        self.eyes_info = {}
        self.extra_parts = []  # жёсткие детали: (объект, кость)
        self.budget = budget  # треугольников: Common–Rare 5000, Epic–Monster 15000
        self.glows = []  # свечения следующего кадра витрины

    # --- Лепка ---------------------------------------------------------------------
    def make(self, name, verts, faces, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.materials.append(self.mats[mat])
        o = bpy.data.objects.new(name, me)
        self.scene.collection.objects.link(o)
        return o

    def ellipsoid(self, name, center, scale, mat="Main", rot=None, seg=24, rings=12):
        rot = rot or Matrix.Identity(3)
        center = Vector(center)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
        verts = [center + rot @ Vector([v.co[i] * scale[i] for i in range(3)]) for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        return self.make(name, verts, faces, mat)

    def blob(self, center, scale, rot=None, group="Body"):
        """Кусочек формы; все кусочки одной группы потом сплавляются в одну сетку."""
        return self.ellipsoid("_" + group, center, scale, "Main", rot, 28, 14)

    def fin(self, points, thickness, axis, group="Body"):
        """Плавник: цепочка плоских овалов. points — [(центр, радиус)], axis — ось толщины (0, 1, 2)."""
        for at, r in points:
            scale = [r, r, r]
            scale[axis] = thickness
            self.ellipsoid("_" + group, at, scale, "Main", None, 20, 10)

    def tube(self, points, group="Body"):
        """Мягкая трубка (щупальце, хвостик): [(центр, радиус)] со сгущением шариков."""
        for (a, ra), (b, rb) in zip(points, points[1:]):
            steps = max(2, int((Vector(b) - Vector(a)).length / (min(ra, rb) * 0.6)))
            for k in range(steps):
                t = k / steps
                r = ra + (rb - ra) * t
                self.ellipsoid("_" + group, Vector(a).lerp(Vector(b), t), (r, r, r), "Main", None, 16, 8)
        at, r = points[-1]
        self.ellipsoid("_" + group, at, (r, r, r), "Main", None, 16, 8)

    def join(self, objs, name):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        objs[0].name = objs[0].data.name = name
        return objs[0]

    def apply(self, o, kind, **opts):
        mod = o.modifiers.new(kind, kind)
        for key, value in opts.items():
            setattr(mod, key, value)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)

    def fuse(self, name, tris, voxel=0.022, smooth_iterations=6, group="Body", mat="Main"):
        """Сплавляет кусочки группы в одну мягкую сетку примерно на tris треугольников."""
        parts = [o for o in self.scene.objects if o.name.startswith("_" + group)]
        o = self.join(parts, name)
        self.apply(o, "REMESH", mode="VOXEL", voxel_size=voxel, use_smooth_shade=True)
        self.apply(o, "SMOOTH", factor=0.5, iterations=smooth_iterations)
        have = sum(len(p.vertices) - 2 for p in o.data.polygons)
        if have > tris:
            self.apply(o, "DECIMATE", ratio=tris / have)
        o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
        o.data.materials.clear()
        o.data.materials.append(self.mats[mat])
        return o

    # --- Лицо ----------------------------------------------------------------------
    def eyes(self, skin, center, looks, size, bone="Body"):
        """Большие блестящие глаза: looks — направления взгляда для каждой стороны (s = -1, 1)."""
        self.many_eyes(skin, {s: (center, look) for s, look in looks.items()}, size, bone)

    def many_eyes(self, skin, places, size, bone="Body", far=2.0):
        """Глаза в нескольких местах (гидра): places — {ключ: (центр головы, взгляд)}; far — откуда светит луч."""
        eyes, shines = [], []
        for s, (center, look) in places.items():
            look = Vector(look).normalized()
            hit = skin.ray_cast(Vector(center) + look * far, -look)[0]
            rot = basis(look, Z)
            rx, ry, depth = size
            at = hit + look * 0.01
            self.eyes_info[s] = (tuple(at), tuple(look), rx, ry)
            eyes.append(self.ellipsoid("_eye", at, (rx, ry, depth), "Eye", rot, 20, 7))
            for dx, dy, r in ((0.35, 0.4, 0.32), (-0.3, -0.38, 0.15)):
                x, y = dx * rx, dy * ry
                d = depth * math.sqrt(max(0, 1 - (x / rx) ** 2 - (y / ry) ** 2))
                shines.append(self.ellipsoid("_shine", at + rot @ Vector((x, y, d)), (r * rx, r * rx, 0.01), "Shine", rot, 8, 3))
        self.extra_parts.append((self.join(eyes, "EyeBalls"), bone))
        self.extra_parts.append((self.join(shines, "EyeShine"), bone))

    def smile(self, skin, arc, radius=0.016, bone="Body"):
        """Вышитая улыбка: arc — точки (x, z), проецируются на мордочку спереди."""
        cu = bpy.data.curves.new("_mouth", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = radius
        cu.bevel_resolution = 1
        cu.use_fill_caps = True
        sp = cu.splines.new("POLY")
        sp.points.add(len(arc) - 1)
        for i, (x, z) in enumerate(arc):
            sp.points[i].co = (*(project(skin, Vector((x, -1, z)), FRONT) + FRONT * 0.006), 1)
        o = bpy.data.objects.new("_mouth", cu)
        self.scene.collection.objects.link(o)
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(o)
        me.materials.clear()
        me.materials.append(self.mats["Mouth"])
        mouth = bpy.data.objects.new("Mouth", me)
        self.scene.collection.objects.link(mouth)
        self.extra_parts.append((mouth, bone))

    def split(self, fish, name):
        """Отделяет грани с меткой face = 1 (глаза) в свой объект с тем же скелетом и тканью."""
        other = fish.copy()
        other.data = fish.data.copy()
        other.name = other.data.name = name
        self.scene.collection.objects.link(other)
        for o, keep in ((fish, 0), (other, 1)):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            layer = bm.faces.layers.int["face"]
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != keep], context="FACES")
            bm.to_mesh(o.data)
            bm.free()
            o.data.attributes.remove(o.data.attributes["face"])
        return other

    def rigid(self, o, bone):
        self.extra_parts.append((o, bone))

    # --- Раскраска: общее для всех рыб ------------------------------------------------
    def paint_eyes(self, which, p, n, color, rough, height):
        """Глаз: тёмный зрачок, цветная радужка с лучиками и тёмный ободок."""
        eyes = which.get("EyeBalls")
        if eyes is None or not eyes.any():
            return color
        iris = rgb(self.colors.get("Iris", "#3B7BE8"))
        out = color.copy()
        keys = np.array(list(self.eyes_info))
        spots = np.array([info[0] for info in self.eyes_info.values()], np.float32)
        nearest = keys[np.argmin(((p[:, None] - spots[None]) ** 2).sum(2), axis=1)]
        for s, (at, look, rx, ry) in self.eyes_info.items():
            look = np.array(look, np.float32)
            mine = eyes & (nearest == s)
            if not mine.any():
                continue
            q = p[mine] - np.array(at, np.float32)
            right = np.cross(np.array((0, 0, 1), np.float32), look)
            right /= np.linalg.norm(right)
            up = np.cross(look, right)
            u, v = q @ right / rx, q @ up / ry
            r = np.hypot(u, v * 1.05)
            angle = np.arctan2(v, u)
            c = np.tile(rgb("#141A30"), (mine.sum(), 1))
            ring = step(0.42, 0.5, r) * step(0.9, 0.82, r)
            spokes = 0.75 + 0.25 * np.cos(angle * 18)
            lower = step(0.3, -0.7, v)
            iris_col = mix(np.tile(iris * 0.55, (mine.sum(), 1)), iris * 1.15, lower)
            c = mix(c, iris_col * spokes[:, None], ring)
            c = mix(c, rgb("#0B0F1E"), step(0.86, 0.95, r))
            out[mine] = c
            rough[mine] = 0.06
            height[mine] = 0
        return out

    # --- Сборка, экспорт, рендеры -----------------------------------------------------
    def finish(self, bones, weights, paint, body):
        """bones: {кость: (родитель, начало, конец)}; weights(co) -> {кость: вес} для тела."""
        scene = self.scene
        for v in body.data.vertices:
            for bone, w in weights(v.co).items():
                if w > 0.01:
                    (body.vertex_groups.get(bone) or body.vertex_groups.new(name=bone)).add([v.index], w, "REPLACE")
        for o, bone in self.extra_parts:
            group = o.vertex_groups.new(name=bone)
            group.add([v.index for v in o.data.vertices], 1.0, "REPLACE")
        parts = [o for o in scene.objects if o.type == "MESH"]
        rig = bpy.data.objects.new(self.title + "Rig", bpy.data.armatures.new(self.title + "Rig"))
        scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (parent, start, end) in bones.items():
            b = rig.data.edit_bones.new(name)
            b.head, b.tail = start, end
            if parent:
                b.parent = rig.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        for o in parts:
            assert all(v.groups for v in o.data.vertices), f"вершины без костей: {o.name}"
            o.parent = rig
            o.modifiers.new("Armature", "ARMATURE").object = rig

        part_names = sorted(o.name for o in parts)
        copies = []
        for source in parts:
            o = source.copy()
            o.data = source.data.copy()
            scene.collection.objects.link(o)
            ids = o.data.attributes.new("part", "INT", "FACE").data
            ids.foreach_set("value", [part_names.index(source.name)] * len(o.data.polygons))
            face = o.data.attributes.new("face", "INT", "FACE").data
            face.foreach_set("value", [int(source.name in ("EyeBalls", "EyeShine"))] * len(o.data.polygons))
            copies.append(o)
        fish = self.join(copies, self.title)
        total = sum(len(p.vertices) - 2 for p in fish.data.polygons)
        print("TOTAL TRIS", total)
        assert total <= self.budget, f"больше бюджета: {total} > {self.budget}"
        kit = self

        def painter(names, part, p, n, dark, edge, info, colors):
            which = {name: part == i for i, name in enumerate(names)}
            color, height, rough = paint(which, p, n, colors)
            # Ошибка в формуле (корень из минуса) даёт чёрные пятна: лучше остановить сборку.
            assert np.isfinite(color).all() and np.isfinite(height).all(), "в раскраске есть не-числа"
            color = kit.paint_eyes(which, p, n, color, rough, height)
            depth = step(0.02, 0.6, dark)[:, None]
            color = color * (1 - depth * np.array([0.3, 0.26, 0.18], np.float32))
            return np.clip(color, 0, 1), height, np.clip(rough, 0.05, 1)

        info = {"eyes": {}, "flat": lambda name: {"EyeShine": "Shine", "Mouth": "Mouth"}.get(name, name)}
        fabric.dress(fish, part_names, bpy.data.meshes.new("_none"), info, self.colors, painter=painter, title=self.title)
        for o in parts:
            bpy.data.objects.remove(o)
        # Глаза — отдельная сетка с той же текстурой: мутация красит тело, а взгляд остаётся живым.
        eyes = self.split(fish, self.title + "Eyes")
        bpy.ops.object.select_all(action="DESELECT")
        for o in (fish, eyes, rig):
            o.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(self.out, self.id + ".glb"), use_selection=True, export_animations=False,
            export_image_format="JPEG", export_image_quality=92,
        )
        self.fish, self.eyes_mesh, self.rig = fish, eyes, rig
        eyes.data.materials[0] = eyes.data.materials[0].copy()  # мутации витрины глаз не касаются
        if os.environ.get("SKIP_RENDER"):
            print("BUILD OK (без рендеров)")
            return
        self.render_views()
        if os.environ.get("SHOWCASE"):
            self.render_showcase()
        print("BUILD OK")

    def stage(self, background=(0.86, 0.95, 1)):
        scene = self.scene
        if scene.world is None:
            world = bpy.data.worlds.new("World")
            world.use_nodes = True
            scene.world = world
            for rot, energy in (((0.75, 0.1, -0.5), 2.2), ((0.9, 0, 2.6), 1.2)):
                light = bpy.data.lights.new("Sun", "SUN")
                light.energy = energy
                light.angle = 0.6
                lamp = bpy.data.objects.new("Sun", light)
                lamp.rotation_euler = rot
                scene.collection.objects.link(lamp)
            cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
            cam.data.lens = 70
            scene.collection.objects.link(cam)
            scene.camera = cam
            scene.render.engine = "CYCLES"
            scene.cycles.samples = int(os.environ.get("SAMPLES", 40))
            scene.cycles.use_denoising = True
            scene.render.resolution_x = scene.render.resolution_y = 720
            scene.view_settings.view_transform = "Standard"
        bg = scene.world.node_tree.nodes.get("Background") or scene.world.node_tree.nodes.new("ShaderNodeBackground")
        bg.inputs["Color"].default_value = (*background, 1)
        bg.inputs["Strength"].default_value = 0.8

    def bounds(self):
        pts = [self.fish.matrix_world @ v.co for v in self.fish.data.vertices]
        lo = Vector([min(p[i] for p in pts) for i in range(3)])
        hi = Vector([max(p[i] for p in pts) for i in range(3)])
        return (lo + hi) / 2, (hi - lo).length

    def aim(self, yaw, pitch, scale=1.0):
        center, size = self.bounds()
        cam = self.scene.camera
        yv, pv = math.radians(yaw), math.radians(pitch)
        d = Vector((math.sin(yv) * math.cos(pv), -math.cos(yv) * math.cos(pv), math.sin(pv)))
        cam.location = center + d * size * 2.1 * scale
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()

    def bend(self, bone, deg, axis="Z"):
        for pb in self.rig.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)
        if bone:
            pb = self.rig.pose.bones[bone]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = [math.radians(deg) if a == axis else 0 for a in "XYZ"]
        bpy.context.view_layer.update()

    def render_views(self, views=None):
        views = views or {"three_quarter": (40, 14), "side": (90, 6), "front": (0, 6), "top": (70, 55)}
        wanted = os.environ.get("VIEWS")
        os.makedirs(os.path.join(self.out, "renders"), exist_ok=True)
        self.stage()
        for view, (yaw, pitch) in views.items():
            if wanted and view not in wanted.split(","):
                continue
            self.aim(yaw, pitch)
            self.bend(None, 0)
            self.scene.render.filepath = os.path.join(self.out, "renders", view + ".png")
            bpy.ops.render.render(write_still=True)

    # --- Витрина: редкости и мутации ---------------------------------------------------
    def emission_material(self, name, color, strength, fresnel=True, alpha=1.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (*color, 1)
        emit.inputs["Strength"].default_value = strength
        if fresnel:  # ореол: светятся только края, середина прозрачная
            mixer = nt.nodes.new("ShaderNodeMixShader")
            clear = nt.nodes.new("ShaderNodeBsdfTransparent")
            fr = nt.nodes.new("ShaderNodeLayerWeight")
            fr.inputs["Blend"].default_value = 0.35
            ramp = nt.nodes.new("ShaderNodeMath")
            ramp.operation = "POWER"
            ramp.inputs[1].default_value = 1.6
            nt.links.new(fr.outputs["Facing"], ramp.inputs[0])
            nt.links.new(ramp.outputs[0], mixer.inputs["Fac"])
            nt.links.new(clear.outputs[0], mixer.inputs[1])
            nt.links.new(emit.outputs[0], mixer.inputs[2])
            nt.links.new(mixer.outputs[0], out.inputs["Surface"])
        else:
            nt.links.new(emit.outputs[0], out.inputs["Surface"])
        return m

    def camera_axes(self):
        m = self.scene.camera.matrix_world.to_3x3()
        return m @ Vector((1, 0, 0)), m @ Vector((0, 1, 0)), m @ Vector((0, 0, -1))

    def fade_material(self, name, color, strength):
        """Свечение, которое гаснет к краю: атрибут fade 1 → 0 на вершинах."""
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (*color, 1)
        emit.inputs["Strength"].default_value = strength
        clear = nt.nodes.new("ShaderNodeBsdfTransparent")
        attr = nt.nodes.new("ShaderNodeAttribute")
        attr.attribute_name = "fade"
        mixer = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(attr.outputs["Fac"], mixer.inputs["Fac"])
        nt.links.new(clear.outputs[0], mixer.inputs[1])
        nt.links.new(emit.outputs[0], mixer.inputs[2])
        nt.links.new(mixer.outputs[0], out.inputs["Surface"])
        return m

    def flat(self, name, verts, faces, fade, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        attr = me.attributes.new("fade", "FLOAT", "POINT")
        attr.data.foreach_set("value", fade)
        me.materials.append(mat)
        o = bpy.data.objects.new(name, me)
        self.scene.collection.objects.link(o)
        return o

    def aura(self, color, width, strength=1.0):
        """Контур-свечение вокруг силуэта, как Highlight в Roblox. Рисуется поверх готового кадра
        по маске рыбы (render_frame): так оно не засвечивает саму рыбу. width — доля кадра."""
        self.glows.append((color, width, strength))
        return []

    def render_frame(self, path):
        """Кадр витрины: рендер, затем свечения из self.glows — от широкого к узкому."""
        scene = self.scene
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        glows, self.glows = self.glows, []
        if not glows:
            return
        hidden = [o for o in scene.objects if o.type == "MESH" and o not in (self.fish, self.eyes_mesh) and not o.hide_render]
        samples, scene.cycles.samples = scene.cycles.samples, 8
        scene.render.film_transparent = True
        for o in hidden:
            o.hide_render = True
        scene.render.filepath = path[:-4] + "_mask.png"
        bpy.ops.render.render(write_still=True)
        for o in hidden:
            o.hide_render = False
        scene.render.film_transparent = False
        scene.cycles.samples = samples
        mask, _ = read_png(scene.render.filepath)
        os.remove(scene.render.filepath)
        frame, image = read_png(path)
        fish = mask[..., 3]
        for color, width, strength in sorted(glows, key=lambda g: -g[1]):
            px = max(2, int(width * fish.shape[0]))
            soft = np.clip(blur(fish, px) * 2.2, 0, 1) ** 1.4 * 0.75 * strength
            rim = np.clip(blur(fish, max(1, px // 4)) * 4, 0, 1)
            glow = np.clip(np.maximum(soft, rim), 0, 1) * (1 - fish)
            tint = np.array([c ** (1 / 2.2) for c in color], np.float32)
            frame[..., :3] += (tint - frame[..., :3]) * glow[..., None]
        image.pixels.foreach_set(frame.ravel())
        image.filepath_raw = path
        image.file_format = "PNG"
        image.save()

    def sparkles(self, color, count, radius, size, seed=1):
        """Четырёхлучевые звёздочки лицом к камере, вразброс вокруг рыбы."""
        center, _ = self.bounds()
        right, up, _ = self.camera_axes()
        mat = self.fade_material("Spark", color, 12)
        rnd = np.random.default_rng(seed)
        verts, faces, fade = [], [], []
        for _ in range(count):
            d = Vector(rnd.normal(size=3)).normalized()
            at = center + Vector((d.x * radius * 0.6, d.y * radius, d.z * radius * 0.6))
            r = size * (0.5 + rnd.random() * 1.1)
            base = len(verts)
            verts.append(at)
            fade.append(1.0)
            for k in range(8):
                a = k * math.pi / 4 + 0.3
                rr = r if k % 2 == 0 else r * 0.22
                verts.append(at + (right * math.cos(a) + up * math.sin(a)) * rr)
                fade.append(0.0 if k % 2 == 0 else 0.7)
            for k in range(8):
                faces.append((base, base + 1 + k, base + 1 + (k + 1) % 8))
        return [self.flat("Sparkles", verts, faces, fade, mat)]

    def rays(self, color, count, length, strength):
        """Солнечные лучи за рыбой: веер клиньев в плоскости кадра, гаснут к концам."""
        center, size = self.bounds()
        right, up, forward = self.camera_axes()
        mat = self.fade_material("Ray", color, strength)
        origin = center + forward * size * 0.4
        verts, faces, fade = [], [], []
        for k in range(count):
            a = k / count * 2 * math.pi + 0.2
            long_ray = k % 2 == 0
            L = length * (1.0 if long_ray else 0.62)
            w = 0.16 if long_ray else 0.11
            base = len(verts)
            verts += [origin, origin + (right * math.cos(a - w) + up * math.sin(a - w)) * L,
                      origin + (right * math.cos(a + w) + up * math.sin(a + w)) * L]
            fade += [0.85, 0.0, 0.0]
            faces.append((base, base + 1, base + 2))
        return [self.flat("Rays", verts, faces, fade, mat)]

    def tier_effects(self, tier):
        """Чем реже, тем заметнее: контур → звёздочки → толще контур → лучи → двойной контур."""
        name, c255 = RARITIES[tier]
        color = lin3(c255) if name != "Secret" else (0.92, 0.92, 1.0)
        _, size = self.bounds()
        made = []
        if tier >= 1:
            made += self.aura(color, 0.008 + 0.0035 * tier)
        if tier >= 2:
            made += self.sparkles(color, 4 + tier * 3, size * 0.5, size * 0.03, tier)
        if tier >= 4:
            made += self.rays(color, 8 + (tier - 4) * 4, size * (0.42 + 0.05 * (tier - 4)), 1.5 + 0.5 * (tier - 4))
        if tier == 6:  # Secret: серебро и вторая, тёмно-фиолетовая кайма
            made += self.aura((0.35, 0.08, 0.75), 0.06)
        if tier == 7:  # Monster: огненная вторая кайма и угольки
            made += self.aura((1.0, 0.3, 0.03), 0.07)
            made += self.sparkles((1.0, 0.55, 0.15), 22, size * 0.6, size * 0.022, 77)
        return made

    def set_mutation(self, mutation):
        """Мутация — материал поверх ткани (в игре так же: цвет/материал MeshPart и частицы)."""
        mat = self.fish.data.materials[0]
        nt = mat.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        base = next(node for node in nt.nodes if node.type == "TEX_IMAGE" and "Color" in node.image.name)
        for link in list(bsdf.inputs["Base Color"].links):
            nt.links.remove(link)
        for node in [n for n in nt.nodes if n.label == "mutation"]:
            nt.nodes.remove(node)
        # Металличность и шероховатость ткани идут из текстуры; мутация ставит свои числа.
        split = next(node for node in nt.nodes if node.type == "SEPARATE_COLOR")
        for socket in ("Roughness", "Metallic"):
            for link in list(bsdf.inputs[socket].links):
                nt.links.remove(link)
        bsdf.inputs["Metallic"].default_value = 0
        bsdf.inputs["Emission Strength"].default_value = 0
        bsdf.inputs["Coat Weight"].default_value = 0
        bsdf.inputs["Roughness"].default_value = 0.4
        if mutation == "Normal":
            nt.links.new(base.outputs["Color"], bsdf.inputs["Base Color"])
            nt.links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
            nt.links.new(split.outputs["Blue"], bsdf.inputs["Metallic"])
            return []
        gray = nt.nodes.new("ShaderNodeRGBToBW")
        gray.label = "mutation"
        nt.links.new(base.outputs["Color"], gray.inputs[0])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.label = "mutation"
        nt.links.new(gray.outputs[0], ramp.inputs["Fac"])
        stops = ramp.color_ramp.elements
        made = []
        _, size = self.bounds()
        if mutation == "Gold":
            stops[0].color, stops[1].color = (0.55, 0.3, 0.03, 1), (1.0, 0.86, 0.42, 1)
            bsdf.inputs["Metallic"].default_value = 1.0
            bsdf.inputs["Roughness"].default_value = 0.22
            made += self.sparkles((1, 0.85, 0.4), 10, size * 0.5, size * 0.03, 5)
        elif mutation == "Diamond":
            stops[0].color, stops[1].color = (0.45, 0.75, 1.0, 1), (0.95, 1.0, 1.0, 1)
            bsdf.inputs["Metallic"].default_value = 0.35
            bsdf.inputs["Roughness"].default_value = 0.05
            bsdf.inputs["Coat Weight"].default_value = 1.0
            made += self.sparkles((0.75, 0.92, 1), 16, size * 0.5, size * 0.035, 9)
        elif mutation == "Rainbow":
            stops[0].color, stops[1].color = (0.45, 0.45, 0.45, 1), (1, 1, 1, 1)
            coord = nt.nodes.new("ShaderNodeTexCoord")
            coord.label = "mutation"
            sep = nt.nodes.new("ShaderNodeSeparateXYZ")
            sep.label = "mutation"
            hue = nt.nodes.new("ShaderNodeValToRGB")
            hue.label = "mutation"
            ramp_h = hue.color_ramp
            ramp_h.elements[0].color = (1, 0.15, 0.2, 1)
            ramp_h.elements[1].color = (0.6, 0.2, 1, 1)
            for t, col in ((0.25, (1, 0.8, 0.1, 1)), (0.5, (0.2, 1, 0.4, 1)), (0.75, (0.15, 0.6, 1, 1))):
                e = ramp_h.elements.new(t)
                e.color = col
            scale = nt.nodes.new("ShaderNodeMath")
            scale.label = "mutation"
            scale.operation = "MULTIPLY_ADD"
            scale.inputs[1].default_value = 0.45
            scale.inputs[2].default_value = 0.5
            nt.links.new(coord.outputs["Object"], sep.inputs[0])
            nt.links.new(sep.outputs["Y"], scale.inputs[0])
            nt.links.new(scale.outputs[0], hue.inputs["Fac"])
            multiply = nt.nodes.new("ShaderNodeMix")
            multiply.label = "mutation"
            multiply.data_type = "RGBA"
            multiply.blend_type = "MULTIPLY"
            multiply.inputs[0].default_value = 0.85  # Factor
            # У Mix одноимённые входы A/B для чисел, векторов и цветов: цветовые — 6 и 7, выход — 2.
            nt.links.new(ramp.outputs["Color"], multiply.inputs[6])
            nt.links.new(hue.outputs["Color"], multiply.inputs[7])
            nt.links.new(multiply.outputs[2], bsdf.inputs["Base Color"])
            made += self.sparkles((1, 1, 1), 10, size * 0.5, size * 0.03, 11)
            return made
        elif mutation == "Abyssal":
            stops[0].color, stops[1].color = (0.0, 0.01, 0.04, 1), (0.05, 0.2, 0.45, 1)
            bsdf.inputs["Emission Color"].default_value = (0.1, 0.9, 1.0, 1)
            bsdf.inputs["Emission Strength"].default_value = 0.0
            made += self.aura((0.1, 0.9, 1.0), 0.025)
            made += self.sparkles((0.3, 1, 1), 12, size * 0.5, size * 0.03, 13)
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
        return made

    def render_showcase(self):
        """Листы для утверждения: 8 редкостей (тёмный фон — эффекты видны) и 5 мутаций."""
        folder = os.path.join(self.out, "renders")
        self.bend(None, 0)
        self.stage((0.05, 0.07, 0.12))
        for tier, (name, _) in enumerate(RARITIES):
            self.aim(40, 14, 1.05)
            made = self.tier_effects(tier)
            self.render_frame(os.path.join(folder, "rarity_%d_%s.png" % (tier, name.lower())))
            for o in made:
                bpy.data.objects.remove(o)
        for mutation in MUTATIONS:
            self.aim(40, 14, 0.95)
            made = self.set_mutation(mutation)
            self.render_frame(os.path.join(folder, "mutation_%s.png" % mutation.lower()))
            for o in made:
                bpy.data.objects.remove(o)
        self.set_mutation("Normal")
