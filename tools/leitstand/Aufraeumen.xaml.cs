using System.ComponentModel;
using System.Text.RegularExpressions;
using System.Windows;

namespace Leitstand;

/// Ein Worktree mit dem Urteil, ob er weg kann
public class Altlast(Checkout c) : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    public Checkout C => c;
    public string Name => c.Name;
    public bool Gewaehlt { get; set; }
    public bool Moeglich { get; set; }
    public string Grund { get; set; } = "";
    public string Hilfe { get; set; } = c.Ordner;
    public long Bytes { get; private set; }
    public string Groesse => Bytes == 0 ? "" : $"{Bytes / 1e9:0.0} GB";
    public void Setze(long b) { Bytes = b; PropertyChanged?.Invoke(this, new(nameof(Groesse))); }
}

public partial class Aufraeumen : Window
{
    // Von selbst angehakt wird nur, was so lange niemand benutzt hat
    static readonly TimeSpan RUHE = TimeSpan.FromDays(2);
    // Entsteht von selbst wieder; alles andere, was Git ignoriert, wird genannt und nicht von selbst angehakt
    static readonly Regex EGAL = new(@"(^|/)(\.godot|__pycache__|node_modules|\.wrangler|\.idea|bin|obj)/$|\.tmp$|^version\.txt$", RegexOptions.IgnoreCase);
    List<Altlast> alle = [];

    public Aufraeumen() { InitializeComponent(); Loaded += async (_, _) => await Pruefe(); }

    async Task Pruefe()
    {
        Loeschen.IsEnabled = false;
        var cs = (await Projekt.Checkouts()).Where(c => !c.Haupt).ToList();
        var benutzt = await Task.Run(Instanzen.Ordner);
        using var sem = new SemaphoreSlim(6);
        alle = [.. (await Task.WhenAll(cs.Select(async c => { await sem.WaitAsync(); try { return await Urteile(c, benutzt); } finally { sem.Release(); } })))
            .OrderByDescending(a => a.Moeglich).ThenByDescending(a => a.Gewaehlt).ThenBy(a => a.Name)];
        Liste.ItemsSource = alle;
        Zaehle();
        // Größen danach: Hunderttausende Dateien
        foreach (var a in alle.Where(a => a.Moeglich).ToList())
        {
            if (!IsLoaded) return;
            a.Setze(await Task.Run(() => Groesse(a.C.Ordner)));
            Zaehle();
        }
    }

    public static async Task<Altlast> Urteile(Checkout c, List<string> benutzt)
    {
        var a = new Altlast(c);
        Altlast Nein(string grund, string hilfe = "") { a.Grund = grund; if (hilfe != "") a.Hilfe = hilfe; return a; }
        if (c.Branch == "") return Nein("ohne Branch");
        if (c.Gesperrt) return Nein("gesperrt (git worktree lock)");
        if (c.Voraus > 0) return Nein($"{c.Voraus} Commits noch nicht in main");
        if (benutzt.Any(o => (o + "\\").StartsWith(c.Ordner + "\\", StringComparison.OrdinalIgnoreCase))) return Nein("wird gerade benutzt (Session oder Programm offen)");
        // numstat zählt nur echte Änderungen: in alten Worktrees meldet git status Hunderte .import nur wegen der Zeilenenden
        var (dc, diff) = await Projekt.Git(c.Ordner, "diff", "--numstat", "HEAD");
        var (nc, neu) = await Projekt.Git(c.Ordner, "ls-files", "--others", "--exclude-standard");
        var (ic, ignoriert) = await Projekt.Git(c.Ordner, "ls-files", "--others", "--ignored", "--exclude-standard", "--directory");
        if (dc != 0 || nc != 0 || ic != 0) return Nein("nicht prüfbar", diff + neu + ignoriert);
        static string[] Z(string t) => t.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        var offen = Z(diff).Select(z => z.Split('\t')[^1]).Concat(Z(neu).Select(n => n + " (neu)")).ToList();
        if (offen.Count > 0) return Nein($"{offen.Count} Dateien nicht committet", string.Join('\n', offen.Take(25)) + (offen.Count > 25 ? "\n…" : ""));
        var lokal = Z(ignoriert).Where(i => !EGAL.IsMatch(i) && !Leer(Path.Combine(c.Ordner, i))).ToList();
        var katalog = Path.Combine(Projekt.Aufnahmen, Path.GetFileName(c.Ordner));
        if (Directory.Exists(katalog) && !Leer(katalog)) lokal.Add("eigene Katalog-Aufnahmen");
        var zuletzt = Zuletzt(c);
        a.Moeglich = true;
        a.Gewaehlt = lokal.Count == 0 && DateTime.Now - zuletzt > RUHE;
        a.Grund = $"ganz in main  ·  zuletzt benutzt {Projekt.Vor(zuletzt)}" + (lokal.Count > 0 ? $"  ·  nur hier: {string.Join(", ", lokal)}" : "");
        if (lokal.Count > 0) a.Hilfe = "Steht nicht in Git und ginge verloren:\n" + string.Join('\n', lokal);
        return a;
    }

    static bool Leer(string pfad) => Directory.Exists(pfad) && !Directory.EnumerateFiles(pfad, "*", SearchOption.AllDirectories).Any();

    /// Letzte Nachricht einer Claude-Session in diesem Ordner, sonst der letzte Commit
    static DateTime Zuletzt(Checkout c)
    {
        var d = new DirectoryInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "projects", Regex.Replace(c.Ordner, "[^A-Za-z0-9]", "-")));
        var s = d.Exists ? d.EnumerateFiles("*.jsonl").Select(f => f.LastWriteTime).DefaultIfEmpty().Max() : default;
        return s > c.Zeit ? s : c.Zeit;
    }

    static long Groesse(string ordner)
    {
        try { return new DirectoryInfo(ordner).EnumerateFiles("*", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true }).Sum(f => f.Length); }
        catch (IOException) { return 0; }
    }

    void Gezaehlt(object s, RoutedEventArgs e) => Zaehle();

    void Zaehle()
    {
        var w = alle.Where(a => a.Gewaehlt).ToList();
        Loeschen.IsEnabled = w.Count > 0;
        Loeschen.Content = w.Count == 0 ? "Löschen" : $"{w.Count} löschen";
        Meldung.Text = $"{alle.Count(a => a.Moeglich)} von {alle.Count} löschbar, {w.Count} gewählt" + (w.Sum(a => a.Bytes) is > 0 and var b ? $" ({b / 1e9:0.0} GB)" : "");
    }

    async void LoeschenKlick(object s, RoutedEventArgs e)
    {
        var w = alle.Where(a => a.Gewaehlt && a.Moeglich).ToList();
        if (MessageBox.Show(this, $"{w.Count} Worktrees mit ihren lokalen Branches endgültig löschen?\n\n" + string.Join('\n', w.Take(20).Select(a => a.Name)) + (w.Count > 20 ? "\n…" : ""),
            Title, MessageBoxButton.OKCancel, MessageBoxImage.Warning, MessageBoxResult.Cancel) != MessageBoxResult.OK) return;
        IsEnabled = false;
        var schief = new List<string>();
        foreach (var (a, i) in w.Select((a, i) => (a, i)))
        {
            Meldung.Text = $"Lösche {i + 1} von {w.Count}: {a.Name} …";
            var fehler = await Loesche(a.C);
            File.AppendAllText(Lauf.LogDatei("git"), $"--- {DateTime.Now:dd.MM. HH:mm:ss}  Worktree {a.Name}: {(fehler == "" ? "gelöscht" : fehler)}\n");
            if (fehler != "") schief.Add($"{a.Name}: {fehler}");
        }
        IsEnabled = true;
        await Pruefe();
        if (schief.Count > 0) MessageBox.Show(this, string.Join("\n\n", schief), "Nicht gelöscht", MessageBoxButton.OK, MessageBoxImage.Warning);
    }

    /// Direkt vorher alles noch einmal prüfen: seit dem Öffnen der Liste kann eine Session dort angefangen haben
    public static async Task<string> Loesche(Checkout alt)
    {
        var c = (await Projekt.Checkouts()).FirstOrDefault(c => c.Ordner == alt.Ordner);
        if (c == null) return "gibt es nicht mehr";
        if (c.Haupt) return "das ist der Haupt-Checkout";
        var u = await Urteile(c, await Task.Run(Instanzen.Ordner));
        if (!u.Moeglich) return u.Grund;
        // --force nur wegen der Zeilenenden-Meldungen (siehe Urteile), echte Änderungen sind oben ausgeschlossen
        var (rc, rt) = await Projekt.Git(Projekt.Haupt, "worktree", "remove", "--force", c.Ordner);
        if (rc != 0) return rt;
        var katalog = Path.Combine(Projekt.Aufnahmen, Path.GetFileName(c.Ordner));
        if (Directory.Exists(katalog)) Directory.Delete(katalog, true);
        if ((await Projekt.Git(Projekt.Haupt, "merge-base", "--is-ancestor", "refs/heads/" + c.Branch, "refs/remotes/origin/main")).code != 0) return "Ordner gelöscht, Branch behalten";
        var (bc, bt) = await Projekt.Git(Projekt.Haupt, "branch", "-D", c.Branch);
        return bc == 0 ? "" : "Ordner gelöscht, Branch nicht: " + bt;
    }
}
