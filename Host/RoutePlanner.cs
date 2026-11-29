using System.Net;
using System.Net.Sockets;

internal sealed record Adapter(string Id, string Name, string Kind, bool Connected,
    string[] Addresses, string[] Gateways, string[] Dns);
internal sealed record Profile(string? LanId, string? WifiId, string? Gateway,
    string[]? InternalPrefixes, string[]? DnsServers);
internal sealed record RouteCandidate(string Destination, string Adapter, string NextHop, string Purpose);

internal static class RoutePlanner
{
    public static RouteCandidate[] Build(Profile profile, Adapter[] adapters)
    {
        Adapter lan = Select(adapters, profile.LanId, "lan");
        Adapter wifi = Select(adapters, profile.WifiId, "wifi");
        IPNetwork[] lanNetworks = lan.Addresses.Select(ConnectedNetwork).ToArray();
        IPNetwork[] wifiNetworks = wifi.Addresses.Select(ConnectedNetwork).ToArray();
        if (lanNetworks.Length == 0 || wifiNetworks.Length == 0)
            throw new ArgumentException("Both adapters need an IPv4 address.");
        if (lanNetworks.Any(left => wifiNetworks.Any(right => Overlaps(left, right))))
            throw new ArgumentException("LAN and Wi-Fi addresses are on overlapping subnets.");

        IPAddress gateway = Address(profile.Gateway);
        if (!lanNetworks.Any(network => network.Contains(gateway)) ||
            lan.Addresses.Any(address => address.Split('/')[0] == gateway.ToString()))
            throw new ArgumentException("Enter an on-link LAN gateway distinct from the adapter address.");

        string[] wifiGateways = wifi.Gateways.Where(value =>
            IPAddress.TryParse(value, out IPAddress? address) &&
            address.AddressFamily == AddressFamily.InterNetwork &&
            !address.Equals(IPAddress.Any) && wifiNetworks.Any(network => network.Contains(address))).ToArray();
        if (wifiGateways.Length != 1)
            throw new ArgumentException("Wi-Fi needs exactly one detected on-link IPv4 gateway.");

        List<RouteCandidate> candidates = [new("0.0.0.0/0", wifi.Name, wifiGateways[0], "Internet preference")];
        foreach (string destination in profile.InternalPrefixes ?? [])
            Add(ParsePrefix(destination), "Internal network");
        foreach (string server in profile.DnsServers ?? [])
            Add(new IPNetwork(Address(server), 32), "Internal DNS");
        if (candidates.Count == 1)
            throw new ArgumentException("Enter at least one internal destination or DNS server.");
        return candidates.DistinctBy(candidate => candidate.Destination).ToArray();

        void Add(IPNetwork network, string purpose)
        {
            if (wifiNetworks.Any(wifiNetwork => Overlaps(network, wifiNetwork)))
                throw new ArgumentException($"Destination {network} overlaps the Wi-Fi subnet.");
            bool onLink = lanNetworks.Any(lanNetwork => lanNetwork.PrefixLength <= network.PrefixLength
                && lanNetwork.Contains(network.BaseAddress));
            candidates.Add(new RouteCandidate(network.ToString(), lan.Name,
                onLink ? "On-link" : gateway.ToString(), purpose));
        }
    }

    private static bool Overlaps(IPNetwork left, IPNetwork right) =>
        left.Contains(right.BaseAddress) || right.Contains(left.BaseAddress);

    private static Adapter Select(Adapter[] adapters, string? id, string kind) =>
        adapters.FirstOrDefault(adapter => adapter.Id == id && adapter.Kind == kind && adapter.Connected)
        ?? throw new ArgumentException($"Select a connected {kind} adapter.");

    private static IPAddress Address(string? value)
    {
        if (!IPAddress.TryParse(value, out IPAddress? address) ||
            address.AddressFamily != AddressFamily.InterNetwork ||
            address.ToString() != value ||
            address.Equals(IPAddress.Any) || IPAddress.IsLoopback(address) || address.GetAddressBytes()[0] >= 224)
            throw new ArgumentException("Enter a valid IPv4 address.");
        return address;
    }

    private static IPNetwork ParsePrefix(string? value)
    {
        if (!IPNetwork.TryParse(value, out IPNetwork network) ||
            network.BaseAddress.AddressFamily != AddressFamily.InterNetwork || network.PrefixLength == 0)
            throw new ArgumentException("Use an IPv4 network in CIDR notation, such as 10.20.0.0/16.");
        return network;
    }

    private static IPNetwork ConnectedNetwork(string value)
    {
        string[] parts = value.Split('/');
        byte[] bytes = IPAddress.Parse(parts[0]).GetAddressBytes();
        int bits = int.Parse(parts[1], System.Globalization.CultureInfo.InvariantCulture);
        for (int index = 0; index < bytes.Length; index++)
        {
            int significant = Math.Clamp(bits - index * 8, 0, 8);
            bytes[index] &= (byte)(255 << (8 - significant));
        }
        return new IPNetwork(new IPAddress(bytes), bits);
    }
}
