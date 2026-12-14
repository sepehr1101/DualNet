# DualNet

Open DualNet.sln in Visual Studio with .NET 10 SDK and ASP.NET workload.
Install Node.js 22 with npm. Select DualNet.Host as startup project and press F5.
The first build restores UI dependencies if missing. The browser opens at http://127.0.0.1:57143/.
Use Preview for development. Apply requests elevation and changes Windows networking.

Run the console checks with dotnet run --project Tests or start DualNet.Tests in Visual Studio.
Run .\pack.ps1 -Version 0.2.1 to build the next self-contained Windows x64 installer.
Local releases are under releases/<version> and excluded from Git. Existing versions are preserved.
The original 0.2.0 source archive predates Visual Studio integration.
