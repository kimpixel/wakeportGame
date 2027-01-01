# Grundteile des Wasserparks auf dem Badesee nebenan (aufblasbare Hindernisse, nach zwei Fotos des Nutzers und dem Hessen-Luftbild).
# Ohne fremde Marken: statt des Herstellers steht SPLASH auf den Teilen. Keine Menschen (Nutzervorgabe).
# Alle Teile: Meter, Ursprung = Mitte auf der Wasserlinie (z = 0, schwimmt), "vorne" = -Y. Maße aus den Fotos geschätzt.
# 1) blender -b --factory-startup --python tools/strand/build_wasserpark.py -- ZIEL.blend
#    ansehen: … -- ansehen ZIEL.blend PRÄFIX vorne|hinten [luft=Luft_50] [TEIL …]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend) -> der ganze Park in Strand_Objekte/Neu_wasserpark
# 3) Export: tools\export_strand.ps1 -Nur wasserpark, danach im Master stempeln()
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

try:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from build_sup import text_maske
except (NameError, ImportError):
    text_maske = None                      # nur in_master() gebraucht

KACHEL = 4.0                               # m je Bild (2048 Pixel = 5,1 Pixel je cm)
PX = 2048
MAT = ["Park_Rot", "Park_Weiss", "Park_Blau", "Park_Deck", "Park_Motiv", "Park_Gelb"]
ROT, WEISS, BLAU, DECK, MOTIV, GELB = range(6)
TON = {ROT: (.80, .15, .085), WEISS: (.90, .90, .885), BLAU: (.055, .175, .46), DECK: (.79, .81, .82), GELB: (.88, .68, .07)}
# Motive: Lage im Bild in m (x, y von oben, Breite, Höhe), Grundfarbe
MOTIVE = {"logo_rot": (0, 0, 1.6, .52, ROT), "logo_blau": (0, .6, 1.6, .52, BLAU), "logo_weiss": (0, 1.2, 1.6, .52, WEISS),
          "wache": (1.7, 0, 1.5, .28, ROT), "kreuz": (1.7, .4, .7, .7, ROT), "pfeil": (2.6, .4, 1.2, .42, WEISS)}
V = Vector


# ------------------------------------------------------------------ Bilder
def rausch(rng, r, h=PX, w=PX, rx=None):
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None]
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * np.exp(-2 * np.pi ** 2 * ((r * fy) ** 2 + ((rx or r) * fx) ** 2))).real
    return (a / a.std()).astype(np.float32)


def bild(name, a, pfad, farbig):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
    p = np.ones((h, w, 4), np.float32)
    p[..., :3] = np.clip(a[::-1], 0, 1)
    im.pixels.foreach_set(p.ravel())
    bpy.context.scene.render.image_settings.quality = 92
    im.file_format, im.filepath_raw = "JPEG", pfad
    im.save()
    im.source = "FILE"
    im.reload()
    im.pack()
    return im


def normalen(hoehe, staerke, kachel=True):
    if kachel:
        dx = (np.roll(hoehe, -1, 1) - np.roll(hoehe, 1, 1)) / 2
        dy = (np.roll(hoehe, -1, 0) - np.roll(hoehe, 1, 0)) / 2
    else:
        dy, dx = np.gradient(hoehe)
    n = np.stack([-dx * staerke, dy * staerke, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5


def bilder(ordner):
    """Plane (Lkw-Planenstoff aus PVC): je Farbe ein Bild, Relief und Rauheit gemeinsam. Schweißnähte quer alle 2 m."""
    rng = np.random.default_rng(11)
    x = (np.arange(PX) + .5) / PX * KACHEL
    naht = np.zeros((PX, PX), np.float32)
    for s in (0., 2., 4.):
        naht += np.clip((.022 - np.abs(x - s)) * PX / KACHEL / 1.5 + .5, 0, 1)[None]
    naht = np.clip(naht, 0, 1)
    rand = np.zeros(PX, np.float32)
    for s in (0., 2., 4.):
        rand += np.exp(-((np.abs(x - s) - .024) / .004) ** 2)
    zug = np.zeros(PX, np.float32)                                     # Fältchen laufen von der Naht weg
    for s in (0., 2., 4.):
        zug += np.exp(-(np.abs(x - s) - .02).clip(0) / .11)
    falten = rausch(rng, 7, rx=60) * zug[None]
    fein, grob, fleck = rausch(rng, .8), rausch(rng, 55), rausch(rng, 120)
    hoehe = 1.6 * naht + falten * .9 + fein * .10 + rausch(rng, 16) * .35
    kratz = np.zeros((PX, PX), np.float32)
    for _ in range(700):
        cy, cx, l, w = rng.integers(0, PX), rng.integers(0, PX), rng.uniform(20, 150), rng.uniform(0, math.tau)
        i = np.arange(int(l))
        kratz[(cy + i * math.sin(w)).astype(int) % PX, (cx + i * math.cos(w)).astype(int) % PX] = rng.uniform(.2, .9)
    schmutz = np.clip(grob * .16 + fleck * .14 + .06, 0, 1) + rand[None] * .55
    rau = np.clip(.34 + fein * .015 + grob * .035 + schmutz * .10 + kratz * .18, .15, .9)
    relief = bild("Park_relief", normalen(hoehe, .55), os.path.join(ordner, "park_relief.jpg"), False)
    rauh = bild("Park_rau", np.repeat(rau[..., None], 3, 2), os.path.join(ordner, "park_rau.jpg"), False)
    def plane(rgb, s=slice(None), t=slice(None)):
        c = np.asarray(rgb, np.float32)
        m = (1 + fein * .008 + fleck * .014)[s, t, None]
        a = c * m
        d = (schmutz[s, t] * .13)[..., None]
        a = a * (1 - d) + np.array((.42, .40, .30), np.float32) * d
        return a * (1 - .05 * kratz[s, t, None]) + kratz[s, t, None] * .05
    aus = {}
    for k in (ROT, WEISS, BLAU, GELB):
        aus[k] = (bild(MAT[k], plane(TON[k]), os.path.join(ordner, MAT[k] + ".jpg"), True), relief, rauh)
    # Trittfläche: Schaumstoffmatte mit geprägten Noppen im Raster, matt
    g = np.mgrid[0:PX, 0:PX].astype(np.float32)
    p = PX / 128
    d = np.hypot((g[0] % p) - p / 2, ((g[1] + (g[0] // p % 2) * p / 2) % p) - p / 2)
    noppe = np.clip((p * .30 - d) / 1.5 + .5, 0, 1)
    fuge = np.zeros((PX, PX), np.float32)
    for q in g:
        fuge = np.maximum(fuge, np.clip(2.2 - np.abs((q + 512) % 1024 - 512), 0, 1))
    a = plane(TON[DECK]) * (1 - .05 * (1 - noppe) - .35 * fuge)[..., None] * (1 - .02 * np.clip(grob, 0, 2))[..., None]
    aus[DECK] = (bild(MAT[DECK], a, os.path.join(ordner, "Park_Deck.jpg"), True),
                 bild("Park_Deck_relief", normalen(noppe * 1.4 - fuge * 3 + fein * .2, .5), os.path.join(ordner, "park_deck_relief.jpg"), False),
                 bild("Park_Deck_rau", np.repeat(np.clip(.72 + fein * .03 + noppe * .05, 0, 1)[..., None], 3, 2), os.path.join(ordner, "park_deck_rau.jpg"), False))
    # Motive
    a = plane(TON[WEISS])
    S = PX / KACHEL
    def leg(m, y, x, rgb):
        t = np.s_[y:y + m.shape[0], x:x + m.shape[1]]
        a[t] = a[t] * (1 - m[..., None]) + np.asarray(rgb, np.float32) * m[..., None]
    for name, (mx, my, mb, mh, grund) in MOTIVE.items():
        x0, y0, b, h = (int(round(q * S)) for q in (mx, my, mb, mh))
        r = 14                                                          # Überstand gegen Ausbluten in den Mip-Stufen
        t = (slice(max(y0 - r, 0), y0 + h + r), slice(max(x0 - r, 0), x0 + b + r))
        a[t] = plane(TON[grund], *t)
        schrift = TON[BLAU] if grund == WEISS else TON[WEISS]
        yy, xx = np.mgrid[0:h, 0:b].astype(np.float32) + .5
        if name.startswith("logo"):                                     # Klecks mit Tropfen, darauf SPLASH
            u, v = xx - b * .5, yy - h * .5
            w = np.arctan2(v, u * .26)
            rad = h * (.31 + .05 * np.sin(w * 7 + 1) + .05 * np.sin(w * 11) + .03 * np.sin(w * 17 + 2))
            leg(np.clip(rad - np.hypot(u * .26, v) + .5, 0, 1), y0, x0, schrift)
            for q, dx, dy in ((5, -.47, -.36), (7, -.45, .38), (6, .46, -.36), (7, .45, .36), (4, .38, -.44), (4, -.36, -.45)):
                leg(np.clip(q - np.hypot(u - dx * b, v - dy * h) + .5, 0, 1), y0, x0, schrift)
            m = text_maske("SPLASH", int(h * .34))
            leg(m, y0 + (h - m.shape[0]) // 2, x0 + (b - m.shape[1]) // 2, TON[grund])
        elif name == "wache":
            m = text_maske("LIFEGUARD", int(h * .62))
            leg(m[:, :b], y0 + (h - m.shape[0]) // 2, x0 + max(0, (b - m.shape[1]) // 2), schrift)
        elif name == "kreuz":
            u, v = np.abs(xx - b / 2), np.abs(yy - h / 2)
            d = np.hypot(u, v)
            m = np.clip(h * .035 - np.abs(d - h * .40) + .5, 0, 1)
            m = np.maximum(m, np.clip(np.maximum(np.minimum(h * .24 - u, h * .08 - v), np.minimum(h * .08 - u, h * .24 - v)) + .5, 0, 1))
            leg(m, y0, x0, schrift)
        else:                                                           # Pfeil nach +u
            v = np.abs(yy - h / 2)
            m = np.minimum(h * .17 - v, np.minimum(xx - b * .06, b * .70 - xx))
            m = np.maximum(m, np.minimum(xx - b * .66, (b * .95 - xx) * .62 - v * .78))
            leg(np.clip(m + .5, 0, 1), y0, x0, TON[BLAU])
    flach = normalen(rausch(rng, 16) * .35 + fein * .10, .55)
    aus[MOTIV] = (bild(MAT[MOTIV], a, os.path.join(ordner, "Park_Motiv.jpg"), True),
                  bild("Park_Motiv_relief", flach, os.path.join(ordner, "park_motiv_relief.jpg"), False), rauh)
    return aus


def material(k, bi):
    m = bpy.data.materials.new(MAT[k])
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    def tex(im):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        return t
    f = tex(bi[0])
    nt.links.new(f.outputs["Color"], b.inputs["Base Color"])
    m["farbbild"] = f.name                                              # nur dieses Bild geht ins glb (master.py)
    nt.links.new(tex(bi[2]).outputs["Color"], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(bi[1]).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    m.diffuse_color = (*TON.get(k, TON[WEISS]), 1)
    return m


# ------------------------------------------------------------------ Netz-Helfer
def rundung(pfad, r, k=5):
    """Ecken eines Linienzugs mit Radius r ausrunden"""
    p = [V(q) for q in pfad]
    aus = [p[0]]
    for a, b, c in zip(p, p[1:], p[2:]):
        u, v = (a - b), (c - b)
        t = min(r, u.length * .49, v.length * .49)
        a1, c1 = b + u.normalized() * t, b + v.normalized() * t
        aus += [(a1 * (1 - s) ** 2 + b * 2 * s * (1 - s) + c1 * s * s) for s in (i / k for i in range(k + 1))]
    return aus + [p[-1]]


class Teil:
    def __init__(s):
        s.v, s.f, s.uv, s.mat = [], [], [], []

    def p(s, q):
        s.v.append(V(q))
        return len(s.v) - 1

    def flaeche(s, pts, uv, mat):
        s.f.append(tuple(pts)); s.uv.append([tuple(c) for c in uv]); s.mat.append(mat)

    def rohr(s, pfad, r, farbe, n=16, zu=(True, True), motiv=None, unten=(0, 0, -1), kreis=False, streifen=()):
        """Schlauch mit gewölbten Enden und Gehrung an Knicken. farbe: eine oder je Abschnitt eine.
        motiv = (Name, Abschnitt, Abstand vom Abschnittsbeginn, Länge, Winkel der Mitte in Grad (180 = oben), Flächen im Umfang)"""
        pts = [V(q) for q in pfad]
        farben = list(farbe) if isinstance(farbe, (list, tuple)) else [farbe] * (len(pts) - 1)
        fenster = {}
        if motiv:
            name, seg, ab, lang, wm, quer = motiv
            um = False
            d = (pts[seg + 1] - pts[seg]).normalized()
            pts[seg + 1:seg + 1] = [pts[seg] + d * ab, pts[seg] + d * (ab + lang)]
            farben[seg:seg + 1] = [farben[seg]] * 3
            k0 = int(round(wm / 360 * n - quer / 2))
            fenster = {(seg + 1, (k0 + i) % n): i for i in range(quer)}
        N = len(pts)
        rr = list(r) if isinstance(r, (list, tuple)) else [r] * N
        if len(rr) != N:
            rr = [rr[0]] * N
        dirs = [(pts[i + 1] - pts[i]).normalized() for i in range(N - 1)]
        if kreis:
            dirs.append(dirs[0])
        ringe, lang = [], 0.
        a = V(unten)
        if abs(a.dot(dirs[0])) > .95:
            a = V((0, 1, 0))
        us = []
        for i in range(N):
            d0 = dirs[i - 1] if i else (dirs[N - 2] if kreis else dirs[0])
            d1 = dirs[i] if i < len(dirs) else dirs[-1]
            if i:
                lang += (pts[i] - pts[i - 1]).length
            us.append(lang)
            a = (a - d0 * a.dot(d0)).normalized()
            q = d0.cross(a)
            if fenster and i == motiv[1] + 1:                           # Schrift steht aufrecht; an senkrechten Schläuchen liest man sie von unten nach oben
                wm = math.radians(motiv[4])
                um = (q * math.cos(wm) - a * math.sin(wm)).z > .1
            m = (d0 + d1).normalized()
            ring = []
            for k in range(n):
                w = math.tau * k / n
                e = (a * math.cos(w) + q * math.sin(w)) * rr[i]
                ring.append(s.p(pts[i] + e - d0 * (e.dot(m) / max(d0.dot(m), .3))))
            ringe.append(ring)
            a.rotate(d0.rotation_difference(d1))
        um_v = math.tau * max(rr) / KACHEL
        for i in range(N - 1):
            for k in range(n):
                q = [ringe[i][k], ringe[i][(k + 1) % n], ringe[i + 1][(k + 1) % n], ringe[i + 1][k]]
                u0, u1, v0, v1 = us[i] / KACHEL + .1, us[i + 1] / KACHEL + .1, k / n * um_v, (k + 1) / n * um_v
                if (i, k) in fenster:
                    mx, my, mb, mh, _ = MOTIVE[name]
                    j, m_ = fenster[(i, k)], motiv[5]
                    fx = lambda t: (mx + mb * (1 - t if um else t)) / KACHEL
                    fy = lambda t: 1 - (my + mh * (1 - t if um else t)) / KACHEL
                    s.flaeche(q[::-1], [(fx(0), fy(j / m_)), (fx(0), fy((j + 1) / m_)), (fx(1), fy((j + 1) / m_)), (fx(1), fy(j / m_))][::-1], MOTIV)
                else:
                    s.flaeche(q[::-1], [(u0, v0), (u0, v1), (u1, v1), (u1, v0)][::-1], ROT if k in streifen else farben[i])
        if kreis:
            return
        for ende, i, d in ((zu[0], 0, -dirs[0]), (zu[1], N - 1, dirs[-1])):
            if not ende:
                continue
            vor, f = ringe[i], farben[0 if i == 0 else -1]
            ra, c = rr[i], pts[i]
            for w in (.42, .84, 1.2):                                   # gewölbter Deckel
                ring = [s.p(c + (s.v[g] - c) * math.cos(w) + d * ra * .55 * math.sin(w)) for g in ringe[i]]
                s._streifen(vor, ring, f, i == 0, us[i] / KACHEL)
                vor = ring
            m = s.p(c + d * ra * .55)
            for k in range(n):
                q = [vor[k], vor[(k + 1) % n], m]
                uv = [(math.cos(math.tau * z / n) * ra / KACHEL * .36 + .3, math.sin(math.tau * z / n) * ra / KACHEL * .36 + .3) for z in (k, k + 1)] + [(.3, .3)]
                s.flaeche(q if i == 0 else q[::-1], uv if i == 0 else uv[::-1], f)

    def _streifen(s, a, b, f, vorne, u):
        n = len(a)
        for k in range(n):
            q = [a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]]
            l = (s.v[a[k]] - s.v[b[k]]).length / KACHEL
            v0 = (s.v[a[0]] - s.v[a[1]]).length / KACHEL
            uv = [(u, k * v0), (u, (k + 1) * v0), (u + l, (k + 1) * v0), (u + l, k * v0)]
            s.flaeche(q if vorne else q[::-1], uv if vorne else uv[::-1], f)

    def ringrohr(s, ecken, r, farbe, n=16, rund=.0, streifen=()):
        """geschlossener Schlauch über Eckpunkte (Gehrung) bzw. ausgerundet"""
        e = [V(q) for q in ecken]
        m = (e[-1] + e[0]) / 2
        p = [m] + e + [m]
        p = rundung(p, rund) if rund else p
        f = farbe
        if isinstance(farbe, (list, tuple)):
            f = list(farbe) + [farbe[0]]
        s.rohr(p, r, f, n, kreis=True, streifen=streifen)

    def kugel(s, c, r, farbe, n=16, platt=1.):
        s.scheibe(c, (0, 0, 1), r, farbe, n, r * platt, voll=True)

    def scheibe(s, c, normal, r, farbe, n=14, hoch=.06, voll=False):
        """Knauf/Griffteller bzw. Kugel (voll)"""
        c, d = V(c), V(normal).normalized()
        a = d.orthogonal().normalized(); b = d.cross(a)
        winkel = [(-90 + 180 * i / 10) if voll else (90 * i / 4) for i in range(11 if voll else 5)]
        vor = None
        for w in map(math.radians, winkel):
            rad, z = r * math.cos(w), hoch * math.sin(w)
            if rad < 1e-4:
                m = s.p(c + d * z)
                if vor:
                    for k in range(n):
                        s.flaeche([vor[k], vor[(k + 1) % n], m], [(.1 + k * .02, .1), (.12 + k * .02, .1), (.11 + k * .02, .1 + r / KACHEL)], farbe)
                else:
                    pol = m
                continue
            ring = [s.p(c + d * z + (a * math.cos(math.tau * k / n) + b * math.sin(math.tau * k / n)) * rad) for k in range(n)]
            if vor is None and voll:
                for k in range(n):
                    s.flaeche([ring[(k + 1) % n], ring[k], pol], [(.12 + k * .02, .1), (.1 + k * .02, .1), (.11 + k * .02, .1 + r / KACHEL)], farbe)
            elif vor:
                s._streifen(vor, ring, farbe, True, w)
            vor = ring

    def wulst(s, links, rechts, rippen, bauch, farbe, sub=4, um=False, motive=()):
        """Fläche zwischen zwei Kurven (gleich viele Punkte) mit Längswülsten wie bei Hüpfburgen; Rand liegt genau auf den Kurven.
        um = Vorderseite umdrehen; motive = (Name, Rippe ab, Anzahl Rippen, Kurvenpunkt ab, bis)"""
        L, R = [V(q) for q in links], [V(q) for q in rechts]
        stelle, L1, R1 = [], [], []                                     # kurz vor den Enden je eine Zeile mehr: dort laufen die Wülste aus
        for i in range(len(L)):
            if i == len(L) - 1:
                d = max((L[i] - L[i - 1]).length, .001)
                if len(L) == 2 and d > .3:
                    L1.append(L[0].lerp(L[1], .5)); R1.append(R[0].lerp(R[1], .5))
                if d > .16:
                    L1.append(L[i].lerp(L[i - 1], .09 / d)); R1.append(R[i].lerp(R[i - 1], .09 / d))
            stelle.append(len(L1))
            L1.append(L[i]); R1.append(R[i])
            if i == 0:
                d = max((L[1] - L[0]).length, .001)
                if d > .16:
                    L1.append(L[0].lerp(L[1], .09 / d)); R1.append(R[0].lerp(R[1], .09 / d))
        L, R = L1, R1
        motive = [(m[0], m[1], m[2], stelle[m[3]], stelle[m[4]]) for m in motive]
        ns, nt = len(L), rippen * sub + 1
        def pkt(i, j):
            return L[i].lerp(R[i], j / (nt - 1))
        g = []
        weg = [0.]
        for i in range(1, ns):
            weg.append(weg[-1] + (pkt(i, nt // 2) - pkt(i - 1, nt // 2)).length)
        breit = max((L[i] - R[i]).length for i in range(ns))
        for i in range(ns):
            zeile = []
            for j in range(nt):
                t = pkt(min(i + 1, ns - 1), j) - pkt(max(i - 1, 0), j)
                q = R[i] - L[i]
                nrm = t.cross(q).normalized() * (-1 if um else 1)
                h = bauch * abs(math.sin(math.pi * j / sub)) ** .65 * (0 if i in (0, ns - 1) else 1)
                zeile.append(s.p(pkt(i, j) + nrm * h))
            g.append(zeile)
        for i in range(ns - 1):
            for j in range(nt - 1):
                q = [g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]]
                uv = [(weg[a] / KACHEL, b / (nt - 1) * breit / KACHEL) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                f = farbe
                for name, r0, rn, i0, i1 in motive:
                    if r0 * sub <= j < (r0 + rn) * sub and i0 <= i < i1:
                        mx, my, mb, mh, _ = MOTIVE[name]
                        fx = lambda a: (mx + mb * (weg[a] - weg[i0]) / (weg[i1] - weg[i0])) / KACHEL
                        fy = lambda b: 1 - (my + mh * (b - r0 * sub) / (rn * sub)) / KACHEL
                        if name.startswith("logo"):                     # Schrift läuft quer über die Wülste, oben = Kurvenanfang
                            q_ = lambda b: (b - r0 * sub) / (rn * sub)
                            fx = lambda b: (mx + mb * (1 - q_(b) if um else q_(b))) / KACHEL
                            fy = lambda a: 1 - (my + mh * (weg[a] - weg[i0]) / (weg[i1] - weg[i0])) / KACHEL
                            uv = [(fx(b), fy(a)) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                        else:
                            uv = [(fx(a), fy(b)) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                        f = MOTIV
                if um:
                    q, uv = q[::-1], uv[::-1]
                s.flaeche(q, uv, f)

    def feld(s, pts, farbe, motiv=None):
        """ebene Fläche, UV in Metern; motiv nur bei Vierecken (Ecke 0 = unten links, gegen den Uhrzeiger)"""
        p = [V(q) for q in pts]
        nrm = (p[1] - p[0]).cross(p[2] - p[1]).normalized()
        a = (p[1] - p[0]).normalized(); b = nrm.cross(a)
        uv = [((q - p[0]).dot(a) / KACHEL, (q - p[0]).dot(b) / KACHEL) for q in p]
        if motiv:
            mx, my, mb, mh, _ = MOTIVE[motiv]
            uv = [((mx + mb * u) / KACHEL, 1 - (my + mh * (1 - v)) / KACHEL) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))]
            farbe = MOTIV
        s.flaeche([s.p(q) for q in p], uv, farbe)

    def platte(s, umriss, z, dick, seite, oben=DECK, loch=None, rand=.10, unten=None):
        """flache Matte: gewölbte Kante, innen erhöhte Trittfläche. umriss/loch: Punkte (x, y) gegen den Uhrzeiger"""
        def norm(u):
            n = len(u)
            aus = []
            for i in range(n):
                a, b, c = V(u[i - 1]).to_2d(), V(u[i]).to_2d(), V(u[(i + 1) % n]).to_2d()
                e, f = (b - a).normalized(), (c - b).normalized()
                e, f = V((e.y, -e.x)), V((f.y, -f.x))
                m = (e + f).normalized()
                aus.append(m / max(m.dot(e), .35))
            return aus
        def ringe(u, innen):
            nn = norm(u)
            if innen:
                nn = [-q for q in nn]
            h = dick / 2
            stufen = [(-.9 * h, -h)] if unten is None else []
            stufen = [(-.35 * h, -h), (0, -.45 * h), (.06 * h, 0), (0, .45 * h), (-.35 * h, .87 * h), (-h * .8, h), (-rand, h), (-rand - .012, h + .014)]
            aus = []
            for aus_, hz in stufen:
                aus.append([s.p((q[0] + m.x * aus_, q[1] + m.y * aus_, z + h + hz)) for q, m in zip(u, nn)])
            return aus
        def mantel(rr, u, innen):
            n = len(u)
            l = [0.]
            for i in range(n):
                l.append(l[-1] + math.dist(u[i], u[(i + 1) % n]))
            for j, (a, b) in enumerate(zip(rr, rr[1:])):
                for k in range(n):
                    q = [a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]]
                    uv = [(l[k] / KACHEL, j * .015), (l[k + 1] / KACHEL, j * .015), (l[k + 1] / KACHEL, j * .015 + .015), (l[k] / KACHEL, j * .015 + .015)]
                    s.flaeche(q[::-1] if innen else q, uv[::-1] if innen else uv, seite if j < 6 else oben)
        A = ringe(umriss, False)
        mantel(A, umriss, False)
        plan = lambda ids: [(s.v[i].x / KACHEL, s.v[i].y / KACHEL) for i in ids]
        if loch:
            B = ringe(loch, True)
            mantel(B, loch, True)
            n = len(umriss)
            for k in range(n):
                q = [A[-1][k], A[-1][(k + 1) % n], B[-1][(k + 1) % n], B[-1][k]]
                s.flaeche(q, plan(q), oben)
                q = [A[0][k], B[0][k], B[0][(k + 1) % n], A[0][(k + 1) % n]]
                s.flaeche(q, plan(q), seite)
        else:
            n = len(umriss)
            for ring, f, um in ((A[-1], oben, False), (A[0], seite, True)):
                c = sum((s.v[i] for i in ring), V()) / n
                innen = [s.p(c.lerp(s.v[i], .5)) for i in ring]
                c = s.p(c)
                for k in range(n):
                    for q in ([ring[k], ring[(k + 1) % n], innen[(k + 1) % n], innen[k]], [innen[k], innen[(k + 1) % n], c]):
                        q = q[::-1] if um else q
                        s.flaeche(q, plan(q), f)

    def bauen(s, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata(s.v, [], s.f)
        lage = me.uv_layers.new(name="UVMap")
        lage.data.foreach_set("uv", [c for f in s.uv for p in f for c in p])
        me.polygons.foreach_set("material_index", s.mat)
        me.polygons.foreach_set("use_smooth", [True] * len(s.f))
        for m in mats:
            me.materials.append(m)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
        nach_aussen(bm)
        bm.to_mesh(me)
        bm.free()
        me.validate()
        me.set_sharp_from_angle(angle=math.radians(48))
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def nach_aussen(bm):
    """Jeder zusammenhängende Körper zeigt nach außen (Blender zeigt beide Seiten, das Spiel lässt Rückseiten sonst dunkel)"""
    offen = set(bm.faces)
    while offen:
        stapel, insel = [offen.pop()], []
        while stapel:
            f = stapel.pop()
            insel.append(f)
            for g in {g for e in f.edges for g in e.link_faces} & offen:
                offen.discard(g)
                stapel.append(g)
        ecken = {v for f in insel for v in f.verts}
        mitte = sum((v.co for v in ecken), Vector()) / len(ecken)
        if sum((f.calc_center_median() - mitte).dot(f.normal) * f.calc_area() for f in insel) < 0:
            bmesh.ops.reverse_faces(bm, faces=insel)


def rechteck(b, l, r=.12, k=4, mitte=(0, 0)):
    aus = []
    for sx, sy, w0 in ((1, -1, -90), (1, 1, 0), (-1, 1, 90), (-1, -1, 180)):
        for i in range(k + 1):
            w = math.radians(w0 + 90 * i / k)
            aus.append((mitte[0] + sx * (b / 2 - r) + r * math.cos(w), mitte[1] + sy * (l / 2 - r) + r * math.sin(w)))
    return aus


def vieleck(n, r, dreh=0.):
    return [(r * math.cos(math.tau * i / n + dreh), r * math.sin(math.tau * i / n + dreh)) for i in range(n)]


def kurve(a, b, durchhang, n=9):
    """konkave Rutsch-Linie von oben (a) nach unten (b)"""
    a, b = V(a), V(b)
    aus = []
    for i in range(n):
        t = i / (n - 1)
        p = a.lerp(b, t)
        p.z -= durchhang * math.sin(math.pi * t ** .85)
        aus.append(p)
    return aus


# ------------------------------------------------------------------ Teile
def schlauch(t):
    """rote Begrenzung, 5,6 m, Ø 54 cm"""
    t.rohr([(-2.65, 0, .13), (2.65, 0, .13)], .27, ROT, 18, motiv=("logo_rot", 0, .75, 1.55, 225, 5))
    for x in (-2.35, 2.35):                                             # Verbinder-Laschen
        t.rohr([(x - .05, 0, .13), (x + .05, 0, .13)], .278, WEISS, 18, zu=(True, True))


def boje(t):
    t.kugel((0, 0, .16), .30, WEISS, 20)
    t.rohr([(0, 0, .42), (0, 0, .50)], .055, BLAU, 10)


def steg(t):
    """Laufsteg 4 x 2 m, rote Kante, helle Trittfläche"""
    t.platte(rechteck(4.0, 2.0, .16), -.07, .30, ROT, rand=.16)


def rahmen(t):
    """flache Plattform mit Wasserloch"""
    t.platte(rechteck(4.0, 3.2, .16), -.07, .28, BLAU, loch=rechteck(2.2, 1.4, .16), rand=.14)


def knoten(t):
    """achteckige Verbindungsinsel"""
    t.platte(vieleck(8, 1.45, math.pi / 8), -.07, .30, BLAU, rand=.16)
    t.scheibe((0, 0, .24), (0, 0, 1), .42, ROT, 20, .03)


def einstieg(t, seite=BLAU, oben=DECK):
    """Kamm aus drei Trittbrettern: hier klettert man aus dem Wasser"""
    t.platte(rechteck(2.3, .55, .10, mitte=(0, .75)), -.06, .16, seite, oben, rand=.07)
    for x in (-.85, 0, .85):
        t.platte(rechteck(.52, 1.35, .10, mitte=(x, -.20)), -.07, .15, seite, oben, rand=.06)


# Verbindungsstücke, Maße aus dem Luftbild
def einstieg_gelb(t):
    einstieg(t, GELB, GELB)


def steg_breit(t):
    t.platte(rechteck(4.6, 2.6, .16), -.07, .30, ROT, rand=.16)


def steg_schmal(t):
    t.platte(rechteck(3.2, 1.6, .14), -.07, .28, ROT, rand=.14)


def keil(t):
    """Trapez für die Kurven, lange Seite vorne"""
    t.platte([(-2.3, -1.25), (2.3, -1.25), (1.1, 1.25), (-1.1, 1.25)], -.07, .30, ROT, rand=.16)


def rahmen_gross(t):
    t.platte(rechteck(4.6, 4.8, .16), -.07, .30, BLAU, loch=rechteck(2.2, 2.2, .16), rand=.16)


def _bogen(t, r, breit):
    """Viertelkreis um den Ursprung (Mitte vorne): Lauffläche, außen hoher weißer Schlauch mit blauem Fuß, innen rot"""
    kreis = lambda q, z, n=12, a=225, b=315: [(q * math.cos(math.radians(a + (b - a) * i / n)), q * math.sin(math.radians(a + (b - a) * i / n)), z) for i in range(n + 1)]
    a, i = r + breit / 2, r - breit / 2
    t.platte([q[:2] for q in kreis(a - .3, 0)] + [q[:2] for q in reversed(kreis(i + .25, 0))], -.06, .26, BLAU, rand=.10)
    t.rohr(kreis(a - .28, .52, a=228, b=312), .30, WEISS, 14)
    t.rohr(kreis(a - .05, .12), .26, BLAU, 12)
    t.rohr(kreis(i + .25, .20), .26, ROT, 14)


def bogen(t):
    _bogen(t, 4.0, 3.2)


def bogen_klein(t):
    _bogen(t, 2.4, 2.6)


def balken(t):
    """weißer Balken zum Hinüberbalancieren, an einem Ende ein blauer Querschlauch"""
    t.rohr([(-2.3, 0, .20), (2.3, 0, .20)], .32, WEISS, 18)
    t.rohr([(-2.25, -1.2, .13), (-2.25, 1.2, .13)], .24, BLAU, 14)
    t.rohr([(2.25, -.8, .13), (2.25, .8, .13)], .24, ROT, 14)


def verbinder_rot(t, farbe=ROT, l=1.4):
    t.rohr([(-l, 0, .10), (l, 0, .10)], .17, farbe, 12)


def verbinder_weiss(t):
    verbinder_rot(t, WEISS, 2.3)


def rohrbruecke(t):
    """zwei weiße Schläuche, dazwischen über dem Wasser ein roter zum Balancieren"""
    for y in (-1.15, 1.15):
        t.rohr([(-2.35, y, .15), (2.35, y, .15)], .29, WEISS, 16)
    for x in (-2.3, 2.3):
        t.rohr([(x, -1.15, .13), (x, 1.15, .13)], .24, ROT, 14)
    t.rohr([(-2.3, 0, .30), (2.3, 0, .30)], .27, ROT, 16, zu=(False, False))


def sprungnetz(t):
    """rotes Sechseck mit blauem Sprungtuch"""
    t.platte(vieleck(6, 2.75), -.08, .42, ROT, WEISS, loch=vieleck(6, 1.62), rand=.268)      # unter der halben Mattenbreite, sonst liegen beide Ränder übereinander
    e = vieleck(6, 1.66)
    t.feld([(x, y, .20) for x, y in e], BLAU)
    t.feld([(x, y, .17) for x, y in e][::-1], BLAU)
    t.ringrohr([(x * 1.5, y * 1.5, .40) for x, y in vieleck(6, 1.66)], .20, ROT, 12)


def rampe(t):
    """blaue Kletterrampe: gewölbte Wülste, vier Griffe mit Seil, rote Rückseite"""
    L = kurve((-1.75, 1.0, 2.75), (-2.6, -2.0, .20), .62, 11)
    R = [V((-q.x, q.y, q.z)) for q in L]
    t.wulst(L, R, 11, .07, BLAU, motive=(("logo_blau", 7, 3, 4, 6),))
    oben_l, oben_r = V((-1.75, 1.45, 2.75)), V((1.75, 1.45, 2.75))
    t.wulst([oben_l, L[0]], [oben_r, R[0]], 11, .03, BLAU)
    fuss_l, fuss_r = V((-2.6, 2.0, -.12)), V((2.6, 2.0, -.12))
    t.wulst([fuss_l, fuss_l.lerp(oben_l, .5), oben_l], [fuss_r, fuss_r.lerp(oben_r, .5), oben_r], 7, .06, ROT)
    vl, vr = V((-2.6, -2.0, -.12)), V((2.6, -2.0, -.12))
    t.wulst([L[-1], vl], [R[-1], vr], 11, .07, BLAU)
    for a, k, o, f, um in ((L, 1, oben_l, fuss_l, 0), (R, -1, oben_r, fuss_r, 1)):     # Seitenwände aus Streifen: Kurve gegen Rückwand
        hinten = [V((o if i == 0 else o.lerp(f, i / (len(a) - 1)))) for i in range(len(a))]
        t.wulst(hinten, a, 4, .05, ROT if k < 0 else BLAU, sub=3, um=bool(um))
        t.wulst([hinten[-1], f], [a[-1], vl if k > 0 else vr], 4, .05, ROT if k < 0 else BLAU, sub=3, um=bool(um))
    griffe = []
    for x in (-1.32, -.44, .44, 1.32):
        p, q = L[1].lerp(R[1], (x + 1.75) / 3.5), L[2].lerp(R[2], (x + 1.75) / 3.5)
        n = (q - p).cross(R[1] - L[1]).normalized()
        n = n if n.z > 0 else -n
        t.scheibe(p + n * .05, n, .17, WEISS, 16, .07)
        t.scheibe(p + n * .10, n, .06, WEISS, 10, .10)
        griffe.append(p + n * .17)
    seil = []
    for a, b in zip(griffe, griffe[1:]):
        for i in range(8):
            q = a.lerp(b, i / 8)
            h = math.sin(math.pi * i / 8) * .30
            seil.append(q + V((0, -h * .75, -h * 1.0)))
    t.rohr(seil + [griffe[-1]], .022, WEISS, 6)


def rutschberg(t):
    """weißer Berg: vorne breite Rutsche mit Pfeilen, rechts Kletterseite mit roten Knäufen, links roter Stützschlauch, oben blaue Fläche"""
    ob = [V((-1.5, .1, 3.0)), V((1.5, .1, 3.0)), V((1.5, 1.5, 3.0)), V((-1.5, 1.5, 3.0))]
    un = [V((-2.0, -2.7, .28)), V((2.0, -2.7, .28)), V((2.9, 2.2, -.12)), V((-1.9, 2.2, -.12))]
    L, R = kurve(ob[0], un[0], .75, 13), kurve(ob[1], un[1], .75, 13)
    t.wulst(L, R, 10, .06, WEISS, motive=(("pfeil", 2, 1, 2, 6), ("pfeil", 6, 1, 2, 6), ("logo_weiss", 6, 3, 9, 11)))
    t.wulst([L[-1], V((-2.0, -2.7, -.12))], [R[-1], V((2.0, -2.7, -.12))], 1, .10, WEISS, 8)
    t.wulst([ob[3], ob[0]], [ob[2], ob[1]], 6, .05, BLAU)
    def mitte(a, b, n):
        return [a.lerp(b, i / (n - 1)) for i in range(n)]
    n = len(R)
    hr = mitte(ob[2], un[2], n)                                         # rechte Seite: von hinten zur Rutschkante
    t.wulst(hr, R, 6, .05, WEISS, um=True)
    t.wulst([hr[-1], un[2]], [R[-1], V((2.0, -2.7, -.12))], 6, .05, WEISS, um=True)
    hl = mitte(ob[3], un[3], n)
    t.wulst(hl, L, 6, .05, WEISS)
    t.wulst([hl[-1], un[3]], [L[-1], V((-2.0, -2.7, -.12))], 6, .05, WEISS)
    t.wulst([un[3], un[3].lerp(ob[3], .5), ob[3]], [un[2], un[2].lerp(ob[2], .5), ob[2]], 8, .06, WEISS)
    for i in (1, 4, 7):
        for f in (.18, .42, .66):
            a, b = hr[i].lerp(R[i], f), hr[i + 1].lerp(R[i + 1], f)
            nn = (b - a).cross(R[i] - hr[i]).normalized()
            nn = nn if nn.x > 0 else -nn
            t.scheibe(a + nn * .03, nn, .11, ROT, 12, .11)
    t.rohr([(-1.75, .9, 2.95), (-3.3, .9, .22)], .24, ROT, 16, zu=(False, True))
    t.rohr([(-1.75, 1.75, 2.95), (-1.75, .0, 2.95)], .22, BLAU, 16)
    t.rohr([(-3.35, -.6, .14), (-3.35, 2.2, .14)], .28, BLAU, 16)
    t.platte(rechteck(1.1, 1.7, .10, mitte=(3.1, -.6)), -.06, .22, BLAU, rand=.09)


def kletterwand(t):
    """weiße Wand mit blauen Punkten zwischen blauen Pfosten, rote Streben nach beiden Seiten"""
    for x in (-1.9, 1.9):
        t.rohr([(x, 0, .12), (x, 0, 2.55)], .20, BLAU, 16)
        for y in (-1.35, 1.35):
            t.rohr([(x, y, .16), (x, y * .10, 2.45)], .19, ROT, 14, zu=(True, False))
        t.rohr([(x, -1.7, .13), (x, 1.7, .13)], .26, BLAU, 16)
    for y in (-1.7, 1.7):
        t.rohr([(-1.9, y, .13), (1.9, y, .13)], .26, ROT, 16, motiv=("logo_rot", 0, 1.15, 1.5, 225 if y < 0 else 135, 5))
    for y, um in ((-.13, False), (.13, True)):
        a = [V((-1.8, y, z)) for z in (.25, .85, 1.45, 2.05, 2.45)]
        t.wulst(a, [V((1.8, y, q.z)) for q in a], 9, .05, WEISS, um=not um)
        for x in (-1.4, -.7, 0, .7, 1.4):
            t.scheibe((x, y * 1.32, 1.42), (0, y, 0), .14, BLAU, 16, .06)
    t.rohr([(-1.95, 0, 2.52), (1.95, 0, 2.52)], .17, ROT, 14)


def bogentunnel(t):
    """fünf Bögen dicht hintereinander: Beine blau, Schultern weiß, oben rot"""
    for i in range(5):
        y = -1.16 + i * .58
        t.rohr([(-1.12, y, .25), (-1.12, y, 1.55), (-.62, y, 2.12), (.62, y, 2.12), (1.12, y, 1.55), (1.12, y, .25)], .215,
               [BLAU, WEISS, ROT, WEISS, BLAU], 14, zu=(False, False), motiv=("logo_rot", 2, .02, 1.2, 235, 5) if i == 0 else None)
    for x in (-1.12, 1.12):
        t.rohr([(x, -1.55, .14), (x, 1.55, .14)], .29, ROT, 16)
    for y in (-1.62, 1.62):
        t.rohr([(-1.5, y, .13), (1.5, y, .13)], .25, [WEISS], 16)
    t.platte(rechteck(1.75, 3.0, .08), -.05, .24, BLAU, rand=.08)


def huerden(t):
    """drei weiße Bügel auf rotem Rahmen, oben blauer Holm"""
    for y in (-.95, .95):
        t.rohr([(-2.0, y, .14), (2.0, y, .14)], .27, ROT, 16, motiv=("logo_rot", 0, 2.1, 1.5, 225 if y < 0 else 135, 5))
        for x in (-2.35, 2.35):
            t.kugel((x, y, .14), .26, BLAU, 16)
    for x in (-2.0, 2.0):
        t.rohr([(x, -.95, .12), (x, .95, .12)], .22, BLAU, 14)
    for x in (-1.45, 0, 1.45):
        t.rohr(rundung([(x, -.95, .30), (x, -.42, 1.52), (x, .42, 1.52), (x, .95, .30)], .25, 4), .20, WEISS, 14, zu=(False, False))
    t.rohr([(-1.75, 0, 1.56), (1.75, 0, 1.56)], .185, BLAU, 14)


def stangen(t):
    """weiße Schrägstangen zum Übersteigen, dazwischen Luft"""
    for y in (-1.35, 1.35):
        t.rohr([(-1.45, y, .15), (1.45, y, .15)], .29, ROT, 16)
        for x in (-1.72, 1.72):
            t.rohr([(x - .1, y, .15), (x + .1, y, .15)], .285, WEISS if y < 0 else BLAU, 16)
    for x in (-1.5, 1.5):
        t.rohr([(x, -1.35, .13), (x, 1.35, .13)], .22, BLAU, 14)
    for x in (-1.05, -.35, .35, 1.05):
        t.rohr([(x, -1.35, .30), (x, -.40, 1.35), (x, .40, 1.35), (x, 1.35, .30)], .185, WEISS, 14, zu=(False, False))


def leiter(t, a, b, breite, n, farbe=WEISS, r=.19, holm=BLAU, hr=.17):
    """dicke Sprossen von a nach b (Mitte), seitlich Holme"""
    a, b = V(a), V(b)
    for i in range(n):
        p = a.lerp(b, (i + .5) / n)
        t.rohr([p + V((-breite / 2, 0, 0)), p + V((breite / 2, 0, 0))], r, farbe, 12)
    if holm is not None:
        for x in (-breite / 2 - hr * .8, breite / 2 + hr * .8):
            t.rohr([a + V((x, 0, 0)), b + V((x, 0, 0))], hr, holm, 14)


def turm(t):
    """Turm der Rettungsschwimmer: sechseckiger Ring, weiße Beine, Plattform mit roten Pfosten und Dach"""
    dreh = 0.
    ring = lambda r, z: [(x, y, z) for x, y in vieleck(6, r, dreh)]
    t.ringrohr(ring(2.15, .14), .30, [BLAU, BLAU, BLAU, BLAU, BLAU, ROT, BLAU], 16)
    unten, mitte = ring(1.95, .34), ring(1.22, 2.12)
    for a, b in zip(unten, mitte):
        t.rohr([a, b], .20, WEISS, 14, zu=(False, False))
    t.ringrohr(ring(1.24, 2.16), .22, BLAU, 14)
    t.platte(vieleck(6, 1.16, dreh), 2.05, .24, BLAU, rand=.08)
    oben = ring(1.20, 3.75)
    nabe = V((0, 0, 4.42))
    for i in range(3):
        a, b = V(oben[i]), V(oben[i + 3])
        fuss = lambda q: (q.x, q.y, 2.30)
        ka, kb = nabe + V((a.x, a.y, 0)) * .22, nabe + V((b.x, b.y, 0)) * .22
        t.rohr([fuss(a), a, ka, kb, b, fuss(b)], .165, [ROT, WEISS, ROT, WEISS, ROT], 14, zu=(False, False))
    for i in range(6):                                                  # Dachplane
        a, b = V(oben[i]), V(oben[(i + 1) % 6])
        c = nabe - V((0, 0, .05))
        for z, um in ((.03, False), (-.01, True)):
            q = [a + V((0, 0, z)), b + V((0, 0, z)), c + V((0, 0, z))]
            t.feld(q[::-1] if um else q, WEISS if not um else BLAU)
    def wand(i, z0, z1, farbe, motiv=None):
        a, b = V(oben[i]), V(oben[(i + 1) % 6])
        for s, um in ((1.04, False), (.94, True)):
            q0, q1 = V((a.x * s, a.y * s, 0)), V((b.x * s, b.y * s, 0))
            q = [q0 + V((0, 0, z0)), q1 + V((0, 0, z0)), q1 + V((0, 0, z1)), q0 + V((0, 0, z1))]
            if um:
                q = [q[1], q[0], q[3], q[2]]
            t.wulst([q[0], q[3]], [q[1], q[2]], 4, .04, farbe, um=True)
            if motiv and not um:
                m = (q[0] + q[1] + q[2] + q[3]) / 4 + (q0 + q1).normalized() * .058
                e = (q1 - q0).normalized() * .30
                h = V((0, 0, .30))
                t.feld([m - e - h, m + e - h, m + e + h, m - e + h], ROT, motiv)
        t.rohr([a.lerp(b, 0) * 1 + V((0, 0, z1 - a.z)), b + V((0, 0, z1 - b.z))], .10, ROT, 10, zu=(False, False))
    wand(1, 2.30, 3.45, ROT)
    wand(0, 2.30, 3.0, ROT, "kreuz"); wand(2, 2.30, 3.0, ROT, "kreuz")
    wand(3, 2.30, 3.0, ROT, "kreuz"); wand(5, 2.30, 3.0, ROT, "kreuz")
    for i in (4, 5):                                                    # Schrift auf den vorderen Pfosten
        a = V(oben[i])
        r = V((a.x, a.y, 0)).normalized()
        t.rohr([(a.x, a.y, 2.33), (a.x, a.y, 3.70)], .172, ROT, 14, zu=(False, False), unten=-r,
               motiv=("wache", 0, .05, 1.25, 180, 4))
    leiter(t, (0, -1.86, .42), (0, -1.16, 2.02), .62, 5, WEISS, .20, ROT, .19)
    t.platte(rechteck(2.3, 1.5, .14, mitte=(0, -2.95)), -.07, .26, ROT, rand=.14)


def grosse_rutsche(t):
    """Kletterturm mit Sprossen vorne und langer Rutsche hinten, rote Handläufe über alles"""
    for x in (-1.15, 1.15):
        t.rohr(rundung([(x, -2.6, .30), (x, -1.05, 2.75), (x, .55, 2.75), (x, 4.0, .42)], .5, 5), .27, BLAU, 16, zu=(True, True))
        t.rohr(rundung([(x * 1.02, -2.05, 1.62), (x * 1.02, -1.05, 3.20), (x * 1.02, .62, 3.20), (x * 1.02, 2.9, 1.62)], .5, 5), .165, ROT, 14)
        t.rohr([(x, -2.9, .13), (x, 4.2, .13)], .29, BLAU, 16, motiv=("logo_blau", 0, 2.4, 1.6, 240 if x > 0 else 120, 5))
        for y in (-1.0, .5):
            t.rohr([(x, y, .3), (x, y, 2.7)], .20, WEISS, 14, zu=(False, False))
    leiter(t, (0, -2.30, .62), (0, -1.10, 2.55), 1.55, 6, WEISS, .22, None)
    t.wulst([(-.95, .62, 2.86), (-.95, -1.12, 2.86)], [(.95, .62, 2.86), (.95, -1.12, 2.86)], 5, .05, BLAU)
    L = kurve((-.95, .60, 2.86), (-.95, 4.55, .22), .42, 11)
    R = [V((.95, q.y, q.z)) for q in L]
    t.wulst(L, R, 6, .06, WEISS, um=True, motive=(("pfeil", 1, 1, 2, 5), ("pfeil", 4, 1, 2, 5)))
    t.wulst([q - V((0, 0, .16)) for q in L], [q - V((0, 0, .16)) for q in R], 6, .04, WEISS)
    t.wulst([L[-1], L[-1] - V((0, 0, .34))], [R[-1], R[-1] - V((0, 0, .34))], 6, .06, WEISS, um=True)
    t.rohr([(-1.15, -2.9, .13), (1.15, -2.9, .13)], .29, ROT, 16)
    t.rohr([(-1.15, 1.6, .12), (1.15, 1.6, .12)], .24, BLAU, 14)


def pendel(t):
    """zwei weiße Böcke mit rotem Holm, daran hängen drei rote Stoßsäcke"""
    for x in (-1.55, 1.55):
        t.rohr(rundung([(x, -1.45, .20), (x, 0, 3.15), (x, 1.45, .20)], .55, 6), .19, WEISS, 14)
        t.rohr([(x, -1.8, .13), (x, 1.8, .13)], .27, BLAU, 16)
    t.rohr([(-1.75, 0, 3.0), (1.75, 0, 3.0)], .20, ROT, 14)
    for x in (-.85, 0, .85):
        t.rohr([(x, 0, .55), (x, 0, 2.62)], .21, ROT, 14)
        t.rohr([(x, 0, 2.6), (x, 0, 2.95)], .03, WEISS, 6, zu=(False, False))
    t.platte(rechteck(2.7, 1.1, .12), -.06, .24, ROT, rand=.12)


def balancebalken(t):
    """Rolle in Blau und Weiß mit drei roten Trittpilzen"""
    xs = [-2.4 + i * .6 for i in range(9)]
    t.rohr([(x, 0, .18) for x in xs], .31, [WEISS if i % 2 == 0 else BLAU for i in range(8)], 18)
    for x in (-1.5, 0, 1.5):
        t.rohr([(x, 0, .42), (x, 0, .66)], .30, ROT, 18)
    for x in (-2.75, 2.75):
        t.kugel((x, 0, .16), .27, WEISS, 16)


def rutschrohr(t):
    """schräger weißer Balken zum Hinaufkrabbeln auf blauem Bein, oben rote Kappe"""
    t.rohr(rundung([(0, -3.0, .16), (0, -2.45, .20), (0, .35, 2.0), (0, 1.0, 2.0)], .45, 5), .31, WEISS, 18)
    t.rohr([(0, .15, 2.36), (0, .95, 2.36)], .20, ROT, 14)
    t.rohr([(0, .75, 1.95), (0, 1.75, .25)], .24, BLAU, 16, zu=(False, False))
    t.rohr([(-.85, 1.8, .15), (.85, 1.8, .15)], .28, [WEISS], 16)
    t.rohr([(-.60, .55, 1.75), (-1.15, .55, .2)], .15, BLAU, 12, zu=(True, True))
    t.rohr([(.60, .55, 1.75), (1.15, .55, .2)], .15, BLAU, 12, zu=(True, True))
    t.rohr([(-.62, .55, 1.78), (.62, .55, 1.78)], .17, BLAU, 12)
    for x in (-1.15, 1.15):
        t.rohr([(x, -.2, .13), (x, 1.8, .13)], .24, BLAU, 14)


def katapult(t):
    """großes Sprungkissen: roter Hals, blauer Sack, am Ende die rot eingefasste Mulde"""
    ys = [-2.5, -2.38, -2.1, -1.7, -1.2, -.8, -.2, .5, 1.2, 1.8, 2.3, 2.62, 2.78]
    rb = [.05, .42, .66, .80, .92, 1.0, 1.10, 1.18, 1.20, 1.14, .98, .72, .05]
    n = 24
    ringe = []
    for y, r in zip(ys, rb):
        ring = []
        for k in range(n):
            w = math.tau * k / n
            x, z = 1.15 * r * math.sin(w), -math.cos(w)
            z = z * r * .72
            z = max(z, -.42 * r) if z < 0 else z                        # liegt unten flach auf dem Wasser
            ring.append(t.p((x, y, z + .36 * r + (-.02))))
        ringe.append(ring)
    weg = 0.
    for i in range(len(ys) - 1):
        l = math.hypot(ys[i + 1] - ys[i], rb[i + 1] - rb[i])
        for k in range(n):
            q = [ringe[i][k], ringe[i + 1][k], ringe[i + 1][(k + 1) % n], ringe[i][(k + 1) % n]]
            f = ROT if i < 5 else BLAU
            v = lambda z: z / n * 6.4 / KACHEL
            uv = [(weg / KACHEL, v(k)), ((weg + l) / KACHEL, v(k)), ((weg + l) / KACHEL, v(k + 1)), (weg / KACHEL, v(k + 1))]
            for k0, um in ((4, False), (n - 7, True)):                 # Logo links und rechts
                if 5 <= i < 8 and k0 <= k < k0 + 3:
                    mx, my, mb, mh, _ = MOTIVE["logo_blau"]
                    g = lambda a: (ys[a] - ys[5]) / (ys[8] - ys[5])
                    fx = lambda a: (mx + mb * (1 - g(a) if um else g(a))) / KACHEL
                    fy = lambda b: 1 - (my + mh * (((b - k0) / 3) if um else 1 - (b - k0) / 3)) / KACHEL
                    uv = [(fx(i), fy(k)), (fx(i + 1), fy(k)), (fx(i + 1), fy(k + 1)), (fx(i), fy(k + 1))]
                    f = MOTIV
            t.flaeche(q[::-1], uv[::-1], f)
        weg += l
    def auf(x, y, z=0.):
        """Höhe der Oberseite an (x, y)"""
        r = float(np.interp(y, ys, rb))
        s_ = min(abs(x) / (1.15 * r), .98)
        return math.sqrt(1 - s_ * s_) * r * .72 + .36 * r - .02 + z
    m = 24                                                              # Mulde: Ring und eingesenkte dunkle Fläche obenauf
    e = [(.62 * math.cos(math.tau * k / m), 1.25 + .85 * math.sin(math.tau * k / m)) for k in range(m)]
    t.ringrohr([(x, y, auf(x, y, .03)) for x, y in e], .11, ROT, 10)
    mitte = t.p((0, 1.25, auf(0, 1.25, .035)))
    innen = [t.p((x * .98, 1.25 + (y - 1.25) * .98, auf(x, y, .03))) for x, y in e]
    zwi = [t.p((x * .5, 1.25 + (y - 1.25) * .5, auf(x * .5, 1.25 + (y - 1.25) * .5, .035))) for x, y in e]
    for k in range(m):
        q = [innen[k], innen[(k + 1) % m], zwi[(k + 1) % m], zwi[k]]
        t.flaeche(q, [(t.v[i].x / KACHEL, t.v[i].y / KACHEL) for i in q], ROT)
        q = [zwi[k], zwi[(k + 1) % m], mitte]
        t.flaeche(q, [(t.v[i].x / KACHEL, t.v[i].y / KACHEL) for i in q], ROT)


def trampolin(t):
    """weiße Wanne mit rotem Streifen, blauer Rand, blaues Sprungtuch"""
    e = [(x, y) for x, y in rechteck(3.0, 3.0, .55, 4)]
    t.ringrohr([(x, y, .20) for x, y in e], .34, WEISS, 20, streifen=(13, 14))
    t.ringrohr([(x, y, .58) for x, y in e], .20, BLAU, 14)
    n = len(e)
    r = [[t.p((x * f, y * f, z)) for x, y in e] for f, z in ((.93, .60), (.6, .53), (.25, .50))]
    for a, b in zip(r, r[1:]):
        for k in range(n):
            q = [a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]]
            t.flaeche(q, [(t.v[i].x / KACHEL, t.v[i].y / KACHEL) for i in q], BLAU)
    t.flaeche(r[-1], [(t.v[i].x / KACHEL, t.v[i].y / KACHEL) for i in r[-1]], BLAU)
    u = [(x * 1.0, y * 1.0, -.10) for x, y in e]
    t.feld(u[::-1], WEISS)


def sprungturm(t):
    """Leiter aus dicken weißen Sprossen zwischen blauen Holmen, oben Absprungkissen mit zwei roten Griffpfosten, hinten Rutsche"""
    leiter(t, (0, -1.75, .45), (0, -.45, 2.25), 1.35, 5, WEISS, .235, BLAU, .22)
    for x in (-.92, .92):
        t.rohr([(x, .75, 2.2), (x, 1.55, .25)], .22, BLAU, 16, zu=(False, False))
        t.rohr([(x, -.35, 2.45), (x, -.35, 3.05)], .16, ROT, 12)
        t.rohr([(x, -2.05, .13), (x, 3.0, .13)], .27, ROT, 16)
    t.rohr([(-1.15, -.30, 2.36), (1.15, -.30, 2.36)], .30, WEISS, 16)
    t.wulst([(-1.0, .72, 2.48), (-1.0, -.35, 2.52)], [(1.0, .72, 2.48), (1.0, -.35, 2.52)], 5, .05, WEISS)
    L = kurve((-.78, .70, 2.48), (-.78, 3.25, .24), .40, 9)
    R = [V((.78, q.y, q.z)) for q in L]
    t.wulst(L, R, 5, .06, WEISS, um=True, motive=(("logo_weiss", 1, 3, 3, 6),))
    t.wulst([q - V((0, 0, .15)) for q in L], [q - V((0, 0, .15)) for q in R], 5, .04, WEISS)
    t.wulst([L[-1], L[-1] - V((0, 0, .34))], [R[-1], R[-1] - V((0, 0, .34))], 5, .06, WEISS, um=True)
    for x in (-.86, .86):
        t.rohr([q + V((x - q.x, 0, .06)) for q in L], .15, BLAU, 12)
    t.rohr([(-.92, -2.05, .13), (.92, -2.05, .13)], .27, BLAU, 16)


# ------------------------------------------------------------------ Luft raus
# Nur im Sommer liegt der Park auf dem See (Nutzervorgabe): im Herbst geht langsam die Luft raus, alles wird flach und versinkt.
# luft: 1 = prall, 0 = leer und flach auf dem Wasser, bis -1 = untergegangen. Dieselbe Formel rechnet im Spiel der Shader.
STUFEN = [("Luft_75", .75), ("Luft_50", .5), ("Luft_25", .25), ("Luft_leer", 0.), ("Versinkt", -.4), ("Versunken", -1.)]
TIEFE = 1.7                                                           # nur Ansicht in Blender; im Spiel sinkt er 5 m (wasserpark.gdshader, tiefe)


def luft_weg(p, luft, hoch, zufall):
    """p = (N, 3) im Teil, hoch = Höhe des Teils"""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    l = max(luft, 0.)
    w = 1 - l
    h = np.clip(z / hoch, 0, 1)
    voll = l * l * (3 - 2 * l)
    k = .045 + .955 * voll ** (1 + .9 * h)                              # oben wird es zuerst schlaff
    beule = np.sin(2.3 * x + 1.7 * y + zufall) * np.sin(1.9 * y - 1.4 * x + zufall * 2)
    knitter = np.sin(7.1 * x - 3.7 * y + 2.6 * z + zufall) * np.sin(5.9 * y + 4.3 * x + zufall * 3)
    z1 = -.08 + (z + .08) * k * (1 + .28 * w * l * 4 * beule * h)
    z1 = z1 + w * (.055 * beule + .030 * knitter)
    fall = (z - z1).clip(0)                                             # was herunterkommt, legt sich zur Seite
    ri = zufall * 2.4 + .9 * np.sin(.8 * x + zufall) + .9 * np.sin(.7 * y)
    weit = .42 * fall * h * w
    x1 = x + np.cos(ri) * weit + .05 * w * knitter * h
    y1 = y + np.sin(ri) * weit + .05 * w * beule * h
    if luft < 0:                                                        # eine Seite geht zuerst unter
        s = -luft
        schief = .5 + .5 * np.sin(.45 * x + .35 * y + zufall)
        z1 = z1 - TIEFE * np.clip(s * 1.5 - .5 * schief * (1 - s), 0, 1.5) / 1.5
    return np.stack([x1, y1, z1], 1)


def luft_formen(o, zufall):
    n = len(o.data.vertices)
    p = np.empty(n * 3, np.float32)
    o.data.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    o.shape_key_add(name="Prall", from_mix=False)
    for name, l in STUFEN:
        k = o.shape_key_add(name=name, from_mix=False)
        k.data.foreach_set("co", luft_weg(p, l, max(p[:, 2].max(), .3), zufall).astype(np.float32).ravel())
        k.value = 0.


def luft_abspielen(o, start, dauer=100):
    """Zeitleiste: prall -> leer -> versunken, kurze Pause, dann rückwärts wieder aufblasen"""
    ks = o.data.shape_keys
    zeit = [start + dauer * a for a in (0, .22, .42, .62, .78, .88, 1.)]
    lauf = zeit + [q for q in (2 * zeit[-1] + 16 - z for z in reversed(zeit))]
    folge = list(range(7)) + list(reversed(range(7)))                   # 0 = prall
    for i, (name, _) in enumerate(STUFEN, 1):
        for z, s in zip(lauf, folge):
            ks.key_blocks[name].value = 1. if s == i else 0.
            ks.key_blocks[name].keyframe_insert("value", frame=z)
    for name, _ in STUFEN:
        ks.key_blocks[name].value = 0.


TEILE = [schlauch, boje, steg, rahmen, knoten, einstieg, rampe, rutschberg, kletterwand, bogentunnel, huerden, stangen, turm,
         grosse_rutsche, pendel, balancebalken, rutschrohr, katapult, trampolin, sprungturm,
         steg_breit, steg_schmal, keil, rahmen_gross, bogen, bogen_klein, balken, verbinder_rot, verbinder_weiss, rohrbruecke, sprungnetz, einstieg_gelb]

# ------------------------------------------------------------------ Aufstellung
# (Teil, x, y, Drehung in Grad) in Blender-Koordinaten des Masters, abgelesen im Hessen-Luftbild (DOP20, 20 cm je Pixel).
# Alles liegt auf einem Raster aus 60-Grad-Winkeln, gedreht um -25 Grad. Was ein Teil genau ist, zeigt das Bild von oben nicht immer,
# dort sind die Teile aus den Fotos so gewählt, dass Größe, Farbe und Lage passen.
PARK = [
    # Ring oben links
    ("steg_breit", -68.4, -1.4, 62), ("bogentunnel", -66.0, -2.6, -118), ("stangen", -62.9, -4.3, -28), ("steg_schmal", -60.5, -5.6, 62),
    ("steg_schmal", -63.1, -1.9, -28), ("rutschrohr", -60.8, 1.95, -34),
    ("steg_breit", -66.5, -7.4, 62), ("einstieg", -68.5, -6.4, 242), ("einstieg", -64.6, -8.5, 62), ("bogen", -64.25, -11.3, 280),
    ("stangen", -64.3, -15.9, -32), ("steg_breit", -61.2, -18.6, -75), ("balancebalken", -57.2, -16.6, 8), ("balancebalken", -57.5, -18.9, 18),
    ("steg_breit", -57.9, -7.1, -25), ("einstieg", -57.0, -4.8, 155), ("einstieg", -58.9, -9.4, -25), ("keil", -54.1, -8.5, -20),
    ("verbinder_weiss", -53.6, -12.2, -78), ("rahmen_gross", -52.8, -16.9, 8),
    # Ring oben rechts
    ("sprungnetz", -51.1, -5.75, 0), ("keil", -48.1, -3.4, 191), ("einstieg_gelb", -48.3, -1.0, 185), ("steg_breit", -44.0, -4.6, -28),
    ("einstieg", -45.2, -6.8, -28), ("steg", -42.8, -2.3, -28), ("einstieg", -45.0, -1.1, 242), ("pendel", -40.4, .3, 60), ("keil", -41.4, -7.7, 97),
    ("grosse_rutsche", -37.9, -7.3, -80), ("turm", -42.9, -11.5, 230), ("huerden", -48.0, -15.7, 8), ("steg_breit", -44.75, -15.6, -76),
    # Ring unten rechts
    ("steg_breit", -41.5, -17.9, -28), ("keil", -39.0, -21.3, 102), ("einstieg", -37.0, -20.9, 102), ("turm", -40.3, -25.0, 245),
    ("einstieg_gelb", -37.1, -27.4, 55), ("keil", -43.8, -27.9, -10), ("einstieg", -43.5, -30.1, 0), ("rohrbruecke", -47.3, -26.5, -30),
    ("keil", -51.5, -25.3, 197), ("sprungturm", -52.1, -21.7, -165),
    # Ring unten links
    ("balken", -62.65, -22.85, 66), ("keil", -63.8, -27.0, 286), ("turm", -67.3, -27.5, 190), ("steg_breit", -60.8, -29.7, -25),
    ("einstieg", -59.8, -27.5, 155), ("keil", -56.8, -30.9, -5), ("stangen", -54.2, -28.5, 65), ("steg", -56.5, -33.0, 17), ("rampe", -55.6, -36.0, 18),
    ("steg_breit", -62.9, -32.8, 65), ("einstieg", -60.8, -34.0, 65), ("steg_breit", -64.9, -37.0, 65), ("einstieg", -66.4, -40.0, -25), ("einstieg", -67.0, -37.2, 245),
    # kleiner Park
    ("sprungturm", -43.0, -39.3, 70), ("rahmen", -40.1, -40.9, -18), ("katapult", -38.9, -38.2, -15), ("trampolin", -41.8, -43.9, -18),
    ("steg_schmal", -42.9, -46.3, -23), ("einstieg", -45.0, -45.4, 247), ("einstieg", -40.8, -47.2, 67), ("bogen_klein", -41.3, -48.2, 292),
    ("knoten", -41.6, -50.7, -20), ("stangen", -39.3, -51.6, -20), ("steg_schmal", -37.0, -52.5, 72), ("einstieg", -36.3, -50.3, 162),
    ("einstieg", -37.7, -54.7, -18), ("steg", -34.6, -53.2, -18), ("steg_schmal", -32.3, -54.4, 72), ("kletterwand", -30.0, -51.9, -18),
    ("steg_schmal", -28.9, -49.7, -20), ("einstieg", -31.0, -48.5, 250), ("einstieg", -26.7, -50.1, 70), ("rutschberg", -27.5, -45.6, 73),
    ("steg_schmal", -30.5, -45.1, 72), ("verbinder_rot", -32.2, -44.4, -14), ("steg_schmal", -34.5, -43.6, 72), ("einstieg", -33.8, -41.4, 162),
    ("einstieg", -35.2, -45.8, -18), ("bogentunnel", -36.9, -42.4, -110),
    # Bojen der Begrenzung
    ("boje", -72.1, 3.4, 0), ("boje", -39.6, 16.2, 0), ("boje", -70.1, -37.1, 0), ("boje", -61.3, -41.8, 0), ("boje", -51.6, -47.0, 0), ("boje", -42.8, -55.4, 0)]
# Begrenzung aus Schläuchen: Anfang und Ende, Anzahl
LEINE = [(-70.9, 3.6, -66.2, 4.9, 1), (-62.5, 6.2, -57.8, 8.0, 1), (-54.2, 9.8, -49.5, 12.1, 1), (-47.5, 12.9, -42.8, 14.7, 1),
         (-72.1, 1.9, -72.2, -3.2, 1), (-72.6, -7.5, -73.1, -12.7, 1), (-73.8, -16.4, -72.6, -21.1, 1), (-71.7, -25.6, -70.9, -30.5, 1),
         (-61.2, -41.9, -51.7, -46.9, 2), (-50.8, -48.0, -42.8, -55.2, 2)]


def lagen():
    aus = [(n, x, y, w, 0.) for n, x, y, w in PARK]
    for x0, y0, x1, y1, n in LEINE:
        for i in range(n):
            f = (i + .5) / n
            aus.append(("schlauch", x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, math.degrees(math.atan2(y1 - y0, x1 - x0)), 0.))
    return [(n, x, y, w, (i * 7 % 5) * .007) for i, (n, x, y, w, _) in enumerate(aus)]     # Trittflächen überlappen: nie genau gleich hoch


def zusammenstellen(netze, sammlung):
    """ein Objekt je Eintrag, gleiche Teile teilen sich das Netz"""
    for i, (n, x, y, w, z) in enumerate(lagen()):
        o = bpy.data.objects.new(f"wasserpark_{i:03d}_{n}", netze[n])
        o["teil"], o["boden"] = n, False                                # schwimmt: Höhe immer aus Blender
        o.location, o.rotation_euler = (x, y, z), (0, 0, math.radians(w))
        sammlung.objects.link(o)


# Alle Teile einzeln nebeneinander, Kleines vorne
def reihen():
    plan = [["schlauch", "boje", "steg", "rahmen", "knoten", "einstieg", "balancebalken"],
            ["huerden", "stangen", "bogentunnel", "trampolin", "pendel", "rutschrohr"],
            ["rampe", "rutschberg", "kletterwand", "katapult"],
            ["sprungturm", "turm", "grosse_rutsche"],
            ["steg_breit", "steg_schmal", "keil", "rahmen_gross", "bogen", "bogen_klein"],
            ["balken", "verbinder_rot", "verbinder_weiss", "rohrbruecke", "sprungnetz", "einstieg_gelb"]]
    return plan


def aufstellen(obs, ecke=(0., 0.)):
    y = 0.
    for zeile in reihen():
        x, tief = 0., 0.
        for n in zeile:
            o = obs[n]
            lo = V([min(c[i] for c in o.bound_box) for i in range(3)])
            hi = V([max(c[i] for c in o.bound_box) for i in range(3)])
            o.location = (ecke[0] + x - lo.x, ecke[1] + y - lo.y, 0)
            x += hi.x - lo.x + 1.6
            tief = max(tief, hi.y - lo.y)
        y += tief + 2.2


def in_master(ziel):
    """Im offenen Master: der ganze Park in Strand_Objekte/Neu_wasserpark. Zweiter Lauf tauscht nur die Netze."""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    listen = (bpy.data.meshes, bpy.data.materials, bpy.data.images)
    for b in [b for l in listen for b in l if b.name.startswith(("Park_", "park_"))]:
        b.name = "alt_" + b.name
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.meshes = [n for n in da.meshes if n.startswith("park_")]
    netze = {m.name[5:]: m for m in nimm.meshes}
    c = bpy.data.collections.get("Neu_wasserpark")
    if not c:
        c = bpy.data.collections.new("Neu_wasserpark")
        bpy.data.collections["Strand_Objekte"].children.link(c)
    if any(o.name.startswith("wasserpark_") for o in c.objects):                   # Lage des Nutzers bleibt
        for o in c.objects:
            if o.get("teil") in netze:
                o.data = netze[o["teil"]]
    else:
        zusammenstellen(netze, c)
    erst = {}
    for o in c.objects:
        erst.setdefault(o.get("teil"), o)
    for i, n in enumerate(netze):                                       # Zeitleiste 1-250: Leertaste spielt "Luft raus" und "Luft rein"
        netze[n]["bauskript"] = "build_wasserpark"
        if n in erst:
            luft_abspielen(erst[n], 6 + (i * 7) % 23)
    for l in listen:
        for b in [b for b in l if b.name.startswith(("alt_Park_", "alt_park_")) and not b.users]:
            l.remove(b)
    return len(c.objects)


def stempeln(master_py):
    """Nach dem Export: Stand merken, damit der nächste Export die Netze nicht neu schreibt. Die Vorlagen hebt master.py für ein
    neues glb auf, wenn nur ein Teil umgebaut wird."""
    src = {"__name__": "nur_funktionen"}
    exec(compile(open(master_py, encoding="utf-8").read(), "master.py", "exec"), src)
    lib = bpy.data.collections["_Vorlagen"]
    for me in {o.data for o in bpy.data.collections["Neu_wasserpark"].objects}:
        me["modell"], me["hash"] = me.name, src["mesh_hash"](me)
        v = bpy.data.objects.get("Vorlage_" + me.name)
        if v:
            alt = v.data
            bpy.data.objects.remove(v)
            if not alt.users:
                bpy.data.meshes.remove(alt)
        v = bpy.data.objects.new("Vorlage_" + me.name, me.copy())
        lib.objects.link(v)
        v.shape_key_clear()
        v.data.name = v.name
        v["modell"], v["art"] = me.name, "wasserpark"


# ------------------------------------------------------------------ Vorschau
def vorschau(prefix, obs, nur, seiten):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w"); sc.world = w
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.50, .64, .82, 1)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); li.data.energy = 3.4; li.data.angle = .02
    li.rotation_euler = (.85, .25, -.5); sc.collection.objects.link(li)
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    see = bpy.data.materials.new("see"); see.use_nodes = True
    b = next(n for n in see.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = (.02, .10, .11, 1), .12
    bpy.context.object.data.materials.append(see)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
    b, h = 620, 470
    sc.render.resolution_x, sc.render.resolution_y = b, h
    tafel = [n for zeile in reihen() for n in zeile if not nur or n in nur]
    for seite, (rx, ry) in (("vorne", (-.55, -1)), ("hinten", (.6, 1))):
        if seite not in seiten:
            continue
        bilder_ = []
        for n in tafel:
            for m, o in obs.items():
                o.hide_render = m != n
            o = obs[n]
            lo = V([min(c[i] for c in o.bound_box) for i in range(3)]); hi = V([max(c[i] for c in o.bound_box) for i in range(3)])
            m = o.location + (lo + hi) / 2
            d = (hi - lo).length * 1.42
            cam.location = m + V((rx, ry, .55)).normalized() * d
            cam.data.lens = 42
            cam.rotation_euler = (m - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = f"{prefix}{seite}_t.png"
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(f"{prefix}{seite}_t.png")
            a = np.empty(b * h * 4, np.float32); im.pixels.foreach_get(a)
            bilder_.append(a.reshape(h, b, 4)[::-1]); bpy.data.images.remove(im)
        for s in range(0, len(bilder_), 9):
            teil = bilder_[s:s + 9]
            teil += [np.ones_like(teil[0])] * (-len(teil) % 3)
            blatt = np.concatenate([np.concatenate(teil[i:i + 3], 1) for i in range(0, len(teil), 3)], 0)
            im = bpy.data.images.new("blatt", blatt.shape[1], blatt.shape[0]); im.pixels.foreach_set(blatt[::-1].ravel())
            im.filepath_raw = f"{prefix}{seite}{s // 9}.png"; im.file_format = "PNG"; im.save()


def main():
    arg = sys.argv[sys.argv.index("--") + 1:]
    if arg[0] == "ansehen":                                             # ansehen DATEI.blend PRÄFIX vorne|hinten [luft=STUFE] [TEIL …]
        bpy.ops.wm.open_mainfile(filepath=os.path.abspath(arg[1]))
        obs = {o.name[5:]: o for o in bpy.data.objects if o.name.startswith("park_")}
        nur = arg[4:]
        if nur and nur[0].startswith("luft="):
            for o in obs.values():
                o.data.shape_keys.key_blocks[nur[0][5:]].value = 1.
            nur = nur[1:]
        return vorschau(os.path.abspath(arg[2]), obs, nur, arg[3])
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    ziel = os.path.abspath(arg[0])
    bi = bilder(os.path.dirname(ziel))
    mats = [material(k, bi[k]) for k in range(len(MAT))]
    obs = {}
    summe = 0
    for f in TEILE:
        t = Teil()
        f(t)
        o = t.bauen("park_" + f.__name__, mats)
        o.data.calc_loop_triangles()
        summe += len(o.data.loop_triangles)
        print("TEIL", f.__name__, len(o.data.loop_triangles), "Dreiecke", [round(v, 2) for v in o.dimensions])
        luft_formen(o, 1.7 * len(obs) + .6)
        obs[f.__name__] = o
    print("SUMME", summe)
    aufstellen(obs)
    bpy.ops.wm.save_as_mainfile(filepath=ziel)


if __name__ == "__main__":
    main()
