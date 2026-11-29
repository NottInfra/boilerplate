---
title: SLA
type: sla
status: current
updated: 2026-11-29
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
  period: 30d
  evaluation: rolling
paths:
  - "/api/v1/health"
```

See `.cursor/rules/contracts.mdc`.

## SLIs / measurement

| SLI | Measurement | Notes |
|-----|-------------|-------|
| HTTPS path availability | Prometheus `probe_success` for `https://{domain}{path}` | Requires `apply-synth-monitoring.ps1` blackbox targets |
| Evaluation | uptime-svc rolling/calendar window vs `availability.target` | Breaches → Alertmanager (`SLABreach`) |

## Internal vs external

- **Internal engineering objective:** example target 99.9% over 30d rolling on declared paths — illustrative until product owners confirm.
- **External / contractual SLA:** none verified for the boilerplate template itself.

## Related docs

- Dashboards for probe/health views: [dashboards.md](dashboards.md)
- Alert response: [alerts.md](alerts.md)
- Domain/DNS operations: [operations.md](operations.md)
