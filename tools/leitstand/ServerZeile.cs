using System.Net.Http;
using System.ComponentModel;
using System.Windows;
using System.Windows.Media;

namespace Leitstand;

public record Wahl(string Ordner, string Text);

/// Ein Server in der Liste: wählt den Checkout, startet, stoppt und erkennt, ob ihn jemand anderes (eine Claude-Session) gestartet hat
public class ServerZeile(string name) : INotifyPropertyChanged
{
    static readonly Dictionary<string, string> TITEL = new()
    { ["webseite"] = "Webseite", ["animations-katalog"] = "Animations-Katalog", ["playback-editor"] = "Playback Editor", ["rangliste"] = "Rangliste (lokal)" };
    public static readonly string[] REIHE = [.. TITEL.Keys];

    public event PropertyChangedEventHandler? PropertyChanged;
    public event Action<string>? Abgestuerzt;
    enum Z { Aus, Startet, An, Fremd, Tot }
    Z zustand;
    int port, fremdPid;
    bool stoppt;
    List<Checkout> moeglich = [];

    public string Name => name;
    public string Titel => $"{TITEL.GetValueOrDefault(name, name)}  :{port}";
    public string Status { get; private set; } = "aus";
    public string Hinweis { get; private set; } = "";
    public Visibility HinweisDa => Hinweis == "" ? Visibility.Collapsed : Visibility.Visible;
    public List<Wahl> Wahlen { get; private set; } = [];
    public bool Offen => zustand is Z.An or Z.Fremd;
    public bool Eigen => zustand is Z.An or Z.Startet;
    public string Knopf => zustand switch { Z.An or Z.Startet => "Stoppen", Z.Fremd => "Übernehmen", _ => "Starten" };
    public Brush Farbe => (Brush)Application.Current.Resources[zustand switch { Z.An => "Gruen", Z.Startet or Z.Fremd => "Gelb", Z.Tot => "Rot", _ => "Grau" }];
    public string Url => $"http://localhost:{port}";

    public bool Auto
    {
        get => Daten.E.Auto.Contains(name);
        set { Daten.E.Auto.Remove(name); if (value) Daten.E.Auto.Add(name); Daten.Speichere(); }
    }

    public string? Wahl
    {
        get => Daten.E.Ordner.GetValueOrDefault(name, "");
        set
        {
            if (value == null || value == Wahl) return;      // null kommt nur vom Austausch der Liste
            Daten.E.Ordner[name] = value;
            Daten.Speichere();
        }
    }

    Lauf? Lauf => Daten.E.Laeufe.GetValueOrDefault(name);

    // Automatisch = main, sobald es den Server dort gibt, sonst der Checkout mit dem neuesten Commit
    Checkout? Ziel => moeglich.FirstOrDefault(c => c.Ordner == Wahl) ?? moeglich.FirstOrDefault();

    public void Checkouts(List<Checkout> alle)
    {
        moeglich = [.. alle.Where(c => c.Befehle.Any(b => b.Name == name))];
        port = moeglich.FirstOrDefault()?.Befehle.First(b => b.Name == name).Port ?? port;
        var neu = moeglich.Select(c => new Wahl(c.Ordner, $"{c.Name}  ·  {c.Alter}"))
            .Prepend(new Wahl("", "Automatisch: " + (moeglich.FirstOrDefault()?.Name ?? "nirgends vorhanden"))).ToList();
        if (Daten.E.Ordner.TryGetValue(name, out var w) && w != "" && moeglich.All(c => c.Ordner != w)) Daten.E.Ordner[name] = "";   // Worktree aufgeräumt
        if (!neu.SequenceEqual(Wahlen)) Wahlen = neu;
        PropertyChanged?.Invoke(this, new(""));
    }

    public void Pruefe(Dictionary<int, int> lauscher)
    {
        var alt = (zustand, Status, Hinweis);
        var p = Lauf?.Prozess();
        lauscher.TryGetValue(port, out var wer);
        Hinweis = "";
        if (p != null && wer != 0 && Native.StammtVon(wer, p.Id))
        {
            (zustand, Status) = (Z.An, $"läuft seit {Projekt.Vor(Lauf!.Start).Replace("vor ", "").Replace("gerade eben", "eben")}  ·  {Projekt.Kurz(Lauf.Ordner)}");
            if (NeuerCode()) Hinweis = "Server-Code hat sich geändert: neu starten";
            else if (Ziel is { } z && z.Ordner != Lauf.Ordner) Hinweis = "Anderer Checkout gewählt: neu starten";
        }
        else if (p != null) (zustand, Status) = (Z.Startet, wer == 0 ? "startet …" : $"Port {port} ist belegt");
        else if (wer != 0)
        {
            fremdPid = wer;
            var ordner = Native.Info(wer).ordner;
            (zustand, Status) = (Z.Fremd, "von anderer Stelle gestartet" + (ordner == "" ? "" : $"  ·  {Projekt.Kurz(ordner)}"));
            Hinweis = "Gehört z. B. einer Claude-Session und endet mit ihr";
        }
        else if (Lauf != null && !stoppt)
        {
            if (zustand != Z.Tot) Abgestuerzt?.Invoke(TITEL.GetValueOrDefault(name, name));
            (zustand, Status) = (Z.Tot, "unerwartet beendet, siehe Log");
        }
        else (zustand, Status) = (Z.Aus, moeglich.Count == 0 ? "in keinem Checkout vorhanden" : "aus");
        if (alt != (zustand, Status, Hinweis)) PropertyChanged?.Invoke(this, new(""));
    }

    bool NeuerCode()
    {
        var skript = moeglich.FirstOrDefault(c => c.Ordner == Lauf!.Ordner)?.Befehle.First(b => b.Name == name).Skript;
        if (skript == null) return false;
        try { return new FileInfo(Path.Combine(Lauf!.Ordner, skript)).Directory!.EnumerateFiles().Any(f => f.Extension is ".js" or ".mjs" && f.LastWriteTime > Lauf.Start); }
        catch (IOException) { return false; }
    }

    public Task Starte() => Ziel is { } z ? Starte(z) : Task.CompletedTask;

    async Task Starte(Checkout z)
    {
        if (Lauf?.Prozess() != null) return;
        if (Native.Lauscher().TryGetValue(port, out var wer)) { await Lauf.Beende(wer); await Task.Delay(300); }     // Übernehmen
        var b = z.Befehle.First(b => b.Name == name);
        Daten.E.Laeufe[name] = global::Leitstand.Lauf.Starte(name, z.Ordner, b.Zeile(z.Ordner));
        Daten.Speichere();
        Pruefe(Native.Lauscher());
    }

    public async Task Stoppe()
    {
        stoppt = true;
        try
        {
            if (Lauf?.Prozess() is { } p) await global::Leitstand.Lauf.Beende(p.Id);
            Daten.E.Laeufe.Remove(name);
            Daten.Speichere();
        }
        finally { stoppt = false; }
        Pruefe(Native.Lauscher());
    }

    /// Bitte einer Claude-Session (server.js): starten, falls er nicht schon läuft, und die Adresse nennen
    public async Task<Antwort> Beantworte(Bitte b)
    {
        Pruefe(Native.Lauscher());
        if (b.Tu == "stoppen")
        {
            if (zustand == Z.Fremd) return new(2, $"{name} gehört dem Leitstand nicht ({Status}), nicht beendet");
            await Stoppe();
            return new(0, $"{name} ist aus");
        }
        if (moeglich.FirstOrDefault(c => c.Ordner.Equals(b.Ordner, StringComparison.OrdinalIgnoreCase)) is not { } hier) return new(1, $"{name} gibt es in diesem Checkout nicht (.claude/launch.json)");
        // Der Katalog zeigt mit einem Server jeden Checkout (/w/ORDNER/), dafür muss er nicht wechseln
        var katalog = name == "animations-katalog";
        var adresse = katalog ? $"{Url}/w/{(hier.Haupt ? "main" : Path.GetFileName(hier.Ordner))}/" : Url;
        if (zustand is Z.An or Z.Startet or Z.Fremd)
        {
            var wo = Lauf?.Prozess() != null ? Lauf.Ordner : Native.Info(fremdPid).ordner;
            if (wo.Equals(hier.Ordner, StringComparison.OrdinalIgnoreCase) && !b.Wechseln || katalog && await KannAlle()) return new(0, $"{name} läuft: {adresse}");
            if (!b.Wechseln) return new(2, $"{name} läuft schon aus {Projekt.Kurz(wo)}: {Url}\nVon hier starten (beendet ihn dort, vorher den Nutzer fragen): --wechseln");
            if (Lauf?.Prozess() != null) await Stoppe();
        }
        // aus main, sobald er dort jeden Checkout zeigen kann: dann hängt er an keinem Worktree
        await Starte(katalog && moeglich.FirstOrDefault(c => c.Haupt && File.Exists(Path.Combine(c.Ordner, "tools", "animation", "orte.js"))) is { } m ? m : hier);
        for (int i = 0; i < 150 && zustand == Z.Startet; i++) { await Task.Delay(200); Pruefe(Native.Lauscher()); }
        var log = global::Leitstand.Lauf.LogDatei(name);
        return zustand == Z.An ? new(0, $"{name} gestartet: {adresse}") : new(1, $"{name} startet nicht ({Status}), Log: {log}");
    }

    async Task<bool> KannAlle()
    {
        try { return (await Netz.GetAsync($"http://127.0.0.1:{port}/checkouts")).IsSuccessStatusCode; } catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { return false; }
    }
    static readonly HttpClient Netz = new() { Timeout = TimeSpan.FromSeconds(2) };

    public Task Druecke() => Eigen ? Stoppe() : Starte();
    public bool IstFremd => zustand == Z.Fremd;
    public bool Neustart => Lauf != null;
}
