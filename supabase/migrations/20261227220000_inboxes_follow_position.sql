-- Inboxes follow the position, chats go to customer service, and the Head of Finance can see expenses (27 Dec 2026).
-- 1. A position's starter pack already gives its shared inboxes (positions.pack_addresses) when someone is placed in
--    it. Now each address given that way is marked with the position (hq_mail_alias_members.via_position), and it is
--    taken away again when that person's time in the position ends, unless another position they still hold gives
--    the same address. Addresses the owner ticks by hand in Email & Inbox (via_position null) are never touched.
--    The check runs when an assignment ends or is removed, when a position's starter pack changes, and every morning
--    (for end dates set ahead of time). Nobody's addresses change today: nobody holds an address yet.
-- 2. A chat the AI hands over, with nobody picked in Email & Inbox > Live chats, goes to whoever holds Customer
--    Service Representative (the one with the fewest chats handed over this week), and to the owner only when nobody
--    holds it. A person picked by the owner still comes first.
-- 3. Head of Finance & Administration gets the ordinary "Record expenses" right for the "Check expenses" step.
--    Approving expenses (sensitive) stays with the owner.

begin;

-- ---------- 1. inboxes follow the position ----------
alter table public.hq_mail_alias_members add column if not exists via_position bigint references public.positions(id) on delete set null;
comment on column public.hq_mail_alias_members.via_position is
  'Set when the address came with this position''s starter pack; it ends with the position. Null: ticked by the owner, never removed automatically.';

-- The two places that give a starter pack's inboxes now record the position. Same functions otherwise.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.pk_apply(uuid,bigint,uuid)'::regprocedure);
  n := regexp_replace(d, 'insert into public\.hq_mail_alias_members\(alias_id, profile_id\)\s+select a\.id, person from',
                  'insert into public.hq_mail_alias_members(alias_id, profile_id, via_position) select a.id, person, p.id from');
  if n = d then raise exception 'pk_apply is not as expected; nothing changed'; end if;
  execute n;
  d := pg_get_functiondef('public.pos_pack_inboxes(bigint,boolean)'::regprocedure);
  n := regexp_replace(d, 'insert into public\.hq_mail_alias_members\(alias_id, profile_id\)\s+select a\.id, pa\.profile_id from',
                  'insert into public.hq_mail_alias_members(alias_id, profile_id, via_position) select a.id, pa.profile_id, p.id from');
  if n = d then raise exception 'pos_pack_inboxes is not as expected; nothing changed'; end if;
  execute n;
end $$;

-- Takes away the starter-pack inboxes a person no longer has a position for. Returns how many were taken away.
create or replace function public.pk_inboxes_tidy(person uuid)
 returns integer language plpgsql security definer set search_path to '' as $$
declare n int := 0; gone text;
begin
  with keep as (
    select distinct unnest(p.pack_addresses) alias_id
      from public.position_assignments a join public.positions p on p.id = a.position_id
     where a.profile_id = person and (a.ends_on is null or a.ends_on >= current_date)
       and exists (select 1 from public.staff s where s.profile_id = person and s.status = 'active')),
  del as (
    delete from public.hq_mail_alias_members m
     where m.profile_id = person and m.via_position is not null
       and not exists (select 1 from keep k where k.alias_id = m.alias_id)
    returning m.alias_id)
  select count(*), string_agg(a.local_part || '@' || a.domain, ', ' order by a.local_part) into n, gone
    from del join public.hq_mail_aliases a on a.id = del.alias_id;
  if n > 0 then
    perform public.gov_log('email.pack_inboxes_removed', 'allowed', 'info', person, jsonb_build_object('app_no', 69), null,
      jsonb_build_object('removed', n, 'addresses', gone), 'Shared inboxes ended with the position');
  end if;
  return n;
end $$;
revoke all on function public.pk_inboxes_tidy(uuid) from public, anon, authenticated;

create or replace function public.pk_inboxes_on_assignment()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if tg_op = 'DELETE' then perform public.pk_inboxes_tidy(old.profile_id);
  else
    perform public.pk_inboxes_tidy(new.profile_id);
    if new.profile_id is distinct from old.profile_id then perform public.pk_inboxes_tidy(old.profile_id); end if;
  end if;
  return null;
end $$;
revoke all on function public.pk_inboxes_on_assignment() from public, anon, authenticated;
drop trigger if exists position_assignment_inboxes on public.position_assignments;
create trigger position_assignment_inboxes after update of ends_on, position_id, profile_id or delete on public.position_assignments
  for each row execute function public.pk_inboxes_on_assignment();

-- When the owner takes an address out of a position's starter pack, its holders lose that address (if it came with the pack).
create or replace function public.pk_inboxes_on_pack()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare r record;
begin
  for r in select distinct m.profile_id from public.hq_mail_alias_members m where m.via_position = new.id loop
    perform public.pk_inboxes_tidy(r.profile_id);
  end loop;
  return null;
end $$;
revoke all on function public.pk_inboxes_on_pack() from public, anon, authenticated;
drop trigger if exists position_pack_inboxes on public.positions;
create trigger position_pack_inboxes after update of pack_addresses on public.positions
  for each row when (old.pack_addresses is distinct from new.pack_addresses) execute function public.pk_inboxes_on_pack();

-- Every morning: end dates that were set ahead of time.
create or replace function public.pk_inboxes_daily()
 returns integer language plpgsql security definer set search_path to '' as $$
declare r record; n int := 0;
begin
  for r in select distinct m.profile_id from public.hq_mail_alias_members m where m.via_position is not null loop
    n := n + public.pk_inboxes_tidy(r.profile_id);
  end loop;
  return n;
end $$;
revoke all on function public.pk_inboxes_daily() from public, anon, authenticated;
select cron.unschedule(jobid) from cron.job where jobname = 'inboxes-follow-position';
select cron.schedule('inboxes-follow-position', '5 0 * * *', 'select public.pk_inboxes_daily()');

-- ---------- 2. handed-over chats go to customer service ----------
-- The Customer Service Representative who takes the next handed-over chat: an active holder today, the one with the
-- fewest chats handed to them in the last 7 days. Null when nobody holds the position.
create or replace function public.chat_ai_auto_to()
 returns uuid language sql stable security definer set search_path to '' as $$
  select a.profile_id
    from public.position_assignments a
    join public.positions p on p.id = a.position_id and p.code = 'csr'
    join public.staff s on s.profile_id = a.profile_id and s.status = 'active'
   where (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)
   order by (select count(*) from public.chat_ai_chats c where c.handed_to = a.profile_id and c.handed_at > now() - interval '7 days'),
            a.starts_on nulls first, a.profile_id
   limit 1 $$;
revoke all on function public.chat_ai_auto_to() from public, anon, authenticated;

create or replace function public.chat_ai_done(customer_ uuid, name_ text, asked_ text, answer_ text, handed_ boolean, reason_ text, model_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare s public.chat_ai_settings; n text := nullif(left(btrim(coalesce(name_,'')),120),''); r uuid; who text; to_ uuid;
begin
 select * into s from public.chat_ai_settings where id = 1;
 -- the owner's pick first, then whoever holds Customer Service Representative; nobody means the owner is told
 to_ := case when coalesce(handed_,false) then coalesce(s.hand_to, public.chat_ai_auto_to()) end;
 insert into public.chat_ai_log(customer, name, asked, answer, handed, reason, model)
 values (customer_, n, left(coalesce(asked_,''),1000), left(coalesce(answer_,''),1000), coalesce(handed_,false), left(reason_,300), left(model_,80));
 insert into public.chat_ai_chats(customer) values (customer_) on conflict do nothing;
 update public.chat_ai_chats set name = coalesce(n, name),
   ai_replies = ai_replies + case when nullif(btrim(coalesce(answer_,'')),'') is not null then 1 else 0 end,
   last_ai_at = case when nullif(btrim(coalesce(answer_,'')),'') is not null then now() else last_ai_at end,
   person = person or coalesce(handed_,false),
   handed_at = case when coalesce(handed_,false) then now() else handed_at end,
   handed_to = case when coalesce(handed_,false) then to_ else handed_to end,
   reason = case when coalesce(handed_,false) then left(reason_,300) else reason end
  where customer = customer_;
 if coalesce(handed_,false) then
  who := coalesce(n, 'A customer');
  for r in select to_ where to_ is not null
           union select p.id from public.profiles p where to_ is null and p.role = 'admin' loop
   begin
    perform public.nc_notify(r, left('Live chat needs you: ' || who, 160), left(coalesce(nullif(btrim(reason_),''), 'The assistant passed this chat to you.') || ' Open Email & Inbox, Live chats.', 300), 'Email & Inbox', 'mail', 'high');
   exception when others then raise warning 'chat hand-over alert not sent: %', sqlerrm;
   end;
  end loop;
 end if;
end $function$;

-- Live chats settings also say who gets handed-over chats while the owner has picked nobody.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.chat_ai_context()'::regprocedure);
  n := replace(d, '''hand_to'', s.hand_to, ''hand_to_name'',',
    '''auto_to_name'', (select coalesce(nullif(p.name,''''), split_part(p.email,''@'',1)) from public.profiles p where p.id = public.chat_ai_auto_to()), ''hand_to'', s.hand_to, ''hand_to_name'',');
  if n = d then raise exception 'chat_ai_context is not as expected; nothing changed'; end if;
  execute n;
end $$;

-- ---------- 3. Head of Finance can see expenses ----------
insert into public.permission_grants (permission, position_id, reason)
select 'expenses.record', p.id, 'Needed for the leadership routine: Check expenses (27 Dec 2026)'
  from public.positions p join public.org_permissions k on k.key = 'expenses.record' and k.sensitivity <> 'sensitive'
 where p.code = 'finance_manager'
   and not exists (select 1 from public.permission_grants x where x.position_id = p.id and x.permission = 'expenses.record');

commit;
