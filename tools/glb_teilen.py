# Teilt ein glb in zwei Dateien: was beim Fahren zu sehen ist (bleibt in der Spieldatei) und was nur der Strand-Modus braucht
# (kommt ins Strand-Paket, exclude_filter in export_presets.cfg). Netze werden Byte für Byte übernommen, kein Umweg über Blender.
#   assets/buildings/strand/ART.glb  -> feine Netze (es gibt MODELL_fern) nach ART_nah.glb, ohne Bilder: das Spiel nimmt die
#                                       Materialien gleichen Namens aus ART.glb (BeachProps.build_near)
# Läuft von selbst nach dem Export aus dem Master (master.py). Von Hand (schon geteilte Dateien bleiben, wie sie sind):
#   blender -b --factory-startup --python tools/glb_teilen.py -- PROJEKTORDNER
import copy, json, os, re, struct, sys

NAH = ("zaun",)                                      # gleich in BeachProps.NEAR_FILES


def lesen(path):
    b = open(path, "rb").read()
    n = struct.unpack_from("<I", b, 12)[0]
    return json.loads(b[20:20 + n]), b[28 + n:]


def schreiben(path, j, b, namen, bilder=True):
    """Nur die Netze in namen (alter Name -> neuer Name) mit allem, was daran hängt."""
    j = copy.deepcopy(j)
    nodes = [n for n in j["nodes"] if "mesh" in n and n["name"] in namen]
    assert not any("children" in n or "skin" in n for n in nodes)
    neu = {k: v for k, v in j.items() if k in ("asset", "extensionsUsed", "extensionsRequired", "samplers")}
    neu["scene"], neu["scenes"] = 0, [{"name": "Scene", "nodes": list(range(len(nodes)))}]
    neu.update(nodes=nodes, meshes=[], accessors=[], bufferViews=[])
    puffer, idx = bytearray(), {}

    def holen(art, i, dazu=None):
        if (art, i) not in idx:
            x = j[art][i]
            if dazu:
                dazu(x)
            neu.setdefault(art, []).append(x)
            idx[art, i] = len(neu[art]) - 1
        return idx[art, i]

    def sicht(x):
        s = x.get("byteOffset", 0)
        while len(puffer) % 4:
            puffer.append(0)
        x["byteOffset"] = len(puffer)
        puffer.extend(b[s:s + x["byteLength"]])

    def mit_sicht(x):
        if "bufferView" in x:
            x["bufferView"] = holen("bufferViews", x["bufferView"], sicht)

    def textur(x):
        if "source" in x:
            x["source"] = holen("images", x["source"], mit_sicht)

    def material(x):
        if not bilder:
            for k in [k for k in x if k not in ("name", "doubleSided")]:
                del x[k]
            return
        def suche(d):
            for k, v in d.items():
                if isinstance(v, dict):
                    if k.endswith("Texture"):
                        v["index"] = holen("textures", v["index"], textur)
                    suche(v)
        suche(x)

    def netz(x):
        for p in x["primitives"]:
            p["attributes"] = {k: holen("accessors", v, mit_sicht) for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = holen("accessors", p["indices"], mit_sicht)
            if "material" in p:
                p["material"] = holen("materials", p["material"], material)

    for n in nodes:
        n["mesh"] = holen("meshes", n["mesh"], netz)
        n["name"] = namen[n["name"]]
    if not bilder:
        neu.pop("extensionsUsed", None), neu.pop("extensionsRequired", None), neu.pop("samplers", None)
    while len(puffer) % 4:
        puffer.append(0)
    neu["buffers"] = [{"byteLength": len(puffer)}]
    t = json.dumps(neu, ensure_ascii=False, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(puffer)) + struct.pack("<I4s", len(t), b"JSON") + t +
                struct.pack("<I4s", len(puffer), b"BIN\0") + puffer)
    print("GLB", os.path.basename(path), len(nodes), "Netze, %.2f MB" % (os.path.getsize(path) / 1e6))


def nah(path):
    """ART.glb -> grob in ART.glb, fein in ART_nah.glb"""
    j, b = lesen(path)
    sauber = lambda n: re.sub(r"(_fern)[._]\d{3}$", r"\1", n)      # Nummer aus Blender weg, sonst findet das Spiel das grobe Netz nicht
    namen = {n["name"]: sauber(n["name"]) for n in j["nodes"] if "mesh" in n}
    fein = {k: v for k, v in namen.items() if v + "_fern" in namen.values()}
    if not fein:
        print("GLB", os.path.basename(path), "ist schon geteilt")
        return
    schreiben(path[:-4] + "_nah.glb", j, b, fein, bilder=False)
    schreiben(path, j, b, {k: v for k, v in namen.items() if k not in fein})


if __name__ == "__main__" and "--" in sys.argv:
    a = os.path.join(os.path.abspath(sys.argv[sys.argv.index("--") + 1]), "assets")
    for art in NAH:
        nah(os.path.join(a, "buildings", "strand", art + ".glb"))
