# Wave A release 3 — Apps 75, 74 and 77 (18 Dec 2026)

Owner approved the Wave A spec (18 Dec 2026). Rebuilt from drafts #107, #106 and #109 on current main.

## What it adds
- **75 Audit & Compliance** (`assets/audit-app.js`, panel `audit`): one read-only search across the governance log and every app's history (31 sources). Filters: dates (max one year), app, person, result, words. Secrets are removed from the details; the owner's private records (vision, decisions, objectives, emergencies — and their HQ activity-log rows) show to the owner only. Downloading results is itself recorded (`audit.export`).
- **74 Security & Access Control** (`assets/security-app.js`, panel `security`): overview from `gov_security_overview`, who holds which permissions (sensitive ones highlighted), temporary admin roles, permissions ending in 14 days, sessions, apps switched off, refused attempts and recent access changes. Actions call the existing `gov_end_grant`, `gov_revoke_admin`, `gov_revoke_sessions` and `gov_set_app`. Giving admin roles stays in Governance (authenticator code).
- **77 System Monitoring** (`assets/monitor-app.js`, panel `monitor`): checks of the database, its protection (RLS), scheduled jobs, workflow rules, connected services, the website, sign-in (`/auth/v1/health`) and the edge functions (`staff-join` answers its own "Not found"). A free daily check runs at 06:07 (`monitor-daily`) and its web answers are collected at 06:12 (`monitor-collect`). "Run checks now" adds three checks from the person's device. Failures land in Needs you.

## Access (no new permission system)
- No new permission keys. Access uses the governance capabilities: `audit` or `security` for 75; `security` for 74 and 77; the owner always.
- Staff holding a capability get the matching workspace buttons (`sc_my_caps`).
- Needs you sources: `ny_security` (74), `ny_monitor` (77).

## Database
- Migration `app75_74_77_audit_security_monitor`: tables `hq_monitor_settings`, `hq_health_checks` (RLS on, no direct access); functions `au_*`, `sc_context`, `sc_my_caps`, `mo_*`, `ny_security`, `ny_monitor`; two pg_cron jobs (only where pg_cron exists). Inner helpers are revoked from signed-in users; nothing is open to anonymous visitors.
- To stop the daily check: `select cron.unschedule('monitor-daily'); select cron.unschedule('monitor-collect');`

## Tests
- `tests/db/audit_security_monitor_test.sql` 60/60; every other DB suite unchanged.
- `tests/ui/audit_security_monitor_ui.py` 58/58 (owner phone + desktop, audit holder, security holder); menu 84/84; regression suites unchanged; contract 272/272.
- Evidence: `docs/evidence/audit-security-monitor/`.

## Live release (18 Dec 2026)
- `20261218075928_app75_74_77_audit_security_monitor` applied with owner approval. Before `2f705a25`; after `24cca6ea` = tested copy (570 functions, rls_off 0, nothing new open to anon). Scheduled jobs `monitor-daily` (06:07) and `monitor-collect` (06:12) created.
- The first real check on live found a defect in the edge-function check: the function's own `{"error":"Not found"}` matched the pattern `%NOT_FOUND%` because `_` is a LIKE wildcard. Fixed by `20261218080048_app77_monitor_function_check_fix` (literal match); the DB test now covers both answers (64/64). After: `dc8ac5ea` = tested copy.
