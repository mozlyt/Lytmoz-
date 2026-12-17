-- App 18 — CRM. Leads & pipeline on top of the public consultation requests (lytmoz.com form).
-- Additive: the public intake contract (leads table, its policies and the legacy status) is unchanged.
-- The two triggers on public.leads can never block a public submission: any failure is logged as a warning.
-- Sync: assigning a lead notifies the assignee (nc_notify), and their follow-ups appear in My Day.
begin;

update public.org_permissions set app_no = 18, sensitivity = 'normal'
 where key in ('consultations.view', 'consultations.manage') and app_no is null;

create table if not exists public.crm_lead_details (
  lead_id bigint primary key references public.leads(id) on delete cascade,
  stage text not null default 'new_prospect'
    check (stage in ('new_prospect','contacted','engaged','qualified','proposal_requested','proposal_sent','won','lost','nurture')),
  source text not null default 'website' check (char_length(btrim(source)) between 1 and 80),
  assigned_to uuid references public.profiles(id) on delete set null,
  next_action text check (next_action is null or char_length(next_action) <= 500),
  next_action_at timestamptz,
  qualification_note text check (qualification_note is null or char_length(qualification_note) <= 4000),
  lost_reason text check (lost_reason is null or char_length(lost_reason) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null
);

create index if not exists crm_lead_details_stage_idx on public.crm_lead_details(stage, updated_at desc);
create index if not exists crm_lead_details_owner_idx on public.crm_lead_details(assigned_to, next_action_at);

create table if not exists public.crm_lead_activities (
  id bigint generated always as identity primary key,
  lead_id bigint not null references public.leads(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  activity_type text not null check (activity_type in ('note','stage_changed','assigned','follow_up_changed','qualification_updated','source_updated')),
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index if not exists crm_lead_activities_lead_idx on public.crm_lead_activities(lead_id, created_at desc);

-- Backfill existing public consultation requests. The legacy status remains for older HQ surfaces.
insert into public.crm_lead_details(lead_id, stage, source)
select l.id,
  case l.status
    when 'contacted' then 'contacted'
    when 'call_booked' then 'engaged'
    when 'audit_sent' then 'proposal_requested'
    when 'won' then 'won'
    when 'lost' then 'lost'
    else 'new_prospect'
  end,
  'website'
from public.leads l
on conflict (lead_id) do nothing;

create or replace function public.crm_lead_seed_details()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
  insert into public.crm_lead_details(lead_id, stage, source)
  values (new.id,
    case new.status
      when 'contacted' then 'contacted'
      when 'call_booked' then 'engaged'
      when 'audit_sent' then 'proposal_requested'
      when 'won' then 'won'
      when 'lost' then 'lost'
      else 'new_prospect'
    end, 'website')
  on conflict (lead_id) do nothing;
  exception when others then raise warning 'CRM seed skipped for lead %: %', new.id, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists crm_lead_seed_details on public.leads;
create trigger crm_lead_seed_details after insert on public.leads
for each row execute function public.crm_lead_seed_details();

create or replace function public.crm_lead_sync_legacy_status()
returns trigger language plpgsql security definer set search_path = '' as $$
declare mapped text;
begin
  begin
  mapped := case new.status
    when 'contacted' then 'contacted'
    when 'call_booked' then 'engaged'
    when 'audit_sent' then 'proposal_requested'
    when 'won' then 'won'
    when 'lost' then 'lost'
    else 'new_prospect'
  end;
  update public.crm_lead_details
    set stage = mapped, updated_at = now(), updated_by = auth.uid()
    where lead_id = new.id and stage is distinct from mapped;
  if found then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (new.id, 'stage_changed', 'Stage updated from the consultation workspace to ' || mapped || '.');
  end if;
  exception when others then raise warning 'CRM stage sync skipped for lead %: %', new.id, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists crm_lead_sync_legacy_status on public.leads;
create trigger crm_lead_sync_legacy_status after update of status on public.leads
for each row when (old.status is distinct from new.status)
execute function public.crm_lead_sync_legacy_status();

alter table public.crm_lead_details enable row level security;
alter table public.crm_lead_activities enable row level security;
revoke all on public.crm_lead_details, public.crm_lead_activities from anon, authenticated;
-- No direct table writes. The database functions below enforce the CRM permission.

create or replace function public.crm_leads_list(q_ text default null, stage_ text default null, due_ text default null)
returns table (
  lead_id bigint, name text, whatsapp text, website text, message text, created_at timestamptz,
  legacy_status text, stage text, source text, assigned_to uuid, assigned_name text,
  next_action text, next_action_at timestamptz, qualification_note text, lost_reason text, updated_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to manage CRM leads.';
  end if;
  if stage_ is not null and stage_ not in ('new_prospect','contacted','engaged','qualified','proposal_requested','proposal_sent','won','lost','nurture') then
    raise exception 'Unknown lead stage.';
  end if;
  if due_ is not null and due_ not in ('overdue','today','upcoming','unscheduled') then
    raise exception 'Unknown follow-up filter.';
  end if;
  return query
  select l.id::bigint, l.name::text, l.whatsapp::text, l.website::text, l.message::text, l.created_at::timestamptz, l.status::text,
    d.stage::text, d.source::text, d.assigned_to, p.name::text, d.next_action::text, d.next_action_at::timestamptz,
    d.qualification_note::text, d.lost_reason::text, d.updated_at::timestamptz
  from public.leads l
  join public.crm_lead_details d on d.lead_id = l.id
  left join public.profiles p on p.id = d.assigned_to
  where (stage_ is null or d.stage = stage_)
    and (q_ is null or btrim(q_) = '' or
      concat_ws(' ', l.name, l.whatsapp, l.website, l.message, d.source, d.next_action) ilike '%' || btrim(q_) || '%')
    and (due_ is null
      or (due_ = 'overdue' and d.next_action_at < now())
      or (due_ = 'today' and d.next_action_at >= date_trunc('day', now()) and d.next_action_at < date_trunc('day', now()) + interval '1 day')
      or (due_ = 'upcoming' and d.next_action_at >= date_trunc('day', now()) + interval '1 day')
      or (due_ = 'unscheduled' and d.next_action_at is null))
  order by (d.next_action_at is null), d.next_action_at, l.created_at desc
  limit 250;
end $$;

create or replace function public.crm_lead_update(
  lead_id_ bigint, stage_ text, assigned_to_ uuid default null, source_ text default 'website',
  next_action_ text default null, next_action_at_ timestamptz default null,
  qualification_note_ text default null, lost_reason_ text default null
)
returns void language plpgsql security definer set search_path = '' as $$
declare old public.crm_lead_details; changed boolean;
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to manage CRM leads.';
  end if;
  if stage_ is null or stage_ not in ('new_prospect','contacted','engaged','qualified','proposal_requested','proposal_sent','won','lost','nurture') then
    raise exception 'Choose a valid lead stage.';
  end if;
  if source_ is null or char_length(btrim(source_)) not between 1 and 80 then raise exception 'Enter a source (up to 80 characters).'; end if;
  if next_action_ is not null and char_length(next_action_) > 500 then raise exception 'Follow-up action is too long.'; end if;
  if qualification_note_ is not null and char_length(qualification_note_) > 4000 then raise exception 'Qualification note is too long.'; end if;
  if stage_ = 'lost' and nullif(btrim(lost_reason_), '') is null then raise exception 'Record why this lead was lost.'; end if;
  if lost_reason_ is not null and char_length(lost_reason_) > 1000 then raise exception 'Lost reason is too long.'; end if;
  if assigned_to_ is not null and not public.has_permission_for(assigned_to_, 'consultations.manage') then
    raise exception 'Assign this lead to a team member who has CRM access.';
  end if;
  select * into old from public.crm_lead_details where lead_id = lead_id_ for update;
  if not found then raise exception 'Lead not found.'; end if;
  update public.crm_lead_details set stage = stage_, source = btrim(source_), assigned_to = assigned_to_,
    next_action = nullif(btrim(next_action_), ''), next_action_at = next_action_at_,
    qualification_note = nullif(btrim(qualification_note_), ''), lost_reason = nullif(btrim(lost_reason_), ''),
    updated_at = now(), updated_by = auth.uid()
  where lead_id = lead_id_;
  if old.source is distinct from btrim(source_) then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (lead_id_, 'source_updated', 'Lead source changed to ' || btrim(source_) || '.');
  end if;
  if old.stage is distinct from stage_ then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (lead_id_, 'stage_changed', 'Stage changed from ' || old.stage || ' to ' || stage_);
  end if;
  if old.assigned_to is distinct from assigned_to_ then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (lead_id_, 'assigned', case when assigned_to_ is null then 'Lead unassigned.' else 'Lead assigned to a team member.' end);
    if assigned_to_ is not null then
      perform public.nc_notify(assigned_to_, 'Lead assigned to you',
        coalesce((select l.name from public.leads l where l.id = lead_id_), 'A lead')
          || coalesce(' · Next: ' || nullif(btrim(next_action_), ''), ''), 'CRM', 'leads', 'normal');
    end if;
  end if;
  if old.next_action is distinct from nullif(btrim(next_action_), '') or old.next_action_at is distinct from next_action_at_ then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (lead_id_, 'follow_up_changed', coalesce(nullif(btrim(next_action_), ''), 'Follow-up cleared.'));
  end if;
  if old.qualification_note is distinct from nullif(btrim(qualification_note_), '') then
    insert into public.crm_lead_activities(lead_id, activity_type, body)
    values (lead_id_, 'qualification_updated', 'Qualification details updated.');
  end if;
end $$;

create or replace function public.crm_lead_note(lead_id_ bigint, note_ text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint;
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to manage CRM leads.';
  end if;
  if char_length(btrim(coalesce(note_, ''))) not between 2 and 4000 then raise exception 'Write a note (2 to 4,000 characters).'; end if;
  if not exists (select 1 from public.crm_lead_details where lead_id = lead_id_) then raise exception 'Lead not found.'; end if;
  insert into public.crm_lead_activities(lead_id, activity_type, body)
  values (lead_id_, 'note', btrim(note_)) returning id into n;
  return n;
end $$;

create or replace function public.crm_lead_notes(lead_id_ bigint)
returns table(activity_id bigint, activity_type text, body text, actor_name text, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to view CRM notes.';
  end if;
  if not exists (select 1 from public.crm_lead_details where lead_id = lead_id_) then raise exception 'Lead not found.'; end if;
  return query select a.id, a.activity_type, a.body, p.name::text, a.created_at
    from public.crm_lead_activities a left join public.profiles p on p.id = a.actor
    where a.lead_id = lead_id_ order by a.created_at desc limit 50;
end $$;


-- People a lead can be assigned to: the admin and active staff who hold CRM access.
create or replace function public.crm_team()
returns table(profile_id uuid, name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to manage CRM leads.';
  end if;
  return query select p.id, coalesce(nullif(p.name, ''), p.email)::text from public.profiles p
    where (p.role = 'admin' or p.role = 'staff') and public.has_permission_for(p.id, 'consultations.manage')
    order by 2;
end $$;

revoke all on function public.crm_lead_seed_details() from public, anon, authenticated;
revoke all on function public.crm_lead_sync_legacy_status() from public, anon, authenticated;
revoke all on function public.crm_leads_list(text,text,text) from public, anon;
revoke all on function public.crm_lead_update(bigint,text,uuid,text,text,timestamptz,text,text) from public, anon;
revoke all on function public.crm_lead_note(bigint,text) from public, anon;
revoke all on function public.crm_lead_notes(bigint) from public, anon;
revoke all on function public.crm_team() from public, anon;
grant execute on function public.crm_leads_list(text,text,text) to authenticated;
grant execute on function public.crm_lead_update(bigint,text,uuid,text,text,timestamptz,text,text) to authenticated;
grant execute on function public.crm_lead_note(bigint,text) to authenticated;
grant execute on function public.crm_lead_notes(bigint) to authenticated;
grant execute on function public.crm_team() to authenticated;

-- My Day: the staff member's lead follow-ups (due count and the next 7 days).
create or replace function public.my_day() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); today date := (now() at time zone 'Africa/Accra')::date;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'today', today,
    'unread', (select count(*) from public.hq_notifications where recipient_id = me and read_at is null and archived_at is null),
    'latest', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'source_app', n.source_app, 'link', n.link, 'priority', n.priority, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
               from (select * from public.hq_notifications where recipient_id = me and read_at is null and archived_at is null order by created_at desc limit 5) n),
    'shift', (select jsonb_build_object('title', s.title, 'starts_at', s.starts_at, 'ends_at', s.ends_at) from public.attendance_shifts s
              where s.profile_id = me and s.active and s.weekday = extract(dow from today)::int and today >= s.effective_from
                and (s.effective_until is null or today <= s.effective_until) order by s.starts_at limit 1),
    'attendance', (select jsonb_build_object('check_in_at', a.check_in_at, 'check_out_at', a.check_out_at, 'status', a.status)
                   from public.attendance_records a where a.profile_id = me and a.work_date = today),
    'counts', jsonb_build_object(
      'connected', (select count(*) from public.wr_cards where assigned_to = me and open),
      'tickets', (select count(*) from public.support_tickets where assignee = me and status in ('new', 'open')),
      'tasks', (select count(*) from public.work_items where assignee = me and status in ('assigned', 'in_progress', 'returned'))
             + (select count(*) from public.team_tasks where assignee = me and status in ('todo', 'doing')),
      'reviews', (select count(*) from public.work_items where reviewer = me and status = 'submitted'),
      'todos', (select count(*) from public.todos where owner = me and not done and due_on <= today),
      'learning', (select count(*) from public.learning_enrollments where profile_id = me and status in ('assigned', 'in_progress')),
      'leads', (select count(*) from public.crm_lead_details d where d.assigned_to = me and d.stage not in ('won', 'lost')
                and d.next_action_at is not null and (d.next_action_at at time zone 'Africa/Accra')::date <= today)),
    'next', (select coalesce(jsonb_agg(q.x order by q.x->>'at' nulls last), '[]'::jsonb) from (select u.x from (
        select jsonb_build_object('kind', 'Task', 'title', w.title, 'at', w.due_on::text, 'link', null) x from public.work_items w
          where w.assignee = me and w.status in ('assigned', 'in_progress', 'returned') and w.due_on is not null
        union all select jsonb_build_object('kind', 'Team task', 'title', t.title, 'at', t.due_on::text, 'link', null) from public.team_tasks t
          where t.assignee = me and t.status in ('todo', 'doing') and t.due_on is not null
        union all select jsonb_build_object('kind', 'Connected work', 'title', c.title, 'at', (c.due_at at time zone 'Africa/Accra')::date::text, 'link', null) from public.wr_cards c
          where c.assigned_to = me and c.open and c.due_at is not null
        union all select jsonb_build_object('kind', 'Training', 'title', lc.title, 'at', e.due_on::text, 'link', 'learning') from public.learning_enrollments e
          join public.learning_courses lc on lc.id = e.course_id where e.profile_id = me and e.status in ('assigned', 'in_progress') and e.due_on is not null
        union all select jsonb_build_object('kind', 'Meeting', 'title', ap.title, 'at', (ap.starts_at at time zone 'Africa/Accra')::date::text, 'link', 'ap') from public.appointments ap
          where (ap.organizer = me or exists (select 1 from public.appointment_attendees aa where aa.appointment_id = ap.id and aa.profile_id = me))
            and ap.starts_at >= now() and ap.starts_at < now() + interval '7 days' and coalesce(ap.status, '') not in ('cancelled')
        union all select jsonb_build_object('kind', 'Lead follow-up', 'title', coalesce(nullif(d.next_action, ''), 'Follow up') || ' · ' || coalesce(l.name, 'Lead'),
            'at', (d.next_action_at at time zone 'Africa/Accra')::date::text, 'link', 'leads') from public.crm_lead_details d
          join public.leads l on l.id = d.lead_id
          where d.assigned_to = me and d.stage not in ('won', 'lost') and d.next_action_at is not null and d.next_action_at < now() + interval '7 days'
        ) u order by u.x->>'at' nulls last limit 8) q),
    'leave_next', (select jsonb_build_object('starts_on', l.starts_on, 'ends_on', l.ends_on) from public.leave_requests l
                   where l.profile_id = me and l.status = 'approved' and l.ends_on >= today order by l.starts_on limit 1)
  );
end $$;
revoke all on function public.my_day() from public, anon;
grant execute on function public.my_day() to authenticated;

commit;
