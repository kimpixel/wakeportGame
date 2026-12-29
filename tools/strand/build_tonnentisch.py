# Tonnentisch vor dem Shop (nach drei Fotos des Nutzers): schwarzes 200-l-Stahlfass mit zwei Sicken, runde Holzplatte, vier kleine Halter.
# Schrift zweimal rundum wie auf dem Original (Wunsch des Nutzers; schlichte Schrift, kein nachgezeichnetes Logo). Maße aus dem Seitenverhältnis der Fotos geschätzt.
# Ein Bild für alles: Farbe, Relief (Normalen) und Rauheit kommen aus demselben gerechneten Höhenbild, keine fremden Bilder.
# 1) blender -b --factory-startup --python tools/strand/build_tonnentisch.py -- ZIEL.blend [ORDNER_RELIEF|-] [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend); ein zweiter Lauf tauscht nur das Netz
import math
import os
import sys

import bpy
import numpy as np

R, HOCH, RAND = .290, .880, .296       # Fass: Halbmesser, Höhe, Falz oben und unten
UNTEN = -.04                           # steckt so tief im Sand
SICKEN = (.282, .565)
PR, PD, PF = .410, .022, .004          # Platte: Halbmesser, Dicke, gebrochene Kante
SEG, PSEG = 32, 56                     # Ecken rundum: Fass, Platte
W = H = 2048
SF = W / (math.tau * R)                # Pixel je Meter am Fass (ca. 11 je cm)
SP = 1100                              # Pixel je Meter auf der Platte
FASS_H = 1088                          # Zeilen des Fasses
OBEN_M, UNTEN_M, SCHEIBE_Y, KANTE_Y = 457, 1372, 1546, 2006
SCHRIFT, SCHRIFT_H, SCHRIFT_W = "fritz-kola", .145, 122     # Text, Höhe in m, Breite in Grad (Foto: ca. 120); vorher "WAKE PORT", .100, 124
MATERIAL = "Tonnentisch"


def profil():
    """(Halbmesser, Höhe, scharfe Kante?) von unten nach oben"""
    p = [(RAND, UNTEN, 0), (RAND, .011, 0), (R, .017, 1)]
    for z in SICKEN:
        p += [(R, z - .018, 1), (R + .009, z - .006, 0), (R + .009, z + .006, 0), (R, z + .018, 1)]
    return p + [(R, HOCH - .017, 1), (RAND, HOCH - .011, 0), (RAND, HOCH, 0)]


def wege():
    """Weg entlang des Profils in Metern"""
    p, s = profil(), [0.]
    for a, b in zip(p, p[1:]):
        s.append(s[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    return s


def zeile(s):
    return FASS_H - 6 - s * SF


# ------------------------------------------------------------------ Bilder
def bilder():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from build_sup import text_maske                           # Blenders eingebaute Schrift als Maske
    rng = np.random.default_rng(200)
    farbe, hoehe, rau = np.zeros((H, W, 3), np.float32), np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)

    def rausch(h, w, ry, rx=None):
        rx = ry if rx is None else rx
        fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * np.exp(-2 * np.pi ** 2 * ((ry * fy) ** 2 + (rx * fx) ** 2))).real
        return (a / a.std()).astype(np.float32)

    # --- Fass: matter schwarzer Lack, rundum nahtlos
    h, w = FASS_H, W
    s = wege()
    y = np.arange(h, dtype=np.float32)[:, None]
    z = np.interp((h - 6 - y) / SF, s, [q[1] for q in profil()])       # Höhe über dem Sand
    f = np.empty((h, w, 3), np.float32)
    f[:] = (.095, .099, .108)
    f *= (1 + .05 * rausch(h, w, 60) + .025 * rausch(h, w, 9) + .02 * rausch(h, w, .8))[..., None]
    b = .56 + .05 * rausch(h, w, 45) + .02 * rausch(h, w, 3)
    t = 5.0 * rausch(h, w, 70, 95) + .07 * rausch(h, w, 1.8) + .04 * rausch(h, w, .6)      # flache Beulen, Lackstruktur
    # Schrift, zweimal, leicht abgenutzt; Mitte der Schrift = Blender -Y und +Y
    m = text_maske(SCHRIFT, int(SCHRIFT_H * SF))
    print("BREITE", round(math.radians(SCHRIFT_W) * R * SF / m.shape[1], 2), "der normalen Schrift")
    breit = int(math.radians(SCHRIFT_W) * R * SF)              # so gestaucht, dass sie von vorn ganz lesbar ist
    x = np.linspace(0, m.shape[1] - 1, breit)
    m = m[:, x.astype(int)] * (1 - x % 1) + m[:, np.minimum(x.astype(int) + 1, m.shape[1] - 1)] * (x % 1)
    text = np.zeros((h, w), np.float32)
    zy = int(zeile(np.interp((SICKEN[0] + SICKEN[1]) / 2 - .003, [q[1] for q in profil()], s))) - m.shape[0] // 2
    for mitte in (w // 4, w * 3 // 4):
        x0 = mitte - m.shape[1] // 2
        text[zy:zy + m.shape[0], x0:x0 + m.shape[1]] = m
    print("SCHRIFT", round(m.shape[1] / SF, 3), "m breit,", round(math.degrees(m.shape[1] / SF / R)), "Grad")
    weg = np.clip((rausch(h, w, 5) * .6 + rausch(h, w, 1.4) * .7 - 1.75) * 2.5, 0, 1)
    text *= 1 - .85 * weg
    f = f * (1 - text[..., None]) + np.array((.80, .805, .80), np.float32) * (1 + .03 * rausch(h, w, 12))[..., None] * text[..., None]
    b = b * (1 - text) + .62 * text
    t += .5 * text
    # Schrammen und kleine Platzer, vor allem auf Sicken und Falzen
    wulst = np.maximum.reduce([np.exp(-((z - k) / .008) ** 2) for k in SICKEN + (HOCH, .006)])
    platz = np.clip((rausch(h, w, 3.0, 5) + wulst * 1.5 - 3.3) * 3, 0, 1)
    f = f * (1 - platz[..., None]) + np.array((.30, .235, .19), np.float32) * platz[..., None]
    b = b * (1 - platz) + .82 * platz
    t -= 1.0 * platz
    kr = np.zeros((h, w), np.float32)
    for _ in range(150):
        cy, cx, l, a = rng.integers(0, h), rng.integers(0, w), rng.uniform(15, 130), rng.normal(0, .5) + (math.pi / 2 if rng.random() < .4 else 0)
        i = np.arange(int(l))
        yy, xx = (cy + i * math.sin(a)).astype(int), (cx + i * math.cos(a)).astype(int) % w
        ok = (yy >= 0) & (yy < h)
        kr[yy[ok], xx[ok]] = rng.uniform(.2, .8)
    f += kr[..., None] * .07
    t -= kr * .5
    # Schweißnaht (hinten seitlich, an der Bildkante), Sand und Staub unten und auf den Sicken
    t += 1.2 * np.exp(-((((np.arange(w) + w / 2) % w) - w / 2)[None] / 5.) ** 2)
    staub = np.clip(1 - z / (.12 + .035 * rausch(h, w, 30, 45)), 0, 1) ** 1.5 * .62 + .10 * np.clip(rausch(h, w, 40, 25) - .3, 0, 1)
    for k in SICKEN:
        staub = staub + .20 * np.exp(-((z - k - .013) / .006) ** 2)
    staub = np.clip(staub * (.85 + .11 * rausch(h, w, 2.2)), 0, .85)
    f = f * (1 - staub[..., None]) + np.array((.60, .53, .43), np.float32) * staub[..., None]
    b = b * (1 - staub) + .93 * staub
    farbe[:h], rau[:h], hoehe[:h] = f, b, t

    # --- Holzplatte: glatte, vergraute Platte, Maserung entlang x; oben verwittert, unten brauner
    def holz(h, w, rgb, grau):
        welle = rausch(h, w, 34, 260)
        gy = np.arange(h, dtype=np.float32)[:, None] + 9 * rausch(h, w, 60, 500)
        jahr = np.sin(gy / 9.5 + welle * 1.6) * .5 + np.sin(gy / 23 + welle * 2.2) * .5
        fein, poren = rausch(h, w, .8, 14), np.clip(rausch(h, w, .6, 6) - 1.6, 0, 1.2)
        riss = np.clip(rausch(h, w, .7, 45) + .45 * rausch(h, w, 45, 120) - 3.0, 0, 1) * (1.5 if grau else .4)
        ton = 1 + .028 * jahr + .030 * fein + .035 * rausch(h, w, 50, 70) - .16 * poren - .42 * np.clip(riss, 0, 1)
        c = np.asarray(rgb, np.float32) * ton[..., None]
        if grau:
            fleck = np.clip(rausch(h, w, 38, 46) * .5 + .15, 0, 1)[..., None]          # vergraut und verwaschen
            c = c * (1 - .20 * fleck) + np.array((.53, .52, .50), np.float32) * .20 * fleck
        return c, .84 + .03 * fein + .05 * poren, .55 * jahr + .50 * fein - 1.3 * poren - 3.2 * riss

    sl = np.s_[FASS_H:KANTE_Y - 6, 0:914]
    farbe[sl], rau[sl], hoehe[sl] = holz(KANTE_Y - 6 - FASS_H, 914, (.615, .570, .500), True)
    d = np.hypot(*(np.mgrid[FASS_H:KANTE_Y - 6, 0:914] - np.array((SCHEIBE_Y, OBEN_M))[:, None, None])) / SP
    ab = np.clip((d - PR + .035) / .035, 0, 1) ** 2 * np.clip(.6 + .3 * rausch(d.shape[0], 914, 12), 0, 1)       # Rand abgegriffen
    farbe[sl] *= (1 - .16 * ab)[..., None]
    sl = np.s_[FASS_H:KANTE_Y - 6, 914:1830]
    farbe[sl], rau[sl], hoehe[sl] = holz(KANTE_Y - 6 - FASS_H, 916, (.500, .430, .335), False)
    # Kante: Lagen der Platte, vom Wetter dunkel
    n = H - KANTE_Y + 6
    c, r_, t_ = holz(n, W, (.430, .385, .325), True)
    lage = ((np.arange(n)[:, None] - 6) // 6 % 2).astype(np.float32)
    sl = np.s_[KANTE_Y - 6:H]
    farbe[sl], rau[sl], hoehe[sl] = c * (1 - .20 * lage)[..., None], r_, t_ - .8 * lage
    # Halter: helles Blech
    sl = np.s_[FASS_H:KANTE_Y - 6, 1830:W]
    q = (KANTE_Y - 6 - FASS_H, W - 1830)
    farbe[sl] = np.array((.74, .745, .74), np.float32) * (1 + .03 * rausch(*q, 8))[..., None]
    rau[sl], hoehe[sl] = .42 + .04 * rausch(*q, 5), .15 * rausch(*q, 1.5)

    dy, dx = np.gradient(hoehe)
    dx[:, 0] = dx[:, 1]
    dx[:, -1] = dx[:, -2]
    for g in (FASS_H, KANTE_Y - 6):                            # keine Kante zwischen den Feldern
        dy[g - 1:g + 1] = 0
    nn = np.stack([-dx, dy, np.full_like(dx, 1.5)], -1)
    nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
    return np.clip(farbe, 0, 1), nn * .5 + .5, np.repeat(np.clip(rau, .05, 1)[..., None], 3, 2)


def bild(name, a, pfad, farbig):
    im = bpy.data.images.new(name, W, H, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
    p = np.ones((H, W, 4), np.float32)
    p[..., :3] = a[::-1]
    im.pixels.foreach_set(p.ravel())
    im.file_format, im.filepath_raw = "JPEG", pfad
    im.save(quality=92)
    im.source = "FILE"
    im.reload()
    im.pack()
    return im


def material(farbe, relief, rau):
    m = bpy.data.materials.new(MATERIAL)
    m.use_nodes = True
    m.use_backface_culling = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(im):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        return t
    t = tex(farbe)
    m["farbbild"] = t.name                                     # nur dieses Bild geht ins glb (master.py)
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tex(rau).outputs["Color"], b.inputs["Roughness"])
    k = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(relief).outputs["Color"], k.inputs["Color"])
    nt.links.new(k.outputs["Normal"], b.inputs["Normal"])
    return m


# ------------------------------------------------------------------ Netz
def netz(mat):
    v, f, uv, glatt, scharf = [], [], [], [], set()

    def ring(r, z, n=SEG):
        v.extend((r * math.cos(k * math.tau / n), r * math.sin(k * math.tau / n), z) for k in range(n))
        return range(len(v) - n, len(v))

    def band(a, b, uva, uvb):
        """a unten, b oben; uva(k) = Bildpunkt an der Ecke k (0..n)"""
        n = len(a)
        for k in range(n):
            f.append((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
            uv.append([uva(k), uva(k + 1), uvb(k + 1), uvb(k)])
            glatt.append(True)
    # Fass (oben zu durch die Platte, unten offen im Sand)
    s, ringe = wege(), []
    for r, z, hart in profil():
        ringe.append(ring(r, z))
        if hart:
            scharf.update(frozenset((ringe[-1][k], ringe[-1][(k + 1) % SEG])) for k in range(SEG))
    # Winkel 0 = Blender +X: dort liegt die Bildkante (Schweißnaht), Schrift bei +Y und -Y
    for i in range(len(ringe) - 1):
        band(ringe[i], ringe[i + 1], lambda k, i=i: (k / SEG * W, zeile(s[i])), lambda k, i=i: (k / SEG * W, zeile(s[i + 1])))
    # Platte; die Kante läuft im Bild hin und zurück (halber Umfang = 1417 Pixel)
    kante = lambda hoch: (lambda k: (20 + min(k, PSEG - k) / PSEG * math.tau * PR * SP, KANTE_Y + 34 - hoch * 28))
    q = [ring(PR - PF, HOCH, PSEG), ring(PR, HOCH + PF, PSEG), ring(PR, HOCH + PD - PF, PSEG), ring(PR - PF, HOCH + PD, PSEG)]
    for i, (a, b) in enumerate(((0, .15), (.15, .85), (.85, 1))):
        band(q[i], q[i + 1], kante(a), kante(b))
    for g, mx, sp in ((list(q[3]), OBEN_M, 1), (list(q[0])[::-1], UNTEN_M, -1)):
        f.append(g)
        uv.append([(mx + sp * v[i][0] * SP, SCHEIBE_Y - v[i][1] * SP) for i in g])
        glatt.append(False)
        scharf.update(frozenset((g[k], g[k - 1])) for k in range(PSEG))
    # vier Halter: kleine Blechwinkel unter der Platte, am Fass anliegend
    for w in range(4):
        w = w * math.pi / 2
        c, d = math.cos(w), math.sin(w)
        x0, x1, b, z0, z1 = R - .002, RAND + .005, .010, HOCH - .034, HOCH
        e = len(v)
        v.extend((x * c - y * d, x * d + y * c, z) for z in (z0, z1) for x, y in ((x0, -b), (x1, -b), (x1, b), (x0, b)))
        for g in ((1, 2, 6, 5), (0, 1, 5, 4), (2, 3, 7, 6), (0, 3, 2, 1)):
            f.append([e + i for i in g])
            uv.append([(1900, 1200), (1922, 1200), (1922, 1162), (1900, 1162)])
            glatt.append(False)
    me = bpy.data.meshes.new("tonnentisch")
    me.from_pydata(v, [], f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for g in uv for x, y in g for c in (x / W, 1 - y / H)])
    me.polygons.foreach_set("use_smooth", glatt)
    me.attributes.new("sharp_edge", "BOOLEAN", "EDGE").data.foreach_set("value", [frozenset(e.vertices) in scharf for e in me.edges])
    me.materials.append(mat)
    print("GEPRUEFT", me.validate(verbose=True))
    me.calc_loop_triangles()
    print("TONNENTISCH", len(me.loop_triangles), "Dreiecke, Höhe", HOCH + PD)
    o = bpy.data.objects.new("tonnentisch", me)
    bpy.context.scene.collection.objects.link(o)
    return o


# ------------------------------------------------------------------ im offenen Master
HAUS_U, HAUS_W, DREH = 3.0, -4.1, 66    # Platz im Sand vor der Terrasse (Hauskoordinaten), Schrift leicht schräg zum Strand


def platz(u=HAUS_U, w=HAUS_W):
    a = math.radians(14)
    return 29.36 - u * math.sin(a) + w * math.cos(a), -(20.16 + u * math.cos(a) + w * math.sin(a))


def in_master(ziel, hoehe):
    """hoehe = Boden an der Stelle; nur beim ersten Lauf nötig"""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    da_ob = bpy.data.objects.get("Tonnentisch_1")
    alt = da_ob.data if da_ob else None
    if alt:                                                    # Namen frei machen
        am = alt.materials[0]
        ai = [n.image for n in am.node_tree.nodes if n.type == "TEX_IMAGE"]
        for x in [alt, am] + ai:
            x.name += "_alt"
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.objects = ["tonnentisch"]
    neu = nimm.objects[0]
    if alt:
        da_ob.data = neu.data
        bpy.data.meshes.remove(alt)
        bpy.data.materials.remove(am)
        for x in ai:
            bpy.data.images.remove(x)
    else:
        c = bpy.data.collections.get("Neu_tonnentisch")
        if not c:
            c = bpy.data.collections.new("Neu_tonnentisch")
            bpy.data.collections["Strand_Objekte"].children.link(c)
        da_ob = bpy.data.objects.new("Tonnentisch_1", neu.data)
        c.objects.link(da_ob)
        da_ob.location = (*platz(), hoehe)
        da_ob.rotation_euler.z = math.radians(DREH)
    for n in da_ob.data.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.image.filepath_raw = "//" + n.image.name + ".jpg"            # eingepackt; der Export nimmt den Dateinamen
    bpy.data.objects.remove(neu)
    return da_ob


def vorschau(o, pre):
    s = bpy.context.scene
    sand = bpy.data.materials.new("Sand")
    sand.use_nodes = True
    next(n for n in sand.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.45, .36, .25, 1)
    bpy.ops.mesh.primitive_plane_add(size=30)
    bpy.context.object.data.materials.append(sand)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    li.data.energy, li.data.angle, li.rotation_euler = 3, .02, (.8, .2, .5)
    s.collection.objects.link(li)
    s.world = s.world or bpy.data.worlds.new("w")
    s.world.use_nodes = True
    next(n for n in s.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55, .62, .7, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(cam)
    s.camera = cam
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 16, True
    s.render.resolution_x = s.render.resolution_y = 720
    s.view_settings.view_transform = "Standard"
    from mathutils import Vector
    for n, p, ziel, l in (("vorn", (.35, -2.3, 1.35), (0, 0, .45), 50), ("seite", (2.0, -1.5, 1.0), (0, 0, .45), 50),
                          ("oben", (.25, -.9, 1.75), (0, 0, .85), 45), ("nah", (.15, -.85, .62), (0, -.29, .45), 40), ("unter", (.7, -1.0, .30), (0, -.2, .80), 45)):
        cam.location, cam.data.lens = p, l
        cam.rotation_euler = (Vector(ziel) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = pre + n + ".png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ziel = os.path.abspath(a[0])
    relief = os.path.abspath(a[1]) if len(a) > 1 and a[1] != "-" else os.path.dirname(ziel)
    f, n, r = bilder()
    ims = (bild("Tonnentisch", f, os.path.join(os.path.dirname(ziel), "Tonnentisch.jpg"), True),
           bild("Tonnentisch_relief", n, os.path.join(relief, "tonnentisch_Tonnentisch_relief.jpg"), False),
           bild("Tonnentisch_rau", r, os.path.join(relief, "tonnentisch_Tonnentisch_rau.jpg"), False))
    ob = netz(material(*ims))
    bpy.ops.wm.save_as_mainfile(filepath=ziel)
    if len(a) > 2:
        vorschau(ob, a[2])
