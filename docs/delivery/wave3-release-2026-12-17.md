# Wave 3 release: Sales & marketing (2026-12-17)

Approved by the owner ("Go ahead") as step 3 of the build order. Each app was rebuilt from current `main`, not from the stacked drafts (audit B2). The old drafts #82 and #91–#96 are replaced by this release.

## Apps now live

| App | What it does | Permission keys (app, sensitivity) |
|---|---|---|
| 18 CRM | Every consultation request from lytmoz.com with stage, owner, next follow-up and activity history | `consultations.view`, `consultations.manage` (18, normal; existing keys, now registered) |
| 58 Email Marketing | Contacts with consent evidence, campaign drafts, eligible audience counts. No sending. | `emailmarketing.view`, `emailmarketing.manage` (58, normal) |
| 59 Social Media | Channel register and post plan. No posting. | `content.view` (new), `content.manage` (existing; reused, audit B4) (59, normal) |
| 60 Marketing Automation | Journey design and simulation. Nothing runs for real. | `marketingautomation.view`, `marketingautomation.manage` (60, normal) |
| 61 Events | Events and registered attendees | `events.view`, `events.manage` (61, normal) |
| 62 Surveys & Feedback | Surveys and staff-recorded responses | `surveys.view`, `surveys.respond`, `surveys.manage` (62, normal) |
| 63 Loyalty & Gift Cards | Member points, rewards and gift-card ledgers (append-only) | `loyalty.view` (normal), `loyalty.manage`, `loyalty.redeem` (63, sensitive) |

## Fixes over the drafts

- **Owner admitted (B1):** `ap_active_staff()` replaced by `is_staff()` everywhere.
- **Keys (B3/B4):** all keys are 2-part, registered with `app_no` and sensitivity. There is no `socialmedia.*` duplicate.
- **Lockdown:** anonymous visitors are refused on every function. Trigger functions are revoked from signed-in users too. Tables have RLS on and no direct grants.
- **CRM test failures (B7):** the 4 failures were a test defect. The test looked up the lead as a user who can't read `leads`. The functions were correct.
- **CRM public form safety:** both triggers on `public.leads` catch any error and log a warning, so a lytmoz.com consultation request is always saved.
- **CRM assignment:** a lead can only go to someone with CRM access (`has_permission_for`). The team picker (`crm_team()`) lists only those people.
- **Loyalty bug:** the draft's `loyalty_context()` failed for anyone who manages or redeems, because of a bad column reference in the ledger query. Fixed, and the DB suite now checks that every app opens.
- **CRM styling:** the draft used undefined colour variables, so cards rendered white on the dark theme. It now uses the house variables and the standard `own-tabs` row.
- **Layout:** app view rows use `data-…-tab`, so `lz-layout.js` draws them as the institutional tab row. Every app has the `.head` heading.

## Sync

- Assigning a lead notifies the new owner: "Lead assigned to you", with Open → CRM.
- `my_day()` now counts the person's lead follow-ups that are due. Their follow-ups for the next 7 days appear in "Next up".
- Apps 58–63 have no assignee concept yet, so they send no notifications.

## Migrations (live versions)

`20261217205519_app18_crm`, `205558_app58_email_marketing`, `205627_app59_social_media`, `205659_app60_marketing_automation`, `205728_app61_events`, `205757_app62_surveys_feedback`, `205838_app63_loyalty_gift_cards`.

## Checks

| Check | Result |
|---|---|
| `tests/db/wave3_sales_marketing_test.sql` | 71/71 |
| Every existing DB suite, before vs after | identical (sync_layer check made tolerant of the new `leads` count) |
| `tests/ui/wave3_ui.py` (owner, staff with CRM, staff without; phone and desktop) | 86/86 |
| wave1, wave2, sync, menu, dialogs, governance, gs sections, todo, work | 42, 34, 20, 62, 50, 30, 117, 57, 80, all passing |
| Source checks (`npm test`) | 229 passed, 0 failed |
| Live before apply = tested starting copy | yes (`310f0642`) |
| Live after apply = tested copy + 7 migrations | yes: combined `7a9b86f9`, 472 functions, 161 triggers, 0 tables without RLS, 0 new functions open to anon |

Evidence: `docs/evidence/wave3/`.
