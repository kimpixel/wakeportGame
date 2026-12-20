# Referenz-Szene für Blender neu erzeugen: Spielwelt als glTF exportieren (ohne Features; mit --export-setups=all alle Setups) und daraus
# blender/referenz/referenz_szene.blend bauen (tools/import_reference.py).
$root = Split-Path $PSScriptRoot -Parent
$godot = Join-Path $root "Godot_v4.7.2-stable_win64_console.exe"
$blender = "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
$dir = Join-Path $root "blender\referenz"
New-Item -ItemType Directory -Force $dir | Out-Null
$glb = Join-Path $dir "wakeport_referenz.glb"
$blend = Join-Path $dir "referenz_szene.blend"

& $godot --headless --path $root -- "--export-glb=$glb" --export-setups=none --set=music=false 2>&1 |
    Select-String "EXPORT|ERROR|SCRIPT ERROR"
& $blender -b --factory-startup --python (Join-Path $root "tools\import_reference.py") -- $glb $blend 2>&1 |
    Select-String "REFERENZ|Error"
