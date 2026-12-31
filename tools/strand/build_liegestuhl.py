# Klappbarer Liegestuhl auf dem Dach vor dem Obergeschoss (nach Fotos des Nutzers): schwarzes Stahlgestell mit Rasten für die Stütze,
# durchhängendes Tuch. Auf dem Foto trägt das Tuch eine fremde Marke, hier steht WAKEPORT darauf; Farben und Zacken wie auf dem Foto.
# Ein Bild für alles: Vorderseite und Rückseite des Tuchs, daneben Lack und Kunststoff. Farbe, Relief (Normalen) und Rauheit kommen aus
# demselben gerechneten Höhenbild, keine fremden Bilder.
# Material "Stoff_Liege" = Tuch in Ruhelage, für den Wind: UV-Ebene "Wind" = (0, Beweglichkeit 0..1); "Liegestuhl" = Gestell.
# 1) blender -b --factory-startup --python tools/strand/build_liegestuhl.py -- ZIEL.blend [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__", __file__ gesetzt), in_master(ZIEL.blend); ein zweiter Lauf tauscht nur das Netz.
#    Weitere Liegen: im Master kopieren.
# Achsen: x = quer, -y = Blickrichtung des Sitzenden, z = 0 am Boden.
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HIER = os.path.dirname(os.path.abspath(__file__))
S, W, H = 1100, 2048, 1536                        # Pixel je Meter, Bildgröße
TB, TL = .50, 1.36                                # Tuch: Breite, Länge im Bild
VORN, HINTEN, LACK, GUMMI = (.01, .01), (.53, .01), (1.06, .01), (1.40, .01)     # Ecken der Felder im Bild (m)
R = .0115                                         # Rohr
HALB_A, HALB_B, HALB_C = .300, .272, .328         # halbe Breite: Lehnenrahmen, Sitzrahmen, Stütze
A0, A1 = (.50, .93), (-.42, .0125)                # Lehnenrahmen (y, z): oben hinten, vorne am Boden
B0, B1 = (-.50, .43), (.64, .0125)                # Sitzrahmen: Sitzkante vorne, hinten am Boden
STOFF, REST, BILD = "Stoff_Liege", "Liegestuhl", "Liegestuhl"
PLATZ = (2.2, 1.18, 2.903, 8.0)                   # Hauskoordinaten u, w, z und Drehung in Grad


def helfer():
    """Schrift und Dreiecke aus dem Skript des schwarzen Schirms"""
    s = importlib.util.spec_from_file_location("schirm_helfer", os.path.join(HIER, "build_schirm_schwarz.py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    m.S, m.W, m.H = S, W, H
    return m


# ------------------------------------------------------------------ Bilder
def druck(m):
    """Deckung je Farbe auf der Vorderseite: oben das Logo, auf der Sitzfläche Zacken"""
    fett = bpy.data.fonts.load("C:/Windows/Fonts/ariblk.ttf")
    x, y = VORN[0] + TB / 2, VORN[1] + .27
    weiss = m.wort("WAKE", x - .105, y, .185, .062, fett) + m.wort("P", x + .020, y, .040, .062, fett) + m.wort("RT", x + .152, y, .088, .062, fett)
    gruen = m.oval(x + .074, y, .028, .032)
    weiss += m.kasten(x, y + .052, .40, .007) + m.kasten(x, y - .052, .40, .007)

    def zacke(y0, dick, spitze):
        o = []
        for s in (-1, 1):
            a, b = (x, VORN[1] + y0 + spitze), (x + s * TB / 2, VORN[1] + y0)
            p = [np.array(q) for q in (a, b, (b[0], b[1] + dick), (a[0], a[1] + dick))]
            o += [np.array([p[0], p[1], p[2]]), np.array([p[0], p[2], p[3]])]
        return o
    gelb, dunkel = zacke(.74, .17, .16), zacke(.97, .10, .16)
    weiss += zacke(.70, .035, .16) + zacke(.915, .05, .16) + zacke(1.09, .03, .16)
    return [m.maske(t) for t in (gelb, dunkel, weiss, gruen)]


def bilder():
    m = helfer()
    lagen = druck(m)
    rng = np.random.default_rng(23)

    def rausch(ry, rx=None):
        rx = ry if rx is None else rx
        fy, fx = np.fft.fftfreq(H)[:, None], np.fft.fftfreq(W)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((H, W))) * np.exp(-2 * np.pi ** 2 * ((ry * fy) ** 2 + (rx * fx) ** 2))).real
        return (a / a.std()).astype(np.float32)
    Y, X = (np.mgrid[0:H, 0:W].astype(np.float32) + .5) / S
    py, px = np.mgrid[0:H, 0:W]
    fein, mittel, gross = rausch(.8), rausch(9), rausch(90)
    # --- Tuch: Leinwandbindung (4 Pixel je Faden), taupe-grau, sonnengebleicht
    kett = ((px // 3 + py // 3) % 2).astype(np.float32)
    t = (kett - .5) * .9 + .25 * fein
    f = np.empty((H, W, 3), np.float32)
    f[:] = (.565, .520, .515)
    farben = ((.86, .72, .16), (.30, .285, .30), (.90, .89, .87), (.42, .69, .28))
    vorn = X < .52
    for lage, c in zip(lagen, farben):
        k = (lage * (1 - .10 * np.clip(rausch(1.6) * .5 - .2, 0, 1)))[..., None]
        f = f * (1 - k) + np.array(c, np.float32) * k
    # Rückseite: der Druck scheint gespiegelt und blass durch
    b, a0, b0 = round(TB * S), round(VORN[0] * S), round(HINTEN[0] * S)
    grund = np.array((.565, .520, .515), np.float32)
    f[:, b0:b0 + b] = grund * 1.04 + (f[:, a0:a0 + b][:, ::-1] - grund) * .20
    f *= (1 + .030 * (kett - .5) * 2 + .030 * fein + .030 * mittel + .035 * gross)[..., None]
    r = .84 + .02 * mittel + .02 * fein
    for x0 in (VORN[0], HINTEN[0]):                          # Säume: seitlich 1,5 cm umgenäht, oben und unten Tunnel
        d = np.minimum(np.abs(X - x0 - .015), np.abs(X - x0 - TB + .015)) * S
        q = np.minimum(np.abs(Y - .01 - .075), np.abs(Y - .01 - TL + .075)) * S
        feld = (X > x0 - .005) & (X < x0 + TB + .005)
        for e, lauf in ((d, py), (q, px)):
            stich = np.exp(-(e / 1.5) ** 2) * (lauf % 11 < 7) * feld
            t += 1.6 * stich - 1.1 * np.exp(-((e - 4) / 2.0) ** 2) * feld
            f = f * (1 - .22 * np.exp(-((e - 3) / 2.5) ** 2) * feld)[..., None] + .10 * stich[..., None]
        rand = np.minimum(X - x0, x0 + TB - X)
        f *= (1 - .16 * np.exp(-(rand / .007) ** 2) * feld)[..., None]
    f *= (1 - .10 * np.clip(rausch(34, 20) - .9, 0, 1))[..., None]                 # Flecken vom Regen
    # --- Lack: schwarz, matt, feine Kratzer, an Stößen etwas Rost
    lack = X > LACK[0] - .01
    kratz = np.clip(rausch(60, .7) * .6 + rausch(.7, 12) * .5 - 1.9, 0, 1)
    rost = np.clip(rausch(5, 4) + .5 * mittel - 2.5, 0, 1)
    g = np.array((.050, .050, .053), np.float32) * (1 + .18 * mittel + .10 * fein)[..., None]
    g = g * (1 - kratz[..., None]) + np.array((.24, .24, .245), np.float32) * kratz[..., None]
    g = g * (1 - rost[..., None]) + np.array((.30, .155, .085), np.float32) * rost[..., None]
    f = np.where(lack[..., None], g, f)
    r = np.where(lack, .42 + .05 * mittel + .10 * kratz + .35 * rost, r)
    t = np.where(lack, .10 * fein + .25 * mittel - .5 * kratz + .5 * rost, t)
    # --- Kunststoff: Rasten, Kappen und Füße
    gummi = X > GUMMI[0] - .01
    f = np.where(gummi[..., None], np.array((.036, .036, .038), np.float32) * (1 + .12 * mittel + .10 * fein)[..., None], f)
    r = np.where(gummi, .66 + .04 * fein, r)
    t = np.where(gummi, .30 * fein, t)
    nx, ny = -(np.roll(t, -1, 1) - np.roll(t, 1, 1)) * .30, (np.roll(t, -1, 0) - np.roll(t, 1, 0)) * .30
    n = np.stack([nx, ny, np.ones_like(t)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return np.clip(f, 0, 1), n * .5 + .5, np.repeat(np.clip(r, .25, 1)[..., None], 3, -1)


# ------------------------------------------------------------------ Netz
class Netz:
    def __init__(self):
        self.v, self.f, self.uv, self.wind, self.mat, self.glatt = [], [], [], [], [], []

    def dazu(self, ecken, bild, m=1, rund=True, frei=None):
        self.f.append(list(ecken))
        self.uv.append([(x * S / W, 1 - y * S / H) for x, y in bild])
        self.wind.append(frei or [0] * len(ecken))
        self.mat.append(m)
        self.glatt.append(rund)

    def rohr(self, punkte, r, feld=LACK, n=10, deckel=True, platt=1.0):
        """Rohr entlang eines Wegs; platt < 1 = ovales Profil"""
        P = [Vector(p) for p in punkte]
        ringe, weg = [], 0.0
        seite = None
        for i, p in enumerate(P):
            d = ((P[min(i + 1, len(P) - 1)] - p).normalized() + (p - P[max(i - 1, 0)]).normalized()).normalized()
            seite = d.orthogonal().normalized() if seite is None else (seite - d * seite.dot(d)).normalized()
            q = d.cross(seite)
            weg += (p - P[i - 1]).length if i else 0
            ringe.append((len(self.v), weg))
            self.v += [p + seite * math.cos(math.tau * j / n) * r + q * math.sin(math.tau * j / n) * r * platt for j in range(n)]
        um = math.tau * r
        for (a, la), (b, lb) in zip(ringe, ringe[1:]):
            for j in range(n):
                k = (j + 1) % n
                x0, x1 = feld[0] + um * j / n, feld[0] + um * (j + 1) / n
                self.dazu((a + j, a + k, b + k, b + j), ((x0, feld[1] + la % 1.2), (x1, feld[1] + la % 1.2), (x1, feld[1] + la % 1.2 + lb - la), (x0, feld[1] + la % 1.2 + lb - la)))
        if deckel:
            for (a, _), s in ((ringe[0], -1), (ringe[-1], 1)):
                o = len(self.v)
                self.v += self.v[a:a + n]
                e = range(o, o + n) if s > 0 else range(o + n - 1, o - 1, -1)
                self.dazu(e, [(GUMMI[0] + .05 + r * math.cos(math.tau * j / n), GUMMI[1] + .05 + r * math.sin(math.tau * j / n)) for j in range(n)], 1, False)

    def klotz(self, mitte, a, b, masse, feld=GUMMI):
        m, a = Vector(mitte), Vector(a).normalized()
        b = (Vector(b) - a * a.dot(Vector(b))).normalized()
        c = a.cross(b)
        for n, p, q, x, y, t in ((c, a, b, 0, 1, 2), (-c, b, a, 1, 0, 2), (a, b, c, 1, 2, 0), (-a, c, b, 2, 1, 0), (b, c, a, 2, 0, 1), (-b, a, c, 0, 2, 1)):
            z, o = m + n * masse[t] / 2, len(self.v)
            self.v += [z + p * s * masse[x] / 2 + q * h * masse[y] / 2 for s, h in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.dazu(range(o, o + 4), [(feld[0] + .02 + s * masse[x], feld[1] + .02 + h * masse[y]) for s, h in ((0, 0), (1, 0), (1, 1), (0, 1))], 1, False)


def bogen(p, ecke, q, r=.045, n=5):
    """Runde Ecke zwischen zwei Rohrstücken"""
    p, e, q = Vector(p), Vector(ecke), Vector(q)
    a, b = e + (p - e).normalized() * r, e + (q - e).normalized() * r
    return [a.lerp(e, t).lerp(e.lerp(b, t), t) for t in (i / n for i in range(n + 1))]


def netz():
    n = Netz()
    yz = lambda x, p: Vector((x, p[0], p[1]))
    auf = lambda a, b, t: (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
    # Lehnenrahmen und Sitzrahmen: zwei Holme, oben eine Querstange, am Boden rund durchgezogen
    for halb, o, u in ((HALB_A, A0, A1), (HALB_B, B0, B1)):
        n.rohr([yz(-halb, o)] + bogen(yz(-halb, o), yz(-halb, u), yz(halb, u)) + bogen(yz(-halb, u), yz(halb, u), yz(halb, o)) + [yz(halb, o)], R)
        n.rohr([yz(-halb, o), yz(halb, o)], R * .92)
        for s in (-1, 1):                                    # Kappen an den Enden
            d = (yz(0, o) - yz(0, u)).normalized()
            n.rohr([yz(s * halb, o) - d * .030, yz(s * halb, o) + d * .016], R * 1.28, GUMMI)
            n.klotz(yz(s * (halb - .09), u) + Vector((0, 0, -.004)), (1, 0, 0), (0, 1, 0), (.05, .03, .017))     # Füße
    # Drehpunkte: Kreuzung der Rahmen und Stütze
    da, db = (A1[0] - A0[0], A1[1] - A0[1]), (B1[0] - B0[0], B1[1] - B0[1])
    t = ((B0[0] - A0[0]) * db[1] - (B0[1] - A0[1]) * db[0]) / (da[0] * db[1] - da[1] * db[0])
    kreuz, fest = auf(A0, A1, t), auf(A0, A1, .36)
    for s in (-1, 1):
        n.rohr([yz(s * (HALB_B - .016), kreuz), yz(s * (HALB_A + .018), kreuz)], .0055, LACK, 8)
        n.rohr([yz(s * (HALB_A - .016), fest), yz(s * (HALB_C + .016), fest)], .0055, LACK, 8)
    # Rasten: gezahnte Leisten auf dem Sitzrahmen, die Stütze liegt in der zweiten Raste
    hoch = Vector((0, -db[1], db[0])).normalized()
    hoch = hoch if hoch.z > 0 else -hoch
    lauf = Vector((0, db[0], db[1])).normalized()
    a = yz(0, auf(B0, B1, .70))
    for s in (-1, 1):
        x = Vector((s * HALB_B, 0, 0))
        n.klotz(a + x + lauf * .10 + hoch * (R + .004), lauf, (1, 0, 0), (.30, .020, .014))
        for k in range(6):
            n.klotz(a + x + lauf * (-.035 + k * .054) + hoch * (R + .024) + lauf * .004, lauf * .35 + hoch, (1, 0, 0), (.036, .018, .017))
    rast = a + lauf * (-.035 + 2.5 * .054) + hoch * (R + .024)
    ru = (rast.y, rast.z)
    n.rohr([yz(-HALB_C, fest)] + bogen(yz(-HALB_C, fest), yz(-HALB_C, ru), yz(HALB_C, ru)) + bogen(yz(-HALB_C, ru), yz(HALB_C, ru), yz(HALB_C, fest)) + [yz(HALB_C, fest)], R * .9)
    # Tuch: hängt zwischen den Querstangen, quer leicht muldig; Vorder- und Rückseite 2 mm auseinander, um die Stangen gelegt
    LAENGS, QUER = 26, 8
    p0, p3 = Vector((A0[0], A0[1])), Vector((B0[0], B0[1]))
    p1, p2 = Vector((.24, .36)), Vector((-.10, .07))
    kurve = []
    for i in range(LAENGS + 1):
        k = i / LAENGS
        kurve.append(p0 * (1 - k) ** 3 + p1 * 3 * k * (1 - k) ** 2 + p2 * 3 * k * k * (1 - k) + p3 * k ** 3)
    laenge = [0.0]
    for p, q in zip(kurve, kurve[1:]):
        laenge.append(laenge[-1] + (q - p).length)
    ges = laenge[-1]
    for seite in (1, -1):
        o = len(n.v)
        feld = VORN if seite > 0 else HINTEN
        for i, p in enumerate(kurve):
            d = (kurve[min(i + 1, LAENGS)] - kurve[max(i - 1, 0)]).normalized()
            nor = Vector((d.y, -d.x)) if d.x < 0 else Vector((-d.y, d.x))
            nor = nor if nor.y > 0 or nor.x < 0 else -nor                              # zum Sitzenden hin
            rolle = R * max(0, 1 - min(laenge[i], ges - laenge[i]) / .045)            # am Rand liegt es außen um die Stange
            for j in range(QUER + 1):
                q = j / QUER * 2 - 1
                mulde = -.020 * (1 - q * q) * math.sin(math.pi * i / LAENGS) + .005 * abs(q) ** 5
                z = p + nor * (mulde + seite * (.0011 + rolle))
                n.v.append(Vector((q * TB / 2 * (1 - .012 * math.sin(math.pi * i / LAENGS)), z.x, z.y)))
        z = QUER + 1
        for i in range(LAENGS):
            for j in range(QUER):
                e = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
                e = e if seite < 0 else e[::-1]
                bild = [(feld[0] + (b / QUER if seite > 0 else 1 - b / QUER) * TB, feld[1] + laenge[a_] / ges * TL) for a_, b in e]
                n.dazu([o + a_ * z + b for a_, b in e], bild, 0, True, [.35 * math.sin(math.pi * a_ / LAENGS) * (1 - .5 * abs(b / QUER * 2 - 1)) for a_, b in e])
    # Tuch um die beiden Stangen
    for p in (A0, B0):
        n.rohr([(-TB / 2, p[0], p[1]), (TB / 2, p[0], p[1])], R + .0012, (VORN[0], .10), 10, False)
        for k in range(10):                                   # quer im Bild, oben im unbedruckten Saum
            j = 9 - k
            n.mat[-1 - k] = 0
            n.uv[-1 - k] = [((VORN[0] + x) * S / W, 1 - (VORN[1] + y) * S / H) for x, y in ((0, j * .0072), (0, (j + 1) * .0072), (TB, (j + 1) * .0072), (TB, j * .0072))]
    return n


def objekt(mats):
    n = netz()
    me = bpy.data.meshes.new("liegestuhl")
    me.from_pydata(n.v, [], n.f)
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", n.mat)
    me.polygons.foreach_set("use_smooth", n.glatt)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array([p for q in n.uv for p in q], np.float32).ravel())
    me.uv_layers.new(name="Wind").data.foreach_set("uv", np.array([(0, x) for q in n.wind for x in q], np.float32).ravel())
    me.uv_layers.active_index = 0
    me.validate()
    me.update()
    return bpy.data.objects.new("liegestuhl", me)


def bauen(ziel, vorschau=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = helfer()
    ordner = os.path.dirname(os.path.abspath(ziel))
    ims = [m.bild(BILD + e, a, os.path.join(ordner, BILD.lower() + e + ".jpg"), not e) for e, a in zip(("", "_normal", "_rau"), bilder())]
    ob = objekt([m.material(STOFF, ims, True), m.material(REST, ims, False)])
    bpy.context.scene.collection.objects.link(ob)
    print("LIEGESTUHL", len(ob.data.polygons), "Flächen", [round(x, 2) for x in ob.dimensions])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(ziel))
    if vorschau:
        sc = bpy.context.scene
        sc.world = bpy.data.worlds.new("w")
        sc.world.use_nodes = True
        bg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
        bg.inputs[0].default_value, bg.inputs[1].default_value = (.7, .82, 1, 1), .7
        so = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
        so.data.energy, so.data.angle, so.rotation_euler = 3.0, .01, (.7, .3, .5)
        me = bpy.data.meshes.new("b")
        me.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
        k = bpy.data.objects.new("k", bpy.data.cameras.new("k"))
        for o in (so, bpy.data.objects.new("b", me), k):
            sc.collection.objects.link(o)
        sc.camera, k.data.lens = k, 50
        sc.render.engine, sc.cycles.samples, sc.cycles.use_denoising = "CYCLES", 16, True
        sc.render.resolution_x, sc.render.resolution_y, sc.view_settings.view_transform = 700, 700, "Standard"
        for i, (p, z) in enumerate((((1.3, 1.9, 1.5), (0, .05, .42)), ((-1.1, -2.0, 1.25), (0, 0, .42)), ((2.5, 0, .5), (0, .05, .45)), ((.3, -.9, 1.15), (0, .15, .45)))):
            k.location = p
            k.rotation_euler = (Vector(z) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = vorschau + "%d.png" % i
            bpy.ops.render.render(write_still=True)


def in_master(ziel):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    c = bpy.data.collections.get("Neu_liegestuhl")
    if c is None:
        c = bpy.data.collections.new("Neu_liegestuhl")
        bpy.data.collections["Strand_Objekte"].children.link(c)
    for n in (STOFF, REST):                                  # alte Fassung weicht der neuen
        m = bpy.data.materials.get(n)
        if m:
            m.name = n + "_alt"
    for e in ("", "_normal", "_rau"):
        im = bpy.data.images.get(BILD + e)
        if im:
            im.name = im.name + "_alt"
    with bpy.data.libraries.load(ziel) as (_, b):
        b.objects = ["liegestuhl"]
    neu = b.objects[0]
    alt = [o for o in c.objects if o.type == "MESH"]
    if alt:
        for o in alt:
            o.data = neu.data
        bpy.data.objects.remove(neu)
    else:
        c.objects.link(neu)
        g = math.radians(-14)
        welt = Matrix(((math.sin(g), math.cos(g), 0, 29.36), (-math.cos(g), math.sin(g), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))
        u, w, z, grad = PLATZ
        neu.matrix_world = welt @ Matrix.Translation((u, w, z)) @ Matrix.Rotation(math.radians(grad), 4, "Z")
        neu["boden"] = False
        alt = [neu]
    for m in [m for m in bpy.data.materials if m.name in (STOFF + "_alt", REST + "_alt")]:
        bpy.data.materials.remove(m)
    for im in [i for i in bpy.data.images if i.name.startswith(BILD) and i.name.endswith("_alt")]:
        bpy.data.images.remove(im)
    return [o.name for o in alt]


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    bauen(a[0], a[1] if len(a) > 1 else None)
