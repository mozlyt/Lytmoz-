-- Email & Inbox aliases (23 Dec 2026): the owner adds as many company addresses as they like (hello@, support@, ...).
-- Resend receives every address @ the domain, so an alias costs nothing. Each alias can have its own sender name,
-- one is the default for new mail, and the owner can choose which staff see and answer each alias's mail.
-- Mail keeps the alias it came to (alias_id), so renaming an address keeps its old mail with it.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('email.aliases','Add, rename and remove company email addresses and choose who sees them',69,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_mail_aliases (
  id bigint generated always as identity primary key,
  local_part text not null unique check (local_part ~ '^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$'),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 80 and display_name !~ '[<>"\r\n]'),
  is_default boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index hq_mail_aliases_one_default on public.hq_mail_aliases(is_default) where is_default;
create table public.hq_mail_alias_members (
  alias_id bigint not null references public.hq_mail_aliases(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  primary key (alias_id, profile_id)
);
alter table public.hq_mail add column alias_id bigint references public.hq_mail_aliases(id) on delete set null;
create index hq_mail_alias_idx on public.hq_mail(alias_id, created_at desc);

alter table public.hq_mail_aliases enable row level security;
alter table public.hq_mail_alias_members enable row level security;
revoke all on public.hq_mail_aliases, public.hq_mail_alias_members from anon, authenticated;

-- Start with hello@ as the default, so mail sent before aliases keeps the same address.
insert into public.hq_mail_aliases(local_part, display_name, is_default)
 select coalesce(nullif(split_part(public.mail_addr(public.mail_from()),'@',1),''),'hello'),
        coalesce(nullif(btrim(substring(public.mail_from() from '^(.*)<')),''),'Lytmoz'), true
 on conflict (local_part) do nothing;
update public.hq_mail m set alias_id = a.id from public.hq_mail_aliases a where m.alias_id is null and split_part(m.mailbox,'@',1) = a.local_part;

create or replace function public.mail_domain()
 returns text language sql stable security definer set search_path to '' as $function$
 select coalesce(nullif(split_part(public.mail_addr(coalesce(nullif(btrim((select account_ref from public.integrations where provider='resend')),''),'hello@lytmoz.com')),'@',2),''),'lytmoz.com');
$function$;

-- Which aliases this person may read and send from: everyone's for the owner and people with the inbox right,
-- members' own aliases otherwise, and the default alias for anyone who may send.
create or replace function public.mail_my_aliases()
 returns setof bigint language sql stable security definer set search_path to '' as $function$
 select a.id from public.hq_mail_aliases a
 where public.is_staff() and (public.is_admin() or public.has_permission('email.inbox')
   or exists (select 1 from public.hq_mail_alias_members m where m.alias_id = a.id and m.profile_id = (select auth.uid()))
   or (a.is_default and public.has_permission('email.send')));
$function$;

create or replace function public.mail_can(what text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and (public.is_admin() or case what
   when 'read' then public.has_permission('email.inbox')
   when 'send' then public.has_permission('email.send') or public.has_permission('email.inbox')
     or exists (select 1 from public.hq_mail_alias_members m where m.profile_id = (select auth.uid()))
   when 'member' then exists (select 1 from public.hq_mail_alias_members m where m.profile_id = (select auth.uid()))
   when 'aliases' then public.has_permission('email.aliases')
   else false end);
$function$;

create or replace function public.mail_from()
 returns text language sql stable security definer set search_path to '' as $function$
 select coalesce(
   (select a.display_name || ' <' || a.local_part || '@' || public.mail_domain() || '>' from public.hq_mail_aliases a where a.is_default),
   nullif(btrim((select account_ref from public.integrations where provider='resend')),''), 'Lytmoz <hello@lytmoz.com>');
$function$;

drop policy hq_mail_read on public.hq_mail;
create policy hq_mail_read on public.hq_mail for select to authenticated using (
  public.mail_can('read') or (direction = 'out' and sent_by = (select auth.uid()))
  or (alias_id is not null and exists (select 1 from public.hq_mail_alias_members m where m.alias_id = hq_mail.alias_id and m.profile_id = (select auth.uid()))));

create or replace function public.mail_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); rd boolean := public.mail_can('read'); mb boolean := public.mail_can('member'); sd boolean := public.mail_can('send');
  mg boolean := public.mail_can('aliases'); i public.integrations; st public.hq_mail_state; dom text := public.mail_domain();
begin
 if not (rd or sd or mb or mg) then raise exception 'You cannot use Email & Inbox.' using errcode='42501'; end if;
 select * into i from public.integrations where provider='resend';
 select * into st from public.hq_mail_state where id=1;
 return jsonb_build_object(
  'can', jsonb_build_object('read', rd, 'send', sd, 'member', mb, 'manage', mg, 'owner', coalesce(public.is_admin(),false)),
  'ready', i.secret_id is not null, 'key_status', i.status, 'key_note', i.status_note,
  'from', public.mail_from(), 'domain', dom,
  'receiving', st.receiving, 'last_sync', st.last_sync, 'sync_error', case when rd or mb then st.last_error end,
  'day_limit', 100,
  'sent_today', (select count(*) from public.hq_mail where direction='out' and status in ('sent','sending') and created_at > now()-interval '24 hours'),
  'aliases', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'local', a.local_part, 'address', a.local_part || '@' || dom, 'name', a.display_name, 'is_default', a.is_default,
      'unread', (select count(*) from public.hq_mail m where m.alias_id = a.id and m.direction='in' and not m.is_read and not m.archived),
      'members', case when mg then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email))), '[]'::jsonb) from public.hq_mail_alias_members x join public.profiles p on p.id = x.profile_id where x.alias_id = a.id) end)
      order by a.is_default desc, a.local_part) from public.hq_mail_aliases a where a.id in (select public.mail_my_aliases()) or mg), '[]'::jsonb),
  'other_unread', case when rd then (select count(*) from public.hq_mail where direction='in' and alias_id is null and not is_read and not archived) else 0 end,
  'counts', jsonb_build_object(
    'unread', (select count(*) from public.hq_mail where direction='in' and not is_read and not archived and (rd or alias_id in (select public.mail_my_aliases()))),
    'inbox', (select count(*) from public.hq_mail where direction='in' and not archived and (rd or alias_id in (select public.mail_my_aliases()))),
    'sent', (select count(*) from public.hq_mail where direction='out' and (rd or sent_by=me or alias_id in (select public.mail_my_aliases()))),
    'failed', (select count(*) from public.hq_mail where direction='out' and status='failed' and (rd or sent_by=me) and created_at > now()-interval '7 days')));
end $function$;

create or replace function public.mail_mark(id_ bigint, read_ boolean default null, archived_ boolean default null)
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 update public.hq_mail set is_read = coalesce(read_, is_read), archived = coalesce(archived_, archived)
  where id = id_ and direction = 'in' and (public.mail_can('read') or alias_id in (select public.mail_my_aliases()));
 if not found then raise exception 'That email is not in your inbox.'; end if;
end $function$;

-- Staff the owner can give an alias to.
create or replace function public.mail_staff()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email)) order by coalesce(nullif(p.name,''), p.email))
   from public.profiles p where p.role in ('admin','staff')), '[]'::jsonb);
end $function$;

create or replace function public.mail_alias_save(id_ bigint, local_ text, name_ text, default_ boolean, members_ uuid[])
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare l text := lower(btrim(coalesce(local_,''))); n text := btrim(coalesce(name_,'')); rid bigint; old public.hq_mail_aliases; who uuid;
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 l := split_part(l, '@', 1);
 if l !~ '^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$' then raise exception 'Use letters, numbers, dots, dashes or underscores, like support or sales.team.'; end if;
 if l in ('postmaster','abuse','mailer-daemon','noreply','no-reply') then raise exception '% is kept for email systems. Choose another name.', l; end if;
 if char_length(n) not between 1 and 80 or n ~ '[<>"\r\n]' then raise exception 'Give the sender name, like Lytmoz Support.'; end if;
 if cardinality(coalesce(members_,'{}')) > 50 then raise exception 'Choose up to 50 people.'; end if;
 foreach who in array coalesce(members_,'{}') loop
  if not exists (select 1 from public.profiles p where p.id = who and p.role in ('admin','staff')) then raise exception 'Only staff can be given an address.'; end if;
 end loop;
 if id_ is null then
  if (select count(*) from public.hq_mail_aliases) >= 100 then raise exception 'HQ can hold up to 100 addresses.'; end if;
  if exists (select 1 from public.hq_mail_aliases where local_part = l) then raise exception '%@% already exists.', l, public.mail_domain(); end if;
  if coalesce(default_,false) then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  insert into public.hq_mail_aliases(local_part, display_name, is_default, created_by) values (l, n, coalesce(default_,false) or not exists (select 1 from public.hq_mail_aliases), auth.uid()) returning id into rid;
  -- Earlier mail to this address, which came in before it was an alias, joins it.
  update public.hq_mail set alias_id = rid where alias_id is null and split_part(mailbox,'@',1) = l and split_part(mailbox,'@',2) = public.mail_domain();
 else
  select * into old from public.hq_mail_aliases where id = id_ for update;
  if not found then raise exception 'That address no longer exists.'; end if;
  if exists (select 1 from public.hq_mail_aliases where local_part = l and id <> id_) then raise exception '%@% already exists.', l, public.mail_domain(); end if;
  if coalesce(default_,false) and not old.is_default then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  if old.is_default and not coalesce(default_,false) then raise exception 'Make another address the default first.'; end if;
  update public.hq_mail_aliases set local_part = l, display_name = n, is_default = coalesce(default_,false), updated_at = now() where id = id_;
  rid := id_;
 end if;
 delete from public.hq_mail_alias_members where alias_id = rid and not (profile_id = any(coalesce(members_,'{}')));
 insert into public.hq_mail_alias_members(alias_id, profile_id) select rid, x from unnest(coalesce(members_,'{}')) x on conflict do nothing;
 perform public.gov_log('email.alias_saved','allowed','info',null,jsonb_build_object('app_no',69,'alias_id',rid),
   case when old.id is null then null else jsonb_build_object('address',old.local_part,'name',old.display_name) end,
   jsonb_build_object('address',l,'name',n,'default',coalesce(default_,false),'members',cardinality(coalesce(members_,'{}'))), l || '@' || public.mail_domain());
 return rid;
end $function$;

create or replace function public.mail_alias_remove(id_ bigint)
 returns void language plpgsql security definer set search_path to '' as $function$
declare a public.hq_mail_aliases;
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 select * into a from public.hq_mail_aliases where id = id_ for update;
 if not found then raise exception 'That address no longer exists.'; end if;
 if a.is_default then raise exception 'Make another address the default before removing this one.'; end if;
 delete from public.hq_mail_aliases where id = id_;
 perform public.gov_log('email.alias_removed','allowed','info',null,jsonb_build_object('app_no',69,'alias_id',id_),jsonb_build_object('address',a.local_part),null,a.local_part || '@' || public.mail_domain());
end $function$;

drop function public.mail_new(text[], text[], text, text, bigint);
create or replace function public.mail_new(to_ text[], cc_ text[], subject_ text, body_ text, reply_to_id_ bigint default null, from_alias_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); orig public.hq_mail; al public.hq_mail_aliases; dom text := public.mail_domain(); f text; box text; t text; rid bigint;
  tos text[] := '{}'; ccs text[] := '{}'; mid text; aid bigint := from_alias_;
begin
 if not public.mail_can('send') then raise exception 'You cannot send email from HQ.' using errcode='42501'; end if;
 if not exists (select 1 from public.integrations where provider='resend' and secret_id is not null) then raise exception 'Email is not connected yet. The owner adds the Resend key in Settings, AI & Integrations.'; end if;
 update public.hq_mail set status='failed', error='It stopped before it was sent. Send it again.' where direction='out' and status='sending' and created_at < now()-interval '10 minutes';
 if (select count(*) from public.hq_mail where direction='out' and status in ('sent','sending') and created_at > now()-interval '24 hours') >= 100 then
  raise exception 'HQ has sent 100 emails in the last 24 hours, the most the free Resend plan allows. Try again later.'; end if;
 foreach t in array coalesce(to_,'{}') loop t := public.mail_addr(t); if t <> '' then tos := tos || t; end if; end loop;
 foreach t in array coalesce(cc_,'{}') loop t := public.mail_addr(t); if t <> '' then ccs := ccs || t; end if; end loop;
 if cardinality(tos) = 0 then raise exception 'Add who it goes to.'; end if;
 if cardinality(tos) + cardinality(ccs) > 20 then raise exception 'Send to 20 people or fewer at a time.'; end if;
 foreach t in array tos || ccs loop
  if char_length(t) > 254 or t !~* '^[^@[:space:]<>,;]+@[^@[:space:]<>,;]+\.[a-z]{2,}$' then raise exception 'Check this address: %', t; end if;
 end loop;
 if char_length(btrim(coalesce(subject_,''))) not between 1 and 300 then raise exception 'Add a subject.'; end if;
 if char_length(btrim(coalesce(body_,''))) < 1 or char_length(body_) > 100000 then raise exception 'Write the message.'; end if;
 if reply_to_id_ is not null then
  select * into orig from public.hq_mail where id = reply_to_id_ and direction = 'in' and (public.mail_can('read') or alias_id in (select public.mail_my_aliases()));
  if not found then raise exception 'That email is not in your inbox.'; end if;
  mid := orig.message_id;
  if aid is null then aid := orig.alias_id; end if;
  update public.hq_mail set is_read = true where id = orig.id;
 end if;
 if aid is null then select id into aid from public.hq_mail_aliases where is_default; end if;
 if aid is not null then
  if aid not in (select public.mail_my_aliases()) then raise exception 'You cannot send from that address.' using errcode='42501'; end if;
  select * into al from public.hq_mail_aliases where id = aid;
  if not found then raise exception 'That address no longer exists.'; end if;
  box := al.local_part || '@' || dom; f := al.display_name || ' <' || box || '>';
 elsif orig.id is not null and split_part(orig.mailbox,'@',2) = dom then
  box := orig.mailbox; f := 'Lytmoz <' || box || '>';
 else
  f := public.mail_from(); box := public.mail_addr(f);
 end if;
 insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, in_reply_to, status, sent_by, client_id, alias_id)
  values ('out', box, box, nullif(btrim(substring(f from '^(.*)<')),''), tos, ccs, btrim(subject_), body_, reply_to_id_, 'sending', me,
   (select p.id from public.profiles p where p.role='client' and lower(p.email) = tos[1] limit 1), aid)
  returning id into rid;
 return jsonb_build_object('id', rid, 'from', f, 'to', to_jsonb(tos), 'cc', to_jsonb(ccs), 'subject', btrim(subject_), 'text', body_, 'in_reply_to', mid);
end $function$;

-- New mail joins the alias it was sent to; mail to an address that is not an alias shows under Other addresses.
create or replace function public.mail_alias_fill()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.alias_id is null and new.direction = 'in' then
  select a.id into new.alias_id from public.hq_mail_aliases a, unnest(new.to_addrs || new.cc_addrs || array[new.mailbox]) t
   where split_part(t,'@',2) = public.mail_domain() and split_part(t,'@',1) = a.local_part limit 1;
  if new.alias_id is not null then
   select a.local_part || '@' || public.mail_domain() into new.mailbox from public.hq_mail_aliases a where a.id = new.alias_id;
  end if;
 end if;
 return new;
end $function$;
create trigger hq_mail_alias_fill before insert on public.hq_mail for each row execute function public.mail_alias_fill();

revoke all on function public.mail_domain(), public.mail_my_aliases(), public.mail_staff(), public.mail_alias_save(bigint,text,text,boolean,uuid[]),
  public.mail_alias_remove(bigint), public.mail_new(text[],text[],text,text,bigint,bigint), public.mail_alias_fill() from public, anon;
grant execute on function public.mail_domain(), public.mail_my_aliases(), public.mail_staff(), public.mail_alias_save(bigint,text,text,boolean,uuid[]),
  public.mail_alias_remove(bigint), public.mail_new(text[],text[],text,text,bigint,bigint) to authenticated;
