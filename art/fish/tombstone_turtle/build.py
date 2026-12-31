"""Tombstone Turtle — The Underworld, Uncommon. Черепаха с надгробием на спине: мох, свечка и надпись R.I.P. рыбьими косточками.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/tombstone_turtle/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402

kit = fishkit.Kit("tombstone_turtle", {"Main": "#8E6BD8", "Shell": "#5C5878", "Stone": "#AAB0C8", "Fire": "#5CFFE0", "Iris": "#FFC21F"}, OUT, 5000)
kit.blob((0, 0.06, -0.08), (0.46, 0.54, 0.2))
kit.tube([((0, -0.4, 0.0), 0.2), ((0, -0.66, 0.12), 0.24)])
kit.blob((0, -0.72, 0.16), (0.3, 0.29, 0.28))
sh.cheeks(kit, 0.15, -0.86, 0.06, 0.13)
kit.tube([((0, 0.5, -0.06), 0.09), ((0, 0.74, -0.02), 0.04)])
for s in (-1, 1):
    sh.fin(kit, (s * 0.36, -0.24, -0.12), (s * 0.84, 0.06, -0.24), 0.15, 0.12, 0.07, 2, 7)
    sh.fin(kit, (s * 0.32, 0.4, -0.12), (s * 0.56, 0.62, -0.2), 0.12, 0.09, 0.065, 2, 5)
body = kit.fuse("Body", tris=2300, voxel=0.022, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.72, 0.2), {s: (s * 0.68, -0.74, 0.06) for s in (-1, 1)}, (0.115, 0.135, 0.052))
kit.smile(skin, sh.grin(0.085, 0.03, 2.2), 0.018)
kit.blob((0, 0.08, 0.06), (0.52, 0.58, 0.26), None, "Shell")
kit.rigid(kit.fuse("Shell", tris=700, voxel=0.026, smooth_iterations=2, group="Shell", mat="Shell"), "Body")
sh.box(kit, (0, 0.14, 0.52), (0.27, 0.085, 0.28), None, "Stone")
kit.fin([((0, 0.14, 0.78), 0.27)], 0.085, 1, "Stone")
sh.box(kit, (0, 0.14, 0.3), (0.33, 0.14, 0.06), None, "Stone")
kit.rigid(kit.fuse("Stone", tris=700, voxel=0.022, smooth_iterations=1, group="Stone", mat="Stone"), "Body")
kit.tube([((0.3, -0.12, 0.3), 0.075), ((0.3, -0.12, 0.42), 0.07)], "Fire")
kit.tube([((0.3, -0.12, 0.52), 0.06), ((0.3, -0.12, 0.64), 0.022)], "Fire")
kit.rigid(kit.fuse("Fire", tris=260, voxel=0.02, smooth_iterations=1, group="Fire", mat="Fire"), "Body")
TEXT = np.array([[c == "#" for c in row] for row in "##..###..## #.#..#..#.# ##...#..##. #.#..#..#.. #.#.###.#..".split()], np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.35)
    color = mix(color, rgb("#5E3FB0"), step(0.4, 0.62, sh.scales(np.abs(x), y, 0.13)) * step(-0.5, -0.4, y))
    color = mix(color, rgb("#E6D0FF"), step(-0.1, -0.2, z) * step(-0.3, 0.0, y))
    moss = step(0.1, 0.4, noise(p * 5, 3)) * step(0.0, 0.3, z)
    shell = mix(sh.flat(p, colors["Shell"]), rgb("#38355A"), step(0.4, 0.56, sh.scales(x, y, 0.27)))
    shell = mix(shell, rgb("#6FD07A"), moss)
    sh.tint(shell, which, "Shell", color, height, rough, 0.6)
    stone = mix(sh.flat(p, colors["Stone"]), rgb("#7B82A0"), step(0.0, 0.5, noise(p * 4, 7)))
    stone = mix(stone, rgb("#6FD07A"), np.clip(step(0.15, 0.4, noise(p * 6, 2)) * step(0.46, 0.34, z) + step(0.92, 1.0, z + 0.1 * noise(p * 6, 5)), 0, 1))
    i, j = np.floor((0.76 - z) / 0.055).astype(int), np.floor((x + 0.21) / 0.0385).astype(int)
    on = (i >= 0) & (i < 5) & (j >= 0) & (j < TEXT.shape[1]) & (y < 0.1)
    stone = mix(stone, rgb("#33285C"), np.where(on, TEXT[np.clip(i, 0, 4), np.clip(j, 0, TEXT.shape[1] - 1)], 0))
    sh.tint(stone, which, "Stone", color, height, rough, 0.7)
    fire = mix(sh.flat(p, "#FFF0CF"), rgb(colors["Fire"]), step(0.45, 0.49, z))
    sh.tint(fire, which, "Fire", color, height, rough, 0.2)
    return pk.blush(color, p, (0.23, -0.9, 0.08), 0.08, 0.9, "#FF6FA8"), height, rough


kit.finish(sh.bones(-0.6, 0.3, 0.8, 0.0), sh.bend(0.5, 0.75), paint, body)
