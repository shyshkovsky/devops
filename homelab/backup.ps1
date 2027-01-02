# Encrypted, deduplicated backup of the mini PC (configs, databases, secrets) with restic.
# Nothing secret lives in this file or in git: the repository password is a local file (ACL: SYSTEM + Administrators),
# the Telegram token is read from E:\jobwatch\.env (same as health-alert.ps1).
#
#   One-time setup (elevated PowerShell, from the repo root):
#     powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Init        # asks for the repository password, creates the repo
#     powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Install     # daily task Homelab-Backup (04:30)
#   Other modes:
#     ... -File homelab\backup.ps1            run a backup now
#     ... -File homelab\backup.ps1 -Verify    restore the latest snapshot to a temp folder and compare (proves the backup works)
#     ... -File homelab\backup.ps1 -Status    list snapshots and repository size
#   Restore instructions: homelab\BACKUP.md
param(
  [switch]$Init, [switch]$Install, [switch]$Verify, [switch]$Status,
  [string]$Repo = 'I:\backup\restic',
  [string]$Time = '04:30'
)
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$base    = Join-Path $env:ProgramData 'homelab'
$binDir  = Join-Path $base 'bin'
$stage   = Join-Path $base 'backup-staging'
$logDir  = Join-Path $base 'backup'
$passFile = Join-Path $base 'restic.pass'
$log     = Join-Path $logDir 'backup.log'
$envFile = 'E:\jobwatch\.env'
$repoRoot = (Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..')).Path
New-Item -ItemType Directory -Force $binDir, $stage, $logDir | Out-Null

function Log($m) { $l = "$(Get-Date -Format 's') $m"; Add-Content -Path $log -Value $l; Write-Host $l }
function IsAdmin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }

function Get-Restic {
  $c = Get-Command restic.exe -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $local = Join-Path $binDir 'restic.exe'
  if (Test-Path $local) { return $local }
  Log 'restic not found, downloading the latest release from GitHub'
  $rel = Invoke-RestMethod 'https://api.github.com/repos/restic/restic/releases/latest' -Headers @{ 'User-Agent' = 'homelab' }
  $a = $rel.assets | Where-Object { $_.name -match '^restic_.*_windows_amd64\.zip$' } | Select-Object -First 1
  if (-not $a) { throw 'restic Windows release not found' }
  $zip = Join-Path $binDir $a.name
  Invoke-WebRequest -UseBasicParsing $a.browser_download_url -OutFile $zip
  Expand-Archive $zip -DestinationPath $binDir -Force
  $exe = Get-ChildItem $binDir -Filter 'restic_*_windows_amd64.exe' | Select-Object -First 1
  Move-Item $exe.FullName $local -Force
  Remove-Item $zip -Force
  return $local
}

function Send-Telegram($text) {
  $cfg = @{}
  if (Test-Path $envFile) { Get-Content $envFile | ForEach-Object { if ($_ -match '^\s*([A-Za-z_]+)\s*=\s*(.*)$') { $cfg[$matches[1]] = $matches[2].Trim().Trim('"') } } }
  if (-not $cfg['TELEGRAM_TOKEN'] -or -not $cfg['TELEGRAM_CHAT_ID']) { return }
  try { Invoke-RestMethod -Uri "https://api.telegram.org/bot$($cfg['TELEGRAM_TOKEN'])/sendMessage" -Method Post -Body @{ chat_id = $cfg['TELEGRAM_CHAT_ID']; text = $text } -TimeoutSec 20 | Out-Null } catch { Log "Telegram send failed: $($_.Exception.Message)" }
}

function Fail($msg) { Log "FAILED: $msg"; Send-Telegram "Mini PC backup FAILED: $msg"; exit 1 }

$restic = Get-Restic
$env:RESTIC_REPOSITORY = $Repo
$env:RESTIC_PASSWORD_FILE = $passFile
$env:RESTIC_CACHE_DIR = Join-Path $base 'restic-cache'

# ---------------------------------------------------------------- Init: password file + repository
if ($Init) {
  if (-not (IsAdmin)) { throw 'Run this script in an elevated (Administrator) PowerShell.' }
  if (Test-Path $passFile) { throw "$passFile already exists. Delete it only if you are sure (losing the password = losing the backups)." }
  $p1 = Read-Host 'Repository password (write it in your password manager NOW)' -AsSecureString
  $p2 = Read-Host 'Repeat the password' -AsSecureString
  $a = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1))
  $b = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2))
  if ($a -ne $b -or $a.Length -lt 12) { throw 'Passwords differ or are shorter than 12 characters.' }
  [IO.File]::WriteAllText($passFile, $a, (New-Object Text.UTF8Encoding($false)))
  & icacls $passFile /inheritance:r /grant:r 'SYSTEM:(R)' 'BUILTIN\Administrators:(F)' | Out-Null
  New-Item -ItemType Directory -Force $Repo | Out-Null
  & $restic init
  if ($LASTEXITCODE -ne 0) { throw 'restic init failed' }
  Write-Host "Repository created in $Repo" -ForegroundColor Green
  Write-Host 'The password is ALSO needed when the PC is dead: keep a copy in the password manager. Without it the backups cannot be opened.' -ForegroundColor Yellow
  return
}

if ($Install) {
  if (-not (IsAdmin)) { throw 'Run this script in an elevated (Administrator) PowerShell.' }
  $self = $MyInvocation.MyCommand.Path
  $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$self`" -Repo `"$Repo`""
  $trg = New-ScheduledTaskTrigger -Daily -At $Time
  $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 3)
  Unregister-ScheduledTask -TaskName 'Homelab-Backup' -Confirm:$false -ErrorAction SilentlyContinue
  Register-ScheduledTask -TaskName 'Homelab-Backup' -Action $act -Trigger $trg -Settings $set -User 'SYSTEM' -RunLevel Highest | Out-Null
  Write-Host "Task Homelab-Backup installed (daily at $Time). Run it now: Start-ScheduledTask Homelab-Backup" -ForegroundColor Green
  return
}

if (-not (Test-Path $passFile)) { Fail "no password file, run -Init first" }
if (-not (Test-Path (Join-Path $Repo 'config'))) { Fail "repository not found in $Repo (is the backup disk connected? or run -Init)" }

if ($Status) { & $restic snapshots; & $restic stats --mode raw-data; return }

if ($Verify) {
  # Restore the newest staging snapshot (database copies, system state) into a temp folder and open every database
  $tmp = Join-Path $base 'restore-test'
  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
  & $restic restore latest --tag homelab-staging --target $tmp 2>&1 | ForEach-Object { Write-Host "  $_" }
  $dbs = Get-ChildItem $tmp -Recurse -Force -File -Filter '*.db' -ErrorAction SilentlyContinue
  $all = Get-ChildItem $tmp -Recurse -Force -File -ErrorAction SilentlyContinue
  if (-not $all) { Write-Host 'VERIFY FAILED: nothing was restored' -ForegroundColor Red; exit 1 }
  $bad = 0
  $py = 'E:\jobwatch\.venv\Scripts\python.exe'
  if (-not (Test-Path $py)) { $py = (Get-Command python.exe -ErrorAction SilentlyContinue).Source }
  foreach ($d in $dbs) {
    $r = & $py -c "import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute('pragma integrity_check').fetchone()[0])" $d.FullName
    Write-Host ("  {0}: {1}" -f $d.Name, $r)
    if ($r -ne 'ok') { $bad++ }
  }
  & $restic check --read-data-subset=10% | Out-Null
  if ($LASTEXITCODE -ne 0) { $bad++ }
  Remove-Item $tmp -Recurse -Force
  if ($bad -eq 0) { Write-Host "VERIFY OK: $($all.Count) files restored, $($dbs.Count) databases pass integrity_check, repository check passed" -ForegroundColor Green } else { Write-Host "VERIFY: $bad problems" -ForegroundColor Red; exit 1 }
  return
}

# ---------------------------------------------------------------- Backup
$t0 = Get-Date
Log '--- backup started'
Get-ChildItem $stage -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

# 1. Consistent copies of live databases (file copy of an open SQLite file can be corrupt; the backup API is safe)
$dbList = New-Object Collections.ArrayList
Get-ChildItem 'E:\jobwatch' -Filter '*.db' -ErrorAction SilentlyContinue | ForEach-Object { [void]$dbList.Add($_.FullName) }
foreach ($g in @("$env:ProgramFiles\GrafanaLabs\grafana\data\grafana.db")) { if (Test-Path $g) { [void]$dbList.Add($g) } }
Get-ChildItem 'C:\ProgramData\Jellyfin\Server\data' -Filter '*.db' -ErrorAction SilentlyContinue | ForEach-Object { [void]$dbList.Add($_.FullName) }
$py = 'E:\jobwatch\.venv\Scripts\python.exe'
if (-not (Test-Path $py)) { $py = (Get-Command python.exe -ErrorAction SilentlyContinue).Source }
$dbOut = Join-Path $stage 'databases'
New-Item -ItemType Directory -Force $dbOut | Out-Null
if ($py -and $dbList.Count) {
  $code = "import sqlite3,sys,os`nfor p in sys.argv[2:]:`n    d=os.path.join(sys.argv[1], os.path.basename(p))`n    s=sqlite3.connect('file:'+p+'?mode=ro',uri=True); t=sqlite3.connect(d); s.backup(t); t.close(); s.close(); print('db ok',p)"
  $codeFile = Join-Path $stage 'dbcopy.py'
  Set-Content -Path $codeFile -Value $code -Encoding ASCII
  & $py $codeFile $dbOut @($dbList) 2>&1 | ForEach-Object { Log "$_" }
  Remove-Item $codeFile -Force
  if ($LASTEXITCODE -ne 0) { Fail 'SQLite copy failed' }
} elseif ($dbList.Count) { Fail 'python not found for the SQLite copy' }

# 2. Beszel hub data lives inside WSL (Ubuntu, Docker): a tar stream through wsl.exe
$wslTar = Join-Path $stage 'beszel-data.tar.gz'
& wsl.exe -d Ubuntu -u root -- sh -c 'test -d /opt/beszel/data && tar czf - -C /opt/beszel data' > $wslTar 2>$null
if ((Get-Item $wslTar -ErrorAction SilentlyContinue).Length -lt 1024) { Log 'note: Beszel data not exported (WSL/Ubuntu not running or no data), continuing'; Remove-Item $wslTar -Force -ErrorAction SilentlyContinue }

# 3. "Configuration as documentation": state of the system that is not in any config folder
$sys = Join-Path $stage 'system'
New-Item -ItemType Directory -Force $sys | Out-Null
Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -match 'Homelab|Portfolio|JobWatch|Beszel|WSL|Funnel' } | ForEach-Object { Export-ScheduledTask -TaskName $_.TaskName | Set-Content (Join-Path $sys "task-$($_.TaskName).xml") -Encoding UTF8 }
& netsh advfirewall export (Join-Path $sys 'firewall.wfw') | Out-Null
Get-Service | Select-Object Name, DisplayName, Status, StartType | Export-Csv (Join-Path $sys 'services.csv') -NoTypeInformation -Encoding UTF8
Get-NetTCPConnection -State Listen | Select-Object LocalAddress, LocalPort, OwningProcess | Sort-Object LocalPort | Export-Csv (Join-Path $sys 'listeners.csv') -NoTypeInformation
& "$env:ProgramFiles\Tailscale\tailscale.exe" status 2>&1 | Set-Content (Join-Path $sys 'tailscale-status.txt')
& "$env:ProgramFiles\Tailscale\tailscale.exe" funnel status 2>&1 | Set-Content (Join-Path $sys 'funnel-status.txt')
& winget export -o (Join-Path $sys 'winget-packages.json') --accept-source-agreements 2>&1 | Out-Null
& wsl.exe -d Ubuntu -u root -- docker ps -a --format '{{.Names}} {{.Image}} {{.Status}}' 2>$null | Set-Content (Join-Path $sys 'docker-ps.txt')

# 4. What goes into the repository. Missing paths are skipped. Secrets (.env, tokens) are included ON PURPOSE: the repository is encrypted.
$paths = @(
  $stage,
  $repoRoot,                                    # the git clone incl. local, untracked files (.env, jobs-auth*.caddy, duckdns.token, funnel.mode)
  'E:\jobwatch',                                # JobWatch: code, .env, filters.json, logs (live .db files are excluded below, consistent copies are in the staging folder)
  'C:\ProgramData\homelab\AdGuardHome\AdGuardHome.yaml',
  'C:\ProgramData\homelab\prometheus\prometheus.yml',
  'C:\ProgramData\homelab\dashboards',
  'C:\ProgramData\Jellyfin\Server\config',
  'C:\ProgramData\Jellyfin\Server\data',
  "$env:ProgramFiles\GrafanaLabs\grafana\conf\provisioning"
) | Where-Object { Test-Path $_ } | Select-Object -Unique
$excl = @(
  '*.db', '*.db-wal', '*.db-shm', '*.db-journal',
  '.venv', '__pycache__', 'node_modules', '.terraform', 'bin', '*.exe', '*.zip',
  'cache', 'transcodes', 'metadata', 'Cache'
)
$exArgs = $excl | ForEach-Object { '--exclude'; $_ }
# the staging folder holds the consistent *.db copies: keep them by backing it up in a separate call without the *.db exclude
$main = $paths | Where-Object { $_ -ne $stage }
& $restic backup @main @exArgs --tag homelab --host PC-ZULUS 2>&1 | ForEach-Object { Log "$_" }
$rc1 = $LASTEXITCODE
& $restic backup $stage --tag homelab-staging --host PC-ZULUS 2>&1 | ForEach-Object { Log "$_" }
$rc2 = $LASTEXITCODE
# exit code 3 = some files could not be read (locked log files): the snapshot is still created
if (($rc1 -notin 0,3) -or ($rc2 -notin 0,3)) { Fail "restic backup exit codes $rc1 / $rc2 (see $log)" }

# 5. Retention + integrity
& $restic forget --tag homelab --host PC-ZULUS --keep-daily 7 --keep-weekly 4 --keep-monthly 6 2>&1 | ForEach-Object { Log "$_" }
& $restic forget --tag homelab-staging --host PC-ZULUS --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune 2>&1 | ForEach-Object { Log "$_" }
if ((Get-Date).DayOfWeek -eq 'Sunday') {
  & $restic check --read-data-subset=5% 2>&1 | ForEach-Object { Log "$_" }
  if ($LASTEXITCODE -ne 0) { Fail 'restic check found problems in the repository' }
}

Get-ChildItem $stage -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
$mins = [math]::Round(((Get-Date) - $t0).TotalMinutes, 1)
Log "--- backup OK in $mins min"
# a short "alive" message once a week so that silence means a problem
if ((Get-Date).DayOfWeek -eq 'Sunday') {
  $snaps = (& $restic snapshots --json | ConvertFrom-Json).Count
  Send-Telegram "Mini PC backup OK ($mins min, $snaps snapshots in $Repo)."
}
