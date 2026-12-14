# HQ Project Work — End-to-End Workflow

Status: architecture and implementation plan. This document does not claim that the proposed handoffs are already implemented.

## Purpose

The Projects & Tasks area is the shared work-management centre for Lytmoz. It manages both:

- **Public/client work** acquired through Lytmoz's public channels and Client Portal.
- **Native Lytmoz work** initiated internally to operate, improve or deliver Lytmoz's own business.

Both kinds of work can be represented as projects, decomposed into tasks, assigned to accountable people and job-based HQ apps, monitored, reviewed and completed.

The Integration Registry is a different system. It describes native connected businesses, their operational parts and capability routes. It is not the client acquisition system and is not the intake system for public client projects.

## 1. Work sources and identity

Every project must preserve its origin and purpose. Do not infer the source from the client name or project title.

Recommended project source fields (exact schema to be decided after inspecting the live migrations and RLS):

- `origin_kind`: `client` or `native`.
- `source_channel`: portal, public website, internal HQ, or another explicitly registered channel.
- `source_domain`: the domain that originated the request, when applicable.
- `request_id`: originating service request, when one exists.
- `client_id`: required for client work; null for native work.
- `business_id` / tenant scope: the organisation that owns the work, where applicable.
- `created_by`, `created_at`, and an immutable origin snapshot.

Keep the two public domains distinct:

- `mozlyt.com`: mózlyt franchise acquisition and sales. Franchise applications, subscriptions, sales and onboarding are commercial acquisition work.
- `lytmoz.com`: Lytmoz's public business and service channel. Product, service, marketing, website and project enquiries are public client work.

These channels can feed Lytmoz HQ, but each record retains its source domain and commercial purpose. Do not collapse them into one anonymous lead source.

## 2. Client acquisition and intake

### Client Portal

The Client Portal is a client-facing entry point. Its current visible areas include:

- My projects.
- Websites & apps.
- Request a service.
- Files & content.

A service request should capture the selected service/request type, client details from the authenticated account, the client's description, optional budget, submitted files, source channel and submission time. Validate all submitted values server-side.

A change request belongs to an existing project and must retain that project relationship.

### Public website intake

Requests originating from `lytmoz.com` or `mozlyt.com` must retain their source domain and route to the correct commercial workflow. Franchise acquisition is not the same as a public Lytmoz service enquiry.

### Native intake

Authorised HQ users can create native projects directly. Native work must not require a fabricated client account.

## 3. Intake-to-project lifecycle

Recommended lifecycle:

1. **Received** — preserve the original request and source metadata.
2. **Triage** — check completeness, duplicates, urgency and responsible service area.
3. **Clarification** — request missing details or files from the client.
4. **Scoping** — define deliverables, exclusions, dependencies and acceptance criteria.
5. **Estimate / quotation** — prepare a cost and schedule using the appropriate finance and planning controls.
6. **Approval** — record the client's acceptance and any required deposit/payment verification.
7. **Project creation** — create or link the project without losing the original request.
8. **Task breakdown** — create deliverable-level tasks with owners, dependencies, due dates and acceptance criteria.
9. **Execution** — route tasks to responsible job-based HQ apps and staff.
10. **Review** — quality review, corrections and approval.
11. **Delivery** — publish approved deliverables and record handover.
12. **Care / closure** — track support or monthly care separately from the original delivery where required.

Not every request must pass through every step. For example, a small fixed-price service can use a shorter path. The system must record which gates were satisfied rather than silently skipping approvals.

## 4. Project and task model

A project is the accountable container for an outcome. A task is a unit of work with a clear owner and completion condition.

A project should support:

- Project name, purpose, description and status.
- Client or native origin.
- Accountable project owner.
- Planned start and due dates.
- Deliverables and acceptance criteria.
- Source request and source channel.
- Progress updates visible to the client.
- Internal project history and audit events.
- Links to invoices, payments, files, websites/apps and related service records.

A task should support:

- Parent project and deliverable/workstream.
- Task title, instructions and expected output.
- Responsible HQ app / department.
- Assigned staff member and accountable reviewer.
- Priority, status, start date and due date.
- Dependencies and blockers.
- Submission, review, approval or return history.
- Internal notes and client-safe update text kept separately.

Do not expose internal staff notes, private task discussion, payroll, cost assumptions or security data through the client portal.

## 5. Work distribution and concurrency

A project can create multiple workstreams that proceed at the same time. For example, a website and marketing engagement may have parallel design, content, development and campaign tasks.

The Project area owns the overall outcome and coordinates dependencies. Job-based HQ apps own the specialist execution records and workflows. The project should reference those work items rather than cloning each app's operational data.

Routing should be explicit:

- Website work → Website Builder / website operations.
- Marketing work → Marketing.
- Design work → Design / creative workflow.
- Sales and quotations → Sales.
- Invoices and payments → Invoicing / Finance.
- Appointments or consultations → Appointments.
- Client support → Helpdesk.

The exact app IDs and route contracts must be read from the current HQ app registry before implementation. Do not guess IDs.

Work Router / Integration Registry routing for native connected-business capabilities remains separate from this client-project workflow. A native operational event may be associated with a native project when it represents coordinated work, but Registry is not the client intake gate.

## 6. Client progress and tracking

The Client Portal should show a curated view of project progress, not the internal task board.

Client-visible information:

- Project title and agreed scope.
- Current client-facing stage.
- Overall progress and completed milestones.
- Latest approved progress updates.
- Upcoming client dependencies or information needed.
- Client-visible due-date changes.
- Approved previews, files and deliverables.
- Change requests and their status.
- Relevant invoice/payment status.

Internal-only information:

- Staff task assignments unless deliberately exposed.
- Private comments and internal discussions.
- Review notes not approved for client release.
- Internal cost, margin, payroll and security details.
- Other clients' or tenants' records.

A task status change should not automatically publish raw internal details. Instead, the responsible owner or authorised project lead publishes a client-safe update, or an approved milestone event generates a controlled update using an explicit template.

The portal should refresh project status while open and show the time of the latest update. Realtime or polling must be scoped to the authenticated client's own projects.

## 7. Permissions and tenant boundaries

Enforce permissions server-side through database policies and authorised functions. Hiding a menu item is not access control.

- Clients can read only their own projects, published updates, approved deliverables and their own requests.
- Clients can create requests and change requests only within their authenticated identity and permitted project scope.
- Staff can access projects and tasks only within their HQ role, department, assignment and business scope.
- Project leads can coordinate work and publish client-facing updates within their authority.
- Owners / authorised HQ administrators can create native projects and manage cross-department work.
- Franchise users remain restricted to their provisioned franchise tenant and granted capabilities. A public client project does not grant central E-commerce connector access.
- Registry permissions remain independent from Project permissions.

Every state-changing operation must be validated by a server-side function or policy and recorded in an audit trail.

## 8. Statuses and reporting

Keep three state dimensions separate:

1. **Request status** — received, reviewing, awaiting client, quoted, accepted, declined, converted, closed.
2. **Project status** — planned, open, active, on hold, completed, cancelled.
3. **Task status** — assigned, in progress, blocked, submitted, returned, approved, cancelled.

Client-facing project stages are a separate presentation layer. They should be mapped deliberately to project milestones and approved events; they must not be treated as a duplicate source of truth.

Report separately on acquisition, request conversion, project delivery, task execution, client satisfaction and financial performance.

## 9. Current baseline and known integration gaps

The current HQ and Client Portal already expose important pieces:

- HQ Projects & Tasks with project status filters, project cards, owner and due-date fields, and task counts.
- Client Portal My projects with an eight-stage tracker and latest updates.
- Client Portal Request a service and a Your requests area.
- Client Portal Websites & apps.
- A separate change-request path for existing projects.
- Internal task assignment, submission and review concepts.

The inspected implementation also showed that project progress updates are a separate client-facing feed from internal task history. Internal task changes do not automatically become client updates. The ordinary service-request path needs a verified conversion/handoff into a project and task plan. Native project creation must support work without a client record.

These are workflow integration gaps, not a reason to replace the existing Project application.

## 10. Implementation sequence

### Phase A — contract and audit
- Inspect current project, task, request, change-request, update and file schemas.
- Inspect all relevant RLS policies, RPCs, edge functions and client/staff loaders.
- Confirm current app IDs and Work Router contracts.
- Document current request-to-project handoffs and gaps.

### Phase B — intake conversion
- Add a secure triage and convert-to-project action for service requests.
- Preserve request provenance and avoid duplicate projects.
- Add native project creation without a client.
- Define quotation and approval gates.

### Phase C — task orchestration
- Add deliverable/workstream breakdown and dependencies.
- Route specialist work to existing job-based apps.
- Preserve one accountable project owner and clear task owners.
- Support parallel workstreams and blocked dependencies.

### Phase D — client progress
- Add a controlled publish-progress action.
- Map approved milestones to the client-facing stage tracker.
- Show only approved updates and deliverables.
- Add safe refresh / realtime behaviour for the authenticated client's projects.

### Phase E — verification
- Test client A cannot read client B's projects, requests, updates or files.
- Test staff access by role, assignment and department.
- Test native projects without client IDs.
- Test request conversion idempotency and source attribution.
- Test concurrent tasks, dependencies, review/return and completion.
- Test client tracking updates without exposing internal task details.
- Run browser checks on phone and desktop.
- Apply database migrations only after review and explicit approval; verify production separately from CI.

## Non-goals

- Do not make the Registry responsible for client acquisition or client projects.
- Do not build one monolithic business-specific work module.
- Do not duplicate specialist app records inside Projects.
- Do not expose the internal task board to clients by default.
- Do not treat a project stage as proof of payment or financial completion.
- Do not change live permissions, production data or deployments as part of this design document.


## 11. Verified implementation audit (2026-12-14)

This section records direct inspection of the current main source and read-only queries against the live HQ database. It is evidence of the current implementation, not a claim that the proposed integration has been shipped.

### Existing Project application

- assets/projects-app.js uses pt_list, pt_get, pt_choices, pt_save, pt_note, work_assign and work_act; writes are routed through database functions.
- The project form requires an accountable owner and, for a new project, a client.
- supabase/proposals/app10-projects-tasks.sql defines the App 10 foundation, including project status, owner, dates, append-only project_events, project roles and task-history triggers.
- The task event trigger writes task_added and task_status events to project_events. The internal task history is therefore distinct from the portal's published update feed.
- Live projects.client_id is currently NOT NULL. Native projects cannot be created without changing the data model and reviewing every client-facing query and policy that relies on that relationship.

### Client Portal

- portal.html loads the signed-in client's projects from projects under RLS and opens each project by reading updates and invoices for that project.
- The Client Portal service form directly inserts into service_requests with the authenticated client ID, selected organization, and current project selection (if any).
- The portal's loadServices() reads the client's own requests and displays request status. It does not create a project.
- The Client Portal's project progress display is built from the project's stage and updates. It does not read the internal task board or project_events.

### Live database facts

- service_requests.client_id is NOT NULL; service_requests.project_id is nullable.
- service_requests has service, details, optional budget, status (default new), organization_id, and created_at.
- The client insert policy requires client_id = auth.uid(), status new, permitted organization membership, and any selected project to be visible to that client.
- Service-request updates are restricted to admins by the inspected policy.
- The live projects table has client_id NOT NULL, plus the App 10 owner/status/description/start/due fields.
- Client project visibility is guarded by can_see_project; published updates are separately readable through the same project visibility check.

### Consequences

1. A submitted service request remains an intake record until an authorised HQ process converts or links it to a project. The existing portal submission does not automatically create a project.
2. A project can currently be linked to a client and have internal tasks, but the current schema does not support a true client-less native project.
3. Internal task status events are recorded, but are not automatically copied to the client's updates feed. This is the correct security boundary; a deliberate client-safe publish operation is needed.
4. A request submitted while a client has a project selected may carry that project_id. The HQ conversion flow must respect and validate that relationship instead of creating duplicate projects.
5. The App 10 SQL proposal is not the same thing as a generated, versioned migration. Any change must be introduced as a reviewed migration, tested on a disposable database and only then considered for production.

### Implementation gate before production

The first implementation increment should be a reviewed database migration and HQ action that:
- adds explicit project origin (client / native) and source-channel metadata;
- allows client_id to be null only for native projects, while preserving the existing client-visibility rules;
- creates native projects only for authorised HQ managers;
- converts a service request to a project atomically, preserving request ID, client ID, organization, source channel and existing project link;
- prevents duplicate conversion with a database uniqueness/locking strategy;
- records the conversion in append-only project history;
- leaves the Client Portal limited to its own client projects and published updates.

Do not expose project creation or request conversion to ordinary clients through direct table writes. Do not publish internal task notes or raw task events automatically.
