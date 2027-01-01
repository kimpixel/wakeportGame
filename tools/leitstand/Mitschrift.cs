using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;

namespace Leitstand;

/// Ein Lauf, der über tools/mitschrift.js mitgeschrieben wird: Stand (ID.json) und Ausgabe (ID.log)
public record Mitschrift(string Programm, string Befehl, string Ordner, string Log, int Node, int Pid, string Von, bool Wartet, long Beginn, long Start, long Ende, long? Code, List<Angabe>? Medien)
{
    static readonly JsonSerializerOptions KLEIN = new(JsonSerializerDefaults.Web);
    static readonly Dictionary<string, (DateTime zeit, Mitschrift m)> gelesen = [];
    public string Id { get; private set; } = "";
    public static string Ablage => Path.Combine(Daten.Ordner, "laeufe");

    public static DateTime Zeit(long ms) => DateTimeOffset.FromUnixTimeMilliseconds(ms).LocalDateTime;

    /// Alle mitgeschriebenen Läufe, der neueste zuerst
    public static List<Mitschrift> Lies()
    {
        var da = Directory.Exists(Ablage) ? new DirectoryInfo(Ablage).GetFiles("*.json") : [];
        foreach (var weg in gelesen.Keys.Except(da.Select(f => f.Name)).ToList()) gelesen.Remove(weg);
        foreach (var f in da)
        {
            if (gelesen.TryGetValue(f.Name, out var g) && g.zeit == f.LastWriteTimeUtc) continue;
            try
            {
                using var s = new FileStream(f.FullName, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                if (JsonSerializer.Deserialize<Mitschrift>(s, KLEIN) is { } m) { m.Id = f.Name; gelesen[f.Name] = (f.LastWriteTimeUtc, m); }
            }
            catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { /* wird gerade ersetzt */ }
        }
        return [.. gelesen.Values.Select(g => g.m).OrderByDescending(m => m.Beginn)];
    }

    public static void Loesche(string id)
    {
        var n = Path.GetFileNameWithoutExtension(id);
        try { foreach (var f in Directory.GetFiles(Ablage, n + ".*").Concat(Directory.GetFiles(Ablage, n + "-*"))) File.Delete(f); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* noch offen, wird nach 24 Stunden gelöscht */ }
    }

    /// Das Ende der Ausgabe ohne Farbcodes
    public static string Text(string datei, int hoechstens)
    {
        try
        {
            using var f = new FileStream(datei, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            f.Position = Math.Max(0, f.Length - hoechstens);
            using var l = new StreamReader(f);
            return Regex.Replace(l.ReadToEnd(), "\x1b\\[[0-9;?]*[A-Za-z]", "");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return ""; }
    }

    public static string LetzteZeile(string datei) => Text(datei, 2000).Split('\n').Select(z => z.Trim()).LastOrDefault(z => z != "") ?? "";

    /// Wie es ausging; fehler zählt auch Skript-Fehler, bei denen Godot trotzdem mit 0 endet
    public (string text, bool gut) Ergebnis(int fehler) => Code switch
    {
        0 when fehler == 0 => ("in Ordnung", true),
        0 => ($"{fehler} Skript-Fehler", false),
        3 when Programm == "Godot" => ("main.gd lädt nicht", false),
        124 => ("Zeit überschritten", false),
        null or -1 or 4294967295 => ("abgebrochen", false),
        _ => ($"Exit-Code {Code}", false),
    };

    public int SkriptFehler() => Regex.Count(Text(Log, 20_000_000), "SCRIPT ERROR|Parse Error");
}

/// Ausgabefeld, das unten bleibt, solange man nicht hochscrollt, und eine Markierung beim Weiterschreiben behält
public class Mitlesen : TextBox
{
    public static readonly DependencyProperty InhaltProperty = DependencyProperty.Register(nameof(Inhalt), typeof(string), typeof(Mitlesen), new("", (o, e) => ((Mitlesen)o).Neu((string)e.NewValue)));
    public string Inhalt { get => (string)GetValue(InhaltProperty); set => SetValue(InhaltProperty, value); }

    public Mitlesen() { SetResourceReference(StyleProperty, typeof(TextBox)); Loaded += (_, _) => ScrollToEnd(); }

    void Neu(string t)
    {
        var unten = VerticalOffset + ViewportHeight >= ExtentHeight - 20;
        if (Text != "" && t.StartsWith(Text, StringComparison.Ordinal)) AppendText(t[Text.Length..]); else Text = t;
        if (unten) ScrollToEnd();
    }
}
