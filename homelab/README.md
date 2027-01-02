# Homelab on the Windows mini PC

Phase 1 (no virtualization needed): `phase1.ps1` creates the folder layout on the spare SSDs and installs
Jellyfin (media server) and Grafana (dashboards). Both are reachable only through Tailscale; only the
portfolio is published on the internet (Tailscale Funnel).

Next phases: AdGuard Home as DNS (set as the Tailscale nameserver, because the router is not accessible),
Prometheus + windows_exporter for Grafana, then Docker / VMs once virtualization is enabled in the BIOS.

Phase 2: `phase2-metrics.ps1` installs windows_exporter and Prometheus (loopback only, 90 days of history)
and provisions a "Mini PC" dashboard in Grafana (`dashboards/mini-pc.json`).

## AdGuard Home (DNS filtering, dashboard on :3001, Tailscale only)

```powershell
powershell -ExecutionPolicy Bypass -File .\homelab\adguard.ps1          # download, firewall, setup wizard on :3001
# finish the wizard from a device on Tailscale: http://<tailscale-ip>:3001
powershell -ExecutionPolicy Bypass -File .\homelab\adguard.ps1 -Finish  # install as a Windows service
```

Then in the Tailscale admin console: DNS -> Add nameserver -> the mini PC's Tailscale IP -> Override local DNS.
DNS filtering does not block YouTube / YouTube Music in-app ads (they use the same domains as the video).

## Autostart after a power cut / reboot

```powershell
powershell -ExecutionPolicy Bypass -File .\homelab\autostart.ps1
```

Registers JobWatch tasks (server at boot, collection twice a day, Djinni every 30 min), sets AdGuard/Grafana/Jellyfin/Tailscale services to Automatic with restart-on-failure, and prints a report.
The PC itself powering on after a power cut is a BIOS setting ("After Power Loss / AC Power Recovery = Power On"), see below.

## Hub page (one page with all services and live status)

Copy `homelab/hub/hub.html` to `E:\jobwatch\site\hub.html`; it is then served by JobWatch at `http://<tailscale-ip>:8080/hub.html`.

## Backup (restic, encrypted, daily) and HTTPS certificates

Details and restore steps: [BACKUP.md](BACKUP.md).

```powershell
powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Init      # once: password + repository on I:\backup\restic
powershell -ExecutionPolicy Bypass -File homelab\backup.ps1 -Install   # daily task, Telegram alert on failure
powershell -ExecutionPolicy Bypass -File homelab\certs.ps1 -Install    # HTTPS for internal services
```

`certs.ps1` gets a real Let's Encrypt certificate through `tailscale cert` (enable "HTTPS Certificates" on the DNS page of the
Tailscale admin console first) and runs a second Caddy (`deploy/windows/Caddyfile.tailnet`) that listens only on the
Tailscale IP: hub `:8444`, Grafana `:3443`, AdGuard `:3444`, Jellyfin `:8097`, Beszel `:8091`. The certificate is renewed
weekly (task `Homelab-CertRenew`). The public site keeps its Funnel certificate (managed by Tailscale).
