# Wave 1 release: People apps (17 Dec 2026)

Owner approval: "Yes please go ahead with your recommendation", given for the release audit's wave plan (`release-audit-2026-12-17.md`).

## Apps

| App | Live migration |
|---|---|
| 54 Employees & Contracts | `20261217191541` |
| 55 Attendance & Shifts | `20261217191627` |
| 56 Learning & Skills | `20261217191708` |
| 71 Notifications Center | `20261217191730` |

Each app was rebuilt from today's `main`. The old stacked drafts (#87, #88, #89, #103) are replaced.

## Fixes made

- **The owner can open every Wave 1 app.** The access gates now use `is_staff()` (audit B1).
- **App 54 permission keys follow the live naming rule:** `employees.pay_view` and `employees.pay_manage` (audit B3). All four Employees keys are marked sensitive.
- **Every new permission key is registered to its app.** That is App 54, 55, 56 or 71 in Security & Access.
- **Staff see their own records.** Every staff member reaches their own HR record, attendance (check in and out), learning, and notifications inbox. Managing the apps still needs the app's permission. The inbox no longer needs a grant, so the unused `notifications.view` key was dropped.
- **Staff can open these apps from their workspace.** A click handler limited to these buttons was added.
- **Anonymous visitors are refused explicitly** on every new function. The append-only trigger functions are closed to everyone.

## Evidence

**Database:** `tests/db/wave1_people_apps_test.sql` passed 42/42 on a fresh copy of live. It covers:
- the owner is allowed;
- staff are limited to their own records;
- each manager permission works;
- pay terms are hidden from anyone without the pay permission;
- clients and anonymous visitors are refused;
- direct table reads are refused;
- the key rule and app registration hold.

**Browser:** `tests/ui/wave1_ui.py` passed 42/42 (owner and staff, phone and desktop). Screenshots are in `docs/evidence/wave1/`.

**Regression:**

| Suite | Result |
|---|---|
| `node --test` | 152/0 |
| `menu_ui` | 46/46 |
| `gs_sections_ui` | 117/117 |
| `admin_dialogs_ui` | 50/50 |
| `governance_ui` | 30/30 |
| Existing database suites | Identical before and after; governance engine 166, position authority 112 |

**Live fingerprint after release (matches the tested copy exactly):**

| Check | Value |
|---|---|
| Columns | `b520fac9…` |
| Functions | 419, `5a46d855…` |
| Triggers | 139, `31078497…` |
| Tables without row-level security | 0 |
| Grants and permission keys | Identical to the tested copy |

The 2 existing staff each received an HR record automatically.
