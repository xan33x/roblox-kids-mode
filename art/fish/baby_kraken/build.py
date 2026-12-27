"""Baby Kraken — награда за Кракена, Mythic. Детёныш: весь в маму, на голове скорлупа, одно щупальце машет, один молочный зуб.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/baby_kraken/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("baby_kraken", {"Main": "#2F6FE0", "Light": "#FFB0D4", "Iris": "#FFB21F", "Shell": "#FFF4DA"}, OUT, 15000)
kit.blob((0, 0.06, 0.54), (0.66, 0.61, 0.55))
kit.blob((0, 0.16, 0.86), (0.52, 0.5, 0.4))
kit.blob((0, 0.0, 0.12), (0.44, 0.42, 0.24))
sh.cheeks(kit, 0.34, -0.38, 0.32, 0.21)
for s in (-1, 1):  # надбровные бугры, как у мамы
    kit.blob((s * 0.3, -0.3, 0.88), (0.19, 0.17, 0.13))
ARMS = sh.tentacles(kit, 6, 0.04, 0.78, 0.36, 0.2, 0.3, start=0.5, sway=0.08, tip=0.045, skip=(5,))
wave = [(q, 0.05 + 0.13 * (1 - i / 13) ** 0.8) for i, q in enumerate(sh.spline([(0.34, -0.16, 0.08), (0.78, -0.3, 0.02), (1.04, -0.36, 0.34), (1.0, -0.38, 0.68), (0.8, -0.4, 0.78), (0.76, -0.4, 0.62)], 14))]
kit.tube(wave)
ARMS.append((-0.4, wave))
body = kit.fuse("Body", tris=9800, voxel=0.022, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.04, 0.58), {s: (s * 0.5, -0.86, 0.02) for s in (-1, 1)}, (0.2, 0.215, 0.085))
kit.smile(skin, sh.grin(0.15, 0.24, 1.5), 0.02)
at = fishkit.project(skin, Vector((0.05, -1, 0.235)), fishkit.FRONT)
kit.rigid(sh.spikes(kit, [(at + Vector((0, -0.012, 0)), (0, -0.1, -1), 0.1)], 0.036), "Body")
TOP, TURN = Vector((0.03, 0.18, 0.84)), fishkit.Matrix.Rotation(0.2, 3, "Y") @ fishkit.Matrix.Rotation(-0.24, 3, "X")


def shell(u, v):
    """Скорлупа: шапочка с зубчатым краем."""
    a, notch = u * TAU, abs((u * 9) % 1 * 2 - 1)
    f = v * (0.98 + 0.34 * notch)
    return TOP + TURN @ Vector((math.sin(f) * math.cos(a) * 0.6, math.sin(f) * math.sin(a) * 0.58, math.cos(f) * 0.56))


sh.sheet(kit, shell, 72, 14, 0.04, "Shell")
kit.rigid(kit.fuse("Shell", tris=3600, voxel=0.021, smooth_iterations=1, group="Shell", mat="Shell"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = mix(color, rgb("#1F3FA8"), step(-0.05, 0.5, noise(p * 3.2, 1)) * 0.8)
    color = mix(color, rgb("#7A3FD0"), step(0.0, 0.55, noise(p * 2.2, 6)) * 0.8)
    rings = pk.freckles(p, 0.2, 5, 0.55)
    back = step(-0.5, -0.35, y) + step(0.72, 0.8, z)
    color = mix(color, rgb("#14285C"), rings * np.clip(back, 0, 1) * 0.6)
    color = mix(color, rgb("#38D0F0"), pk.freckles(p, 0.2, 5, 0.33) * np.clip(back, 0, 1) * 0.95)
    dots = pk.freckles(p, 0.085, 9, 0.3) * step(0.0, 0.2, z)
    color = mix(color, rgb("#D8FBFF"), dots * 0.9)
    height += dots * 0.004
    face = pk.near(p, (0, -0.6, 0.34), (0.42, 0.3, 0.24))
    color = mix(color, rgb("#5F9CFF"), face * 0.7)
    r = np.hypot(x, y)
    arms = np.clip(step(0.12, 0.0, z) + step(0.7, 0.78, x) * step(-0.1, -0.2, y), 0, 1) * step(0.34, 0.46, r)
    color, height = sh.suckers(p, n, ARMS, color, height, arms, colors["Light"], "#FFF0F8", "#E0407F", 0.105)
    color = pk.blush(color, p, (0.42, -0.52, 0.34), 0.12, 0.95, "#FF6FA8")
    sh.white(which, "Teeth", color, height)
    q = p - np.array(tuple(TOP), np.float32)
    tone = mix(sh.flat(p, "#FFF4DA"), rgb("#F0D8B0"), step(0.0, 0.5, noise(p * 5, 3)) * 0.6)
    spot = pk.freckles(p, 0.24, 11, 0.6)
    tone = mix(tone, rgb("#4FC0E8"), spot * 0.9)
    inside = step(0.0, -0.3, (n * q).sum(1))
    tone = mix(tone, rgb("#FFFFFF"), inside)
    sh.tint(tone, which, "Shell", color, height, rough, 0.4)
    return color, height, rough


kit.finish(*sh.arm_rig(ARMS, sh.octo_bones(), sh.octo_weights), paint, body)
