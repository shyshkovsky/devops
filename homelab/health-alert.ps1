# Sends a Telegram message when something on the mini PC needs attention.
# The bot token is read from E:\jobwatch\.env (TELEGRAM_TOKEN, TELEGRAM_CHAT_ID). Nothing secret lives in this file or in git.
# Install once (elevated):  powershell -ExecutionPolicy Bypass -File homelab\health-alert.ps1 -Install
# Test the message:         powershell -ExecutionPolicy Bypass -File homelab\health-alert.ps1 -Test
param([switch]$Install, [switch]$Test)
$ErrorActionPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$envFile = 'E:\jobwatch\.env'
$stateFile = 'E:\jobwatch\health-alert-state.json'
$diskLimit = 85; $ramLimit = 92; $repeatHours = 6

if ($Install) {
  $self = $MyInvocation.MyCommand.Path
  $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$self`""
  $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).Date -RepetitionInterval (New-TimeSpan -Minutes 10)
  $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
  Unregister-ScheduledTask -TaskName 'Homelab-HealthAlert' -Confirm:$false
  Register-ScheduledTask -TaskName 'Homelab-HealthAlert' -Action $act -Trigger $trg -Settings $set -User 'SYSTEM' -RunLevel Highest | Out-Null
  Write-Host "Task Homelab-HealthAlert installed (every 10 minutes). Test: ... -Test" -ForegroundColor Green
  return
}

$cfg = @{}
Get-Content $envFile | ForEach-Object { if ($_ -match '^\s*([A-Za-z_]+)\s*=\s*(.*)$') { $cfg[$matches[1]] = $matches[2].Trim().Trim('"') } }
if (-not $cfg['TELEGRAM_TOKEN'] -or -not $cfg['TELEGRAM_CHAT_ID']) { Write-Warning "TELEGRAM_TOKEN / TELEGRAM_CHAT_ID not found in $envFile"; return }
function Send($text) {
  $u = "https://api.telegram.org/bot$($cfg['TELEGRAM_TOKEN'])/sendMessage"
  try { Invoke-RestMethod -Uri $u -Method Post -Body @{ chat_id = $cfg['TELEGRAM_CHAT_ID']; text = $text } -TimeoutSec 20 | Out-Null; $true } catch { Write-Warning "Telegram send failed: $($_.Exception.Message)"; $false }
}
if ($Test) { if (Send "Mini PC: test alert. Health checks are installed.") { Write-Host 'Sent. Check Telegram.' -ForegroundColor Green }; return }

$problems = @{}
Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -in 'C','E' -and $_.Used } | ForEach-Object {
  $pct = [math]::Round($_.Used / ($_.Used + $_.Free) * 100)
  if ($pct -ge $diskLimit) { $problems["disk$($_.Name)"] = "Disk $($_.Name): is $pct% full" }
}
$os = Get-CimInstance Win32_OperatingSystem
$ram = [math]::Round(100 - ($os.FreePhysicalMemory / $os.TotalVisibleMemorySize * 100))
if ($ram -ge $ramLimit) { $problems['ram'] = "RAM is $ram% used" }
foreach ($s in 'Tailscale','AdGuardHome','Grafana','JellyfinServer','windows_exporter') {
  $svc = Get-Service $s
  if ($svc -and $svc.Status -ne 'Running') { $problems["svc$s"] = "Service $s is $($svc.Status)" }
}
foreach ($p in 8000,8002,8003,8088,8089,8080) {
  if (-not (Get-NetTCPConnection -State Listen -LocalPort $p)) { $problems["port$p"] = "Nothing listens on port $p (portfolio/demo/JobWatch is down)" }
}
$tsExe = "$env:ProgramFiles\Tailscale\tailscale.exe"
$fs = (& $tsExe funnel status 2>&1) -join ' '
if ($fs -notmatch 'Funnel on') {
  # Funnel config can disappear after a Tailscale re-login or update: put it back, then check again
  & $tsExe funnel --bg 8088 2>&1 | Out-Null
  & $tsExe funnel --bg --https=8443 8089 2>&1 | Out-Null
  Start-Sleep 5
  $fs = (& $tsExe funnel status 2>&1) -join ' '
  if ($fs -match 'Funnel on') { Send 'Mini PC: Funnel was off, I switched it back on.' | Out-Null }
}
if ($fs -notmatch 'Funnel on') { $problems['funnel'] = "Tailscale Funnel is OFF, the public site is not reachable" }

$state = @{}
if (Test-Path $stateFile) { (Get-Content $stateFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $state[$_.Name] = $_.Value } }
$now = Get-Date; $send = @(); $new = @{}
foreach ($k in $problems.Keys) {
  $last = $null; if ($state[$k]) { $last = [datetime]$state[$k] }
  if (-not $last -or ($now - $last).TotalHours -ge $repeatHours) { $send += $problems[$k]; $new[$k] = $now.ToString('o') } else { $new[$k] = $state[$k] }
}
if ($send.Count -gt 0) { if (-not (Send ("Mini PC needs attention:`n- " + ($send -join "`n- ")))) { $new = $state } }
$recovered = $state.Keys | Where-Object { -not $problems.ContainsKey($_) }
if ($recovered) { Send "Mini PC: back to normal ($($recovered -join ', '))." | Out-Null }
$new | ConvertTo-Json | Set-Content $stateFile
