---
title: Security
type: security
status: current
updated: 2026-11-29
---

# Security

Controls verifiable in this template. Do not treat this file as organisational ISMS evidence.

## Trust boundaries

- **Public / edge:** derived service ingress (EXTERNAL vs INTERNAL in `project.cfg`).
- **Operator workstation:** `/cmd` scripts; Keycloak browser login for licence/SLA push.
- **Cluster:** Vault Agent injection, NetworkPolicies, internal Caddy for INTERNAL hosts.
- **Platform APIs:** licensing-svc (API keys + operator JWT), uptime-svc (operator JWT).

## Authentication and authorisation

- **Service-to-licensing-svc:** Bearer API key (derived services); not Keycloak for normal authorize/events traffic.
- **Operator push (licences / SLAs):** Keycloak Bearer JWT; required roles enforced **on the server** (`licensing:provision` / `uptime:provision` or configured equivalents). Apply scripts must not implement client-side role gates.
- Application authn/z for end users is defined by the derived service — not specified by this template’s example app docs.

## Secrets

- Secrets live in `.env.shared` / `.env.{ENV}` locally and in Vault after `./cmd/apply-env.ps1`.
- `settings.cfg` is non-secret and signature-checked (`settings.cfg.sig`).
- Do not commit real secrets; use `*.example` templates.

## Secure development and dependencies

- Release pipeline includes gitleaks, semgrep, syft, grype, trivy and Sonar steps (see [operations.md](operations.md)).
- Findings can be imported to Defect Dojo when configured.

## Logging and incidents

- OpenSearch logging/security dashboard sources under `dashboards/opensearch/`.
- Security contact for the organisation: see root `SECURITY.md` (`security@nottinfra.co.uk`).
- Incident runbooks for a derived service belong in [operations.md](operations.md); alert response detail in [alerts.md](alerts.md).

## Unverified / out of scope here

- Encryption-at-rest specifics for Postgres/MinIO (platform-owned).
- Formal threat models per derived product (add when the service exists).
