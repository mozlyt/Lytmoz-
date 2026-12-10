# Lytmoz Integrated Enterprise Management Architecture (LIEMA)
## Foundation blueprint — proposal for review

**Status:** Architecture proposal; not approved for implementation  
**Branch:** `architecture/liema-foundation`  
**Scope:** Long-term enterprise architecture surrounding Lytmoz HQ / Owner & Founder App  
**Audience:** Owner, Claude Code, future engineering and operations leads

> **North star:** One central management environment. Multiple independent businesses. One coordinated workforce. Clear responsibilities. Secure information. A simple user experience.

This document translates the founder's operating vision into a first architecture that can be reviewed visually. It is deliberately a proposal, not a claim that these systems already exist.

---

## 1. The core idea

Lytmoz HQ is the **enterprise control and coordination layer**. It gives the owner a consolidated view of the portfolio, authority, strategic direction, people, projects, work, approvals and performance.

It is not intended to replace each business's specialist operating application. Each business continues to run its own work and protect its own operational records. HQ receives only the information needed for authorised oversight, coordination and reporting.

### The three layers

1. **Enterprise governance — Lytmoz HQ:** vision, objectives, decisions, authority, portfolio oversight and consolidated reporting.
2. **Portfolio and shared operations:** business/project registry, people and team directory, cross-business work coordination, approvals, documents and shared performance views.
3. **Business applications:** specialised commerce, creative production, agricultural and future business workflows.

## 2. Complete enterprise architecture

```mermaid
flowchart TB
  subgraph L1["LEVEL 1 — ENTERPRISE GOVERNANCE"]
    HQ["LYTMOZ HQ · Owner / Founder Control Centre<br/>Dashboard · Vision · Objectives · Decisions<br/>Authority · Portfolio Oversight · Reports"]
  end

  subgraph L2["LEVEL 2 — PORTFOLIO & SHARED OPERATIONS"]
    PORT["Business & Project Registry"]
    PEOPLE["People · Roles · Teams"]
    WORK["Shared Work Coordination"]
    APPROVAL["Approvals · Evidence · Audit"]
    INSIGHT["Consolidated Insights"]
    PORT --- PEOPLE
    PEOPLE --- WORK
    WORK --- APPROVAL
    APPROVAL --- INSIGHT
  end

  subgraph L3["LEVEL 3 — INDEPENDENT BUSINESS APPLICATIONS"]
    M["MOZLYT Marketplace<br/>Vendors · Shops · Products · Services<br/>Orders · Stock · Bookings · Fulfilment"]
    A["MOZLYT AI Studio<br/>Client Projects · Creative Production<br/>AI Tools · Editing · Deliverables"]
    F["Abina Community Farm<br/>Cultivation · Production · Inputs<br/>Inventory · Distribution · Sales"]
    N["Future Businesses & Projects"]
  end

  HQ --> PORT
  HQ --> INSIGHT
  WORK <--> M
  WORK <--> A
  WORK <--> F
  WORK <--> N
  M -. "authorised summary / work references" .-> INSIGHT
  A -. "authorised summary / work references" .-> INSIGHT
  F -. "authorised summary / work references" .-> INSIGHT
  N -. "authorised summary / work references" .-> INSIGHT
```

**Interpretation:** HQ governs and coordinates. Shared operations connect people and work. Business applications remain responsible for their specialist transactions and records.

## 3. Workforce and task lifecycle

A single work queue should let an employee understand what needs doing, why it matters, where it belongs, when it is due and what constitutes completion. The business context must remain visible at every step.

```mermaid
flowchart TD
  START["Work originates<br/>Objective · Project · Order · Customer request<br/>Operational need · Decision follow-up"]
  CREATE["Create work item<br/>Business + project context · Description<br/>Priority · Due date · Required outcome"]
  ASSIGN["Assign to person / team<br/>Check role, capacity and business access"]
  ACCEPT["Employee sees authorised task<br/>Context · Instructions · Relevant app link"]
  DO["Perform work in specialist business app"]
  SUBMIT["Submit result<br/>Deliverable · Evidence · Notes"]
  REVIEW{"Reviewer decision"}
  FIX["Return for correction<br/>Reason + next action"]
  DONE["Approve completion"]
  RECORD["Record status, owner, reviewer,<br/>timestamps, evidence and history"]
  START --> CREATE --> ASSIGN --> ACCEPT --> DO --> SUBMIT --> REVIEW
  REVIEW -->|Changes requested| FIX --> DO
  REVIEW -->|Approved| DONE --> RECORD
```

### Work item minimum information

- Unique work identifier.
- Originating business and optional project.
- Source reference (objective, decision, order, client request or operational need).
- Clear title, description and acceptance criteria.
- Requester, accountable assignee and optional team.
- Priority, due date and status.
- Required business application / deep link.
- Submitted deliverable or evidence.
- Reviewer, decision, comments and review timestamps.
- Append-only event history.

### Suggested lifecycle

`Draft → Ready → Assigned → In progress → Submitted → In review → Approved`

Correction loop: `In review → Changes requested → In progress`

Other terminal states such as `Cancelled` or `Blocked` need explicit reason and authority rules. Do not use one generic status to represent both task progress and approval outcome.

## 4. Business application architecture

```mermaid
flowchart LR
  subgraph SHARED["SHARED ENTERPRISE CAPABILITIES"]
    DIRECTORY["People & Access"]
    REGISTRY["Business / Project Registry"]
    TASKS["Work & Assignment"]
    REVIEW["Approvals & Evidence"]
    FILES["Shared Documents"]
    REPORTS["Portfolio Reporting"]
  end

  subgraph MARKET["MOZLYT MARKETPLACE"]
    SELLER["Seller / Provider Accounts"]
    CATALOG["Shared Listing Core"]
    PRODUCT["Product Extension<br/>SKU · Stock · Shipping"]
    SERVICE["Service Extension<br/>Duration · Availability · Booking"]
    COMMERCE["Orders · Payments · Fulfilment"]
  end

  subgraph STUDIO["MOZLYT AI STUDIO"]
    CLIENT["Client & Service Requests"]
    PRODUCTION["Production Projects"]
    CREATIVE["Editing · Generation · Review"]
    DELIVERY["Client Deliverables"]
  end

  subgraph FARM["ABINA COMMUNITY FARM"]
    PLAN["Farm Plans & Activities"]
    CROP["Cultivation & Production"]
    INPUTS["Inputs & Farm Inventory"]
    DISTRIBUTION["Distribution & Sales"]
  end

  SHARED <--> MARKET
  SHARED <--> STUDIO
  SHARED <--> FARM
  SELLER --> CATALOG
  CATALOG --> PRODUCT
  CATALOG --> SERVICE
  PRODUCT --> COMMERCE
  SERVICE --> COMMERCE
  CLIENT --> PRODUCTION --> CREATIVE --> DELIVERY
  PLAN --> CROP --> INPUTS --> DISTRIBUTION
```

### MOZLYT marketplace recommendation — not yet a business decision

Evaluate MOZLYT as a multi-vendor marketplace in which each seller or provider can operate a storefront/profile inside the larger marketplace. A shop would be a storefront, not a separate competing marketplace.

A shared listing core may contain title, description, category, media, seller/provider, location/service area, price model, publication status and trust/quality metadata.

Then use typed extensions:

- **Product:** SKU/variant, stock, unit, weight/dimensions, shipping and fulfilment.
- **Service:** provider, duration, service area, availability, booking rules and completion evidence.

Do not force product stock and service availability into one ambiguous field. Shared discovery and presentation can coexist with distinct fulfilment logic.

## 5. Data boundaries and communication

```mermaid
flowchart TB
  subgraph HQ["LYTMOZ HQ TRUST BOUNDARY"]
    GOV["Governance records<br/>Vision · Objectives · Decisions"]
    PORT["Portfolio metadata<br/>Businesses · Projects · Teams"]
    TASK["Work coordination<br/>Assignments · Status · Reviews"]
    AUDIT["Audit / activity references"]
  end

  subgraph B1["MOZLYT DATA BOUNDARY"]
    MD["Marketplace operational records<br/>Listings · Vendors · Orders · Stock · Bookings"]
    MAPI["Authorised integration / API"]
  end
  subgraph B2["AI STUDIO DATA BOUNDARY"]
    AD["Studio operational records<br/>Clients · Production · Assets · Deliverables"]
    AAPI["Authorised integration / API"]
  end
  subgraph B3["FARM DATA BOUNDARY"]
    FD["Farm operational records<br/>Production · Inputs · Inventory · Distribution"]
    FAPI["Authorised integration / API"]
  end

  MAPI <--> TASK
  AAPI <--> TASK
  FAPI <--> TASK
  MAPI -. "approved aggregate metrics" .-> PORT
  AAPI -. "approved aggregate metrics" .-> PORT
  FAPI -. "approved aggregate metrics" .-> PORT
  GOV --> TASK
  TASK --> AUDIT
```

### Non-negotiable data principles

1. **No unrestricted shared database assumption.** A common interface does not require all business records to live in one database.
2. **Least privilege.** Users receive only the access needed for their assigned role and business context.
3. **Business-scoped access.** Every cross-business work item must identify its business/project scope; access is checked at both the coordination layer and the target application.
4. **Minimise copied data.** HQ should prefer stable references and authorised summaries over copying full operational records.
5. **Auditable changes.** Record who created, assigned, changed, submitted, reviewed and approved work, with timestamps and reasons.
6. **No trust in UI-only restrictions.** Enforce permissions server-side in the relevant application/API/database.
7. **Separate identity from authority.** Being an employee, manager or owner in one business must not automatically grant the same rights in another.
8. **Integration failure must be visible.** Failed synchronisation or unavailable business APIs must not silently mark work complete.

## 6. User experience: one system, different workspaces

```mermaid
flowchart TB
  LOGIN["Secure sign-in"]
  ROUTE{"User role + authorised business scopes"}
  OWNER["Owner / Founder Workspace<br/>Portfolio overview · Governance · Decisions<br/>Cross-business performance · Escalations"]
  MANAGER["Manager Workspace<br/>Team workload · Assignment · Review<br/>Business/project progress"]
  EMPLOYEE["Employee Workspace<br/>My tasks · Due dates · Instructions<br/>Submit evidence · Request help"]
  SPECIAL["Business Application Workspace<br/>Marketplace / AI Studio / Farm tools"]
  LOGIN --> ROUTE
  ROUTE --> OWNER
  ROUTE --> MANAGER
  ROUTE --> EMPLOYEE
  OWNER --> SPECIAL
  MANAGER --> SPECIAL
  EMPLOYEE --> SPECIAL
```

### Experience principles

- Show each person a clear home screen based on their responsibilities.
- Keep a consistent navigation and task language across business units.
- Make the business/project context visible on every task and approval.
- Let employees open the specialist application directly from a task.
- Give managers a workload view, not an unrestricted view of every business.
- Give the founder a consolidated overview with drill-down only where authorised.
- Avoid duplicating business-specific controls in HQ.
- Make exceptions, overdue work and decisions requiring attention easy to identify.

## 7. Relationship to the current Owner / Founder App and Phase Two

The existing Owner App baseline must be preserved. Known screens are Dashboard, Approvals, Leadership and Continuity. The approved Phase Two scope remains:

- Vision & Direction
- Objectives
- Decisions Register

The monthly owner report already exists as a proposal/implementation in PR #19. The Owner app must reuse:

```js
const { data, error } = await sb.rpc('owner_monthly_report', {
  month_: 'YYYY-MM-01'
});
```

Use the first day of the selected month. Display the returned JSON faithfully; do not recreate the report logic or introduce a second report function.

**Architecture fit:** Objectives may later reference business/project outcomes. Decisions may later create or reference work items. Vision may guide portfolio priorities. These relationships should be designed as future-compatible references, not implemented by expanding Phase Two into a full workforce platform.

PRs #17, #19 and #20 are existing Phase Two work and must not be overwritten or absorbed without explicit coordination. Inspect their current heads and dependencies before any future integration.

## 8. Proposed phased roadmap

| Phase | Focus | Outcome |
|---|---|---|
| 0 | Architecture validation | Confirm concepts, boundaries, terminology and decisions |
| 1 | Owner governance | Vision, Objectives, Decisions and existing monthly report |
| 2 | Portfolio foundation | Business/project registry and shared directory model |
| 3 | Work coordination | Cross-business tasks, assignment, evidence and review |
| 4 | Business integrations | Connect marketplace, AI Studio and farm through scoped APIs |
| 5 | Portfolio intelligence | Consolidated performance, exceptions and planning |
| 6 | Expansion | Onboard new businesses without redesigning the core |

This roadmap is a proposal. It is not an implementation schedule or approval to modify production.

## 9. Decisions requiring owner review

| Decision | Initial recommendation | Status |
|---|---|---|
| HQ vs business operations | HQ coordinates; specialist apps operate | Proposed |
| Marketplace model | Multi-vendor marketplace with seller storefronts | Needs owner confirmation |
| Product/service catalogue | Shared listing core plus typed extensions | Proposed |
| Cross-business employee | One person can have multiple scoped assignments | Proposed |
| Data architecture | Separate business boundaries with controlled APIs/references | Must be validated against current systems |
| Task approval | Submission and approval are distinct states | Proposed |
| Phase Two scope | Keep the three approved governance screens; design future links only | Preserve current approval |
| LIEMA name | Working architecture name only | Optional / not final |

## 10. Required technical validation by Claude Code

Before recommending implementation, inspect the current repository, database proposals, authentication model, RLS policies, existing roles/teams, audit mechanisms and all open Phase Two PRs.

Return a validation matrix with:

- **Exists and verified:** exact file/schema/API evidence.
- **Partially exists:** what is reusable and what is missing.
- **Not found:** searched locations and evidence.
- **Conflict / risk:** where this blueprint disagrees with current implementation.
- **Recommendation:** smallest safe next step.

Specifically verify whether the proposed portfolio registry, cross-business membership, work item, assignment, evidence/review and integration patterns already exist before proposing new tables or services.

Do not infer that a feature exists because this document describes it.

## 11. Explicit safety and collaboration boundaries

For this architecture foundation:

- Documentation and diagrams only.
- No production SQL, migrations, schema changes or data writes.
- No application code changes, deployment or publishing.
- No merge without the owner's explicit approval.
- No paid infrastructure or paid Supabase branch.
- Do not modify `assets/api.js`, sign-in/sign-out code in `admin.html` or `portal.html`, or other session/security work.
- Do not alter the separate MOZLYT AI Studio project/database or any separate business operational database.
- Preserve the existing Owner App screens and approved Phase Two scope.
- Coordinate with the owners of PRs #17, #19 and #20; do not create overlapping edits or duplicate work.

Claude Code is asked to inspect, test the architecture against actual code and database evidence, identify contradictions, and recommend revisions. Claude should not silently convert this proposal into implementation.

---

## Acceptance criteria for this blueprint

- [ ] The five diagrams are understandable to a non-technical owner and useful to an engineer.
- [ ] Every business has a clear operational boundary.
- [ ] Cross-business work has a defined origin, scope, assignee, status, evidence and reviewer.
- [ ] Role and business permissions are explicit and enforced outside the UI.
- [ ] Marketplace products and services share discovery metadata without conflating fulfilment.
- [ ] AI Studio supports internal production work and customer-facing creative services.
- [ ] Phase Two remains within its approved scope.
- [ ] Existing report RPC is reused, not duplicated.
- [ ] Current repository/database evidence is checked before any implementation proposal.
- [ ] No production or deployment action is taken.

**End state sought:** A coherent, extensible operating architecture that feels like one simple system to its users while respecting the distinct realities, data and permissions of each business.
