# Wakeport Leitstand bauen und einrichten: kleine Windows-App (Fenster immer vorne, Symbol im Infobereich) für die lokalen Server, Git und Spielstart.
#   .\tools\leitstand\bauen.ps1       baut nach build\leitstand im Haupt-Checkout, legt die Verknüpfung auf den Desktop und startet die App
# Geht auch aus einem Worktree und bei laufendem Leitstand: seine Server laufen dabei weiter, er findet sie nach dem Neustart wieder.
# Braucht das .NET SDK 10, sonst keine Pakete.
#
# Server   Liste = alle Einträge mit Port aus .claude/launch.json aller Checkouts. Neuer Server: dort eintragen, er erscheint von selbst.
#          „Automatisch“ = main, sobald es das Skript dort gibt, sonst der Checkout mit dem neuesten Commit. „Auto“ = startet mit dem Leitstand.
#          Jeder Server schreibt selbst in sein Log und hängt weder am Leitstand noch an einer Claude-Session.
# Stand    origin/main in main oder einen Worktree mergen. Konflikte werden vorher berechnet (git merge-tree), dann passiert im Ordner nichts.
# Live     Zeile oben = letzter Web-Build; fertig oder fehlgeschlagen kommt als Windows-Meldung.
# Läuft    alle Godot-, Blender- und Film-Prozesse, egal wer sie gestartet hat; die Art steht in ihrer Befehlszeile (Instanzen.cs, Art()).
#          Anklicken zeigt die Ausgabe live; fertige Läufe stehen 24 h unter „Beendet“ (mitgeschrieben von tools/mitschrift.js),
#          dazu Bilder und Videos des Laufs (Medien.cs).
# Aufräumen  löscht Worktrees samt lokalem Branch, nur wenn sie ganz in origin/main stecken, nichts Offenes haben und niemand dort arbeitet (Aufraeumen.xaml.cs).
# Spiel    über tools/godot.js (importiert bei Bedarf), Rauchtest, Editor.
# Sessions node tools/leitstand/server.js NAME startet einen Server über den Leitstand (Named Pipe „wakeport-leitstand“, Anfragen.cs).
# Dateien  build\leitstand\daten: einstellungen.json, logs\*.log (voriger Lauf in logs\vorher), laeufe (Ausgabe von Tests und Videos), fehler.log (Fehler der App selbst).
$ErrorActionPreference = "Stop"
$haupt = Split-Path -Parent (git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir)
$ziel = Join-Path $haupt "build\leitstand"
$exe = Join-Path $ziel "Leitstand.exe"
$zwischen = Join-Path $PSScriptRoot "bin\fertig"

dotnet publish $PSScriptRoot\Leitstand.csproj -c Release --self-contained false -o $zwischen -v quiet --nologo
if ($LASTEXITCODE) { throw "Bauen fehlgeschlagen" }

# Nur die App beenden, nicht ihre Server
Get-Process Leitstand -ErrorAction SilentlyContinue | Stop-Process -Force
Get-Process Leitstand -ErrorAction SilentlyContinue | Wait-Process -Timeout 5
New-Item -ItemType Directory -Force $ziel | Out-Null
New-Item -ItemType File -Force (Join-Path $ziel ".gdignore") | Out-Null      # Godot soll den Ordner nicht durchsuchen
# Windows gibt die EXE nach dem Beenden manchmal erst einen Moment später frei
for ($i = 1; ; $i++) {
    try { Get-ChildItem $zwischen | Where-Object Name -ne "daten" | Copy-Item -Destination $ziel -Recurse -Force; break }
    catch { if ($i -ge 20) { throw }; Start-Sleep -Milliseconds 300 }
}

$link = Join-Path ([Environment]::GetFolderPath("Desktop")) "Wakeport Leitstand.lnk"
$l = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$l.TargetPath = $exe; $l.WorkingDirectory = $ziel; $l.IconLocation = "$exe,0"; $l.Description = "Server, Git und Spielstart für WakeTheHack"
$l.Save()
# Dasselbe ohne Fenster, für server.js
$l = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $ziel "Leitstand leise.lnk"))
$l.TargetPath = $exe; $l.Arguments = "--tray"; $l.WorkingDirectory = $ziel
$l.Save()
# Über den Explorer starten: so gehört die App nicht zu dem Programm, das dieses Skript ausführt (z. B. Claude), und überlebt dessen Ende
explorer.exe $link
"Fertig: $exe"
