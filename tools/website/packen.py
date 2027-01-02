"""AVI des Movie Makers beschneiden und als MP4 (H.264, Ton AAC) mit Standbild (JPG) speichern.
blender -b --factory-startup --python tools/website/packen.py -- EIN.avi AUS(ohne Endung) START ANZAHL FPS BREITExHOEHE [BILDER [VON,BIS,TEMPO]]
BILDER = Bilder je Sekunde im Video (30). VON,BIS,TEMPO = Zeitlupe, Sekunden ab START, mit weichem Übergang (0,3 s)
--ton=WAV,START = Geräusche, ab START Sekunden; in der Zeitlupe laufen sie so langsam wie das Bild. --musik=DATEI[|DATEI …] = nacheinander
darunter, immer in echtem Tempo, --musik-laut=0..1
--fein=1 = höhere Qualität, wenn aus einem Ordner gepackt wird
AUS endet auf "-": nur Einzelbilder AUS0000.jpg … (Teile eines Films); EIN ist ein Ordner: daraus den Film packen"""
import os
import re
import shutil
import sys
import tempfile

import bpy
import numpy as np

rest = sys.argv[sys.argv.index("--") + 1:]
wahl = dict(a[2:].split("=", 1) for a in rest if a.startswith("--"))
src, out, start, count, fps, size, *mehr = [a for a in rest if not a.startswith("--")]
start, count, fps = int(start), int(count), int(fps)
bilder = int(mehr[0]) if mehr else 30
lupe = [float(v) for v in mehr[1].split(",")] if len(mehr) > 1 else None
RAMPE = 0.3


def weich(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def zeitlupe():
    """Aufnahme-Bild je Video-Bild"""
    if not lupe:
        return list(range(1, count + 1, max(1, fps // bilder)))
    von, bis, tempo = lupe
    t, out = 0.0, []
    while t < count / fps - 1e-6:
        out.append(1 + round(t * fps))
        t += (1 - (1 - tempo) * (weich((t - von) / RAMPE) - weich((t - bis + RAMPE) / RAMPE))) / bilder
    return out


RATE = 48000


def klang(datei):
    """Tondatei als Stereo mit 48 kHz (Werte -1..1)"""
    import aud
    d = aud.Sound(datei).resample(RATE, 1).data().astype(np.float32)
    return np.repeat(d, 2, axis=1) if d.shape[1] == 1 else d[:, :2]


def geraeusche(folge):
    """Geräusche im Takt der Video-Bilder (folge = Aufnahme-Bild je Video-Bild)"""
    datei, ab = wahl["ton"].rsplit(",", 1)
    d = klang(datei)
    ort = (np.array(folge + [2 * folge[-1] - folge[-2]]) - 1) / fps + float(ab)
    n = round(len(folge) / bilder * RATE)
    x = np.interp(np.arange(n) / RATE * bilder, np.arange(len(ort)), ort) * RATE
    return np.stack([np.interp(x, np.arange(len(d)), d[:, k], 0, 0) for k in (0, 1)], axis=1).astype(np.float32)


def schreibe(datei, d):
    import wave
    with wave.open(datei, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((np.clip(d, -1, 1) * 32767).astype("<i2").tobytes())


def tonspur(d, n):
    """Geräusche (oder None) und Musik auf genau n Werte; None = Video ohne Ton"""
    if d is None and "musik" not in wahl:
        return None
    m = np.zeros((n, 2), np.float32)
    if d is not None:
        m[:len(d)] += d[:n]
    if "musik" in wahl:
        o, i, titel = 0, 0, wahl["musik"].split("|")
        while o < n:
            t = klang(titel[i % len(titel)])[:n - o] * float(wahl.get("musik-laut", 0.6))
            m[o:o + len(t)] += t
            o, i = o + max(len(t), RATE), i + 1
        aus = min(RATE, n)                  # am Ende 1 s ausblenden
        m[n - aus:] *= np.linspace(1, 0, aus)[:, None]
    a = np.abs(m)                           # laute Stellen (Donner) weich begrenzen statt abschneiden
    return np.where(a > 0.8, np.sign(m) * (0.8 + 0.2 * np.tanh((a - 0.8) / 0.2)), m)


sc = bpy.context.scene
ed = sc.sequence_editor_create()
# nach Zahlen ordnen, nicht nach Text: sonst steht 1-10000 (lange Filme) zwischen 1-1000 und 1-1001
fertig = sorted((f for f in os.listdir(src) if f.endswith(".jpg")), key=lambda f: [int(z) for z in re.findall(r"\d+", f)]) if os.path.isdir(src) else []


def bilderstreifen(ordner, namen):
    s = ed.strips.new_image("bilder", os.path.join(ordner, namen[0]), 1, 1)
    for n in namen[1:]:
        s.elements.append(n)
    s.frame_final_duration = len(namen)
    return s


if fertig:
    count = min(count, len(fertig)) if count else len(fertig)
    print("BILDER", count, "=", round(count / fps, 2), "s")
    st = bilderstreifen(src, fertig)
else:
    st = ed.strips.new_movie("film", src, channel=1, frame_start=1 - start)
r = sc.render
r.resolution_x, r.resolution_y = (int(v) for v in size.split("x"))
r.resolution_percentage = 100
st.transform.scale_x = st.transform.scale_y = r.resolution_x / st.elements[0].orig_width
r.fps = bilder
sc.frame_step = max(1, fps // bilder)       # mit mehr Bildern aufgenommen: nur jedes n-te
sc.view_settings.view_transform = "Standard"
sc.frame_start, sc.frame_end = 1, count
r.use_file_extension = False
im = r.image_settings
im.file_format = "JPEG"
im.quality = 80
teil = out.endswith("-")
ton = None
if "ton" in wahl:
    ton = geraeusche(zeitlupe())
if teil:                                    # alte Bilder dieses Teils weg, der neue kann kürzer sein
    im.quality = 97
    vorn = os.path.basename(out)
    for f in os.listdir(os.path.dirname(out)):
        if f.startswith(vorn) and f.endswith(".jpg"):
            os.remove(os.path.join(os.path.dirname(out), f))
    if os.path.exists(out + "ton.wav"):
        os.remove(out + "ton.wav")
    if ton is not None:
        schreibe(out + "ton.wav", ton)
    for i, f in enumerate(zeitlupe()):
        sc.frame_set(f)
        r.filepath = out + "%04d.jpg" % i
        bpy.ops.render.render(write_still=True)
    sys.exit()
sc.frame_set(max(1, count // 2))
r.filepath = out + ".jpg"
bpy.ops.render.render(write_still=True)
ordner = None
folge = zeitlupe()
if fertig and (lupe or sc.frame_step > 1):  # die Bilder liegen schon einzeln da: nur anders aneinanderreihen
    ed.strips.remove(st)
    st = bilderstreifen(src, [fertig[min(f, len(fertig)) - 1] for f in folge])
    st.transform.scale_x = st.transform.scale_y = r.resolution_x / st.elements[0].orig_width
    sc.frame_step, sc.frame_end = 1, len(folge)
elif lupe or sc.frame_step > 1:                                    # erst Einzelbilder im neuen Takt, dann daraus der Film
    ordner = tempfile.mkdtemp(prefix="wake-lupe-")
    im.quality = 97
    for i, f in enumerate(folge):
        sc.frame_set(f)
        r.filepath = os.path.join(ordner, "%04d.jpg" % i)
        bpy.ops.render.render(write_still=True)
    ed.strips.remove(st)
    st = bilderstreifen(ordner, ["%04d.jpg" % i for i in range(len(folge))])
    sc.frame_step, sc.frame_end = 1, len(folge)
if fertig and ton is None:                  # Teile eines Films: ihre Geräusche hintereinander, jedes so lang wie seine Bilder
    stuecke = {}
    for f in fertig[:count]:
        stuecke[f.rsplit("-", 1)[0]] = stuecke.get(f.rsplit("-", 1)[0], 0) + 1
    if any(os.path.exists(os.path.join(src, k + "-ton.wav")) for k in stuecke):
        ton = np.zeros((round(count / bilder * RATE) + RATE, 2), np.float32)
        ab = 0
        for k, n in stuecke.items():
            datei = os.path.join(src, k + "-ton.wav")
            if os.path.exists(datei):
                d = klang(datei)[:round(n / bilder * RATE)]
                o = round(ab / bilder * RATE)
                ton[o:o + len(d)] = d
            ab += n
spur = tonspur(ton, round(sc.frame_end / sc.frame_step / bilder * RATE))
tondatei = None
if spur is not None:
    tondatei = os.path.join(tempfile.mkdtemp(prefix="wake-ton-"), "ton.wav")
    schreibe(tondatei, spur)
    ed.strips.new_sound("ton", tondatei, 2, 1)
    print("TON %.2f s, laut %.3f" % (len(spur) / RATE, float(np.sqrt((spur ** 2).mean()))))
if hasattr(im, "media_type"):
    im.media_type = "VIDEO"
im.file_format = "FFMPEG"
ff = r.ffmpeg
ff.format = "MPEG4"
ff.codec = "H264"
ff.constant_rate_factor = "LOW" if fertig and "fein" not in wahl else "MEDIUM"     # lange Filme aus Teilen sonst zu groß
ff.ffmpeg_preset = "BEST"
ff.gopsize = bilder
ff.audio_codec = "AAC" if tondatei else "NONE"
ff.audio_bitrate = 192
ff.audio_mixrate = RATE
ff.audio_channels = "STEREO"
r.filepath = out + ".mp4"
bpy.ops.render.render(animation=True)
if tondatei:
    shutil.rmtree(os.path.dirname(tondatei), ignore_errors=True)
if ordner:
    shutil.rmtree(ordner)
