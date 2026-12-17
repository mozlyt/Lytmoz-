# Governance structure and recruitment: Stage 3 report (section dashboards)

Branch `feature/governance-structure-recruitment`, PR #122. Spec: `governance-structure-recruitment.md`, revision 2.
Nothing is merged, deployed or changed in the live database by this stage.

## 1. Sequence

Stage 3 comes after Stage 2, which added the database layer: `governance_sections`, `section_key` and the `gs_*` functions (Stage 2 is tested on a copy and is not live yet).
It comes before Stage 4, the structure builder and position approval, because the owner needs to see the structure before changing it.
Stage 3 is screens only. It adds no database change.

## 2. Draft

Changes:
- **Organization → Governance sections** (`co:gov`):
  - nine section cards, from Founder to Workforce, showing offices, filled offices and departments;
  - for the owner, a **Not yet in a section** list and a **Structure changes** log, read from the governance log with each change's reason.
- **One shared dashboard** for every section (`co:gs-<key>`):
  - level range, named from `org_levels`;
  - tiles for offices, filled, vacant, departments and teams;
  - offices with holders (acting holders marked), department and reporting line;
  - duties and authority. Permissions are shown to the owner only, and an office with none says "Holding this office gives no access by itself";
  - departments with their head and teams;
  - links to the existing screens:
    - Founder links to Vision, Decisions, Delegations, Succession and Continuity;
    - Board and Directors link to the Board tab;
    - Executives links to CEO and Executive Management;
    - Management links to Departments and the Position Catalogue;
    - Supervision links to Teams;
    - Workforce links to Members & Staff and Time Off.
  - Ownership and Directors carry a plain note where the data doesn't exist yet. Directors also notes the open Board Members decision.
- **Classify** (owner only): "Place in a section" or "Move".
  - It uses the shared Lytmoz dialog with the Lytmoz picker and a required reason.
  - A position is offered only the sections whose level range fits it.
  - It calls `gs_classify(kind_, id_, section_, reason_)`. The server repeats every check: owner, MFA, reason, level range, and section active.
- **Where it is reached**:
  - a sub-entry under App 04 Departments & Teams, which still opens Departments first;
  - the Organization Structure menu;
  - a card on the Organization overview, which staff can also see.
- **Before the database release**, the screen says "Governance sections are not switched on yet" instead of showing an error.

Files: `admin.html` (one block next to `renderStruct`, two routing lines, menu entries, overview card), `assets/app.css` (styles; cache `v=54`), `tests/ui/gs-stub.js`, `tests/ui/gs_sections_ui.py`, `docs/evidence/governance-sections/*.png`.

### Revision 3b: each section is its own page (owner request, 17 Dec)

The owner asked for every section to work like the Owner / Founder app. Each section now has:

- **Its own heading.** The section's icon, name and purpose replace the Organization heading, and the Organization heading comes back when you leave.
- **A row of tabs you swipe sideways**, built the same way as the Owner app's tabs:
  - Dashboard;
  - Offices;
  - Duties & authority;
  - Departments & teams;
  - Changes (owner only);
  - the section's own links to existing screens, which have a dashed outline:

| Section | Its own links |
|---|---|
| Founder | Vision, Decisions, Delegations, Succession, Continuity |
| Ownership | Decisions |
| Board and Directors | Board seats |
| Executives | CEO, Executive team |
| Management | Departments, Position catalogue |
| Administration | Position catalogue |
| Supervision | Teams |
| Workforce | Members & staff, Time off |

- **Dashboard cards in the Owner app's style.** Each card opens the tab it summarizes:

| Card | Shows |
|---|---|
| Offices | total, filled, vacant, acting |
| People | people serving, offices with a reporting line |
| Duties & authority | duties written, authority set, offices with permissions (permissions: owner only) |
| Departments & teams | departments, teams, departments without a head |
| Changes (owner only) | recorded changes, last change |

- **A "to settle" card for the owner.** It lists vacant offices, offices without written duties and departments without a head, and links to the tab where each is fixed. When there is nothing, it reads "Nothing is waiting for you". A card that needs attention is highlighted.
- **A remembered tab.** Each section opens on the tab you last used in it. Changing tabs redraws the page without reloading.

The page uses the Owner app's existing styles (`own-tabs`, `own-card`), not new ones. CSS cache is `v=55`.

## 3. Audit

| # | Question | Finding |
|---|---|---|
| A1 | Does any staff screen show what staff may not see? | `gs_sections` and `gs_section` run as the caller, so existing read rules apply on the server. The screen also hides permissions, the unclassified list and the log from non-owners, and never queries `gov_security_events` for them (tested). |
| A2 | Can the screen write anything the server would not check? | No. The only write is `gs_classify`, an owner-only definer function that checks MFA and the reason and writes to the governance log. The screen's level filter is a convenience; the database guard refuses a wrong level (refusal test). |
| A3 | Is there a second permission engine? | No. Permissions shown come from `permission_grants`, which `has_permission` already reads. Nothing new decides access. |
| A4 | Browser pop-ups? | None. The shared dialog and picker are used (guard test passes; the test fails on any native dialog). |
| A5 | First draft defect | App 04's first screen had become Governance sections, which changed where App 04 opens. **Repaired**: Departments stays first. |
| A6 | First draft defect | The section cards and links used owner-only `data-go`, so staff could not open them. **Repaired**: they use `data-co-go`, which works for everyone. Owner-only screens (Vision, Succession and others) are hidden from staff. |
| A7 | First draft defect | On a phone, an office's summary ran into the holder's name, and long log lines were cut off. **Repaired.** |
| A8 | What if the screen loads before the company data? | It waits for the company data, then loads. |
| A9 | Authentication, sign-in or session code touched? | No. |

## 4. Repair

A5, A6 and A7 are repaired in this stage. No item is left open.

## 5. Recommendation

- Ship Stage 3 together with the Stage 2 migration, never before it. The screen is safe without Stage 2 (it shows the "not switched on yet" message), but it is useless until Stage 2 is live.
- Before or right after release, the owner should settle the open section mapping (Stage 1 §5.4). Until then, unplaced items wait in "Not yet in a section".

## 6. Execution

Built on the feature branch only. No migration, merge or deploy.

## 7. Verification

| Check | Result |
|---|---|
| `tests/ui/gs_sections_ui.py` (owner and staff, phone 412 px and desktop 1366 px, plus the not-switched-on case), revision 3b | **89/89** |
| `npm test` (no-pop-up guard and other page checks) | 128 pass, 0 fail |
| Existing UI suites: picker, admin dialogs, menu (re-run after 3b) and governance, payment separation, dialogs (first pass) | 59/59, 50/50, 40/40, 30/30, 7/7, 86/86 |
| Stage 2 database tests on the private copy (unchanged this stage) | 66/66 (from Stage 2) |

Screenshots are in `docs/evidence/governance-sections/`:
- overview;
- Executives (owner and staff);
- Founder;
- the classify dialog.

Each is taken on phone and desktop.

The tests use stubbed data, not the live database. The live behaviour of `gs_*` was proven on the private Postgres copy in Stage 2.

## 8. Readiness

**Passed** for review on the branch.
It is **not** release-ready on its own: release needs the Stage 2 live migration, which needs the owner's separate authorization, and the owner's go-ahead to merge.

## 9. Release (17 Dec 2026, owner authorization: "proceed to execute this one into Merge and also make it come live")

1. Founder and Ownership kept in the existing Owner / Founder app, at the owner's choice. Their section cards open that app, and there is no second Founder page. `gs_sections_ui` 91/91.
2. The branch was already up to date with main. `npm test` 128/0; menu, admin dialogs and governance UI suites pass.
3. Live was checked before the change. It matched the tested copy: public columns `b08343e3…` and 389 functions `d54e795a…` were identical, and no migrations had been added since. The Stage 2 test was then re-run on a fresh copy: 66/66.
4. Migration `20261217162313_gs_stage2_governance_sections` was applied live through the Supabase approval prompt.
5. Live was fingerprinted against the tested copy after the change. Every item matched:
   - columns: `be8ccba0…`
   - 398 functions: `9e4bc4bf…`
   - 134 triggers: `957a6898…`
   - section level ranges: identical
   - tables without row-level security: 0
   - anonymous visitors cannot run any `gs_` function
   - no department or position was classified
6. PR #122 merged to main; GitHub Pages deploys `admin.html`.

All 4 departments and 30 positions start unplaced. The owner places them from Organization → Governance sections → "Not yet in a section".

## 10. Section apps (17 Dec 2026, owner request "it should show more like app, as the founder/owner app in the Governance")

Screens only; no database change.

**In the side menu**
- **App 02 Board of Directors** opens the Board section app.
- **App 03 CEO & Executive Management** opens the Executives section app.
- Directors, Management, Administration, Supervision and Workforce / Labor appear under Governance & HR, right after App 03, and look like apps. They are not numbered register apps, so the 79-app register and its Security & Access switches are unchanged. The menu test still counts 79.

**Inside each section app**
- Each section opens as its own app.
- The "← All sections" link is gone. The overview of all nine stays under Departments & Teams → Governance sections.
- In the Board app, Board seats is a tab. In the Executives app, CEO and Executive team are tabs. The tab row stays on those existing screens, and the section heading and icon replace theirs.

**For staff:** the staff menu gains a Governance entry.

**Tests**
- `gs_sections_ui`: 109/109
- `menu_ui`: 40/40
- `admin_dialogs_ui`: 50/50
- `governance_ui`: 30/30
- `picker_ui`: 59/59
- `npm test`: 128/0

CSS cache is `v=56`.

## 11. Home launcher (17 Dec 2026, owner request: "it should be part of these ones ... separate on its own ... same department, Governance and HR")

Directors, Management, Administration, Supervision and Workforce / Labor each appear as their own tile on the HQ Home launcher, in the Governance & HR department. They sit right after CEO & Executive Management. Each tile looks like the other app tiles, has a one-line subtitle, and opens its own section app.

They are not numbered register apps. The heading reads "All 79 apps by department, plus 5 governance section apps".

Home search finds them.

Tests:
- `gs_sections_ui`: 117/117
- `menu_ui`: 42/42 (the register still counts 79 tiles, plus 5 section tiles)
- `npm test`: 128/0
