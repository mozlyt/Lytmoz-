-- Email Marketing (app 58): real campaign sending (23 Dec 2026), on Resend's free plan.
-- Only contacts marked as agreed (consent_status 'subscribed', with when and how they agreed) get campaigns.
-- Every email has a working unsubscribe link (lytmoz.com/unsubscribe/?t=...) that updates the contact at once.
-- The owner sends a test to their own email first, then presses Send (or schedules it) for each campaign.
-- Sending is queued and spread over days to stay inside the free plan: 100 emails a day and 3,000 a month, shared
-- with Email & Inbox. Campaigns leave a daily reserve (10) for everyday email. A database job every 10 minutes asks
-- the campaign-send function to send the next batch and to read delivery, open and bounce results back from Resend.

-- ---------- contacts and campaigns ----------
alter table public.email_marketing_contacts add column unsub_token uuid not null default gen_random_uuid();
create unique index email_marketing_contacts_token_key on public.email_marketing_contacts(unsub_token);
alter table public.email_marketing_contacts add column client_id uuid references public.profiles(id) on delete set null;

alter table public.email_marketing_campaigns drop constraint email_marketing_campaigns_status_check;
alter table public.email_marketing_campaigns add constraint email_marketing_campaigns_status_check check (status in ('draft','ready','scheduled','sending','sent','cancelled','archived'));
alter table public.email_marketing_campaigns add column from_alias_id bigint references public.hq_mail_aliases(id) on delete set null;
alter table public.email_marketing_campaigns add column scheduled_at timestamptz;
alter table public.email_marketing_campaigns add column started_at timestamptz;
alter table public.email_marketing_campaigns add column finished_at timestamptz;
alter table public.email_marketing_campaigns add column test_sent_at timestamptz;
alter table public.email_marketing_campaigns add column test_to text check (test_to is null or char_length(test_to) <= 254);
alter table public.email_marketing_campaigns add column content_at timestamptz not null default now();
alter table public.email_marketing_campaigns add column sent_by uuid references public.profiles(id) on delete set null;

alter table public.email_marketing_events drop constraint email_marketing_events_kind_check;
alter table public.email_marketing_events add constraint email_marketing_events_kind_check check (kind in ('contact_added','consent_granted','consent_withdrawn','status_changed','campaign_created','campaign_updated','campaign_archived',
  'clients_added','test_sent','send_started','send_scheduled','send_cancelled','send_finished','unsubscribed_by_link','bounced','complaint'));

-- one row for each person a campaign goes to
create table public.email_marketing_sends (
  id bigint generated always as identity primary key,
  campaign_id bigint not null references public.email_marketing_campaigns(id) on delete cascade,
  contact_id bigint references public.email_marketing_contacts(id) on delete set null,
  email text not null check (char_length(email) <= 254),
  status text not null default 'queued' check (status in ('queued','sending','sent','failed','skipped')),
  attempts int not null default 0,
  provider_id text unique,
  last_event text check (last_event is null or char_length(last_event) <= 40),
  error text check (error is null or char_length(error) <= 300),
  queued_at timestamptz not null default now(),
  sent_at timestamptz,
  delivered_at timestamptz, opened_at timestamptz, clicked_at timestamptz, bounced_at timestamptz, complained_at timestamptz,
  checked_at timestamptz,
  unique (campaign_id, contact_id)
);
create index email_marketing_sends_queue_idx on public.email_marketing_sends(status, queued_at);
create index email_marketing_sends_sent_idx on public.email_marketing_sends(sent_at) where sent_at is not null;
alter table public.email_marketing_sends enable row level security;
revoke all on public.email_marketing_sends from anon, authenticated;

create table public.email_marketing_settings (
  id int primary key default 1 check (id = 1),
  function_url text not null,
  hook_secret_id uuid not null,
  reserve int not null default 10 check (reserve between 0 and 50),
  last_run_at timestamptz, last_run_note text
);
insert into public.email_marketing_settings(id, function_url, hook_secret_id)
values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/campaign-send',
        vault.create_secret(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 'lytmoz_campaign_hook_' || replace(gen_random_uuid()::text, '-', ''), 'Shared secret: database job to campaign-send'));
alter table public.email_marketing_settings enable row level security;
revoke all on public.email_marketing_settings from anon, authenticated;

-- Someone who unsubscribed, bounced or complained only gets campaigns again with a new agreement, dated after that.
create or replace function public.em_consent_guard()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if new.consent_status = 'subscribed' and old.consent_status in ('unsubscribed','bounced','complaint')
    and (new.consented_at is null or new.consented_at <= coalesce(old.unsubscribed_at, old.updated_at) or new.consented_at is not distinct from old.consented_at) then
  raise exception 'This person stopped getting emails. Mark them as agreed only with a new agreement, dated after that.';
 end if;
 if new.consent_status = 'unsubscribed' and old.consent_status <> 'unsubscribed' and new.unsubscribed_at is null then new.unsubscribed_at := now(); end if;
 return new;
end $function$;
drop trigger if exists em_consent_guard on public.email_marketing_contacts;
create trigger em_consent_guard before update of consent_status on public.email_marketing_contacts for each row execute function public.em_consent_guard();

-- ---------- the Resend allowance, shared by Email & Inbox and campaigns ----------
create or replace function public.mail_quota_used(since interval)
 returns integer language sql stable security definer set search_path to '' as $function$
 select ((select count(*) from public.hq_mail where created_at > now() - since and ((direction = 'out' and status in ('sent','sending')) or direction = 'in'))
       + (select count(*) from public.email_marketing_sends where status in ('sent','sending') and coalesce(sent_at, queued_at) > now() - since))::int;
$function$;

create or replace function public.email_marketing_budget()
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('day_limit', 100, 'month_limit', 3000, 'reserve', s.reserve,
   'day_used', public.mail_quota_used(interval '24 hours'), 'month_used', public.mail_quota_used(interval '30 days'),
   'campaign_left', greatest(0, least(100 - s.reserve - public.mail_quota_used(interval '24 hours'), 3000 - public.mail_quota_used(interval '30 days'))),
   'queued', (select count(*) from public.email_marketing_sends where status = 'queued'))
 from public.email_marketing_settings s where s.id = 1;
$function$;

-- Email & Inbox now counts campaign emails in its daily limit too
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

create or replace function public.mail_new(to_ text[], cc_ text[], subject_ text, body_ text, reply_to_id_ bigint default null, from_alias_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); orig public.hq_mail; al public.hq_mail_aliases; dom text := public.mail_domain(); f text; box text; t text; rid bigint;
  tos text[] := '{}'; ccs text[] := '{}'; mid text; aid bigint := from_alias_;
begin
 if not public.mail_can('send') then raise exception 'You cannot send email from HQ.' using errcode='42501'; end if;
 if not exists (select 1 from public.integrations where provider='resend' and secret_id is not null) then raise exception 'Email is not connected yet. The owner adds the Resend key in Settings, AI & Integrations.'; end if;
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

-- ---------- who may do what ----------
create or replace function public.em_can(what text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and case what
   when 'view' then public.is_admin() or public.has_permission('emailmarketing.view') or public.has_permission('emailmarketing.manage')
   when 'manage' then public.is_admin() or public.has_permission('emailmarketing.manage')
   when 'send' then public.is_admin() -- the owner presses Send for each campaign
   else false end;
$function$;

-- the people a campaign goes to: agreed, still subscribed, in the chosen list
create or replace function public.em_audience(tag_ text)
 returns setof public.email_marketing_contacts language sql stable security definer set search_path to '' as $function$
 select c.* from public.email_marketing_contacts c
 where c.consent_status = 'subscribed' and c.consented_at is not null and nullif(btrim(coalesce(c.consent_source,'')),'') is not null
   and (nullif(btrim(coalesce(tag_,'')),'') is null or tag_ = any(c.tags));
$function$;

create or replace function public.email_marketing_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare can_manage boolean := public.em_can('manage'); i public.integrations; me public.profiles;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not public.em_can('view') then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 select * into i from public.integrations where provider = 'resend';
 select * into me from public.profiles where id = auth.uid();
 return jsonb_build_object(
  'can_manage', can_manage, 'can_send', public.em_can('send'),
  'ready', i.secret_id is not null, 'my_email', me.email,
  'budget', public.email_marketing_budget(),
  'aliases', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'address', a.local_part || '@' || public.mail_domain(), 'name', a.display_name, 'is_default', a.is_default) order by a.is_default desc, a.local_part) from public.hq_mail_aliases a), '[]'::jsonb),
  'contacts', case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'email',c.email,'display_name',c.display_name,'tags',c.tags,'consent_status',c.consent_status,'consent_source',c.consent_source,'consented_at',c.consented_at,'unsubscribed_at',c.unsubscribed_at,'client',c.client_id is not null) order by c.created_at desc),'[]'::jsonb) from public.email_marketing_contacts c) else '[]'::jsonb end,
  'lists', (select coalesce(jsonb_agg(jsonb_build_object('tag', t.tag, 'contacts', t.n, 'agreed', t.ok) order by t.tag), '[]'::jsonb)
            from (select tag, count(*) n, count(*) filter (where c.consent_status = 'subscribed') ok from public.email_marketing_contacts c, unnest(c.tags) tag group by tag) t),
  'campaigns', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'subject',c.subject,'preview_text',c.preview_text,'body_text',c.body_text,'audience_tag',c.audience_tag,'status',c.status,
      'from_alias_id', c.from_alias_id, 'scheduled_at', c.scheduled_at, 'started_at', c.started_at, 'finished_at', c.finished_at, 'updated_at', c.updated_at,
      'test_ok', c.test_sent_at is not null and c.test_sent_at >= c.content_at, 'test_sent_at', c.test_sent_at, 'test_to', c.test_to,
      'eligible_count', (select count(*) from public.em_audience(c.audience_tag)),
      'stats', (select jsonb_build_object('total', count(*), 'queued', count(*) filter (where s.status in ('queued','sending')), 'sent', count(*) filter (where s.status = 'sent'),
          'failed', count(*) filter (where s.status = 'failed'), 'skipped', count(*) filter (where s.status = 'skipped'),
          'delivered', count(s.delivered_at), 'opened', count(s.opened_at), 'clicked', count(s.clicked_at), 'bounced', count(s.bounced_at), 'complained', count(s.complained_at))
        from public.email_marketing_sends s where s.campaign_id = c.id)) order by c.updated_at desc),'[]'::jsonb) from public.email_marketing_campaigns c),
  'stats', jsonb_build_object(
   'contacts',(select count(*) from public.email_marketing_contacts),
   'subscribed',(select count(*) from public.email_marketing_contacts where consent_status='subscribed'),
   'unsubscribed',(select count(*) from public.email_marketing_contacts where consent_status='unsubscribed'),
   'pending',(select count(*) from public.email_marketing_contacts where consent_status='pending'),
   'campaigns',(select count(*) from public.email_marketing_campaigns)));
end $function$;

-- Campaign drafts: as before, plus the From address. Changing the words means a new test before sending.
drop function if exists public.email_marketing_campaign_save(bigint,text,text,text,text,text,text);
create or replace function public.email_marketing_campaign_save(campaign_id_ bigint, name_ text, subject_ text, preview_text_ text, body_text_ text, audience_tag_ text, status_ text, from_alias_ bigint default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare out_id bigint; c public.email_marketing_campaigns; changed boolean;
begin
 if not public.em_can('manage') then raise exception 'You cannot manage campaigns.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(subject_,''))>200 or char_length(coalesce(preview_text_,''))>240 or char_length(coalesce(body_text_,''))>30000 or char_length(coalesce(audience_tag_,''))>80 then raise exception 'Check the campaign name, subject, preview, message and list lengths.'; end if;
 if status_ not in ('draft','ready','archived') then raise exception 'Choose a valid campaign status.'; end if;
 if status_='ready' and (char_length(trim(coalesce(subject_,'')))=0 or char_length(trim(coalesce(body_text_,'')))=0) then raise exception 'A ready campaign needs a subject and a message.'; end if;
 if from_alias_ is not null and not exists (select 1 from public.hq_mail_aliases where id = from_alias_) then raise exception 'That sending address no longer exists.'; end if;
 if campaign_id_ is null then
  insert into public.email_marketing_campaigns(name,subject,preview_text,body_text,audience_tag,status,from_alias_id) values(trim(name_),trim(subject_),nullif(trim(preview_text_),''),body_text_,nullif(trim(audience_tag_),''),status_,from_alias_) returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,'campaign_created',jsonb_build_object('name',trim(name_),'status',status_));
 else
  select * into c from public.email_marketing_campaigns where id=campaign_id_ for update;
  if not found then raise exception 'Campaign not found.'; end if;
  if c.status in ('scheduled','sending','sent') then raise exception 'This campaign is % and can no longer be changed. Make a copy instead.', case c.status when 'sent' then 'sent' when 'sending' then 'sending' else 'scheduled (cancel it first)' end; end if;
  changed := c.subject is distinct from trim(subject_) or c.body_text is distinct from body_text_ or c.preview_text is distinct from nullif(trim(preview_text_),'') or c.from_alias_id is distinct from from_alias_;
  update public.email_marketing_campaigns set name=trim(name_),subject=trim(subject_),preview_text=nullif(trim(preview_text_),''),body_text=body_text_,audience_tag=nullif(trim(audience_tag_),''),status=status_,from_alias_id=from_alias_,
    content_at = case when changed then now() else content_at end, updated_by=auth.uid(),updated_at=now() where id=campaign_id_ returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,case when status_='archived' then 'campaign_archived' else 'campaign_updated' end,jsonb_build_object('from_status',c.status,'to_status',status_));
 end if;
 return out_id;
end $function$;

-- HQ clients become contacts waiting for consent; they get nothing until someone records that they agreed.
create or replace function public.email_marketing_add_clients()
 returns integer language plpgsql security definer set search_path to '' as $function$
declare n int;
begin
 if not public.em_can('manage') then raise exception 'You cannot manage marketing contacts.' using errcode='42501'; end if;
 insert into public.email_marketing_contacts(email, display_name, tags, consent_status, client_id)
 select lower(btrim(p.email)), nullif(btrim(p.name),''), array['clients'], 'pending', p.id
   from public.profiles p
  where p.role = 'client' and p.email ~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' and char_length(p.email) <= 254
 on conflict ((lower(email))) do nothing;
 get diagnostics n = row_count;
 insert into public.email_marketing_events(kind, detail) values ('clients_added', jsonb_build_object('added', n));
 return n;
end $function$;

-- The words that go out, the same for the test and for everyone.
create or replace function public.em_render(c public.email_marketing_campaigns, k public.email_marketing_contacts)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare a public.hq_mail_aliases; frm text; nm text := coalesce(nullif(split_part(btrim(coalesce(k.display_name,'')), ' ', 1),''), 'there');
  body text; link text := 'https://lytmoz.com/unsubscribe/?t=' || coalesce(k.unsub_token::text, '00000000-0000-0000-0000-000000000000'); org text;
begin
 select * into a from public.hq_mail_aliases where id = c.from_alias_id;
 if not found then select * into a from public.hq_mail_aliases where is_default; end if;
 frm := case when a.id is null then public.mail_from() else a.display_name || ' <' || a.local_part || '@' || public.mail_domain() || '>' end;
 org := coalesce(nullif(btrim(substring(frm from '^(.*)<')),''), 'Lytmoz');
 body := replace(c.body_text, '{name}', nm);
 return jsonb_build_object('from', frm, 'subject', replace(c.subject, '{name}', nm), 'preview', c.preview_text,
   'text', body || E'\n\n--\nYou get this email because you agreed to hear from ' || org || E'.\nUnsubscribe: ' || link,
   'unsubscribe', link, 'org', org, 'body', body);
end $function$;

-- ---------- test, send, schedule, cancel (the owner) ----------
-- the test goes to the owner's own email; the function asks for it, sends it and records it
create or replace function public.em_test_ticket(campaign_id_ bigint)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; me public.profiles; k public.email_marketing_contacts;
begin
 if not public.em_can('send') then raise exception 'Only the owner sends campaigns.' using errcode='42501'; end if;
 if not exists (select 1 from public.integrations where provider='resend' and secret_id is not null) then raise exception 'Email is not connected yet. Add the Resend key in Settings, AI & Integrations.'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_;
 if not found then raise exception 'Campaign not found.'; end if;
 if char_length(btrim(c.subject)) = 0 or char_length(btrim(c.body_text)) = 0 then raise exception 'Add a subject and a message first.'; end if;
 select * into me from public.profiles where id = auth.uid();
 if me.email is null then raise exception 'Your HQ account has no email address for the test.'; end if;
 if public.mail_quota_used(interval '24 hours') >= 100 then raise exception 'HQ has used today''s 100 free emails. Try the test tomorrow.'; end if;
 k.display_name := me.name; k.unsub_token := null;
 return public.em_render(c, k) || jsonb_build_object('to', lower(me.email), 'campaign_id', c.id);
end $function$;

create or replace function public.em_test_done(campaign_id_ bigint, to_ text, ok_ boolean, provider_id_ text, error_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if ok_ then
  update public.email_marketing_campaigns set test_sent_at = now(), test_to = left(to_, 254) where id = campaign_id_;
  -- the test is one email from the free allowance: it is kept in Email & Inbox's Sent list
  insert into public.hq_mail(direction, mailbox, from_addr, to_addrs, subject, body_text, status, provider_id, sent_at)
  select 'out', public.mail_addr(public.mail_from()), public.mail_addr(public.mail_from()), array[left(to_,254)], left('Test: ' || c.subject, 300), left(c.body_text, 200000), 'sent', left(provider_id_, 200), now()
    from public.email_marketing_campaigns c where c.id = campaign_id_;
 end if;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (campaign_id_, 'test_sent', jsonb_build_object('to', to_, 'ok', ok_, 'error', left(error_, 300)));
end $function$;

-- puts everyone in the list in the queue (at the moment sending starts, so consent is checked then)
create or replace function public.em_queue(campaign_id_ bigint)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int;
begin
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 insert into public.email_marketing_sends(campaign_id, contact_id, email)
 select c.id, a.id, a.email from public.em_audience(c.audience_tag) a on conflict (campaign_id, contact_id) do nothing;
 get diagnostics n = row_count;
 update public.email_marketing_campaigns set status = 'sending', started_at = coalesce(started_at, now()), updated_at = now() where id = c.id;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_started', jsonb_build_object('people', n));
 if n = 0 then update public.email_marketing_campaigns set status = 'sent', finished_at = now() where id = c.id; end if;
 return n;
end $function$;

-- asks the campaign-send function to work now (sending, and reading results back)
create or replace function public.em_kick()
 returns void language plpgsql security definer set search_path to '' as $function$
declare s public.email_marketing_settings; hook text;
begin
 begin
  select * into s from public.email_marketing_settings where id = 1;
  select decrypted_secret into hook from vault.decrypted_secrets where id = s.hook_secret_id;
  perform net.http_post(url := s.function_url, body := jsonb_build_object('action', 'run'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-campaign-hook', hook), timeout_milliseconds := 60000);
 exception when others then raise warning 'campaign run not started: %', sqlerrm;
 end;
end $function$;

create or replace function public.email_marketing_send(campaign_id_ bigint, at_ timestamptz default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int; people int;
begin
 if not public.em_can('send') then raise exception 'Only the owner sends campaigns.' using errcode='42501'; end if;
 if not exists (select 1 from public.integrations where provider='resend' and secret_id is not null) then raise exception 'Email is not connected yet. Add the Resend key in Settings, AI & Integrations.'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 if not found then raise exception 'Campaign not found.'; end if;
 if c.status not in ('draft','ready','cancelled') then raise exception 'This campaign has already been sent or scheduled.'; end if;
 if char_length(btrim(c.subject)) = 0 or char_length(btrim(c.body_text)) = 0 then raise exception 'Add a subject and a message first.'; end if;
 if c.test_sent_at is null or c.test_sent_at < c.content_at then raise exception 'Send yourself a test of this version first.'; end if;
 select count(*) into people from public.em_audience(c.audience_tag);
 if people = 0 then raise exception 'Nobody in this list has agreed to get emails yet.'; end if;
 if at_ is not null and at_ > now() + interval '2 minutes' then
  if at_ > now() + interval '60 days' then raise exception 'Choose a time within the next 60 days.'; end if;
  update public.email_marketing_campaigns set status = 'scheduled', scheduled_at = at_, sent_by = auth.uid(), updated_at = now() where id = c.id;
  insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_scheduled', jsonb_build_object('at', at_, 'people', people));
  return jsonb_build_object('status', 'scheduled', 'at', at_, 'people', people);
 end if;
 update public.email_marketing_campaigns set sent_by = auth.uid(), scheduled_at = null where id = c.id;
 n := public.em_queue(c.id);
 perform public.em_kick();
 return jsonb_build_object('status', 'sending', 'people', n, 'budget', public.email_marketing_budget());
end $function$;

create or replace function public.email_marketing_cancel(campaign_id_ bigint)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int;
begin
 if not public.em_can('send') then raise exception 'Only the owner sends campaigns.' using errcode='42501'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 if not found or c.status not in ('scheduled','sending') then raise exception 'Only a scheduled or sending campaign can be stopped.'; end if;
 update public.email_marketing_sends set status = 'skipped', error = 'Stopped before it was sent.' where campaign_id = c.id and status = 'queued';
 get diagnostics n = row_count;
 update public.email_marketing_campaigns set status = case when c.status = 'scheduled' then 'cancelled' else 'sent' end, finished_at = case when c.status = 'sending' then now() end, scheduled_at = null, updated_at = now() where id = c.id;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_cancelled', jsonb_build_object('not_sent', n));
 return jsonb_build_object('not_sent', n);
end $function$;

-- ---------- unsubscribe (visitors, from the link in the email) ----------
create or replace function public.email_marketing_unsub_info(token_ uuid)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('email', regexp_replace(c.email, '^(.).*(@.*)$', '\1•••\2'), 'unsubscribed', c.consent_status = 'unsubscribed',
   'org', coalesce((select display_name from public.hq_mail_aliases where is_default), 'Lytmoz'))
 from public.email_marketing_contacts c where c.unsub_token = token_;
$function$;

create or replace function public.email_marketing_unsubscribe(token_ uuid)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_contacts;
begin
 select * into c from public.email_marketing_contacts where unsub_token = token_ for update;
 if not found then raise exception 'This unsubscribe link is not valid.'; end if;
 if c.consent_status <> 'unsubscribed' then
  update public.email_marketing_contacts set consent_status = 'unsubscribed', unsubscribed_at = now(), consent_source = 'Unsubscribe link in an email', updated_at = now(), updated_by = null where id = c.id;
  update public.email_marketing_sends set status = 'skipped', error = 'Unsubscribed before it was sent.' where contact_id = c.id and status = 'queued';
  insert into public.email_marketing_events(contact_id, actor, kind, detail) values (c.id, null, 'unsubscribed_by_link', '{}'::jsonb);
 end if;
 return jsonb_build_object('ok', true, 'email', regexp_replace(c.email, '^(.).*(@.*)$', '\1•••\2'));
end $function$;

-- ---------- the sending job (service role only: the campaign-send function) ----------
create or replace function public.em_hook()
 returns text language sql stable security definer set search_path to '' as $function$
 select decrypted_secret from vault.decrypted_secrets where id = (select hook_secret_id from public.email_marketing_settings where id = 1);
$function$;

-- due scheduled campaigns start; then the next emails within today's allowance are handed out
create or replace function public.em_claim(max_ int)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c record; left_ int; out_ jsonb := '[]'::jsonb; r record; mine bigint[] := '{}';
begin
 for c in select id from public.email_marketing_campaigns where status = 'scheduled' and scheduled_at <= now() order by scheduled_at loop
  perform public.em_queue(c.id);
 end loop;
 update public.email_marketing_sends set status = 'queued', error = 'Retrying.' where status = 'sending' and queued_at < now() - interval '15 minutes' and provider_id is null and attempts < 3;
 left_ := least(greatest(coalesce(max_, 50), 0), 50, (public.email_marketing_budget() ->> 'campaign_left')::int);
 if left_ <= 0 then return jsonb_build_object('items', out_, 'budget', public.email_marketing_budget()); end if;
 for r in
  select s.id from public.email_marketing_sends s join public.email_marketing_campaigns cm on cm.id = s.campaign_id
   where s.status = 'queued' and cm.status = 'sending' order by cm.started_at, s.id limit left_ for update of s skip locked
 loop
  update public.email_marketing_sends set status = 'sending', attempts = attempts + 1, queued_at = now() where id = r.id;
  mine := mine || r.id;
 end loop;
 select coalesce(jsonb_agg(jsonb_build_object('send_id', s.id, 'to', s.email) || public.em_render(cm, k)), '[]'::jsonb) into out_
   from public.email_marketing_sends s join public.email_marketing_campaigns cm on cm.id = s.campaign_id join public.email_marketing_contacts k on k.id = s.contact_id
  where s.id = any(mine) and k.consent_status = 'subscribed'; -- only what this run took, so two runs never send the same email
 -- anyone who stopped agreeing since the queue was made is skipped
 update public.email_marketing_sends s set status = 'skipped', error = 'No longer subscribed.' from public.email_marketing_contacts k
  where k.id = s.contact_id and s.id = any(mine) and k.consent_status <> 'subscribed';
 return jsonb_build_object('items', out_, 'budget', public.email_marketing_budget());
end $function$;

create or replace function public.em_sent(results jsonb)
 returns void language plpgsql security definer set search_path to '' as $function$
declare x jsonb; c record;
begin
 for x in select value from jsonb_array_elements(coalesce(results, '[]'::jsonb)) loop
  if coalesce((x ->> 'ok')::boolean, false) then
   update public.email_marketing_sends set status = 'sent', provider_id = left(x ->> 'provider_id', 200), sent_at = now(), error = null where id = (x ->> 'send_id')::bigint and status = 'sending';
  elsif coalesce((x ->> 'retry')::boolean, false) then
   update public.email_marketing_sends set status = case when attempts >= 3 then 'failed' else 'queued' end, error = left(x ->> 'error', 300) where id = (x ->> 'send_id')::bigint and status = 'sending';
  else
   update public.email_marketing_sends set status = 'failed', error = left(coalesce(x ->> 'error', 'Resend did not take it.'), 300) where id = (x ->> 'send_id')::bigint and status = 'sending';
  end if;
 end loop;
 for c in select cm.id from public.email_marketing_campaigns cm where cm.status = 'sending'
   and not exists (select 1 from public.email_marketing_sends s where s.campaign_id = cm.id and s.status in ('queued','sending')) loop
  update public.email_marketing_campaigns set status = 'sent', finished_at = now() where id = c.id;
  insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_finished',
    (select jsonb_build_object('sent', count(*) filter (where status = 'sent'), 'failed', count(*) filter (where status = 'failed')) from public.email_marketing_sends where campaign_id = c.id));
 end loop;
end $function$;

-- emails to read results for: sent in the last 7 days, not final, not read in the last 2 hours
create or replace function public.em_to_check(max_ int)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select coalesce(jsonb_agg(jsonb_build_object('send_id', id, 'provider_id', provider_id)), '[]'::jsonb) from (
  select id, provider_id from public.email_marketing_sends
   where status = 'sent' and provider_id is not null and sent_at > now() - interval '7 days'
     and coalesce(last_event, '') not in ('bounced', 'complained') and (checked_at is null or checked_at < now() - interval '2 hours')
   order by checked_at nulls first, sent_at limit greatest(1, least(coalesce(max_, 30), 60))) t;
$function$;

create or replace function public.em_events(results jsonb)
 returns void language plpgsql security definer set search_path to '' as $function$
declare x jsonb; e text; s public.email_marketing_sends;
begin
 for x in select value from jsonb_array_elements(coalesce(results, '[]'::jsonb)) loop
  e := lower(left(coalesce(x ->> 'event', ''), 40));
  update public.email_marketing_sends set checked_at = now(), last_event = coalesce(nullif(e, ''), last_event),
    delivered_at = case when e in ('delivered','opened','clicked','complained') then coalesce(delivered_at, now()) else delivered_at end,
    opened_at = case when e in ('opened','clicked') then coalesce(opened_at, now()) else opened_at end,
    clicked_at = case when e = 'clicked' then coalesce(clicked_at, now()) else clicked_at end,
    bounced_at = case when e = 'bounced' then coalesce(bounced_at, now()) else bounced_at end,
    complained_at = case when e = 'complained' then coalesce(complained_at, now()) else complained_at end
   where id = (x ->> 'send_id')::bigint returning * into s;
  -- a bounce or a spam complaint stops future campaigns to that address
  if e in ('bounced', 'complained') and s.contact_id is not null then
   update public.email_marketing_contacts set consent_status = case when e = 'bounced' then 'bounced' else 'complaint' end, updated_at = now()
    where id = s.contact_id and consent_status = 'subscribed';
   if found then insert into public.email_marketing_events(contact_id, campaign_id, actor, kind, detail) values (s.contact_id, s.campaign_id, null, case when e = 'bounced' then 'bounced' else 'complaint' end, '{}'::jsonb); end if;
  end if;
 end loop;
end $function$;

create or replace function public.em_run_note(note_ text)
 returns void language sql security definer set search_path to '' as $function$
 update public.email_marketing_settings set last_run_at = now(), last_run_note = left(note_, 300) where id = 1;
$function$;

-- every 10 minutes: work only when something is waiting
create or replace function public.em_tick()
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if exists (select 1 from public.email_marketing_campaigns where status = 'sending' or (status = 'scheduled' and scheduled_at <= now()))
    or exists (select 1 from public.email_marketing_sends where status = 'sent' and sent_at > now() - interval '7 days' and coalesce(last_event,'') not in ('bounced','complained') and (checked_at is null or checked_at < now() - interval '2 hours')) then
  perform public.em_kick();
 end if;
end $function$;
select cron.schedule('email-campaigns', '*/10 * * * *', 'select public.em_tick()');

-- ---------- grants ----------
revoke all on function public.mail_quota_used(interval), public.email_marketing_budget(), public.em_can(text), public.em_audience(text), public.email_marketing_add_clients(),
  public.em_render(public.email_marketing_campaigns, public.email_marketing_contacts), public.em_test_ticket(bigint), public.em_test_done(bigint,text,boolean,text,text),
  public.em_queue(bigint), public.em_kick(), public.email_marketing_send(bigint,timestamptz), public.email_marketing_cancel(bigint),
  public.email_marketing_unsub_info(uuid), public.email_marketing_unsubscribe(uuid), public.em_hook(), public.em_claim(int), public.em_sent(jsonb),
  public.em_to_check(int), public.em_events(jsonb), public.em_run_note(text), public.em_tick(), public.em_consent_guard(),
  public.email_marketing_campaign_save(bigint,text,text,text,text,text,text,bigint) from public, anon, authenticated;
grant execute on function public.email_marketing_add_clients(), public.em_test_ticket(bigint), public.email_marketing_send(bigint,timestamptz), public.email_marketing_cancel(bigint),
  public.email_marketing_campaign_save(bigint,text,text,text,text,text,text,bigint), public.em_can(text) to authenticated;
grant execute on function public.email_marketing_unsub_info(uuid), public.email_marketing_unsubscribe(uuid) to anon, authenticated;
grant execute on function public.em_hook(), public.em_claim(int), public.em_sent(jsonb), public.em_to_check(int), public.em_events(jsonb), public.em_run_note(text),
  public.em_test_done(bigint,text,boolean,text,text), public.em_render(public.email_marketing_campaigns, public.email_marketing_contacts) to service_role;
grant execute on function public.email_marketing_context() to authenticated;
