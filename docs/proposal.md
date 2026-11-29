---
title: Proposal
type: proposal
status: current
updated: 2026-11-29
---

# Proposal

## Problem

New application services need a consistent starting point: project identity, signed settings, Vault env, CI/release gates, observability artefacts, and hooks into shared platform services (licensing, uptime, messaging, ingest, and so on). Without a shared template, each service invents incompatible layouts and ops practices.

## Intended users and stakeholders

- Engineers creating or maintaining NottInfra application services.
- Operators using `/cmd` apply scripts and `/release` pipelines.
- Platform owners of licensing-svc, uptime-svc, and related infrastructure.

## Objectives

- Provide a copyable repository shape (`project.cfg`, `settings.cfg`, `src/`, `contracts/`, docs, dashboards, alerts).
- Standardise how services declare licence policies and synthetic SLAs.
- Standardise documentation so derived services remain auditable and operable.

## Scope

**In scope:** template files, documentation standard, contract conventions, apply/release scripts as shipped in this repo.

**Out of scope:** organisation-wide ISMS artefacts; authoritative commercial pricing held only in licensing-svc; cluster inventory owned by `k8-inventory` (referenced, not duplicated here).

## Requirements (template)

- Functional: documentable service identity; licence and SLA contract folders; ops scripts for env, DB, DNS, dashboards, alerts, synth monitoring and SLA push.
- Non-functional: signed `settings.cfg`; secrets outside git; UK-English docs with clear ownership of each document.

## Assumptions and constraints

- Derived projects replace placeholder `public.domains` and project name before production use.
- Keycloak protects operator pushes to licensing-svc and uptime-svc; roles are enforced server-side.
