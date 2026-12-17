# Read-only: who listens on the suspicious ports, which firewall rules are open to everyone. Writes C:\Users\<you>\audit2.txt
$ErrorActionPreference = 'SilentlyContinue'
$o = New-Object System.Collections.Generic.List[string]
$o.Add("--- who listens")
foreach ($p in 3389,5800,5900,1947,20271,28252,49680,8080,8096,3000,3001) {
  $c = Get-NetTCPConnection -State Listen -LocalPort $p | Select-Object -First 1
  if ($c) { $pr = Get-Process -Id $c.OwningProcess; $o.Add(("{0,-6} {1,-16} {2,-16} {3}" -f $p, $c.LocalAddress, $pr.ProcessName, $pr.Path)) }
}
$o.Add("--- inbound allow rules open to ANY address (non-Windows-default only)")
Get-NetFirewallRule -Direction Inbound -Enabled True -Action Allow | ForEach-Object {
  $af = $_ | Get-NetFirewallAddressFilter
  $pf = $_ | Get-NetFirewallPortFilter
  $ap = $_ | Get-NetFirewallApplicationFilter
  $any = ($af.RemoteAddress -contains 'Any')
  $sys = ($ap.Program -like 'C:\Windows\*') -or ($ap.Program -like '*\WindowsApps\*') -or ($ap.Program -like '*\Windows Defender\*')
  if ($any -and -not $sys) { $o.Add(("{0} | port {1} | profile {2} | {3}" -f $_.DisplayName, ($pf.LocalPort -join ','), $_.Profile, $ap.Program)) }
}
$o.Add("--- RDP disabled? (1 = yes, 0 = RDP is ON)")
$o.Add([string](Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections)
$o.Add("--- network profile")
Get-NetConnectionProfile | ForEach-Object { $o.Add("$($_.Name): $($_.NetworkCategory)") }
$o.Add("--- VNC-like programs installed")
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' | Where-Object { $_.DisplayName -match 'VNC|AnyDesk|TeamViewer|Remote|Sentinel|HASP' } | ForEach-Object { $o.Add($_.DisplayName) }
$o | Out-File "$HOME\audit2.txt"
$o
