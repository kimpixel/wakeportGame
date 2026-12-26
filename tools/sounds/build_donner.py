# Mischt die Donner des Gewitters (assets/sounds/donner) aus sechs erzeugten Rohaufnahmen
# (ElevenLabs Sound Effects v3 über fal: s1–s3 nahe Einschläge, s4–s6 fernere Donner; Rohdaten nicht im Git):
# Knall + Druckwelle + langes Grollen übereinander, Stille vorne weg, leises Grollen angehoben.
# Aufruf: blender -b --factory-startup --python tools/sounds/build_donner.py -- ORDNER_ROHDATEN assets/sounds/donner
import sys
import aud
import numpy as np

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
R = 44100


def raw(n):
    m = aud.Sound(f"{src}/s{n}.mp3").data().mean(axis=1)
    on = int(np.argmax(np.abs(m) > 0.12 * np.abs(m).max()))
    m = m[max(on - 60, 0):]                      # Einsatz sofort (nah kommen Blitz und Knall zusammen)
    return m / np.abs(m).max()


def low(x, fc):                                  # weicher Tiefpass im Frequenzraum
    F = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / R)
    return np.fft.irfft(F / (1.0 + (f / fc) ** 4), len(x))


def lift(x, amount):                             # leise Stellen anheben (langes Grollen statt Stille)
    n = int(R * 0.25)
    env = np.sqrt(np.convolve(x * x, np.ones(n) / n, "same")) + 1e-4
    return x * np.minimum((env.max() / env) ** amount, 12.0)


def sub(dur=1.6):                                # Druckwelle: Rauschen unter 70 Hz, schlägt ein und verebbt
    t = np.arange(int(dur * R)) / R
    n = low(np.random.default_rng(3).standard_normal(len(t)), 70.0)
    return n / np.abs(n).max() * np.minimum(t / 0.02, 1.0) * np.exp(-t / 0.4)


def mix(name, dur, parts, drive):
    x = np.zeros(int(dur * R))
    for sig, at, gain in parts:
        a = int(at * R)
        n = min(len(sig), len(x) - a)
        x[a:a + n] += sig[:n] * gain
    x = np.tanh(x * drive)
    t = np.arange(len(x)) / R
    x *= np.clip((dur - t) / 2.5, 0.0, 1.0) ** 1.5
    x *= 0.95 / np.abs(x).max()
    s = aud.Sound.buffer(x.astype(np.float32).reshape(-1, 1), R)
    s.write(f"{out}/{name}.ogg", R, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 112000)
    e = [np.sqrt((x[k:k + R // 2] ** 2).mean()) for k in range(0, len(x), R // 2)]
    print("DONNER", name, " ".join("%d" % (v * 100) for v in e))


s = {k: raw(k) for k in range(1, 7)}
mix("nah_1", 7.5, [(s[1], 0, 1.0), (s[3], 0.04, 0.8), (sub(), 0.03, 0.9), (lift(low(s[5], 700), 0.6), 0.5, 0.45)], 1.5)
mix("nah_2", 7.5, [(s[2], 0, 1.0), (s[1], 0.0, 0.45), (sub(), 0.05, 0.9), (lift(low(s[6], 700), 0.6), 0.6, 0.4)], 1.5)
mix("nah_3", 7.5, [(s[3], 0, 1.0), (s[2], 0.02, 0.6), (sub(), 0.0, 1.0), (lift(low(s[4], 600), 0.5), 0.9, 0.45)], 1.6)
mix("nah_4", 6.5, [(s[4], 0, 0.9), (s[1], 0.03, 0.8), (s[2], 0.35, 0.35), (sub(), 0.03, 0.8), (lift(low(s[5], 600), 0.55), 0.7, 0.35)], 1.5)
mix("fern_1", 8.0, [(s[4], 0, 0.8), (lift(low(s[5], 500), 0.6), 0.4, 0.5)], 1.2)
mix("fern_2", 8.0, [(lift(low(s[6], 900), 0.45), 0, 0.8)], 1.2)
mix("fern_3", 8.0, [(lift(low(s[5], 900), 0.45), 0, 0.8)], 1.2)
