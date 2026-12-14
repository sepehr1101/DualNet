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
    if($state.wifi){
      $w=Get-NetAdapter | Where-Object {([guid]$_.InterfaceGuid) -eq ([guid]$state.wifi.id)}
      if(!$w){throw 'Reconnect the Wi-Fi adapter to restore its priority.'}
      $old=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $w.ifIndex
      if($old.InterfaceMetric -eq 5 -and [string]$old.AutomaticMetric -eq 'Disabled'){
        if($state.wifi.auto){Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $w.ifIndex -AutomaticMetric Enabled}
        else{Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $w.ifIndex -AutomaticMetric Disabled -InterfaceMetric $state.wifi.original}
      }
    }
    if($state.metric){
      $ip=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $nic.ifIndex
      if($ip.InterfaceMetric -eq $state.metric.applied -and [string]$ip.AutomaticMetric -eq 'Disabled'){
        if($state.metric.automatic){
          Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $nic.ifIndex -AutomaticMetric Enabled
        }else{
          Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $nic.ifIndex -AutomaticMetric Disabled -InterfaceMetric $state.metric.original
        }
      }
    }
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
 $wifi=Get-NetAdapter | Where-Object {([guid]$_.InterfaceGuid) -eq ([guid]$p.wifiId) -and $_.Status -eq 'Up'}
 if(!$wifi -or $wifi.ifIndex -eq $idx){throw 'Reconnect Wi-Fi and refresh.'}
 $wi=$wifi.ifIndex
 $lanIp=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $idx
 $wifiIp=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $wi
 $defaults=@(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -PolicyStore ActiveStore)
 $wifiRoute=$defaults | Where-Object {$_.InterfaceIndex -eq $wi -and $_.NextHop -eq $p.wifiGateway} | Sort-Object RouteMetric | Select-Object -First 1
 if(!$wifiRoute){throw 'Wi-Fi has no active default route. Reconnect and refresh.'}
 # Keep DHCP routes intact. Prefer Wi-Fi for default routing and DNS.
 $wifiSave=$null
 $preferred=[int]$wifiIp.InterfaceMetric
 if($preferred -gt 5){
   $wifiSave=@{id=$p.wifiId;original=$preferred;auto=([string]$wifiIp.AutomaticMetric -eq 'Enabled')}
   $preferred=5
 }
 $target=$preferred + [int]$wifiRoute.RouteMetric + 10
 if($target -gt 9999){throw 'Unexpected Wi-Fi metric. Check Windows network settings.'}
 $metric=$null
 if($lanIp.InterfaceMetric -lt $target){
   $metric=@{original=[int]$lanIp.InterfaceMetric; automatic=([string]$lanIp.AutomaticMetric -eq 'Enabled'); applied=$target}
 }
 $names=@($p.domain,('.'+$p.domain))
 foreach($rule in Get-DnsClientNrptRule){
   if(($p.internetDns -and '.' -in $rule.Namespace) -or $rule.Comment -eq $tag -or @($rule.Namespace | Where-Object {$_ -in $names}).Count){throw 'Existing DNS policy. Check or restore before applying.'}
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
 @{id=$p.id;routes=$planned;wifi=$wifiSave;metric=$metric} | ConvertTo-Json -Depth 5 | Set-Content $journal -Encoding UTF8
 try {
   if($wifiSave){Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $wi -AutomaticMetric Disabled -InterfaceMetric 5}
   if($metric){Set-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $idx -AutomaticMetric Disabled -InterfaceMetric $target}
   foreach($r in $planned){
     New-NetRoute -InterfaceIndex $idx -DestinationPrefix $r.destination -NextHop $r.nextHop -RouteMetric 3 | Out-Null
   }
   foreach($n in $names){Add-DnsClientNrptRule -Namespace $n -NameServers $p.dns -Comment $tag -DisplayName "DualNet $n"}
   if($p.internetDns){
     $best=Find-NetRoute -RemoteIPAddress $p.internetDns | Where-Object {$_.DestinationPrefix}
     if(!$best -or $best.InterfaceIndex -ne $wi){throw 'Internet DNS is not routed via Wi-Fi. Check VPN or select another resolver.'}
     $answer=Resolve-DnsName -Name google.com -Type A -DnsOnly -QuickTimeout -Server $p.internetDns
     if(!($answer | Where-Object {$_.IPAddress})){throw 'Internet DNS did not return an IPv4 address.'}
     Add-DnsClientNrptRule -Namespace '.' -NameServers $p.internetDns -Comment $tag -DisplayName 'DualNet Internet DNS'
     $names+='.'
   }
   Clear-DnsClientCache
   $effective=@(Get-DnsClientNrptPolicy -Effective | ForEach-Object {$_.Namespace})
   foreach($n in $names){if($n -notin $effective){throw 'Windows DNS policy is not effective.'}}
   foreach($r in $p.routes){
     $active=Get-NetRoute -AddressFamily IPv4 -InterfaceIndex $idx -DestinationPrefix $r.destination
     if($r.nextHop -notin $active.NextHop){throw "Inactive route: $($r.destination)"}
   }
   $actual=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $idx
   if($actual.InterfaceMetric -lt $target){throw 'Windows did not apply the LAN metric.'}
   $activeDefaults=@(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -PolicyStore ActiveStore)
   $current=$activeDefaults | Where-Object {$_.InterfaceIndex -eq $wi -and $_.NextHop -eq $p.wifiGateway} | Sort-Object RouteMetric | Select-Object -First 1
   if(!$current){throw 'Wi-Fi default route disappeared.'}
   $cost=[int]$current.RouteMetric + [int](Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $wi).InterfaceMetric
   foreach($route in $activeDefaults){
     if($route.InterfaceIndex -eq $wi){continue}
     $ip=Get-NetIPInterface -AddressFamily IPv4 -InterfaceIndex $route.InterfaceIndex
     if([string]$ip.ConnectionState -eq 'Connected' -and ([int]$route.RouteMetric + [int]$ip.InterfaceMetric) -le $cost){
       if($route.InterfaceIndex -eq $idx){throw 'LAN still has default priority.'}
       exit 22
     }
   }
 } catch {Undo-DualNet;throw}
} catch {Set-Content (Join-Path $PSScriptRoot "last-error.txt") $_.Exception.Message -Encoding UTF8;exit 1}



