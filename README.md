# DualNet

Initial read-only Windows prototype. The React UI uses Material UI and the
.NET 10 prototype host serves it on loopback. The prototype reads adapter
configuration and lists proposed IPv4 destinations; it does not inspect the
effective route table or change routing, DNS, proxies, or network policy.

## Run

From this directory, with .NET 10 and Node.js installed:

```powershell
Push-Location UI
npm install
npm run build
Pop-Location
dotnet run --project Host
```

Open http://127.0.0.1:57143. Select the LAN and Wi-Fi adapters, then enter
the approved on-link LAN gateway and the internal IPv4 prefixes and DNS
server addresses to preview. Values are entered per environment.

Run planner checks with `dotnet run --project Tests`.

The next integration stage is a Windows desktop WebView2 host with a tray
icon, effective route and NRPT verification, and authorized apply and
recovery. The Internet row in the preview records the expected interface
and gateway. It does not assert which interface Windows currently selects.
