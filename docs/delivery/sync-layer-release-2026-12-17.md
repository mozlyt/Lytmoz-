# Sync layer release: work notifications and "My Day" (2026-12-17)

Approved by the owner ("Go ahead") as step 2 of the build order: link the apps so work reaches the person who has to do it, and give every staff member a "My Day" home.

## What it does

**Work tells the person.** When work lands on someone, they get a notification in their inbox (App 71), with an "Open" button that takes them straight to the app.

| Where the work happens | When | Who is told | Opens |
|---|---|---|---|
| Connected work (wr_cards) | assigned | the assignee | inbox |
| Help desk (support_tickets) | assigned | the assignee | Help desk |
| Work items | assigned | the assignee | inbox |
| Work items | submitted for review | the reviewer (or who assigned it) | inbox |
| Work items | approved or returned | the assignee | inbox |
| Team tasks | assigned | the assignee | inbox |
| Time off (leave_requests) | approved or declined | the requester | Time off |
| Learning (enrolments) | enrolled | the learner | Learning |
| Attendance (shifts) | shift scheduled | the person | Attendance |
| Appointments (attendees) | invited | the invitee | Appointments |

Rules: nobody is notified about their own action; only the admin and active staff are notified; a notification failure never blocks the work (it is logged as a warning).

**My Day.** The staff workspace Overview opens with: today's shift, work waiting, items to review (only when there are any), training, unread messages and the next approved time off, then a "Next up" list of the next 8 dated items over the coming 7 days.

## Database (migration `20261217201540_sync_notify_my_day`)

- Additive only: `hq_notifications.link` (checked format), internal `nc_notify()` (no one can call it), trigger `nc_on_work()` on 8 tables, `nc_context()` now returns `link`, new `my_day()` (signed-in users only, returns only the caller's own data).
- No new permission keys. No changes to sign-in, sessions, approvals, MFA or audit.

## Screens

- `admin.html`: `#wsx-myday` panel on the staff Overview (`myDayLoad`, `myDayHtml`); staff click handler also covers inbox and My Day buttons.
- `assets/notifications-center-app.js` v=2: "Open" button on linked notifications.

## Checks

| Check | Result |
|---|---|
| `tests/db/sync_layer_test.sql` on the tested copy | 23/23 |
| Existing DB suites, before vs after | identical |
| governance_engine / position_authority_fix | 166 / 112 |
| `tests/ui/sync_ui.py` (phone and desktop) | 20/20 |
| wave1_ui, wave2_ui, menu, dialogs, governance, todo, work | 42, 34, 48, 50, 30, 57, 80, all passing |
| node contract tests | 177 passed, 0 failed |
| Live before apply = last tested copy | yes |
| Live after apply = tested copy + this migration | yes: combined `310f0642`, columns `25d1bf49`, 436 functions `6a2a60d4`, 150 triggers `cfd248b7`, 0 tables without RLS |

Evidence: `docs/evidence/sync/`.
