"""Текстура сот для силового поля аквариума: белые контуры шестиугольников
с мягким свечением на прозрачном фоне, бесшовная. Цвет задаёт Texture.Color3.
Плитка соответствует участку сетки шириной sqrt(3)*R и высотой 3*R
(StudsPerTileU / StudsPerTileV в DoorField.luau должны быть в той же пропорции).
Запуск: python3 art/fx/hexfield/build.py -> hexfield.png рядом."""
import math, os, struct, zlib

W, H = 256, 444  # пропорция sqrt(3) : 3
R = 1.0
TW, TH = math.sqrt(3) * R, 3 * R
INR = math.sqrt(3) / 2 * R  # радиус вписанной окружности
NORMALS = [(math.cos(a), math.sin(a)) for a in (0, math.pi / 3, 2 * math.pi / 3)]
CENTERS = [(0, 0), (TW / 2, 1.5 * R)]

def edge(px, py):
    best = 9.0
    for cx, cy in CENTERS:
        for ox in (-TW, 0, TW):
            for oy in (-TH, 0, TH):
                dx, dy = px - cx - ox, py - cy - oy
                m = max(abs(dx * nx + dy * ny) for nx, ny in NORMALS)
                best = min(best, INR - m) if m <= INR + 1e-9 else best
    return max(best, 0.0)

rows = []
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        d = edge((x + 0.5) / W * TW, (y + 0.5) / H * TH) / R
        line = max(0.0, 1 - d / 0.035)  # чёткий контур
        glow = max(0.0, 1 - d / 0.22) ** 2 * 0.45  # мягкое свечение внутрь соты
        fill = 0.10  # лёгкая заливка, чтобы поле читалось
        a = min(1.0, max(line, glow, fill))
        row += bytes((255, 255, 255, int(a * 255)))
    rows.append(bytes(row))

def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hexfield.png")
open(out, "wb").write(png)
print(out, len(png))
