-- Leaving steps (25 Dec 2026). Until now HQ only had "End the address" in Email & Inbox, which stops sign-in at once.
-- Now HR records that someone is leaving (reason, the day notice was given, the last day) and HQ keeps a leaving
-- checklist, like onboarding:
--   notice      recorded at the start; HQ shows the legal notice from the Labour Act 2003 (Act 651), section 17:
--               one month for a contract of 3 years or more, two weeks for less, 7 days week to week, or pay in lieu.
--   handover    ticks itself when nothing open is assigned to them in Tasks
--   equipment   ticks itself when they hold no company equipment in Fixed Assets
--   final_pay   HR ticks, with a note (days worked, unused leave, any notice pay)
--   exit_talk   HR ticks, with a note (optional exit interview)
--   certificate ticks itself when HQ writes the certificate of service
--   contract    ticks itself after the last day: their active contract ends on the last day
--   access      ticks itself when their staff access is off (Email & Inbox "End the address", or removed from staff)
-- The person sees their own checklist as "My last days" and can write handover notes. Nothing here ends anyone's
-- access by itself: that stays the owner's step. A daily job reminds HR and the owner 3 days before and on the last day.

create table public.hq_leaving(
 id bigint generated always as identity primary key,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 name text not null check (char_length(btrim(name)) between 2 and 120),
 job_title text not null default '' check (char_length(job_title) <= 120),
 reason text not null check (reason in ('resigned','end_of_contract','not_confirmed','dismissed','redundancy','retired','other')),
 notice_on date not null,
 last_day date not null check (last_day >= notice_on),
 note text not null default '' check (char_length(note) <= 2000),
 handover_note text not null default '' check (char_length(handover_note) <= 4000),
 certificate text check (certificate is null or char_length(certificate) <= 4000),
 status text not null default 'open' check (status in ('open','done','cancelled')),
 reminded_on date,
 created_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 closed_at timestamptz, closed_by uuid references public.profiles(id) on delete set null,
 close_note text not null default '' check (char_length(close_note) <= 500));
create unique index hq_leaving_one_open on public.hq_leaving(profile_id) where status='open';
create table public.hq_leaving_items(
 id bigint generated always as identity primary key,
 leaving_id bigint not null references public.hq_leaving(id) on delete cascade,
 key text not null check (key ~ '^[a-z][a-z0-9_]{1,39}$'),
 label text not null check (char_length(btrim(label)) between 2 and 160),
 sort int not null default 100,
 auto boolean not null default false,
 done_at timestamptz, done_by uuid references public.profiles(id) on delete set null,
 value text not null default '' check (char_length(value) <= 500),
 unique (leaving_id, key));
alter table public.hq_leaving enable row level security;
alter table public.hq_leaving_items enable row level security;
revoke all on public.hq_leaving, public.hq_leaving_items from public, anon, authenticated;
create trigger log_hq_leaving after insert or update or delete on public.hq_leaving for each row execute function public.log_activity();

create or replace function public.lv_hr() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or public.rc_can('manage'))
$$;

-- Legal notice under section 17 of the Labour Act 2003: returns the earliest last day and words for it.
create or replace function public.lv_notice(person uuid, notice_on_ date) returns jsonb language sql stable security definer set search_path='' as $$
 with k as (
  select (select c.pay_frequency from public.employment_contracts c where c.profile_id=person and c.status='active' order by c.starts_on desc limit 1) freq,
         coalesce((select min(c.starts_on) from public.employment_contracts c where c.profile_id=person and c.status in ('active','superseded')),
                  (select e.hire_date from public.employee_records e where e.profile_id=person)) since)
 select case
  when freq='weekly' then jsonb_build_object('words','7 days (week-to-week contract)','earliest',notice_on_ + 7)
  when since is not null and since <= (notice_on_ - interval '3 years')::date then jsonb_build_object('words','one month (contract of 3 years or more)','earliest',(notice_on_ + interval '1 month')::date)
  else jsonb_build_object('words','two weeks (contract of less than 3 years)','earliest',notice_on_ + 14) end
  || jsonb_build_object('since',since) from k
$$;

-- Ticks the steps that tick themselves, and ends the contract after the last day.
create or replace function public.lv_sync(lid bigint) returns void language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving;
begin
 select * into l from public.hq_leaving where id=lid; if not found or l.status <> 'open' then return; end if;
 if l.last_day < current_date then
  update public.employment_contracts set status=case when l.reason='end_of_contract' then 'expired' else 'terminated' end,
    ends_on=least(coalesce(ends_on,l.last_day),l.last_day), updated_at=now()
   where profile_id=l.profile_id and status='active';
 end if;
 update public.hq_leaving_items i set done_at=now(), done_by=null where i.leaving_id=lid and i.done_at is null and i.auto and (
  (i.key='handover' and not exists (select 1 from public.work_items w where w.assignee=l.profile_id and w.status in ('assigned','in_progress','returned','submitted')))
  or (i.key='equipment' and not exists (select 1 from public.hq_fixed_assets a where a.holder=l.profile_id and a.status='active'))
  or (i.key='certificate' and l.certificate is not null)
  or (i.key='contract' and l.last_day < current_date and not exists (select 1 from public.employment_contracts c where c.profile_id=l.profile_id and c.status='active'))
  or (i.key='access' and not exists (select 1 from public.staff s where s.profile_id=l.profile_id and s.status='active')));
 -- something given back to them (a task, equipment) opens the step again
 update public.hq_leaving_items i set done_at=null where i.leaving_id=lid and i.done_at is not null and i.done_by is null and (
  (i.key='handover' and exists (select 1 from public.work_items w where w.assignee=l.profile_id and w.status in ('assigned','in_progress','returned','submitted')))
  or (i.key='equipment' and exists (select 1 from public.hq_fixed_assets a where a.holder=l.profile_id and a.status='active')));
end $$;

create or replace function public.lv_json(l public.hq_leaving, hr boolean) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',l.id,'profile_id',l.profile_id,'name',l.name,'job_title',l.job_title,'reason',l.reason,'notice_on',l.notice_on,'last_day',l.last_day,
  'days_left',l.last_day - current_date,'status',l.status,'handover_note',l.handover_note,'certificate',l.certificate,'created_at',l.created_at,'closed_at',l.closed_at,'close_note',l.close_note,
  'note',case when hr then l.note end,'notice',public.lv_notice(l.profile_id,l.notice_on),
  'work_address',(select case when split_part(lower(p.email),'@',2)=public.mail_domain() then lower(p.email) end from public.profiles p where p.id=l.profile_id),
  'staff_active',exists (select 1 from public.staff s where s.profile_id=l.profile_id and s.status='active'),
  'open_tasks',(select count(*) from public.work_items w where w.assignee=l.profile_id and w.status in ('assigned','in_progress','returned','submitted')),
  'equipment',(select coalesce(jsonb_agg(a.name||' ('||a.reference||')' order by a.name),'[]'::jsonb) from public.hq_fixed_assets a where a.holder=l.profile_id and a.status='active'),
  'items',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'key',i.key,'label',i.label,'auto',i.auto,'done',i.done_at is not null,'done_at',i.done_at,
     'value',case when hr then i.value end,'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=i.done_by)) order by i.sort, i.id),'[]'::jsonb)
    from public.hq_leaving_items i where i.leaving_id=l.id))
$$;

create or replace function public.lv_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); hr boolean := public.lv_hr();
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',hr,'owner',public.is_admin(),
  'leaving',case when hr then (select coalesce(jsonb_agg(public.lv_json(l,true) order by l.status='open' desc, l.last_day desc),'[]'::jsonb)
     from (select * from public.hq_leaving where status='open' or closed_at > now() - interval '120 days' order by id desc limit 100) l) else '[]'::jsonb end,
  'mine',(select coalesce(jsonb_agg(public.lv_json(l,false)),'[]'::jsonb) from public.hq_leaving l where l.profile_id=me and l.status='open'),
  'suggest',case when hr then (select coalesce(jsonb_agg(jsonb_build_object('profile_id',r.profile_id,'name',coalesce(nullif(p.name,''),p.email),'reason','not_confirmed','decided_at',r.decided_at)),'[]'::jsonb)
     from public.hq_probation_reviews r join public.profiles p on p.id=r.profile_id
     where r.status='decided' and r.outcome='not_confirmed' and r.decided_at > now() - interval '60 days'
       and exists (select 1 from public.staff s where s.profile_id=r.profile_id and s.status='active')
       and not exists (select 1 from public.hq_leaving l where l.profile_id=r.profile_id and l.created_at >= r.decided_at)) else '[]'::jsonb end,
  'staff',case when hr then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.staff s join public.profiles p on p.id=s.profile_id where s.status='active' and p.role <> 'admin'
       and not exists (select 1 from public.hq_leaving l where l.profile_id=p.id and l.status='open')) else '[]'::jsonb end);
end $$;

create or replace function public.lv_start(profile_ uuid, reason_ text, notice_on_ date, last_day_ date, note_ text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); p public.profiles; lid bigint; jt text; n jsonb;
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner records that someone is leaving.' using errcode='42501'; end if;
 select * into p from public.profiles where id=profile_;
 if not found or p.role='admin' or not exists (select 1 from public.staff s where s.profile_id=profile_ and s.status='active') then raise exception 'Choose an active member of staff.'; end if;
 if profile_ = me then raise exception 'Someone else records your own leaving.'; end if;
 if reason_ not in ('resigned','end_of_contract','not_confirmed','dismissed','redundancy','retired','other') then raise exception 'Choose why they are leaving.'; end if;
 if notice_on_ is null or last_day_ is null then raise exception 'Give the day notice was given and their last day.'; end if;
 if notice_on_ > current_date then raise exception 'The notice day cannot be in the future.'; end if;
 if last_day_ < notice_on_ then raise exception 'The last day cannot be before the notice day.'; end if;
 if last_day_ > notice_on_ + 365 then raise exception 'The last day must be within a year of the notice.'; end if;
 if exists (select 1 from public.hq_leaving where profile_id=profile_ and status='open') then raise exception 'They already have open leaving steps.'; end if;
 if reason_ = 'dismissed' and char_length(btrim(coalesce(note_,''))) < 20 then raise exception 'Write the reason for the dismissal (kept with the record).'; end if;
 jt := coalesce((select e.job_title from public.employee_records e where e.profile_id=profile_), (select s.title from public.staff s where s.profile_id=profile_), '');
 insert into public.hq_leaving(profile_id,name,job_title,reason,notice_on,last_day,note,created_by)
  values (profile_, left(coalesce(nullif(p.name,''),p.email),120), left(jt,120), reason_, notice_on_, last_day_, left(btrim(coalesce(note_,'')),2000), me) returning id into lid;
 insert into public.hq_leaving_items(leaving_id,key,label,sort,auto,done_at,done_by) values
  (lid,'notice','Notice recorded: reason, notice day and last day',10,false,now(),me),
  (lid,'handover','Work handed over: nothing left assigned to them in Tasks',20,true,null,null),
  (lid,'equipment','Company equipment returned',30,true,null,null),
  (lid,'final_pay','Final pay worked out: days worked, unused leave, any notice pay',40,false,null,null),
  (lid,'exit_talk','Exit interview: why they are leaving, what we can do better',50,false,null,null),
  (lid,'certificate','Certificate of service written',60,true,null,null),
  (lid,'contract','Contract ended on the last day',70,true,null,null),
  (lid,'access','HQ access ended (the owner, on or after the last day)',80,true,null,null);
 update public.hq_probation_reviews set status='cancelled' where profile_id=profile_ and status='due';
 perform public.lv_sync(lid);
 perform public.nc_notify(profile_, 'Your last day is ' || to_char(last_day_,'FMDD Mon YYYY'), 'See your leaving checklist and write your handover notes in Recruitment, under My last days.', 'Recruitment', 'recruitment:leaving', 'high');
 n := public.lv_notice(profile_, notice_on_);
 return jsonb_build_object('id',lid,'notice',n,'short',last_day_ < (n->>'earliest')::date);
end $$;

create or replace function public.lv_tick(item_ bigint, done_ boolean, value_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare i public.hq_leaving_items; l public.hq_leaving;
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner ticks leaving steps.' using errcode='42501'; end if;
 select * into i from public.hq_leaving_items where id=item_ for update; if not found then raise exception 'Step not found.'; end if;
 select * into l from public.hq_leaving where id=i.leaving_id;
 if l.status <> 'open' then raise exception 'These leaving steps are closed.'; end if;
 if l.profile_id = auth.uid() then raise exception 'Someone else ticks your own leaving steps.'; end if;
 if i.key in ('notice','certificate','contract','access') then raise exception 'This step ticks itself.'; end if;
 if done_ and i.key in ('final_pay') and char_length(btrim(coalesce(value_,''))) < 5 then raise exception 'Write what the final pay covers.'; end if;
 update public.hq_leaving_items set done_at=case when done_ then now() end, done_by=case when done_ then auth.uid() end, value=left(btrim(coalesce(value_,'')),500) where id=i.id;
 update public.hq_leaving set updated_at=now() where id=l.id;
 perform public.lv_sync(l.id);
 return i.id;
end $$;

create or replace function public.lv_check(leaving_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner can do this.' using errcode='42501'; end if;
 perform public.lv_sync(leaving_); return leaving_;
end $$;

create or replace function public.lv_handover(leaving_ bigint, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving;
begin
 select * into l from public.hq_leaving where id=leaving_ for update; if not found then raise exception 'Not found.'; end if;
 if l.status <> 'open' then raise exception 'These leaving steps are closed.'; end if;
 if l.profile_id <> auth.uid() and not public.lv_hr() then raise exception 'Only they or HR write the handover notes.' using errcode='42501'; end if;
 update public.hq_leaving set handover_note=left(btrim(coalesce(note_,'')),4000), updated_at=now() where id=l.id;
 return l.id;
end $$;

create or replace function public.lv_certificate(leaving_ bigint) returns text language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving; since date; boss text; boss_pos text; t text;
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner writes the certificate.' using errcode='42501'; end if;
 select * into l from public.hq_leaving where id=leaving_ for update; if not found then raise exception 'Not found.'; end if;
 if l.status = 'cancelled' then raise exception 'These leaving steps were cancelled.'; end if;
 since := (public.lv_notice(l.profile_id,l.notice_on)->>'since')::date;
 boss := (select coalesce(nullif(name,''),email) from public.profiles where id=auth.uid());
 boss_pos := coalesce((select x.title from public.position_assignments a join public.positions x on x.id=a.position_id
   where a.profile_id=auth.uid() and (a.ends_on is null or a.ends_on >= current_date) order by x.level, x.id limit 1), case when public.is_admin() then 'Owner' else 'HR' end);
 t := concat_ws(E'\n', 'Lytmoz', to_char(current_date,'FMDD FMMonth YYYY'), '', '## Certificate of service', '',
  'This is to certify that ' || l.name || ' worked at Lytmoz' || case when l.job_title <> '' then ' as ' || l.job_title else '' end ||
   case when since is not null then ' from ' || to_char(since,'FMDD FMMonth YYYY') else '' end || ' to ' || to_char(l.last_day,'FMDD FMMonth YYYY') || '.', '',
  'We thank them for their work and wish them well.', '', 'Yours faithfully,', boss, boss_pos || ', for Lytmoz');
 update public.hq_leaving set certificate=t, updated_at=now() where id=l.id;
 perform public.lv_sync(l.id);
 return t;
end $$;

create or replace function public.lv_close(leaving_ bigint, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving; left_ int;
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner closes leaving steps.' using errcode='42501'; end if;
 select * into l from public.hq_leaving where id=leaving_ for update; if not found then raise exception 'Not found.'; end if;
 if l.status <> 'open' then raise exception 'These leaving steps are already closed.'; end if;
 perform public.lv_sync(l.id);
 select count(*) into left_ from public.hq_leaving_items where leaving_id=l.id and done_at is null and key <> 'exit_talk';
 if left_ > 0 then raise exception '% step(s) still open. Finish them first.', left_; end if;
 update public.hq_leaving set status='done', closed_at=now(), closed_by=auth.uid(), close_note=left(btrim(coalesce(note_,'')),500), updated_at=now() where id=l.id;
 return l.id;
end $$;

-- They stayed after all (resignation withdrawn): the steps are cancelled. Ending the contract is not undone by itself.
create or replace function public.lv_cancel(leaving_ bigint, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving;
begin
 if not public.lv_hr() then raise exception 'Only HR or the owner cancels leaving steps.' using errcode='42501'; end if;
 select * into l from public.hq_leaving where id=leaving_ for update; if not found then raise exception 'Not found.'; end if;
 if l.status <> 'open' then raise exception 'These leaving steps are already closed.'; end if;
 if char_length(btrim(coalesce(note_,''))) < 5 then raise exception 'Say why (for example: resignation withdrawn).'; end if;
 update public.hq_leaving set status='cancelled', closed_at=now(), closed_by=auth.uid(), close_note=left(btrim(note_),500), updated_at=now() where id=l.id;
 perform public.nc_notify(l.profile_id, 'Your leaving steps were cancelled', left(btrim(note_),200), 'Recruitment', 'recruitment', 'normal');
 return l.id;
end $$;

-- Staff access going off (address ended, or removed from staff) ticks the access step.
create or replace function public.lv_on_staff() returns trigger language plpgsql security definer set search_path='' as $$
declare lid bigint;
begin
 for lid in select id from public.hq_leaving where profile_id=coalesce(new.profile_id,old.profile_id) and status='open' loop perform public.lv_sync(lid); end loop;
 return null;
exception when others then raise warning 'Leaving steps not updated: %', sqlerrm; return null;
end $$;
create trigger staff_leaving_sync after update of status or delete on public.staff for each row execute function public.lv_on_staff();

-- Daily: keeps the steps up to date and reminds HR and the owner 3 days before and on the last day.
create or replace function public.lv_daily() returns int language plpgsql security definer set search_path='' as $$
declare l public.hq_leaving; n int := 0; d int;
begin
 for l in select * from public.hq_leaving where status='open' loop
  perform public.lv_sync(l.id);
  d := l.last_day - current_date;
  if d in (3,0) and l.reminded_on is distinct from current_date then
   perform public.nc_notify(x.id, case when d=0 then 'Last day today: ' || l.name else l.name || ' leaves on ' || to_char(l.last_day,'FMDD Mon') end,
     case when d=0 then 'Collect equipment, settle the final pay, and end their HQ access after work today.' else 'Finish the leaving steps in Recruitment, under Leaving.' end,
     'Recruitment', 'recruitment:leaving', case when d=0 then 'high' else 'normal' end)
    from public.profiles x where x.id <> l.profile_id and (x.role='admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'recruitment.manage')));
   update public.hq_leaving set reminded_on=current_date where id=l.id;
   n := n + 1;
  end if;
 end loop;
 return n;
end $$;

revoke all on function public.lv_notice(uuid,date), public.lv_sync(bigint), public.lv_json(public.hq_leaving,boolean), public.lv_on_staff(), public.lv_daily() from public, anon, authenticated;
revoke all on function public.lv_hr(), public.lv_context(), public.lv_start(uuid,text,date,date,text), public.lv_tick(bigint,boolean,text), public.lv_check(bigint),
  public.lv_handover(bigint,text), public.lv_certificate(bigint), public.lv_close(bigint,text), public.lv_cancel(bigint,text) from public, anon;
grant execute on function public.lv_hr(), public.lv_context(), public.lv_start(uuid,text,date,date,text), public.lv_tick(bigint,boolean,text), public.lv_check(bigint),
  public.lv_handover(bigint,text), public.lv_certificate(bigint), public.lv_close(bigint,text), public.lv_cancel(bigint,text) to authenticated;

do $$ begin
 if exists (select 1 from pg_extension where extname='pg_cron') then
  perform cron.schedule('leaving-daily','45 7 * * *','select public.lv_daily()');
 end if;
end $$;
