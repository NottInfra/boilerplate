---
title: Dashboards
type: dashboards
status: current
updated: 2026-11-29
---

# Dashboards

Operational monitoring dashboards. Product usage analytics intent belongs in [analytics.md](analytics.md).

## Inventory (sources in repo)

| File | Platform | Purpose |
|------|----------|---------|
| `dashboards/grafana/overview.json` | Grafana | Technical health (RED + app health) |
| `dashboards/grafana/business-analytics.json` | Grafana | Business/domain metrics panel set |
| `dashboards/opensearch/logging.ndjson` | OpenSearch Dashboards | Log/exception investigation |
| `dashboards/opensearch/security.ndjson` | OpenSearch Dashboards | Security-oriented views when used |

Applied via `./cmd/apply-dashboards.ps1`.

## Naming

Each dashboard is scoped to the project from `project.cfg`:

| Platform | Naming |
|----------|--------|
| Grafana | folder `{project}/{slug}`, dashboard `{project} / {slug} ({ENV})` |
| OpenSearch Dashboards | title `{project} / {slug}` |

## What operators use them for

- **overview:** request rate, errors, latency, availability, dependency/job health, relevant resources.
- **business-analytics:** product KPIs once the derived service defines them (keep schemas in [analytics.md](analytics.md)).
- **logging:** exceptions, app logs, request/audit context, filter by request id / endpoint.
- **security:** login failures, denials, sensitive actions — only when the app emits those events.

## Data sources

Typically Prometheus/OTEL metrics for Grafana and OpenSearch indices/streams for logging dashboards. Exact datasource UIDs live inside the JSON/ndjson exports — do not invent external URLs here.

## Ownership

Service team owns content under `/dashboards`. Platform owns shared Grafana/OpenSearch infrastructure. Update [alerts.md](alerts.md) when a dashboard signal becomes a pageable condition.
