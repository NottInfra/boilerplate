---
title: Architecture
type: architecture
status: current
updated: 2026-11-29
---

# Architecture

## Overview

Boilerplate is a **service template**. Derived services typically place application code under `src/`, declarative contracts under `contracts/`, Kubernetes/ops helpers under `cmd/` and `release/`, and observability exports under `dashboards/` and `alerts/`.

```text
src/                 Application (language-specific; Go common in NottInfra services)
contracts/licenses/  Policies pushed to licensing-svc
contracts/synthetics/ SLA contracts pushed to uptime-svc
cmd/                 Operator apply scripts (env, db, dns, dashboards, …)
release/             CI/CD pipeline steps and libs
dashboards/          Grafana + OpenSearch dashboard sources
alerts/              Alert monitor/rule sources
docs/                Service documentation (this tree)
```

## Components and responsibilities

| Area | Responsibility |
|------|----------------|
| `project.cfg` | Project name, remotes, public domains, ingress/DNS |
| `settings.cfg` | Non-secret endpoints (CLUSTER/PUBLIC); must be TUF/CMS signed |
| `.env*` | Secrets and per-env values → Vault via `apply-env.ps1` |
| `contracts/` | Declarative licence and SLA agreements (see `.cursor/rules/contracts.mdc`) |
| `src/utils/telemetry` | OTEL logging/metrics/traces when present (see telemetry rule) |

## External dependencies (platform)

Verified integration points used by scripts/rules in this repo:

| Dependency | Role |
|------------|------|
| licensing-svc | Authorise actions; ingest usage; store policies from `contracts/licenses/` |
| uptime-svc | Evaluate SLA contracts from `contracts/synthetics/`; alert on breach |
| Prometheus / blackbox | Synthetic HTTPS probes (`apply-synth-monitoring.ps1`) |
| Alertmanager | Release and SLA breach notifications (routing elsewhere, e.g. Telegram) |
| Vault | Runtime secrets (`secret/{ENV}-{project}`) |
| Keycloak | Operator browser login for contract/policy push |
| OpenSearch / Grafana | Logs, findings, dashboards, monitors |

## Data flows (template)

1. **Licence push:** operator → Keycloak token → licensing-svc `POST /v1/policies` with YAML from `contracts/licenses/`.
2. **SLA push:** operator → Keycloak token → uptime-svc `POST /v1/contracts` with YAML from `contracts/synthetics/` plus domains from `project.cfg`.
3. **Runtime licence checks (derived services):** app API key → licensing-svc authorize / events (see `add-licensing.mdc`).
4. **Synthetic monitoring:** domains → `blackbox-targets` repo → Prometheus probes → uptime-svc evaluation.

## Persistence

- Application DB: `{project}-{ENV}` via `apply-db.ps1` / `assets/db.sql` when the derived service defines a schema.
- Licence and SLA state of record after push: licensing-svc and uptime-svc databases — not this repository.

## Resilience (template expectations)

Derived services should document their own retries, caches and degradation. For licensing clients, failure/caching behaviour is specified in `.cursor/rules/add-licensing.mdc`. Uptime evaluation and Alertmanager dedupe behaviour live in uptime-svc, not in this template’s application code.
