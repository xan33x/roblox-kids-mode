"""Рыбы из мелких кубиков («живые кубики», решение владельца от 29.12.2026).

Берёт готовую гладкую рыбу art/fish/<вид>/<вид>.glb и пересобирает её из кубиков: форма и цвета
от неё же, свет и тень ступенями, хвост рассыпается, часть кубиков светится. Скелет остаётся
прежним, поэтому игра двигает рыбу как раньше.

Детали модели:
  <Имя>      — тело, цвет каждого кубика лежит в вершинах;
  <Имя>Glow  — светящиеся кубики (в Studio им ставят Neon);
  <Имя>Eyes  — глаза, мутация их не красит;
  <Имя>Clay  — всё тело в серых тонах: у мутанта оно встаёт вместо первых двух и красится целиком.
Рисунок граней один на всех рыб — tile.png, 8 × 8 кубиков, он повторяется.
"""
import math
import numpy as np
import bpy
from mathutils import kdtree

TILE = 8  # кубиков на картинке грани по стороне


def hsv(c):
    mx, mn = c.max(-1), c.min(-1)
    d = mx - mn + 1e-9
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    return h, d / (mx + 1e-9), mx


def base_image(mat):
    """Картинка цвета и сплошной цвет материала."""
    shader = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.use_nodes else None
    if not shader:
        return None, (1, 1, 1)
    seen, stack = set(), [link.from_node for link in shader.inputs["Base Color"].links]
    while stack:
        node = stack.pop()
        if node in seen:
            continue
        seen.add(node)
        if node.type == "TEX_IMAGE" and node.image:
            return node.image, (1, 1, 1)
        for socket in node.inputs:
            stack += [link.from_node for link in socket.links]
    return None, shader.inputs["Base Color"].default_value[:3]


class Source:
    """Гладкая рыба: треугольники с цветом и веса костей."""

    def __init__(self, path):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=path)
        self.rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
        self.meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
        self.name = next(o.name for o in self.meshes if not o.name.endswith("Eyes"))
        self.parts, points, weights = [], [], []
        for o in self.meshes:
            me, m = o.data, np.array(o.matrix_world)
            me.calc_loop_triangles()
            v = np.empty(len(me.vertices) * 3)
            me.vertices.foreach_get("co", v)
            v = v.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
            tri = np.array([t.vertices[:] for t in me.loop_triangles])
            loops = np.array([t.loops[:] for t in me.loop_triangles])
            mats = np.array([t.material_index for t in me.loop_triangles])
            uv = np.empty(len(me.loops) * 2)
            me.uv_layers[0].data.foreach_get("uv", uv)
            names = [g.name for g in o.vertex_groups]
            for vert in me.vertices:
                points.append(v[vert.index])
                weights.append({names[g.group]: g.weight for g in vert.groups if g.weight > 0.01})
            self.parts.append((o, v[tri], uv.reshape(-1, 2)[loops], mats))
        self.lo = np.min([p[1].reshape(-1, 3).min(0) for p in self.parts], 0)
        self.hi = np.max([p[1].reshape(-1, 3).max(0) for p in self.parts], 0)
        self.weights = weights
        self.tree = kdtree.KDTree(len(points))
        for i, p in enumerate(points):
            self.tree.insert(p, i)
        self.tree.balance()

    def grid(self, n):
        """Сетка цветов: NaN — пусто. n кубиков на самую длинную сторону."""
        cube = (self.hi - self.lo).max() / n
        dim = np.ceil((self.hi - self.lo) / cube).astype(int) + 1
        total, count, eyes = np.zeros((*dim, 3)), np.zeros(dim), np.zeros(dim)
        rng = np.random.default_rng(1)
        for o, tri, uv, mats in self.parts:
            area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
            idx = np.repeat(np.arange(len(tri)), np.maximum(2, np.ceil(area / cube**2 * 14)).astype(int))
            r, s = np.sqrt(rng.random(len(idx))), rng.random(len(idx))
            w = np.stack([1 - r, r * (1 - s), r * s], 1)
            at = (tri[idx] * w[:, :, None]).sum(1)
            col = np.ones((len(idx), 3))
            for j, mat in enumerate(o.data.materials):
                sel = mats[idx] == j
                image, flat = base_image(mat)
                if image is None:
                    col[sel] = np.array(flat) ** (1 / 2.2)
                    continue
                wide, high = image.size
                px = np.empty(wide * high * 4, np.float32)
                image.pixels.foreach_get(px)
                px = px.reshape(high, wide, 4)
                q = (uv[idx[sel]] * w[sel][:, :, None]).sum(1) % 1
                col[sel] = px[(q[:, 1] * (high - 1)).astype(int), (q[:, 0] * (wide - 1)).astype(int), :3]
            cell = tuple(((at - self.lo) / cube).astype(int).T)
            np.add.at(total, cell, col)
            np.add.at(count, cell, 1)
            if o.name.endswith("Eyes"):
                np.add.at(eyes, cell, 1)
        grid = np.full((*dim, 3), np.nan)
        full = count > 0
        grid[full] = total[full] / count[full][:, None]
        return grid, (eyes > 0) & full, cube


def filled(grid):
    return ~np.isnan(grid[..., 0])


def outside(full):
    """Пустота, куда доходит воздух снаружи: внутренние грани не строим."""
    p = np.pad(full, 1)
    air = np.zeros_like(p)
    air[0] = True
    while True:
        grown = air.copy()
        for a in range(3):
            grown |= np.roll(air, 1, a) | np.roll(air, -1, a)
        grown &= ~p
        if (grown == air).all():
            return air[1:-1, 1:-1, 1:-1]
        air = grown


def grow(a, times, free=True):
    """Расширить область на times кубиков; free — где ей можно быть."""
    for _ in range(times):
        b = a.copy()
        for x in range(3):
            for s in (1, -1):
                r = np.roll(a, s, x)
                edge = [slice(None)] * 3
                edge[x] = 0 if s == 1 else -1
                r[tuple(edge)] = False
                b |= r
        a = b & free
    return a


def seen(full, hole=1, deep=3):
    """Воздух, который видно снаружи. Рыба внутри пустая, и через дыры рассыпанного хвоста outside
    доходит до внутренних стенок: их не видно, а треугольников от них до 45 %. Здесь щели до
    2 * hole кубиков внутрь не пускают, стенки строятся только на deep кубиков вглубь дыры."""
    pad = hole + 1
    p = np.pad(full, pad)
    near = grow(outside(grow(p, hole)), hole + deep, ~p)
    return near[pad:-pad, pad:-pad, pad:-pad]


def blur(a, times):
    a = a.astype(float)
    for _ in range(times):
        for x in range(3):
            a = (np.roll(a, 1, x) + a + np.roll(a, -1, x)) / 3
    return a


def vivid(grid, sat, contrast):
    full = filled(grid)
    c = grid[full]
    mid = c.mean(1, keepdims=True)
    out = grid.copy()
    out[full] = np.clip((mid + (c - mid) * sat - 0.5) * contrast + 0.5, 0.02, 1)
    return out


def quantize(grid, count):
    """Немного чистых цветов вместо размытой текстуры."""
    full = filled(grid)
    c = grid[full]
    rng = np.random.default_rng(0)
    centers = [c[rng.integers(len(c))]]
    for _ in range(count - 1):
        d = np.min([((c - q) ** 2).sum(1) for q in centers], 0)
        centers.append(c[rng.choice(len(c), p=d / d.sum())])
    centers = np.array(centers)
    for _ in range(14):
        near = ((c[:, None] - centers[None]) ** 2).sum(2).argmin(1)
        for j in range(count):
            if (near == j).any():
                centers[j] = np.median(c[near == j], 0)
    out = grid.copy()
    out[full] = centers[((c[:, None] - centers[None]) ** 2).sum(2).argmin(1)]
    return out


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47


def shade(grid, eyes, colors=11, dither=0.3):
    """Свет и тень ступенями с пиксельным переходом: тень уходит в синий, свет — в жёлтый."""
    flat = quantize(vivid(grid, 1.5, 1.15), colors)
    full = filled(grid)
    body = np.pad(~outside(full), 4)
    normal = np.stack(np.gradient(-blur(body, 3)), -1)[4:-4, 4:-4, 4:-4]
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True) + 1e-9
    x, y, z = np.indices(full.shape)
    lit = normal @ np.array([0, -0.2, 0.98]) + BAYER[(x + y) % 4, (z + y) % 4] * dither
    step = np.digitize(lit, [-0.6, -0.12, 0.6])
    power = np.array([0.7, 0.86, 1, 1.12])[step]
    tint = np.array([[0.88, 0.87, 1.18], [0.95, 0.95, 1.07], [1, 1, 1], [1.05, 1.03, 0.93]])[step]
    out = flat * power[..., None] * tint
    look = vivid(grid, 1.4, 1.4)
    out[eyes] = np.round(look[eyes] * 12) / 12
    return np.where(full[..., None], np.clip(out, 0.02, 1), np.nan)


def hues(grid, eyes, ranges, low_sat=0.5, low_value=0.72, share=0.33):
    h, s, v = hsv(np.nan_to_num(grid))
    mask = np.zeros(h.shape, bool)
    for a, b in ranges:
        mask |= (h >= a) & (h <= b) & (s > low_sat) & (v > low_value)
    mask &= filled(grid) & ~eyes
    # Светящийся кубик не держит тени: больше трети рыбы — и она превращается в плоское пятно.
    most = int(share * (filled(grid) & ~eyes).sum())
    if mask.sum() > most:
        # Красок у рыбы десяток, и самая яркая часто занимает больше трети. Среди равных
        # светятся хвост и спина: рыба горит с дальнего конца.
        _, y, z = np.indices(mask.shape)
        rank = np.round(v + 0.3 * s, 2) * 100 + y / mask.shape[1] + 0.8 * z / mask.shape[2]
        rank = np.where(mask, rank, -1)
        mask &= rank > np.sort(rank[mask])[-most - 1]
    return mask


def scatter(grid, eyes, share, seed=1):
    """Хвост (дальний конец по +y) рассыпается. Возвращает сетку и улетевшие кубики: место, цвет, размер."""
    if share <= 0:
        return grid, []
    rng = np.random.default_rng(seed)
    cells = np.argwhere(filled(grid) & ~eyes)
    y = cells[:, 1]
    edge = np.percentile(y, 99.5)
    t = np.clip((y - edge * (1 - share)) / (edge * share), 0, 1)
    gone = rng.random(len(cells)) < t**1.8 * 0.72
    out = grid.copy()
    out[tuple(cells[gone].T)] = np.nan
    flying, tt = cells[gone], t[gone]
    keep = rng.random(len(flying)) < min(1, 70 / max(1, len(flying)))
    flying, tt = flying[keep], tt[keep]
    shift = rng.normal(0, 1, (len(flying), 3)) * (1 + 2.6 * tt[:, None])
    shift[:, 1] += rng.uniform(0.5, 9, len(flying)) * tt
    return out, [
        (cell + 0.5 + move, grid[tuple(cell)], rng.uniform(0.5, 1.05)) for cell, move in zip(flying, shift)
    ]


CORNERS = {  # ось, сторона -> обход прямоугольника (u, v) против часовой, если смотреть снаружи
    (0, 1): ((0, 0), (1, 0), (1, 1), (0, 1)),
    (0, -1): ((0, 0), (0, 1), (1, 1), (1, 0)),
    (1, 1): ((0, 0), (0, 1), (1, 1), (1, 0)),
    (1, -1): ((0, 0), (1, 0), (1, 1), (0, 1)),
    (2, 1): ((0, 0), (1, 0), (1, 1), (0, 1)),
    (2, -1): ((0, 0), (0, 1), (1, 1), (1, 0)),
}


def quads(grid, own, solid_air, run=8):
    """Грани с одинаковым цветом склеены в прямоугольники не длиннее run: рыба гнётся, и длинные
    прямоугольники разошлись бы щелями. own — какие кубики строим."""
    full = own & filled(grid)
    key = np.where(full, (np.nan_to_num(grid) * 255).round() @ np.array([1, 256, 65536]) + 1, 0).astype(np.int64)
    air = np.pad(solid_air, 1, constant_values=True)
    found = []
    for axis in range(3):
        a, b = [i for i in range(3) if i != axis]
        for side in (-1, 1):
            cut = [slice(1, -1)] * 3
            cut[axis] = slice(1 + side, air.shape[axis] - 1 + side)
            face = np.moveaxis(np.where(air[tuple(cut)] & full, key, 0), axis, 0)
            for depth, layer in enumerate(face):
                if not layer.any():
                    continue
                layer = layer.copy()
                high, wide = layer.shape
                for i, j in np.argwhere(layer):
                    color = layer[i, j]
                    if not color:
                        continue
                    q = j + 1
                    while q < wide and q % run and layer[i, q] == color:
                        q += 1
                    p = i + 1
                    while p < high and p % run and (layer[p, j:q] == color).all():
                        p += 1
                    layer[i:p, j:q] = 0
                    cell = [0, 0, 0]
                    cell[axis], cell[a], cell[b] = depth, i, j
                    corners, uvs = [], []
                    for u, v in CORNERS[axis, side]:
                        at = [0, 0, 0]
                        at[axis] = depth + (side > 0)
                        at[a], at[b] = (p if u else i), (q if v else j)
                        corners.append(at)
                        uvs.append((at[a] / TILE, at[b] / TILE))
                    found.append((corners, uvs, grid[tuple(cell)]))
    return found


def seam(source, faces, cube):
    """Там, где тело гнётся, длинная грань рядом с короткими разошлась бы щелью. Ставим на её край
    вершины соседей, если кости тянут их не так, как концы края."""
    used = {tuple(c) for corners, _, _ in faces for c in corners}
    memory = {}

    def pull(c):
        if c not in memory:
            _, near, _ = source.tree.find(source.lo + np.array(c) * cube)
            memory[c] = source.weights[near]
        return memory[c]

    out = []
    for corners, uvs, color in faces:
        ring, ring_uv = [], []
        for k in range(4):
            a, b = tuple(corners[k]), tuple(corners[(k + 1) % 4])
            ua, ub = uvs[k], uvs[(k + 1) % 4]
            ring.append(a)
            ring_uv.append(ua)
            steps = int(max(abs(b[i] - a[i]) for i in range(3)))
            wa, wb = pull(a), pull(b)
            for s in range(1, steps):
                t = s / steps
                p = tuple(a[i] + (b[i] - a[i]) * s // steps for i in range(3))
                if p not in used:
                    continue
                w = pull(p)
                bones = set(w) | set(wa) | set(wb)
                if max(abs(w.get(n, 0) - wa.get(n, 0) * (1 - t) - wb.get(n, 0) * t) for n in bones) > 0.004:
                    ring.append(p)
                    ring_uv.append((ua[0] + (ub[0] - ua[0]) * t, ua[1] + (ub[1] - ua[1]) * t))
        out.append((ring, ring_uv, color))
    return out


def loose(cubes):
    """Отдельно летящие кубики."""
    found = []
    for at, color, size in cubes:
        for (axis, side), ring in CORNERS.items():
            a, b = [i for i in range(3) if i != axis]
            corners, uvs = [], []
            for u, v in ring:
                p = np.array(at, float)
                p[axis] += side * size / 2
                p[a] += (u - 0.5) * size
                p[b] += (v - 0.5) * size
                corners.append(p.tolist())
                uvs.append((u / TILE, v / TILE))
            found.append((corners, uvs, color))
    return found


def build(source, name, faces, cube, neon=False):
    """Меш с цветом в вершинах и весами костей от ближайшей точки гладкой рыбы.

    Roblox берёт цвет вершины как есть, без перевода из линейного: пишем сразу обычный цвет.
    Neon ярче и выбелил бы его, поэтому светящиеся кубики пишем темнее и сочнее."""
    if not faces:
        return None
    points, index, polys = [], {}, []
    for corners, _, _ in faces:
        ring = []
        for c in corners:
            k = tuple(np.round(c, 4))
            if k not in index:
                index[k] = len(points)
                points.append(source.lo + np.array(c) * cube)
            ring.append(index[k])
        polys.append(ring)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in points], [], polys)
    colors = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    sides = np.array([len(f[0]) for f in faces])
    c = np.ones((sides.sum(), 4))
    paint = np.array([f[2] for f in faces])
    c[:, :3] = np.repeat(paint**1.7 if neon else paint, sides, 0)
    colors.data.foreach_set("color", c.ravel())
    me.color_attributes.render_color_index = 0
    uv = me.uv_layers.new(name="UV")
    uv.data.foreach_set("uv", np.array([p for f in faces for p in f[1]], float).ravel())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    groups = {}
    for i, p in enumerate(points):
        _, near, _ = source.tree.find(p)
        for bone, w in source.weights[near].items():
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([i], w, "REPLACE")
    ob.parent = source.rig
    ob.matrix_parent_inverse = source.rig.matrix_world.inverted()
    ob.modifiers.new("Rig", "ARMATURE").object = source.rig
    return ob


def tile_image(path, side=256):
    """Общая картинка грани: у каждого кубика светлая фаска, тёмный шов и свой чуть другой тон."""
    n = side // TILE
    rng = np.random.default_rng(5)
    y, x = np.mgrid[0:side, 0:side]
    tone = (1 + rng.uniform(-0.055, 0.045, (TILE, TILE)))[y // n, x // n]
    u, v = (x % n + 0.5) / n, (y % n + 0.5) / n
    edge = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
    k = np.where(edge < 0.055, 0.7, np.where(edge < 0.16, 1.0, 0.9)) * tone
    px = np.ones((side, side, 4), np.float32)
    px[..., :3] = np.clip(k, 0, 1)[..., None]
    im = bpy.data.images.new("tile", side, side)
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw, im.file_format = path, "PNG"
    im.save()
    return im
