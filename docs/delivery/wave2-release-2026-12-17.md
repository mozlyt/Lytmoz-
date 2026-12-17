# Wave 2 release: Money & service apps (17 Dec 2026)

Owner approval: "Now pick a professional layout and continue to build … Let's go ahead, please."

## Apps

| App | Live migration |
|---|---|
| 67 Budgets & Forecasting | `20261217194559` (adds saved plans and review on top of the existing planner) |
| 68 Fixed Assets | `20261217194625` |
| 57 Service Contracts & SLAs | `20261217194700` |

Each app was rebuilt from today's `main`. The old drafts #100, #101 and #90 are replaced.

## Fixes made

- **The owner can open every Wave 2 app.** The access gates now use `is_staff()` (audit B1). The service-contract owner field still has to be an active staff member.
- **Every permission key is registered to its app.** These keys are marked sensitive: `budget.manage`, `budget.approve`, `fixedassets.manage` and `fixedassets.dispose`.
- **Separation of duties holds.** Whoever prepares a budget can never approve it, the owner included. Registering an asset does not allow disposing of it.
- **Anonymous visitors are refused explicitly** on every function. The append-only trigger functions are closed to everyone.
- **Staff with Budgets permissions** get a Budgets & Forecasting entry in their workspace.

## Institutional layout

`assets/lz-layout.js` is a new shared layout layer. Inside every HQ app, a group of section tab buttons now shows as the same sideways pill-tab row as the Owner / Founder app, with the current tab marked.
- Apps keep their own code.
- It reads each app's own active marker (`aria-selected`, `aria-current`, or a button without the `ghost` class).
- It leaves the following untouched: menus, dialogs, forms, the HQ navigation, and rows already drawn as `own-tabs`.

Budgets & Forecasting now uses the standard app heading: icon, serif title and purpose line.

## Evidence

**Database:** `tests/db/wave2_money_service_test.sql` passed 31/31 on a fresh copy of live. It covers:
- the owner is allowed;
- each permission works for its own action;
- the budget preparer, the owner included, cannot approve, and a different approver can;
- staff without a permission, clients and anonymous visitors are refused;
- no direct table reads;
- the key rule, app registration and sensitivity;
- every table has row-level security.

**Regression:**
- Wave 1's database test still passes 42/42 on the Wave 2 copy.
- The existing database suites give identical results before and after.

**Browser:** `tests/ui/wave2_ui.py` passed 34/34. It covers the owner and staff, on a phone and on a computer, and checks that the institutional heading and tab row are present. Screenshots are in `docs/evidence/wave2/`.

**Other test suites:**

| Suite | Result |
|---|---|
| `node --test` | 177/0 |
| `menu_ui` | 48/48 |
| `timesheets_ui` | 49/49 |
| `shop_ui` | 112/112 |
| `approvals_ui` | 41/47 |
| `gs_sections_ui` | 117/117 |
| `governance_ui` | 30/30 |
| `admin_dialogs_ui` | 50/50 |
| `picker_ui` | 59/59 |
| `fieldservice_ui` | 66/66 |
| `planning_ui` | 44/44 |
| `todo_ui` | 57/57 |
| `work_ui` | 80/80 |
| `websites_ui` | 69/69 |
| `payment_sod_ui` | 7/7 |
| `portal_dialogs_ui` | 32/32 |
| `dialog_ui` | 86/86 |
| `projects_ui`, `helpdesk_ui`, `appointments_ui` | 40/42, 56/58, 35/37 |

The approvals, projects, helpdesk and appointments suites fail by exactly the same checks on today's `main` without this change (12 checks in all). Their test data uses fixed dates that have gone stale. This is a separate repair item.

**Live fingerprint after release:** combined `7e5653df`. It matches the tested copy exactly:
- columns `80253b73…`
- 433 functions `f344f2b1…`
- 142 triggers `3d549599…`
- 0 tables without row-level security
- identical grants and permission keys
