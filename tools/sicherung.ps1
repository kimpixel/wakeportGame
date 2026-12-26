# Lokale Quelldateien (Blender-Master, Shop-Szenen, Rohdaten der Figuren, Fotos) ins private Repo wakeport-quellen sichern.
# Diese Dateien dürfen nicht ins öffentliche Spiel-Repo. Die Originale bleiben, wo sie sind, kopiert wird nach ..\wakeport-quellen.
# Aufruf im Projektordner (PowerShell), vorher in Blender mit Strg+S speichern:
#   .\tools\sicherung.ps1 "Treppe am T2-Starthaus"     sichern und hochladen
#   .\tools\sicherung.ps1 -Pruefen                     nur anzeigen, was sich geändert hat (kopiert, lädt aber nichts hoch)
# Alten Stand holen: in wakeport-quellen „git log -- master“, dann „git checkout COMMIT -- master/strand_master.blend“, von dort kopieren.
param([string]$Text = "Zwischenstand", [switch]$Pruefen)
$root = Split-Path -Parent $PSScriptRoot
# Die Quelldateien liegen nur im Haupt-Checkout, auch wenn das Skript in einem Worktree läuft
$haupt = Split-Path -Parent (git -C $root rev-parse --path-format=absolute --git-common-dir)
$ziel = Join-Path (Split-Path -Parent $haupt) "wakeport-quellen"
if (-not (Test-Path (Join-Path $ziel ".git"))) {
    Write-Error "Fehlt: $ziel. Zuerst: git clone https://github.com/kimpixel/wakeport-quellen.git `"$ziel`""; exit 1
}
# Quelle im Haupt-Checkout -> Ordner in der Sicherung. Gelöschtes verschwindet auch dort, bleibt aber in der Git-Historie.
$ordner = [ordered]@{ "blender\master" = "master"; "blender\modelle" = "modelle"; "fotos" = "fotos" }
foreach ($q in $ordner.Keys) {
    $von = Join-Path $haupt $q
    if (-not (Get-ChildItem $von -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        Write-Error "Ordner fehlt oder ist leer: $von (nichts gesichert)"; exit 1
    }
    robocopy $von (Join-Path $ziel $ordner[$q]) /MIR /XF *.blend1 *.import strand_master_vor_*.blend /XD __pycache__ /NJH /NJS /NDL /NFL /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { Write-Error "Kopieren fehlgeschlagen: $von (Code $LASTEXITCODE)"; exit 1 }
}
git -C $ziel add -A
$neu = git -C $ziel diff --cached --name-status
if (-not $neu) { "SICHERUNG nichts geändert" } else { $neu | ForEach-Object { "SICHERUNG $_" } }
if ($Pruefen) { exit 0 }
if ($neu) {
    $stand = git -C $root log -1 --format="%h vom %cs"
    git -C $ziel commit -q -m "$Text" -m "Spielstand: wakeportGame $stand"
    if ($LASTEXITCODE -ne 0) { Write-Error "Commit fehlgeschlagen"; exit 1 }
}
# Auch ohne Neues: ein früher misslungenes Hochladen nachholen
git -C $ziel push -q origin main
if ($LASTEXITCODE -ne 0) { Write-Error "Hochladen fehlgeschlagen, lokal ist gesichert. Später noch einmal ausführen."; exit 1 }
"SICHERUNG hochgeladen: " + (git -C $ziel log -1 --format="%h %s")
