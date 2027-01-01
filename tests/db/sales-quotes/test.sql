-- Quotes with a client link: checks on the local stand-in. Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to anon, authenticated; grant usage on sequence t_res_n_seq to anon, authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;
create temp table v(k text primary key, val text);

-- Ama: CRM + Subscriptions Manage
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.ok('a quote needs lines', pg_temp.err($q$select public.sq_save(null, 2, 'Tetteh Shop', 'Yaw', '0205556666', 'yaw@tetteh.com', 'Shop gig', 'GHS', '[]', 0, '2027-01-24', null)$q$) = 'A quote has 1 to 30 lines.');
select pg_temp.ok('valid-until over 90 days is refused', pg_temp.err($q$select public.sq_save(null, 2, 'Tetteh Shop', 'Yaw', null, null, 'Shop gig', 'GHS', '[{"name":"Shop gig","kind":"month","qty":1,"price_cents":15000}]', 0, '2027-06-01', null)$q$) like 'The quote can be valid%');
insert into v select 'q1', public.sq_save(null, 2, 'Tetteh Shop', 'Yaw Tetteh', '0205556666', 'yaw@tetteh.com', 'Shop gig for Tetteh Shop', 'GHS',
  '[{"name":"Shop gig · Standard","kind":"month","qty":1,"price_cents":15000,"gig":"shop"},{"name":"Setup fee","kind":"once","qty":1,"price_cents":50000},{"name":"Logo refresh","kind":"year","qty":1,"price_cents":30000}]', 5, '2027-01-24', 'Thank you')::text;
select pg_temp.ok('totals are worked out in the database (5% off 950 = 902.50)', (select subtotal_cents = 95000 and total_cents = 90250 and number = 'Q-2027-' || lpad(id::text, 4, '0') and status = 'draft' and token is null from public.hq_quotes where id = (select val::bigint from v where k = 'q1')));
create temp table s1 as select public.sq_send((select val::bigint from v where k = 'q1')) j;
select pg_temp.ok('sending with a small discount opens the link at once', (select j->>'state' = 'sent' and length(j->>'token') = 64 from s1) and (select status = 'sent' and sent_at is not null from public.hq_quotes where id = (select val::bigint from v where k = 'q1')));
select j->>'token' as tok from s1 \gset
select pg_temp.ok('the lead moves to Proposal sent', (select stage = 'proposal_sent' from public.crm_lead_details where lead_id = 2));
select pg_temp.ok('a sent quote cannot be changed', pg_temp.err(format($q$select public.sq_save(%s, 2, 'X Shop', null, null, null, 'Shop', 'GHS', '[{"name":"Gig","kind":"month","qty":1,"price_cents":100}]', 0, '2027-01-20', null)$q$, (select val from v where k = 'q1'))) like 'Only a draft can be changed%');

-- the client, with no sign-in
select pg_temp.as_(null);
set role anon;
create temp table p1 as select public.sq_public(:'tok') j;
reset role;
select pg_temp.ok('the link shows the quote without internal details', (select j->>'state' = 'sent' and j->>'business' = 'Tetteh Shop' and (j->>'total_cents')::int = 90250 and not (j ? 'token') and not (j ? 'events') and not (j ? 'phone') from p1), (select j::text from p1));
select pg_temp.ok('a wrong or short token shows nothing', public.sq_public(repeat('a', 64)) is null and public.sq_public('abc') is null);
select pg_temp.ok('the anonymous visitor cannot read the quotes table', not has_table_privilege('anon', 'public.hq_quotes', 'select') and not has_function_privilege('anon', 'public.sq_list()', 'execute'));
select pg_temp.ok('accepting needs a name', pg_temp.err(format('select public.sq_public_answer(%L, true, %L, null)', (select j->>'token' from s1), 'Y')) = 'Write your full name to accept.');
set role anon;
create temp table a1 as select public.sq_public_answer(:'tok', true, 'Yaw Tetteh', null) j;
reset role;
select pg_temp.ok('the client accepts on the link', (select j->>'state' = 'accepted' and j->>'answered_name' = 'Yaw Tetteh' from a1));
select pg_temp.ok('a subscription starts for each monthly and yearly line, with the discount', (select count(*) = 2 and bool_and(organization_id is not null and client_id is null and status = 'active')
  and sum(amount_cents) filter (where billing_interval = 'month') = 14250 and sum(amount_cents) filter (where billing_interval = 'year') = 28500
  and min(renews_on) filter (where billing_interval = 'month') = '2027-02-10' from public.subscriptions where id in (select unnest(subscription_ids) from public.hq_quotes where id = (select val::bigint from v where k = 'q1'))));
select pg_temp.ok('the one-off setup fee is left to invoice, not charged', (select body like '%One-off lines to invoice: GHS 475.00%' from public.hq_quote_events where quote_id = (select val::bigint from v where k = 'q1') and kind = 'accepted') and not exists (select 1 from public.invoices));
select pg_temp.ok('the lead is won and keeps its first plan', (select stage = 'won' and subscription_id is not null and business_id is not null from public.crm_lead_details where lead_id = 2));
select pg_temp.ok('the person is in Contacts with the business', (select o.name = 'Tetteh Shop' from public.hq_contacts c join public.organizations o on o.id = c.business_id where lower(c.email) = 'yaw@tetteh.com'));
select pg_temp.ok('Ama and the owner are told', (select count(*) = 2 from public.hq_notifications where title like 'Quote accepted:%'));
select pg_temp.ok('answering twice changes nothing', (select public.sq_public_answer((select j->>'token' from s1), false, 'Yaw', 'changed mind')->>'state' = 'accepted'));

-- a big discount waits for the owner
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
insert into v select 'q2', public.sq_save(null, null, 'Owusu Pharmacy', 'Abena', '0244000999', null, 'Website care', 'GHS', '[{"name":"Website care · Basic","kind":"month","qty":1,"price_cents":10000}]', 25, '2027-01-24', null)::text;
create temp table s2 as select public.sq_send((select val::bigint from v where k = 'q2')) j;
select pg_temp.ok('a 25% discount waits for the owner''s OK, with no link yet', (select j->>'state' = 'awaiting_ok' and not (j ? 'token') from s2) and (select status = 'awaiting_ok' and token is null and approval_id is not null from public.hq_quotes where id = (select val::bigint from v where k = 'q2')));
select pg_temp.ok('it is in Approvals for the owner', exists (select 1 from public.gov_approvals a join public.gov_approval_steps s on s.approval_id = a.id where a.kind = 'quote_discount' and a.status = 'pending' and s.rule = 'owner' and (a.subject->>'quote_id')::bigint = (select val::bigint from v where k = 'q2')));
update public.gov_approvals set status = 'approved' where kind = 'quote_discount';
select pg_temp.ok('the owner''s OK opens the link', (select status = 'sent' and length(token) = 64 from public.hq_quotes where id = (select val::bigint from v where k = 'q2')));
select pg_temp.ok('Ama is told it was approved', exists (select 1 from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000002' and title like 'Quote approved:%'));
select public.sq_mark((select val::bigint from v where k = 'q2'), 'declined', 'Too expensive for now') \g /dev/null
select pg_temp.ok('staff can mark a sent quote declined', (select status = 'declined' and decline_reason = 'Too expensive for now' from public.hq_quotes where id = (select val::bigint from v where k = 'q2')));
insert into v select 'q3', public.sq_copy((select val::bigint from v where k = 'q2'))::text;
select pg_temp.ok('a copy is a new draft', (select status = 'draft' and token is null and discount_pct = 25 from public.hq_quotes where id = (select val::bigint from v where k = 'q3')));

-- Kojo: CRM only
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
insert into v select 'q4', public.sq_save(null, null, 'Kofi Motors', null, '0200000000', null, 'App care', 'USD', '[{"name":"App care","kind":"month","qty":2,"price_cents":5000}]', 0, '2027-01-11', null)::text;
select public.sq_send((select val::bigint from v where k = 'q4')) \g /dev/null
select pg_temp.ok('Kojo (no Subscriptions) cannot mark a quote accepted', pg_temp.err(format($q$select public.sq_mark(%s, 'accepted', 'Kofi on the phone')$q$, (select val from v where k = 'q4'))) like 'Marking a quote accepted starts subscriptions%');
update public.hq_quotes set valid_until = '2027-01-09' where id = (select val::bigint from v where k = 'q4');
select pg_temp.ok('a quote past its date reads as expired, and its link cannot be accepted', (select public.sq_public(token)->>'state' = 'expired' and public.sq_public_answer(token, true, 'Kofi Mensah', null)->>'state' = 'expired' from public.hq_quotes where id = (select val::bigint from v where k = 'q4')));
select public.sq_mark((select val::bigint from v where k = 'q4'), 'withdrawn', null) \g /dev/null
select pg_temp.ok('a taken-back link shows as withdrawn', (select public.sq_public(token)->>'state' = 'withdrawn' from public.hq_quotes where id = (select val::bigint from v where k = 'q4')));
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
select pg_temp.ok('a client account cannot list quotes', pg_temp.err('select public.sq_list()') like 'Quotes need CRM or Subscriptions%');

-- owner
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.ok('the owner sends a big discount without asking', (select public.sq_send((select val::bigint from v where k = 'q3'))->>'state' = 'sent'));
create temp table l1 as select public.sq_list() j;
select pg_temp.ok('the list shows each quote with its state and history', (select (j->>'owner')::boolean and jsonb_array_length(j->'quotes') = 4 and (j->'quotes'->0->'events') is not null from l1), (select left(j::text, 600) from l1));

select case when pass then 'ok   ' else 'FAIL ' end || name || case when pass then '' else '  [' || left(info, 600) || ']' end from t_res order by n;
select (select count(*) from t_res where pass) || '/' || (select count(*) from t_res) || ' passed';
