-- Work-address sign-in (24 Dec 2026). New staff sign in to HQ with their company address (kofi@lytmoz.com).
-- 1. The owner picks the work address when inviting. The one-time invitation still goes to the person's own
--    email or WhatsApp, and it names their new address.
-- 2. Accepting creates their HQ account under the work address (never their personal email), and gives them the
--    inbox for that address. Signing in opens that inbox.
-- 3. A forgotten password: the owner makes a new sign-in link in HQ and passes it on (mail-in to the work address
--    can only be read after signing in, so no reset email is sent there).
-- 4. When someone leaves, the owner ends their address: their sign-in stops, their mail and history stay, new mail
--    for that address reaches the owner, and the address can later be given to the next person.

alter table public.staff_invites add column if not exists work_local text
  check (work_local is null or work_local ~ '^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$');
grant select, insert, update (work_local) on public.staff_invites to authenticated;
alter table public.staff add column if not exists work_address_ended text check (work_address_ended is null or char_length(work_address_ended) <= 254);

-- The work address of an invitation, or null.
create or replace function public.invite_work_email(i public.staff_invites)
 returns text language sql stable security definer set search_path to '' as $function$
 select case when i.work_local is null then null else i.work_local || '@' || public.mail_domain() end;
$function$;

-- Invitations: the work address must be free (no one signs in with it, and no current staff member holds its inbox).
create or replace function public.staff_invite_check()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare p public.positions; n integer; w text;
begin
  new.email := lower(trim(new.email));
  new.work_local := nullif(lower(trim(coalesce(new.work_local, ''))), '');
  if new.work_local is not null then
    new.work_local := split_part(new.work_local, '@', 1);
    if new.work_local in ('postmaster','abuse','mailer-daemon','noreply','no-reply','hello','support','info','admin') then
      raise exception '%@% is kept for the company. Choose a personal address, like their first name.', new.work_local, public.mail_domain(); end if;
    w := new.work_local || '@' || public.mail_domain();
    if exists (select 1 from public.profiles pr where lower(pr.email) = w) then
      raise exception '% is already someone''s sign-in. Choose another work address.', w; end if;
    if exists (select 1 from public.hq_mail_aliases a join public.hq_mail_alias_members m on m.alias_id = a.id where a.local_part = new.work_local) then
      raise exception '% already belongs to someone. Choose another work address, or end theirs first.', w; end if;
    if exists (select 1 from public.staff_invites i where i.work_local = new.work_local and i.status = 'pending' and i.expires_at > now() and i.id is distinct from new.id) then
      raise exception '% is already in another open invitation.', w; end if;
  end if;
  if exists (select 1 from public.staff s join public.profiles pr on pr.id = s.profile_id where lower(pr.email) = new.email)
     or exists (select 1 from public.staff_invites i join public.staff s on s.profile_id = i.accepted_by
                where lower(i.email) = new.email and i.status = 'accepted' and s.status = 'active') then
    raise exception '% is already a member of Lytmoz. Change their position from their profile instead.', new.email; end if;
  if exists (select 1 from public.profiles pr where lower(pr.email) = new.email and pr.role = 'admin') then
    raise exception 'That is the owner''s email.'; end if;
  if exists (select 1 from public.staff_invites i where lower(i.email) = new.email and i.status = 'pending' and i.expires_at > now() and i.id is distinct from new.id) then
    raise exception 'That person already has an open invitation. Use Send again in Invitations.'; end if;
  update public.staff_invites set status = 'revoked' where lower(email) = new.email and status = 'pending' and expires_at <= now();
  if new.position_id is not null then
    perform pg_catalog.pg_advisory_xact_lock(721902, (new.position_id % 2147483647)::integer);
    select * into p from public.positions where id = new.position_id;
    if not found or not p.is_active then
      raise exception '% is no longer in use. Choose another position.', coalesce(p.title, 'That position'); end if;
    if public.seat_full(new.position_id) then
      raise exception '% is already filled. Remove the current holder first if this is a replacement.', p.title; end if;
    if p.max_holders is not null then
      select (select count(distinct a.profile_id) from public.position_assignments a
               where a.position_id = p.id and (a.ends_on is null or a.ends_on >= current_date))
           + (select count(*) from public.staff_invites i
               where i.position_id = p.id and i.status = 'pending' and i.expires_at > now() and i.id is distinct from new.id)
        into n;
      if n >= p.max_holders then
        raise exception '% already has an open invitation. Revoke it, or wait until it is accepted or expires.', p.title; end if;
    end if;
  end if;
  return new;
end $function$;

create or replace function public.invite_info(tok text)
 returns json language sql stable security definer set search_path to '' as $function$
  select json_build_object(
    'status', case when i.status = 'pending' and i.expires_at < now() then 'expired' else i.status end,
    'name', i.name, 'email', i.email, 'department', d.name, 'kind', i.kind, 'title', i.title,
    'position', p.title, 'level', p.level,
    'invited_by', (select x.name from public.profiles x where x.id = i.invited_by),
    'work_email', public.invite_work_email(i),
    'has_account', exists (select 1 from public.profiles x where x.email = coalesce(public.invite_work_email(i), i.email)))
  from public.staff_invites i
  left join public.departments d on d.id = i.department_id
  left join public.positions p on p.id = i.position_id
  where i.token = tok and char_length(tok) >= 40;
$function$;

-- Accepting: the account must be the work address when the invitation has one; the person gets its inbox.
create or replace function public.accept_invite_as(tok text, uid uuid)
 returns json language plpgsql security definer set search_path to '' as $function$
declare i public.staff_invites; p public.profiles; w text; aid bigint;
begin
  select * into i from public.staff_invites where token = tok and char_length(tok) >= 40 for update;
  if not found then raise exception 'This invitation link is not valid.'; end if;
  if i.status = 'accepted' then raise exception 'This invitation has already been used.'; end if;
  if i.status = 'revoked' then raise exception 'This invitation was withdrawn. Ask Lytmoz for a new one.'; end if;
  if i.expires_at < now() then raise exception 'This invitation has expired. Ask Lytmoz to send it again.'; end if;
  w := public.invite_work_email(i);
  select * into p from public.profiles where id = uid;
  if not found then raise exception 'Account not found.'; end if;
  if lower(p.email) <> lower(coalesce(w, i.email)) then raise exception 'This invitation is for %. Sign in with that email.', coalesce(w, i.email); end if;
  if p.role = 'admin' then raise exception 'You are already the owner.'; end if;
  if exists (select 1 from public.staff where profile_id = uid) then raise exception 'You are already a member of Lytmoz. Ask the owner to change your position instead.'; end if;
  if i.position_id is not null and not exists (select 1 from public.positions x where x.id = i.position_id and x.is_active) then
    raise exception 'The % position is no longer in use, so this invitation can no longer be used. Ask Lytmoz for a new one.', (select title from public.positions where id = i.position_id); end if;
  if i.position_id is not null and public.seat_full(i.position_id) then
    raise exception 'The % position has already been filled, so this invitation can no longer be used. Ask Lytmoz for a new one.', (select title from public.positions where id = i.position_id); end if;
  if p.role = 'client'
     and not exists (select 1 from public.projects where client_id = uid)
     and not exists (select 1 from public.organization_members where profile_id = uid) then
    update public.profiles set role = 'staff' where id = uid;
  end if;
  if i.phone is not null and coalesce(p.phone, '') = '' then update public.profiles set phone = i.phone where id = uid; end if;
  insert into public.staff (profile_id, title, added_by, mentor, reports_to, responsibilities)
  values (uid, i.title, i.invited_by, i.mentor, i.reports_to, coalesce(i.responsibilities, '{}'));
  if i.department_id is not null then
    insert into public.department_members (department_id, profile_id, kind, role_title, reports_to)
    values (i.department_id, uid, i.kind, i.title, i.reports_to)
    on conflict (department_id, profile_id) do update set kind = excluded.kind, role_title = excluded.role_title, reports_to = excluded.reports_to;
  end if;
  if i.team_id is not null and exists (select 1 from public.teams t where t.id = i.team_id and t.is_active) then
    insert into public.team_members (team_id, profile_id, role_title) values (i.team_id, uid, i.title) on conflict do nothing;
    if i.kind = 'lead' then update public.teams set leader = uid where id = i.team_id and leader is null; end if;
  end if;
  -- Their inbox: the address keeps any mail it already had (for example from the person before them).
  if w is not null then
    insert into public.hq_mail_aliases (local_part, display_name, is_default, created_by)
    values (i.work_local, left(regexp_replace(coalesce(nullif(btrim(p.name), ''), nullif(btrim(i.name), ''), i.work_local), '[<>"\r\n]', '', 'g'), 80), false, i.invited_by)
    on conflict (local_part) do update set updated_at = now()
    returning id into aid;
    update public.hq_mail set alias_id = aid where alias_id is null and split_part(mailbox,'@',1) = i.work_local and split_part(mailbox,'@',2) = public.mail_domain();
    insert into public.hq_mail_alias_members (alias_id, profile_id) values (aid, uid) on conflict do nothing;
  end if;
  perform set_config('lytmoz.accepting_invite', '1', true);
  update public.staff_invites set status = 'accepted', accepted_at = now(), accepted_by = uid where id = i.id;
  perform set_config('lytmoz.accepting_invite', '', true);
  insert into public.member_changes (profile_id, kind, position_id, department_id, note, by)
  values (uid, 'joined', i.position_id, i.department_id, 'Accepted the invitation from ' || coalesce((select name from public.profiles where id = i.invited_by), 'Lytmoz'), i.invited_by);
  return json_build_object('ok', true,
    'department', (select name from public.departments where id = i.department_id),
    'position', (select title from public.positions where id = i.position_id),
    'work_email', w);
end $function$;

-- People who sign in with a work address, for the owner's Email addresses screen.
create or replace function public.mail_work_logins()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
 if not public.is_admin() then raise exception 'Only the owner can see this.' using errcode = '42501'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email), 'address', p.email,
     'phone', p.phone, 'status', s.status,
     'personal_email', (select i.email from public.staff_invites i where i.accepted_by = p.id and i.status = 'accepted' order by i.accepted_at desc limit 1)) order by p.name)
   from public.profiles p join public.staff s on s.profile_id = p.id
   where split_part(lower(p.email),'@',2) = public.mail_domain()), '[]'::jsonb);
end $function$;

-- Called by the staff-access function as the owner: may the owner act on this person's work sign-in?
create or replace function public.staff_access_target(person uuid)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare p public.profiles; s public.staff;
begin
 if not public.is_admin() then raise exception 'Only the owner can do this.' using errcode = '42501'; end if;
 perform public.owner_step_up();
 select * into p from public.profiles where id = person;
 select * into s from public.staff where profile_id = person;
 if p.id is null or s.profile_id is null or p.role = 'admin' then raise exception 'That person is not a member of staff.'; end if;
 if split_part(lower(p.email),'@',2) <> public.mail_domain() then raise exception '% does not sign in with a work address.', coalesce(nullif(p.name,''), 'This person'); end if;
 return jsonb_build_object('id', p.id, 'email', lower(p.email), 'name', coalesce(nullif(p.name,''), p.email), 'phone', p.phone, 'status', s.status);
end $function$;

-- Service role only, after the owner was checked: the person has left. Their sign-in stops (is_staff turns false),
-- their address is freed for the next person, its mail stays and new mail for it reaches the owner.
create or replace function public.staff_address_end(person uuid, by_ uuid, freed_email text)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare p public.profiles; w text; n int;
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
 update public.profiles set email = freed_email where id = person;
 insert into public.member_changes (profile_id, kind, note, by) values (person, 'suspended', left('Left Lytmoz. Work address ' || w || ' ended; its mail stays in HQ.', 300), by_);
 perform public.gov_log('staff.work_address_ended','allowed','warning',person,jsonb_build_object('app_no',69),jsonb_build_object('address',w),null,'Work address ended');
 return jsonb_build_object('address', w, 'inboxes_removed', n);
end $function$;

revoke all on function public.invite_work_email(public.staff_invites), public.mail_work_logins(), public.staff_access_target(uuid), public.staff_address_end(uuid,uuid,text) from public, anon;
grant execute on function public.mail_work_logins(), public.staff_access_target(uuid) to authenticated;
revoke all on function public.staff_address_end(uuid,uuid,text) from authenticated;
grant execute on function public.staff_address_end(uuid,uuid,text) to service_role;
