using System.Net;
using System.Net.Sockets;

internal sealed record CheckRequest(string WifiId);
internal static class InternetCheck
{
    internal static async Task<IResult> Run(CheckRequest input)
    {
        using CancellationTokenSource timeout = new(TimeSpan.FromSeconds(15));
        string stage = "DNS";
        string? local = null, remote = null;
        string? adapter = null;
        try
        {
            IPAddress[] ips = await Dns.GetHostAddressesAsync("google.com", AddressFamily.InterNetwork, timeout.Token);
            if (ips.Length == 0) throw new IOException("No IPv4 answer");
            stage = "TCP";
            using SocketsHttpHandler handler = new() {
                UseProxy = false, AllowAutoRedirect = false,
                ConnectCallback = async (_, ct) =>
                {
                    Socket socket = new(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp);
                    try
                    {
                        await socket.ConnectAsync(ips, 443, ct);
                        local = ((IPEndPoint)socket.LocalEndPoint!).Address.ToString();
                        remote = ((IPEndPoint)socket.RemoteEndPoint!).Address.ToString();
                        stage = "TLS/HTTP";
                        return new NetworkStream(socket, ownsSocket:true);
                    }
                    catch { socket.Dispose(); throw; }
                }
            };
            using HttpClient client = new(handler);
            using HttpRequestMessage request = new(HttpMethod.Head, "https://google.com/");
            using HttpResponseMessage response = await client.SendAsync(request, timeout.Token);
            Adapter[] matches = NetworkSnapshot.Read().Where(a => a.Connected &&
                a.Addresses.Any(ip => ip.Split('/')[0] == local)).ToArray();
            adapter = matches.Length == 1 ? matches[0].Name : null;
            bool wifi = matches.Length == 1 && matches[0].Kind == "wifi" && matches[0].Id == input.WifiId;
            int status = (int)response.StatusCode;
            return Results.Ok(new {ok=wifi && status is >=200 and <400, wifi, adapter, local, remote, status});
        }
        catch(Exception ex)
        {
            return Results.Ok(new {ok=false, stage, local, remote, error=ex.GetBaseException().Message});
        }
    }
}
