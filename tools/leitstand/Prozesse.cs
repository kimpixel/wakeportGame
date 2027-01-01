using System.Diagnostics;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;

namespace Leitstand;

/// Was Windows über Ports und fremde Prozesse weiß.
static class Native
{
    [DllImport("iphlpapi.dll")] static extern int GetExtendedTcpTable(IntPtr t, ref int size, bool sort, int af, int klasse, int res);
    [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr p, int klasse, ref Basis b, int size, out int len);
    [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr p, IntPtr adr, byte[] buf, nint size, out nint len);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int rechte, bool erben, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    [StructLayout(LayoutKind.Sequential)]
    struct Basis { public IntPtr Exit, Peb, Affinity, Prio, Pid, Eltern; }

    /// Port -> Prozess-Nummer für alles, was lauscht (IPv4 und IPv6)
    public static Dictionary<int, int> Lauscher()
    {
        var r = new Dictionary<int, int>();
        foreach (var (af, zeile, portAb, pidAb) in new[] { (2, 24, 8, 20), (23, 56, 20, 52) })
        {
            int size = 0;
            GetExtendedTcpTable(0, ref size, false, af, 3, 0);
            size += 4096;                       // zwischen den Aufrufen können Verbindungen dazukommen
            var t = Marshal.AllocHGlobal(size);
            try
            {
                if (GetExtendedTcpTable(t, ref size, false, af, 3, 0) != 0) continue;
                for (int i = 0, n = Marshal.ReadInt32(t); i < n; i++)
                {
                    var z = t + 4 + i * zeile;
                    r.TryAdd((ushort)IPAddress.NetworkToHostOrder((short)Marshal.ReadInt32(z, portAb)), Marshal.ReadInt32(z, pidAb));
                }
            }
            finally { Marshal.FreeHGlobal(t); }
        }
        return r;
    }

    /// Eltern-Prozess, Arbeitsordner und Befehlszeile (leer, wenn nicht lesbar)
    public static (int eltern, string ordner, string befehl) Info(int pid)
    {
        var h = OpenProcess(0x410, false, pid);     // Abfragen + Speicher lesen
        if (h == 0) return (0, "", "");
        try
        {
            var b = new Basis();
            if (NtQueryInformationProcess(h, 0, ref b, Marshal.SizeOf<Basis>(), out _) != 0) return (0, "", "");
            byte[]? Lies(IntPtr a, int n) { var p = new byte[n]; return ReadProcessMemory(h, a, p, n, out var l) && l == n ? p : null; }
            if (Lies(b.Peb + 0x20, 8) is not { } pp) return ((int)b.Eltern, "", "");
            string Text(int ab) => Lies((IntPtr)BitConverter.ToInt64(pp) + ab, 16) is { } us
                && Lies((IntPtr)BitConverter.ToInt64(us, 8), BitConverter.ToUInt16(us)) is { } t ? Encoding.Unicode.GetString(t) : "";
            return ((int)b.Eltern, Text(0x38).TrimEnd('\\'), Text(0x70));
        }
        finally { CloseHandle(h); }
    }

    public static bool StammtVon(int pid, int ahn)
    {
        for (int i = 0; i < 8 && pid > 4; i++, pid = Info(pid).eltern) if (pid == ahn) return true;
        return false;
    }
}

/// Ein gestarteter Befehl. Er schreibt selbst in seine Log-Datei und hängt nicht am Leitstand: der darf beendet oder neu gestartet
/// werden und findet den Lauf über Prozess-Nummer und Startzeit wieder.
public class Lauf
{
    public int Pid { get; set; }
    public DateTime Start { get; set; }
    public string Ordner { get; set; } = "";

    public Process? Prozess()
    {
        try
        {
            var p = Process.GetProcessById(Pid);
            if (!p.HasExited && Math.Abs((p.StartTime - Start).TotalSeconds) < 1) return p;
        }
        catch { /* gibt es nicht mehr */ }
        return null;
    }

    public static string LogDatei(string name) => Path.Combine(Daten.Logs, name + ".log");

    public static Lauf Starte(string name, string ordner, string befehl, Action<int>? ende = null)
    {
        var log = LogDatei(name);
        if (File.Exists(log)) File.Copy(log, Path.Combine(Daten.Logs, "vorher", name + ".log"), true);
        File.WriteAllText(log, $"--- {DateTime.Now:dd.MM. HH:mm:ss}  {ordner}\n--- {befehl}\n");
        var p = Process.Start(new ProcessStartInfo("cmd.exe", $"/d /s /c \"{befehl} >> \"{log}\" 2>&1 < nul\"")
        { WorkingDirectory = ordner, CreateNoWindow = true, UseShellExecute = false })!;
        var lauf = new Lauf { Pid = p.Id, Start = p.StartTime, Ordner = ordner };
        p.EnableRaisingEvents = true;
        p.Exited += (_, _) =>
        {
            var code = p.ExitCode;
            try { File.AppendAllText(log, $"--- {DateTime.Now:HH:mm:ss}  beendet, Exit-Code {code}\n"); } catch { /* Log schon neu belegt */ }
            ende?.Invoke(code);
        };
        return lauf;
    }

    /// Ganze Prozesskette beenden. Erst alle Nachkommen sammeln, dann beenden: Process.Kill(true) sucht sie erst unterwegs und verliert
    /// bei npm (cmd > node > cmd > node > workerd) Enkel, deren Eltern schon weg sind.
    public static async Task Beende(int pid)
    {
        var alle = new List<(Process p, int eltern, DateTime start)>();
        foreach (var p in Process.GetProcesses())
            try { alle.Add((p, Native.Info(p.Id).eltern, p.StartTime)); } catch { /* Systemprozess oder schon weg */ }
        var weg = alle.Where(a => a.p.Id == pid).ToList();
        for (int i = 0; i < weg.Count; i++)
            weg.AddRange(alle.Where(a => a.eltern == weg[i].p.Id && a.start >= weg[i].start && !weg.Contains(a)).ToList());
        foreach (var a in weg) try { a.p.Kill(); } catch { /* schon weg */ }
        using var frist = new CancellationTokenSource(5000);
        foreach (var a in weg) try { await a.p.WaitForExitAsync(frist.Token); } catch { /* schon weg oder Frist um */ }
        foreach (var a in alle) a.p.Dispose();
    }

    public static string Q(string s) => s.Contains(' ') ? $"\"{s}\"" : s;
}
