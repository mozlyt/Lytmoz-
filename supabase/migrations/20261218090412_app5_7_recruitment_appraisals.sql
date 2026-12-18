-- Wave B, release 2: App 5 Recruitment and App 7 Appraisals (owner approved the Wave B spec, 18 Dec 2026; staff add
-- candidates for now, no public Apply page).
--  * 5: jobs (often for an empty position) and candidates moving through applied → screening → interview → offer →
--    hired, or not hired. Interviews get a free video link and a private Calendar entry for each interviewer, who scores
--    the candidate on a short scorecard. Hiring sends the normal staff invitation (owner only, as now) — Recruitment
--    never creates accounts. Candidates not hired are kept 12 months, then their personal details are removed.
--  * 7: review cycles. Each person writes a self-review; their manager writes a review with goals and a 1–5 rating
--    beside facts (tasks, attendance, courses); the person reads and acknowledges it. Only the person, their manager,
--    HR (appraisals.manage) and the owner see a review.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('recruitment.view','See jobs and candidates',5,'normal'),
 ('recruitment.manage','Run hiring: jobs, candidates, interviews and offers',5,'normal'),
 ('appraisals.manage','Run appraisal cycles and see every review',7,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ======================================================================= App 5
create table public.hq_jobs(
 id bigint generated always as identity primary key,
 title text not null check (char_length(btrim(title)) between 2 and 120),
 department_id bigint references public.departments(id) on delete set null,
 position_id bigint references public.positions(id) on delete set null,
 employment_type text not null default 'permanent' check (employment_type in ('permanent','fixed_term','part_time','temporary','consultancy','internship')),
 location text not null default '' check (char_length(location) <= 120),
 description text not null default '' check (char_length(description) <= 4000),
 openings int not null default 1 check (openings between 1 and 50),
 status text not null default 'open' check (status in ('open','on_hold','closed')),
 closes_on date,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());

create table public.hq_candidates(
 id bigint generated always as identity primary key,
 job_id bigint not null references public.hq_jobs(id) on delete restrict,
 name text not null check (char_length(btrim(name)) between 2 and 120),
 email text not null default '' check (email = '' or (email = lower(btrim(email)) and email ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' and char_length(email) <= 200)),
 phone text not null default '' check (char_length(phone) <= 40),
 source text not null default 'other' check (source in ('referral','walk_in','whatsapp','social','website','agency','other')),
 cv_link text not null default '' check (cv_link = '' or (cv_link ~ '^https://[^[:space:]]+$' and char_length(cv_link) <= 1000)),
 notes text not null default '' check (char_length(notes) <= 2000),
 stage text not null default 'applied' check (stage in ('applied','screening','interview','offer','hired','rejected','withdrawn')),
 invite_id bigint references public.staff_invites(id) on delete set null,
 added_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 closed_at timestamptz, purged_at timestamptz);
create index hq_candidates_job_idx on public.hq_candidates(job_id, stage);

create table public.hq_interviews(
 id bigint generated always as identity primary key,
 candidate_id bigint not null references public.hq_candidates(id) on delete restrict,
 starts_at timestamptz not null, ends_at timestamptz not null,
 video text not null default 'jitsi' check (video in ('jitsi','link','none')),
 meeting_url text not null default '' check (meeting_url = '' or (meeting_url ~ '^https://[^[:space:]]+$' and char_length(meeting_url) <= 1000)),
 location text not null default '' check (char_length(location) <= 240),
 status text not null default 'scheduled' check (status in ('scheduled','done','cancelled')),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check (ends_at > starts_at));

create table public.hq_interview_panel(
 interview_id bigint not null references public.hq_interviews(id) on delete cascade,
 profile_id uuid not null references public.profiles(id),
 calendar_event_id uuid references public.hq_calendar_events(id) on delete set null,
 primary key (interview_id, profile_id));

create table public.hq_scorecards(
 id bigint generated always as identity primary key,
 interview_id bigint not null references public.hq_interviews(id) on delete restrict,
 interviewer uuid not null references public.profiles(id),
 skills int not null check (skills between 1 and 5),
 experience int not null check (experience between 1 and 5),
 attitude int not null check (attitude between 1 and 5),
 communication int not null check (communication between 1 and 5),
 recommendation text not null check (recommendation in ('strong_yes','yes','no','strong_no')),
 comment text not null default '' check (char_length(comment) <= 2000),
 created_at timestamptz not null default now(),
 unique (interview_id, interviewer));

create table public.hq_recruit_events(
 id bigint generated always as identity primary key,
 job_id bigint, candidate_id bigint,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_recruit_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Recruitment history and scorecards cannot be changed.'; end $$;
create trigger hq_recruit_events_immutable before update or delete on public.hq_recruit_events for each row execute function public.hq_recruit_immutable();
create trigger hq_scorecards_immutable before update or delete on public.hq_scorecards for each row execute function public.hq_recruit_immutable();

alter table public.hq_jobs enable row level security;
alter table public.hq_candidates enable row level security;
alter table public.hq_interviews enable row level security;
alter table public.hq_interview_panel enable row level security;
alter table public.hq_scorecards enable row level security;
alter table public.hq_recruit_events enable row level security;
revoke all on public.hq_jobs, public.hq_candidates, public.hq_interviews, public.hq_interview_panel, public.hq_scorecards, public.hq_recruit_events from public, anon, authenticated;
revoke all on sequence public.hq_jobs_id_seq, public.hq_candidates_id_seq, public.hq_interviews_id_seq, public.hq_scorecards_id_seq, public.hq_recruit_events_id_seq from public, anon, authenticated;

create or replace function public.rc_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('recruitment.view') or public.has_permission('recruitment.manage')
  when 'manage' then public.has_permission('recruitment.manage') else false end)
$$;

-- An interviewer may see the candidates they interview.
create or replace function public.rc_on_panel(cand_ bigint) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_interview_panel p join public.hq_interviews i on i.id=p.interview_id where i.candidate_id=cand_ and p.profile_id=(select auth.uid()))
$$;

create or replace function public.rc_job_save(job_id_ bigint, title_ text, department_id_ bigint, position_id_ bigint, employment_type_ text, location_ text, description_ text, openings_ int, status_ text, closes_on_ date)
returns bigint language plpgsql security definer set search_path='' as $$
declare jid bigint; pdep bigint;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 2 and 120 then raise exception 'Name the job.'; end if;
 if status_ not in ('open','on_hold','closed') then raise exception 'Choose the status.'; end if;
 if employment_type_ not in ('permanent','fixed_term','part_time','temporary','consultancy','internship') then raise exception 'Choose the kind of contract.'; end if;
 if position_id_ is not null then
  select department_id into pdep from public.positions where id=position_id_ and is_active;
  if not found then raise exception 'Choose a position that is in use.'; end if;
 end if;
 if job_id_ is null then
  insert into public.hq_jobs(title,department_id,position_id,employment_type,location,description,openings,status,closes_on,created_by)
   values (btrim(title_),coalesce(department_id_,pdep),position_id_,employment_type_,coalesce(btrim(location_),''),coalesce(description_,''),coalesce(openings_,1),status_,closes_on_,auth.uid()) returning id into jid;
  insert into public.hq_recruit_events(job_id,event_type,detail,actor) values (jid,'job_opened',jsonb_build_object('title',btrim(title_)),auth.uid());
 else
  update public.hq_jobs set title=btrim(title_),department_id=coalesce(department_id_,pdep),position_id=position_id_,employment_type=employment_type_,location=coalesce(btrim(location_),''),
    description=coalesce(description_,''),openings=coalesce(openings_,1),status=status_,closes_on=closes_on_,updated_at=now() where id=job_id_ returning id into jid;
  if jid is null then raise exception 'Job not found.'; end if;
  insert into public.hq_recruit_events(job_id,event_type,detail,actor) values (jid,'job_changed',jsonb_build_object('status',status_),auth.uid());
 end if;
 return jid;
end $$;

create or replace function public.rc_candidate_save(cand_id_ bigint, job_id_ bigint, name_ text, email_ text, phone_ text, source_ text, cv_link_ text, notes_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare cid bigint; em text := lower(btrim(coalesce(email_,'')));
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 120 then raise exception 'Enter the candidate''s name.'; end if;
 if em <> '' and em !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' then raise exception 'Check the email address.'; end if;
 if coalesce(btrim(cv_link_),'') <> '' and btrim(cv_link_) !~ '^https://[^[:space:]]+$' then raise exception 'The CV link must start with https://'; end if;
 if source_ not in ('referral','walk_in','whatsapp','social','website','agency','other') then raise exception 'Choose where they came from.'; end if;
 if cand_id_ is null then
  if not exists (select 1 from public.hq_jobs where id=job_id_ and status='open') then raise exception 'Choose an open job.'; end if;
  if em <> '' and exists (select 1 from public.hq_candidates where job_id=job_id_ and email=em and purged_at is null) then raise exception 'This person has already applied for this job.'; end if;
  insert into public.hq_candidates(job_id,name,email,phone,source,cv_link,notes,added_by)
   values (job_id_,btrim(name_),em,coalesce(btrim(phone_),''),source_,coalesce(btrim(cv_link_),''),coalesce(notes_,''),auth.uid()) returning id into cid;
  insert into public.hq_recruit_events(job_id,candidate_id,event_type,actor) values (job_id_,cid,'candidate_added',auth.uid());
 else
  update public.hq_candidates set name=btrim(name_),email=em,phone=coalesce(btrim(phone_),''),source=source_,cv_link=coalesce(btrim(cv_link_),''),notes=coalesce(notes_,''),updated_at=now()
   where id=cand_id_ and purged_at is null returning id into cid;
  if cid is null then raise exception 'Candidate not found.'; end if;
  insert into public.hq_recruit_events(candidate_id,event_type,actor) values (cid,'candidate_changed',auth.uid());
 end if;
 return cid;
end $$;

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
 if stage_ = 'hired' and not public.is_admin() then
  perform public.nc_notify(x.id,'Send the staff invitation: '||c.name,'Hired for '||(select title from public.hq_jobs where id=c.job_id)||'. Only the owner sends invitations.','Recruitment','recruitment','high')
   from public.profiles x where x.role='admin';
 end if;
 return c.id;
end $$;

create or replace function public.rc_interview_add(cand_ bigint, starts_at_ timestamptz, minutes_ int, interviewers_ uuid[], video_ text, meeting_url_ text, location_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; iid bigint; url text; p uuid; ev uuid; jt text;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage in ('hired','rejected','withdrawn') then raise exception 'This candidate''s application is closed.'; end if;
 if starts_at_ is null or starts_at_ < now() - interval '1 day' then raise exception 'Choose when the interview starts.'; end if;
 if coalesce(minutes_,0) not between 10 and 480 then raise exception 'An interview lasts between 10 minutes and 8 hours.'; end if;
 if coalesce(array_length(interviewers_,1),0) not between 1 and 8 then raise exception 'Choose 1 to 8 interviewers.'; end if;
 foreach p in array interviewers_ loop
  if not public.is_active_staff_profile(p) then raise exception 'Interviewers must be active team members.'; end if;
 end loop;
 if video_ not in ('jitsi','link','none') then raise exception 'Choose how people join.'; end if;
 if video_ = 'link' and coalesce(meeting_url_,'') !~ '^https://[^[:space:]]+$' then raise exception 'Paste a meeting link that starts with https://'; end if;
 url := case video_ when 'link' then btrim(meeting_url_) when 'jitsi' then 'https://meet.jit.si/Lytmoz-' || substr(replace(gen_random_uuid()::text,'-',''),1,18) else '' end;
 select title into jt from public.hq_jobs where id=c.job_id;
 insert into public.hq_interviews(candidate_id,starts_at,ends_at,video,meeting_url,location,created_by)
  values (c.id,starts_at_,starts_at_ + make_interval(mins => minutes_),video_,url,coalesce(btrim(location_),''),auth.uid()) returning id into iid;
 foreach p in array (select array_agg(distinct x) from unnest(interviewers_) x) loop
  insert into public.hq_calendar_events(created_by,title,description,starts_at,ends_at,event_type,visibility,location)
   values (p,left('Interview: '||c.name||' ('||jt||')',160),left('Recruitment interview'||case when url<>'' then ' · Join: '||url else '' end||' · score the candidate in Recruitment afterwards.',2000),
     starts_at_,starts_at_ + make_interval(mins => minutes_),'meeting','private',nullif(left(coalesce(btrim(location_),''),300),'')) returning id into ev;
  insert into public.hq_interview_panel(interview_id,profile_id,calendar_event_id) values (iid,p,ev);
  perform public.nc_notify(p,'Interview: '||c.name,jt||' · '||to_char(starts_at_ at time zone 'Africa/Accra','Dy DD Mon, HH24:MI')||' · in your Calendar','Recruitment','recruitment','normal');
 end loop;
 if c.stage in ('applied','screening') then update public.hq_candidates set stage='interview', updated_at=now() where id=c.id; end if;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'interview_set',jsonb_build_object('starts_at',starts_at_,'panel',array_length(interviewers_,1)),auth.uid());
 return iid;
end $$;

create or replace function public.rc_score(interview_ bigint, skills_ int, experience_ int, attitude_ int, communication_ int, recommendation_ text, comment_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare i public.hq_interviews; sid bigint;
begin
 select * into i from public.hq_interviews where id=interview_; if not found then raise exception 'Interview not found.'; end if;
 if not exists (select 1 from public.hq_interview_panel where interview_id=i.id and profile_id=auth.uid()) then raise exception 'Only the interviewers score this interview.' using errcode='42501'; end if;
 if i.status = 'cancelled' then raise exception 'This interview was cancelled.'; end if;
 if i.starts_at > now() then raise exception 'Score the candidate after the interview has started.'; end if;
 if exists (select 1 from public.hq_scorecards where interview_id=i.id and interviewer=auth.uid()) then raise exception 'You have already scored this interview.'; end if;
 if recommendation_ not in ('strong_yes','yes','no','strong_no') then raise exception 'Choose your recommendation.'; end if;
 insert into public.hq_scorecards(interview_id,interviewer,skills,experience,attitude,communication,recommendation,comment)
  values (i.id,auth.uid(),skills_,experience_,attitude_,communication_,recommendation_,coalesce(btrim(comment_),'')) returning id into sid;
 if not exists (select 1 from public.hq_interview_panel p where p.interview_id=i.id and not exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id)) then
  update public.hq_interviews set status='done' where id=i.id;
 end if;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (i.candidate_id,'scored',jsonb_build_object('interview',i.id,'recommendation',recommendation_),auth.uid());
 return sid;
end $$;

create or replace function public.rc_interview_cancel(interview_ bigint, reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare i public.hq_interviews;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into i from public.hq_interviews where id=interview_ for update; if not found then raise exception 'Interview not found.'; end if;
 if i.status <> 'scheduled' then raise exception 'Only a scheduled interview can be cancelled.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
 update public.hq_interviews set status='cancelled' where id=i.id;
 delete from public.hq_calendar_events where id in (select calendar_event_id from public.hq_interview_panel where interview_id=i.id);
 perform public.nc_notify(p.profile_id,'Interview cancelled',btrim(reason_),'Recruitment','recruitment','normal') from public.hq_interview_panel p where p.interview_id=i.id;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (i.candidate_id,'interview_cancelled',jsonb_build_object('reason',btrim(reason_)),auth.uid());
 return i.id;
end $$;

-- Hiring: the owner sends the normal staff invitation for a hired candidate (invitations stay owner-only).
create or replace function public.rc_invite(cand_ bigint) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; j public.hq_jobs; inv public.staff_invites;
begin
 if not public.is_admin() then raise exception 'Only the owner sends staff invitations.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage <> 'hired' then raise exception 'Mark the candidate hired first.'; end if;
 if c.invite_id is not null then raise exception 'An invitation was already sent. Use Send again under Invitations.'; end if;
 if c.email = '' then raise exception 'Add the candidate''s email first.'; end if;
 select * into j from public.hq_jobs where id=c.job_id;
 if j.department_id is null and j.position_id is null then raise exception 'Set the job''s department or position first.'; end if;
 insert into public.staff_invites(name,email,phone,department_id,position_id,title,invited_by)
  values (left(c.name,120),c.email,nullif(left(c.phone,40),''),j.department_id,j.position_id,left(j.title,80),auth.uid()) returning * into inv;
 update public.hq_candidates set invite_id=inv.id, updated_at=now() where id=c.id;
 select count(*) into j.openings from public.hq_candidates where job_id=j.id and stage='hired';
 if j.openings >= (select openings from public.hq_jobs where id=j.id) then update public.hq_jobs set status='closed', updated_at=now() where id=j.id; end if;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (j.id,c.id,'invited',jsonb_build_object('invite',inv.id),auth.uid());
 return jsonb_build_object('invite_id',inv.id,'token',inv.token,'email',inv.email);
end $$;

-- Candidates not hired are kept 12 months after their application closed, then their personal details are removed.
create or replace function public.rc_purge() returns int language plpgsql security definer set search_path='' as $$
declare n int;
begin
 if auth.uid() is not null and not public.is_admin() then raise exception 'Only the owner or the scheduler can do this.' using errcode='42501'; end if;
 update public.hq_candidates set name='Removed after 12 months', email='', phone='', cv_link='', notes='', purged_at=now()
  where stage in ('rejected','withdrawn') and closed_at < now() - interval '365 days' and purged_at is null;
 get diagnostics n = row_count;
 if n > 0 then insert into public.hq_recruit_events(event_type,detail) values ('purged',jsonb_build_object('candidates',n)); end if;
 return n;
end $$;

create or replace function public.rc_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.rc_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_view',v,'can_manage',public.rc_can('manage'),
  'jobs',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'title',j.title,'department_id',j.department_id,'department',(select name from public.departments where id=j.department_id),
      'position_id',j.position_id,'position',(select title from public.positions where id=j.position_id),'employment_type',j.employment_type,'location',j.location,'description',j.description,
      'openings',j.openings,'status',j.status,'closes_on',j.closes_on,'created_at',j.created_at,
      'counts',(select jsonb_object_agg(stage,n) from (select stage,count(*) n from public.hq_candidates where job_id=j.id group by stage) s)) order by (j.status='open') desc, j.created_at desc),'[]'::jsonb) from public.hq_jobs j) else '[]'::jsonb end,
  'candidates',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'job_id',c.job_id,'job',(select title from public.hq_jobs where id=c.job_id),'name',c.name,'email',c.email,'phone',c.phone,
      'source',c.source,'cv_link',c.cv_link,'notes',c.notes,'stage',c.stage,'invited',c.invite_id is not null,'created_at',c.created_at,'updated_at',c.updated_at,'purged',c.purged_at is not null,
      'interviews',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'starts_at',i.starts_at,'ends_at',i.ends_at,'video',i.video,'meeting_url',i.meeting_url,'location',i.location,'status',i.status,
          'panel',(select coalesce(jsonb_agg(jsonb_build_object('id',p.profile_id,'name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.profile_id),
              'scored',exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id))),'[]'::jsonb) from public.hq_interview_panel p where p.interview_id=i.id),
          'scores',case when v then (select coalesce(jsonb_agg(jsonb_build_object('by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=s.interviewer),
              'skills',s.skills,'experience',s.experience,'attitude',s.attitude,'communication',s.communication,'recommendation',s.recommendation,'comment',s.comment)),'[]'::jsonb) from public.hq_scorecards s where s.interview_id=i.id)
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

create or replace function public.ny_recruitment() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Recruitment','kind','do','title','Score the interview: '||c.name,'meta',(select title from public.hq_jobs where id=c.job_id),'since',i.ends_at,'link','recruitment'))
   from public.hq_interview_panel p join public.hq_interviews i on i.id=p.interview_id join public.hq_candidates c on c.id=i.candidate_id
   where p.profile_id=(select auth.uid()) and i.status='scheduled' and i.ends_at < now() and c.purged_at is null
     and not exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id)),'[]'::jsonb)
 || case when public.is_admin() then coalesce((select jsonb_agg(jsonb_build_object('app','Recruitment','kind','do','title','Send the staff invitation: '||c.name,'meta','Hired for '||(select title from public.hq_jobs where id=c.job_id),'since',c.closed_at,'link','recruitment'))
   from public.hq_candidates c where c.stage='hired' and c.invite_id is null),'[]'::jsonb) else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_recruitment',5);

-- ======================================================================= App 7
create table public.hq_review_cycles(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 3 and 80),
 period_start date not null, period_end date not null,
 self_due date not null, manager_due date not null,
 status text not null default 'draft' check (status in ('draft','open','closed')),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check (period_end > period_start), check (manager_due >= self_due));

create table public.hq_reviews(
 id bigint generated always as identity primary key,
 cycle_id bigint not null references public.hq_review_cycles(id) on delete restrict,
 profile_id uuid not null references public.profiles(id),
 manager_id uuid not null references public.profiles(id),
 status text not null default 'self' check (status in ('self','manager','acknowledge','done')),
 self_review jsonb not null default '{}'::jsonb,
 self_at timestamptz,
 manager_review jsonb not null default '{}'::jsonb,
 rating int check (rating is null or rating between 1 and 5),
 manager_at timestamptz,
 ack_comment text not null default '' check (char_length(ack_comment) <= 1000),
 ack_at timestamptz,
 unique (cycle_id, profile_id),
 check (manager_id <> profile_id));

create table public.hq_review_goals(
 id bigint generated always as identity primary key,
 review_id bigint not null references public.hq_reviews(id) on delete cascade,
 goal text not null check (char_length(btrim(goal)) between 3 and 300),
 measure text not null default '' check (char_length(measure) <= 300),
 due_on date,
 created_at timestamptz not null default now());

create table public.hq_appraisal_events(
 id bigint generated always as identity primary key,
 cycle_id bigint, review_id bigint,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_appraisal_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Appraisal history cannot be changed.'; end $$;
create trigger hq_appraisal_events_immutable before update or delete on public.hq_appraisal_events for each row execute function public.hq_appraisal_immutable();

-- A completed review is final.
create or replace function public.hq_reviews_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Reviews are kept.'; end if;
 if old.status = 'done' then raise exception 'A completed review cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_reviews_guard before update or delete on public.hq_reviews for each row execute function public.hq_reviews_guard();

alter table public.hq_review_cycles enable row level security;
alter table public.hq_reviews enable row level security;
alter table public.hq_review_goals enable row level security;
alter table public.hq_appraisal_events enable row level security;
revoke all on public.hq_review_cycles, public.hq_reviews, public.hq_review_goals, public.hq_appraisal_events from public, anon, authenticated;
revoke all on sequence public.hq_review_cycles_id_seq, public.hq_reviews_id_seq, public.hq_review_goals_id_seq, public.hq_appraisal_events_id_seq from public, anon, authenticated;

create or replace function public.apr_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('appraisals.manage'))
$$;

-- Who reviews a person: their recorded manager, else the head of their department, else the owner.
create or replace function public.apr_manager_for(p uuid) returns uuid language sql stable security definer set search_path='' as $$
 select coalesce(
  (select r.manager_profile_id from public.employee_records r where r.profile_id=p and r.manager_profile_id is not null and r.manager_profile_id <> p and public.is_active_staff_profile(r.manager_profile_id)),
  (select d.head from public.department_members m join public.departments d on d.id=m.department_id where m.profile_id=p and d.head is not null and d.head <> p and public.is_active_staff_profile(d.head) order by m.added_at limit 1),
  (select x.id from public.profiles x where x.role='admin' and x.id <> p order by x.created_at limit 1))
$$;

-- Facts beside a review: tasks, attendance and courses in the review period.
create or replace function public.apr_facts(p uuid, f date, t date) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object(
  'tasks_done',(select count(*) from public.work_items w where w.assignee=p and w.status='approved' and w.approved_at::date between f and t),
  'tasks_overdue',(select count(*) from public.work_items w where w.assignee=p and w.due_on between f and t and (w.status in ('assigned','in_progress','returned') or (w.approved_at::date > w.due_on))),
  'days_present',(select count(*) from public.attendance_records a where a.profile_id=p and a.work_date between f and t and a.status in ('present','late')),
  'days_late',(select count(*) from public.attendance_records a where a.profile_id=p and a.work_date between f and t and a.status='late'),
  'days_absent',(select count(*) from public.attendance_records a where a.profile_id=p and a.work_date between f and t and a.status='absent'),
  'courses_done',(select count(*) from public.learning_enrollments e where e.profile_id=p and e.status='completed' and e.completed_at::date between f and t))
$$;

create or replace function public.apr_cycle_save(cycle_id_ bigint, name_ text, period_start_ date, period_end_ date, self_due_ date, manager_due_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare cid bigint;
begin
 if not public.apr_can() then raise exception 'You cannot run appraisals.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 3 and 80 then raise exception 'Name the cycle (for example "First half 2027").'; end if;
 if period_start_ is null or period_end_ is null or period_end_ <= period_start_ then raise exception 'The period must end after it starts.'; end if;
 if self_due_ is null or manager_due_ is null or manager_due_ < self_due_ then raise exception 'Managers'' reviews are due on or after the self-reviews.'; end if;
 if cycle_id_ is null then
  insert into public.hq_review_cycles(name,period_start,period_end,self_due,manager_due,created_by) values (btrim(name_),period_start_,period_end_,self_due_,manager_due_,auth.uid()) returning id into cid;
 else
  update public.hq_review_cycles set name=btrim(name_),period_start=period_start_,period_end=period_end_,self_due=self_due_,manager_due=manager_due_ where id=cycle_id_ and status <> 'closed' returning id into cid;
  if cid is null then raise exception 'Only a cycle that is not closed can be changed.'; end if;
 end if;
 insert into public.hq_appraisal_events(cycle_id,event_type,detail,actor) values (cid,'cycle_saved',jsonb_build_object('name',btrim(name_)),auth.uid());
 return cid;
end $$;

create or replace function public.apr_cycle_open(cycle_id_ bigint) returns int language plpgsql security definer set search_path='' as $$
declare c public.hq_review_cycles; p record; m uuid; n int := 0;
begin
 if not public.apr_can() then raise exception 'You cannot run appraisals.' using errcode='42501'; end if;
 select * into c from public.hq_review_cycles where id=cycle_id_ for update; if not found then raise exception 'Cycle not found.'; end if;
 if c.status <> 'draft' then raise exception 'Only a draft cycle can be opened.'; end if;
 for p in select x.id from public.profiles x where x.role='staff' and public.is_active_staff_profile(x.id) order by x.name loop
  m := public.apr_manager_for(p.id);
  if m is not null then
   insert into public.hq_reviews(cycle_id,profile_id,manager_id) values (c.id,p.id,m);
   perform public.nc_notify(p.id,'Your self-review is open: '||c.name,'Write it by '||to_char(c.self_due,'DD Mon YYYY')||'.','Appraisals','appraisals','normal');
   n := n + 1;
  end if;
 end loop;
 update public.hq_review_cycles set status='open' where id=c.id;
 insert into public.hq_appraisal_events(cycle_id,event_type,detail,actor) values (c.id,'cycle_opened',jsonb_build_object('reviews',n),auth.uid());
 return n;
end $$;

create or replace function public.apr_cycle_close(cycle_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.apr_can() then raise exception 'You cannot run appraisals.' using errcode='42501'; end if;
 update public.hq_review_cycles set status='closed' where id=cycle_id_ and status='open';
 if not found then raise exception 'Only an open cycle can be closed.'; end if;
 insert into public.hq_appraisal_events(cycle_id,event_type,actor) values (cycle_id_,'cycle_closed',auth.uid());
 return cycle_id_;
end $$;

create or replace function public.apr_reviewer_set(review_ bigint, manager_ uuid) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_reviews;
begin
 if not public.apr_can() then raise exception 'You cannot run appraisals.' using errcode='42501'; end if;
 select * into r from public.hq_reviews where id=review_ for update; if not found then raise exception 'Review not found.'; end if;
 if r.status not in ('self','manager') then raise exception 'The reviewer can change only before the manager''s review is written.'; end if;
 if manager_ = r.profile_id then raise exception 'Nobody reviews themselves.'; end if;
 if not (public.is_active_staff_profile(manager_)) then raise exception 'Choose an active team member.'; end if;
 update public.hq_reviews set manager_id=manager_ where id=r.id;
 insert into public.hq_appraisal_events(cycle_id,review_id,event_type,detail,actor) values (r.cycle_id,r.id,'reviewer_changed',jsonb_build_object('from',r.manager_id,'to',manager_),auth.uid());
 if r.status = 'manager' then perform public.nc_notify(manager_,'Review to write','A team member''s self-review is waiting for your review.','Appraisals','appraisals','normal'); end if;
 return r.id;
end $$;

create or replace function public.apr_self_submit(review_ bigint, achievements_ text, challenges_ text, next_goals_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_reviews; c public.hq_review_cycles;
begin
 select * into r from public.hq_reviews where id=review_ for update; if not found then raise exception 'Review not found.'; end if;
 if r.profile_id <> auth.uid() then raise exception 'Only the person writes their own self-review.' using errcode='42501'; end if;
 select * into c from public.hq_review_cycles where id=r.cycle_id;
 if c.status <> 'open' then raise exception 'This review cycle is not open.'; end if;
 if r.status <> 'self' then raise exception 'Your self-review is already sent.'; end if;
 if char_length(btrim(coalesce(achievements_,''))) < 10 then raise exception 'Write what you achieved (a few sentences).'; end if;
 update public.hq_reviews set status='manager', self_at=now(),
   self_review=jsonb_build_object('achievements',left(btrim(achievements_),3000),'challenges',left(coalesce(btrim(challenges_),''),3000),'next_goals',left(coalesce(btrim(next_goals_),''),3000)) where id=r.id;
 perform public.nc_notify(r.manager_id,'Review to write: '||coalesce((select nullif(name,'') from public.profiles where id=r.profile_id),'a team member'),'Their self-review is in. Due '||to_char(c.manager_due,'DD Mon YYYY')||'.','Appraisals','appraisals','normal');
 insert into public.hq_appraisal_events(cycle_id,review_id,event_type,actor) values (r.cycle_id,r.id,'self_submitted',auth.uid());
 return r.id;
end $$;

create or replace function public.apr_manager_submit(review_ bigint, strengths_ text, improve_ text, comment_ text, rating_ int, goals_ jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_reviews; c public.hq_review_cycles; g jsonb; n int := 0;
begin
 select * into r from public.hq_reviews where id=review_ for update; if not found then raise exception 'Review not found.'; end if;
 if r.manager_id <> auth.uid() then raise exception 'Only the reviewer writes this review.' using errcode='42501'; end if;
 select * into c from public.hq_review_cycles where id=r.cycle_id;
 if c.status <> 'open' then raise exception 'This review cycle is not open.'; end if;
 if r.status = 'self' and current_date <= c.self_due then raise exception 'Wait for the self-review (due %).', to_char(c.self_due,'DD Mon'); end if;
 if r.status not in ('self','manager') then raise exception 'This review is already written.'; end if;
 if rating_ is null or rating_ not between 1 and 5 then raise exception 'Choose a rating from 1 to 5.'; end if;
 if char_length(btrim(coalesce(strengths_,''))) < 10 or char_length(btrim(coalesce(improve_,''))) < 10 then raise exception 'Write the strengths and what to improve (a few sentences each).'; end if;
 for g in select * from jsonb_array_elements(coalesce(goals_,'[]'::jsonb)) loop
  if char_length(btrim(coalesce(g->>'goal',''))) >= 3 then
   insert into public.hq_review_goals(review_id,goal,measure,due_on) values (r.id,left(btrim(g->>'goal'),300),left(coalesce(btrim(g->>'measure'),''),300),nullif(g->>'due_on','')::date);
   n := n + 1;
  end if;
 end loop;
 if n = 0 then raise exception 'Set at least one goal for the next period.'; end if;
 update public.hq_reviews set status='acknowledge', manager_at=now(), rating=rating_,
   manager_review=jsonb_build_object('strengths',left(btrim(strengths_),3000),'improve',left(btrim(improve_),3000),'comment',left(coalesce(btrim(comment_),''),3000)) where id=r.id;
 perform public.nc_notify(r.profile_id,'Your review is ready: '||c.name,'Read it and acknowledge it in Appraisals.','Appraisals','appraisals','normal');
 insert into public.hq_appraisal_events(cycle_id,review_id,event_type,detail,actor) values (r.cycle_id,r.id,'manager_submitted',jsonb_build_object('rating',rating_,'goals',n),auth.uid());
 return r.id;
end $$;

create or replace function public.apr_ack(review_ bigint, comment_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_reviews;
begin
 select * into r from public.hq_reviews where id=review_ for update; if not found then raise exception 'Review not found.'; end if;
 if r.profile_id <> auth.uid() then raise exception 'Only the person acknowledges their review.' using errcode='42501'; end if;
 if r.status <> 'acknowledge' then raise exception 'There is nothing to acknowledge yet.'; end if;
 update public.hq_reviews set status='done', ack_at=now(), ack_comment=left(coalesce(btrim(comment_),''),1000) where id=r.id;
 perform public.nc_notify(r.manager_id,'Review acknowledged',coalesce(nullif(left(btrim(comment_),200),''),'No comment.'),'Appraisals','appraisals','normal');
 insert into public.hq_appraisal_events(cycle_id,review_id,event_type,actor) values (r.cycle_id,r.id,'acknowledged',auth.uid());
 return r.id;
end $$;

create or replace function public.apr_review_json(r public.hq_reviews, full_ boolean) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',r.id,'cycle_id',r.cycle_id,'cycle',c.name,'period_start',c.period_start,'period_end',c.period_end,'self_due',c.self_due,'manager_due',c.manager_due,'cycle_status',c.status,
  'profile_id',r.profile_id,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.profile_id),
  'manager_id',r.manager_id,'manager',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.manager_id),
  'status',r.status,'self_review',r.self_review,'self_at',r.self_at,
  'manager_review',case when full_ or r.status in ('acknowledge','done') then r.manager_review else '{}'::jsonb end,
  'rating',case when full_ or r.status in ('acknowledge','done') then r.rating end,'manager_at',r.manager_at,'ack_comment',r.ack_comment,'ack_at',r.ack_at,
  'goals',(select coalesce(jsonb_agg(jsonb_build_object('goal',g.goal,'measure',g.measure,'due_on',g.due_on) order by g.id),'[]'::jsonb) from public.hq_review_goals g where g.review_id=r.id and (full_ or r.status in ('acknowledge','done'))),
  'facts',public.apr_facts(r.profile_id,c.period_start,c.period_end))
 from public.hq_review_cycles c where c.id=r.cycle_id
$$;

create or replace function public.apr_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); hr boolean := public.apr_can();
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_manage',hr,
  'mine',(select coalesce(jsonb_agg(public.apr_review_json(r,false) order by r.id desc),'[]'::jsonb) from public.hq_reviews r where r.profile_id=me),
  'to_review',(select coalesce(jsonb_agg(public.apr_review_json(r,true) order by r.status, r.id),'[]'::jsonb) from public.hq_reviews r join public.hq_review_cycles c on c.id=r.cycle_id where r.manager_id=me and c.status <> 'draft'),
  'cycles',case when hr then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'period_start',c.period_start,'period_end',c.period_end,'self_due',c.self_due,'manager_due',c.manager_due,'status',c.status,
      'counts',(select jsonb_object_agg(status,n) from (select status,count(*) n from public.hq_reviews where cycle_id=c.id group by status) s),
      'avg_rating',(select round(avg(rating),1) from public.hq_reviews where cycle_id=c.id and status in ('acknowledge','done'))) order by c.created_at desc),'[]'::jsonb) from public.hq_review_cycles c) else '[]'::jsonb end,
  'all',case when hr then (select coalesce(jsonb_agg(public.apr_review_json(r,true) order by r.cycle_id desc, r.id),'[]'::jsonb) from (select * from public.hq_reviews order by cycle_id desc, id limit 400) r) else '[]'::jsonb end,
  'staff',case when hr then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb) from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)) else '[]'::jsonb end);
end $$;

create or replace function public.ny_appraisals() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Appraisals','kind','do','title',
     case r.status when 'self' then 'Write your self-review: '||c.name when 'acknowledge' then 'Read and acknowledge your review: '||c.name end,
     'meta',case r.status when 'self' then 'Due '||to_char(c.self_due,'DD Mon') else 'From '||coalesce((select nullif(name,'') from public.profiles where id=r.manager_id),'your manager') end,
     'since',coalesce(r.manager_at,c.created_at),'link','appraisals'))
   from public.hq_reviews r join public.hq_review_cycles c on c.id=r.cycle_id
   where r.profile_id=(select auth.uid()) and c.status='open' and r.status in ('self','acknowledge')),'[]'::jsonb)
 || coalesce((select jsonb_agg(jsonb_build_object('app','Appraisals','kind','do','title','Write the review: '||coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=r.profile_id),''),
     'meta','Due '||to_char(c.manager_due,'DD Mon')||case when r.status='self' then ' · self-review not in yet' else '' end,'since',coalesce(r.self_at,c.created_at),'link','appraisals'))
   from public.hq_reviews r join public.hq_review_cycles c on c.id=r.cycle_id
   where r.manager_id=(select auth.uid()) and c.status='open' and (r.status='manager' or (r.status='self' and current_date > c.self_due))),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_appraisals',7);

-- Monthly removal of personal details of candidates not hired for 12 months.
do $$ begin
 if exists (select 1 from pg_extension where extname='pg_cron') then
  perform cron.schedule('recruitment-purge','23 2 1 * *','select public.rc_purge()');
 end if;
end $$;

-- ======================================================================= access
revoke all on function public.hq_recruit_immutable(), public.rc_can(text), public.rc_on_panel(bigint), public.ny_recruitment(),
  public.hq_appraisal_immutable(), public.hq_reviews_guard(), public.apr_can(), public.apr_manager_for(uuid), public.apr_facts(uuid,date,date),
  public.apr_review_json(public.hq_reviews,boolean), public.ny_appraisals() from public, anon, authenticated;
revoke all on function public.rc_job_save(bigint,text,bigint,bigint,text,text,text,int,text,date), public.rc_candidate_save(bigint,bigint,text,text,text,text,text,text),
  public.rc_stage(bigint,text,text), public.rc_interview_add(bigint,timestamptz,int,uuid[],text,text,text), public.rc_score(bigint,int,int,int,int,text,text),
  public.rc_interview_cancel(bigint,text), public.rc_invite(bigint), public.rc_purge(), public.rc_context(),
  public.apr_cycle_save(bigint,text,date,date,date,date), public.apr_cycle_open(bigint), public.apr_cycle_close(bigint), public.apr_reviewer_set(bigint,uuid),
  public.apr_self_submit(bigint,text,text,text), public.apr_manager_submit(bigint,text,text,text,int,jsonb), public.apr_ack(bigint,text), public.apr_context() from public, anon;
grant execute on function public.rc_job_save(bigint,text,bigint,bigint,text,text,text,int,text,date), public.rc_candidate_save(bigint,bigint,text,text,text,text,text,text),
  public.rc_stage(bigint,text,text), public.rc_interview_add(bigint,timestamptz,int,uuid[],text,text,text), public.rc_score(bigint,int,int,int,int,text,text),
  public.rc_interview_cancel(bigint,text), public.rc_invite(bigint), public.rc_purge(), public.rc_context(),
  public.apr_cycle_save(bigint,text,date,date,date,date), public.apr_cycle_open(bigint), public.apr_cycle_close(bigint), public.apr_reviewer_set(bigint,uuid),
  public.apr_self_submit(bigint,text,text,text), public.apr_manager_submit(bigint,text,text,text,int,jsonb), public.apr_ack(bigint,text), public.apr_context() to authenticated;
