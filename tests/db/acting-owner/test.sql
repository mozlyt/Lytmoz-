-- Acting owner checks (28 Dec 2026). Runs on the local stand-in only (run.sh). Every check is done as the signed-in person.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
create table r (n serial, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create function as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, false); execute 'set role authenticated'; end $$;
create function t(name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(name,ok,info) values (name,ok_,'ran: '||left(coalesce(res,'null'),100));
 exception when others then insert into r(name,ok,info) values (name,not ok_,'refused: '||left(sqlerrm,140)); end; end $$;
create function eq(name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(name,ok,info) values (name,false,'error: '||left(sqlerrm,140)); end; end $$;
grant execute on function as_(text), t(text,text,boolean), eq(text,text,text) to authenticated;
-- people: O owner, D deputy (staff), S staff, C client
insert into public.profiles values ('00000000-0000-0000-0000-00000000000a','Mensah Augustus','o@x.com','admin',null),('00000000-0000-0000-0000-00000000000d','Esi Owusu','d@x.com','staff',null),
 ('00000000-0000-0000-0000-000000000005','Kojo Asante','s@x.com','staff',null),('00000000-0000-0000-0000-00000000000c','Ama Client','c@x.com','client','Ama Bakery');
insert into public.staff values ('00000000-0000-0000-0000-00000000000d','active'),('00000000-0000-0000-0000-000000000005','active');
insert into public.positions values (1,'CEO',2,true,'x'),(17,'Sales Representative',5,true,null);
insert into public.leave_types values (1,'Annual leave');
insert into public.leave_requests(id,profile_id,type_id,starts_on,ends_on,days,status) values (1,'00000000-0000-0000-0000-000000000005',1,'2027-01-05','2027-01-06',2,'requested'),(2,'00000000-0000-0000-0000-00000000000d',1,'2027-01-05','2027-01-05',1,'requested');
insert into public.timesheets(id,profile_id,week_start,status) values (1,'00000000-0000-0000-0000-000000000005','2026-12-21','submitted'),(2,'00000000-0000-0000-0000-00000000000d','2026-12-21','submitted');
insert into public.work_items(id,title,status,assignee,assigned_by,reviewer) values (1,'Logo pack','submitted','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-00000000000a','00000000-0000-0000-0000-00000000000a'),
 (2,'Hosting setup','submitted','00000000-0000-0000-0000-000000000005',null,null),(3,'Esi''s own task','submitted','00000000-0000-0000-0000-00000000000d','00000000-0000-0000-0000-00000000000a',null),
 (4,'Reviewed by Kojo','submitted','00000000-0000-0000-0000-00000000000a',null,'00000000-0000-0000-0000-000000000005');
insert into public.payments(id,client_id,amount_cents,currency,status,reference) values (1,'00000000-0000-0000-0000-00000000000c',40000,'GHS','pending','DEP-1'),(2,'00000000-0000-0000-0000-00000000000c',10000,'GHS','pending','DEP-2');
insert into public.design_items(id,kind,title,status,created_by) values (1,'design','Christmas flyer','submitted','00000000-0000-0000-0000-000000000005'),(2,'design','Esi''s banner','submitted','00000000-0000-0000-0000-00000000000d');
insert into public.studio_projects(id,kind,title,status,created_by) values (1,'video','Massage gun reel','submitted','00000000-0000-0000-0000-000000000005');
insert into public.invite_requests(id,name,email,kind,title,position_id,requested_by,status) values (1,'Efua Mensah','e@x.com','member','Sales Rep',17,'00000000-0000-0000-0000-000000000005','requested'),
 (2,'Yaw Boateng','y@x.com','member','CEO',1,'00000000-0000-0000-0000-000000000005','requested'),(3,'Abena Esi','a@x.com','member','Sales Rep',17,'00000000-0000-0000-0000-00000000000d','requested');
insert into public.ai_builds(id,title,status,created_by) values (1,'Bakery booking app','ready','00000000-0000-0000-0000-000000000005');
insert into public.org_posts(id,title,text,author,status) values (1,'Team outing','Saturday at the beach','00000000-0000-0000-0000-000000000005','pending'),(2,'Old news','x','00000000-0000-0000-0000-000000000005','visible');
insert into public.chat_reports(id,reason,reported_by,status) values (1,'Rude message','00000000-0000-0000-0000-000000000005','open');
insert into public.gov_approvals(id,kind,title,status,requested_by) values (1,'purchase','New laptop','pending','00000000-0000-0000-0000-000000000005'),(2,'exception','Let Kojo see payroll','pending','00000000-0000-0000-0000-000000000005'),
 (3,'purchase','Esi''s phone','pending','00000000-0000-0000-0000-00000000000d');
insert into public.gov_approval_steps values (1,1,'owner',null,null,null,null),(2,1,'owner',null,null,null,null),(3,1,'owner',null,null,null,null);
insert into public.gov_exceptions values (1,2,'payroll.view','00000000-0000-0000-0000-000000000005','allow',30,'Year end',null);
insert into public.hq_sg_requests values (1,'sent'); insert into public.hq_sg_signers values (1,1,'00000000-0000-0000-0000-00000000000a','current');
grant all on all tables in schema public to authenticated;

-- ===== before any handover =====
select as_('00000000-0000-0000-0000-00000000000d');
select eq('deputy: not acting before a handover', 'select public.acting_owner()::text', 'false');
select eq('deputy: status says not acting', $$select public.owner_acting_status() ->> 'acting'$$, 'false');
select t('deputy: owner dashboard refused before a handover', 'select public.owner_health()::text', false);
select t('deputy: invitation refused before a handover', 'select public.decide_invite_request(1, true)::text', false);
select eq('deputy: approvals list has no owner items', $$select string_agg((x->>'source')||(x->>'id'), ',' order by x->>'source', x->>'id') from json_array_elements(public.apv_inbox()->'items') x$$, null);

-- ===== the owner hands over =====
select as_('00000000-0000-0000-0000-00000000000a');
select t('owner: more than 90 days refused', $$insert into public.owner_delegations(power,delegate_id,starts_at,ends_at,reason,created_by) values ('acting_owner','00000000-0000-0000-0000-00000000000d',now(),now()+interval '91 days','Travel','00000000-0000-0000-0000-00000000000a') returning 1$$, false);
select t('owner: handover to a client refused', $$insert into public.owner_delegations(power,delegate_id,starts_at,ends_at,reason,created_by) values ('acting_owner','00000000-0000-0000-0000-00000000000c',now(),now()+interval '14 days','Travel','00000000-0000-0000-0000-00000000000a') returning 1$$, false);
select t('owner: hands every approval to Esi for 14 days', $$insert into public.owner_delegations(power,delegate_id,starts_at,ends_at,reason,created_by) values ('acting_owner','00000000-0000-0000-0000-00000000000d',now(),now()+interval '14 days','Travelling to Lagos','00000000-0000-0000-0000-00000000000a') returning 1$$, true);
select eq('owner: status lists the running handover', $$select (public.owner_acting_status() -> 'handovers' -> 0 ->> 'person') || '/' || (public.owner_acting_status() -> 'handovers' -> 0 ->> 'running')$$, 'Esi Owusu/true');
select eq('owner: is never "acting"', 'select public.acting_owner()::text', 'false');
select as_('00000000-0000-0000-0000-000000000005');
select t('staff: cannot hand over', $$insert into public.owner_delegations(power,delegate_id,starts_at,ends_at,reason,created_by) values ('acting_owner','00000000-0000-0000-0000-000000000005',now(),now()+interval '1 day','x','00000000-0000-0000-0000-000000000005') returning 1$$, false);

-- ===== the deputy while acting =====
select as_('00000000-0000-0000-0000-00000000000d');
select eq('deputy: acting now', 'select public.acting_owner()::text', 'true');
select eq('deputy: status shows who gave it', $$select (public.owner_acting_status() ->> 'acting') || '/' || (public.owner_acting_status() ->> 'given_by')$$, 'true/Mensah Augustus');
select eq('deputy: sees what still needs the owner (1 signature, 1 board/CEO invite, 1 exception, 1 reported chat)',
  $$select (public.owner_acting_status() -> 'needs_owner')::text$$, '{"signatures" : 1, "leadership_invites" : 1, "exceptions" : 1, "reported_chats" : 1}');
select t('deputy: owner dashboard opens', $$select public.owner_health() -> 'clients' ->> 'payments_to_confirm'$$, true);
select eq('deputy: approvals list = every approval except their own, top posts and reports',
  $$select string_agg((x->>'source')||(x->>'id'), ',' order by x->>'source', x->>'id') from json_array_elements(public.apv_inbox()->'items') x$$,
  'approval1,creative1,design1,invite1,leave1,payment1,payment2,post1,prototype1,timesheet1,work1,work2');
select eq('deputy: list says acting owner', $$select public.apv_inbox() ->> 'acting_owner'$$, 'true');
select t('deputy: approves Kojo''s time off', 'select public.leave_decide(1, true)::text', true);
select t('deputy: cannot approve own time off', 'select public.leave_decide(2, true)::text', false);
select t('deputy: approves Kojo''s timesheet', 'select public.ts_decide(1, true)', true);
select t('deputy: cannot approve own timesheet', 'select public.ts_decide(2, true)', false);
select t('deputy: approves work the owner was to review', $$select public.work_act(1, 'approve')$$, true);
select t('deputy: returns work with no reviewer', $$select public.work_act(2, 'return', 'Add the login steps')$$, true);
select t('deputy: cannot review own work', $$select public.work_act(3, 'approve')$$, false);
select t('deputy: cannot review work Kojo is to review', $$select public.work_act(4, 'approve')$$, false);
select t('deputy: confirms a client payment', 'select public.owner_payment_decide(1, true)', true);
select eq('deputy: payment marked confirmed by Esi', $$select status || '/' || (reviewed_by = '00000000-0000-0000-0000-00000000000d')::text from public.payments where id = 1$$, 'confirmed/true');
select t('deputy: cannot decide a payment twice', 'select public.owner_payment_decide(1, false)', false);
select t('deputy: approves Kojo''s design', $$select public.design_review(1, 'approved', null)::text$$, true);
select t('deputy: cannot approve own design', $$select public.design_review(2, 'approved', null)::text$$, false);
select t('deputy: approves a staff invitation', 'select public.decide_invite_request(1, true)::text', true);
select t('deputy: cannot approve an invitation to CEO', 'select public.decide_invite_request(2, true)::text', false);
select t('deputy: cannot approve own invitation request', 'select public.decide_invite_request(3, true)::text', false);
select t('deputy: approves an AI prototype', 'select public.ai_build_approve(1)::text', true);
select t('deputy: approves a waiting post', $$select public.org_moderate(1, 'approve')::text$$, true);
select t('deputy: cannot pin a post', $$select public.org_moderate(1, 'pin')::text$$, false);
select t('deputy: cannot remove a visible post', $$select public.org_moderate(2, 'remove')::text$$, false);
select t('deputy: cannot close a reported chat', 'select public.chat_report_close(1)::text', false);
select eq('deputy: approves the laptop purchase (owner step)', $$select public.apv_decide(1, true, null) ->> 'ok'$$, 'true');
select eq('deputy: cannot decide a permission exception', $$select public.apv_decide(2, true, null) ->> 'ok'$$, 'false');
select eq('deputy: cannot decide own purchase', $$select public.apv_decide(3, true, null) ->> 'ok'$$, 'false');
select eq('trail marks the acting-owner decision', $$select (details ->> 'acting_owner') from public.trail where event = 'approval.decide' and (details ->> 'approval_id') = '1'$$, 'true');

-- ===== another staff member, no handover =====
select as_('00000000-0000-0000-0000-000000000005');
select eq('staff: not acting', 'select public.acting_owner()::text', 'false');
select t('staff: owner dashboard refused', 'select public.owner_health()::text', false);
select t('staff: payment refused', 'select public.owner_payment_decide(2, true)', false);
select t('staff: prototype refused', 'select public.ai_build_approve(1)::text', false);
select eq('staff: no owner items in approvals', $$select count(*)::text from json_array_elements(public.apv_inbox()->'items') x where x->>'source' in ('payment','invite','prototype','post','report')$$, '0');
select as_('00000000-0000-0000-0000-00000000000c');
select t('client: approvals list refused', 'select public.apv_inbox()::text', false);
select t('client: owner dashboard refused', 'select public.owner_health()::text', false);

-- ===== the owner keeps everything =====
select as_('00000000-0000-0000-0000-00000000000a');
select eq('owner: still sees reported chats', $$select count(*)::text from json_array_elements(public.apv_inbox()->'items') x where x->>'source' = 'report'$$, '1');
select t('owner: approves the CEO invitation', 'select public.decide_invite_request(2, true)::text', true);
select eq('owner: decides the exception', $$select public.apv_decide(2, true, null) ->> 'ok'$$, 'true');
select t('owner: confirms a payment', 'select public.owner_payment_decide(2, true)', true);
select t('owner: pins a post', $$select public.org_moderate(1, 'pin')::text$$, true);
select t('owner: closes the reported chat', 'select public.chat_report_close(1)::text', true);

-- ===== the owner stops the handover early =====
select t('owner: stops it', $$insert into public.owner_delegation_revocations(delegation_id, revoked_by, reason) select id, '00000000-0000-0000-0000-00000000000a', 'Back early' from public.owner_delegations limit 1 returning 1$$, true);
select eq('owner: no running handover after stopping', $$select json_array_length(public.owner_acting_status() -> 'handovers')::text$$, '0');
select as_('00000000-0000-0000-0000-00000000000d');
select eq('deputy: no longer acting', 'select public.acting_owner()::text', 'false');
select t('deputy: owner dashboard refused again', 'select public.owner_health()::text', false);
select t('deputy: time off refused again', 'select public.leave_decide(1, false, ''x'')::text', false);

-- ===== a handover that starts later =====
select as_('00000000-0000-0000-0000-00000000000a');
select t('owner: plans a handover from next week', $$insert into public.owner_delegations(power,delegate_id,starts_at,ends_at,reason,created_by) values ('acting_owner','00000000-0000-0000-0000-00000000000d',now()+interval '7 days',now()+interval '20 days','Holiday','00000000-0000-0000-0000-00000000000a') returning 1$$, true);
select eq('owner: status shows it as coming', $$select public.owner_acting_status() -> 'handovers' -> 0 ->> 'running'$$, 'false');
select as_('00000000-0000-0000-0000-00000000000d');
select eq('deputy: not acting before it starts', 'select public.acting_owner()::text', 'false');
select eq('deputy: status shows the start date', $$select (public.owner_acting_status() ->> 'acting') || '/' || ((public.owner_acting_status() ->> 'starts_at') is not null)::text$$, 'false/true');

-- ===== grants =====
reset role;
select eq('anon cannot run the status or payment calls', $$select (has_function_privilege('anon','public.owner_acting_status()','execute') or has_function_privilege('anon','public.owner_payment_decide(bigint,boolean)','execute'))::text$$, 'false');
select eq('nobody signed in can call acting_rule_ok', $$select has_function_privilege('authenticated','public.acting_rule_ok(text,text)','execute')::text$$, 'false');
select eq('board summaries filled', $$select count(*)::text from public.positions where id in (19,20,22) and summary is not null$$, '3');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;
