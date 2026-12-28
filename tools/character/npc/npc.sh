#!/bin/bash
# NPC-Figuren bauen, Ablauf in ANLEITUNG.md.   npc.sh koerper NAME… | fertig NAME… | gang
# Arbeitsordner (Rohdaten, gross, nicht im Git): blender/modelle/npc im Haupt-Checkout, anders mit NPC_DIR=…
# Probelauf ohne das Spiel zu veraendern: NPC_ZIEL=ORDNER (Windows-Pfad mit /)
H="$(cd "$(dirname "$0")" && pwd -W)"; R="$(cd "$H/../../.." && pwd -W)"
G="$(cd "$H" && cd "$(git rev-parse --path-format=absolute --git-common-dir)/.." && pwd -W)"
D="${NPC_DIR:-$G/blender/modelle/npc}"; mkdir -p "$D/gang"
B="${BLENDER:-C:/Program Files/Blender Foundation/Blender 5.2/blender.exe}"
was="$1"; shift
lauf() { # skript, name -> Log im Arbeitsordner; Fehler sichtbar machen
	timeout 300 "$B" -b --factory-startup --python-exit-code 1 --python "$H/$1.py" -- "$R" "$D" $2 > "$D/${2:-gang}_$1.log" 2>&1
	local c=$?
	echo "== $1 $2 $([ $c = 0 ] && echo ok || echo "FEHLER ($c), Log $D/${2:-gang}_$1.log")"
	grep -h "^HOEHE\|^HAAR\|^ABSTAND\|^HALS\|^BART\|^ZUBEH\|^GLB\|^KLEID\|^GANG\|Error\|fehlt" "$D/${2:-gang}_$1.log"
	return $c
}
bild() { "$B" -b --factory-startup --python "$H/collage.py" -- "$@" > /dev/null 2>&1; }
case "$was" in
koerper|fertig)
	[ $# = 0 ] && { echo "Figur angeben"; exit 1; }
	for n in "$@"; do
		if [ $was = fertig ]; then for f in "$D/$n.blend" "$D/${n}_rt.glb" "$D/${n}_kopf_rt.glb"; do [ -f "$f" ] || { echo "fehlt: $f"; exit 1; }; done; fi
	done
	p=(); for n in "$@"; do lauf $was $n & p+=($!); done
	c=0; for x in "${p[@]}"; do wait $x || c=1; done
	for n in "$@"; do
		if [ $was = koerper ]; then bild "$D/${n}_kontrolle_koerper.png" 3 "$D/${n}_p0.png" "$D/${n}_p1.png" "$D/${n}_p2.png"
		else bild "$D/${n}_kontrolle_kopf.png" 3 "$D/${n}_f2.png" "$D/${n}_f3.png" "$D/${n}_f4.png"; bild "$D/${n}_kontrolle_ganz.png" 2 "$D/${n}_f0.png" "$D/${n}_f1.png"; bild "$D/${n}_kontrolle_stoff.png" 2 "$D/${n}_f7.png" "$D/${n}_f8.png"; fi
	done; exit $c ;;
gang) lauf gang ;;
*) sed -n 2,4p "$0"; exit 1 ;;
esac
