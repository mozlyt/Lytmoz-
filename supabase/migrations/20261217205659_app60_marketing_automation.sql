-- App 60 — Marketing Automation. Journey design and simulation only; no live trigger execution.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 60, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('marketingautomation.view','View marketing journeys and simulation history',60,'normal'),
 ('marketingautomation.manage','Create and manage marketing journeys and simulations',60,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.marketing_automation_journeys (
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 140),
 description text not null default '' check(char_length(description)<=1000),
 trigger_type text not null check(trigger_type in ('manual','contact_subscribed','tag_added','campaign_ready')),
 audience_tag text check(audience_tag is null or char_length(audience_tag)<=80),
 steps jsonb not null default '[]'::jsonb check(jsonb_typeof(steps)='array' and jsonb_array_length(steps) between 1 and 20),
 status text not null default 'draft' check(status in ('draft','testing','active','paused','archived')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index marketing_automation_journeys_status_idx on public.marketing_automation_journeys(status,updated_at desc);
create table public.marketing_automation_runs (
 id bigint generated always as identity primary key,
 journey_id bigint not null references public.marketing_automation_journeys(id) on delete restrict,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 run_mode text not null default 'simulation' check(run_mode='simulation'),
 outcome text not null default 'simulated' check(outcome in ('simulated','blocked')),
 sample_input jsonb not null default '{}'::jsonb,
 step_results jsonb not null default '[]'::jsonb,
 created_at timestamptz not null default clock_timestamp()
);
create index marketing_automation_runs_journey_idx on public.marketing_automation_runs(journey_id,created_at desc);
create table public.marketing_automation_events (
 id bigint generated always as identity primary key,
 journey_id bigint references public.marketing_automation_journeys(id) on delete set null,
 run_id bigint references public.marketing_automation_runs(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('journey_created','journey_updated','journey_status_changed','simulation_run')),
 detail jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index marketing_automation_events_journey_idx on public.marketing_automation_events(journey_id,at desc);
create or replace function public.marketing_automation_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Marketing automation history is append-only.'; end $$;
create trigger marketing_automation_events_no_edit before update or delete on public.marketing_automation_events for each row execute function public.marketing_automation_events_no_edit();
create or replace function public.marketing_automation_runs_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Simulation runs are immutable.'; end $$;
create trigger marketing_automation_runs_no_edit before update or delete on public.marketing_automation_runs for each row execute function public.marketing_automation_runs_no_edit();
alter table public.marketing_automation_journeys enable row level security;
alter table public.marketing_automation_runs enable row level security;
alter table public.marketing_automation_events enable row level security;
revoke all on public.marketing_automation_journeys,public.marketing_automation_runs,public.marketing_automation_events from public,anon,authenticated;
revoke all on sequence public.marketing_automation_journeys_id_seq,public.marketing_automation_runs_id_seq,public.marketing_automation_events_id_seq from public,anon,authenticated;

create or replace function public.marketing_automation_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('marketingautomation.manage');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or public.has_permission('marketingautomation.view')) then raise exception 'You cannot view Marketing Automation.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'journeys',(select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'name',j.name,'description',j.description,'trigger_type',j.trigger_type,'audience_tag',j.audience_tag,'steps',j.steps,'status',j.status,'updated_at',j.updated_at,'run_count',(select count(*) from public.marketing_automation_runs r where r.journey_id=j.id)) order by j.updated_at desc),'[]'::jsonb) from public.marketing_automation_journeys j),
  'runs',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'journey_id',r.journey_id,'journey_name',j.name,'outcome',r.outcome,'step_results',r.step_results,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb) from (select * from public.marketing_automation_runs order by created_at desc limit 30) r join public.marketing_automation_journeys j on j.id=r.journey_id),
  'stats',jsonb_build_object('journeys',(select count(*) from public.marketing_automation_journeys),'active',(select count(*) from public.marketing_automation_journeys where status='active'),'simulations',(select count(*) from public.marketing_automation_runs))
 );
end $$;

create or replace function public.marketing_automation_journey_save(journey_id_ bigint,name_ text,description_ text,trigger_type_ text,audience_tag_ text,steps_ jsonb,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text; step jsonb;
begin
 if not (public.is_admin() or public.has_permission('marketingautomation.manage')) or not public.is_staff() then raise exception 'You cannot manage marketing journeys.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(description_,''))>1000 or char_length(coalesce(audience_tag_,''))>80 then raise exception 'Check the journey name, description and audience tag.'; end if;
 if trigger_type_ not in ('manual','contact_subscribed','tag_added','campaign_ready') or status_ not in ('draft','testing','active','paused','archived') then raise exception 'Choose a valid trigger and status.'; end if;
 if jsonb_typeof(steps_)<>'array' or jsonb_array_length(steps_) not between 1 and 20 then raise exception 'Add between 1 and 20 journey steps.'; end if;
 for step in select value from jsonb_array_elements(steps_) loop
  if jsonb_typeof(step)<>'object' or coalesce(step->>'type','') not in ('wait','add_tag','create_task','prepare_email') or char_length(trim(coalesce(step->>'value',''))) not between 1 and 500 then raise exception 'Each step needs a supported action and a value of 1–500 characters.'; end if;
 end loop;
 if journey_id_ is null then
  insert into public.marketing_automation_journeys(name,description,trigger_type,audience_tag,steps,status) values(trim(name_),coalesce(description_,''),trigger_type_,nullif(trim(audience_tag_),''),steps_,status_) returning id into out_id;
  insert into public.marketing_automation_events(journey_id,kind,detail) values(out_id,'journey_created',jsonb_build_object('status',status_,'trigger_type',trigger_type_));
 else
  select status into old_status from public.marketing_automation_journeys where id=journey_id_ for update;
  if not found then raise exception 'Journey not found.'; end if;
  update public.marketing_automation_journeys set name=trim(name_),description=coalesce(description_,''),trigger_type=trigger_type_,audience_tag=nullif(trim(audience_tag_),''),steps=steps_,status=status_,updated_by=auth.uid(),updated_at=now() where id=journey_id_ returning id into out_id;
  insert into public.marketing_automation_events(journey_id,kind,detail) values(out_id,case when old_status is distinct from status_ then 'journey_status_changed' else 'journey_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_,'trigger_type',trigger_type_));
 end if;
 return out_id;
end $$;

create or replace function public.marketing_automation_simulate(journey_id_ bigint,sample_input_ jsonb)
returns bigint language plpgsql security definer set search_path='' as $$
declare j public.marketing_automation_journeys%rowtype; run_id bigint; results jsonb;
begin
 if not (public.is_admin() or public.has_permission('marketingautomation.manage')) or not public.is_staff() then raise exception 'You cannot run marketing simulations.' using errcode='42501'; end if;
 if jsonb_typeof(coalesce(sample_input_,'{}'::jsonb))<>'object' or octet_length(coalesce(sample_input_,'{}'::jsonb)::text)>4000 then raise exception 'Simulation input must be a small JSON object.'; end if;
 select * into j from public.marketing_automation_journeys where id=journey_id_;
 if not found then raise exception 'Journey not found.'; end if;
 if j.status not in ('testing','active') then raise exception 'Set the journey to Testing or Active before simulation.'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('step',ord,'type',step->>'type','value',step->>'value','result','simulated_only','message',case step->>'type' when 'wait' then 'Delay represented; no timer was started.' when 'add_tag' then 'Tag action previewed; no contact was changed.' when 'create_task' then 'Follow-up task previewed; no task was created.' when 'prepare_email' then 'Email draft action previewed; no email was created or sent.' else 'Action previewed only.' end) order by ord),'[]'::jsonb) into results
 from jsonb_array_elements(j.steps) with ordinality as x(step,ord);
 insert into public.marketing_automation_runs(journey_id,actor,sample_input,step_results) values(j.id,auth.uid(),coalesce(sample_input_,'{}'::jsonb),results) returning id into run_id;
 insert into public.marketing_automation_events(journey_id,run_id,kind,detail) values(j.id,run_id,'simulation_run',jsonb_build_object('outcome','simulated','step_count',jsonb_array_length(results)));
 return run_id;
end $$;
revoke all on function public.marketing_automation_events_no_edit(),public.marketing_automation_runs_no_edit(),public.marketing_automation_context(),public.marketing_automation_journey_save(bigint,text,text,text,text,jsonb,text),public.marketing_automation_simulate(bigint,jsonb) from public,anon;
grant execute on function public.marketing_automation_context(),public.marketing_automation_journey_save(bigint,text,text,text,text,jsonb,text),public.marketing_automation_simulate(bigint,jsonb) to authenticated;
revoke all on function public.marketing_automation_events_no_edit(), public.marketing_automation_runs_no_edit() from public, anon, authenticated;
commit;
