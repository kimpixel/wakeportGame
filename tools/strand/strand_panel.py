# Tasten „Strand“ in der Seitenleiste der 3D-Ansicht (Taste N): Bodenbild umschalten, Sand/Gras/Erde malen,
# Spuren zeichnen, Pflanzen und Steine setzen, Sonne wie in den Luftbildern.
# Liegt als Text im Blender-Master und läuft beim Öffnen, wenn Blender Skripte ausführen darf.
import math
import random
import time

import bpy
import gpu
from bpy_extras import view3d_utils
from gpu_extras.batch import batch_for_shader
import numpy as np
from mathutils import Vector
from mathutils.geometry import interpolate_bezier

BODEN, MASKE = "Gelaende_Kern", "Strand_Sandmaske"
SAND, GRAS, ERDE, LEER = (1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, 0)       # Farben in der Maske
SCHOTTER = (1, 0, 1)                                                      # Sand und Erde zugleich = grauer Schotter


SETZT = {"nr": 0, "was": ""}      # welches Setzen-Werkzeug gilt: jedes neue Werkzeug und jede andere Taste beendet das alte


def setzen_beenden():
    SETZT["nr"] += 1
    SETZT["was"] = ""


def boden():
    return bpy.data.objects.get(BODEN)


# ---- Spuren: gemalt (Bild Strand_Spuren: rot = zertreten, grün = platt gefahren, blau = Verfärbung) und als Linien
# (Collection Strand_Spuren, je Linie eine Kurve mit den Eigenschaften spur / breite / kraft). Aus beidem wird die Spurenkarte.
SPUREN, LINIEN = "Strand_Spuren", "Strand_Linien"
TIEFE, LAGEN = "Strand_Lagen", 5.0      # Tiefe der Trampelpfade: überlagerte Pfade zählen zusammen, volles Weiß = so viele Lagen (Geo.DENT_LAYERS)
# Art: Taste, Farbe der Linie in Blender, Breite in m, Kraft 0..1
SPUR = {"auto": ("Auto", (1.0, 0.75, 0.0), 2.4, 0.8), "fahrrad": ("Fahrrad", (0.1, 0.5, 1.0), 0.2, 0.8),
        "trampel": ("Trampelpfad", (0.1, 0.8, 0.3), 1.5, 0.9)}


def spur_punkte(o, schritt=0.25):
    """Linie als Punkte (Blender-Welt, x/y) im festen Abstand"""
    raus = []
    for s in o.data.splines:
        if s.type == "BEZIER":
            b, pts = s.bezier_points, []
            for i in range(len(b) - 1):
                pts += interpolate_bezier(b[i].co, b[i].handle_right, b[i + 1].handle_left, b[i + 1].co, 24)[:-1 if i < len(b) - 2 else None]
        else:
            pts = [p.co.to_3d() for p in s.points]
        if len(pts) < 2:
            continue
        w = np.array([(o.matrix_world @ p)[:2] for p in pts])
        l = np.r_[0, np.cumsum(np.hypot(*np.diff(w, axis=0).T))]
        if l[-1] < 2 * schritt:
            continue
        t = np.linspace(0, l[-1], max(int(l[-1] / schritt) + 1, 3))
        raus.append(np.c_[np.interp(t, l, w[:, 0]), np.interp(t, l, w[:, 1])])
    return raus


def spur_linien():
    c = bpy.data.collections.get(SPUREN)
    return [o for o in c.objects if o.type == "CURVE" and o.get("spur") in SPUR and not o.get("aus")] if c else []


def boden_uv():
    """2 x 3 Matrix: Blender-Welt x, y, 1 -> UV des Bodenbilds"""
    o = boden()
    me = o.data
    co, li, uv = np.empty(len(me.vertices) * 3, np.float32), np.empty(len(me.loops), np.int32), np.empty(len(me.loops) * 2, np.float32)
    me.vertices.foreach_get("co", co)
    me.loops.foreach_get("vertex_index", li)
    me.uv_layers[0].data.foreach_get("uv", uv)
    M = np.array(o.matrix_world)
    w = co.reshape(-1, 3)[li[::97]] @ M[:3, :3].T + M[:3, 3]
    return np.linalg.lstsq(np.c_[w[:, :2], np.ones(len(w))].astype(float), uv.reshape(-1, 2)[::97].astype(float), rcond=None)[0].T


def linien_karte(n=2048):
    """Linien als Bild (n x n, Zeile 0 = unten): rgb = Fahrbahn mit zwei Radspuren, Fahrradspur, Trampelpfad; vierter Kanal = Summe
    aller Trampelpfade (über 1, wo sie sich überlagern), daraus wird die Tiefe"""
    karte = np.zeros((n, n, 4), np.float32)
    A = boden_uv()
    px = n * np.linalg.norm(A[0, :2])                          # Pixel je Meter
    glatt = lambda x, a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
    for o in spur_linien():
        breit, kraft = o.get("breite", SPUR[o["spur"]][2]) / 2, o.get("kraft", SPUR[o["spur"]][3])
        for w in spur_punkte(o):
            p = (np.c_[w, np.ones(len(w))] @ A.T) * n - 0.5
            rand = int((max(breit, 1.0) + 1) * px) + 2
            x0, y0 = np.maximum(p.min(0).astype(int) - rand, 0)
            x1, y1 = np.minimum(p.max(0).astype(int) + rand, n)
            if x1 <= x0 or y1 <= y0:
                continue
            best = np.full((y1 - y0, x1 - x0), 1e9, np.float32)
            ende = np.zeros_like(best)
            for i in range(len(p) - 1):                         # Abstand zur Linie, je Teilstück nur im kleinen Ausschnitt
                a, b = p[i], p[i + 1]
                xa, ya = np.maximum(np.minimum(a, b).astype(int) - rand - [x0, y0], 0)
                xb, yb = np.minimum(np.maximum(a, b).astype(int) + rand, [x1, y1]) - [x0, y0]
                if xb <= xa or yb <= ya:
                    continue
                gy, gx = np.mgrid[ya:yb, xa:xb].astype(np.float32)
                gx, gy = gx + x0 - a[0], gy + y0 - a[1]
                v = b - a
                t = np.clip((gx * v[0] + gy * v[1]) / max(v @ v, 1e-9), 0, 1)
                d = np.hypot(gx - t * v[0], gy - t * v[1]) / px
                s = np.s_[ya:yb, xa:xb]
                nah = d < best[s]
                best[s] = np.where(nah, d, best[s])
                ende[s] = np.where(nah, np.minimum(i + t, len(p) - 1 - i - t) * 0.25, ende[s])
            f = kraft * glatt(ende, 0.0, 2.0)
            z = karte[y0:y1, x0:x1]
            if o["spur"] == "auto":
                g = np.maximum(0.6 * (1 - glatt(best, breit * 0.6, breit * 1.25)), 1 - glatt(np.abs(best - 0.76), 0.1, 0.24))
                z[..., 1] = np.maximum(z[..., 1], g * f)
            elif o["spur"] == "fahrrad":
                z[..., 1] = np.maximum(z[..., 1], (1 - glatt(best, 0.02, 0.12)) * f * 0.8)
            else:
                g = (1 - glatt(best, breit * 0.45, breit * 1.2)) * f
                z[..., 0] = np.maximum(z[..., 0], g)
                z[..., 3] += g
    return karte


def linien_zeigen():
    """Spurenkarte der Linien für die Ansicht in Blender neu rechnen"""
    karte = linien_karte()
    for name, werte in ((LINIEN, karte[..., :3]), (TIEFE, np.minimum(karte[..., 3:] / LAGEN, 1))):
        im = bpy.data.images.get(name)
        if im is None:
            im = bpy.data.images.new(name, 2048, 2048, alpha=False)
            im.colorspace_settings.name = "Non-Color"
            im.use_fake_user = True
        p = np.ones((2048, 2048, 4), np.float32)
        p[..., :3] = werte
        im.pixels.foreach_set(p.ravel())
        im.update()
        im.pack()
    if bpy.data.objects.get("Gelaende_Kern"):
        bpy.data.objects["Gelaende_Kern"].update_tag()                # Mulden (pfade_tief) nachrechnen
    VORSCHAU["stand"] = linien_stand()


def linien_stand():
    """woran man erkennt, dass sich Linien geändert haben"""
    return str([(o.name, o.get("breite"), o.get("kraft"), [tuple(round(k, 3) for k in o.matrix_world @ b.co) for s in o.data.splines for b in s.bezier_points])
                for o in spur_linien()])


def linien_nachziehen():
    if not VORSCHAU["orte"] and VORSCHAU["stand"] != linien_stand():
        linien_zeigen()


@bpy.app.handlers.persistent
def strand_nach_undo(*_):
    """Strg+Z nimmt nur die Linie zurück, nicht das Bild der Spuren: kurz danach neu rechnen (nie im Handler selbst)"""
    if bpy.data.collections.get(SPUREN) and not bpy.app.timers.is_registered(linien_nachziehen):
        bpy.app.timers.register(linien_nachziehen, first_interval=0.1)


def linie_anlegen(art, orte, breite=None, kraft=None):
    c = bpy.data.collections.get(SPUREN)
    if c is None:
        c = bpy.data.collections.new(SPUREN)
        bpy.context.scene.collection.children.link(c)
    text, farbe, b, k = SPUR[art]
    m = bpy.data.materials.get("Spurlinie_" + art)
    if m is None:
        m = bpy.data.materials.new("Spurlinie_" + art)
        m.use_nodes = True
        n = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        n.inputs["Base Color"].default_value = (0, 0, 0, 1)
        n.inputs["Emission Color"].default_value = (*farbe, 1)
        n.inputs["Emission Strength"].default_value = 1.0
        m.diffuse_color = (*farbe, 1)
    cu = bpy.data.curves.new("Spur_" + text, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", 0.03, 1
    cu.materials.append(m)
    o = bpy.data.objects.new("Spur_" + text, cu)
    o["spur"], o["breite"], o["kraft"] = art, breite or b, kraft or k
    o.id_properties_ui("breite").update(min=0.2, max=6.0, description="Breite in m")
    o.id_properties_ui("kraft").update(min=0.0, max=1.0, description="wie deutlich die Spur ist")
    c.objects.link(o)
    linie_punkte(o, orte)
    return o


def linie_punkte(o, orte):
    cu = o.data
    cu.splines.clear()
    s = cu.splines.new("BEZIER")
    s.bezier_points.add(len(orte) - 1)
    for b, ort in zip(s.bezier_points, orte):
        b.co = Vector(ort) + Vector((0, 0, 0.06))
        b.handle_left_type = b.handle_right_type = "AUTO"


def maske_sichern():
    """Gemaltes steht sonst nur im Speicher: ohne Packen wäre es nach dem Schließen weg."""
    for name in (MASKE, SPUREN):
        im = bpy.data.images.get(name)
        if im and im.is_dirty:
            im.pack()


@bpy.app.handlers.persistent
def strand_vor_speichern(*_):
    maske_sichern()


class STRAND_OT_ansicht(bpy.types.Operator):
    bl_idname = "strand.ansicht"
    bl_label = "Bodenbild"
    bl_description = "Bodenbild umschalten"
    wert: bpy.props.IntProperty()

    def execute(self, context):
        o = boden()
        o["Ansicht"] = self.wert
        o.update_tag()
        for a in context.screen.areas:
            if a.type == "VIEW_3D":
                if a.spaces[0].shading.type in ("SOLID", "WIREFRAME"):
                    a.spaces[0].shading.type = "MATERIAL"
                a.tag_redraw()
        return {"FINISHED"}


class STRAND_OT_wasser(bpy.types.Operator):
    bl_idname = "strand.wasser"
    bl_label = "Wasser zeigen"
    bl_description = "Wasserfläche mit Uferlinie ein- und ausblenden (nur in Blender)"

    def execute(self, context):
        o = bpy.data.objects["Wasserspiegel"]
        o.hide_set(not o.hide_get())
        return {"FINISHED"}


# Sonnenstand aus den Schatten der Luftbilder (Richtung in Blender von +X gegen den Uhrzeigersinn, Höhe über dem Horizont, Grad)
SONNE = {1: (74, 37), 2: (33, 49)}


def sonne():
    o = bpy.data.objects.get("Strand_Sonne")
    if o is None:
        l = bpy.data.lights.new("Strand_Sonne", "SUN")
        l.energy, l.angle, l.color = 3.0, math.radians(0.5), (1.0, 0.96, 0.9)
        o = bpy.data.objects.new("Strand_Sonne", l)
        o.location = (10, -10, 30)
        o.hide_select = True
        bpy.context.scene.collection.objects.link(o)
    return o


HOLZ = ("holz_verwittert", "holz_neu")            # die zwei Looks des Holzes, Bilder aus build_holz.py; der Export nimmt immer den ersten


def holz_look(look=None):
    """Alle Holz-Materialien (Merker "holz") auf einen Look stellen; gibt den Look zurück, der jetzt zu sehen ist"""
    for ma in bpy.data.materials:
        if "holz" not in ma:
            continue
        for n in ma.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image and n.image.name.startswith(HOLZ):
                jetzt = next(h for h in HOLZ if n.image.name.startswith(h))
                if look is None:
                    return jetzt
                n.image = bpy.data.images[look + n.image.name[len(jetzt):]]
    return look


class STRAND_OT_holz(bpy.types.Operator):
    bl_idname = "strand.holz"
    bl_label = "Holz"
    bl_description = "Look des Holzes an allen Gebäuden und Möbeln: verwittert (wie am See) oder neu. Nur die Ansicht, das Spiel bekommt beide"
    bl_options = {"REGISTER", "UNDO"}
    look: bpy.props.StringProperty()

    def execute(self, context):
        holz_look(self.look)
        return {"FINISHED"}


class STRAND_OT_sonne(bpy.types.Operator):
    bl_idname = "strand.sonne"
    bl_label = "Sonne"
    bl_description = "Schatten wie im Luftbild (nur Ansicht in Blender, das Spiel hat seine eigene Sonne)"
    bl_options = {"REGISTER", "UNDO"}
    wert: bpy.props.IntProperty()

    def execute(self, context):
        o = sonne()
        o["Sonne"] = self.wert
        o.hide_set(self.wert == 0)
        if self.wert:
            a, h = (math.radians(w) for w in SONNE[self.wert])
            zur_sonne = Vector((math.cos(h) * math.cos(a), math.cos(h) * math.sin(a), math.sin(h)))
            o.rotation_mode = "XYZ"
            o.rotation_euler = zur_sonne.to_track_quat("Z", "Y").to_euler()
        for a in context.screen.areas:
            if a.type == "VIEW_3D":
                s = a.spaces[0].shading
                s.use_scene_lights = self.wert != 0
                if self.wert and s.type in ("SOLID", "WIREFRAME"):
                    s.type = "MATERIAL"
                a.tag_redraw()
        return {"FINISHED"}


def pinsel(context):
    return context.tool_settings.image_paint.brush


def vereint(context):
    """Blenders gemeinsame Pinselwerte (Ort je Version anders)"""
    return getattr(context.tool_settings.image_paint, "unified_paint_settings", None) or getattr(context.tool_settings, "unified_paint_settings", None)


def pinselwert(name, neu=None):
    """Stärke bzw. Größe dort lesen und setzen, wo Blender sie gerade benutzt: F und Umschalt+F bewegen denselben Regler"""
    c, ups = bpy.context, vereint(bpy.context)
    b = pinsel(c)
    ziel = ups if ups is not None and getattr(ups, "use_unified_" + name, False) else b
    if ziel is None:
        return 1.0
    if neu is not None:
        setattr(ziel, name, neu)
    return getattr(ziel, name)


def farbe_setzen(context, wert):
    ip = context.tool_settings.image_paint
    ups = getattr(ip, "unified_paint_settings", None) or getattr(context.tool_settings, "unified_paint_settings", None)
    for ziel in (ip.brush, ups):
        if ziel is not None:
            ziel.color = wert


class STRAND_OT_malen(bpy.types.Operator):
    bl_idname = "strand.malen"
    bl_label = "Boden malen"
    bl_description = "Mit der linken Maustaste malen. Stärke und Größe: Regler in der Leiste. Strg+Z = zurück"
    bl_options = {"REGISTER", "UNDO"}
    # SKIP_SAVE: sonst nimmt Blender für nicht gesetzte Werte die vom letzten Klick (Boden malte dann in die Spuren)
    wert: bpy.props.FloatVectorProperty(size=3, default=SAND, options={"SKIP_SAVE"})
    bild: bpy.props.StringProperty(default=MASKE, options={"SKIP_SAVE"})

    def execute(self, context):
        setzen_beenden()
        o = boden()
        if context.object is not o or context.mode != "PAINT_TEXTURE":
            if context.object and context.mode != "OBJECT":
                bpy.ops.object.mode_set(mode="OBJECT")
            o.hide_set(False)
            for s in context.selected_objects:
                s.select_set(False)
            o.select_set(True)
            context.view_layer.objects.active = o
            bpy.ops.object.mode_set(mode="TEXTURE_PAINT")
        ip = context.tool_settings.image_paint
        ip.mode = "IMAGE"
        stark = staerke_lesen(None)
        ip.canvas = bpy.data.images[self.bild]
        if ip.brush is not None:                           # Regler bleibt beim Wechsel Boden/Spuren stehen
            staerke_setzen(None, stark)
        if ip.brush is None:
            self.report({"WARNING"}, "Kein Pinsel aktiv: links in der Werkzeugleiste den Pinsel anklicken")
            return {"FINISHED"}
        # Spuren und Verfärbung liegen übereinander: jede Farbe kommt nur in ihrem Kanal dazu
        ip.brush.blend = "ADD" if self.bild == SPUREN and any(self.wert) else "MIX"
        farbe_setzen(context, self.wert)
        return {"FINISHED"}


class STRAND_OT_fertig(bpy.types.Operator):
    bl_idname = "strand.fertig"
    bl_label = "Fertig und speichern"
    bl_description = "Malen beenden und den Master speichern"

    def execute(self, context):
        setzen_beenden()
        if context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        maske_sichern()
        bpy.ops.wm.save_mainfile()
        return {"FINISHED"}


PFLANZEN = (("schilf", "Schilf"), ("schilf_braun", "Schilf braun"), ("ufergras", "Ufergras"), ("gras", "Wiesengras"), ("strauch", "Strauch"), ("busch", "Busch groß"), ("laubbaum", "Laubbaum"),
            ("kiefer", "Kiefer"), ("stein_platte", "Steinplatte"), ("stein_mittel", "Stein klein"), ("stein_gross", "Stein groß"))
# Bretter, Helme und Westen aus dem Spiel (Vorlagen: wear_vorlagen.py); auch auf Bänke, Tische und Stege
WEAR = (("brett_0", "Brett Zeitung"), ("brett_1", "Brett Sunset"), ("brett_2", "Brett Ice"), ("brett_3", "Brett Topo"), ("brett_4", "Brett Dots"),
        ("helm_0", "Helm gelb/grün"), ("helm_1", "Helm Rennstreifen"), ("helm_2", "Helm Welle"), ("helm_3", "Helm Roter Hecht"), ("helm_4", "Helm Höhenlinien"),
        ("helm_5", "Helm Farbkleckse"), ("helm_6", "Helm Camouflage"), ("helm_7", "Helm schwarz matt"),
        ("weste_0", "Weste Salbei"), ("weste_1", "Weste zweifarbig"), ("weste_2", "Weste grau gerippt"), ("weste_3", "Weste Petrol"),
        ("weste_4", "Weste Raute"), ("weste_5", "Weste Orange"), ("weste_6", "Weste schwarz"), ("weste_7", "Weste weiß"), ("weste_8", "Weste Sticker"))
WEAR_ART = {"brett": "Neu_wakeboard", "helm": "Neu_helm", "weste": "Neu_weste"}


def ist_wear(was):
    return was.split("_")[0] in WEAR_ART


class STRAND_OT_setzen(bpy.types.Operator):
    bl_idname = "strand.setzen"
    bl_label = "Setzen"
    bl_description = "Auf den Boden klicken setzt je ein Stück (Größe und Drehung zufällig). Beenden: Taste noch einmal, Rechtsklick oder Esc. Strg+Z = zurück"
    bl_options = {"REGISTER"}
    was: bpy.props.StringProperty()

    def modal(self, context, event):
        # anderes Werkzeug gewählt oder Modus gewechselt: Klick gehört nicht mehr hierher
        if self.nr != SETZT["nr"] or context.mode != "OBJECT":
            if self.nr == SETZT["nr"]:
                setzen_beenden()
            if not SETZT["was"]:
                self.aufraeumen(context)
            return {"FINISHED", "PASS_THROUGH"}
        if event.type in {"RIGHTMOUSE", "ESC", "RET"} and event.value == "PRESS":
            setzen_beenden()
            self.aufraeumen(context)
            return {"FINISHED"}
        if event.type == "LEFTMOUSE" and event.value == "PRESS":
            region = next(r for r in self.area.regions if r.type == "WINDOW")
            x, y = event.mouse_x - region.x, event.mouse_y - region.y
            leiste = [r for r in self.area.regions if r.type in {"UI", "TOOLS", "HEADER", "TOOL_HEADER"} and r.width > 1]
            innen = 0 <= x < region.width and 0 <= y < region.height
            if not innen or any(r.x <= event.mouse_x < r.x + r.width and r.y <= event.mouse_y < r.y + r.height for r in leiste):
                return {"PASS_THROUGH"}
            rv = self.area.spaces[0].region_3d
            von = view3d_utils.region_2d_to_origin_3d(region, rv, (x, y))
            hin = view3d_utils.region_2d_to_vector_3d(region, rv, (x, y))
            ort = treffer(von, hin)
            if ist_wear(self.was):
                ort = treffer_objekt(context, von, hin, ort)
            if ort:
                setzen(self.was, ort)
                bpy.ops.ed.undo_push(message="Setzen")
            return {"RUNNING_MODAL"}
        return {"PASS_THROUGH"}

    def aufraeumen(self, context):
        context.window.cursor_modal_restore()
        context.workspace.status_text_set(None)
        for a in context.screen.areas:
            a.tag_redraw()

    def invoke(self, context, event):
        if self.was == SETZT["was"]:                           # dieselbe Taste noch einmal: aus
            setzen_beenden()
            return {"CANCELLED"}
        if vorlage(self.was) is None:
            self.report({"WARNING"}, "Vorlage fehlt: " + self.was)
            return {"CANCELLED"}
        if context.object and context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.ed.undo_push(message="Vor dem Setzen")         # Strg+Z geht höchstens bis hierher, nicht hinter Skript-Änderungen
        SETZT["nr"] += 1
        SETZT["was"] = self.was
        self.nr = SETZT["nr"]
        self.area = context.area
        context.window.cursor_modal_set("CROSSHAIR")
        context.workspace.status_text_set("Klicken = setzen, Rechtsklick oder Esc = fertig")
        context.window_manager.modal_handler_add(self)
        return {"RUNNING_MODAL"}


class STRAND_OT_setzen_ende(bpy.types.Operator):
    bl_idname = "strand.setzen_ende"
    bl_label = "Setzen beenden"
    bl_description = "Zurück zum normalen Auswählen"

    def execute(self, context):
        setzen_beenden()
        return {"FINISHED"}


VORSCHAU = {"handler": None, "orte": [], "maus": None, "farbe": (1, 1, 1), "stand": ""}      # Linie, solange sie gezeichnet wird: nur Punkte, kein Objekt


def rund(orte, n=8):
    """glatte Linie durch die Punkte, immer offen (Catmull-Rom)"""
    if len(orte) < 3:
        return list(orte)
    p = [orte[0], *orte, orte[-1]]
    aus = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(n):
            t = i / n
            aus.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return aus + [orte[-1]]


def vorschau_malen():
    orte = VORSCHAU["orte"] + ([VORSCHAU["maus"]] if VORSCHAU["orte"] and VORSCHAU["maus"] else [])
    if not orte:
        return
    hoch = Vector((0, 0, 0.08))
    linie = [tuple(p + hoch) for p in rund(orte)]
    gpu.state.depth_test_set("NONE")
    gpu.state.blend_set("ALPHA")
    if len(linie) > 1:
        sh = gpu.shader.from_builtin("POLYLINE_UNIFORM_COLOR")
        sh.uniform_float("viewportSize", gpu.state.viewport_get()[2:])
        sh.uniform_float("lineWidth", 4.0)
        sh.uniform_float("color", (*VORSCHAU["farbe"], 1.0))
        batch_for_shader(sh, "LINE_STRIP", {"pos": linie}).draw(sh)
    sh = gpu.shader.from_builtin("UNIFORM_COLOR")
    gpu.state.point_size_set(8.0)
    sh.uniform_float("color", (1.0, 1.0, 1.0, 1.0))
    batch_for_shader(sh, "POINTS", {"pos": [linie[0], linie[-1]]}).draw(sh)
    gpu.state.blend_set("NONE")


def vorschau(an):
    VORSCHAU["orte"], VORSCHAU["maus"] = [], None
    if VORSCHAU["handler"]:
        bpy.types.SpaceView3D.draw_handler_remove(VORSCHAU["handler"], "WINDOW")
        VORSCHAU["handler"] = None
    if an:
        VORSCHAU["handler"] = bpy.types.SpaceView3D.draw_handler_add(vorschau_malen, (), "WINDOW", "POST_VIEW")


def ausduennen(orte, tol=0.12):
    """freihändig gezogene Linie: Zittern glätten, nur die nötigen Punkte behalten (Douglas-Peucker)"""
    if len(orte) < 3:
        return orte
    g = [orte[0]] + [(a + b * 2 + c) / 4 for a, b, c in zip(orte, orte[1:], orte[2:])] + [orte[-1]]
    bleibt, offen = {0, len(g) - 1}, [(0, len(g) - 1)]
    while offen:
        a, b = offen.pop()
        v = g[b] - g[a]
        weit, wo = tol, None
        for i in range(a + 1, b):
            w = g[i] - g[a]
            t = max(0.0, min(1.0, w.dot(v) / max(v.dot(v), 1e-9)))
            if (w - v * t).length > weit:
                weit, wo = (w - v * t).length, i
        if wo is not None:
            bleibt.add(wo)
            offen += [(a, wo), (wo, b)]
    return [g[i] for i in sorted(bleibt)]


class STRAND_OT_linie(bpy.types.Operator):
    """Während des Zeichnens gibt es nur Punkte in Python: früher hing das Werkzeug an einem Kurven-Objekt, das Strg+Z
    ihm wegnahm (Absturz). Das Objekt entsteht erst, wenn die Linie fertig ist."""
    bl_idname = "strand.linie"
    bl_label = "Spur zeichnen"
    bl_description = ("Maustaste halten und ziehen = Linie malen, loslassen = Linie fertig. Oder einzelne Punkte klicken, Rechtsklick = Linie fertig. "
                      "Danach gleich die nächste Linie. Werkzeug beenden: Rechtsklick ohne Linie, Esc oder Taste noch einmal")
    bl_options = {"REGISTER"}
    art: bpy.props.StringProperty()

    def ort(self, event):
        """Bodenpunkt unter der Maus; None neben dem Boden, False außerhalb der Ansicht oder über einer Leiste"""
        region = next(r for r in self.area.regions if r.type == "WINDOW")
        x, y = event.mouse_x - region.x, event.mouse_y - region.y
        leiste = [r for r in self.area.regions if r.type in {"UI", "TOOLS", "HEADER", "TOOL_HEADER"} and r.width > 1]
        if not (0 <= x < region.width and 0 <= y < region.height) or any(
                r.x <= event.mouse_x < r.x + r.width and r.y <= event.mouse_y < r.y + r.height for r in leiste):
            return False
        rv = self.area.spaces[0].region_3d
        return treffer(view3d_utils.region_2d_to_origin_3d(region, rv, (x, y)), view3d_utils.region_2d_to_vector_3d(region, rv, (x, y)))

    def linie_fertig(self):
        orte = VORSCHAU["orte"]
        VORSCHAU["orte"], VORSCHAU["maus"], self.start, self.zieht = [], None, None, False
        if len(orte) > 1 and sum((b - a).length for a, b in zip(orte, orte[1:])) > 0.3:
            linie_anlegen(self.art, orte)
            linien_zeigen()
            bpy.ops.ed.undo_push(message="Spur zeichnen")
        self.area.tag_redraw()

    def schluss(self, context):
        self.linie_fertig()
        vorschau(False)
        if not SETZT["was"]:
            STRAND_OT_setzen.aufraeumen(self, context)

    def modal(self, context, event):
        orte = VORSCHAU["orte"]
        if self.nr != SETZT["nr"] or context.mode != "OBJECT":
            if self.nr == SETZT["nr"]:
                setzen_beenden()
            if not SETZT["was"].startswith(("linie_", "form_")):          # sonst gehört die Vorschau schon dem nächsten Linien-Werkzeug
                self.schluss(context)
            return {"FINISHED", "PASS_THROUGH"}
        if event.type == "ESC" and event.value == "PRESS" or (
                event.type in {"RIGHTMOUSE", "RET", "NUMPAD_ENTER"} and event.value == "PRESS" and not orte):
            setzen_beenden()
            self.schluss(context)
            return {"FINISHED"}
        if event.type in {"RIGHTMOUSE", "RET", "NUMPAD_ENTER"} and event.value == "PRESS":
            self.linie_fertig()
            return {"RUNNING_MODAL"}
        if orte and event.value == "PRESS" and (event.type == "BACK_SPACE" or event.type == "Z" and event.ctrl):
            if self.start is None:
                orte.pop()                                     # in der Linie: letzter Punkt weg; sonst macht Strg+Z die letzte Linie rückgängig
                self.area.tag_redraw()
            return {"RUNNING_MODAL"}
        if event.type == "LEFTMOUSE" and event.value == "RELEASE" and self.start is not None:
            self.start = None
            if self.zieht:
                VORSCHAU["orte"] = ausduennen(orte)
                self.linie_fertig()
            return {"RUNNING_MODAL"}
        if event.type == "LEFTMOUSE" and event.value in {"PRESS", "DOUBLE_CLICK"}:
            ort = self.ort(event)
            if ort is False:
                return {"PASS_THROUGH"}
            if ort is not None:
                if not orte or (ort - orte[-1]).length > 0.1:
                    orte.append(ort)
                self.start = (event.mouse_x, event.mouse_y)
                self.zieht = False
                self.area.tag_redraw()
            return {"RUNNING_MODAL"}
        if event.type in {"MOUSEMOVE", "INBETWEEN_MOUSEMOVE"} and orte:
            ort = self.ort(event) or None
            if self.start is None:
                VORSCHAU["maus"] = ort
            elif ort is not None and (self.zieht or math.hypot(event.mouse_x - self.start[0], event.mouse_y - self.start[1]) > 12):
                self.zieht = True
                VORSCHAU["maus"] = None
                if (ort - orte[-1]).length > 0.15:
                    orte.append(ort)
            self.area.tag_redraw()
        return {"PASS_THROUGH"}

    def invoke(self, context, event):
        was = "linie_" + self.art
        if was == SETZT["was"]:                                # dieselbe Taste noch einmal: aus
            setzen_beenden()
            return {"CANCELLED"}
        if context.object and context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        if VORSCHAU["orte"]:                                   # anderes Linien-Werkzeug hatte noch eine angefangene Linie
            linie_anlegen(VORSCHAU["art"], VORSCHAU["orte"]) if len(VORSCHAU["orte"]) > 1 else None
        bpy.ops.ed.undo_push(message="Vor dem Zeichnen")
        SETZT["nr"] += 1
        SETZT["was"] = was
        self.nr, self.area, self.start, self.zieht = SETZT["nr"], context.area, None, False
        vorschau(True)
        VORSCHAU["farbe"], VORSCHAU["art"] = SPUR[self.art][1], self.art
        context.window.cursor_modal_set("CROSSHAIR")
        context.workspace.status_text_set("Ziehen = Linie malen (loslassen = fertig)   |   oder Punkte klicken, Rechtsklick = Linie fertig   |   Esc = Werkzeug aus")
        context.window_manager.modal_handler_add(self)
        return {"RUNNING_MODAL"}


class STRAND_OT_linien_neu(bpy.types.Operator):
    bl_idname = "strand.linien_neu"
    bl_label = "Linien übernehmen"
    bl_description = "Nach dem Verschieben oder Löschen von Linien: Boden in Blender neu zeichnen (der Export macht das von selbst)"

    def execute(self, context):
        linien_zeigen()
        return {"FINISHED"}


class STRAND_OT_linien_sicht(bpy.types.Operator):
    bl_idname = "strand.linien_sicht"
    bl_label = "Linien zeigen"
    bl_description = "Bunte Linien ein- und ausblenden (die Spuren im Sand bleiben)"

    def execute(self, context):
        obs = spur_linien()
        aus = any(not o.hide_get() for o in obs)
        for o in obs:
            o.hide_set(aus)
        return {"FINISHED"}


# ---- Boden formen: nur die Höhe von Gelaende_Kern (0,5 m Raster); was dort steht (Eigenschaft boden), geht mit.
FORM = (("rampe", "Rampe ziehen", "IPO_LINEAR"), ("glatt", "Glätten", "MOD_SMOOTH"), ("tief", "Tiefer", "TRIA_DOWN"), ("hoch", "Höher", "TRIA_UP"))


def gelaende():
    """Punkte des Bodens (n x 3), das Raster hat k x k Punkte in Reihenfolge"""
    me = boden().data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def gelaende_setzen(co):
    me = boden().data
    me.vertices.foreach_set("co", co.ravel())
    me.update()


def weich_01(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def mitnehmen(alt, neu):
    """alles, was auf dem Boden steht, geht mit (alt, neu = Höhen der Punkte)"""
    co = gelaende()
    m = np.abs(neu - alt) > .003
    if not m.any():
        return
    p, d = co[m, :2], (neu - alt)[m]
    for col in bpy.data.collections["Strand_Objekte"].children:
        for o in col.objects:
            if o.parent or not o.get("boden", True):
                continue
            w = np.hypot(p[:, 0] - o.location.x, p[:, 1] - o.location.y)
            i = int(np.argmin(w))
            if w[i] < .4:
                o.location.z += float(d[i])


def rampe(a, b, breite=4.0, rand=1.8):
    """gerade Rampe von a nach b (x, y, z), breite = eben quer dazu, daneben und an beiden Enden läuft sie weich ins Gelände"""
    co = gelaende()
    alt = co[:, 2].copy()
    a, b = np.array(a, float), np.array(b, float)
    v = b[:2] - a[:2]
    l = max(np.hypot(*v), .01)
    v /= l
    s = (co[:, 0] - a[0]) * v[0] + (co[:, 1] - a[1]) * v[1]
    q = np.abs((co[:, 0] - a[0]) * -v[1] + (co[:, 1] - a[1]) * v[0])
    ziel = a[2] + (b[2] - a[2]) * np.clip(s / l, 0, 1)
    ab = np.hypot(np.maximum(q - breite / 2, 0), np.maximum(np.maximum(-s, s - l), 0))
    w = 1 - weich_01(ab / rand)
    co[:, 2] += (ziel - alt) * w
    gelaende_setzen(co)
    mitnehmen(alt, co[:, 2])


def form_strich(art, ort, radius, menge):
    """ein Tupfer mit dem runden Pinsel"""
    co = gelaende()
    k = round(len(co) ** .5)
    d = np.hypot(co[:, 0] - ort[0], co[:, 1] - ort[1])
    w = 1 - weich_01(d / radius)
    if art == "glatt":
        z = np.pad(co[:, 2].reshape(k, k), 2, "edge")
        for ax in (0, 1):
            z = (z + np.roll(z, 1, ax) + np.roll(z, -1, ax)) / 3
        co[:, 2] += (z[2:-2, 2:-2].ravel() - co[:, 2]) * w * min(1, menge * 6)
    else:
        co[:, 2] += w * menge * (.25 if art == "hoch" else -.25)
    gelaende_setzen(co)


class STRAND_OT_form(bpy.types.Operator):
    bl_idname = "strand.form"
    bl_label = "Boden formen"
    bl_description = ("Rampe: von unten nach oben ziehen, loslassen = fertig (Breite: Regler). Glätten, Tiefer, Höher: mit gedrückter Maustaste darüberfahren. "
                      "Strg+Z = zurück. Beenden: Rechtsklick, Esc oder Taste noch einmal")
    bl_options = {"REGISTER"}
    art: bpy.props.StringProperty()
    ort = STRAND_OT_linie.ort

    def schluss(self, context):
        vorschau(False)
        if not SETZT["was"]:
            STRAND_OT_setzen.aufraeumen(self, context)

    def strich(self, context):
        jetzt = time.time()
        form_strich(self.art, self.unten, context.scene.strand_breite / 2, min(jetzt - self.zeit, .1))
        self.zeit = jetzt

    def modal(self, context, event):
        if self.nr != SETZT["nr"] or context.mode != "OBJECT":
            if self.nr == SETZT["nr"]:
                setzen_beenden()
            if not SETZT["was"].startswith(("linie_", "form_")):
                self.schluss(context)
            return {"FINISHED", "PASS_THROUGH"}
        if event.type in {"ESC", "RIGHTMOUSE", "RET"} and event.value == "PRESS" and self.unten is None:
            setzen_beenden()
            self.schluss(context)
            return {"FINISHED"}
        if event.type == "LEFTMOUSE" and event.value in {"PRESS", "DOUBLE_CLICK"}:
            ort = self.ort(event)
            if ort is False:
                return {"PASS_THROUGH"}
            if ort is not None:
                self.unten, self.alt, self.zeit = ort, gelaende()[:, 2].copy(), time.time()
                if self.art == "rampe":
                    VORSCHAU["orte"] = [ort]
            return {"RUNNING_MODAL"}
        if self.unten is None:
            return {"PASS_THROUGH"}
        if event.type == "LEFTMOUSE" and event.value == "RELEASE":
            if self.art == "rampe":
                ziel = VORSCHAU["maus"]
                VORSCHAU["orte"], VORSCHAU["maus"] = [], None
                if ziel is not None and (ziel - self.unten).length > .5:
                    rampe(self.unten, ziel, context.scene.strand_breite)
            else:
                mitnehmen(self.alt, gelaende()[:, 2])
            self.unten = self.alt = None
            bpy.ops.ed.undo_push(message="Boden formen")
            self.area.tag_redraw()
        elif event.type in {"MOUSEMOVE", "INBETWEEN_MOUSEMOVE", "TIMER"}:
            ort = self.ort(event) if event.type != "TIMER" else self.unten
            if ort:
                if self.art == "rampe":
                    if event.type != "TIMER":
                        VORSCHAU["maus"] = ort
                else:
                    self.unten = ort
                    if time.time() - self.zeit > .04:
                        self.strich(context)
                self.area.tag_redraw()
        return {"RUNNING_MODAL"}

    def invoke(self, context, event):
        was = "form_" + self.art
        if was == SETZT["was"]:
            setzen_beenden()
            return {"CANCELLED"}
        if context.object and context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.ed.undo_push(message="Vor dem Formen")
        SETZT["nr"] += 1
        SETZT["was"] = was
        self.nr, self.area, self.unten, self.alt, self.zeit = SETZT["nr"], context.area, None, None, 0.0
        vorschau(True)
        VORSCHAU["farbe"] = (1.0, 0.9, 0.2)
        context.window.cursor_modal_set("CROSSHAIR")
        context.workspace.status_text_set("Von unten nach oben ziehen, loslassen = Rampe   |   Rechtsklick = fertig" if self.art == "rampe"
                                          else "Mit gedrückter Maustaste darüberfahren   |   Rechtsklick = fertig")
        context.window_manager.modal_handler_add(self)
        return {"RUNNING_MODAL"}


def vorlage(was):
    c = bpy.data.collections.get("_Vorlagen")
    return next((o.data for o in c.objects if o.get("modell") == was), None) if c else None


def treffer(von, hin):
    """nächster Punkt auf dem Gelände (Objekte und Wasser zählen nicht)"""
    best = None
    for o in bpy.data.collections["Gelaende"].objects:
        if o.type != "MESH":
            continue
        inv = o.matrix_world.inverted()
        ok, ort, _n, _i = o.ray_cast(inv @ von, (inv.to_3x3() @ hin).normalized())
        if ok:
            ort = o.matrix_world @ ort
            if best is None or (ort - von).length < (best - von).length:
                best = ort
    return best


def treffer_objekt(context, von, hin, grund):
    """wie treffer, aber auch auf Bänken, Tischen und Stegen"""
    ok, ort, _n, _i, o, _m = context.scene.ray_cast(context.evaluated_depsgraph_get(), von, hin)
    if not ok or o.name == "Wasserspiegel" or (grund and (grund - von).length < (ort - von).length + 0.02):
        return grund
    return ort


def setzen(was, ort):
    me = vorlage(was)
    art = "Neu_stein" if was.startswith("stein") else WEAR_ART.get(was.split("_")[0], "Neu_pflanze")
    root = bpy.data.collections["Strand_Objekte"]
    c = bpy.data.collections.get(art) or bpy.data.collections.new(art)
    if c.name not in root.children:
        root.children.link(c)
    o = bpy.data.objects.new(was, me)
    s = random.uniform(0.75, 1.25)
    o.location = ort - Vector((0, 0, 0.03 * s))
    o.rotation_euler.z = random.uniform(0, 6.28)
    o.scale = (s, s, s)
    o["boden"] = True
    if ist_wear(was):                                          # echte Größe, liegt genau auf; Höhe wie geklickt
        o.scale = (1, 1, 1)
        if was.startswith("helm_"):                            # Helme liegen auf der Oberseite, Westen auf dem Rücken
            o.rotation_euler.x = math.pi
        elif was.startswith("weste_"):
            o.rotation_euler.x = -math.pi / 2
        R = o.rotation_euler.to_matrix()
        o.location = ort - Vector((0, 0, min((R @ v.co).z for v in me.vertices)))
        o["boden"] = False
    c.objects.link(o)
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    return o


class STRAND_PT_boden(bpy.types.Panel):
    bl_label = "Strandboden"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Strand"

    def draw(self, context):
        o, l = boden(), self.layout
        if o is None or "Ansicht" not in o:
            l.label(text="Boden (Gelaende_Kern) fehlt")
            return
        l.label(text="Bodenbild")
        r = l.row(align=True)
        for w, text in ((1, "Sat 1"), (2, "Sat 2"), (3, "Spiel")):
            r.operator("strand.ansicht", text=text, depress=o["Ansicht"] == w).wert = w
        z = l.row()
        z.enabled = o["Ansicht"] != 3
        z.prop(o, '["Sand_zeigen"]', text="Gemaltes deckend", slider=True)
        w = bpy.data.objects.get("Wasserspiegel")
        if w:
            l.operator("strand.wasser", icon="MOD_FLUIDSIM", depress=not w.hide_get())
        s = bpy.data.objects.get("Strand_Sonne")
        jetzt = s.get("Sonne", 0) if s else 0
        l.label(text="Sonne und Schatten wie")
        r = l.row(align=True)
        for w, text in ((1, "Sat 1"), (2, "Sat 2"), (0, "Aus")):
            r.operator("strand.sonne", text=text, depress=jetzt == w).wert = w
        jetzt = holz_look()
        if jetzt:
            l.label(text="Holz")
            r = l.row(align=True)
            for look, text in zip(HOLZ, ("Verwittert", "Neu")):
                r.operator("strand.holz", text=text, depress=jetzt == look).look = look
        l.separator()
        malt = context.mode == "PAINT_TEXTURE" and context.object is o
        b = pinsel(context) if malt else None
        jetzt = tuple(round(c) for c in strand_farbe(context)) if malt and b is not None else None
        bild = context.tool_settings.image_paint.canvas
        bild = bild.name if bild else ""
        l.label(text="Boden malen")
        g = l.grid_flow(row_major=True, columns=2, align=True)
        g.scale_y = 1.3
        for f, text, icon in ((SAND, "Sand", "BRUSH_DATA"), (GRAS, "Gras", "BRUSH_DATA"), (ERDE, "Erde", "BRUSH_DATA"), (SCHOTTER, "Schotter", "BRUSH_DATA"), (LEER, "Radieren", "X")):
            k = g.operator("strand.malen", text=text, icon=icon, depress=jetzt == f and bild == MASKE)
            k.wert, k.bild = f, MASKE
        if bpy.data.images.get(SPUREN):
            l.label(text="Spuren und Flecken malen")
            g = l.grid_flow(row_major=True, columns=2, align=True)
            g.scale_y = 1.3
            for f, text, icon in ((SAND, "Zertreten", "BRUSH_DATA"), (GRAS, "Platt", "BRUSH_DATA"), (ERDE, "Verfärbung", "BRUSH_DATA"), (LEER, "Radieren", "X")):
                k = g.operator("strand.malen", text=text, icon=icon, depress=jetzt == f and bild == SPUREN)
                k.wert, k.bild = f, SPUREN
        if malt:
            k = l.column(align=True)
            k.scale_y = 1.3
            k.prop(context.scene, "strand_staerke", slider=True)
            k.prop(context.scene, "strand_groesse", slider=True)
            l.label(text="Strg+Z = zurück")
        l.separator()
        l.label(text="Spuren als Linie zeichnen")
        r = l.row(align=True)
        r.scale_y = 1.3
        for art, (text, *_r) in SPUR.items():
            r.operator("strand.linie", text=text, icon="CURVE_BEZCURVE", depress=SETZT["was"] == "linie_" + art).art = art
        l.label(text="Trampelpfade übereinander = tiefer")
        if SETZT["was"].startswith("linie_"):
            l.label(text="Ziehen = malen, loslassen = fertig")
            l.label(text="oder Punkte klicken, Rechtsklick = fertig")
            l.label(text="Esc = Werkzeug aus")
        a = context.active_object
        if a and a.get("spur") in SPUR and a.select_get():
            r = l.row(align=True)
            r.prop(a, '["breite"]', text="Breite", slider=True)
            r.prop(a, '["kraft"]', text="Kraft", slider=True)
        r = l.row(align=True)
        r.operator("strand.linien_neu", icon="FILE_REFRESH")
        r.operator("strand.linien_sicht", icon="HIDE_OFF")
        l.separator()
        l.label(text="Boden formen")
        g = l.grid_flow(row_major=True, columns=2, align=True)
        g.scale_y = 1.3
        for art, text, icon in FORM:
            g.operator("strand.form", text=text, icon=icon, depress=SETZT["was"] == "form_" + art).art = art
        l.prop(context.scene, "strand_breite", slider=True)
        if SETZT["was"] == "form_rampe":
            l.label(text="Von unten nach oben ziehen")
        l.separator()
        l.label(text="Setzen (auf den Boden klicken)")
        g = l.grid_flow(row_major=True, columns=2, align=True)
        for was, text in PFLANZEN:
            g.operator("strand.setzen", text=text, icon="MESH_ICOSPHERE" if was.startswith("stein") else "OUTLINER_OB_CURVES", depress=SETZT["was"] == was).was = was
        l.label(text="Bretter, Helme, Westen (auch auf Bänke)")
        g = l.grid_flow(row_major=True, columns=2, align=True)
        for was, text in WEAR:
            g.operator("strand.setzen", text=text, depress=SETZT["was"] == was).was = was
        if SETZT["was"]:
            l.operator("strand.setzen_ende", icon="X")
        l.separator()
        l.operator("strand.fertig", icon="FILE_TICK")


def strand_farbe(context):
    ip = context.tool_settings.image_paint
    ups = getattr(ip, "unified_paint_settings", None) or getattr(context.tool_settings, "unified_paint_settings", None)
    return (ups if ups is not None and getattr(ups, "use_unified_color", False) else ip.brush).color


KLASSEN = (STRAND_OT_ansicht, STRAND_OT_holz, STRAND_OT_sonne, STRAND_OT_wasser, STRAND_OT_malen, STRAND_OT_fertig, STRAND_OT_setzen, STRAND_OT_setzen_ende, STRAND_OT_linie,
          STRAND_OT_linien_neu, STRAND_OT_linien_sicht, STRAND_OT_form, STRAND_PT_boden)


def malt_boden():
    bild = bpy.context.tool_settings.image_paint.canvas
    return bild is not None and bild.name == MASKE


def staerke_lesen(_s):
    """Der Boden (boden.py, terrain.gdshader) zeigt die Maske erst ab 0,3 und ab 0,7 voll: der Regler meint, wie viel man sieht"""
    w = pinselwert("strength")
    if malt_boden():
        w = min(1.0, max(0.0, (w - .3) / .4))
        w = w * w * (3 - 2 * w)
    return min(100, max(0, round(w * 100)))


def staerke_setzen(_s, v):
    w = v / 100
    if malt_boden() and 0 < v < 100:
        w = .3 + .4 * (.5 - math.sin(math.asin(1 - 2 * w) / 3))
    pinselwert("strength", w)


def regler():
    bpy.types.Scene.strand_breite = bpy.props.FloatProperty(name="Breite (m)", default=4.0, min=1.0, max=12.0, options={"SKIP_SAVE"}, description="Breite von Rampe und Pinsel")
    regler_malen()


def regler_malen():
    """Stärke 0..100 % und Pinselgröße als einfache Regler (statt Blenders Kreis mit Umschalt+F)"""
    bpy.types.Scene.strand_staerke = bpy.props.IntProperty(
        name="Stärke", subtype="PERCENTAGE", min=0, max=100, options={"SKIP_SAVE"},
        description="Wie kräftig ein Strich deckt: 100 = voll, 0 = nichts. Noch einmal darüber malen verstärkt",
        get=staerke_lesen, set=staerke_setzen)
    bpy.types.Scene.strand_groesse = bpy.props.IntProperty(
        name="Größe", subtype="PIXEL", min=1, max=5000, soft_min=5, soft_max=500, options={"SKIP_SAVE"}, description="Größe des Pinsels auf dem Bildschirm",
        get=lambda s: max(1, round(pinselwert("size"))), set=lambda s, v: pinselwert("size", v))


def register():
    regler()
    for k in KLASSEN:
        alt = getattr(bpy.types, k.__name__, None)
        if alt:
            bpy.utils.unregister_class(alt)
        bpy.utils.register_class(k)
    for h in [h for h in bpy.app.handlers.save_pre if h.__name__ == "strand_vor_speichern"]:
        bpy.app.handlers.save_pre.remove(h)
    bpy.app.handlers.save_pre.append(strand_vor_speichern)
    for liste in (bpy.app.handlers.undo_post, bpy.app.handlers.redo_post):
        for h in [h for h in liste if h.__name__ == "strand_nach_undo"]:
            liste.remove(h)
        liste.append(strand_nach_undo)
    VORSCHAU["stand"] = linien_stand() if bpy.data.collections.get(SPUREN) else ""


if __name__ in ("__main__", "strand_panel", "strand_panel.py"):
    register()
