# Voller Koerper (MPFB, Rezept "rider") speichern: koerper_voll.blend
import sys, os, importlib.util, bpy
ROOT, OUT = sys.argv[sys.argv.index("--")+1:]
spec = importlib.util.spec_from_file_location("bc", os.path.join(ROOT, "tools/character/build_character.py"))
bc = importlib.util.module_from_spec(spec); spec.loader.exec_module(bc)
bc._body_clothes = lambda b: None
bpy.ops.export_scene  # Export abfangen: statt glb die Szene speichern
class X: pass
orig = bc.bpy
bc.build.__globals__["bpy"] = type("P", (), {"__getattr__": lambda s, n: getattr(orig, n)})()
class Ops:
    def __getattr__(s, n):
        if n == "export_scene":
            return type("E", (), {"gltf": staticmethod(lambda **k: None)})()
        return getattr(orig.ops, n)
type(bc.build.__globals__["bpy"]).ops = Ops()
bc.build("rider", "x")
body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
for o in bpy.data.objects:
    if o.type == "MESH":
        uv = o.data.uv_layers.active
        print("OBJ", o.name, len(o.data.vertices), [m.name for m in o.data.materials], [m.type+":"+m.name for m in o.modifiers], [u.name for u in o.data.uv_layers])
print("BODY", body.name, [g.name for g in body.vertex_groups][:80])
for i in bpy.data.images: print("IMG", i.name, i.size[:], i.filepath)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
