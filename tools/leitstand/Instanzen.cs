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
    public (string[] worte, string ordner) Aufruf { get; set; } = ([], "");
    /// Prozess-Nummern der Eltern: daran hängt eine Mitschrift, die die eigene Nummer nicht kennt
    public List<int> Ahnen { get; set; } = [];
    public string Id { get; set; } = "";                  // Mitschrift, leer = keine
    public string Log { get; set; } = "";
    public bool Fertig { get; set; }
    public bool Gut { get; set; } = true;
    public DateTime Ende { get; set; }
    public string Ergebnis { get; set; } = "";
    public string Letzte { get; set; } = "";
    List<Angabe> angaben = [];
    public List<Medium> Medien { get; private set; } = [];
    public void SetzeMedien(List<Angabe>? neu)
    {
        if (neu == null || neu.SequenceEqual(angaben)) return;
        (angaben, Medien) = (neu, [.. neu.Select(a => new Medium(a))]);
        PropertyChanged?.Invoke(this, new(nameof(Medien)));
    }
    public bool Offen { get; set; }
    public string Ausgabe { get; private set; } = "";
    public Brush Farbe => (Brush)Application.Current.Resources[Fertig ? Gut ? "Grau" : "Rot" : Wartet ? "Gelb" : "Gruen"];
    public Visibility LetzteDa => Letzte == "" || Offen ? Visibility.Collapsed : Visibility.Visible;
    public Visibility AusgabeDa => Offen && Log != "" ? Visibility.Visible : Visibility.Collapsed;
    public Visibility HinweisDa => Offen && Log == "" ? Visibility.Visible : Visibility.Collapsed;
    public string KnopfName => "Ausgabe zeigen: " + Titel;
    public string Pfeil => Offen ? "\uE70D" : "\uE76C";

    string gezeigt = "";
    public void Auffrischen() { if (gezeigt != Zeile) { gezeigt = Zeile; PropertyChanged?.Invoke(this, new("")); } }

    public void Klappe() { Offen = !Offen; LiesAusgabe(); PropertyChanged?.Invoke(this, new("")); }

    public void LiesAusgabe()
    {
        if (!Offen || Log == "") return;
        var t = Mitschrift.Text(Log, 300_000);
        if (t == "") t = Fertig ? "Keine Ausgabe." : "Noch keine Ausgabe …";
        if (t == Ausgabe) return;
        Ausgabe = t;
        PropertyChanged?.Invoke(this, new(nameof(Ausgabe)));
    }
    public Visibility DetailDa => Detail == "" ? Visibility.Collapsed : Visibility.Visible;

    public void Uebernimm(Instanz n)
    {
        SetzeMedien(n.angaben);
        if ((n.Titel, n.Detail, n.Zeile, n.Wartet, n.Id, n.Log, n.Letzte) == (Titel, Detail, Zeile, Wartet, Id, Log, Letzte)) return;
        (Titel, Detail, Zeile, Wartet, Id, Log, Letzte) = (n.Titel, n.Detail, n.Zeile, n.Wartet, n.Id, n.Log, n.Letzte);
        PropertyChanged?.Invoke(this, new(""));
    }
}

static partial class Instanzen
{
    record P(int Pid, string Name, DateTime Start, int Eltern, string Ordner, string Befehl, TimeSpan Cpu, long Speicher);

    [GeneratedRegex("\"([^\"]*)\"|(\\S+)")] private static partial Regex Worte();
    static string[] Zerlege(string befehl) => [.. Worte().Matches(befehl).Select(m => m.Groups[1].Success ? m.Groups[1].Value : m.Value)];

    static readonly Dictionary<int, (TimeSpan cpu, long zeit)> letzte = [];

    /// Was läuft, und was davon mitgeschrieben und schon fertig ist (neueste zuerst)
    public static (List<Instanz> laufend, List<Instanz> fertig) Lies()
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
            if (!art.wartet) i.Aufruf = (a, p.Ordner);
            for (var v = Eltern(p); v != null && i.Ahnen.Count < 15; v = Eltern(v)) i.Ahnen.Add(v.Pid);
            var jetzt = Stopwatch.GetTimestamp();
            var cpu = letzte.TryGetValue(p.Pid, out var l) && p.Cpu >= l.cpu ? (p.Cpu - l.cpu) / Stopwatch.GetElapsedTime(l.zeit, jetzt) / Environment.ProcessorCount : 0;
            letzte[p.Pid] = (p.Cpu, jetzt);
            i.Zeile = string.Join("  ·  ", new[] { i.Wo, Dauer(p.Start), art.wartet ? "" : $"{p.Speicher / 1e9:0.0} GB", art.wartet ? "" : $"CPU {cpu:P0}", i.Von }.Where(x => x != ""));
            r.Add(i);
        }
        foreach (var weg in letzte.Keys.Where(k => !alle.ContainsKey(k)).ToList()) letzte.Remove(weg);

        var fertig = new List<Instanz>();
        foreach (var m in Mitschrift.Lies())
        {
            bool Lebt(int pid) => pid > 0 && alle.TryGetValue(pid, out var p) && p.Start <= Mitschrift.Zeit(Math.Max(m.Start, m.Beginn)).AddSeconds(2);
            if (m.Ende == 0 && (Lebt(m.Node) || Lebt(m.Pid)))
            {
                var i = m.Wartet ? r.FirstOrDefault(i => i.Wartet && i.Pid == m.Node)
                    : r.FirstOrDefault(i => m.Pid > 0 ? i.StoppPid == m.Pid || i.Pid == m.Pid : !i.Wartet && i.Ahnen.Contains(m.Node));
                // Programme ohne eigene Erkennung (DLSS 5) kennt nur die Mitschrift
                if (i == null && !m.Wartet && Lebt(m.Pid)) r.Add(i = new(m.Pid, alle[m.Pid].Start)
                    { Titel = m.Programm, StoppPid = m.Pid, Beendbar = true, Befehl = m.Befehl, Wo = Ort(m.Ordner), Zeile = $"{Ort(m.Ordner)}  ·  {Dauer(alle[m.Pid].Start)}" });
                if (i != null && i.Id == "") { (i.Id, i.Log, i.Letzte) = (m.Id, m.Log, Mitschrift.LetzteZeile(m.Log)); i.SetzeMedien(m.Medien); }
            }
            else fertig.Add(Beendet(m));
        }
        return ([.. r.OrderBy(i => i.Start)], fertig);
    }

    static readonly Dictionary<string, Instanz> beendet = [];

    static Instanz Beendet(Mitschrift m)
    {
        if (!beendet.TryGetValue(m.Id, out var i))
        {
            var von = Mitschrift.Zeit(m.Start > 0 ? m.Start : m.Beginn);
            var p = new P(m.Pid, m.Programm.StartsWith("blender") ? "blender" : m.Programm, von, 0, m.Ordner, m.Programm + " " + m.Befehl, default, 0);
            var a = Zerlege(p.Befehl);
            var art = Art(p, a, false);
            var (text, gut) = m.Ergebnis(m.SkriptFehler());
            beendet[m.Id] = i = new(m.Pid, von) { Titel = art?.titel ?? m.Programm, Detail = art?.detail ?? "", Befehl = m.Befehl, Wo = Checkout(p, a), Von = m.Von, Id = m.Id, Log = m.Log, Fertig = true, Gut = gut,
                // ohne Ende: die Session wurde mittendrin beendet, die letzte Ausgabe zählt
                Ende = m.Ende > 0 ? Mitschrift.Zeit(m.Ende) : File.Exists(m.Log) ? File.GetLastWriteTime(m.Log) : von, Ergebnis = m.Start == 0 ? "abgebrochen, bevor ein Platz frei war" : text };
        }
        i.SetzeMedien(m.Medien);
        i.Zeile = ZeileFertig(i);
        return i;
    }

    public static string ZeileFertig(Instanz i) =>
        string.Join("  ·  ", new[] { i.Ergebnis, Projekt.Vor(i.Ende), "lief " + Dauer(i.Start, i.Ende), i.Wo, i.Von }.Where(x => x != ""));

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

    static string Ort(string ordner) => (ordner + "\\").StartsWith(Projekt.Haupt + "\\", StringComparison.OrdinalIgnoreCase) ? Projekt.Kurz(ordner) : "";

    static string Checkout(P p, string[] a)
    {
        var i = Array.IndexOf(a, "--path");
        var ordner = i >= 0 && i + 1 < a.Length ? a[i + 1] : p.Ordner;
        try { ordner = Path.GetFullPath(ordner, p.Ordner == "" ? Projekt.Haupt : p.Ordner).TrimEnd('\\'); } catch (ArgumentException) { return ""; }
        return Ort(ordner);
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

    static string Dauer(DateTime z, DateTime? bis = null)
    {
        var d = (bis ?? DateTime.Now) - z;
        if (d < TimeSpan.Zero) d = default;
        return d.TotalMinutes < 1 ? $"{d.Seconds} s" : d.TotalHours < 1 ? $"{(int)d.TotalMinutes} min {d.Seconds:00} s" : $"{(int)d.TotalHours} h {d.Minutes:00} min";
    }
}
