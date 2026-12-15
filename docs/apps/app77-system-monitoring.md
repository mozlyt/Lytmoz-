# App 77 — System Monitoring

## Existing foundation inspected

The Owner / Founder dashboard already exposes the `owner_health()` database summary. No independent monitoring service, heartbeat store, incident register or external uptime provider was found in the inspected repository tree. App 77 therefore adds a safe on-demand operational view instead of claiming external uptime coverage.

## Delivered

A dedicated Owner / Founder → System Monitoring page performs four read-only checks when opened or when the owner taps Refresh:

1. Supabase Auth session availability.
2. HQ database read access using a head/count query on profiles.
3. Governance audit-ledger read access using a head/count query.
4. The existing `owner_health()` database summary.

Each probe reports success/failure, measured browser-side response time and its check timestamp. The owner health snapshot is rendered as returned by the existing RPC. Errors are displayed rather than hidden.

## Safety and accuracy boundaries

- The page uses the currently authenticated HQ session and existing database policies.
- No service-role key, secret or credential is exposed.
- All checks are read-only. No inserts, updates, deletes or RPC mutations.
- Checks are on-demand only: no polling, scheduled heartbeat, notifications or alert delivery.
- Response times include the browser's network path and are not server processing metrics.
- A successful browser check is not an independent public uptime guarantee. The page explicitly identifies this limitation.
- No production monitoring configuration or external service was created.

## Acceptance still required

1. Run App 77 contract tests in CI.
2. Verify the page with an owner account and confirm restricted users cannot access the Owner workspace.
3. Check results on desktop and mobile, including disconnected/offline and denied-permission states.
4. Compare the displayed owner health snapshot against the existing database function's documented return fields.
5. If independent uptime checks, incident alerts, historical metrics or service-level objectives are required, design those as a separate monitored service with an explicit data-retention and notification policy.

## Deployment status

No production database or monitoring settings were changed. This branch is a draft PR and has not been merged or deployed.
