# HQsequence — Universal Application Examination Standard

**Status:** Draft standard for owner review  
**Scope:** All 78 applications in the Lytmoz HQ delivery catalogue  
**Applies to:** Architecture discovery, implementation review, testing, operational audit, readiness assessment and controlled improvement  
**Branch:** `architecture/hqsequence-examination-standard`  
**Authority:** This document establishes an examination method. It does not authorize production changes, deployment, release, or changes to existing application execution sequences.

## 1. Purpose

HQsequence is the common architectural examination and operational-intelligence framework for Lytmoz HQ. It provides one consistent way to understand what an application is, why it exists, how it is structured, how it operates, what it depends on, how well it performs, what risks or friction it contains, and what value it produces.

HQsequence examines an application's actual implementation and evidence. It must not assume that a feature exists because it appears in a catalogue, screen, specification, mock-up, menu, or plan.

**Governing principle:** Discover and understand the existing application before recommending a change. Preserve working behavior and established ownership boundaries. Improve only through controlled, reviewed, tested changes.

## 2. Scope and catalogue authority

The examination scope is the owner-approved 78-application catalogue: 53 original applications and 25 additions.

The authoritative application names, IDs, departments, delivery order and evidence status remain in [the 78-Application Delivery Ledger](../delivery/78-app-delivery-ledger.md), with the Master Delivery Programme (Issue #37) and approved catalogue/gap analysis as its governing references.

HQsequence does not create, rename, merge, split, reorder, or silently redefine catalogue applications. Any catalogue change follows the existing owner-approval process.

## 3. The 37 mandatory examination principles

Every application must be considered against all 37 principles. A principle may be marked **Not Applicable** only when the examiner records a clear, application-specific reason. It must never be silently omitted.

### Division I — Existence and establishment

| No. | Principle | Examination focus |
|---:|---|---|
| 1 | Foundation | Whether the application has a coherent, supportable architectural and technical foundation. |
| 2 | Identity | Its approved identity, catalogue ID, ownership, boundaries and authoritative records. |
| 3 | Purpose | Its reason for existence, intended users, responsibilities and expected outcomes. |
| 4 | Formation | How its components, modules, data structures and workflows are constituted. |

### Division II — Structure and governance

| No. | Principle | Examination focus |
|---:|---|---|
| 5 | Fundamentals | Essential business rules, data, services, assumptions and prerequisites. |
| 6 | Framework | Governing architecture, standards, contracts and operating constraints. |
| 7 | Authority | Authentication, authorization, permissions, decision rights and approval controls. |
| 8 | Responsibility | Accountable owners, operators, reviewers, maintainers and delegated duties. |
| 9 | Compliance | Adherence to applicable internal policies, contractual obligations and legal requirements. |

### Division III — Operations and relationships

| No. | Principle | Examination focus |
|---:|---|---|
| 10 | Function | The business responsibility the application is meant to perform. |
| 11 | Functionality | Whether implemented features and user workflows work as specified. |
| 12 | Relationships | Internal and external dependencies, consumers, providers and related applications. |
| 13 | Connectivity | APIs, events, integrations, network paths and communication contracts. |
| 14 | Coordination | Whether components, teams and connected systems cooperate without conflicting ownership or actions. |
| 15 | Sequence | The actual order, state transitions, prerequisites and execution dependencies of workflows. |
| 16 | Frequency | Expected and observed schedules, recurrence, event rates and operating intervals. |

### Division IV — Performance and efficiency

| No. | Principle | Examination focus |
|---:|---|---|
| 17 | Friction | Errors, bottlenecks, delays, duplication, hand-off failures and unnecessary complexity. |
| 18 | Ratio | Meaningful proportions such as input/output, cost/value, planned/actual and capacity/demand. |
| 19 | Capacity | Supported workload, concurrency, throughput, limits and headroom. |
| 20 | Resources | Compute, storage, network, people, time, data and third-party services required or consumed. |
| 21 | Efficiency | Whether resources are used economically in producing the required outcomes. |
| 22 | Effectiveness | Whether the application achieves its approved objectives and acceptance criteria. |
| 23 | Productivity | The volume, timeliness and quality of useful work produced. |

### Division V — Integrity and continuity

| No. | Principle | Examination focus |
|---:|---|---|
| 24 | Integrity | Data correctness, consistency, auditability, security and trustworthy state changes. |
| 25 | Compatibility | Compatibility with supported devices, browsers, services, schemas and connected applications. |
| 26 | Continuity | Ability to maintain required service and preserve business operations. |
| 27 | Resilience | Ability to tolerate faults, contain failures and degrade safely. |
| 28 | Recovery | Backup validity, restoration procedures, recovery objectives and tested restoration evidence. |
| 29 | Sustainability | Long-term maintainability, supportability, operating cost and dependency viability. |

### Division VI — Intelligence and evaluation

| No. | Principle | Examination focus |
|---:|---|---|
| 30 | Measurement | Whether meaningful metrics, logs, traces and service indicators are defined and collected. |
| 31 | Inference | Whether evidence supports reliable conclusions about state, causes, trends or likely outcomes. |
| 32 | Intelligence | Whether information is converted into useful explanations, alerts, recommendations or decision support. |
| 33 | Adaptability | Ability to respond safely to changing requirements, operating conditions and policy. |
| 34 | Scalability | Ability to grow in users, data, workload, integrations and organizational scope. |
| 35 | Frequency of failure | Recurrence, distribution, severity and patterns of incidents or failed operations. |

### Division VII — Value and evolution

| No. | Principle | Examination focus |
|---:|---|---|
| 36 | Riches | Economic, operational, institutional, customer and knowledge value produced or enabled. |
| 37 | Evolution | Whether improvements are prioritized, governed, traceable, tested and incorporated sustainably. |

## 4. Required examination questions

The examiner must answer, with evidence where applicable:

1. What exists, and what is its approved identity?
2. Why does it exist, and for whom?
3. What is it responsible for—and what is outside its responsibility?
4. What is actually implemented versus merely specified or displayed?
5. What data, services, permissions and resources does it require?
6. What are its real workflows and execution order?
7. Which application or service owns each record and state transition?
8. What does it read, create, update, approve, publish or export?
9. What depends on it, and what does it depend on?
10. What happens on success, invalid input, timeout, denial, partial failure and retry?
11. How are errors detected, reported, contained and recovered?
12. What are its measured performance, cost, capacity and failure patterns?
13. What evidence demonstrates correctness, security and readiness?
14. What value does it deliver, and how is that value measured?
15. What is the smallest safe improvement, and what could it affect?

## 5. Examination outcome vocabulary

Each of the 37 principles receives exactly one status for the examined scope:

- **Passed:** The requirement is satisfied and supported by sufficient current evidence.
- **Failed:** Evidence demonstrates a material defect, unmet requirement or unsafe condition.
- **Partial:** Some parts are satisfied, but a material gap remains.
- **Not Verified:** Evidence is missing, inaccessible, stale or insufficient to make a reliable determination.
- **Not Applicable:** The principle genuinely does not apply to this application's approved responsibility; the reason is recorded.

Not Verified is not a pass. Not Applicable is not a shortcut for missing evidence. A finding must include the examiner, date, scope, evidence references, explanation and any follow-up action.

## 6. Evidence and verification rules

Evidence should be direct, reproducible and traceable. Depending on the principle, evidence may include:

- Source files, functions, routes, state transitions and configuration.
- Database schemas, migrations, constraints, indexes, triggers, RPCs and row-level security policies.
- API specifications, integration contracts, event definitions and dependency maps.
- Automated unit, integration, security and end-to-end test results.
- Browser/device verification, including desktop and mobile where relevant.
- Logs, metrics, traces, incident records and recovery-test results.
- Permission matrices, approval records and audit history.
- Product requirements, acceptance criteria and owner decisions.

Every material claim must identify its source and the date or commit/version examined. A test result must include the command or workflow, environment, exact result and limitations. A passing unit test does not prove end-to-end or production readiness.

Use the following evidence distinctions:
- **Implemented:** behavior exists in reviewable source and required persistence/services.
- **Tested:** named tests have been run and results recorded.
- **Verified:** the relevant behavior has been independently checked against its requirement.
- **Accepted:** the authorized owner has explicitly accepted the evidence and outcome.
- **Released:** the approved release process has completed.

These states must not be conflated.

## 7. Application Examination Report

Each application examination must produce a report with:

1. Application ID, approved name, department and examination version.
2. Examination date, examiner(s), branch/commit and environments inspected.
3. Application purpose, boundaries and authoritative data ownership.
4. Existing architecture and actual execution-sequence map.
5. A 37-row principle register with status, evidence and rationale.
6. Structural weaknesses and missing fundamentals.
7. Workflow, sequence and state-transition findings.
8. Dependencies, relationships and integration risks.
9. Security, authority, privacy, compliance and audit findings.
10. Performance, capacity, resource and reliability findings.
11. Friction points, root-cause hypotheses and confirmed causes.
12. Intelligence, measurement and value findings.
13. Defects, severity, impact, affected users and dependencies.
14. Recommended actions, priority, effort/impact and safe implementation boundary.
15. Test plan, regression scope and acceptance criteria.
16. Production-readiness recommendation and unresolved blockers.
17. Evidence index, reviewer decision and owner acceptance record.

### Finding severity

Use a consistent severity scale:

- **Critical:** credible risk of unauthorized access, material data loss/corruption, severe security exposure or business-critical failure.
- **High:** major workflow or control failure, serious integration break, or material operational impact.
- **Medium:** meaningful defect or limitation with a viable workaround.
- **Low:** minor defect, usability issue or limited improvement opportunity.
- **Observation:** non-defect insight or future enhancement.

Severity describes impact and urgency; it does not replace the principle status.

## 8. Preservation of existing application sequences

HQsequence is an examination and intelligence layer, not a universal runtime orchestrator and not a mandate to make all applications execute in the same order.

For each application:

1. Discover and document the existing execution sequence before proposing changes.
2. Identify preconditions, state transitions, side effects, retries, transactions and failure paths.
3. Preserve working behavior, stable interfaces, data ownership and established dependencies.
4. Do not reorder, bypass, duplicate or remove a step merely to make it conform to another application's pattern.
5. Do not introduce circular dependencies or competing sources of truth.
6. Route writes to the application that owns the record through its authorized workflow.
7. Treat dashboards and cross-app projections as read-only unless a reviewed contract explicitly permits a write-back action.
8. Record any proposed sequence change with its reason, affected consumers, migration/rollback plan and regression coverage.
9. Require explicit approval before applying a sequence change.
10. Verify dependent applications and end-to-end workflows after an approved change.

A finding may recommend that an existing sequence is unsafe or incorrect. HQsequence may identify and explain the issue; it must not silently alter the sequence.

## 9. Applicability across different applications

All 37 principles are mandatory examination dimensions, but their interpretation is contextual.

For example:
- A finance application must examine monetary accuracy, approvals, reconciliation, auditability and financial control.
- An appointments application must examine availability, scheduling, conflicts, reminders, cancellations and calendar ownership.
- An inventory application must examine stock ownership, reservations, movements, valuation, reconciliation and fulfilment dependencies.
- A security application must examine identity, authorization, least privilege, audit evidence, threat handling and recovery.
- A reporting application must examine source lineage, calculation definitions, freshness, access scope and reproducibility.

The same standard applies; the application-specific evidence and acceptance criteria differ.

## 10. Production-readiness decision

HQsequence must not invent a single score that hides critical failures. The report should provide a transparent readiness decision:

- **Not Assessed:** examination has not been completed.
- **Blocked:** one or more unresolved critical dependencies or prerequisites prevent safe progress.
- **Not Ready:** material failures or verification gaps remain.
- **Conditionally Ready:** only explicitly accepted, bounded residual risks remain, with an authorized release decision still required.
- **Ready for Release Review:** required examinations and tests have passed and evidence is complete; this is not itself permission to deploy.
- **Released:** release has been completed through the separately authorized release process.

Critical failures in security, data integrity, authorization, recovery or core business workflows cannot be averaged away by passing low-risk principles.

## 11. Controlled improvement lifecycle

The standard improvement lifecycle is:

**Discover → Map → Examine → Evidence → Diagnose → Recommend → Approve → Implement → Test → Independently Verify → Accept → Release (separately authorized) → Monitor → Re-examine**

No implementation begins merely because an examiner has identified an improvement. Each change must have a defined scope, owner, affected dependencies, test plan, rollback strategy and approval appropriate to its risk.

## 12. Programme-wide application

The 78-Application Delivery Ledger remains the source of truth for catalogue identity, delivery order and app-level delivery evidence. HQsequence adds an examination record for each catalogue entry; it does not overwrite the delivery ledger's existing status definitions.

Recommended rollout:

1. Establish this standard and review it for owner approval.
2. Create a per-application examination register linked to the 78-app ledger.
3. Pilot the examination on one application selected by the owner, without changing its code or data.
4. Validate the report format, evidence quality and workload.
5. Examine the remaining applications in the owner-approved order and delivery phase.
6. Keep cross-app integration, general correction and release work within their existing phase gates.
7. Publish a portfolio-level view of principle coverage, findings, blockers and evidence freshness.

Do not claim that all 78 applications have been examined until 78 individual evidence-backed reports exist.

## 13. Non-authorization and safety boundaries

This standard alone does not authorize:

- Changes to production code, production configuration, production databases or live records.
- Database migrations or schema changes.
- Deployment, publishing, merging or release.
- Paid infrastructure, paid API usage or external service activation.
- Changes to separate business systems or databases.
- Changes to application ownership, approved catalogue names or delivery order.
- Changes to authentication, authorization, session handling or security controls without their own review and approval.

Work must follow the existing Lytmoz delivery programme, branch isolation, review and owner-approval controls. Documentation approval is not implementation approval; implementation approval is not production-release approval.

## 14. Acceptance criteria for this standard

- [ ] All 37 principles are present and numbered exactly once.
- [ ] Every principle has a clear examination focus.
- [ ] Every application is examined against all 37, with reasoned Not Applicable entries where justified.
- [ ] Every status is supported by evidence and a recorded rationale.
- [ ] The Application Examination Report contains the required sections.
- [ ] Existing execution sequences, record ownership and integration contracts are discovered and preserved.
- [ ] Recommendations are separated from approved changes.
- [ ] Changes have scoped approvals, regression tests and rollback plans.
- [ ] Critical risks cannot be hidden by aggregate scores.
- [ ] The 78-app catalogue and delivery ledger remain authoritative for application identity and delivery status.
- [ ] No production or deployment action is implied by an examination result.
- [ ] No application is described as examined, verified, accepted or released without the corresponding evidence.

---

**Standard statement:** Every Lytmoz HQ application must be understood before it is changed, examined before it is trusted, verified before it is accepted, and separately authorized before it is released.
