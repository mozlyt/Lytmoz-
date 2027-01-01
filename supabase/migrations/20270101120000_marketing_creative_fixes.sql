-- Marketing & Creative fixes (1 Jan 2027, owner's yes to all six):
--  1. Email Marketing can put one approved Design Studio picture at the top of a campaign. The picture stays in the
--     private hq-design bucket; the campaign-send function makes a long-lived signed link for it when the email goes.
--  2. Surveys & Feedback: an answer with 1 or 2 stars sends an alert to the owner and to Surveys managers.
--  3. Blog: a publisher can give an article a "publish on" day and time; a job every 10 minutes publishes it then.
--  4. Events: the public sign-up form has a "keep me posted" box. Someone who ticks it and gives an email joins the
--     Email Marketing list "events" as agreed (their own tick, dated). Someone who once stopped emails is left as they are.
-- Nothing here sends, posts or publishes by itself except the blog articles a publisher scheduled.
begin;

-- ---------- 1. Email Marketing picture ----------
alter table public.email_marketing_campaigns add column if not exists design_id bigint references public.design_items(id) on delete set null;

-- the approved pictures a campaign can use, and which campaign uses which
create or replace function public.email_picture_choices()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
 if not public.em_can('view') then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 return jsonb_build_object('can_pick', public.em_can('manage'),
  'pictures', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'title', d.title, 'thumb_path', d.thumb_path, 'path', coalesce(d.export_path, d.thumb_path),
      'width', d.width, 'height', d.height) order by d.updated_at desc), '[]'::jsonb)
    from (select * from public.design_items where kind = 'design' and status = 'approved' and binned_at is null and coalesce(export_path, thumb_path) is not null
          order by updated_at desc limit 60) d),
  'campaigns', (select coalesce(jsonb_object_agg(c.id::text, c.design_id), '{}'::jsonb) from public.email_marketing_campaigns c where c.design_id is not null));
end $function$;

create or replace function public.email_marketing_campaign_picture(campaign_id_ bigint, design_id_ bigint)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns;
begin
 if not public.em_can('manage') then raise exception 'You cannot manage campaigns.' using errcode='42501'; end if;
 select * into c from public.email_marketing_campaigns where id = campaign_id_ for update;
 if not found then raise exception 'Campaign not found.'; end if;
 if c.status in ('scheduled', 'sending', 'sent') then raise exception 'This campaign can no longer be changed. Make a copy instead.'; end if;
 if design_id_ is not null and not exists (select 1 from public.design_items d where d.id = design_id_ and d.kind = 'design' and d.status = 'approved'
      and d.binned_at is null and coalesce(d.export_path, d.thumb_path) is not null) then
  raise exception 'Choose a design that has been approved in Design Studio.';
 end if;
 if c.design_id is distinct from design_id_ then
  update public.email_marketing_campaigns set design_id = design_id_, content_at = now(), updated_by = auth.uid(), updated_at = now() where id = campaign_id_;
  insert into public.email_marketing_events(campaign_id, kind, detail) values (campaign_id_, 'campaign_updated', jsonb_build_object('picture', design_id_));
 end if;
 return campaign_id_;
end $function$;

-- every email of a campaign with a picture carries a marker where the picture goes and the picture's path;
-- the campaign-send function swaps the marker for the picture (or takes it out)
create or replace function public.em_render(c public.email_marketing_campaigns, k public.email_marketing_contacts)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare a public.hq_mail_aliases; kit jsonb := public.email_brand(c.brand_domain); frm text; nm text := coalesce(nullif(split_part(btrim(coalesce(k.display_name,'')), ' ', 1),''), 'there');
  body text; link text := 'https://lytmoz.com/unsubscribe/?t=' || coalesce(k.unsub_token::text, '00000000-0000-0000-0000-000000000000'); org text := kit->>'brand';
  pic text;
begin
 select * into a from public.hq_mail_aliases where id = c.from_alias_id and domain = c.brand_domain;
 if not found then select * into a from public.hq_mail_aliases where domain = c.brand_domain order by is_default desc, (local_part = 'info') desc, id limit 1; end if;
 frm := case when a.id is null then public.mail_from() else a.display_name || ' <' || a.local_part || '@' || a.domain || '>' end;
 body := replace(c.body_text, '{name}', nm);
 if c.design_id is not null then
  select coalesce(d.export_path, d.thumb_path) into pic from public.design_items d where d.id = c.design_id and d.status = 'approved' and d.binned_at is null;
 end if;
 return jsonb_build_object('from', frm, 'subject', replace(c.subject, '{name}', nm), 'preview', c.preview_text,
   'text', body || E'\n\n--\nYou get this email because you agreed to hear from ' || org || E'.\nUnsubscribe: ' || link,
   'html', public.em_layout(kit, c.preview_text, null, case when pic is not null then '<!--LZPIC-->' else '' end || public.em_body_html(body, kit->>'main'), null, null,
             'You get this email because you agreed to hear from ' || org || '. Unsubscribe: ' || link),
   'unsubscribe', link, 'org', org, 'body', body, 'provider', kit->>'provider', 'picture_path', pic);
end $function$;

-- the preview now shows the picture too (design_ is optional, so the earlier call still works)
drop function if exists public.email_marketing_preview(text, text, text, text);
create or replace function public.email_marketing_preview(brand_ text, subject_ text, preview_text_ text, body_text_ text, design_ bigint default null)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare c public.email_marketing_campaigns; k public.email_marketing_contacts;
begin
 if not public.em_can('view') then raise exception 'You cannot view Email Marketing.' using errcode='42501'; end if;
 if not exists (select 1 from public.hq_mail_domains where domain = brand_) then raise exception 'Choose the company.'; end if;
 c.brand_domain := brand_; c.subject := left(coalesce(subject_, ''), 200); c.preview_text := left(preview_text_, 240); c.body_text := left(coalesce(body_text_, ''), 30000);
 c.design_id := design_;
 k.display_name := 'Ama'; k.unsub_token := null;
 return public.em_render(c, k);
end $function$;

-- Email Marketing people may open the pictures of approved designs (to choose one and see the preview)
create or replace function public.ds_object_read_ok(name_ text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select exists (select 1 from public.design_media m where m.path=name_ and (
   (m.status='active' and public.ds_can('view'))
   or (m.status='pending' and m.uploaded_by=(select auth.uid()))
   or (m.status='active' and public.ds_social_reader() and exists (select 1 from public.design_items d join public.design_post_links l on l.design_id=d.id
        where d.binned_at is null and d.status='approved' and (d.thumb_path=name_ or d.export_path=name_)))
   or (m.status='active' and public.em_can('view') and exists (select 1 from public.design_items d
        where d.binned_at is null and d.status='approved' and (d.thumb_path=name_ or d.export_path=name_)))))
$function$;

-- ---------- 2. Surveys: alert on a low score ----------
create or replace function public.sf_low_score_alert()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare s public.hq_surveys; who text; r record;
begin
 if new.rating is null or new.rating > 2 then return new; end if;
 select * into s from public.hq_surveys where id = new.survey_id;
 who := coalesce(nullif(btrim(coalesce(new.respondent_name, '')), ''), 'Someone');
 for r in select p.id from public.profiles p where p.role = 'admin'
          union select st.profile_id from public.staff st where st.status = 'active' and public.has_permission_for(st.profile_id, 'surveys.manage') loop
  perform public.nc_notify(r.id, 'Low score: ' || new.rating || ' of 5 on ' || coalesce(s.title, 'a survey'),
    who || ' gave ' || new.rating || ' of 5. Open Surveys & Feedback to read the answer and follow up.', 'Surveys & Feedback', 'surveys', 'high');
 end loop;
 return new;
end $function$;
drop trigger if exists sf_low_score_alert on public.hq_survey_responses;
create trigger sf_low_score_alert after insert on public.hq_survey_responses for each row execute function public.sf_low_score_alert();

-- ---------- 3. Blog: publish on a set day ----------
alter table public.hq_blog_posts add column if not exists publish_at timestamptz, add column if not exists publish_set_by uuid references public.profiles(id) on delete set null;
alter table public.hq_blog_events drop constraint if exists hq_blog_events_event_check;
alter table public.hq_blog_events add constraint hq_blog_events_event_check check (event = any (array['created','edited','sent_for_review','sent_back','published','unpublished','archived','restored','scheduled','unscheduled']));

-- a date only waits on articles that are not out yet
create or replace function public.blog_publish_at_clear()
 returns trigger language plpgsql set search_path to '' as $function$
begin
 if new.status not in ('draft', 'review') then new.publish_at := null; new.publish_set_by := null; end if;
 return new;
end $function$;
drop trigger if exists blog_publish_at_clear on public.hq_blog_posts;
create trigger blog_publish_at_clear before update on public.hq_blog_posts for each row execute function public.blog_publish_at_clear();

create or replace function public.blog_post_schedule(id_ bigint, at_ timestamptz)
 returns timestamptz language plpgsql security definer set search_path to '' as $function$
declare p public.hq_blog_posts;
begin
 if not public.blog_can('publish') then raise exception 'Only a publisher can set a publish date.' using errcode='42501'; end if;
 select * into p from public.hq_blog_posts where id = id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 if p.status not in ('draft', 'review') then raise exception 'Only an article that is not out yet can get a publish date.'; end if;
 if at_ is not null and (at_ < now() + interval '5 minutes' or at_ > now() + interval '1 year') then raise exception 'Choose a time from a few minutes from now to a year ahead.'; end if;
 if at_ is null and p.publish_at is null then return null; end if;
 update public.hq_blog_posts set publish_at = at_, publish_set_by = case when at_ is null then null else auth.uid() end, updated_at = now() where id = id_;
 insert into public.hq_blog_events(post_id, event, note) values (id_, case when at_ is null then 'unscheduled' else 'scheduled' end,
   case when at_ is null then '' else 'Publishes ' || to_char(at_ at time zone 'UTC', 'DD Mon YYYY HH24:MI') || ' UTC' end);
 return at_;
end $function$;

-- every 10 minutes: articles whose day has come go out, in the name of the publisher who set the day
create or replace function public.blog_tick()
 returns integer language plpgsql security definer set search_path to '' as $function$
declare p record; n integer := 0;
begin
 for p in select * from public.hq_blog_posts where status in ('draft', 'review') and publish_at is not null and publish_at <= now() order by publish_at limit 50 for update skip locked loop
  -- only while whoever set the day may still publish
  if p.publish_set_by is null or not (exists (select 1 from public.profiles x where x.id = p.publish_set_by and x.role = 'admin')
       or public.has_permission_for(p.publish_set_by, 'blog.publish')) then
   update public.hq_blog_posts set publish_at = null, publish_set_by = null where id = p.id;
   insert into public.hq_blog_events(post_id, event, note, actor) values (p.id, 'unscheduled', 'Not published: whoever set the day can no longer publish.', null);
   continue;
  end if;
  update public.hq_blog_posts set status = 'published', published_at = coalesce(published_at, now()), published_by = p.publish_set_by, updated_at = now() where id = p.id;
  insert into public.hq_blog_events(post_id, event, note, actor) values (p.id, 'published', 'Published on the day that was set.', p.publish_set_by);
  n := n + 1;
 end loop;
 return n;
end $function$;

create or replace function public.blog_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
 if auth.uid() is null or not public.blog_can('view') then raise exception 'You cannot see the Blog.' using errcode='42501'; end if;
 return jsonb_build_object('me',auth.uid(),'can_write',public.blog_can('write'),'can_publish',public.blog_can('publish'),
  'categories',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name) order by c.name),'[]'::jsonb) from public.hq_blog_categories c),
  'posts',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'slug',p.slug,'excerpt',p.excerpt,'category_id',p.category_id,'status',p.status,'author',p.author,
     'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.author),'words',array_length(regexp_split_to_array(btrim(p.body),'\s+'),1),
     'published_at',p.published_at,'updated_at',p.updated_at,'publish_at',p.publish_at) order by p.updated_at desc),'[]'::jsonb) from (select * from public.hq_blog_posts order by updated_at desc limit 300) p));
end $function$;

-- ---------- 4. Events: "keep me posted" on the public sign-up ----------
alter table public.hq_event_attendees add column if not exists keep_posted boolean not null default false;

drop function if exists public.pub_event_signup(text, text, text, text);
create or replace function public.pub_event_signup(key_ text, name_ text, email_ text, phone_ text, keep_posted_ boolean default false)
 returns boolean language plpgsql security definer set search_path to '' as $function$
declare e public.hq_events; rid bigint; em text := nullif(lower(btrim(coalesce(email_,''))),''); ph text := nullif(btrim(coalesce(phone_,'')),'');
  dom text; k public.email_marketing_contacts; src text;
begin
 select * into e from public.hq_events where share_key=key_ and status='published' and ends_at>now() for key share;
 if not found then raise exception 'Sign-up for this event is closed.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 140 then raise exception 'Enter your name.'; end if;
 if em is null and ph is null then raise exception 'Enter your email or phone number.'; end if;
 if em is not null and (char_length(em)>254 or em !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then raise exception 'Enter a valid email address.'; end if;
 if ph is not null and (char_length(ph)>40 or ph !~ '^[0-9+() -]{6,40}$') then raise exception 'Enter a valid phone number.'; end if;
 if coalesce(keep_posted_, false) and em is null then raise exception 'Enter your email so we can keep you posted.'; end if;
 if not exists(select 1 from public.hq_event_attendees where event_id=e.id and status<>'cancelled' and ((em is not null and lower(email)=em) or (ph is not null and phone=ph))) then
  if (select count(*) from public.hq_event_attendees where event_id=e.id and registered_by is null and created_at > now()-interval '1 hour') >= 200 then raise exception 'Too many sign-ups right now. Please try again later.'; end if;
  insert into public.hq_event_attendees(event_id,full_name,email,phone,keep_posted) values (e.id,btrim(name_),em,ph,coalesce(keep_posted_,false)) returning id into rid;
  insert into public.hq_event_events(event_id,attendee_id,kind,detail) values (e.id,rid,'attendee_registered',jsonb_build_object('full_name',btrim(name_),'public_link',true,'keep_posted',coalesce(keep_posted_,false)));
 elsif coalesce(keep_posted_, false) then
  update public.hq_event_attendees set keep_posted = true, updated_at = now() where event_id=e.id and status<>'cancelled' and lower(email)=em;
 end if;
 -- their own tick is their agreement to Lytmoz's emails, written down with the event and the time
 if coalesce(keep_posted_, false) and em ~* '^[A-Z0-9.!#$%&''*+/=?^_`{|}~-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' then
  select domain into dom from public.hq_mail_domains where is_main limit 1;
  src := left('Ticked "keep me posted" when signing up for ' || e.name || ' (public event form)', 240);
  select * into k from public.email_marketing_contacts where lower(email) = em and brand_domain is not distinct from dom for update;
  if not found then
   insert into public.email_marketing_contacts(email, display_name, tags, consent_status, consent_source, consented_at, brand_domain, created_by, updated_by)
   values (em, left(btrim(name_), 160), array['events'], 'subscribed', src, now(), dom, null, null) returning * into k;
   insert into public.email_marketing_events(contact_id, kind, detail, actor) values (k.id, 'consent_granted', jsonb_build_object('source', 'event sign-up', 'event', e.id), null);
  elsif k.consent_status = 'pending' then
   update public.email_marketing_contacts set consent_status = 'subscribed', consent_source = src, consented_at = now(),
     tags = case when 'events' = any(tags) then tags else array_append(tags, 'events') end, updated_by = null, updated_at = now() where id = k.id;
   insert into public.email_marketing_events(contact_id, kind, detail, actor) values (k.id, 'consent_granted', jsonb_build_object('source', 'event sign-up', 'event', e.id), null);
  elsif k.consent_status = 'subscribed' and not ('events' = any(k.tags)) then
   update public.email_marketing_contacts set tags = array_append(tags, 'events'), updated_at = now() where id = k.id;
  end if; -- someone who stopped emails, bounced or complained is left exactly as they are
 end if;
 return true;
end $function$;

-- ---------- grants ----------
revoke all on function public.email_picture_choices(), public.email_marketing_campaign_picture(bigint, bigint),
  public.email_marketing_preview(text, text, text, text, bigint), public.blog_post_schedule(bigint, timestamptz), public.blog_context() from public, anon;
grant execute on function public.email_picture_choices(), public.email_marketing_campaign_picture(bigint, bigint),
  public.email_marketing_preview(text, text, text, text, bigint), public.blog_post_schedule(bigint, timestamptz), public.blog_context() to authenticated;
revoke all on function public.em_render(public.email_marketing_campaigns, public.email_marketing_contacts), public.sf_low_score_alert(),
  public.blog_tick(), public.blog_publish_at_clear() from public, anon, authenticated;
revoke all on function public.pub_event_signup(text, text, text, text, boolean) from public;
grant execute on function public.pub_event_signup(text, text, text, text, boolean) to anon, authenticated;

-- the publishing job (pg_cron), every 10 minutes
do $$ begin
 if exists (select 1 from pg_extension where extname = 'pg_cron') then
  perform cron.unschedule(jobid) from cron.job where jobname = 'blog-publish';
  perform cron.schedule('blog-publish', '*/10 * * * *', 'select public.blog_tick()');
 end if;
end $$;

commit;
