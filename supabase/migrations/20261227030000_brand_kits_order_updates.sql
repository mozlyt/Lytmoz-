-- Brand kits for email, and order updates for buyers (27 Dec 2026, owner's request of 26 Dec).
--  1. Each company HQ sends email for (lytmoz.com, mozlyt.com) has a brand kit: logo, colours, fonts and footer. It is a
--     Design Studio brand kit with an email look added, so designs and emails share one kit.
--  2. Email Marketing works per company: a campaign belongs to one company, goes out from that company's address with its
--     brand kit and its own Resend key, and reaches only people who agreed to hear from that company.
--     Whoever the owner gives "Send email campaigns" (emailmarketing.send) can send; before, only the owner could.
--  3. Each Resend account has its own free allowance (100 a day, 3,000 a month). MOZLYT's mail now counts against
--     MOZLYT's account, not Lytmoz's.
--  4. Order updates: when a buyer's order moves (received, confirmed, paid, on its way, delivered, cancelled), HQ
--     emails the buyer from the company's support address with a link to follow the order. They stay OFF until the
--     owner switches them on, and then only orders placed after that moment get them.
-- Nothing here sends anything by itself while order updates are off and no campaign is sent.

begin;

-- ---------- 1. brand kits for email ----------
alter table public.design_brand_kits add column mail_domain text unique references public.hq_mail_domains(domain) on delete set null;
alter table public.design_brand_kits add column email_style jsonb not null default '{}'::jsonb check (jsonb_typeof(email_style) = 'object');

insert into public.org_permissions(key, description, app_no, sensitivity) values
 ('emailmarketing.send', 'Send email campaigns (after a test) and stop them', 58, 'normal')
on conflict(key) do update set description = excluded.description, app_no = excluded.app_no, sensitivity = excluded.sensitivity;

-- the two companies' kits, from their design standards (MOZLYT: docs/design-standard.md, public palette of 26 Dec)
insert into public.design_brand_kits(name, colors, heading_font, body_font, logos, contact, mail_domain, email_style, created_by, updated_by)
select 'MOZLYT', '["#0F4C3A","#F8F7F4","#FFFFFF","#E8F1EE","#C99A49","#1C2421","#5C6864","#E2E0DB"]'::jsonb, 'Georgia', 'Arial', '[]'::jsonb,
  'MOZLYT · WhatsApp +233 53 872 9743 · mozlyt.com', 'mozlyt.com',
  jsonb_build_object('main', '#0F4C3A', 'accent', '#C99A49', 'background', '#F8F7F4', 'card', '#FFFFFF', 'soft', '#E8F1EE', 'text', '#1C2421', 'muted', '#5C6864',
    'line', '#E2E0DB', 'button', 'outline', 'logo_url', 'https://mozlyt.com/img/logo.png', 'wordmark', 'MOZLYT', 'website', 'https://mozlyt.com',
    'whatsapp', '+233538729743', 'footer', 'MOZLYT · Accra, Ghana'), null, null
where exists (select 1 from public.hq_mail_domains where domain = 'mozlyt.com')
  and not exists (select 1 from public.design_brand_kits where mail_domain = 'mozlyt.com');

insert into public.design_brand_kits(name, colors, heading_font, body_font, logos, contact, mail_domain, email_style, created_by, updated_by)
select 'Lytmoz', '["#C98A5E","#1A1715","#F4EFE7","#FFFFFF","#4A423A","#6B625A","#E6DED2"]'::jsonb, 'Georgia', 'Arial', '[]'::jsonb,
  'Lytmoz · lytmoz.com', d.domain,
  jsonb_build_object('main', '#1A1715', 'accent', '#C98A5E', 'background', '#F4EFE7', 'card', '#FFFFFF', 'soft', '#F4EFE7', 'text', '#2B2118', 'muted', '#6B625A',
    'line', '#E6DED2', 'button', 'filled', 'logo_url', 'https://lytmoz.com/assets/icon-192.png', 'wordmark', 'Lytmoz', 'website', 'https://lytmoz.com',
    'whatsapp', '', 'footer', 'Lytmoz · Accra, Ghana'), null, null
from public.hq_mail_domains d where d.is_main and not exists (select 1 from public.design_brand_kits where mail_domain = d.domain);

-- the kit for a domain, with every value filled in (a missing kit falls back to plain, readable colours)
create or replace function public.email_brand(domain_ text)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('main', '#1C2421', 'accent', '#C99A49', 'background', '#F6F6F4', 'card', '#FFFFFF', 'soft', '#F0F0EC', 'text', '#1C2421',
    'muted', '#5C6864', 'line', '#E2E0DB', 'button', 'filled', 'logo_url', '', 'wordmark', coalesce(d.brand, 'HQ'), 'website', '', 'whatsapp', '', 'footer', coalesce(d.brand, ''))
   || coalesce((select k.email_style from public.design_brand_kits k where k.mail_domain = d.domain and k.active), '{}'::jsonb)
   || jsonb_build_object('domain', d.domain, 'brand', d.brand, 'provider', d.key_provider,
        'heading_font', coalesce((select k.heading_font from public.design_brand_kits k where k.mail_domain = d.domain and k.active), 'Georgia'),
        'body_font', coalesce((select k.body_font from public.design_brand_kits k where k.mail_domain = d.domain and k.active), 'Arial'),
        'contact', coalesce((select k.contact from public.design_brand_kits k where k.mail_domain = d.domain and k.active), ''),
        'kit_id', (select k.id from public.design_brand_kits k where k.mail_domain = d.domain))
 from public.hq_mail_domains d where d.domain = coalesce(domain_, (select domain from public.hq_mail_domains where is_main));
$function$;

create or replace function public.em_esc(s text)
 returns text language sql immutable set search_path to '' as $function$
 select replace(replace(replace(replace(replace(coalesce(s, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');
$function$;

-- the message as written, as safe HTML: paragraphs, line breaks and web links; nothing else from the text becomes HTML
create or replace function public.em_body_html(text_ text, link_colour text)
 returns text language sql immutable set search_path to '' as $function$
 select coalesce(string_agg('<p style="margin:0 0 16px;line-height:1.6">' ||
   replace(regexp_replace(public.em_esc(btrim(p)), '(https?://[^\s<>"'']+[^\s<>"''.,;:!?)])', '<a href="\1" style="color:' || link_colour || '">\1</a>', 'g'), E'\n', '<br>') || '</p>', '' order by n), '')
 from regexp_split_to_table(replace(coalesce(text_, ''), E'\r\n', E'\n'), E'\n{2,}') with ordinality t(p, n) where btrim(p) <> '';
$function$;

-- one email in a company's look. body_ is already safe HTML (from em_body_html or built here); button and note are text.
create or replace function public.em_layout(kit jsonb, preview_ text, heading_ text, body_ text, button_label_ text, button_url_ text, note_ text)
 returns text language plpgsql immutable set search_path to '' as $function$
declare e text; head text; btn text := ''; hf text; bf text; logo text := '';
begin
 hf := public.em_esc(kit->>'heading_font') || ',Georgia,''Times New Roman'',serif'; bf := public.em_esc(kit->>'body_font') || ',Arial,Helvetica,sans-serif';
 if coalesce(kit->>'logo_url', '') ~ '^https://[^\s"<>'']+$' then
  logo := '<img src="' || (kit->>'logo_url') || '" width="40" height="40" alt="" style="display:inline-block;vertical-align:middle;border:0;width:40px;height:40px;margin-right:10px">';
 end if;
 head := '<tr><td style="padding:0 4px 16px"><a href="' || public.em_esc(coalesce(nullif(kit->>'website', ''), '#')) || '" style="text-decoration:none">' || logo ||
   '<span style="font:700 22px/1 ' || hf || ';letter-spacing:.06em;color:' || (kit->>'main') || ';vertical-align:middle">' || public.em_esc(kit->>'wordmark') || '</span></a></td></tr>';
 if coalesce(button_label_, '') <> '' and coalesce(button_url_, '') ~ '^https://[^\s"<>'']+$' then
  btn := '<p style="margin:22px 0 4px"><a href="' || button_url_ || '" style="display:inline-block;padding:13px 26px;border-radius:999px;text-decoration:none;font:700 15px/1 ' || bf || ';' ||
    case when kit->>'button' = 'outline' then 'background:' || (kit->>'card') || ';color:' || (kit->>'main') || ';border:2px solid ' || (kit->>'main')
         else 'background:' || (kit->>'main') || ';color:#ffffff;border:2px solid ' || (kit->>'main') end || '">' || public.em_esc(button_label_) || '</a></p>';
 end if;
 e := '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light only"><title>' ||
   public.em_esc(coalesce(heading_, kit->>'brand')) || '</title></head><body style="margin:0;padding:0;background:' || (kit->>'background') || '">' ||
   case when coalesce(preview_, '') <> '' then '<div style="display:none;max-height:0;overflow:hidden;opacity:0">' || public.em_esc(preview_) || '</div>' else '' end ||
   '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:' || (kit->>'background') || '"><tr><td align="center" style="padding:26px 12px">' ||
   '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px">' || head ||
   '<tr><td style="background:' || (kit->>'card') || ';border:1px solid ' || (kit->>'line') || ';border-radius:18px;padding:26px 24px;font:16px/1.6 ' || bf || ';color:' || (kit->>'text') || '">' ||
   case when coalesce(heading_, '') <> '' then '<h1 style="margin:0 0 14px;font:700 23px/1.3 ' || hf || ';color:' || (kit->>'text') || '">' || public.em_esc(heading_) || '</h1>' else '' end ||
   coalesce(body_, '') || btn || '</td></tr>' ||
   '<tr><td style="padding:16px 8px 0;font:12.5px/1.6 ' || bf || ';color:' || (kit->>'muted') || '">' ||
   case when coalesce(note_, '') <> '' then public.em_esc(note_) || '<br>' else '' end ||
   public.em_esc(nullif(kit->>'contact', '')) || case when coalesce(kit->>'contact', '') <> '' then '<br>' else '' end ||
   public.em_esc(kit->>'footer') || '</td></tr></table></td></tr></table></body></html>';
 return e;
end $function$;

-- ---------- 2. campaigns per company ----------
alter table public.email_marketing_contacts add column brand_domain text references public.hq_mail_domains(domain);
update public.email_marketing_contacts set brand_domain = (select domain from public.hq_mail_domains where is_main) where brand_domain is null;
alter table public.email_marketing_contacts alter column brand_domain set not null;
drop index public.email_marketing_contacts_email_key;
create unique index email_marketing_contacts_email_key on public.email_marketing_contacts(lower(email), brand_domain);

alter table public.email_marketing_campaigns add column brand_domain text references public.hq_mail_domains(domain);
update public.email_marketing_campaigns c set brand_domain = coalesce((select a.domain from public.hq_mail_aliases a where a.id = c.from_alias_id), (select domain from public.hq_mail_domains where is_main))
 where brand_domain is null;
alter table public.email_marketing_campaigns alter column brand_domain set not null;

-- ---------- 3. each Resend account's own allowance ----------
-- What a Resend key has handled: mail sent from its domains, campaign emails of its companies, and (main key only)
-- mail that Resend received. Mail that Cloudflare received costs nothing.
create or replace function public.mail_quota_for(provider_ text, since interval)
 returns integer language sql stable security definer set search_path to '' as $function$
 select ((select count(*) from public.hq_mail m where m.created_at > now() - since
           and ((m.direction = 'out' and m.status in ('sent','sending')
                 and coalesce((select d.key_provider from public.hq_mail_domains d where d.domain = lower(split_part(m.from_addr, '@', 2))), 'resend') = provider_)
             or (provider_ = 'resend' and m.direction = 'in' and coalesce(m.provider_id,'') not like 'cf:%')))
       + (select count(*) from public.email_marketing_sends s join public.email_marketing_campaigns c on c.id = s.campaign_id
           where s.status in ('sent','sending') and coalesce(s.sent_at, s.queued_at) > now() - since
             and coalesce((select d.key_provider from public.hq_mail_domains d where d.domain = c.brand_domain), 'resend') = provider_))::int;
$function$;


-- the main company's allowance: the old name keeps meaning Lytmoz's account
create or replace function public.mail_quota_used(since interval)
 returns integer language sql stable security definer set search_path to '' as $function$
 select public.mail_quota_for((select key_provider from public.hq_mail_domains where is_main), since);
$function$;

create or replace function public.em_can(what text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and case what
   when 'view' then public.is_admin() or public.has_permission('emailmarketing.view') or public.has_permission('emailmarketing.manage') or public.has_permission('emailmarketing.send')
   when 'manage' then public.is_admin() or public.has_permission('emailmarketing.manage')
   when 'send' then public.is_admin() or public.has_permission('emailmarketing.send')
   when 'brand' then public.is_admin() or public.has_permission('emailmarketing.manage') or public.has_permission('design.templates')
   else false end;
$function$;

-- people a campaign may go to: agreed to hear from that company, still subscribed, in the chosen list
create or replace function public.em_audience(tag_ text, brand_ text)
 returns setof public.email_marketing_contacts language sql stable security definer set search_path to '' as $function$
 select c.* from public.email_marketing_contacts c
 where c.brand_domain = coalesce(brand_, (select domain from public.hq_mail_domains where is_main))
   and c.consent_status = 'subscribed' and c.consented_at is not null and nullif(btrim(coalesce(c.consent_source,'')),'') is not null
   and (nullif(btrim(coalesce(tag_,'')),'') is null or tag_ = any(c.tags));
$function$;
create or replace function public.em_audience(tag_ text)
 returns setof public.email_marketing_contacts language sql stable security definer set search_path to '' as $function$
 select * from public.em_audience(tag_, null);
$function$;

-- a company's allowance for campaigns today (leaves its daily reserve for everyday email and order updates)
create or replace function public.email_marketing_budget(provider_ text)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('provider', provider_, 'day_limit', 100, 'month_limit', 3000, 'reserve', s.reserve,
   'day_used', public.mail_quota_for(provider_, interval '24 hours'), 'month_used', public.mail_quota_for(provider_, interval '30 days'),
   'campaign_left', greatest(0, least(100 - s.reserve - public.mail_quota_for(provider_, interval '24 hours'), 3000 - public.mail_quota_for(provider_, interval '30 days'))),
   'queued', (select count(*) from public.email_marketing_sends x join public.email_marketing_campaigns c on c.id = x.campaign_id
              where x.status = 'queued' and coalesce((select d.key_provider from public.hq_mail_domains d where d.domain = c.brand_domain), 'resend') = provider_))
 from public.email_marketing_settings s where s.id = 1;
$function$;
create or replace function public.email_marketing_budget()
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select public.email_marketing_budget((select key_provider from public.hq_mail_domains where is_main));
$function$;

-- the words that go out, the same for the test and for everyone, in the company's look
create or replace function public.em_render(c public.email_marketing_campaigns, k public.email_marketing_contacts)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare a public.hq_mail_aliases; kit jsonb := public.email_brand(c.brand_domain); frm text; nm text := coalesce(nullif(split_part(btrim(coalesce(k.display_name,'')), ' ', 1),''), 'there');
  body text; link text := 'https://lytmoz.com/unsubscribe/?t=' || coalesce(k.unsub_token::text, '00000000-0000-0000-0000-000000000000'); org text := kit->>'brand';
begin
 select * into a from public.hq_mail_aliases where id = c.from_alias_id and domain = c.brand_domain;
 if not found then select * into a from public.hq_mail_aliases where domain = c.brand_domain order by is_default desc, (local_part = 'info') desc, id limit 1; end if;
 frm := case when a.id is null then public.mail_from() else a.display_name || ' <' || a.local_part || '@' || a.domain || '>' end;
 body := replace(c.body_text, '{name}', nm);
 return jsonb_build_object('from', frm, 'subject', replace(c.subject, '{name}', nm), 'preview', c.preview_text,
   'text', body || E'\n\n--\nYou get this email because you agreed to hear from ' || org || E'.\nUnsubscribe: ' || link,
   'html', public.em_layout(kit, c.preview_text, null, public.em_body_html(body, kit->>'main'), null, null,
             'You get this email because you agreed to hear from ' || org || '. Unsubscribe: ' || link),
   'unsubscribe', link, 'org', org, 'body', body, 'provider', kit->>'provider');
end $function$;

-- a preview of a campaign in its company's look (staff who can see Email Marketing)
create or replace function public.email_marketing_preview(brand_ text, subject_ text, preview_text_ text, body_text_ text)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; k public.email_marketing_contacts;
begin
 if not public.em_can('view') then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 if not exists (select 1 from public.hq_mail_domains where domain = brand_) then raise exception 'Choose the company.'; end if;
 c.brand_domain := brand_; c.subject := left(coalesce(subject_, ''), 200); c.preview_text := left(preview_text_, 240); c.body_text := left(coalesce(body_text_, ''), 30000);
 k.display_name := 'Ama'; k.unsub_token := null;
 return public.em_render(c, k);
end $function$;

-- the test goes to the sender's own email
create or replace function public.em_test_ticket(campaign_id_ bigint)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; me public.profiles; k public.email_marketing_contacts; p text;
begin
 if not public.em_can('send') then raise exception 'You cannot send campaigns. The owner gives that right in Position catalogue.' using errcode='42501'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_;
 if not found then raise exception 'Campaign not found.'; end if;
 p := public.email_brand(c.brand_domain)->>'provider';
 if not exists (select 1 from public.integrations where provider = p and secret_id is not null) then raise exception 'This company''s email is not connected yet. The owner adds its Resend key.'; end if;
 if char_length(btrim(c.subject)) = 0 or char_length(btrim(c.body_text)) = 0 then raise exception 'Add a subject and a message first.'; end if;
 select * into me from public.profiles where id = auth.uid();
 if me.email is null then raise exception 'Your HQ account has no email address for the test.'; end if;
 if public.mail_quota_for(p, interval '24 hours') >= 100 then raise exception 'Today''s 100 free emails for this company are used. Try the test tomorrow.'; end if;
 k.display_name := me.name; k.unsub_token := null;
 return public.em_render(c, k) || jsonb_build_object('to', lower(me.email), 'campaign_id', c.id);
end $function$;

create or replace function public.em_test_done(campaign_id_ bigint, to_ text, ok_ boolean, provider_id_ text, error_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; r jsonb; k public.email_marketing_contacts;
begin
 select * into c from public.email_marketing_campaigns where id = campaign_id_;
 if ok_ and found then
  update public.email_marketing_campaigns set test_sent_at = now(), test_to = left(to_, 254) where id = campaign_id_;
  k.unsub_token := null; r := public.em_render(c, k);
  -- the test is one email from that company's free allowance: it is kept in Email & Inbox's Sent list
  insert into public.hq_mail(direction, mailbox, from_addr, to_addrs, subject, body_text, status, provider_id, sent_at)
  values ('out', public.mail_addr(r->>'from'), public.mail_addr(r->>'from'), array[left(to_,254)], left('Test: ' || c.subject, 300), left(c.body_text, 200000), 'sent', left(provider_id_, 200), now());
 end if;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (campaign_id_, 'test_sent', jsonb_build_object('to', to_, 'ok', ok_, 'error', left(error_, 300)));
end $function$;

-- drafts: as before, plus the company. The From address must be one of that company's addresses.
drop function if exists public.email_marketing_campaign_save(bigint,text,text,text,text,text,text,bigint);
create or replace function public.email_marketing_campaign_save(campaign_id_ bigint, name_ text, subject_ text, preview_text_ text, body_text_ text, audience_tag_ text, status_ text,
  from_alias_ bigint default null, brand_ text default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare out_id bigint; c public.email_marketing_campaigns; changed boolean; br text;
begin
 if not public.em_can('manage') then raise exception 'You cannot manage campaigns.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(subject_,''))>200 or char_length(coalesce(preview_text_,''))>240 or char_length(coalesce(body_text_,''))>30000 or char_length(coalesce(audience_tag_,''))>80 then raise exception 'Check the campaign name, subject, preview, message and list lengths.'; end if;
 if status_ not in ('draft','ready','archived') then raise exception 'Choose a valid campaign status.'; end if;
 if status_='ready' and (char_length(trim(coalesce(subject_,'')))=0 or char_length(trim(coalesce(body_text_,'')))=0) then raise exception 'A ready campaign needs a subject and a message.'; end if;
 if campaign_id_ is not null then select * into c from public.email_marketing_campaigns where id = campaign_id_ for update; if not found then raise exception 'Campaign not found.'; end if; end if;
 br := coalesce(nullif(btrim(brand_), ''), (select domain from public.hq_mail_aliases where id = from_alias_), c.brand_domain, (select domain from public.hq_mail_domains where is_main));
 if not exists (select 1 from public.hq_mail_domains where domain = br) then raise exception 'Choose the company this email is from.'; end if;
 if from_alias_ is not null and not exists (select 1 from public.hq_mail_aliases where id = from_alias_) then raise exception 'That sending address no longer exists.'; end if;
 if from_alias_ is not null and not exists (select 1 from public.hq_mail_aliases where id = from_alias_ and domain = br) then raise exception 'Choose an address of the same company.'; end if;
 if campaign_id_ is null then
  insert into public.email_marketing_campaigns(name,subject,preview_text,body_text,audience_tag,status,from_alias_id,brand_domain) values(trim(name_),trim(subject_),nullif(trim(preview_text_),''),body_text_,nullif(trim(audience_tag_),''),status_,from_alias_,br) returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,'campaign_created',jsonb_build_object('name',trim(name_),'status',status_,'brand',br));
 else
  if c.status in ('scheduled','sending','sent') then raise exception 'This campaign is % and can no longer be changed. Make a copy instead.', case c.status when 'sent' then 'sent' when 'sending' then 'sending' else 'scheduled (cancel it first)' end; end if;
  changed := c.subject is distinct from trim(subject_) or c.body_text is distinct from body_text_ or c.preview_text is distinct from nullif(trim(preview_text_),'') or c.from_alias_id is distinct from from_alias_ or c.brand_domain is distinct from br;
  update public.email_marketing_campaigns set name=trim(name_),subject=trim(subject_),preview_text=nullif(trim(preview_text_),''),body_text=body_text_,audience_tag=nullif(trim(audience_tag_),''),status=status_,from_alias_id=from_alias_,brand_domain=br,
    content_at = case when changed then now() else content_at end, updated_by=auth.uid(),updated_at=now() where id=campaign_id_ returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,case when status_='archived' then 'campaign_archived' else 'campaign_updated' end,jsonb_build_object('from_status',c.status,'to_status',status_));
 end if;
 return out_id;
end $function$;

-- contacts: as before, plus which company they agreed to hear from
drop function if exists public.email_marketing_contact_save(bigint,text,text,text[],text,text,timestamptz);
create or replace function public.email_marketing_contact_save(contact_id_ bigint, email_ text, name_ text, tags_ text[], consent_status_ text, consent_source_ text, consented_at_ timestamptz,
  brand_ text default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare out_id bigint; old public.email_marketing_contacts; normalized text:=lower(trim(coalesce(email_,''))); br text;
begin
 if not (public.is_admin() or public.has_permission('emailmarketing.manage')) or not public.is_staff() then raise exception 'You cannot manage marketing contacts.' using errcode='42501'; end if;
 if normalized !~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' or char_length(normalized)>254 then raise exception 'Enter a valid email address.'; end if;
 if char_length(coalesce(name_,''))>160 or char_length(coalesce(consent_source_,''))>240 then raise exception 'A contact field is too long.'; end if;
 if consent_status_ not in ('pending','subscribed','unsubscribed','bounced','complaint') then raise exception 'Choose a valid consent status.'; end if;
 if coalesce(array_length(tags_,1),0)>12 or exists(select 1 from unnest(coalesce(tags_,'{}')) t where char_length(t)>80 or char_length(trim(t))=0) then raise exception 'Use up to 12 valid tags.'; end if;
 if consent_status_='subscribed' and (consented_at_ is null or char_length(trim(coalesce(consent_source_,'')))=0 or consented_at_>now()+interval '5 minutes') then raise exception 'A subscribed contact requires a consent timestamp and source.'; end if;
 if contact_id_ is not null then select * into old from public.email_marketing_contacts where id = contact_id_ for update; if not found then raise exception 'Contact not found.'; end if; end if;
 br := coalesce(nullif(btrim(brand_), ''), old.brand_domain, (select domain from public.hq_mail_domains where is_main));
 if not exists (select 1 from public.hq_mail_domains where domain = br) then raise exception 'Choose the company they agreed to hear from.'; end if;
 if old.id is not null and old.brand_domain <> br and old.consent_status = 'subscribed' then raise exception 'Agreeing to hear from one company is not agreeing to another. Add them again under the other company.'; end if;
 if consent_status_='unsubscribed' and coalesce(old.consent_status, '') <> 'unsubscribed' and char_length(trim(coalesce(consent_source_,'')))=0 then
  raise exception 'Record the opt-out source before marking a contact unsubscribed.';
 end if;
 if exists (select 1 from public.email_marketing_contacts where lower(email) = normalized and brand_domain = br and id is distinct from contact_id_) then
  raise exception 'This email is already in the list for this company.';
 end if;
 if contact_id_ is null then
  insert into public.email_marketing_contacts(email,display_name,tags,consent_status,consent_source,consented_at,unsubscribed_at,brand_domain)
  values(normalized,nullif(trim(name_),''),coalesce(tags_,'{}'),consent_status_,nullif(trim(consent_source_),''),consented_at_,case when consent_status_='unsubscribed' then now() end,br) returning id into out_id;
  insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'contact_added',jsonb_build_object('email',normalized,'consent_status',consent_status_,'source',consent_source_,'brand',br));
  if consent_status_='subscribed' then insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'consent_granted',jsonb_build_object('source',consent_source_,'consented_at',consented_at_,'brand',br)); end if;
  if consent_status_='unsubscribed' then insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'consent_withdrawn',jsonb_build_object('source',consent_source_)); end if;
 else
  update public.email_marketing_contacts set email=normalized,display_name=nullif(trim(name_),''),tags=coalesce(tags_,'{}'),consent_status=consent_status_,brand_domain=br,
    consent_source=case when consent_source_ is null or trim(consent_source_)='' then consent_source else trim(consent_source_) end,
    consented_at=case when consent_status_='subscribed' then consented_at_ else consented_at end,
    unsubscribed_at=case when consent_status_='unsubscribed' and old.consent_status<>'unsubscribed' then now() when consent_status_<>'unsubscribed' then null else unsubscribed_at end,
    updated_by=auth.uid(),updated_at=now() where id=contact_id_ returning id into out_id;
  insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,
    case when old.consent_status is distinct from consent_status_ then case when consent_status_='subscribed' then 'consent_granted' when consent_status_='unsubscribed' then 'consent_withdrawn' else 'status_changed' end else 'status_changed' end,
    jsonb_build_object('from',old.consent_status,'to',consent_status_,'source',consent_source_,'brand',br));
 end if;
 return out_id;
end $function$;

-- HQ clients are Lytmoz's clients: they become Lytmoz contacts waiting for consent
create or replace function public.email_marketing_add_clients()
 returns integer language plpgsql security definer set search_path to '' as $function$
declare n int; br text := (select domain from public.hq_mail_domains where is_main);
begin
 if not public.em_can('manage') then raise exception 'You cannot manage marketing contacts.' using errcode='42501'; end if;
 insert into public.email_marketing_contacts(email, display_name, tags, consent_status, client_id, brand_domain)
 select lower(btrim(p.email)), nullif(btrim(p.name),''), array['clients'], 'pending', p.id, br
   from public.profiles p
  where p.role = 'client' and p.email ~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' and char_length(p.email) <= 254
 on conflict ((lower(email)), brand_domain) do nothing;
 get diagnostics n = row_count;
 insert into public.email_marketing_events(kind, detail) values ('clients_added', jsonb_build_object('added', n));
 return n;
end $function$;

create or replace function public.em_queue(campaign_id_ bigint)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int;
begin
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 insert into public.email_marketing_sends(campaign_id, contact_id, email)
 select c.id, a.id, a.email from public.em_audience(c.audience_tag, c.brand_domain) a on conflict (campaign_id, contact_id) do nothing;
 get diagnostics n = row_count;
 update public.email_marketing_campaigns set status = 'sending', started_at = coalesce(started_at, now()), updated_at = now() where id = c.id;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_started', jsonb_build_object('people', n));
 if n = 0 then update public.email_marketing_campaigns set status = 'sent', finished_at = now() where id = c.id; end if;
 return n;
end $function$;

create or replace function public.email_marketing_send(campaign_id_ bigint, at_ timestamptz default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int; people int; p text;
begin
 if not public.em_can('send') then raise exception 'You cannot send campaigns. The owner gives that right in Position catalogue.' using errcode='42501'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 if not found then raise exception 'Campaign not found.'; end if;
 p := public.email_brand(c.brand_domain)->>'provider';
 if not exists (select 1 from public.integrations where provider = p and secret_id is not null) then raise exception 'This company''s email is not connected yet. The owner adds its Resend key.'; end if;
 if c.status not in ('draft','ready','cancelled') then raise exception 'This campaign has already been sent or scheduled.'; end if;
 if char_length(btrim(c.subject)) = 0 or char_length(btrim(c.body_text)) = 0 then raise exception 'Add a subject and a message first.'; end if;
 if c.test_sent_at is null or c.test_sent_at < c.content_at then raise exception 'Send yourself a test of this version first.'; end if;
 select count(*) into people from public.em_audience(c.audience_tag, c.brand_domain);
 if people = 0 then raise exception 'Nobody in this list has agreed to get emails from this company yet.'; end if;
 if at_ is not null and at_ > now() + interval '2 minutes' then
  if at_ > now() + interval '60 days' then raise exception 'Choose a time within the next 60 days.'; end if;
  update public.email_marketing_campaigns set status = 'scheduled', scheduled_at = at_, sent_by = auth.uid(), updated_at = now() where id = c.id;
  insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_scheduled', jsonb_build_object('at', at_, 'people', people));
  return jsonb_build_object('status', 'scheduled', 'at', at_, 'people', people);
 end if;
 update public.email_marketing_campaigns set sent_by = auth.uid(), scheduled_at = null where id = c.id;
 n := public.em_queue(c.id);
 perform public.em_kick();
 return jsonb_build_object('status', 'sending', 'people', n, 'budget', public.email_marketing_budget(p));
end $function$;

create or replace function public.email_marketing_cancel(campaign_id_ bigint)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; n int;
begin
 if not public.em_can('send') then raise exception 'You cannot send campaigns.' using errcode='42501'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 if not found or c.status not in ('scheduled','sending') then raise exception 'Only a scheduled or sending campaign can be stopped.'; end if;
 update public.email_marketing_sends set status = 'skipped', error = 'Stopped before it was sent.' where campaign_id = c.id and status = 'queued';
 get diagnostics n = row_count;
 update public.email_marketing_campaigns set status = case when c.status = 'scheduled' then 'cancelled' else 'sent' end, finished_at = case when c.status = 'sending' then now() end, scheduled_at = null, updated_at = now() where id = c.id;
 insert into public.email_marketing_events(campaign_id, kind, detail) values (c.id, 'send_cancelled', jsonb_build_object('not_sent', n));
 return jsonb_build_object('not_sent', n);
end $function$;

-- due scheduled campaigns start; then the next emails within each company's allowance are handed out
create or replace function public.em_claim(max_ int)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare c record; out_ jsonb := '[]'::jsonb; r record; mine bigint[] := '{}'; pv record; left_ int;
begin
 for c in select id from public.email_marketing_campaigns where status = 'scheduled' and scheduled_at <= now() order by scheduled_at loop
  perform public.em_queue(c.id);
 end loop;
 update public.email_marketing_sends set status = 'queued', error = 'Retrying.' where status = 'sending' and queued_at < now() - interval '15 minutes' and provider_id is null and attempts < 3;
 for pv in select distinct d.key_provider p from public.hq_mail_domains d loop
  left_ := least(greatest(coalesce(max_, 50), 0), 50, (public.email_marketing_budget(pv.p) ->> 'campaign_left')::int);
  continue when left_ <= 0;
  for r in
   select s.id from public.email_marketing_sends s join public.email_marketing_campaigns cm on cm.id = s.campaign_id
    where s.status = 'queued' and cm.status = 'sending' and coalesce((select d.key_provider from public.hq_mail_domains d where d.domain = cm.brand_domain), 'resend') = pv.p
    order by cm.started_at, s.id limit left_ for update of s skip locked
  loop
   update public.email_marketing_sends set status = 'sending', attempts = attempts + 1, queued_at = now() where id = r.id;
   mine := mine || r.id;
  end loop;
 end loop;
 select coalesce(jsonb_agg(jsonb_build_object('send_id', s.id, 'to', s.email) || public.em_render(cm, k)), '[]'::jsonb) into out_
   from public.email_marketing_sends s join public.email_marketing_campaigns cm on cm.id = s.campaign_id join public.email_marketing_contacts k on k.id = s.contact_id
  where s.id = any(mine) and k.consent_status = 'subscribed'; -- only what this run took, so two runs never send the same email
 update public.email_marketing_sends s set status = 'skipped', error = 'No longer subscribed.' from public.email_marketing_contacts k
  where k.id = s.contact_id and s.id = any(mine) and k.consent_status <> 'subscribed';
 return jsonb_build_object('items', out_, 'budget', public.email_marketing_budget());
end $function$;

-- results are read back with the key that sent each email
create or replace function public.em_to_check(max_ int)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select coalesce(jsonb_agg(jsonb_build_object('send_id', t.id, 'provider_id', t.provider_id, 'provider', t.provider)), '[]'::jsonb) from (
  select s.id, s.provider_id, coalesce((select d.key_provider from public.hq_mail_domains d where d.domain = c.brand_domain), 'resend') provider
    from public.email_marketing_sends s join public.email_marketing_campaigns c on c.id = s.campaign_id
   where s.status = 'sent' and s.provider_id is not null and s.sent_at > now() - interval '7 days'
     and coalesce(s.last_event, '') not in ('bounced', 'complained') and (s.checked_at is null or s.checked_at < now() - interval '2 hours')
   order by s.checked_at nulls first, s.sent_at limit greatest(1, least(coalesce(max_, 30), 60))) t;
$function$;

create or replace function public.email_marketing_unsub_info(token_ uuid)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('email', regexp_replace(c.email, '^(.).*(@.*)$', '\1•••\2'), 'unsubscribed', c.consent_status = 'unsubscribed',
   'org', coalesce((select d.brand from public.hq_mail_domains d where d.domain = c.brand_domain), 'Lytmoz'))
 from public.email_marketing_contacts c where c.unsub_token = token_;
$function$;

-- ---------- brand kits: read and change (owner, Email Marketing managers, Design Studio template managers) ----------
create or replace function public.email_brand_save(domain_ text, name_ text, style_ jsonb, heading_font_ text, body_font_ text, contact_ text)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare k text; v text; st jsonb := '{}'::jsonb; cols jsonb := '[]'::jsonb; kid bigint;
begin
 if not public.em_can('brand') then raise exception 'You cannot change brand kits.' using errcode='42501'; end if;
 if not exists (select 1 from public.hq_mail_domains where domain = domain_) then raise exception 'Choose the company.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 80 then raise exception 'Give the brand kit a name.'; end if;
 if jsonb_typeof(coalesce(style_, '{}'::jsonb)) <> 'object' then raise exception 'The brand kit is not valid.'; end if;
 for k in select unnest(array['main','accent','background','card','soft','text','muted','line']) loop
  v := btrim(coalesce(style_->>k, ''));
  if v !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colours look like #0F4C3A (check "%").', k; end if;
  st := st || jsonb_build_object(k, upper(v)); cols := cols || to_jsonb(upper(v));
 end loop;
 if coalesce(style_->>'button', '') not in ('outline', 'filled') then raise exception 'Choose how buttons look: outline or filled.'; end if;
 v := btrim(coalesce(style_->>'logo_url', ''));
 if v <> '' and (v !~ '^https://[^\s"<>'']+$' or char_length(v) > 300) then raise exception 'The logo must be a web address that starts with https://'; end if;
 st := st || jsonb_build_object('button', style_->>'button', 'logo_url', v);
 v := btrim(coalesce(style_->>'website', ''));
 if v <> '' and (v !~ '^https://[^\s"<>'']+$' or char_length(v) > 200) then raise exception 'The website must start with https://'; end if;
 st := st || jsonb_build_object('website', v);
 if char_length(btrim(coalesce(style_->>'wordmark',''))) not between 1 and 40 then raise exception 'Write the name shown at the top (up to 40 letters).'; end if;
 if char_length(coalesce(style_->>'footer','')) > 200 or char_length(coalesce(style_->>'whatsapp','')) > 30 then raise exception 'Keep the footer under 200 characters.'; end if;
 st := st || jsonb_build_object('wordmark', btrim(style_->>'wordmark'), 'footer', btrim(coalesce(style_->>'footer','')), 'whatsapp', btrim(coalesce(style_->>'whatsapp','')));
 if coalesce(heading_font_,'') !~ '^[A-Za-z0-9 ]{2,40}$' or coalesce(body_font_,'') !~ '^[A-Za-z0-9 ]{2,40}$' then raise exception 'Choose the fonts.'; end if;
 if char_length(coalesce(contact_,'')) > 200 then raise exception 'Keep the contact line under 200 characters.'; end if;
 update public.design_brand_kits set name = btrim(name_), email_style = st, heading_font = heading_font_, body_font = body_font_, contact = coalesce(contact_, ''),
   colors = case when jsonb_array_length(colors) = 0 then cols else colors end, active = true, updated_by = auth.uid(), updated_at = now()
  where mail_domain = domain_ returning id into kid;
 if kid is null then
  insert into public.design_brand_kits(name, colors, heading_font, body_font, contact, mail_domain, email_style)
  values (btrim(name_), cols, heading_font_, body_font_, coalesce(contact_, ''), domain_, st) returning id into kid;
 end if;
 return public.email_brand(domain_);
end $function$;

-- ---------- 4. order updates for buyers ----------
create table public.hq_order_update_settings (
  business text primary key check (business ~ '^[a-z0-9_]{2,30}$'),
  enabled boolean not null default false,
  enabled_at timestamptz,
  changed_by uuid references public.profiles(id) on delete set null,
  changed_at timestamptz,
  brand_domain text not null references public.hq_mail_domains(domain),
  from_alias_id bigint references public.hq_mail_aliases(id) on delete set null,
  day_cap int not null default 40 check (day_cap between 1 and 90),
  stages text[] not null default array['received','confirmed','paid','on_the_way','delivered','cancelled']
);
alter table public.hq_order_update_settings enable row level security;
revoke all on public.hq_order_update_settings from anon, authenticated;
insert into public.hq_order_update_settings(business, brand_domain, from_alias_id)
select 'mozlyt', 'mozlyt.com', (select id from public.hq_mail_aliases where local_part = 'support' and domain = 'mozlyt.com')
where exists (select 1 from public.hq_mail_domains where domain = 'mozlyt.com')
on conflict (business) do nothing;

create table public.hq_order_updates (
  id bigint generated always as identity primary key,
  business text not null,
  order_ref text not null check (char_length(order_ref) between 1 and 60),
  stage text not null check (stage in ('received','confirmed','paid','on_the_way','delivered','cancelled')),
  email text not null check (char_length(email) <= 254),
  info jsonb not null default '{}'::jsonb,
  status text not null default 'queued' check (status in ('queued','sending','sent','failed','skipped')),
  attempts int not null default 0,
  error text check (error is null or char_length(error) <= 300),
  provider_id text,
  mail_id bigint references public.hq_mail(id) on delete set null,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (business, order_ref, stage)
);
create index hq_order_updates_queue_idx on public.hq_order_updates(status, created_at);
alter table public.hq_order_updates enable row level security;
revoke all on public.hq_order_updates from anon, authenticated;

-- the stage a buyer is told about, from the order as the business's door gives it
create or replace function public.ou_stage(it jsonb)
 returns text language sql immutable set search_path to '' as $function$
 select case lower(coalesce(it->>'status',''))
   when 'cancelled' then 'cancelled' when 'delivered' then 'delivered'
   else case when lower(coalesce(it->>'delivery','')) in ('out', 'delivered') then 'on_the_way'
     else case lower(coalesce(it->>'status','')) when 'paid' then 'paid' when 'confirmed' then 'confirmed' when 'new' then 'received' end end end;
$function$;
create or replace function public.ou_rank(stage_ text)
 returns int language sql immutable set search_path to '' as $function$
 select case stage_ when 'received' then 1 when 'confirmed' then 2 when 'paid' then 3 when 'on_the_way' then 4 when 'delivered' then 5 when 'cancelled' then 6 else 0 end;
$function$;

-- What the buyer reads at each stage. Plain words; the order number, the items and a link to follow the order.
create or replace function public.ou_render(u public.hq_order_updates)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare s public.hq_order_update_settings; kit jsonb; a public.hq_mail_aliases; frm text; nm text; head text; lead text; subj text; btn text; rows text := ''; it jsonb; arr text[];
  cur text := nullif(u.info->>'currency', ''); tot text; txt text; track text := u.info->>'track_url'; pre text;
begin
 select * into s from public.hq_order_update_settings where business = u.business;
 kit := public.email_brand(s.brand_domain);
 select * into a from public.hq_mail_aliases where id = s.from_alias_id;
 if not found then select * into a from public.hq_mail_aliases where domain = s.brand_domain order by (local_part = 'support') desc, id limit 1; end if;
 frm := coalesce(a.display_name, kit->>'brand') || ' <' || coalesce(a.local_part || '@' || a.domain, 'support@' || s.brand_domain) || '>';
 nm := coalesce(nullif(split_part(btrim(coalesce(u.info->>'name', '')), ' ', 1), ''), 'there');
 if track is null or track !~ '^https://[^\s"<>'']+$' then track := null; end if;
 arr := case u.stage
   when 'received' then array['We have your order #' || u.order_ref, 'Thank you, ' || nm || '! We have your order and will confirm it soon.', 'Follow your order']
   when 'confirmed' then array['Your order #' || u.order_ref || ' is confirmed', 'Good news, ' || nm || '. Your order is confirmed and we are getting it ready.', 'Follow your order']
   when 'paid' then array['Payment received for order #' || u.order_ref, 'Thank you, ' || nm || '. We have your payment for this order.', 'Follow your order']
   when 'on_the_way' then array['Your order #' || u.order_ref || ' is on its way', nm || ', your order has left us and is on its way to you.', 'See where it is']
   when 'delivered' then array['Your order #' || u.order_ref || ' was delivered', 'Your order was delivered, ' || nm || '. We hope you enjoy it. If anything is not right, reply to this email.', 'See your order']
   else array['Your order #' || u.order_ref || ' was cancelled', nm || ', your order was cancelled. If you did not expect this, reply to this email and we will help.', 'See your order'] end;
 subj := arr[1]; lead := arr[2]; btn := arr[3]; head := subj;
 for it in select value from jsonb_array_elements(case when jsonb_typeof(u.info->'items') = 'array' then u.info->'items' else '[]'::jsonb end) limit 12 loop
  rows := rows || '<tr><td style="padding:7px 0;border-bottom:1px solid ' || (kit->>'line') || '">' || public.em_esc(left(coalesce(it->>'name', 'Item'), 80)) || '</td>' ||
    '<td style="padding:7px 0 7px 12px;border-bottom:1px solid ' || (kit->>'line') || ';text-align:right;white-space:nowrap;color:' || (kit->>'muted') || '">× ' || public.em_esc(coalesce(it->>'qty', '1')) || '</td></tr>';
 end loop;
 tot := case when cur is not null and (u.info->>'total') ~ '^[0-9]+(\.[0-9]+)?$' then cur || ' ' || to_char((u.info->>'total')::numeric, 'FM999,999,990.00') end;
 if rows <> '' or tot is not null then
  rows := '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:8px 0 4px;font-size:15px">' || rows ||
    case when tot is not null then '<tr><td style="padding:10px 0 0;font-weight:700">Total</td><td style="padding:10px 0 0;text-align:right;font-weight:700;white-space:nowrap">' || public.em_esc(tot) || '</td></tr>' else '' end || '</table>';
 end if;
 pre := lead;
 txt := lead || E'\n\nOrder #' || u.order_ref || coalesce(E'\nTotal: ' || tot, '') || coalesce(E'\n\n' || btn || ': ' || track, '') ||
   E'\n\nQuestions? Reply to this email' || case when coalesce(kit->>'whatsapp', '') <> '' then ' or WhatsApp us on ' || (kit->>'whatsapp') else '' end || '.' ||
   E'\n\n' || (kit->>'brand');
 return jsonb_build_object('from', frm, 'mailbox', public.mail_addr(frm), 'to', u.email, 'subject', subj, 'provider', kit->>'provider', 'alias_id', a.id,
   'text', txt,
   'html', public.em_layout(kit, pre, head, '<p style="margin:0 0 14px;line-height:1.6">' || public.em_esc(lead) || '</p>' || rows, case when track is not null then btn end, track,
     'You get this email because you ordered from ' || (kit->>'brand') || '. Questions? Reply to this email.'));
end $function$;

-- The business's door gave HQ its latest orders (biz-hook, service role). New stages of orders placed after order
-- updates were switched on are queued, once each, and the sender is woken. Returns how many were queued.
create or replace function public.ou_queue(business_ text, items_ jsonb)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare s public.hq_order_update_settings; it jsonb; st text; em text; ref text; at_ timestamptz; n int := 0; m int;
begin
 select * into s from public.hq_order_update_settings where business = business_;
 if not found or not s.enabled or s.enabled_at is null or jsonb_typeof(items_) <> 'array' then return 0; end if;
 for it in select value from jsonb_array_elements(items_) limit 1000 loop
  ref := left(it->>'id', 60); st := public.ou_stage(it); em := lower(btrim(coalesce(it->>'customer_email', '')));
  at_ := case when (it->>'created_at') ~ '^\d{4}-\d{2}-\d{2}' then (it->>'created_at')::timestamptz end;
  continue when ref is null or st is null or not (st = any(s.stages)) or at_ is null or at_ < s.enabled_at;
  continue when char_length(em) > 254 or em !~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$';
  -- a later stage already told (except a cancellation) means this one is old news
  continue when st <> 'cancelled' and exists (select 1 from public.hq_order_updates u where u.business = business_ and u.order_ref = ref and public.ou_rank(u.stage) >= public.ou_rank(st));
  insert into public.hq_order_updates(business, order_ref, stage, email, info)
  values (business_, ref, st, em, jsonb_build_object('name', left(it->>'customer_name', 80), 'total', it->'total', 'currency', it->>'currency',
     'track_url', case when (it->>'track_url') ~ '^https://[^\s"<>'']+$' and char_length(it->>'track_url') <= 300 then it->>'track_url' end,
     'items', coalesce((select jsonb_agg(jsonb_build_object('name', left(coalesce(x->>'name', x->>'title', 'Item'), 80), 'qty', case when (x->>'qty') ~ '^[0-9]{1,4}$' then (x->>'qty')::int when (x->>'quantity') ~ '^[0-9]{1,4}$' then (x->>'quantity')::int else 1 end))
                         from jsonb_array_elements(case when jsonb_typeof(it->'items') = 'array' then it->'items' else '[]'::jsonb end) x), '[]'::jsonb)))
  on conflict (business, order_ref, stage) do nothing;
  get diagnostics m = row_count; n := n + m;
 end loop;
 if n > 0 then perform public.em_kick(); end if;
 return n;
end $function$;

-- the sender takes the next order updates within the company's own daily cap and free allowance (service role)
create or replace function public.ou_claim(max_ int)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare s record; out_ jsonb := '[]'::jsonb; u public.hq_order_updates; left_ int; p text;
begin
 update public.hq_order_updates set status = 'queued', error = 'Retrying.' where status = 'sending' and created_at < now() - interval '15 minutes' and provider_id is null and attempts < 3;
 update public.hq_order_updates set status = 'skipped', error = 'Order updates were switched off before it went.'
  where status = 'queued' and business in (select business from public.hq_order_update_settings where not enabled);
 for s in select * from public.hq_order_update_settings where enabled loop
  p := public.email_brand(s.brand_domain)->>'provider';
  continue when not exists (select 1 from public.integrations where provider = p and secret_id is not null);
  left_ := least(greatest(coalesce(max_, 20), 0), 20,
    s.day_cap - (select count(*) from public.hq_order_updates where business = s.business and status in ('sent','sending') and sent_at > now() - interval '24 hours')::int,
    98 - public.mail_quota_for(p, interval '24 hours'), 2995 - public.mail_quota_for(p, interval '30 days'));
  continue when left_ <= 0;
  for u in select * from public.hq_order_updates where business = s.business and status = 'queued' order by created_at, id limit left_ for update skip locked loop
   update public.hq_order_updates set status = 'sending', attempts = attempts + 1, sent_at = now() where id = u.id;
   out_ := out_ || (jsonb_build_object('update_id', u.id) || public.ou_render(u));
  end loop;
 end loop;
 return out_;
end $function$;

-- results from the sender: sent ones are kept in Email & Inbox's Sent list (so replies thread with them)
create or replace function public.ou_sent(results jsonb)
 returns void language plpgsql security definer set search_path to '' as $function$
declare x jsonb; u public.hq_order_updates; r jsonb; mid bigint;
begin
 for x in select value from jsonb_array_elements(coalesce(results, '[]'::jsonb)) loop
  select * into u from public.hq_order_updates where id = (x->>'update_id')::bigint and status = 'sending' for update;
  continue when not found;
  if coalesce((x->>'ok')::boolean, false) then
   r := public.ou_render(u);
   insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, subject, body_text, status, provider_id, sent_at, alias_id)
   values ('out', r->>'mailbox', r->>'mailbox', nullif(btrim(substring(r->>'from' from '^(.*)<')), ''), array[u.email], left(r->>'subject', 300), left(r->>'text', 200000), 'sent',
     left(x->>'provider_id', 200), now(), (r->>'alias_id')::bigint)
   returning id into mid;
   update public.hq_order_updates set status = 'sent', provider_id = left(x->>'provider_id', 200), sent_at = now(), error = null, mail_id = mid where id = u.id;
  elsif coalesce((x->>'retry')::boolean, false) and u.attempts < 3 then
   update public.hq_order_updates set status = 'queued', sent_at = null, error = left(x->>'error', 300) where id = u.id;
  else
   update public.hq_order_updates set status = 'failed', sent_at = null, error = left(coalesce(x->>'error', 'Resend did not take it.'), 300) where id = u.id;
  end if;
 end loop;
end $function$;

-- what HQ shows about order updates (Email Marketing viewers, and people who handle that business's orders)
create or replace function public.ou_can_view(business_ text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and (public.em_can('view') or public.bz_can_for(auth.uid(), business_, 'orders'));
$function$;

create or replace function public.ou_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare out_ jsonb := '[]'::jsonb; s public.hq_order_update_settings; p text; sample public.hq_order_updates; previews jsonb; st text;
begin
 if auth.uid() is null then raise exception 'Sign in first.' using errcode='42501'; end if;
 for s in select * from public.hq_order_update_settings order by business loop
  continue when not public.ou_can_view(s.business);
  p := public.email_brand(s.brand_domain)->>'provider';
  previews := '{}'::jsonb;
  foreach st in array array['received','confirmed','paid','on_the_way','delivered','cancelled'] loop
   sample.business := s.business; sample.order_ref := '1024'; sample.stage := st; sample.email := 'ama@example.com';
   sample.info := jsonb_build_object('name', 'Ama Mensah', 'total', 450, 'currency', 'GH₵', 'track_url', 'https://' || s.brand_domain || '/track.html?o=1024&k=sample',
     'items', jsonb_build_array(jsonb_build_object('name', 'Massage gun', 'qty', 1), jsonb_build_object('name', 'Massage oil', 'qty', 2)));
   previews := previews || jsonb_build_object(st, public.ou_render(sample) - 'provider' - 'alias_id' - 'mailbox');
  end loop;
  out_ := out_ || jsonb_build_object('business', s.business, 'name', coalesce((select b.name from public.connected_businesses b where b.key = s.business), s.business),
    'enabled', s.enabled, 'enabled_at', s.enabled_at, 'changed_at', s.changed_at, 'stages', to_jsonb(s.stages), 'day_cap', s.day_cap,
    'brand', public.email_brand(s.brand_domain) - 'provider',
    'from', (select a.display_name || ' <' || a.local_part || '@' || a.domain || '>' from public.hq_mail_aliases a where a.id = s.from_alias_id),
    'ready', exists (select 1 from public.integrations where provider = p and secret_id is not null),
    'allowance', jsonb_build_object('day_used', public.mail_quota_for(p, interval '24 hours'), 'day_limit', 100,
       'month_used', public.mail_quota_for(p, interval '30 days'), 'month_limit', 3000,
       'updates_today', (select count(*) from public.hq_order_updates where business = s.business and status = 'sent' and sent_at > now() - interval '24 hours')),
    'counts', (select jsonb_build_object('sent', count(*) filter (where status = 'sent'), 'waiting', count(*) filter (where status in ('queued','sending')),
       'failed', count(*) filter (where status = 'failed')) from public.hq_order_updates where business = s.business),
    'recent', (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'order', u.order_ref, 'stage', u.stage, 'status', u.status, 'at', coalesce(u.sent_at, u.created_at),
       'to', regexp_replace(u.email, '^(.).*(@.*)$', '\1•••\2'), 'error', u.error) order by u.id desc), '[]'::jsonb)
       from (select * from public.hq_order_updates where business = s.business order by id desc limit 20) u),
    'previews', previews, 'can_switch', coalesce(public.is_admin(), false));
 end loop;
 return jsonb_build_object('businesses', out_);
end $function$;

-- the owner switches order updates on or off. Switching on dates it: only orders placed after that get updates.
create or replace function public.ou_switch(business_ text, on_ boolean)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare s public.hq_order_update_settings; p text;
begin
 if not public.is_admin() then raise exception 'Only the owner switches order updates on or off.' using errcode='42501'; end if;
 select * into s from public.hq_order_update_settings where business = business_ for update;
 if not found then raise exception 'Unknown business.'; end if;
 p := public.email_brand(s.brand_domain)->>'provider';
 if on_ and not exists (select 1 from public.integrations where provider = p and secret_id is not null) then raise exception 'Connect this company''s Resend key first.'; end if;
 update public.hq_order_update_settings set enabled = coalesce(on_, false), enabled_at = case when on_ and not s.enabled then now() when on_ then enabled_at else null end,
   changed_by = auth.uid(), changed_at = now() where business = business_;
 if not coalesce(on_, false) then
  update public.hq_order_updates set status = 'skipped', error = 'Order updates were switched off before it went.' where business = business_ and status = 'queued';
 end if;
 return jsonb_build_object('enabled', coalesce(on_, false));
end $function$;

-- ---------- Email Marketing's screen data, per company ----------
create or replace function public.email_marketing_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare can_manage boolean := public.em_can('manage'); me public.profiles;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not public.em_can('view') then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 select * into me from public.profiles where id = auth.uid();
 return jsonb_build_object(
  'can_manage', can_manage, 'can_send', public.em_can('send'), 'can_brand', public.em_can('brand'), 'is_owner', coalesce(public.is_admin(), false),
  'ready', exists (select 1 from public.integrations where provider = (select key_provider from public.hq_mail_domains where is_main) and secret_id is not null),
  'my_email', me.email,
  'budget', public.email_marketing_budget(),
  'brands', (select coalesce(jsonb_agg(public.email_brand(d.domain) || jsonb_build_object('main_domain', d.is_main,
      'ready', exists (select 1 from public.integrations k where k.provider = d.key_provider and k.secret_id is not null),
      'budget', public.email_marketing_budget(d.key_provider)) order by d.is_main desc, d.domain), '[]'::jsonb) from public.hq_mail_domains d),
  'aliases', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'address', a.local_part || '@' || a.domain, 'domain', a.domain, 'name', a.display_name, 'is_default', a.is_default)
      order by a.domain, a.is_default desc, a.local_part) from public.hq_mail_aliases a), '[]'::jsonb),
  'contacts', case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'email',c.email,'display_name',c.display_name,'tags',c.tags,'consent_status',c.consent_status,
      'consent_source',c.consent_source,'consented_at',c.consented_at,'unsubscribed_at',c.unsubscribed_at,'client',c.client_id is not null,'brand_domain',c.brand_domain) order by c.created_at desc),'[]'::jsonb)
      from public.email_marketing_contacts c) else '[]'::jsonb end,
  'lists', (select coalesce(jsonb_agg(jsonb_build_object('tag', t.tag, 'brand_domain', t.brand_domain, 'contacts', t.n, 'agreed', t.ok) order by t.brand_domain, t.tag), '[]'::jsonb)
            from (select tag, c.brand_domain, count(*) n, count(*) filter (where c.consent_status = 'subscribed') ok from public.email_marketing_contacts c, unnest(c.tags) tag group by tag, c.brand_domain) t),
  'campaigns', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'subject',c.subject,'preview_text',c.preview_text,'body_text',c.body_text,'audience_tag',c.audience_tag,'status',c.status,
      'brand_domain', c.brand_domain, 'from_alias_id', c.from_alias_id, 'scheduled_at', c.scheduled_at, 'started_at', c.started_at, 'finished_at', c.finished_at, 'updated_at', c.updated_at,
      'test_ok', c.test_sent_at is not null and c.test_sent_at >= c.content_at, 'test_sent_at', c.test_sent_at, 'test_to', c.test_to,
      'eligible_count', (select count(*) from public.em_audience(c.audience_tag, c.brand_domain)),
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

-- ---------- sending from Email & Inbox: each company's own allowance ----------
create or replace function public.mail_new(to_ text[], cc_ text[], subject_ text, body_ text, reply_to_id_ bigint default null, from_alias_ bigint default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare me uuid := auth.uid(); orig public.hq_mail; al public.hq_mail_aliases; f text; box text; t text; rid bigint;
  tos text[] := '{}'; ccs text[] := '{}'; mid text; aid bigint := from_alias_; dm public.hq_mail_domains;
begin
 if not public.mail_can('send') then raise exception 'You cannot send email from HQ.' using errcode='42501'; end if;
 update public.hq_mail set status='failed', error='It stopped before it was sent. Send it again.' where direction='out' and status='sending' and created_at < now()-interval '10 minutes';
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
 if public.mail_quota_for(dm.key_provider, interval '24 hours') >= 100 or public.mail_quota_for(dm.key_provider, interval '30 days') >= 3000 then
  raise exception '% has used its free Resend allowance (100 emails a day, 3,000 a month, campaigns and order updates included). Try again later.', dm.brand; end if;
 if orig.id is not null then update public.hq_mail set is_read = true where id = orig.id; end if;
 insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, in_reply_to, status, sent_by, client_id, alias_id)
  values ('out', box, box, nullif(btrim(substring(f from '^(.*)<')),''), tos, ccs, btrim(subject_), body_, reply_to_id_, 'sending', me,
   (select p.id from public.profiles p where p.role='client' and lower(p.email) = tos[1] limit 1), aid)
  returning id into rid;
 return jsonb_build_object('id', rid, 'from', f, 'to', to_jsonb(tos), 'cc', to_jsonb(ccs), 'subject', btrim(subject_), 'text', body_, 'in_reply_to', mid, 'provider', dm.key_provider);
end $function$;

-- the 10-minute job also wakes the sender for order updates waiting to go
create or replace function public.em_tick()
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if exists (select 1 from public.email_marketing_campaigns where status = 'sending' or (status = 'scheduled' and scheduled_at <= now()))
    or exists (select 1 from public.hq_order_updates where status = 'queued')
    or exists (select 1 from public.email_marketing_sends where status = 'sent' and sent_at > now() - interval '7 days' and coalesce(last_event,'') not in ('bounced','complained') and (checked_at is null or checked_at < now() - interval '2 hours')) then
  perform public.em_kick();
 end if;
end $function$;

-- ---------- grants ----------
revoke all on function public.email_brand(text), public.em_esc(text), public.em_body_html(text,text), public.em_layout(jsonb,text,text,text,text,text,text),
  public.mail_quota_for(text,interval), public.em_audience(text,text), public.email_marketing_budget(text), public.email_marketing_preview(text,text,text,text),
  public.email_marketing_campaign_save(bigint,text,text,text,text,text,text,bigint,text), public.email_marketing_contact_save(bigint,text,text,text[],text,text,timestamptz,text),
  public.email_brand_save(text,text,jsonb,text,text,text), public.ou_stage(jsonb), public.ou_rank(text), public.ou_render(public.hq_order_updates), public.ou_queue(text,jsonb),
  public.ou_claim(int), public.ou_sent(jsonb), public.ou_can_view(text), public.ou_context(), public.ou_switch(text,boolean) from public, anon, authenticated;
grant execute on function public.email_marketing_preview(text,text,text,text), public.email_marketing_campaign_save(bigint,text,text,text,text,text,text,bigint,text),
  public.email_marketing_contact_save(bigint,text,text,text[],text,text,timestamptz,text), public.email_brand_save(text,text,jsonb,text,text,text),
  public.ou_context(), public.ou_switch(text,boolean) to authenticated;
grant execute on function public.ou_queue(text,jsonb), public.ou_claim(int), public.ou_sent(jsonb), public.ou_render(public.hq_order_updates), public.email_brand(text) to service_role;

commit;
