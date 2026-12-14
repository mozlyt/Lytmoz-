# Operational planning and cross-app relationships

Status: approved build direction; implementation is staged and must be verified before release. This document does not authorise production schema changes.

## Operating principle

Lytmoz apps are specialist workspaces over shared records, not isolated copies of the same data. The app that owns a record remains its source of truth. Other apps consume linked information and route changes back through the owning app's authorised workflow. Use stable source IDs, permissions, timestamps and audit history. Never duplicate products, customers, stock, appointments, costs or tasks into competing tables.

## App 10 — Projects & Tasks

Owns projects, work items, assignment, due dates, task status and task review. Planning may link to a task ID but must not create a second task record.

## App 11 — Timesheets

Owns actual hours worked, submissions, approvals and billable-time reporting. It reads task/project context from App 10. It must not treat planned time as actual time or overwrite the plan.

## App 12 — Planning

Owns staff planning blocks, weekly commitments, working-day capacity and intended allocation of time.

Consumes:
- App 10: assigned open tasks, project, priority, due date and status.
- App 13: scheduled/confirmed appointment commitments.
- App 06: approved leave and working-day availability.
- Staff/authority records: active status, reporting relationships and permissions.

Produces:
- Planned work blocks linked to App 10 task IDs.
- Capacity and over-capacity warnings.
- Planned-versus-actual inputs for Timesheets and performance reports.

Important model limitation to resolve: current Planning blocks have a day and duration, but no start/end time. Therefore exact time-overlap detection between a task block and a meeting is not currently possible. Until Planning supports timed blocks, confirmed appointments must reserve daily capacity and be clearly displayed as fixed commitments; do not claim precise overlap prevention.

## App 13 — Appointments

Owns client/prospect meeting details: organiser, attendees, start/end time, location, agenda, outcome, status and immutable appointment history.

Consumes:
- CRM/client/prospect identity and project links.
- Active staff, App 06 approved leave, existing appointments and App 12 planned capacity.

Produces:
- Confirmed/scheduled time commitments for App 46 Calendar.
- Fixed daily capacity reservations for App 12.
- Follow-up tasks in App 10 only through an explicit authorised action, linked back to the appointment.

Rules:
- Appointments owns the meeting record; Calendar is its shared time view.
- Appointments must check every organiser and attendee for existing appointments and approved leave.
- The current App 13 proposal checks leave and other appointments. It does not yet write Calendar events or reserve Planning capacity.
- Calendar entries sourced from Appointments must be visibly linked and read-only in Calendar; edits belong in Appointments.
- Cancelled/no-show meetings must no longer reserve future capacity. Completed meetings remain historical.
- Appointment history remains append-only.

## App 06 — Time Off

Owns leave requests, approval decisions, balances and Ghana public holidays. Appointments must reject bookings that overlap approved leave. Planning must treat approved leave as unavailable capacity. Other apps must not create or approve leave records.

## App 46 — Calendar

Owns the shared visual schedule view, not the appointment or leave record. It may display linked appointments and approved leave as read-only overlays, alongside manually created calendar events. Do not copy meeting outcomes or client records into Calendar.

## App 67 — Budgets & Forecasting / Profit Planner

The user's monthly-target workflow belongs inside App 67. It is not a replacement for App 12 and not a second product or stock database.

The user enters a monthly target. Profit Planner reads:
- Product Library: active catalogue, category, SKU and unit.
- Finance/costing: verified unit costs, fees, overheads and expenses.
- Pricing/Sales: approved prices, discounts and historical sales velocity.
- Inventory: available, reserved and inbound stock.
- Purchasing: supplier prices, lead times, minimum orders and replenishment.
- Sales/performance: actual transactions and progress.

It produces a versioned target plan, required unit sales and contribution, stock gaps, purchasing cash needs, and prioritised actions. Only after an authorised manager accepts the plan may it create linked work in App 10 and proposed time allocations in App 12.

Calculation safeguards:
- Clearly distinguish revenue, gross profit, contribution and net profit.
- Use verified, timestamped costs and prices; flag missing/stale data rather than guessing.
- Include reservations, inbound stock, fees, expenses and working capital.
- Show assumptions and scenarios. Never automatically purchase, change prices or commit funds.
- Compare actual sales and costs to forecast without rewriting source records.

## End-to-end operating flow

1. Manager enters a monthly contribution target in App 67.
2. Profit Planner reads the existing catalogue, costing, pricing, stock, purchasing and finance records.
3. It calculates product mix, sales quantities, cash/stock gaps and milestones, with assumptions visible.
4. Manager accepts the plan. App 67 creates linked work items in App 10 and proposed staff allocations in App 12.
5. App 12 schedules accepted work around App 13 appointments and App 06 approved leave.
6. App 13 records client meetings; App 46 displays them; App 12 reserves the staff commitment.
7. App 11 records actual work time. Sales records transactions. Inventory records stock movements. Finance records actual income and expenses.
8. App 67 compares actual performance with target and updates the forecast.

## Integration contract

Every connection must state source app, destination app, source record ID, allowed fields, permitted action, permission, timestamp, audit event and source-change/deletion behaviour. Dashboards use read-only projections. Writes return to the source app's authorised RPC. No circular ownership, silent data duplication or automatic financial commitments.
