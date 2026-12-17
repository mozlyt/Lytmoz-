-- App 58 — Email Marketing. Consent-first campaign workspace; no delivery provider/send operation.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 58, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('emailmarketing.view','View permission-based email marketing contacts and campaigns',58,'normal'),
 ('emailmarketing.manage','Manage consent records, audiences and email campaign drafts',58,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.email_marketing_contacts (
 id bigint generated always as identity primary key,
 email text not null check(char_length(email)<=254 and email ~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
 display_name text check(display_name is null or char_length(display_name)<=160),
 tags text[] not null default '{}',
 consent_status text not null default 'pending' check(consent_status in ('pending','subscribed','unsubscribed','bounced','complaint')),
 consent_source text check(consent_source is null or char_length(consent_source)<=240),
 consented_at timestamptz,
 unsubscribed_at timestamptz,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(consent_status<>'subscribed' or (consented_at is not null and consent_source is not null and char_length(trim(consent_source))>0)),
 check(consent_status<>'unsubscribed' or unsubscribed_at is not null)
);
create unique index email_marketing_contacts_email_key on public.email_marketing_contacts(lower(email));
create index email_marketing_contacts_status_idx on public.email_marketing_contacts(consent_status,created_at desc);

create table public.email_marketing_campaigns (
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 140),
 subject text not null default '' check(char_length(subject)<=200),
 preview_text text check(preview_text is null or char_length(preview_text)<=240),
 body_text text not null default '' check(char_length(body_text)<=30000),
 audience_tag text check(audience_tag is null or char_length(audience_tag)<=80),
 status text not null default 'draft' check(status in ('draft','ready','archived')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(status<>'ready' or (char_length(trim(subject))>0 and char_length(trim(body_text))>0))
);
create index email_marketing_campaigns_status_idx on public.email_marketing_campaigns(status,updated_at desc);

create table public.email_marketing_events (
 id bigint generated always as identity primary key,
 contact_id bigint references public.email_marketing_contacts(id) on delete set null,
 campaign_id bigint references public.email_marketing_campaigns(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('contact_added','consent_granted','consent_withdrawn','status_changed','campaign_created','campaign_updated','campaign_archived')),
 detail jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index email_marketing_events_contact_idx on public.email_marketing_events(contact_id,at desc);
create index email_marketing_events_campaign_idx on public.email_marketing_events(campaign_id,at desc);
create or replace function public.email_marketing_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Email marketing history is append-only.'; end $$;
create trigger email_marketing_events_no_edit before update or delete on public.email_marketing_events for each row execute function public.email_marketing_events_no_edit();

alter table public.email_marketing_contacts enable row level security;
alter table public.email_marketing_campaigns enable row level security;
alter table public.email_marketing_events enable row level security;
revoke all on public.email_marketing_contacts,public.email_marketing_campaigns,public.email_marketing_events from public,anon,authenticated;
revoke all on sequence public.email_marketing_contacts_id_seq,public.email_marketing_campaigns_id_seq,public.email_marketing_events_id_seq from public,anon,authenticated;

create or replace function public.email_marketing_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); can_manage boolean:=public.is_admin() or public.has_permission('emailmarketing.manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or public.has_permission('emailmarketing.view')) then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'contacts',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'email',c.email,'display_name',c.display_name,'tags',c.tags,'consent_status',c.consent_status,'consent_source',c.consent_source,'consented_at',c.consented_at,'unsubscribed_at',c.unsubscribed_at) order by c.created_at desc),'[]'::jsonb) from public.email_marketing_contacts c) else '[]'::jsonb end,
  'campaigns',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'subject',c.subject,'preview_text',c.preview_text,'body_text',c.body_text,'audience_tag',c.audience_tag,'status',c.status,'updated_at',c.updated_at,'eligible_count',(select count(*) from public.email_marketing_contacts x where x.consent_status='subscribed' and (c.audience_tag is null or c.audience_tag=any(x.tags)))) order by c.updated_at desc),'[]'::jsonb) from public.email_marketing_campaigns c),
  'stats',jsonb_build_object(
   'contacts',(select count(*) from public.email_marketing_contacts),
   'subscribed',(select count(*) from public.email_marketing_contacts where consent_status='subscribed'),
   'unsubscribed',(select count(*) from public.email_marketing_contacts where consent_status='unsubscribed'),
   'campaigns',(select count(*) from public.email_marketing_campaigns)
  )
 );
end $$;

create or replace function public.email_marketing_contact_save(contact_id_ bigint,email_ text,name_ text,tags_ text[],consent_status_ text,consent_source_ text,consented_at_ timestamptz)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text; normalized text:=lower(trim(coalesce(email_,'')));
begin
 if not (public.is_admin() or public.has_permission('emailmarketing.manage')) or not public.is_staff() then raise exception 'You cannot manage marketing contacts.' using errcode='42501'; end if;
 if normalized !~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' or char_length(normalized)>254 then raise exception 'Enter a valid email address.'; end if;
 if char_length(coalesce(name_,''))>160 or char_length(coalesce(consent_source_,''))>240 then raise exception 'A contact field is too long.'; end if;
 if consent_status_ not in ('pending','subscribed','unsubscribed','bounced','complaint') then raise exception 'Choose a valid consent status.'; end if;
 if coalesce(array_length(tags_,1),0)>12 or exists(select 1 from unnest(coalesce(tags_,'{}')) t where char_length(t)>80 or char_length(trim(t))=0) then raise exception 'Use up to 12 valid tags.'; end if;
 if consent_status_='subscribed' and (consented_at_ is null or char_length(trim(coalesce(consent_source_,'')))=0 or consented_at_>now()+interval '5 minutes') then raise exception 'A subscribed contact requires a consent timestamp and source.'; end if;
 if consent_status_='unsubscribed' and not exists(select 1 from public.email_marketing_contacts c where c.id=contact_id_ and c.consent_status='unsubscribed') then
  -- The form records a manual opt-out only when the operator has evidence of the request.
  if char_length(trim(coalesce(consent_source_,'')))=0 then raise exception 'Record the opt-out source before marking a contact unsubscribed.'; end if;
 end if;
 if contact_id_ is null then
  insert into public.email_marketing_contacts(email,display_name,tags,consent_status,consent_source,consented_at,unsubscribed_at)
  values(normalized,nullif(trim(name_),''),coalesce(tags_,'{}'),consent_status_,nullif(trim(consent_source_),''),consented_at_,case when consent_status_='unsubscribed' then now() end) returning id into out_id;
  insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'contact_added',jsonb_build_object('email',normalized,'consent_status',consent_status_,'source',consent_source_));
  if consent_status_='subscribed' then insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'consent_granted',jsonb_build_object('source',consent_source_,'consented_at',consented_at_)); end if;
  if consent_status_='unsubscribed' then insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'consent_withdrawn',jsonb_build_object('source',consent_source_)); end if;
 else
  select consent_status into old_status from public.email_marketing_contacts where id=contact_id_ for update;
  if not found then raise exception 'Contact not found.'; end if;
  update public.email_marketing_contacts set email=normalized,display_name=nullif(trim(name_),''),tags=coalesce(tags_,'{}'),consent_status=consent_status_,consent_source=case when consent_source_ is null or trim(consent_source_)='' then consent_source else trim(consent_source_) end,consented_at=case when consent_status_='subscribed' then consented_at_ else consented_at end,unsubscribed_at=case when consent_status_='unsubscribed' and old_status<>'unsubscribed' then now() when consent_status_<>'unsubscribed' then null else unsubscribed_at end,updated_by=auth.uid(),updated_at=now() where id=contact_id_ returning id into out_id;
  if old_status is distinct from consent_status_ then
   insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,case when consent_status_='subscribed' then 'consent_granted' when consent_status_='unsubscribed' then 'consent_withdrawn' else 'status_changed' end,jsonb_build_object('from',old_status,'to',consent_status_,'source',consent_source_));
  else
   insert into public.email_marketing_events(contact_id,kind,detail) values(out_id,'status_changed',jsonb_build_object('status',consent_status_,'updated',true));
  end if;
 end if;
 return out_id;
end $$;

create or replace function public.email_marketing_campaign_save(campaign_id_ bigint,name_ text,subject_ text,preview_text_ text,body_text_ text,audience_tag_ text,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text;
begin
 if not (public.is_admin() or public.has_permission('emailmarketing.manage')) or not public.is_staff() then raise exception 'You cannot manage campaigns.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(subject_,''))>200 or char_length(coalesce(preview_text_,''))>240 or char_length(coalesce(body_text_,''))>30000 or char_length(coalesce(audience_tag_,''))>80 then raise exception 'Check the campaign name, subject, preview, body and audience tag lengths.'; end if;
 if status_ not in ('draft','ready','archived') then raise exception 'Choose a valid campaign status.'; end if;
 if status_='ready' and (char_length(trim(coalesce(subject_,'')))=0 or char_length(trim(coalesce(body_text_,'')))=0) then raise exception 'A ready campaign needs a subject and message body.'; end if;
 if campaign_id_ is null then
  insert into public.email_marketing_campaigns(name,subject,preview_text,body_text,audience_tag,status) values(trim(name_),trim(subject_),nullif(trim(preview_text_),''),body_text_,nullif(trim(audience_tag_),''),status_) returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,'campaign_created',jsonb_build_object('name',trim(name_),'status',status_));
 else
  select status into old_status from public.email_marketing_campaigns where id=campaign_id_ for update;
  if not found then raise exception 'Campaign not found.'; end if;
  update public.email_marketing_campaigns set name=trim(name_),subject=trim(subject_),preview_text=nullif(trim(preview_text_),''),body_text=body_text_,audience_tag=nullif(trim(audience_tag_),''),status=status_,updated_by=auth.uid(),updated_at=now() where id=campaign_id_ returning id into out_id;
  insert into public.email_marketing_events(campaign_id,kind,detail) values(out_id,case when status_='archived' then 'campaign_archived' else 'campaign_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

revoke all on function public.email_marketing_events_no_edit(),public.email_marketing_context(),public.email_marketing_contact_save(bigint,text,text,text[],text,text,timestamptz),public.email_marketing_campaign_save(bigint,text,text,text,text,text,text) from public,anon;
grant execute on function public.email_marketing_context(),public.email_marketing_contact_save(bigint,text,text,text[],text,text,timestamptz),public.email_marketing_campaign_save(bigint,text,text,text,text,text,text) to authenticated;
revoke all on function public.email_marketing_events_no_edit() from public, anon, authenticated;
commit;
