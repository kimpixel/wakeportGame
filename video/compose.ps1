# Clips (AVI aus dem Godot Movie Maker) mit Bordmitteln von Windows zu einem MP4 zusammensetzen:
# WinRT MediaComposition (Windows.Media.Editing) – kein ffmpeg nötig.
#   powershell -File video/compose.ps1 -Plan plan.json
# plan.json: { "out": "reel.mp4", "width": 1080, "height": 1920, "music": "musik.mp3", "musicVolume": 0.5,
#              "clips": [ { "file": "a.avi", "trim": 0.5, "length": 3.0 }, … ] }  (Pfade relativ zur Plan-Datei)
param([Parameter(Mandatory)][string]$Plan)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Editing.MediaComposition, Windows.Media.Editing, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media, ContentType = WindowsRuntime]

# WinRT-Async in PowerShell abwarten
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
	$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTaskP = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
	$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperationWithProgress`2' } | Select-Object -First 1
function Await($op, [Type]$t) {
	$task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); $task.Wait(-1) | Out-Null; $task.Result
}
function AwaitP($op, [Type]$t, [Type]$p) {
	$task = $asTaskP.MakeGenericMethod($t, $p).Invoke($null, @($op)); $task.Wait(-1) | Out-Null; $task.Result
}

# PowerShell 5 bildet WinRT-Listen nicht ab: Add über die .NET-Schnittstelle aufrufen
function AddTo($list, [Type]$t, $item) {
	[System.Collections.Generic.ICollection``1].MakeGenericType($t).GetMethod('Add').Invoke($list, @($item)) | Out-Null
}

$p = Get-Content -Raw -Encoding UTF8 $Plan | ConvertFrom-Json
$base = Split-Path -Parent ([IO.Path]::GetFullPath($Plan))
function Abs([string]$f) { if ([IO.Path]::IsPathRooted($f)) { $f } else { Join-Path $base $f } }
$Out = Abs $p.out
$Width = if ($p.width) { [int]$p.width } else { 1080 }
$Height = if ($p.height) { [int]$p.height } else { 1920 }
$Music = if ($p.music) { Abs $p.music } else { "" }
$MusicVolume = if ($p.musicVolume) { [double]$p.musicVolume } else { 0.5 }
$comp = [Windows.Media.Editing.MediaComposition]::new()
foreach ($c in $p.clips) {
	$f = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Abs $c.file))) ([Windows.Storage.StorageFile])
	$clip = Await ([Windows.Media.Editing.MediaClip]::CreateFromFileAsync($f)) ([Windows.Media.Editing.MediaClip])
	if ($c.trim -gt 0) { $clip.TrimTimeFromStart = [TimeSpan]::FromSeconds([double]$c.trim) }
	if ($c.length -gt 0) {
		$rest = $clip.OriginalDuration - $clip.TrimTimeFromStart - [TimeSpan]::FromSeconds([double]$c.length)
		if ($rest -gt [TimeSpan]::Zero) { $clip.TrimTimeFromEnd = $rest }
	}
	AddTo $comp.Clips ([Windows.Media.Editing.MediaClip]) $clip
	Write-Host ("Clip: {0} ({1:N2} s)" -f $c.file, $clip.TrimmedDuration.TotalSeconds)
}
if ($Music -ne "") {
	$mf = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Music)) ([Windows.Storage.StorageFile])
	$bg = Await ([Windows.Media.Editing.BackgroundAudioTrack]::CreateFromFileAsync($mf)) ([Windows.Media.Editing.BackgroundAudioTrack])
	$bg.Volume = $MusicVolume
	$total = $comp.Duration
	if ($bg.OriginalDuration -gt $total) { $bg.TrimTimeFromEnd = $bg.OriginalDuration - $total }
	AddTo $comp.BackgroundAudioTracks ([Windows.Media.Editing.BackgroundAudioTrack]) $bg
}
$dir = Split-Path -Parent ([IO.Path]::GetFullPath($Out))
$folder = Await ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync($dir)) ([Windows.Storage.StorageFolder])
$outFile = Await ($folder.CreateFileAsync((Split-Path -Leaf $Out), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
$prof = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp4([Windows.Media.MediaProperties.VideoEncodingQuality]::HD1080p)
$prof.Video.Width = $Width
$prof.Video.Height = $Height
$prof.Video.Bitrate = if ($p.bitrate) { [uint32]$p.bitrate } else { 12000000 }   # bit/s (Handy-Fassung kleiner)
$prof.Video.FrameRate.Numerator = 60
$prof.Video.FrameRate.Denominator = 1
$res = AwaitP ($comp.RenderToFileAsync($outFile, [Windows.Media.Editing.MediaTrimmingPreference]::Precise, $prof)) ([Windows.Media.Transcoding.TranscodeFailureReason]) ([double])
Write-Host "Ergebnis: $res -> $Out ($([math]::Round($comp.Duration.TotalSeconds, 2)) s)"
if ($res -ne [Windows.Media.Transcoding.TranscodeFailureReason]::None) { exit 1 }
