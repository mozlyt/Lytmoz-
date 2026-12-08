# Lytmoz Product Implementation Backlog

## Purpose
Translate the 30-day operating model into a staged product backlog. The current application is an existing website, HQ dashboard and client portal. This backlog is an implementation specification, not a statement that capabilities are already complete.

Before coding each item, inspect the current UI, JavaScript, database schema, Row Level Security policies and existing workflows. Reuse working foundations. Do not invent tables, columns, roles or RPCs based on this document.

## Priority 0 — prove the current workflow
Outcome: one test client, one HQ user, one staff user and one delivery assignment can complete a controlled test journey in an isolated local/test environment.

- [ ] Inventory current pages, screens, tables, policies, RPCs and Edge Functions.
- [ ] Map current user roles to actual stored role values and permission checks.
- [ ] Document current lead/client/project/task/invoice/payment relationships.
- [ ] Identify missing schema and UI links without changing production.
- [ ] Establish a safe test environment and test identities.
- [ ] Write a workflow test: lead → qualification → proposal → client confirmation → project → assignment → submission → review → client acceptance → invoice/payment reconciliation → closure.
- [ ] Record known gaps and owner decisions.

Gate: no production migration or deployment. If repository lacks a complete ordered migration history, do not fabricate one from memory or copy production data into a test repository.

## Priority 1 — people and access
Outcome: staff can be invited, onboarded and see only permitted work.
- [ ] Role/permission matrix covering owner, manager/operations, sales, marketing, delivery and client.
- [ ] Invitation and acceptance lifecycle, expiry and replay protection.
- [ ] Deactivation and access-revocation path.
- [ ] Worker profile with skills, service categories, availability and status, limited to necessary information.
- [ ] Individual accounts and least-privilege RLS.
- [ ] Audit events for invitations, role changes and deactivation.

Acceptance checks: staff cannot read unrelated client records; clients cannot see another client's leads, projects, files, invoices or messages; users cannot grant themselves elevated roles; expired/reused invitation tokens fail safely.

## Priority 2 — lead and sales pipeline
Outcome: every prospect has an owner, stage and next action.
- [ ] Lead creation with source, organisation/contact, assigned owner and next-action date.
- [ ] Stage transitions with validation and change history.
- [ ] Duplicate detection / merge process.
- [ ] Follow-up queue and overdue indicators.
- [ ] Qualification notes and consent/opt-out handling.
- [ ] Proposal records linked to an approved service offer and version.
- [ ] Conversion to client/project without retyping core details.

Acceptance checks: a lead cannot be marked won without required commercial acceptance fields; leads are visible only to permitted staff; every open lead has an owner and next action; material stage changes are auditable.

## Priority 3 — project and task delivery
Outcome: confirmed work becomes assigned, trackable delivery.
- [ ] Project creation from accepted proposal.
- [ ] Project owner, client, scope, milestones, due date and status.
- [ ] Task assignment with one accountable assignee, reviewer and due date.
- [ ] Status transitions and blocked reason.
- [ ] File submission and secure access.
- [ ] Separate internal review and client acceptance.
- [ ] Change-request workflow for out-of-scope work.
- [ ] Notifications for assignment, due date, review and client update.

Acceptance checks: work cannot start without required confirmation/payment milestone; assignee cannot approve own deliverable; project cannot close before required acceptance and financial closeout; a change request cannot silently alter scope.

## Priority 4 — finance and reporting
Outcome: management sees actual commercial status.
- [ ] Invoice creation from approved proposal/project terms.
- [ ] Payment verification/reconciliation linked to invoice and client.
- [ ] Duplicate payment-reference and overpayment protection.
- [ ] Refund/adjustment event trail.
- [ ] Role-restricted finance actions.
- [ ] Dashboard for invoiced, verified paid, overdue and refunded amounts.
- [ ] Basic offer-level direct-cost and margin reporting.

Acceptance checks: payment state is based on trusted provider/server verification, not browser assertion; duplicate references are rejected or idempotently recognised for the same transaction; amount/currency/client/invoice are cross-checked; refunds preserve history; clients see only their own financial records.

## Priority 5 — communications and operational visibility
- [ ] Lead/project activity timeline.
- [ ] In-app notification inbox with read state.
- [ ] Email or other notification integration only after provider, privacy and cost review.
- [ ] Daily task and follow-up views.
- [ ] Manager exception dashboard.
- [ ] Exportable operational report with access controls.

## Non-functional requirements
- Mobile-first usability for the initial team.
- Loading, empty, error and permission-denied states.
- Accessible labels and keyboard support where applicable.
- No secrets in frontend code or Git history.
- Server-side authorisation for every sensitive operation.
- Audit trail for material changes.
- Backups and tested restore procedure before relying on production records.
- Privacy notice accurately describes processors and data flows.
- Error logging that does not leak personal data or secrets.

## Testing layers
1. Static source checks (npm test) — fast checks only.
2. Unit tests for pure business rules.
3. Local database integration tests with isolated test credentials.
4. Auth/RLS tests using separate HQ, staff and client identities.
5. Browser end-to-end tests for the complete journey.
6. Manual mobile usability and operational acceptance.
7. Production release checklist and owner approval.

A green static test suite does not prove database, authorisation, payment or browser behaviour.

## Release gates
- Gate A — specification: current schema and permissions mapped.
- Gate B — isolated test: automated and manual tests pass without production data.
- Gate C — review: security, privacy, finance and operational review completed.
- Gate D — owner approval: explicit approval for the exact production SQL/deployment/publication action.
- Gate E — monitored release: backup/rollback plan, post-release verification and incident owner.

No gate authorises the next automatically.
