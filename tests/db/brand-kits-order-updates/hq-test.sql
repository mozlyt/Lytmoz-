\set ON_ERROR_STOP 1
\o /dev/null
create temp table r(n serial, name text, ok boolean, info text);
create or replace function pg_temp.ck(n text, c boolean, i text default '') returns void language sql as $$ insert into r(name, ok, info) values (n, coalesce(c,false), i) $$;
create or replace function pg_temp.as_(u int) returns void language sql as $$ update auth.cur set uid = case u when 0 then null else ('00000000-0000-0000-0000-00000000000'||u)::uuid end $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;

select pg_temp.ck('two kits seeded', (select count(*) from design_brand_kits where mail_domain is not null) = 2);
select pg_temp.ck('MOZLYT kit green outline', public.email_brand('mozlyt.com')->>'main' = '#0F4C3A' and public.email_brand('mozlyt.com')->>'button' = 'outline' and public.email_brand('mozlyt.com')->>'provider' = 'resend_mozlyt');
select pg_temp.ck('Lytmoz kit copper', public.email_brand('lytmoz.com')->>'accent' = '#C98A5E');

-- rights
select pg_temp.as_(2);
select pg_temp.ck('marketer can send', public.em_can('send'));
select pg_temp.as_(3);
select pg_temp.ck('other staff cannot send or view', not public.em_can('send') and not public.em_can('view'));
select pg_temp.ck('other staff cannot change kit', pg_temp.err($q$select public.email_brand_save('mozlyt.com','MOZLYT','{}'::jsonb,'Georgia','Arial','')$q$) is not null);

-- contacts per company
select pg_temp.as_(2);
select public.email_marketing_contact_save(null,'ama@example.com','Ama',array['vip'],'subscribed','Checkout box',now(),'mozlyt.com');
select public.email_marketing_contact_save(null,'ama@example.com','Ama',array['clients'],'subscribed','Signed form',now(),'lytmoz.com');
select public.email_marketing_contact_save(null,'kofi@example.com','Kofi',array['vip'],'pending',null,null,'mozlyt.com');
select pg_temp.ck('same email twice for one company refused', pg_temp.err($q$select public.email_marketing_contact_save(null,'AMA@example.com','A','{}','pending',null,null,'mozlyt.com')$q$) like '%already in the list%');
select pg_temp.ck('MOZLYT audience = 1 (agreed only, MOZLYT only)', (select count(*) from public.em_audience(null,'mozlyt.com')) = 1);
select pg_temp.ck('Lytmoz audience = 1', (select count(*) from public.em_audience(null,'lytmoz.com')) = 1);
select pg_temp.ck('cannot move agreed contact to other company', pg_temp.err(format($q$select public.email_marketing_contact_save(%s,'ama@example.com','Ama','{}','subscribed','x',now(),'lytmoz.com')$q$, (select id from email_marketing_contacts where brand_domain='mozlyt.com' and email='ama@example.com'))) like '%not agreeing to another%');

-- campaigns per company
select pg_temp.ck('alias of other company refused', pg_temp.err(format($q$select public.email_marketing_campaign_save(null,'Xmas','Hi','', 'Body','', 'draft', %s, 'mozlyt.com')$q$, (select id from hq_mail_aliases where local_part='hello'))) like '%same company%');
select public.email_marketing_campaign_save(null,'MOZLYT December','Hello {name}','A gift for you','Hi {name},

Visit https://mozlyt.com/shop.html for our <b>sale</b>.','', 'draft', (select id from hq_mail_aliases where local_part='info' and domain='mozlyt.com'), 'mozlyt.com') as mc \gset
select pg_temp.ck('campaign brand stored', (select brand_domain from email_marketing_campaigns where id = :mc) = 'mozlyt.com');
select public.em_render(c, k) as rr from email_marketing_campaigns c, email_marketing_contacts k where c.id = :mc and k.email='ama@example.com' and k.brand_domain='mozlyt.com' \gset
select pg_temp.ck('render from MOZLYT address', (:'rr'::jsonb)->>'from' = 'MOZLYT <info@mozlyt.com>', (:'rr'::jsonb)->>'from');
select pg_temp.ck('render uses MOZLYT key', (:'rr'::jsonb)->>'provider' = 'resend_mozlyt');
select pg_temp.ck('render html: logo, green, name, link, escaped tag', (:'rr'::jsonb)->>'html' like '%https://mozlyt.com/img/logo.png%' and (:'rr'::jsonb)->>'html' like '%#0F4C3A%' and (:'rr'::jsonb)->>'html' like '%Hi Ama,%'
   and (:'rr'::jsonb)->>'html' like '%<a href="https://mozlyt.com/shop.html"%' and (:'rr'::jsonb)->>'html' like '%&lt;b&gt;sale&lt;/b&gt;%' and (:'rr'::jsonb)->>'html' not like '%<b>sale%');
select pg_temp.ck('unsubscribe names MOZLYT', (:'rr'::jsonb)->>'text' like '%hear from MOZLYT%');
select pg_temp.ck('preview works for viewer', (public.email_marketing_preview('mozlyt.com','S','P','Body'))->>'html' like '%MOZLYT%');

-- allowance per Resend account
insert into hq_mail(direction, mailbox, from_addr, to_addrs, subject, status) values ('out','support@mozlyt.com','support@mozlyt.com','{a@b.com}','x','sent'),('out','hello@lytmoz.com','hello@lytmoz.com','{a@b.com}','x','sent'),('out','hello@lytmoz.com','hello@lytmoz.com','{a@b.com}','x','sent');
select pg_temp.ck('MOZLYT mail counts on MOZLYT key only', public.mail_quota_for('resend_mozlyt', interval '1 day') = 1 and public.mail_quota_used(interval '1 day') = 2);

-- campaign send by marketer, claim per provider
update email_marketing_campaigns set test_sent_at = now() + interval '1 second' where id = :mc;
select (public.email_marketing_send(:mc, null))->>'people' as people \gset
select pg_temp.ck('send queues 1 MOZLYT person', :'people' = '1');
select public.em_claim(50) as cl \gset
select pg_temp.ck('claim gives MOZLYT item with its key', jsonb_array_length((:'cl'::jsonb)->'items') = 1 and (:'cl'::jsonb)->'items'->0->>'provider' = 'resend_mozlyt');
select pg_temp.ck('campaign send counts on MOZLYT key', public.mail_quota_for('resend_mozlyt', interval '1 day') = 2);

-- order updates
select pg_temp.as_(2);
select pg_temp.ck('marketer cannot switch on', pg_temp.err($q$select public.ou_switch('mozlyt', true)$q$) like '%Only the owner%');
select pg_temp.ck('off: nothing queued', public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',1,'status','new','customer_email','ama@example.com','created_at',now()))) = 0);
select pg_temp.as_(1);
select public.ou_switch('mozlyt', true);
select pg_temp.ck('switched on and dated', (select enabled and enabled_at is not null from hq_order_update_settings where business='mozlyt'));
select pg_temp.as_(0);
delete from kicks;
select public.ou_queue('mozlyt', jsonb_build_array(
  jsonb_build_object('id',1,'status','new','customer_name','Old Buyer','customer_email','old@example.com','created_at',now() - interval '1 day'),
  jsonb_build_object('id',2,'status','new','customer_name','Ama <b>Mensah</b>','customer_email','Ama@Example.com','created_at',clock_timestamp(),'total',450,'currency','GH₵','track_url','https://mozlyt.com/track.html?o=2&k=abc',
      'items', jsonb_build_array(jsonb_build_object('name','Massage gun','qty',1), jsonb_build_object('name','Oil','quantity',2))),
  jsonb_build_object('id',3,'status','new','customer_email','not-an-email','created_at',clock_timestamp()),
  jsonb_build_object('id',4,'status','new','customer_email',null,'created_at',clock_timestamp()))) as q1 \gset
select pg_temp.ck('only the new order with an email is queued', :q1 = 1 and (select count(*) from hq_order_updates) = 1, :'q1');
select pg_temp.ck('sender woken', (select count(*) from kicks) = 1);
select pg_temp.ck('same stage twice not queued', public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',2,'status','new','customer_email','ama@example.com','created_at',clock_timestamp()))) = 0);
select public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',2,'status','paid','customer_email','ama@example.com','created_at',clock_timestamp(),'track_url','https://mozlyt.com/track.html?o=2&k=abc')));
select public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',2,'status','paid','delivery','out','customer_email','ama@example.com','created_at',clock_timestamp(),'track_url','https://mozlyt.com/track.html?o=2&k=abc')));
select pg_temp.ck('late "confirmed" after paid is skipped', public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',2,'status','confirmed','customer_email','ama@example.com','created_at',clock_timestamp()))) = 0);
select pg_temp.ck('stages received, paid, on_the_way', (select string_agg(stage, ',' order by id) from hq_order_updates) = 'received,paid,on_the_way');
select pg_temp.ck('track link with javascript: refused', public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',9,'status','new','customer_email','b@example.com','created_at',clock_timestamp(),'track_url','javascript:alert(1)'))) = 1
   and (select info->>'track_url' from hq_order_updates where order_ref='9') is null);
update hq_order_update_settings set day_cap = 3;
select public.ou_claim(20) as oc \gset
select pg_temp.ck('claim respects day cap (3)', jsonb_array_length(:'oc'::jsonb) = 3);
select pg_temp.ck('claimed from MOZLYT Support with MOZLYT key', (:'oc'::jsonb)->0->>'from' = 'MOZLYT Support <support@mozlyt.com>' and (:'oc'::jsonb)->0->>'provider' = 'resend_mozlyt');
select pg_temp.ck('email escapes the name, shows items, total, button', (:'oc'::jsonb)->0->>'html' like '%Ama &lt;b&gt;Mensah%' is false and (:'oc'::jsonb)->0->>'html' like '%Thank you, Ama!%' and (:'oc'::jsonb)->0->>'html' like '%Massage gun%'
  and (:'oc'::jsonb)->0->>'html' like '%GH₵ 450.00%' and (:'oc'::jsonb)->0->>'html' like '%href="https://mozlyt.com/track.html?o=2&k=abc"%' and (:'oc'::jsonb)->0->>'subject' = 'We have your order #2');
select public.ou_sent(jsonb_build_array(jsonb_build_object('update_id',((:'oc'::jsonb)->0->>'update_id')::bigint,'ok',true,'provider_id','re_1'),
  jsonb_build_object('update_id',((:'oc'::jsonb)->1->>'update_id')::bigint,'ok',false,'retry',true,'error','busy'),
  jsonb_build_object('update_id',((:'oc'::jsonb)->2->>'update_id')::bigint,'ok',false,'error','bad address')));
select pg_temp.ck('sent one is in Sent mail, from support@mozlyt.com', (select count(*) from hq_mail where mailbox='support@mozlyt.com' and subject='We have your order #2' and status='sent' and alias_id is not null) = 1);
select pg_temp.ck('statuses sent/queued/failed', (select string_agg(status, ',' order by id) from hq_order_updates where id in (((:'oc'::jsonb)->0->>'update_id')::bigint, ((:'oc'::jsonb)->1->>'update_id')::bigint, ((:'oc'::jsonb)->2->>'update_id')::bigint)) = 'sent,queued,failed');
select pg_temp.ck('order update counts on MOZLYT allowance', public.mail_quota_for('resend_mozlyt', interval '1 day') = 3);
select pg_temp.as_(2);
select public.ou_context() as ctx \gset
select pg_temp.ck('marketer sees order updates with 6 previews, cannot switch', jsonb_array_length((:'ctx'::jsonb)->'businesses') = 1 and (select count(*) from jsonb_object_keys((:'ctx'::jsonb)->'businesses'->0->'previews')) = 6 and not ((:'ctx'::jsonb)->'businesses'->0->>'can_switch')::boolean);
select pg_temp.as_(3);
select pg_temp.ck('other staff see nothing', jsonb_array_length((public.ou_context())->'businesses') = 0);
select pg_temp.as_(1);
select public.ou_switch('mozlyt', false);
select pg_temp.ck('switch off skips what waits', (select count(*) from hq_order_updates where status='queued') = 0 and (select count(*) from hq_order_updates where status='skipped') >= 1);
select pg_temp.as_(0);
select pg_temp.ck('off again: nothing queued', public.ou_queue('mozlyt', jsonb_build_array(jsonb_build_object('id',20,'status','new','customer_email','z@example.com','created_at',clock_timestamp()))) = 0);
-- kit editing
select pg_temp.as_(2);
select pg_temp.ck('bad colour refused', pg_temp.err($q$select public.email_brand_save('mozlyt.com','MOZLYT','{"main":"green"}'::jsonb,'Georgia','Arial','')$q$) like '%Colours look like%');
select pg_temp.ck('http logo refused', pg_temp.err($q$select public.email_brand_save('mozlyt.com','MOZLYT', public.email_brand('mozlyt.com') || '{"logo_url":"http://x.com/a.png"}','Georgia','Arial','')$q$) like '%https%');
select pg_temp.ck('good kit saved', (public.email_brand_save('mozlyt.com','MOZLYT', public.email_brand('mozlyt.com') || '{"accent":"#c99a49"}','Georgia','Arial','MOZLYT · WhatsApp +233 53 872 9743'))->>'accent' = '#C99A49');
\o
select n, case when ok then 'PASS' else 'FAIL' end, name, info from r order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from r;
