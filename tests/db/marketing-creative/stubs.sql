-- Stand-ins for the parts of Lytmoz HQ that the Marketing & Creative fixes (1 Jan 2027) lean on.
-- Only for a throw-away local database. Helpers are simplified; tables keep the columns and checks these fixes use.
create extension if not exists pgcrypto;
do $$ begin create role anon; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
do $$ begin create role service_role; exception when duplicate_object then null; end $$;
create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;

create table public.profiles(id uuid primary key, role text not null default 'staff', name text, email text);
create table public.staff(profile_id uuid primary key references public.profiles(id), status text not null default 'active');
create table public.test_perms(uid uuid, k text);
create function public.is_admin() returns boolean language sql stable as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create function public.is_staff() returns boolean language sql stable as $$ select public.is_admin() or exists(select 1 from public.staff where profile_id=auth.uid() and status='active') $$;
create function public.has_permission_for(uid uuid, k text) returns boolean language sql stable as $$ select exists(select 1 from public.test_perms p where p.uid=$1 and p.k=$2) $$;
create function public.has_permission(k text) returns boolean language sql stable as $$ select public.has_permission_for(auth.uid(), k) $$;

-- Design Studio
create table public.design_items(id bigserial primary key, kind text not null default 'design', title text not null, status text not null default 'draft'
  check (status in ('draft','submitted','approved','changes')), binned_at timestamptz, thumb_path text, export_path text, width int default 1080, height int default 1080,
  updated_at timestamptz default now());
create table public.design_media(id bigserial primary key, path text, status text default 'active', uploaded_by uuid);
create table public.design_post_links(design_id bigint, post_id bigint);
create function public.ds_can(w text) returns boolean language sql stable as $$ select public.is_admin() or public.has_permission('design.view') $$;
create function public.ds_social_reader() returns boolean language sql stable as $$ select auth.uid() is not null and public.is_staff() and (public.is_admin() or public.has_permission('content.view')) $$;

-- Email Marketing
create table public.hq_mail_domains(domain text primary key, brand text, is_main boolean default false, key_provider text default 'resend');
create table public.hq_mail_aliases(id bigserial primary key, domain text, local_part text, display_name text, is_default boolean default false);
create table public.email_marketing_campaigns(id bigserial primary key, name text not null, subject text not null default '', preview_text text, body_text text not null default '',
  audience_tag text, status text not null default 'draft', from_alias_id bigint, brand_domain text, content_at timestamptz default now(),
  created_by uuid default auth.uid(), updated_by uuid default auth.uid(), created_at timestamptz default now(), updated_at timestamptz default now());
create table public.email_marketing_contacts(id bigserial primary key, email text not null, display_name text, tags text[] default '{}', consent_status text default 'pending'
  check (consent_status in ('pending','subscribed','unsubscribed','bounced','complaint')), consent_source text, consented_at timestamptz, unsubscribed_at timestamptz,
  created_by uuid default auth.uid(), updated_by uuid default auth.uid(), created_at timestamptz default now(), updated_at timestamptz default now(),
  unsub_token uuid default gen_random_uuid(), client_id uuid, brand_domain text references public.hq_mail_domains(domain),
  check (consent_status <> 'subscribed' or (consented_at is not null and consent_source is not null and char_length(trim(consent_source)) > 0)),
  check (consent_source is null or char_length(consent_source) <= 240));
create unique index on public.email_marketing_contacts (lower(email), brand_domain);
create table public.email_marketing_events(id bigserial primary key, contact_id bigint, campaign_id bigint, actor uuid default auth.uid(), kind text not null
  check (kind in ('contact_added','consent_granted','consent_withdrawn','status_changed','campaign_created','campaign_updated','campaign_archived','clients_added','test_sent','send_started','send_scheduled','send_cancelled','send_finished','unsubscribed_by_link','bounced','complaint')),
  detail jsonb default '{}', at timestamptz default clock_timestamp());
create function public.em_can(what text) returns boolean language sql stable as $$ select public.is_staff() and case what
  when 'view' then public.is_admin() or public.has_permission('emailmarketing.view') or public.has_permission('emailmarketing.manage')
  when 'manage' then public.is_admin() or public.has_permission('emailmarketing.manage') else false end $$;
create function public.mail_from() returns text language sql stable as $$ select 'Lytmoz <hello@lytmoz.com>' $$;
create function public.email_brand(domain_ text) returns jsonb language sql stable as $$ select jsonb_build_object('brand', coalesce((select brand from public.hq_mail_domains where domain=domain_), 'HQ'), 'main', '#1C2421', 'provider', 'resend') $$;
create function public.em_esc(s text) returns text language sql immutable as $$ select replace(replace(replace(coalesce(s,''),'&','&amp;'),'<','&lt;'),'>','&gt;') $$;
create function public.em_body_html(text_ text, link_colour text) returns text language sql immutable as $$ select '<p>' || public.em_esc(text_) || '</p>' $$;
create function public.em_layout(kit jsonb, preview_ text, heading_ text, body_ text, button_label_ text, button_url_ text, note_ text) returns text language sql immutable as
  $$ select '<!doctype html><html><body><td>' || coalesce(body_, '') || '</td><p>' || public.em_esc(note_) || '</p></body></html>' $$;

-- Surveys and notifications
create table public.hq_surveys(id bigserial primary key, title text, questions jsonb default '[]', status text default 'active', share_key text);
create table public.hq_survey_responses(id bigserial primary key, survey_id bigint references public.hq_surveys(id), respondent_name text, email text, answers jsonb default '{}',
  questions_snapshot jsonb default '[]', rating smallint, feedback text default '', recorded_by uuid default auth.uid(), created_at timestamptz default now());
create table public.hq_notifications(id bigserial primary key, recipient_id uuid, title text, body text, category text, priority text, source_app text, link text, created_by uuid);
create table public.hq_notification_events(id bigserial primary key, notification_id bigint, recipient_id uuid, event_type text, detail jsonb);
create function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal') returns void language plpgsql security definer set search_path to '' as $f$
declare nid bigint;
begin
  if recipient_ is null or recipient_ is not distinct from auth.uid() then return; end if;
  if not exists (select 1 from public.profiles p where p.id = recipient_ and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then return; end if;
  insert into public.hq_notifications (recipient_id, title, body, category, priority, source_app, link, created_by)
  values (recipient_, left(title_, 160), left(body_, 4000), 'operations', priority_, source_app_, link_, auth.uid()) returning id into nid;
  insert into public.hq_notification_events (notification_id, recipient_id, event_type, detail) values (nid, recipient_, 'created', '{}');
end $f$;

-- Blog
create table public.hq_blog_categories(id bigserial primary key, name text);
create table public.hq_blog_posts(id bigserial primary key, title text not null, slug text, excerpt text, body text not null default 'x', category_id bigint, status text not null default 'draft'
  check (status in ('draft','review','published','archived')), author uuid, published_at timestamptz, published_by uuid, created_at timestamptz default now(), updated_at timestamptz default now());
create table public.hq_blog_events(id bigserial primary key, post_id bigint, event text, note text default '', actor uuid default auth.uid(), created_at timestamptz default clock_timestamp(),
  constraint hq_blog_events_event_check check (event in ('created','edited','sent_for_review','sent_back','published','unpublished','archived','restored')));
create function public.blog_can(what text) returns boolean language sql stable as $$ select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('blog.view') or public.has_permission('blog.write') or public.has_permission('blog.publish')
  when 'write' then public.has_permission('blog.write') or public.has_permission('blog.publish') when 'publish' then public.has_permission('blog.publish') else false end) $$;

-- Events
create table public.hq_events(id bigserial primary key, name text, description text default '', starts_at timestamptz, ends_at timestamptz, location text, status text default 'draft',
  share_key text default replace(gen_random_uuid()::text, '-', ''));
create table public.hq_event_attendees(id bigserial primary key, event_id bigint, full_name text, email text, phone text, status text default 'registered', registered_by uuid default auth.uid(),
  created_at timestamptz default now(), updated_at timestamptz default now());
create table public.hq_event_events(id bigserial primary key, event_id bigint, attendee_id bigint, actor uuid default auth.uid(), kind text, detail jsonb default '{}', at timestamptz default clock_timestamp());
create function public.pub_event_signup(key_ text, name_ text, email_ text, phone_ text) returns boolean language sql as $$ select true $$; -- the old one, replaced
create function public.email_marketing_preview(brand_ text, subject_ text, preview_text_ text, body_text_ text) returns jsonb language sql as $$ select '{}'::jsonb $$; -- the old one, replaced
