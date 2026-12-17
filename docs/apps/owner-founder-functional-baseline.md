# App 01 — Owner / Founder: Functional Baseline and Specification

**Department:** Governance & Human Resources  
**Status:** Initial evidence-based baseline; not an implementation sign-off  
**Source inspected:** `admin.html`, `assets/owner.js` on `main`, and the repository's LIEMA architecture proposal.  
**Scope guard:** Preserve the existing Owner App. Phase Two remains Vision & Direction, Objectives and Decisions Register. App 02 — Board of Directors remains on hold.

## 1. What is verified in the current repository

The current `assets/owner.js` identifies the Owner / Founder application and implements these page areas:
- Dashboard
- Approvals
- Leadership
- Continuity
- Monthly report

The current Owner navigation is defined in the `PAGES` array in `assets/owner.js`. The code also has an extension registry, `EXT`, intended to allow additional Phase Two screens to register a loader and renderer without replacing the existing Owner shell.

### Dashboard — observed behaviour
- Loads `owner_health()` and `owner_inbox()`.
- Displays summary areas for People, Work, Money, Clients and Risk.
- Shows pending items and links to Approvals.
- Uses data returned by the backend; the dashboard does not establish from this file alone how every metric is calculated.

### Approvals — observed behaviour
- Loads `owner_inbox()`.
- Renders approval items for payments, work, invitation requests, room posts, reported chats and AI prototypes.
- Uses specific actions and backend calls for each item type.
- Some actions require confirmation or a reason.
- Refreshes the HQ state and reloads the inbox after successful action.

### Leadership — observed behaviour
- Provides links to Owner / Founder, Board of Directors, CEO, Executive Management, Members & invitations, and Authority screens.
- These are navigation links to existing HQ screens; this file alone does not prove every linked screen's full capability.
- Do not interpret the Board link as approval to expand App 02.

### Continuity — observed behaviour
- Shows authenticator-based two-step sign-in status.
- Supports enrolling and removing TOTP factors.
- Describes main and backup device setup.
- Displays the owner's recent activity log from `activity_logs`.
- Includes guidance for recovery if both authenticator devices are lost.
- The exact security guarantees must be checked against backend RPCs, Supabase Auth settings and RLS; UI copy alone is not proof.

### Monthly report — observed behaviour
- Calls `owner_monthly_report` with the first day of the selected month.
- Displays returned vision, objectives, decisions and (when present) current operations health data.
- Includes a downloadable HTML report.
- The UI intentionally displays server-returned figures rather than calculating report business logic in the browser.

## 2. Important evidence boundaries

The following must not be assumed from the inspected files:
- That every dashboard metric is correct or has a verified definition.
- That all leadership destinations are fully implemented or correctly permissioned.
- That all backend RPCs enforce the intended owner-only access.
- That the monthly report database function is deployed in production.
- That Phase Two Vision, Objectives and Decisions screens are implemented.
- That all responsive, accessibility, security and end-to-end tests have passed.

Before implementation, inspect the matching SQL migrations, RPC definitions, RLS policies, relevant screen files, open pull requests and automated tests. Record exact evidence.

## 3. Owner / Founder application purpose

The Owner / Founder application is the owner's governance and oversight workspace. It should help the owner:
1. Understand the health and current state of the enterprise.
2. Review and decide matters requiring owner authority.
3. Understand leadership, appointments and authority structures.
4. Protect continuity of access and review important security activity.
5. Set and maintain enterprise direction through Vision & Direction.
6. Define measurable Objectives and review progress.
7. Record Decisions, rationale, accountability, review dates and follow-up.

The first four items describe the current application areas observed in code. Items 5–7 are the approved Phase Two scope and must be assessed separately for implementation status.

## 4. Phase Two functional definition

### 4.1 Vision & Direction
**Purpose:** Maintain the current approved enterprise vision and its controlled history.

**Minimum workflow to specify:**
- Draft a proposed vision statement and supporting direction.
- Review and approve activation through the authorised owner role.
- Display the currently active vision clearly.
- Preserve previous versions and their effective dates.
- Record who proposed, approved, activated, changed or superseded a version and why.
- Allow authorised users to read the active vision; restrict editing and approval to the approved authority.

**Required design questions:**
- Can more than one vision be active at once? Default recommendation: no, unless a formally approved structure requires otherwise.
- What fields are mandatory (title, statement, rationale, effective date, status, owner, approval metadata)?
- How are revisions compared and previous versions retrieved?
- What happens when a proposed revision is rejected or withdrawn?

### 4.2 Objectives
**Purpose:** Translate the approved direction into measurable, accountable outcomes.

**Minimum workflow to specify:**
- Create an objective linked to the enterprise direction and, where appropriate, a business or project.
- Define an accountable owner, measure, baseline, target, unit, start date and target date.
- Set status and progress updates with dated commentary and evidence.
- Review overdue, at-risk and blocked objectives.
- Close, cancel or supersede objectives with a reason while preserving history.

**Required design questions:**
- Which objective levels are permitted (enterprise, business, department, project)?
- How are progress and status determined?
- Which measures are numeric, binary, milestone-based or qualitative?
- Who can update progress versus change the target?
- How are objectives linked to work without turning the Owner app into a task-management replacement?

### 4.3 Decisions Register
**Purpose:** Preserve significant owner and enterprise decisions with rationale, authority, consequences and follow-up.

**Minimum workflow to specify:**
- Record the decision, date, decision-maker, authority basis, context and options considered.
- Record rationale, expected outcome, affected business/app and supporting evidence.
- Assign follow-up actions and review dates where needed.
- Record implementation status and outcome.
- Mark a decision as superseded or reversed through a new linked record; do not erase history.

**Required design questions:**
- Which decisions must be recorded?
- Which decisions require supporting evidence or consultation?
- Can a decision be delegated, and how is authority recorded?
- Who can view confidential decisions?
- How are follow-ups tracked without duplicating the shared work-management app?

## 5. Interface direction

The Owner app should feel like a mature executive workspace, not a generic admin template.

### Shell
- Retain the existing Lytmoz visual identity and navigation conventions.
- Use a clear app title, short purpose statement and visible section navigation.
- Keep the existing Dashboard, Approvals, Leadership and Continuity screens stable.
- Add the three Phase Two sections through the existing extension mechanism only after their specifications and dependencies are validated.

### Dashboard
- Lead with matters requiring owner attention.
- Present a concise portfolio/enterprise health summary.
- Every metric must have a definition, source, freshness indicator and a meaningful destination for investigation.
- Avoid decorative charts and unsupported or fabricated numbers.

### Records and forms
- Use structured, readable forms with clear required fields and validation.
- Provide list/search/filter views for objectives and decisions where volume warrants them.
- Show status, accountable person, dates and history without requiring users to open multiple screens.
- Make save, submit, approve, reject, archive and supersede actions distinct and explicit.

### Interaction quality
- Provide useful empty, loading, success, warning and failure states.
- Confirm consequential actions and capture reasons where required.
- Preserve keyboard accessibility, visible focus, adequate contrast and mobile usability.
- No inert controls, fake data or controls that imply functionality that is not implemented.

## 6. Role and permission model to validate

Do not invent permissions based on UI visibility. Validate the actual authenticated identity, role checks, RPC authorization and RLS.

Initial role proposal for owner approval:
- **Owner:** full authority within the Owner app, subject to secure authentication and audit.
- **Authorised executive:** read access to approved direction/objectives and explicitly shared decisions; no automatic owner approval authority.
- **Manager:** access only to objectives and follow-ups within assigned business/department scope, if later approved.
- **Employee:** no default access to confidential owner governance records; only explicitly published information or assigned work references.

Every permission must be enforced server-side. The exact matrix remains subject to inspection of existing policies and explicit approval.

## 7. Acceptance criteria

The Owner app Phase Two work is not accepted until:
- Vision versions have a single, unambiguous active state and auditable history.
- Objectives have measurable definitions, accountable ownership and dated progress history.
- Decisions preserve rationale, authority, affected scope and immutable supersession/reversal history.
- Access is verified for authorised and unauthorised roles at the backend.
- Existing Dashboard, Approvals, Leadership and Continuity flows continue to pass regression tests.
- Monthly report continues to use the existing `owner_monthly_report` RPC and does not duplicate its business logic.
- Empty, loading, validation, error and success states are tested.
- Desktop and mobile layouts are reviewed.
- Automated and manual acceptance evidence is attached to the implementation PR.

## 8. Immediate engineering work — inspection before coding

1. Map every Owner navigation route to its actual file and backend action.
2. Inspect the definitions of `owner_health()`, `owner_inbox()`, `owner_security_status()`, `owner_security_set()` and `owner_monthly_report()`.
3. Inspect RLS and grants for every table read or changed by Owner screens.
4. Inspect current Phase Two PRs and migration proposals; reconcile current status rather than relying on old descriptions.
5. Identify which Phase Two screens, tables, tests and UI components already exist.
6. Produce a gap matrix: verified existing / partial / missing / conflict / recommended next step.
7. Only then propose the smallest safe implementation slice.

## 9. Non-negotiable boundaries

- No production SQL, migration, data write or deployment without separate explicit approval.
- Do not change authentication or sign-in/sign-out code as part of this work.
- Do not modify the separate MOZLYT AI Studio project or database.
- Preserve the existing Owner screens and approved Phase Two scope.
- Do not implement App 02 — Board of Directors.
- Do not create duplicate report functions or duplicate business logic.
- Coordinate changes with existing Phase Two PRs to avoid overlapping edits.
