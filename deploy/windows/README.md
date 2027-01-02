# Windows home-server deployment (no Docker, no VM)

Runs the whole portfolio on a Windows PC: **Caddy** in front of the FastAPI backend, the contact service and the
ticket demo. Services listen on 127.0.0.1 only. The site is published with **Tailscale Funnel**, so no router access,
public IP or certificate handling is needed (the PC is behind a dormitory Wi-Fi). Caddy configs: `Caddyfile.funnel`
(public site, loopback only), `Caddyfile.tailnet` (HTTPS for private services, see `homelab/certs.ps1`).

## Steps (PowerShell as Administrator, in this folder)
1. `.\install.ps1` - installs Python deps and Caddy, registers the boot task `Portfolio-Stack`, starts everything.
2. Fill in `..\..\contact-service\.env` (Telegram token + chat id, SMTP app password), then
   `Stop-ScheduledTask Portfolio-Stack; Start-ScheduledTask Portfolio-Stack`.
3. `powershell -ExecutionPolicy Bypass -File .\setup-funnel.ps1` - installs Tailscale, asks you to sign in (a URL is printed),
   switches Caddy to the loopback-only config and publishes the site at `https://<machine>.<tailnet>.ts.net` and the
   ticket demo at `...ts.net:8443`. Funnel mode is a file switch: delete `funnel.mode` and restart the task to undo it.
4. Check: <http://localhost:8088> (site), <http://localhost:8089> (ticket demo), then the public URL from a phone on mobile data.
5. Optional private page `/jobs/` with a password: `.\set-jobs-auth.ps1`.

## Operations
- Logs: `logs\*.log`, `logs\*.log.err`
- Restart: `Stop-ScheduledTask Portfolio-Stack; Start-ScheduledTask Portfolio-Stack`; stop cleanly with `stop-all.ps1`
- Update the site: `git pull`, then restart the task
- Health alerts, backup and certificates: see `..\..\homelab\README.md`
- Never commit `contact-service\.env`, `jobs-auth*.caddy` or any token (all are ignored by git)

## Alternative: own domain with a forwarded port (legacy)
With router access you can skip Funnel: forward TCP 80, 443 and 8081 to the PC and run `.\install.ps1 -EnableDuckDns`
(pastes a DuckDNS token; Caddy then gets a Let's Encrypt certificate by itself). `update-duckdns.ps1` keeps the record current.
