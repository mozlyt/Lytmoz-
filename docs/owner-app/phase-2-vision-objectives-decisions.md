# App 01 — Owner / Founder
## Phase 2: Vision, Objectives and Decisions Register

**Status:** Specification and implementation boundary  
**Application:** Lytmoz HQ — App 01 (Owner / Founder)  
**Phase 1:** Existing owner dashboard, approvals, leadership and continuity entry points remain in place.

## 1. Purpose

Give the Owner / Founder one controlled place to define the organisation's direction, translate that direction into measurable objectives, and preserve the reasoning and authority behind important decisions.

This phase is a governance workspace. It is not a replacement for the Board of Directors, CEO / Executive Management, departmental workspaces, accounting, or the existing approval process.

## 2. Scope

### 2.1 Vision and direction
The owner can:
- Record the organisation's vision, mission, purpose and long-term direction.
- Maintain a concise set of strategic principles and priorities.
- Record the intended audience, value proposition and operating boundaries.
- Keep a history of material revisions, including who changed the text and when.
- Mark a statement as draft, active or superseded; only one approved current version should be presented as the active direction.

The system must not invent or auto-approve company strategy. Initial content is entered or explicitly approved by the owner.

### 2.2 Objectives and targets
The owner can:
- Create objectives linked to a strategic priority or vision theme.
- Give each objective a clear outcome, accountable owner, measurement method, target value (where measurable), baseline (if known), target date and status.
- Distinguish organisation-level objectives from department or project execution.
- Review progress updates with their author, date, evidence/reference and explanation.
- Flag an objective as at risk, blocked, achieved, paused or cancelled, with a recorded reason for material status changes.

Rules:
- An objective without an accountable owner is incomplete.
- Unknown baselines and targets remain explicitly “not set”; never fabricate values.
- Progress is not inferred from activity counts. Updates must be supplied by an authorised person or a verified system source.
- The owner can review and approve strategic objectives; operational task assignment remains in the relevant work-management area.

### 2.3 Decisions Register
The owner can record and retrieve material decisions, including:
- Decision title and clear statement.
- Context / problem being addressed.
- Options considered and rationale for the selected option.
- Decision maker and authority basis (owner-reserved, board, delegated executive, or other documented authority).
- Date made, effective date (if different), status and review date (if needed).
- Related objective, department, project or policy reference.
- Follow-up actions, accountable owner and due date.
- Supporting links or evidence references.

Decision lifecycle:
- Draft → Recorded → Under review (where applicable) → Superseded or Reversed.
- A recorded decision is not silently overwritten. Corrections and reversals create a new dated entry linked to the original.
- The register records decisions; it does not grant authority or bypass approval requirements.
- Confidentiality and visibility follow existing role permissions. Board-only or restricted decisions must not become visible to staff or clients.

## 3. Navigation and user experience

Add Phase 2 as three clearly named sections within the existing Owner / Founder app:
1. Vision & Direction
2. Objectives
3. Decisions Register

Preserve the current Admin HQ visual language, mobile layout, owner-only access and existing Owner / Founder navigation. Keep the sections compact and readable on a phone. Provide loading, empty, validation, save-success and save-error states.

Do not move, rename or remove the existing Dashboard, Approvals, Leadership or Continuity pages in this phase.

## 4. Data and security requirements

Before implementation, inspect and document the actual production schema, RLS policies, RPCs and current owner permission checks. This specification defines behaviour, not physical database objects.

- Reuse existing suitable structures only after confirming their semantics and access policies.
- Do not invent table names, columns, RPCs, role values or permission assumptions.
- Do not store secrets or sensitive personal information in these records.
- Enforce owner-only read/write access on the server, not only by hiding UI controls.
- Keep an append-only audit trail for creation, edits, status transitions, approvals, reversals and access-relevant events.
- Preserve existing staff and client access boundaries.
- Do not modify the separate mózlyt AI Video Studio or its database.

## 5. Out of scope

- Board of Directors (App 02) implementation.
- Delegation framework, successor appointment, incapacity procedures or continuity execution beyond existing Phase 1 pages.
- Changes to CEO, executive, department or staff permissions.
- Automatic strategy generation or AI-made decisions.
- Financial commitments, purchases, paid integrations, external notifications or public publishing.
- Production database migrations or production deployment without a separate, exact release approval.

## 6. Acceptance criteria

### Vision
- Owner can create and edit a draft direction statement.
- Owner can explicitly activate a version; prior versions remain retrievable.
- Non-owner accounts cannot read or change owner-only strategy content.

### Objectives
- Owner can create an objective with a named accountable owner and explicit measurement fields.
- Missing baseline/target data is represented as unknown, not zero.
- Progress updates retain author, timestamp and evidence/reference.
- Status changes preserve their history and reason.

### Decisions
- Owner can create, view, search and filter decisions.
- Every recorded decision identifies its decision maker and authority basis.
- Corrections/reversals preserve the original entry and create a linked history record.
- Existing permissions restrict confidential decisions.

### Quality and release
- Automated tests cover validation, lifecycle rules and permission boundaries.
- Isolated test identities verify owner, staff and client access.
- Mobile manual acceptance is completed.
- Production schema changes, if required, are proposed separately with migration, rollback and RLS review.
- Production deployment occurs only after a separate release approval.

## 7. Implementation sequence

1. Inspect current owner app rendering, data access patterns, schema, RLS and audit events.
2. Produce a verified mapping of reusable database structures and identify any gaps.
3. Implement the three sections using existing authorised data structures where safe.
4. Add tests for validation, history, access and lifecycle rules.
5. Review the diff and test evidence.
6. Present any required database migration and production release as separate approval gates.

**Current phase outcome:** this document establishes the agreed functional boundary. It does not claim the three features are implemented or live.
