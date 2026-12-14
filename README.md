# DualNet

Open DualNet.sln in Visual Studio with .NET 10 SDK and ASP.NET workload.
Install Node.js 22 with npm. Select DualNet.Host as startup project and press F5.
The first build restores UI dependencies if missing. The browser opens at a dynamically allocated loopback port.
Use Preview for development. Apply requests elevation and changes Windows networking.

Run the console checks with dotnet run --project Tests or start DualNet.Tests in Visual Studio.
Run .\pack.ps1 -Version 0.2.3 to build the next self-contained Windows x64 installer.
Local releases are under releases/<version> and excluded from Git. Existing versions are preserved.
The original 0.2.0 source archive predates Visual Studio integration.


0.2.2 uses the existing IPv4 Wi-Fi gateway and adjusts both interface metrics.
Internet DNS is optional. When filled, the Windows NRPT root rule uses that server.
Clear it to preserve the existing public resolver. Restore before changing networks.
The HTTPS check uses a direct IPv4 HEAD request to google.com and reports the socket source.
It does not test browser proxies, IPv6 or redirects. Run Tests/Network.Tests.ps1 for mocked rollback checks.
