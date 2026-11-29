using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

WebApplicationBuilder builder = WebApplication.CreateBuilder(args);
builder.WebHost.ConfigureKestrel(options => options.Listen(IPAddress.Loopback, 57143));
WebApplication app = builder.Build();
app.Use(async (context, next) =>
{
    if (context.Request.Host.Host != "127.0.0.1")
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
            return new Adapter(adapter.Id, adapter.Name,
                adapter.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 ? "wifi" : "lan",
                adapter.OperationalStatus == OperationalStatus.Up, ipv4,
                properties.GatewayAddresses.Select(item => item.Address.ToString()).ToArray(),
                properties.DnsAddresses.Select(address => address.ToString()).ToArray());
        }).ToArray();
}
