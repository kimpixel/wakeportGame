# Einmalig im offenen Blender-Master ausgeführt: Bodenbild umschaltbar (Sat 1 | Sat 2 | Spiel) und Sand zum Malen.
#   WAKEPORT_ROOT = Projektordner setzen, dann ausführen und speichern. Ein zweiter Lauf baut nur das Material neu, die
#   gemalte Maske bleibt.
# Boden = Gelaende_Kern (200 x 200 m um die Anlagen), gemalt wird das Bild Strand_Sandmaske (2048 px, ca. 10 cm je Pixel,
# rot = Sand, grün = Gras, blau = Erde, rot + blau = grauer Schotter, schwarz = Luftbild). Umgeschaltet wird über Objekt-Eigenschaften am Boden, die Tasten dazu liefert der Text strand_panel.py.
# tools/export_strand.ps1 schreibt die Maske nach assets/geo/sand_maske.png, shaders/terrain.gdshader mischt genauso.
# Das Google-Bild (Sat 2) ist nur Malvorlage in Blender und darf nicht ins Spiel.
import os

import bpy
import numpy as np

ROOT = os.environ["WAKEPORT_ROOT"]
MASKE, PX = "Strand_Sandmaske", 2048
# Boden-UV des Google-Bilds aus den Weltkoordinaten (aus dem Objekt Google_Gelaende gerechnet)
GOOGLE_U = (0.00088004, 0.01015709, 0.58914672)
GOOGLE_V = (-0.01196862, 0.00103699, 0.83864964)
KACHEL = 4.0
SAND = (0.658, 0.558, 0.413)          # linear, wie sand_color im Shader
GRAS, TROCKEN, ERDE = (0.107, 0.171, 0.033), (0.296, 0.263, 0.089), (0.179, 0.107, 0.055)   # wie GRASS_COLOR … in terrain.gd


def bild(name, pfad):
    im = bpy.data.images.get(name) or bpy.data.images.load(pfad)
    im.name = name
    return im


def wasser(kern):
    """Wasserspiegel gut sichtbar: Farbe nach Tiefe, helle Linie genau am Ufer (nur Ansicht, das Spiel hat sein eigenes Wasser)."""
    n = 1024
    me = kern.data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    M = np.array(kern.matrix_world)
    z = (co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3])[:, 2]
    li, uv = np.empty(len(me.loops), np.int32), np.empty(len(me.loops) * 2, np.float32)
    me.loops.foreach_get("vertex_index", li)
    me.uv_layers[0].data.foreach_get("uv", uv)
    k = int(round(len(z) ** 0.5))
    ij = np.rint(uv.reshape(-1, 2) * (k - 1)).astype(int)
    gitter = np.zeros((k, k), np.float32)
    gitter[ij[:, 1], ij[:, 0]] = z[li]
    s = np.clip((np.arange(n) + 0.5) / n * (k - 1), 0, k - 1.001)
    i, f = s.astype(int), (s - s.astype(int)).astype(np.float32)
    q = gitter[:, i] * (1 - f) + gitter[:, i + 1] * f
    q = q[i] * (1 - f[:, None]) + q[i + 1] * f[:, None]
    alt = bpy.data.images.get("Strand_Tiefe")
    if alt:
        bpy.data.images.remove(alt)
    im = bpy.data.images.new("Strand_Tiefe", n, n, alpha=False, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"
    p = np.ones((n, n, 4), np.float32)
    p[..., :3] = np.clip(-q / 4.0, 0, 1)[..., None]        # 0 = Ufer, 1 = 4 m tief
    im.pixels.foreach_set(p.ravel())
    im.update()
    im.pack()

    ob = bpy.data.objects["Wasserspiegel"]
    ob.hide_select = True                                  # beim Anklicken nicht im Weg
    mat = ob.data.materials[0]
    mat.use_backface_culling = False                       # die Fläche zeigt nach unten, war von oben unsichtbar
    t = mat.node_tree
    t.nodes.clear()
    neu = lambda typ, x, y: (lambda nd: (setattr(nd, "location", (x, y)), nd)[1])(t.nodes.new(typ))
    # Lage im Bild aus den Weltkoordinaten, wie die UV des Bodens
    co3 = np.c_[(co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3])[:, :2], np.ones(len(z))]
    A = np.linalg.lstsq(co3[li], uv.reshape(-1, 2), rcond=None)[0].T
    pos, xy = neu("ShaderNodeNewGeometry", -1100, 0), neu("ShaderNodeCombineXYZ", -500, 0)
    for r, reihe in enumerate(A):
        d = neu("ShaderNodeVectorMath", -900, -r * 160)
        d.operation = "DOT_PRODUCT"
        d.inputs[1].default_value = (reihe[0], reihe[1], 0)
        plus = neu("ShaderNodeMath", -700, -r * 160)
        plus.inputs[1].default_value = reihe[2]
        t.links.new(pos.outputs["Position"], d.inputs[0])
        t.links.new(d.outputs["Value"], plus.inputs[0])
        t.links.new(plus.outputs[0], xy.inputs[r])
    b = neu("ShaderNodeTexImage", -300, 0)
    b.image, b.extension = im, "EXTEND"
    t.links.new(xy.outputs[0], b.inputs[0])
    ramp = neu("ShaderNodeValToRGB", 0, 100)
    deck = neu("ShaderNodeValToRGB", 0, -200)
    for nd, stufen in ((ramp, ((0.0, (0.9, 0.97, 1.0)), (0.018, (0.75, 0.93, 1.0)), (0.03, (0.08, 0.42, 0.55)), (0.2, (0.02, 0.2, 0.42)),
                               (0.8, (0.01, 0.08, 0.25)))),
                       (deck, ((0.0, (1, 1, 1)), (0.02, (0.9,) * 3), (0.04, (0.7,) * 3), (0.35, (0.95,) * 3)))):
        el = nd.color_ramp.elements
        el.remove(el[1])
        el[0].position, el[0].color = 0.0, (*stufen[0][1], 1)
        for wo, c in stufen[1:]:
            el.new(wo).color = (*c, 1)
        t.links.new(b.outputs["Color"], nd.inputs[0])
    sh = neu("ShaderNodeBsdfPrincipled", 350, 100)
    # Farbe als Leuchten: sonst überdeckt das Grau der Umgebung im Material-Modus das Blau
    sh.inputs["Base Color"].default_value = (0, 0, 0, 1)
    sh.inputs["Specular IOR Level"].default_value = 0.0
    sh.inputs["Emission Strength"].default_value = 1.0
    t.links.new(ramp.outputs[0], sh.inputs["Emission Color"])
    t.links.new(deck.outputs[0], sh.inputs["Alpha"])
    t.links.new(sh.outputs[0], neu("ShaderNodeOutputMaterial", 650, 100).inputs[0])


def ufer_ton(t, sandfarbe):
    """Sand wie im Spiel abdunkeln (terrain.gdshader): brauner Sand an steilen Kanten, nasser Saum am Wasser. Nur Ansicht „Spiel“."""
    pos = next(n for n in t.nodes if n.type == "NEW_GEOMETRY")
    ansicht = next(n for n in t.nodes if n.type == "ATTRIBUTE" and n.attribute_name == "Ansicht")

    def neu(typ, x, y, label="", **kw):
        n = t.nodes.new(typ)
        n.location, n.label = (x, y), label
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def stufe(quelle, von, bis, x, y, label):
        n = neu("ShaderNodeMapRange", x, y, label, interpolation_type="SMOOTHSTEP")
        t.links.new(quelle, n.inputs["Value"])
        n.inputs["From Min"].default_value, n.inputs["From Max"].default_value = von, bis
        return n.outputs[0]

    def anteil(f, dunkel, x, y):
        """dunkel + (1 - dunkel) * f"""
        n = neu("ShaderNodeVectorMath", x, y, operation="MULTIPLY_ADD")
        t.links.new(f, n.inputs[0])
        n.inputs[1].default_value, n.inputs[2].default_value = [1 - c for c in dunkel], dunkel
        return n.outputs[0]

    def mal(a, b, x, y):
        n = neu("ShaderNodeVectorMath", x, y, operation="MULTIPLY")
        t.links.new(a, n.inputs[0])
        t.links.new(b, n.inputs[1])
        return n.outputs[0]

    ort, richtung = neu("ShaderNodeSeparateXYZ", -1300, -1200), neu("ShaderNodeSeparateXYZ", -1300, -1350)
    t.links.new(pos.outputs["Position"], ort.inputs[0])
    t.links.new(pos.outputs["Normal"], richtung.inputs[0])
    nass = anteil(stufe(ort.outputs[2], 0.05, 0.4, -1100, -1200, "nasser Saum"), (0.62,) * 3, -900, -1200)
    steil = anteil(stufe(richtung.outputs[2], 0.72, 0.93, -1100, -1450, "Steilkante"), (0.76, 0.70, 0.63), -900, -1450)
    spiel = neu("ShaderNodeMath", -900, -1650, "nur Spiel", operation="COMPARE")
    t.links.new(next(s for s in ansicht.outputs if s.identifier == "Fac"), spiel.inputs[0])
    spiel.inputs[1].default_value, spiel.inputs[2].default_value = 3.0, 0.1
    mix = neu("ShaderNodeMix", -500, -1300, "Uferfarbe", data_type="RGBA")
    ein = {s.identifier: s for s in mix.inputs}
    t.links.new(spiel.outputs[0], ein["Factor_Float"])
    t.links.new(sandfarbe, ein["A_Color"])
    t.links.new(mal(sandfarbe, mal(nass, steil, -700, -1300), -600, -1450), ein["B_Color"])
    return next(s for s in mix.outputs if s.identifier == "Result_Color")


SCHOTTER = (0.214, 0.205, 0.192)       # linear, wie GRAVEL_COLOR in terrain.gd


def schotter_nachruesten():
    """Grauer Schotter (Maske: rot und blau zugleich voll) ins vorhandene Material einbauen, wie terrain.gdshaderinc"""
    t = bpy.data.objects["Gelaende_Kern"].material_slots[0].material.node_tree
    if any(n.label == "Schotter" for n in t.nodes):
        return print("SCHOTTER schon da")
    maske = next(n for n in t.nodes if n.label.startswith("Bodenmaske")).outputs["Color"].links[0].to_node
    wiese = next(n for n in t.nodes if n.label == "Gras und Erde")
    # die letzte Bodenfarbe vor dem Mischen mit dem Luftbild: Erde kommt über einen GREATER_THAN-Schalter auf Blau dazu
    schalter = next(l.to_node for l in maske.outputs[2].links if l.to_node.type == "MATH" and l.to_node.operation == "GREATER_THAN")
    boden = schalter.outputs[0].links[0].to_node
    farbe = next(s for s in boden.outputs if s.identifier == "Result_Color")
    ziele = [l.to_socket for l in farbe.links]

    def neu(typ, x, y, **kw):
        n = t.nodes.new(typ)
        n.location = (x, y)
        for k, v in kw.items():
            setattr(n, k, v)
        return n
    summe = neu("ShaderNodeMath", 0, 1000, operation="ADD")
    t.links.new(maske.outputs[0], summe.inputs[0])
    t.links.new(maske.outputs[2], summe.inputs[1])
    voll = neu("ShaderNodeMapRange", 160, 1000, interpolation_type="SMOOTHSTEP")
    t.links.new(summe.outputs[0], voll.inputs["Value"])
    voll.inputs["From Min"].default_value, voll.inputs["From Max"].default_value = 1.25, 1.75
    klein = neu("ShaderNodeVectorMath", -500, 1250, operation="SCALE")
    t.links.new(wiese.inputs[0].links[0].from_socket, klein.inputs[0])
    klein.inputs["Scale"].default_value = 2.3
    bild = neu("ShaderNodeTexImage", -300, 1250, image=wiese.image)
    t.links.new(klein.outputs[0], bild.inputs[0])
    st = neu("ShaderNodeSeparateColor", 0, 1250)
    t.links.new(bild.outputs["Color"], st.inputs[0])
    hell = neu("ShaderNodeMath", 160, 1250, operation="MULTIPLY_ADD")
    t.links.new(st.outputs[1], hell.inputs[0])
    hell.inputs[1].default_value, hell.inputs[2].default_value = 1.1, 0.45
    grau = neu("ShaderNodeVectorMath", 320, 1250, operation="SCALE")
    grau.inputs[0].default_value = SCHOTTER
    t.links.new(hell.outputs[0], grau.inputs["Scale"])
    mix = neu("ShaderNodeMix", 480, 1000, data_type="RGBA", label="Schotter")
    ein = {s.identifier: s for s in mix.inputs}
    t.links.new(voll.outputs[0], ein["Factor_Float"])
    t.links.new(farbe, ein["A_Color"])
    t.links.new(grau.outputs[0], ein["B_Color"])
    for z in ziele:
        t.links.new(next(s for s in mix.outputs if s.identifier == "Result_Color"), z)
    print("SCHOTTER eingebaut", len(ziele))


TRITT_KACHEL = 5.2                     # wie TRITT_TILE im Shader
FLECK, MULDE = (0.75, 0.54, 0.34), (0.90, 0.79, 0.67)      # linear, wie STAIN_COLOR / HOLLOW_COLOR in terrain.gd


def spuren_nachruesten():
    """Spuren im Sand (zertreten, platt, verfärbt) ins vorhandene Material einbauen, wie terrain.gdshaderinc; Profil und Fußabdrücke
    zeigt nur das Spiel. Bilder: Strand_Spuren (gemalt), Strand_Linien (aus den Linien gerechnet, strand_panel.py)."""
    for name in ("Strand_Spuren", "Strand_Linien"):
        im = bpy.data.images.get(name)
        if im is None:
            im = bpy.data.images.new(name, PX, PX, alpha=False)
            im.generated_color = (0, 0, 0, 1)
            im.colorspace_settings.name = "Non-Color"
            im.pack()
        im.use_fake_user = True
    ob = bpy.data.objects["Gelaende_Kern"]
    t = ob.material_slots[0].material.node_tree
    if any(n.label == "Spuren" for n in t.nodes):
        return print("SPUREN schon da")
    sand = next(n for n in t.nodes if n.type == "TEX_IMAGE" and n.label == "Sandtextur")
    ufer = next(n for n in t.nodes if n.label == "Uferfarbe")
    ton = next(s for s in ufer.inputs if s.identifier == "A_Color").links[0].from_socket
    uv = next(n for n in t.nodes if n.type == "UVMAP").outputs[0]
    pos = next(n for n in t.nodes if n.type == "NEW_GEOMETRY").outputs["Position"]
    ziele_sand, ziele_ton = [l.to_socket for l in sand.outputs["Color"].links], [l.to_socket for l in ton.links]

    def neu(typ, x, y, label="", **kw):
        n = t.nodes.new(typ)
        n.location, n.label = (x, y), label
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def misch(x, y, f, a, b, label="", art="MIX"):
        n = neu("ShaderNodeMix", x, y, label, data_type="RGBA", blend_type=art)
        ein = {s.identifier: s for s in n.inputs}
        for k, w in (("Factor_Float", f), ("A_Color", a), ("B_Color", b)):
            if isinstance(w, bpy.types.NodeSocket):
                t.links.new(w, ein[k])
            else:
                ein[k].default_value = w
        return next(s for s in n.outputs if s.identifier == "Result_Color")

    def bild(x, y, name, vec, label, ext):
        n = neu("ShaderNodeTexImage", x, y, label, image=bpy.data.images[name], extension=ext)
        t.links.new(vec, n.inputs[0])
        return n.outputs["Color"]

    karte = neu("ShaderNodeSeparateColor", -1500, -2050, "Spuren")
    t.links.new(misch(-1700, -2050, 1.0, bild(-2000, -1950, "Strand_Spuren", uv, "Spuren gemalt", "EXTEND"),
                      bild(-2000, -2250, "Strand_Linien", uv, "Spuren aus Linien", "EXTEND"), art="LIGHTEN"), karte.inputs[0])
    tuv = neu("ShaderNodeVectorMath", -2000, -2550, operation="SCALE")
    t.links.new(pos, tuv.inputs[0])
    tuv.inputs["Scale"].default_value = 1.0 / TRITT_KACHEL
    tief = bild(-1800, -2550, "Strand_Tritt", tuv.outputs[0], "zertreten", "REPEAT")
    relief = misch(-1200, -2300, karte.outputs[0], sand.outputs["Color"], tief)
    relief = misch(-1000, -2300, karte.outputs[1], relief, misch(-1200, -2600, 0.82, relief, (0.5, 0.5, 0.53, 1)))
    for z in ziele_sand:
        t.links.new(relief, z)
    hell = neu("ShaderNodeSeparateColor", -800, -2300)
    t.links.new(relief, hell.inputs[0])
    m = neu("ShaderNodeMapRange", -600, -2300, "warme Mulden", interpolation_type="SMOOTHSTEP")
    t.links.new(hell.outputs[2], m.inputs["Value"])
    m.inputs["From Min"].default_value, m.inputs["From Max"].default_value = 0.25, 0.55
    farbe = misch(-400, -2100, 1.0, ton, misch(-600, -2050, m.outputs[0], (*MULDE, 1), (1, 1, 1, 1)), art="MULTIPLY")
    farbe = misch(-200, -2100, karte.outputs[2], farbe, misch(-400, -2350, 1.0, farbe, (*FLECK, 1), art="MULTIPLY"))
    for z in ziele_ton:
        t.links.new(farbe, z)
    print("SPUREN eingebaut", len(ziele_sand), len(ziele_ton))


def sandbilder():
    """Texturen aus assets/geo neu laden (nach build_sand.py)"""
    for name, datei in (("Strand_Sand", "sand.jpg"), ("Strand_Tritt", "sand_tritt.jpg")):
        neu = bpy.data.images.load(os.path.join(ROOT, "assets", "geo", datei))
        neu.colorspace_settings.name = "Non-Color"
        neu.pack()
        alt = bpy.data.images.get(name)
        if alt:
            for n in bpy.data.objects["Gelaende_Kern"].material_slots[0].material.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image == alt:
                    n.image = neu
            alt.name = name + "_alt"
        neu.name = name
        neu.use_fake_user = True


def pfade_tief():
    """Trampelpfade und zertretene Stellen (rot) im Boden eindellen, nur zur Ansicht: ein Geometrie-Knoten-Modifikator, das Netz selbst
    bleibt (der Export liest es ohne Modifikator). Das Spiel rechnet dasselbe: Geo._dented (DENT, DENT_RIM, DENT_LAYERS), Werte in beiden gleich halten."""
    ob = bpy.data.objects["Gelaende_Kern"]
    alt = bpy.data.node_groups.get("Pfade_tief")
    if alt:
        bpy.data.node_groups.remove(alt)
    t = bpy.data.node_groups.new("Pfade_tief", "GeometryNodeTree")
    t.interface.new_socket("Netz", in_out="INPUT", socket_type="NodeSocketGeometry")
    t.interface.new_socket("Netz", in_out="OUTPUT", socket_type="NodeSocketGeometry")

    def neu(typ, x, y, **kw):
        n = t.nodes.new(typ)
        n.location = (x, y)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def rechne(op, x, y, *werte):
        n = neu("ShaderNodeMath", x, y, operation=op)
        for i, w in enumerate(werte):
            if isinstance(w, bpy.types.NodeSocket):
                t.links.new(w, n.inputs[i])
            else:
                n.inputs[i].default_value = w
        return n.outputs[0]

    def stufe(x, y, wert, von, bis):
        n = neu("ShaderNodeMapRange", x, y, interpolation_type="SMOOTHSTEP")
        t.links.new(wert, n.inputs["Value"])
        n.inputs["From Min"].default_value, n.inputs["From Max"].default_value = von, bis
        return n.outputs[0]

    uv = neu("GeometryNodeInputNamedAttribute", -1200, 0, data_type="FLOAT_VECTOR")
    uv.inputs["Name"].default_value = ob.data.uv_layers[0].name
    rot = []
    for i, name in enumerate(("Strand_Spuren", "Strand_Lagen")):        # gemalt | alle Trampelpfade zusammengezählt (strand_panel.py)
        b = neu("GeometryNodeImageTexture", -1000, -250 * i)
        b.inputs["Image"].default_value = bpy.data.images[name]
        t.links.new(uv.outputs[0], b.inputs["Vector"])
        r = neu("FunctionNodeSeparateColor", -750, -250 * i)
        t.links.new(b.outputs[0], r.inputs[0])
        rot.append(r.outputs[0])
    r = rechne("ADD", -400, -100, rot[0], rechne("MULTIPLY", -550, -250, rot[1], 5.0))
    rand = rechne("MULTIPLY", -100, 100, stufe(-350, 200, r, 0.0, 0.1), rechne("SUBTRACT", -220, 0, 1.0, stufe(-400, 0, r, 0.1, 0.4)))
    tief = rechne("SUBTRACT", 200, 0, rechne("MULTIPLY", 50, 100, rand, 0.01), rechne("MULTIPLY", 50, -100, r, 0.05))
    ort = neu("ShaderNodeSeparateXYZ", 0, -300)
    t.links.new(neu("GeometryNodeInputPosition", -200, -300).outputs[0], ort.inputs[0])
    weg = neu("ShaderNodeCombineXYZ", 550, -100)
    t.links.new(rechne("MULTIPLY", 380, -100, tief, stufe(180, -300, ort.outputs[2], 0.3, 0.8)), weg.inputs[2])
    setze = neu("GeometryNodeSetPosition", 750, 0)
    t.links.new(neu("NodeGroupInput", 550, 150).outputs[0], setze.inputs["Geometry"])
    t.links.new(weg.outputs[0], setze.inputs["Offset"])
    t.links.new(setze.outputs[0], neu("NodeGroupOutput", 950, 0).inputs[0])
    m = ob.modifiers.get("Pfade_tief") or ob.modifiers.new("Pfade_tief", "NODES")
    m.node_group = t
    print("PFADE eingedellt")


def ufer_nachruesten():
    """nur die Uferfarbe ins vorhandene Material einbauen, sonst nichts anfassen"""
    t = bpy.data.objects["Gelaende_Kern"].material_slots[0].material.node_tree
    if any(n.label == "Uferfarbe" for n in t.nodes):
        return print("UFERFARBE schon da")
    n = next(n for n in t.nodes if n.type == "VECT_MATH" and n.operation == "SCALE" and not n.inputs[0].is_linked
             and max(abs(a - b) for a, b in zip(n.inputs[0].default_value, SAND)) < 0.001)
    ziele = [l.to_socket for l in n.outputs[0].links]
    neu = ufer_ton(t, n.outputs[0])
    for z in ziele:
        t.links.new(neu, z)
    print("UFERFARBE eingebaut", len(ziele))


def einrichten():
    ob = bpy.data.objects["Gelaende_Kern"]
    maske = bpy.data.images.get(MASKE)
    if maske is None:
        maske = bpy.data.images.new(MASKE, PX, PX, alpha=False)
        maske.generated_color = (0, 0, 0, 1)
        maske.colorspace_settings.name = "Non-Color"
        maske.pack()
    maske.use_fake_user = True
    # früher weiß = Sand: auf rot umstellen
    p = np.empty(len(maske.pixels), np.float32)
    maske.pixels.foreach_get(p)
    p = p.reshape(-1, 4)
    weiss = (p[:, 1] > 0.004) & (np.abs(p[:, 0] - p[:, 1]) < 0.01) & (np.abs(p[:, 0] - p[:, 2]) < 0.01)
    if weiss.any():
        p[weiss, 1:3] = 0
        maske.pixels.foreach_set(p.ravel())
        maske.update()
        maske.pack()
    wiese = bpy.data.images.get("Strand_Wiese")
    if wiese:
        bpy.data.images.remove(wiese)
    wiese = bild("Strand_Wiese", os.path.join(ROOT, "assets", "geo", "wiese.jpg"))
    wiese.colorspace_settings.name = "Non-Color"
    wiese.pack()
    sand = bpy.data.images.get("Strand_Sand")
    if sand:
        bpy.data.images.remove(sand)
    sand = bild("Strand_Sand", os.path.join(ROOT, "assets", "geo", "sand.jpg"))
    sand.colorspace_settings.name = "Non-Color"
    sand.pack()

    for name, wert, unten, oben, text in (("Ansicht", 1, 1, 3, "1 = Sat 1, 2 = Sat 2 (Google), 3 = Spiel"),
                                          ("Sand_zeigen", 0.6, 0.0, 1.0, "wie deckend der gemalte Sand über Sat 1 und Sat 2 liegt")):
        if name not in ob:
            ob[name] = wert
        ob.id_properties_ui(name).update(min=unten, max=oben, description=text)

    mat = ob.material_slots[0].material
    t = mat.node_tree
    dop = next(n.image for n in t.nodes if n.type == "TEX_IMAGE" and n.image and n.image.name.startswith("dop_core"))
    t.nodes.clear()

    def neu(typ, x, y, **kw):
        n = t.nodes.new(typ)
        n.location = (x, y)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def an(ziel, *werte):
        for i, w in enumerate(werte):
            if isinstance(w, bpy.types.NodeSocket):
                t.links.new(w, ziel.inputs[i])
            elif w is not None:
                ziel.inputs[i].default_value = w
        return ziel

    def rechne(op, x, y, *werte, **kw):
        return an(neu("ShaderNodeMath", x, y, operation=op, **kw), *werte).outputs[0]

    def misch(x, y, f, a, b):
        n = neu("ShaderNodeMix", x, y, data_type="RGBA")
        ein = {s.identifier: s for s in n.inputs}
        for k, w in (("Factor_Float", f), ("A_Color", a), ("B_Color", b)):
            if isinstance(w, bpy.types.NodeSocket):
                t.links.new(w, ein[k])
            else:
                ein[k].default_value = w
        return next(s for s in n.outputs if s.identifier == "Result_Color")

    uv = neu("ShaderNodeUVMap", -1500, 500, uv_map=ob.data.uv_layers[0].name).outputs[0]
    pos = neu("ShaderNodeNewGeometry", -1500, 0)
    xyz = an(neu("ShaderNodeSeparateXYZ", -1300, 0), pos.outputs["Position"])

    def tex(x, y, image, vec, label, ext="REPEAT"):
        n = neu("ShaderNodeTexImage", x, y, image=image, extension=ext, label=label)
        t.links.new(vec, n.inputs[0])
        return n

    sat1 = tex(-800, 700, dop, uv, "Sat 1 (Hessen)")
    guv = neu("ShaderNodeCombineXYZ", -1000, 350)
    for i, (a, b, c) in enumerate((GOOGLE_U, GOOGLE_V)):
        s = rechne("ADD", -1080, 420 - i * 160, rechne("MULTIPLY", -1240, 420 - i * 160, xyz.outputs[0], a),
                   rechne("MULTIPLY_ADD", -1160, 340 - i * 160, xyz.outputs[1], b, c))
        t.links.new(s, guv.inputs[i])
    sat2 = tex(-800, 380, bpy.data.images["Google_Oben"], guv.outputs[0], "Sat 2 (Google)", "CLIP")
    google = misch(-500, 480, sat2.outputs["Alpha"], sat1.outputs["Color"], sat2.outputs["Color"])

    def schalter(name, y):
        n = neu("ShaderNodeAttribute", -1500, y, attribute_type="OBJECT", attribute_name=name, label=name)
        return next(s for s in n.outputs if s.identifier == "Fac")
    ansicht, zeigen = schalter("Ansicht", -300), schalter("Sand_zeigen", -480)
    foto = misch(-250, 600, rechne("COMPARE", -500, 260, ansicht, 2.0, 0.1), sat1.outputs["Color"], google)

    # Sand wie im Spiel: Maske mit körnigem Rand, Farbe x Helligkeit, Mulden in der Normalen
    suv = an(neu("ShaderNodeVectorMath", -1000, -100, operation="SCALE"), pos.outputs["Position"])
    suv.inputs["Scale"].default_value = 1.0 / KACHEL
    s = an(neu("ShaderNodeSeparateColor", -520, -100), tex(-800, -100, sand, suv.outputs[0], "Sandtextur").outputs["Color"])
    # Ausgefranster Rand: Maske wird an verrauschter Stelle gelesen (Zungen und Inseln, dazu gestreute Körner). Das Spiel
    # macht dasselbe aus der weichgezeichneten Maske (master.py SAND_WEICH, terrain.gdshader). Klein halten (vorher 8 m und 2,4 m):
    # sonst streut die Farbe weit um den Pinsel und die gemalte Stelle bekommt Löcher (Nutzer).
    zungen = neu("ShaderNodeTexNoise", -1500, -700)
    for k, w in (("Scale", 0.55), ("Detail", 5.0), ("Roughness", 0.65)):
        zungen.inputs[k].default_value = w
    t.links.new(pos.outputs["Position"], zungen.inputs["Vector"])
    raster = an(neu("ShaderNodeVectorMath", -1500, -950, operation="SNAP"), pos.outputs["Position"], (0.03, 0.03, 100.0))
    korn = an(neu("ShaderNodeTexWhiteNoise", -1330, -950), raster.outputs[0])
    versatz = None
    for quelle, weite, y in ((zungen.outputs["Color"], 2.0, -700), (korn.outputs["Color"], 0.8, -950)):
        a = an(neu("ShaderNodeVectorMath", -1160, y, operation="SUBTRACT"), quelle, (0.5, 0.5, 0.5))
        a = an(neu("ShaderNodeVectorMath", -1000, y, operation="SCALE"), a.outputs[0])
        a.inputs["Scale"].default_value = weite / 200.0            # Bild = 200 m
        a = an(neu("ShaderNodeVectorMath", -900, y, operation="ADD"), versatz or uv, a.outputs[0])
        versatz = a.outputs[0]
    m = tex(-800, -400, maske, versatz, "Bodenmaske (hier wird gemalt)", "EXTEND")
    mk = an(neu("ShaderNodeSeparateColor", -650, -700), m.outputs["Color"])
    alles = rechne("MINIMUM", -500, -760, rechne("ADD", -500, -700, rechne("ADD", -650, -850, mk.outputs[0], mk.outputs[1]), mk.outputs[2]), 1.0)
    rauh = rechne("MULTIPLY", -350, -420, rechne("SUBTRACT", -500, -420, s.outputs[2], 0.5), 2.4)
    kern = rechne("MULTIPLY", -350, -600, alles, rechne("SUBTRACT", -500, -600, 1.0, alles))
    rand = rechne("MULTIPLY_ADD", -200, -500, rauh, kern, alles)
    mr = neu("ShaderNodeMapRange", -50, -500, interpolation_type="SMOOTHSTEP")
    for k, w in (("Value", rand), ("From Min", 0.3), ("From Max", 0.7)):
        if isinstance(w, bpy.types.NodeSocket):
            t.links.new(w, mr.inputs[k])
        else:
            mr.inputs[k].default_value = w
    decke = rechne("MULTIPLY", 120, -400, mr.outputs[0],
                   rechne("MAXIMUM", 0, -250, zeigen, rechne("COMPARE", -200, -250, ansicht, 3.0, 0.1)))
    hell = rechne("MULTIPLY_ADD", -300, -50, s.outputs[2], 0.8, 0.6)
    sandfarbe = an(neu("ShaderNodeVectorMath", -120, 0, operation="SCALE"), SAND)
    t.links.new(hell, sandfarbe.inputs["Scale"])
    ws = an(neu("ShaderNodeSeparateColor", -520, 60), tex(-800, 60, wiese, suv.outputs[0], "Gras und Erde").outputs["Color"])
    def getoent(y, ton, hell):
        n = an(neu("ShaderNodeVectorMath", 60, y, operation="SCALE"), ton)
        t.links.new(hell, n.inputs["Scale"])
        return n.outputs[0]
    duerr = neu("ShaderNodeMapRange", -200, 40)
    for k, w in (("Value", ws.outputs[2]), ("From Min", 0.45), ("From Max", 1.0), ("To Max", 0.85)):
        if isinstance(w, bpy.types.NodeSocket):
            t.links.new(w, duerr.inputs[k])
        else:
            duerr.inputs[k].default_value = w
    gras = getoent(60, misch(-60, 60, duerr.outputs[0], (*GRAS, 1), (*TROCKEN, 1)), rechne("MULTIPLY_ADD", -200, 100, ws.outputs[0], 1.3, 0.35))
    erde = getoent(-60, ERDE, rechne("MULTIPLY_ADD", -200, -40, ws.outputs[1], 1.1, 0.45))
    sg = misch(120, 260, rechne("GREATER_THAN", 0, 260, mk.outputs[1], rechne("MULTIPLY", -100, 300, alles, 0.5)), ufer_ton(t, sandfarbe.outputs[0]), gras)
    sge = misch(180, 320, rechne("GREATER_THAN", 0, 340, mk.outputs[2], rechne("MULTIPLY", -100, 340, alles, 0.5)), sg, erde)
    farbe = misch(250, 400, decke, foto, sge)
    kipp = an(neu("ShaderNodeCombineXYZ", -200, 180), rechne("SUBTRACT", -350, 220, s.outputs[0], 0.5),
              rechne("SUBTRACT", -350, 140, s.outputs[1], 0.5), 0.0)
    kipp2 = an(neu("ShaderNodeVectorMath", 250, 100, operation="SCALE"), kipp.outputs[0])
    t.links.new(decke, kipp2.inputs["Scale"])
    summe = an(neu("ShaderNodeVectorMath", 420, 100, operation="ADD"), pos.outputs["Normal"], kipp2.outputs[0])
    norm = an(neu("ShaderNodeVectorMath", 580, 100, operation="NORMALIZE"), summe.outputs[0])

    b = neu("ShaderNodeBsdfPrincipled", 760, 300)
    b.inputs["Roughness"].default_value = 0.95
    b.inputs["Specular IOR Level"].default_value = 0.2
    t.links.new(farbe, b.inputs["Base Color"])
    t.links.new(norm.outputs[0], b.inputs["Normal"])
    t.links.new(b.outputs[0], neu("ShaderNodeOutputMaterial", 1050, 300).inputs[0])
    t.nodes.active = m

    sandbilder()
    spuren_nachruesten()
    schotter_nachruesten()
    wasser(ob)

    # Tasten: als Text im Master, läuft beim Öffnen (Blender fragt ggf. „Ausführung erlauben“)
    pfad = os.path.join(ROOT, "tools", "strand", "strand_panel.py")
    txt = bpy.data.texts.get("strand_panel.py") or bpy.data.texts.new("strand_panel.py")
    txt.clear()
    txt.write(open(pfad, encoding="utf-8").read())
    txt.use_module = True
    exec(compile(txt.as_string(), "strand_panel.py", "exec"), {"__name__": "__main__"})
    print("BODEN eingerichtet")


if __name__ == "__main__":
    einrichten()
