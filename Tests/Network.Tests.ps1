$ErrorActionPreference='Stop'
Push-Location (Split-Path $PSScriptRoot)
$dir=New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
Copy-Item Host/Network.ps1 $dir
Set-Location $dir
$global:rules=@()
$global:paths=@()
$global:fail=$false
$global:tunnel=$false
$global:missing=$false
$global:wm=30
$global:wa="Enabled"
$global:badDns=$false
function Find-NetRoute {param($RemoteIPAddress) [pscustomobject]@{DestinationPrefix="0.0.0.0/0";InterfaceIndex=6}}
function Resolve-DnsName {if(!$global:badDns){[pscustomobject]@{IPAddress="192.0.2.1"}}}
$global:metric=10
$global:auto='Enabled'
$global:wifi=[guid]::NewGuid()
function Get-NetAdapter {
 [pscustomobject]@{InterfaceGuid=[guid]::Empty;Status='Up';ifIndex=5}
 [pscustomobject]@{InterfaceGuid=$global:wifi;Status='Up';ifIndex=6}
}
function Get-NetIPInterface {
 param($AddressFamily,$InterfaceIndex)
 $m=switch($InterfaceIndex){5 {$global:metric} 6 {$global:wm} 7 {0}}
 if($InterfaceIndex -eq 6){return [pscustomobject]@{InterfaceMetric=$m;AutomaticMetric=$global:wa;ConnectionState="Connected"}}
 [pscustomobject]@{InterfaceMetric=$m;AutomaticMetric=$global:auto;ConnectionState='Connected'}
}
function Set-NetIPInterface {
 param($AddressFamily,$InterfaceIndex,$AutomaticMetric,$InterfaceMetric)
 if($InterfaceIndex -eq 6){$global:wa=$AutomaticMetric;$global:wm=if($AutomaticMetric -eq "Enabled"){30}else{$InterfaceMetric};return}
 if($InterfaceIndex -ne 5){throw 'Wrong adapter'}
 $global:auto=$AutomaticMetric
 $global:metric=if($AutomaticMetric -eq 'Enabled'){10}else{$InterfaceMetric}
}
function Get-NetRoute {
 param($AddressFamily,$PolicyStore,$InterfaceIndex,$DestinationPrefix)
 if($DestinationPrefix -eq '0.0.0.0/0'){
   if(!$global:missing){[pscustomobject]@{InterfaceIndex=6;NextHop='192.168.1.1';RouteMetric=25}}
   [pscustomobject]@{InterfaceIndex=5;RouteMetric=0}
   if($global:tunnel){[pscustomobject]@{InterfaceIndex=7;RouteMetric=0}}
 }else{$global:paths}
}
function New-NetRoute {param($InterfaceIndex,$DestinationPrefix,$NextHop,$RouteMetric) $global:paths+=[pscustomobject]@{InterfaceIndex=$InterfaceIndex;DestinationPrefix=$DestinationPrefix;NextHop=$NextHop;RouteMetric=$RouteMetric}}
function Remove-NetRoute {process{$global:paths=@()}}
function Get-DnsClientNrptRule {$global:rules}
function Add-DnsClientNrptRule {param($Namespace,$NameServers,$Comment,$DisplayName) $global:rules+=[pscustomobject]@{Namespace=$Namespace;Comment=$Comment;Name=$Namespace}}
function Get-DnsClientNrptPolicy {if(!$global:fail){$global:rules}}
function Remove-DnsClientNrptRule {$global:rules=@()}
function Clear-DnsClientCache {}
$data=@{internetDns="192.168.1.1";id=[guid]::Empty.ToString();wifiId=$global:wifi.ToString();wifiGateway="192.168.1.1";domain='abfaisfahan.com';dns=@('10.0.0.53');routes=@(@{destination='172.17.7.42/32';nextHop='10.0.0.1'})} | ConvertTo-Json -Depth 5
$b=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($data))
& ./Network.ps1 $b
if($global:metric -ne 40 -or $global:paths.Count -ne 1 -or $global:rules.Count -ne 3 -or $global:wm -ne 5){throw 'apply failed'}
& ./Network.ps1 undo
if($global:paths.Count -or $global:rules.Count -or (Test-Path routes.json)){throw 'undo failed'}
$global:fail=$true
& ./Network.ps1 $b
if($LASTEXITCODE -ne 1 -or $global:paths.Count -or $global:rules.Count -or (Test-Path routes.json)){throw 'rollback failed'}
'PASS apply undo rollback'

if($global:metric -ne 10 -or $global:auto -ne 'Enabled'){throw 'Automatic metric rollback failed'}
$global:fail=$false
$global:auto='Disabled'
$global:metric=15
$global:tunnel=$true
& ./Network.ps1 $b
if($LASTEXITCODE -ne 22 -or $global:metric -ne 40){throw 'Tunnel warning failed'}
& ./Network.ps1 undo
if($global:metric -ne 15 -or $global:auto -ne 'Disabled'){throw 'Manual metric restore failed'}
$global:badDns=$true
& ./Network.ps1 $b
if($LASTEXITCODE -ne 1 -or $global:wm -ne 30 -or $global:metric -ne 15 -or $global:rules.Count -or (Test-Path routes.json)){throw "DNS rollback failed"}
"PASS DNS failure and Wi-Fi metric rollback"
$global:missing=$true
& ./Network.ps1 $b
if($LASTEXITCODE -ne 1 -or $global:metric -ne 15 -or (Test-Path routes.json)){throw 'Missing Wi-Fi check failed'}
'PASS Wi-Fi priority, tunnel warning, manual/automatic restore, missing gateway'
Pop-Location
exit 0

