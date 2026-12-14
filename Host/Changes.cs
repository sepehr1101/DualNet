using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;

internal static class Changes
{
    static readonly SemaphoreSlim Gate = new(1,1);
    public static async Task<IResult> Run(Profile? profile)
    {
        if (!await Gate.WaitAsync(0)) return Results.Conflict(new {error="Operation in progress."});
        try
        {
            string request = "undo";
            if(profile != null)
            {
                string domain = profile.Domain?.Trim().ToLowerInvariant() ?? "";
                if(domain.Length > 253 || !Regex.IsMatch(domain, @"\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z"))
                    throw new ArgumentException("Enter a domain such as abfaisfahan.com.");
                if(profile.DnsServers is not {Length: >0 and <=4} || profile.InternalPrefixes is not {Length: >0 and <=64})
                    throw new ArgumentException("Enter 1–64 internal prefixes and 1–4 DNS addresses.");
                RouteCandidate[] plan=RoutePlanner.Build(profile,NetworkSnapshot.Read());
                if(plan.Skip(1).Any(r=>System.Net.IPNetwork.Parse(r.Destination).PrefixLength < 8))
                    throw new ArgumentException("Use specific internal prefixes (/8 or narrower).");
                request=Convert.ToBase64String(JsonSerializer.SerializeToUtf8Bytes(new {
                    internetDns=profile.InternetDns, id=profile.LanId, wifiId=profile.WifiId, wifiGateway=plan[0].NextHop, domain, dns=profile.DnsServers,
                    routes=plan.Skip(1).Select(r=>new {destination=r.Destination,nextHop=r.NextHop=="On-link"?"0.0.0.0":r.NextHop})
                }));
            }
            string root=AppContext.BaseDirectory;
            ProcessStartInfo info=new(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe")){
                UseShellExecute=true,Verb="runas",WorkingDirectory=root,WindowStyle=ProcessWindowStyle.Hidden};
            foreach(string item in new[]{"-NoProfile","-NonInteractive","-File",Path.Combine(root,"Network.ps1"),request})
                info.ArgumentList.Add(item);
            using Process process=Process.Start(info)!;
            await process.WaitForExitAsync();
            if(process.ExitCode==22) return Results.Ok(new {ok=true, otherDefault=true});
            if(process.ExitCode!=0)
            {
                string error=Path.Combine(root,"last-error.txt");
                throw new ArgumentException(File.Exists(error)?File.ReadAllText(error):"PowerShell failed. Check Windows execution policy.");
            }
            return Results.Ok(new {ok=true});
        }
        catch(Exception ex){return Results.BadRequest(new {error=ex.Message});}
        finally{Gate.Release();}
    }
}


