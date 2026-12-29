# Rohbeton des T2-Ankerblocks (Farbe, Normalen, Rauheit, Umgebungsschatten und Höhe aus demselben gerechneten Höhenbild, keine fremden Bilder).
# Zwei Kacheln zu 1,6 x 1,6 m nebeneinander: links die Seite mit den zwei senkrechten Schalungsfugen (vom Originalfoto, nur
# auf einer Seite des Blocks), rechts glatte Schalung (waagrecht kachelbar, damit die anderen drei Seiten verschieden aussehen).
#
# 1) Bilder:  blender -b --factory-startup --python tools/strand/build_ankerblock.py -- FARBBILD.jpg assets/buildings/relief
#             (Farbbild irgendwohin, es wird im Master eingepackt; Relief und Rauheit gehen direkt ins Projekt)
# 2) Master:  Skript in Blender laden (__name__ nicht "__main__") und in_master(FARBBILD, ORDNER_RELIEF) aufrufen; danach export_strand.ps1
import math
import os
import sys

import bpy
import numpy as np

N = 1536                            # Pixel je Kachel (ca. 1 mm je Pixel)
KACHEL = 1.6                        # m
FUGEN = (.25, .475)                 # Lage der zwei Streifen (Anteil der Breite)
FUGEN_SEITE = (1, 0)                # Spiel +x, Blender x/y: Seite zum Strand und Holzschuppen
UNTEN, OBEN, HALB, FASE = -.35, 1.21, .8, .014
TIEFER = .10                        # so viel sitzt der Block tiefer als das Gelände der Geodaten (Vorgabe des Nutzers)
TIEFE = 14                          # Pixel (ca. 1 mm), so tief reicht die Höhenkarte (Parallaxe im Spiel)
NAME = "mast_ankerblock_beton"      # Dateiname des Farbbilds im Spiel


def weich(a, rx, ry):
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real


def rauschen(rng, rx, ry=None):
    a = weich(rng.standard_normal((N, N)), rx, ry or rx)
    return a / a.std()


def stempel(ziel, y, x, r, form, rng, zack=.0):
    """Runde, leicht unregelmäßige Form (0..1) an der Stelle einsetzen, Maximum"""
    k = int(r * 1.6) + 2
    yy, xx = np.mgrid[-k:k + 1, -k:k + 1]
    a = np.arctan2(yy, xx)
    s = 1 + zack * (np.sin(a * 2 + rng.uniform(0, 6)) * .6 + np.sin(a * 3 + rng.uniform(0, 6)) * .4)
    d = np.hypot(xx, yy * rng.uniform(.8, 1.25)) / (r * s)
    ix = np.ix_((yy[:, 0] + int(y)) % N, (xx[0] + int(x)) % N)
    ziel[ix] = np.maximum(ziel[ix], form(d))


def kachel(seed, fugen):
    """Farbe, Höhe (Pixel) und Rauheit; Zeile 0 = oben"""
    rng = np.random.default_rng(seed)
    v = 1 - np.arange(N)[:, None] / N                          # 0 unten, 1 oben
    u = np.arange(N)[None] / N
    gross, mittel, klein = rauschen(rng, 170, 110), rauschen(rng, 45, 38), rauschen(rng, 13)
    korn, sand = rauschen(rng, .8), rauschen(rng, 2.2)
    # Luftblasen (Lunker): viele kleine, wenige große, fleckweise dichter
    loch = np.zeros((N, N))
    dichte = rauschen(rng, 120)
    for _ in range(1500):
        y, x = rng.integers(0, N, 2)
        if dichte[y, x] + rng.normal(0, .8) < .2:
            continue
        r = min(1.3 + rng.exponential(1.7), 10)
        stempel(loch, y, x, r, lambda d, t=min(r, 5) / 5: np.clip(1.5 - 1.4 * d, 0, 1) * (.35 + .65 * t), rng, .22)
    # dazu einzelne große, tiefe Lunker (bis ca. 3 cm)
    for _ in range(34):
        y, x = rng.integers(0, N, 2)
        stempel(loch, y, x, rng.uniform(7, 15), lambda d: 1.35 * np.clip(1.35 - 1.3 * d, 0, 1), rng, .3)
    # Kiesnest: am Fuß liegt stellenweise das Korn frei
    kies = np.zeros((N, N))
    for _ in range(9000):
        y, x = rng.integers(0, N, 2)
        stempel(kies, y, x, rng.uniform(3, 11), lambda d: np.sqrt(np.clip(1 - d * d, 0, 1)), rng, .15)
    nest = np.clip((rauschen(rng, 75, 45) + rauschen(rng, 14) * .35 - 2.35 - np.clip(v - .42, 0, 1) * 3) * 2.2, 0, 1)
    # Schüttlage: leicht wellige waagrechte Linie, darüber anderer Ton
    rng.normal(0, 1, 12)
    welle = weich(np.random.default_rng(seed + 50).standard_normal((1, N)), 55, 0)
    lage = .63 + .006 * welle / welle.std()
    q = (v - lage) * N
    naht = np.exp(-(q / 3.0) ** 2) * np.clip(rauschen(rng, 60, 6) * .5 + .5, 0, 1)
    # Risse: laufen vom Rand nach unten bzw. oben, werden zum Ende dünner und verzweigen sich
    riss = np.zeros((N, N))

    def laufen(x, y, a, ziel, laenge, breite, tiefe):
        for i in range(laenge):
            if i % 7 == 0:
                a += rng.normal(0, .42) + (ziel - a) * .22
            x, y = x + math.cos(a), y + math.sin(a)
            if not 2 < y < N - 3:
                return
            b = breite * (1 - i / laenge) ** .6 * (.75 + .25 * math.sin(i * .05))
            k = 3
            yy, xx = np.mgrid[-k:k + 1, -k:k + 1]
            ix = np.ix_(yy[:, 0] + int(y), (xx[0] + int(x)) % N)
            riss[ix] = np.maximum(riss[ix], np.clip(b + .5 - np.hypot(xx - x % 1, yy - y % 1), 0, 1) * min(1, .45 + b * .4))
            if tiefe and rng.random() < .0035:
                laufen(x, y, a + rng.choice((-1, 1)) * rng.uniform(.5, .9), ziel + rng.choice((-1, 1)) * rng.uniform(.4, .9), int((laenge - i) * .5), b * .65, tiefe - 1)
    for x, y, ziel, laenge, breite in ((.13, .06, 1.5, 1050, 1.7), (.67, .12, 1.75, 800, 1.3), (.86, .93, -1.4, 620, 1.2), (.37, .55, .35, 420, .9)):
        laufen((x + rng.uniform(-.05, .05)) * N, y * N, ziel, ziel, laenge, breite, 2)
    riss = weich(riss, .5, .5)
    h = gross * 2.2 + mittel * 1.2 + klein * .35 + sand * .22 + korn * .16 - loch * 10 - riss * 8 - naht * .5
    h = h * (1 - nest) + nest * (kies * 6 - 5 + korn * .3)
    ton = 1 + gross * .035 + mittel * .035 + klein * .022 + sand * .018 + korn * .03 + (1 / (1 + np.exp(-q / 5)) - .5) * .045 - naht * .10
    ton *= (1 - .30 * np.clip(loch, 0, 1)) * (1 - .30 * riss)       # das Dunkle in der Tiefe macht die AO-Karte
    ton = ton * (1 - nest) + nest * (.62 + .42 * kies + korn * .03 + rauschen(rng, 5) * .05)
    farbe = np.array((.655, .630, .585)) * ton[..., None]
    # Zementschleier (hell) und Rost unter den Eisen nur ganz schwach
    schleier = np.clip(rauschen(rng, 26, 90) - 1.1, 0, 1.2)[..., None] * (1 - nest[..., None])
    farbe = farbe + schleier * np.array((.055, .055, .055))
    # Wasserläufer von oben
    lauf = np.clip(rauschen(rng, 9, 500) + rauschen(rng, 30, 400) * .8 - .9, 0, 2) * np.clip((v - .30) * 1.5, 0, 1) ** 1.3
    farbe *= 1 - .035 * lauf[..., None] * np.array((.92, 1.0, 1.08))
    # unten Sand und Feuchte (der Boden liegt zwischen v 0,1 und 0,4)
    schmutz = np.clip((.50 + .045 * rauschen(rng, 60, 30) + .012 * rauschen(rng, 7) - v) * 4.0, 0, 1)
    farbe *= 1 - schmutz[..., None] * np.array((.12, .15, .20))
    rau = .90 + .025 * sand + .02 * mittel + .05 * np.clip(loch, 0, 1) - .06 * np.clip(schleier[..., 0], 0, 1) + .05 * schmutz
    if fugen:                                                  # Stöße der Schaltafeln: kleiner Grat, daneben ausgelaufene Milch
        tafel = np.array((.0, .035, -.018))[np.searchsorted(FUGEN, u[0])][None]
        farbe *= (1 + tafel)[..., None]
        for f in FUGEN:
            x = (u - f) * N + .9 * np.interp(np.arange(N), np.arange(0, N + 1, 96), rng.normal(0, 1, 17))[:, None]
            stark = np.clip(.75 + .35 * rauschen(rng, 8, 70), .15, 1.25)
            grat = np.exp(-(x / 2.6) ** 2) * stark
            h += grat * 4.2 - np.exp(-((x - 7) / 3.2) ** 2) * 1.5 * stark
            band = np.exp(-(np.abs(x) / 13) ** 2.4)
            farbe *= (1 - band * (.24 + .06 * rauschen(rng, 5, 40)) * stark + grat * .10)[..., None]
            rau -= band * .05
    return np.clip(farbe, 0, 1), h, np.clip(rau, .55, 1)


def verdeckung(h):
    """Umgebungsschatten aus dem Höhenbild (Pixel): wie weit liegt ein Punkt unter seiner Umgebung, in vier Weiten"""
    ao = np.ones_like(h)
    for r, t, s in ((1.5, 2.2, .45), (4, 4.5, .50), (10, 8, .40), (26, 12, .22)):
        ao *= 1 - s * np.clip((weich(h, r, r) - h) / t, 0, 1) ** .8
    return ao


def speichern(p, pfad, farbe):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :3] = p if p.ndim == 3 else p[..., None]
    im = bpy.data.images.new("aus", w, h)
    if not farbe:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll[::-1].ravel())
    im.filepath_raw, im.file_format = pfad, "JPEG"
    im.save(quality=90)
    if not farbe and not os.path.exists(pfad + ".import"):
        with open(pfad + ".import", "w", newline="\n") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                    f'compress/normal_map={1 if pfad.endswith("relief.jpg") else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("BETON", os.path.basename(pfad), w, h)


def bilder(farbbild, relief):
    f, n, r, s, t = [], [], [], [], []
    for seed, fugen in ((5, True), (9, False)):
        a, h, b = kachel(seed, fugen)
        gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
        l = np.hypot(gx, gy)
        k = 1.8 * np.tanh(l / 1.8) / np.maximum(l, 1e-6)     # Lochkanten bis ca. 60 Grad
        z = np.stack([-gx * k, gy * k, np.ones_like(gx)], -1)
        f.append(a)
        n.append(z / np.linalg.norm(z, axis=-1, keepdims=True) * .5 + .5)
        r.append(b)
        s.append(verdeckung(h))
        t.append(np.clip(1 + (h - weich(h, 40, 40)) / TIEFE, 0, 1))
    speichern(np.hstack(f), farbbild, True)
    speichern(np.hstack(n), os.path.join(relief, NAME + "_relief.jpg"), False)
    speichern(np.hstack(r), os.path.join(relief, NAME + "_rau.jpg"), False)
    speichern(np.hstack(s), os.path.join(relief, NAME + "_ao.jpg"), False)
    speichern(np.hstack(t), os.path.join(relief, NAME + "_hoehe.jpg"), False)


# ---------------------------------------------------------------- im offenen Master

def material(farbbild, relief=None):
    """relief = Ordner mit den Karten: dann zeigt Blender Relief, Rauheit und Umgebungsschatten wie das Spiel (nur Ansicht, nicht im glb)"""
    name = "Ankerblock_Beton"
    ma = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ma.use_nodes = True
    nt = ma.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    for n in [n for n in nt.nodes if n.name.startswith("Ansicht")]:
        nt.nodes.remove(n)
    t = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None) or nt.nodes.new("ShaderNodeTexImage")
    ma["farbbild"] = t.name
    alt = t.image
    # Name = Dateiname im Spiel ohne "mast_" (Godot setzt den Namen des glb davor)
    if alt:
        t.image = None
        bpy.data.images.remove(alt)
    im = bpy.data.images.load(farbbild)
    im.name = NAME[5:]
    im.pack()
    im.filepath_raw = "//" + NAME[5:] + ".jpg"              # der Export nimmt den Dateinamen
    t.image = im
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .9
    b.inputs["Metallic"].default_value = 0
    ma.use_backface_culling = True
    if relief:
        k = {}
        for art in ("relief", "rau", "ao"):
            datei = "%s_%s.jpg" % (NAME, art)
            alt = bpy.data.images.get(datei)
            if alt:
                bpy.data.images.remove(alt)
            im = bpy.data.images.load(os.path.join(relief, datei))
            im.name, im.colorspace_settings.name = datei, "Non-Color"
            im.pack()
            k[art] = nt.nodes.new("ShaderNodeTexImage")
            k[art].name, k[art].image = "Ansicht_" + art, im
        nm, mix = nt.nodes.new("ShaderNodeNormalMap"), nt.nodes.new("ShaderNodeMix")
        nm.name, mix.name = "Ansicht_normal", "Ansicht_mal"
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs[0].default_value = 1
        ein = [i for i in mix.inputs if i.type == "RGBA"]
        nt.links.new(k["relief"].outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
        nt.links.new(k["rau"].outputs["Color"], b.inputs["Roughness"])
        nt.links.new(t.outputs["Color"], ein[0])
        nt.links.new(k["ao"].outputs["Color"], ein[1])
        nt.links.new(next(o for o in mix.outputs if o.type == "RGBA"), b.inputs["Base Color"])
    return ma


def seiten(me, ma):
    """Betonseiten neu: Fase an den Ecken, je Seite eigener Ausschnitt; Deckel und Eisen bleiben"""
    import bmesh
    from mathutils import Vector as V
    if ma.name not in me.materials:
        me.materials.append(ma)
    slot = me.materials.find(ma.name)
    bm = bmesh.new()
    bm.from_mesh(me)
    weg = [f for f in bm.faces if f.material_index == slot or
           all(min(abs(v.co.z - UNTEN), abs(v.co.z - OBEN)) < .002 and max(abs(v.co.x), abs(v.co.y)) < HALB + .002 for v in f.verts)]
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    uv = bm.loops.layers.uv.active

    def flaeche(p, w, n):
        if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) < 0:
            p, w = p[::-1], w[::-1]
        f = bm.faces.new([bm.verts.new(q) for q in p])
        f.material_index, f.smooth = slot, False
        for l, (a, b) in zip(f.loops, w):
            l[uv].uv = (a, b)
    Z = V((0, 0, 1))
    v0, v1 = .004, .004 + (OBEN - UNTEN) / KACHEL
    glatt = 0
    for n in (V((1, 0, 0)), V((0, 1, 0)), V((-1, 0, 0)), V((0, -1, 0))):
        r = Z.cross(n)                                         # von außen gesehen nach rechts
        g = HALB - FASE
        if (round(n.x), round(n.y)) == FUGEN_SEITE:
            stuecke = [(-g, g, .002, .498)]
        else:                                                  # Anfang in der Kachel, gespiegelt?
            ab, spiegel = ((0, False), (.37, False), (.0, True))[glatt]
            glatt += 1
            k = -g + 2 * g * (1 - ab)
            stuecke = [(-g, k, .5 + ab / 2, 1)] + ([(k, g, .5, .5 + ab / 2)] if ab else [])
            if spiegel:
                stuecke = [(a, b, d, c) for a, b, c, d in stuecke]
        for a, b, c, d in stuecke:
            flaeche([n * HALB + r * a + Z * UNTEN, n * HALB + r * b + Z * UNTEN, n * HALB + r * b + Z * OBEN, n * HALB + r * a + Z * OBEN],
                    [(c, v0), (d, v0), (d, v1), (c, v1)], n)
        p, q = n * HALB + r * g, r * HALB + n * g              # Fase rechts
        flaeche([p + Z * UNTEN, q + Z * UNTEN, q + Z * OBEN, p + Z * OBEN], [(.8, v0), (.8 + FASE * .44, v0), (.8 + FASE * .44, v1), (.8, v1)], n + r)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(weg)


def seile(me, ab):
    """Untere Enden der Stützseile im Mast-Modell um ab senken (oben fest)"""
    ende = min(v.co.y for v in me.vertices)
    zahl = 0
    for v in me.vertices:
        if v.co.y < -5:
            v.co.z -= ab * (v.co.y + .32) / (ende + .32)
            zahl += 1
    me.update()
    return zahl


def in_master(farbbild, relief=None):
    """Beton neu; beim ersten Mal auch Block und Seilenden tiefer (Merker am Objekt)"""
    ob = bpy.data.objects["ankerblock_t2.001"]
    if ob.data.users > 1:                                      # die Vorlage bleibt, wie sie war
        ob.data = ob.data.copy()
    weg = seiten(ob.data, material(farbbild, relief))
    if not ob.get("tiefer"):
        ob.location.z -= TIEFER
        ob["tiefer"] = TIEFER
        for me in {bpy.data.objects[n].data for n in ("mast_t2.001", "Vorlage_mast_t2_fern")}:
            print("SEILE", me.name, seile(me, TIEFER))
    return weg, tuple(ob.location)


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    bilder(os.path.abspath(a[0]), os.path.abspath(a[1]))
