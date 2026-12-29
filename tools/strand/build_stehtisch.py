# Stehtisch vor dem Shop (nach Fotos des Nutzers): quadratische Platte aus vier verwitterten Bohlen auf einem dunkelbraunen
# Vierkantpfosten, der im Sand steckt. Maße aus dem Foto zurückgerechnet. Unterseite nicht fotografiert: schlichte Stahlplatte.
# Farbe, Relief (Normalen) und Rauheit kommen aus demselben gerechneten Höhenbild, keine fremden Bilder.
# 1) blender -b --factory-startup --python tools/strand/build_stehtisch.py -- ZIEL.blend [ORDNER_RELIEF|-] [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend); ein zweiter Lauf tauscht nur das Netz
import math
import os
import sys

import bpy
import numpy as np

A, HOCH, DICK, FASE = .84, 1.10, .045, .004    # Platte: Seite, Oberkante, Dicke, gebrochene Kante
BOHLEN = 4
STUFE = (0, -.0015, .0008, -.001)              # Bohlen liegen nicht ganz eben
PF, TIEF = .08, .35                            # Pfosten: Seite, so tief im Sand
ST, STD = .28, .008                            # Stahlplatte unter den Bohlen
S = 900                                        # Pixel je Meter
W, H = 2048, 1160
N = round(A * S)
OBEN, UNTEN = (0, 0), (762, 0)                 # Felder im Bild (x, y von oben)
KANTE = ((0, 764), (762, 764), (0, 812), (762, 812))     # zwei Längskanten (Faser), zwei Stirnkanten (Hirnholz)
PFOSTEN, STAHL = (0, 866), (1524, 0)
MATERIAL = "Stehtisch"


def bilder():
    rng = np.random.default_rng(84)
    farbe, hoehe, rau = np.full((H, W, 3), .3, np.float32), np.zeros((H, W), np.float32), np.full((H, W), .8, np.float32)

    def rausch(h, w, ry, rx=None):
        rx = ry if rx is None else rx
        fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * np.exp(-2 * np.pi ** 2 * ((ry * fy) ** 2 + (rx * fx) ** 2))).real
        return (a / a.std()).astype(np.float32)

    def ab(x, y, f, r, t):
        h, w = t.shape
        farbe[y:y + h, x:x + w], rau[y:y + h, x:x + w], hoehe[y:y + h, x:x + w] = f, r, t

    def bohle(h, w, rgb, wetter, aeste):
        """Faser entlang x, Jahresringe laufen um die Äste"""
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        q = y + 7 * rausch(h, w, 40, 260) + rng.uniform(0, 80)
        ast = np.zeros((h, w), np.float32)
        for _ in range(aeste):
            cx, cy, g = rng.uniform(.08, .92) * w, rng.uniform(.2, .8) * h, rng.uniform(6, 12)
            d = np.hypot((x - cx) / 1.6, y - cy) / g
            q -= np.sign(y - cy) * g * 1.4 * np.exp(-np.hypot((x - cx) / 4, y - cy) / g / 1.3)
            ast = np.maximum(ast, np.clip(1.4 - d, 0, 1))
        ring = np.sin(q * .42 + 1.5 * np.sin(q * .09)) * .5
        fein = rausch(h, w, .7, 28)
        riss = np.clip(rausch(h, w, .7, 90) + .4 * rausch(h, w, 30, 150) - 2.6, 0, 1) * wetter
        ton = 1 + .085 * ring + .05 * fein + .05 * rausch(h, w, 35, 120) - .5 * riss - .38 * ast
        f = np.array(rgb, np.float32) * ton[..., None]
        warm = np.clip(rausch(h, w, 25, 110) * .5, 0, 1)[..., None]
        f = f * (1 + warm * np.array((.06, -.01, -.09), np.float32))
        return f, .85 + .03 * fein - .05 * ast, .9 * ring + .6 * fein - 4 * riss + .6 * ast

    # Platte oben: hell verwittert, vom Regen fleckig; unten geschützt und brauner
    g = [round(i * N / BOHLEN) for i in range(BOHLEN + 1)]
    for (x0, y0), rgb, wetter in ((OBEN, (.605, .555, .49), 1), (UNTEN, (.52, .41, .285), .3)):
        f, r, t = np.empty((N, N, 3), np.float32), np.empty((N, N), np.float32), np.empty((N, N), np.float32)
        for i in range(BOHLEN):
            a, b = g[i], g[i + 1]
            f[a:b], r[a:b], t[a:b] = bohle(b - a, N, np.array(rgb) * (1, .94, 1.03, .97)[i], wetter, 2)
        if wetter == 1:
            fleck = np.clip(rausch(N, N, 26, 36) * .9 - .75, 0, 1) * .6 + np.clip(rausch(N, N, 7, 10) + .5 * rausch(N, N, 45) - 1.7, 0, 1) * .5
            f = f * (1 - .42 * fleck[..., None]) + np.array((.30, .27, .235), np.float32) * (.30 * fleck)[..., None]
            r -= .06 * fleck
            yy, xx = np.mgrid[0:N, 0:N]
            rand = np.minimum.reduce([yy, xx, N - 1 - yy, N - 1 - xx])
            f *= (1 - .16 * np.clip(1 - rand / 14, 0, 1) * np.clip(.7 + .4 * rausch(N, N, 9), 0, 1))[..., None]
        for k in g[1:-1]:                                      # Fugen: Schmutz sitzt darin
            for d, s in ((-2, .85), (-1, .6), (0, .6), (1, .85)):
                f[k + d] *= s
        ab(x0, y0, f, r, t)
    # Kanten: vorn Faser honigbraun, oben dunkler ausgewaschen; Stirnseiten Hirnholz heller
    h = round(DICK * S) + 2
    for n, (x0, y0) in enumerate(KANTE):
        if n < 2:
            f, r, t = bohle(h, N, (.55, .41, .265), .7, 1)
        else:
            f, r, t = np.empty((h, N, 3), np.float32), np.empty((h, N), np.float32), np.empty((h, N), np.float32)
            y, x = np.mgrid[0:h, 0:N].astype(np.float32)
            for i in range(BOHLEN):
                a, b = g[i], g[i + 1]
                d = np.hypot(x[:, a:b] - (a + b) / 2 - rng.uniform(-40, 40), (y[:, a:b] + rng.uniform(30, 90)) * 1.2)
                ring, fein = np.sin(d * .75 + rng.uniform(0, 6)) * .5, rausch(h, b - a, .8)
                riss = np.clip(rausch(h, b - a, 9, .8) - 2.2, 0, 1)
                f[:, a:b] = np.array((.60, .505, .37), np.float32) * (1 + .13 * ring + .05 * fein - .5 * riss)[..., None]
                r[:, a:b], t[:, a:b] = .9, .7 * ring + .5 * fein - 3 * riss
            for k in g[1:-1]:
                f[:, k - 1:k + 1] *= .45
        oben = np.clip(1 - np.arange(h) / 13, 0, 1)[:, None] * np.clip(.75 + .3 * rausch(h, N, 4, 14), 0, 1)
        f = f * (1 - .55 * oben[..., None]) + np.array((.33, .30, .265), np.float32) * (.55 * oben)[..., None]
        ab(x0, y0, f, r, t)
    # Pfosten: dunkelbraun gestrichener Stahl, vier Seiten; x = Höhe, links unten im Sand
    w, q = round((HOCH - DICK + TIEF) * S), round(PF * S)
    z = np.arange(w) / S - TIEF
    for i in range(4):
        fein = rausch(q, w, .7, 5)
        f = np.array((.155, .092, .066), np.float32) * (1 + .09 * rausch(q, w, 14, 70) + .04 * fein + .05 * rausch(q, w, 2, 30))[..., None]
        r, t = .55 + .05 * rausch(q, w, 12, 40) + .02 * fein, .5 * rausch(q, w, 18, 60) + .12 * fein
        y = np.arange(q)
        rand = np.clip(1 - np.minimum(y, q - 1 - y) / 5, 0, 1)[:, None]
        rost = np.clip((rausch(q, w, 2.2, 5) + 1.0 * rand + 1.3 * np.clip(1 - np.abs(z) / .10, 0, 1)[None] - 2.5) * 2, 0, 1)
        f = f * (1 - rost[..., None]) + np.array((.31, .155, .08), np.float32) * (rost * (1 + .15 * fein))[..., None]
        r, t = r * (1 - rost) + .9 * rost, t - .7 * rost + .3 * rost * fein
        sand = np.clip(1 - z / (.09 + .03 * rausch(q, w, 10, 30)), 0, 1) ** 1.5 * .6
        f = f * (1 - sand[..., None]) + np.array((.60, .53, .43), np.float32) * sand[..., None]
        ab(PFOSTEN[0], PFOSTEN[1] + i * q, f, r * (1 - sand) + .93 * sand, t)
    # Stahlplatte unten mit vier Schraubenköpfen
    n = round(ST * S)
    fein = rausch(n, n, 1)
    f = np.array((.155, .092, .066), np.float32) * (1 + .08 * rausch(n, n, 20) + .04 * fein)[..., None]
    t = .3 * fein
    y, x = np.mgrid[0:n, 0:n]
    for cy in (28, n - 28):
        for cx in (28, n - 28):
            d = np.hypot(x - cx, y - cy)
            f = np.where((d < 8)[..., None], np.array((.30, .28, .26), np.float32), f * (1 - .35 * np.clip(1 - np.abs(d - 10) / 4, 0, 1))[..., None])
            t = t + 2.5 * np.clip(9 - d, 0, 1.5)
    ab(*STAHL, f, .6 + .04 * fein, t)

    dy, dx = np.gradient(hoehe)
    nn = np.stack([-dx, dy, np.full_like(dx, 1.6)], -1)
    felder = [(*OBEN, N, N), (*UNTEN, N, N)] + [(*k, N, h) for k in KANTE] + [(PFOSTEN[0], PFOSTEN[1] + i * q, w, q) for i in range(4)] + [(*STAHL, n, n)]
    for x, y, b, hh in felder:                                 # keine Kante zwischen den Feldern
        nn[[y, y + hh - 1], x:x + b] = nn[y:y + hh, [x, x + b - 1]] = (0, 0, 1)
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


def netz(mat):
    v, f, uv = [], [], []

    def fl(pts, uvs, aussen):
        from mathutils import Vector
        p = [Vector(q) for q in pts]
        if (p[1] - p[0]).cross(p[2] - p[0]).dot(Vector(aussen)) < 0:
            pts, uvs = pts[::-1], uvs[::-1]
        f.append(range(len(v), len(v) + len(pts)))
        v.extend(pts)
        uv.append(uvs)

    a, c, b = A / 2, FASE, A / BOHLEN
    unt = HOCH - DICK
    auf = lambda p: (OBEN[0] + (p[0] + a) * S, OBEN[1] + (a - p[1]) * S)
    drunter = lambda p, o=UNTEN: (o[0] + (p[0] + a) * S, o[1] + (p[1] + a) * S)
    for i in range(BOHLEN):
        y0, y1, z = a - (i + 1) * b, a - i * b, HOCH + STUFE[i]
        ob = [(-a + c, y0 + c, z), (a - c, y0 + c, z), (a - c, y1 - c, z), (-a + c, y1 - c, z)]
        mi = [(-a, y0, z - c), (a, y0, z - c), (a, y1, z - c), (-a, y1, z - c)]
        fl(ob, [auf(p) for p in ob], (0, 0, 1))
        for k, n in enumerate(((0, -1, 1), (1, 0, 1), (0, 1, 1), (-1, 0, 1))):       # gebrochene Kanten
            q = [mi[k], mi[k - 3], ob[k - 3], ob[k]]
            fl(q, [auf(p) for p in q], n)
        q = [(-a, y0, unt), (a, y0, unt), (a, y1, unt), (-a, y1, unt)]
        fl(q, [drunter(p) for p in q], (0, 0, -1))
        zeile = lambda o, p: o[1] + 1 + (HOCH - p[2]) * S
        for s, o in ((1, KANTE[2]), (-1, KANTE[3])):                                 # Stirnseiten
            q = [(s * a, y0, unt), (s * a, y1, unt), (s * a, y1, z - c), (s * a, y0, z - c)]
            fl(q, [(o[0] + (a - p[1]) * S, zeile(o, p)) for p in q], (s, 0, 0))
        for s, y, o, da in ((1, y1, KANTE[0], i == 0), (-1, y0, KANTE[1], i == BOHLEN - 1)):
            if da:
                q = [(-a, y, unt), (a, y, unt), (a, y, z - c), (-a, y, z - c)]
                fl(q, [(o[0] + (p[0] + a) * S, zeile(o, p)) for p in q], (0, s, 0))
    # Stahlplatte
    s, z0 = ST / 2, unt - STD
    q = [(-s, -s, z0), (s, -s, z0), (s, s, z0), (-s, s, z0)]
    fl(q, [(STAHL[0] + (x + s) * S, STAHL[1] + (y + s) * S) for x, y, _ in q], (0, 0, -1))
    for k, n in enumerate(((0, -1, 0), (1, 0, 0), (0, 1, 0), (-1, 0, 0))):
        g = [q[k], q[k - 3]]
        fl(g + [(p[0], p[1], unt) for p in g[::-1]], [(STAHL[0] + x, STAHL[1] + y) for x, y in ((2, 60), (250, 60), (250, 67), (2, 67))], n)
    # Pfosten
    s, qb = PF / 2, PF * S
    e = [(-s, -s), (s, -s), (s, s), (-s, s)]
    for k, n in enumerate(((0, -1, 0), (1, 0, 0), (0, 1, 0), (-1, 0, 0))):
        p, r = e[k], e[k - 3]
        x1, y = PFOSTEN[0] + (z0 + TIEF) * S, PFOSTEN[1] + k * qb
        fl([(*p, -TIEF), (*r, -TIEF), (*r, z0), (*p, z0)], [(1, y + qb - .5), (1, y + .5), (x1, y + .5), (x1, y + qb - .5)], n)
    me = bpy.data.meshes.new("stehtisch")
    me.from_pydata(v, [], [list(g) for g in f])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for g in uv for x, y in g for c in (x / W, 1 - y / H)])
    me.materials.append(mat)
    print("GEPRUEFT", me.validate(verbose=True))
    me.calc_loop_triangles()
    print("STEHTISCH", len(me.loop_triangles), "Dreiecke")
    o = bpy.data.objects.new("stehtisch", me)
    bpy.context.scene.collection.objects.link(o)
    return o


# ------------------------------------------------------------------ im offenen Master
PLAETZE = ((.60, -3.95, 76), (3.25, -4.10, 256), (4.80, -4.30, 166))    # Hauskoordinaten u, w, Drehung: Reihe wie auf dem Foto


def platz(u, w):
    a = math.radians(14)
    return 29.36 - u * math.sin(a) + w * math.cos(a), -(20.16 + u * math.cos(a) + w * math.sin(a))


def in_master(ziel, boden):
    """boden(x, y) = Höhe des Sands; nur für neue Objekte"""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    c = bpy.data.collections.get("Neu_stehtisch")
    if not c:
        c = bpy.data.collections.new("Neu_stehtisch")
        bpy.data.collections["Strand_Objekte"].children.link(c)
    da_obs = [o for o in c.objects if o.type == "MESH"]
    alt = da_obs[0].data if da_obs else None
    if alt:                                                    # Namen frei machen
        am = alt.materials[0]
        ai = [n.image for n in am.node_tree.nodes if n.type == "TEX_IMAGE"]
        for x in [alt, am] + ai:
            x.name += "_alt"
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.objects = ["stehtisch"]
    neu = nimm.objects[0]
    me = neu.data
    if alt:
        for o in da_obs:
            o.data = me
        bpy.data.meshes.remove(alt)
        bpy.data.materials.remove(am)
        for x in ai:
            bpy.data.images.remove(x)
    else:
        for i, (u, w, d) in enumerate(PLAETZE):
            o = bpy.data.objects.new("Stehtisch_%d" % (i + 1), me)
            c.objects.link(o)
            x, y = platz(u, w)
            o.location, o.rotation_euler.z = (x, y, boden(x, y)), math.radians(d)
            da_obs.append(o)
    for n in me.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.image.filepath_raw = "//" + n.image.name + ".jpg"            # eingepackt; der Export nimmt den Dateinamen
    bpy.data.objects.remove(neu)
    return da_obs


def vorschau(o, pre):
    from mathutils import Vector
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
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 24, True
    s.render.resolution_x = s.render.resolution_y = 760
    s.view_settings.view_transform = "Standard"
    for n, p, ziel, l in (("foto", (1.3, -2.6, 1.35), (0, 0, .62), 50), ("oben", (.9, -1.1, 1.95), (0, 0, 1.05), 48),
                          ("nah", (.75, -.8, 1.25), (.25, -.35, 1.08), 45), ("unter", (.8, -1.1, .45), (0, 0, 1.0), 40)):
        cam.location, cam.data.lens = p, l
        cam.rotation_euler = (Vector(ziel) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = pre + n + ".png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ziel = os.path.abspath(a[0])
    os.makedirs(os.path.dirname(ziel), exist_ok=True)
    relief = os.path.abspath(a[1]) if len(a) > 1 and a[1] != "-" else os.path.dirname(ziel)
    f_, n_, r_ = bilder()
    ims = (bild("Stehtisch", f_, os.path.join(os.path.dirname(ziel), "Stehtisch.jpg"), True),
           bild("Stehtisch_relief", n_, os.path.join(relief, "stehtisch_Stehtisch_relief.jpg"), False),
           bild("Stehtisch_rau", r_, os.path.join(relief, "stehtisch_Stehtisch_rau.jpg"), False))
    ob = netz(material(*ims))
    bpy.ops.wm.save_as_mainfile(filepath=ziel)
    if len(a) > 2:
        vorschau(ob, a[2])
