-- Checks for 20270101120000_marketing_creative_fixes.sql. Each prints "ok - ..." or stops with the failing check.
\set QUIET on
create or replace function pg_temp.ok(c boolean, what text) returns void language plpgsql as $$ begin if c is not true then raise exception 'FAILED: %', what; end if; raise notice 'ok - %', what; end $$;
create or replace function pg_temp.fails(sql text, what text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok - % (%)', what, left(sqlerrm, 70); return; end; raise exception 'FAILED (no error): %', what; end $$;
create or replace function pg_temp.as_(u text) returns void language sql as $$ select set_config('test.uid', coalesce(u, ''), false) $$;
set client_min_messages = notice;

insert into public.profiles(id, role, name, email) values
 ('00000000-0000-0000-0000-00000000000a', 'admin', 'Owner', 'o@x.test'), ('00000000-0000-0000-0000-0000000000a1', 'staff', 'Mia', 'm@x.test'),
 ('00000000-0000-0000-0000-0000000000a2', 'staff', 'Vic', 'v@x.test'), ('00000000-0000-0000-0000-0000000000a3', 'staff', 'Xan', 'x@x.test'),
 ('00000000-0000-0000-0000-0000000000a4', 'staff', 'Sam', 's@x.test'), ('00000000-0000-0000-0000-0000000000a5', 'staff', 'Pat', 'p@x.test'),
 ('00000000-0000-0000-0000-0000000000a6', 'staff', 'Wes', 'w@x.test');
insert into public.staff(profile_id) select id from public.profiles where role = 'staff';
insert into public.test_perms values ('00000000-0000-0000-0000-0000000000a1', 'emailmarketing.manage'), ('00000000-0000-0000-0000-0000000000a2', 'emailmarketing.view'),
 ('00000000-0000-0000-0000-0000000000a4', 'surveys.manage'), ('00000000-0000-0000-0000-0000000000a5', 'blog.publish'), ('00000000-0000-0000-0000-0000000000a6', 'blog.write');
insert into public.hq_mail_domains values ('lytmoz.com', 'Lytmoz', true), ('mozlyt.com', 'MOZLYT', false);
insert into public.design_items(id, title, status, thumb_path, export_path, binned_at) values
 (1, 'January offer', 'approved', 'd/1/thumb.jpg', 'd/1/full.png', null), (2, 'Draft flyer', 'draft', 'd/2/thumb.jpg', 'd/2/full.png', null),
 (3, 'Old banner', 'approved', 'd/3/thumb.jpg', 'd/3/full.png', now());
insert into public.design_media(path) values ('d/1/thumb.jpg'), ('d/1/full.png'), ('d/2/thumb.jpg'), ('d/3/thumb.jpg');
insert into public.email_marketing_campaigns(id, name, subject, body_text, brand_domain, status, content_at) values
 (10, 'Jan', 'Hello', 'Hi {name}', 'lytmoz.com', 'draft', now() - interval '1 day'), (11, 'Old', 'Sent', 'Done', 'lytmoz.com', 'sent', now() - interval '2 days');

-- ---------- Email Marketing picture ----------
select pg_temp.as_('00000000-0000-0000-0000-0000000000a3');
select pg_temp.fails('select public.email_picture_choices()', 'someone without Email Marketing cannot list pictures');
select pg_temp.ok(public.ds_object_read_ok('d/1/thumb.jpg') is false, 'someone without Email Marketing cannot open an approved picture');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a2');
select pg_temp.ok((select jsonb_agg(x->'id') from jsonb_array_elements(public.email_picture_choices()->'pictures') x) = '[1]'::jsonb, 'viewers see approved, unbinned designs only');
select pg_temp.ok((public.email_picture_choices()->>'can_pick')::boolean is false, 'a viewer cannot pick');
select pg_temp.fails('select public.email_marketing_campaign_picture(10, 1)', 'a viewer cannot change a campaign picture');
select pg_temp.ok(public.ds_object_read_ok('d/1/thumb.jpg') and public.ds_object_read_ok('d/1/full.png'), 'Email Marketing viewers can open approved pictures');
select pg_temp.ok(public.ds_object_read_ok('d/2/thumb.jpg') is false and public.ds_object_read_ok('d/3/thumb.jpg') is false, '... but not drafts or binned ones');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a1');
select pg_temp.fails('select public.email_marketing_campaign_picture(10, 2)', 'a draft design cannot go in an email');
select pg_temp.fails('select public.email_marketing_campaign_picture(10, 3)', 'a binned design cannot go in an email');
select pg_temp.fails('select public.email_marketing_campaign_picture(11, 1)', 'a sent campaign cannot change');
select public.email_marketing_campaign_picture(10, 1);
select pg_temp.ok((select design_id = 1 and content_at > now() - interval '1 minute' from public.email_marketing_campaigns where id = 10), 'the picture is kept, and the campaign needs a new test');
select pg_temp.ok(exists (select 1 from public.email_marketing_events where campaign_id = 10 and kind = 'campaign_updated' and detail->>'picture' = '1'), 'the change is in the history');
select pg_temp.ok((public.email_picture_choices()->'campaigns'->>'10') = '1', 'the list says which campaign uses which picture');
select pg_temp.ok((select (r->>'html') like '%<!--LZPIC--><p>Hi there</p>%' and r->>'picture_path' = 'd/1/full.png'
   from (select public.em_render(c, null::public.email_marketing_contacts) r from public.email_marketing_campaigns c where id = 10) x), 'the email carries the marker above the message and the full picture''s path');
select pg_temp.ok((select (r->>'html') not like '%LZPIC%' and r->'picture_path' = 'null'::jsonb
   from (select public.em_render(c, null::public.email_marketing_contacts) r from public.email_marketing_campaigns c where id = 11) x), 'a campaign without a picture has no marker');
select pg_temp.ok((public.email_marketing_preview('lytmoz.com', 'S', '', 'Body', 1)->>'html') like '%<!--LZPIC-->%', 'the preview shows the picture');
select pg_temp.ok((public.email_marketing_preview('lytmoz.com', 'S', '', 'Body', 2)->>'html') not like '%LZPIC%', 'the preview never shows a draft design');
select pg_temp.ok((public.email_marketing_preview(brand_ => 'lytmoz.com', subject_ => 'S', preview_text_ => '', body_text_ => 'Body')->>'html') not like '%LZPIC%', 'the old four-part preview call still works');
select public.email_marketing_campaign_picture(10, null);
select pg_temp.ok((select design_id is null from public.email_marketing_campaigns where id = 10), 'the picture can be taken off');
select public.email_marketing_campaign_picture(10, 1);
update public.design_items set binned_at = now() where id = 1;
select pg_temp.ok((select (r->>'html') not like '%LZPIC%' from (select public.em_render(c, null::public.email_marketing_contacts) r from public.email_marketing_campaigns c where id = 10) x), 'a picture binned later no longer goes out');
update public.design_items set binned_at = null where id = 1;

-- ---------- Surveys: alert on a low score ----------
insert into public.hq_surveys(id, title) values (5, 'After your massage');
select pg_temp.as_(null);
insert into public.hq_survey_responses(survey_id, respondent_name, rating) values (5, 'Ama', 2);
select pg_temp.ok((select array_agg(recipient_id order by recipient_id)::text from public.hq_notifications) = '{00000000-0000-0000-0000-00000000000a,00000000-0000-0000-0000-0000000000a4}', 'a 2-star answer alerts the owner and the Surveys manager only');
select pg_temp.ok((select bool_and(title = 'Low score: 2 of 5 on After your massage' and priority = 'high' and link = 'surveys' and body like 'Ama gave 2 of 5.%') from public.hq_notifications), 'the alert says the score, the survey and who');
insert into public.hq_survey_responses(survey_id, rating) values (5, 3), (5, null);
select pg_temp.ok((select count(*) from public.hq_notifications) = 2, '3 stars or no rating sends nothing');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a4');
insert into public.hq_survey_responses(survey_id, rating) values (5, 1);
select pg_temp.ok((select count(*) from public.hq_notifications where title like 'Low score: 1%') = 1 and not exists (select 1 from public.hq_notifications where title like 'Low score: 1%' and recipient_id = '00000000-0000-0000-0000-0000000000a4'),
  'a manager who records a 1-star answer is not alerted about it, the owner is');

-- ---------- Blog: publish on a day ----------
insert into public.hq_blog_posts(id, title, slug, status, author) values (20, 'Five stretches', 'five-stretches', 'review', '00000000-0000-0000-0000-0000000000a6'),
  (21, 'Old news', 'old-news', 'draft', '00000000-0000-0000-0000-0000000000a6'), (22, 'Out already', 'out-already', 'published', null);
select pg_temp.as_('00000000-0000-0000-0000-0000000000a6');
select pg_temp.fails($$select public.blog_post_schedule(20, now() + interval '1 day')$$, 'a writer cannot set a publish day');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a5');
select pg_temp.fails($$select public.blog_post_schedule(20, now() + interval '2 minutes')$$, 'the day must be at least a few minutes away');
select pg_temp.fails($$select public.blog_post_schedule(20, now() + interval '2 years')$$, '... and within a year');
select pg_temp.fails($$select public.blog_post_schedule(22, now() + interval '1 day')$$, 'an article that is out cannot get a day');
select public.blog_post_schedule(20, now() + interval '1 hour');
select pg_temp.ok((select publish_at > now() and publish_set_by = '00000000-0000-0000-0000-0000000000a5' from public.hq_blog_posts where id = 20), 'a publisher sets the day');
select pg_temp.ok(exists (select 1 from public.hq_blog_events where post_id = 20 and event = 'scheduled'), 'the day is in the history');
select pg_temp.ok((select (x->>'publish_at') is not null from jsonb_array_elements(public.blog_context()->'posts') x where (x->>'id')::int = 20), 'the Blog shows the day');
select pg_temp.as_(null);
select pg_temp.ok(public.blog_tick() = 0, 'nothing goes out before its day');
update public.hq_blog_posts set publish_at = now() - interval '1 minute' where id = 20;
select pg_temp.ok(public.blog_tick() = 1, 'on its day, the article goes out');
select pg_temp.ok((select status = 'published' and published_by = '00000000-0000-0000-0000-0000000000a5' and publish_at is null and published_at is not null from public.hq_blog_posts where id = 20),
  'it is published in the name of the publisher who set the day, and the day is cleared');
select pg_temp.ok(exists (select 1 from public.hq_blog_events where post_id = 20 and event = 'published' and actor = '00000000-0000-0000-0000-0000000000a5'), 'the history says who');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a5');
select public.blog_post_schedule(21, now() + interval '1 hour');
delete from public.test_perms where k = 'blog.publish';
update public.hq_blog_posts set publish_at = now() - interval '1 minute' where id = 21;
select pg_temp.as_(null);
select pg_temp.ok(public.blog_tick() = 0, 'when whoever set the day can no longer publish, nothing goes out');
select pg_temp.ok((select status = 'draft' and publish_at is null from public.hq_blog_posts where id = 21) and exists (select 1 from public.hq_blog_events where post_id = 21 and event = 'unscheduled'), '... the article stays a draft and the day is taken off, with a note');
insert into public.test_perms values ('00000000-0000-0000-0000-0000000000a5', 'blog.publish');
select pg_temp.as_('00000000-0000-0000-0000-0000000000a5');
select public.blog_post_schedule(21, now() + interval '1 hour');
update public.hq_blog_posts set status = 'archived' where id = 21;
select pg_temp.ok((select publish_at is null from public.hq_blog_posts where id = 21), 'archiving an article takes its day off');

-- ---------- Events: keep me posted ----------
select pg_temp.as_(null);
insert into public.hq_events(id, name, starts_at, ends_at, status, share_key) values (30, 'Wellness Saturday', now() + interval '2 days', now() + interval '2 days 3 hours', 'published', 'k30');
select public.pub_event_signup('k30', 'Kofi', 'kofi@x.test', null);
select pg_temp.ok(not exists (select 1 from public.email_marketing_contacts), 'no tick, no email list');
select pg_temp.fails($$select public.pub_event_signup('k30', 'Esi', null, '0244000000', true)$$, 'a tick needs an email');
select public.pub_event_signup('k30', 'Akua', 'Akua@X.test', null, true);
select pg_temp.ok((select consent_status = 'subscribed' and tags = '{events}' and brand_domain = 'lytmoz.com' and consent_source like 'Ticked "keep me posted" when signing up for Wellness Saturday%' and consented_at is not null
   from public.email_marketing_contacts where email = 'akua@x.test'), 'a tick with an email joins the "events" list as agreed, with where and when');
select pg_temp.ok((select keep_posted from public.hq_event_attendees where email = 'akua@x.test'), 'the attendee record shows the tick');
select pg_temp.ok(exists (select 1 from public.email_marketing_events where kind = 'consent_granted' and detail->>'source' = 'event sign-up'), 'the agreement is in the history');
insert into public.email_marketing_contacts(email, consent_status, unsubscribed_at, brand_domain) values ('yaw@x.test', 'unsubscribed', now() - interval '1 day', 'lytmoz.com');
insert into public.email_marketing_contacts(email, consent_status, tags, brand_domain) values ('efua@x.test', 'pending', '{clients}', 'lytmoz.com');
select public.pub_event_signup('k30', 'Yaw', 'yaw@x.test', null, true), public.pub_event_signup('k30', 'Efua', 'efua@x.test', null, true);
select pg_temp.ok((select consent_status = 'unsubscribed' and tags = '{}' from public.email_marketing_contacts where email = 'yaw@x.test'), 'someone who stopped emails is left as they are');
select pg_temp.ok((select consent_status = 'subscribed' and tags = '{clients,events}' from public.email_marketing_contacts where email = 'efua@x.test'), 'someone waiting for their OK is now agreed, and keeps their lists');
select public.pub_event_signup('k30', 'Akua', 'akua@x.test', null, true);
select pg_temp.ok((select count(*) from public.hq_event_attendees where email = 'akua@x.test') = 1 and (select count(*) from public.email_marketing_contacts where email = 'akua@x.test') = 1, 'signing up twice makes nothing twice');
select public.pub_event_signup('k30', 'Kofi', 'kofi@x.test', null, true);
select pg_temp.ok((select keep_posted from public.hq_event_attendees where email = 'kofi@x.test') and exists (select 1 from public.email_marketing_contacts where email = 'kofi@x.test' and consent_status = 'subscribed'),
  'someone already signed up can tick later');

-- ---------- who may call what ----------
select pg_temp.ok(has_function_privilege('anon', 'public.pub_event_signup(text,text,text,text,boolean)', 'execute'), 'the public form can sign people up');
select pg_temp.ok(not has_function_privilege('anon', 'public.blog_tick()', 'execute') and not has_function_privilege('authenticated', 'public.blog_tick()', 'execute'), 'nobody can run the publishing job by hand');
select pg_temp.ok(not has_function_privilege('authenticated', 'public.em_render(public.email_marketing_campaigns,public.email_marketing_contacts)', 'execute'), 'emails are only rendered inside the database');
select pg_temp.ok(not has_function_privilege('anon', 'public.email_picture_choices()', 'execute') and has_function_privilege('authenticated', 'public.email_picture_choices()', 'execute'), 'picture choices need a sign-in');
select pg_temp.ok(not exists (select 1 from pg_proc where proname = 'pub_event_signup' and pronargs = 4), 'the old sign-up without the tick is gone');
