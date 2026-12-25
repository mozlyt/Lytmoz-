-- Probation reviews (25 Dec 2026). The owner chose this next: every offer letter says "Your supervisor reviews your work at
-- the end, and you are confirmed in writing."
--  1. When a person's HR record has an end of probation (confirmation date, set from the accepted offer or by HR in
--     Employees & Contracts), HQ opens a probation review for their manager (recorded manager, else department head,
--     else the owner), the same rule Appraisals uses.
--  2. A daily reminder tells the manager 14 days before, on the day, and every 7 days after, until it is decided.
--  3. The manager (or HR, or the owner) decides: confirm, extend (total probation at most 6 months from the hire date),
--     or not confirm. A rating, strengths and what to improve are required. Confirming writes a confirmation letter.
--  4. The person reads the result in Appraisals and acknowledges it. "Not confirmed" alerts the owner and HR to follow the
--     leaving steps; it does not end anyone's access by itself.

create table public.hq_probation_reviews(
 id bigint generated always as identity primary key,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 manager_id uuid references public.profiles(id) on delete set null,
 starts_on date not null,
 ends_on date not null check (ends_on >= starts_on),
 status text not null default 'due' check (status in ('due','decided','cancelled')),
 outcome text check (outcome is null or outcome in ('confirm','extend','not_confirmed')),
 rating int check (rating is null or rating between 1 and 5),
 strengths text check (strengths is null or char_length(strengths) <= 3000),
 improve text check (improve is null or char_length(improve) <= 3000),
 comment text check (comment is null or char_length(comment) <= 3000),
 new_end date,
 letter text check (letter is null or char_length(letter) <= 4000),
 decided_by uuid references public.profiles(id) on delete set null,
 decided_at timestamptz,
 ack_at timestamptz,
 ack_comment text check (ack_comment is null or char_length(ack_comment) <= 1000),
 reminded_on date,
 created_at timestamptz not null default now());
create unique index hq_probation_one_due on public.hq_probation_reviews(profile_id) where status='due';
alter table public.hq_probation_reviews enable row level security;
revoke all on public.hq_probation_reviews from public, anon, authenticated;
create trigger log_hq_probation_reviews after insert or update or delete on public.hq_probation_reviews for each row execute function public.log_activity();

-- Opens (or moves) the review when the end of probation is set on the HR record.
create or replace function public.pb_sync() returns trigger language plpgsql security definer set search_path='' as $$
declare r public.hq_probation_reviews;
begin
 if new.confirmation_date is null or new.hire_date is null then
  update public.hq_probation_reviews set status='cancelled' where profile_id=new.profile_id and status='due';
  return new;
 end if;
 if tg_op = 'UPDATE' and new.confirmation_date is not distinct from old.confirmation_date and new.hire_date is not distinct from old.hire_date then return new; end if;
 select * into r from public.hq_probation_reviews where profile_id=new.profile_id and status='due';
 if found then
  update public.hq_probation_reviews set ends_on=new.confirmation_date, starts_on=new.hire_date, reminded_on=null where id=r.id;
 elsif not exists (select 1 from public.hq_probation_reviews x where x.profile_id=new.profile_id and x.status='decided' and x.outcome in ('confirm','not_confirmed')) then
  insert into public.hq_probation_reviews(profile_id,manager_id,starts_on,ends_on) values (new.profile_id, public.apr_manager_for(new.profile_id), new.hire_date, new.confirmation_date);
 end if;
 return new;
exception when others then
 raise warning 'Probation review not opened: %', sqlerrm;
 return new;
end $$;
create trigger employee_records_probation after insert or update of confirmation_date, hire_date on public.employee_records for each row execute function public.pb_sync();

-- Who may decide: the review's manager, HR (appraisals.manage), or the owner; never the person themselves.
create or replace function public.pb_can(r public.hq_probation_reviews) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and auth.uid() <> r.profile_id and (auth.uid() = r.manager_id or public.apr_can())
$$;

create or replace function public.pb_json(r public.hq_probation_reviews, full_ boolean) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',r.id,'profile_id',r.profile_id,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.profile_id),
  'job_title',(select e.job_title from public.employee_records e where e.profile_id=r.profile_id),
  'manager_id',r.manager_id,'manager',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.manager_id),
  'starts_on',r.starts_on,'ends_on',r.ends_on,'status',r.status,'days_left',r.ends_on - current_date,
  'outcome',case when full_ or r.status='decided' then r.outcome end,'rating',case when full_ or r.status='decided' then r.rating end,
  'strengths',case when full_ or r.status='decided' then r.strengths end,'improve',case when full_ or r.status='decided' then r.improve end,
  'comment',case when full_ or r.status='decided' then r.comment end,'new_end',r.new_end,'letter',r.letter,
  'decided_by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.decided_by),'decided_at',r.decided_at,'ack_at',r.ack_at,'ack_comment',r.ack_comment,
  'facts',public.apr_facts(r.profile_id,r.starts_on,least(r.ends_on,current_date)))
$$;

create or replace function public.pb_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); hr boolean := public.apr_can();
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',hr,
  'to_decide',(select coalesce(jsonb_agg(public.pb_json(r,true) order by r.ends_on),'[]'::jsonb) from public.hq_probation_reviews r where r.status='due' and r.profile_id <> me and (r.manager_id=me or hr)),
  'decided',case when hr then (select coalesce(jsonb_agg(public.pb_json(r,true) order by r.decided_at desc),'[]'::jsonb) from (select * from public.hq_probation_reviews where status='decided' order by decided_at desc limit 100) r)
     else (select coalesce(jsonb_agg(public.pb_json(r,true) order by r.decided_at desc),'[]'::jsonb) from public.hq_probation_reviews r where r.status='decided' and r.decided_by=me and r.profile_id <> me) end,
  'mine',(select coalesce(jsonb_agg(public.pb_json(r,false) order by r.id desc),'[]'::jsonb) from public.hq_probation_reviews r where r.profile_id=me and r.status <> 'cancelled'));
end $$;

create or replace function public.pb_decide(review_ bigint, outcome_ text, rating_ int, strengths_ text, improve_ text, comment_ text, extend_months_ int default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.hq_probation_reviews; nm text; jt text; ne date; letter_ text; boss text := (select coalesce(nullif(name,''),email) from public.profiles where id=auth.uid());
 boss_pos text; nid bigint;
begin
 select * into r from public.hq_probation_reviews where id=review_ for update; if not found then raise exception 'Probation review not found.'; end if;
 if not public.pb_can(r) then raise exception 'Only their manager, HR or the owner decides a probation review.' using errcode='42501'; end if;
 if r.status <> 'due' then raise exception 'This probation review is already decided.'; end if;
 if outcome_ not in ('confirm','extend','not_confirmed') then raise exception 'Choose: confirm, extend, or not confirmed.'; end if;
 if rating_ is null or rating_ not between 1 and 5 then raise exception 'Choose a rating from 1 to 5.'; end if;
 if char_length(btrim(coalesce(strengths_,''))) < 10 or char_length(btrim(coalesce(improve_,''))) < 10 then raise exception 'Write their strengths and what to improve (a few sentences each).'; end if;
 if outcome_ = 'not_confirmed' and char_length(btrim(coalesce(comment_,''))) < 20 then raise exception 'Say clearly why they are not confirmed (kept with the record).'; end if;
 if r.ends_on - current_date > 14 then raise exception 'Probation ends on %. Decide in the last 2 weeks.', to_char(r.ends_on,'FMDD Mon YYYY'); end if;
 if outcome_ = 'extend' then
  if coalesce(extend_months_,0) not between 1 and 3 then raise exception 'Extend by 1 to 3 months.'; end if;
  ne := (greatest(r.ends_on, current_date) + make_interval(months => extend_months_))::date;
  if ne > (r.starts_on + interval '6 months')::date then raise exception 'Probation can last at most 6 months from the start date (%). Choose a shorter extension.', to_char((r.starts_on + interval '6 months')::date,'FMDD Mon YYYY'); end if;
  if char_length(btrim(coalesce(comment_,''))) < 10 then raise exception 'Say what they need to show during the extension.'; end if;
 end if;
 select coalesce(nullif(p.name,''),p.email) into nm from public.profiles p where p.id=r.profile_id;
 jt := (select e.job_title from public.employee_records e where e.profile_id=r.profile_id);
 boss_pos := coalesce((select x.title from public.position_assignments a join public.positions x on x.id=a.position_id
   where a.profile_id=auth.uid() and (a.ends_on is null or a.ends_on >= current_date) order by x.level, x.id limit 1), case when public.is_admin() then 'Owner' else 'HR' end);
 if outcome_ = 'confirm' then
  letter_ := concat_ws(E'\n', 'Lytmoz', to_char(current_date,'FMDD FMMonth YYYY'), '', 'Dear ' || nm || ',', '', '## Confirmation of appointment', '',
   'We are pleased to confirm that you have completed your probation' || coalesce(' as ' || jt, '') || ' at Lytmoz. Your appointment is confirmed from ' || to_char(greatest(r.ends_on, r.starts_on),'FMDD FMMonth YYYY') || '.', '',
   'The other terms of your employment stay as set out in your contract.', '', 'Thank you for your work so far. We look forward to the next stage with you.', '',
   'Yours sincerely,', boss, boss_pos || ', for Lytmoz');
 end if;
 update public.hq_probation_reviews set status='decided', outcome=outcome_, rating=rating_, strengths=left(btrim(strengths_),3000), improve=left(btrim(improve_),3000),
   comment=nullif(left(btrim(coalesce(comment_,'')),3000),''), new_end=ne, letter=letter_, decided_by=auth.uid(), decided_at=now() where id=r.id;
 if outcome_ = 'confirm' then
  update public.employee_records set confirmation_date=r.ends_on, updated_at=now() where profile_id=r.profile_id and confirmation_date is distinct from r.ends_on;
 elsif outcome_ = 'extend' then
  insert into public.hq_probation_reviews(profile_id,manager_id,starts_on,ends_on) values (r.profile_id, r.manager_id, r.starts_on, ne) returning id into nid;
  update public.employee_records set confirmation_date=ne, updated_at=now() where profile_id=r.profile_id;
 end if;
 perform public.nc_notify(r.profile_id, case outcome_ when 'confirm' then 'Your appointment is confirmed' when 'extend' then 'Your probation is extended to ' || to_char(ne,'FMDD Mon YYYY') else 'Your probation review is ready' end,
   'Read it in Appraisals and acknowledge it.', 'Appraisals', 'appraisals', 'high');
 if outcome_ = 'not_confirmed' then
  perform public.nc_notify(x.id, nm || ' was not confirmed after probation', 'Follow the leaving steps with HR. Their HQ access stays until someone ends it.', 'Appraisals', 'appraisals', 'high')
   from public.profiles x where x.id <> auth.uid() and (x.role='admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'appraisals.manage')));
 end if;
 return jsonb_build_object('id',r.id,'outcome',outcome_,'new_end',ne,'next_review',nid);
end $$;

create or replace function public.pb_ack(review_ bigint, comment_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_probation_reviews;
begin
 select * into r from public.hq_probation_reviews where id=review_ for update; if not found then raise exception 'Probation review not found.'; end if;
 if r.profile_id <> auth.uid() then raise exception 'Only the person acknowledges their probation review.' using errcode='42501'; end if;
 if r.status <> 'decided' then raise exception 'There is nothing to acknowledge yet.'; end if;
 if r.ack_at is not null then raise exception 'You already acknowledged it.'; end if;
 update public.hq_probation_reviews set ack_at=now(), ack_comment=nullif(left(btrim(coalesce(comment_,'')),1000),'') where id=r.id;
 if r.decided_by is not null then perform public.nc_notify(r.decided_by,'Probation review acknowledged',coalesce(nullif(left(btrim(comment_),200),''),'No comment.'),'Appraisals','appraisals','normal'); end if;
 return r.id;
end $$;

create or replace function public.pb_manager_set(review_ bigint, manager_ uuid) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_probation_reviews;
begin
 if not public.apr_can() then raise exception 'Only HR or the owner changes the reviewer.' using errcode='42501'; end if;
 select * into r from public.hq_probation_reviews where id=review_ for update; if not found then raise exception 'Probation review not found.'; end if;
 if r.status <> 'due' then raise exception 'This probation review is already decided.'; end if;
 if manager_ = r.profile_id or not public.is_active_staff_profile(manager_) then raise exception 'Choose an active staff member other than them.'; end if;
 update public.hq_probation_reviews set manager_id=manager_, reminded_on=null where id=r.id;
 return r.id;
end $$;

-- Daily: 14 days before, on the day, then weekly until decided.
create or replace function public.pb_remind() returns int language plpgsql security definer set search_path='' as $$
declare r public.hq_probation_reviews; n int := 0; nm text; d int;
begin
 for r in select * from public.hq_probation_reviews where status='due' and manager_id is not null loop
  d := r.ends_on - current_date;
  if (d = 14 or d = 0 or (d < 0 and (-d) % 7 = 0)) and r.reminded_on is distinct from current_date then
   select coalesce(nullif(name,''),email) into nm from public.profiles where id=r.profile_id;
   perform public.nc_notify(r.manager_id, 'Probation review: ' || nm,
     case when d > 0 then 'Their probation ends on ' || to_char(r.ends_on,'FMDD Mon YYYY') || '. Write the review in Appraisals.'
          when d = 0 then 'Their probation ends today. Write the review in Appraisals.'
          else 'Their probation ended on ' || to_char(r.ends_on,'FMDD Mon YYYY') || '. The review is still to write in Appraisals.' end,
     'Appraisals', 'appraisals', case when d <= 0 then 'high' else 'normal' end);
   update public.hq_probation_reviews set reminded_on=current_date where id=r.id;
   n := n + 1;
  end if;
 end loop;
 return n;
end $$;

-- Anyone already on staff with an end of probation still to come (or just passed) gets a review now.
insert into public.hq_probation_reviews(profile_id,manager_id,starts_on,ends_on)
 select e.profile_id, public.apr_manager_for(e.profile_id), e.hire_date, e.confirmation_date from public.employee_records e
 where e.hire_date is not null and e.confirmation_date is not null and e.confirmation_date >= current_date - 30 and e.confirmation_date >= e.hire_date
   and not exists (select 1 from public.hq_probation_reviews x where x.profile_id=e.profile_id);

revoke all on function public.pb_sync(), public.pb_can(public.hq_probation_reviews), public.pb_json(public.hq_probation_reviews,boolean), public.pb_remind() from public, anon, authenticated;
revoke all on function public.pb_context(), public.pb_decide(bigint,text,int,text,text,text,int), public.pb_ack(bigint,text), public.pb_manager_set(bigint,uuid) from public, anon;
grant execute on function public.pb_context(), public.pb_decide(bigint,text,int,text,text,text,int), public.pb_ack(bigint,text), public.pb_manager_set(bigint,uuid) to authenticated;

do $$ begin
 if exists (select 1 from pg_extension where extname='pg_cron') then
  perform cron.schedule('probation-remind','30 7 * * *','select public.pb_remind()');
 end if;
end $$;
