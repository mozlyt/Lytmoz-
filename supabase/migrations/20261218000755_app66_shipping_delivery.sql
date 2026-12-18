-- App 66 Shipping & Delivery: dispatch jobs and immutable tracking history.
-- Wave 4 rebuild from main (17 Dec 2026): owner admitted via is_staff(), anon revoked. Reuses the existing
-- deliveries.manage key (App 66, audit B4) and adds deliveries.view; the draft's delivery.* keys are not created.
-- Sync: a job can be handed to a team member with Shipping access (handler); they are notified and it shows in My Day.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('deliveries.view','View shipping and delivery dispatch jobs',66,'normal'),
 ('deliveries.manage','Create and manage shipping and delivery jobs',66,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_delivery_jobs(
 id bigint generated always as identity primary key,
 reference text not null unique check(char_length(trim(reference)) between 2 and 40),
 order_reference text not null default '' check(char_length(order_reference)<=80),
 recipient_name text not null check(char_length(trim(recipient_name)) between 2 and 160),
 recipient_contact text not null check(char_length(trim(recipient_contact)) between 3 and 80),
 pickup_address text not null check(char_length(trim(pickup_address)) between 3 and 500),
 delivery_address text not null check(char_length(trim(delivery_address)) between 3 and 500),
 scheduled_date date,
 rider_name text not null default '' check(char_length(rider_name)<=120),
 rider_contact text not null default '' check(char_length(rider_contact)<=80),
 instructions text not null default '' check(char_length(instructions)<=1000),
 handler uuid references public.profiles(id) on delete set null,
 status text not null default 'queued' check(status in ('queued','assigned','picked_up','in_transit','delivered','failed','returned','cancelled')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index hq_delivery_jobs_handler_idx on public.hq_delivery_jobs(handler,status);
create index hq_delivery_jobs_status_idx on public.hq_delivery_jobs(status,scheduled_date,updated_at desc);
create table public.hq_delivery_events(
 id bigint generated always as identity primary key,
 job_id bigint not null references public.hq_delivery_jobs(id) on delete restrict,
 event_type text not null check(char_length(event_type) between 2 and 60),
 from_status text,to_status text,note text not null default '' check(char_length(note)<=1000),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_delivery_events_job_idx on public.hq_delivery_events(job_id,created_at desc);
alter table public.hq_delivery_jobs enable row level security;
alter table public.hq_delivery_events enable row level security;
revoke all on public.hq_delivery_jobs,public.hq_delivery_events from public,anon,authenticated;
revoke all on sequence public.hq_delivery_jobs_id_seq,public.hq_delivery_events_id_seq from public,anon,authenticated;
create or replace function public.hq_delivery_events_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Delivery tracking history is append-only.';end $$;
create trigger hq_delivery_events_immutable before update or delete on public.hq_delivery_events for each row execute function public.hq_delivery_events_immutable();

create or replace function public.sd_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('deliveries.manage');can_view boolean:=public.is_admin() or public.has_permission('deliveries.view');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not(can_manage or can_view) then raise exception 'You cannot access Shipping & Delivery.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,
 'jobs',(select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'reference',j.reference,'order_reference',j.order_reference,'recipient_name',j.recipient_name,'recipient_contact',j.recipient_contact,'pickup_address',j.pickup_address,'delivery_address',j.delivery_address,'scheduled_date',j.scheduled_date,'rider_name',j.rider_name,'rider_contact',j.rider_contact,'instructions',j.instructions,'handler',j.handler,'handler_name',(select p.name from public.profiles p where p.id=j.handler),'status',j.status,'created_at',j.created_at,'updated_at',j.updated_at) order by j.scheduled_date nulls last,j.created_at desc),'[]'::jsonb) from public.hq_delivery_jobs j),
 'team',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb) from public.profiles p where p.role in ('admin','staff') and public.has_permission_for(p.id,'deliveries.manage')) else '[]'::jsonb end,
 'events',(select coalesce(jsonb_agg(jsonb_build_object('reference',j.reference,'event_type',e.event_type,'from_status',e.from_status,'to_status',e.to_status,'note',e.note,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_delivery_events order by created_at desc limit 250)e join public.hq_delivery_jobs j on j.id=e.job_id));
end $$;

create or replace function public.sd_job_create(reference_ text,order_reference_ text,recipient_name_ text,recipient_contact_ text,pickup_address_ text,delivery_address_ text,scheduled_date_ date,rider_name_ text,rider_contact_ text,instructions_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not(public.is_admin() or public.has_permission('deliveries.manage')) or not public.is_staff() then raise exception 'You cannot create delivery jobs.' using errcode='42501';end if;
 if char_length(trim(coalesce(reference_,''))) not between 2 and 40 or char_length(trim(coalesce(recipient_name_,''))) not between 2 and 160 or char_length(trim(coalesce(recipient_contact_,''))) not between 3 and 80 or char_length(trim(coalesce(pickup_address_,''))) not between 3 and 500 or char_length(trim(coalesce(delivery_address_,''))) not between 3 and 500 or char_length(coalesce(order_reference_,''))>80 or char_length(coalesce(rider_name_,''))>120 or char_length(coalesce(rider_contact_,''))>80 or char_length(coalesce(instructions_,''))>1000 then raise exception 'Check the delivery details.';end if;
 insert into public.hq_delivery_jobs(reference,order_reference,recipient_name,recipient_contact,pickup_address,delivery_address,scheduled_date,rider_name,rider_contact,instructions,status)
 values(trim(reference_),coalesce(order_reference_,''),trim(recipient_name_),trim(recipient_contact_),trim(pickup_address_),trim(delivery_address_),scheduled_date_,coalesce(rider_name_,''),coalesce(rider_contact_,''),coalesce(instructions_,''),case when coalesce(trim(rider_name_),'')<>'' then 'assigned' else 'queued' end) returning id into out_id;
 insert into public.hq_delivery_events(job_id,event_type,to_status,note) values(out_id,'dispatch_created',(select status from public.hq_delivery_jobs where id=out_id),'Dispatch job created.');return out_id;
end $$;

create or replace function public.sd_job_transition(job_id_ bigint,next_status_ text,note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare j public.hq_delivery_jobs%rowtype;allowed boolean:=false;
begin
 if not(public.is_admin() or public.has_permission('deliveries.manage')) or not public.is_staff() then raise exception 'You cannot update delivery jobs.' using errcode='42501';end if;
 if char_length(coalesce(note_,''))>1000 then raise exception 'Update note is too long.';end if;
 select * into j from public.hq_delivery_jobs where id=job_id_ for update;if not found then raise exception 'Delivery job not found.';end if;
 allowed:=case j.status when 'queued' then next_status_ in ('assigned','cancelled') when 'assigned' then next_status_ in ('picked_up','cancelled') when 'picked_up' then next_status_ in ('in_transit','failed') when 'in_transit' then next_status_ in ('delivered','failed') when 'failed' then next_status_ in ('queued','returned') else false end;
 if not allowed then raise exception 'That delivery status transition is not allowed.';end if;
 update public.hq_delivery_jobs set status=next_status_,updated_at=now() where id=job_id_;
 insert into public.hq_delivery_events(job_id,event_type,from_status,to_status,note) values(job_id_,'status_changed',j.status,next_status_,coalesce(note_,''));return job_id_;
end $$;

create or replace function public.sd_job_assign(job_id_ bigint,handler_ uuid) returns bigint language plpgsql security definer set search_path='' as $$
declare j public.hq_delivery_jobs%rowtype;
begin
 if not(public.is_admin() or public.has_permission('deliveries.manage')) or not public.is_staff() then raise exception 'You cannot assign delivery jobs.' using errcode='42501';end if;
 if handler_ is not null and not public.has_permission_for(handler_,'deliveries.manage') then raise exception 'Assign the job to a team member who has Shipping & Delivery access.';end if;
 select * into j from public.hq_delivery_jobs where id=job_id_ for update;if not found then raise exception 'Delivery job not found.';end if;
 if j.handler is not distinct from handler_ then return job_id_;end if;
 update public.hq_delivery_jobs set handler=handler_,updated_at=now() where id=job_id_;
 insert into public.hq_delivery_events(job_id,event_type,from_status,to_status,note) values(job_id_,'handler_changed',j.status,j.status,case when handler_ is null then 'Job unassigned.' else 'Job assigned to '||coalesce((select p.name from public.profiles p where p.id=handler_),'a team member')||'.' end);
 if handler_ is not null then
  perform public.nc_notify(handler_,'Delivery assigned: '||j.reference,j.recipient_name||' · '||j.delivery_address||coalesce(' · '||to_char(j.scheduled_date,'DD Mon'),''),'Shipping & Delivery','shippingdelivery','normal');
 end if;
 return job_id_;
end $$;

revoke all on function public.hq_delivery_events_immutable(),public.sd_context(),public.sd_job_create(text,text,text,text,text,text,date,text,text,text),public.sd_job_transition(bigint,text,text) from public,anon;
revoke all on function public.sd_job_assign(bigint,uuid) from public,anon;
grant execute on function public.sd_job_assign(bigint,uuid) to authenticated;
grant execute on function public.sd_context(),public.sd_job_create(text,text,text,text,text,text,date,text,text,text),public.sd_job_transition(bigint,text,text) to authenticated;
revoke all on function public.hq_delivery_events_immutable() from public, anon, authenticated;

-- My Day: repair cases and deliveries handed to the person (counts; dated deliveries in Next up).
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
                and d.next_action_at is not null and (d.next_action_at at time zone 'Africa/Accra')::date <= today),
      'repairs', (select count(*) from public.hq_repairs_cases r where r.handler = me
                  and r.status not in ('rejected','refunded','exchanged','closed','returned','cancelled')),
      'deliveries', (select count(*) from public.hq_delivery_jobs dj where dj.handler = me
                  and dj.status in ('queued','assigned','picked_up','in_transit','failed'))),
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
        union all select jsonb_build_object('kind', 'Delivery', 'title', dj.reference || ' · ' || dj.recipient_name, 'at', dj.scheduled_date::text, 'link', 'shippingdelivery')
          from public.hq_delivery_jobs dj where dj.handler = me and dj.status in ('queued','assigned','picked_up','in_transit','failed')
            and dj.scheduled_date is not null and dj.scheduled_date < today + 7
        ) u order by u.x->>'at' nulls last limit 8) q),
    'leave_next', (select jsonb_build_object('starts_on', l.starts_on, 'ends_on', l.ends_on) from public.leave_requests l
                   where l.profile_id = me and l.status = 'approved' and l.ends_on >= today order by l.starts_on limit 1)
  );
end $$;
revoke all on function public.my_day() from public, anon;
grant execute on function public.my_day() to authenticated;
commit;
