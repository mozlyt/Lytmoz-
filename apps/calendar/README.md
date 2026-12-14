# Calendar — Phase A application

A shared organisational calendar for scheduling work, meetings and personal events.

## Included workflow
- Month, week and agenda views.
- Navigate periods and jump to today.
- Select a day and review its schedule.
- Create, edit and delete events.
- Event types: work, meeting and personal.
- Organisation-visible or creator-private events.
- Time-zone-aware date entry and end-after-start validation.
- Responsive layout and accessible labels/status messaging.

## Runtime contract
The app exports `window.LZCalendar.mount(root, context)`. The host supplies:
- `context.supabase`: the authenticated Supabase client already used by HQ.
- `context.organizationId`: the current organisation UUID.
- `context.userId`: the signed-in profile UUID.

It intentionally does not initialize a second Supabase client or read credentials. Host integration into the owner and staff navigation is a later integration-stage task; this Phase A branch keeps the app isolated and does not alter authentication/session code.

## Database
`supabase/migrations/202612140001_hq_calendar_events.sql` proposes the app-owned event table and RLS policies. It relies on the existing `organizations`, `profiles`, and `organization_members(organization_id, profile_id)` relationships visible in the current HQ code. It has not been applied to any database. Validate the referenced foreign keys and RLS in a disposable non-production database before approval.

## Safety and scope
- No production database writes or migrations.
- No deployment, merge, secrets or paid services.
- Private events are creator-only; organisation events are readable by current members.
- Event edits/deletes are creator-only in this first version. Position/role-based event management is deliberately deferred until the approved authority integration work.

## Acceptance checks
1. Authenticated member loads only their organisation's events.
2. Non-member cannot read, insert, update or delete events.
3. Private event is visible only to its creator.
4. Invalid date ranges are rejected in both UI and database.
5. Create, edit, delete and navigation work at desktop and mobile widths.
6. Empty, loading and database-error states are visible and recoverable.
