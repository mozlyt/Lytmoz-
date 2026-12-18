-- Wave A, release 3: App 75 Audit & Compliance, App 74 Security & Access Control, App 77 System Monitoring
-- (owner approved the Wave A spec, 18 Dec 2026). Built on the live Governance engine: access uses its existing
-- capabilities (audit, security) through gov_has_capability, and actions reuse gov_* functions. No new permission
-- keys and no second permission system.
--  * 75: one read-only search across every record of who did what (governance log and each app's history).
--    Secrets are left out; owner-only records (vision, decisions, objectives, emergencies) show to the owner only.
--    Downloads are themselves recorded in the governance log.
--  * 74: security overview: who holds which permissions, access about to end, temporary admin roles, apps switched
--    off, denied attempts and recent changes. Actions call the existing governance functions.
--  * 77: health checks of the database, its protection, scheduled jobs, workflow rules, connected services, the
--    website, sign-in and the edge functions. A free daily check runs every morning; failures land in Needs you.

-- ======================================================================= App 75
create or replace function public.au_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.gov_has_capability('audit') or public.gov_has_capability('security'))
$$;

create or replace function public.au_clean(j jsonb) returns jsonb language sql immutable set search_path='' as $$
 select case when j is null or jsonb_typeof(j) <> 'object' then coalesce(j,'{}'::jsonb)
  else coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(j) e
   where e.key !~* '(pass|secret|token|api_?key|otp|pin$|hash|card|iban|account_?no|cvv|vault)'),'{}'::jsonb) end
$$;

create or replace function public.au_rows(f timestamptz, t timestamptz, owner_ boolean)
returns table(at timestamptz, source text, ref text, actor uuid, event text, outcome text, severity text, note text, detail jsonb)
language sql stable security definer set search_path='' as $$
 select e.at,'gov',coalesce(e.target_profile::text,''),e.actor,e.event,e.outcome,e.severity,e.reason,public.au_clean(e.scope) from public.gov_security_events e where e.at>=f and e.at<t
 union all select e.created_at,'activity',coalesce(e.table_name,'')||coalesce(':'||e.record_id,''),e.actor,e.action,'done','info',null,public.au_clean(e.details) from public.activity_logs e where (owner_ or coalesce(e.table_name,'') !~ '^owner_') and e.created_at>=f and e.created_at<t
 union all select e.at,'appointments',e.appointment_id::text,e.actor,e.kind,'done','info',e.note,public.au_clean(e.detail) from public.appointment_events e where e.at>=f and e.at<t
 union all select e.at,'attendance',e.record_id::text,e.actor,e.kind,'done','info',null,public.au_clean(e.details) from public.attendance_events e where e.at>=f and e.at<t
 union all select e.at,'shops',e.shop_id::text,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.commerce_shop_events e where e.at>=f and e.at<t
 union all select e.at,'email_marketing',coalesce(e.campaign_id,e.contact_id)::text,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.email_marketing_events e where e.at>=f and e.at<t
 union all select e.at,'employees',e.profile_id::text,e.actor,e.kind,'done','info',null,public.au_clean(e.details) from public.employee_events e where e.at>=f and e.at<t
 union all select e.at,'field_jobs',e.job_id::text,e.actor,e.kind,'done','info',e.note,public.au_clean(e.detail) from public.field_job_events e where e.at>=f and e.at<t
 union all select e.created_at,'budgets',e.plan_id::text,e.actor,e.event_type,'done','info',null,public.au_clean(e.detail)||jsonb_strip_nulls(jsonb_build_object('from',e.from_status,'to',e.to_status)) from public.hq_budget_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'deliveries',e.job_id::text,e.actor,e.event_type,'done','info',e.note,jsonb_strip_nulls(jsonb_build_object('from',e.from_status,'to',e.to_status)) from public.hq_delivery_events e where e.created_at>=f and e.created_at<t
 union all select e.at,'events',e.event_id::text,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.hq_event_events e where e.at>=f and e.at<t
 union all select e.created_at,'assets',e.asset_id::text,e.actor,e.event_type,'done','info',e.note,public.au_clean(e.detail) from public.hq_fixed_asset_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'loyalty',e.entity_type||':'||e.entity_id,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.hq_loyalty_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'meetings',coalesce(e.meeting_id::text,''),e.actor,e.event_type,'done','info',null,public.au_clean(e.detail) from public.hq_meeting_events e where e.created_at>=f and e.created_at<t
 union all select e.at,'money',coalesce(e.app,'')||coalesce(':'||e.ref,''),e.actor,e.kind,'done','info',null,public.au_clean(e.details) from public.hq_money_events e where e.at>=f and e.at<t
 union all select e.created_at,'notifications',coalesce(e.notification_id::text,''),e.actor,e.event_type,'done','info',null,public.au_clean(e.detail) from public.hq_notification_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'partners',coalesce(e.partner_id::text,'')||coalesce(':'||e.commission_id,''),e.actor,e.event_type,'done','info',null,public.au_clean(e.detail) from public.hq_partner_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'plm',e.entity_type||':'||e.entity_id,e.actor,e.event_type,'done','info',null,public.au_clean(e.detail) from public.hq_plm_events e where e.created_at>=f and e.created_at<t
 union all select e.created_at,'repairs',e.case_id::text,e.actor,e.event_type,'done','info',e.note,jsonb_strip_nulls(jsonb_build_object('from',e.from_status,'to',e.to_status)) from public.hq_repairs_events e where e.created_at>=f and e.created_at<t
 union all select e.at,'surveys',e.survey_id::text,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.hq_survey_events e where e.at>=f and e.at<t
 union all select e.created_at,'workflow',coalesce(e.rule_id::text,''),e.actor,e.event_type,'done','info',null,public.au_clean(e.detail) from public.hq_workflow_events e where e.created_at>=f and e.created_at<t
 union all select e.at,'learning',coalesce(e.course_id,e.enrollment_id)::text,e.actor,e.kind,'done','info',null,public.au_clean(e.details) from public.learning_events e where e.at>=f and e.at<t
 union all select e.at,'automation',coalesce(e.journey_id::text,''),e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.marketing_automation_events e where e.at>=f and e.at<t
 union all select e.at,'platforms',coalesce(e.platform_id::text,''),e.actor,e.kind,'done','info',e.note,public.au_clean(e.detail) from public.platform_events e where e.at>=f and e.at<t
 union all select e.at,'projects',coalesce(e.project_id::text,''),e.actor,e.kind,'done','info',e.text,public.au_clean(e.detail) from public.project_events e where e.at>=f and e.at<t
 union all select e.at,'contracts',coalesce(e.contract_id::text,''),e.actor,e.kind,'done','info',e.note,public.au_clean(e.detail) from public.service_contract_events e where e.at>=f and e.at<t
 union all select e.at,'social',coalesce(e.post_id,e.channel_id)::text,e.actor,e.kind,'done','info',null,public.au_clean(e.detail) from public.social_media_events e where e.at>=f and e.at<t
 union all select e.at,'helpdesk',coalesce(e.ticket_id::text,''),e.actor,e.kind,'done','info',e.note,public.au_clean(e.detail) from public.support_ticket_events e where e.at>=f and e.at<t
 union all select e.at,'timesheets',coalesce(e.sheet_id::text,''),e.actor,e.kind,'done','info',e.note,'{}'::jsonb from public.timesheet_events e where e.at>=f and e.at<t
 union all select e.created_at,'tasks',coalesce(e.item_id::text,''),e.actor,e.kind,'done','info',e.text,'{}'::jsonb from public.work_events e where e.created_at>=f and e.created_at<t
 union all select e.at,'business',coalesce(e.business,'')||coalesce(':'||e.part,''),e.actor,e.event,'done','info',null,public.au_clean(e.detail) from public.wr_events e where e.at>=f and e.at<t
 union all select e.created_at,'owner',e.decision_id::text,e.actor_id,'decision.'||e.event_type,'done','info',e.note,'{}'::jsonb from public.owner_decision_events e where owner_ and e.created_at>=f and e.created_at<t
 union all select e.created_at,'owner',e.objective_id::text,e.actor_id,'objective.'||e.event_type,'done','info',e.note,'{}'::jsonb from public.owner_objective_events e where owner_ and e.created_at>=f and e.created_at<t
 union all select e.created_at,'owner',e.vision_version_id::text,e.actor_id,'vision.'||e.event_type,'done','info',e.note,'{}'::jsonb from public.owner_vision_events e where owner_ and e.created_at>=f and e.created_at<t
 union all select e.created_at,'owner',e.request_id::text,e.actor_id,'emergency.'||e.event_type,'done','warning',e.note,'{}'::jsonb from public.owner_emergency_events e where owner_ and e.created_at>=f and e.created_at<t
$$;

create or replace function public.au_sources() returns jsonb language sql immutable set search_path='' as $$
 select '[["gov","Governance & security"],["activity","HQ activity log"],["tasks","Tasks"],["money","Money, stock & sales"],["partners","Partners"],["workflow","Workflow rules"],["meetings","Meetings"],["helpdesk","Helpdesk"],["projects","Projects"],["appointments","Appointments"],["attendance","Attendance"],["employees","Employees"],["timesheets","Timesheets"],["learning","Learning"],["repairs","Repairs & returns"],["deliveries","Deliveries"],["assets","Fixed assets"],["budgets","Budgets"],["plm","Product lifecycle"],["field_jobs","Field service"],["contracts","Service contracts"],["platforms","Platforms"],["shops","Shops"],["email_marketing","Email marketing"],["automation","Marketing automation"],["social","Social media"],["events","Events"],["surveys","Surveys"],["loyalty","Loyalty"],["notifications","Notifications"],["business","Business records"],["owner","Owner records"]]'::jsonb
$$;

create or replace function public.au_search(from_ date, to_ date, source_ text default null, actor_ uuid default null, q text default null, outcome_ text default null, page_ int default 0)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare f timestamptz; t timestamptz; owner_ boolean := public.is_admin(); qq text; pg int := greatest(coalesce(page_,0),0); res jsonb; n int;
begin
 if auth.uid() is null or not public.au_can() then raise exception 'You cannot open Audit & Compliance.' using errcode='42501'; end if;
 f := (coalesce(from_, current_date - 30))::timestamp at time zone 'Africa/Accra';
 t := (coalesce(to_, current_date) + 1)::timestamp at time zone 'Africa/Accra';
 if t <= f then raise exception 'The end date is before the start date.'; end if;
 if t - f > interval '367 days' then raise exception 'Search at most one year at a time.'; end if;
 if source_ = 'owner' and not owner_ then raise exception 'Owner records are visible to the owner only.' using errcode='42501'; end if;
 if outcome_ is not null and outcome_ not in ('allowed','denied','done') then raise exception 'Unknown result filter.'; end if;
 qq := nullif(btrim(coalesce(q,'')),'');
 if qq is not null then qq := '%' || replace(replace(replace(left(qq,100),'\','\\'),'%','\%'),'_','\_') || '%'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('at',r.at,'source',r.source,'ref',r.ref,'actor',r.actor,
     'who',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.actor),case when r.actor is null then 'System' else 'Unknown' end),
     'event',r.event,'outcome',r.outcome,'severity',r.severity,'note',left(coalesce(r.note,''),300),
     'detail',case when r.detail = '{}'::jsonb then '' else left(r.detail::text,400) end) order by r.at desc),'[]'::jsonb), count(*)
   into res, n
   from (select * from public.au_rows(f,t,owner_) x
          where (source_ is null or x.source=source_) and (actor_ is null or x.actor=actor_)
            and (outcome_ is null or x.outcome=outcome_)
            and (qq is null or x.event ilike qq or coalesce(x.note,'') ilike qq or x.ref ilike qq or x.detail::text ilike qq)
          order by x.at desc offset pg*200 limit 201) r;
 return jsonb_build_object('rows', (select coalesce(jsonb_agg(v),'[]'::jsonb) from (select v from jsonb_array_elements(res) with ordinality a(v,i) where i <= 200) s),
   'has_more', n > 200, 'page', pg, 'from', f, 'to', t);
end $$;

create or replace function public.au_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare owner_ boolean := public.is_admin(); d timestamptz := now() - interval '24 hours'; w timestamptz := now() - interval '7 days';
begin
 if auth.uid() is null or not public.au_can() then raise exception 'You cannot open Audit & Compliance.' using errcode='42501'; end if;
 return jsonb_build_object('owner', owner_,
  'sources', (select coalesce(jsonb_agg(s),'[]'::jsonb) from jsonb_array_elements(public.au_sources()) s where owner_ or s->>0 <> 'owner'),
  'people', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb) from public.profiles p where p.role in ('admin','staff')),
  'records_24h', (select count(*) from public.au_rows(d, now() + interval '1 minute', owner_)),
  'records_7d', (select count(*) from public.au_rows(w, now() + interval '1 minute', owner_)),
  'denied_7d', (select count(*) from public.gov_security_events where outcome='denied' and at > w),
  'critical_7d', (select count(*) from public.gov_security_events where severity='critical' and at > w),
  'by_source', (select coalesce(jsonb_agg(jsonb_build_object('source',x.source,'n',x.n) order by x.n desc),'[]'::jsonb) from (select r.source, count(*) n from public.au_rows(w, now() + interval '1 minute', owner_) r group by 1) x),
  'latest', (select coalesce(jsonb_agg(jsonb_build_object('at',r.at,'source',r.source,'ref',r.ref,
       'who',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.actor),case when r.actor is null then 'System' else 'Unknown' end),
       'event',r.event,'outcome',r.outcome,'severity',r.severity,'note',left(coalesce(r.note,''),200)) order by r.at desc),'[]'::jsonb)
     from (select * from public.au_rows(w, now() + interval '1 minute', owner_) order by at desc limit 15) r));
end $$;

-- Downloads of audit results are recorded in the governance log.
create or replace function public.au_export_note(filters_ jsonb, rows_ int) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.au_can() then raise exception 'You cannot download audit results.' using errcode='42501'; end if;
 perform public.gov_log('audit.export','allowed','info',null,public.au_clean(coalesce(filters_,'{}'::jsonb)),null,jsonb_build_object('rows',greatest(coalesce(rows_,0),0)),'Downloaded audit results');
 return true;
end $$;

-- ======================================================================= App 74
create or replace function public.sc_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); owner_ boolean := public.is_admin(); w timestamptz := now() - interval '7 days';
begin
 if me is null or not public.is_staff() or not public.gov_has_capability('security') then raise exception 'You cannot open Security & Access Control.' using errcode='42501'; end if;
 return jsonb_build_object('me', me, 'owner', owner_, 'my_tier', public.gov_my_tier(),
  'overview', public.gov_security_overview()::jsonb,
  'grants_ending', (select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'permission',g.permission,'sensitivity',coalesce(o.sensitivity,'normal'),
      'holder',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=g.profile_id),'A position, team or department'),
      'expires_at',g.expires_at,'can_end',owner_ or g.delegated_by=me) order by g.expires_at),'[]'::jsonb)
     from public.permission_grants g left join public.org_permissions o on o.key=g.permission
     where not g.deny and g.expires_at > now() and g.expires_at <= now() + interval '14 days'),
  'roles', (select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'capability',r.capability,'app_no',r.app_no,
      'department',(select d.name from public.departments d where d.id=r.department_id),
      'holder',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.profile_id),
      'starts_at',r.starts_at,'ends_at',r.ends_at,'reason',r.reason) order by r.ends_at),'[]'::jsonb)
     from public.gov_admin_roles r where r.revoked_at is null and r.ends_at > now()),
  'apps_off', (select coalesce(jsonb_agg(jsonb_build_object('app_no',a.app_no,'name',a.name,'reason',a.disabled_reason,'since',a.updated_at) order by a.app_no),'[]'::jsonb)
     from public.gov_applications a where not a.is_enabled),
  'denied', (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'who',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor),'Unknown'),
      'event',e.event,'severity',e.severity,'reason',left(coalesce(e.reason,''),200)) order by e.at desc),'[]'::jsonb)
     from (select * from public.gov_security_events where outcome='denied' and at > w order by at desc limit 40) e),
  'changes', (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'who',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor),'System'),
      'event',e.event,'severity',e.severity,'target',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.target_profile),
      'reason',left(coalesce(e.reason,''),200)) order by e.at desc),'[]'::jsonb)
     from (select * from public.gov_security_events where outcome='allowed' and at > now() - interval '14 days'
            and (severity in ('warning','critical') or event ~ '^(grant|admin_role|app\.|sessions|permission|position|mfa)') order by at desc limit 40) e),
  'people', (select coalesce(jsonb_agg(x order by x->>'name'),'[]'::jsonb) from (
     select jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),'owner',p.role='admin','tier',public.gov_authority_tier(p.id),
       'keys',case when p.role='admin' then '[]'::jsonb else (select coalesce(jsonb_agg(o.key order by o.key),'[]'::jsonb) from public.org_permissions o where public.has_permission_for(p.id,o.key)) end,
       'sensitive',case when p.role='admin' then '[]'::jsonb else (select coalesce(jsonb_agg(o.key order by o.key),'[]'::jsonb) from public.org_permissions o where o.sensitivity <> 'normal' and public.has_permission_for(p.id,o.key)) end,
       'admin_roles',(select coalesce(jsonb_agg(r.capability order by r.capability),'[]'::jsonb) from public.gov_admin_roles r where r.profile_id=p.id and r.revoked_at is null and r.starts_at<=now() and now()<r.ends_at)) x
     from public.profiles p
     where p.role='admin' or (p.role='staff' and exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active'))) q),
  'key_info', (select coalesce(jsonb_object_agg(o.key, jsonb_build_object('d',o.description,'s',o.sensitivity,'app',o.app_no)),'{}'::jsonb) from public.org_permissions o));
end $$;

-- The signed-in person's own current governance capabilities (to show the right workspace buttons).
create or replace function public.sc_my_caps() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.is_admin() then '["audit","security"]'::jsonb else coalesce((select jsonb_agg(distinct r.capability) from public.gov_admin_roles r
   where r.profile_id=(select auth.uid()) and r.revoked_at is null and r.starts_at<=now() and now()<r.ends_at
     and exists (select 1 from public.staff s where s.profile_id=r.profile_id and s.status='active')),'[]'::jsonb) end
$$;

-- Needs you: critical security events in the last day and admin roles ending within 3 days (security capability holders).
create or replace function public.ny_security() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.gov_has_capability('security') then
   coalesce((select jsonb_agg(jsonb_build_object('app','Security & Access Control','kind','check','title','Critical security event: '||e.event,
     'meta',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor),'Unknown')||case when e.reason is not null then ' · '||left(e.reason,120) else '' end,
     'since',e.at,'link','security'))
     from (select * from public.gov_security_events where severity='critical' and at > now() - interval '24 hours' order by at desc limit 5) e),'[]'::jsonb)
   || coalesce((select jsonb_agg(jsonb_build_object('app','Security & Access Control','kind','check','title','Admin role ends soon: '||r.capability,
     'meta',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.profile_id),'')||' · ends '||to_char(r.ends_at at time zone 'Africa/Accra','DD Mon HH24:MI'),
     'since',r.granted_at,'link','security'))
     from public.gov_admin_roles r where r.revoked_at is null and r.ends_at > now() and r.ends_at <= now() + interval '3 days'),'[]'::jsonb)
 else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_security',74);

-- ======================================================================= App 77
create table public.hq_monitor_settings(
 id smallint primary key default 1 check (id = 1),
 site_url text not null check (site_url ~ '^https://[^[:space:]]+$'),
 project_url text not null check (project_url ~ '^https://[^[:space:]]+$'),
 public_key text not null default '',
 updated_at timestamptz not null default now());
insert into public.hq_monitor_settings(id,site_url,project_url,public_key)
 values (1,'https://lytmoz.com/','https://rfcyjjtujrgzneokjfmd.supabase.co','sb_publishable_oUnHKZ1NqD1Q7_aKe40Riw_xaMh6e3e');

create table public.hq_health_checks(
 id bigint generated always as identity primary key,
 run_id uuid not null,
 at timestamptz not null default clock_timestamp(),
 source text not null check (source in ('daily','manual','browser')),
 check_key text not null check (check_key ~ '^[a-z_]{2,30}$'),
 label text not null check (char_length(label) between 2 and 80),
 ok boolean,
 ms int check (ms is null or ms >= 0),
 detail text not null default '' check (char_length(detail) <= 500),
 request_id bigint,
 run_by uuid references public.profiles(id) on delete set null);
create index hq_health_checks_key_idx on public.hq_health_checks(check_key, at desc);
create index hq_health_checks_pending_idx on public.hq_health_checks(request_id) where ok is null and request_id is not null;

alter table public.hq_monitor_settings enable row level security;
alter table public.hq_health_checks enable row level security;
revoke all on public.hq_monitor_settings, public.hq_health_checks from public, anon, authenticated;
revoke all on sequence public.hq_health_checks_id_seq from public, anon, authenticated;

create or replace function public.mo_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and public.gov_has_capability('security')
$$;

-- Run the server-side checks now. The website, sign-in and edge-function checks are web requests answered a few
-- seconds later; mo_collect() records their answers. Called by the daily scheduler, or by a security holder.
create or replace function public.mo_run(source_ text default 'manual') returns uuid language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); src text := case when auth.uid() is null and source_ = 'daily' then 'daily' else 'manual' end;
 rid uuid := gen_random_uuid(); t0 timestamptz; n int; m int; txt text; s public.hq_monitor_settings; req bigint; has_net boolean; has_cron boolean;
begin
 if me is not null and not public.mo_can() then raise exception 'You cannot run system checks.' using errcode='42501'; end if;
 if src = 'manual' and exists (select 1 from public.hq_health_checks where source='manual' and at > now() - interval '2 minutes') then
  raise exception 'The checks ran less than 2 minutes ago. Wait a moment and refresh.'; end if;
 delete from public.hq_health_checks where at < now() - interval '120 days';
 has_net := to_regclass('net._http_response') is not null;
 has_cron := to_regclass('cron.job_run_details') is not null;

 t0 := clock_timestamp();
 perform count(*) from public.profiles;
 insert into public.hq_health_checks(run_id,source,check_key,label,ok,ms,detail,run_by)
  values (rid,src,'database','Database',true,greatest(0,(extract(epoch from clock_timestamp()-t0)*1000)::int),'The database answered.',me);

 select count(*), string_agg(c.relname, ', ' order by c.relname) into n, txt from pg_class c join pg_namespace ns on ns.oid=c.relnamespace
  where ns.nspname='public' and c.relkind='r' and not c.relrowsecurity;
 insert into public.hq_health_checks(run_id,source,check_key,label,ok,detail,run_by)
  values (rid,src,'protection','Database protection',n=0,case when n=0 then 'Every table is protected.' else n||' table(s) not protected: '||left(txt,300) end,me);

 if has_cron then
  execute 'select count(*) filter (where status = ''failed''), count(*) from cron.job_run_details where start_time > now() - interval ''24 hours''' into n, m;
  insert into public.hq_health_checks(run_id,source,check_key,label,ok,detail,run_by)
   values (rid,src,'scheduler','Scheduled jobs',n=0,case when n=0 then m||' run(s) in 24 hours, none failed.' else n||' of '||m||' run(s) failed in 24 hours.' end,me);
 end if;

 select count(*) into n from public.hq_workflow_runs where outcome='failed' and created_at > now() - interval '24 hours';
 insert into public.hq_health_checks(run_id,source,check_key,label,ok,detail,run_by)
  values (rid,src,'workflow','Workflow rules',n=0,case when n=0 then 'No rule failed in 24 hours.' else n||' rule firing(s) failed in 24 hours.' end,me);

 select count(*), string_agg(provider, ', ') into n, txt from public.integrations where status='failed';
 insert into public.hq_health_checks(run_id,source,check_key,label,ok,detail,run_by)
  values (rid,src,'connections','Connected services',n=0,case when n=0 then 'No connected service is failing.' else 'Failing: '||left(txt,300) end,me);

 if has_net then
  select * into s from public.hq_monitor_settings where id=1;
  execute 'select net.http_get(url := $1, timeout_milliseconds := 15000)' into req using s.site_url;
  insert into public.hq_health_checks(run_id,source,check_key,label,detail,request_id,run_by) values (rid,src,'website','Website','Waiting for an answer…',req,me);
  execute 'select net.http_get(url := $1, headers := $2, timeout_milliseconds := 15000)' into req using s.project_url||'/auth/v1/health', jsonb_build_object('apikey',s.public_key);
  insert into public.hq_health_checks(run_id,source,check_key,label,detail,request_id,run_by) values (rid,src,'signin','Sign-in service','Waiting for an answer…',req,me);
  execute 'select net.http_get(url := $1, timeout_milliseconds := 15000)' into req using s.project_url||'/functions/v1/staff-join';
  insert into public.hq_health_checks(run_id,source,check_key,label,detail,request_id,run_by) values (rid,src,'functions','Edge functions','Waiting for an answer…',req,me);
 end if;
 return rid;
end $$;

-- Record the answers to the web checks. Unanswered after 10 minutes counts as failed.
create or replace function public.mo_collect() returns int language plpgsql security definer set search_path='' as $$
declare c public.hq_health_checks; r record; n int := 0; good boolean; why text;
begin
 if auth.uid() is not null and not public.mo_can() then raise exception 'You cannot run system checks.' using errcode='42501'; end if;
 for c in select * from public.hq_health_checks where ok is null and request_id is not null order by id for update skip locked loop
  r := null;
  if to_regclass('net._http_response') is not null then
   execute 'select status_code, coalesce(timed_out,false) timed_out, error_msg, left(coalesce(content,''''),300) content, created from net._http_response where id = $1' into r using c.request_id;
  end if;
  if r is null then
   if c.at < now() - interval '10 minutes' then
    update public.hq_health_checks set ok=false, detail='No answer within 10 minutes.' where id=c.id; n := n + 1;
   end if;
   continue;
  end if;
  if r.timed_out or r.status_code is null then good := false; why := coalesce('No answer: '||r.error_msg,'No answer in time.');
  elsif c.check_key = 'functions' then
   good := r.status_code < 500 and not (r.status_code = 404 and r.content ilike '%NOT_FOUND%');
   why := case when good then 'The edge functions answered (HTTP '||r.status_code||').' else 'Edge functions failed (HTTP '||r.status_code||').' end;
  else
   good := r.status_code between 200 and 399;
   why := case when good then 'Answered (HTTP '||r.status_code||').' else 'Failed (HTTP '||r.status_code||').' end;
  end if;
  update public.hq_health_checks set ok=good, detail=left(why,500), ms=greatest(0,(extract(epoch from r.created - c.at)*1000)::int) where id=c.id;
  n := n + 1;
 end loop;
 return n;
end $$;

-- Checks made from the person's own phone or computer (sign-in, database, website), saved with the others.
create or replace function public.mo_browser(checks_ jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare rid uuid := gen_random_uuid(); x jsonb;
begin
 if auth.uid() is null or not public.mo_can() then raise exception 'You cannot run system checks.' using errcode='42501'; end if;
 if jsonb_typeof(checks_) <> 'array' or jsonb_array_length(checks_) not between 1 and 5 then raise exception 'Send between 1 and 5 checks.'; end if;
 for x in select * from jsonb_array_elements(checks_) loop
  if x->>'key' not in ('b_signin','b_database','b_website') then raise exception 'Unknown check.'; end if;
  insert into public.hq_health_checks(run_id,source,check_key,label,ok,ms,detail,run_by)
   values (rid,'browser',x->>'key',case x->>'key' when 'b_signin' then 'Sign-in (this device)' when 'b_database' then 'Database (this device)' else 'Website (this device)' end,
     coalesce((x->>'ok')::boolean,false),least(greatest(coalesce((x->>'ms')::int,0),0),600000),left(coalesce(x->>'detail',''),300),auth.uid());
 end loop;
 return rid;
end $$;

create or replace function public.mo_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.mo_can() then raise exception 'You cannot open System Monitoring.' using errcode='42501'; end if;
 return jsonb_build_object('owner', public.is_admin(),
  'latest', (select coalesce(jsonb_agg(jsonb_build_object('key',l.check_key,'label',l.label,'ok',l.ok,'ms',l.ms,'detail',l.detail,'at',l.at,'source',l.source) order by l.check_key),'[]'::jsonb)
     from (select distinct on (check_key) * from public.hq_health_checks where at > now() - interval '30 days' order by check_key, (ok is null), at desc) l),
  'days', (select coalesce(jsonb_agg(jsonb_build_object('day',d.day,'key',d.check_key,'ok',d.ok,'checks',d.n) order by d.day, d.check_key),'[]'::jsonb)
     from (select (at at time zone 'Africa/Accra')::date as day, check_key, bool_and(ok) as ok, count(*) n from public.hq_health_checks
            where at > now() - interval '30 days' and ok is not null group by 1,2) d),
  'runs', (select coalesce(jsonb_agg(jsonb_build_object('run_id',r.run_id,'at',r.at,'source',r.source,'checks',r.n,'failed',r.failed,'waiting',r.waiting,
      'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.run_by)) order by r.at desc),'[]'::jsonb)
     from (select run_id, min(at) at, min(source) source, count(*) n, count(*) filter (where ok = false) failed, count(*) filter (where ok is null and request_id is not null) waiting, (array_agg(run_by))[1] run_by
            from public.hq_health_checks group by run_id order by min(at) desc limit 30) r),
  'last_daily', (select max(at) from public.hq_health_checks where source='daily'),
  'scheduler', to_regclass('cron.job') is not null,
  'web_checks', to_regclass('net._http_response') is not null);
end $$;

-- Needs you: a check that failed in its latest result (last 36 hours), or no daily check for 36 hours.
create or replace function public.ny_monitor() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare items jsonb := '[]'::jsonb;
begin
 if not public.mo_can() then return items; end if;
 items := coalesce((select jsonb_agg(jsonb_build_object('app','System Monitoring','kind','check','title','System check failed: '||l.label,'meta',l.detail,'since',l.at,'link','monitor'))
   from (select distinct on (check_key) * from public.hq_health_checks where ok is not null and source <> 'browser' order by check_key, at desc) l
   where l.ok = false and l.at > now() - interval '36 hours'),'[]'::jsonb);
 if to_regclass('cron.job') is not null and not exists (select 1 from public.hq_health_checks where source='daily' and at > now() - interval '36 hours')
    and exists (select 1 from public.hq_health_checks where source='daily') then
  items := items || jsonb_build_array(jsonb_build_object('app','System Monitoring','kind','check','title','The daily system check did not run','meta','Open System Monitoring and run the checks.',
    'since',(select max(at) from public.hq_health_checks where source='daily'),'link','monitor'));
 end if;
 return items;
end $$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_monitor',77);

-- The free daily check every morning (06:07 Accra) and the collection of its web answers five minutes later.
do $$ begin
 if exists (select 1 from pg_extension where extname='pg_cron') then
  perform cron.schedule('monitor-daily','7 6 * * *','select public.mo_run(''daily'')');
  perform cron.schedule('monitor-collect','12 6 * * *','select public.mo_collect()');
 end if;
end $$;

-- ======================================================================= access
revoke all on function public.au_can(), public.au_clean(jsonb), public.au_rows(timestamptz,timestamptz,boolean), public.au_sources(),
  public.ny_security(), public.mo_can(), public.ny_monitor() from public, anon, authenticated;
revoke all on function public.au_search(date,date,text,uuid,text,text,int), public.au_context(), public.au_export_note(jsonb,int), public.sc_context(), public.sc_my_caps(),
  public.mo_run(text), public.mo_collect(), public.mo_browser(jsonb), public.mo_context() from public, anon;
grant execute on function public.au_search(date,date,text,uuid,text,text,int), public.au_context(), public.au_export_note(jsonb,int), public.sc_context(), public.sc_my_caps(),
  public.mo_run(text), public.mo_collect(), public.mo_browser(jsonb), public.mo_context() to authenticated;
