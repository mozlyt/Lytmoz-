-- Position routines, 27 Dec 2026: every position's daily routine, and the rights to do it.
-- 1. Routine steps belong to a position (morning, during the day, evening; on chosen weekdays). Each step can open an
--    HQ app and show a live count of what waits there, counted from the same records the apps use.
-- 2. Whoever holds the position sees today's steps first on their workspace (my_routine) and ticks them as they go.
--    Ticks belong to the day (Africa/Accra), so every morning starts fresh, like the Owner's desk.
-- 3. A count shows only to someone who holds the right to that app's work; the steps never change an order, booking,
--    mail or candidate: they count and open the app, and the app checks every action as before.
-- 4. The owner watches the team in Team today (team_today): each person's steps done today and over the last 7 days.
--    The owner (or a trusted admin with the People role in Governance) sees it; staff see only their own.
-- 5. Only the owner, or a position with "structure.manage", writes routines. Core settings stay owner-only as before:
--    nothing here touches AI & Integrations, keys, payments, security or settings.
-- 6. Starter routines and matching rights for six positions: HR Officer, HR Manager, Marketing Officer, Sales
--    Representative, Customer Service Representative and Software Developer. Money, pay, hiring invitations,
--    publishing and sending campaigns stay with the owner.

begin;

create table public.position_routine_steps (
  id bigint generated always as identity primary key,
  position_id bigint not null references public.positions(id) on delete cascade,
  part text not null default 'morning' check (part in ('morning', 'day', 'evening')),
  days smallint[] not null default '{1,2,3,4,5,6}' check (cardinality(days) between 1 and 7 and days <@ '{0,1,2,3,4,5,6}'::smallint[]),
  sort integer not null default 0,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  hint text not null default '' check (char_length(hint) <= 300),
  app text check (app is null or app ~ '^[a-z][a-z0-9_-]{0,30}(:[a-z0-9_-]{1,30})?$'),
  counter text check (counter is null or counter in ('my_tasks','to_review','alerts','learning','inbox','chats','orders','bookings',
                                                     'franchise','consultations','leads_due','candidates','posts','designs')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index position_routine_steps_pos on public.position_routine_steps (position_id, sort);
alter table public.position_routine_steps enable row level security;
revoke all on public.position_routine_steps from anon;
grant select, insert, update, delete on public.position_routine_steps to authenticated;
create policy "staff read routines" on public.position_routine_steps for select to authenticated using ((select public.is_staff()));
create policy "owner writes routines" on public.position_routine_steps for insert to authenticated
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner changes routines" on public.position_routine_steps for update to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')))
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner removes routines" on public.position_routine_steps for delete to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create trigger log_position_routine_steps after insert or delete or update on public.position_routine_steps
  for each row execute function public.log_activity();

create table public.routine_ticks (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  step_id bigint not null references public.position_routine_steps(id) on delete cascade,
  done_at timestamptz not null default now(),
  primary key (profile_id, day, step_id)
);
alter table public.routine_ticks enable row level security;
revoke all on public.routine_ticks from anon, authenticated;

-- The right a count needs. null = the person's own work, which everyone may count.
create or replace function public.routine_counter_right(key text)
 returns text language sql immutable set search_path to '' as $$
 select case key
   when 'inbox' then null            -- counted per address the person is given (see routine_count)
   when 'chats' then 'email.inbox'
   when 'orders' then 'orders.manage'
   when 'bookings' then 'appointments.manage'
   when 'franchise' then 'orders.franchise'
   when 'consultations' then 'consultations.view'
   when 'candidates' then 'recruitment.view'
   when 'posts' then 'content.view'
   when 'designs' then 'design.approve'
   else null end $$;

-- How many things wait for one step. Internal: only the routine functions call it.
create or replace function public.routine_count(key text, who uuid)
 returns integer language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); n bigint := 0;
begin
  case key
    when 'my_tasks' then
      n := (select count(*) from public.work_items where assignee = who and status in ('assigned', 'in_progress', 'returned'))
         + (select count(*) from public.team_tasks where assignee = who and status in ('todo', 'doing'));
    when 'to_review' then n := (select count(*) from public.work_items where reviewer = who and status = 'submitted');
    when 'alerts' then n := (select count(*) from public.hq_notifications where recipient_id = who and read_at is null and archived_at is null);
    when 'learning' then n := (select count(*) from public.learning_enrollments where profile_id = who and status in ('assigned', 'in_progress'));
    when 'inbox' then n := (select count(*) from public.hq_mail_convs v where v.status = 'open'
                              and (public.mail_can('read') or (v.alias_id is not null and public.mail_alias_member(v.alias_id))));
    when 'chats' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                              and (public.bz_part_kind(w.business, w.part)).app_no = 15)
                         + (select count(*) from public.chat_ai_chats a where a.person);
    when 'orders' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                               and (public.bz_part_kind(w.business, w.part)).app_no = 19);
    when 'bookings' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                                 and (public.bz_part_kind(w.business, w.part)).app_no = 13);
    when 'franchise' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is not null);
    when 'consultations' then n := (select count(*) from public.leads where status = 'new');
    when 'leads_due' then n := (select count(*) from public.crm_lead_details c where c.assigned_to = who and c.stage not in ('won', 'lost')
                                  and c.next_action_at is not null and (c.next_action_at at time zone 'Africa/Accra')::date <= d);
    when 'candidates' then n := (select count(*) from public.hq_candidates where closed_at is null and purged_at is null and stage in ('applied', 'screening'));
    when 'posts' then n := (select count(*) from public.social_media_posts where status in ('draft', 'review'));
    when 'designs' then n := (select count(*) from public.design_items where binned_at is null and status = 'submitted');
    else n := 0;
  end case;
  return n::integer;
end $$;
revoke all on function public.routine_count(text, uuid) from public, anon, authenticated;

-- The positions someone holds today.
create or replace function public.routine_positions(who uuid)
 returns setof bigint language sql stable security definer set search_path to '' as $$
 select distinct a.position_id from public.position_assignments a
   join public.positions p on p.id = a.position_id and p.is_active
   join public.staff s on s.profile_id = a.profile_id and s.status = 'active'
  where a.profile_id = who and (a.starts_on is null or a.starts_on <= public.owner_desk_today())
    and (a.ends_on is null or a.ends_on >= public.owner_desk_today()) $$;
revoke all on function public.routine_positions(uuid) from public, anon, authenticated;

-- Today's steps for a set of positions, with counts the viewer may see and the person's ticks.
create or replace function public.routine_build(poss bigint[], who uuid, with_counts boolean)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); dow smallint := extract(dow from public.owner_desk_today())::smallint; steps jsonb;
begin
  -- Someone in two positions sees a step the two routines share (same words, same app) once.
  with due as (
    select distinct on (lower(btrim(s.title)), coalesce(s.app, '')) s.*, p.title as position, p.level
      from public.position_routine_steps s join public.positions p on p.id = s.position_id
     where s.active and s.position_id = any (poss) and dow = any (s.days)
     order by lower(btrim(s.title)), coalesce(s.app, ''), p.level, s.sort, s.id)
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', s.id, 'position_id', s.position_id, 'position', s.position, 'part', s.part, 'title', s.title, 'hint', s.hint, 'app', s.app,
      'counter', s.counter, 'days', to_jsonb(s.days),
      'count', case when not with_counts or s.counter is null then null
                    when public.routine_counter_right(s.counter) is not null and not public.has_permission(public.routine_counter_right(s.counter)) then null
                    else public.routine_count(s.counter, who) end,
      'done', exists (select 1 from public.routine_ticks t where t.profile_id = who and t.day = d and t.step_id = s.id))
      order by case s.part when 'morning' then 0 when 'day' then 1 else 2 end, s.level, s.sort, s.id), '[]'::jsonb)
    into steps from due s;
  return jsonb_build_object('day', d, 'as_of', now(), 'steps', steps,
    'positions', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title) order by p.level, p.id), '[]'::jsonb)
                    from public.positions p where p.id = any (poss)));
end $$;
revoke all on function public.routine_build(bigint[], uuid, boolean) from public, anon, authenticated;

-- The signed-in person's routine for today.
create or replace function public.my_routine()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return public.routine_build(array(select public.routine_positions(me)), me, true);
end $$;

-- Tick or untick one of today's steps. Only a step of a position the person holds, due today.
create or replace function public.routine_tick(step_ bigint, on_ boolean)
 returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); dow smallint := extract(dow from public.owner_desk_today())::smallint;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if not exists (select 1 from public.position_routine_steps s where s.id = step_ and s.active and dow = any (s.days)
                   and s.position_id in (select public.routine_positions(me))) then
    raise exception 'That step is not on your routine today.' using errcode = '22023';
  end if;
  if coalesce(on_, false) then
    insert into public.routine_ticks (profile_id, day, step_id) values (me, d, step_) on conflict do nothing;
  else
    delete from public.routine_ticks where profile_id = me and day = d and step_id = step_;
  end if;
  return coalesce((select jsonb_agg(t.step_id order by t.step_id) from public.routine_ticks t where t.profile_id = me and t.day = d), '[]'::jsonb);
end $$;

-- The owner sees a position's routine as its holder would, without ticks (to check a routine before anyone holds it).
create or replace function public.routine_preview(position_ bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.has_permission('structure.manage')) then raise exception 'Only the owner can preview routines.' using errcode = '42501'; end if;
  return public.routine_build(array[position_], auth.uid(), true);
end $$;

-- Team today: everyone who holds a position with a routine, with today's progress and the last 7 days.
create or replace function public.team_today()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); res jsonb;
begin
  if not (public.is_admin() or public.gov_has_capability('people')) then raise exception 'Only the owner can see Team today.' using errcode = '42501'; end if;
  with people as (
    select s.profile_id who, coalesce(nullif(pr.name, ''), pr.email, 'Staff') as name,
           array(select public.routine_positions(s.profile_id)) poss
      from public.staff s join public.profiles pr on pr.id = s.profile_id where s.status = 'active'),
  days as (select (d - g)::date as on_day from generate_series(0, 6) g),
  due as (
    select distinct on (pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, '')) pe.who, dy.on_day, st.id step_id, st.title, st.part, p.title as position
      from people pe cross join days dy
      join public.position_routine_steps st on st.active and st.position_id = any (pe.poss) and extract(dow from dy.on_day)::smallint = any (st.days)
      join public.positions p on p.id = st.position_id
     order by pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, ''), p.level, st.sort, st.id),
  scored as (
    select du.*, exists (select 1 from public.routine_ticks t where t.profile_id = du.who and t.day = du.on_day and t.step_id = du.step_id) done from due du)
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', pe.who, 'name', pe.name,
      'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id = any (pe.poss)),
      'due', (select count(*) from scored x where x.who = pe.who and x.on_day = d),
      'done', (select count(*) from scored x where x.who = pe.who and x.on_day = d and x.done),
      'open', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title, 'part', x.part) order by case x.part when 'morning' then 0 when 'day' then 1 else 2 end), '[]'::jsonb)
                 from scored x where x.who = pe.who and x.on_day = d and not x.done),
      'last_tick', (select max(t.done_at) from public.routine_ticks t where t.profile_id = pe.who),
      'week', (select coalesce(jsonb_agg(jsonb_build_object('day', dy.on_day,
                 'due', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day),
                 'done', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day and x.done)) order by dy.on_day), '[]'::jsonb) from days dy))
      order by pe.name), '[]'::jsonb)
    into res from people pe where cardinality(pe.poss) > 0;
  return jsonb_build_object('day', d, 'as_of', now(), 'people', res,
    'routines', (select count(distinct position_id) from public.position_routine_steps where active));
end $$;

revoke all on function public.my_routine(), public.routine_tick(bigint, boolean), public.routine_preview(bigint), public.team_today() from public, anon;
grant execute on function public.my_routine(), public.routine_tick(bigint, boolean), public.routine_preview(bigint), public.team_today() to authenticated;
grant execute on function public.routine_counter_right(text) to authenticated;

-- ---------- Starter routines (practice on MOZLYT and Lytmoz's own work until a paying client comes) ----------
create temporary table _r (code text, part text, days smallint[], sort int, title text, hint text, app text, counter text) on commit drop;
insert into _r values
 -- HR Officer
 ('hr_officer','morning','{1,2,3,4,5,6}',1,'Answer hr@ and career@ emails','Answer job questions and staff requests. Tap Take it on each email you answer, so nobody answers twice.','mail:inbox','inbox'),
 ('hr_officer','morning','{1,2,3,4,5,6}',2,'Move new applicants forward','Read each new candidate in Recruitment and move them to interview or reject them with a kind note.','recruitment','candidates'),
 ('hr_officer','day','{1,2,3,4,5,6}',3,'Check attendance','See who is late or missing today and note the reason.','attendance',null),
 ('hr_officer','day','{1,2,3,4,5,6}',4,'Your own training','Spend 20 minutes on a course assigned to you in Learning & Skills.','learning','learning'),
 ('hr_officer','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('hr_officer','evening','{5}',6,'Weekly HR note to the owner','Send the owner three lines in Messages: hiring in progress, attendance problems, training done.','ws:chat',null),
 -- HR Manager
 ('hr_manager','morning','{1,2,3,4,5,6}',1,'Clear your alerts','Read new alerts and answer anything that waits for you.','notifications','alerts'),
 ('hr_manager','morning','{1,2,3,4,5,6}',2,'Check the hiring pipeline','See each open job and its candidates in Recruitment. Plan the next interviews.','recruitment','candidates'),
 ('hr_manager','day','{1,2,3,4,5,6}',3,'Check attendance and leave','Look at today''s attendance and any leave requests waiting.','attendance',null),
 ('hr_manager','day','{1,2,3,4,5,6}',4,'Review your team''s work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('hr_manager','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('hr_manager','morning','{1}',6,'Assign this week''s training','Give each new or struggling person a course in Learning & Skills.','learning',null),
 -- Marketing Officer
 ('marketing_officer','morning','{1,2,3,4,5,6}',1,'Write today''s MOZLYT post','Draft one post in Social Media: a product, a wellness tip or a customer story. The owner presses Post.','socialmedia','posts'),
 ('marketing_officer','morning','{1,2,3,4,5,6}',2,'Make the post''s picture','Make the picture in Design Studio and send it for approval.','design',null),
 ('marketing_officer','day','{1,2,3,4,5,6}',3,'Market Lytmoz itself','Write one post or blog idea that shows what Lytmoz builds, to win web clients.','blog',null),
 ('marketing_officer','evening','{1,2,3,4,5,6}',4,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('marketing_officer','morning','{1}',5,'Plan the week''s posts','Draft five posts for the week, so the owner can approve them in one go.','socialmedia',null),
 ('marketing_officer','day','{5}',6,'Prepare one customer email','Draft one email for MOZLYT customers who agreed to hear from you. The owner sends it.','emailmarketing',null),
 -- Sales Representative
 ('sales_rep','morning','{0,1,2,3,4,5,6}',1,'Confirm new MOZLYT orders','Call or message each buyer, then confirm the order or mark it paid. An order is overdue 4 hours after it arrives.','sl','orders'),
 ('sales_rep','morning','{1,2,3,4,5,6}',2,'Answer new consultations','Contact each new website request the same day.','leads','consultations'),
 ('sales_rep','day','{1,2,3,4,5,6}',3,'Lead follow-ups due','Call or message each lead whose follow-up is due, and note what they said.','leads','leads_due'),
 ('sales_rep','day','{1,2,3,4,5,6}',4,'Franchise stock orders','Confirm or answer stock orders from franchises.','partners:franchises','franchise'),
 ('sales_rep','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('sales_rep','evening','{5}',6,'Weekly sales note to the owner','Send the owner three lines in Messages: orders, new leads, what buyers asked about.','ws:chat',null),
 -- Customer Service Representative
 ('csr','morning','{0,1,2,3,4,5,6}',1,'Answer live chats','Start with chats the AI handed to a person, then the oldest.','mail:chats','chats'),
 ('csr','morning','{1,2,3,4,5,6}',2,'Answer open emails','Tap Take it on each email you answer, so nobody answers twice.','mail:inbox','inbox'),
 ('csr','day','{0,1,2,3,4,5,6}',3,'Confirm bookings','Find a therapist for each booking nobody took. A booking is overdue 1 hour after it arrives.','ap','bookings'),
 ('csr','day','{1,2,3,4,5,6}',4,'Client support messages','Answer Lytmoz clients in Messages.','messages',null),
 ('csr','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 -- Software Developer
 ('developer','morning','{1,2,3,4,5,6}',1,'Check your tasks','Start what is assigned to you, oldest due date first.','ws:work','my_tasks'),
 ('developer','day','{1,2,3,4,5,6}',2,'Build for Lytmoz or a practice site','Until a paying client comes, improve lytmoz.com or build a practice site for MOZLYT in Website Builder.','wb',null),
 ('developer','day','{1,2,3,4,5,6}',3,'Client change requests','Read new change requests and say how long each will take.','requests',null),
 ('developer','day','{1,2,3,4,5,6}',4,'Learn something new','Spend 30 minutes on a course in Learning & Skills.','learning','learning'),
 ('developer','evening','{1,2,3,4,5,6}',5,'Send today''s work for review','Submit finished work with a link in My Tasks, so it can be checked.','ws:work',null),
 ('developer','evening','{5}',6,'Weekly demo note','Send the owner a short note in Messages with links to what you built this week.','ws:chat',null);

insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select p.id, r.part, r.days, r.sort, r.title, r.hint, r.app, r.counter from _r r join public.positions p on p.code = r.code
 where not exists (select 1 from public.position_routine_steps x where x.position_id = p.id);

-- ---------- Matching rights (added to what each position already has; nothing is taken away) ----------
create temporary table _g (code text, perm text) on commit drop;
insert into _g values
 ('hr_officer','recruitment.view'),('hr_officer','recruitment.manage'),('hr_officer','attendance.view'),('hr_officer','learning.view'),
 ('hr_manager','recruitment.view'),('hr_manager','recruitment.manage'),('hr_manager','attendance.view'),('hr_manager','attendance.manage'),
 ('hr_manager','learning.view'),('hr_manager','learning.manage'),
 ('marketing_officer','content.view'),('marketing_officer','content.manage'),('marketing_officer','design.use'),('marketing_officer','blog.view'),
 ('marketing_officer','blog.write'),('marketing_officer','emailmarketing.view'),('marketing_officer','emailmarketing.manage'),
 ('sales_rep','orders.manage'),('sales_rep','orders.franchise'),('sales_rep','partners.view'),('sales_rep','inventory.view'),
 ('csr','email.inbox'),('csr','appointments.manage'),
 ('developer','websites.manage'),('developer','design.use'),('developer','ai.chat'),('developer','ai.generate');

insert into public.permission_grants (permission, position_id, reason)
select g.perm, p.id, 'Needed for the position''s daily routine (27 Dec 2026)'
  from _g g join public.positions p on p.code = g.code join public.org_permissions k on k.key = g.perm
 where not exists (select 1 from public.permission_grants x where x.position_id = p.id and x.permission = g.perm);

commit;
