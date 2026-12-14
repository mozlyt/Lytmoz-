-- Lytmoz HQ Calendar: shared team schedule in the existing HQ Supabase project.
-- Access is governed by the existing is_staff()/is_admin() authorization helpers.
create table if not exists public.hq_calendar_events (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.profiles(id) on delete cascade,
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
create index if not exists hq_calendar_events_start_idx
  on public.hq_calendar_events (starts_at);
create index if not exists hq_calendar_events_creator_idx
  on public.hq_calendar_events (created_by, starts_at);
alter table public.hq_calendar_events enable row level security;
grant select, insert, update, delete on public.hq_calendar_events to authenticated;

drop policy if exists hq_calendar_events_read on public.hq_calendar_events;
create policy hq_calendar_events_read on public.hq_calendar_events
for select to authenticated
using (
  (select public.is_staff())
  and (visibility = 'organisation' or created_by = (select auth.uid()))
);

drop policy if exists hq_calendar_events_insert on public.hq_calendar_events;
create policy hq_calendar_events_insert on public.hq_calendar_events
for insert to authenticated
with check (
  (select public.is_staff())
  and created_by = (select auth.uid())
);

drop policy if exists hq_calendar_events_update on public.hq_calendar_events;
create policy hq_calendar_events_update on public.hq_calendar_events
for update to authenticated
using (
  (select public.is_staff())
  and created_by = (select auth.uid())
)
with check (
  (select public.is_staff())
  and created_by = (select auth.uid())
);

drop policy if exists hq_calendar_events_delete on public.hq_calendar_events;
create policy hq_calendar_events_delete on public.hq_calendar_events
for delete to authenticated
using (
  (select public.is_staff())
  and created_by = (select auth.uid())
);
