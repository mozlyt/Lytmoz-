# Lytmoz operational planning and app relationships

Status: architecture direction for the 78-app programme. This document describes integration contracts to preserve while each app is completed; it does not authorise production schema changes.

## Operating principle

Build apps as specialist workspaces over shared business records, not as isolated copies of the same data. The app that owns a record remains its source of truth. Other apps read the minimum necessary information and create linked records through approved workflows. Do not duplicate products, stock, customers, appointments, costs, or tasks into parallel tables.

## App 12 — Planning (staff execution plan)

**Owns:** staff time blocks, weekly commitments, working-day capacity, and the plan for when assigned work will be done.

**Consumes:**
- App 10 Projects & Tasks: assigned open tasks, project, priority, due date and task status.
- App 13 Appointments: confirmed/scheduled meetings and attendee commitments as fixed time blocks; do not allow a second planned block to silently overlap.
- App 06 Time Off: approved leave as unavailable capacity.
- Staff / authority records: active staff, reporting relationships, work-assignment permissions and working capacity.

**Produces:**
- Planned work blocks linked to the existing task ID.
- Capacity and over-capacity signals for managers.
- Execution commitments for task owners and supervisors.
- Variance inputs for timesheets/performance reporting (planned versus actual), without rewriting actual hours.

**Rules:** Planning does not create or own tasks; Projects & Tasks does. Planning does not own actual hours; Timesheets does. Planning must not treat an appointment as a task or double-count meeting duration as available task capacity. Appointment and leave conflicts must be visible before a plan is saved.

## App 13 — Appointments (client meeting record)

**Owns:** client/prospect meeting record, organiser, attendees, start/end time, location, agenda, outcome, status and immutable appointment history.

**Consumes:** CRM/client and prospect identity, project links, active staff, staff leave and existing appointment schedules.

**Produces:** confirmed time commitments for Calendar and Planning; follow-up work should be created in Projects & Tasks and linked back to the appointment. Appointment outcomes may inform Sales/CRM, but do not overwrite a sales opportunity without an explicit workflow.

**Rules:** Calendar is the shared time view; Appointments owns meeting details and booking workflow. Planning reflects the staff time occupied by appointments. Time Off remains the authority for approved leave. Clash checks must cover organiser and attendees.

## App 67 — Budgets & Forecasting / Profit Planner

The user's requested Profit Planner is a dedicated planning experience within App 67, not a replacement for Planning (App 12) and not a second product or inventory database.

**User experience:** enter a monthly target amount. The planner works backwards and shows the required contribution, products, units, selling amounts, stock position, purchasing capital and ordered actions needed to pursue the target.

**Consumes:**
- Product Library: current product catalogue, category, SKU, active status and unit of measure.
- Finance / costing: verified unit costs, fees, overheads, expenses, margins and target definition.
- Pricing / Sales: approved selling prices, discounts and historical sales velocity.
- Inventory: available, reserved and incoming stock.
- Purchasing: supplier price, lead time, minimum order and replenishment options.
- Sales / performance: actual sales and progress against target.

**Produces:**
- A versioned monthly target plan and assumptions.
- Required unit sales and contribution by product/category.
- Stock gap and purchasing requirements, with cash required.
- A prioritised execution plan and daily/weekly targets.
- Approved work items in App 10 Projects & Tasks and time allocations in App 12 Planning, only after the user/authorised manager accepts the proposed plan.
- Read-only progress updates from Sales, Inventory and Finance.

**Calculation safeguards:**
- Distinguish revenue, gross profit, contribution and net profit; never label one as another.
- Use verified current product costs and selling prices, show source and last-updated time, and flag missing/stale values instead of inventing them.
- Account for stock already available, reservations, inbound stock, fees, expenses and purchasing cash.
- Show assumptions and scenarios; never automatically purchase, change prices, or create financial commitments.
- Recalculate forecast versus actual as real sales and costs arrive.

## End-to-end example

1. Manager sets a monthly contribution target in App 67.
2. Profit Planner reads the approved catalogue, cost, price, stock, purchasing and finance records.
3. It calculates a product mix, sales quantities, cash/stock gaps and milestones, showing assumptions.
4. Manager accepts the plan. App 67 creates linked work items in App 10 and proposed staff allocations in App 12.
5. App 12 schedules accepted work around appointments (App 13) and approved leave (App 06).
6. App 13 records client meetings; Calendar displays them; Planning treats them as occupied time.
7. Timesheets records actual work time. Sales records actual transactions. Inventory records stock movements. Finance records actual income and expenses.
8. App 67 compares actual performance to the target and updates the forecast without rewriting source records.

## Shared integration contract

Every cross-app link should use stable source record IDs, explicit ownership, permission checks, timestamps and an audit trail. Use read-only projections for dashboards; route writes back to the owning app's approved RPC/workflow. No silent duplication, direct table writes, or circular ownership. Every connection should state: source app, destination app, record ID, allowed fields, permitted action, permission, and what happens when the source record changes or is deleted.

## Current implementation boundary

This is the integration direction for the build programme. App 12 and App 13 currently have separate proposals and tests; the cross-app appointment-to-planning commitments and App 67 Profit Planner workflow must be implemented and tested explicitly before claiming those integrations are live. No production schema or records are changed by this document.
