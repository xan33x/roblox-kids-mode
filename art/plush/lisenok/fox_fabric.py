"""Раскраска Лисёнка-Леденца для fabric.dress (art/plush/mishka/fabric.py).

Ткань та же, что у мишки: короткий ворс, швы со стежками, подушечки на лапках.
Своё у лисёнка: рыжий мех, кремовые щёчки и подбородок, тёмные кончики ушей и «носочки»
на лапках, кремовый кончик хвоста и нагрудник со строчкой по краю.
"""

import math

import numpy as np
from fabric import mix, noise, rgb, seam, step

SKIN = ("Body", "LidR", "LidL", "Tail")


def paint(names, part, p, n, dark, edge, info, colors):
    count = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    side = np.where(x < 0, -1, 1)
    main, light = rgb(colors["Main"]), rgb(colors["Light"])
    sock = rgb("#8A3B1C")  # тёмные кончики ушей и лапок
    thread_color = rgb("#FFB37A")
    color = np.zeros((count, 3), np.float32)
    height = np.zeros(count, np.float32)
    rough = np.full(count, 0.85, np.float32)

    strands = noise(p * (58, 58, 20), 1) * 0.6 + noise(p * (110, 110, 42), 2) * 0.4
    tufts = noise(p * (13, 13, 8), 3)
    fur = strands * 0.0026 + tufts * 0.0026
    tone = strands * 0.035 + tufts * 0.03 + noise(p * 2.6, 4) * 0.025

    which = {name: part == i for i, name in enumerate(names)}
    skin = np.zeros(count, bool)
    for name in SKIN:
        if name in which:
            skin |= which[name]
    pale = ~skin & ~which["Nose"]
    color[skin], color[pale] = main, light
    height += fur
    height[pale] *= 0.75
    dark = np.where(which["LidR"] | which["LidL"], 0, dark)

    body = which["Body"]
    color = np.where(skin[:, None], mix(color, rgb("#FFB070"), step(0.1, 1, n[:, 2]) * 0.3), color)

    # Кремовые щёчки: «маска» лисички спереди, ниже глаз (мордочка светлая сама).
    front = step(0.05, 0.4, -n[:, 1]) * body
    for s in (-1, 1):
        cx, cz = info["head"]((s * 0.5, 0, 1.92))
        cheek = np.exp(-(((x - cx) / 0.3) ** 2 + ((z - cz) / 0.2) ** 2) ** 1.5)
        color = mix(color, light, cheek * front * 0.95)

    # Тёмные кончики ушей и «носочки» на лапках.
    for tip in info["ear_tips"].values():
        d = np.linalg.norm(p - np.array(tip, np.float32), axis=1)
        color = mix(color, sock, step(0.36, 0.16, d) * body)
    for paws, reach in ((info["feet"], 0.42), (info["hands"], 0.32)):
        for center, _ in paws.values():
            d = np.linalg.norm(p - np.array(center, np.float32), axis=1)
            color = mix(color, mix(main, sock, 0.3), step(reach, reach * 0.6, d) * body)

    # Хвост: светлый кончик с мягкой границей.
    tail = which["Tail"]
    if tail.any():
        path = np.array([at for at, _ in info["tail"]], np.float32)
        lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        nearest = np.argmin(np.linalg.norm(p[:, None, :] - path[None, :, :], axis=2), axis=1)
        along = lengths[nearest] / lengths[-1]
        tip = step(0.66, 0.8, along + noise(p * 9, 7) * 0.05) * tail
        color = mix(color, light, tip)
        color = mix(color, main * 0.9, step(0.3, 0.0, along) * tail * 0.3)

    groove = np.zeros(count, np.float32)
    thread = np.zeros(count, np.float32)

    def sew(d, along, on):
        g, t = seam(d, along, on * body)
        np.maximum(groove, g, out=groove)
        np.maximum(thread, t, out=thread)

    sew(x, z, step(0.82, 0.9, z) * step(2.1, 2.0, z) * step(0.5, 0.6, n[:, 1]))  # спинка
    sew(x, z, step(2.1, 2.2, z) * step(0.1, 0.2, y))  # затылок
    sew(y - 0.02, z, step(0.2, 0.27, z) * step(1.0, 0.92, z) * step(0.35, 0.5, n[:, 0] * side)
        * (np.abs(x) < 0.85))
    for s, label in ((-1, "R"), (1, "L")):
        shoulder, elbow = info["arms"][label]
        along = np.array((elbow - shoulder).normalized(), np.float32)
        out = np.array((s * abs(along[2]), 0, abs(along[0])), np.float32)
        t = (p - np.array(shoulder, np.float32)) @ along
        sew(y - 0.04, t, step(0.04, 0.12, t) * step(0.74, 0.68, t) * step(0.35, 0.5, n @ out)
            * (side == s) * (z < 2.05))

    # Подушечки снизу на ладошках и ступнях, как у мишки.
    for paws, reach, size in ((info["feet"], 0.255, 0.052), (info["hands"], 0.16, 0.04)):
        for center, rot in paws.values():
            q = p - np.array(center, np.float32)
            lx, ly, facing = (q @ np.array(rot.col[0]), q @ np.array(rot.col[1]), n @ np.array(rot.col[2]))
            near = (np.abs(q @ np.array(rot.col[2])) < 0.24) & body
            for angle in (-38, 0, 38):
                a = math.radians(angle)
                bx, by = math.sin(a) * 0.85 * reach, math.cos(a) * reach
                r = np.hypot((lx - bx) / size, (ly - by) / (size * 1.15))
                bean = step(1.05, 0.93, r) * step(0.72, 0.86, facing) * near
                color = mix(color, light, bean)
                height += bean * 0.012 * np.sqrt(np.clip(1 - r * r * 0.8, 0, 1))

    # Личико: румянец, бровки, ямка у глаза, канавка вокруг мордочки.
    ahead = step(0.15, 0.45, -n[:, 1]) * skin * (z > 2.1)
    for s in (-1, 1):
        cx, cz = info["head"]((s * 0.64, 0, 2.03))
        blush = np.exp(-(((x - cx) / 0.15) ** 2 + ((z - cz) / 0.105) ** 2) ** 1.3)
        color = mix(color, rgb("#FF6F7D"), blush * step(0.15, 0.45, -n[:, 1]) * body * 0.55)
        (ex, _, ez), (rx, rz) = info["eyes"][s]
        r = np.hypot((x - ex) / rx, (z - ez) / rz)
        color = mix(color, rgb("#B8501F"), step(1.4, 1.0, r) * ahead * body * 0.22)
        bx, bz = info["head"]((s * 0.415, 0, 2.6))
        t = (x - bx) / 0.085
        brow = np.abs(z - (bz - 0.022 * t * t - 0.016 * t * s)) - 0.017 * np.sqrt(np.clip(1 - t * t * 0.75, 0, 1))
        brow = step(0.005, -0.005, brow) * step(1.06, 0.96, np.abs(t)) * ahead * body
        color = mix(color, rgb("#8A3B1C"), brow)
        height += brow * (0.007 + 0.003 * np.sin((x * s * 0.8 + z) * 420))
    mc, ms = info["muzzle"]
    r = np.sqrt((((p - np.array(mc)) / np.array(ms)) ** 2).sum(1))
    rim = np.exp(-(((r - 1.0) / 0.07) ** 2)) * body
    color = mix(color, main * 0.8, rim * 0.3)

    height = height * (1 - 0.8 * np.maximum(groove, thread)) - groove * 0.016 + thread * 0.011
    color = mix(color, rgb("#C2581F"), groove * 0.45)
    color = mix(color, thread_color, thread * 0.9)

    # Мордочка, внутренность ушек, строчка нагрудника и сердечек.
    muzzle = which["Muzzle"]
    for s in (-1, 1):
        for fx, fz in ((0.2, 1.99), (0.26, 1.93), (0.21, 1.88)):
            cx, cz = info["head"]((s * fx, 0, fz))
            dot = step(0.0125, 0.0085, np.hypot(x - cx, z - cz)) * muzzle * (n[:, 1] < 0)
            color = mix(color, rgb("#D9A07A"), dot)
            height -= dot * 0.005
    for name in names:
        if name.startswith("EarInner"):
            ear = which[name]
            if ear.any():
                middle = p[ear].mean(0)
                r = np.hypot(x - middle[0], z - middle[2]) / 0.2
                color = mix(color, rgb("#FFC4B0"), step(1.1, 0.0, r) * ear * 0.5)
        if "Heart" in name or name == "BellyPatch":  # нашивка: строчка по краю
            on = which[name] & (edge[:, 0] > 0)
            turn = np.arctan2(edge[:, 2], edge[:, 1]) / (2 * math.pi)
            dashes = 34 if name.startswith("Belly") else 20
            beat = np.abs((turn * dashes) % 1 - 0.5)
            width = 0.035 if name.startswith("Belly") else 0.06
            line = np.abs(edge[:, 0] - 0.84)
            dash = step(width, width * 0.6, line) * step(0.36, 0.3, beat) * on
            ditch = np.exp(-((line / (width * 1.8)) ** 2)) * on
            height += dash * 0.008 - ditch * 0.007
            color = mix(color, rgb("#FFD9B8"), ditch * 0.45)
            color = mix(color, rgb("#FF9A55"), dash)

    # Носик: гладкая тёмная ягодка.
    nose = which["Nose"]
    color[nose] = mix(np.tile(rgb("#2E1724"), (nose.sum(), 1)), rgb("#6B4256"), step(-0.3, 0.9, n[nose, 2]))
    height[nose] = 0
    tone[nose] = 0
    rough[nose] = 0.2

    color = color * (1.05 + tone)[:, None]
    depth = step(0.02, 0.62, dark)[:, None]
    color = color * (1 - depth * np.array([0.22, 0.4, 0.44], np.float32))
    rough[skin | pale] += (strands * 0.05)[skin | pale]
    return np.clip(color, 0, 1), height, np.clip(rough, 0.05, 1)
