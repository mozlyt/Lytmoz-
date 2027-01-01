-- Sales & Clients first three fixes: checks on the local stand-in. Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;

-- one customer list
select pg_temp.ok('existing people are filled in: Akosua once, Yaw once, Esi, Kwame', (select count(*) = 4 from public.hq_contacts), (select string_agg(name, ', ') from public.hq_contacts));
select pg_temp.ok('the client account, her lead and her shop purchase are one contact (+233 and 0 numbers match)',
  (select count(distinct contact_id) = 1 and count(*) = 3 from public.hq_contact_links l join public.hq_contacts c on c.id = l.contact_id where c.phone_norm = '0241112222'));
select pg_temp.ok('the gig order email joins the loyalty member by email', (select count(distinct contact_id) = 1 from public.hq_contact_links where (source, source_id) in (('lead', '2'), ('loyalty', '1'))));
select pg_temp.ok('the contact keeps the first name it got (the client account)', (select name = 'Akosua Mensah' and profile_id is not null from public.hq_contacts where phone_norm = '0241112222'));
insert into public.pos_customers(full_name, phone) values ('Kwame F', '233501231234');
select pg_temp.ok('a new shop customer with a known number joins the partner', (select count(*) = 2 from public.hq_contact_links l join public.hq_contacts c on c.id = l.contact_id where c.phone_norm = '0501231234'));
insert into public.leads(name, whatsapp, message) values ('No number', 'x', 'hello');
select pg_temp.ok('a lead with no real number still saves and gets its own contact', (select count(*) = 1 from public.leads where name = 'No number') and exists (select 1 from public.hq_contacts where name = 'No number' and phone_norm is null));
delete from public.pos_customers where full_name = 'Esi Walk-in';
select pg_temp.ok('removing a shop customer removes the link, not the contact', not exists (select 1 from public.hq_contact_links l join public.hq_contacts c on c.id = l.contact_id where c.name = 'Esi Walk-in') and exists (select 1 from public.hq_contacts where name = 'Esi Walk-in'));
update public.profiles set role = 'staff' where id = '00000000-0000-0000-0000-000000000006';
select pg_temp.ok('a client who becomes staff leaves the client list', not exists (select 1 from public.hq_contact_links where source = 'client'));
update public.profiles set role = 'client' where id = '00000000-0000-0000-0000-000000000006';
select pg_temp.ok('portal link is display only: no business or subscription given', (select business_id is null from public.hq_contacts where phone_norm = '0241112222') and not exists (select 1 from public.subscriptions));

-- Kojo (CRM + Contacts Manage, no Subscriptions)
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
create temp table k_c as select public.sx_contacts() j;
select pg_temp.ok('Contacts shows one list with where each person appears', (select (j->>'manage')::boolean and exists (select 1 from jsonb_array_elements(j->'contacts') x where x->>'name' = 'Akosua Mensah' and x->'where' @> '["client","lead","shop_customer"]' and (x->>'portal')::boolean) from k_c), (select j::text from k_c));
select pg_temp.ok('the lead stage shows on the contact', (select exists (select 1 from jsonb_array_elements(j->'contacts') x where x->>'name' = 'Yaw Tetteh' and x->>'stage' = 'new_prospect') from k_c));
select pg_temp.ok('adding a contact with a known number is refused', pg_temp.err($q$select public.sx_contact_save(null, 'Someone', '0241112222', null)$q$) = 'Someone in Contacts already has this phone number.');
select pg_temp.ok('a contact needs a phone or an email', pg_temp.err($q$select public.sx_contact_save(null, 'Someone', '', '')$q$) like 'Add a phone number or an email%');
select public.sx_contact_save(null, 'Abena Walk', '0244000999', 'abena@x.com') \g /dev/null
select pg_temp.ok('adding a new contact works', exists (select 1 from public.hq_contacts where name = 'Abena Walk' and phone_norm = '0244000999'));
select pg_temp.ok('Kojo cannot mark a lead won without Subscriptions Manage', pg_temp.err($q$select public.crm_lead_win(2, 'Tetteh Shop', 'Shop gig · Standard', 15000, 'GHS', 'month', '2027-02-10')$q$) like 'Marking a lead won needs CRM and Subscriptions Manage%');

-- Ama (CRM + Subscriptions Manage + Contacts Use)
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.ok('Ama cannot add contacts with Use only', pg_temp.err($q$select public.sx_contact_save(null, 'X Y', '0244000888', null)$q$) like 'You do not have this app yet%');
select pg_temp.ok('a renewal in the past is refused', pg_temp.err($q$select public.crm_lead_win(2, 'Tetteh Shop', 'Shop gig · Standard', 15000, 'GHS', 'month', '2027-01-01')$q$) = 'The next renewal cannot be in the past.');
create temp table w as select public.crm_lead_win(2, 'Tetteh Shop', 'Shop gig · Standard', 15000, 'GHS', 'month', '2027-02-10') j;
select pg_temp.ok('won lead makes the business and an active subscription', (select s.status = 'active' and s.organization_id is not null and s.client_id is null and s.plan = 'Shop gig · Standard' and s.amount_cents = 15000 and s.renews_on = '2027-02-10' and s.started_on = '2027-01-10'
  from public.subscriptions s where s.id = (select (j->>'subscription_id')::bigint from w)));
select pg_temp.ok('the lead is marked won and remembers the plan', (select stage = 'won' and subscription_id is not null and business_id is not null and won_at is not null and next_action is null from public.crm_lead_details where lead_id = 2));
select pg_temp.ok('the contact gets the business', (select o.name = 'Tetteh Shop' from public.hq_contacts c join public.organizations o on o.id = c.business_id where lower(c.email) = 'yaw@tetteh.com'));
select pg_temp.ok('the history says it was won', (select count(*) = 2 from public.crm_lead_activities where lead_id = 2 and activity_type in ('won', 'stage_changed')));
select pg_temp.ok('winning the same lead twice is refused', pg_temp.err($q$select public.crm_lead_win(2, 'Tetteh Shop', 'Shop gig · Standard', 15000, 'GHS', 'month', '2027-02-10')$q$) = 'This lead is already won. Its plan is in Subscriptions.');
select public.crm_lead_win(1, 'tetteh shop', 'Website care · Basic', 10000, 'GHS', 'year', '2028-01-10') \g /dev/null
select pg_temp.ok('a second win with the same business name reuses the business', (select count(*) = 1 from public.organizations));
select pg_temp.ok('CRM lists what each won lead became', (select jsonb_array_length(public.crm_lead_wins()) = 2));
select pg_temp.ok('Contacts shows the plans of the person''s business', (select (x->>'plans')::int = 2 and x->>'business' = 'Tetteh Shop' from jsonb_array_elements(public.sx_contacts()->'contacts') x where x->>'name' = 'Yaw Tetteh'));

-- subscription states
insert into public.subscriptions(organization_id, plan, amount_cents, currency, renews_on, status) values (1, 'Overdue by date', 5000, 'GHS', '2027-01-05', 'active');
insert into public.subscriptions(organization_id, plan, amount_cents, currency, renews_on, status) values (1, 'Due soon', 5000, 'GHS', '2027-01-13', 'active');
insert into public.subscriptions(organization_id, plan, amount_cents, currency, renews_on, status) values (1, 'Paused one', 5000, 'GHS', '2027-01-05', 'paused');
insert into public.subscriptions(client_id, organization_id, plan, amount_cents, currency, renews_on, status) values ('00000000-0000-0000-0000-000000000006', 1, 'Unpaid invoice', 7000, 'GHS', '2027-02-05', 'active');
insert into public.invoices(amount_cents, currency, due_on, subscription_id, paid_cents) select 7000, 'GHS', '2027-01-06', id, 2000 from public.subscriptions where plan = 'Unpaid invoice';
create temp table a_s as select public.sx_subs() j;
select pg_temp.ok('states: overdue by date, due soon, paused, overdue invoice, active',
  (select string_agg(x->>'plan' || '=' || (x->>'state'), ',' order by x->>'plan') from a_s, jsonb_array_elements(j->'subs') x)
   = 'Due soon=due,Overdue by date=overdue,Paused one=paused,Shop gig · Standard=active,Unpaid invoice=overdue,Website care · Basic=active', (select j::text from a_s));
select pg_temp.ok('what is still owed shows on the plan', (select (x->>'owed')::int = 5000 from a_s, jsonb_array_elements(j->'subs') x where x->>'plan' = 'Unpaid invoice'));
select pg_temp.ok('Ama is not the owner', (select not (j->>'owner')::boolean and (j->>'manage')::boolean and jsonb_array_length(j->'businesses') = 1 from a_s));
select pg_temp.ok('Ama cannot pause a plan', pg_temp.err($q$select public.sx_sub_set_status(1, 'paused')$q$) = 'Only the owner pauses, resumes or stops a subscription.');
select public.sx_add_sub(null, 'Logo refresh', 30000, 'GHS', 'year', '2027-06-01', 1) \g /dev/null
select pg_temp.ok('a subscription can be for a business without a portal account', exists (select 1 from public.subscriptions where plan = 'Logo refresh' and client_id is null and organization_id = 1));
select pg_temp.ok('a subscription needs a client or a business', pg_temp.err($q$select public.sx_add_sub(null, 'X plan', 100, 'GHS', 'month', null, null)$q$) = 'Pick a client or a business.');

-- owner
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select public.sx_sub_set_status((select id from public.subscriptions where plan = 'Paused one'), 'active') \g /dev/null
select pg_temp.ok('the owner resumes a paused plan', (select status = 'active' from public.subscriptions where plan = 'Paused one'));
select pg_temp.ok('the owner sees the owner flag', (select (public.sx_subs()->>'owner')::boolean));

-- reminders (run by the daily job, nobody signed in)
select pg_temp.as_(null);
insert into public.client_account_managers values ('00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000002');
create temp table r1 as select public.subs_remind_run() n;
select pg_temp.ok('reminders: due in 3 days + 3 overdue (paused one now active)', (select n = 4 from r1), (select n::text from r1));
select pg_temp.ok('the renewal reminder goes to the owner when there is no account manager', exists (select 1 from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000001' and title = 'Renews in 3 days: Due soon' and link = 'sx:subs'));
select pg_temp.ok('the overdue invoice reminder goes to the account manager only', (select count(*) = 1 and bool_and(recipient_id = '00000000-0000-0000-0000-000000000002' and priority = 'high') from public.hq_notifications where title = 'Overdue: Unpaid invoice'));
select pg_temp.ok('the reminder text says who and how much', exists (select 1 from public.hq_notifications where body like 'Tetteh Shop · GHS 50.00 · renews 13 Jan.%'), (select string_agg(body, ' | ') from public.hq_notifications));
create temp table r2 as select public.subs_remind_run() n;
select pg_temp.ok('running again the same day sends nothing twice', (select n = 0 from r2) and (select count(*) = 4 from public.hq_notifications), (select count(*)::text from public.hq_notifications));
select pg_temp.ok('the daily job is not callable by signed-in people', not has_function_privilege('authenticated', 'public.subs_remind_run()', 'execute'));
select pg_temp.ok('the contact tables are closed to the browser', not has_table_privilege('authenticated', 'public.hq_contacts', 'select') and not has_table_privilege('anon', 'public.hq_contact_links', 'select'));

select case when pass then 'ok   ' else 'FAIL ' end || name || case when pass then '' else '  [' || left(info, 600) || ']' end from t_res order by n;
select (select count(*) from t_res where pass) || '/' || (select count(*) from t_res) || ' passed';
