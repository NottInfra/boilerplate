---
title: Analytics
type: analytics
status: draft
updated: 2026-11-29
---

# Analytics

Product analytics for **derived services**. This boilerplate does not define a product event catalogue.

Keep this distinct from operational RED/OTEL metrics documented in [dashboards.md](dashboards.md).

## Implemented in template

- Grafana export `dashboards/grafana/business-analytics.json` exists as a **panel shell** for business metrics once a derived service defines them.
- Optional Google Analytics / Search Console helpers via `./cmd/apply-google-observability.ps1` when configured.

## To be filled by derived services

| Topic | Content |
|-------|---------|
| Events / schemas | Names, properties, when emitted |
| Collection | Client/SDK, server emit, batching |
| Destinations | GA4, Matomo, OpenReplay, etc. (only if wired) |
| Retention | As configured in those systems |
| Personal data | Fields that may identify users; consent/privacy notes |

## Explicitly not here

- Infrastructure metrics, logs, traces, and ops alerts ([dashboards.md](dashboards.md), [alerts.md](alerts.md)).
- Licence usage accounting ([licensing.md](licensing.md)) — billable usage is not the same as product analytics funnels.
