using System.ComponentModel;
using System.Diagnostics;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Media;

namespace Leitstand;

/// Eine laufende Godot-, Blender- oder Render-Instanz, egal wer sie gestartet hat
public class Instanz(int pid, DateTime start) : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    public int Pid => pid;
    public DateTime Start => start;
    public int StoppPid { get; set; }
    public string Titel { get; set; } = "";
    public string Detail { get; set; } = "";
    public string Zeile { get; set; } = "";
    public string Befehl { get; set; } = "";
    public string Wo { get; set; } = "";
    public string Von { get; set; } = "";
    public bool Wartet { get; set; }
    public bool Beendbar { get; set; }
    public Brush Farbe => (Brush)Application.Current.Resources[Wartet ? "Gelb" : "Gruen"];
    public Visibility DetailDa => Detail == "" ? Visibility.Collapsed : Visibility.Visible;

    public void Uebernimm(Instanz n)
    {
        if ((n.Titel, n.Detail, n.Zeile, n.Wartet) == (Titel, Detail, Zeile, Wartet)) return;
        (Titel, Detail, Zeile, Wartet) = (n.Titel, n.Detail, n.Zeile, n.Wartet);
        PropertyChanged?.Invoke(this, new(""));
    }
}

static partial class Instanzen
{
    record P(int Pid, string Name, DateTime Start, int Eltern, string Ordner, string Befehl, TimeSpan Cpu, long Speicher);

    [GeneratedRegex("\"([^\"]*)\"|(\\S+)")] private static partial Regex Worte();
    static string[] Zerlege(string befehl) => [.. Worte().Matches(befehl).Select(m => m.Groups[1].Success ? m.Groups[1].Value : m.Value)];

    static readonly Dictionary<int, (TimeSpan cpu, long zeit)> letzte = [];

    public static List<Instanz> Lies()
    {
        var alle = new Dictionary<int, P>();
        foreach (var p in Process.GetProcesses())
            using (p)
                try { var (e, o, b) = Native.Info(p.Id); alle[p.Id] = new(p.Id, p.ProcessName, p.StartTime, e, o, b, p.TotalProcessorTime, p.WorkingSet64); }
                catch { /* Systemprozess oder gerade beendet */ }
        // Prozess-Nummern werden wiederverwendet: Eltern müssen älter sein
        P? Eltern(P p) => alle.TryGetValue(p.Eltern, out var e) && e.Start <= p.Start ? e : null;
        var kinder = alle.Values.Where(p => Eltern(p) != null).ToLookup(p => p.Eltern);

        var r = new List<Instanz>();
        foreach (var p in alle.Values)
        {
            var a = Zerlege(p.Befehl);
            // Die Konsolen-Version von Godot startet nur das eigentliche Godot
            if (p.Name.StartsWith("Godot") && kinder[p.Pid].Any(k => k.Name.StartsWith("Godot"))) continue;
            if (Art(p, a, kinder[p.Pid].Any(k => k.Name.StartsWith("Godot"))) is not { } art) continue;
            var oben = p.Name.StartsWith("Godot") && Eltern(p) is { } e && e.Name.StartsWith("Godot") ? e : p;
            var i = new Instanz(p.Pid, p.Start)
            {
                Titel = art.titel, Detail = art.detail, Wartet = art.wartet, Beendbar = art.beendbar, StoppPid = oben.Pid, Befehl = p.Befehl,
                Wo = Checkout(p, a), Von = Starter(p, Eltern),
            };
            var jetzt = Stopwatch.GetTimestamp();
            var cpu = letzte.TryGetValue(p.Pid, out var l) && p.Cpu >= l.cpu ? (p.Cpu - l.cpu) / Stopwatch.GetElapsedTime(l.zeit, jetzt) / Environment.ProcessorCount : 0;
            letzte[p.Pid] = (p.Cpu, jetzt);
            i.Zeile = string.Join("  ·  ", new[] { i.Wo, Dauer(p.Start), art.wartet ? "" : $"{p.Speicher / 1e9:0.0} GB", art.wartet ? "" : $"CPU {cpu:P0}", i.Von }.Where(x => x != ""));
            r.Add(i);
        }
        foreach (var weg in letzte.Keys.Where(k => !alle.ContainsKey(k)).ToList()) letzte.Remove(weg);
        return [.. r.OrderBy(i => i.Start)];
    }

    /// Arbeitsordner aller Programme: daran erkennt man, ob in einem Worktree gerade jemand arbeitet
    public static List<string> Ordner()
    {
        var r = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var p in Process.GetProcesses()) using (p) if (p.Id > 4 && Native.Info(p.Id).ordner is var o && o != "") r.Add(o);
        return [.. r];
    }

    static (string titel, string detail, bool wartet, bool beendbar)? Art(P p, string[] a, bool hatGodot)
    {
        bool Hat(string s) => a.Any(x => x == s || s.EndsWith('=') && x.StartsWith(s));
        string Wert(string s) => a.FirstOrDefault(x => x.StartsWith(s))?[s.Length..] ?? "";
        string Nach(string s) => Array.IndexOf(a, s) is var i && i >= 0 && i + 1 < a.Length ? a[i + 1] : "";
        var trenner = Array.IndexOf(a, "--");
        var spiel = trenner < 0 ? "" : string.Join(' ', a[(trenner + 1)..]);
        string Datei(string f) => Path.GetFileName(f.Replace('\\', '/'));

        if (p.Name.StartsWith("Godot"))
        {
            if (Hat("-e") || Hat("--editor")) return ("Godot-Editor", "", false, false);
            if (Hat("--import")) return ("Import", "", false, true);
            if (a.Any(x => x.StartsWith("--export-") && !x.StartsWith("--export-glb") && !x.StartsWith("--export-setups"))) return ("Export", "", false, true);
            if (Hat("--vorschau=")) return ("Video-Vorschau", Datei(Wert("--replay=")), false, true);
            if (Hat("--write-movie")) return ("Video-Render", Datei(Nach("--write-movie")), false, true);
            if (Hat("--anim-record=")) return ("Katalog-Aufnahme", Wert("--anim-record=").Split(',').ElementAtOrDefault(1) ?? "", false, true);
            if (Hat("--export-glb=")) return ("GLB-Export", Datei(Wert("--export-glb=")), false, true);
            if (Hat("--shot=")) return ("Test mit Bild", spiel, false, true);
            if (Hat("-s") || Hat("--script")) return ("Skript " + Datei(Nach("-s") + Nach("--script")), spiel, false, true);
            if (Hat("--headless")) return ("Test ohne Fenster", spiel, false, true);
            if (Hat("--autotest") || Hat("--quit=") || Hat("--bg") || Hat("--zeit") || Hat("--hold=") || Hat("--mode-auto") || Hat("--strand-weg=")) return ("Test mit Fenster", spiel, false, true);
            if (Hat("--record=")) return ("Clip aufnehmen", Datei(Wert("--record=")), false, true);
            if (Hat("--replay=")) return ("Clip abspielen", Datei(Wert("--replay=")), false, true);
            return ("Spiel", spiel, false, true);
        }
        if (p.Name == "blender")
        {
            if (!Hat("-b") && !Hat("--background")) return ("Blender", Datei(a.FirstOrDefault(x => x.EndsWith(".blend")) ?? ""), false, false);
            var skript = Datei(Nach("--python") + Nach("-P"));
            return (skript == "packen.py" ? "Video packen" : "Blender im Hintergrund", skript == "packen.py" ? Datei(a.ElementAtOrDefault(trenner + 1) ?? "") : skript, false, true);
        }
        if (p.Name == "node" && a.Length > 1)
        {
            var s = a[1].Replace('\\', '/');
            var rest = string.Join(' ', a.Skip(2));
            if (s.EndsWith("tools/website/film.mjs") || s.EndsWith("video/film.mjs")) return ("Film erzeugen", rest, false, true);
            if (s.EndsWith("animation/aufnehmen.js")) return hatGodot ? null : ("Katalog-Aufnahme wartet", rest, true, true);
            if (s.EndsWith("tools/godot.js") && !Hat("--status") && !hatGodot) return ("Wartet auf einen Testplatz", rest, true, true);
        }
        if (p.Name is "powershell" or "pwsh" && a.Any(x => x.EndsWith("compose.ps1"))) return ("Video schneiden", "", false, true);
        return null;
    }

    static string Checkout(P p, string[] a)
    {
        var i = Array.IndexOf(a, "--path");
        var ordner = i >= 0 && i + 1 < a.Length ? a[i + 1] : p.Ordner;
        try { ordner = Path.GetFullPath(ordner, p.Ordner == "" ? Projekt.Haupt : p.Ordner).TrimEnd('\\'); } catch (ArgumentException) { return ""; }
        return (ordner + "\\").StartsWith(Projekt.Haupt + "\\", StringComparison.OrdinalIgnoreCase) ? Projekt.Kurz(ordner) : "";
    }

    static string Starter(P p, Func<P, P?> eltern)
    {
        for (int i = 0; i < 15 && eltern(p) is { } e; i++, p = e)
        {
            if (e.Name.Equals("claude", StringComparison.OrdinalIgnoreCase)) return "Claude";
            if (e.Name == "Leitstand") return "Leitstand";
            if (e.Name == "node" && e.Befehl.Contains("server.") && e.Befehl.Contains("playback")) return "Playback Editor";
            if (e.Name == "node" && e.Befehl.Contains("server.") && e.Befehl.Contains("animation")) return "Katalog";
        }
        return "";
    }

    static string Dauer(DateTime z)
    {
        var d = DateTime.Now - z;
        return d.TotalMinutes < 1 ? $"{d.Seconds} s" : d.TotalHours < 1 ? $"{(int)d.TotalMinutes} min {d.Seconds:00} s" : $"{(int)d.TotalHours} h {d.Minutes:00} min";
    }
}
