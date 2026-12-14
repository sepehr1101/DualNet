param([string]$Request)
$ErrorActionPreference='Stop'
$journal=Join-Path $PSScriptRoot 'routes.json'
$tag='DualNet-04BA38FA'
function Undo-DualNet {
  Get-DnsClientNrptRule | Where-Object Comment -eq $tag | ForEach-Object {Remove-DnsClientNrptRule -Name $_.Name -Force}
  if(Test-Path $journal){
    $state=Get-Content $journal -Raw | ConvertFrom-Json
    $nic=Get-NetAdapter | Where-Object {([guid]$_.InterfaceGuid) -eq ([guid]$state.id)}
    if(!$nic){throw 'Reconnect the original LAN adapter before restoring.'}
    foreach($r in $state.routes){
      foreach($store in 'PersistentStore','ActiveStore'){
        Get-NetRoute -AddressFamily IPv4 -PolicyStore $store | Where-Object {
          $_.InterfaceIndex -eq $nic.ifIndex -and $_.DestinationPrefix -eq $r.destination -and $_.NextHop -eq $r.nextHop -and $_.RouteMetric -eq 3
        } | Remove-NetRoute -PolicyStore $store -Confirm:$false
      }
    }
    Remove-Item -LiteralPath $journal
  }
  Clear-DnsClientCache
}
try {
 if($Request -eq 'undo'){Undo-DualNet; exit 0}
 $p=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Request)) | ConvertFrom-Json
 if(Test-Path $journal){throw 'Restore the previous configuration first.'}
 $adapter=Get-NetAdapter | Where-Object {([guid]$_.InterfaceGuid) -eq ([guid]$p.id) -and $_.Status -eq 'Up'}
 if(!$adapter){throw 'LAN disconnected.'}
 $idx=$adapter.ifIndex
 $names=@($p.domain,('.'+$p.domain))
 foreach($rule in Get-DnsClientNrptRule){
   if($rule.Comment -eq $tag -or @($rule.Namespace | Where-Object {$_ -in $names}).Count){throw 'Existing DNS policy. Check or restore before applying.'}
 }
 $existing=@(Get-NetRoute -AddressFamily IPv4)+@(Get-NetRoute -AddressFamily IPv4 -PolicyStore PersistentStore)
 $planned=@()
 foreach($r in $p.routes){
   $conflict=@($existing | Where-Object DestinationPrefix -eq $r.destination)
   if($conflict.Count){
     if(@($conflict | Where-Object {$_.InterfaceIndex -ne $idx -or $_.NextHop -ne $r.nextHop}).Count){throw "Route conflict: $($r.destination)"}
     continue
   }
   $planned+=$r
 }
 @{id=$p.id;routes=$planned} | ConvertTo-Json -Depth 5 | Set-Content $journal -Encoding UTF8
 try {
   foreach($r in $planned){
     New-NetRoute -InterfaceIndex $idx -DestinationPrefix $r.destination -NextHop $r.nextHop -RouteMetric 3 | Out-Null
   }
   foreach($n in $names){Add-DnsClientNrptRule -Namespace $n -NameServers $p.dns -Comment $tag -DisplayName "DualNet $n"}
   Clear-DnsClientCache
   $effective=@(Get-DnsClientNrptPolicy -Effective | ForEach-Object {$_.Namespace})
   foreach($n in $names){if($n -notin $effective){throw 'Windows DNS policy is not effective.'}}
   foreach($r in $p.routes){
     $active=Get-NetRoute -AddressFamily IPv4 -InterfaceIndex $idx -DestinationPrefix $r.destination
     if($r.nextHop -notin $active.NextHop){throw "Inactive route: $($r.destination)"}
   }
 } catch {Undo-DualNet;throw}
} catch {Set-Content (Join-Path $PSScriptRoot "last-error.txt") $_.Exception.Message -Encoding UTF8;exit 1}

