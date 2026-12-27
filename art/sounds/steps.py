"""Шаги по песку: сухому и на дне аквариума. Свои звуки, без чужих записей.

python3 steps.py  ->  steps.wav (восемь шагов подряд, каждый занимает SLOT секунд:
четыре по сухому песку, четыре под водой), дальше ffmpeg -> steps.mp3.
Где какой шаг, знает src/client/Controllers/Footsteps.luau.
"""
import math, random, struct, wave

RATE, SLOT = 44100, 0.6
rng = random.Random(7)


def biquad(kind, f, q=0.7):
    w = 2 * math.pi * f / RATE
    a, c = math.sin(w) / (2 * q), math.cos(w)
    b = [(1 - c) / 2, 1 - c, (1 - c) / 2] if kind == "low" else [(1 + c) / 2, -(1 + c), (1 + c) / 2]
    return [x / (1 + a) for x in b], [-2 * c / (1 + a), (1 - a) / (1 + a)]


def run(x, kind, f, q=0.7):
    b, a = biquad(kind, f, q)
    out, x1, x2, y1, y2 = [], 0, 0, 0, 0
    for v in x:
        y = b[0] * v + b[1] * x1 + b[2] * x2 - a[0] * y1 - a[1] * y2
        x1, x2, y1, y2 = v, x1, y, y1
        out.append(y)
    return out


def noise(n):
    return [rng.uniform(-1, 1) for _ in range(n)]


def bump(t, start, rise, fall):
    t -= start
    if t < 0:
        return 0
    return math.sin(min(t / rise, 1) * math.pi / 2) ** 2 * math.exp(-max(0, t - rise) / fall)


def peak(x, level):
    top = max(abs(v) for v in x)
    return [v * level / top for v in x]


def dry():
    n = int(RATE * SLOT)
    # Пятка мягко продавливает песок, потом он шуршит из-под носка.
    heel = run(run(noise(n), "low", 210), "low", 260)
    sift = run(run(run(noise(n), "low", rng.uniform(1500, 1900)), "low", 2300), "high", 380)
    grain = run([abs(v) for v in noise(n)], "low", 70)
    late = rng.uniform(0.07, 0.1)
    out = []
    for i in range(n):
        t = i / RATE
        rough = 0.55 + 1.6 * abs(grain[i] - 0.5)
        out.append(
            heel[i] * 5.5 * bump(t, 0, 0.022, 0.035)
            + sift[i] * rough * (0.55 * bump(t, 0.008, 0.03, 0.03) + 0.8 * bump(t, late, 0.06, 0.05))
        )
    return peak(out, 0.6)


def wet():
    n = int(RATE * SLOT)
    # Глухо, как сквозь толщу воды, и пара пузырьков.
    push = run(run(noise(n), "low", 260), "low", 340)
    silt = run(run(noise(n), "low", 620), "high", 220)
    out = []
    for i in range(n):
        t = i / RATE
        out.append(push[i] * 3.2 * bump(t, 0, 0.05, 0.085) + silt[i] * 0.8 * bump(t, 0.06, 0.08, 0.08))
    out = peak(out, 0.6)
    for _ in range(rng.randint(2, 3)):
        at, f, long = rng.uniform(0.06, 0.3), rng.uniform(260, 460), rng.uniform(0.03, 0.06)
        phase = 0
        for i in range(int(RATE * long * 2.5)):
            t = i / RATE
            phase += 2 * math.pi * f * (1 + 1.1 * t / long) / RATE
            j = int(at * RATE) + i
            if j < n:
                out[j] += 0.13 * math.sin(phase) * math.sin(min(t / 0.006, 1) * math.pi / 2) * math.exp(-t / long * 2)
    return peak(out, 0.6)


takes = [dry() for _ in range(4)] + [wet() for _ in range(4)]
data = []
for take in takes:
    n = len(take)
    data += [v * min(1, (n - i) / 900) for i, v in enumerate(take)]
with wave.open("steps.wav", "wb") as f:
    f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
    f.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in data))
