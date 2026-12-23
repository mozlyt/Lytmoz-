-- App 69 Email & Inbox (23 Dec 2026): the company mailbox inside HQ, on free Resend.
-- Sending: HQ sends through Resend from an address on lytmoz.com (free plan: 100 a day, 3,000 a month).
-- Reading: Resend receives mail for lytmoz.com once its MX record is added; HQ copies new mail in when the Inbox opens.
-- The Resend key lives in Supabase Vault (integrations, provider 'resend'); only the mail edge function reads it.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('email.inbox','Read, reply to and file the company inbox in Email & Inbox',69,'normal'),
 ('email.send','Send email from HQ as a company address',69,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- Resend joins the services the owner can connect in AI & Integrations.
alter table public.integrations drop constraint integrations_provider_check;
alter table public.integrations add constraint integrations_provider_check check (provider = any (array['anthropic','openai','gemini','github','supabase','cloudflare','cloudflare_ai','resend']));

create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
 returns void language plpgsql security definer set search_path to '' as $function$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare', 'cloudflare_ai', 'resend') then raise exception 'Unknown service'; end if;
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

create table public.hq_mail (
  id bigint generated always as identity primary key,
  direction text not null check (direction in ('in','out')),
  mailbox text not null check (char_length(mailbox) between 3 and 254),
  from_addr text not null check (char_length(from_addr) between 3 and 254),
  from_name text check (from_name is null or char_length(from_name) <= 200),
  to_addrs text[] not null default '{}',
  cc_addrs text[] not null default '{}',
  subject text not null default '' check (char_length(subject) <= 300),
  body_text text not null default '' check (char_length(body_text) <= 200000),
  body_html text check (body_html is null or octet_length(body_html) <= 1000000),
  attachments jsonb not null default '[]'::jsonb check (jsonb_typeof(attachments) = 'array'),
  provider_id text unique,
  message_id text check (message_id is null or char_length(message_id) <= 500),
  in_reply_to bigint references public.hq_mail(id) on delete set null,
  status text not null check (status in ('received','sending','sent','failed')),
  error text check (error is null or char_length(error) <= 500),
  is_read boolean not null default false,
  archived boolean not null default false,
  client_id uuid references public.profiles(id) on delete set null,
  sent_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index hq_mail_box_idx on public.hq_mail(direction, archived, created_at desc);
create index hq_mail_sender_idx on public.hq_mail(sent_by, created_at desc);

create table public.hq_mail_state (
  id int primary key default 1 check (id = 1),
  last_sync timestamptz, last_error text check (last_error is null or char_length(last_error) <= 500),
  receiving boolean
);
insert into public.hq_mail_state(id) values (1) on conflict do nothing;

create or replace function public.mail_can(what text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and (public.is_admin() or case what
   when 'read' then public.has_permission('email.inbox')
   when 'send' then public.has_permission('email.send') or public.has_permission('email.inbox')
   else false end);
$function$;

alter table public.hq_mail enable row level security;
alter table public.hq_mail_state enable row level security;
create policy hq_mail_read on public.hq_mail for select to authenticated using (public.mail_can('read') or (direction = 'out' and sent_by = (select auth.uid())));
create policy hq_mail_state_read on public.hq_mail_state for select to authenticated using (public.mail_can('read'));
revoke all on public.hq_mail, public.hq_mail_state from anon;
revoke insert, update, delete on public.hq_mail, public.hq_mail_state from authenticated;

-- The sending address: the owner's choice in AI & Integrations (Resend), or hello@ the HQ domain.
create or replace function public.mail_from()
 returns text language sql stable security definer set search_path to '' as $function$
 select coalesce(nullif(btrim((select account_ref from public.integrations where provider='resend')),''), 'Lytmoz <hello@lytmoz.com>');
$function$;

create or replace function public.mail_addr(v text)
 returns text language sql immutable set search_path to '' as $function$
 select lower(btrim(coalesce(substring(v from '<([^<>]+)>\s*$'), v)));
$function$;

create or replace function public.mail_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); rd boolean := public.mail_can('read'); sd boolean := public.mail_can('send'); i public.integrations; st public.hq_mail_state;
begin
 if not (rd or sd) then raise exception 'You cannot use Email & Inbox.' using errcode='42501'; end if;
 select * into i from public.integrations where provider='resend';
 select * into st from public.hq_mail_state where id=1;
 return jsonb_build_object(
  'can', jsonb_build_object('read', rd, 'send', sd, 'owner', coalesce(public.is_admin(),false)),
  'ready', i.secret_id is not null, 'key_status', i.status, 'key_note', i.status_note,
  'from', public.mail_from(), 'domain', split_part(public.mail_addr(public.mail_from()),'@',2),
  'receiving', st.receiving, 'last_sync', st.last_sync, 'sync_error', case when rd then st.last_error end,
  'day_limit', 100,
  'sent_today', (select count(*) from public.hq_mail where direction='out' and status in ('sent','sending') and created_at > now()-interval '24 hours'),
  'counts', jsonb_build_object(
    'unread', case when rd then (select count(*) from public.hq_mail where direction='in' and not is_read and not archived) else 0 end,
    'inbox', case when rd then (select count(*) from public.hq_mail where direction='in' and not archived) else 0 end,
    'sent', (select count(*) from public.hq_mail where direction='out' and (rd or sent_by=me)),
    'failed', (select count(*) from public.hq_mail where direction='out' and status='failed' and (rd or sent_by=me) and created_at > now()-interval '7 days')));
end $function$;

create or replace function public.mail_mark(id_ bigint, read_ boolean default null, archived_ boolean default null)
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if not public.mail_can('read') then raise exception 'You cannot change the inbox.' using errcode='42501'; end if;
 update public.hq_mail set is_read = coalesce(read_, is_read), archived = coalesce(archived_, archived) where id = id_ and direction = 'in';
 if not found then raise exception 'That email is not in the inbox.'; end if;
end $function$;

-- Called by the mail edge function as the person sending. Checks, then records the email as "sending".
create or replace function public.mail_new(to_ text[], cc_ text[], subject_ text, body_ text, reply_to_id_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); orig public.hq_mail; f text := public.mail_from(); dom text; box text; t text; rid bigint; tos text[] := '{}'; ccs text[] := '{}'; mid text;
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
 dom := split_part(public.mail_addr(f),'@',2); box := public.mail_addr(f);
 if reply_to_id_ is not null then
  if not public.mail_can('read') then raise exception 'You cannot reply to inbox mail.' using errcode='42501'; end if;
  select * into orig from public.hq_mail where id = reply_to_id_ and direction = 'in';
  if not found then raise exception 'That email is not in the inbox.'; end if;
  -- Reply from the company address the mail was sent to, when it is on HQ's own domain.
  if split_part(orig.mailbox,'@',2) = dom then
   box := orig.mailbox;
   f := coalesce(nullif(btrim(substring(f from '^(.*)<')),''), 'Lytmoz') || ' <' || orig.mailbox || '>';
  end if;
  mid := orig.message_id;
  update public.hq_mail set is_read = true where id = orig.id;
 end if;
 insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, in_reply_to, status, sent_by, client_id)
  values ('out', box, box, nullif(btrim(substring(f from '^(.*)<')),''), tos, ccs, btrim(subject_), body_, reply_to_id_, 'sending', me,
   (select p.id from public.profiles p where p.role='client' and lower(p.email) = tos[1] limit 1))
  returning id into rid;
 return jsonb_build_object('id', rid, 'from', f, 'to', to_jsonb(tos), 'cc', to_jsonb(ccs), 'subject', btrim(subject_), 'text', body_, 'in_reply_to', mid);
end $function$;

-- Service role only: the edge function records what Resend said.
create or replace function public.mail_sent(id_ bigint, ok_ boolean, provider_id_ text, error_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare m public.hq_mail;
begin
 update public.hq_mail set status = case when ok_ then 'sent' else 'failed' end, provider_id = case when ok_ then left(provider_id_,200) end,
   error = case when ok_ then null else left(coalesce(nullif(error_,''),'Resend did not take it.'),500) end, sent_at = case when ok_ then now() end
  where id = id_ and direction = 'out' and status = 'sending' returning * into m;
 if ok_ and m.client_id is not null then
  insert into public.hq_email_log(client_id, direction, address, subject, summary, occurred_at, logged_by)
  values (m.client_id, 'sent', m.to_addrs[1], left(m.subject,200), left(coalesce(nullif(btrim(m.body_text),''),m.subject),5000), now(), m.sent_by);
 end if;
end $function$;

-- Service role only: new mail from Resend's received list. Known ids are skipped.
create or replace function public.mail_store_in(items jsonb, receiving_ boolean default true)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare x jsonb; n int := 0; rid bigint; fa text; box text; cid uuid; dom text := split_part(public.mail_addr(public.mail_from()),'@',2); tos text[];
begin
 for x in select value from jsonb_array_elements(coalesce(items,'[]'::jsonb)) loop
  fa := public.mail_addr(x->>'from');
  select coalesce(array_agg(public.mail_addr(v)), '{}') into tos from jsonb_array_elements_text(coalesce(x->'to','[]'::jsonb)) v;
  select coalesce((select t from unnest(tos) t where split_part(t,'@',2) = dom limit 1), tos[1], 'unknown@' || dom) into box;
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

create or replace function public.mail_sync_failed(error_ text)
 returns void language sql security definer set search_path to '' as $function$
 update public.hq_mail_state set last_sync = now(), last_error = left(coalesce(error_,'Could not reach Resend.'),500) where id = 1;
$function$;

revoke all on function public.mail_can(text), public.mail_from(), public.mail_context(), public.mail_mark(bigint,boolean,boolean),
  public.mail_new(text[],text[],text,text,bigint), public.mail_sent(bigint,boolean,text,text), public.mail_store_in(jsonb,boolean),
  public.mail_sync_failed(text) from public, anon;
grant execute on function public.mail_can(text), public.mail_from(), public.mail_context(), public.mail_mark(bigint,boolean,boolean),
  public.mail_new(text[],text[],text,text,bigint) to authenticated;
revoke all on function public.mail_sent(bigint,boolean,text,text), public.mail_store_in(jsonb,boolean), public.mail_sync_failed(text) from authenticated;
grant execute on function public.mail_sent(bigint,boolean,text,text), public.mail_store_in(jsonb,boolean), public.mail_sync_failed(text) to service_role;
