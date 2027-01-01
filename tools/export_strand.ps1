# Blender-Master des Strands ins Spiel übernehmen (vorher in Blender mit Strg+S speichern).
# Aufruf im Projektordner (PowerShell):  .\tools\export_strand.ps1            übernehmen
#                                        .\tools\export_strand.ps1 -Pruefen   nur anzeigen, was sich ändern würde
#                                        .\tools\export_strand.ps1 -Nur wasserpark   nur diese Art (Neu_wasserpark) übernehmen; -Nur startpunkte = nur die Startpunkt-Marker
param([switch]$Pruefen, [string]$Nur = "", [string]$Master = "")
$root = Split-Path -Parent $PSScriptRoot
$exe = "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
if (-not $Master) {
    # Der Master liegt nur im Haupt-Checkout (nicht im Git), auch wenn das Skript in einem Worktree läuft
    $haupt = Split-Path -Parent (git -C $root rev-parse --path-format=absolute --git-common-dir)
    $Master = Join-Path $haupt "blender\master\strand_master.blend"
}
if (-not (Test-Path $Master)) { Write-Error "Master fehlt: $Master"; exit 1 }
$extra = @(); if ($Pruefen) { $extra += "nur-pruefen" }
if ($Nur) { $extra += "nur=$Nur" }
& $exe -b $Master --python-exit-code 1 --python (Join-Path $root "tools\strand\master.py") -- $root @extra |
    Select-String "MASTER|Error|Traceback"
