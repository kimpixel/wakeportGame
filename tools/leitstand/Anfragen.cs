using System.IO.Pipes;
using System.Text;
using System.Text.Json;

namespace Leitstand;

public record Bitte(string Tu, string Name, string Ordner, bool Wechseln);
public record Antwort(int Code, string Text);

/// Nimmt Bitten von server.js an (Claude-Sessions). Nur derselbe Windows-Nutzer, nur Server aus .claude/launch.json bekannter Checkouts.
static class Anfragen
{
    static readonly JsonSerializerOptions Opt = new(JsonSerializerDefaults.Web);

    public static async Task Lausche(Func<Bitte, Task<Antwort>> tu)
    {
        while (true)
        {
            try
            {
                using var rohr = new NamedPipeServerStream("wakeport-leitstand", PipeDirection.InOut, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
                await rohr.WaitForConnectionAsync();
                using var frist = new CancellationTokenSource(5000);
                using var l = new StreamReader(rohr, Encoding.UTF8, false, 1024, true);
                Antwort a;
                try { a = JsonSerializer.Deserialize<Bitte>(await l.ReadLineAsync(frist.Token) ?? "", Opt) is { } b ? await tu(b) : new(1, "Leere Anfrage"); }
                catch (JsonException) { a = new(1, "Anfrage nicht lesbar"); }
                await rohr.WriteAsync(JsonSerializer.SerializeToUtf8Bytes(a, Opt));
                rohr.WaitForPipeDrain();
            }
            catch (Exception e) when (e is IOException or OperationCanceledException) { await Task.Delay(100); /* Gegenstelle weg */ }
        }
    }
}
