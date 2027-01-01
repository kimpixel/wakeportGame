# Leih-SUPs am Schwimmsteg_7 (alle gleich, aufblasbar, nach Fotos des Nutzers; ohne fremde Marken, Schrift WAKEPORT) und zweite gelbe
# Bojenleine zum Badebereich (Verlauf aus dem Hessen-Luftbild dop_wide.jpg, Bojen wie die vorhandene Leine in scripts/beach.gd).
#   sup             Brett 3,10 x 0,84 x 0,15 m, Nose = Blender +Y (Spiel -Z), Ursprung = Mitte auf der Wasserlinie (schwimmt!)
#   sup_leine       Festmacher vom Heckring zum Steg, gleicher Ursprung wie das Brett; UV-Ebene "Wind": v = 0 am Steg, 1 am Brett
#   sup_paddel      Verstellpaddel, Ursprung am Blattende, Griff nach oben (wird im Shop ausgegeben, liegt nie am Steg)
#   bojenleine_N    Abschnitte zu ca. 40 m, Ursprung in der Mitte auf der Wasserlinie
# 1) blender -b --factory-startup --python tools/strand/build_sup.py -- ZIEL.blend [ORDNER_RELIEF|-] [VORSCHAU-PRÄFIX]
#    nur das Paddel fürs Spiel: … -- paddel assets/characters/sup_paddel.glb
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend)
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

LANG, BREIT, DICK = 3.10, .84, .15
TIEFGANG = .04
R = DICK / 2
S, W, H = 620, 2048, 1536              # Pixel je Meter, Bildgröße
Y0 = 1.62                              # m links vom Ursprung im Bild
REIHE = {"deck": 0, "boden": 544, "rechts": 1088, "links": 1248, "rest": 1408}
FELD = {"schwarz": 0, "stahl": 256, "schnur": 512, "seil": 768, "blau": 1280, "schaum": 1536, "blatt": 1792}
STEG = "Schwimmsteg_7"
# Platz am Steg: Seite (+1 = T2, -1 = Schuppen), Abstand von der Stegmitte zum See hin, Verdrehung in Grad (leicht unordentlich).
# Acht Plätze, zwei sind frei: diese Bretter sind mit Leuten unterwegs.
PLAETZE = [(1, -1.95, 3), (1, -.6, -4), (1, .75, 2), (-1, -.6, -3), (-1, .75, 4), (-1, 2.1, -2)]


def halb(y):
    """halbe Breite an der Stelle y (Heck -1,55 … Nose +1,55)"""
    s = np.asarray(y) / (LANG / 2)
    p, q = np.where(s > 0, 2.3, 2.5), np.where(s > 0, .60, .62)
    return BREIT / 2 * np.clip(1 - np.abs(s) ** p, 0, 1) ** q


def bug(y):
    """Aufbiegung"""
    return .13 * max(0, (y - .55) / 1.0) ** 2 + .025 * max(0, (-y - .9) / .65) ** 2


# ------------------------------------------------------------------ Bilder
def text_maske(text, hoehe):
    """Schrift aus Blenders eingebauter Schrift, als Maske (Zeile 0 = oben), hoehe in Pixeln"""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.space_character, cu.offset = text, 1.12, .035
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    v = np.array([x.co[:2] for x in me.vertices])
    tri = np.array([t.vertices[:] for t in me.loop_triangles])
    bpy.data.objects.remove(ob)
    v = (v - v.min(0)) / (v[:, 1].max() - v[:, 1].min())
    k = 3
    h, w = hoehe * k, int(v[:, 0].max() * hoehe * k) + 1
    m = np.zeros((h, w), bool)
    p = np.stack([v[:, 0] * h, (1 - v[:, 1]) * h], 1)
    for a, b, c in p[tri]:
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int).clip(0)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        gy, gx = np.mgrid[y0:min(y1 + 1, h), x0:min(x1 + 1, w)] + .5
        s = [(q[0] - r[0]) * (gy - r[1]) - (q[1] - r[1]) * (gx - r[0]) for r, q in ((a, b), (b, c), (c, a))]
        m[y0:y0 + gy.shape[0], x0:x0 + gy.shape[1]] |= ((s[0] >= 0) & (s[1] >= 0) & (s[2] >= 0)) | ((s[0] <= 0) & (s[1] <= 0) & (s[2] <= 0))
    m = m[:h, :w // k * k].astype(np.float32)
    return m.reshape(hoehe, k, w // k, k).mean((1, 3))


def bilder():
    rng = np.random.default_rng(7)
    farbe, hoehe, rau = np.ones((H, W, 3), np.float32), np.zeros((H, W), np.float32), np.full((H, W), .5, np.float32)
    def weich(a, r):
        fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
        return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * r * r * (fx * fx + fy * fy))).real
    def rausch(h, w, r):
        a = weich(rng.standard_normal((h, w)), r)
        return (a / a.std()).astype(np.float32)
    def kante(d, b=1.2):                   # weiche Kante, d in Metern (> 0 = innen)
        return np.clip(d * S / b + .5, 0, 1)
    def leg(sl, maske, rgb, r=None, h=None):
        m = maske[..., None]
        farbe[sl] = farbe[sl] * (1 - m) + np.asarray(rgb, np.float32) * m
        if r is not None:
            rau[sl] = rau[sl] * (1 - maske) + r * maske
        if h is not None:
            hoehe[sl] += h * maske
    WEISS, SCHWARZ, GRAU, TUERKIS = (.89, .895, .89), (.055, .057, .062), (.29, .295, .305), (.56, .83, .76)
    gewebe = lambda gy, gx: .16 * np.sin(gx * 2 * np.pi / 5) * np.sin(gy * 2 * np.pi / 5)
    def stempel(maske_bild, sl_y, sl_x, h=544):
        a = np.zeros((h, W), np.float32)
        a[sl_y:sl_y + maske_bild.shape[0], sl_x:sl_x + maske_bild.shape[1]] = maske_bild
        return a

    # Deck: Zeile oben = -X; Pad grau mit dunklem Rand, dahinter türkis/weiße Streifen, schwarzes Heck, weiße Nose
    gy, gx = np.mgrid[0:544, 0:W].astype(np.float32)
    y, x = (gx + .5) / S - Y0, (gy + .5 - 272) / S
    sl = np.s_[0:544]
    farbe[sl], rau[sl], hoehe[sl] = WEISS, .42, gewebe(gy, gx)
    rand = halb(y) - .082 - np.abs(x)                                   # Abstand zum Rand des Pads
    vorn, hinten = .64 - .55 * (x / .4) ** 2 - y, -(-.60 - .16 * (x / .4) ** 2 - y)
    q = -.16 * (x / .4) ** 2
    pad = np.minimum(np.minimum(rand, vorn), y - (-1.40 + q))
    leg(sl, kante(pad), SCHWARZ, .82, 2.2)
    grau = np.minimum(np.minimum(rand, vorn) - .035, y - (-.62 + q))
    leg(sl, kante(grau), GRAU, .88)
    for a, b, rgb in ((-.74, -.65, TUERKIS), (-.86, -.77, WEISS), (-.98, -.89, TUERKIS)):
        leg(sl, kante(np.minimum(np.minimum(y - (a + q), (b + q) - y), rand - .012)), rgb, .8)
    raute = np.minimum(np.abs(((gx + gy * 2) / 22) % 1 - .5), np.abs(((gx - gy * 2) / 22) % 1 - .5))      # geprägte Rauten
    furche = np.clip(1 - raute * 9, 0, 1) * kante(pad - .012)
    hoehe[sl] -= 1.5 * furche
    farbe[sl] *= (1 - .28 * furche)[..., None]
    hoehe[sl] += kante(pad) * .22 * rausch(544, W, .8)
    # Logo auf der Nose: Ring mit Wellen (eigene Zeichnung)
    d = np.hypot(x, y - 1.17)
    ring = kante(.012 - np.abs(d - .098))
    for k in (-1, 0, 1):
        ring = np.maximum(ring, kante(.008 - np.abs(y - 1.17 - k * .042 - .013 * np.sin(x * 62))) * kante(.074 - d))
    leg(sl, ring, (.30, .31, .32), .5)
    # Ventil neben der Mitte, Verstärkungen unter den Ringen
    d = np.hypot(x - .0, y - 1.435)
    leg(sl, kante(.034 - d), (.50, .51, .52), .5, 2.0)
    leg(sl, kante(.020 - d), SCHWARZ, .5, -2.0)
    for px, py in ((.0, -1.47),) + tuple((sx * bx, by) for sx in (-1, 1) for bx, by in ((.25, .98), (.30, .72))):
        d = np.maximum(np.abs(x - px), np.abs(y - py)) if py > 0 else np.hypot(x - px, y - py)
        leg(sl, kante(.034 - d), (.80, .805, .80), .5, 1.2)

    # Unterseite: Zeile oben = +X; weiß, schwarzes Feld mit Schrift, Finnenkasten; vom Wasser leicht grünlich
    sl = np.s_[544:1088]
    farbe[sl], rau[sl], hoehe[sl] = (.86, .87, .85), .4, gewebe(gy, gx)
    leg(sl, kante(np.minimum(x - .03, .5 - x) * 1.0) * kante(y - .02) * kante(1.45 - (y + x * .6)), SCHWARZ, .42, .8)
    t = text_maske("WAKEPORT", 78)
    leg(sl, stempel(t, 272 + 58, int((.22 + Y0) * S)), (.90, .90, .90), .42)
    leg(sl, kante(.05 - np.hypot(x, np.maximum(np.abs(y + 1.13) - .13, 0))), SCHWARZ, .5, 1.5)
    bewuchs = np.clip(rausch(544, W, 26) * .35 + .35, 0, 1)
    farbe[sl] = farbe[sl] * (1 - .16 * bewuchs[..., None]) + np.array((.42, .44, .30), np.float32) * .16 * bewuchs[..., None]

    # Kanten: vom Heck bis vor die Mitte schwarz mit schräger Grenze, davor weiß
    for name, spiegel in (("rechts", False), ("links", True)):
        ry, rx = np.mgrid[0:160, 0:W].astype(np.float32)
        y = (rx + .5) / S - Y0
        v = (ry + .5) / 160
        sl = np.s_[REIHE[name]:REIHE[name] + 160]
        farbe[sl], rau[sl], hoehe[sl] = WEISS, .4, gewebe(ry, rx) * .6
        leg(sl, kante(.60 - .30 * (v - .2) - y) * np.clip((v - .10) * 160 / 1.5, 0, 1), SCHWARZ, .42, .8)
        t = text_maske("WAKEPORT", 58)
        a = stempel(t, 48, int((-.02 - (t.shape[1] / S) / 2 + Y0) * S), 160)
        if spiegel:
            i0 = int((-.02 + Y0) * S)
            idx = np.clip(2 * i0 - np.arange(W), 0, W - 1)
            a = a[:, idx]
        leg(sl, a, (.92, .92, .92), .4)
        naht = kante(.004 - np.abs(v - .10) * .236) + kante(.004 - np.abs(v - .93) * .236)
        hoehe[sl] += 1.0 * naht
        schmutz = np.clip((v - .60) * 2.4, 0, 1) * np.clip(rausch(160, W, 14) * .3 + .45, 0, 1)      # Wasserlinie
        farbe[sl] = farbe[sl] * (1 - .20 * schmutz[..., None]) + np.array((.40, .41, .30), np.float32) * .20 * schmutz[..., None]

    # Kleinteile
    z0 = REIHE["rest"]
    def feld(name, breite, rgb, r):
        a = np.s_[z0:H, FELD[name]:FELD[name] + breite]
        farbe[a], rau[a] = rgb, r
        return a, np.mgrid[0:H - z0, 0:breite].astype(np.float32)
    a, g = feld("schwarz", 256, SCHWARZ, .7); hoehe[a] = .5 * np.sin(g[1] * 2 * np.pi / 6)      # Gurtband
    a, g = feld("stahl", 256, (.62, .63, .64), .28); hoehe[a] = .15 * rausch(128, 256, 1)
    a, g = feld("schnur", 256, (.80, .80, .79), .8); hoehe[a] = 1.0 * np.sin((g[0] + g[1]) * 2 * np.pi / 16)
    a, g = feld("seil", 512, (.60, .47, .24), .92)                                               # gedrehtes Tauwerk
    w = np.sin((g[1] + g[0] * .5) * 2 * np.pi / 32)
    hoehe[a] = 2.4 * w + .5 * rausch(128, 512, .7)
    farbe[a] *= (.80 + .20 * w + .05 * rausch(128, 512, 1))[..., None]
    a, g = feld("blau", 256, (.05, .27, .66), .3); hoehe[a] = .1 * rausch(128, 256, 1)
    a, g = feld("schaum", 256, (.50, .51, .53), .95); hoehe[a] = .8 * rausch(128, 256, 1.2)
    a, g = feld("blatt", 256, (.06, .06, .065), .45); hoehe[a] = .3 * rausch(128, 256, 1)

    # leichte Gebrauchsspuren über alles: Ton und Rauheit fleckig, feine Kratzer
    ton = rausch(H, W, 40) * .012 + rausch(H, W, 1.0) * .008
    kratz = np.zeros((H, W), np.float32)
    for _ in range(420):
        cy, cx, l, w = rng.integers(0, 1400), rng.integers(0, W), rng.uniform(15, 90), rng.normal(0, .5)
        i = np.arange(int(l))
        kratz[np.clip(cy + i * math.sin(w), 0, 1407).astype(int), np.clip(cx + i * math.cos(w), 0, W - 1).astype(int)] = rng.uniform(.2, .8)
    farbe[:] = np.clip(farbe * (1 + ton[..., None]) + kratz[..., None] * .06, 0, 1)
    rau[:] = np.clip(rau + rausch(H, W, 30) * .03 + kratz * .15, .05, 1)
    dy, dx = np.gradient(hoehe)
    n = np.stack([-dx, dy, np.full_like(dx, 1.6)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return farbe, n * .5 + .5, np.repeat(rau[..., None], 3, 2)


def bild(name, a, pfad, farbig):
    im = bpy.data.images.new(name, W, H, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
    p = np.ones((H, W, 4), np.float32)
    p[..., :3] = a[::-1]
    im.pixels.foreach_set(p.ravel())
    bpy.context.scene.render.image_settings.quality = 93
    im.file_format, im.filepath_raw = "JPEG", pfad
    im.save()
    im.source = "FILE"
    im.reload()
    im.pack()
    return im


def material(name, farbe, relief, rau):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    def tex(im):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        return t.outputs["Color"]
    nt.links.new(tex(farbe), b.inputs["Base Color"])
    m["farbbild"] = next(n for n in nt.nodes if n.type == "TEX_IMAGE").name      # nur dieses Bild geht ins glb (master.py)
    if relief:
        nt.links.new(tex(rau), b.inputs["Roughness"])
        k = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex(relief), k.inputs["Color"])
        nt.links.new(k.outputs["Normal"], b.inputs["Normal"])
    return m


# ------------------------------------------------------------------ Netze
class Netz:
    def __init__(s):
        s.v, s.f, s.uv, s.glatt, s.mat, s.w = [], [], [], [], [], []

    def flaeche(s, punkte, uv, glatt=True, mat=0, w=None):
        s.f.append(tuple(punkte)); s.uv.append(uv); s.glatt.append(glatt); s.mat.append(mat); s.w.append(w or [0] * len(uv))

    def punkt(s, *p):
        s.v.append(p)
        return len(s.v) - 1

    def rohr(s, pfad, r, n, feld, breite=200, je_m=S, deckel=False, mat=0, wind=None, hoch=100, r2=None):
        """Rohr entlang der Punkte; Bild: Länge = u (läuft im Feld hin und her), Umfang = v"""
        pfad = [Vector(p) for p in pfad]
        ringe, lang, auf = [], [0.], None
        for i, p in enumerate(pfad):
            t = (pfad[min(i + 1, len(pfad) - 1)] - pfad[max(i - 1, 0)]).normalized()
            auf = (auf or (Vector((0, 0, 1)) if abs(t.z) < .9 else Vector((1, 0, 0))))
            a = t.cross(auf).normalized(); auf = a.cross(t).normalized()
            rr = r if r2 is None else r + (r2 - r) * i / (len(pfad) - 1)
            ringe.append([s.punkt(*(p + (a * math.cos(k * math.tau / n) + auf * math.sin(k * math.tau / n)) * rr)) for k in range(n)])
            if i:
                lang.append(lang[-1] + (p - pfad[i - 1]).length)
        for i in range(len(pfad) - 1):
            u0 = (lang[i] * je_m) % breite
            u1 = min(u0 + (lang[i + 1] - lang[i]) * je_m, breite + 20)
            w0, w1 = (wind[i], wind[i + 1]) if wind else (0, 0)
            for k in range(n):
                v0, v1 = 12 + hoch * k / n, 12 + hoch * (k + 1) / n
                q = [ringe[i][k], ringe[i][(k + 1) % n], ringe[i + 1][(k + 1) % n], ringe[i + 1][k]]
                s.flaeche(q, [ecke(feld, u0, v0), ecke(feld, u0, v1), ecke(feld, u1, v1), ecke(feld, u1, v0)], True, mat, [w0, w0, w1, w1])
        if deckel:
            for g, ring in ((ringe[0], 1), (ringe[-1], -1)):
                s.flaeche(g[::ring], [ecke(feld, 60 + 40 * math.cos(k * math.tau / n), 60 + 40 * math.sin(k * math.tau / n)) for k in range(n)][::ring], False, mat)

    def ring(s, mitte, r, d, a, b, feld, n=10, m=5, **k):
        a, b = Vector(a), Vector(b)
        s.rohr([Vector(mitte) + a * r * math.cos(i * math.tau / n) + b * r * math.sin(i * math.tau / n) for i in range(n + 1)], d, m, feld, **k)

    def bauen(s, name, mats, wind=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(s.v, [], s.f)
        lage = me.uv_layers.new(name="UVMap")
        lage.data.foreach_set("uv", [c for f in s.uv for p in f for c in p])
        if wind:
            zwei = me.uv_layers.new(name="Wind")
            zwei.data.foreach_set("uv", [c for f in s.w for p in f for c in (0., p)])
        me.polygons.foreach_set("use_smooth", s.glatt)
        me.polygons.foreach_set("material_index", s.mat)
        for m in mats:
            me.materials.append(m)
        me.validate()
        me.uv_layers.active_index = 0
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def ecke(feld, u, v):
    return ((FELD[feld] + 10 + u) / W, 1 - (REIHE["rest"] + 4 + v) / H)


def umriss():
    """Punkte des Umrisses (rechte Seite, Heck -> Nose), an den Spitzen dichter"""
    n = 33
    ys = [-LANG / 2 * math.cos(i / (n - 1) * math.pi) for i in range(n)]
    ys = [y * (.55 + .45 * abs(y) / (LANG / 2)) if abs(y) < LANG / 2 else y for y in ys]
    return [(float(halb(y)), y) for y in ys]


def brett(mat):
    m = Netz()
    rechts = umriss()
    n = len(rechts)
    rund = rechts + [(-x, y) for x, y in reversed(rechts[1:-1])]
    N = len(rund)
    # Kante: Halbkreis, nach innen versetzt; an den Spitzen bleibt die Oberfläche geschlossen
    def normale(i):
        a, b = Vector(rund[i - 1]), Vector(rund[(i + 1) % N])
        t = (b - a).normalized()
        return Vector((t.y, -t.x))
    stufen = 6
    ringe = []
    for j in range(stufen + 1):
        w = math.pi * j / stufen
        inn, z = R * (1 - math.sin(w)), R * math.cos(w)
        ring = []
        for i, (x, y) in enumerate(rund):
            nn = normale(i)
            px, py = x - nn.x * inn, y - nn.y * inn
            if x * px < 0 or i in (0, n - 1):
                px = 0.0
            ring.append(m.punkt(px, py, z + R - TIEFGANG + bug(y)))
        ringe.append(ring)
    def kante_uv(y, j, seite):
        return ((y + Y0) * S / W, 1 - (REIHE[seite] + 4 + 152 * j / stufen) / H)
    for i in range(N):
        k = (i + 1) % N
        seite = "rechts" if i < n - 1 else "links"
        for j in range(stufen):
            q = [ringe[j][i], ringe[j + 1][i], ringe[j + 1][k], ringe[j][k]]
            ya, yb = rund[i][1], rund[k][1]
            m.flaeche(q, [kante_uv(ya, j, seite), kante_uv(ya, j + 1, seite), kante_uv(yb, j + 1, seite), kante_uv(yb, j, seite)])
    def plan(v, oben):
        x, y, _ = m.v[v]
        return ((y + Y0) * S / W, 1 - ((272 + x * S) if oben else (544 + 272 - x * S)) / H)
    for ring, oben in ((ringe[0], True), (ringe[-1], False)):
        for i in range(n - 1):
            q = [ring[i], ring[i + 1], ring[(N - i - 1) % N], ring[(N - i) % N]]
            q = list(dict.fromkeys(q))
            if len(q) < 3:
                continue
            if not oben:
                q.reverse()
            m.flaeche(q, [plan(v, oben) for v in q])
    oben = lambda x, y, dz=0: (x, y, DICK - TIEFGANG + bug(y) + dz)
    # Tragegriffe: Mitte, Nose
    for y, l in ((.0, .13), (1.33, .085)):
        quer = [(-l, 0), (-l * .8, .016), (0, .026), (l * .8, .016), (l, 0)] if y else [(-l, 0), (-l * .8, .018), (0, .030), (l * .8, .018), (l, 0)]
        for (a, za), (b, zb) in zip(quer, quer[1:]):
            p = lambda t, z, s: m.punkt(*(oben(t, y + s, z + .001) if y else oben(s, t, z + .001)))
            for hoch, dreh in ((0, 1), (-.004, -1)):
                q = [p(a, za + hoch, -.017), p(b, zb + hoch, -.017), p(b, zb + hoch, .017), p(a, za + hoch, .017)]
                uv = [ecke("schwarz", 20 + (a + .13) * S, 20), ecke("schwarz", 20 + (b + .13) * S, 20), ecke("schwarz", 20 + (b + .13) * S, 41), ecke("schwarz", 20 + (a + .13) * S, 41)]
                d = dreh if y else -dreh
                m.flaeche(q[::d], uv[::d], False)
    # Gummischnur vorne: Rahmen quer, dazwischen gekreuzt, an vier Ringen
    e = [(-.25, .98), (.25, .98), (.30, .72), (-.30, .72)]
    for a, b in ((0, 1), (2, 3), (0, 2), (1, 3)):
        p, q = e[a], e[b]
        m.rohr([oben(p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, .010) for t in (0, 1)], .003, 4, "schnur")
    for x, y in e:
        m.ring(oben(x, y, .006), .013, .0025, (1, 0, 0), (0, 1, 0), "stahl", 6, 3)
    # Heckring aus Stahl
    m.ring(oben(0, -1.478, .012), .017, .0035, (1, 0, 0), (0, .8, .6), "stahl", 10, 5)
    # Finne
    prof = [(-1.02, 0), (-1.08, .09), (-1.18, .17), (-1.32, .225), (-1.36, .225), (-1.31, .15), (-1.265, .07), (-1.255, 0)]
    unten = lambda y: -TIEFGANG + bug(y) + .004
    for sx in (1, -1):
        r = [m.punkt(sx * (.005 if 0 < i < 3 or i in (0, 7, 6) else .002), y, unten(y) - z) for i, (y, z) in enumerate(prof)]
        r = r if sx < 0 else r[::-1]
        uv = [ecke("blatt", 20 + (y + 1.36) * 500, 5 + z * 450) for y, z in prof]
        m.flaeche(r, uv if sx < 0 else uv[::-1], False)
    # Finnenkanten
    a, b = len(m.v) - 16, len(m.v) - 8
    for i in range(7):
        m.flaeche([a + i, a + i + 1, b + i + 1, b + i], [ecke("blatt", 5, 5)] * 4, False)
    return m.bauen("sup", [mat])


STEG_OESE = -(LANG / 2 + .24)              # y der Öse auf dem Steg, vom Brett aus (Stegkante 10 cm hinter dem Heck)


def leine(mat):
    m = Netz()
    zoben = DICK - TIEFGANG + bug(-1.478) + .012
    pfad = [(0, -1.478, zoben + .017), (0, -1.51, zoben + .012), (0.004, -1.57, zoben - .005), (.006, -1.625, .150), (.004, -1.66, .168), (0, -1.70, .167), (0, STEG_OESE + .012, .178)]
    m.rohr(pfad, .006, 6, "seil", 440, 900, wind=[1, 1, .8, .4, 0, 0, 0])
    m.rohr([(.012, -1.495, zoben + .006), (-.012, -1.492, zoben + .010)], .009, 6, "seil", 440, 900, True, wind=[1, 1])      # Knoten
    m.ring((0, STEG_OESE, .176), .014, .0035, (0, 1, 0), (0, 0, 1), "stahl", 10, 5)
    m.rohr([(0, STEG_OESE, .159), (0, STEG_OESE, .164)], .022, 8, "stahl", deckel=True)
    return m.bauen("sup_leine", [mat], True)


def paddel(mat, aus=0.):
    m = Netz()
    # Blatt: Tropfenform, leicht gewölbt, beidseitig
    prof = [(0, .055), (.02, .078), (.10, .092), (.22, .088), (.33, .062), (.42, .026), (.46, .016)]
    for s in (1, -1):
        reihen = [[m.punkt(x * w, s * (.004 if x else .010) - .02 * (1 - z / .46), z) for x in (-1, 0, 1)] for z, w in prof]
        for i in range(len(prof) - 1):
            for k in (0, 1):
                q = [reihen[i][k], reihen[i][k + 1], reihen[i + 1][k + 1], reihen[i + 1][k]]
                uv = [ecke("blatt", 110 + m.v[v][0] * 1000, 5 + m.v[v][2] * 240) for v in q]
                m.flaeche(q[::-s], uv[::-s])
    m.rohr([(0, 0, .40), (0, 0, .50)], .015, 8, "blatt")
    m.rohr([(0, 0, .48), (0, 0, .80), (0, 0, 1.14)], .0145, 8, "blau")
    m.rohr([(0, 0, .86), (0, 0, 1.10)], .024, 8, "schaum", deckel=True)
    m.rohr([(0, 0, 1.13), (0, 0, 1.18)], .019, 8, "schwarz", deckel=True)       # Klemme
    m.rohr([(0, 0, 1.17), (0, 0, 1.40 + aus), (0, 0, 1.72 + aus)], .013, 8, "blau")
    m.rohr([(0, 0, 1.33 + aus), (0, 0, 1.66 + aus)], .024, 8, "schaum", deckel=True)
    m.rohr([(0, 0, 1.70 + aus), (0, 0, 1.76 + aus)], .015, 8, "schwarz")
    m.rohr([(-.055, 0, 1.768 + aus), (-.03, 0, 1.775 + aus), (.03, 0, 1.775 + aus), (.055, 0, 1.768 + aus)], .015, 8, "schwarz", deckel=True)
    return m.bauen("sup_paddel", [mat])


# ------------------------------------------------------------------ Bojenleine
def rel(px, py, x0, y0, k):
    """Punkt im vergrößerten Ausschnitt des Luftbilds dop_wide.jpg (0,5 m je Pixel) -> (Ost, Nord) vom T2-Mast"""
    return (x0 + px / k) * .5 + 462287 - 462547.06, 5540758 - 5540117.66 - (y0 + py / k) * .5


STRANG = [[rel(*p, 380, 980, 5) for p in ((135, 1440), (270, 1380), (400, 1330), (520, 1280), (640, 1215), (750, 1165), (900, 1085), (1060, 1000), (1150, 920),
                                          (1240, 825), (1340, 715), (1370, 640), (1395, 580), (1450, 480), (1500, 390), (1545, 315))],
          # Lücke von ca. 4 m wie im Luftbild (Durchfahrt), dann bis zur Eckboje vor der Halbinsel
          [rel(*p, 600, 600, 3) for p in ((275, 1313), (320, 1250), (365, 1170), (400, 1120), (440, 1075), (530, 1015), (628, 950))]]
TEILUNG, JE_ABSCHNITT = 4.0, 10          # Bojen 3,9 m lang (Nutzer: doppelt so lang wie zuerst); jede ist ein eigener Körper, das Spiel (scripts/buoy_line.gd) lässt sie einzeln schaukeln


def in_blender(de, dn):
    u = Vector((462744.09 - 462547.06, 5540132.23 - 5540117.66)).normalized()
    return Vector((de * u.y - dn * u.x, de * u.x + dn * u.y))


def grund():
    """Höhe über dem Wasser aus den Geodaten"""
    a = np.fromfile(os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets/geo/terrain.bin"), "<u2")[:1040 * 880].reshape(880, 1040) * .001 - 20
    u = Vector((462744.09 - 462547.06, 5540132.23 - 5540117.66)).normalized()
    def h(x, y):
        e, n = y * u.x + x * u.y + 260.06, y * u.y - x * u.x
        return float(a[int(round(640.34 - n - .5)), int(round(e - .5))])
    return h


def bojenleine():
    gelb, kette = bpy.data.materials.new("Boje_Gelb"), bpy.data.materials.new("Boje_Kette")
    for m, rgb, r in ((gelb, (1.0, .6383, .0100), .45), (kette, (.0194, .0194, .0194), .6)):
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = (*rgb, 1), r
    hoehe, teile, nr = grund(), [], 0
    for strang in STRANG:
        p = [in_blender(*q) for q in strang]
        p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
        dicht = [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                 for a, b, c, d in zip(p, p[1:], p[2:], p[3:]) for t in np.linspace(0, 1, 60, endpoint=False)] + [p[-2]]
        punkte, rest = [dicht[0]], TEILUNG
        for a, b in zip(dicht, dicht[1:]):
            l = (b - a).length
            while l >= rest:
                a = a + (b - a).normalized() * rest
                l, rest = (b - a).length, TEILUNG
                punkte.append(a)
            rest -= l
        paare = [(a, b) for a, b in zip(punkte, punkte[1:]) if hoehe(*a) < -.1 and hoehe(*b) < -.1]
        for i in range(0, len(paare), JE_ABSCHNITT):
            stueck = paare[i:i + JE_ABSCHNITT]
            if len(paare) - i < 6 and teile:
                pass
            c = (stueck[0][0] + stueck[-1][1]) / 2
            m, nr = Netz(), nr + 1
            for a, b in stueck:
                a, b = a - c, b - c
                t = (b - a).normalized() * (TEILUNG / 2 - .05)
                mi = (a + b) / 2
                m.rohr([(*(mi - t), .03), (*(mi + t), .03)], .13, 10, "stahl", deckel=True)
                m.rohr([(*(b - t.normalized() * .07), .03), (*(b + t.normalized() * .07), .03)], .045, 6, "stahl", mat=1)
            o = m.bauen(f"bojenleine_{nr}", [gelb, kette])
            o.location = (*c, 0)
            teile.append(o)
    print("BOJENLEINE", nr, "Abschnitte,", sum(len(o.data.polygons) for o in teile), "Flächen, Anfang", tuple(round(v, 1) for v in teile[0].location), "Ende", tuple(round(v, 1) for v in teile[-1].location))
    return teile


# ------------------------------------------------------------------ Lage
def lagen(steg):
    """Matrizen der Bretter am Steg (Drehpunkt = Öse auf dem Steg)"""
    d = Vector((steg.col[0].x, steg.col[0].y)).normalized()
    if d.x > 0:
        d = -d                                                              # zum See hin
    q = Vector((-d.y, d.x))
    if q.y < 0:
        q = -q                                                              # zur T2-Seite
    aus = []
    for seite, weg, grad in PLAETZE:
        r = q * seite
        oese = steg.translation.to_2d() + d * weg + r * (.75 - .14)
        w = math.atan2(-r.x, r.y) + math.radians(grad)
        aus.append(Matrix.Translation((oese.x, oese.y, 0)) @ Matrix.Rotation(w, 4, "Z") @ Matrix.Translation((0, -STEG_OESE, 0)))
    return aus


def in_master(ziel):
    """Im offenen Master: setzt SUPs, Leinen und Bojenleine ein. Ein zweiter Lauf tauscht nur die Netze, die Lage bleibt."""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    alt = {m.name for m in bpy.data.meshes if m.get("bauskript") == "build_sup"}
    for n in alt:
        bpy.data.meshes[n].name = n + "_alt"
    for n in ("Sup", "Sup_Leine", "Boje_Gelb", "Boje_Kette"):
        if n in bpy.data.materials:
            bpy.data.materials[n].name = n + "_alt"
    for n in ("Sup", "Sup_relief", "Sup_rau"):
        if n in bpy.data.images:
            bpy.data.images[n].name = n + "_alt"
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.objects = [n for n in da.objects if n.startswith(("sup", "bojenleine_"))]
    neu = {o.name.split(".")[0]: o for o in nimm.objects}
    def sammlung(name, unter):
        c = bpy.data.collections.get(name)
        if not c:
            c = bpy.data.collections.new(name)
            bpy.data.collections[unter].children.link(c)
        return c
    for o in neu.values():
        o.data["bauskript"] = "build_sup"
    # Lauf 2: vorhandene Objekte behalten ihre Lage
    for n in alt:
        m = bpy.data.meshes[n + "_alt"]
        m.user_remap(neu[n].data)
        bpy.data.meshes.remove(m)
    if not alt:
        ziel_sup, ziel_boje, ab = sammlung("Neu_sup", "Strand_Objekte"), sammlung("Neu_bojenleine", "Strand_Objekte"), sammlung("Abnahme_SUP", "Abnahme")
        def setze(col, name, netz, mat):
            o = bpy.data.objects.new(name, netz)
            col.objects.link(o)
            o.matrix_world = mat
            o["boden"] = False
            return o
        for i, mw in enumerate(lagen(bpy.data.objects[STEG].matrix_world), 1):
            setze(ziel_sup, f"SUP_{i}", neu["sup"].data, mw)
            setze(ziel_sup, f"SUP_Leine_{i}", neu["sup_leine"].data, mw)
        for n, o in neu.items():
            if n.startswith("bojenleine"):
                setze(ziel_boje, "Bojenleine_" + n.split("_")[1], o.data, o.matrix_world.copy() if o.matrix_world.translation.length else Matrix.Translation(o.location))
        for i, (x, y, w) in enumerate(UNTERWEGS, 7):
            setze(ab, f"SUP_{i}_unterwegs", neu["sup"].data, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(w), 4, "Z"))
        x, y, w = UNTERWEGS[0]
        setze(ab, "SUP_Paddel", neu["sup_paddel"].data, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(w), 4, "Z") @ Matrix.Translation((.47, .35, -.35)) @ Matrix.Rotation(math.radians(-10), 4, "Y"))
        cu = bpy.data.curves.new("SUP_Runde", "CURVE")
        cu.dimensions, cu.bevel_depth = "3D", .02
        s = cu.splines.new("NURBS")
        s.points.add(len(RUNDE) - 1)
        s.use_cyclic_u = True
        for p, q in zip(s.points, RUNDE):
            p.co = (*q, .05, 1)
        ab.objects.link(bpy.data.objects.new("SUP_Runde", cu))
    for o in list(neu.values()):
        bpy.data.objects.remove(o)
    for liste in (bpy.data.materials, bpy.data.images):
        for b in [b for b in liste if b.name.endswith("_alt") and b.name[:-4] in ("Sup", "Sup_Leine", "Sup_relief", "Sup_rau", "Boje_Gelb", "Boje_Kette") and not b.users]:
            liste.remove(b)


# Zwei Bretter mit Leuten (nur Vorschlag für die Haupt-Session): Runde auf der Schuppen-Seite des Stegs (Wunsch des Nutzers), zwischen Ufer
# und neuer Bojenleine. Punkte = Stützpunkte einer gleichmäßigen kubischen B-Spline; die Startlagen (x, y, Grad) liegen auf der Kurve.
RUNDE = [(-20.5, -15.5), (-14.0, -14.5), (-9.5, -16.5), (-8.5, -21.5), (-10.0, -27.0), (-14.5, -29.0), (-18.0, -25.5), (-20.0, -20.0)]


def auf_runde(i):
    a, b, c = (Vector(RUNDE[k % len(RUNDE)]) for k in (i - 1, i, i + 1))
    p, t = (a + 4 * b + c) / 6, c - a
    return p.x, p.y, math.degrees(math.atan2(-t.x, t.y))


UNTERWEGS = [auf_runde(2), auf_runde(6)]


# ------------------------------------------------------------------ Aufruf
def vorschau(prefix, brett_o, leine_o, paddel_o, bojen):
    sc = bpy.context.scene
    try:
        sc.render.engine = "CYCLES"
    except TypeError:
        pass
    sc.cycles.samples, sc.cycles.use_denoising = 24, True
    sc.render.resolution_x, sc.render.resolution_y = 1100, 720
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w"); sc.world = w
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55, .66, .78, 1)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); li.data.energy = 3.2; li.data.angle = .02
    li.rotation_euler = (.7, .3, .5); sc.collection.objects.link(li)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.clip_start = .02
    steg = Netz()
    steg.rohr([(-3, 0, .1), (3, 0, .1)], .01, 4, "stahl")
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, .03)); st = bpy.context.object; st.scale = (6, 1.5, .26)
    st.location.z = .03
    st.location.y = -(LANG / 2 + .10 + .75)
    st2 = brett_o.copy(); sc.collection.objects.link(st2); st2.location.x = 1.35
    st3 = brett_o.copy(); sc.collection.objects.link(st3); st3.location = (-2.2, .2, .6); st3.rotation_euler = (0, math.pi, 0)
    paddel_o.location = (-1.0, -.6, 0); paddel_o.rotation_euler = (0, 0, .3)
    for i, (von, nach, f) in enumerate((((2.9, 3.6, 2.6), (-.1, -.2, 0), 30), ((.35, -2.35, .75), (0, -1.55, .12), 45), ((3.4, .9, .5), (.8, .1, .05), 40), ((-.4, .1, 3.9), (-.4, 0, 0), 32), ((-.2, -1.6, 1.4), (-1.0, -.6, .9), 28), ((.7, 1.9, .75), (0, .95, .15), 45))):
        cam.location, cam.data.lens = von, f
        cam.rotation_euler = (Vector(nach) - Vector(von)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{prefix}{i}.png"
        bpy.ops.render.render(write_still=True)


def paddel_glb(ziel):
    """Nur das Paddel fürs Spiel (SUP fahren, scripts/beach_sup_ride.gd). Ohne Bild: das Spiel nimmt das Material vom Brett."""
    paddel(bpy.data.materials.new("Sup"), .22)                          # auf Stehhöhe ausgezogen: Griff bei 1,995 m (PADDLE im Skript)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(ziel), export_format="GLB", export_apply=True, export_yup=True)


def main():
    arg = sys.argv[sys.argv.index("--") + 1:]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    if arg[0] == "paddel":
        paddel_glb(arg[1])
        return
    f, n, r = bilder()
    tmp = os.path.dirname(os.path.abspath(arg[0]))
    ordner = os.path.abspath(arg[1]) if len(arg) > 1 and arg[1] != "-" else tmp
    im = (bild("Sup", f, os.path.join(tmp, "Sup.jpg"), True), bild("Sup_relief", n, os.path.join(ordner, "sup_Sup_relief.jpg"), False),
          bild("Sup_rau", r, os.path.join(ordner, "sup_Sup_rau.jpg"), False))
    mat, seil = material("Sup", *im), material("Sup_Leine", *im)
    b, l, p, bo = brett(mat), leine(seil), paddel(mat), bojenleine()
    for o in (b, l, p, *bo):
        o.data.calc_loop_triangles()
        print("DREIECKE", o.name, len(o.data.loop_triangles), [round(v, 3) for v in o.dimensions])
    h = grund()
    print("TIEFE Runde", [round(h(*q), 1) for q in RUNDE], "unterwegs", [round(h(*q[:2]), 1) for q in UNTERWEGS])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(arg[0]))
    if len(arg) > 2:
        vorschau(os.path.abspath(arg[2]), b, l, p, bo)


if __name__ == "__main__":
    main()
