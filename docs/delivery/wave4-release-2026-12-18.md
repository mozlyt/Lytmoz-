# Wave 4 release: Operations (2026-12-18)

Approved by the owner ("Go ahead", then confirmed "Yes" to releasing Wave 4 before the app-layout work). Each app was rebuilt from current `main`. The old drafts #97, #98, #99, #86 and #78 are replaced by this release.

## What is now live

| App | What it does | Permission keys (app, sensitivity) |
|---|---|---|
| 64 Product Lifecycle | Products, revisions, version-scoped bills of materials, engineering changes | `plm.view`, `plm.manage`, `plm.review` (64, normal) |
| 65 Repairs & Returns | Return authorisations and repair cases, with a controlled status path | `repairs.view`, `repairs.manage`, `repairs.review` (65, normal) |
| 66 Shipping & Delivery | Dispatch jobs and append-only tracking history | `deliveries.view` (new), `deliveries.manage` (existing; reused, audit B4) (66, normal) |
| 23 eCommerce: independent shops | Register a shop on its own domain (no Website Builder record needed), prove the domain by DNS TXT, then use it as a catalogue source | existing eCommerce access (`pf_manager('marketplace')`) |
| 22 Website Builder | "Open builder for this project" from a project; safer site checks | existing Website Builder access |

## Fixes over the drafts

- **Owner admitted (B1):** `ap_active_staff()` replaced by `is_staff()` in 64–66.
- **Keys (B3/B4):** all keys are registered with `app_no` and sensitivity. Shipping uses the existing `deliveries.manage`. The draft's `delivery.*` keys were not created.
- **Separation of duties (64):** whoever submits an engineering change cannot review it, the owner included. Tested.
- **Lockdown:**
  - Anonymous visitors are refused on every function.
  - Trigger functions and the new tables' sequences are revoked.
  - Only the service role can mark a shop verified.
- **eCommerce shop form:** the draft hid the existing "add a Website Builder shop" form inside a collapsed section. It stays open unless independent shops exist.
- **Shipping tab highlight:** the draft's "Dispatch board" tab always looked selected. Fixed.
- **App 23 (B8):** the draft was tested only on a stand-in database. It is now tested on a copy of live, with its three files combined in their required order.
  - The three live marketplace functions it replaces (`mk_source_add`, `mk_ticket_for`, `mk_get`) were compared line by line with live. Only the registered-shop path is added.
  - Their permissions match live: the sync worker keeps access, outsiders stay locked out.
- **App 22 site checker:** each redirect is now checked before it is followed, which prevents SSRF.
  - The draft refused every cross-host redirect, which would have broken `site.com` → `www.site.com`. That one form is now allowed; look-alike hosts are refused.
  - After the redirect, the pages are read from where the site actually lives.
  - The draft's own redirect test was also wrong (it expected only 2 requests on a verified site) and is corrected.

## Sync

- **Repairs & Returns:** a case can be handed to a team member with Repairs access ("Handled by"). They are notified ("Repair case assigned: …", Open → Repairs & Returns) and it counts in their My Day.
- **Shipping & Delivery:** a job can be handed to a team member with Shipping access. They are notified ("Delivery assigned: …", Open → Shipping & Delivery). It counts in their My Day, and dated jobs in the next 7 days show in "Next up".
- **Assignment picker:** only lists people with the app's manage permission; the database refuses anyone else.

## Database (live versions)

`20261218000636_app64_product_lifecycle`, `000709_app65_repairs_returns`, `000755_app66_shipping_delivery`, `000908_app23_independent_shops`.

## Server functions

- `commerce-shop-verify` (new, v1): checks the exact DNS TXT record through a fixed resolver, then marks the shop verified with the service role.
- `platform-connect` (v2): the safer redirect handling above. `index.ts` is unchanged.
- Smoke test: both answer and refuse anyone not signed in (401).

## Checks

| Check | Result |
|---|---|
| `tests/db/wave4_operations_test.sql` | 60/60 |
| All 25 existing DB suites, before vs after | identical (sync_layer counts check made tolerant of the new `repairs`/`deliveries` counts) |
| `tests/ui/wave4_ui.py` (owner, staff with access, staff without; phone and desktop) | 50/50 |
| Edge tests: site checker / market sync | 43/43 / 28/28 |
| Source checks (`npm test`) | 272 passed, 0 failed |
| Existing browser suites: shop, websites, menu, wave1–3, sync, dialogs, governance, gs sections, todo, work | 112, 69, 66, 42, 34, 86, 20, 50, 30, 117, 57, 80, all passing |
| projects_ui | 40/42: the 2 known stale-date failures that also fail on `main` |
| Live before apply = tested starting copy | yes (`7a9b86f9`) |
| Live after apply = tested copy + 4 migrations | yes: combined `9135ff68`, 496 functions, 166 triggers, 0 tables without RLS, 0 new functions open to anon |

Evidence: `docs/evidence/wave4/`.
