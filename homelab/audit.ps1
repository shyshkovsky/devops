# Read-only security and performance audit of the mini PC. Changes nothing.
# Run in an elevated PowerShell:  cd C:\portfolioc ; powershell -ExecutionPolicy Bypass -File homelab\audit.ps1
$ErrorActionPreference = 'SilentlyContinue'
function H($t){ Write-Host ""; Write-Host "== $t ==" -ForegroundColor Cyan }
function OK($t){ Write-Host "  [OK]   $t" -ForegroundColor Green }
function WARN($t){ Write-Host "  [WARN] $t" -ForegroundColor Yellow }
function INFO($t){ Write-Host "         $t" }

H "1. Listening ports (what is reachable, and from where)"
$procs = @{}; Get-Process | ForEach-Object { $procs[$_.Id] = $_.ProcessName }
$expectedAny = @(53,3001,8080,3000,9090,9182,8096,41641)   # protected by firewall rules (Tailscale / LAN only)
Get-NetTCPConnection -State Listen | Sort-Object LocalPort | ForEach-Object {
  $addr = $_.LocalAddress
  if ($addr -in '127.0.0.1','::1') { return }
  $name = $procs[$_.OwningProcess]
  $line = "{0,-6} {1,-18} {2}" -f $_.LocalPort, $addr, $name
  if ($_.LocalPort -in 135,139,445,5040,49664,49665,49666,49667,49668,49669) { INFO "$line (Windows system)" }
  elseif ($_.LocalPort -in $expectedAny) { INFO "$line (needs a firewall rule limiting it to Tailscale/LAN - see section 2)" }
  else { WARN "$line  <- not on the expected list, check what it is" }
}

H "2. Firewall"
Get-NetFirewallProfile | ForEach-Object { if ($_.Enabled) { OK "profile $($_.Name) enabled" } else { WARN "profile $($_.Name) DISABLED" } }
Get-NetFirewallRule -Direction Inbound -Enabled True -Action Allow | ForEach-Object {
  $f = $_ | Get-NetFirewallAddressFilter
  $p = $_ | Get-NetFirewallPortFilter
  if ($p.LocalPort -in 'Any',$null) { return }
  if ($_.DisplayName -match 'AdGuard|Grafana|Jellyfin|JobWatch|Prometheus|exporter|Portfolio|Tailscale') {
    $scope = ($f.RemoteAddress -join ',')
    if ($scope -eq 'Any') { WARN "$($_.DisplayName) port $($p.LocalPort) open to ANY address" } else { OK "$($_.DisplayName) port $($p.LocalPort) -> $scope" }
  }
}

H "3. Public exposure (Tailscale Funnel)"
$fs = (& tailscale funnel status 2>&1) -join "`n"
INFO $fs
if ($fs -match ':(?!443|8443|10000)\d{3,5}\b') { WARN "Funnel shows a port other than 443/8443/10000, check it" } else { OK "Funnel only exposes 443 / 8443" }
INFO "Expected: 443 -> Caddy :8088 (portfolio + /jobs behind password), 8443 -> ticket demo :8089. Nothing else must be public."

H "4. Secrets on disk"
$envFiles = @('C:\portfolioc\contact-service\.env','C:\portfolioc\.env','E:\jobwatch\.env','C:\portfolioc\deploy\windows\jobs-auth.caddy')
foreach ($f in $envFiles) {
  if (Test-Path $f) {
    $acl = (Get-Acl $f).Access | Where-Object { $_.IdentityReference -match 'Users|Everyone|Authenticated Users' -and $_.FileSystemRights -match 'Read|FullControl|Modify' }
    if ($acl) { WARN "$f readable by $(($acl.IdentityReference|ForEach-Object{$_.Value}) -join ', ')  (fix: icacls `"$f`" /inheritance:r /grant:r SYSTEM:F Administrators:F $env:USERNAME`:F)" }
    else { OK "$f restricted" }
  }
}
Push-Location C:\portfolioc
$tracked = git ls-files | Select-String -Pattern '(^|/)\.env$|jobs-auth.*\.caddy$|\.db$|token|secret'
if ($tracked) { WARN "Secret-looking files tracked by git: $($tracked -join ', ')" } else { OK "git tracks no .env / password / db files" }
Pop-Location

H "5. Windows hardening"
$mp = Get-MpComputerStatus
if ($mp.RealTimeProtectionEnabled) { OK "Defender real-time protection on (signatures $($mp.AntivirusSignatureLastUpdated.ToString('yyyy-MM-dd')))" } else { WARN "Defender real-time protection OFF" }
$rdp = (Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections
if ($rdp -eq 1) { OK "Remote Desktop disabled" } else { WARN "Remote Desktop is ENABLED - disable it unless you use it (reach it only via Tailscale)" }
$smb1 = (Get-SmbServerConfiguration).EnableSMB1Protocol
if ($smb1) { WARN "SMB1 enabled" } else { OK "SMB1 disabled" }
$al = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').AutoAdminLogon
INFO "Auto-login: $(if($al -eq '1'){'on (convenient after power cuts, but anyone with physical access gets in)'}else{'off'})"
$upd = (Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1)
INFO "Last installed update: $($upd.HotFixID) on $($upd.InstalledOn)"
Get-LocalUser | Where-Object Enabled | ForEach-Object { INFO "Enabled local user: $($_.Name)" }

H "6. Services and scheduled tasks"
foreach ($s in 'Tailscale','AdGuardHome','Grafana','JellyfinServer','windows_exporter') {
  $svc = Get-Service $s; if (-not $svc) { INFO "$s not installed"; continue }
  if ($svc.Status -eq 'Running' -and $svc.StartType -eq 'Automatic') { OK "$s running, automatic" } else { WARN "$s $($svc.Status) / $($svc.StartType)" }
}
Get-ScheduledTask | Where-Object { $_.TaskName -match 'Portfolio|JobWatch' } | ForEach-Object { INFO "task $($_.TaskName): $($_.State)" }

H "7. Performance"
$os = Get-CimInstance Win32_OperatingSystem
$used = [math]::Round(100 - ($os.FreePhysicalMemory / $os.TotalVisibleMemorySize * 100),1)
INFO "RAM used: $used %"
Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used } | ForEach-Object {
  $pct = [math]::Round($_.Used / ($_.Used + $_.Free) * 100,1)
  if ($pct -gt 85) { WARN "Drive $($_.Name): $pct % full" } else { OK "Drive $($_.Name): $pct % full" }
}
INFO "Top 5 by memory:"
Get-Process | Sort-Object WS -Descending | Select-Object -First 5 | ForEach-Object { INFO ("   {0,-22} {1,6} MB" -f $_.ProcessName, [math]::Round($_.WS/1MB)) }
$cpu = (Get-CimInstance Win32_Processor).LoadPercentage
INFO "CPU load now: $cpu %"
$pw = (powercfg /getactivescheme) -join ' '
INFO "Power plan: $pw"
INFO "Wi-Fi only: expect occasional latency; if the PC feels slow, check the signal: netsh wlan show interfaces"
Write-Host ""
Write-Host "Done. Nothing was changed. Send me the [WARN] lines." -ForegroundColor Cyan
