# Schuhe für die Leute am Strand, für jede Figur genau über ihren Fuß gebaut (nichts sticht durch):
#   sneaker_FIGUR   Turnschuh mit Sohle, Zunge, Schnürsenkeln, Futter und kurzer Socke
#   schlappe_FIGUR  Badeschlappen: Fußbett und breiter Riemen, Zehen frei
#   …_fern          dasselbe grob für die Entfernung
# Aufruf (Projektordner):  blender -b --factory-startup --python tools/character/build_schuhe.py -- assets/characters [VORSCHAU-PRÄFIX]   danach --import
# Schreibt schuhe.glb (beide Füße in einem Netz, Modellraum der Figur; UV2 = Gewicht Zehen (ball_x), Unterschenkel (calf/lowerleg), Rest = Fuß) und die Bilder
# schuhe_farbe.jpg, schuhe_relief.jpg (Rot/Grün = Normale, Blau = Akzentfarbe), schuhe_rau.jpg. Anziehen und Farben: scripts/shoes.gd, shaders/schuh.gdshader.
# Neue Figur: in LEUTE eintragen.
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

LEUTE = ["guest_f", "guest_f2", "guest_f3", "guest_f4", "guest_m", "guest_m2", "guest_m3", "guest_m4", "kind_f", "kind_m", "oma", "opa", "operator", "rider", "npc/ava", "npc/flippy"]
W, H = 2048, 1024
# Bereiche im Bild (x, y von oben, Breite, Höhe); die Zeilen bis OBEN färbt der Shader ein
FELD = {"schaft": (0, 0, 2048, 340), "zunge": (0, 350, 300, 150), "riemen": (310, 350, 700, 200), "senkel": (1020, 350, 300, 60), "futter": (1330, 350, 200, 150),
        "sohle": (0, 580, 2048, 90), "profil": (0, 690, 860, 324), "bett": (870, 690, 860, 324), "socke": (1740, 690, 300, 324)}
PX = 2900                              # Pixel je Meter
TOE, SIDE, HEEL = 7, 16, 10            # Spalten rund um den Schuh: Spitze (halb), Seite, Ferse
N = 2 * TOE + 2 * SIDE + HEEL
DICK = .019                            # Sohle unter dem Fuß


# ------------------------------------------------------------------ Bild
def bilder(ziel):
    rng = np.random.default_rng(5)
    f, h, r, mk = np.full((H, W, 3), .5, np.float32), np.zeros((H, W), np.float32), np.full((H, W), .8, np.float32), np.zeros((H, W), np.float32)
    def feld(n):
        x, y, w, hh = FELD[n]
        g = np.mgrid[0:hh, 0:w].astype(np.float32)
        return np.s_[y:y + hh, x:x + w], g[1], g[0], rng.standard_normal((hh, w)).astype(np.float32)
    def naht(d, s):
        """Doppelnaht im Abstand d (Pixel) von einer Kante, s = Lauf entlang"""
        return sum(((np.abs(d - o) < 1.3) & ((s % 11) < 7)).astype(np.float32) for o in (7, 15))
    a, x, y, z = feld("schaft")
    u, v = x / W, y                                                       # v = Pixel ab Sohle
    k = np.minimum(u, 1 - u)                                              # 0 Spitze, .5 Ferse
    masche = .5 + .5 * np.sin(x * .9 + np.pi * ((y // 5) % 2)) * np.sin(y * np.pi / 5)
    f[a], h[a], r[a] = (.86 - .16 * (masche < .3) + .02 * z)[..., None], 1.6 * masche, .92
    lauf = x + y * .4
    kappe = 175 - v - 900 * np.maximum(k - .045, 0) ** 1.0 * 1.35          # > 0 in der Zehenkappe
    ferse = np.minimum((k - .405) * W - 26 * np.sin(v * .012), 235 - v)
    rand = 46 + 14 * np.cos(u * 4 * np.pi) - v                            # Rand über der Sohle
    for d in (kappe, ferse, rand):
        t = d > 0
        f[a][t], r[a][t], h[a][t] = .80, .55, (2.5 + .25 * z)[t]
        h[a] += 2.5 * np.exp(-((d - 1) / 2.0) ** 2) * 0
        n = naht(d, lauf) * t
        f[a] = np.where(n[..., None] > 0, .97, f[a]); h[a] += 1.2 * n
        kante = np.abs(d) < 2.2
        f[a][kante] *= .55
    q = k * W                                                              # ein geschwungenes Feld an der Seite (bewusst keine Streifen: fremde Marken)
    d = np.minimum(26 + .10 * (q - 330) - np.abs(v - 92 - 52 * np.sin((q - 330) / 500 * np.pi * .5)), np.minimum(q - 330, 860 - q))
    t = (d > 0) & (ferse < 0)
    f[a][t], mk[a][t], r[a][t], h[a][t] = .90, 1, .5, 3.0
    n = (np.abs(d - 6) < 1.1) & ((lauf % 11) < 7) & t
    f[a][n] = .70
    f[a][(np.abs(d) < 1.6) & (ferse < 0)] *= .7
    lasche = (k > .485) & (v > 90)
    mk[a][lasche], f[a][lasche], r[a][lasche] = 1, .9, .6
    a, x, y, z = feld("zunge")
    f[a], h[a], r[a] = (.80 + .03 * z + .05 * np.sin(x * 1.2) * np.sin(y * 1.2))[..., None], 1.0 * np.sin(x * 1.2) * np.sin(y * 1.2), .95
    for sy in (18, 132):                                                  # Ösenleiste mit Ösen
        t = np.abs(y - sy) < 17
        f[a][t], r[a][t], h[a][t] = .74, .5, 2.5
        for q in range(6):
            d = np.hypot(x - 25 - q * 50, y - sy)
            f[a][d < 9] = .95; r[a][d < 9] = .25; f[a][d < 5] = .06
    a, x, y, z = feld("riemen")
    f[a], h[a], r[a] = (.86 + .02 * z)[..., None], .35 * z, .55
    t = np.abs(np.abs(y - 100) - 86) < 2
    h[a] -= 3 * t; f[a][t] *= .7
    t = np.abs(y - 100) < 34                                               # ein breites Band
    mk[a][t], f[a][t], h[a][t] = 1, .92, 2.0
    a, x, y, z = feld("senkel")
    q = np.sin((x + y * 2) * .8) * np.sin((x - y * 2) * .8)
    f[a], h[a], r[a] = (.90 + .08 * q)[..., None], 1.5 * q, .9
    a, x, y, z = feld("futter")
    f[a], h[a], r[a] = (.20 + .02 * z)[..., None], .5 * z, .97
    a, x, y, z = feld("sohle")
    f[a], h[a], r[a] = (.90 + .015 * z)[..., None] * np.array([1, .985, .95]), .2 * z, .6
    rille = (np.abs(y - 26) < 1.6) | (np.abs(y - 62) < 1.6)
    h[a] -= 3 * rille; f[a][rille] *= .75
    t = (y > 68) & ((x % 26) < 5)
    h[a] -= 3 * t; f[a][t] *= .7
    f[a] *= (1 - .22 * np.clip((y - 55) / 35, 0, 1) * (.8 + .2 * z))[..., None]              # unten sandig
    a, x, y, z = feld("profil")
    rippe = np.abs(((x + 14 * np.abs(((y % 40) - 20) / 10)) % 22) - 11) < 4
    f[a], h[a], r[a] = (.46 - .2 * rippe + .02 * z)[..., None], -4.0 * rippe, .85
    a, x, y, z = feld("bett")
    n = np.sin(x * .55) * np.sin(y * .55)
    f[a], h[a], r[a] = (.17 + .03 * n + .01 * z)[..., None], 1.4 * np.maximum(n, 0), .85
    a, x, y, z = feld("socke")
    n = np.sin(x * np.pi / 4)
    f[a], h[a], r[a] = (.90 + .05 * n + .02 * z)[..., None], 1.2 * n + .3 * z, .97
    gx, gy = np.gradient(h, axis=1), np.gradient(h, axis=0)
    nn = np.dstack([-gx * .5, gy * .5, np.ones_like(h)])
    nn = nn / np.linalg.norm(nn, axis=2, keepdims=True) * .5 + .5
    nn[..., 2] = mk
    out = []
    for n, b, farbig in (("schuhe_farbe", f, True), ("schuhe_relief", nn, False), ("schuhe_rau", np.repeat(r[..., None], 3, 2), False)):
        im = bpy.data.images.new(n, W, H, alpha=False)
        im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
        p = np.ones((H, W, 4), np.float32)
        p[..., :3] = np.clip(b[::-1], 0, 1)
        im.pixels.foreach_set(p.ravel())
        bpy.context.scene.render.image_settings.quality = 93
        im.file_format, im.filepath_raw = "JPEG", os.path.join(ziel, n + ".jpg")
        im.save()
        out.append(im)
    return out


# ------------------------------------------------------------------ Fuß
class Fuss:
    """Abstandsfeld um einen Fuß (geglättet: die Zehen werden eine Form) und die Leiste daraus"""
    def __init__(s, V, P, gew, sx):
        s.sx = sx
        nah = [p for p in P if all(V[i][0] * sx > 0 and V[i][2] < .22 for i in p)]
        bv = BVHTree.FromPolygons([Vector(v) for v in V], nah)
        ids = sorted({i for p in nah for i in p})
        co = V[ids]
        ball, calf = gew["ball"][ids], gew["calf"][ids]
        fuss = co[co[:, 2] < .07]
        s.z0 = fuss[:, 2].min()
        lo, hi = fuss.min(0) - .03, fuss.max(0) + .03
        lo[2], hi[2] = s.z0 - .02, s.z0 + .165
        s.h, s.lo = .003, lo
        n = np.ceil((hi - lo) / s.h).astype(int) + 1
        d = np.empty(n, np.float32)
        for i in range(n[0]):
            for j in range(n[1]):
                for k in range(n[2]):
                    p = Vector((lo[0] + i * s.h, lo[1] + j * s.h, lo[2] + k * s.h))
                    q, nn, _f, e = bv.find_nearest(p)
                    d[i, j, k] = math.copysign(e, (p - q).dot(nn))
        def weich(a, sig):
            m = int(sig * 2.5 / s.h) + 1
            w = np.exp(-.5 * (np.arange(-m, m + 1) * s.h / sig) ** 2); w /= w.sum()
            for ax in range(3):
                b = np.pad(a, [(m, m) if i == ax else (0, 0) for i in range(3)], "edge")
                a = sum(g * np.take(b, range(q, q + a.shape[ax]), ax) for q, g in enumerate(w))
            return a
        s.eng, s.leiste = np.minimum(d, weich(d, .003)), np.minimum(d + .001, weich(d, .007))
        ys = np.linspace(fuss[:, 1].min(), fuss[:, 1].max(), 26)
        s.y_spitz, s.y_ferse = ys[0], ys[-1]
        s.lang = ys[-1] - ys[0]
        sohle = co[co[:, 2] < s.z0 + .035]
        s.gb = (ys, np.array([ball[(np.abs(co[:, 1] - y) < .012) & (co[:, 2] < s.z0 + .05)].mean() if ((np.abs(co[:, 1] - y) < .012) & (co[:, 2] < s.z0 + .05)).any() else 0 for y in ys]))
        s.co, s.calf = co, calf
        # Rückgrat: Mitte zwischen Innen- und Außenkante, gerade
        mitte = []
        for y in ys[3:-2]:
            q = sohle[np.abs(sohle[:, 1] - y) < .01][:, 0]
            if len(q):
                mitte.append((y, (q.min() + q.max()) / 2))
        m = np.array(mitte)
        s.fit = np.polyfit(m[:, 0], m[:, 1], 1)
        s.y1, s.y2 = s.y_spitz + .040 * s.lang / .25, s.y_ferse - .031 * s.lang / .25
        ax = np.array([s.fit[0], 1, 0]); s.ax = ax / np.linalg.norm(ax)      # zur Ferse
        s.quer = np.array([s.ax[1], -s.ax[0], 0]) * sx                        # nach außen
        s.S, s.D = [], []
        def p(y): return np.array([np.polyval(s.fit, y), y, s.z0 + .022])
        for i in range(N):                                                    # ab Spitze über außen zur Ferse und innen zurück
            j = i if i <= N // 2 else N - i
            seite = 1 if i <= N // 2 else -1
            if j < TOE:
                w = j / TOE * math.pi / 2
                o, dd = p(s.y1), -s.ax * math.cos(w) + s.quer * seite * math.sin(w)
            elif j <= TOE + SIDE:
                o, dd = p(s.y1 + (s.y2 - s.y1) * (j - TOE) / SIDE), s.quer * seite
            else:
                w = (j - TOE - SIDE) / (HEEL / 2) * math.pi / 2
                o, dd = p(s.y2), s.ax * math.sin(w) + s.quer * seite * math.cos(w)
            s.S.append(o); s.D.append(dd)
        s.S, s.D = np.array(s.S), np.array(s.D)
        s.R = s.umriss(s.leiste, .0045)
        s.R[:3] += [.005, .0045, .003]; s.R[-2:] += [.003, .0045]             # etwas Platz vor den Zehen

    def wert(s, feld, p):
        q = (np.asarray(p) - s.lo) / s.h
        g = np.clip(np.floor(q).astype(int), 0, np.array(feld.shape) - 2)
        t = np.clip(q - g, 0, 1)
        out = 0
        for a in (0, 1):
            for b in (0, 1):
                for c in (0, 1):
                    w = (t[..., 0] if a else 1 - t[..., 0]) * (t[..., 1] if b else 1 - t[..., 1]) * (t[..., 2] if c else 1 - t[..., 2])
                    out = out + w * feld[g[..., 0] + a, g[..., 1] + b, g[..., 2] + c]
        return out

    def treffer(s, feld, o, d, ab):
        """von o in Richtung d bis zum Abstand ab von der Haut"""
        r = np.arange(.004, .17, .001)
        w = s.wert(feld, o + r[:, None] * d) - ab
        i = np.argmax(w > 0)
        if w[i] <= 0:
            return r[-1]
        return r[i] if i == 0 else r[i - 1] + .001 * -w[i - 1] / (w[i] - w[i - 1] + 1e-9)

    def umriss(s, feld, ab):
        R = np.array([max(s.treffer(feld, o + np.array([0, 0, z - .022]), d, ab) for z in (.010, .016, .022, .028, .034)) for o, d in zip(s.S, s.D)])
        for _ in range(3):
            R = np.maximum(R, (np.roll(R, 1) + 2 * R + np.roll(R, -1)) / 4)
        return R

    def ball(s, y):
        return float(np.interp(y, *s.gb))


class Netz:
    def __init__(s):
        s.v, s.f, s.uv, s.g = [], [], [], []

    def p(s, q, ball=0.0, calf=0.0):
        s.v.append(tuple(float(c) for c in q)); s.g.append((ball, calf))
        return len(s.v) - 1

    def fl(s, idx, feld, uv):
        x, y, w, h = FELD[feld]
        s.f.append(tuple(idx))
        s.uv.append([((x + min(max(a, 1), w - 1)) / W, 1 - (y + min(max(b, 1), h - 1)) / H) for a, b in uv])

    def gitter(s, reihen, feld, uv, zu=False):
        """reihen[i][k] = Punktnummern; uv(i, k) in Pixeln"""
        for i in range(len(reihen) - 1):
            n = len(reihen[i])
            for k in range(n if zu else n - 1):
                l = (k + 1) % n
                s.fl([reihen[i][k], reihen[i][l], reihen[i + 1][l], reihen[i + 1][k]], feld, [uv(i, k), uv(i, k + 1), uv(i + 1, k + 1), uv(i + 1, k)])

    def rohr(s, pfad, r, feld, gew, n=6, flach=.5, auf=(0, 0, 1)):
        pfad = [Vector(p) for p in pfad]
        reihen = []
        for i, p in enumerate(pfad):
            t = (pfad[min(i + 1, len(pfad) - 1)] - pfad[max(i - 1, 0)]).normalized()
            b = t.cross(Vector(auf)).normalized()
            c = b.cross(t)
            reihen.append([s.p(p + b * r * math.cos(math.tau * k / n) + c * r * flach * math.sin(math.tau * k / n), *gew(p)) for k in range(n)])
        s.gitter(reihen, feld, lambda i, k: (i * 14 % 280 + 4, k * 9 + 2), True)


def sohle(n, F, R, oben, bett):
    """umlaufende Sohle; oben = Höhe über dem Fußboden, bett = oben geschlossen"""
    def hub(p):                                                            # Spitze leicht hochgezogen, Ferse abgerundet
        t = max(0, (F.y_spitz + .06 - p[1]) / .07)
        return .008 * t * t
    ringe = [(-DICK, -.007), (-DICK + .003, -.001), (-DICK + .010, .0015), (-.004, .001), (oben - .002, .0005), (oben, -.003)]
    reihen = []
    for z, w in ringe:
        q = [F.S[i] * [1, 1, 0] + F.D[i] * (R[i] + w) + np.array([0, 0, F.z0 + z]) for i in range(N)]
        reihen.append([n.p(p + np.array([0, 0, hub(p) * (1 if z < 0 else .5)]), F.ball(p[1])) for p in q])
    hoehe = [90, 82, 60, 30, 8, 2]
    n.gitter(reihen, "sohle", lambda i, k: (k / N * 2046, hoehe[i]), True)
    def plan(i):
        return ((n.v[i][1] - F.y_spitz) * PX + 40, (n.v[i][0] - np.polyval(F.fit, n.v[i][1])) * PX + 162)
    def deckel(ring, z, feld):
        mitte = [n.p(F.S[i] * [1, 1, 0] + np.array([0, 0, F.z0 + z + (hub(F.S[i]) if z < 0 else 0)]), F.ball(F.S[i][1])) for i in range(N)]
        for k in range(N):
            l = (k + 1) % N
            q = [ring[k], ring[l], mitte[l], mitte[k]]
            n.fl(q, feld, [plan(i) for i in q])
    deckel(reihen[0], -DICK, "profil")
    if bett:
        innen = [n.p(np.array(n.v[i]) * [1, 1, 0] - F.D[k] * .003 + np.array([0, 0, F.z0 - .0008]), n.g[i][0]) for k, i in enumerate(reihen[-1])]
        for k in range(N):
            l = (k + 1) % N
            q = [reihen[-1][k], reihen[-1][l], innen[l], innen[k]]
            n.fl(q, "bett", [plan(i) for i in q])
        deckel(innen, -.0008, "bett")


def turnschuh(n, F):
    L = F.lang / .25
    auf_v = F.y_spitz + .50 * F.lang                                       # hier endet die Schnürung, dahinter ist die Öffnung
    auf_h = F.y2
    gw = lambda p: (F.ball(p[1]), 0.0)
    ab = .0042
    grad = np.radians(np.arange(0, 91, 3))
    firsthoehe = F.S[0][2] + F.treffer(F.leiste, np.array([np.polyval(F.fit, auf_v), auf_v, F.z0 + .022]), np.array([0, 0, 1.]), ab)
    def kragen(y):
        t = min(max((y - auf_v) / (auf_h - auf_v), 0), 1)
        tief = F.z0 + .064 * L
        if t < .55:
            k = (1 - t / .55)
            return tief + (firsthoehe - tief) * k * k * (3 - 2 * k)
        k = (t - .55) / .45
        return tief + .020 * L * k * k * (3 - 2 * k)
    M = 11
    spalten, bogen = [], []
    for i in range(N):
        o, d = F.S[i], F.D[i]
        linie = [o * [1, 1, 0] + d * F.R[i] + np.array([0, 0, F.z0 + z]) for z in (.004, .012)]
        for w in grad:
            r = F.treffer(F.leiste, o, d * math.cos(w) + np.array([0, 0, math.sin(w)]), ab)
            q = o + (d * math.cos(w) + np.array([0, 0, math.sin(w)])) * r
            if w < .5:                                                     # unten senkrechte Wand auf der Sohle
                e = o * [1, 1, 0] + d * F.R[i] + np.array([0, 0, max(q[2], F.z0 + .014)])
                q = e * (1 - w / .5) + q * (w / .5)
            if q[2] <= linie[-1][2] and w < 1:
                continue
            linie.append(q)
        linie = np.array(linie)
        if o[1] > auf_v:                                                   # Öffnung: am Kragen abschneiden
            z = kragen(o[1] + (d @ F.ax) * .0)
            k = np.argmax(linie[:, 2] > z)
            if linie[k][2] > z:
                a, b = linie[k - 1], linie[k]
                linie = np.vstack([linie[:k], a + (b - a) * (z - a[2]) / (b[2] - a[2])])
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(linie, axis=0), axis=1))])
        t = np.linspace(0, s[-1], M)
        spalten.append(np.array([np.interp(t, s, linie[:, c]) for c in range(3)]).T); bogen.append(t)
    sp = np.array(spalten)
    for _ in range(2):                                                     # rundum glätten
        g = (np.roll(sp, 1, 0) + 2 * sp + np.roll(sp, -1, 0)) / 4
        sp[:, 1:] = g[:, 1:]
    nr = [[n.p(sp[i][j], *gw(sp[i][j])) for i in range(N)] for j in range(M)]
    n.gitter(nr, "schaft", lambda j, k: (k / N * 2046, bogen[k % N][j] * PX), True)
    # gepolsterter Kragen: nach innen gerollt und als Futter hinunter
    offen = [i for i in range(N) if F.S[i][1] > auf_v]
    vor = [nr[-1][i] for i in offen]
    for tief, rein, feld in ((-.0015, .0035, "futter"), (.004, .0050, "futter"), (.022, .0045, "futter")):
        ring = []
        for i in offen:
            q = sp[i][-1].copy()
            q -= F.D[i] * rein; q[2] -= tief
            ring.append(n.p(q, *gw(q)))
        n.gitter([vor, ring], feld, lambda j, k: (k * 5 % 190 + 4, 10 + j * 30))
        vor = ring
    # Zunge mit Ösenleisten, Senkel
    def auf(y, x, mehr):
        """Punkt auf dem Rist: x = Bogen nach außen (m)"""
        o = np.array([np.polyval(F.fit, y), y, F.z0 + .022])
        top = F.treffer(F.leiste, o, np.array([0, 0, 1.]), ab)
        w = x / max(top, .03)
        d = F.quer * math.sin(w) + np.array([0, 0, math.cos(w)])
        return o + d * (F.treffer(F.leiste, o, d, ab) + mehr)
    ya, yb = F.y_spitz + .27 * F.lang, auf_v + .012
    br = lambda t: .0125 + .006 * t
    reihen = []
    for j in range(9):
        t = j / 8
        y = ya + (yb - ya) * t
        reihen.append([(lambda q: n.p(q, *gw(q)))(auf(min(y, auf_v - .001), x * br(t) * L, .0022 * (1 - abs(x) ** 6) + (.010 * t if y > auf_v else 0)) + np.array([0, max(0, y - auf_v), max(0, y - auf_v) * .9])) for x in np.linspace(-1, 1, 9)])
    n.gitter(reihen, "zunge", lambda j, k: (j / 8 * 298, k / 8 * 149))
    ys = [ya + (auf_v - ya) * (.10 + .80 * q / 4) for q in range(5)]
    for q, y in enumerate(ys):
        t = (y - ya) / (yb - ya)
        b = br(t) * L * .84
        n.rohr([auf(y, x * b, .0042 if abs(x) < .95 else .001) for x in np.linspace(-1, 1, 9)], .0032, "senkel", gw)
        if q < 4:                                                          # Kreuz darunter
            for r in (-1, 1):
                n.rohr([auf(y + (ys[q + 1] - y) * u, r * (1 - 2 * u) * b * .95, .0030) for u in np.linspace(0, 1, 7)], .0028, "senkel", gw)
    y = ys[-1]
    for r in (-1, 1):                                                      # Schleife
        n.rohr([auf(y, r * a * L, .006 + b) for a, b in ((0, .001), (.008, .006), (.017, .005), (.021, .001), (.015, -.001), (.006, .000), (0, .001))], .0025, "senkel", gw)
        n.rohr([auf(y - c, r * a * L, .005) for a, c in ((0, 0), (.007, .006), (.013, .015), (.016, .024))], .0025, "senkel", gw)
    n.rohr([auf(y, a * L, .0075) for a in (-.004, 0, .004)], .0042, "senkel", gw, flach=.8)
    # Socke: liegt am Knöchel an
    reihen = []
    for j in range(8):
        t = j / 7
        o = np.array([np.polyval(F.fit, F.y2 - .010 * L), F.y2 - .010 * L, 0])
        w = math.tau * np.arange(24) / 24
        dirs = [F.quer * math.cos(a) + F.ax * math.sin(a) for a in w]
        hoch = [F.z0 + (.034 + .064 * t + .028 * max(0, -math.sin(a)) ** 1.5) * L for a in w]      # vorne höher: über den Spann
        R = np.array([min(F.treffer(F.eng, o + np.array([0, 0, z]), d, .0032), .085) for z, d in zip(hoch, dirs)])
        for _ in range(2):
            R = np.maximum(R, (np.roll(R, 1) + 2 * R + np.roll(R, -1)) / 4)
        innen = np.array([F.treffer(F.leiste, o + np.array([0, 0, z]), d, ab) - .0022 for z, d in zip(hoch, dirs)])      # im Schuh bleibt sie drin
        zu = np.clip((np.array([kragen(min(o[1] + d[1] * rr, auf_h)) for d, rr in zip(dirs, R)]) + .004 - hoch) / .006, 0, 1)
        R = R * (1 - zu) + np.minimum(R, innen) * zu
        ring = []
        for z, d, rr in zip(hoch, dirs, R):
            q = o + np.array([0, 0, z]) + d * (rr - (.0022 if j == 7 else 0))
            e = np.argsort(((F.co - q) ** 2).sum(1))[:4]
            ring.append(n.p(q, 0.0, float(F.calf[e].mean())))
        reihen.append(ring)
    n.gitter(reihen, "socke", lambda j, k: (k * 12, 8 + j * 25), True)
    sohle(n, F, F.R, .008, False)


def schlappe(n, F):
    gw = lambda p: (F.ball(p[1]), 0.0)
    R = F.umriss(F.leiste, .006)
    sohle(n, F, R, .004, True)
    K = 21
    oben, unten = [], []
    J = 9
    for j in range(J):
        t = j / (J - 1)
        y = F.y_spitz + (.245 + .30 * t) * F.lang
        o = np.array([np.polyval(F.fit, y), y, F.z0 + .018])
        a, b = [], []
        for k in range(K):
            c = -1 + 2 * k / (K - 1)
            w = c * math.radians(103)
            d = F.quer * math.sin(w) + np.array([0, 0, math.cos(w)])
            schr = np.array([0, 1, 0]) * (.012 * abs(c) ** 2 * (1 - 2 * t) * -1)          # Seiten breiter als oben
            oo = o + schr
            r = F.treffer(F.leiste, oo, d, .0022)
            q = oo + d * r
            if abs(c) > .80:                                               # zur Sohle hin senkrecht hinunter
                rr = np.interp(oo[1], *zip(*sorted((F.S[i][1], R[i]) for i in range(N) if (F.D[i] @ F.quer) * math.copysign(1, c) > .99)))
                e = np.array([oo[0], oo[1], 0]) + F.quer * math.copysign(rr - .001, c) + np.array([0, 0, max(q[2], F.z0)])
                g = min((abs(c) - .80) / .14, 1)
                q = q * (1 - g) + e * g
            a.append(q + d * (.0036 if 0 < j < J - 1 else .0018)); b.append(q)
        oben.append([n.p(q, *gw(q)) for q in a]); unten.append([n.p(q, *gw(q)) for q in b])
    n.gitter(oben, "riemen", lambda j, k: (k / (K - 1) * 698, 6 + j / (J - 1) * 188))
    n.gitter(unten, "futter", lambda j, k: (k * 9, j * 16))
    for j in (0, J - 1):
        n.gitter([oben[j], unten[j]], "riemen", lambda i, k: (k / (K - 1) * 698, 2 + i * 3))


def figur(ordner, name):
    vorher = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ordner, name + ".glb"))
    neu = [o for o in bpy.data.objects if o not in vorher]
    netze = [o for o in neu if o.type == "MESH" and any(g.name == "foot_l" for g in o.vertex_groups)]
    def fusspunkte(o):
        return sum(1 for v in o.data.vertices if (o.matrix_world @ v.co).z < .05)
    b = max(netze, key=fusspunkte)
    gn = {g.index: g.name for g in b.vertex_groups}
    V = np.array([b.matrix_world @ v.co for v in b.data.vertices])
    gew = {k: np.zeros(len(V)) for k in ("ball", "calf")}
    for v in b.data.vertices:
        for g in v.groups:
            m = gn[g.group]
            if m.startswith("ball_"):
                gew["ball"][v.index] += g.weight
            elif m.startswith(("calf", "lowerleg")):
                gew["calf"][v.index] += g.weight
    P = [tuple(p.vertices) for p in b.data.polygons]
    fuesse = [Fuss(V, P, gew, sx) for sx in (1, -1)]
    for o in neu:
        bpy.data.objects.remove(o)
    print("SCHUHE", name, b.name if False else "", "Fuß %.3f m, tiefster Punkt %.4f" % (fuesse[0].lang, fuesse[0].z0), "Zehen", [round(float(v), 2) for v in fuesse[0].gb[1][::5]])
    return fuesse


def bauen(name, art, fuesse):
    n = Netz()
    for F in fuesse:
        (turnschuh if art == "sneaker" else schlappe)(n, F)
    me = bpy.data.meshes.new(art + "_" + name.split("/")[-1])
    me.from_pydata(n.v, [], n.f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for f in n.uv for p in f for c in p])
    me.uv_layers.new(name="Gewicht").data.foreach_set("uv", [c for p in n.f for i in p for c in (n.g[i][0], 1 - n.g[i][1])])     # glTF dreht v um
    me.polygons.foreach_set("use_smooth", [True] * len(n.f))
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def vorschau(pre, obs, im, ordner):
    s = bpy.context.scene
    m = bpy.data.materials.new("s"); m.use_nodes = True
    nt = m.node_tree; b = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED")
    for i, ziel in ((im[0], "Base Color"), (im[2], "Roughness")):
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = i
        nt.links.new(t.outputs[0], b.inputs[ziel])
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, -DICK))
    li = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); li.data.energy = 3; li.rotation_euler = (.7, .3, .4); s.collection.objects.link(li)
    w = bpy.data.worlds.new("w"); w.use_nodes = True; next(x for x in w.node_tree.nodes if x.type == "BACKGROUND").inputs[0].default_value = (.5, .6, .7, 1); s.world = w
    cam = bpy.data.objects.new("k", bpy.data.cameras.new("k")); s.collection.objects.link(cam); s.camera = cam
    try:
        s.render.engine = "CYCLES"
    except TypeError:
        pass
    s.cycles.samples, s.cycles.use_denoising = 16, True
    s.render.resolution_x, s.render.resolution_y = 900, 640
    for k, (n, wer, von) in enumerate((("sneaker_guest_m", "guest_m", (.75, -.75, .5)), ("schlappe_guest_f", "guest_f", (.6, -.75, .55)), ("sneaker_guest_f", "guest_f", (-.8, .35, .35)))):
        vor = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(ordner, wer + ".glb"))
        for o in obs:
            o.hide_render = o.name != n
            if not o.hide_render:
                o.data.materials.clear(); o.data.materials.append(m)
        cam.location = von; cam.data.lens = 70
        cam.rotation_euler = (Vector((0, -.03, .04)) - Vector(von)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = f"{pre}{k}.png"
        bpy.ops.render.render(write_still=True)
        for o in [o for o in bpy.data.objects if o not in vor]:
            bpy.data.objects.remove(o)


def main():
    arg = sys.argv[sys.argv.index("--") + 1:]
    ordner = os.path.abspath(arg[0])
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    im = bilder(ordner)
    obs = []
    for name in (os.environ.get("NUR", "").split(",") if os.environ.get("NUR") else LEUTE):
        fuesse = figur(ordner, name)
        for art in ("sneaker", "schlappe"):
            o = bauen(name, art, fuesse)
            obs.append(o)
            f = o.copy(); f.data = o.data.copy(); f.name = o.name + "_fern"      # grobes Netz ab ein paar Metern
            bpy.context.scene.collection.objects.link(f)
            f.modifiers.new("d", "DECIMATE").ratio = .13 if art == "sneaker" else .25
            f.data = bpy.data.meshes.new_from_object(f.evaluated_get(bpy.context.evaluated_depsgraph_get())); f.modifiers.clear(); f.data.name = f.name
            obs.append(f)
    print("Dreiecke", *[(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in obs[:4]])
    if not os.environ.get("NUR"):
        for o in bpy.data.objects:
            o.select_set(o in obs)
        bpy.ops.export_scene.gltf(filepath=os.path.join(ordner, "schuhe.glb"), export_format="GLB", use_selection=True, export_yup=True, export_materials="NONE", export_animations=False)
    if len(arg) > 1:
        vorschau(os.path.abspath(arg[1]), obs, im, ordner)


if __name__ == "__main__":
    main()
