"""Generate the original Blackjack sound bank using only Python stdlib."""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
ROOT = Path(__file__).resolve().parents[1] / "apps/mobile/assets/sfx"


def tone(t, start, length, low, high=None, amplitude=.35):
    u = t - start
    if not 0 <= u < length:
        return 0
    end = low if high is None else high
    phase = math.tau * (low * u + (end - low) * u * u / (2 * length))
    envelope = min(1, u / .006) * (1 - u / length) ** 1.3
    return amplitude * envelope * (math.sin(phase) + .15 * math.sin(phase * 2.01))


def make(name, length, notes=(), paper=()):
    rng = random.Random(121)
    last = 0
    samples = bytearray()
    for i in range(round(length * RATE)):
        t = i / RATE
        fresh = rng.uniform(-1, 1)
        smooth = .73 * last + .27 * fresh
        noise = fresh - smooth
        last = smooth
        value = sum(tone(t, *note) for note in notes)
        for start, width, gain in paper:
            if start <= t < start + width:
                progress = (t - start) / width
                value += gain * noise * math.sin(math.pi * progress) ** 1.7
        samples.extend(struct.pack("<h", round(max(-.96, min(.96, value)) * 32767)))
    with wave.open(str(ROOT / f"{name}.wav"), "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        f.writeframes(samples)


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    make("deal", .085, [(0, .036, 176, 73, .17)], [(0, .078, .38)])
    make("flip", .12, [(.043, .061, 460, 161, .16)], [(0, .059, .42)])
    make("discard", .19, [(.11, .065, 135, 79, .15)], [(0, .152, .31), (.102, .057, .18)])
    make("bet", .105, [(0, .095, 1035, 820, .3), (.019, .062, 1710, 1290, .18)])
    make("payout", .235, [(i * .043, .095, n, n * .85, .27)
                           for i, n in enumerate((1070, 1370, 1690, 1360))])
    make("win", .33, [(0, .19, 392), (.075, .21, 494), (.153, .167, 588)])
    make("blackjack", .49, [(.064 * i, .24, n, n, .25)
                              for i, n in enumerate((392, 494, 588, 784, 988))])
    make("bust", .31, [(0, .27, 166, 49, .50), (.04, .16, 93, 48, .20)],
         [(0, .074, .27)])
    make("lose", .24, [(0, .17, 294, 226), (.066, .162, 201, 146, .23)])
    make("push", .15, [(0, .13, 349, 338, .26), (.023, .113, 523, 518, .19)])
    make("pulseOpen", .30, [(0, .25, 240, 360, .23), (.055, .23, 485, 635, .18)])
    make("correct", .24, [(0, .12, 523), (.058, .167, 784)])
    make("wrong", .20, [(0, .14, 294, 228), (.034, .15, 311, 241, .19)])
    make("streakUp", .36, [(i * .067, .14, n, n, .27)
                            for i, n in enumerate((659, 784, 988, 1319))])
    make("reshuffle", .44, [(.32, .105, 149, 61, .28)],
         [(i * .041, .072, .31) for i in range(8)])
