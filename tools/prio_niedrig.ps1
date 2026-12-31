# Von tools/godot.js gestartet: Testlauf mit Fenster auf niedrige Priorität setzen, damit das Spiel des Nutzers und Blender flüssig bleiben.
# Grafikkarte: niedrigste GPU-Priorität (gemessen neben einem Test: 60 statt 80 FPS, so wieder 80). Prozessor: Godot setzt sich mit Fenster
# beim Start selbst auf „höher als normal“, darum 10 s lang nachstellen. -Konsole = Prozess-Id der Konsolen-Version, Godot selbst ist ihr Kind.
param([int]$Konsole)
Add-Type -Namespace Wake -Name Gpu -MemberDefinition '[DllImport("gdi32.dll")] public static extern int D3DKMTSetProcessSchedulingPriorityClass(IntPtr process, int priority);'
$p = $null
$gpu = 1
for ($i = 0; $i -lt 25; $i++) {
    if (-not $p) {
        $kind = Get-CimInstance Win32_Process -Filter "ParentProcessId=$Konsole" | Where-Object Name -like 'Godot*' | Select-Object -First 1
        if ($kind) { $p = Get-Process -Id $kind.ProcessId -ErrorAction SilentlyContinue }
    }
    if ($p) {
        $p.Refresh()
        if ($p.HasExited) { exit 0 }
        try {
            if ($p.PriorityClass -ne 'BelowNormal') { $p.PriorityClass = 'BelowNormal' }
            $gpu = [Wake.Gpu]::D3DKMTSetProcessSchedulingPriorityClass($p.Handle, 0)   # 0 = IDLE
        } catch { }
    }
    Start-Sleep -Milliseconds 400
}
if ($gpu -eq 0) { exit 0 } else { exit 1 }
