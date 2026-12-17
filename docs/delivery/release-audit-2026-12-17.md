# Release audit of all open draft pull requests (17 Dec 2026)

This audit was requested by the owner. Nothing was merged or applied live while doing it. Every draft was checked against today's `main` (`3bc1fdb`) and against a private copy of today's live database. That copy matched live exactly, including the governance sections release.

## How each draft was checked

1. **Code.** Its own changes were taken (without the drafts it is stacked on) and applied to today's `main`.
2. **Tests.** Its own test suite was run on its branch.
3. **Database.** Its database change was applied to the live copy, in app order, to see whether:
   - it applies cleanly;
   - it adds tables without row-level security, or with grants to anonymous visitors;
   - it adds functions that anonymous visitors can run;
   - it adds `security definer` functions without a fixed search path;
   - its permission keys clash with keys that already exist.
4. **Who can open each app.** Each new app's main data function was called as the owner, as a staff member with no permissions, and as an anonymous visitor.
5. **Overlap.** It was checked against other drafts and against what is already live.

## What holds for every app draft

- **Tests:** every branch's tests pass (`node --test`: 0 failures on all 33 branches with code). Every branch passes the no-browser-pop-up guard.
- **Security:** every database change applies to the live copy, except App 54.
  - Every new table has row-level security on and no direct policies, so data is reached only through checked functions.
  - No new function can be run by anonymous visitors.
  - Every `security definer` function sets a fixed search path.
- **Size:** the apps are compact but real. Each is a small screen with lists, forms and figures, backed by checked database functions. They are not finished products, but they are not empty either.

## Problems found

| # | Problem | Affects | Fix |
|---|---|---|---|
| **B1** | **The owner is locked out.** The new apps admit only people in the `staff` table (`ap_active_staff`). The owner account is not in that table, so on live every one of these apps refuses the owner with "Active staff access is required". | 18 apps: 54–68, 70–72, 79 | Use the existing `is_staff()` check, which already admits the owner. One line per app. |
| **B2** | **The chain cannot be merged as it stands.** Apps 54→79 are stacked, each draft built on the one before, and seven links were rewritten afterwards. 24 of the 25 no longer apply to today's `main`, mostly where they add lines to `admin.html`. | #87–#111 | Rebuild each app as a clean branch from today's `main`. The conflicts are mechanical. |
| **B3** | **App 54's database change fails on live.** Three-part permission keys such as `employees.compensation.view` break the live rule that keys have two parts. | #87 | Rename them, for example to `employees.pay_view` and `employees.pay_manage`. |
| **B4** | **Duplicate permissions.** These apps add new keys beside keys that already exist for the same app. | #92 (`socialmedia.*` beside `content.manage`), #99 (`delivery.*` beside `deliveries.manage`) | Reuse the existing keys. Do not run two permission sets for one app. |
| **B5** | **Two drafts for one app.** App 79 has #77 (a routed-work screen) and #111 (a workspace). App 67 has #58 (Profit Planner design, which also edits the public pricing pages) and #100 (Budgets workspace). | #77, #111, #58, #100 | Fold #77 into #111. Ship #100. Hold #58's public pricing for the owner. |
| **B6** | **Unrelated changes bundled into an app.** App 75's draft also rewrites the database backup workflow (Cloudflare R2 storage). | #107 | Split it. The app ships with its wave. The backup change is a separate owner decision. |
| **B7** | **CRM fails 4 of its 12 database tests** on the live copy ("Lead not found" for a permitted manager). | #82 | Repair it, then re-test. |
| **B8** | **Two drafts were tested only on a stand-in database.** They also change edge functions, which must be deployed separately. | #86 (App 23 shops: the three database files must run in order), #78 (App 22) | Re-test on a live copy, then deploy the edge function with the release. |
| **B9** | **Two drafts are obsolete.** They are built on old code and would delete about 19,000 lines that are live today. | #22, #30 | Close them. Salvage #30's document if it is wanted. |

## Verdict for each draft

**Ship** means merge as it stands. **Fix → ship** means fix the problems listed, then release through the normal path (test on a copy, approval prompt, check live, merge). **Close** means it is replaced or obsolete.

### Documents and tests only (no risk to the live site)

| PR | What | Verdict |
|---|---|---|
| #121 | HQsequence examination standard (the "37 principles") | Ship as a document. Owner to read and adopt. |
| #64 | Position Catalogue standard | Ship as a document. It feeds Stage 4. |
| #81 | Evidence register for the 79 apps | Ship as a document. |
| #119 | Lytmoz-branded password-recovery email | Ship as a document. Installing it is the owner's own Supabase dashboard step (custom email sending). No sign-in code changes. |
| #71, #72 | App 12 and App 13 verification tests | Ship. #71 needs a one-line ledger conflict resolved. |
| #105, #106, #108 | App 73, 74 and 76 verification tests and documents | Ship with their wave. |
| #75 | Project workflow document, plus an App 10 database proposal (applies cleanly) | Ship the document. Hold the database proposal until App 10 work. |
| #76 | 78-app delivery plan | Close. Replaced by this audit and the 79-app scope. |
| #65 | Staff workspace preview page | Close. It was a preview only. |
| #22, #30 | Old navigation and the LAFOK standard, on old code | Close (B9). |
| #59, #58 | Pricing standard and Launch package; both change public lytmoz.com pricing pages | **Owner decision:** the prices go public. Hold until approved. |

### App drafts

| Wave | App (PR) | Verdict |
|---|---|---|
| 1 People | 54 Employees & Contracts (#87) | Fix B1, B2, B3 → ship |
| 1 People | 55 Attendance & Shifts (#88) | Fix B1, B2 → ship |
| 1 People | 56 Learning & Skills (#89) | Fix B1, B2 → ship |
| 1 People | 71 Notifications Center (#103) | Fix B1, B2 → ship |
| 2 Money & service | 67 Budgets & Forecasting (#100) | Fix B1, B2 → ship |
| 2 Money & service | 68 Fixed Assets (#101) | Fix B1, B2 → ship |
| 2 Money & service | 57 Service Contracts & SLAs (#90) | Fix B1, B2 → ship |
| 3 Sales & marketing | 18 CRM (#82) | Fix B7 → ship |
| 3 Sales & marketing | 58 Email Marketing (#91) | Fix B1, B2 → ship (sending is deliberately off) |
| 3 Sales & marketing | 59 Social Media (#92) | Fix B1, B2, B4 → ship |
| 3 Sales & marketing | 60 Marketing Automation (#93) | Fix B1, B2 → ship |
| 3 Sales & marketing | 61 Events (#94) | Fix B1, B2 → ship |
| 3 Sales & marketing | 62 Surveys & Feedback (#95) | Fix B1, B2 → ship |
| 3 Sales & marketing | 63 Loyalty & Gift Cards (#96) | Fix B1, B2 → ship |
| 4 Operations | 64 Product Lifecycle (#97) | Fix B1, B2 → ship |
| 4 Operations | 65 Repairs & Returns (#98) | Fix B1, B2 → ship |
| 4 Operations | 66 Shipping & Delivery (#99) | Fix B1, B2, B4 → ship |
| 4 Operations | 23 Independent shops (#86) | Fix B8 → ship |
| 4 Operations | 22 Website Builder from a project (#78) | Fix B8 → ship |
| 5 Communication & system | 70 Meetings & Video (#102) | Fix B1, B2 → ship |
| 5 Communication & system | 72 Workflow Automation (#104) | Fix B1, B2 → ship |
| 5 Communication & system | 75 Audit & Compliance (#107) | Fix B2, B6 → ship |
| 5 Communication & system | 77 System Monitoring (#109) | Fix B2 → ship (screen only, no database change) |
| 5 Communication & system | 78 Data Import & Export (#110) | Fix B2 → ship (screen only) |
| 5 Communication & system | 79 Partners & Franchises (#111, folding in #77) | Fix B1, B2, B5 → ship |

App 69 (Email & Inbox) has no open draft.

## The release path for each wave

1. Rebuild each app in the wave as a clean branch from `main`, with the fixes.
2. Add a database test per app covering owner allowed, staff without permission refused, staff with permission allowed, and anonymous visitor refused. Run every existing suite.
3. Apply the wave's database changes to a fresh copy of live. Fingerprint it.
4. Owner approves the live database changes through the Supabase prompt. Fingerprint live against the copy.
5. Merge. The deploy check must be green. Record the release on #37.

## Owner decisions this audit raises

- Approve the public pricing changes (#59, #58), or hold them.
- Decide on off-site backups to Cloudflare R2 (#107's backup part). The free tier is 10 GB, but it needs an account.
- Install the branded recovery email in the Supabase dashboard (#119). It needs a verified sending domain.
- Read and adopt the HQsequence standard (#121).
