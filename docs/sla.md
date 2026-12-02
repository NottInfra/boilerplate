---
title: SLA
type: sla
status: current
updated: 2026-12-02
---

# SLA

Reliability objectives for services derived from this boilerplate. This template does **not** assert a customer contractual SLA until a derived project defines one.

## Contracts (source of truth in-repo)

Synthetic uptime agreements live in [`contracts/synthetics/`](../contracts/synthetics/) and are pushed to **uptime-svc** with `./cmd/apply-synthetic-sla.ps1`.

Example shape (domains are **not** authored here — injected from `project.cfg` `public.domains`):

```yaml
apiVersion: uptime.nottinfra.co.uk/v1
name: Example SLA
applies_to:
  tenants: ["*"]
availability:
  target: 99.9
  maintenance_minutes: 120
  period: 30d
  evaluation: rolling
paths:
  - "/api/v1/health"
```

See `.cursor/rules/contracts.mdc`.

## SLIs / measurement

| SLI | Measurement | Notes |
|-----|-------------|-------|
| HTTPS path availability | Prometheus `probe_success` for `https://{domain}{path}` | Blackbox / synthetic probes for declared paths |
| Maintenance (503) minutes | Prometheus `probe_http_status_code == 503` | Only 503s consume `maintenance_minutes` |
| Evaluation | uptime-svc window: chargeable downtime vs budget from `target`/`period` | Breaches → Alertmanager (`SLABreach`) |

### Breach vs maintenance (separate pots)

- **Breach budget** comes from `availability.target`: `(1 − target/100) × period`.
- **Maintenance allowance** is `availability.maintenance_minutes` and only tracks HTTP 503s.
- All observed 503 minutes are credited out of breach math: `chargeable = total_downtime − observed_503`.
- SLA met when `((period − downtime + observed_503) / period) × 100 ≥ target` (equivalently `chargeable ≤ breach budget`).
- `maintenance_over` is recorded when `observed_503 > maintenance_minutes` — that is **not** an SLA breach by itself.
- Every evaluation still records total downtime, observed 503, chargeable, breach budget, effective availability, and maintenance over.

## Related docs

- Dashboards for probe/health views: [dashboards.md](dashboards.md)
- Alert response: [alerts.md](alerts.md)
- Domain/DNS operations: [operations.md](operations.md)
