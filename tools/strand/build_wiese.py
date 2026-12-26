# Erzeugt assets/geo/wiese.jpg: Bodentextur für gemaltes Gras und gemalte Erde (tools/strand/boden.py), 4 m Kachel.
#   blender -b --factory-startup --python tools/strand/build_wiese.py
# r = Helligkeit Gras (Halme), g = Helligkeit Erde (Krümel, kleine Steine), b = trocken/gelblich. Farben im Shader.
import os

import bpy
import numpy as np

N = 1024
rng = np.random.default_rng(12)


def rausch(n):
    g = rng.random((n, n))
    p = np.arange(N) / N * n
    i = p.astype(int)
    f = p - i
    f = f * f * (3 - 2 * f)
    j = (i + 1) % n
    u, v = f[:, None], f[None]
    return (g[i][:, i] * (1 - v) + g[i][:, j] * v) * (1 - u) + (g[j][:, i] * (1 - v) + g[j][:, j] * v) * u


gras = 0.22 + 0.16 * rausch(14) + 0.1 * rausch(90)
trocken = 0.6 * rausch(5) + 0.4 * rausch(17)
M = 60000                                                      # Halme, kurze helle Striche übereinander
x, y, w = rng.random(M) * N, rng.random(M) * N, rng.random(M) * np.pi * 2
lang, hell = rng.uniform(9, 26, M), rng.uniform(0.35, 1.0, M) ** 1.3
halm_t = np.where(rng.random(M) < 0.16, 0.9, 0.0)
for s in np.linspace(0, 1, 27):
    px, py = (x + np.cos(w) * lang * s).astype(int) % N, (y + np.sin(w) * lang * s).astype(int) % N
    gras[py, px] = np.maximum(gras[py, px] * 0.55, hell * (0.45 + 0.55 * s))
    trocken[py, px] = trocken[py, px] * 0.75 + halm_t * 0.25
erde = 0.3 + 0.25 * rausch(9) + 0.2 * rausch(48) + 0.2 * rausch(190) + 0.12 * (rng.random((N, N)) - 0.5)
yy, xx = np.mgrid[-9:10, -9:10]
for _ in range(900):                                           # Steinchen und Krümel
    r, cx, cy, h = rng.uniform(1.5, 7), rng.integers(N), rng.integers(N), rng.uniform(0.5, 0.95)
    m = np.hypot(xx, yy * rng.uniform(0.8, 1.4)) < r
    erde[(cy + yy[m]) % N, (cx + xx[m]) % N] = h - 0.03 * (yy[m] + r)
a = np.ones((N, N, 4), np.float32)
for k, c in enumerate((gras, erde, trocken)):
    c = np.clip(c, 0, 1)
    c = (c + np.roll(c, 1, 0) + np.roll(c, 1, 1) + np.roll(c, (1, 1), (0, 1))) / 4
    a[..., k] = np.clip(0.5 + (c - c.mean()) * 1.25, 0, 1)
im = bpy.data.images.new("wiese", N, N)
im.pixels.foreach_set(a.ravel())
im.filepath_raw = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "geo", "wiese.jpg")
im.file_format = "JPEG"
im.save(quality=88)
print("WIESE", a[..., :3].mean((0, 1)), a[..., :3].std((0, 1)))
