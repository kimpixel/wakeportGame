# Dächer am Shop und das Lager dahinter (nach zwei Luftbildern des Nutzers; was man dort nicht erkennt, ist angenommen). Lage von Lager,
# Gangdach und Umkleide: Kamera des zweiten Bildes aus bekannten Ecken zurückgerechnet, auf etwa einen halben Meter genau.
#
# Bilder bauen:   blender -b --factory-startup --python tools/strand/build_dach.py -- ORDNER
# In den Master:  Text mit exec laden (__name__ nicht "__main__", __file__ gesetzt), dann auf_master(ORDNER). Wiederholbar: die Objekte
#                 Shop_Daecher und Shop_Lager werden ersetzt, die alten einfarbigen Dachflächen sind nach dem ersten Lauf weg.
#
# Drei Bilder mit derselben Aufteilung (2048 Pixel = 4 m, vier Bahnen zu 1 m, Bahn senkrecht): dach_grau (besandete Bitumenbahn, Shop und
# Obergeschoss), dach_braun (dieselbe, rostbraun mit Laub und Erde: linke Reihe und Lager), dach_weiss (helle Folie und Wellplatten, schmutzig).
# Farbe, Relief und Rauheit kommen aus derselben Rechnung.
#
# Hauskoordinaten wie build_shop_innen.py: u = nach rechts, w = nach hinten, z = Höhe über der Terrasse.
#   Shop_Daecher  Bahnen, Kehlen, Blechkanten, Rinnen; das Gangdach rechts bis zur Hinterkante des Lagers. Keine losen Bretter,
#                 Platten und Paletten, keine Kamine, Lüftungsrohre und Klimageräte (Vorgabe des Nutzers)
#   Shop_Lager    Lager hinter dem Shop: GANG = Abstand zum Shop, darüber die selbstgebaute Überdachung aus Wellplatten; es reicht von links
#                 hinter der Gastro-Reihe bis zur Umkleide. Hinein geht es durch die Öffnung hinten links im Shop (build_shop_innen.py lager()).
import importlib.util
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HIER = os.path.dirname(os.path.abspath(__file__))
DREH = math.radians(-14.0)
WELT = Matrix(((math.sin(DREH), math.cos(DREH), 0, 29.36), (-math.cos(DREH), math.sin(DREH), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))
U, Q, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
N, METER = 2048, 4.0
BILDER = ("dach_grau", "dach_braun", "dach_weiss")
GRAU, BRAUN, WEISS = ("ShopN_Dach_grau", "ShopN_Dach_braun", "ShopN_Dach_weiss")
HOLZ, WAND, STAHL, LACK, SCHWARZ = "Strand_Holz", "ShopN_Wand", "ShopN_Stahl", "ShopN_Weiss", "ShopN_Schwarz"
# Lager: u von/bis, w der offenen Vorderseite und der Rückwand; Gang von der Shop-Rückwand bis dorthin
L_U0, L_U1, L_W0, L_W1 = -2.60, 9.62, 8.02, 10.02
GANG_U0, GANG_W0, BODEN = .0, 7.23, .03
DACH_V, DACH_H = 2.88, 2.66                       # Lagerdach vorne, hinten (Wasser läuft nach hinten)
FIRST = 7.5                                       # Oberkante des Gangdachs: hier endet das Lagerdach, rechts davon deckt das Gangdach den Raum
GANG_W1 = 10.12                                   # so weit läuft das Gangdach nach hinten
UMKLEIDE = 9.40                                   # Rückwand der Umkleide (vorher 8,06), gleich in build_bretter.py WAENDE
OEFFNUNG = (.34, 2.76, 2.30)                      # in der Rückwand des Shops, gleich in build_bretter.py WAENDE
BAEUME = {"laubbaum.007": (6.2, 13.6), "laubbaum.008": (-1.6, 13.2)}      # standen, wo das Lager ist


# ---------------------------------------------------------------- Bilder

def rausch(rng, sy, sx):
    """Weiches Rauschen, kachelt; sy, sx = Fleckengröße in Pixeln"""
    f = np.fft.rfft2(rng.normal(0, 1, (N, N)).astype(np.float32))
    ky, kx = np.fft.fftfreq(N)[:, None], np.fft.rfftfreq(N)[None]
    o = np.fft.irfft2(f * np.exp(-((ky * sy) ** 2 + (kx * sx) ** 2) * 5), s=(N, N))
    return ((o - o.mean()) / o.std()).astype(np.float32)


def stufe(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bild(name):
    """(Farbe sRGB, Höhe in m, Rauheit)"""
    rng = np.random.default_rng(77)                # überall dieselben Bahnen
    y, x = np.mgrid[0:N, 0:N].astype(np.float32)
    bahn = (x // 512).astype(int)
    quer = (x % 512) / 512                         # 0..1 über die Bahn; links liegt sie unter der Nachbarbahn hervor
    stoss = np.array([310, 1290, 820, 1770])[bahn]
    laengs = (y - stoss) % N                       # Abstand vom Querstoß
    gross, mittel, klein = rausch(rng, 520, 380), rausch(rng, 130, 90), rausch(rng, 26, 22)
    korn, sand = rausch(rng, 1.2, 1.2), rausch(rng, 3.2, 3.2)
    lauf = rausch(rng, 40, 420)                    # Schlieren mit dem Gefälle, quer zur Bahn
    naht = np.minimum(quer * 512, 512 - quer * 512) + klein * 1.6
    rand = np.minimum(naht, np.minimum(laengs, N - laengs) + klein * 1.6)
    weiss = name == "dach_weiss"
    # Höhe: Körnung, Wellen und Blasen in der Bahn, Kante an Naht und Stoß
    h = sand * .00022 + korn * .00016 + mittel * .0011 + klein * .0005
    h += .0035 * np.exp(-(np.minimum(laengs, N - laengs) / 26) ** 2) - .0016 * np.exp(-(rand / 2.6) ** 2)
    if weiss:
        h = korn * .00004 + sand * .00006 + mittel * .0012 - .0010 * np.exp(-(rand / 2.2) ** 2)
    blase = stufe(1.75, 2.5, rausch(rng, 60, 60))
    h += blase * .004
    pfuetze = stufe(.55, 1.15, gross + mittel * .35)              # hier steht nach dem Regen Wasser: Rand hell, Mitte dunkel
    saum = np.exp(-((gross + mittel * .35 - .75) / .22) ** 2)
    moos = stufe(.2, 2.6, .55 * rausch(rng, 60, 46) + .55 * rausch(rng, 9, 9) + .35 * sand + 1.5 * np.exp(-(rand / 22) ** 2) - .5 + .45 * gross)      # vor allem an den Nähten
    laub = stufe(2.05, 2.35, rausch(rng, 7, 11) + .42 * mittel)
    ton = {"dach_grau": (.500, .468, .438), "dach_braun": (.500, .398, .292), "dach_weiss": (.835, .832, .805)}[name]
    je = np.array([(1.00, 1.00, 1.00), (.93, .935, .95), (1.05, 1.035, 1.01), (.965, .955, .94)], np.float32)[bahn]
    c = np.array(ton, np.float32) * (1 + (je - 1) * (.35 if weiss else 1))
    v = 1 + korn * (.012 if weiss else .095) + sand * (.010 if weiss else .055) + klein * .028 + mittel * .045 + lauf * .035
    c = c * v[..., None]
    mische = lambda c, f, k: c + (np.array(f, np.float32) - c) * np.clip(k, 0, 1)[..., None]
    if weiss:
        c = mische(c, (.50, .47, .40), .42 * stufe(.1, 2.0, lauf + .5 * mittel) + .30 * np.exp(-(rand / 9) ** 2))
        c = mische(c, (.47, .49, .38), .50 * moos)
        c = mische(c, (.60, .56, .47), .35 * pfuetze)
    else:
        c = mische(c, (.30, .275, .25), .38 * pfuetze)
        c = mische(c, (.66, .61, .54), .16 * saum)
        c = mische(c, (.17, .16, .15), .85 * np.exp(-(rand / 3.4) ** 2) + .35 * np.exp(-(rand / 14) ** 2))      # Bitumen quillt aus der Naht
        c = mische(c, (.34, .37, .20), .62 * moos)
    if name == "dach_braun":
        erde = stufe(-.3, 1.3, .8 * gross + .6 * mittel + .25 * klein)
        c = mische(c, (.415, .300, .190), .55 * erde)
        c = mische(c, (.60, .47, .33), .30 * stufe(.6, 1.6, -gross + .4 * klein))
        c = mische(c, (.46, .28, .12), .85 * laub)
        h += laub * .0016
    elif name == "dach_grau":
        c = mische(c, (.40, .29, .17), .45 * laub)
    h += moos * .0014
    rauh = (.52 if weiss else .90) + .10 * moos - (.10 if weiss else .16) * pfuetze - .22 * np.exp(-(rand / 3.4) ** 2) * (not weiss) + korn * .02
    return np.clip(c, 0, 1), h, np.clip(rauh, .3, 1)


def speichern(pfad, a, farbe=False):
    im = bpy.data.images.new(os.path.basename(pfad), N, N, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbe else "Non-Color"
    p = np.ones((N, N, 4), np.float32)
    p[..., :3] = a if a.ndim == 3 else a[..., None]
    im.pixels.foreach_set(p.ravel())
    im.file_format = "JPEG"
    im.save(filepath=pfad, quality=92)


def bilder(ordner):
    os.makedirs(ordner, exist_ok=True)
    for name in BILDER:
        c, h, r = bild(name)
        d = METER / N
        nx, ny = -(np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * d), -(np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * d)
        n = np.stack([nx, ny, np.ones_like(h)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        speichern(os.path.join(ordner, name + ".jpg"), c, True)
        speichern(os.path.join(ordner, name + "_relief.jpg"), n * .5 + .5)
        speichern(os.path.join(ordner, name + "_rau.jpg"), r)
        print("DACH", name, "Farbe", [round(float(x), 3) for x in c.mean((0, 1))], "Rauheit", round(float(r.mean()), 2))


def material(ordner, name, datei):
    for endung in ("", "_relief", "_rau"):
        q = "shop_" + datei + endung
        alt = bpy.data.images.get(q)
        im = bpy.data.images.load(os.path.join(ordner, datei + endung + ".jpg"))
        im.colorspace_settings.name = "Non-Color" if endung else "sRGB"
        im.pack()
        if alt:
            alt.user_remap(im)
            bpy.data.images.remove(alt)
        im.name = q
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p, nm, farbe, relief, rauh = (t.nodes.new("ShaderNode" + x) for x in ("OutputMaterial", "BsdfPrincipled", "NormalMap", "TexImage", "TexImage", "TexImage"))
    for n, endung, y in ((farbe, "", 300), (relief, "_relief", -300), (rauh, "_rau", 0)):
        n.name, n.image, n.location = "Dach" + (endung or "_farbe"), bpy.data.images["shop_" + datei + endung], (-700, y)
    nm.location, p.location, aus.location = (-300, -300), (0, 100), (320, 100)
    t.links.new(farbe.outputs[0], p.inputs["Base Color"])
    t.links.new(relief.outputs[0], nm.inputs["Color"])
    t.links.new(nm.outputs[0], p.inputs["Normal"])
    t.links.new(rauh.outputs[0], p.inputs["Roughness"])
    t.links.new(p.outputs[0], aus.inputs[0])
    m["farbbild"] = farbe.name                     # wie beim Holz: master.py nimmt nur das Farbbild ins glb
    return m


# ---------------------------------------------------------------- Netz

class Netz:
    def __init__(self, seed):
        self.v, self.f, self.uv, self.mat, self.rnd = [], [], [], [], random.Random(seed)

    def quad(self, ecken, uv, mat, aussen):
        P = [Vector(p) for p in ecken]
        nor = (P[1] - P[0]).cross(P[-1] - P[0])
        if nor.dot(Vector(aussen)) < 0:
            P, uv = P[::-1], list(uv)[::-1]
        i = len(self.v)
        self.v += P
        self.f.append(tuple(range(i, i + len(P))))
        self.uv += list(uv)
        self.mat.append(mat)

    def bohle(self, mitte, laengs, quer, L, B, D, k=None, ohne=""):
        """Brett oder Kantholz aus dem gemeinsamen Holz (build_holz.py): Spalte = Brett, Faser längs, Schnittflächen mit Hirnholz"""
        m, a, b = Vector(mitte), Vector(laengs).normalized(), Vector(quer).normalized()
        c = a.cross(b)
        k = self.rnd.randrange(4) if k is None else k
        S, von = 2.048, self.rnd.random()
        sp = k * .125 + .004
        for teil, n, q, br, di in (("o", c, b, B, D), ("u", -c, b, B, D), ("r", b, c, D, B), ("l", -b, c, D, B)):
            if teil in ohne:
                continue
            platz = max(0, .117 - br / S)
            s0 = sp + self.rnd.random() * platz
            s1 = s0 + min(br / S, .117)
            z = m + n * di / 2
            self.quad([z - a * L / 2 - q * br / 2, z + a * L / 2 - q * br / 2, z + a * L / 2 + q * br / 2, z - a * L / 2 + q * br / 2],
                      [(s0, von), (s0, von + L / S), (s1, von + L / S), (s1, von)], HOLZ, n)
        if "e" not in ohne:
            h = self.rnd.randrange(8) * .125
            for s in (1, -1):
                z = m + a * s * L / 2
                self.quad([z - b * B / 2 - c * D / 2, z + b * B / 2 - c * D / 2, z + b * B / 2 + c * D / 2, z - b * B / 2 + c * D / 2],
                          [(.88 + .117 * x, h + .004 + .117 * min(1, y * D / B)) for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))], HOLZ, a * s)

    def kasten(self, mitte, a, b, masse, mat, ohne=""):
        """Quader; a, b = Richtungen, masse = (längs a, quer b, hoch)"""
        m, a, b = Vector(mitte), Vector(a).normalized(), Vector(b).normalized()
        c = a.cross(b)
        du, dv = self.rnd.random(), self.rnd.random()
        for teil, n, p, q, x, y, t in (("o", c, a, b, masse[0], masse[1], masse[2]), ("u", -c, a, b, masse[0], masse[1], masse[2]), ("r", a, b, c, masse[1], masse[2], masse[0]),
                                       ("l", -a, b, c, masse[1], masse[2], masse[0]), ("h", b, a, c, masse[0], masse[2], masse[1]), ("v", -b, a, c, masse[0], masse[2], masse[1])):
            if teil in ohne:
                continue
            z = m + n * t / 2
            self.quad([z + p * s * x / 2 + q * r * y / 2 for s, r in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                      [(du + s * x / METER, dv + r * y / METER) for s, r in ((0, 0), (1, 0), (1, 1), (0, 1))], mat, n)

    def rohr(self, a, b, r, mat, seiten=12, zu=True, r2=None):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        r2 = r if r2 is None else r2
        ring = [x * math.cos(t) + y * math.sin(t) for t in (2 * math.pi * i / seiten for i in range(seiten))]
        L = (b - a).length
        for i in range(seiten):
            p, q = ring[i], ring[(i + 1) % seiten]
            s0, s1 = i * 2 * math.pi * r / seiten / METER, (i + 1) * 2 * math.pi * r / seiten / METER
            self.quad([a + p * r, a + q * r, b + q * r2, b + p * r2], [(s0, 0), (s1, 0), (s1, L / METER), (s0, L / METER)], mat, p + q)
        if zu:
            for m, n, rr in ((a, -d, r), (b, d, r2)):
                if rr > .001:
                    self.quad([m + p * rr for p in ring], [(p.dot(x) * rr / METER, p.dot(y) * rr / METER) for p in ring], mat, n)

    def bahnen(self, P, mat, oben=Z, breit=1.0, kante=.007):
        """Dach aus überlappenden Bahnen. P = (Anfang oben, Ende oben, Ende unten, Anfang unten); Bahnen laufen quer zum Gefälle, die obere
        liegt an ihrer Unterkante auf der nächsten"""
        a, b, c, d = (Vector(p) for p in P)
        L, T = (b - a).length, (d - a).length
        zahl = max(1, math.ceil(T / breit - .02))
        for i in range(zahl):
            t0, t1 = i * breit / T, min(1, ((i + 1) * breit + .0) / T)
            k, von = (i + int(self.rnd.random() * 4)) % 4, self.rnd.random()
            hoch = Z * (kante if t1 < 1 else 0)
            e = [a.lerp(d, t0), b.lerp(c, t0), b.lerp(c, t1) + hoch, a.lerp(d, t1) + hoch]
            s0, s1 = k / 4, k / 4 + (t1 - t0) * T / METER
            self.quad(e, [(s0, von), (s0, von + L / METER), (s1, von + L / METER), (s1, von)], mat, oben)
            if t1 < 1:
                f = [e[3], e[2], b.lerp(c, t1), a.lerp(d, t1)]
                self.quad(f, [(s1 - .003, von), (s1 - .003, von + L / METER), (s1, von + L / METER), (s1, von)], mat, d - a)

    def welle(self, a, b, d, mat, tiefe=.018, periode=.076, dick=.003):
        """Wellplatte: a -> b über die Wellen, a -> d mit dem Gefälle; von beiden Seiten zu sehen"""
        a, b, d = Vector(a), Vector(b), Vector(d)
        L, T = (b - a).length, (d - a).length
        n = (b - a).cross(d - a).normalized()
        n = n if n.z > 0 else -n
        k = max(4, round(L / periode) * 4)
        du, dv = self.rnd.random(), self.rnd.random()
        P = [a.lerp(b, i / k) + n * tiefe * math.cos(math.pi / 2 * i) for i in range(k + 1)]
        for i in range(k):
            s0, s1 = dv + i / k * L / METER, dv + (i + 1) / k * L / METER
            uv = [(du, s0), (du, s1), (du + T / METER, s1), (du + T / METER, s0)]
            q = [P[i], P[i + 1], P[i + 1] + (d - a), P[i] + (d - a)]
            self.quad(q, uv, mat, n)
            self.quad([p - n * dick for p in q], uv, mat, -n)

    def wand(self, start, r, L, z0, oben0, oben1, offen=()):
        """Brettwand des Shops als glatte Fläche (wie build_bretter.py wandflaeche), außen = r x Z"""
        r, p0 = Vector(r), Vector((*start, 0))
        aussen = r.cross(Z)
        dehn = max(1, round(L / .27)) * .27 / L
        du, dv = self.rnd.randrange(8) / 8, self.rnd.random()
        s = 0
        def teil(a, b, u, o):
            ha, hb = (oben0 + (oben1 - oben0) * x / L for x in (a, b)) if o is None else (o, o)
            self.quad([p0 + r * a + Z * u, p0 + r * b + Z * u, p0 + r * b + Z * hb, p0 + r * a + Z * ha],
                      [(du + x * dehn / 2.16, dv + y / 2.16) for x, y in ((a, u), (b, u), (b, hb), (a, ha))], WAND, aussen)
        for a, b, u, o in offen:
            teil(s, a, z0, None)
            if u > z0:
                teil(a, b, z0, u)
            teil(a, b, o, None)
            s = b
        teil(s, L, z0, None)

    def einsetzen(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([WELT @ v for v in self.v], [], self.f)
        namen = list(dict.fromkeys(self.mat))
        for m in namen:
            me.materials.append(bpy.data.materials[m])
        me.polygons.foreach_set("material_index", [namen.index(m) for m in self.mat])
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(self.uv, np.float32).ravel())
        me.validate()
        me.update()
        ob = bpy.data.objects.get(name)
        if ob is None:
            ob = bpy.data.objects.new(name, me)
            bpy.data.collections["Shop_Neu"].objects.link(ob)
        else:
            alt, ob.data = ob.data, me
            if alt.users == 0:
                bpy.data.meshes.remove(alt)
            me.name = name
        return ob


# ---------------------------------------------------------------- Kleinteile auf den Dächern

def dreh(g):
    return Vector((math.cos(math.radians(g)), math.sin(math.radians(g)), 0))


def schraeg(u):
    """Oberseite der braunen Bahn auf dem Gangdach"""
    return 3.10 - (u - FIRST) * .325


def rinne(n, u0, u1, w, z, ab_u=None, ab_z=None, r=.055):
    """Halbrunde Dachrinne entlang u, mit Fallrohr bei ab_u bis ab_z"""
    t = [math.pi * i / 6 for i in range(7)]
    p = [(w - math.cos(x) * r, z - math.sin(x) * r) for x in t]
    for (a, b), (c, d) in zip(p, p[1:]):
        for s, k in ((1, 0), (-1, .003)):
            m = Vector((0, (a + c) / 2 - w, (b + d) / 2 - z)) * s
            n.quad([(u0, a, b + k), (u1, a, b + k), (u1, c, d + k), (u0, c, d + k)], [(0, 0), ((u1 - u0) / METER, 0), ((u1 - u0) / METER, .01), (0, .01)], STAHL, m)
    for u, s in ((u0, -1), (u1, 1)):
        n.quad([(u, a, b) for a, b in p], [(a, b) for a, b in p], STAHL, U * s)
    if ab_u is not None:
        n.rohr((ab_u, w, z - r), (ab_u, w, ab_z), .038, STAHL, 10, False)


def kehle(n, a, b, innen, hoch=.20, breit=.10):
    """Aufgekantete Bahn an einer Wand: a -> b unten an der Wand, innen = Richtung vom Rand weg"""
    a, b, i = Vector(a), Vector(b), Vector(innen)
    L, von = (b - a).length, n.rnd.random()
    k = n.rnd.randrange(4) / 4
    s = [(0, i * .006 + Z * hoch), (.03, i * .012 + Z * breit), (.055, i * breit + Z * .010), (.075, i * (breit + .12) + Z * .009)]
    for (x0, p), (x1, q) in zip(s, s[1:]):
        n.quad([a + p, b + p, b + q, a + q], [(k + x0, von), (k + x0, von + L / METER), (k + x1, von + L / METER), (k + x1, von)], GRAU, i + Z)
    n.kasten((a + b) / 2 + i * .012 + Z * (hoch - .01), b - a, i, (L, .006, .035), STAHL)      # Klemmleiste


# ---------------------------------------------------------------- Dächer

def daecher():
    n = Netz(5)
    # 1. Erdgeschoss: Flachdach hinter der Brüstung, ringsum aufgekantet, auch am Obergeschoss (u 1,26 bis 7,42, hinten w 4,74)
    z = 2.885
    n.bahnen([(.05, .05, z + .02), (7.45, .05, z + .02), (7.45, 7.07, z), (.05, 7.07, z)], GRAU)
    for a, b, i in (((.13, .13), (7.37, .13), Q), ((7.37, 7.07), (.13, 7.07), -Q), ((.13, 7.07), (.13, .13), U), ((7.37, .13), (7.37, 7.07), -U), ((1.26, 4.745), (7.42, 4.745), Q)):
        kehle(n, (*a, z), (*b, z), i)
    n.rohr((.42, 6.72, z), (.42, 6.72, z + .012), .13, STAHL, 14)                     # Ablauf, flach
    for u, w, h in ((2.9, 6.05, .22),):                                              # Lichtkuppel
        n.kasten((u, w, z + h / 2), U, Q, (1.06, 1.06, h), LACK, "u")
        for k, (r0, r1, h0, h1) in enumerate(((.50, .42, .0, .10), (.42, .24, .10, .17), (.24, .0, .17, .19))):
            for s, t in ((1, 0), (0, 1), (-1, 0), (0, -1)):
                x, y = Vector((s, t, 0)), Vector((-t, s, 0))
                m = Vector((u, w, z + h))
                e = [m + x * r0 - y * r0 + Z * h0, m + x * r0 + y * r0 + Z * h0, m + x * r1 + y * r1 + Z * h1, m + x * r1 - y * r1 + Z * h1]
                n.quad(e if r1 else e[:3], [(0, 0), (.1, 0), (.1, .05), (0, .05)][:4 if r1 else 3], WEISS, x + Z)
    # 2. Obergeschoss: Bahnen, Blech ringsum, Rinne hinten mit Fallrohr aufs untere Dach
    a, b, c, d = (.6, 1.5, 6.128), (7.56, 1.5, 6.128), (7.56, 4.95, 5.558), (.6, 4.95, 5.558)
    n.bahnen([a, b, c, d], GRAU, kante=.010)
    f = (Vector(d) - Vector(a)).normalized()
    hoch = U.cross(f)
    for p, q, r in ((a, b, -f), (b, c, U), (d, a, -U)):
        p, q = Vector(p), Vector(q)
        n.kasten((p + q) / 2 + r * .006 - hoch * .025, q - p, r, ((q - p).length + .02, .008, .10), STAHL)
        n.kasten((p + q) / 2 - r * .035 + hoch * .012, q - p, r, ((q - p).length + .02, .09, .008), STAHL)
    rinne(n, .58, 7.58, 5.015, 5.53)
    for p, q in (((1.42, 5.015, 5.48), (1.42, 4.80, 5.20)), ((1.42, 4.80, 5.22), (1.42, 4.80, 2.97)), ((1.42, 4.80, 2.98), (1.42, 5.02, 2.92))):      # Fallrohr an der Wand
        n.rohr(p, q, .038, STAHL, 10, False)
    # 3. Reihe links: braune Bahnen, hinten Rinne
    dz = lambda w: 3.03 - (w - 3.7) * .04
    n.bahnen([(-14.29, 3.7, dz(3.7)), (0, 3.7, dz(3.7)), (0, 6.24, dz(6.24)), (-14.29, 6.24, dz(6.24))], BRAUN)
    kehle(n, (-14.28, 3.72, dz(3.72)), (0, 3.72, dz(3.72)), Q, .17, .08)
    kehle(n, (-14.28, 6.2, dz(6.2)), (-14.28, 3.72, dz(3.72)), U, .15, .08)
    rinne(n, -14.4, -.05, 6.305, 2.925, -7.3, -.9)
    # 4. Gangdach: vorne Bretter über die ganze Schräge (Objekt Seitendach), dahinter oben Bretter, unten braune Bahn; läuft bis hinter das Lager
    a, b = 2.57, GANG_W1
    n.bahnen([(8.60, a, schraeg(8.60)), (8.60, b, schraeg(8.60)), (9.82, b, schraeg(9.82)), (9.82, a, schraeg(9.82))], BRAUN, Z, .66)
    for w0, w1, u0 in ((a, 7.66, 8.60), (7.66, b - .06, FIRST)):                     # Schalung von unten
        n.quad([(u0, w0, schraeg(u0) - .03), (9.82, w0, schraeg(9.82) - .03), (9.82, w1, schraeg(9.82) - .03), (u0, w1, schraeg(u0) - .03)],
               [(0, 0), (.6, 0), (.6, (w1 - w0) / 2.16), (0, (w1 - w0) / 2.16)], WAND, -Z)
    lang = Vector((1.25, 0, -.406))
    k = 0
    while 7.63 + k * .1575 + .15 < b + .02:                                          # Bretter im selben Raster weiter
        n.bohle((8.125, 7.705 + k * .1575, 2.940 + (k + 1) % 2 * .016 - .014), lang, Q, lang.length, .150, .028)
        k += 1
    n.bohle((9.80, (a + b) / 2, schraeg(9.82) - .055), Q, Z, b - a, .11, .024)        # Traufe
    p, q = Vector((FIRST, b - .012, schraeg(FIRST) - .07)), Vector((9.82, b - .012, schraeg(9.82) - .07))
    n.bohle((p + q) / 2, q - p, Z, (q - p).length, .17, .024)                         # Stirnbrett hinten
    for j, z in enumerate((2.75, 2.99)):                                             # Wange am First über dem Lagerdach, darauf das Abdeckbrett
        n.bohle((FIRST - .03, (7.22 + b) / 2, z), Q, Z, b - 7.22, .24, .06)
    n.bohle((FIRST - .01, (7.22 + b) / 2, 3.185), Q, U, b - 7.22, .17, .03)
    n.bohle((FIRST - .03, (7.22 + b) / 2, 3.14), Q, Z, b - 7.22, .06, .06)
    # 5. Umkleide-Container: helle Folie
    z, h = 2.728, UMKLEIDE - .05
    n.bahnen([(9.77, 2.05, z + .02), (12.16, 2.05, z + .02), (12.16, h, z), (9.77, h, z)], WEISS)
    n.bahnen([(12.24, 2.05, z + .02), (14.6, 2.05, z + .02), (14.6, h, z), (12.24, h, z)], WEISS)
    return n.einsetzen("Shop_Daecher")


# ---------------------------------------------------------------- Lager

def lager():
    n = Netz(9)
    r = n.rnd
    dach = lambda w: DACH_V + (DACH_H - DACH_V) * (w - L_W0) / (L_W1 - L_W0)
    r_u = FIRST - .06                                 # rechtes Ende des Lagerdachs
    # Dach: braune Bahnen, Blendbretter, Rinne hinten
    v, h = L_W0 - .10, L_W1 + .14
    n.bahnen([(L_U0 - .12, v, dach(v)), (r_u, v, dach(v)), (r_u, h, dach(h)), (L_U0 - .12, h, dach(h))], BRAUN)
    for w, s in ((v, -1), (h, 1)):
        for k in range(3):
            L = (r_u - L_U0 + .12) / 3
            n.bohle((L_U0 - .12 + L * (k + .5), w + s * .012, dach(w) - .075), U, Z, L, .17, .024)
    for u, s in ((L_U0 - .12, -1),):
        a, b = Vector((u + s * .012, v, dach(v) - .075)), Vector((u + s * .012, h, dach(h) - .075))
        n.bohle((a + b) / 2, b - a, Z, (b - a).length + .04, .17, .024)
    rinne(n, L_U0 - .1, r_u, h + .085, dach(h) - .03, L_U0 + .15, -1.2)
    # Wände: außen bis ins Erdreich, innen ab Boden; die Seite zum Gang ist offen
    vo = dach(L_W0) - .10
    hi = dach(L_W1) - .10
    st = lambda u: schraeg(u) - .02                   # Wände unter dem Gangdach
    n.wand((L_U1, L_W1), -U, L_U1 - FIRST, -1.75, st(L_U1), st(FIRST))
    n.wand((FIRST, L_W1), -U, FIRST - L_U0, -1.75, hi, hi)
    n.wand((L_U0, L_W1), -Q, L_W1 - L_W0, -1.75, hi, vo)
    n.wand((L_U0, L_W0), U, GANG_U0 - L_U0, -1.75, vo, vo)
    n.wand((L_U1, 7.66), Q, L_W1 - 7.66, -1.2, st(L_U1), st(L_U1))
    n.wand((FIRST, 7.67), U, L_U1 - FIRST, 1.95, st(FIRST), st(L_U1))                 # über dem Zaun am Ende des Umkleidegangs
    n.wand((GANG_U0, L_W0), -Q, L_W0 - 6.24, -1.75, 2.86, 2.98)                        # linkes Ende des Gangs
    i = .05
    n.wand((L_U0 + i, L_W1 - i), U, FIRST - L_U0 - i, BODEN, hi, hi)
    n.wand((FIRST, L_W1 - i), U, L_U1 - i - FIRST, BODEN, st(FIRST), st(L_U1 - i))
    n.wand((L_U0 + i, L_W0 + i), Q, L_W1 - L_W0 - 2 * i, BODEN, vo, hi)
    n.wand((GANG_U0, L_W0 + i), -U, GANG_U0 - L_U0 - i, BODEN, vo, vo)
    n.wand((L_U1 - i, L_W1 - i), -Q, L_W1 - i - 7.66, BODEN, st(L_U1 - i), st(L_U1 - i))
    n.wand((GANG_U0 + i, GANG_W0), Q, L_W0 - GANG_W0 + i, BODEN, 2.98, 2.86)
    n.wand((L_U1 - i, 7.685), -U, L_U1 - i - 7.5, BODEN, st(L_U1 - i), st(FIRST))                  # zum Umkleidegang hin zu
    n.wand((7.5, 7.685), -Q, .455, BODEN, 2.96, 3.0)
    n.bohle((GANG_U0 + .02, L_W0 + .02, (BODEN + vo) / 2), Z, U, vo - BODEN, .10, .10)
    # Decke: Sparren und Schalung
    a, b = L_W0 - .06, L_W1 - i
    n.quad([(L_U0 + i, a, dach(a) - .03), (r_u, a, dach(a) - .03), (r_u, b, dach(b) - .03), (L_U0 + i, b, dach(b) - .03)],
           [(0, 0), (0, (r_u - L_U0) / 2.16), (.95, (r_u - L_U0) / 2.16), (.95, 0)], WAND, -Z)
    k = 9
    for j in range(k):
        u = L_U0 + .25 + (7.2 - L_U0 - .25) * j / (k - 1)
        p, q = Vector((u, a, dach(a) - .095)), Vector((u, b, dach(b) - .095))
        n.bohle((p + q) / 2, q - p, U, (q - p).length, .06, .13, None, "e")
    for w in (7.95, 8.75, 9.55):                                                     # unter dem Gangdach laufen die Sparren mit seiner Schräge
        p, q = (Vector((u, w, schraeg(u) - .09)) for u in (FIRST, L_U1 - i))
        n.bohle((p + q) / 2, q - p, Q, (q - p).length, .06, .12, None, "e")
    # Pfosten und Unterzug am Gang
    for u in (2.45, 4.85, FIRST - .03):
        n.bohle((u, L_W0 + .02, (BODEN + vo - .12) / 2), Z, U, vo - .12 - BODEN, .10, .10)
        for s in ((-1, 1) if u < 7 else (-1,)):
            n.bohle((u + s * .22, L_W0 + .02, vo - .36), Vector((s, 0, 1)), Q, .62, .06, .06)
    for j in range(3):
        n.bohle((GANG_U0 + 2.49 * (j + .5), L_W0 + .02, vo - .06), U, Z, 2.49, .12, .08)
    # Boden: Dielen auf dem ganzen Gang und im Lager, dazu die Schwelle in der Rückwand des Shops
    b = .145
    zeilen = math.ceil((L_W1 - i - GANG_W0) / b)
    for j in range(zeilen):
        w = GANG_W0 + b * (j + .5)
        links = GANG_U0 + .04 if w < L_W0 + .06 else L_U0 + i
        rechts = 7.5 if w < 7.66 else L_U1 - i
        u = links
        L = r.uniform(1.4, 3.4)
        while u < rechts - .01:
            e = min(rechts, u + L)
            e = rechts if rechts - e < .5 else e
            n.bohle(((u + e) / 2, w, BODEN - .014 + r.uniform(-.002, .001)), U, Q, e - u - .004, b - .007, .028, r.randrange(7), "ue")
            u, L = e, r.uniform(2.4, 3.6)
    n.quad([(GANG_U0, GANG_W0, BODEN - .028), (L_U1, GANG_W0, BODEN - .028), (L_U1, L_W1, BODEN - .028), (GANG_U0, L_W1, BODEN - .028)], [(0, 0), (1, 0), (1, 1), (0, 1)], SCHWARZ, Z)
    n.quad([(L_U0, L_W0, BODEN - .028), (GANG_U0, L_W0, BODEN - .028), (GANG_U0, L_W1, BODEN - .028), (L_U0, L_W1, BODEN - .028)], [(0, 0), (1, 0), (1, 1), (0, 1)], SCHWARZ, Z)
    o0, o1, oz = OEFFNUNG
    n.bohle(((o0 + o1) / 2, 7.20, oz + .05), U, Z, o1 - o0 + .24, .14, .10)
    for u in (o0 - .04, o1 + .04):
        n.bohle((u, 7.225, (BODEN + oz) / 2), Z, U, oz - BODEN, .10, .06)
    n.bohle(((o0 + o1) / 2, 7.225, BODEN + .004), U, Q, o1 - o0, .11, .018)           # Schwelle
    ueberdachung(n)
    einrichtung(n)
    return n.einsetzen("Shop_Lager")


def ueberdachung(n):
    """Selbstgebaut: Kanthölzer von der Shop-Wand zum Lagerdach, darauf eine Reihe weißer Wellplatten, mit zwei Latten festgeschraubt"""
    r = n.rnd
    z = lambda w: 3.05 - (w - GANG_W0) * .085
    rechts = FIRST - .06
    n.bohle((3.72, GANG_W0 + .035, z(GANG_W0) - .16), U, Z, 7.4, .12, .06)
    for j in range(7):
        u = .16 + j * 1.17
        p, q = Vector((u, GANG_W0, z(GANG_W0) - .065)), Vector((u, L_W0 + .10, z(L_W0 + .10) - .065))
        n.bohle((p + q) / 2, q - p, U, (q - p).length, .06, .08)
    for j in range(7):
        u = -.08 + j * (rechts + .08) / 7
        breit = (rechts + .08) / 7 + (.07 if j < 6 else 0)
        e = L_W0 + .20 + r.uniform(-.05, .05)
        heb, kipp = .008 + (j % 2) * .010 + r.uniform(0, .004), r.uniform(-.004, .008)
        n.welle((u, GANG_W0 + .012, z(GANG_W0) + heb), (u + breit, GANG_W0 + .012, z(GANG_W0) + heb + kipp), (u, e, z(e) + heb), GRAU if j == 0 else WEISS)
    for w in (7.50, 8.02):
        for m in (1.85, 5.55):
            n.bohle((m, w, z(w) + .050), U, Q, 3.68, .07, .03)


def regal(n, u0, u1, w, tief, hoehen):
    for u in (u0, (u0 + u1) / 2, u1):
        for s in (0, tief):
            n.bohle((u, w - s, BODEN + (hoehen[-1] + .12) / 2), Z, U, hoehen[-1] + .12, .06, .045)
    for z in hoehen:
        for k in range(3):
            n.bohle(((u0 + u1) / 2, w - tief * (k + .5) / 3, BODEN + z), U, Q, u1 - u0 + .06, tief / 3 - .012, .026)


def kiste(n, u, w, z, a=.52, b=.36, h=.28, g=0):
    """Holzkiste aus Latten, oben offen"""
    x = dreh(g)
    y = Z.cross(x)
    m = Vector((u, w, z))
    for s in (-1, 1):
        for k in range(3):
            n.bohle(m + y * s * (b / 2 - .008) + Z * (h * (k + .5) / 3), x, Z, a, h / 3 - .014, .014, None, "e")
            n.bohle(m + x * s * (a / 2 - .008) + Z * (h * (k + .5) / 3), y, Z, b - .03, h / 3 - .014, .014, None, "e")
    n.kasten(m + Z * .012, x, y, (a - .03, b - .03, .02), SCHWARZ, "u")


def box(n, u, w, z, a, b, h, mat, g=0):
    """Kunststoffkiste mit Deckel und Griffmulden"""
    x = dreh(g)
    y = Z.cross(x)
    m = Vector((u, w, z))
    n.kasten(m + Z * h * .46, x, y, (a - .03, b - .03, h * .92), mat, "u")
    n.kasten(m + Z * (h * .96), x, y, (a, b, h * .10), LACK if mat == SCHWARZ else SCHWARZ)
    n.kasten(m - y * (b / 2 - .012) + Z * h * .70, x, y, (.13, .012, .035), LACK if mat == SCHWARZ else SCHWARZ)


def einrichtung(n):
    """Regale, Kisten und Schirmstangen; die Bretter im Ständer links sind Spiel-Modelle (bretter())"""
    r = n.rnd
    hinten = L_W1 - .10
    # Ständer für die Bretter (u .1 bis 2.7) an der Rückwand
    for z in (.42, 1.22):
        n.bohle((1.35, hinten - .06, BODEN + z), U, Z, 2.9, .09, .035)
    n.bohle((1.35, hinten - .42, BODEN + .035), U, Q, 2.9, .07, .06)
    regal(n, 3.35, 5.75, hinten, .55, (.12, .72, 1.32, 1.92))
    regal(n, 6.45, 8.95, hinten, .55, (.12, .72, 1.32, 1.92))
    for a in (3.35, 6.45):
        for z in (.12, .72, 1.32, 1.92):
            u = a + .34
            while u < a + 2.2:
                if r.random() < .72:
                    h = r.choice((.22, .28, .33)) if z < 1.9 else .2
                    art = r.random()
                    if art < .40:
                        kiste(n, u, hinten - .28, BODEN + z + .013, .50, .38, h, r.uniform(-5, 5))
                    else:
                        box(n, u, hinten - .28, BODEN + z + .013, .50, .38, h, LACK if art < .68 else SCHWARZ, r.uniform(-5, 5))
                u += .60
    # Links hinten: Kisten und Schirmstangen
    for u, w, k, art in ((-2.2, 8.4, 0, SCHWARZ), (-2.2, 8.4, 1, LACK), (-2.2, 8.95, 0, LACK), (-1.55, 8.4, 0, SCHWARZ)):
        box(n, u, w, BODEN + k * .34, .58, .40, .33, art, 90 + r.uniform(-4, 4))
    for k in range(5):
        n.rohr((-2.42 + k * .09, L_W1 - .19, BODEN), (-2.40 + k * .09, L_W1 - .09, 2.25 - k * .08), .022, LACK if k % 2 else STAHL, 8)
    # rechts am Ende des Gangs: Kisten übereinander
    kiste(n, 9.2, 8.15, BODEN, .60, .42, .32, 90)
    kiste(n, 9.18, 8.17, BODEN + .33, .60, .42, .32, 86)


def bretter():
    """[(Design, Matrix)] im Ständer an der Rückwand des Lagers: hochkant angelehnt, mal Ober-, mal Unterseite vorn"""
    out = []
    lehn = Vector((0, .16, 1)).normalized()
    for i in range(8):
        norm = Vector((0, -1, .16)).normalized()
        s = 1 if i % 3 else -1
        quer = lehn.cross(norm)
        m = Vector((.22 + i * .335, L_W1 - .40, BODEN + .075)) + lehn * .745
        out.append(((3, 0, 4, 1, 2, 0, 3, 4)[i], Matrix(((quer.x * s, lehn.x, norm.x * s, m.x), (quer.y * s, lehn.y, norm.y * s, m.y), (quer.z * s, lehn.z, norm.z * s, m.z), (0, 0, 0, 1)))))
    return out


# ---------------------------------------------------------------- Master

def alte_flaechen_weg():
    """Die einfarbigen Dachflächen der Gebäude (je eine große Fläche); Unterseiten und Kanten bleiben"""
    import bmesh
    aus = {}
    for name, mat, z0 in (("Erdgeschoss", "ShopN_Dachpappe", 2.8), ("Aufbau", "ShopN_Dachpappe", 5.5), ("Reihe_links", "ShopN_Plane", 2.8), ("Seitendach", "ShopN_Plane", 2.3), ("Lagercontainer", "Shop_Dach_weiss", 2.6)):
        me = bpy.data.objects[name].data
        i = me.materials.find(mat)
        if i < 0:
            continue
        bm = bmesh.new()
        bm.from_mesh(me)
        weg = [f for f in bm.faces if f.material_index == i and f.calc_area() > 5 and abs(f.normal.z) > .8 and (WELT.inverted() @ f.calc_center_median()).z > z0]
        aus[name] = len(weg)
        bmesh.ops.delete(bm, geom=weg, context="FACES")
        bm.to_mesh(me)
        bm.free()
        me.update()
    return aus


def umkleide():
    """Umkleide-Container nach hinten verlängern: die Rückseite wandert auf UMKLEIDE, die Wände setzt build_bretter.py neu"""
    me = bpy.data.objects["Lagercontainer"].data
    inv = WELT.inverted()
    P = [inv @ v.co for v in me.vertices]
    ende = max(p.y for p in P) - .03                   # Bretter stehen 3 cm vor
    for v, p in zip(me.vertices, P):
        if p.y > 6:
            v.co = WELT @ Vector((p.x, p.y + UMKLEIDE - ende, p.z))
    me.update()
    return round(UMKLEIDE - ende, 3)


def bretter_setzen():
    col = bpy.data.collections["Neu_shop_innen"]
    for o in [o for o in col.objects if o.get("lager")]:
        bpy.data.objects.remove(o)
    for d, M in bretter():
        ob = bpy.data.objects.new("brett_%d_shop" % d, bpy.data.meshes["brett_%d_shop" % d])
        ob["boden"], ob["lager"] = False, True
        col.objects.link(ob)
        ob.matrix_world = WELT @ M


def baeume():
    g = bpy.data.objects["Gelaende_Kern"]
    for name, (u, w) in BAEUME.items():
        o = bpy.data.objects.get(name)
        if o is None:
            continue
        p = WELT @ Vector((u, w, 0))
        ok, ort, _n, _i = g.ray_cast(g.matrix_world.inverted() @ Vector((p.x, p.y, 60)), Vector((0, 0, -1)))
        if ok:
            alt = g.ray_cast(g.matrix_world.inverted() @ Vector((o.location.x, o.location.y, 60)), Vector((0, 0, -1)))
            o.location = (p.x, p.y, o.location.z - (g.matrix_world @ alt[1]).z + (g.matrix_world @ ort).z)


def auf_master(ordner):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    for name, datei in zip((GRAU, BRAUN, WEISS), BILDER):
        material(ordner, name, datei)
    weg = alte_flaechen_weg()
    weg["Umkleide"] = umkleide()
    s = importlib.util.spec_from_file_location("bretter_helfer", os.path.join(HIER, "build_bretter.py"))
    b = importlib.util.module_from_spec(s)
    s.loader.exec_module(b)
    b.waende()
    a, l = daecher(), lager()
    bretter_setzen()
    baeume()
    bpy.context.view_layer.update()
    return weg, len(a.data.polygons), len(l.data.polygons)


if __name__ == "__main__":
    bilder(sys.argv[sys.argv.index("--") + 1])
