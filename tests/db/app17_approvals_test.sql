-- App 17 Approvals tests for supabase/proposals/app17-approvals.sql.
-- Private disposable copy of the live structure (including Apps 06 to 16 and the governance engine) only. Everything is rolled back.
-- Areas: REQ raising requests, ROUTE routing by amount, DEC deciding step by step, MINE requester's view, INBOX waiting-for-me, POL routing rules, ACC access.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | h1 head of Design | s1 Design member | f1 finance admin | s2 staff, no department | s9 suspended | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000ee1','h1@example.com'),
 ('00000000-0000-0000-0000-000000000ee2','s1@example.com'),('00000000-0000-0000-0000-000000000ee3','f1@example.com'),('00000000-0000-0000-0000-000000000ee4','s2@example.com'),
 ('00000000-0000-0000-0000-000000000ee9','s9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000ee1','h1','h1@example.com','staff',null),('00000000-0000-0000-0000-000000000ee2','s1','s1@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ee3','f1','f1@example.com','staff',null),('00000000-0000-0000-0000-000000000ee4','s2','s2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ee9','s9','s9@example.com','staff',null),('00000000-0000-0000-0000-0000000000c1','c1','c1@example.com','client','Acme Bakery')
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000ee1','active'),('00000000-0000-0000-0000-000000000ee2','active'),
 ('00000000-0000-0000-0000-000000000ee3','active'),('00000000-0000-0000-0000-000000000ee4','active'),('00000000-0000-0000-0000-000000000ee9','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
set local session_replication_role = replica;
insert into public.departments (id,name,head) overriding system value values (9701,'Design','00000000-0000-0000-0000-000000000ee1');
insert into public.department_members (department_id,profile_id) values (9701,'00000000-0000-0000-0000-000000000ee1'),(9701,'00000000-0000-0000-0000-000000000ee2'),(9701,'00000000-0000-0000-0000-000000000ee9');
insert into public.gov_admin_roles (profile_id,capability,ends_at,reason,granted_by) values ('00000000-0000-0000-0000-000000000ee3','finance',now()+interval '30 days','finance lead','00000000-0000-0000-0000-0000000000a1');
insert into public.permission_grants (permission,profile_id,reason) values ('finance.approve','00000000-0000-0000-0000-000000000ee3','finance lead');
-- other apps' items waiting for decisions
insert into public.work_items (id,title,assignee,reviewer,status,submitted_at) overriding system value values
 (9711,'Logo options','00000000-0000-0000-0000-000000000ee4','00000000-0000-0000-0000-000000000ee1','submitted',now()-interval '2 hours'),
 (9712,'Unreviewed copy','00000000-0000-0000-0000-000000000ee4',null,'submitted',now()-interval '1 hour');
insert into public.projects (id,client_id,name) overriding system value values (9761,'00000000-0000-0000-0000-0000000000c1','Bakery website');
insert into public.invoices (id,project_id,description,amount_cents,currency) overriding system value values (9762,9761,'Deposit',250000,'GHS');
insert into public.payments (id,invoice_id,client_id,method,amount_cents,currency,reference,status) overriding system value values (9721,9762,'00000000-0000-0000-0000-0000000000c1','momo',250000,'GHS','MOMO-123','pending');
insert into public.invite_requests (id,name,email,department_id,kind,title,requested_by,status) overriding system value values (9731,'Esi Owusu','esi@example.com',9701,'member','Designer','00000000-0000-0000-0000-000000000ee1','requested');
insert into public.ai_builds (id,title,brief,provider,model,status,created_by) overriding system value values (9741,'Bakery landing page','A one-page site for a bakery with an order form','anthropic','claude','ready','00000000-0000-0000-0000-000000000ee1');
insert into public.leave_requests (id,profile_id,type_id,starts_on,ends_on,days,status) overriding system value
  select 9751,'00000000-0000-0000-0000-000000000ee2',id,current_date+10,current_date+11,2,'requested' from public.leave_types where name='Annual leave';
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;
create or replace function pg_temp.dec(aid bigint, ap boolean, note text) returns text language sql as $$
  select case when (r->>'ok')::boolean then 'ok:' || (r->>'status') else 'no:' || (r->>'error') end from (select public.apv_decide(aid, ap, note) r) x $$;
grant execute on function pg_temp.dec(bigint,boolean,text) to authenticated;
create or replace function pg_temp.rules(aid bigint) returns text language sql security definer as $$ select string_agg(rule, '>' order by step_no) from public.gov_approval_steps where approval_id = aid $$;
grant execute on function pg_temp.rules(bigint) to authenticated;
-- the approvals waiting for the current person, as "id:title" (governance approvals only)
create or replace function pg_temp.waiting() returns text language sql as $$
  select coalesce(string_agg(x->>'title', ',' order by (x->>'id')::bigint), '-') from json_array_elements(public.apv_inbox()->'items') x where x->>'source' = 'approval' $$;
grant execute on function pg_temp.waiting() to authenticated;

-- ---------- REQ + ROUTE ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.t('REQ','a staff member asks to buy a GHS 500 drawing tablet', $q$select public.apv_request('purchase','Drawing tablet','For the Acme logo work',50000,'GHS',current_date+7,'https://example.com/tablet')$q$, true, 'p1');
select pg_temp.v('ROUTE','under 1,000: the department head only', $q$select pg_temp.rules((select v from ids where k='p1'))$q$, 'dept_head');
select pg_temp.t('REQ','a GHS 2,500 laptop repair', $q$select public.apv_request('purchase','Laptop repair','Screen is cracked',250000,'GHS',null,null)$q$, true, 'p2');
select pg_temp.v('ROUTE','from 1,000: head then finance', $q$select pg_temp.rules((select v from ids where k='p2'))$q$, 'dept_head>finance_admin');
select pg_temp.t('REQ','a GHS 15,000 camera kit', $q$select public.apv_request('purchase','Camera kit','For client shoots',1500000,'ghs',null,null)$q$, true, 'p3');
select pg_temp.v('ROUTE','from 10,000: head, finance, then the owner', $q$select pg_temp.rules((select v from ids where k='p3'))$q$, 'dept_head>finance_admin>owner');
select pg_temp.t('REQ','a document sign-off without an amount', $q$select public.apv_request('document','Acme contract v2','Please approve the revised contract terms',null,null,null,'https://example.com/contract')$q$, true, 'doc');
select pg_temp.t('REQ','a general request', $q$select public.apv_request('general','Work from home Friday','Waiting for a delivery at home',null,null,null,null)$q$, true, 'gen');
select pg_temp.v('REQ','details are kept on the request', $q$select (j->'subject'->>'details')||'|'||(j->'subject'->>'amount_cents')||'|'||(j->'subject'->>'currency')||'|'||(j->'subject'->>'departments')||'|'||(j->>'kind') from (select public.apv_get((select v from ids where k='p3')) j) x$q$, 'For client shoots|1500000|GHS|Design|request_purchase');
select pg_temp.t('REQ','a purchase without an amount is refused', $q$select public.apv_request('purchase','Mouse','Need one',null,null,null,null)$q$, false);
select pg_temp.t('REQ','an unknown kind is refused', $q$select public.apv_request('holiday','Trip','Need a trip',null,null,null,null)$q$, false);
select pg_temp.t('REQ','a two-letter title is refused', $q$select public.apv_request('general','Hi','Something here',null,null,null,null)$q$, false);
select pg_temp.t('REQ','missing details are refused', $q$select public.apv_request('general','Need help','',null,null,null,null)$q$, false);
select pg_temp.t('REQ','an unknown currency is refused', $q$select public.apv_request('purchase','Mouse','Need one now',5000,'XYZ',null,null)$q$, false);
select pg_temp.t('REQ','a needed-by date in the past is refused', $q$select public.apv_request('purchase','Mouse','Need one now',5000,'GHS',current_date-1,null)$q$, false);
select pg_temp.t('REQ','a link that is not a web address is refused', $q$select public.apv_request('general','See file','The file is attached',null,null,null,'javascript:alert(1)')$q$, false);
select pg_temp.t('REQ','a negative amount is refused', $q$select public.apv_request('purchase','Refund','Money back please',-500,'GHS',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('REQ','the owner does not send requests', $q$select public.apv_request('general','Owner ask','Owner wants something',null,null,null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee9');
select pg_temp.t('REQ','suspended staff cannot send requests', $q$select public.apv_request('general','Help please','I need something',null,null,null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('REQ','a client cannot send requests', $q$select public.apv_request('general','Help please','I need something',null,null,null,null)$q$, false);

-- ---------- DEC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.v('DEC','nobody decides their own request', $q$select pg_temp.dec((select v from ids where k='p1'),true,null)$q$, 'no:Nobody decides a request they made or that is about them.');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee4');
select pg_temp.v('DEC','someone who is not the head cannot decide the head''s step', $q$select pg_temp.dec((select v from ids where k='p1'),true,null)$q$, 'no:This step needs dept head.');
select pg_temp.t('DEC','and cannot open the request', $q$select public.apv_get((select v from ids where k='p1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee3');
select pg_temp.v('DEC','finance sees nothing until the head has approved', $q$select pg_temp.waiting()$q$, '-');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee1');
select pg_temp.v('DEC','the head sees every request from their department, oldest first', $q$select pg_temp.waiting()$q$, 'Drawing tablet,Laptop repair,Camera kit,Acme contract v2,Work from home Friday');
select pg_temp.v('DEC','the head can open a request waiting on them', $q$select (j->>'can_decide')||'|'||(j->>'waiting_on') from (select public.apv_get((select v from ids where k='p2')) j) x$q$, 'true|Department head');
select pg_temp.v('DEC','the head approves the tablet', $q$select pg_temp.dec((select v from ids where k='p1'),true,'Fine')$q$, 'ok:approved');
select pg_temp.v('DEC','one step: approved', $q$select status from public.gov_approvals where id=(select v from ids where k='p1')$q$, 'approved');
select pg_temp.v('DEC','the head approves step 1 of the repair', $q$select pg_temp.dec((select v from ids where k='p2'),true,null)$q$, 'ok:pending');
select pg_temp.v('DEC','the head cannot also decide the finance step', $q$select pg_temp.dec((select v from ids where k='p2'),true,null)$q$, 'no:You already decided an earlier step; another person must decide this one.');
select pg_temp.v('DEC','rejecting without a reason is refused', $q$select pg_temp.dec((select v from ids where k='doc'),false,'  ')$q$, 'no:Say why it is rejected.');
select pg_temp.v('DEC','the head rejects the contract with a reason', $q$select pg_temp.dec((select v from ids where k='doc'),false,'Clause 4 needs legal review first')$q$, 'ok:rejected');
select pg_temp.v('DEC','the head approves step 1 of the camera kit', $q$select pg_temp.dec((select v from ids where k='p3'),true,null)$q$, 'ok:pending');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee3');
select pg_temp.v('DEC','now finance sees the two at their step', $q$select pg_temp.waiting()$q$, 'Laptop repair,Camera kit');
select pg_temp.v('DEC','finance approves the repair', $q$select pg_temp.dec((select v from ids where k='p2'),true,'Within budget')$q$, 'ok:approved');
select pg_temp.v('DEC','both steps approved: approved', $q$select status from public.gov_approvals where id=(select v from ids where k='p2')$q$, 'approved');
select pg_temp.v('DEC','finance approves the camera kit', $q$select pg_temp.dec((select v from ids where k='p3'),true,null)$q$, 'ok:pending');
select pg_temp.v('DEC','a decided request cannot be decided again', $q$select pg_temp.dec((select v from ids where k='p2'),true,null)$q$, 'no:This approval is already closed.');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('DEC','the camera kit now waits for the owner', $q$select pg_temp.waiting()$q$, 'Camera kit,Work from home Friday');
select pg_temp.v('DEC','the owner approves it', $q$select pg_temp.dec((select v from ids where k='p3'),true,'Go ahead')$q$, 'ok:approved');
select pg_temp.v('DEC','all three steps recorded with who and notes', $q$select string_agg((s->>'who')||':'||(s->>'decision')||':'||(s->>'decided_by'), ' / ' order by (s->>'step')::int) from json_array_elements(public.apv_get((select v from ids where k='p3'))->'steps') s$q$,
  'Department head:approve:h1 / Finance:approve:f1 / The owner:approve:owner');

-- ---------- MINE ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.v('MINE','the requester sees where each request stands', $q$select string_agg((x->>'title')||':'||(x->>'status')||':'||(x->>'steps_done')||'/'||(x->>'steps_total')||':'||coalesce(x->>'waiting_on','-'), ' | ' order by (x->>'id')::bigint) from json_array_elements(public.apv_mine()) x$q$,
  'Drawing tablet:approved:1/1:- | Laptop repair:approved:2/2:- | Camera kit:approved:3/3:- | Acme contract v2:rejected:0/1:- | Work from home Friday:pending:0/1:Department head');
select pg_temp.v('MINE','the rejection reason is visible to the requester', $q$select s->>'note' from json_array_elements(public.apv_get((select v from ids where k='doc'))->'steps') s$q$, 'Clause 4 needs legal review first');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee4');
select pg_temp.t('MINE','someone else cannot withdraw it', $q$select public.apv_withdraw((select v from ids where k='gen'),'no')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.t('MINE','the requester withdraws a pending request', $q$select public.apv_withdraw((select v from ids where k='gen'),'Delivery came early')$q$, true);
select pg_temp.t('MINE','a closed request cannot be withdrawn', $q$select public.apv_withdraw((select v from ids where k='p1'),'oops')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee1');
select pg_temp.v('MINE','the head''s decision history', $q$select string_agg((x->>'title')||':'||(x->>'decision'), ',' order by (x->>'id')::bigint) from json_array_elements(public.apv_history()) x$q$,
  'Drawing tablet:approve,Laptop repair:approve,Camera kit:approve,Acme contract v2:reject');
select pg_temp.v('MINE','the head''s waiting list is now empty of requests', $q$select pg_temp.waiting()$q$, '-');

-- ---------- INBOX across HQ ----------
select pg_temp.v('INBOX','the head also sees work to review and their member''s leave', $q$select string_agg((x->>'source')||':'||regexp_replace(x->>'title', ': .* \(', ' ('), ',') from json_array_elements(public.apv_inbox()->'items') x$q$, 'work:Logo options,leave:Annual leave (2 days)');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee3');
select pg_temp.v('INBOX','finance (finance.approve) sees the pending client payment', $q$select string_agg((x->>'source')||':'||(x->>'who')||':'||(x->>'amount_cents'), ',') from json_array_elements(public.apv_inbox()->'items') x$q$, 'payment:Acme Bakery:250000');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('INBOX','the owner sees leave, unreviewed work, the payment, the invitation and the prototype', $q$select string_agg(k||'='||v, ',' order by k) from json_each_text(public.apv_inbox()->'counts') e(k,v)$q$,
  'invite=1,leave=1,payment=1,prototype=1,work=1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee4');
select pg_temp.v('INBOX','staff with nothing to decide see nothing (not even their own submitted work)', $q$select json_array_length(public.apv_inbox()->'items')::text$q$, '0');

-- ---------- POL ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.v('POL','staff can read the routing rules', $q$select string_agg((x->>'kind')||'@'||(x->>'min_amount_cents')||':'||(x->'labels'->>0), ',' order by x->>'kind', (x->>'min_amount_cents')::bigint) from json_array_elements(public.apv_policies_list()) x$q$,
  'document@0:Department head,general@0:Department head,purchase@0:Department head,purchase@100000:Department head,purchase@1000000:Department head');
select pg_temp.t('POL','staff cannot change routing', $q$select public.apv_policy_save('purchase','[{"min_amount_cents":0,"steps":["senior"]}]')$q$, false);
select pg_temp.t('POL','nor write it directly', $q$insert into public.apv_policies (kind,steps) values ('general',array['senior'])$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('POL','rules must start at 0', $q$select public.apv_policy_save('purchase','[{"min_amount_cents":500,"steps":["owner"]}]')$q$, false);
select pg_temp.t('POL','two rows at the same amount are refused', $q$select public.apv_policy_save('purchase','[{"min_amount_cents":0,"steps":["owner"]},{"min_amount_cents":0,"steps":["dept_head"]}]')$q$, false);
select pg_temp.t('POL','an unknown step is refused', $q$select public.apv_policy_save('purchase','[{"min_amount_cents":0,"steps":["friend"]}]')$q$, false);
select pg_temp.t('POL','the owner sets purchases: head below 5,000, head then owner from 5,000', $q$select public.apv_policy_save('purchase','[{"min_amount_cents":0,"steps":["dept_head"]},{"min_amount_cents":500000,"steps":["dept_head","owner"]}]')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee2');
select pg_temp.t('POL','a new GHS 6,000 purchase', $q$select public.apv_request('purchase','Studio lights','Two LED panels',600000,'GHS',null,null)$q$, true, 'p6');
select pg_temp.v('POL','follows the new rules', $q$select pg_temp.rules((select v from ids where k='p6'))$q$, 'dept_head>owner');
select pg_temp.v('POL','earlier requests keep the steps they were sent with', $q$select pg_temp.rules((select v from ids where k='p2'))$q$, 'dept_head>finance_admin');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use Approvals', $q$select public.apv_inbox()$q$, false);
select pg_temp.v('ACC','or read the routing table', $q$select count(*)::text from public.apv_policies$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ee9');
select pg_temp.t('ACC','suspended staff cannot use Approvals', $q$select public.apv_inbox()$q$, false);
reset role;
select pg_temp.v('ACC','requests, decisions and routing changes are in the security log', $q$select string_agg(event||'='||n, ',' order by event) from (select event, count(*) n from public.gov_security_events where event in ('approval.request','approval.decide','approval.cancel','approval.routing') group by event) x$q$,
  'approval.cancel=1,approval.decide=10,approval.request=6,approval.routing=1');
select pg_temp.v('ACC','refused attempts stay in the security log', $q$select string_agg(reason, ' / ' order by id) from public.gov_security_events where event='approval.decide' and outcome='denied'$q$, 'own request / rule not met / separation of duties');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,140) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
