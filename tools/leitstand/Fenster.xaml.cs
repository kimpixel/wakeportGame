using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Diagnostics;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;
using WF = System.Windows.Forms;

namespace Leitstand;

public partial class Fenster : Window
{
    const string SPIEL = "https://kimpixel.github.io/wakeportGame/";
    const string RUN = @"Software\Microsoft\Windows\CurrentVersion\Run", RUN_NAME = "WakeportLeitstand";
    readonly ObservableCollection<ServerZeile> server = [];
    readonly ObservableCollection<Instanz> instanzen = [], beendete = [];
    readonly List<Instanz> ohneMitschrift = [];      // beendet, aber aus einem Checkout ohne tools/mitschrift.js
    readonly WF.NotifyIcon tray = new();
    List<Checkout> checkouts = [];
    string liveUrl = "", logRoh = "";
    long logPos;
    bool beenden, holt, buildLaeuft;
    DateTime liveZeit;
    Action? meldungKlick;

    static Einstellungen E => Daten.E;

    public Fenster()
    {
        InitializeComponent();
        (Width, Height) = (E.B, E.H);
        // gemerkte Stelle nur, wenn der Bildschirm noch da ist
        if (E.X + 100 < SystemParameters.VirtualScreenLeft + SystemParameters.VirtualScreenWidth && E.X + E.B > SystemParameters.VirtualScreenLeft + 100
            && E.Y >= SystemParameters.VirtualScreenTop && E.Y + 60 < SystemParameters.VirtualScreenTop + SystemParameters.VirtualScreenHeight) (Left, Top) = (E.X, E.Y);
        else WindowStartupLocation = WindowStartupLocation.CenterScreen;
        SetzeVorne(E.Vorne);
        Argumente.Text = E.SpielArgumente;
        using (var k = Registry.CurrentUser.OpenSubKey(RUN)) Autostart.IsChecked = k?.GetValue(RUN_NAME) != null;
        ServerListe.ItemsSource = server;
        InstanzListe.ItemsSource = instanzen;
        BeendetListe.ItemsSource = beendete;

        using (var s = Application.GetResourceStream(new Uri("leitstand.ico", UriKind.Relative)).Stream) tray.Icon = new System.Drawing.Icon(s, WF.SystemInformation.SmallIconSize);
        tray.Text = Title;
        tray.Visible = true;
        tray.MouseClick += (_, e) => { if (e.Button == WF.MouseButtons.Left) Zeige(); };
        tray.BalloonTipClicked += (_, _) => { meldungKlick?.Invoke(); meldungKlick = null; };
        tray.ContextMenuStrip = new();
        tray.ContextMenuStrip.Opening += (_, e) => { FuelleMenue(); e.Cancel = false; };
    }

    public async Task Beginne()
    {
        await LadeCheckouts();
        PruefeServer(Native.Lauscher());
        // Was mit dem Leitstand starten soll. Läuft es schon anderswo, bleibt es dort: übernehmen nur von Hand
        foreach (var s in server.Where(s => s.Auto && !s.Eigen && !s.IstFremd)) await s.Starte();
        _ = Anfragen.Lausche(Beantworte);
        Takt(1.5, async () => PruefeServer(await Task.Run(Native.Lauscher)));
        Takt(0.5, () => { if (IsVisible && LogReiter.IsSelected) LiesLog(); return Task.CompletedTask; });
        Takt(2, async () => { if (IsVisible) await PruefeInstanzen(); });
        Takt(0.5, () => { if (IsVisible && LaeuftReiter.IsSelected) foreach (var i in instanzen) i.LiesAusgabe(); return Task.CompletedTask; });
        Takt(4, async () => { if (IsVisible && LaeuftReiter.IsSelected) await PruefeTests(); });
        Takt(20, async () => { if (IsVisible && !holt) await LadeCheckouts(true); });     // Sessions wechseln Branches und legen Worktrees an
        // Web-Build: dauert ca. 3 min, darum öfter nachsehen, solange einer läuft
        Takt(20, async () => { if (!holt && (DateTime.Now - liveZeit).TotalSeconds > (buildLaeuft ? 30 : 120)) await PruefeLive(); });
        Takt(300, HoleStand);
        await HoleStand();
    }

    static void Takt(double sek, Func<Task> tu)
    {
        var laeuft = false;
        new DispatcherTimer(TimeSpan.FromSeconds(sek), DispatcherPriority.Background, async (_, _) =>
        {
            if (laeuft) return;
            laeuft = true;
            try { await tu(); } finally { laeuft = false; }
        }, Application.Current.Dispatcher).Start();
    }

    void Sage(string t) { Meldung.Text = t.Split('\n')[0]; Meldung.ToolTip = t; }

    bool Frage(string t) => MessageBox.Show(this, t, Title, MessageBoxButton.OKCancel, MessageBoxImage.Question) == MessageBoxResult.OK;

    // ---------- Fenster, Infobereich ----------
    public void Zeige()
    {
        Show();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
    }

    void SetzeVorne(bool an)
    {
        Topmost = an;
        Vorne.IsChecked = an;
        E.Vorne = an;
    }

    void VorneKlick(object s, RoutedEventArgs e) { SetzeVorne(Vorne.IsChecked == true); Daten.Speichere(); }

    // Schließen legt den Leitstand nur in den Infobereich
    protected override void OnClosing(CancelEventArgs e)
    {
        var r = RestoreBounds;
        if (!r.IsEmpty) (E.X, E.Y, E.B, E.H) = (r.X, r.Y, r.Width, r.Height);
        if (!beenden)
        {
            e.Cancel = true;
            Hide();
            if (!E.TrayHinweis) meldungKlick = Zeige;
            if (!E.TrayHinweis) tray.ShowBalloonTip(4000, Title, "Läuft im Infobereich weiter. Rechtsklick auf das Symbol zum Beenden.", WF.ToolTipIcon.None);
            E.TrayHinweis = true;
        }
        Daten.Speichere();
        base.OnClosing(e);
    }

    void Schluss()
    {
        beenden = true;
        Close();
        tray.Visible = false;
        Application.Current.Shutdown();
    }

    void FuelleMenue()
    {
        var m = tray.ContextMenuStrip!.Items;
        m.Clear();
        void Dazu(string t, Action a, bool haken = false) => m.Add(new WF.ToolStripMenuItem(t, null, (_, _) => a()) { Checked = haken });
        Dazu("Öffnen", Zeige);
        Dazu("Spiel starten (main)", () => StarteSpiel(Projekt.Haupt, ""));
        Dazu("main aktualisieren", () => MainHolen(this, new()));
        m.Add(new WF.ToolStripSeparator());
        foreach (var s in server) Dazu($"{s.Titel}: {s.Knopf}", async () => await Druecke(s), s.Offen);
        m.Add(new WF.ToolStripSeparator());
        Dazu("Immer im Vordergrund", () => { SetzeVorne(!Topmost); Daten.Speichere(); }, Topmost);
        Dazu("Beenden (Server laufen weiter)", Schluss);
        Dazu("Alle Server stoppen und beenden", async () => { foreach (var s in server.Where(s => s.Eigen)) await s.Stoppe(); Schluss(); });
    }

    void AutostartKlick(object s, RoutedEventArgs e)
    {
        using var k = Registry.CurrentUser.CreateSubKey(RUN);
        if (Autostart.IsChecked == true) k.SetValue(RUN_NAME, $"\"{Environment.ProcessPath}\" --tray"); else k.DeleteValue(RUN_NAME, false);
    }

    // ---------- Server ----------
    static ServerZeile Zeile(object s) => (ServerZeile)((FrameworkElement)s).DataContext;

    void PruefeServer(Dictionary<int, int> lauscher)
    {
        foreach (var s in server) s.Pruefe(lauscher);
        var an = server.Count(s => s.Offen);
        // grüner Punkt am Symbol in der Taskleiste, solange ein Server läuft
        if (an > 0 != (Leiste.Overlay != null))
            Leiste.Overlay = an == 0 ? null : new DrawingImage(new GeometryDrawing((Brush)FindResource("Gruen"), new Pen(Brushes.Black, 1), new EllipseGeometry(new(8, 8), 7, 7)));
        tray.Text = an == 0 ? Title : $"{Title}: {an} Server an";
    }

    async Task Druecke(ServerZeile s)
    {
        if (s.IstFremd && !Frage($"{s.Titel} beenden und selbst neu starten?\nDie Session, die ihn gestartet hat, verliert ihren Server.")) return;
        await s.Druecke();
    }

    async void ServerKnopf(object s, RoutedEventArgs e) => await Druecke(Zeile(s));
    async void ServerNeu(object s, RoutedEventArgs e) { await Zeile(s).Stoppe(); await Zeile(s).Starte(); }
    async Task<Antwort> Beantworte(Bitte b)
    {
        try
        {
            await LadeCheckouts(true);       // vielleicht ist der Worktree ganz neu
            if (b.Tu == "liste") return new(0, string.Join('\n', server.Select(s => $"{s.Name}: {s.Status}{(s.Offen ? "  " + s.Url : "")}")));
            if (server.FirstOrDefault(s => s.Name == b.Name) is not { } z) return new(1, $"Server „{b.Name}“ gibt es nicht. Bekannt: {string.Join(", ", server.Select(s => s.Name))}");
            var a = await z.Beantworte(b);
            Sage($"Claude ({Projekt.Kurz(b.Ordner)}): {a.Text}");
            return a;
        }
        catch (Exception e) { return new(1, "Fehler im Leitstand: " + e.Message); }
    }

    void ServerOeffnen(object s, RoutedEventArgs e) => Oeffne(Zeile(s).Url);
    void ServerLog(object s, RoutedEventArgs e) => ZeigeLog(Zeile(s).Name);

    // ---------- Stand (Git) ----------
    async Task LadeCheckouts(bool nurWennNeu = false)
    {
        var neu = await Projekt.Checkouts();
        // unverändert: Listen stehen lassen, sonst springen sie beim Scrollen und offene Auswahlen klappen zu
        if (nurWennNeu && neu.Select(c => c.Kennung).SequenceEqual(checkouts.Select(c => c.Kennung))) return;
        checkouts = Projekt.Liste = neu;
        var namen = checkouts.SelectMany(c => c.Befehle).Select(b => b.Name).Union(E.Laeufe.Keys).Distinct()
            .OrderBy(n => Array.IndexOf(ServerZeile.REIHE, n) is var i && i < 0 ? 99 : i);
        foreach (var n in namen.Where(n => server.All(s => s.Name != n)))
        {
            var z = new ServerZeile(n);
            z.Abgestuerzt += t => { Melde("Server unerwartet beendet", t, WF.ToolTipIcon.Warning, () => { Zeige(); ZeigeLog(n); }); };
            server.Add(z);
        }
        foreach (var s in server) s.Checkouts(checkouts);

        var wahl = E.SpielOrdner;
        SpielOrdner.ItemsSource = checkouts;
        SpielOrdner.SelectedItem = checkouts.FirstOrDefault(c => c.Ordner == wahl) ?? checkouts.FirstOrDefault();
        SucheGeaendert(this, null);
        if (checkouts.FirstOrDefault(c => c.Haupt) is { } h)
        {
            var offen = await Projekt.Offen(h.Ordner);
            MainStand.Text = h.Stand + (offen > 0 ? $"  ·  {offen} offene Änderungen" : "") + (h.Branch != "main" ? $"  ·  Branch {h.Branch}!" : "");
            MainStand.Foreground = (Brush)FindResource(h.Veraltet ? "Gelb" : "Leise");
        }
    }

    async Task HoleStand()
    {
        if (holt) return;
        holt = true;
        try
        {
            var (c, t) = await Projekt.Fetch();
            if (c != 0) Sage("GitHub nicht erreichbar: " + t);
            await LadeCheckouts();
            await PruefeLive();
        }
        finally { holt = false; }
    }

    async Task PruefeLive()
    {
        var l = await Projekt.Live();
        LiveText.Text = l.Text;
        LiveText.Foreground = (Brush)FindResource(l.Ok switch { true => "Gruen", false => "Rot", _ => l.Laeuft ? "Gelb" : "Leise" });
        (liveUrl, buildLaeuft, liveZeit) = (l.Url, l.Laeuft, DateTime.Now);
        if (l.Fertig is not { } f || f.Id == E.LetzterBuild) return;
        var erster = E.LetzterBuild == 0;
        E.LetzterBuild = f.Id;
        Daten.Speichere();
        if (!erster) Melde(f.Ok ? "Web-Build fertig, in etwa 1 Minute live" : "Web-Build fehlgeschlagen", f.Titel, f.Ok ? WF.ToolTipIcon.Info : WF.ToolTipIcon.Error, () => Oeffne(f.Ok ? SPIEL : f.Url));
    }

    /// Windows-Meldung; anklicken führt dorthin, worum es geht
    void Melde(string titel, string text, WF.ToolTipIcon art, Action klick)
    {
        meldungKlick = klick;
        tray.ShowBalloonTip(8000, titel, text, art);
        Sage($"{titel}: {text}");
    }

    void AufraeumenKlick(object s, RoutedEventArgs e)
    {
        new Aufraeumen { Owner = this, Topmost = Topmost }.ShowDialog();
        _ = LadeCheckouts();
    }

    async void StandNeu(object s, RoutedEventArgs e) { Sage("Hole Stand …"); await HoleStand(); Sage($"Stand von {DateTime.Now:HH:mm}"); }
    void SucheGeaendert(object s, TextChangedEventArgs? e) =>
        Worktrees.ItemsSource = checkouts.Where(c => !c.Haupt && (c.Branch + Path.GetFileName(c.Ordner)).Contains(Suche.Text.Trim(), StringComparison.OrdinalIgnoreCase)).ToList();

    async void MainHolen(object s, RoutedEventArgs e) => await Hole(Projekt.Haupt, "main");

    async void WtHolen(object s, RoutedEventArgs e)
    {
        var c = (Checkout)((FrameworkElement)s).DataContext;
        var offen = await Projekt.Offen(c.Ordner);
        if (offen > 0 && !Frage($"{c.Name} hat {offen} offene Änderungen, dort arbeitet vielleicht gerade eine Session.\n\nTrotzdem origin/main hineinmergen? Die offenen Änderungen bleiben erhalten.")) return;
        await Hole(c.Ordner, c.Name);
    }

    async Task Hole(string ordner, string name)
    {
        IsEnabled = false;
        Sage($"{name}: hole origin/main …");
        try
        {
            var (ok, text) = await Projekt.Aktualisiere(ordner);
            File.AppendAllText(Lauf.LogDatei("git"), $"--- {DateTime.Now:dd.MM. HH:mm:ss}  {name}\n{text}\n");
            Sage($"{name}: {text}");
            if (!ok) MessageBox.Show(this, text, name, MessageBoxButton.OK, MessageBoxImage.Warning);
            await LadeCheckouts();
        }
        finally { IsEnabled = true; }
    }

    void WtSpiel(object s, RoutedEventArgs e) => StarteSpiel(((Checkout)((FrameworkElement)s).DataContext).Ordner, "");
    void WtOrdner(object s, RoutedEventArgs e) => Oeffne(((Checkout)((FrameworkElement)s).DataContext).Ordner);

    // ---------- Spiel ----------
    string Gewaehlt => (SpielOrdner.SelectedItem as Checkout)?.Ordner ?? Projekt.Haupt;

    void SpielOrdnerGewaehlt(object s, SelectionChangedEventArgs e) { if (SpielOrdner.SelectedItem is Checkout c) E.SpielOrdner = c.Ordner; }
    void ArgumenteGeaendert(object s, RoutedEventArgs e) { E.SpielArgumente = Argumente.Text.Trim(); Daten.Speichere(); }

    /// Freier Log-Name: mehrere Spiele dürfen gleichzeitig laufen
    static string Freier(string name)
    {
        for (int i = 1; ; i++)
        {
            var n = i == 1 ? name : $"{name} {i}";
            if (E.Auftraege.GetValueOrDefault(n)?.Prozess() == null) return n;
        }
    }

    void Fuehre(string name, string ordner, string? befehl, Action<int>? ende = null)
    {
        if (befehl == null) { Sage("Godot-Version für diesen Checkout fehlt im Haupt-Checkout"); return; }
        var n = Freier(name);
        E.Auftraege[n] = Lauf.Starte(n, ordner, befehl, c => Dispatcher.BeginInvoke(() => { E.Auftraege.Remove(n); ende?.Invoke(c); }));
        Daten.Speichere();
        Sage($"{n} startet: {Projekt.Kurz(ordner)}");
    }

    void StarteSpiel(string ordner, string args) => Fuehre("spiel", ordner, Projekt.SpielBefehl(ordner, args), c => { if (c != 0) Sage($"Spiel beendet mit Code {c}, siehe Log"); });

    void SpielKlick(object s, RoutedEventArgs e)
    {
        var fest = (string)((Button)s).Tag;
        var eigene = Argumente.Text.Trim();
        // eigene Argumente gehören zum Spiel, also hinter das „--“
        if (eigene != "" && !eigene.Split(' ').Contains("--")) eigene = (fest.Contains("-- ") ? "" : "-- ") + eigene;
        StarteSpiel(Gewaehlt, $"{fest} {eigene}".Trim());
    }

    void EditorKlick(object s, RoutedEventArgs e) => Fuehre("editor", Gewaehlt, Projekt.EditorBefehl(Gewaehlt));

    void RauchtestKlick(object s, RoutedEventArgs e)
    {
        Fuehre("rauchtest", Gewaehlt, Projekt.SpielBefehl(Gewaehlt, "--headless --fixed-fps 120 -- --autotest --quit=30"), c =>
        {
            var fehler = File.ReadLines(Lauf.LogDatei("rauchtest")).Count(z => z.Contains("SCRIPT ERROR") || z.Contains("Parse Error"));
            Sage(c == 0 && fehler == 0 ? "Rauchtest in Ordnung" : $"Rauchtest: Code {c}, {fehler} Skript-Fehler");
        });
        ZeigeLog("rauchtest");
    }

    void TerminalKlick(object s, RoutedEventArgs e) => Process.Start(new ProcessStartInfo("powershell.exe", "-NoLogo") { WorkingDirectory = Gewaehlt, UseShellExecute = true });

    void SichernKlick(object s, RoutedEventArgs e)
    {
        if (!Frage("Blender-Master, Modelle und Fotos ins private Repo wakeport-quellen sichern und hochladen?\nVorher in Blender mit Strg+S speichern.")) return;
        Fuehre("sicherung", Projekt.Haupt, "powershell -NoProfile -ExecutionPolicy Bypass -File tools\\sicherung.ps1 \"Leitstand\"", c => Sage(c == 0 ? "Quellen gesichert" : $"Sicherung: Code {c}, siehe Log"));
        ZeigeLog("sicherung");
    }

    async Task PruefeTests()
    {
        var (c, t) = await Projekt.Rufe("node", Projekt.Haupt, "tools/godot.js", "--status");
        Tests.Text = c != 0 ? "Testplätze nicht abrufbar: " + t.Split('\n')[0] : "Testplätze:  " + string.Join("  ·  ",
            Regex.Matches(t, @"^(\w+): (\d+) von (\d+)", RegexOptions.Multiline).Select(m => $"{m.Groups[1].Value switch { "headless" => "ohne Fenster", "fenster" => "mit Fenster", _ => "Import" }} {m.Groups[2]}/{m.Groups[3]}"));
    }

    // ---------- Was gerade läuft ----------
    async Task PruefeInstanzen()
    {
        var (neu, fertig) = await Task.Run(Instanzen.Lies);
        // Zeilen behalten statt neu anlegen, sonst springt die Liste und Klicks gehen verloren
        for (int i = instanzen.Count - 1; i >= 0; i--)
        {
            var w = instanzen[i];
            if (neu.Any(n => n.Pid == w.Pid && n.Start == w.Start)) continue;
            instanzen.RemoveAt(i);
            // aufgeklappt bleibt aufgeklappt, auch wenn er jetzt fertig ist oder nach dem Warten wirklich läuft (dann als neuer Prozess)
            if (w.Offen && w.Id != "" && neu.Concat(fertig).FirstOrDefault(f => f.Id == w.Id) is { Offen: false } f) f.Klappe();
            if (w.Id != "" || w.Wartet) continue;
            (w.Fertig, w.Beendbar, w.Ende, w.Ergebnis) = (true, false, DateTime.Now, "beendet");
            if (w.Aufruf.ordner != "") w.SetzeMedien(Medium.AusBefehl(w.Aufruf.worte, w.Aufruf.ordner, w.Start));
            ohneMitschrift.Add(w);
        }
        ZeigeBeendete(fertig);
        foreach (var n in neu) if (instanzen.FirstOrDefault(i => i.Pid == n.Pid) is { } da) da.Uebernimm(n); else instanzen.Add(n);
        LaeuftReiter.Header = neu.Count == 0 ? "Läuft" : $"Läuft ({neu.Count})";
        NichtsLaeuft.Visibility = neu.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    void ZeigeBeendete(List<Instanz> fertig)
    {
        foreach (var w in ohneMitschrift) w.Zeile = Instanzen.ZeileFertig(w);
        ohneMitschrift.RemoveAll(w => DateTime.Now - w.Ende > TimeSpan.FromDays(1));
        var soll = fertig.Concat(ohneMitschrift).OrderByDescending(i => i.Ende).Take(40).ToList();
        for (int i = beendete.Count - 1; i >= 0; i--) if (!soll.Contains(beendete[i])) beendete.RemoveAt(i);
        for (int i = 0; i < soll.Count; i++)
        {
            var da = beendete.IndexOf(soll[i]);
            if (da < 0) beendete.Insert(i, soll[i]); else if (da != i) beendete.Move(da, i);
            soll[i].Auffrischen();
        }
        BeendetKopf.Visibility = soll.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    void LaufKlappen(object s, RoutedEventArgs e) { e.Handled = true; ((Instanz)((FrameworkElement)s).DataContext).Klappe(); }
    void MediumOeffnen(object s, RoutedEventArgs e) => Oeffne(((Medium)((FrameworkElement)s).DataContext).Datei);
    void LaufDatei(object s, RoutedEventArgs e) => Oeffne(((Instanz)((FrameworkElement)s).DataContext).Log);

    async void BeendetLeeren(object s, RoutedEventArgs e)
    {
        ohneMitschrift.Clear();
        foreach (var i in beendete.Where(i => i.Id != "")) Mitschrift.Loesche(i.Id);
        await PruefeInstanzen();
    }

    async void InstanzBeenden(object s, RoutedEventArgs e)
    {
        var i = (Instanz)((FrameworkElement)s).DataContext;
        if (!Frage($"{i.Titel} beenden?\n{i.Detail}\n{i.Zeile}" + (i.Von == "Claude" ? "\n\nEine Claude-Session wartet vermutlich auf das Ergebnis." : ""))) return;
        // inzwischen kann er fertig und die Nummer neu vergeben sein
        if (instanzen.Contains(i)) await Lauf.Beende(i.StoppPid);
        await PruefeInstanzen();
    }

    void LinkKlick(object s, RoutedEventArgs e) => Oeffne((string)((Button)s).Tag);
    void LiveKlick(object s, MouseButtonEventArgs e) { if (liveUrl != "") Oeffne(liveUrl); }

    void Oeffne(string was)
    {
        try { Process.Start(new ProcessStartInfo(was.StartsWith("http") ? was : Path.GetFullPath(Path.Combine(Projekt.Haupt, was))) { UseShellExecute = true }); }
        catch (Win32Exception e) { Sage($"{was}: {e.Message}"); }
    }

    // ---------- Log ----------
    void ZeigeLog(string name)
    {
        FuelleLogs(name);
        LogReiter.IsSelected = true;
    }

    void FuelleLogs(string? wahl = null)
    {
        wahl ??= LogWahl.SelectedItem as string;
        var alle = Directory.GetFiles(Daten.Logs, "*.log").Select(f => Path.GetFileNameWithoutExtension(f)!).Union(server.Select(s => s.Name)).Order().ToList();
        if (!alle.SequenceEqual(LogWahl.ItemsSource as List<string> ?? [])) LogWahl.ItemsSource = alle;
        LogWahl.SelectedItem = wahl != null && alle.Contains(wahl) ? wahl : alle.FirstOrDefault();
    }

    void ReiterGewechselt(object s, SelectionChangedEventArgs e)
    {
        if (e.Source != Reiter) return;
        if (LogReiter.IsSelected) FuelleLogs();
        if (LaeuftReiter.IsSelected) _ = PruefeTests();
    }

    void LogGewaehlt(object s, SelectionChangedEventArgs e) { (logPos, logRoh, LogText.Text) = (0, "", ""); LiesLog(); }
    void LogFilterGeaendert(object s, TextChangedEventArgs e) => ZeigeText();

    void LiesLog()
    {
        if (LogWahl.SelectedItem is not string name) return;
        try
        {
            using var f = new FileStream(Lauf.LogDatei(name), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            if (f.Length == logPos) return;
            if (f.Length < logPos) (logPos, logRoh) = (0, "");                    // neu gestartet
            f.Position = Math.Max(logPos, f.Length - 300_000);
            using var l = new StreamReader(f);
            logRoh += Regex.Replace(l.ReadToEnd(), "\x1b\\[[0-9;?]*[A-Za-z]", "");  // Farbcodes
            logPos = f.Position;
            if (logRoh.Length > 400_000) logRoh = logRoh[^300_000..];
            ZeigeText();
        }
        catch (IOException) { /* noch kein Log */ }
    }

    void ZeigeText()
    {
        var unten = LogText.VerticalOffset + LogText.ViewportHeight >= LogText.ExtentHeight - 20;
        var suche = LogFilter.Text.Trim();
        LogText.Text = suche == "" ? logRoh : string.Join('\n', logRoh.Split('\n').Where(z => z.Contains(suche, StringComparison.OrdinalIgnoreCase)));
        if (unten) LogText.ScrollToEnd();
    }

    void LogKopieren(object s, RoutedEventArgs e) { try { Clipboard.SetText(LogText.Text); Sage("Log kopiert"); } catch (System.Runtime.InteropServices.COMException) { Sage("Zwischenablage ist gerade belegt"); } }
    void LogDatei(object s, RoutedEventArgs e) { if (LogWahl.SelectedItem is string n && File.Exists(Lauf.LogDatei(n))) Oeffne(Lauf.LogDatei(n)); }
}
