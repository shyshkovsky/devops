# Backup and restore (mini PC)

**What is protected:** everything that cannot be re-downloaded: the git clone with its local files (`.env`, Caddy auth files),
JobWatch (`E:\jobwatch`: code, `.env`, `filters.json`, SQLite databases), AdGuard Home config, Prometheus config and dashboards,
Grafana database and provisioning, Jellyfin config and library database, Beszel hub data (inside WSL), plus a "system state"
snapshot: scheduled tasks (XML), firewall rules (`.wfw`), services, listening ports, Tailscale/Funnel status, installed
packages (`winget export`), Docker containers.
**What is not:** Windows itself, installed programs (reinstall from the winget list), media files, Prometheus time series.

**How:** [restic](https://restic.net): encrypted (AES-256), deduplicated, incremental snapshots. Repository: `I:\backup\restic`
(external disk). Daily at 04:30 as SYSTEM. Retention: 7 daily, 4 weekly, 6 monthly. Weekly integrity check of 5 % of the data.
SQLite files are copied with SQLite's online backup API (a plain file copy of an open database can be corrupt).
Failures go to Telegram (same bot as the health alerts); on Sundays an "OK" message proves the job is alive.

## Setup (once)

```powershell
# elevated PowerShell in the repo (C:\portfolioc)
powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Init      # asks for a password, creates the repository
powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Install   # daily task
Start-ScheduledTask Homelab-Backup                                       # first backup now
Get-Content C:\ProgramData\homelab\backup\backup.log -Tail 20
powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Verify    # restore test + integrity check
```

**The repository password goes into the password manager immediately.** It is stored on the PC in
`C:\ProgramData\homelab\restic.pass` (readable by SYSTEM/Administrators only), but if the PC dies that copy is gone and
without the password the backups cannot be opened. Never paste it anywhere else.

## Restore

On a fresh Windows (or the same PC), with the backup disk connected:

```powershell
winget install restic.restic
$env:RESTIC_REPOSITORY = 'I:\backup\restic'
$env:RESTIC_PASSWORD = Read-Host 'password'        # typed by you, not stored
restic snapshots                                     # pick a snapshot id (or use "latest")
restic restore latest --tag homelab --target C:\restore
restic restore latest --tag homelab-staging --target C:\restore    # databases + system state
```

restic keeps the original absolute path below the target (`C:\restore\E\jobwatch\...`). Copy what you need back:
`E:\jobwatch`, the repo folder, configs. Databases are in `...\ProgramData\homelab\backup-staging\databases` (replace the
live `.db` files while the service is stopped). Rebuild order: Windows -> Tailscale (same machine name `shyshka`) ->
restore files -> `deploy\windows\install.ps1` -> `homelab\autostart.ps1` -> `homelab\health-alert.ps1 -Install` ->
`homelab\backup.ps1 -Install`. The firewall export can be re-imported with `netsh advfirewall import firewall.wfw`.
Restoring one file: `restic restore latest --target C:\restore --include "E:/jobwatch/filters.json"`.

## Good practice still open

- A restore test (`-Verify`) after the first backup and then monthly.
- The disk `I:` sits in the same room as the PC: for fire/theft add an off-site copy (`rclone` to any free cloud storage, the data is already encrypted).
- A full system image is a separate, optional layer: `wbadmin start backup -backupTarget:I: -include:C: -quiet` (Windows Server-style image, restores the whole OS).
