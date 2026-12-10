# App 06 · Time Off (Governance & Human Resources)

Built 10 Dec 2026 on branch `app06/time-off`. The rules below are enforced by the proposed database migration (`supabase/proposals/app06-time-off.sql`) and regression tests (`tests/db/time_off_test.sql`).

1. **Purpose and scope.** Staff request time off; the right person approves; active staff can see who is away. The initial public-holiday calendar is Ghana national holidays for all Lytmoz employees. Carry-over between years, pay deductions (App 08 Payroll), and calendar sync (App 46 Calendar) remain out of scope.
2. **Icon and identity.** Sun icon, "Leave & requests", App 06 in Governance & HR.
3. **Roles.** Active staff request their own leave. Approvers are the owner, holders of `people.records` (HR), the person's current direct manager, or an active head of a department the person belongs to. The owner and HR manage leave types and the Ghana public-holiday calendar.
4. **Features.** Balances per type, request form (date range or half day, optional note), cancel, approval queue with approve or decline (declining needs a note), who's off today and in the next 30 days, all requests (owner and HR), leave types, and a sourced public-holiday calendar.
5. **Pages.** Staff: Workspace → Time Off (My time off, Who's off). Owner/HR: Time Off (To approve, Who's off, All requests, Leave types, Public holidays).
6. **Data.** `leave_types` (name, days per year or no limit, paid, in use); `leave_public_holidays` (Ghana date, name, source URL, confirmation status); `leave_requests` (person, type, dates, half day, working days, note, status, decision maker/time, decision note). Records are not deleted; holiday entries are corrected or marked unconfirmed.
7. **Workflows.** Requested → Approved or Declined; Requested, or Approved and not yet started → Cancelled. Working days are Monday to Friday, excluding confirmed dates in the Ghana public-holiday calendar. Public holidays are not deducted from leave balances. Requests that overlap the person's own waiting or approved leave are refused. Cross-calendar-year requests are rejected with a clear message; staff submit separate requests for each year. Each year's allowance is calculated from that year's request days.
8. **Permissions and privacy.** Enforced by row-level security and database functions. Only active staff request, and only for themselves. Nobody decides their own request. Suspended staff and heads cannot act. Clients see nothing. The shared Who's off view returns names, leave types and dates only—never profile UUIDs or reasons. The owner can read and manage leave types and holidays even if the owner is not an active staff row.
9. **Connections.** Uses the existing people, departments, reporting lines and permissions. Payroll (App 08) and Calendar (App 46) can read approved leave later.
10. **Reports.** Balances per person; all requests list. A monthly report is planned with App 48.
11. **Security and audit.** Requests, decisions, leave-type changes and holiday-calendar changes are written to the activity log. Signed-in users cannot directly update or delete leave requests; changes go through `leave_decide` and `leave_cancel`. Same-person requests are serialized.
12. **Verification.** The original author-reported test counts have not yet been re-run against these review corrections. GitHub Actions must pass, and the database regression suite must be independently checked before approval.

**Public-holiday calendar operations**
- Seeded remaining 2026 dates: Christmas Day (25 December) and the officially observed Boxing Day holiday (28 December), based on the Ministry of the Interior's 2026 statutory holiday schedule.
- Only confirmed dates are excluded. Owner/HR can add or correct entries with the official Ministry source URL, and can mark a date unconfirmed until officially announced.
- As of 10 December 2026, Ghana's 2027 official calendar has not yet been published. Do not enter estimated Eid or substitute dates as confirmed; add them when the Ministry/official authority announces them. Commemorative days are not public holidays.

**Owner decisions recorded**
- Use Ghana's official national public-holiday calendar for all employees initially; keep the design extensible for other countries.
- Exclude public holidays from leave deductions, in addition to weekends.
- Starting allowances remain proposed, not yet confirmed: Annual 15 working days, Sick 10, Compassionate 5, Unpaid with no limit. Confirm these against Lytmoz employment contracts and applicable Ghanaian law before applying the migration.
