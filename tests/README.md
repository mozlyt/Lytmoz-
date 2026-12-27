# Lytmoz checks

Run the dependency-free source checks with Node.js 20 or newer:

```sh
npm test
```

These checks protect a few source-level contracts:
- no duplicate named function declarations in `admin.html`;
- separate HQ client-operations and staff-task loaders;
- separate notification and owner-dashboard read markers;
- client-only access guard in the group-candidate SQL function;
- key Paystack identity, invoice, currency and amount checks;
- invoice-row locking and updated-payment exclusion in the overpayment trigger.

The same command runs in GitHub Actions for pull requests and pushes to the working branch.

## Important limitation

These are static source checks. They do **not** start PostgreSQL or Supabase, apply migrations, simulate authenticated client/staff/HQ sessions, call Paystack, or prove that browser workflows work end to end. They are a cheap first safety net, not a production-readiness test.

A true local Supabase integration suite still needs a complete, ordered migration set and a local Supabase CLI/Docker environment. Do not point local tests at the live Lytmoz project, and do not add real credentials or service-role keys to this repository.

## Position & authority integrity (issue #34)

- `tests/position-authority-ui.test.mjs` (in `npm test`): HQ screens use the validated database paths (Appoint and Remove through `member_change`, Security summary through `owner_access_summary`).
- `tests/db/position_authority_fix_test.sql`: 112 checks as owner, HR, staff, department head, invitee and client, in one rolled-back transaction. Fixtures are written as the database admin; every check runs as the stated signed-in user.
- `tests/db/position_authority_race.sh <scratch-db> [repeats]`: six simultaneous-write scenarios. Needs `DISPOSABLE=yes`, refuses Supabase/live hosts, records both sessions' exit codes and errors, and checks the final state separately. It commits rows: use a throw-away database.

Apply `supabase/proposals/position-authority-integrity-fixes.sql` to a disposable copy first; never run these against the live project.
## Governance & Policy Engine (proposal, not applied to production)

`supabase/proposals/governance-engine.sql` extends the existing `has_permission(k)` decision point; it does not add a second permission engine.
Run its checks only on a private, disposable copy of the database structure (never the live project):

```sh
createdb gov_dev --template lytmoz_final            # structure-only copy, no live rows
# local stand-in for Supabase's auth.sessions (exists on Supabase already)
psql -d gov_dev -c "create table if not exists auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null, created_at timestamptz default now(), updated_at timestamptz default now(), factor_id uuid, aal text, not_after timestamptz, refreshed_at timestamp, user_agent text, ip inet, tag text)"
psql -d gov_dev -v ON_ERROR_STOP=1 -f supabase/proposals/governance-engine.sql
psql -d gov_dev -f tests/db/governance_engine_test.sql   # rolled back; prints PASS/FAIL per check
```

Browser checks for the owner Governance panel (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/governance_ui.py`.
Screenshots land in `docs/evidence/governance/`.
## App 10 Projects & Tasks (proposal, not applied to production)
## App 11 Timesheets (proposal, not applied to production)
## App 12 Planning (proposal, not applied to production)

On a private, disposable copy of the structure only:

```sh
createdb app10_dev --template lytmoz_final
psql -d app10_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app10-projects-tasks.sql
psql -d app10_dev -f tests/db/app10_projects_tasks_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/projects_ui.py`. Screenshots land in `docs/evidence/app10/`.
createdb app11_dev --template lytmoz_final
psql -d app11_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app11-timesheets.sql
psql -d app11_dev -f tests/db/app11_timesheets_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/timesheets_ui.py`. Screenshots land in `docs/evidence/app11/`.
createdb app12_dev --template lytmoz_final
psql -d app12_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app12-planning.sql
psql -d app12_dev -f tests/db/app12_planning_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/planning_ui.py`. Screenshots land in `docs/evidence/app12/`.

## App 13 Appointments

```sh
createdb app13_dev --template <copy of the live structure including App 06 Time Off>
psql -d app13_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app13-appointments.sql
psql -d app13_dev -f tests/db/app13_appointments_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/appointments_ui.py`. Screenshots land in `docs/evidence/app13/`.

## App 14 Field Service

```sh
createdb app14_dev --template <copy of the live structure including Apps 06 and 13>
psql -d app14_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app14-field-service.sql
psql -d app14_dev -f tests/db/app14_field_service_test.sql   # rolled back; PASS/FAIL per check
psql -d app14_dev -f tests/db/app13_appointments_test.sql    # App 13 still passes with the shared clash check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/fieldservice_ui.py`. Screenshots land in `docs/evidence/app14/`.

## App 15 Helpdesk

```sh
createdb app15_dev --template <copy of the live structure including Apps 13 and 14>
psql -d app15_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app15-helpdesk.sql
psql -d app15_dev -f tests/db/app15_helpdesk_test.sql   # rolled back; PASS/FAIL per check
```

The migration also turns existing support conversations into one ticket per client: resolved if Lytmoz replied last, open (waiting for a reply) if the client did. Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/helpdesk_ui.py`. Screenshots land in `docs/evidence/app15/`.

The Appointments browser stub now places "a meeting that has started" relative to the current time, so the checks pass at any hour (they failed before 08:00).

## App 16 To-do

```sh
createdb app16_dev --template <copy of the live structure including Apps 13, 14 and 15>
psql -d app16_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app16-todo.sql
psql -d app16_dev -f tests/db/app16_todo_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/todo_ui.py`. Screenshots land in `docs/evidence/app16/`.
Keep release copies free of sample people: a sample client added to a copy can collide with test fixtures (it made one Helpdesk and one Projects check fail on such a copy; both pass on a clean copy).

## App 17 Approvals

```sh
createdb app17_dev --template <copy of the live structure including Apps 06 to 16 and the governance engine>
psql -d app17_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app17-approvals.sql
psql -d app17_dev -f tests/db/app17_approvals_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/approvals_ui.py`. Screenshots land in `docs/evidence/app17/`.

## App 22 Website Builder
- Database: `psql -d <private copy> -f tests/db/app22_website_builder_test.sql` (97 checks: creating, planning, prototypes and checks, approval and publishing, connecting existing sites, the existing Websites & apps list, access, history).
- Connection checker logic: `node --experimental-strip-types tests/edge/platform_scan_test.mjs` (39 checks with simulated websites; no internet).
- Browser: serve the repo on :8765, then `python3 tests/ui/websites_ui.py` (69 checks, phone and desktop, owner, staff, viewer, the public site page).
## Organization tree and apps per unit (HQ architecture plan steps 2 and 3)

- `tests/governance-units.test.mjs` (in `npm test`): the Governance screen gains an Organization tab instead of a second admin home; app units and department placement change only through `gov_set_app_units` and `gs_classify`; the migration is additive, keeps today's answers while no app has units, and logs every attempt.
- `tests/db/apps_per_unit_test.sql`: 20 checks (team, department, parent department, section, owner, refusals, reason, security log). It ends by raising its report as an error, so every row it writes is rolled back. Read the PASS/FAIL lines in the error text.
- Browser checks: the Governance stub now includes sections, departments, teams and app units; `python3 tests/ui/governance_ui.py` also covers Organization and Who can use it. Screenshots land in `docs/evidence/governance/`.

## HQ plan, rest of the plan: security routine, All staff, businesses, four-section menu

Migration `supabase/migrations/20261222001516_gov_admin_code_access_review.sql` (additive; applied to the Lytmoz project only):

- **2-step sign-in for administrators** (`gov_policy.require_admin_code`, starts **off**). When the owner switches it on, a delegated administrator's capabilities count only in a session confirmed with their authenticator code (`gov_admin_code_ok`, used inside `gov_has_capability` and `gov_can_administer`). Everyday permissions are untouched and the owner is never affected. Only the owner, in a code session, switches it (`gov_set_admin_code_rule`, reason required, logged). Staff set up their code from a card above My Workspace (`assets/admin-code.js`, which reads `gov_my_admin_code`); the existing sign-in code step asks anyone with a code for it.
- **Monthly access review** (`gov_access_reviews`, `gov_access_review_items`, `gov_review_start/decide/finish`): lists every live administrator role and sensitive permission; Remove goes through `gov_revoke_admin` / `gov_end_grant` with a reason. One review open at a time. The Security overview shows it as due when none was finished in the last 30 days.
- **Security trail check** (`gov_trail_check`): confirms the security log refuses changes, and that every admin role given or removed, app switch, "Who can use it" change, department placement, 2-step rule change and finished review has its line in the log.

Screens (`assets/governance.js?v=6`): Governance is grouped into four sections, Users (Administrators, Sessions & devices), Organization, Apps (Applications) and Security (Overview, Access review, Security log). Organization adds the **Businesses** level (Lytmoz and each connected business such as MOZLYT, from `bz_overview`; MOZLYT's own database is never read) and the **All staff** group (worked out from active staff; shows where it is used: Organization Room, Documents folders shared with All staff, apps not limited by Who can use it).

Checks:

- `tests/security-routine.test.mjs` (in `npm test`): the rule ships off and spares the owner; only the owner in a code session switches it, with a reason, logged; review removals use the existing doors; the migration is additive; the screens call only the checked functions; the business level reads HQ's record only; the staff card grants nothing.
- `tests/db/security_routine_test.sql`: 24 checks on a database with the migration applied; rolls itself back.
- Browser checks: the Governance stub now includes the 2-step status, trail check, reviews, staff, folders and a connected business; `python3 tests/ui/governance_ui.py` also covers the four sections, the 2-step switch, the access review and the Organization additions.

## Phone alerts, health-check alerts and the My Workspace links

Migrations `supabase/migrations/20261222003331_hq_push_alerts.sql` and `20261222003605_hq_push_test.sql` (additive; applied to the Lytmoz project only) and the `push-send` server function:

- **Phone alerts (Web Push, free):** a person taps **Allow alerts on this phone** at the top of the Notifications Center (`assets/push-alerts.js`). The phone is registered with `push_subscribe`. Every new bell alert then makes the database ask `push-send` (through `pg_net`, with a shared secret kept in the Vault) to deliver it. Tapping the phone notification opens the HQ screen the alert names (`sw.js`, `#go=<screen>`). Phones that switched alerts off are forgotten. The alert key pair was made by `push-send` itself; the private key lives only in the Vault.
- **Send a test alert** (`push_test`): one bell alert to yourself, at most one a minute.
- **Health check failures:** a failed **daily** check writes one bell alert per run to the owner (`mo_alert_on_failure`), which also reaches the phone.
- **My Workspace:** the Meetings and Documents tabs now open the Meetings (70) and Documents (43) apps.

Checks:

- `tests/push-alerts.test.mjs` (in `npm test`): additive migrations with secrets in the Vault; a bell alert never fails because of a push; only daily checks alert, once per run; `push-send` accepts only the database's secret; the switch uses only the checked functions; the service worker shows a push and opens only HQ's own screens.
- `tests/db/push_alerts_test.sql`: 14 checks on a database with both migrations applied; rolls itself back (pg_net sends only after a commit, so no push leaves).

## Apps 38 Equity, 39 ESG, 24 Blog, 25 Forum and 76 Backup & Recovery

- `npm test` runs `tests/equity-esg-contract.test.mjs`, `tests/blog-forum-contract.test.mjs` and `tests/backup-recovery-contract.test.mjs`
  (catalogue entries, permission checks in every function, row-level security, append-only histories, and the screens'
  own calculations: cap table percentages, ESG goal progress, blog web address parts and backup file names).
- Database checks, each in one rolled-back transaction, run as the database admin after the matching migration:
  `tests/db/equity_esg_test.sql`, `tests/db/blog_forum_test.sql`, `tests/db/backup_recovery_test.sql`. They act as the
  owner, a staff member and a client, and check every refusal as well as every allowed step.

## Apps 44 Knowledge and 42 Live Chat email log

- `npm test` runs `tests/knowledge-email-log-contract.test.mjs`: closed tables, append-only history and log, the app
  switch and rights checks, and the HQ wiring for both screens.
- `tests/db/knowledge_email_log_test.sql` runs after migration `20261222060000` and rolls everything back: articles from
  draft to published to archived, who may read, write and manage, search by words, part of a title and tags, the app
  switch in Governance, logging and voiding client emails, and that history and log cannot be rewritten.

## AI Studio: Google Gemini (free tier)

- `npm test` runs `tests/ai-studio-gemini.test.mjs`: the migration only adds (Gemini next to Claude and OpenAI), the
  Gemini key keeps the owner-only, authenticator-code and Vault rules, the server sends the key in a header and asks
  Google not to store the conversation, and AI & Integrations shows Gemini with its model and prices.
- `tests/db/ai_studio_gemini_test.sql` runs after migration `20261222070000` and rolls everything back: who may save,
  read and use a Gemini key, Gemini counting as a connected AI, the Gemini settings, and that Claude, OpenAI and the
  other services still work.
- The `ai-build` server function must be deployed again after this change, so that it can call Gemini.

## Apps 41 WhatsApp and 52 Studio

- `npm test` runs `tests/whatsapp-studio-contract.test.mjs`: WhatsApp numbers and wa.me links (no paid WhatsApp
  service), the closed and guarded conversation log, and that Studio only ever asks a business for `summary` and `list`
  and never reaches a business database directly.
- `tests/db/whatsapp_studio_test.sql` runs after migration `20261222080000` and rolls everything back: logging and
  voiding WhatsApp conversations, who may use WhatsApp and Studio, the app switches in Governance, HQ's figures and the
  connected businesses in Studio, and that the log cannot be rewritten.

## App 47: Design Studio

- `npm test` runs `tests/design-studio-contract.test.mjs`: the sizes, "Resize for all", the claims check, PDF export
  and the cut-out maths in `assets/design-core.js`; that Design Studio lives inside App 47 (HQ keeps 79 apps); that the
  `hq-design` bucket is private with no delete rule; that the Cloudflare token keeps the owner-only, authenticator-code
  and Vault rules; that AI backgrounds use Cloudflare's free FLUX-1 schnell with a hard cap of 160 a day and no paid
  Google image model; and that the cut-out loads only HQ's own copy of ONNX Runtime and the U²-NetP model.
- `tests/db/design_studio_test.sql` runs after migration `20261222160000` and rolls everything back: who may open
  Design Studio, uploads, saving and versions, approval (nobody approves their own design), templates, brand kits,
  attaching to Social Media posts, the bin, the owner's settings, the App 47 switch, and that the tables stay closed.
- The new `design-ai` server function must be deployed for AI words and AI backgrounds. AI backgrounds also need a
  Cloudflare Workers AI token and Account ID, saved by the owner in Design Studio → AI settings.

## App 47: Creative House (round 1)

- `npm test` runs `tests/creative-house-contract.test.mjs`: the ready prompt that asks Claude for one Three.js canvas
  reading `window.LZ_OPTS`; that the preview frame puts its content rules and recorder ahead of pasted code; that those
  rules block forms, outside pictures and sending data anywhere but the usual open-source code hosts; that pasted code
  runs only in `<iframe sandbox="allow-scripts">` (no same-origin, pop-ups, forms or top navigation); that the four
  paid AI tools (AI video, talking avatar, AI music, upscale) are switched off; that the migration only adds; and HQ's
  wiring under AI Studio.
- `tests/db/creative_house_test.sql` runs after migration `20261222170000` and rolls everything back: who may open
  Creative House, video and voice uploads (50 MB for those, 15 MB still for pictures), saving and versions, pasted code
  limits, files that must be in storage, saving a video and cover, approval (nobody approves their own video), the
  bin, the App 47 switch, and that the table stays closed.
- Checked by hand on a 360 px phone screen in Chrome with a real Three.js house: the preview frame has no access to
  HQ, cookies or storage; one 10-second loop records as a 1080 × 1920 MP4 with the words on the video; saving uploads
  the video and its cover.
- The updated `design-ai` server function must be deployed for AI scripts, blogs, campaigns and captions.

## App 47: Creative House (round 2, photo editor)

- `npm test` runs `tests/creative-photo-contract.test.mjs`: that every crop (shape, quarter turn, straighten,
  zoom, move, flip) keeps the photo filling the frame and never goes past the photo's own pixels; that dragging
  stops at the photo's edges; that the adjustments and filters do nothing when neutral, keep see-through parts,
  and give the same grain in the preview and the saved photo; that spot heal removes a dark spot, clone copies with
  soft edges and soften blurs, each inside a small box; that every mockup fits its picture; that the editor uploads
  only `photo` and `export` files and talks to no outside site; and that the photo tools open it while the four paid
  AI tools stay off.
- No database change: photo projects use the `photo` kind and the `photo` / `result` fields that round 1 already
  checks. The original photo is kept; retouching or a cut-out is saved as a new copy beside it.
- Checked by hand on a 360 px phone screen in Chrome with a real photo: choose, adjust, filter, crop with drag,
  spot heal (and undo), clone, background removal on the phone (about 4 s), new background, phone and social-post
  mockups, save, and opening the saved project again; no sideways scroll on any tab.

## App 47: Creative House (round 3, video editor, drama and whiteboard)

- `npm test` runs `tests/creative-video-contract.test.mjs`: the timeline (clip lengths, which clip shows at any
  moment, trimming, splitting, moving), that saved clips, words, sounds and captions stay within their limits, photo
  movement that never shows a photo's edges, fit and fill, captions in short timed pieces from Whisper's words (and
  evenly spread when only sentences come back), the `.srt` file, music that goes quieter under a voice, 16 kHz WAV
  pieces of at most a minute for captions, drama and whiteboard scenes turned into one timeline, every whiteboard
  drawing drawn stroke by stroke, that the video tools open while the four paid AI tools stay off, that the editors
  never post, publish or pay, and the `design-ai` limits for AI voice (Deepgram Aura-1, 3,000 letters a day for the
  team) and captions (Whisper large v3 turbo, 30 minutes a day), both on the free Cloudflare Workers AI allowance.
- `tests/db/creative_video_test.sql` runs after migration `20261222200000` and rolls everything back: video projects
  with clips, words, captions and sound; files that must be in storage (clips, scene pictures and voices, music and
  voice tracks); the 40 clip and 400 caption limits; drama and whiteboard projects; saving the finished video and its
  cover; approval and changes; the new AI voice and caption counts; and what stays closed.
- Checked by hand on a 360 px phone screen in Chrome with a real video, photos, music, an AI voice, a microphone
  recording and automatic captions: trim, split, words, captions in four looks, the square shape, play, then a
  14-second 720 × 1280 video with sound, saved with its cover and sent for approval; a 3-scene drama with an AI
  picture and AI voices; a 3-scene whiteboard drawn stroke by stroke. No sideways scroll on any tab. A phone records
  MP4 (H.264) where Chrome offers it, otherwise WebM.
- Migration `20261222200000` and the updated `design-ai` function (actions `voice` and `captions`) must be in place
  first. AI voice and captions use the same Cloudflare token and Account ID as AI backgrounds.

## App 47: Creative House (round 4, blog writer, campaign planner and AI Create)

- `npm test` runs `tests/creative-words-contract.test.mjs`: blog web address parts the Blog app accepts, the draft
  checked the way `blog_post_save` checks it, an article preview that escapes everything and links only to https,
  campaign plans cleaned, sorted and limited to 40 posts, post dates in Accra time, posts that go to the Social Media
  calendar only as drafts on registered channels (never WhatsApp), the plan as text and as a table, AI picture styles,
  what is left of today's free allowance, the feed, that round 4 is wired in and loaded in order, that the words tools
  never post, publish or pay, and that the database update is additive and locked down.
- `tests/db/creative_words_test.sql` runs after migration `20261222210000` and rolls everything back: the AI feed (AI
  pictures and voices only, whose each item is, what is left today, no keys), taking an item out of the feed and back
  (only its maker or a template manager, the file stays), what a blog or campaign may keep (post pictures and covers
  must be in storage, at most 40 posts, articles up to 50,000 characters), a Blog draft sent and updated with Blog
  rights only, Social Media drafts on their day sent and updated with Social Media rights only, and what stays closed.
- Checked on a 360 px phone screen in Chrome with a stand-in backend: two AI pictures in the 3D-render style, the feed,
  taking one out, editing one in the photo editor, an AI voice used in a new video, the paid tools shown as off; a blog
  article written, flagged for a health claim, previewed without running any script, and sent to the Blog twice (one
  draft, updated); a 7-day campaign planned for four platforms, a post picture made, a caption written again, a
  disease claim flagged, and two posts put in the calendar twice (two drafts, updated), with TikTok and WhatsApp left
  out because they have no channel. No screen scrolls sideways.
## Franchise managers (26 Dec 2026)

On throw-away local databases only (PostgreSQL 16, run as the `postgres` user):

```sh
createdb fm_hq; P="psql -q -d fm_hq -v ON_ERROR_STOP=1"
$P -f tests/db/fixtures/franchise_managers_standin.sql -f supabase/proposals/connections-foundation.sql
$P -v v1="$(git show <commit before this change>:supabase/bridges/mozlyt/description.json)" -f tests/db/fixtures/franchise_managers_live_state.sql
$P -f supabase/migrations/20261227010000_franchise_managers.sql
psql -d fm_hq -At -f tests/db/franchise_managers_test.sql          # 47 checks, rolled back

createdb fm_mz; P="psql -q -d fm_mz -v ON_ERROR_STOP=1"            # roles anon and authenticated must exist
$P -f tests/bridge/mozlyt_copy_schema.sql -f supabase/bridges/mozlyt/door.sql -f tests/bridge/mozlyt_franchise_desk_copy.sql \
   -f supabase/bridges/mozlyt/chat-ai.sql -f supabase/bridges/mozlyt/franchise-desk.sql
psql -d fm_mz -At -f tests/bridge/mozlyt_franchise_desk_test.sql   # 39 checks, rolled back
psql -d fm_mz -At -f tests/bridge/mozlyt_door_test.sql             # the old door checks still pass (50)

node --experimental-strip-types --no-warnings tests/edge/biz_hook_test.mjs   # 11 checks; writes rows into fm_hq and fm_mz
```

Browser pictures use `tests/ui/franchise-stub.js` on top of owner, gs, wave3, partners-data and work stubs.

## Saved signatures (My signature, 27 Dec 2026)

- `tests/db/my_signatures/run.sh`: the migration on a throw-away local database built from stand-ins, then 23 checks (only the person themselves can read, set, replace or remove their saved signature; no direct table access; bad shapes refused). Never point it at Supabase.
- `tests/ui/my-signature-shots.mjs <repo> <out>`: 35 phone checks with stand-in people (needs puppeteer-core and @sparticuz/chromium), including a messy test photo cleaned into a signature. Pictures in `docs/evidence/my-signature/`.
