using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Leitstand;

/// Bild oder Video eines Laufs, wie tools/mitschrift.js es notiert. Anzahl > 1: Einzelbilder eines Films, Datei ist das neueste
public record Angabe(string Datei, string Kopie, bool Video, bool Eingang, long Groesse, long Zeit, int Anzahl);

/// Ein Vorschaubild in der Karte; geladen wird erst, wenn es gezeigt wird
public class Medium(Angabe a) : INotifyPropertyChanged
{
    const int BREITE = 480;
    public event PropertyChangedEventHandler? PropertyChanged;
    ImageSource? bild;
    bool geladen;

    /// Die Kopie gehört sicher zu diesem Lauf, das Original ist oft schon vom nächsten
    public string Datei => a.Kopie != "" && File.Exists(a.Kopie) ? a.Kopie : a.Datei;
    public string Name => a.Anzahl > 1 ? $"Bild {a.Anzahl}" : Path.GetFileName(a.Datei);
    public string Hilfe => $"{(a.Eingang ? "Eingang" : "Ergebnis")}: {a.Datei}\n{(a.Groesse < 1e6 ? $"{a.Groesse / 1e3:0} KB" : $"{a.Groesse / 1e6:0.0} MB")}, {Mitschrift.Zeit(a.Zeit):HH:mm:ss}";
    public string Marke => a.Video ? "\uE768" : a.Eingang ? "\uE896" : "";
    public Visibility MarkeDa => Marke == "" ? Visibility.Collapsed : Visibility.Visible;
    public ImageSource? Bild { get { if (!geladen) { geladen = true; _ = Lade(); } return bild; } }

    async Task Lade()
    {
        var (datei, video) = (Datei, a.Video);
        bild = await Task.Run(() => video ? Explorer(datei) : Lies(datei) ?? Explorer(datei));
        PropertyChanged?.Invoke(this, new(nameof(Bild)));
    }

    static ImageSource? Lies(string datei)
    {
        try
        {
            using var f = new FileStream(datei, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            var b = new BitmapImage();
            b.BeginInit();
            (b.CacheOption, b.DecodePixelWidth, b.StreamSource) = (BitmapCacheOption.OnLoad, BREITE, f);
            b.EndInit();
            b.Freeze();
            return b;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or NotSupportedException or FileFormatException or ArgumentException) { return null; }
    }

    // Videos: das Vorschaubild, das auch der Explorer zeigt
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IBildGeber { [PreserveSig] int GetImage(Groesse g, int art, out IntPtr bild); }
    [StructLayout(LayoutKind.Sequential)] struct Groesse { public int B, H; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHCreateItemFromParsingName(string pfad, IntPtr kontext, in Guid art, [MarshalAs(UnmanagedType.Interface)] out IBildGeber? geber);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);

    static ImageSource? Explorer(string datei)
    {
        if (!File.Exists(datei) || SHCreateItemFromParsingName(Path.GetFullPath(datei), 0, typeof(IBildGeber).GUID, out var g) != 0 || g == null) return null;
        if (g.GetImage(new() { B = BREITE, H = BREITE }, 0, out var h) != 0) return null;
        try { var b = Imaging.CreateBitmapSourceFromHBitmap(h, 0, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); b.Freeze(); return b; }
        finally { DeleteObject(h); Marshal.ReleaseComObject(g); }
    }

    /// Läufe ohne Mitschrift: wenigstens das Bild oder Video, das im Aufruf steht
    public static List<Angabe> AusBefehl(string[] a, string ordner, DateTime start)
    {
        var r = new List<Angabe>();
        for (int i = 0; i < a.Length; i++)
        {
            var p = a[i].StartsWith("--shot=") ? a[i][7..] : i > 0 && a[i - 1] == "--write-movie" ? a[i] : "";
            if (p == "") continue;
            try
            {
                var f = new FileInfo(Path.GetFullPath(p, ordner));
                if (f.Exists && f.Length > 0 && f.LastWriteTime >= start) r.Add(new(f.FullName, "", a[i][0] != '-', false, f.Length, new DateTimeOffset(f.LastWriteTime).ToUnixTimeMilliseconds(), 1));
            }
            catch (Exception e) when (e is ArgumentException or IOException or NotSupportedException) { /* kein Pfad */ }
        }
        return r;
    }
}
