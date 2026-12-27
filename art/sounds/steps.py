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


def peak(x, level):
    top = max(abs(v) for v in x)
    return [v * level / top for v in x]


def grains(n, shape, low, high, per_second):
    """Шорох из отдельных песчинок: тысячи крошечных щелчков разной высоты, а не ровное шипение."""
    out = [0.0] * n
    for i in range(n):
        if rng.random() < shape(i / RATE) * per_second / RATE:
            f = low * (high / low) ** rng.random()
            size, long = rng.random() ** 2.2, rng.uniform(0.0006, 0.0022)
            turn = rng.uniform(0, 6.28)
            for k in range(min(int(long * 5 * RATE), n - i)):
                t = k / RATE
                out[i + k] += size * math.sin(turn + 2 * math.pi * f * t) * math.exp(-t / long)
    return out


def swell(t, start, long):
    """Мягкий наплыв и спад без удара в начале."""
    x = (t - start) / long
    return math.sin(math.pi * x**0.8) ** 2 if 0 < x < 1 else 0.0


# Огибающая снята с настоящих записей (замер PlaybackLoudness в Studio): пятка шуршит около 0,13 с,
# короткая пауза, потом носок отталкивается чуть дольше. Удара в начале нет, поэтому шаг тихий.
def dry():
    n = int(RATE * SLOT)
    toe, much = rng.uniform(0.13, 0.17), rng.uniform(0.65, 1.0)
    heel_long, toe_long = rng.uniform(0.13, 0.16), rng.uniform(0.16, 0.21)
    shape = lambda t: swell(t, 0.004, heel_long) + much * swell(t, toe, toe_long)
    sand = grains(n, shape, 900, 4200, 5200)
    bed = run(run(run(noise(n), "low", 1700), "low", 2600), "high", 420)
    soft = run(run(noise(n), "low", 170), "low", 240)
    out = []
    for i in range(n):
        t = i / RATE
        out.append(sand[i] * 0.5 + bed[i] * 0.55 * shape(t) + soft[i] * 1.1 * swell(t, 0.0, 0.11))
    # Верх чуть приглушён: иначе песок звенит, как гравий.
    return peak(run(out, "low", 4200), 0.6)


def wet():
    n = int(RATE * SLOT)
    # Глухо, как сквозь толщу воды, и один-два пузырька.
    shape = lambda t: swell(t, 0.0, 0.2) + 0.6 * swell(t, 0.17, 0.24)
    silt = run(run(run(noise(n), "low", 520), "low", 700), "high", 140)
    out = peak([silt[i] * shape(i / RATE) for i in range(n)], 0.6)
    for _ in range(rng.randint(1, 2)):
        at, f, long = rng.uniform(0.1, 0.3), rng.uniform(260, 420), rng.uniform(0.03, 0.05)
        phase = 0
        for i in range(int(RATE * long * 2.5)):
            t = i / RATE
            phase += 2 * math.pi * f * (1 + 0.8 * t / long) / RATE
            j = int(at * RATE) + i
            if j < n:
                out[j] += 0.07 * math.sin(phase) * math.sin(min(t / 0.01, 1) * math.pi / 2) * math.exp(-t / long * 2)
    return peak(out, 0.6)


takes = [dry() for _ in range(4)] + [wet() for _ in range(4)]
data = []
for take in takes:
    n = len(take)
    data += [v * min(1, (n - i) / 900) for i, v in enumerate(take)]
with wave.open("steps.wav", "wb") as f:
    f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
    f.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in data))
