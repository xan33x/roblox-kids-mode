"""Люк Кракена и заброс. Свои звуки, без чужих записей.

python3 epic.py  ->  epic.wav, дальше ffmpeg -> epic.mp3. Куски подряд, по SLOT секунд:
0 лепесток едет и встаёт, 1 замок вкручивается и садится, 2 сила копится в удочке,
3 хлыст и свист лески, 4 удар о воду. Где какой, знают Controllers/Kraken и client/CastFx.
"""
import math, random, struct, wave

RATE, SLOT = 44100, 2.4
N = int(RATE * SLOT)
rng = random.Random(11)


def low(x, f):
    """Срез верха; f — число или функция времени. Два прохода — 12 дБ на октаву."""
    for _ in range(2):
        out, y = [], 0.0
        for i, v in enumerate(x):
            c = f(i / RATE) if callable(f) else f
            y += (v - y) * (1 - math.exp(-2 * math.pi * c / RATE))
            out.append(y)
        x = out
    return x


def band(x, lo, hi):
    a, b = low(x, hi), low(x, lo)
    return [p - q for p, q in zip(a, b)]


def hiss():
    return [rng.uniform(-1, 1) for _ in range(N)]


def add(out, x, shape, k):
    for i in range(N):
        out[i] += x[i] * shape(i / RATE) * k


def ring(out, at, base, modes, level, long):
    """Удар по железу: негармонические призвуки, верхние гаснут раньше."""
    start = int(at * RATE)
    for ratio, gain in modes:
        f, turn, fade = base * ratio * rng.uniform(0.99, 1.01), rng.uniform(0, 6.28), long / ratio**0.6
        for i in range(start, min(N, start + int(fade * 6 * RATE))):
            t = (i - start) / RATE
            out[i] += level * gain * math.sin(turn + 2 * math.pi * f * t) * math.exp(-t / fade) * min(1, t / 0.0015)


def thump(out, at, f, level, long):
    start, phase = int(at * RATE), 0.0
    for i in range(start, N):
        t = (i - start) / RATE
        phase += 2 * math.pi * f * (1 + 1.6 * math.exp(-t / 0.03)) / RATE
        out[i] += level * math.sin(phase) * math.exp(-t / long) * min(1, t / 0.002)


def peak(x, level):
    top = max(map(abs, x))
    return [v * level / top * min(1, (N - i) / 2000) for i, v in enumerate(x)]


def bump(a, b, up=0.1, down=0.1):
    return lambda t: 0 if t < a or t > b else min(1, (t - a) / up, (b - t) / down)


PLATE = [(1, 1), (1.51, 0.7), (2.33, 0.55), (2.92, 0.4), (4.13, 0.25), (5.41, 0.15)]


def petal():
    out = [0.0] * N
    # Едет 0,95 с: низкий рокот, скрежет и песок; потом глухо встаёт.
    add(out, low(hiss(), 130), bump(0.0, 0.93, 0.2, 0.05), 2.2)
    add(out, band(hiss(), 500, 1500), lambda t: bump(0.05, 0.9, 0.25, 0.1)(t) * (0.6 + 0.4 * math.sin(t * 70)), 0.16)
    thump(out, 0.92, 62, 0.8, 0.16)
    ring(out, 0.92, 176, PLATE, 0.24, 0.22)
    add(out, band(hiss(), 900, 3500), lambda t: math.exp(-(t - 0.92) / 0.05) if t > 0.92 else 0, 0.2)
    return peak(out, 0.7)


def lock():
    out = [0.0] * N
    # Резьба: частые щелчки замедляются, потом тяжёлый удар и пар.
    t, step = 0.05, 0.055
    while t < 0.72:
        ring(out, t, 420, PLATE[:4], 0.09, 0.03)
        t, step = t + step, step * 1.07
    add(out, low(hiss(), 160), bump(0.0, 0.85, 0.2, 0.05), 1.2)
    thump(out, 0.9, 46, 1.2, 0.3)
    ring(out, 0.9, 118, PLATE, 0.4, 0.5)
    add(out, band(hiss(), 1200, 5000), lambda t: math.exp(-(t - 0.95) / 0.4) * min(1, (t - 0.95) / 0.05) if t > 0.95 else 0, 0.22)
    return peak(out, 0.8)


def charge():
    out, phase, wob = [0.0] * N, 0.0, 0.0
    for i in range(N):  # 1,3 с: гул растёт и дрожит всё чаще
        t = i / RATE
        u = min(t / 1.3, 1)
        phase += 2 * math.pi * (70 + 210 * u**1.7) / RATE
        wob += 2 * math.pi * (6 + 16 * u) / RATE
        v = math.sin(phase) + 0.5 * math.sin(phase * 2.01) + 0.3 * math.sin(phase * 3.02)
        out[i] = v * 0.32 * u**1.3 * (0.75 + 0.25 * math.sin(wob)) * (1 if t < 1.3 else math.exp(-(t - 1.3) / 0.03))
    air = hiss()
    add(out, low(air, lambda t: 200 + 3200 * min(t / 1.3, 1) ** 2), lambda t: min(t / 1.3, 1) ** 2 * (1 if t < 1.3 else math.exp(-(t - 1.3) / 0.03)), 0.5)
    return peak(out, 0.55)


def whip():
    out = [0.0] * N
    # Взмах, щелчок хлыста, потом леска со свистом уходит с катушки.
    add(out, low(hiss(), lambda t: 300 + 4200 * math.exp(-((t - 0.13) / 0.07) ** 2)), lambda t: math.exp(-((t - 0.13) / 0.08) ** 2), 1.5)
    add(out, band(hiss(), 1500, 7000), lambda t: math.exp(-(t - 0.17) / 0.012) if t > 0.17 else 0, 1.1)
    thump(out, 0.16, 74, 0.55, 0.14)
    phase = 0.0
    for i in range(int(0.2 * RATE), N):
        t = i / RATE - 0.2
        phase += 2 * math.pi * (1500 * math.exp(-t / 1.5) + 260) / RATE
        tick = 0.55 + 0.45 * math.sin(2 * math.pi * 46 * 1.3 * (1 - math.exp(-t / 1.3)))
        out[i] += 0.07 * math.sin(phase) * tick * min(1, t / 0.08) * math.exp(-t / 0.8)
    add(out, band(hiss(), 900, 3800), lambda t: min(1, max(0, t - 0.2) / 0.15) * math.exp(-max(0, t - 0.2) / 0.75), 0.3)
    return peak(out, 0.7)


def crash():
    out = [0.0] * N
    thump(out, 0.0, 52, 1.0, 0.26)
    add(out, low(hiss(), lambda t: 700 + 5200 * math.exp(-t / 0.14)), lambda t: min(1, t / 0.006) * math.exp(-t / 0.3), 1.5)
    for _ in range(90):  # капли падают обратно
        at, f, k = 0.35 + abs(rng.gauss(0, 0.5)), rng.uniform(500, 1700), rng.uniform(0.02, 0.07)
        phase = 0.0
        for i in range(int(at * RATE), min(N, int((at + 0.05) * RATE))):
            t = i / RATE - at
            phase += 2 * math.pi * f * (1 + 9 * t) / RATE
            out[i] += k * math.sin(phase) * math.exp(-t / 0.012) * min(1, t / 0.002)
    return peak(out, 0.75)


data = petal() + lock() + charge() + whip() + crash()
with wave.open("epic.wav", "wb") as f:
    f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
    f.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in data))
