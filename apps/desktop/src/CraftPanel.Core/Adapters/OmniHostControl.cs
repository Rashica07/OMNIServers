using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace CraftPanel.Core.Adapters;

/// <summary>
/// The engine's own control channel (Minecraft's Server Management Protocol: JSON-RPC over a WebSocket), open to this
/// computer only and locked with a random key. Unlike the console it answers: a save says whether it worked, and it still
/// works after OMNIServers was closed and opened again. The same as <c>OmniHostControl.swift</c> in the Mac app.
/// </summary>
public static class OmniHostControl
{
    public sealed record Endpoint(int Port, string Secret);

    public sealed class NoAnswerException() : Exception("The server didn't answer.");
    /// <summary>The engine answered, and said no. The message is its own reason.</summary>
    public sealed class RefusedException(string message) : Exception(message);

    public static string NewSecret() => RandomNumberGenerator.GetString("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", 40);

    /// <summary>A port nothing uses right now.</summary>
    public static int? FreePort()
    {
        try
        {
            using var l = new TcpListener(IPAddress.Loopback, 0);
            l.Start();
            return ((IPEndPoint)l.LocalEndpoint).Port;
        }
        catch (SocketException) { return null; }
    }

    public static async Task<bool> IsAliveAsync(Endpoint e)
    {
        try { await CallAsync(e, "minecraft:server/status", null, TimeSpan.FromSeconds(15)); return true; } catch { return false; }
    }

    /// <summary>Returns once the world is written; throws with the engine's reason when it isn't.</summary>
    public static Task SaveAsync(Endpoint e, TimeSpan? timeout = null) => CallAsync(e, "minecraft:server/save", "[true]", timeout ?? TimeSpan.FromSeconds(180));
    // Not used on purpose: `server/stop` never finishes on engine 0.2.2, and nothing in the engine reads
    // what `serversettings/autosave/set` stores (0.2.2 and 0.3.1). Stopping and pausing go another way.

    /// <summary>Does the game port still answer the question a player's server list asks?</summary>
    public static async Task<bool> AnswersPingAsync(int port)
    {
        try
        {
            using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
            using var c = new TcpClient();
            await c.ConnectAsync(IPAddress.Loopback, port, cts.Token);
            var host = "127.0.0.1"u8.ToArray();
            // Handshake (any protocol version, next: status), then the status request.
            byte[] body = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F, (byte)host.Length, .. host, (byte)(port >> 8), (byte)(port & 0xFF), 0x01];
            byte[] bytes = [(byte)body.Length, .. body, 0x01, 0x00];
            var s = c.GetStream();
            await s.WriteAsync(bytes, cts.Token);
            return await s.ReadAsync(new byte[4096], cts.Token) > 0;
        }
        catch { return false; }
    }

    /// <summary>One question and its answer.</summary>
    public static async Task<string> CallAsync(Endpoint e, string method, string? jsonParams, TimeSpan timeout)
    {
        using var cts = new CancellationTokenSource(timeout);
        using var ws = new ClientWebSocket();
        ws.Options.Proxy = null;   // this computer only, never through a proxy
        ws.Options.SetRequestHeader("Authorization", "Bearer " + e.Secret);
        try
        {
            await ws.ConnectAsync(new Uri($"ws://127.0.0.1:{e.Port}/"), cts.Token);
            var request = $"{{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"{method}\"{(jsonParams is null ? "" : ",\"params\":" + jsonParams)}}}";
            await ws.SendAsync(Encoding.UTF8.GetBytes(request), WebSocketMessageType.Text, true, cts.Token);
            var buffer = new byte[16 * 1024];
            while (true)
            {
                using var message = new MemoryStream();
                ValueWebSocketReceiveResult r;
                do
                {
                    r = await ws.ReceiveAsync(buffer.AsMemory(), cts.Token);
                    if (r.MessageType == WebSocketMessageType.Close) throw new NoAnswerException();
                    message.Write(buffer, 0, r.Count);
                } while (!r.EndOfMessage);
                // Notifications ("saving", "saved") arrive on the same line; only our answer has our id.
                var text = Encoding.UTF8.GetString(message.ToArray());
                if (Answer(text, out var refused)) return refused is null ? text : throw new RefusedException(refused);
            }
        }
        catch (Exception x) when (x is not RefusedException and not NoAnswerException) { throw new NoAnswerException(); }
    }

    static bool Answer(string text, out string? refused)
    {
        refused = null;
        try
        {
            using var d = JsonDocument.Parse(text);
            var o = d.RootElement;
            if (o.ValueKind != JsonValueKind.Object || !o.TryGetProperty("id", out var id) || id.ValueKind != JsonValueKind.Number || id.GetInt32() != 1) return false;
            if (o.TryGetProperty("error", out var err) && err.ValueKind == JsonValueKind.Object)
            {
                string? S(string key) => err.TryGetProperty(key, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
                refused = S("data") ?? S("message") ?? "The server refused.";
            }
            return true;
        }
        catch (JsonException) { return false; }
    }
}
