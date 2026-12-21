"""Sardine — Причал, Common. Сборка модели, экспорт GLB и рендеры.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sardine/build.py
SHOWCASE=1 — ещё листы редкостей и мутаций. Остальное — в art/fish/fishkit.py.

Мультяшная добрая сардинка: большие глаза с радужкой, пухлые губки, щёчки с румянцем,
синяя спинка с пятнышками, перламутровая полоса вдоль бока, белое брюшко, мягкая чешуя,
хвост-«ласточка» с волнистым краем и плавники с лучами. Хвост виляет (кость Tail).
"""

import math
import os
import sys

import numpy as np
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402

COLORS = {
    "Main": "#4F8FE8",  # бок
    "Light": "#F4F8FF",  # брюшко
    "Back": "#2B59B5",  # спинка
    "Fin": "#86C8FF",  # плавники
    "Iris": "#3FA9FF",  # радужка
}
kit = fishkit.Kit("sardine", COLORS, OUT)

# --- Тело: груша от носа к хвостовому стеблю ------------------------------------------
NOSE_Y, TAIL_Y = -1.02, 0.78
for k in range(18):
    t = k / 17
    y = NOSE_Y + 0.12 + t * (TAIL_Y - NOSE_Y - 0.12)
    h = 0.13 + 0.31 * math.sin(math.pi * min(1, (t + 0.08) / 0.95)) ** 0.85 * (1 - 0.45 * t)
    w = h * (0.8 - 0.2 * t)
    zc = -0.035 * math.sin(math.pi * t)
    kit.blob((0, y, zc), (w, 0.19, h))
# Щёчки и губки: мордочка круглая и добрая.
for s in (-1, 1):
    kit.blob((s * 0.16, -0.66, -0.07), (0.17, 0.2, 0.17))
kit.blob((0, -1.0, -0.05), (0.13, 0.07, 0.055))  # верхняя губка
kit.blob((0, -0.98, -0.13), (0.11, 0.065, 0.05))  # нижняя губка

# Хвост-«ласточка»: две широкие лопасти с волнистым краем.
for sz in (1, -1):
    chain = []
    for k in range(10):
        t = k / 9
        at = Vector((0, TAIL_Y - 0.04 + 0.44 * t, sz * (0.02 + 0.31 * t**0.9)))
        r = 0.07 + 0.095 * math.sin(math.pi * min(1, t * 1.05)) ** 0.8
        chain.append((at, r))
    kit.fin(chain, 0.034, 0)
    for k in (-1, 0, 1):  # волнистый край: мягкие выступы на кончиках лучей
        tip = Vector((0, TAIL_Y + 0.36 + 0.04 * k * sz, sz * (0.2 + 0.1 * k)))
        kit.fin([(tip, 0.06)], 0.03, 0)

# Парусок на спине, грудные «ручки», брюшные и анальный плавнички.
kit.fin([(Vector((0, -0.24 + 0.4 * t, 0.3 + 0.1 * t)), 0.11 - 0.03 * t) for t in [k / 7 for k in range(8)]], 0.03, 0)
for s in (-1, 1):
    kit.fin([(Vector((s * (0.2 + 0.15 * t), -0.5 + 0.17 * t, -0.12 - 0.09 * t)), 0.06 + 0.045 * math.sin(math.pi * t))
             for t in [k / 5 for k in range(6)]], 0.028, 2)
    kit.fin([(Vector((s * (0.07 + 0.06 * t), -0.1 + 0.12 * t, -0.3 - 0.07 * t)), 0.045 + 0.02 * math.sin(math.pi * t))
             for t in [k / 4 for k in range(5)]], 0.025, 2)
kit.fin([(Vector((0, 0.32 + 0.16 * t, -0.2 - 0.06 * t)), 0.05 + 0.02 * math.sin(math.pi * t)) for t in [k / 4 for k in range(5)]], 0.025, 0)

body = kit.fuse("Body", tris=4150, voxel=0.019)
skin = fishkit.bvh(body)

# --- Лицо --------------------------------------------------------------------------------
kit.eyes(skin, (0, -0.64, 0.1), {s: (s * 0.8, -0.58, 0.1) for s in (-1, 1)}, (0.135, 0.155, 0.06))
arc = [(0.1 * math.cos(a), -0.1 - 0.04 * math.sin(a)) for a in [math.pi * (0.18 + 0.64 * i / 10) for i in range(11)]]
kit.smile(skin, arc, 0.015)

# --- Скелет -----------------------------------------------------------------------------
BONES = {
    "Root": (None, (0, 0, -0.3), (0, 0, 0)),
    "Body": ("Root", (0, -0.7, 0), (0, 0.15, 0)),
    "Tail": ("Body", (0, 0.15, 0), (0, 1.25, 0)),
}


def weights(co):
    k = fishkit.smooth(-0.05, 0.55, co.y)
    return {"Body": 1 - k, "Tail": k}


# --- Раскраска ------------------------------------------------------------------------------
TAIL_ROOT = TAIL_Y - 0.06


def paint(which, p, n, colors):
    count = len(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    body_mask = which["Body"]
    color = np.tile(rgb(colors["Main"]), (count, 1))
    height = np.zeros(count, np.float32)
    rough = np.full(count, 0.42, np.float32)

    zc = -0.035 * np.sin(np.pi * np.clip((y - NOSE_Y) / (TAIL_Y - NOSE_Y), 0, 1))
    rel = z - zc + noise(p * 4, 1) * 0.03
    color = mix(color, rgb(colors["Back"]), step(0.06, 0.25, rel))
    color = mix(color, rgb(colors["Light"]), step(-0.02, -0.17, rel))

    # Перламутровая полоса вдоль бока: розовый → бирюзовый → золотистый по длине.
    along = np.clip((y - NOSE_Y) / (TAIL_Y - NOSE_Y), 0, 1)
    pearl = mix(mix(np.tile(rgb("#FFB3D9"), (count, 1)), rgb("#8CF5FF"), step(0.0, 0.5, along)), rgb("#FFE58A"), step(0.5, 1.0, along))
    band = np.exp(-((rel - 0.02) / 0.05) ** 2) * body_mask
    color = mix(color, pearl, band * 0.55)
    rough = np.where(band > 0.3, 0.25, rough)

    # Плавники: светлые, с яркими лучами и почти прозрачным кончиком.
    tail = step(TAIL_ROOT, TAIL_ROOT + 0.1, y)
    dorsal = step(0.3, 0.36, z) * step(0.26, 0.16, np.abs(y + 0.02))
    side = step(0.23, 0.29, np.abs(x)) * step(-0.05, -0.1, z) * step(-0.2, -0.3, y)
    belly_fins = step(-0.29, -0.33, z) * (1 - tail)
    fins = np.clip(tail + dorsal + side + belly_fins, 0, 1) * body_mask
    angle = np.arctan2(z, y - TAIL_ROOT) * tail + np.arctan2(z - 0.3, y + 0.2) * dorsal * (1 - tail)
    angle += np.arctan2(z + 0.12, np.abs(x) - 0.2) * side * (1 - tail) * (1 - dorsal)
    rays = 0.5 + 0.5 * np.cos(angle * 24)
    color = mix(color, rgb(colors["Fin"]), fins * 0.85)
    color = mix(color, rgb("#3D7BE0"), fins * rays * 0.4)
    height += fins * rays * 0.005
    color = mix(color, rgb("#E2F3FF"), tail * step(TAIL_ROOT + 0.25, TAIL_ROOT + 0.45, y) * 0.75)

    # Жаберная дужка за щекой и мягкая чешуя.
    for s in (-1, 1):
        gx = (np.sign(x) == s) * body_mask * (1 - fins)
        gill = np.exp(-((np.hypot(y + 0.62, (z + 0.02) * 0.9) - 0.27) / 0.014) ** 2) * step(0.2, -0.05, y + 0.62) * gx
        gill = gill * step(-0.26, -0.1, z) * step(0.3, 0.15, z)
        color = mix(color, rgb("#2552A8"), gill * 0.55)
        height -= gill * 0.006
    u, v = y * 12, (z - zc) * 12
    v = v + (np.floor(u) % 2) * 0.5
    d = np.hypot(u - np.floor(u) - 0.5, v - np.floor(v) - 0.5)
    scale_edge = step(0.36, 0.48, d) * (1 - fins) * body_mask * step(-0.16, 0.0, rel) * step(TAIL_ROOT, -0.45, y)
    color = mix(color, rgb(colors["Back"]), scale_edge * 0.2)
    height -= scale_edge * 0.003

    # Пятнышки вдоль бока — примета сардины.
    for k in range(5):
        cy = -0.38 + k * 0.19
        for s in (-1, 1):
            spot = np.exp(-(((y - cy) / 0.045) ** 2 + ((z - 0.14) / 0.04) ** 2)) * (np.sign(x) == s)
            color = mix(color, rgb("#1B3A80"), spot * body_mask * (1 - fins) * 0.85)

    # Румянец на щёчках и светлые губки.
    for s in (-1, 1):
        blush = np.exp(-(((y + 0.6) / 0.09) ** 2 + ((z + 0.11) / 0.06) ** 2)) * (np.sign(x) == s)
        color = mix(color, rgb("#FF8FB2"), blush * body_mask * 0.75)
    lips = step(-0.92, -0.97, y) * step(-0.01, -0.06, z) * body_mask
    color = mix(color, rgb("#BFE0FF"), lips * 0.7)
    return color, height, rough


kit.finish(BONES, weights, paint, body)
