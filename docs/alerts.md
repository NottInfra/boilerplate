---
title: Alerts
type: alerts
status: current
updated: 2026-11-29
---

# Alerts

Alert definitions for this service. Broader incident process: [operations.md](operations.md). SLA breach routing from uptime-svc also uses Alertmanager — see [sla.md](sla.md).

## Sources in repo

| File | System | Notes |
|------|--------|-------|
| `alerts/opensearch.json` | OpenSearch Alerting monitors | Placeholders `__ENV__`, `__PROJECT__` |
| `alerts/grafana.json` | Grafana rules | Optional; skipped by apply if missing |

Applied via `./cmd/apply-alerts.ps1`.

## Pipeline / cmd failure signalling

CI and cmd steps can emit OpenSearch documents when configured:

- `{project}-pipeline` — `event: pipeline_step`, `pipeline.status: failed`
- `{project}-findings` — `event: pipeline_finding`

Release scanner steps may also post summaries to Alertmanager via `release/lib/AlertManager.ps1` (project-labelled alerts). Exact severities are defined in those step scripts — verify before documenting thresholds.

## Unsigned settings.cfg

`Config` / Yaml signature check throws `[!] UNSIGNED_SETTINGS_CFG: …`. Apply catch blocks record `event: unsigned_settings_cfg` on failure steps.

## Operator response (template)

| Situation | Expected response |
|-----------|-------------------|
| Pipeline / scan alert | Inspect CI logs and Defect Dojo (if used); fix or accept risk per process |
| UNSIGNED_SETTINGS_CFG | Resign `settings.cfg` and re-run the apply script |
| SLABreach (uptime-svc) | See [sla.md](sla.md); check blackbox targets, path health, recent deploys |

Do not invent notification channels or escalation trees not configured in Alertmanager / OpenSearch monitors for this project.
