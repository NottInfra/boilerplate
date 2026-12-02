---
title: Operations
type: operations
status: current
updated: 2026-11-30
---

# Operations

`/cmd` and `/release` are separate — each dotsources only its own `lib/*.ps1` (no cross-imports).

Dashboards and alerts: see [dashboards.md](dashboards.md) and [alerts.md](alerts.md). Do not duplicate their inventories here.

## Apply scripts (`/cmd`)

| Script | Purpose |
|--------|---------|
| `apply-alerts.ps1` | OpenSearch Dashboards + Grafana alert rules |
| `apply-dashboards.ps1` | OpenSearch streams + dashboards |
| `apply-db.ps1` | `assets/db.sql` (creates DB if missing) |
| `apply-env.ps1` | Push env files → Vault |
| `apply-commit.ps1` | Commit + push to live/test remotes (new/existing branch, optional PR) |
| `apply-dns.ps1` | Apply `public.dns.*` via Spaceship (or NetBird for INTERNAL) |
| `apply-cdn.ps1` | CDN hostname + MinIO publish helpers |
| `apply-google-observability.ps1` | GA4 / Search Console helpers |
| `apply-licenses.ps1` | `contracts/licenses/*.yml` → licensing-svc |
| `apply-synthetic-sla.ps1` | `contracts/synthetics/*.yml` → uptime-svc (+ domains from `project.cfg`) |
| `apply-dependencies.ps1` | `project.cfg` dependencies + maintenance → maintenance-svc |
| `apply-maintenance.ps1` | Enter/leave HTTP maintenance (multi-select related services) via maintenance-svc |
| `apply-k6-workflows.ps1` | `contracts/k6.yml` + `testing/k6/*.js` → k6-svc (`test.` hosts) |
| `refresh-boilerplate.ps1` | Soft-pull boilerplate updates |

## Release pipeline (`/release`)

`build` → `unit-test` → `gitleaks` → `semgrep` → `syft` → `grype` → `trivy` → `sonar` → `push` (live only). Deploy retags and pushes the release image.

Finding-producing steps can import to Defect Dojo and emit summaries to OpenSearch (`{project}-findings`).

## Environments

| Channel | Typical remote | Notes |
|---------|----------------|-------|
| development | local | Local workstation |
| test | GitLab develop (see `project.cfg`) | `release/test.ps1` |
| live | GitHub main | `release/production.ps1` |

## Troubleshooting

- **UNSIGNED_SETTINGS_CFG:** resign `settings.cfg` before apply scripts will load it.
- **Licence/SLA/dependencies push 401/403:** complete Keycloak browser login; confirm the operator has the server-required role.
- **Missing domains on SLA apply:** set real `public.domains` in `project.cfg` (not `{ DOMAIN}` placeholders).
