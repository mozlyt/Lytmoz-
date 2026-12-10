# App 06 · Time Off (Governance & Human Resources)

Built 10 Dec 2026 on branch `app06/time-off` at the owner's instruction to start building the unbuilt apps. The rules below are what the database enforces (`supabase/proposals/app06-time-off.sql`, tests in `tests/db/time_off_test.sql`).

1. **Purpose and scope.** Staff ask for time off; the right person approves; everyone can see who is away. Out of scope for now: public holidays, carry-over between years, pay deductions (App 08 Payroll), calendar sync (App 46 Calendar).
2. **Icon and identity.** Sun icon, "Leave & requests", App 06 in Governance & HR.
3. **Roles.** Staff request their own leave. Approvers are the owner, holders of `people.records` (HR), the person's direct manager, or an active head of a department the person belongs to. The owner and HR manage leave types.
4. **Features.** Balances per type, request form (date range or half day, optional note), cancel, approval queue with approve or decline (declining needs a note), who's off today and in the next 30 days, all requests (owner and HR), leave types (allowance, paid, in use).
5. **Pages.** Staff: Workspace → Time Off (My time off, Who's off). Owner: side menu or HQ Home → Time Off (To approve, Who's off, All requests, Leave types).
6. **Data.** `leave_types` (name, days per year or no limit, paid, in use). `leave_requests` (person, type, dates, half day, working days, note, status, decided by, decided at, decision note). Nothing is deleted; types are switched off.
7. **Workflows.** Requested → Approved or Declined; Requested, or Approved and not yet started → Cancelled. Working days are Monday to Friday. Requests that overlap the person's own waiting or approved leave are refused. The yearly allowance counts waiting and approved days by the start date's year.
8. **Permissions.** Enforced by row-level security and functions. Only active staff request, and only for themselves. Nobody decides their own request. Suspended staff and heads can't act. Clients see nothing. Who's off shows names, types and dates, never the reason.
9. **Connections.** It uses the existing people, departments, reporting lines and permissions. Payroll (App 08) and Calendar (App 46) will read approved leave later.
10. **Reports.** Balances per person; all requests list. A monthly report is planned with App 48.
11. **Security and audit.** Every request, decision and type change is written to the activity log. Default rights are taken away: signed-in users get SELECT and INSERT on requests only; changes happen through `leave_decide` and `leave_cancel`. Simultaneous requests by the same person are serialised.
12. **Completion.** Database: 45 of 45 checks. Screens: 33 of 33 checks on phone and desktop. Existing suites unchanged.

**Owner decisions needed:**
- **Starting allowances:** Annual 15 working days, Sick 10, Compassionate 5, Unpaid with no limit. These are editable in the app; confirm them against your contracts and Ghana's labour law.
- **Public holidays:** should they be excluded from the working-day count?
