"""Makes every sound of the real-size Haldwani out of nothing (own work, CC0) -> assets/sounds/*.wav, 22 kHz mono.
Loops are built in a circle (noise shaped in the frequency domain, events that wrap round), so they have no seam.
  python tools/make_sounds.py        then import: godot --headless --path . --import"""
import os, wave
import numpy as np
R = 22050; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds"); rng = np.random.default_rng(7)
def t(s): return np.arange(int(s * R)) / R
def noise(s, shape):                                         # endless noise: shape(frequency in Hz) -> loudness
    n = int(s * R); f = np.fft.rfftfreq(n, 1 / R); a = np.fft.irfft(shape(np.maximum(f, 1)) * np.exp(2j * np.pi * rng.random(len(f))), n); return a / np.abs(a).max()
def band(lo, hi, tilt=0.0, soft=0.35): return lambda f: np.exp(-(np.maximum(np.log(lo / f), 0) / soft) ** 2 - (np.maximum(np.log(f / hi), 0) / soft) ** 2) * (f / lo) ** tilt
def swell(s, parts, deep):                                   # slow ups and downs that fit the loop
    return 1 + deep * sum(np.sin(2 * np.pi * k * t(s) / s + rng.random() * 6.3) for k in parts) / len(parts)
def put(a, b, at, gain=1.0): i = (int(at * R) + np.arange(len(b))) % len(a); np.add.at(a, i, b * gain)
def tone(f, s): f = np.broadcast_to(f, (int(s * R),)); return 2 * np.pi * np.cumsum(f) / R
def env(s, a, d): x = t(s); return np.minimum(x / a, 1) * np.exp(-np.maximum(x - a, 0) / d) * np.minimum((s - x) / 0.004, 1)
def far(x, s, wet=0.5, cut=1800):                            # heard down a street: echo of noise, treble gone
    n = len(x) + int(s * R); h = rng.normal(size=int(s * R)) * np.exp(-t(s) / (s / 5)); h[0] = 0; h /= np.sqrt((h ** 2).sum())
    f = np.fft.rfftfreq(n, 1 / R); y = np.fft.irfft(np.fft.rfft(x, n) * (1 - wet + wet * np.fft.rfft(h, n)) / (1 + (f / cut) ** 2), n); return y
def save(name, a, peak):
    a = a - a.mean(); a = np.tanh(a / np.abs(a).max() * 1.2) / np.tanh(1.2) * peak; os.makedirs(OUT, exist_ok=True)
    with wave.open(f"{OUT}/{name}.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((a * 32767).astype("<i2").tobytes())
    print(f"{name:9s} {len(a) / R:5.1f} s  loudness {20 * np.log10(np.sqrt((a ** 2).mean()) + 1e-9):.0f} dB")
def horn(f, s, kind):
    x = t(s); y = 0
    for k, fr in enumerate(f): p = tone(fr * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * x + k)), s); y = y + sum(np.sin(p * h) * g for h, g in enumerate([1, .55, .7, .35, .4, .2, .22, .1][:8 if kind else 5], 1))
    return y / np.abs(y).max() * np.minimum(x / 0.012, 1) * np.minimum((s - x) / 0.04, 1)

# --- loops
save("wind", noise(12, band(90, 420, -0.7)) * swell(12, (1, 2, 3, 5), 0.8) + 0.25 * noise(12, band(500, 1500, -0.5)) * swell(12, (2, 3, 7), 0.9), 0.6)
save("river", noise(9, band(300, 2600, -0.35)) * (0.75 + 0.25 * noise(9, band(2, 9))) + 0.35 * noise(9, band(120, 300)), 0.5)
S = 24; town = 0.8 * noise(S, band(45, 160, -0.8)) * swell(S, (1, 2, 3), 0.35)
for v in range(34):                                          # the murmur of many people: voices made of syllables, too far to understand
    f0 = rng.choice([115, 130, 145, 195, 215, 235]) * rng.uniform(.93, 1.07); at = rng.random() * S
    for syl in range(rng.integers(5, 16)):
        d = rng.uniform(.10, .24); x = t(d); f = f0 * (1 + .10 * np.sin(syl * 1.7) + .05 * (x / d - .5)); p = tone(f, d); f1, f2 = rng.choice([(700, 1200), (400, 2000), (450, 900), (320, 2300), (600, 1700)])
        y = sum(np.sin(p * h) * (np.exp(-((h * f0 - f1) / 160) ** 2) + .5 * np.exp(-((h * f0 - f2) / 220) ** 2) + .03) / h ** .3 for h in range(1, 18))
        put(town, far(y * np.sin(np.pi * x / d) ** .7, .35, .75, 1500), at, rng.uniform(.020, .055)); at += d + (rng.uniform(.02, .06) if rng.random() < .85 else rng.uniform(.3, .9))
for v in range(7):                                           # vehicles passing on the next street
    d = rng.uniform(3.5, 6); x = t(d); hill = np.exp(-((x / d - .5) / .17) ** 2); f = rng.uniform(38, 62) * (1.04 - .08 / (1 + np.exp(-(x / d - .5) * 24))); p = tone(f, d)
    put(town, (sum(np.sin(p * h + h) / h ** .8 for h in range(1, 12)) * .5 + 1.2 * noise(d, band(90, 700, -.4))) * hill, rng.random() * S, rng.uniform(.10, .22))
for f, s, n, g in ([(415, 523), .22, 2, .05], [(470,), .13, 3, .045], [(349, 440), .5, 1, .05], [(392, 494), .16, 2, .035], [(520,), .3, 1, .03]):
    at = rng.random() * S
    for i in range(n): put(town, far(horn(f, s, 1), .9, .8, 1300), at + i * (s + .11), g)
save("town", town, 0.55)
S = 20; b = np.zeros(S * R)
def chirp(f0, f1, s, wob=0.0): x = t(s); f = f0 + (f1 - f0) * (x / s) + wob * np.sin(2 * np.pi * 28 * x); return (np.sin(tone(f, s)) + .12 * np.sin(2 * tone(f, s))) * np.sin(np.pi * x / s) ** 1.3
for flock in range(9):                                       # sparrows
    at, who, g = rng.random() * S, rng.uniform(.9, 1.15), rng.uniform(.10, .34)
    for i in range(rng.integers(3, 9)): hi = rng.uniform(3600, 4700) * who; put(b, far(chirp(hi, hi * rng.uniform(.70, .92), rng.uniform(.05, .10), 90), .25, .3, 6000), at, g * rng.uniform(.6, 1)); at += rng.uniform(.12, .42)
for i in range(6): put(b, far(chirp(780 + i * 32, 1210 + i * 42, .42), .9, .55, 3500), 4 + i * 1.02, .10 + .028 * i)          # a koel, each call a little higher
for a0, g in ((12.4, .13), (17.2, .09)):                     # a dove
    for i, (d, f) in enumerate(((.16, 560), (.30, 610), (.16, 560), (.34, 600), (.18, 545))): put(b, far(chirp(f, f * .93, d), .5, .4, 2500), a0 + i * .33, g)
for i in range(7): f = rng.uniform(1900, 2900); put(b, far(chirp(f, f * rng.uniform(.8, 1.3), rng.uniform(.09, .2), 40), .4, .4, 5000), 14.4 + i * .21, .12)      # a myna
save("birds", b + .010 * noise(S, band(400, 3000)), 0.5)
S = 8; c = np.zeros(S * R)
for f, per, n, g in ((4350, 8 / 19, 3, .5), (4720, 8 / 23, 3, .34), (5060, 8 / 14, 4, .3), (4080, 8 / 17, 3, .22), (4900, 8 / 26, 2, .16)):
    o = rng.random()
    for i in range(round(S / per)):
        for k in range(n): put(c, np.sin(tone(f * (1 + .004 * k), .022)) * np.sin(np.pi * t(.022) / .022) ** .8, o + i * per + k * .034, g * rng.uniform(.8, 1))
save("crickets", c + .05 * np.sin(2 * np.pi * 3100 * t(S)) * (1 + np.sin(2 * np.pi * 41 * t(S))) / 2 + .015 * noise(S, band(500, 4000)), 0.32)
def motor(hz, s, rings, puff, rough):                        # firing strokes in a row, each one rings the pipe
    a = np.zeros(int(s * R)); n = round(hz * s)
    for i in range(n):
        x = t(.09); y = sum(g * np.sin(2 * np.pi * f * x + p) * np.exp(-x / d) for f, d, g, p in rings) + puff * rng.normal(size=len(x)) * np.exp(-x / .006); put(a, y, i / hz, 1 + rough * rng.normal())
    return a
save("two", motor(28, 2, ((86, .030, 1, 0), (172, .022, .8, 1), (415, .012, .5, 2), (870, .007, .25, 0)), .22, .10), 0.6)
save("car", motor(56, 2, ((58, .05, 1, 0), (116, .03, .6, 1), (232, .016, .22, 2)), .05, .05) + .25 * noise(2, band(200, 900, -.8)), 0.5)
save("diesel", motor(20, 2, ((62, .04, 1, 0), (124, .03, .8, 1), (310, .012, .6, 2), (1150, .004, .5, 0)), .35, .14), 0.65)
# --- single sounds
for i in range(3): x = t(.14); save("step%d" % (i + 1), .8 * np.sin(2 * np.pi * (95 - 14 * i) * x) * np.exp(-x / .016) + noise(.14, band(700, 3200 - 500 * i, -.4)) * (np.exp(-x / .014) + .5 * np.exp(-((x - .055 - .008 * i) / .016) ** 2)), .5)
save("horn1", horn((430,), .16, 0), .5); save("horn2", horn((415, 523), .42, 1), .5); save("horn3", np.concatenate([horn(f, .13, 1) for f in ((523, 659), (587, 740), (523, 659), (440, 554))]), .5)
x = t(4.5); save("bell", sum(g * np.sin(2 * np.pi * 612 * r * x * (1 + d)) * np.exp(-x / k) for r, g, k in ((.5, .35, 2.2), (1, 1, 1.7), (1.183, .7, 1.4), (1.506, .45, .9), (2, .8, 1.0), (2.514, .4, .6), (3.01, .3, .4), (4.16, .22, .22), (5.43, .15, .12)) for d in (0, .0011)) * np.minimum(x / .002, 1), .6)
def knock(f, d, s=.12): x = t(s); return sum(g * np.sin(2 * np.pi * f * r * x) * np.exp(-x / (d / r)) for r, g in ((1, 1), (2.3, .5), (3.9, .25))) + .5 * rng.normal(size=len(x)) * np.exp(-x / .004)
a = np.zeros(int(.55 * R)); put(a, knock(240, .02), .0, .5); put(a, knock(130, .04), .30, 1); put(a, noise(.24, band(500, 1500)) * np.sin(np.pi * t(.24) / .24) * (np.sin(2 * np.pi * 31 * t(.24)) > .2), .05, .16); save("door", a, .5)
a = np.zeros(int(.95 * R))
for i in range(30): put(a, noise(.045, band(900, 5200, -.2)) * np.exp(-t(.045) / .010) + .4 * np.sin(2 * np.pi * 330 * t(.045)) * np.exp(-t(.045) / .012), i * .027, rng.uniform(.5, 1) * min(1, i / 4))
put(a, knock(150, .03), .83, 1.6); save("shutter", a, .5)
a = np.zeros(int(.5 * R))
for at, f, g in ((0, 2350, .7), (.07, 3140, 1)): x = t(.4); put(a, sum(np.sin(2 * np.pi * f * r * x) * q for r, q in ((1, 1), (2.71, .3))) * np.exp(-x / .07), at, g)
save("coins", a[:int(.5 * R)], .35)
