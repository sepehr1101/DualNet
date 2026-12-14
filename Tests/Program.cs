Adapter lan = new("lan", "Ethernet", "lan", true, ["10.20.0.25/24"], ["10.20.0.1"], []);
Adapter wifi = new("wifi", "Wi-Fi", "wifi", true, ["192.168.100.8/24"], ["192.168.100.1"], []);
Profile profile = new("lan", "wifi", "10.20.0.1", ["10.30.0.0/16", "10.20.0.40/32"], ["10.40.0.53"]);

RouteCandidate[] plan = RoutePlanner.Build(profile, [lan, wifi]);
Require(plan.Length == 4, "Expected default, internal, on-link, and DNS routes.");
Require(plan[0].Destination == "0.0.0.0/0" && plan[0].Adapter == "Wi-Fi", "Default preference must be Wi-Fi.");
Require(plan[1].NextHop == "10.20.0.1", "Routed internal destination must use LAN gateway.");
Require(plan[2].NextHop == "On-link", "Direct destination must remain on-link.");
Require(plan[3].Destination == "10.40.0.53/32" && plan[3].Purpose == "Internal DNS", "Expected DNS host route.");
Reject(profile with { InternalPrefixes = ["192.168.0.0/16"] }, [lan, wifi], "overlaps");
Reject(profile with { InternalPrefixes = ["0.0.0.0/0"] }, [lan, wifi], "CIDR");
Reject(profile with { Gateway = "10.21.0.1" }, [lan, wifi], "on-link LAN gateway");
Reject(profile with { Gateway = "10.20.0.25" }, [lan, wifi], "on-link LAN gateway");
Reject(profile, [lan, wifi with { Connected = false }], "connected wifi");
Reject(profile, [lan, wifi with { Addresses = ["10.20.0.230/25"] }], "overlapping subnets");
Reject(profile, [lan, wifi with { Gateways = [] }], "IPv4 gateway");
Require(RoutePlanner.Build(profile with { Gateway = null }, [lan, wifi])[1].NextHop == "10.20.0.1",
    "A unique detected LAN gateway should be used automatically.");
Adapter multiple = lan with { Gateways = ["10.20.0.1", "10.20.0.2"] };
Reject(profile with { Gateway = null }, [multiple, wifi], "Multiple IPv4 gateways");
Require(RoutePlanner.Build(profile with { Gateway = "10.20.0.2" }, [multiple, wifi])[1].NextHop == "10.20.0.2",
    "An explicit gateway selection should be respected.");
Reject(profile with { Gateway = null }, [lan with { Gateways = [] }, wifi], "No IPv4 gateway detected");
Require(RoutePlanner.DetectGateways(lan with
{
    Gateways = ["10.20.0.1", "10.20.0.1", "10.20.0.25", "10.30.0.1", "fe80::1"]
}).SequenceEqual(new[] { "10.20.0.1" }), "Only unique on-link IPv4 gateways should be offered.");
Reject(profile with { InternetDns = "10.30.0.5" }, [lan, wifi], "overlaps");
Reject(profile with { InternetDns = "10.20.0.53" }, [lan, wifi], "overlaps");
Require(RoutePlanner.Build(profile with { InternetDns = "192.168.100.1" }, [lan, wifi]).Length == plan.Length, "Internet DNS must stay off LAN.");
Console.WriteLine("20 route planner checks passed.");

static void Require(bool condition, string message)
{
    if (!condition) throw new InvalidOperationException(message);
}

static void Reject(Profile profile, Adapter[] adapters, string expected)
{
    try
    {
        RoutePlanner.Build(profile, adapters);
    }
    catch (ArgumentException exception) when (exception.Message.Contains(expected, StringComparison.Ordinal))
    {
        return;
    }

    throw new InvalidOperationException($"Expected a validation error containing '{expected}'.");
}

