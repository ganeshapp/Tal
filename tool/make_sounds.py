#!/usr/bin/env python3
"""Synthesizes Tal's own result and puzzle sounds. Original work, no samples.

The move, capture and low-time sounds are Enigmahack's AGPL "sfx" set from
Lichess; see assets/licenses/sounds.txt.
"""
import math, pathlib, struct, wave
RATE = 44100
OUT = pathlib.Path(__file__).resolve().parents[1] / 'assets/sounds'

def tone(freq, start, length, volume, partials=((1, 1), (2, .35), (3, .12)), attack=.004, decay=5):
    def sample(t):
        t -= start
        if t < 0 or t > length:
            return 0
        shape = min(1, t / attack) * math.exp(-decay * t / length) * min(1, (length - t) / .02)
        return volume * shape * sum(a * math.sin(2 * math.pi * freq * n * t) for n, a in partials)
    return sample

def write(name, voices, length):
    samples = [sum(v(i / RATE) for v in voices) for i in range(int(RATE * length))]
    peak = max(abs(s) for s in samples)
    level = LEVELS[name] / peak
    with wave.open(str(OUT / f'{name}.wav'), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes(b''.join(struct.pack('<h', int(s * level * 32767)) for s in samples))

LEVELS = {'right': .34, 'wrong': .42, 'win': .40, 'lose': .36, 'draw': .34}
C5, D5, E5, G5, C6, E6 = 523.25, 587.33, 659.25, 783.99, 1046.5, 1318.5
G4, EB4, C4, A4 = 392.0, 311.13, 261.63, 440.0
write('right', [tone(G5, 0, .16, .8), tone(C6, .07, .3, 1)], .38)
dull = ((1, 1), (1.5, .4), (2.02, .25))
write('wrong', [tone(155, 0, .16, 1, dull, decay=4), tone(116, .1, .26, 1, dull, decay=4)], .38)
write('win', [tone(C5, 0, .4, .7), tone(E5, .11, .4, .7), tone(G5, .22, .45, .8), tone(C6, .33, .8, 1), tone(E6, .33, .8, .35)], 1.15)
write('lose', [tone(G4, 0, .4, .8), tone(EB4, .16, .45, .85), tone(C4, .34, .8, 1)], 1.15)
write('draw', [tone(A4, 0, .35, .8), tone(A4, .18, .5, .7)], .7)
