-- App 72 — Workflow Automation. Rule definitions and dry-run previews only; no live event execution.
begin;
insert into public.org_permissions(key,description) values
 ('workflowautomation.view','View workflow rules and dry-run history'),
 ('workflowautomation.manage','Create and manage workflow rule configurations and dry runs')
on conflict(key) do update set description=excluded.description;

create table public.workflow_automation_rules (
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 140),
 description text not null default '' check(char_length(description)<=1000),
 event_key text not null check(event_key in ('manual','task_overdue','approval_requested','appointment_booked','order_received','invoice_overdue','support_ticket_created')),
 conditions jsonb not null default '{}'::jsonb check(jsonb_typeof(conditions)='object'),
 action_key text not null check(action_key in ('notify','create_task','request_approval','assign_owner','add_tag')),
 action_config jsonb not null default '{}'::jsonb check(jsonb_typeof(action_config)='object'),
 status text not null default 'draft' check(status in ('draft','testing','enabled','paused','archived')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp(),
 updated_at timestamptz not null default clock_timestamp()
);
create index workflow_automation_rules_status_idx on public.workflow_automation_rules(status,updated_at desc);
create table public.workflow_automation_runs (
 id bigint generated always as identity primary key,
 rule_id bigint not null references public.workflow_automation_rules(id) on delete restrict,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 outcome text not null default 'dry_run' check(outcome in ('dry_run','blocked')),
 sample_event jsonb not null default '{}'::jsonb check(jsonb_typeof(sample_event)='object'),
 preview_summary text not null,
 preview jsonb not null default '{}'::jsonb check(jsonb_typeof(preview)='object'),
 created_at timestamptz not null default clock_timestamp()
);
create index workflow_automation_runs_rule_idx on public.workflow_automation_runs(rule_id,created_at desc);
create table public.workflow_automation_events (
 id bigint generated always as identity primary key,
 rule_id bigint references public.workflow_automation_rules(id) on delete set null,
 run_id bigint references public.workflow_automation_runs(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 event_type text not null check(event_type in ('rule_created','rule_updated','rule_status_changed','dry_run')),
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 created_at timestamptz not null default clock_timestamp()
);
create index workflow_automation_events_created_idx on public.workflow_automation_events(created_at desc);
create or replace function public.workflow_automation_history_immutable() returns trigger
language plpgsql set search_path='' as $$ begin raise exception 'Workflow automation history is append-only.'; end $$;
create trigger workflow_automation_events_immutable before update or delete on public.workflow_automation_events for each row execute function public.workflow_automation_history_immutable();
create trigger workflow_automation_runs_immutable before update or delete on public.workflow_automation_runs for each row execute function public.workflow_automation_history_immutable();
alter table public.workflow_automation_rules enable row level security;
alter table public.workflow_automation_runs enable row level security;
alter table public.workflow_automation_events enable row level security;
revoke all on public.workflow_automation_rules,public.workflow_automation_runs,public.workflow_automation_events from public,anon,authenticated;
revoke all on sequence public.workflow_automation_rules_id_seq,public.workflow_automation_runs_id_seq,public.workflow_automation_events_id_seq from public,anon,authenticated;

create or replace function public.workflow_automation_context() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('workflowautomation.manage');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not(can_manage or public.has_permission('workflowautomation.view')) then raise exception 'You cannot view Workflow Automation.' using errcode='42501'; end if;
 return jsonb_build_object(
 'can_manage',can_manage,
 'rules',(select coalesce(jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'description',w.description,'event_key',w.event_key,'conditions',w.conditions,'action_key',w.action_key,'action_config',w.action_config,'status',w.status,'updated_at',w.updated_at,'run_count',(select count(*) from public.workflow_automation_runs r where r.rule_id=w.id)) order by w.updated_at desc),'[]'::jsonb) from public.workflow_automation_rules w),
 'runs',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'rule_name',w.name,'outcome',r.outcome,'preview_summary',r.preview_summary,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb) from (select * from public.workflow_automation_runs order by created_at desc limit 40) r join public.workflow_automation_rules w on w.id=r.rule_id),
 'stats',jsonb_build_object('rules',(select count(*) from public.workflow_automation_rules),'enabled',(select count(*) from public.workflow_automation_rules where status='enabled'),'simulations',(select count(*) from public.workflow_automation_runs))
 );
end $$;

create or replace function public.workflow_automation_rule_save(rule_id_ bigint,name_ text,description_ text,event_key_ text,conditions_ jsonb,action_key_ text,action_config_ jsonb,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('workflowautomation.manage')) then raise exception 'Workflow management permission is required.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(description_,''))>1000 then raise exception 'Check the rule name and description.' using errcode='22023'; end if;
 if coalesce(event_key_,'') not in ('manual','task_overdue','approval_requested','appointment_booked','order_received','invoice_overdue','support_ticket_created') or coalesce(action_key_,'') not in ('notify','create_task','request_approval','assign_owner','add_tag') or coalesce(status_,'') not in ('draft','testing','enabled','paused','archived') then raise exception 'Choose a supported event, action and status.' using errcode='22023'; end if;
 if jsonb_typeof(coalesce(conditions_,'{}'::jsonb))<>'object' or jsonb_typeof(coalesce(action_config_,'{}'::jsonb))<>'object' or octet_length(coalesce(conditions_,'{}'::jsonb)::text)>4000 or octet_length(coalesce(action_config_,'{}'::jsonb)::text)>4000 then raise exception 'Conditions and action details must be JSON objects under 4 KB.' using errcode='22023'; end if;
 if rule_id_ is null then
  insert into public.workflow_automation_rules(name,description,event_key,conditions,action_key,action_config,status) values(trim(name_),coalesce(description_,''),event_key_,coalesce(conditions_,'{}'::jsonb),action_key_,coalesce(action_config_,'{}'::jsonb),status_) returning id into out_id;
  insert into public.workflow_automation_events(rule_id,event_type,detail) values(out_id,'rule_created',jsonb_build_object('status',status_,'event_key',event_key_,'action_key',action_key_));
 else
  select status into old_status from public.workflow_automation_rules where id=rule_id_ for update;
  if not found then raise exception 'Workflow rule not found.'; end if;
  update public.workflow_automation_rules set name=trim(name_),description=coalesce(description_,''),event_key=event_key_,conditions=coalesce(conditions_,'{}'::jsonb),action_key=action_key_,action_config=coalesce(action_config_,'{}'::jsonb),status=status_,updated_by=auth.uid(),updated_at=clock_timestamp() where id=rule_id_ returning id into out_id;
  insert into public.workflow_automation_events(rule_id,event_type,detail) values(out_id,case when old_status is distinct from status_ then 'rule_status_changed' else 'rule_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_,'event_key',event_key_,'action_key',action_key_));
 end if;
 return out_id;
end $$;

create or replace function public.workflow_automation_simulate(rule_id_ bigint,sample_event_ jsonb)
returns bigint language plpgsql security definer set search_path='' as $$
declare w public.workflow_automation_rules%rowtype; out_id bigint; summary text; preview jsonb;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('workflowautomation.manage')) then raise exception 'Workflow management permission is required.' using errcode='42501'; end if;
 if jsonb_typeof(coalesce(sample_event_,'{}'::jsonb))<>'object' or octet_length(coalesce(sample_event_,'{}'::jsonb)::text)>4000 then raise exception 'Sample event must be a JSON object under 4 KB.' using errcode='22023'; end if;
 select * into w from public.workflow_automation_rules where id=rule_id_;
 if not found then raise exception 'Workflow rule not found.'; end if;
 if w.status not in ('testing','enabled') then raise exception 'Set the rule to Testing or Enabled before running a dry test.' using errcode='22023'; end if;
 summary:='Dry-run preview only; no event emitted and no operational action executed.';
 preview:=jsonb_build_object('event',w.event_key,'conditions',w.conditions,'action',w.action_key,'action_config',w.action_config,'execution','not_executed');
 insert into public.workflow_automation_runs(rule_id,actor,sample_event,preview_summary,preview) values(w.id,auth.uid(),coalesce(sample_event_,'{}'::jsonb),summary,preview) returning id into out_id;
 insert into public.workflow_automation_events(rule_id,run_id,event_type,detail) values(w.id,out_id,'dry_run',jsonb_build_object('action',w.action_key,'execution','not_executed'));
 return out_id;
end $$;
revoke all on function public.workflow_automation_history_immutable(),public.workflow_automation_context(),public.workflow_automation_rule_save(bigint,text,text,text,jsonb,text,jsonb,text),public.workflow_automation_simulate(bigint,jsonb) from public,anon;
grant execute on function public.workflow_automation_context(),public.workflow_automation_rule_save(bigint,text,text,text,jsonb,text,jsonb,text),public.workflow_automation_simulate(bigint,jsonb) to authenticated;
commit;
