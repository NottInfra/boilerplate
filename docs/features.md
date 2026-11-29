---
title: Features
type: features
status: current
updated: 2026-11-29
---

# Features

Capabilities of **this boilerplate template**. A derived service must replace examples with its own product features. Commercial entitlement is documented in [licensing.md](licensing.md), not here.

## Implemented (template)

- Project manifest (`project.cfg`) and signed on-prem endpoint config (`settings.cfg`).
- Env / Vault apply, DB bootstrap, DNS, CDN, dashboards and alerts apply scripts under `cmd/`.
- Release pipeline scripts under `release/` (build, SAST/SCA scanners, registry push patterns).
- Example licensing policy under `contracts/licenses/` and apply via `apply-licenses.ps1`.
- Example synthetic SLA under `contracts/synthetics/` and apply via `apply-synthetic-sla.ps1`.
- Blackbox target publish via `apply-synth-monitoring.ps1`.
- Cursor rules for platform integrations (licensing, uptime contracts, messaging, ingest, sessions, telemetry).

## Planned / proposed

None recorded for the template itself. Derived services should list product roadmap items here and mark them `proposed` until shipped.

## Limitations

- Placeholder domain `{ DOMAIN}` until the derived project sets real `public.domains`.
- Example licence actions (`invoice.*`, `report.generate`) are illustrative only.
- Example SLA path `/api/v1/health` must match a real probeable path on the derived service.
- Root application `src/` content is template-oriented; treat product behaviour as undefined until the derived service implements it.

## Unsupported

- Claiming ISO 27001 compliance from documentation alone.
- Embedding organisation-wide risk registers or Statement of Applicability in this repo.
