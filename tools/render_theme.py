"""The Crossing at Dawn. Original Bellwater title cue, 6/8 in D Dorian.
Optional offline renderer. Run with Python and NumPy. No sample libraries.
"""
from pathlib import Path
import wave
import numpy as np

rate = 32000
beat = 0.25
bar = 6 * beat
size = int(24 * bar * rate)
mix = np.zeros((size, 2))
rng = np.random.default_rng(785)

# Roots, fifths, thirds and upper open-string colours.
changes = {
    "d": [38, 45, 53, 57, 62], "c": [36, 43, 52, 55, 62],
    "g": [43, 50, 59, 62, 64], "f": [41, 48, 57, 60, 65],
    "a": [45, 52, 60, 64, 67], "e": [40, 47, 55, 59, 64],
}
harmony = "ddcgdafc" + "dgcafdge" + "fgcadgcd"
phrases = [
    [], [(3, 69, 2), (5, 72, 1)], [(0, 76, 3), (3, 74, 2), (5, 72, 1)],
    [(0, 71, 4), (4, 67, 2)], [(0, 69, 2), (2, 65, 1), (3, 62, 3)],
    [(1, 64, 2), (3, 67, 1), (4, 69, 2)], [(0, 72, 4), (4, 69, 2)], [(0, 67, 5)],
    [(0, 65, 3), (3, 69, 1), (4, 72, 2)], [(0, 74, 3), (3, 71, 3)],
    [(0, 72, 2), (2, 74, 1), (3, 76, 3)], [(0, 79, 2), (2, 76, 1), (3, 72, 3)],
    [(0, 77, 4), (4, 76, 1), (5, 72, 1)], [(0, 74, 5)],
    [(0, 71, 2), (2, 69, 1), (3, 67, 2), (5, 62, 1)], [(0, 64, 4)],
    [(1, 69, 2), (3, 72, 2), (5, 77, 1)], [(0, 76, 3), (3, 74, 3)],
    [(0, 72, 4), (4, 67, 2)], [(0, 69, 5)],
    [(0, 65, 2), (2, 64, 1), (3, 62, 3)], [(0, 67, 3), (3, 71, 2), (5, 69, 1)],
    [(0, 67, 2), (2, 64, 1), (3, 60, 2), (5, 64, 1)], [(0, 62, 5)],
]


def play(start, midi, length, part, gain, pan):
    t = np.arange(int((length + 0.24) * rate)) / rate
    p = np.pi * 2 * t * 440 * 2 ** ((midi - 69) / 12)
    s = np.sin
    if part == "reed":
        p += 0.14 * s(t * 32) * np.minimum(1, t * 4)
        sound = s(p) + 0.18 * s(2*p) + 0.064 * s(3*p) + 0.009 * rng.normal(size=len(t))
        env = (1 - np.exp(-32*t)) * (1 + 0.037 * s(t*29)) * np.exp(-13*np.maximum(t-length+0.055, 0))
    elif part == "bow":
        sound = s(p) + 0.61 * s(2*p) + 0.22 * s(3.001*p) + 0.09 * s(4*p)
        env = (1 - np.exp(-7*t)) * np.exp(-6*np.maximum(t-length+0.25, 0))
    elif part == "chime":
        sound = s(p) + 0.24*s(p*2.006) + 0.095*s(p*3.18)
        env = (1 - np.exp(-70*t)) * np.exp(-1.7*t)
    else:
        sound = s(p) + (0.61*s(2.001*p) + 0.26*s(3.005*p) + 0.16*s(5*p))*np.exp(-6*t)
        env = (1 - np.exp(-280*t)) * np.exp(-3.2*t)
    signal = gain * sound * env * np.minimum(1, (t[-1] - t) * 18)
    ix = (np.arange(len(t)) + round(start*rate)) % size
    mix[ix] += signal[:, None] * np.sqrt([1-pan, pan])


for i, chord in enumerate(harmony):
    notes = changes[chord]
    base = i * bar
    play(base, notes[0], bar, "bow", 0.18, 0.54)
    play(base + 0.022, notes[1], bar, "bow", 0.064, 0.37)
    pattern = [1, 3, 2, 4, 3, 2] if i % 2 == 0 else [1, 2, 3, 2, 4, 3]
    for j, index in enumerate(pattern):
        if i % 4 == 3 and j >= 4:
            continue
        play(base + j*beat + rng.uniform(0, 0.016), notes[index] + 12, 1.8, "harp",
             0.205 if j in (0, 3) else 0.132, 0.25 + 0.05*j)
    if i in [0, 4, 8, 12, 16, 20, 23]:
        play(base + 0.015, notes[3] + 24, 3.0, "chime", 0.102, 0.76)
    for pos, pitch, duration in phrases[i]:
        play(base + beat*pos + 0.017, pitch, beat*duration, "reed", 0.216, 0.61)
dry = mix.copy()
for delay, level in [(0.047, 0.13), (0.082, 0.12), (0.176, 0.10), (0.377, 0.078), (0.752, 0.056)]:
    mix += np.roll(dry[:, ::-1], round(rate * delay), axis=0) * level
pcm = (mix / np.max(np.abs(mix)) * 23500).astype("<i2")
target = Path(__file__).resolve().parents[1] / "client" / "assets" / "music" / "crossing.wav"
target.parent.mkdir(parents=True, exist_ok=True)
with wave.open(str(target), "wb") as stream:
    stream.setparams((2, 2, rate, 0, "NONE", "NONE"))
    stream.writeframes(pcm.tobytes())
print("36 seconds, stereo at 32 kHz. Peak", np.abs(pcm).max(), "RMS", round(np.sqrt(np.mean(pcm.astype(float)**2))))
