using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Leitstand;

public class Einstellungen
{
    public bool Vorne { get; set; } = true;
    public double X { get; set; } = double.NaN;
    public double Y { get; set; } = double.NaN;
    public double B { get; set; } = 460;
    public double H { get; set; } = 660;
    public bool TrayHinweis { get; set; }
    public string SpielOrdner { get; set; } = "";
    public string SpielArgumente { get; set; } = "";
    public Dictionary<string, string> Ordner { get; set; } = [];      // Server -> gewählter Checkout, "" = automatisch
    public List<string> Auto { get; set; } = [];                      // Server, die mit dem Leitstand starten
    public Dictionary<string, Lauf> Laeufe { get; set; } = [];        // Server
    public Dictionary<string, Lauf> Auftraege { get; set; } = [];     // Spiel, Editor, Rauchtest, Sicherung
}

/// Einstellungen und Logs liegen neben der App (build/leitstand/daten)
static class Daten
{
    static readonly JsonSerializerOptions Opt = new() { WriteIndented = true, NumberHandling = System.Text.Json.Serialization.JsonNumberHandling.AllowNamedFloatingPointLiterals };
    public static readonly string Ordner = Path.Combine(AppContext.BaseDirectory, "daten"), Logs = Path.Combine(Ordner, "logs");
    static readonly string Datei = Path.Combine(Ordner, "einstellungen.json");
    public static Einstellungen E = new();

    public static void Lade()
    {
        Directory.CreateDirectory(Path.Combine(Logs, "vorher"));
        try { E = JsonSerializer.Deserialize<Einstellungen>(File.ReadAllText(Datei), Opt) ?? new(); } catch { /* erster Start */ }
    }

    public static void Speichere()
    {
        File.WriteAllText(Datei + ".neu", JsonSerializer.Serialize(E, Opt));
        File.Move(Datei + ".neu", Datei, true);
    }
}

/// Ein Eintrag aus .claude/launch.json
public record Startbefehl(string Name, string Programm, string[] Argumente, int Port)
{
    public string? Skript => Argumente.FirstOrDefault(a => a.StartsWith("tools/"));

    /// npm-Server brauchen ihre Pakete; in einem frischen Checkout fehlen sie
    public string Zeile(string ordner)
    {
        var z = string.Join(' ', Argumente.Prepend(Programm).Select(Lauf.Q));
        var i = Array.IndexOf(Argumente, "--prefix");
        if (Programm != "npm" || i < 0 || Directory.Exists(Path.Combine(ordner, Argumente[i + 1], "node_modules"))) return z;
        return $"(npm --prefix {Lauf.Q(Argumente[i + 1])} ci && {z})";
    }
}

public class Checkout
{
    public required string Ordner { get; init; }
    public required string Branch { get; init; }
    public bool Haupt { get; init; }
    public int Zurueck { get; set; }
    public int Voraus { get; set; }
    public DateTime Zeit { get; set; }
    public List<Startbefehl> Befehle { get; set; } = [];
    /// Der Branch, nicht der Ordner: Worktree-Ordner werden für andere Branches weiterbenutzt und heißen dann falsch
    public string Kurz => Branch == "" ? $"ohne Branch ({Path.GetFileName(Ordner)})" : Branch.StartsWith("claude/") ? Branch[7..] : Branch;
    public string Name => Haupt ? $"{Kurz} (Haupt-Checkout)" : Kurz;
    public string Kennung => $"{Ordner}|{Branch}|{Zurueck}|{Voraus}|{Zeit:s}|{string.Join(',', Befehle.Select(b => b.Name + b.Port + b.Zeile(Ordner)))}";
    public string Alter => Projekt.Vor(Zeit);
    public bool Veraltet => Zurueck > 0;
    public string Stand => (Zurueck == 0 ? "aktuell" : $"{Zurueck} zurück") + (Voraus > 0 ? $", {Voraus} eigene" : "") + $"  ·  {Alter}";
}

static class Projekt
{
    public static string Haupt = "";
    public static List<Checkout> Liste = [];        // zuletzt gelesene Checkouts

    /// Zu welchem Checkout ein Ordner gehört. Worktrees liegen im Haupt-Checkout: der längste passende Pfad gewinnt
    public static string Kurz(string ordner) =>
        Liste.Where(c => (ordner + "\\").StartsWith(c.Ordner + "\\", StringComparison.OrdinalIgnoreCase)).MaxBy(c => c.Ordner.Length)?.Kurz ?? Path.GetFileName(ordner);

    /// Haupt-Checkout suchen: vom Ordner der App aufwärts bis project.godot, von dort über Git (geht auch aus einem Worktree)
    public static async Task<bool> Finde()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d != null; d = d.Parent)
        {
            if (!File.Exists(Path.Combine(d.FullName, "project.godot"))) continue;
            var (c, t) = await Git(d.FullName, "rev-parse", "--path-format=absolute", "--git-common-dir");
            if (c != 0) return false;
            Haupt = Path.GetDirectoryName(Path.GetFullPath(t))!;
            return true;
        }
        return false;
    }

    public static async Task<(int code, string text)> Rufe(string exe, string ordner, params string[] args)
    {
        var si = new ProcessStartInfo(exe)
        {
            WorkingDirectory = ordner, CreateNoWindow = true, UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true,
            RedirectStandardInput = true, StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
        };
        si.Environment["GIT_TERMINAL_PROMPT"] = "0";
        foreach (var a in args) si.ArgumentList.Add(a);
        try
        {
            using var p = Process.Start(si)!;
            p.StandardInput.Close();
            Task<string> o = p.StandardOutput.ReadToEndAsync(), f = p.StandardError.ReadToEndAsync();
            await p.WaitForExitAsync();
            return (p.ExitCode, (p.ExitCode == 0 ? await o : await o + await f).Trim());
        }
        catch (System.ComponentModel.Win32Exception e) { return (-1, $"{exe}: {e.Message}"); }
    }

    // ohne optionale Sperren: der Leitstand stört keine Session, die gerade committet
    public static Task<(int code, string text)> Git(string ordner, params string[] args) =>
        Rufe("git", ordner, ["--no-optional-locks", "-c", "core.quotepath=off", .. args]);

    public static async Task<List<Checkout>> Checkouts()
    {
        var (c, t) = await Git(Haupt, "worktree", "list", "--porcelain");
        if (c != 0) return [];
        var (_, refs) = await Git(Haupt, "for-each-ref", "--format=%(refname)|%(ahead-behind:refs/remotes/origin/main)|%(committerdate:unix)", "refs/heads");
        var stand = refs.Split('\n').Select(z => z.Split('|')).Where(z => z.Length == 3).ToDictionary(z => z[0]);
        var r = new List<Checkout>();
        foreach (var block in t.ReplaceLineEndings("\n").Split("\n\n", StringSplitOptions.RemoveEmptyEntries))
        {
            string Feld(string f) => Regex.Match(block, $"^{f} (.+)$", RegexOptions.Multiline).Groups[1].Value;
            var ordner = Path.GetFullPath(Feld("worktree"));
            if (!File.Exists(Path.Combine(ordner, "project.godot"))) continue;
            var k = new Checkout { Ordner = ordner, Branch = Feld("branch").Replace("refs/heads/", ""), Haupt = ordner.Equals(Haupt, StringComparison.OrdinalIgnoreCase) };
            if (stand.TryGetValue(Feld("branch"), out var s))
            {
                var vz = s[1].Split(' ');
                (k.Voraus, k.Zurueck) = (int.Parse(vz[0]), int.Parse(vz[1]));
                k.Zeit = DateTimeOffset.FromUnixTimeSeconds(long.Parse(s[2])).LocalDateTime;
            }
            k.Befehle = Startbefehle(ordner);
            r.Add(k);
        }
        return [.. r.OrderByDescending(k => k.Haupt).ThenByDescending(k => k.Zeit)];
    }

    static List<Startbefehl> Startbefehle(string ordner)
    {
        try
        {
            using var j = JsonDocument.Parse(File.ReadAllText(Path.Combine(ordner, ".claude", "launch.json")));
            return [.. j.RootElement.GetProperty("configurations").EnumerateArray()
                .Where(e => e.TryGetProperty("runtimeExecutable", out _) && e.TryGetProperty("port", out _))
                .Select(e => new Startbefehl(e.GetProperty("name").GetString()!, e.GetProperty("runtimeExecutable").GetString()!,
                    e.TryGetProperty("runtimeArgs", out var a) ? [.. a.EnumerateArray().Select(x => x.GetString()!)] : [], e.GetProperty("port").GetInt32()))
                .Where(b => b.Skript == null || File.Exists(Path.Combine(ordner, b.Skript)))];
        }
        catch { return []; }
    }

    public static async Task<int> Offen(string ordner)
    {
        var (c, t) = await Git(ordner, "status", "--porcelain", "--untracked-files=no");
        return c != 0 || t == "" ? 0 : t.Split('\n').Length;
    }

    public static Task<(int code, string text)> Fetch() => Git(Haupt, "fetch", "-q", "origin");

    /// origin/main hereinholen. Konflikte werden vorher berechnet, ohne den Ordner anzufassen; dann passiert dort nichts.
    public static async Task<(bool ok, string text)> Aktualisiere(string ordner)
    {
        var (fc, ft) = await Fetch();
        if (fc != 0) return (false, "Abholen fehlgeschlagen: " + ft);
        async Task<bool> MergeOffen() => (await Git(ordner, "rev-parse", "-q", "--verify", "MERGE_HEAD")).code == 0;
        if (await MergeOffen()) return (false, "Hier ist schon ein Merge offen. Erst abschließen oder abbrechen.");
        var (zc, zt) = await Git(ordner, "rev-list", "--left-right", "--count", "HEAD...origin/main");
        if (zc != 0) return (false, zt);
        var z = zt.Split('\t').Select(int.Parse).ToArray();
        if (z[1] == 0) return (true, "Schon aktuell.");
        if (z[0] > 0)
        {
            var (mc, mt) = await Git(ordner, "merge-tree", "--write-tree", "--name-only", "--no-messages", "HEAD", "origin/main");
            if (mc == 1) return (false, "Konflikte, nichts geändert. In einer Claude-Session mergen:\n" + string.Join('\n', mt.Split('\n').Skip(1)));
            if (mc != 0) return (false, mt);
        }
        var (c, t) = await Git(ordner, "merge", "--no-edit", "origin/main");
        if (c == 0) return (true, $"{z[1]} Commits geholt.");
        if (await MergeOffen()) await Git(ordner, "merge", "--abort");
        return (false, "Nicht aktualisiert, nichts geändert:\n" + t);
    }

    /// Letzter Web-Build auf GitHub: was gerade öffentlich spielbar ist
    public static async Task<(string text, bool? ok, string url)> Live()
    {
        var (c, t) = await Rufe("gh", Haupt, "run", "list", "--workflow", "web.yml", "--branch", "main", "-L", "1", "--json", "status,conclusion,headSha,updatedAt,displayTitle,url");
        if (c != 0) return ("Web-Build: " + t.Split('\n')[0], null, "");
        using var j = JsonDocument.Parse(t);
        if (j.RootElement.GetArrayLength() == 0) return ("Web-Build: keiner", null, "");
        var e = j.RootElement[0];
        string S(string n) => e.GetProperty(n).GetString() ?? "";
        var fertig = S("status") == "completed";
        var wort = !fertig ? "Web-Build läuft" : S("conclusion") == "success" ? "Live" : "Web-Build fehlgeschlagen";
        return ($"{wort}: {S("displayTitle")}  ({S("headSha")[..7]}, {Vor(e.GetProperty("updatedAt").GetDateTime().ToLocalTime())})", fertig ? S("conclusion") == "success" : null, S("url"));
    }

    static string? Godot(string ordner, bool konsole)
    {
        var v = Regex.Match(File.ReadAllText(Path.Combine(ordner, "project.godot")), "config/features=PackedStringArray\\(\"(\\d+\\.\\d+)\"").Groups[1].Value;
        return Directory.GetFiles(Haupt, $"Godot_v{v}*_win64{(konsole ? "_console" : "")}.exe").OrderDescending().FirstOrDefault();
    }

    /// Spiel starten: über tools/godot.js (importiert bei Bedarf selbst), in älteren Checkouts ohne das Skript direkt
    public static string? SpielBefehl(string ordner, string args)
    {
        if (File.Exists(Path.Combine(ordner, "tools", "godot.js"))) return $"node tools/godot.js {args}".Trim();
        return Godot(ordner, true) is { } g ? $"{Lauf.Q(g)} --path {Lauf.Q(ordner)} {args}".Trim() : null;
    }

    public static string? EditorBefehl(string ordner) => Godot(ordner, true) is { } g ? $"{Lauf.Q(g)} -e --path {Lauf.Q(ordner)}" : null;

    public static string Vor(DateTime z)
    {
        if (z == default) return "";
        var d = DateTime.Now - z;
        return d.TotalMinutes < 1 ? "gerade eben" : d.TotalHours < 1 ? $"vor {(int)d.TotalMinutes} min" : d.TotalDays < 1 ? $"vor {(int)d.TotalHours} h"
            : d.TotalDays < 2 ? "vor 1 Tag" : $"vor {(int)d.TotalDays} Tagen";
    }
}
