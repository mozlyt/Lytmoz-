-- Hiring links (24 Dec 2026). The owner asked for HQ's existing apps to work as one flow, so a new hire arrives with
-- everything set up: "the owner is supposed to assign duty to a specific title or job, and create all of them so that
-- anyone who comes goes straight with that", and HR interviews people against what the job requires.
-- Who does what: the owner (or structure.manage) sets each position once in the Position Catalogue; HR (Recruitment)
-- interviews, hires and sends the invitation; the person gets the position's duties, rights and starter pack on joining.
--  1. Recruitment's invitation asks for the work address (name@lytmoz.com), like Members & Staff already does.
--  2. Starter pack on each position: training programmes, company rules to read and accept (Documents in folders every
--     staff member can open), shared inboxes (support@ and the like) and equipment to hand over. It is given whenever
--     someone takes the position (accepting an invitation, or being assigned later) and becomes checklist steps.
--  3. Checklist steps tick themselves: work address (signs in with it), training (completed or waived in Learning &
--     Skills), rules (the person accepts them), shared inboxes (given). Equipment is ticked by HR, who can pick the asset
--     from Fixed Assets (the asset then records who holds it).
--  4. Leaving: ending the work address also ends their positions, team places, personal rights and admin roles, cancels
--     an open checklist, and asks the owner to collect any company equipment they hold.
--  5. Each position lists its requirements; interviewers score every requirement 1 to 5 as well as the general scores.
-- Additive: new columns with defaults, one new table, new functions and triggers; replaced functions keep every earlier
-- check. rc_invite and rc_score gain an optional argument (old calls keep working).

-- ----------------------------------------------------------------- columns
alter table public.positions
  add column if not exists requirements text check (requirements is null or char_length(requirements) <= 2000),
  add column if not exists pack_courses bigint[] not null default '{}' check (cardinality(pack_courses) <= 20),
  add column if not exists pack_rules bigint[] not null default '{}' check (cardinality(pack_rules) <= 20),
  add column if not exists pack_addresses bigint[] not null default '{}' check (cardinality(pack_addresses) <= 10),
  add column if not exists pack_equipment text check (pack_equipment is null or char_length(pack_equipment) <= 1000);
comment on column public.positions.requirements is 'What a person needs for this position, one per line; interviewers score each one.';
comment on column public.positions.pack_courses is 'Starter pack: Learning & Skills programmes given on taking the position.';
comment on column public.positions.pack_rules is 'Starter pack: Documents (in folders all staff open) the person reads and accepts.';
comment on column public.positions.pack_addresses is 'Starter pack: shared company addresses (hq_mail_aliases) whose inbox the person gets.';
comment on column public.positions.pack_equipment is 'Starter pack: equipment to hand over, one per line.';

alter table public.hq_scorecards add column if not exists req_scores jsonb not null default '[]'::jsonb check (jsonb_typeof(req_scores) = 'array');

alter table public.hq_onboarding_items
  add column if not exists ref_kind text check (ref_kind is null or ref_kind in ('course','rule','address','equipment')),
  add column if not exists ref_id bigint,
  add column if not exists auto boolean not null default false;

alter table public.hq_fixed_assets add column if not exists holder uuid references public.profiles(id) on delete set null;
create index if not exists hq_fixed_assets_holder_idx on public.hq_fixed_assets(holder) where holder is not null;

create table public.hq_rule_accepts(
 profile_id uuid not null references public.profiles(id) on delete cascade,
 file_id bigint not null references public.hq_dc_files(id) on delete restrict,
 version_id bigint not null references public.hq_dc_versions(id) on delete restrict,
 accepted_at timestamptz not null default now(),
 primary key (profile_id, file_id, version_id));
alter table public.hq_rule_accepts enable row level security;
revoke all on public.hq_rule_accepts from public, anon, authenticated;
create trigger log_hq_rule_accepts after insert or update or delete on public.hq_rule_accepts for each row execute function public.log_activity();

-- ----------------------------------------------------------------- helpers
-- Lines of a one-per-line text field, trimmed, without blanks or repeats, at most lim of them.
create or replace function public.pk_lines(t text, lim int default 20) returns text[] language sql immutable set search_path='' as $$
 select coalesce(array_agg(x order by n), '{}') from (
  select x, min(n) n from (select left(btrim(replace(l, E'\r', '')),160) x, n from unnest(string_to_array(coalesce(t,''), E'\n')) with ordinality u(l,n)) a
  where x <> '' group by x order by min(n) limit greatest(coalesce(lim,20),0)) b
$$;

-- The open checklist of a person, if any.
create or replace function public.pk_onb_for(person uuid) returns bigint language sql stable security definer set search_path='' as $$
 select o.id from public.hq_onboarding o where o.status = 'open' and public.rc_onb_person(o) = person order by o.id desc limit 1
$$;

-- Ticks the steps that follow other apps: work address, training done, rules accepted. Never unticks.
create or replace function public.pk_sync(person uuid) returns int language plpgsql security definer set search_path='' as $$
declare oid_ bigint; em text; n int := 0; k int;
begin
 oid_ := public.pk_onb_for(person); if oid_ is null then return 0; end if;
 select lower(email) into em from public.profiles where id = person;
 if split_part(coalesce(em,''),'@',2) = public.mail_domain() then
  update public.hq_onboarding_items set done_at = now(), done_by = null, value = em, auto = true where onboarding_id = oid_ and key = 'email' and done_at is null;
  get diagnostics k = row_count; n := n + k;
  if k > 0 then update public.hq_onboarding set company_email = em, updated_at = now() where id = oid_ and company_email = ''; end if;
 end if;
 update public.hq_onboarding_items it set done_at = now(), done_by = null
  where it.onboarding_id = oid_ and it.done_at is null and (
   (it.ref_kind = 'course' and exists (select 1 from public.learning_enrollments e where e.profile_id = person and e.course_id = it.ref_id and e.status in ('completed','waived')))
   or (it.ref_kind = 'rule' and exists (select 1 from public.hq_rule_accepts r where r.profile_id = person and r.file_id = it.ref_id)));
 get diagnostics k = row_count; n := n + k;
 return n;
end $$;

-- Gives a position's starter pack to a person (internal: called when someone takes the position).
create or replace function public.pk_apply(person uuid, pos bigint, by_ uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare p public.positions; oid_ bigint; nm text; c record; kit text[]; i int; nc int := 0; na int := 0; addrs text[];
begin
 select * into p from public.positions where id = pos; if not found then return '{}'::jsonb; end if;
 if not exists (select 1 from public.staff s where s.profile_id = person) then return '{}'::jsonb; end if;
 kit := public.pk_lines(p.pack_equipment, 20);
 oid_ := public.pk_onb_for(person);
 -- Joining by invitation always gets a checklist; a later move gets one only when the pack has something to do.
 if oid_ is null and (coalesce(current_setting('lytmoz.accepting_invite', true), '') = '1'
     or cardinality(p.pack_courses) > 0 or cardinality(p.pack_rules) > 0 or cardinality(kit) > 0) then
  select coalesce(nullif(x.name,''), x.email) into nm from public.profiles x where x.id = person;
  insert into public.hq_onboarding(profile_id, name, job_title, created_by) values (person, left(coalesce(nm,'New member'),120), left(p.title,120), by_) returning id into oid_;
  insert into public.hq_onboarding_items(onboarding_id,key,label,sort) values
   (oid_,'email','Company email created (enter the address)',40), (oid_,'documents','ID and personal documents received',50),
   (oid_,'welcome','First-day welcome and HQ tour',60), (oid_,'training','Training assigned in Learning & Skills',70),
   (oid_,'equipment','Phone, laptop or tools handed over',80);
  insert into public.hq_recruit_events(event_type,detail,actor) values ('onboard_started',jsonb_build_object('onboarding',oid_,'profile',person,'position',p.id),by_);
 end if;
 -- Training
 for c in select lc.id, lc.title from public.learning_courses lc where lc.id = any(p.pack_courses) and lc.active order by lc.title loop
  insert into public.learning_enrollments(course_id, profile_id, assigned_by) values (c.id, person, by_) on conflict (course_id, profile_id) do nothing;
  if found then
   insert into public.learning_events(enrollment_id, course_id, profile_id, actor, kind, details)
    select e.id, c.id, person, by_, 'assigned', jsonb_build_object('starter_pack', p.title) from public.learning_enrollments e where e.course_id = c.id and e.profile_id = person;
  end if;
  nc := nc + 1;
  if oid_ is not null then
   insert into public.hq_onboarding_items(onboarding_id,key,label,sort,ref_kind,ref_id,auto) values (oid_,'course_'||c.id,left('Training: '||c.title,160),72,'course',c.id,true) on conflict (onboarding_id,key) do nothing;
  end if;
 end loop;
 -- Shared inboxes
 select array_agg(a.local_part || '@' || public.mail_domain() order by a.local_part) into addrs from public.hq_mail_aliases a where a.id = any(p.pack_addresses);
 insert into public.hq_mail_alias_members(alias_id, profile_id) select a.id, person from public.hq_mail_aliases a where a.id = any(p.pack_addresses) on conflict do nothing;
 na := coalesce(array_length(addrs,1),0);
 if oid_ is not null then
  if na > 0 then
   insert into public.hq_onboarding_items(onboarding_id,key,label,sort,ref_kind,auto,done_at,value) values (oid_,'pack_inboxes',left('Shared inboxes given: '||array_to_string(addrs,', '),160),45,'address',true,now(),left(array_to_string(addrs,', '),200))
    on conflict (onboarding_id,key) do update set label = excluded.label, value = excluded.value, done_at = coalesce(public.hq_onboarding_items.done_at, now());
  end if;
  -- Rules to read and accept
  insert into public.hq_onboarding_items(onboarding_id,key,label,sort,ref_kind,ref_id,auto)
   select oid_, 'rule_'||f.id, left('Read and accept: '||f.title,160), 55, 'rule', f.id, true
     from public.hq_dc_files f where f.id = any(p.pack_rules) and f.status = 'active' and f.current_version_id is not null
   on conflict (onboarding_id,key) do nothing;
  -- Equipment: one step each, in place of the general step
  if cardinality(kit) > 0 then
   for i in 1..cardinality(kit) loop
    insert into public.hq_onboarding_items(onboarding_id,key,label,sort,ref_kind) values (oid_,'kit_'||p.id||'_'||i,left('Hand over: '||kit[i],160),80+i,'equipment') on conflict (onboarding_id,key) do nothing;
   end loop;
   delete from public.hq_onboarding_items where onboarding_id = oid_ and key = 'equipment' and done_at is null;
  end if;
  if nc > 0 then delete from public.hq_onboarding_items where onboarding_id = oid_ and key = 'training' and done_at is null; end if;
  perform public.pk_sync(person);
 end if;
 return jsonb_build_object('onboarding', oid_, 'courses', nc, 'inboxes', na, 'rules', cardinality(p.pack_rules), 'equipment', cardinality(kit));
end $$;

-- Taking a position (by invitation or assignment) gives its pack. A failure never blocks the assignment itself.
create or replace function public.pk_on_assign() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.ends_on is null or new.ends_on >= current_date then
  begin
   perform public.pk_apply(new.profile_id, new.position_id, coalesce(new.assigned_by, (select auth.uid())));
  exception when others then
   raise warning 'Starter pack skipped for position %: %', new.position_id, sqlerrm;
  end;
 end if;
 return new;
end $$;
create trigger position_assignment_pack after insert on public.position_assignments for each row execute function public.pk_on_assign();

-- Training finished in Learning & Skills ticks the checklist.
create or replace function public.pk_on_learning() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status in ('completed','waived') and (tg_op = 'INSERT' or old.status is distinct from new.status) then
  begin perform public.pk_sync(new.profile_id);
  exception when others then raise warning 'Checklist tick skipped: %', sqlerrm; end;
 end if;
 return new;
end $$;
create trigger learning_enrollment_pack after insert or update of status on public.learning_enrollments for each row execute function public.pk_on_learning();

-- The new person accepts a company rule on their own checklist (they read it in Documents).
create or replace function public.rc_rule_accept(file_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); oid_ bigint; f public.hq_dc_files;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 oid_ := public.pk_onb_for(me);
 if oid_ is null or not exists (select 1 from public.hq_onboarding_items where onboarding_id = oid_ and ref_kind = 'rule' and ref_id = file_) then
  raise exception 'This is not on your checklist.' using errcode='42501'; end if;
 select * into f from public.hq_dc_files where id = file_;
 if not found or f.status <> 'active' or f.current_version_id is null then raise exception 'This document is no longer available. Ask HR.'; end if;
 insert into public.hq_rule_accepts(profile_id, file_id, version_id) values (me, f.id, f.current_version_id) on conflict do nothing;
 perform public.pk_sync(me);
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values ((select candidate_id from public.hq_onboarding where id = oid_),'rule_accepted',jsonb_build_object('onboarding',oid_,'file',f.id,'version',f.current_version_id),me);
 return f.id;
end $$;

-- HR hands over equipment; with the asset picked from Fixed Assets, the asset records who holds it.
create or replace function public.rc_onboard_handover(item_ bigint, asset_ bigint default null) returns bigint language plpgsql security definer set search_path='' as $$
declare it public.hq_onboarding_items; o public.hq_onboarding; who uuid; a public.hq_fixed_assets; nm text;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into it from public.hq_onboarding_items where id = item_ for update; if not found then raise exception 'Step not found.'; end if;
 if it.ref_kind is distinct from 'equipment' and it.key <> 'equipment' then raise exception 'This step is not equipment.'; end if;
 select * into o from public.hq_onboarding where id = it.onboarding_id for update;
 if o.status <> 'open' then raise exception 'This onboarding is closed.'; end if;
 if asset_ is not null then
  if not (public.is_admin() or public.has_permission('fixedassets.manage')) then raise exception 'Recording the asset needs Fixed Assets access. Tick the step without it.' using errcode='42501'; end if;
  who := public.rc_onb_person(o);
  if who is null or not public.is_active_staff_profile(who) then raise exception 'Hand equipment over once they have joined HQ.'; end if;
  select * into a from public.hq_fixed_assets where id = asset_ for update;
  if not found or a.status <> 'active' then raise exception 'Choose an asset that is in use.'; end if;
  if a.holder is not null and a.holder <> who and public.is_active_staff_profile(a.holder) then raise exception '% is held by someone else. Record its return in Fixed Assets first.', a.name; end if;
  select coalesce(nullif(name,''), email) into nm from public.profiles where id = who;
  update public.hq_fixed_assets set holder = who, custodian = left(nm,160), updated_at = now() where id = a.id;
  insert into public.hq_fixed_asset_events(asset_id, event_type, note, detail) values (a.id, 'handed_over', left('Handed over to '||nm||' at onboarding.',500), jsonb_build_object('profile',who,'onboarding',o.id));
 end if;
 update public.hq_onboarding_items set done_at = now(), done_by = auth.uid(), value = case when a.id is not null then left(a.reference||' · '||a.name,200) else '' end where id = it.id;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,'onboard_step_done',jsonb_build_object('onboarding',o.id,'step',it.key,'asset',a.id),auth.uid());
 return it.id;
end $$;

-- What the Position Catalogue can put in a starter pack.
create or replace function public.pos_pack_choices() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare dom text := public.mail_domain();
begin
 if not (public.is_admin() or public.has_permission('structure.manage')) then raise exception 'Only the owner sets up positions.' using errcode='42501'; end if;
 return jsonb_build_object(
  'courses', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title',c.title) order by c.title),'[]'::jsonb) from public.learning_courses c where c.active),
  'rules', (select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'title',f.title,'folder',d.name) order by d.name, f.title),'[]'::jsonb)
     from public.hq_dc_files f join public.hq_dc_folders d on d.id = f.folder_id
     where f.status = 'active' and f.current_version_id is not null and d.active and d.access = 'staff'),
  'addresses', (select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'address',a.local_part||'@'||dom,'name',a.display_name) order by a.local_part),'[]'::jsonb)
     from public.hq_mail_aliases a
     where not exists (select 1 from public.profiles x where lower(x.email) = a.local_part||'@'||dom)
       and not exists (select 1 from public.staff s where s.work_address_ended = a.local_part||'@'||dom)
       and not exists (select 1 from public.staff_invites i where i.work_local = a.local_part and i.status in ('pending','accepted'))),
  'mail_domain', dom);
end $$;

-- ----------------------------------------------------------------- replaced functions (earlier checks kept)
drop function if exists public.rc_invite(bigint);
drop function if exists public.rc_score(bigint,int,int,int,int,text,text);

create or replace function public.rc_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.rc_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_view',v,'can_manage',public.rc_can('manage'),
  'jobs',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'title',j.title,'department_id',j.department_id,'department',(select name from public.departments where id=j.department_id),
      'position_id',j.position_id,'position',(select title from public.positions where id=j.position_id),'employment_type',j.employment_type,'location',j.location,'description',j.description,
      'openings',j.openings,'requirements',to_jsonb(public.pk_lines((select x.requirements from public.positions x where x.id=j.position_id),20)),'status',j.status,'closes_on',j.closes_on,'created_at',j.created_at,
      'counts',(select jsonb_object_agg(stage,n) from (select stage,count(*) n from public.hq_candidates where job_id=j.id group by stage) s)) order by (j.status='open') desc, j.created_at desc),'[]'::jsonb) from public.hq_jobs j) else '[]'::jsonb end,
  'candidates',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'job_id',c.job_id,'job',(select title from public.hq_jobs where id=c.job_id),'name',c.name,'email',c.email,'phone',c.phone,
      'requirements',to_jsonb(public.pk_lines((select x.requirements from public.positions x join public.hq_jobs jj on jj.position_id=x.id where jj.id=c.job_id),20)),'source',c.source,'cv_link',c.cv_link,'notes',c.notes,'stage',c.stage,'invited',c.invite_id is not null,'created_at',c.created_at,'updated_at',c.updated_at,'purged',c.purged_at is not null,
      'interviews',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'starts_at',i.starts_at,'ends_at',i.ends_at,'video',i.video,'meeting_url',i.meeting_url,'location',i.location,'status',i.status,
          'panel',(select coalesce(jsonb_agg(jsonb_build_object('id',p.profile_id,'name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.profile_id),
              'scored',exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id))),'[]'::jsonb) from public.hq_interview_panel p where p.interview_id=i.id),
          'scores',case when v then (select coalesce(jsonb_agg(jsonb_build_object('by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=s.interviewer),
              'skills',s.skills,'experience',s.experience,'attitude',s.attitude,'communication',s.communication,'recommendation',s.recommendation,'comment',s.comment,'req_scores',s.req_scores)),'[]'::jsonb) from public.hq_scorecards s where s.interview_id=i.id)
            else (select coalesce(jsonb_agg(jsonb_build_object('by','You','recommendation',s.recommendation)),'[]'::jsonb) from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=me) end,
          'mine',exists (select 1 from public.hq_interview_panel p where p.interview_id=i.id and p.profile_id=me),
          'scored_by_me',exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=me)) order by i.starts_at),'[]'::jsonb) from public.hq_interviews i where i.candidate_id=c.id),
      'avg',(select round(avg((s.skills+s.experience+s.attitude+s.communication)/4.0),1) from public.hq_scorecards s join public.hq_interviews i on i.id=s.interview_id where i.candidate_id=c.id))
      order by c.updated_at desc),'[]'::jsonb)
     from public.hq_candidates c where v or public.rc_on_panel(c.id)),
  'departments',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name) order by name),'[]'::jsonb) from public.departments where coalesce(is_active,true)) else '[]'::jsonb end,
  'positions',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'department_id',p.department_id,'empty',not exists (select 1 from public.position_assignments a where a.position_id=p.id and (a.ends_on is null or a.ends_on >= current_date))) order by p.title),'[]'::jsonb) from public.positions p where p.is_active) else '[]'::jsonb end,
  'staff',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb) from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'candidate',(select name from public.hq_candidates where id=e.candidate_id),
      'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_recruit_events order by created_at desc limit 30) e) else '[]'::jsonb end);
end $$;

create or replace function public.rc_score(interview_ bigint, skills_ int, experience_ int, attitude_ int, communication_ int, recommendation_ text, comment_ text, req_scores_ jsonb default '[]'::jsonb)
returns bigint language plpgsql security definer set search_path='' as $$
declare i public.hq_interviews; sid bigint; reqs text[]; got jsonb := '[]'::jsonb; e jsonb; lbl text; n int;
begin
 select * into i from public.hq_interviews where id=interview_; if not found then raise exception 'Interview not found.'; end if;
 if not exists (select 1 from public.hq_interview_panel where interview_id=i.id and profile_id=auth.uid()) then raise exception 'Only the interviewers score this interview.' using errcode='42501'; end if;
 if i.status = 'cancelled' then raise exception 'This interview was cancelled.'; end if;
 if i.starts_at > now() then raise exception 'Score the candidate after the interview has started.'; end if;
 if exists (select 1 from public.hq_scorecards where interview_id=i.id and interviewer=auth.uid()) then raise exception 'You have already scored this interview.'; end if;
 -- Each requirement the position lists is scored 1 to 5 (link 5: interviews check the position's own needs).
 reqs := public.pk_lines((select x.requirements from public.positions x join public.hq_jobs j on j.position_id=x.id join public.hq_candidates c on c.job_id=j.id where c.id=i.candidate_id),20);
 if req_scores_ is null or jsonb_typeof(req_scores_) <> 'array' then raise exception 'Score the position''s requirements.'; end if;
 for e in select * from jsonb_array_elements(req_scores_) loop
  lbl := btrim(coalesce(e->>'label',''));
  if not (lbl = any(reqs)) then raise exception 'Score only the requirements the position lists.'; end if;
  if coalesce(e->>'score','') !~ '^[1-5]$' then raise exception 'Score each requirement from 1 to 5.'; end if;
  if exists (select 1 from jsonb_array_elements(got) g where g->>'label'=lbl) then raise exception 'Score each requirement once.'; end if;
  got := got || jsonb_build_array(jsonb_build_object('label',lbl,'score',(e->>'score')::int));
 end loop;
 n := coalesce(array_length(reqs,1),0);
 if jsonb_array_length(got) <> n then raise exception 'Score every requirement the position lists (% of %).', jsonb_array_length(got), n; end if;
 if recommendation_ not in ('strong_yes','yes','no','strong_no') then raise exception 'Choose your recommendation.'; end if;
 insert into public.hq_scorecards(interview_id,interviewer,skills,experience,attitude,communication,recommendation,comment,req_scores)
  values (i.id,auth.uid(),skills_,experience_,attitude_,communication_,recommendation_,coalesce(btrim(comment_),''),got) returning id into sid;
 if not exists (select 1 from public.hq_interview_panel p where p.interview_id=i.id and not exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id)) then
  update public.hq_interviews set status='done' where id=i.id;
 end if;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (i.candidate_id,'scored',jsonb_build_object('interview',i.id,'recommendation',recommendation_),auth.uid());
 return sid;
end $$;

create or replace function public.rc_invite(cand_ bigint, work_local_ text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; j public.hq_jobs; inv public.staff_invites; dep bigint; why text; hired int;
begin
 if not (public.is_admin() or public.rc_can('invite')) then raise exception 'Only the owner, or HR with the invitation right, sends staff invitations.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage <> 'hired' then raise exception 'Mark the candidate hired first.'; end if;
 if c.invite_id is not null then raise exception 'An invitation was already sent. Use Send again under Invitations.'; end if;
 if c.email = '' then raise exception 'Add the candidate''s email first.'; end if;
 select * into j from public.hq_jobs where id=c.job_id;
 if j.department_id is null and j.position_id is null then raise exception 'Set the job''s department or position first.'; end if;
 dep := coalesce(j.department_id, (select department_id from public.positions where id=j.position_id));
 why := public.rc_invite_blocker(j.position_id, dep);
 if why is not null then
  raise exception '%', why using errcode='42501';
 end if;
 insert into public.staff_invites(name,email,phone,department_id,position_id,title,invited_by,work_local)
  values (left(c.name,120),c.email,nullif(left(c.phone,40),''),j.department_id,j.position_id,left(j.title,80),auth.uid(),nullif(lower(btrim(coalesce(work_local_,''))),'')) returning * into inv;
 update public.hq_candidates set invite_id=inv.id, updated_at=now() where id=c.id;
 select count(*) into hired from public.hq_candidates where job_id=j.id and stage='hired';
 if hired >= j.openings then update public.hq_jobs set status='closed', updated_at=now() where id=j.id; end if;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (j.id,c.id,'invited',jsonb_build_object('invite',inv.id),auth.uid());
 if not public.is_admin() then
  perform public.gov_log('recruitment.invite','allowed','warning',null,jsonb_build_object('candidate',c.id,'job',j.id,'position',j.position_id,'department',dep,'invite',inv.id),null,null,'Staff invitation for a hired candidate');
  perform public.nc_notify(x.id,'Staff invitation sent: '||c.name,'Sent by '||coalesce((select nullif(name,'') from public.profiles where id=auth.uid()),'HR')||' for '||j.title||'.','Recruitment','recruitment','normal')
   from public.profiles x where x.role='admin';
 end if;
 return jsonb_build_object('invite_id',inv.id,'token',inv.token,'email',inv.email,'work_email',public.invite_work_email(inv));
end $$;

create or replace function public.rc_onboard_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); m boolean := public.rc_can('manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',m,'can_invite',public.is_admin() or public.rc_can('invite'),'mail_domain',public.mail_domain(),
  'can_assets',m and (public.is_admin() or public.has_permission('fixedassets.manage')),
  'assets',case when m and (public.is_admin() or public.has_permission('fixedassets.manage')) then (select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'reference',a.reference,'name',a.name,'category',a.category) order by a.category, a.name),'[]'::jsonb)
     from public.hq_fixed_assets a where a.status='active' and (a.holder is null or not public.is_active_staff_profile(a.holder))) else '[]'::jsonb end,
  'onboarding',(select coalesce(jsonb_agg(x order by (x->>'status')='open' desc, x->>'start_on' nulls last, (x->>'id')::bigint desc),'[]'::jsonb) from (
    select jsonb_build_object('id',o.id,'name',o.name,'job_title',o.job_title,'start_on',o.start_on,'status',o.status,'note',o.note,'company_email',o.company_email,
      'candidate_id',o.candidate_id,'mine',who=me,'created_at',o.created_at,'closed_at',o.closed_at,'close_note',o.close_note,
      'invite',case when o.candidate_id is null then 'not_needed' else coalesce((select i.status from public.hq_candidates c join public.staff_invites i on i.id=c.invite_id where c.id=o.candidate_id),'not_sent') end,
      'can_invite_reason',case when m and o.candidate_id is not null then (select public.rc_invite_blocker(j.position_id, coalesce(j.department_id,(select department_id from public.positions where id=j.position_id)))
          from public.hq_candidates c join public.hq_jobs j on j.id=c.job_id where c.id=o.candidate_id and c.invite_id is null) end,
      'joined',who is not null and public.is_active_staff_profile(who),
      'contract',case when who is null then 'none' when exists (select 1 from public.employment_contracts k where k.profile_id=who and k.status='active') then 'active'
                      when exists (select 1 from public.employment_contracts k where k.profile_id=who and k.status='draft') then 'draft' else 'none' end,
      'open_steps',public.rc_onb_open_steps(o.id),
      'items',(select coalesce(jsonb_agg(jsonb_build_object('id',it.id,'key',it.key,'label',it.label,'done',it.done_at is not null,'done_at',it.done_at,'value',it.value,'auto',it.auto,'ref_kind',it.ref_kind,'ref_id',it.ref_id,
          'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=it.done_by)) order by it.sort, it.id),'[]'::jsonb) from public.hq_onboarding_items it where it.onboarding_id=o.id)) x
    from public.hq_onboarding o cross join lateral (select public.rc_onb_person(o) who) w
    where m or w.who = me) s),
  'staff',case when m then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.profiles p where p.role <> 'admin' and public.is_active_staff_profile(p.id)
       and not exists (select 1 from public.hq_onboarding o where o.status='open' and public.rc_onb_person(o)=p.id)) else '[]'::jsonb end);
end $$;

create or replace function public.rc_onboard_tick(item_ bigint, done_ boolean, value_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare it public.hq_onboarding_items; o public.hq_onboarding; em text := lower(btrim(coalesce(value_,'')));
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into it from public.hq_onboarding_items where id=item_ for update; if not found then raise exception 'Step not found.'; end if;
 select * into o from public.hq_onboarding where id=it.onboarding_id for update;
 if o.status <> 'open' then raise exception 'This onboarding is closed.'; end if;
 if done_ is null then raise exception 'Say whether the step is done.'; end if;
 if it.ref_kind = 'rule' then raise exception 'Only % can accept this, under My first days in Recruitment.', o.name; end if;
 if it.key = 'email' and done_ then
  if em !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or char_length(em) > 200 then raise exception 'Enter the company email address, for example name@lytmoz.com.'; end if;
  if exists (select 1 from public.hq_onboarding x where x.company_email=em and x.id<>o.id and x.status<>'cancelled') then raise exception 'That address is already given to someone else.'; end if;
  update public.hq_onboarding set company_email=em, updated_at=now() where id=o.id;
 elsif it.key = 'email' then
  update public.hq_onboarding set company_email='', updated_at=now() where id=o.id;
 end if;
 update public.hq_onboarding_items set done_at=case when done_ then now() end, done_by=case when done_ then auth.uid() end,
   value=case when it.key='email' and done_ then em when done_ then left(coalesce(btrim(value_),''),200) else '' end where id=it.id;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,case when done_ then 'onboard_step_done' else 'onboard_step_undone' end,jsonb_build_object('onboarding',o.id,'step',it.key),auth.uid());
 return it.id;
end $$;


create or replace function public.staff_address_end(person uuid, by_ uuid, freed_email text)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare p public.profiles; w text; n int; npos int; kit text; kn int;
begin
 select * into p from public.profiles where id = person for update;
 if not found then raise exception 'Not found'; end if;
 w := lower(p.email);
 if split_part(w,'@',2) <> public.mail_domain() then raise exception 'Not a work address'; end if;
 if freed_email !~ '^left\.[0-9a-f]{12}@ended\.lytmoz\.com$' then raise exception 'Bad freed address'; end if;
 update public.staff set status = 'suspended', status_note = left('Left Lytmoz. Work address ' || w || ' ended.', 300), status_at = now(), work_address_ended = w
  where profile_id = person;
 delete from public.hq_mail_alias_members m using public.hq_mail_aliases a where m.alias_id = a.id and m.profile_id = person;
 get diagnostics n = row_count;
 -- Link 4 (24 Dec 2026): leaving also ends what the position gave, the same way removing someone from staff does.
 -- Records stay: assignments get an end date, contracts and history are untouched.
 delete from public.position_assignments where profile_id = person and starts_on >= current_date;
 update public.position_assignments set ends_on = current_date - 1 where profile_id = person and (ends_on is null or ends_on >= current_date);
 get diagnostics npos = row_count;
 update public.teams set leader = null where leader = person;
 delete from public.team_members where profile_id = person;
 delete from public.permission_grants where profile_id = person;
 update public.gov_admin_roles set revoked_at = now(), revoked_by = by_, revoke_reason = 'Left Lytmoz'
  where profile_id = person and revoked_at is null;
 update public.hq_onboarding o set status = 'cancelled', closed_at = now(), closed_by = by_, close_note = 'Left Lytmoz', updated_at = now()
  where o.status = 'open' and public.rc_onb_person(o) = person;
 -- Company equipment they hold: the owner is asked to collect it, and each asset's history says so.
 select string_agg(a.name || ' (' || a.reference || ')', ', ' order by a.name), count(*) into kit, kn
   from public.hq_fixed_assets a where a.holder = person and a.status = 'active';
 if kn > 0 then
  insert into public.hq_fixed_asset_events (asset_id, event_type, note, detail, actor)
   select a.id, 'return_due', left('To collect from ' || coalesce(nullif(p.name,''), w) || ', who left Lytmoz.', 500), jsonb_build_object('profile', person), by_
     from public.hq_fixed_assets a where a.holder = person and a.status = 'active';
  perform public.nc_notify(x.id, 'Collect equipment from ' || coalesce(nullif(p.name,''), w), left(kit, 300) || '.', 'Fixed Assets', 'fixedassets', 'high')
   from public.profiles x where x.role = 'admin';
 end if;
 update public.profiles set email = freed_email where id = person;
 insert into public.member_changes (profile_id, kind, note, by) values (person, 'suspended', left('Left Lytmoz. Work address ' || w || ' ended; its mail stays in HQ.', 300), by_);
 perform public.gov_log('staff.work_address_ended','allowed','warning',person,jsonb_build_object('app_no',69),jsonb_build_object('address',w),null,'Work address ended');
 return jsonb_build_object('address', w, 'inboxes_removed', n, 'positions_ended', npos, 'equipment_to_collect', coalesce(kn, 0));
end $function$;

revoke all on function public.pk_lines(text,int), public.pk_onb_for(uuid), public.pk_sync(uuid), public.pk_apply(uuid,bigint,uuid),
  public.pk_on_assign(), public.pk_on_learning() from public, anon, authenticated;
revoke all on function public.rc_rule_accept(bigint), public.rc_onboard_handover(bigint,bigint), public.pos_pack_choices(),
  public.rc_invite(bigint,text), public.rc_score(bigint,int,int,int,int,text,text,jsonb) from public, anon;
grant execute on function public.rc_rule_accept(bigint), public.rc_onboard_handover(bigint,bigint), public.pos_pack_choices(),
  public.rc_invite(bigint,text), public.rc_score(bigint,int,int,int,int,text,text,jsonb) to authenticated;
revoke all on function public.staff_address_end(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.staff_address_end(uuid,uuid,text) to service_role;
