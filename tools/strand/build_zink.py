# Verzinkung der Masten aus der Nähe: Zinkblumen (kristalline Flecken, 6 bis 20 mm, jede spiegelt etwas anders). Farbe und Fleckigkeit
# des Mastbilds (build_mast.py) bleiben, die Zinkblumen kommen als feine zweite Lage darüber und mitteln sich mit dem Abstand weg.
#   assets/buildings/relief/zink_farbe.jpg   Helligkeit (malgenommen), kachelt auf 0,5 m
#   assets/buildings/relief/zink_relief.jpg  Normalen: jede Zinkblume leicht anders geneigt
#   assets/buildings/relief/zink_maske.png   wo das Mastbild Zink zeigt (gleiche UV wie mast_textur)
#
# 1) Bilder:  blender -b --factory-startup --python tools/strand/build_zink.py -- assets/buildings
# 2) Master:  Skript in Blender laden (__name__ nicht "__main__") und in_master(ORDNER_RELIEF) aufrufen (nur Ansicht, geht nicht ins glb)
import os
import sys

import bpy
import numpy as np

N = 1024                            # Pixel je Kachel (0,5 mm je Pixel)
KACHEL = .5                         # m, gleich in BeachProps.ZINC_TILE
ZELLEN = 40                         # Zinkblumen je Kachel und Richtung
METALL = .3


def bild(name, p, pfad, daten):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :3] = np.clip(p if p.ndim == 3 else p[..., None], 0, 1)
    im = bpy.data.images.new(name, w, h)
    if daten:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll[::-1].ravel())
    im.filepath_raw, im.file_format = pfad, "PNG" if pfad.endswith("png") else "JPEG"
    im.save(quality=93)
    if not os.path.exists(pfad + ".import"):
        with open(pfad + ".import", "w", newline="\n") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                    f'compress/normal_map={1 if "relief" in name else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("ZINK", name, w, h)


def blumen():
    """Helligkeit (0..1) und Normalen; jeder Bildpunkt gehört zum nächsten Keim, die Keime wachsen verschieden schnell"""
    rng = np.random.default_rng(11)
    z = ZELLEN
    keim = rng.uniform(.05, .95, (z, z, 2))
    wuchs = rng.uniform(.8, 1.3, (z, z))
    y, x = (np.mgrid[0:N, 0:N] + .5) / N * z
    iy, ix = y.astype(int), x.astype(int)
    best, zweit = np.full((N, N), 9.), np.full((N, N), 9.)
    wer, dx, dy = np.zeros((N, N), int), np.zeros((N, N)), np.zeros((N, N))
    for a in range(-2, 3):
        for b in range(-2, 3):
            cy, cx = (iy + a) % z, (ix + b) % z
            qy, qx = iy + a + keim[cy, cx, 0] - y, ix + b + keim[cy, cx, 1] - x
            d = np.hypot(qx, qy) / wuchs[cy, cx]
            nah = d < best
            zweit = np.where(nah, best, np.minimum(zweit, d))
            best = np.where(nah, d, best)
            wer, dx, dy = np.where(nah, cy * z + cx, wer), np.where(nah, qx, dx), np.where(nah, qy, dy)
    hell = rng.normal(0, 1, z * z)[wer]
    th = rng.uniform(0, np.pi, z * z)[wer]
    # Federn: feine Äste in Kristallrichtung, je Sechstel gespiegelt
    w = (np.arctan2(dy, dx) - th) % (np.pi / 3) - np.pi / 6
    r = np.hypot(dx, dy)
    ast = np.sin((r * np.cos(w) * 1.0 + np.abs(r * np.sin(w)) * 1.7) * 34)
    rand = np.exp(-((zweit - best) / .022) ** 2)
    korn = rng.normal(0, 1, (N, N))
    a = 1 + np.clip(hell, -1.8, 1.8) * .018 + ast * (.012 + .004 * hell) - rand * .006 + korn * .012
    kipp, richt = rng.uniform(.01, .06, z * z)[wer], rng.uniform(0, 2 * np.pi, z * z)[wer]
    n = np.stack([kipp * np.cos(richt) + ast * .014 * np.cos(th) + korn * .008, kipp * np.sin(richt) + ast * .014 * np.sin(th), np.ones((N, N))], -1)
    return np.clip(a / a.mean() * .95, 0, 1), n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5


def bilder(wurzel):
    ziel = os.path.join(wurzel, "relief")
    a, n = blumen()
    # Mittelwert der Helligkeit in linearem Licht: nahe 1, damit das Mastbild im Spiel nicht dunkler wird
    print("ZINK Mittel linear %.4f" % np.mean(((a + .055) / 1.055) ** 2.4))
    bild("zink_farbe", a, os.path.join(ziel, "zink_farbe.jpg"), False)
    bild("zink_relief", n, os.path.join(ziel, "zink_relief.jpg"), True)
    im = bpy.data.images.load(os.path.join(wurzel, "strand", "mast_mast_textur.jpg"))
    w, h = im.size
    p = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(p)
    p = p.reshape(h, w, 4)[::-1, :, :3].mean(-1)
    m = np.zeros((h, w))
    m[:, :w // 4] = p[:, :w // 4] > .3                # Spalten rail und zinc, ohne die Löcher
    bild("zink_maske", m, os.path.join(ziel, "zink_maske.png"), True)


def in_master(ordner):
    """Zinkblumen in die Mast-Materialien; das Farbbild bleibt der Knoten, den der Export nimmt (master.py glatt_fuer_export)"""
    def lade(datei, daten):
        alt = bpy.data.images.get(datei)
        if alt:
            bpy.data.images.remove(alt)
        im = bpy.data.images.load(os.path.join(ordner, datei))
        im.name = datei
        if daten:
            im.colorspace_settings.name = "Non-Color"
        im.pack()
        return im
    farbe, relief, maske = lade("zink_farbe.jpg", False), lade("zink_relief.jpg", True), lade("zink_maske.png", True)
    px = np.empty(len(farbe.pixels), np.float32)
    farbe.pixels.foreach_get(px)
    s = px.reshape(-1, 4)[:, 0]
    mittel = float(np.mean(((s + .055) / 1.055) ** 2.4))
    fertig = []
    for ma in bpy.data.materials:
        if ma.name.split(".")[0] != "Mast":
            continue
        nt = ma.node_tree
        for n in [n for n in nt.nodes if n.name.startswith("Ansicht")]:
            nt.nodes.remove(n)
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        bild_ = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
        ma["farbbild"] = bild_.name

        def neu(art, k):
            n = nt.nodes.new(art)
            n.name = "Ansicht_" + k
            return n
        ort, mass = neu("ShaderNodeTexCoord", "ort"), neu("ShaderNodeMapping", "mass")
        mass.inputs["Scale"].default_value = (1 / KACHEL,) * 3
        nt.links.new(ort.outputs["Object"], mass.inputs["Vector"])
        tf, tr, tm = neu("ShaderNodeTexImage", "farbe"), neu("ShaderNodeTexImage", "relief"), neu("ShaderNodeTexImage", "maske")
        tf.image, tr.image, tm.image = farbe, relief, maske
        for t in (tf, tr):
            t.projection, t.projection_blend = "BOX", .15
            nt.links.new(mass.outputs["Vector"], t.inputs["Vector"])
        heller = neu("ShaderNodeVectorMath", "heller")
        heller.operation = "SCALE"
        heller.inputs["Scale"].default_value = 1 / mittel
        nt.links.new(tf.outputs["Color"], heller.inputs[0])
        mix = neu("ShaderNodeMix", "mal")
        mix.data_type, mix.blend_type, mix.clamp_result = "RGBA", "MULTIPLY", False
        ein = [i for i in mix.inputs if i.type == "RGBA"]
        nt.links.new(tm.outputs["Color"], mix.inputs[0])
        nt.links.new(bild_.outputs["Color"], ein[0])
        nt.links.new(heller.outputs["Vector"], ein[1])
        nt.links.new(next(o for o in mix.outputs if o.type == "RGBA"), b.inputs["Base Color"])
        nm = neu("ShaderNodeNormalMap", "normal")
        nt.links.new(tr.outputs["Color"], nm.inputs["Color"])
        nt.links.new(tm.outputs["Color"], nm.inputs["Strength"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
        met = neu("ShaderNodeMath", "metall")
        met.operation = "MULTIPLY"
        met.inputs[1].default_value = METALL
        nt.links.new(tm.outputs["Color"], met.inputs[0])
        nt.links.new(met.outputs[0], b.inputs["Metallic"])
        rau = neu("ShaderNodeMapRange", "rau")
        rau.inputs["To Min"].default_value, rau.inputs["To Max"].default_value = .55, .40
        nt.links.new(tm.outputs["Color"], rau.inputs["Value"])
        nt.links.new(rau.outputs[0], b.inputs["Roughness"])
        fertig.append(ma.name)
    return fertig


if __name__ == "__main__" and "--" in sys.argv:
    bilder(os.path.abspath(sys.argv[sys.argv.index("--") + 1]))
