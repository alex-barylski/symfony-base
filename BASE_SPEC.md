# APP_BASE_SPEC

Baseline application spec for downstream Symfony sidecar apps forked from the shared base.

## 1. Purpose

Define a consistent contract for downstream app route structure, authentication behavior, and API exposure so every app can ship with predictable admin, internal JSON, and external API surfaces.

## 2. Scope

This spec applies to downstream business apps (for example billing, CRM, operations apps) that may include:
- EasyAdmin at `/admin`
- First-party app JSON endpoints consumed by Vue/JS frontends
- Optional external partner APIs

## 3. Out of Scope

This spec does **not** define Hub/IdP responsibilities, including:
- Central credential storage
- MFA policy source of truth
- Token issuance protocol details
- JWKS hosting and key lifecycle for the central Hub

Those remain owned by the Hub spec in `SPEC.md`.

## 4. Route Namespace Policy

Use these route namespaces in every downstream app.

- HTML pages: `/resource` (for example `/invoices`, `/customers/123`)
- Admin UI: `/admin/*` (EasyAdmin)
- Internal app JSON (first-party): `/app/*`
- External/public integration API: `/api/*`

### 4.1 Namespace intent

- `/admin/*`
  - Server-rendered operational/admin interface.
  - Reserved for privileged actions and back-office data management.
- `/app/*`
  - Internal JSON surface for first-party web/mobile clients inside your ecosystem.
  - Not a public partner contract.
- `/api/*`
  - Public or partner-facing API contract.
  - Versioned and treated as externally stable.

### 4.2 Resource consistency rule

Use the same resource nouns across surfaces:
- `/invoices` (HTML)
- `/app/invoices` (internal JSON)
- `/api/invoices` (external JSON)

Do not invent different naming for the same business concept across surfaces.

## 5. Authentication and Session Model

### 5.1 `/admin/*`

- Session-based authentication is allowed and expected for EasyAdmin.
- Login should be federated through the central Hub where implemented.
- Local app session is created after successful centralized auth callback.

### 5.2 `/app/*`

- Require authenticated user context for all non-public endpoints.
- Default to JWT bearer auth validated by the downstream app.
- Restrict CORS/origins to first-party clients only.
- No anonymous access by default.

### 5.3 `/api/*`

- Deny by default until client access is explicitly approved.
- Require scoped credentials (JWT claims and/or client credentials per platform policy).
- Enforce tenant/agency/data-scope authorization for every request.

## 6. Authorization Rules

- Enforce authorization at route + domain layers.
- Never rely on frontend visibility for permission checks.
- Privileged/destructive operations must require privileged roles.
- Multi-tenant boundaries must be enforced server-side on every query.

## 7. API Design and Compatibility

### 7.1 `/app/*` compatibility

- Intended for first-party clients.
- May evolve faster than `/api/*`.
- Breaking changes require coordinated client rollout.

### 7.2 `/api/*` compatibility

- Treated as contractual and externally consumable.
- Breaking changes require explicit versioning (for example `/api/v1/*`, `/api/v2/*`).
- Publish deprecation windows before removal.

### 7.3 Response format

- JSON for `/app/*` and `/api/*`.
- Standardize error payload shape per app (single shared format required within each app).
- Use stable machine-readable error codes.

## 8. Abuse Prevention and Security Controls

Apply layered controls to `/app/*` and `/api/*`.

- Rate limiting with burst and sustained thresholds.
- Per-client quotas for premium `/api/*` consumers.
- Optional IP allowlists for sensitive partner integrations.
- Request size/time limits and sane pagination caps.
- Audit logging for auth failures, privilege changes, destructive actions, and unusual access patterns.
- Token revocation strategy (for example token versioning or denylist) for compromised credentials.

## 9. Observability and Audit

Each app must emit structured logs for:
- Authentication success/failure
- Authorization denied events
- CRUD actions on sensitive resources
- Admin actions in `/admin/*`
- Partner API usage and throttling events

Minimum telemetry expectations:
- Request ID tracing
- Client/application identifier in logs where available
- Tenant context in logs where safe and appropriate

## 10. Rollout Guidance for Forked Apps

For new forks:
1. Implement route namespaces before adding business endpoints.
2. Configure firewalls and access control for `/admin`, `/app`, `/api` early.
3. Add baseline rate limits and structured audit logging before production.
4. Mark `/api/*` endpoints as disabled unless explicitly approved for partner use.

For existing apps:
1. New endpoints must follow this spec immediately.
2. Legacy routes should be migrated incrementally with a deprecation plan.

## 11. Acceptance Criteria

A downstream app is compliant when:
- Route namespaces follow this spec.
- `/admin/*` is privileged and protected.
- `/app/*` is authenticated and not open to unrestricted public access.
- `/api/*` is deny-by-default and only enabled for vetted clients.
- Resource naming is consistent across HTML, `/app`, and `/api` surfaces.
- Rate limiting, audit logging, and authorization checks are present for sensitive routes.
- Versioning/deprecation policy exists for any externally exposed `/api/*` endpoints.

