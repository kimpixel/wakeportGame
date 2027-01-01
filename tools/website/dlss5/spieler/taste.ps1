# Tastendruck an ein Fenster schicken: je Zeile von spieler.gd das Fenster, + = F11 gedrückt, - = losgelassen.
# Nichts ausgeben: niemand liest mit, nach ca. 130 Bildern waere der Puffer voll und das Skript bliebe stehen
Add-Type -Name T -Namespace U -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);'
while ($null -ne ($z = [Console]::In.ReadLine())) {
  $n = [long]$z
  $null = [U.T]::PostMessage([IntPtr][Math]::Abs($n), $(if ($n -gt 0) { 0x100 } else { 0x101 }), [IntPtr]0x7A, [IntPtr]1)
}
