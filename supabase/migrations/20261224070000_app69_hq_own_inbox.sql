-- App 69 Email & Inbox: HQ's own inbox (24 Dec 2026).
-- Mail to any address @ the HQ domain now reaches HQ without Resend Receiving or a mail host:
--   Cloudflare Email Routing (free) catches the mail -> a small Cloudflare Email Worker hands the raw email
--   to the mail-in edge function -> mail-in reads it, keeps its files in the private hq-mail bucket and stores it here.
-- Resend stays as the sender only. Mail that arrives this way is not counted against Resend's free limits.
-- The worker proves itself with the HQ inbox key. The owner makes it in Email & Inbox; only its SHA-256 is kept.

alter table public.hq_mail_state
  add column if not exists route text check (route is null or route in ('resend','cloudflare')),
  add column if not exists last_in timestamptz,
  add column if not exists inbound_key_hash text check (inbound_key_hash is null or inbound_key_hash ~ '^[0-9a-f]{64}$'),
  add column if not exists inbound_key_last4 text check (inbound_key_last4 is null or char_length(inbound_key_last4) = 4),
  add column if not exists inbound_key_at timestamptz;

-- People never read the key's hash: only the safe columns stay readable.
revoke select on public.hq_mail_state from authenticated;
grant select (id, last_sync, last_error, receiving, route, last_in) on public.hq_mail_state to authenticated;

-- Files of received mail. Private: only the edge functions (service role) read and write it, and people
-- get a short-lived link from the mail function after it checks that they may read that email.
insert into storage.buckets (id, name, public, file_size_limit)
values ('hq-mail', 'hq-mail', false, 26214400)
on conflict (id) do nothing;

-- The owner makes (or replaces) the HQ inbox key. It is shown once, to paste into the Cloudflare worker.
create or replace function public.mail_inbound_key_new()
 returns text language plpgsql security definer set search_path to '' as $function$
declare k text;
begin
 if not public.is_admin() then raise exception 'Only the owner can make the HQ inbox key.' using errcode = '42501'; end if;
 perform public.owner_step_up();
 k := 'hqin_' || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
 update public.hq_mail_state set inbound_key_hash = encode(sha256(convert_to(k, 'UTF8')), 'hex'),
   inbound_key_last4 = right(k, 4), inbound_key_at = now() where id = 1;
 perform public.gov_log('email.inbound_key_made','allowed','info',null,jsonb_build_object('app_no',69),null,
   jsonb_build_object('ends_with', right(k, 4)),'HQ inbox key');
 return k;
end $function$;

-- Service role only: is this the HQ inbox key?
create or replace function public.mail_inbound_check(key_ text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select coalesce((select s.inbound_key_hash is not null and char_length(coalesce(key_, '')) between 20 and 200
   and s.inbound_key_hash = encode(sha256(convert_to(coalesce(key_, ''), 'UTF8')), 'hex')
   from public.hq_mail_state s where s.id = 1), false);
$function$;

-- Received mail: same as before, plus an optional "mailbox" (the address Cloudflare delivered it to),
-- so mail sent to support@ by Bcc or through a list still lands in support@'s inbox.
create or replace function public.mail_store_in(items jsonb, receiving_ boolean default true)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare x jsonb; n int := 0; rid bigint; fa text; box text; cid uuid; dom text := split_part(public.mail_addr(public.mail_from()),'@',2); tos text[]; mb text;
begin
 for x in select value from jsonb_array_elements(coalesce(items,'[]'::jsonb)) loop
  fa := public.mail_addr(x->>'from');
  select coalesce(array_agg(public.mail_addr(v)), '{}') into tos from jsonb_array_elements_text(coalesce(x->'to','[]'::jsonb)) v;
  mb := public.mail_addr(x->>'mailbox');
  if mb is null or split_part(mb,'@',2) <> dom or char_length(mb) > 254 then mb := null; end if;
  select coalesce(mb, (select t from unnest(tos) t where split_part(t,'@',2) = dom limit 1), tos[1], 'unknown@' || dom) into box;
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

-- Service role only: one email from the Cloudflare worker. Marks HQ's own inbox as the way mail arrives.
create or replace function public.mail_store_cloudflare(item jsonb)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare n int;
begin
 if jsonb_typeof(item) <> 'object' or coalesce(item->>'id','') !~ '^cf:[0-9a-f]{64}$' then raise exception 'Bad email'; end if;
 n := public.mail_store_in(jsonb_build_array(item), true);
 update public.hq_mail_state set route = 'cloudflare', last_in = now() where id = 1;
 return n;
end $function$;

-- The alias is taken from the delivered-to address first, then To and Cc.
create or replace function public.mail_alias_fill()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.alias_id is null and new.direction = 'in' then
  select a.id into new.alias_id from public.hq_mail_aliases a, unnest(array[new.mailbox] || new.to_addrs || new.cc_addrs) with ordinality u(t, o)
   where split_part(t,'@',2) = public.mail_domain() and split_part(t,'@',1) = a.local_part order by u.o limit 1;
  if new.alias_id is not null then
   select a.local_part || '@' || public.mail_domain() into new.mailbox from public.hq_mail_aliases a where a.id = new.alias_id;
  end if;
 end if;
 return new;
end $function$;

-- Resend's free limits count only what Resend handles: sent mail, campaigns, and mail Resend received.
create or replace function public.mail_quota_used(since interval)
 returns integer language sql stable security definer set search_path to '' as $function$
 select ((select count(*) from public.hq_mail where created_at > now() - since
           and ((direction = 'out' and status in ('sent','sending')) or (direction = 'in' and coalesce(provider_id,'') not like 'cf:%')))
       + (select count(*) from public.email_marketing_sends where status in ('sent','sending') and coalesce(sent_at, queued_at) > now() - since))::int;
$function$;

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
  'receiving', st.receiving, 'route', st.route, 'last_in', st.last_in, 'last_sync', st.last_sync, 'sync_error', case when rd or mb then st.last_error end,
  'inbound_key', case when ow then jsonb_build_object('set', st.inbound_key_hash is not null, 'last4', st.inbound_key_last4, 'at', st.inbound_key_at) end,
  'day_limit', 100,
  'sent_today', public.mail_quota_used(interval '24 hours'), 'month_used', public.mail_quota_used(interval '30 days'),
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

revoke all on function public.mail_inbound_key_new(), public.mail_inbound_check(text), public.mail_store_cloudflare(jsonb), public.mail_store_in(jsonb,boolean) from public, anon;
grant execute on function public.mail_inbound_key_new() to authenticated;
revoke all on function public.mail_inbound_check(text), public.mail_store_cloudflare(jsonb), public.mail_store_in(jsonb,boolean) from authenticated;
grant execute on function public.mail_inbound_check(text), public.mail_store_cloudflare(jsonb), public.mail_store_in(jsonb,boolean) to service_role;
