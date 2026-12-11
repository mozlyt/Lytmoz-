-- MIGRATION: App 18 CRM.
-- Builds on the existing consultation requests (public.leads): the website consultation form and the prototype
-- "accept / ask for changes" link keep writing to it exactly as before, and the existing Consultations screens keep
-- working. The CRM adds to each lead: who owns it, contact details, source, deal value, expected close, next step
-- with a date, lost reason, and a link to an existing client and business; plus an append-only activity history
-- (calls, WhatsApp, emails, meetings, notes, stage changes, hand-overs).
-- Pipeline stages are the existing statuses: new, contacted, call_booked (meeting booked), audit_sent (proposal sent),
-- won, lost. No second record of prospects.
-- Permissions: consultations.view reads; consultations.manage works leads (own or unassigned); crm.manage (new)
-- assigns anyone, reopens won or lost leads and changes any lead. The owner can do everything.
-- Signed-out visitors can still only send a request: anything else they put in the new columns is cleared.
-- Additive only: new nullable or defaulted columns on leads, one new table, new functions; lead_staff_guard keeps
-- refusing direct edits other than the status, and lets the CRM functions through.
-- Tested only on a disposable private copy (tests/db/app18_crm_test.sql).

begin;

insert into public.org_permissions (key, description) values
  ('consultations.view', 'See consultation requests'),
  ('consultations.manage', 'Update consultation requests'),
  ('crm.manage', 'Assign any lead, reopen won or lost leads and change any lead')
on conflict (key) do nothing;

-- ---------- leads: CRM details ----------
alter table public.leads
  add column email text check (email is null or (char_length(email) <= 200 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  add column company text check (company is null or char_length(btrim(company)) between 1 and 160),
  add column source text not null default 'website' check (source in ('website', 'prototype', 'referral', 'whatsapp', 'phone', 'walk_in', 'social', 'event', 'other')),
  add column owner_id uuid references public.profiles(id) on delete set null,
  add column value_cents bigint check (value_cents is null or (value_cents >= 0 and value_cents <= 100000000000)),
  add column currency text not null default 'GHS' check (currency in ('GHS', 'USD', 'EUR', 'GBP', 'NGN')),
  add column expected_close date,
  add column next_step text check (next_step is null or char_length(btrim(next_step)) between 2 and 300),
  add column next_step_at timestamptz,
  add column lost_reason text check (lost_reason is null or char_length(lost_reason) <= 1000),
  add column client_id uuid references public.profiles(id) on delete set null,
  add column organization_id bigint references public.organizations(id) on delete set null,
  add column updated_at timestamptz not null default now(),
  add column last_activity_at timestamptz;
create index leads_owner_idx on public.leads (owner_id);
create index leads_status_idx on public.leads (status);
create index leads_next_step_idx on public.leads (next_step_at) where next_step_at is not null;
-- existing prototype responses came from the prototype link
update public.leads set source = 'prototype'
 where message like 'ACCEPTED the prototype "%' or message like 'Wants changes to the prototype "%';

create table public.lead_events (
  id bigint generated always as identity primary key,
  lead_id bigint not null references public.leads(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('created', 'stage', 'assigned', 'edited', 'linked', 'next_step', 'note', 'call', 'whatsapp', 'email', 'meeting')),
  detail jsonb not null default '{}'::jsonb,
  note text check (note is null or char_length(note) <= 4000),
  at timestamptz not null default clock_timestamp()
);
create index lead_events_lead_idx on public.lead_events (lead_id);
create index lead_events_actor_idx on public.lead_events (actor);
create or replace function public.lead_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Lead history cannot be changed.'; end $$;
create trigger lead_events_no_edit before update or delete on public.lead_events
  for each row execute function public.lead_events_no_edit();

-- ---------- access ----------
create or replace function public.crm_viewer()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('consultations.view') and public.ap_active_staff((select auth.uid())));
$$;
create or replace function public.crm_worker()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('consultations.manage') and public.ap_active_staff((select auth.uid())));
$$;
create or replace function public.crm_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('crm.manage') and public.has_permission('consultations.manage') and public.ap_active_staff((select auth.uid())));
$$;
-- someone who can own leads: the owner, or active staff who hold consultations.manage by any route
create or replace function public.crm_can_own(p uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles x where x.id = p and x.role = 'admin')
      or (public.ap_active_staff(p) and public.gov_effective(p, 'consultations.manage'));
$$;

alter table public.lead_events enable row level security;
create policy "consultation staff see lead history" on public.lead_events for select to authenticated using ((select public.crm_viewer()));
revoke all on public.lead_events from public, anon, authenticated;
grant select on public.lead_events to authenticated;

-- ---------- triggers on leads ----------
-- requests from the website (or any direct insert) cannot set CRM details; the CRM functions can
create or replace function public.crm_lead_intake()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if current_setting('lytmoz.crm_write', true) is distinct from 'on' then
    new.email := null; new.company := null; new.owner_id := null; new.value_cents := null; new.currency := 'GHS';
    new.expected_close := null; new.next_step := null; new.next_step_at := null; new.lost_reason := null;
    new.client_id := null; new.organization_id := null; new.last_activity_at := null;
    new.source := case when new.message like 'ACCEPTED the prototype "%' or new.message like 'Wants changes to the prototype "%' then 'prototype' else 'website' end;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger crm_lead_intake before insert on public.leads for each row execute function public.crm_lead_intake();

-- direct edits by staff stay limited to the status (as before); the CRM functions set lytmoz.crm_write
create or replace function public.lead_staff_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if public.is_admin() or current_setting('lytmoz.crm_write', true) = 'on' then return new; end if;
  if (to_jsonb(new) - 'status') is distinct from (to_jsonb(old) - 'status') then raise exception 'You can only change the status of a consultation.'; end if;
  return new;
end $$;

-- runs after lead_staff_guard (triggers fire in name order)
create or replace function public.crm_lead_touch()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if to_jsonb(new) is distinct from to_jsonb(old) then new.updated_at := now(); end if;
  if new.status is distinct from old.status then
    new.last_activity_at := now();
    if new.status <> 'lost' then new.lost_reason := null; end if;
  end if;
  return new;
end $$;
create trigger zz_crm_lead_touch before update on public.leads for each row execute function public.crm_lead_touch();

-- history: every new lead and every stage change, from the CRM or the older Consultations screens
create or replace function public.crm_lead_history()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.lead_events (lead_id, actor, kind, detail) values (new.id, auth.uid(), 'created', jsonb_build_object('source', new.source));
  elsif new.status is distinct from old.status then
    insert into public.lead_events (lead_id, actor, kind, detail, note)
    values (new.id, auth.uid(), 'stage', jsonb_build_object('from', old.status, 'to', new.status), nullif(current_setting('lytmoz.crm_why', true), ''));
  end if;
  return null;
end $$;
create trigger crm_lead_history after insert or update on public.leads for each row execute function public.crm_lead_history();

-- ---------- helpers ----------
create or replace function public.crm_open(st text)
 returns boolean language sql immutable set search_path to '' as $$ select st in ('new', 'contacted', 'call_booked', 'audit_sent'); $$;

create or replace function public.crm_row(l public.leads)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('id', l.id, 'name', l.name, 'company', l.company, 'whatsapp', l.whatsapp, 'email', l.email, 'website', l.website,
    'message', l.message, 'status', l.status, 'source', l.source, 'owner_id', l.owner_id, 'owner', (select name from public.profiles where id = l.owner_id),
    'value_cents', l.value_cents, 'currency', l.currency, 'expected_close', l.expected_close, 'next_step', l.next_step, 'next_step_at', l.next_step_at,
    'lost_reason', l.lost_reason, 'client_id', l.client_id, 'organization_id', l.organization_id,
    'client', (select coalesce(nullif(c.company, ''), c.name) from public.profiles c where c.id = l.client_id),
    'organization', (select o.name from public.organizations o where o.id = l.organization_id),
    'created_at', l.created_at, 'updated_at', l.updated_at, 'last_activity_at', l.last_activity_at,
    'overdue', public.crm_open(l.status) and l.next_step_at is not null and l.next_step_at < now(),
    'stale', public.crm_open(l.status) and coalesce(l.last_activity_at, l.created_at) < now() - interval '7 days');
$$;

-- lock a lead the current person may change; managers any lead, workers their own or unassigned ones
create or replace function public.crm_lock(lid bigint)
 returns public.leads language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads;
begin
  if not public.crm_worker() then raise exception 'You can see consultations but not work on them.' using errcode = '42501'; end if;
  select * into l from public.leads where id = lid for update;
  if not found then raise exception 'Lead not found.'; end if;
  if not public.crm_manager() and l.owner_id is not null and l.owner_id <> auth.uid() then
    raise exception 'This lead belongs to someone else. Ask them or a CRM manager.' using errcode = '42501'; end if;
  perform set_config('lytmoz.crm_write', 'on', true);
  return l;
end $$;

create or replace function public.crm_clean_text(t text)
 returns text language sql immutable set search_path to '' as $$ select nullif(btrim(coalesce(t, '')), ''); $$;

-- ---------- reading ----------
create or replace function public.crm_who()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('view', public.crm_viewer(), 'work', public.crm_worker(), 'manage', public.crm_manager(), 'owner', public.is_admin(), 'me', auth.uid());
$$;

-- view: open, mine, unassigned, followups, won, lost, all; stage narrows open views
create or replace function public.crm_list(view_ text, stage_ text, q_ text)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); q text := lower(public.crm_clean_text(q_));
begin
  if not public.crm_viewer() then raise exception 'Lytmoz staff with consultation access only.' using errcode = '42501'; end if;
  if coalesce(view_, 'open') not in ('open', 'mine', 'unassigned', 'followups', 'won', 'lost', 'all') then raise exception 'Unknown view.'; end if;
  return (select coalesce(json_agg(public.crm_row(l) order by
        case when coalesce(view_, 'open') = 'followups' then l.next_step_at end nulls last,
        (public.crm_open(l.status) and l.next_step_at < now()) desc, l.created_at desc), '[]'::json)
    from (select * from public.leads x
           where case coalesce(view_, 'open')
                   when 'open' then public.crm_open(x.status)
                   when 'mine' then public.crm_open(x.status) and x.owner_id = me
                   when 'unassigned' then public.crm_open(x.status) and x.owner_id is null
                   when 'followups' then public.crm_open(x.status) and x.next_step_at is not null and x.next_step_at < (date_trunc('day', now() at time zone 'Africa/Accra') + interval '1 day') at time zone 'Africa/Accra'
                   when 'won' then x.status = 'won'
                   when 'lost' then x.status = 'lost'
                   else true end
             and (stage_ is null or stage_ = '' or x.status = stage_)
             and (q is null or lower(x.name || ' ' || coalesce(x.company, '') || ' ' || x.whatsapp || ' ' || coalesce(x.email, '') || ' ' || coalesce(x.website, '') || ' ' || x.message) like '%' || q || '%')
           order by x.id desc limit 300) l);
end $$;

create or replace function public.crm_stats(days_ int)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare d int := least(greatest(coalesce(days_, 30), 1), 365); since timestamptz := now() - make_interval(days => least(greatest(coalesce(days_, 30), 1), 365));
        won int; lost int; eod timestamptz := (date_trunc('day', now() at time zone 'Africa/Accra') + interval '1 day') at time zone 'Africa/Accra';
begin
  if not public.crm_viewer() then raise exception 'Lytmoz staff with consultation access only.' using errcode = '42501'; end if;
  -- won or lost in the period: the latest stage change into it
  select count(*) filter (where l.status = 'won'), count(*) filter (where l.status = 'lost') into won, lost
    from public.leads l where l.status in ('won', 'lost')
     and (select max(e.at) from public.lead_events e where e.lead_id = l.id and e.kind = 'stage' and e.detail ->> 'to' = l.status) >= since;
  return json_build_object('days', d,
    'stages', (select coalesce(json_object_agg(s, n), '{}'::json) from (select status s, count(*) n from public.leads where public.crm_open(status) group by status) x),
    'pipeline', (select coalesce(json_agg(json_build_object('currency', currency, 'value_cents', v, 'leads', n) order by currency), '[]'::json)
                   from (select currency, sum(value_cents) v, count(*) n from public.leads where public.crm_open(status) and value_cents is not null group by currency) x),
    'open', (select count(*) from public.leads where public.crm_open(status)),
    'unassigned', (select count(*) from public.leads where public.crm_open(status) and owner_id is null),
    'overdue', (select count(*) from public.leads where public.crm_open(status) and next_step_at < now()),
    'due_today', (select count(*) from public.leads where public.crm_open(status) and next_step_at >= now() and next_step_at < eod),
    'stale', (select count(*) from public.leads where public.crm_open(status) and coalesce(last_activity_at, created_at) < now() - interval '7 days'),
    'new_in_period', (select count(*) from public.leads where created_at >= since),
    'won', won, 'lost', lost,
    'win_rate', case when won + lost > 0 then round(100.0 * won / (won + lost)) end,
    'won_value', (select coalesce(json_agg(json_build_object('currency', currency, 'value_cents', v) order by currency), '[]'::json)
                   from (select l.currency, sum(l.value_cents) v from public.leads l where l.status = 'won' and l.value_cents is not null
                          and (select max(e.at) from public.lead_events e where e.lead_id = l.id and e.kind = 'stage' and e.detail ->> 'to' = 'won') >= since group by l.currency) x),
    'sources', (select coalesce(json_object_agg(source, n), '{}'::json) from (select source, count(*) n from public.leads where created_at >= since group by source) x),
    'lost_reasons', (select coalesce(json_agg(json_build_object('reason', lost_reason, 'n', n) order by n desc), '[]'::json)
                       from (select lost_reason, count(*) n from public.leads l where l.status = 'lost' and l.lost_reason is not null
                              and (select max(e.at) from public.lead_events e where e.lead_id = l.id and e.kind = 'stage' and e.detail ->> 'to' = 'lost') >= since
                             group by lost_reason order by count(*) desc limit 5) x),
    'owners', (select coalesce(json_agg(json_build_object('owner', coalesce(p.name, 'Unassigned'), 'open', n) order by n desc), '[]'::json)
                 from (select owner_id, count(*) n from public.leads where public.crm_open(status) group by owner_id) x left join public.profiles p on p.id = x.owner_id));
end $$;

create or replace function public.crm_get(lid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare l public.leads; me uuid := auth.uid();
begin
  if not public.crm_viewer() then raise exception 'Lytmoz staff with consultation access only.' using errcode = '42501'; end if;
  select * into l from public.leads where id = lid;
  if not found then raise exception 'Lead not found.'; end if;
  return json_build_object('lead', public.crm_row(l),
    'can_edit', public.crm_worker() and (public.crm_manager() or l.owner_id is null or l.owner_id = me),
    'can_assign', public.crm_manager(), 'can_take', public.crm_worker() and l.owner_id is null and public.crm_can_own(me),
    'can_reopen', public.crm_manager() and not public.crm_open(l.status),
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'note', e.note, 'at', e.at, 'who', p.name) order by e.at desc, e.id desc), '[]'::json)
                  from public.lead_events e left join public.profiles p on p.id = e.actor where e.lead_id = l.id),
    'earlier', (select coalesce(json_agg(json_build_object('id', x.id, 'status', x.status, 'created_at', x.created_at, 'message', left(x.message, 160)) order by x.id desc), '[]'::json)
                  from public.leads x where x.id <> l.id and x.whatsapp = l.whatsapp));
end $$;

-- people a lead can be given to, and clients and businesses to link
create or replace function public.crm_people()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.crm_worker() then raise exception 'You can see consultations but not work on them.' using errcode = '42501'; end if;
  return json_build_object(
    'owners', (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name) order by p.role <> 'admin', p.name), '[]'::json)
                 from public.profiles p where p.role in ('admin', 'staff') and public.crm_can_own(p.id)),
    'clients', (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name)) order by coalesce(nullif(c.company, ''), c.name)), '[]'::json)
                  from public.profiles c where c.role = 'client'),
    'organizations', (select coalesce(json_agg(json_build_object('id', o.id, 'name', o.name) order by o.name), '[]'::json) from public.organizations o));
end $$;

-- ---------- working leads ----------
-- staff add a lead they found themselves (phone, walk-in, referral...)
create or replace function public.crm_create(f jsonb)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); nid bigint; own uuid; src text := coalesce(public.crm_clean_text(f ->> 'source'), 'other'); v bigint;
begin
  if not public.crm_worker() then raise exception 'You can see consultations but not add leads.' using errcode = '42501'; end if;
  if f is null or jsonb_typeof(f) <> 'object' then raise exception 'Give the lead''s details.'; end if;
  own := coalesce(nullif(f ->> 'owner_id', '')::uuid, case when public.crm_can_own(me) then me end);
  if own is not null and own <> me and not public.crm_manager() then raise exception 'Only a CRM manager can give a new lead to someone else.' using errcode = '42501'; end if;
  if own is not null and not public.crm_can_own(own) then raise exception 'That person cannot own leads.'; end if;
  if src not in ('website', 'prototype', 'referral', 'whatsapp', 'phone', 'walk_in', 'social', 'event', 'other') then raise exception 'Choose where the lead came from.'; end if;
  v := nullif(f ->> 'value_cents', '')::bigint;
  if v is not null and (v < 0 or v > 100000000000) then raise exception 'Give a deal value between 0 and 1,000,000,000.'; end if;
  if char_length(coalesce(public.crm_clean_text(f ->> 'name'), '')) not between 2 and 120 then raise exception 'Give the person''s name (2 to 120 characters).'; end if;
  if coalesce(public.crm_clean_text(f ->> 'whatsapp'), '') !~ '^[+0-9][0-9 ()./-]{5,39}$' then raise exception 'Give a WhatsApp or phone number.'; end if;
  if char_length(coalesce(public.crm_clean_text(f ->> 'message'), '')) not between 2 and 8000 then raise exception 'Say what they need (2 to 8000 characters).'; end if;
  if public.crm_clean_text(f ->> 'email') is not null and public.crm_clean_text(f ->> 'email') !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That email address does not look right.'; end if;
  perform set_config('lytmoz.crm_write', 'on', true);
  insert into public.leads (name, whatsapp, email, company, website, message, source, owner_id, value_cents, currency, expected_close, last_activity_at)
  values (public.crm_clean_text(f ->> 'name'), public.crm_clean_text(f ->> 'whatsapp'), public.crm_clean_text(f ->> 'email'), public.crm_clean_text(f ->> 'company'),
          left(public.crm_clean_text(f ->> 'website'), 500), public.crm_clean_text(f ->> 'message'), src, own, v,
          upper(coalesce(public.crm_clean_text(f ->> 'currency'), 'GHS')), nullif(f ->> 'expected_close', '')::date, now())
  returning id into nid;
  if own is not null then insert into public.lead_events (lead_id, kind, detail) values (nid, 'assigned', jsonb_build_object('to', own)); end if;
  return nid;
end $$;

-- edit contact and deal details; the person's own words (message) are never changed
create or replace function public.crm_update(lid bigint, f jsonb)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid); n public.leads; changed text[];
begin
  if f is null or jsonb_typeof(f) <> 'object' then raise exception 'Nothing to change.'; end if;
  n := l;
  if f ? 'name' then n.name := public.crm_clean_text(f ->> 'name'); if char_length(coalesce(n.name, '')) not between 2 and 120 then raise exception 'Give the person''s name (2 to 120 characters).'; end if; end if;
  if f ? 'whatsapp' then n.whatsapp := public.crm_clean_text(f ->> 'whatsapp'); if coalesce(n.whatsapp, '') !~ '^[+0-9][0-9 ()./-]{5,39}$' then raise exception 'Give a WhatsApp or phone number.'; end if; end if;
  if f ? 'email' then n.email := public.crm_clean_text(f ->> 'email'); if n.email is not null and n.email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That email address does not look right.'; end if; end if;
  if f ? 'company' then n.company := public.crm_clean_text(f ->> 'company'); end if;
  if f ? 'website' then n.website := left(public.crm_clean_text(f ->> 'website'), 500); end if;
  if f ? 'source' then n.source := public.crm_clean_text(f ->> 'source');
    if n.source is null or n.source not in ('website', 'prototype', 'referral', 'whatsapp', 'phone', 'walk_in', 'social', 'event', 'other') then raise exception 'Choose where the lead came from.'; end if; end if;
  if f ? 'value_cents' then n.value_cents := nullif(f ->> 'value_cents', '')::bigint;
    if n.value_cents is not null and (n.value_cents < 0 or n.value_cents > 100000000000) then raise exception 'Give a deal value between 0 and 1,000,000,000.'; end if; end if;
  if f ? 'currency' then n.currency := upper(coalesce(public.crm_clean_text(f ->> 'currency'), 'GHS'));
    if n.currency not in ('GHS', 'USD', 'EUR', 'GBP', 'NGN') then raise exception 'Choose the currency.'; end if; end if;
  if f ? 'expected_close' then n.expected_close := nullif(f ->> 'expected_close', '')::date;
    if n.expected_close is not null and (n.expected_close < current_date - 365 or n.expected_close > current_date + 730) then raise exception 'The expected close date must be within two years.'; end if; end if;
  select array_agg(k order by k) into changed from jsonb_object_keys(to_jsonb(n)) k where to_jsonb(n) -> k is distinct from to_jsonb(l) -> k;
  if changed is null then return false; end if;
  update public.leads set name = n.name, whatsapp = n.whatsapp, email = n.email, company = n.company, website = n.website, source = n.source,
    value_cents = n.value_cents, currency = n.currency, expected_close = n.expected_close, last_activity_at = now() where id = lid;
  insert into public.lead_events (lead_id, kind, detail) values (lid, 'edited', jsonb_build_object('fields', to_jsonb(changed),
    'value_cents', case when 'value_cents' = any (changed) then n.value_cents end));
  return true;
end $$;

-- move along the pipeline; lost needs a reason; reopening a won or lost lead is for CRM managers
create or replace function public.crm_stage(lid bigint, stage_ text, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid); why text := public.crm_clean_text(why_);
begin
  if stage_ is null or stage_ not in ('new', 'contacted', 'call_booked', 'audit_sent', 'won', 'lost') then raise exception 'Unknown stage.'; end if;
  if stage_ = l.status then raise exception 'The lead is already at that stage.'; end if;
  if not public.crm_open(l.status) and not public.crm_manager() then raise exception 'Only a CRM manager can reopen a won or lost lead.' using errcode = '42501'; end if;
  if stage_ = 'lost' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the lead was lost.'; end if;
  if char_length(coalesce(why, '')) > 1000 then raise exception 'Keep the reason under 1000 characters.'; end if;
  perform set_config('lytmoz.crm_why', coalesce(why, ''), true);
  update public.leads set status = stage_, lost_reason = case when stage_ = 'lost' then why end,
    next_step = case when public.crm_open(stage_) then next_step end, next_step_at = case when public.crm_open(stage_) then next_step_at end
   where id = lid;
  perform set_config('lytmoz.crm_why', '', true);
  return true;
end $$;

-- give a lead to someone: managers to anyone; others may take an unassigned lead or hand back their own
create or replace function public.crm_assign(lid bigint, person uuid)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid); me uuid := auth.uid();
begin
  if person is not distinct from l.owner_id then raise exception 'The lead is already with that person.'; end if;
  if not public.crm_manager() then
    if person is not null and person <> me then raise exception 'Only a CRM manager can give a lead to someone else.' using errcode = '42501'; end if;
  end if;
  if person is not null and not public.crm_can_own(person) then raise exception 'That person cannot own leads.'; end if;
  update public.leads set owner_id = person where id = lid;
  insert into public.lead_events (lead_id, kind, detail) values (lid, 'assigned', jsonb_build_object('from', l.owner_id, 'to', person));
  return true;
end $$;

-- record a call, WhatsApp, email, meeting or note; a first contact moves a new lead to contacted
create or replace function public.crm_log(lid bigint, kind_ text, note_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid); t text := public.crm_clean_text(note_);
begin
  if kind_ is null or kind_ not in ('note', 'call', 'whatsapp', 'email', 'meeting') then raise exception 'Choose what happened.'; end if;
  if char_length(coalesce(t, '')) not between 2 and 4000 then raise exception 'Write what happened (2 to 4000 characters).'; end if;
  insert into public.lead_events (lead_id, kind, note) values (lid, kind_, t);
  update public.leads set last_activity_at = now(), status = case when kind_ <> 'note' and l.status = 'new' then 'contacted' else status end where id = lid;
  return true;
end $$;

-- the next thing to do and when; empty clears it
create or replace function public.crm_next(lid bigint, step_ text, at_ timestamptz)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid); s text := public.crm_clean_text(step_);
begin
  if not public.crm_open(l.status) then raise exception 'Won or lost leads have no next step.'; end if;
  if s is null then
    update public.leads set next_step = null, next_step_at = null where id = lid;
  else
    if char_length(s) not between 2 and 300 then raise exception 'Describe the next step (2 to 300 characters).'; end if;
    if at_ is null or at_ < now() - interval '1 day' or at_ > now() + interval '1 year' then raise exception 'Choose when, from today up to a year ahead.'; end if;
    update public.leads set next_step = s, next_step_at = at_ where id = lid;
  end if;
  insert into public.lead_events (lead_id, kind, detail, note) values (lid, 'next_step', jsonb_build_object('at', case when s is not null then at_ end), s);
  return true;
end $$;

-- link to an existing client account and business (or clear)
create or replace function public.crm_link(lid bigint, client_ uuid, org_ bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare l public.leads := public.crm_lock(lid);
begin
  if client_ is not null and not exists (select 1 from public.profiles where id = client_ and role = 'client') then raise exception 'Choose a client account.'; end if;
  if org_ is not null and not exists (select 1 from public.organizations where id = org_) then raise exception 'Business not found.'; end if;
  if client_ is not distinct from l.client_id and org_ is not distinct from l.organization_id then return false; end if;
  update public.leads set client_id = client_, organization_id = org_ where id = lid;
  insert into public.lead_events (lead_id, kind, detail) values (lid, 'linked', jsonb_build_object('client', client_, 'organization', org_));
  return true;
end $$;

-- ---------- rights ----------
revoke all on function public.lead_events_no_edit(), public.crm_viewer(), public.crm_worker(), public.crm_manager(), public.crm_can_own(uuid),
  public.crm_lead_intake(), public.crm_lead_touch(), public.crm_lead_history(), public.crm_open(text), public.crm_row(public.leads), public.crm_lock(bigint),
  public.crm_clean_text(text), public.crm_who(), public.crm_list(text, text, text), public.crm_stats(int), public.crm_get(bigint), public.crm_people(),
  public.crm_create(jsonb), public.crm_update(bigint, jsonb), public.crm_stage(bigint, text, text), public.crm_assign(bigint, uuid),
  public.crm_log(bigint, text, text), public.crm_next(bigint, text, timestamptz), public.crm_link(bigint, uuid, bigint) from public, anon;
grant execute on function public.crm_viewer(), public.crm_who(), public.crm_list(text, text, text), public.crm_stats(int), public.crm_get(bigint), public.crm_people(),
  public.crm_create(jsonb), public.crm_update(bigint, jsonb), public.crm_stage(bigint, text, text), public.crm_assign(bigint, uuid),
  public.crm_log(bigint, text, text), public.crm_next(bigint, text, timestamptz), public.crm_link(bigint, uuid, bigint) to authenticated;
revoke all on function public.lead_events_no_edit(), public.crm_worker(), public.crm_manager(), public.crm_can_own(uuid),
  public.crm_lead_intake(), public.crm_lead_touch(), public.crm_lead_history(), public.crm_open(text), public.crm_row(public.leads), public.crm_lock(bigint),
  public.crm_clean_text(text) from authenticated;

commit;
