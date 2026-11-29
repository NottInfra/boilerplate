---
title: Documentation
type: readme
status: current
updated: 2026-11-29
---

# Documentation

**Service:** boilerplate (application-layer template)  
**Type:** service template (`project.cfg` → `type: service`)  
**Status:** template / reference for NottInfra services  
**Ownership:** NottInfra

This repository is the reusable starting point for application services. It is not a production product with its own customer-facing domain until a project is derived from it and `project.cfg` / contracts are filled in.

## Overview

Boilerplate provides shared layout and workflows: `src/`, `contracts/`, `cmd/` / `release/`, Vault-backed env, signed `settings.cfg`, Grafana/OpenSearch dashboards and alerts, and integrations with platform services (licensing-svc, uptime-svc, blackbox synthetic monitoring, and others via Cursor rules under `.cursor/rules/`).

## Documents

| Document | Purpose |
|----------|---------|
| [Proposal](proposal.md) | Why this template exists |
| [Features](features.md) | What the template provides |
| [Architecture](architecture.md) | How the layout and pipelines fit together |
| [Security](security.md) | Security controls in the template |
| [Operations](operations.md) | Deploy, configure and operate |
| [Dashboards](dashboards.md) | Monitoring dashboards |
| [Alerts](alerts.md) | Alert definitions and response |
| [SLA](sla.md) | Reliability objectives and uptime contracts |
| [Analytics](analytics.md) | Product analytics vs ops metrics |
| [Licensing](licensing.md) | Commercial entitlements via licensing-svc |

## Related paths

- Contracts: [`../contracts/`](../contracts/) — see `.cursor/rules/contracts.mdc`
- Dashboard sources: [`../dashboards/`](../dashboards/)
- Alert sources: [`../alerts/`](../alerts/)
