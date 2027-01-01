using System.Windows;

namespace Leitstand;

public partial class App : Application
{
    static Mutex? einmal;

    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        // Zweiter Start holt nur das offene Fenster nach vorne
        var zeigen = new EventWaitHandle(false, EventResetMode.AutoReset, "WakeportLeitstand.Zeigen");
        einmal = new Mutex(true, "WakeportLeitstand", out var erster);
        if (!erster) { zeigen.Set(); Shutdown(); return; }
        DispatcherUnhandledException += (_, x) =>
        {
            try { File.AppendAllText(Path.Combine(Daten.Ordner, "fehler.log"), $"{DateTime.Now}  {x.Exception}\n\n"); } catch { }
            x.Handled = true;
        };
        Daten.Lade();
        if (!await Projekt.Finde())
        {
            MessageBox.Show("Der Leitstand liegt nicht in einem WakeTheHack-Checkout.\nBitte mit tools/leitstand/bauen.ps1 einrichten.", "Wakeport Leitstand");
            Shutdown();
            return;
        }
        var f = new Fenster();
        if (!e.Args.Contains("--tray")) f.Show();
        _ = Task.Run(() => { while (zeigen.WaitOne()) Dispatcher.Invoke(f.Zeige); });
        await f.Beginne();
    }
}
