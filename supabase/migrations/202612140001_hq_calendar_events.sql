-- Lytmoz HQ Calendar — Phase A schema proposal.
-- Apply only after owner approval and a verified non-production migration test.
create table if not exists public.hq_calendar_events (
  id uuid primary key default gen_random_uuid(),
  organization_id bigint not null references public.organizations(id) on delete cascade,
  created_by uuid not null references public.profiles(id),
  title text not null check (char_length(trim(title)) between 1 and 160),
  description text check (description is null or char_length(description) <= 2000),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  event_type text not null default 'work' check (event_type in ('work','meeting','personal')),
  visibility text not null default 'organisation' check (visibility in ('organisation','private')),
  location text check (location is null or char_length(location) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint hq_calendar_valid_range check (ends_at > starts_at)
);
create index if not exists hq_calendar_events_org_start_idx
  on public.hq_calendar_events (organization_id, starts_at);
create index if not exists hq_calendar_events_creator_idx
  on public.hq_calendar_events (created_by, starts_at);
alter table public.hq_calendar_events enable row level security;

grant select, insert, update, delete on public.hq_calendar_events to authenticated;

-- Members can view organisation events; private events are visible only to their creator.
drop policy if exists hq_calendar_events_read on public.hq_calendar_events;
create policy hq_calendar_events_read on public.hq_calendar_events
for select to authenticated
using (
  exists (
    select 1 from public.organization_members m
    where m.organization_id = hq_calendar_events.organization_id
      and m.profile_id = (select auth.uid())
  )
  and (visibility = 'organisation' or created_by = (select auth.uid()))
);

-- Any current organisation member may create an event as themselves.
drop policy if exists hq_calendar_events_insert on public.hq_calendar_events;
create policy hq_calendar_events_insert on public.hq_calendar_events
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.organization_members m
    where m.organization_id = hq_calendar_events.organization_id
      and m.profile_id = (select auth.uid())
  )
);

-- Creators may update their own events only while they remain organisation members.
-- Ownership is retained: edits are limited to the creator until role permissions are wired.
drop policy if exists hq_calendar_events_update on public.hq_calendar_events;
create policy hq_calendar_events_update on public.hq_calendar_events
for update to authenticated
using (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.organization_members m
    where m.organization_id = hq_calendar_events.organization_id
      and m.profile_id = (select auth.uid())
  )
)
with check (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.organization_members m
    where m.organization_id = hq_calendar_events.organization_id
      and m.profile_id = (select auth.uid())
  )
);

-- Deletion also requires current membership, so a former member cannot act on old events.
drop policy if exists hq_calendar_events_delete on public.hq_calendar_events;
create policy hq_calendar_events_delete on public.hq_calendar_events
for delete to authenticated
using (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.organization_members m
    where m.organization_id = hq_calendar_events.organization_id
      and m.profile_id = (select auth.uid())
  )
);
