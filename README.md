# Oleksandr Zhebchuk · IT Support & Systems Engineering

> A hands-on portfolio project and a place to explore my work across IT support, systems administration, networking, and DevOps.

[![Portfolio](https://img.shields.io/badge/Portfolio-live-ff3d00?style=flat-square)](https://shyshka.tailb68320.ts.net)
[![Python](https://img.shields.io/badge/Python-FastAPI-3776AB?style=flat-square&logo=python&logoColor=white)](https://fastapi.tiangolo.com/)
[![Docker](https://img.shields.io/badge/Containers-Docker-2496ED?style=flat-square&logo=docker&logoColor=white)](https://www.docker.com/)

## About this project

This repository powers my multilingual portfolio website **and the home server it runs on**. The site presents my experience supporting business users and maintaining the systems they rely on; the server is my own small production environment, built and operated the way I would do it for a team: everything scripted, monitored, backed up and documented.

The site is a small service stack: a static HTML/CSS/JavaScript frontend, a FastAPI backend with a health endpoint, a contact-form service (email + Telegram) and a helpdesk ticket demo. Docker Compose runs it locally; the same stack also runs on Kubernetes in CI. Live copy: [shyshka.tailb68320.ts.net](https://shyshka.tailb68320.ts.net) (home server), static mirror: [shyshkovsky.github.io/devops](https://shyshkovsky.github.io/devops/).

## What you can explore

- **IT support:** L1–L3 user support, workstation and peripheral troubleshooting, software setup, and account administration.
- **Systems:** Windows Server, Active Directory, Microsoft 365, DNS/DHCP, Linux, and virtualization.
- **Networking:** Cisco and MikroTik, TCP/IP, LAN/WAN, VPN, VLAN, firewalls, and VoIP.
- **Automation and delivery:** Python, PowerShell, Bash, Docker Compose, Kubernetes, Terraform, Nginx, Caddy, and GitHub Actions.
- **Operations:** monitoring and alerting, encrypted backups with tested restores, TLS certificates, DNS filtering, a security audit script (see Home server below).
- **Portfolio:** English, Ukrainian, Czech, Polish, and German language options.

## Architecture

```text
Browser
  ├── Nginx :80
  │    ├── Static portfolio files
  │    ├── POST /api/contact ──> contact service  (email + Telegram notification)
  │    └── /api/*            ──> FastAPI :8000
  └── Nginx :8081 ──> helpdesk ticket demo (FastAPI + SQLite)
```

## Kubernetes and Terraform

The same stack also runs on Kubernetes. Everything is checked on every pull request in GitHub Actions, at no cost:

```text
terraform/cluster   kind cluster + namespace + Secret, then applies the manifests (Terraform)
k8s/base            Deployments, Services, probes, resource limits, non-root and read-only containers, NetworkPolicies
k8s/overlays/kind   image tags and NodePorts for the local / CI cluster (Kustomize)
terraform/github    repository settings and branch protection as code
scripts/k8s-smoke.sh   end-to-end checks against the running cluster
```

Run it yourself (Docker, Terraform, kind and kubectl installed):

```bash
docker build -t devops-demo-backend:ci ./backend
docker build -t devops-demo-contact:ci ./contact-service
docker build -t devops-demo-tickets:ci ./ticket-demo
docker build -f nginx/Dockerfile -t devops-demo-web:ci .

terraform -chdir=terraform/cluster init
terraform -chdir=terraform/cluster apply
./scripts/k8s-smoke.sh        # site on :8080, ticket demo on :8081
terraform -chdir=terraform/cluster destroy
```

The CI workflow `Kubernetes + Terraform` does exactly this on a fresh runner: `terraform fmt` and `validate`, schema validation of the manifests with kubeconform, then an end-to-end run that creates the cluster with Terraform, deploys the stack, runs the smoke test and destroys everything.

The public site itself runs on a home server, described next.

## Home server (Windows mini PC)

No cloud bills and no open router ports: the PC sits behind a dormitory Wi-Fi, so the site is published with **Tailscale Funnel** (outbound WireGuard tunnel) in front of **Caddy**. Details in [`deploy/windows/`](deploy/windows/README.md) and [`homelab/`](homelab/README.md).

```text
Internet ── Tailscale Funnel :443 / :8443 ──> Caddy (127.0.0.1 only)
                                               ├── static site + /api/* (FastAPI, contact service)
                                               └── ticket demo
Tailscale (private) ──> hub, Grafana, AdGuard Home, Jellyfin, Beszel  (HTTPS with Tailscale certificates)
```

| Area | How it is done |
|---|---|
| Deployment | PowerShell installer, a supervisor that restarts crashed services, boot tasks, Funnel setup |
| Monitoring | Grafana + Prometheus + windows_exporter, Beszel, a hub page with live service status |
| Alerting | Telegram alerts (disk, RAM, services, ports, Funnel); Funnel is switched back on automatically if its config disappears |
| Backup | restic: encrypted, deduplicated, daily, SQLite-safe copies, retention policy, restore test (`-Verify`), runbook in [`homelab/BACKUP.md`](homelab/BACKUP.md) |
| Security | Windows Firewall rules limited to Tailscale ranges, read-only audit script (`homelab/audit.ps1`), secrets only in git-ignored `.env` files, basic-auth on private pages |
| TLS | `tailscale cert` + a second Caddy bound to the Tailscale IP, weekly automatic renewal |
| DNS | AdGuard Home as the tailnet DNS (ad/tracker filtering) |

## Run locally

Requirements: Docker and Docker Compose.

```bash
git clone https://github.com/shyshkovsky/devops.git
cd devops
docker compose up --build
```

Open the portfolio at [http://localhost](http://localhost). The backend health endpoint is available through Nginx at [http://localhost/api/health](http://localhost/api/health).

### Contact form and ticket demo

Copy `contact-service/.env.example` to `contact-service/.env` and fill in the Telegram bot token and chat id
and the SMTP credentials (never commit `.env`). Without it the site still runs; the form just reports a delivery
error. The ticket demo is available at [http://localhost:8081](http://localhost:8081) and resets itself every 24 hours.

To stop the services, press `Ctrl+C` and run:

```bash
docker compose down
```

## Project layout

```text
backend/                 FastAPI service and checks
contact-service/         Contact form backend: SMTP email + Telegram bot
ticket-demo/             Helpdesk ticket system demo (own README)
frontend/                Multilingual portfolio interface
nginx/                   Static hosting and API reverse proxy (Docker / Kubernetes)
docker-compose.yml       Local service orchestration
k8s/, terraform/         Kubernetes manifests, kind cluster and GitHub settings as code
scripts/                 End-to-end smoke test for the cluster
deploy/windows/          Home-server deployment: Caddy configs, installer, supervisor, Funnel
homelab/                 Monitoring, alerts, backup, certificates, DNS, audit, hub page
.github/workflows/       CI: backend tests and image build, Kubernetes + Terraform, GitHub Pages
```

## Connect

- **Portfolio:** [shyshka.tailb68320.ts.net](https://shyshka.tailb68320.ts.net) · [GitHub Pages mirror](https://shyshkovsky.github.io/devops/)
- **Email:** [kinagshyshkovsky@gmail.com](mailto:kinagshyshkovsky@gmail.com)
- **LinkedIn:** [linkedin.com/in/shyshkovsky](https://www.linkedin.com/in/shyshkovsky/)
- **GitHub:** [@shyshkovsky](https://github.com/shyshkovsky)
