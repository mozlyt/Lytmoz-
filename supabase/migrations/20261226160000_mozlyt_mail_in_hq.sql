-- MOZLYT's email in HQ's Email & Inbox (26 Dec 2026).
-- HQ's inbox now holds more than one company domain: lytmoz.com (the main one) and mozlyt.com.
-- Every company address (alias) belongs to one domain, so support@mozlyt.com and support@lytmoz.com are two addresses.
-- Mail to either domain reaches HQ the same way (Cloudflare Email Routing -> hq-mail worker -> mail-in), and is filed
-- under the address it was sent to. Mail sent from an @mozlyt.com address goes out with MOZLYT's own Resend key
-- (integration 'resend_mozlyt'), because mozlyt.com is verified in MOZLYT's Resend account, not in Lytmoz's.
-- MOZLYT's shop and its database are not touched. Staff work addresses, client portal mail and everything else
-- that uses mail_domain() stay on lytmoz.com.

-- 1. The domains HQ's inbox holds, and which Resend key sends for each.
create table public.hq_mail_domains (
  domain text primary key check (domain ~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$'),
  brand text not null check (char_length(btrim(brand)) between 1 and 60 and brand !~ '[<>"\r\n]'),
  key_provider text not null,
  is_main boolean not null default false,
  added_at timestamptz not null default now()
);
create unique index hq_mail_domains_one_main on public.hq_mail_domains(is_main) where is_main;
alter table public.hq_mail_domains enable row level security;
revoke all on public.hq_mail_domains from anon, authenticated;
insert into public.hq_mail_domains(domain, brand, key_provider, is_main) values
  (public.mail_domain(), 'Lytmoz', 'resend', true),
  ('mozlyt.com', 'MOZLYT', 'resend_mozlyt', false)
on conflict (domain) do nothing;

create or replace function public.mail_hosted(addr text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select exists (select 1 from public.hq_mail_domains d where d.domain = split_part(lower(coalesce(addr,'')),'@',2));
$function$;

-- 2. MOZLYT's Resend key, kept in the Vault like the others (only the owner saves it).
alter table public.integrations drop constraint integrations_provider_check;
alter table public.integrations add constraint integrations_provider_check check (provider = any (array['anthropic','openai','gemini','github','supabase','cloudflare','cloudflare_ai','resend','resend_mozlyt']));
create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
 returns void language plpgsql security definer set search_path to '' as $function$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare', 'cloudflare_ai', 'resend', 'resend_mozlyt') then raise exception 'Unknown service'; end if;
  if length(k) < 12 or k ~ '\s' then raise exception 'That key does not look right. Copy it again without spaces.'; end if;
  select secret_id into sid from public.integrations where provider = provider_;
  if sid is null then
    sid := vault.create_secret(k, 'lytmoz_' || provider_ || '_' || replace(gen_random_uuid()::text, '-', ''), 'Lytmoz HQ ' || provider_ || ' key');
  else
    perform vault.update_secret(sid, k);
  end if;
  insert into public.integrations (provider, secret_id, last4, account_ref, status, status_note, checked_at, updated_by, updated_at)
  values (provider_, sid, right(k, 4), nullif(btrim(coalesce(account_ref_, '')), ''), 'not_tested', null, null, (select auth.uid()), now())
  on conflict (provider) do update set secret_id = excluded.secret_id, last4 = excluded.last4,
    account_ref = coalesce(excluded.account_ref, public.integrations.account_ref), status = 'not_tested', status_note = null,
    checked_at = null, updated_by = excluded.updated_by, updated_at = now();
end $function$;

-- 3. Every address belongs to a domain. Existing addresses are lytmoz.com ones.
alter table public.hq_mail_aliases add column domain text references public.hq_mail_domains(domain);
update public.hq_mail_aliases set domain = (select domain from public.hq_mail_domains where is_main) where domain is null;
alter table public.hq_mail_aliases alter column domain set not null;
alter table public.hq_mail_aliases drop constraint hq_mail_aliases_local_part_key;
alter table public.hq_mail_aliases add constraint hq_mail_aliases_address_key unique (local_part, domain);

-- MOZLYT's two addresses: support@ (shown on mozlyt.com) and info@ (the address MOZLYT has used so far).
insert into public.hq_mail_aliases(local_part, display_name, is_default, domain) values
  ('support', 'MOZLYT Support', false, 'mozlyt.com'),
  ('info', 'MOZLYT', false, 'mozlyt.com')
on conflict (local_part, domain) do nothing;

-- 4. Filing new mail: the address it was sent to, on any of HQ's domains.
create or replace function public.mail_alias_fill()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.alias_id is null and new.direction = 'in' then
  select a.id into new.alias_id from public.hq_mail_aliases a, unnest(array[new.mailbox] || new.to_addrs || new.cc_addrs) with ordinality u(t, o)
   where split_part(lower(t),'@',2) = a.domain and split_part(lower(t),'@',1) = a.local_part order by u.o limit 1;
  if new.alias_id is not null then
   select a.local_part || '@' || a.domain into new.mailbox from public.hq_mail_aliases a where a.id = new.alias_id;
  end if;
 end if;
 return new;
end $function$;

create or replace function public.mail_store_in(items jsonb, receiving_ boolean default true)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare x jsonb; n int := 0; rid bigint; fa text; box text; cid uuid; dom text := split_part(public.mail_addr(public.mail_from()),'@',2); tos text[]; mb text;
begin
 for x in select value from jsonb_array_elements(coalesce(items,'[]'::jsonb)) loop
  fa := public.mail_addr(x->>'from');
  select coalesce(array_agg(public.mail_addr(v)), '{}') into tos from jsonb_array_elements_text(coalesce(x->'to','[]'::jsonb)) v;
  mb := public.mail_addr(x->>'mailbox');
  if mb is null or not public.mail_hosted(mb) or char_length(mb) > 254 then mb := null; end if;
  select coalesce(mb, (select t from unnest(tos) t where public.mail_hosted(t) limit 1), tos[1], 'unknown@' || dom) into box;
  cid := (select p.id from public.profiles p where p.role='client' and lower(p.email) = fa limit 1);
  insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, body_html, attachments, provider_id, message_id, status, client_id, created_at)
  values ('in', left(box,254), left(fa,254), nullif(left(btrim(coalesce(substring(x->>'from' from '^(.*)<'),'')),200),''), tos,
    coalesce((select array_agg(public.mail_addr(v)) from jsonb_array_elements_text(coalesce(x->'cc','[]'::jsonb)) v), '{}'),
    left(coalesce(x->>'subject',''),300), left(coalesce(x->>'text',''),200000),
    case when octet_length(coalesce(x->>'html','')) between 1 and 1000000 then x->>'html' end,
    coalesce(x->'attachments','[]'::jsonb), x->>'id', left(x->>'message_id',500), 'received', cid,
    coalesce((x->>'created_at')::timestamptz, now()))
  on conflict (provider_id) do nothing returning id into rid;
  if rid is not null then
   n := n + 1;
   if cid is not null then
    insert into public.hq_email_log(client_id, direction, address, subject, summary, occurred_at, logged_by)
    values (cid, 'received', fa, left(coalesce(nullif(btrim(x->>'subject'),''),'(no subject)'),200), left(coalesce(nullif(btrim(x->>'text'),''), nullif(btrim(x->>'subject'),''), 'Email received'),5000), coalesce((x->>'created_at')::timestamptz, now()), null);
   end if;
  end if;
  rid := null;
 end loop;
 update public.hq_mail_state set last_sync = now(), last_error = null, receiving = receiving_ where id = 1;
 return n;
end $function$;

-- 5. The default From address carries its own domain.
create or replace function public.mail_from()
 returns text language sql stable security definer set search_path to '' as $function$
 select coalesce(
   (select a.display_name || ' <' || a.local_part || '@' || a.domain || '>' from public.hq_mail_aliases a where a.is_default),
   nullif(btrim((select account_ref from public.integrations where provider='resend')),''), 'Lytmoz <hello@lytmoz.com>');
$function$;

-- 6. Adding and editing addresses: the owner picks the domain (the main one unless they choose another).
drop function public.mail_alias_save(bigint, text, text, boolean, uuid[]);
create or replace function public.mail_alias_save(id_ bigint, local_ text, name_ text, default_ boolean, members_ uuid[], domain_ text default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare l text := lower(btrim(coalesce(local_,''))); n text := btrim(coalesce(name_,'')); d text := lower(btrim(coalesce(domain_,'')));
  rid bigint; old public.hq_mail_aliases; who uuid;
begin
 if not public.mail_can('aliases') then raise exception 'You cannot manage email addresses.' using errcode='42501'; end if;
 if position('@' in l) > 0 and d = '' then d := split_part(l, '@', 2); end if;
 l := split_part(l, '@', 1);
 if l !~ '^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$' then raise exception 'Use letters, numbers, dots, dashes or underscores, like support or sales.team.'; end if;
 if l in ('postmaster','abuse','mailer-daemon','noreply','no-reply') then raise exception '% is kept for email systems. Choose another name.', l; end if;
 if char_length(n) not between 1 and 80 or n ~ '[<>"\r\n]' then raise exception 'Give the sender name, like Lytmoz Support.'; end if;
 if cardinality(coalesce(members_,'{}')) > 50 then raise exception 'Choose up to 50 people.'; end if;
 foreach who in array coalesce(members_,'{}') loop
  if not exists (select 1 from public.profiles p where p.id = who and p.role in ('admin','staff')) then raise exception 'Only staff can be given an address.'; end if;
 end loop;
 if id_ is not null then
  select * into old from public.hq_mail_aliases where id = id_ for update;
  if not found then raise exception 'That address no longer exists.'; end if;
  if d = '' then d := old.domain; end if;
 end if;
 if d = '' then select domain into d from public.hq_mail_domains where is_main; end if;
 if not exists (select 1 from public.hq_mail_domains where domain = d) then raise exception 'HQ does not hold @% email. Choose one of HQ''s domains.', d; end if;
 if id_ is null then
  if (select count(*) from public.hq_mail_aliases) >= 100 then raise exception 'HQ can hold up to 100 addresses.'; end if;
  if exists (select 1 from public.hq_mail_aliases where local_part = l and domain = d) then raise exception '%@% already exists.', l, d; end if;
  if coalesce(default_,false) then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  insert into public.hq_mail_aliases(local_part, domain, display_name, is_default, created_by) values (l, d, n, coalesce(default_,false) or not exists (select 1 from public.hq_mail_aliases), auth.uid()) returning id into rid;
  -- Earlier mail to this address, which came in before it was an alias, joins it.
  update public.hq_mail set alias_id = rid where alias_id is null and lower(split_part(mailbox,'@',1)) = l and lower(split_part(mailbox,'@',2)) = d;
 else
  if exists (select 1 from public.hq_mail_aliases where local_part = l and domain = d and id <> id_) then raise exception '%@% already exists.', l, d; end if;
  if coalesce(default_,false) and not old.is_default then update public.hq_mail_aliases set is_default = false, updated_at = now() where is_default; end if;
  if old.is_default and not coalesce(default_,false) then raise exception 'Make another address the default first.'; end if;
  update public.hq_mail_aliases set local_part = l, domain = d, display_name = n, is_default = coalesce(default_,false), updated_at = now() where id = id_;
  rid := id_;
 end if;
 delete from public.hq_mail_alias_members where alias_id = rid and not (profile_id = any(coalesce(members_,'{}')));
 insert into public.hq_mail_alias_members(alias_id, profile_id) select rid, x from unnest(coalesce(members_,'{}')) x on conflict do nothing;
 perform public.gov_log('email.alias_saved','allowed','info',null,jsonb_build_object('app_no',69,'alias_id',rid),
   case when old.id is null then null else jsonb_build_object('address',old.local_part || '@' || old.domain,'name',old.display_name) end,
   jsonb_build_object('address',l || '@' || d,'name',n,'default',coalesce(default_,false),'members',cardinality(coalesce(members_,'{}'))), l || '@' || d);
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
 perform public.gov_log('email.alias_removed','allowed','info',null,jsonb_build_object('app_no',69,'alias_id',id_),jsonb_build_object('address',a.local_part || '@' || a.domain),null,a.local_part || '@' || a.domain);
end $function$;

-- 7. What the screen needs: each address with its own domain, and each domain with its sending key's state.
create or replace function public.mail_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); rd boolean := public.mail_can('read'); mb boolean := public.mail_can('member'); sd boolean := public.mail_can('send');
  mg boolean := public.mail_can('aliases'); ow boolean := coalesce(public.is_admin(),false); i public.integrations; st public.hq_mail_state; dom text := public.mail_domain();
begin
 if not (rd or sd or mb or mg) then raise exception 'You cannot use Email & Inbox.' using errcode='42501'; end if;
 select * into i from public.integrations where provider='resend';
 select * into st from public.hq_mail_state where id=1;
 return jsonb_build_object(
  'can', jsonb_build_object('read', rd, 'send', sd, 'member', mb, 'manage', mg, 'owner', ow),
  'ready', i.secret_id is not null, 'key_status', i.status, 'key_note', i.status_note,
  'from', public.mail_from(), 'domain', dom,
  'domains', coalesce((select jsonb_agg(jsonb_build_object('domain', d.domain, 'brand', d.brand, 'main', d.is_main, 'provider', d.key_provider,
      'ready', exists (select 1 from public.integrations k where k.provider = d.key_provider and k.secret_id is not null),
      'key_status', case when ow then (select k.status from public.integrations k where k.provider = d.key_provider) end,
      'key_note', case when ow then (select k.status_note from public.integrations k where k.provider = d.key_provider) end,
      'last4', case when ow then (select k.last4 from public.integrations k where k.provider = d.key_provider) end,
      'last_in', case when rd or ow then (select max(m.created_at) from public.hq_mail m where m.direction = 'in' and lower(split_part(m.mailbox,'@',2)) = d.domain) end)
      order by d.is_main desc, d.domain) from public.hq_mail_domains d), '[]'::jsonb),
  'receiving', st.receiving, 'route', st.route, 'last_in', st.last_in, 'last_sync', st.last_sync, 'sync_error', case when rd or mb then st.last_error end,
  'inbound_key', case when ow then jsonb_build_object('set', st.inbound_key_hash is not null, 'last4', st.inbound_key_last4, 'at', st.inbound_key_at) end,
  'day_limit', 100,
  'sent_today', public.mail_quota_used(interval '24 hours'), 'month_used', public.mail_quota_used(interval '30 days'),
  'aliases', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'local', a.local_part, 'domain', a.domain, 'brand', (select d.brand from public.hq_mail_domains d where d.domain = a.domain),
      'address', a.local_part || '@' || a.domain, 'name', a.display_name, 'is_default', a.is_default,
      'unread', (select count(*) from public.hq_mail m where m.alias_id = a.id and m.direction='in' and not m.is_read and not m.archived),
      'members', case when mg then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email))), '[]'::jsonb) from public.hq_mail_alias_members x join public.profiles p on p.id = x.profile_id where x.alias_id = a.id) end)
      order by (select d.is_main from public.hq_mail_domains d where d.domain = a.domain) desc, a.domain, a.is_default desc, a.local_part) from public.hq_mail_aliases a where a.id in (select public.mail_my_aliases()) or mg), '[]'::jsonb),
  'other_unread', case when rd then (select count(*) from public.hq_mail where direction='in' and alias_id is null and not is_read and not archived) else 0 end,
  'counts', jsonb_build_object(
    'unread', (select count(*) from public.hq_mail where direction='in' and not is_read and not archived and (rd or alias_id in (select public.mail_my_aliases()))),
    'inbox', (select count(*) from public.hq_mail where direction='in' and not archived and (rd or alias_id in (select public.mail_my_aliases()))),
    'sent', (select count(*) from public.hq_mail where direction='out' and (rd or sent_by=me or alias_id in (select public.mail_my_aliases()))),
    'failed', (select count(*) from public.hq_mail where direction='out' and status='failed' and (rd or sent_by=me) and created_at > now()-interval '7 days')));
end $function$;

-- 8. Sending: the From address is on its alias's domain, and the mail function uses that domain's Resend key.
create or replace function public.mail_new(to_ text[], cc_ text[], subject_ text, body_ text, reply_to_id_ bigint default null, from_alias_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); orig public.hq_mail; al public.hq_mail_aliases; f text; box text; t text; rid bigint;
  tos text[] := '{}'; ccs text[] := '{}'; mid text; aid bigint := from_alias_; dm public.hq_mail_domains;
begin
 if not public.mail_can('send') then raise exception 'You cannot send email from HQ.' using errcode='42501'; end if;
 update public.hq_mail set status='failed', error='It stopped before it was sent. Send it again.' where direction='out' and status='sending' and created_at < now()-interval '10 minutes';
 if public.mail_quota_used(interval '24 hours') >= 100 or public.mail_quota_used(interval '30 days') >= 3000 then
  raise exception 'HQ has used its free Resend allowance (100 emails a day, 3,000 a month, campaigns included). Try again later.'; end if;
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
 end if;
 if aid is null and (orig.id is null or not public.mail_hosted(orig.mailbox)) then select id into aid from public.hq_mail_aliases where is_default; end if;
 if aid is not null then
  if aid not in (select public.mail_my_aliases()) then raise exception 'You cannot send from that address.' using errcode='42501'; end if;
  select * into al from public.hq_mail_aliases where id = aid;
  if not found then raise exception 'That address no longer exists.'; end if;
  select * into dm from public.hq_mail_domains where domain = al.domain;
  box := al.local_part || '@' || al.domain; f := al.display_name || ' <' || box || '>';
 elsif orig.id is not null then
  -- A reply to mail that came to an address with no alias goes out from that same address.
  select * into dm from public.hq_mail_domains where domain = lower(split_part(orig.mailbox,'@',2));
  box := lower(orig.mailbox); f := dm.brand || ' <' || box || '>';
 else
  f := public.mail_from(); box := public.mail_addr(f);
  select * into dm from public.hq_mail_domains where domain = split_part(box,'@',2);
 end if;
 if dm.domain is null then select * into dm from public.hq_mail_domains where is_main; end if;
 if not exists (select 1 from public.integrations where provider = dm.key_provider and secret_id is not null) then
  if dm.is_main then raise exception 'Email is not connected yet. The owner adds the Resend key in Settings, AI & Integrations.'; end if;
  raise exception '% email cannot be sent yet. The owner adds the % Resend key in Email & Inbox, Email addresses.', dm.brand, dm.brand;
 end if;
 if orig.id is not null then update public.hq_mail set is_read = true where id = orig.id; end if;
 insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, in_reply_to, status, sent_by, client_id, alias_id)
  values ('out', box, box, nullif(btrim(substring(f from '^(.*)<')),''), tos, ccs, btrim(subject_), body_, reply_to_id_, 'sending', me,
   (select p.id from public.profiles p where p.role='client' and lower(p.email) = tos[1] limit 1), aid)
  returning id into rid;
 return jsonb_build_object('id', rid, 'from', f, 'to', to_jsonb(tos), 'cc', to_jsonb(ccs), 'subject', btrim(subject_), 'text', body_, 'in_reply_to', mid, 'provider', dm.key_provider);
end $function$;

-- 9. The owner's Test button for a domain's own key (the mail function calls it with the service role).
create or replace function public.mail_domain_key_tested(provider_ text, ok_ boolean, note_ text)
 returns void language sql security definer set search_path to '' as $function$
 update public.integrations set status = case when ok_ then 'ok' else 'failed' end, status_note = left(note_, 300), checked_at = now()
  where provider = provider_ and provider_ in (select key_provider from public.hq_mail_domains);
$function$;

revoke all on function public.mail_hosted(text), public.mail_alias_save(bigint,text,text,boolean,uuid[],text), public.mail_domain_key_tested(text,boolean,text) from public, anon;
grant execute on function public.mail_alias_save(bigint,text,text,boolean,uuid[],text) to authenticated;
revoke all on function public.mail_domain_key_tested(text,boolean,text), public.mail_hosted(text) from authenticated;
grant execute on function public.mail_domain_key_tested(text,boolean,text) to service_role;
