using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

Directory.SetCurrentDirectory(AppContext.BaseDirectory);
WebApplicationBuilder builder = WebApplication.CreateBuilder(args);
builder.WebHost.ConfigureKestrel(options => options.Listen(IPAddress.Loopback, 0));
WebApplication app = builder.Build();
app.Use(async (context, next) =>
{
    string host = $"127.0.0.1:{context.Connection.LocalPort}";
    if (context.Request.Host.Value != host || (context.Request.Method == "POST" && (context.Request.Headers.Origin.ToString() != "http://" + host || !context.Request.HasJsonContentType())))
    {
        context.Response.StatusCode = StatusCodes.Status400BadRequest;
        return;
    }

    context.Response.Headers.CacheControl = "no-store";
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    await next(context);
});
app.UseDefaultFiles();
app.UseStaticFiles();
app.MapGet("/api/adapters", NetworkSnapshot.Read);
app.MapPost("/api/preview", (Profile input) =>
{
    try
    {
        return Results.Ok(RoutePlanner.Build(input, NetworkSnapshot.Read()));
    }
    catch (ArgumentException exception)
    {
        return Results.BadRequest(new { error = exception.Message });
    }
});
app.MapPost("/api/check", InternetCheck.Run);
app.MapPost("/api/apply", (Profile input) => Changes.Run(input));
app.MapPost("/api/undo", () => Changes.Run(null));
if (!args.Contains("--test"))
    app.Lifetime.ApplicationStarted.Register(() => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(app.Urls.Single()){UseShellExecute=true}));
app.Run();

internal static class NetworkSnapshot
{
    public static Adapter[] Read() => NetworkInterface.GetAllNetworkInterfaces()
        .Where(adapter => adapter.NetworkInterfaceType is NetworkInterfaceType.Wireless80211
            or NetworkInterfaceType.Ethernet or NetworkInterfaceType.FastEthernetFx
            or NetworkInterfaceType.FastEthernetT or NetworkInterfaceType.GigabitEthernet)
        .Select(adapter =>
        {
            IPInterfaceProperties properties = adapter.GetIPProperties();
            string[] ipv4 = properties.UnicastAddresses
                .Where(address => address.Address.AddressFamily == AddressFamily.InterNetwork)
                .Select(address => $"{address.Address}/{address.PrefixLength}").ToArray();
            Adapter snapshot = new(adapter.Id, adapter.Name,
                adapter.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 ? "wifi" : "lan",
                adapter.OperationalStatus == OperationalStatus.Up, ipv4,
                properties.GatewayAddresses.Select(item => item.Address.ToString()).ToArray(),
                properties.DnsAddresses.Select(address => address.ToString()).ToArray());
            return snapshot with { Gateways = RoutePlanner.DetectGateways(snapshot) };
        }).ToArray();
}


