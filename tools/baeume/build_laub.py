# Blattbilder der Baumkronen (Terrain._build_trees, foliage.gdshader): echte Zweige mit vielen Blättern bzw. Nadeln, von vorne
# gerendert, je Bild 2 x 2 Kacheln mit je einem Zweigbüschel. Farbe fast grau (die Baumfarbe kommt aus der Instanzfarbe),
# Schatten zwischen den Blättern sind eingerechnet, Alpha = Blatt. laub.png hat darunter noch einmal 2 x 2 Kacheln mit kahlen
# Zweigen für den Winter (der Shader wählt die Hälfte je Karte).
#   blender -b --factory-startup --python tools/baeume/build_laub.py -- assets/baeume
# danach --import. Je voller eine Kachel, desto dichter die Krone bei gleichem Rechenaufwand (leere Ecken der Blattkarten
# kosten genauso viel wie Blätter).
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ZIEL = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
N = 512                    # Bildgröße, eine Kachel = N / 2
HELL = 0.50                # mittlere Helligkeit der Blätter (linear), darauf ist foliage.gdshader abgestimmt


def leeren():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def stoff():
    m = bpy.data.materials.new("Blatt")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.75
    farbe = nt.nodes.new("ShaderNodeVertexColor")
    farbe.layer_name = "Farbe"
    nt.links.new(farbe.outputs["Color"], bsdf.inputs["Base Color"])
    return m


class Netz:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def flaeche(self, punkte, farbe):
        b = len(self.v)
        self.v += punkte
        self.f.append(tuple(range(b, b + len(punkte))))
        self.c.append(farbe)

    def fertig(self, name, material):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        a = me.color_attributes.new("Farbe", "FLOAT_COLOR", "CORNER")
        i = 0
        for f, c in zip(self.f, self.c):
            for _ in f:
                a.data[i].color = (*c, 1.0)
                i += 1
        me.materials.append(material)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)


def lage(ort, richtung, rng, kipp):
    """Achsen eines Blatts: x längs, y quer, z = Oberseite ungefähr zum Betrachter."""
    x = richtung.normalized()
    z = Vector((rng.gauss(0, kipp), rng.gauss(0, kipp), 1.0))
    y = z.cross(x).normalized()
    z = x.cross(y).normalized()
    return Matrix((x, y, z)).transposed(), ort


def blatt(netz, ort, richtung, lang, rng, dunkel):
    m, o = lage(ort, richtung, rng, 0.45)
    breit = lang * rng.uniform(0.3, 0.38)
    h = rng.uniform(0.6, 1.0) * dunkel
    gelb = rng.random() ** 2 * 0.22          # einzelne Blätter wärmer
    farbe = (h * (0.92 + gelb), h, h * (0.86 - gelb))
    rippe = tuple(k * 0.72 for k in farbe)
    umriss = [(0.0, 0.0), (0.2, 0.62), (0.45, 1.0), (0.7, 0.78), (0.88, 0.36), (1.0, 0.0)]
    knick = rng.uniform(0.15, 0.5)
    haengt = rng.uniform(0.0, 0.3)
    def p(u, v):
        return o + m @ Vector((u * lang, v * breit, abs(v) * breit * knick - haengt * lang * u * u))
    for s in (1, -1):
        for (u0, w0), (u1, w1) in zip(umriss, umriss[1:]):
            netz.flaeche([p(u0, 0.09 * s * min(w0 * 9, 1)), p(u1, 0.09 * s * min(w1 * 9, 1)), p(u1, w1 * s), p(u0, w0 * s)], farbe)
            netz.flaeche([p(u0, 0), p(u1, 0), p(u1, 0.09 * s * min(w1 * 9, 1)), p(u0, 0.09 * s * min(w0 * 9, 1))], rippe)


def ast(netz, a, b, dick, farbe):
    q = (b - a).cross(Vector((0, 0, 1))).normalized() * dick
    netz.flaeche([a - q, b - q * 0.6, b + q * 0.6, a + q], farbe)


def buegel(mitte, winkel, lang, rng, teile=7):
    """Zweig vom Büschel nach außen, leicht gebogen."""
    p, w = Vector(mitte), winkel
    bogen = rng.uniform(-0.12, 0.12)
    punkte = [p.copy()]
    for i in range(teile):
        w += bogen + rng.gauss(0, 0.05)
        p = p + Vector((math.cos(w), math.sin(w), rng.uniform(-0.12, 0.05))) * lang / teile
        punkte.append(p.copy())
    return punkte


def drin(p, mitte, rand=0.475):
    return abs(p.x - mitte.x) < rand and abs(p.y - mitte.y) < rand


def anfang(mitte, i, zahl, z, rng):
    """Zweige beginnen verstreut (nicht alle in der Mitte, sonst sieht jede Karte wie ein Stern aus) und zeigen nach außen."""
    w = (i + rng.uniform(-0.4, 0.4)) * 2.39996
    r = 0.36 * math.sqrt((i + 0.5) / zahl) - 0.1          # innen negativ: der Zweig läuft über die Mitte
    return mitte + Vector((math.cos(w) * r, math.sin(w) * r, z)), w + rng.gauss(0, 0.45), max(r, 0.0)


def laub(netz, mitte, rng):
    # drei Lagen: hinten dunkel und dicht, vorne hell und locker
    for z, zahl, dunkel in ((-0.2, 24, 0.5), (-0.06, 22, 0.78), (0.08, 15, 1.0)):
        for i in range(zahl):
            ort, w, r0 = anfang(mitte, i, zahl, z, rng)
            punkte = buegel(ort, w, min(rng.uniform(0.17, 0.27), 0.5 - r0 * 0.75), rng, 6)
            for k in range(1, len(punkte)):
                a, b = punkte[k - 1], punkte[k]
                if not drin(b, mitte):
                    break
                ast(netz, a, b, 0.003, tuple(c * dunkel for c in (0.3, 0.24, 0.17)))
                r = (b - a).normalized()
                quer = Vector((-r.y, r.x, 0))
                for s in (1, -1):
                    if rng.random() < 0.1:
                        continue
                    d = (r * rng.uniform(0.5, 1.1) + quer * s * rng.uniform(0.6, 1.1)).normalized()
                    if drin(b + d * 0.07, mitte):
                        blatt(netz, b, d, rng.uniform(0.05, 0.072), rng, dunkel)
            e, r = punkte[-1], (punkte[-1] - punkte[-2]).normalized()
            if drin(e + r * 0.07, mitte):
                blatt(netz, e, r, 0.068, rng, dunkel)


def nadeln(netz, mitte, rng):
    """Kiefer: Zweige, an den Enden dichte Pinsel aus langen Nadeln."""
    for z, zahl, dunkel in ((-0.2, 17, 0.45), (-0.06, 15, 0.75), (0.08, 10, 1.0)):
        for i in range(zahl):
            ort, w, r0 = anfang(mitte, i, zahl, z, rng)
            punkte = buegel(ort, w, min(rng.uniform(0.14, 0.22), 0.46 - r0 * 0.75), rng, 4)
            for a, b in zip(punkte, punkte[1:]):
                ast(netz, a, b, 0.0045, tuple(c * dunkel for c in (0.42, 0.27, 0.16)))
            for k in range(1, len(punkte)):
                b, r = punkte[k], (punkte[k] - punkte[k - 1]).normalized()
                hell = rng.uniform(0.6, 1.0) * dunkel
                for _ in range(34 if k < len(punkte) - 1 else 62):
                    d = Matrix.Rotation(rng.gauss(0, 0.8), 3, "Z") @ r + Vector((0, 0, rng.uniform(-0.5, 0.7)))
                    a = b - r * rng.uniform(0, 0.05)
                    e = a + d.normalized() * rng.uniform(0.055, 0.095)
                    if drin(e, mitte):
                        h = hell * rng.uniform(0.75, 1.1)
                        ast(netz, a, e, 0.0034, (h * 0.93, h, h * 0.86))


def kahl(netz, mitte, rng):
    """Laubbaum im Winter: Äste aus der Mitte, immer feiner verzweigt."""
    def wuchs(ort, w, lang, dick, stufe):
        punkte = buegel(ort, w, lang, rng, 5)
        for k, (a, b) in enumerate(zip(punkte, punkte[1:])):
            if not drin(b, mitte):
                return
            h = rng.uniform(0.8, 1.15)
            ast(netz, a, b, dick * (1 - k * 0.12), (0.36 * h, 0.31 * h, 0.25 * h))
            if stufe < 2:
                r = b - a
                for s in (1, -1):
                    if rng.random() < 0.85:
                        wuchs(b, math.atan2(r.y, r.x) + s * rng.uniform(0.45, 0.95), lang * rng.uniform(0.42, 0.62), dick * 0.6, stufe + 1)
    for i in range(7):
        wuchs(mitte, (i + rng.uniform(-0.3, 0.3)) * math.tau / 7, rng.uniform(0.32, 0.45), 0.0085, 0)


def rendern(pfad, reihen):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.resolution_x = N
    sc.render.resolution_y = N // 2 * reihen
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    welt = bpy.data.worlds.new("Welt")
    sc.world = welt
    welt.use_nodes = True
    next(n for n in welt.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (0.55, 0.55, 0.55, 1)
    sonne = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    sonne.data.energy = 1.6
    sonne.data.angle = 0.6
    sc.collection.objects.link(sonne)          # scheint genau von vorne: die Karten liegen im Spiel beliebig gedreht
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    kam.data.type = "ORTHO"
    kam.data.ortho_scale = float(max(2, reihen))
    kam.location = (1.0, reihen / 2, 5.0)
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.render.filepath = pfad
    bpy.ops.render.render(write_still=True)
    # Helligkeit angleichen, damit die Baumfarben im Spiel stimmen; Rand unter durchsichtigen Pixeln füllt der Import
    bild = bpy.data.images.load(pfad)
    p = np.empty(N * N // 2 * reihen * 4, np.float32)
    bild.pixels.foreach_get(p)
    p = p.reshape(-1, 4)
    da = p[:, 3] > 0.5
    lin = np.where(p[:, :3] <= 0.04045, p[:, :3] / 12.92, ((p[:, :3] + 0.055) / 1.055) ** 2.4)
    lin *= HELL / lin[-N * N:][da[-N * N:]].mean()        # gemessen nur an den Blättern (obere 2 x 2 Kacheln)
    lin = np.clip(lin, 0, 1)
    p[:, :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
    bild.pixels.foreach_set(p.reshape(-1))
    bild.filepath_raw = pfad
    bild.file_format = "PNG"
    bild.save()
    print("LAUB %s: %.0f %% der Fläche gefüllt" % (os.path.basename(pfad), da.mean() * 100))


for name, bau, seed, reihen in (("laub", laub, 5, 4), ("nadeln", nadeln, 8, 2)):
    leeren()
    rng = random.Random(seed)
    netz = Netz()
    for kx in range(2):
        for ky in range(reihen):
            (bau if ky >= reihen - 2 else kahl)(netz, Vector((kx + 0.5, ky + 0.5, 0.0)), rng)
    netz.fertig(name, stoff())
    rendern(os.path.join(ZIEL, name + ".png"), reihen)
