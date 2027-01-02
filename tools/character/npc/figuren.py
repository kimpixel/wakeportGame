# Alle NPC-Figuren (Strand). Neue Figur = neuer Eintrag hier, Ablauf siehe ANLEITUNG.md.
#
# Koerper (koerper.py):
#   ph        MakeHuman-Regler 0..1: gender (1 = Mann), age (0.225 = ca. 12 J., 0.5 = 25 J., 0.64 = ca. 40 J.), muscle, weight, proportions, height
#   skin/hair MakeHuman-Assets (Ordner der MPFB-Erweiterung); hair mit "/" am Ende = erste .mhclo im Ordner
#   top       "tee" (T-Shirt) oder "tank" (Traegertop);  sleeve = Aermellaenge als Anteil des Oberarms (nur tee)
#   hem_top   Saum des Oberteils unter/ueber der Taille (m);  leg = "knee" (knielang) oder "short"
# Fertigstellen (fertig.py):
#   iris      Augenfarbe (lineares RGB);  haar = Haarfarbe fuer die Haarkarten, None = keine Haarkarten (kurz, nur aufgemalt)
#   bart      so weit (m) wird der Bart aufgetragen, None = kein Bart (erkannt an dunklen Stellen am Kinn der KI-Textur)
#   shirt_rein  True = das ganze Oberteil auf einfarbig saeubern (bei einfarbigem Shirt, wenn die KI Flecken malt)
#   glatt     True = Oberteil an Brust und Nabel glaetten (glatt.py), wenn sich dort etwas durch den Stoff abzeichnet
#   kappe     None oder dict(schirm "vorn"/"hinten", stoff = Farbe, rand = Farbe, unten "schwarz"/"rand" = Schirm-Unterseite, logo True/False)
#   ziele     weitere MakeHuman-Regler (Name = Datei unter data/targets ohne .target.gz), z. B. Nasenhoecker
#   ansatz    Farbe am Haaransatz (dunkler Ansatz bei blondiertem Haar), None = einfarbig
#   kleid     Latzkleid aus Jeans ueber Shirt und Shorts (kleid.py): dict(saum = Hoehe des Saums unter dem Knie in m)
#   extras    Menge aus: "sonnenbrille", "brille_haar" (ins Haar geschoben), "uhr", "flipflops", "armbaender", "armband_schwarz", "goldkette", "haarknoten"
_cau = {"caucasian": 1.0, "asian": 0.0, "african": 0.0}
_mann = "young_caucasian_male/young_caucasian_male.mhmat"
FIGUREN = {
    "schnelli": dict(
        ph=dict(gender=1.0, age=0.225, muscle=0.5, weight=0.42, proportions=0.6, height=0.5, race=_cau), skin=_mann, hair="short02/short02.mhclo",
        top="tee", sleeve=.62, hem_top=-.06, leg="knee",
        iris=(.42, .55, .66), haar=(.60, .475, .32)),
    "ava": dict(
        ph=dict(gender=0.0, age=0.52, muscle=0.62, weight=0.46, proportions=0.7, height=0.5, race=_cau),
        skin="young_caucasian_female/young_caucasian_female.mhmat", hair="rehmanpolanski_hair_bun_brown/",
        top="tank", hem_top=-.03, leg="short",
        iris=(.42, .28, .16), haar=(.21, .135, .09), extras={"armbaender"}, glatt=True),
    "cliff": dict(
        ph=dict(gender=1.0, age=0.64, muscle=0.68, weight=0.52, proportions=0.65, height=0.55, race=_cau),
        skin="middleage_caucasian_male/middleage_caucasian_male.mhmat", hair="short04/short04.mhclo",
        top="tee", sleeve=.62, hem_top=-.07, leg="knee",
        iris=(.40, .36, .24), haar=None, bart=.002, extras={"sonnenbrille", "uhr", "flipflops"},
        kappe=dict(schirm="vorn", stoff=(.88, .84, .74), rand=(.80, .76, .66), unten="schwarz", logo=True)),
    "flippy": dict(
        ph=dict(gender=1.0, age=0.52, muscle=0.6, weight=0.40, proportions=0.65, height=0.42, race=_cau), skin=_mann, hair="short02/short02.mhclo",
        top="tee", sleeve=.62, hem_top=-.07, leg="knee",
        iris=(.38, .24, .13), haar=None, bart=.0055, shirt_rein=True,
        kappe=dict(schirm="hinten", stoff=(.20, .21, .23), rand=(.15, .16, .18), unten="rand", logo=False)),
    "romy": dict(
        ph=dict(gender=0.0, age=0.56, muscle=0.5, weight=0.54, proportions=0.62, height=0.5, race=_cau), ziele={"nose-hump-incr": .55, "nose-point-down": .12},
        skin="young_caucasian_female/young_caucasian_female.mhmat", hair="ponytail01/ponytail01.mhclo",
        top="tee", sleeve=.60, hem_top=-.07, leg="short",
        iris=(.36, .40, .28), haar=(.80, .64, .40), ansatz=(.36, .27, .17), kleid=dict(saum=.05), shirt_rein=True, roete=.5,
        extras={"brille_haar", "flipflops", "armband_schwarz", "goldkette", "haarknoten"}),
}


def figur(name):
    if name not in FIGUREN:
        raise SystemExit("Figur '%s' fehlt in figuren.py (vorhanden: %s)" % (name, ", ".join(FIGUREN)))
    d = dict(bart=None, shirt_rein=False, kappe=None, extras=set(), ziele={}, ansatz=None, kleid=None, roete=1.0, glatt=False)
    d.update(FIGUREN[name])
    return d
