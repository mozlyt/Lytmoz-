-- Wave C, release 2: App 31 Maintenance (owner approved, 18 Dec 2026).
--  * Fault reports: any staff member reports a fault on an item from the Fixed Assets register or a described place or
--    thing ("Air conditioner, room 2"). A maintenance manager assigns it to a staff member, who is notified, starts it
--    and marks it fixed. A repair cost becomes a pending business expense for the normal Expenses approval.
--    The reporter is told when it is fixed.
--  * Planned servicing: a task repeated every N days for an item; reminders in Needs you; marking it done records the
--    service (and any cost) and moves the next due date on.
--  * No second equipment list: items come from Fixed Assets (App 68). Vehicle servicing stays in Fleet (App 9).
--  * Keys maintenance.view (see all jobs) and maintenance.manage (assign, plan). Reporting needs no grant; the person a job
--    is assigned to can work on that job only.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('maintenance.view','See all maintenance jobs and servicing plans',31,'normal'),
 ('maintenance.manage','Assign maintenance jobs and plan servicing',31,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create sequence public.hq_mn_ref_seq;
create table public.hq_mn_plans(
 id bigint generated always as identity primary key,
 asset_id bigint references public.hq_fixed_assets(id) on delete restrict,
 what text not null default '' check (char_length(what) <= 160),
 task text not null check (char_length(btrim(task)) between 3 and 200),
 every_days int not null check (every_days between 1 and 1825),
 next_due date not null,
 assigned_to uuid references public.profiles(id) on delete set null,
 active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (asset_id is not null or char_length(btrim(what)) >= 3));

create table public.hq_mn_jobs(
 id bigint generated always as identity primary key,
 ref text not null unique default ('MT-' || lpad(nextval('public.hq_mn_ref_seq')::text, 4, '0')),
 kind text not null default 'repair' check (kind in ('repair','service')),
 asset_id bigint references public.hq_fixed_assets(id) on delete restrict,
 plan_id bigint references public.hq_mn_plans(id) on delete set null,
 what text not null default '' check (char_length(what) <= 160),
 problem text not null check (char_length(btrim(problem)) between 3 and 1000),
 priority text not null default 'normal' check (priority in ('low','normal','urgent')),
 status text not null default 'open' check (status in ('open','assigned','in_progress','done','cancelled')),
 reported_by uuid not null references public.profiles(id),
 assigned_to uuid references public.profiles(id) on delete set null, assigned_at timestamptz,
 started_at timestamptz, done_at timestamptz,
 fix_note text not null default '' check (char_length(fix_note) <= 1000),
 cost numeric(12,2) check (cost is null or cost >= 0),
 expense_id bigint references public.exp_expenses(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (asset_id is not null or char_length(btrim(what)) >= 3));
create index hq_mn_jobs_status_idx on public.hq_mn_jobs(status, priority, created_at desc);
create index hq_mn_jobs_assigned_idx on public.hq_mn_jobs(assigned_to, status);

create table public.hq_mn_events(
 id bigint generated always as identity primary key,
 job_id bigint references public.hq_mn_jobs(id) on delete set null,
 plan_id bigint references public.hq_mn_plans(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_mn_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Maintenance history cannot be changed.'; end $$;
create trigger hq_mn_events_immutable before update or delete on public.hq_mn_events for each row execute function public.hq_mn_immutable();

-- A finished or cancelled job is final; jobs are kept.
create or replace function public.hq_mn_job_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Maintenance jobs are kept; cancel instead.'; end if;
 if old.status in ('done','cancelled') then raise exception 'A finished maintenance job cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_mn_job_guard before update or delete on public.hq_mn_jobs for each row execute function public.hq_mn_job_guard();

alter table public.hq_mn_plans enable row level security;
alter table public.hq_mn_jobs enable row level security;
alter table public.hq_mn_events enable row level security;
revoke all on public.hq_mn_plans, public.hq_mn_jobs, public.hq_mn_events from public, anon, authenticated;
revoke all on sequence public.hq_mn_ref_seq, public.hq_mn_plans_id_seq, public.hq_mn_jobs_id_seq, public.hq_mn_events_id_seq from public, anon, authenticated;

create or replace function public.mn_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('maintenance.view') or public.has_permission('maintenance.manage')
  when 'manage' then public.has_permission('maintenance.manage') else false end)
$$;

create or replace function public.mn_label(asset_id_ bigint, what_ text) returns text language sql stable security definer set search_path='' as $$
 select coalesce((select a.name||coalesce(' · '||nullif(a.location,''),'') from public.hq_fixed_assets a where a.id=asset_id_), btrim(what_))
$$;

-- Report a fault (any staff member).
create or replace function public.mn_report(asset_id_ bigint, what_ text, problem_ text, priority_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); jid bigint; lbl text;
begin
 if me is null or not public.is_staff() then raise exception 'Only staff can report faults.' using errcode='42501'; end if;
 if asset_id_ is not null and not exists (select 1 from public.hq_fixed_assets where id=asset_id_ and status='active') then raise exception 'Choose an item that is in use.'; end if;
 if asset_id_ is null and char_length(btrim(coalesce(what_,''))) < 3 then raise exception 'Say what is broken and where (for example: Air conditioner, room 2).'; end if;
 if char_length(btrim(coalesce(problem_,''))) < 3 then raise exception 'Describe the fault.'; end if;
 if coalesce(priority_,'normal') not in ('low','normal','urgent') then raise exception 'Choose how urgent it is.'; end if;
 insert into public.hq_mn_jobs(kind,asset_id,what,problem,priority,reported_by)
  values ('repair',asset_id_,case when asset_id_ is null then left(btrim(what_),160) else '' end,left(btrim(problem_),1000),coalesce(priority_,'normal'),me) returning id into jid;
 lbl := public.mn_label(asset_id_,what_);
 perform public.nc_notify(x.id,case when priority_='urgent' then 'Urgent fault: ' else 'Fault reported: ' end||lbl,left(btrim(problem_),200),'Maintenance','maintenance',case when priority_='urgent' then 'high' else 'normal' end)
  from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'maintenance.manage')));
 insert into public.hq_mn_events(job_id,event_type,detail,actor) values (jid,'reported',jsonb_build_object('priority',coalesce(priority_,'normal')),me);
 return jid;
end $$;

-- Assign (or re-assign) a job to an active staff member.
create or replace function public.mn_assign(job_ bigint, to_ uuid) returns bigint language plpgsql security definer set search_path='' as $$
declare j public.hq_mn_jobs; me uuid := auth.uid();
begin
 if not public.mn_can('manage') then raise exception 'You cannot assign maintenance jobs.' using errcode='42501'; end if;
 select * into j from public.hq_mn_jobs where id=job_ for update; if not found then raise exception 'Job not found.'; end if;
 if j.status not in ('open','assigned','in_progress') then raise exception 'This job is finished.'; end if;
 if to_ is null or not (public.is_active_staff_profile(to_) or exists (select 1 from public.profiles where id=to_ and role='admin')) then raise exception 'Choose an active staff member.'; end if;
 update public.hq_mn_jobs set assigned_to=to_, assigned_at=now(), status=case when status='open' then 'assigned' else status end, updated_at=now() where id=j.id;
 perform public.nc_notify(to_,'Maintenance job '||j.ref||': '||public.mn_label(j.asset_id,j.what),left(j.problem,200),'Maintenance','maintenance',case when j.priority='urgent' then 'high' else 'normal' end);
 insert into public.hq_mn_events(job_id,event_type,detail,actor) values (j.id,'assigned',jsonb_build_object('to',to_),me);
 return j.id;
end $$;

-- Start, finish or cancel. The assignee starts and finishes their own job; a manager can do all three.
create or replace function public.mn_set(job_ bigint, status_ text, note_ text default '', cost_ numeric default null) returns bigint language plpgsql security definer set search_path='' as $$
declare j public.hq_mn_jobs; me uuid := auth.uid(); mgr boolean := public.mn_can('manage'); eid bigint; lbl text;
begin
 select * into j from public.hq_mn_jobs where id=job_ for update; if not found then raise exception 'Job not found.'; end if;
 if not (mgr or (public.is_staff() and coalesce(j.assigned_to = me, false))) then raise exception 'Only the person doing this job or a maintenance manager can change it.' using errcode='42501'; end if;
 lbl := public.mn_label(j.asset_id,j.what);
 if status_ = 'in_progress' then
  if j.status <> 'assigned' then raise exception 'Only an assigned job can be started.'; end if;
  update public.hq_mn_jobs set status='in_progress', started_at=now(), updated_at=now() where id=j.id;
 elsif status_ = 'done' then
  if j.status not in ('assigned','in_progress') then raise exception 'Only an assigned job can be marked fixed.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what was done.'; end if;
  if cost_ is not null and cost_ < 0 then raise exception 'The cost cannot be negative.'; end if;
  if coalesce(cost_,0) > 0 then
   insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by)
    values (current_date,'Maintenance',round(cost_,2),left(j.ref||' · '||lbl||' · '||btrim(note_),500),'business','pending',me) returning id into eid;
  end if;
  update public.hq_mn_jobs set status='done', done_at=now(), started_at=coalesce(started_at,now()), fix_note=left(btrim(note_),1000), cost=round(cost_,2), expense_id=eid, updated_at=now() where id=j.id;
  perform public.nc_notify(j.reported_by,'Fixed: '||lbl,left(btrim(note_),200),'Maintenance','maintenance','normal');
 elsif status_ = 'cancelled' then
  if not mgr then raise exception 'Only a maintenance manager can cancel a job.' using errcode='42501'; end if;
  if j.status not in ('open','assigned','in_progress') then raise exception 'This job is finished.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
  update public.hq_mn_jobs set status='cancelled', fix_note=left('Cancelled: '||btrim(note_),1000), updated_at=now() where id=j.id;
  perform public.nc_notify(j.reported_by,'Fault report closed: '||lbl,left(btrim(note_),200),'Maintenance','maintenance','normal');
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_mn_events(job_id,event_type,detail,actor) values (j.id,status_,jsonb_build_object('note',left(coalesce(note_,''),300),'cost',cost_),me);
 return j.id;
end $$;

-- Create or change a servicing plan.
create or replace function public.mn_plan_save(plan_ bigint, asset_id_ bigint, what_ text, task_ text, every_days_ int, next_due_ date, assigned_to_ uuid, active_ boolean)
returns bigint language plpgsql security definer set search_path='' as $$
declare pid bigint; me uuid := auth.uid();
begin
 if not public.mn_can('manage') then raise exception 'You cannot plan servicing.' using errcode='42501'; end if;
 if asset_id_ is not null and not exists (select 1 from public.hq_fixed_assets where id=asset_id_ and status='active') then raise exception 'Choose an item that is in use.'; end if;
 if asset_id_ is null and char_length(btrim(coalesce(what_,''))) < 3 then raise exception 'Say what is serviced.'; end if;
 if char_length(btrim(coalesce(task_,''))) < 3 then raise exception 'Describe the servicing task.'; end if;
 if every_days_ is null or every_days_ not between 1 and 1825 then raise exception 'Repeat every 1 to 1825 days.'; end if;
 if next_due_ is null then raise exception 'Choose when it is next due.'; end if;
 if assigned_to_ is not null and not (public.is_active_staff_profile(assigned_to_) or exists (select 1 from public.profiles where id=assigned_to_ and role='admin')) then raise exception 'Choose an active staff member.'; end if;
 if plan_ is null then
  insert into public.hq_mn_plans(asset_id,what,task,every_days,next_due,assigned_to,created_by)
   values (asset_id_,case when asset_id_ is null then left(btrim(what_),160) else '' end,left(btrim(task_),200),every_days_,next_due_,assigned_to_,me) returning id into pid;
 else
  update public.hq_mn_plans set asset_id=asset_id_, what=case when asset_id_ is null then left(btrim(what_),160) else '' end, task=left(btrim(task_),200), every_days=every_days_,
   next_due=next_due_, assigned_to=assigned_to_, active=coalesce(active_,true), updated_at=now() where id=plan_ returning id into pid;
  if pid is null then raise exception 'Plan not found.'; end if;
 end if;
 insert into public.hq_mn_events(plan_id,event_type,detail,actor) values (pid,'plan_saved',jsonb_build_object('every_days',every_days_,'next_due',next_due_),me);
 return pid;
end $$;

-- Record a planned service as done: it is kept as a finished service job and the next due date moves on.
create or replace function public.mn_plan_done(plan_ bigint, note_ text, cost_ numeric default null) returns bigint language plpgsql security definer set search_path='' as $$
declare p public.hq_mn_plans; me uuid := auth.uid(); jid bigint; eid bigint; lbl text;
begin
 select * into p from public.hq_mn_plans where id=plan_ for update; if not found then raise exception 'Plan not found.'; end if;
 if not (public.mn_can('manage') or (public.is_staff() and coalesce(p.assigned_to = me, false))) then raise exception 'Only the person who services this or a maintenance manager can record it.' using errcode='42501'; end if;
 if not p.active then raise exception 'This plan is switched off.'; end if;
 if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what was done.'; end if;
 if cost_ is not null and cost_ < 0 then raise exception 'The cost cannot be negative.'; end if;
 lbl := public.mn_label(p.asset_id,p.what);
 if coalesce(cost_,0) > 0 then
  insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by)
   values (current_date,'Maintenance',round(cost_,2),left(lbl||' · '||p.task||' · '||btrim(note_),500),'business','pending',me) returning id into eid;
 end if;
 insert into public.hq_mn_jobs(kind,asset_id,plan_id,what,problem,status,reported_by,assigned_to,assigned_at,started_at,done_at,fix_note,cost,expense_id)
  values ('service',p.asset_id,p.id,p.what,p.task,'done',me,me,now(),now(),now(),left(btrim(note_),1000),round(cost_,2),eid) returning id into jid;
 update public.hq_mn_plans set next_due=current_date + p.every_days, updated_at=now() where id=p.id;
 insert into public.hq_mn_events(job_id,plan_id,event_type,detail,actor) values (jid,p.id,'serviced',jsonb_build_object('cost',cost_,'next_due',current_date + p.every_days),me);
 return jid;
end $$;

create or replace function public.mn_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.mn_can('view'); m boolean := public.mn_can('manage');
begin
 if me is null or not public.is_staff() then raise exception 'Only staff can open Maintenance.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'can_view',v,'can_manage',m,
  'assets',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'name',a.name,'reference',a.reference,'location',a.location,'category',a.category) order by a.name),'[]'::jsonb) from public.hq_fixed_assets a where a.status='active'),
  'staff',case when m then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.profiles p where p.role='admin' or public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'jobs',(select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'ref',j.ref,'kind',j.kind,'asset_id',j.asset_id,'item',public.mn_label(j.asset_id,j.what),'problem',j.problem,'priority',j.priority,'status',j.status,
      'reported_by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=j.reported_by),'mine_reported',j.reported_by=me,
      'assigned_to',j.assigned_to,'assignee',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=j.assigned_to),'mine',j.assigned_to=me,
      'created_at',j.created_at,'assigned_at',j.assigned_at,'started_at',j.started_at,'done_at',j.done_at,'fix_note',j.fix_note,'cost',j.cost) order by j.created_at desc),'[]'::jsonb)
     from (select * from public.hq_mn_jobs x where v or x.reported_by=me or x.assigned_to=me order by x.created_at desc limit 300) j),
  'plans',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'asset_id',p.asset_id,'what',p.what,'item',public.mn_label(p.asset_id,p.what),'task',p.task,'every_days',p.every_days,'next_due',p.next_due,
      'assigned_to',p.assigned_to,'assignee',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.assigned_to),'mine',p.assigned_to=me,'active',p.active,
      'last_done',(select max(done_at) from public.hq_mn_jobs j where j.plan_id=p.id)) order by p.active desc, p.next_due),'[]'::jsonb)
     from public.hq_mn_plans p where v or p.assigned_to=me),
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'job',(select ref from public.hq_mn_jobs where id=e.job_id),
      'plan',(select task from public.hq_mn_plans where id=e.plan_id),'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_mn_events order by created_at desc limit 30) e) else '[]'::jsonb end);
end $$;

create or replace function public.ny_maintenance() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.mn_can('manage') then
   coalesce((select jsonb_agg(jsonb_build_object('app','Maintenance','kind','decide','title',case when j.priority='urgent' then 'Urgent fault: ' else 'Assign fault: ' end||public.mn_label(j.asset_id,j.what),
     'meta',j.ref||' · '||left(j.problem,80),'since',j.created_at,'link','maintenance'))
   from public.hq_mn_jobs j where j.status='open'),'[]'::jsonb) else '[]'::jsonb end
 || coalesce((select jsonb_agg(jsonb_build_object('app','Maintenance','kind','do','title','Fix: '||public.mn_label(j.asset_id,j.what),
     'meta',j.ref||' · '||left(j.problem,80),'since',j.assigned_at,'link','maintenance'))
   from public.hq_mn_jobs j where j.status in ('assigned','in_progress') and j.assigned_to=(select auth.uid())),'[]'::jsonb)
 || coalesce((select jsonb_agg(jsonb_build_object('app','Maintenance','kind','do','title',case when p.next_due < current_date then 'Servicing overdue: ' else 'Servicing due: ' end||public.mn_label(p.asset_id,p.what),
     'meta',p.task||' · due '||to_char(p.next_due,'DD Mon'),'since',p.next_due,'link','maintenance'))
   from public.hq_mn_plans p where p.active and p.next_due <= current_date + 7
     and (p.assigned_to=(select auth.uid()) or (p.assigned_to is null and public.mn_can('manage')))),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_maintenance',31);

revoke all on function public.hq_mn_immutable(), public.hq_mn_job_guard(), public.mn_can(text), public.mn_label(bigint,text), public.ny_maintenance() from public, anon, authenticated;
revoke all on function public.mn_report(bigint,text,text,text), public.mn_assign(bigint,uuid), public.mn_set(bigint,text,text,numeric),
  public.mn_plan_save(bigint,bigint,text,text,int,date,uuid,boolean), public.mn_plan_done(bigint,text,numeric), public.mn_context() from public, anon;
grant execute on function public.mn_report(bigint,text,text,text), public.mn_assign(bigint,uuid), public.mn_set(bigint,text,text,numeric),
  public.mn_plan_save(bigint,bigint,text,text,int,date,uuid,boolean), public.mn_plan_done(bigint,text,numeric), public.mn_context() to authenticated;
