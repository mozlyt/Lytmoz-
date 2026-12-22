-- App 5 Recruitment, release 2: HR runs hiring end to end, and every new hire gets an onboarding checklist
-- (owner asked, 22 Dec 2026: "recruitment to be handled by HR ... then we will give the person the company email").
--  * New right recruitment.invite (sensitive, owner grants it): lets HR send the staff invitation for a hired candidate.
--    Guards: HR can only invite into a position below their own level, and only where the position and its department
--    carry no right that HR does not already hold themselves, so hiring can never hand out more power than HR has.
--    Each invitation by someone other than the owner is written to the security log and the owner is told.
--  * Onboarding: a checklist starts when a candidate is marked hired (or HR starts one for someone already on staff).
--    Three steps tick themselves (invitation sent, joined HQ, employment contract active in Employees & Contracts);
--    the rest are ticked by HR, including "Company email created" with a field for the address. Nothing here creates a
--    mailbox: HR ticks the step once the mailbox exists. The new hire sees their own checklist, read-only.
-- Additive only: two new tables, new functions, one new trigger on staff_invites (after accept), and replacements of
-- rc_can, rc_invite, rc_stage and ny_recruitment that keep every earlier behaviour.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('recruitment.invite','Send the staff invitation for a hired candidate (only into positions below your own, with no rights you do not hold)',5,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ---------------------------------------------------------------- rights
create or replace function public.rc_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('recruitment.view') or public.has_permission('recruitment.manage')
  when 'manage' then public.has_permission('recruitment.manage')
  when 'invite' then public.has_permission('recruitment.invite') else false end)
$$;

-- Same tiers as gov_authority_tier, worked out for a position instead of a person (1 = top, 6 = general staff).
create or replace function public.rc_position_tier(pos bigint) returns smallint language sql stable security definer set search_path='' as $$
 select (case when p.level <= 1 then 1 when p.code = 'ceo' then 2 when p.level = 2 then 3 when p.level = 3 then 4 when p.level = 4 then 5 else 6 end)::smallint
   from public.positions p where p.id = pos
$$;

-- Why the caller may not invite into this position/department, or null when they may.
create or replace function public.rc_invite_blocker(pos bigint, dep bigint) returns text language plpgsql stable security definer set search_path='' as $$
declare missing text;
begin
 if public.is_admin() then return null; end if;
 if not public.rc_can('invite') then return 'You cannot send staff invitations.'; end if;
 if pos is not null and coalesce(public.rc_position_tier(pos),6) <= public.gov_authority_tier((select auth.uid())) then
  return 'This position is at your level or above, so only the owner can send this invitation.'; end if;
 select string_agg(distinct g.permission, ', ') into missing from public.permission_grants g
  where not g.deny and (g.expires_at is null or g.expires_at > now())
    and ((pos is not null and g.position_id = pos) or (dep is not null and g.department_id = dep))
    and not public.has_permission(g.permission);
 if missing is not null then return 'This position or department carries rights you do not hold yourself ('||missing||'), so only the owner can send this invitation.'; end if;
 return null;
end $$;

-- ---------------------------------------------------------------- invitation (owner, or HR with recruitment.invite)
create or replace function public.rc_invite(cand_ bigint) returns jsonb language plpgsql security definer set search_path='' as $$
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
 insert into public.staff_invites(name,email,phone,department_id,position_id,title,invited_by)
  values (left(c.name,120),c.email,nullif(left(c.phone,40),''),j.department_id,j.position_id,left(j.title,80),auth.uid()) returning * into inv;
 update public.hq_candidates set invite_id=inv.id, updated_at=now() where id=c.id;
 select count(*) into hired from public.hq_candidates where job_id=j.id and stage='hired';
 if hired >= j.openings then update public.hq_jobs set status='closed', updated_at=now() where id=j.id; end if;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (j.id,c.id,'invited',jsonb_build_object('invite',inv.id),auth.uid());
 if not public.is_admin() then
  perform public.gov_log('recruitment.invite','allowed','warning',null,jsonb_build_object('candidate',c.id,'job',j.id,'position',j.position_id,'department',dep,'invite',inv.id),null,null,'Staff invitation for a hired candidate');
  perform public.nc_notify(x.id,'Staff invitation sent: '||c.name,'Sent by '||coalesce((select nullif(name,'') from public.profiles where id=auth.uid()),'HR')||' for '||j.title||'.','Recruitment','recruitment','normal')
   from public.profiles x where x.role='admin';
 end if;
 return jsonb_build_object('invite_id',inv.id,'token',inv.token,'email',inv.email);
end $$;

-- Hiring: unchanged rules; the reminder to send the invitation goes to the owner and to anyone else who may send it.
create or replace function public.rc_stage(cand_ bigint, stage_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage in ('hired','rejected','withdrawn') then raise exception 'This candidate''s application is closed.'; end if;
 if stage_ not in ('screening','interview','offer','hired','rejected','withdrawn') then raise exception 'Choose the next stage.'; end if;
 if stage_ = 'hired' and c.stage <> 'offer' then raise exception 'Make an offer before marking someone hired.'; end if;
 if stage_ in ('rejected','withdrawn') and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why (kept with the record).'; end if;
 update public.hq_candidates set stage=stage_, updated_at=now(), closed_at=case when stage_ in ('hired','rejected','withdrawn') then now() end,
   notes=case when coalesce(btrim(note_),'') <> '' then left(notes||case when notes='' then '' else E'\n' end||'['||stage_||'] '||btrim(note_),2000) else notes end where id=c.id;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'stage_'||stage_,jsonb_build_object('from',c.stage,'note',left(coalesce(note_,''),300)),auth.uid());
 if stage_ = 'hired' and not public.rc_can('invite') then
  perform public.nc_notify(x.id,'Send the staff invitation: '||c.name,'Hired for '||(select title from public.hq_jobs where id=c.job_id)||'. Send it from Recruitment.','Recruitment','recruitment','high')
   from public.profiles x where x.id <> auth.uid() and (x.role='admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'recruitment.invite')));
 end if;
 return c.id;
end $$;

-- ---------------------------------------------------------------- onboarding
create table public.hq_onboarding(
 id bigint generated always as identity primary key,
 candidate_id bigint unique references public.hq_candidates(id) on delete restrict,
 profile_id uuid references public.profiles(id) on delete set null,
 name text not null check (char_length(btrim(name)) between 2 and 120),
 job_title text not null default '' check (char_length(job_title) <= 120),
 start_on date,
 company_email text not null default '' check (company_email = '' or (company_email = lower(btrim(company_email)) and company_email ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' and char_length(company_email) <= 200)),
 note text not null default '' check (char_length(note) <= 2000),
 status text not null default 'open' check (status in ('open','done','cancelled')),
 created_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 closed_at timestamptz, closed_by uuid references public.profiles(id) on delete set null, close_note text not null default '' check (char_length(close_note) <= 500),
 check (candidate_id is not null or profile_id is not null));
create unique index hq_onboarding_one_open_per_person on public.hq_onboarding(profile_id) where status = 'open' and profile_id is not null;

create table public.hq_onboarding_items(
 id bigint generated always as identity primary key,
 onboarding_id bigint not null references public.hq_onboarding(id) on delete cascade,
 key text not null check (key ~ '^[a-z][a-z0-9_]{1,39}$'),
 label text not null check (char_length(btrim(label)) between 2 and 160),
 sort int not null default 100,
 done_at timestamptz, done_by uuid references public.profiles(id) on delete set null,
 value text not null default '' check (char_length(value) <= 200),
 created_at timestamptz not null default now(),
 unique (onboarding_id, key));

alter table public.hq_onboarding enable row level security;
alter table public.hq_onboarding_items enable row level security;
revoke all on public.hq_onboarding, public.hq_onboarding_items from public, anon, authenticated;
revoke all on sequence public.hq_onboarding_id_seq, public.hq_onboarding_items_id_seq from public, anon, authenticated;
create trigger log_hq_onboarding after insert or update or delete on public.hq_onboarding for each row execute function public.log_activity();

-- The person an onboarding is for: set directly, or the account that accepted the candidate's invitation.
create or replace function public.rc_onb_person(o public.hq_onboarding) returns uuid language sql stable security definer set search_path='' as $$
 select coalesce(o.profile_id, (select i.accepted_by from public.hq_candidates c join public.staff_invites i on i.id=c.invite_id where c.id=o.candidate_id and i.status='accepted'))
$$;

-- Creates the checklist (internal; callers check rights).
create or replace function public.rc_onb_create(cand_ bigint, profile_ uuid, name_ text, title_ text, start_on_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare oid_ bigint;
begin
 insert into public.hq_onboarding(candidate_id,profile_id,name,job_title,start_on,created_by)
  values (cand_,profile_,left(btrim(name_),120),left(coalesce(title_,''),120),start_on_,auth.uid()) returning id into oid_;
 insert into public.hq_onboarding_items(onboarding_id,key,label,sort) values
  (oid_,'email','Company email created (enter the address)',40),
  (oid_,'documents','ID and personal documents received',50),
  (oid_,'welcome','First-day welcome and HQ tour',60),
  (oid_,'training','Training assigned in Learning & Skills',70),
  (oid_,'equipment','Phone, laptop or tools handed over',80);
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (cand_,'onboard_started',jsonb_build_object('onboarding',oid_,'profile',profile_),auth.uid());
 return oid_;
end $$;

-- A candidate marked hired gets a checklist straight away.
create or replace function public.rc_onb_on_hire() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.stage = 'hired' and old.stage is distinct from 'hired' and not exists (select 1 from public.hq_onboarding where candidate_id=new.id) then
  perform public.rc_onb_create(new.id, null, new.name, (select title from public.hq_jobs where id=new.job_id), null);
 end if;
 return new;
end $$;
create trigger hq_candidates_onboard after update of stage on public.hq_candidates for each row execute function public.rc_onb_on_hire();

-- When the hire accepts the invitation, the checklist is linked to their new account and HR is told.
create or replace function public.rc_onb_on_join() returns trigger language plpgsql security definer set search_path='' as $$
declare o public.hq_onboarding;
begin
 if new.status = 'accepted' and old.status is distinct from 'accepted' and new.accepted_by is not null then
  for o in select h.* from public.hq_onboarding h join public.hq_candidates c on c.id=h.candidate_id where c.invite_id=new.id and h.status='open' and h.profile_id is null loop
   if not exists (select 1 from public.hq_onboarding x where x.profile_id=new.accepted_by and x.status='open') then
    update public.hq_onboarding set profile_id=new.accepted_by, updated_at=now() where id=o.id;
   end if;
   insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,'onboard_joined',jsonb_build_object('onboarding',o.id),new.accepted_by);
   if o.created_by is not null then perform public.nc_notify(o.created_by,o.name||' joined HQ','Carry on with their onboarding checklist in Recruitment.','Recruitment','recruitment','normal'); end if;
  end loop;
 end if;
 return new;
end $$;
create trigger staff_invites_onboard after update on public.staff_invites for each row execute function public.rc_onb_on_join();

-- Start a checklist by hand: for a hired candidate (idempotent, sets the start date) or for someone already on staff.
create or replace function public.rc_onboard_start(cand_ bigint, profile_ uuid, start_on_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; oid_ bigint; nm text; ttl text;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 if (cand_ is null) = (profile_ is null) then raise exception 'Choose a hired candidate or a member of staff.'; end if;
 if start_on_ is not null and start_on_ < current_date - 365 then raise exception 'Check the start date.'; end if;
 if cand_ is not null then
  select * into c from public.hq_candidates where id=cand_; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
  if c.stage <> 'hired' then raise exception 'Mark the candidate hired first.'; end if;
  select id into oid_ from public.hq_onboarding where candidate_id=c.id;
  if oid_ is null then oid_ := public.rc_onb_create(c.id,null,c.name,(select title from public.hq_jobs where id=c.job_id),start_on_);
  elsif start_on_ is not null then update public.hq_onboarding set start_on=start_on_, updated_at=now() where id=oid_ and status='open'; end if;
  return oid_;
 end if;
 if not public.is_active_staff_profile(profile_) then raise exception 'Choose an active member of staff.'; end if;
 if exists (select 1 from public.profiles where id=profile_ and role='admin') then raise exception 'The owner does not need onboarding.'; end if;
 if exists (select 1 from public.hq_onboarding where profile_id=profile_ and status='open') then raise exception 'This person already has an open onboarding checklist.'; end if;
 select coalesce(nullif(p.name,''),p.email), coalesce(s.title,'') into nm, ttl from public.profiles p left join public.staff s on s.profile_id=p.id where p.id=profile_;
 return public.rc_onb_create(null,profile_,nm,ttl,start_on_);
end $$;

create or replace function public.rc_onboard_save(onb_ bigint, start_on_ date, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_onboarding;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into o from public.hq_onboarding where id=onb_ for update; if not found then raise exception 'Onboarding not found.'; end if;
 if o.status <> 'open' then raise exception 'This onboarding is closed.'; end if;
 if start_on_ is not null and start_on_ < current_date - 365 then raise exception 'Check the start date.'; end if;
 update public.hq_onboarding set start_on=start_on_, note=left(coalesce(note_,''),2000), updated_at=now() where id=o.id;
 return o.id;
end $$;

create or replace function public.rc_onboard_item_add(onb_ bigint, label_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_onboarding; iid bigint; n int;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into o from public.hq_onboarding where id=onb_ for update; if not found then raise exception 'Onboarding not found.'; end if;
 if o.status <> 'open' then raise exception 'This onboarding is closed.'; end if;
 if char_length(btrim(coalesce(label_,''))) not between 2 and 160 then raise exception 'Describe the step (2 to 160 characters).'; end if;
 select count(*) into n from public.hq_onboarding_items where onboarding_id=o.id; if n >= 30 then raise exception 'A checklist holds up to 30 steps.'; end if;
 insert into public.hq_onboarding_items(onboarding_id,key,label,sort) values (o.id,'own_'||(n+1)||'_'||substr(md5(clock_timestamp()::text),1,6),btrim(label_),200+n) returning id into iid;
 return iid;
end $$;

-- Tick or untick a step HR does by hand. The company email step needs the address.
create or replace function public.rc_onboard_tick(item_ bigint, done_ boolean, value_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare it public.hq_onboarding_items; o public.hq_onboarding; em text := lower(btrim(coalesce(value_,'')));
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into it from public.hq_onboarding_items where id=item_ for update; if not found then raise exception 'Step not found.'; end if;
 select * into o from public.hq_onboarding where id=it.onboarding_id for update;
 if o.status <> 'open' then raise exception 'This onboarding is closed.'; end if;
 if done_ is null then raise exception 'Say whether the step is done.'; end if;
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

-- What is still open on a checklist: automatic steps first, then the steps HR ticks.
create or replace function public.rc_onb_open_steps(onb_ bigint) returns text[] language plpgsql stable security definer set search_path='' as $$
declare o public.hq_onboarding; who uuid; out_ text[] := '{}';
begin
 select * into o from public.hq_onboarding where id=onb_; if not found then return out_; end if;
 who := public.rc_onb_person(o);
 if o.candidate_id is not null and not exists (select 1 from public.hq_candidates where id=o.candidate_id and invite_id is not null) and o.profile_id is null then out_ := out_ || 'Staff invitation sent'::text; end if;
 if who is null or not public.is_active_staff_profile(who) then out_ := out_ || 'Joined HQ'::text; end if;
 if who is null or not exists (select 1 from public.employment_contracts k where k.profile_id=who and k.status='active') then out_ := out_ || 'Employment contract active'::text; end if;
 select out_ || coalesce(array_agg(label order by sort, id),'{}') into out_ from public.hq_onboarding_items where onboarding_id=o.id and done_at is null;
 return out_;
end $$;

-- Finish: every step done, or a short reason to finish anyway. Cancel: a reason (for example the hire did not start).
create or replace function public.rc_onboard_close(onb_ bigint, how_ text, why_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_onboarding; open_ text[];
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into o from public.hq_onboarding where id=onb_ for update; if not found then raise exception 'Onboarding not found.'; end if;
 if o.status <> 'open' then raise exception 'This onboarding is already closed.'; end if;
 if how_ not in ('done','cancelled') then raise exception 'Choose finish or cancel.'; end if;
 open_ := public.rc_onb_open_steps(o.id);
 if how_ = 'done' and coalesce(array_length(open_,1),0) > 0 and char_length(btrim(coalesce(why_,''))) < 3 then
  raise exception 'Still open: %. Finish those, or give a short reason to finish anyway.', array_to_string(open_,', '); end if;
 if how_ = 'cancelled' and char_length(btrim(coalesce(why_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
 update public.hq_onboarding set status=how_, closed_at=now(), closed_by=auth.uid(), close_note=left(coalesce(btrim(why_),''),500), updated_at=now() where id=o.id;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,'onboard_'||how_,jsonb_build_object('onboarding',o.id,'open',open_,'why',left(coalesce(why_,''),300)),auth.uid());
 if not public.is_admin() then
  perform public.nc_notify(x.id,case when how_='done' then 'Onboarding finished: ' else 'Onboarding cancelled: ' end||o.name,
    case when coalesce(array_length(open_,1),0) > 0 then 'Left open: '||array_to_string(open_,', ')||'. ' else '' end||coalesce(nullif(btrim(why_),''),''),'Recruitment','recruitment','normal')
   from public.profiles x where x.role='admin';
 end if;
 return o.id;
end $$;

create or replace function public.rc_onboard_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); m boolean := public.rc_can('manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',m,'can_invite',public.is_admin() or public.rc_can('invite'),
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
      'items',(select coalesce(jsonb_agg(jsonb_build_object('id',it.id,'key',it.key,'label',it.label,'done',it.done_at is not null,'done_at',it.done_at,'value',it.value,
          'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=it.done_by)) order by it.sort, it.id),'[]'::jsonb) from public.hq_onboarding_items it where it.onboarding_id=o.id)) x
    from public.hq_onboarding o cross join lateral (select public.rc_onb_person(o) who) w
    where m or w.who = me) s),
  'staff',case when m then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.profiles p where p.role <> 'admin' and public.is_active_staff_profile(p.id)
       and not exists (select 1 from public.hq_onboarding o where o.status='open' and public.rc_onb_person(o)=p.id)) else '[]'::jsonb end);
end $$;

-- My Workspace reminders: scoring (as before); the invitation for whoever may send it; checklists starting within a week.
create or replace function public.ny_recruitment() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Recruitment','kind','do','title','Score the interview: '||c.name,'meta',(select title from public.hq_jobs where id=c.job_id),'since',i.ends_at,'link','recruitment'))
   from public.hq_interview_panel p join public.hq_interviews i on i.id=p.interview_id join public.hq_candidates c on c.id=i.candidate_id
   where p.profile_id=(select auth.uid()) and i.status='scheduled' and i.ends_at < now() and c.purged_at is null
     and not exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id)),'[]'::jsonb)
 || case when public.is_admin() or public.rc_can('invite') then coalesce((select jsonb_agg(jsonb_build_object('app','Recruitment','kind','do','title','Send the staff invitation: '||c.name,'meta','Hired for '||(select title from public.hq_jobs where id=c.job_id),'since',c.closed_at,'link','recruitment'))
   from public.hq_candidates c where c.stage='hired' and c.invite_id is null),'[]'::jsonb) else '[]'::jsonb end
 || case when public.rc_can('manage') then coalesce((select jsonb_agg(jsonb_build_object('app','Recruitment','kind','do','title','Finish onboarding: '||o.name,'meta',
      coalesce('Starts '||to_char(o.start_on,'DD Mon'),'No start date yet')||' · '||coalesce(array_length(public.rc_onb_open_steps(o.id),1),0)||' steps open','since',o.created_at,'link','recruitment:onboarding'))
   from public.hq_onboarding o where o.status='open' and (o.start_on is null or o.start_on <= current_date + 7) and coalesce(array_length(public.rc_onb_open_steps(o.id),1),0) > 0),'[]'::jsonb) else '[]'::jsonb end
$$;

revoke all on function public.rc_position_tier(bigint), public.rc_onb_person(public.hq_onboarding), public.rc_onb_create(bigint,uuid,text,text,date),
  public.rc_onb_on_hire(), public.rc_onb_on_join(), public.rc_onb_open_steps(bigint) from public, anon, authenticated;
revoke all on function public.rc_invite_blocker(bigint,bigint), public.rc_onboard_start(bigint,uuid,date), public.rc_onboard_save(bigint,date,text),
  public.rc_onboard_item_add(bigint,text), public.rc_onboard_tick(bigint,boolean,text), public.rc_onboard_close(bigint,text,text), public.rc_onboard_context() from public, anon;
grant execute on function public.rc_onboard_start(bigint,uuid,date), public.rc_onboard_save(bigint,date,text), public.rc_onboard_item_add(bigint,text),
  public.rc_onboard_tick(bigint,boolean,text), public.rc_onboard_close(bigint,text,text), public.rc_onboard_context() to authenticated;
