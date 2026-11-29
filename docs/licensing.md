---
title: Licensing
type: licensing
status: current
updated: 2026-11-29
---

# Licensing

Commercial entitlements and usage accounting via **licensing-svc**. Feature existence is listed in [features.md](features.md); entitlement is decided here and in pushed policies.

## Model (template)

| Concept | Meaning |
|---------|---------|
| Implemented feature | Code exists in the derived service |
| Commercially available | Offered to customers under a plan |
| Entitled | Allowed by active policy for that tenant/account |
| Billable usage | Recorded usage events that may count against limits |

This boilerplate ships an **example** policy only. It does not define live commercial plans or prices.

## Contracts (source of truth in-repo)

Policies: [`contracts/licenses/`](../contracts/licenses/)  
Push: `./cmd/apply-licenses.ps1` → licensing-svc `POST /v1/policies` (Keycloak; roles enforced server-side).

See `.cursor/rules/contracts.mdc` for YAML shape. Do not put `id`/`version` in files — the service assigns them.

## Runtime integration (derived services)

When a service consumes licensing-svc:

- Auth: service API key (`Authorization: Bearer …`).
- Typical calls: authorize before privileged work; push usage events after success.
- Client layout and failure/caching rules: `.cursor/rules/add-licensing.mdc`.


Document in this file (per derived service): which actions are checked, which emit usage, cache TTL, and behaviour when licensing-svc is unavailable — without copying the full policy YAML.

## Limits and overages

Example policy uses optional `limits.requests` with periods such as `calendar_month`. Authoritative evaluation is performed by licensing-svc after the policy is pushed.

## Third-party licensing

Not applicable to the template itself. Derived services should list third-party licence obligations here when they ship restricted components.
