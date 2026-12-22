-- Free fixes from the 22 Dec 2026 HQ check.
-- 1. Payroll (app 8): the person who prepared a pay run may not approve it. That rule stays, but when nobody other than
--    the owner holds payroll.approve, nothing could ever be approved. Now the owner may approve their own pay run in that
--    case only, and each such approval is written to the security trail (event 'approval.owner_self', warning), the same
--    rule Purchase, Budgets, Partners and Workflow got in 20261222033500_hq_owner_sole_approver.sql.
-- 2. Invitation requests: a request for someone who is already active staff is refused when it is made, instead of
--    reaching the owner and failing there.
-- Additive: pr_set is replaced in place, one expression in pr_context is replaced (checked), one trigger is added.

-- ---------- App 8 Payroll ----------
create or replace function public.pr_set(run_ bigint, status_ text, note_ text default ''::text)
returns bigint language plpgsql security definer set search_path to '' as $function$
declare r public.hq_pay_runs; me uuid := auth.uid(); tot numeric; lim numeric; lbl text; self_ boolean := false;
begin
 select * into r from public.hq_pay_runs where id=run_ for update; if not found then raise exception 'Pay run not found.'; end if;
 tot := public.pr_run_total(r.id); lbl := r.currency||' pay for '||public.pr_label(r.period);
 if status_ = 'submitted' then
  if not public.pr_can('prepare') or r.status <> 'draft' then raise exception 'Only a draft pay run can be sent for approval.'; end if;
  if not exists (select 1 from public.hq_payslips where run_id=r.id) then raise exception 'This pay run has no payslips.'; end if;
  -- rules may have changed since the run was drafted
  perform public.pr_recalc(s.id) from public.hq_payslips s where s.run_id=r.id;
  tot := public.pr_run_total(r.id);
  update public.hq_pay_runs set status='submitted', submitted_at=now(), updated_at=now(), prepared_by=me where id=r.id;
  perform public.nc_notify(x.id,'Pay run to approve: '||lbl,r.currency||' '||to_char(tot,'FM999G999G990.00')||' for '||(select count(*) from public.hq_payslips where run_id=r.id)||' people','Payroll','payroll','high')
   from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'payroll.approve')));
 elsif status_ = 'approved' then
  if not public.pr_can('approve') then raise exception 'You cannot approve pay runs.' using errcode='42501'; end if;
  if r.status <> 'submitted' then raise exception 'Only a pay run waiting for approval can be approved.'; end if;
  if r.prepared_by = me then
   if not public.hq_owner_alone('payroll.approve') then raise exception 'Someone other than the preparer must approve this pay run.'; end if;
   self_ := true;
  end if;
  select owner_above into lim from public.hq_payroll_settings where id=1;
  if not public.is_admin() and (r.currency <> 'GHS' or tot > lim) then
   raise exception 'This pay run is above the limit the owner set (GH₵%); only the owner can approve it.', to_char(lim,'FM999G999G990'); end if;
  update public.hq_pay_runs set status='approved', approved_by=me, approved_at=now(), updated_at=now() where id=r.id;
  if self_ then
   perform public.gov_log('approval.owner_self','allowed','warning',null,
     jsonb_build_object('app',8,'item','pay_run','id',r.id,'period',r.period),
     jsonb_build_object('status','submitted'),jsonb_build_object('status','approved','total',tot,'currency',r.currency),
     'Nobody else can approve pay runs, so the owner approved their own pay run.'||coalesce(' Note: '||nullif(btrim(note_),''),''));
  else
   perform public.nc_notify(r.prepared_by,'Pay run approved: '||lbl,'Pay each person, then mark their payslip paid.','Payroll','payroll','normal');
  end if;
 elsif status_ = 'draft' then
  if not public.pr_can('approve') or r.status <> 'submitted' then raise exception 'Only a pay run waiting for approval can be sent back.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is sent back.'; end if;
  update public.hq_pay_runs set status='draft', updated_at=now() where id=r.id;
  perform public.nc_notify(r.prepared_by,'Pay run sent back: '||lbl,btrim(note_),'Payroll','payroll','normal');
 elsif status_ = 'cancelled' then
  if not public.pr_can('prepare') or r.status not in ('draft','submitted') then raise exception 'Only a pay run that is not approved can be cancelled.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
  update public.hq_pay_runs set status='cancelled', note=left(btrim(note_),500), updated_at=now() where id=r.id;
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_payroll_events(run_id,event_type,detail,actor) values (r.id,status_,jsonb_build_object('total',tot,'note',left(coalesce(note_,''),300),'owner_self',self_),me);
 return r.id;
end $function$;

-- Screen data: show Approve to the owner when they are the only approver. Only the one expression is replaced, and the
-- migration stops if the expected text is not there.
do $m$
declare d text; n text;
begin
 d := pg_get_functiondef('public.pr_context()'::regprocedure);
 n := replace(d,
  $o$'can_approve',r.status='submitted' and public.pr_can('approve') and r.prepared_by <> me,$o$,
  $o$'can_approve',r.status='submitted' and public.pr_can('approve') and (r.prepared_by <> me or public.hq_owner_alone('payroll.approve')),
      'self_approval',r.status='submitted' and r.prepared_by = me and public.hq_owner_alone('payroll.approve'),$o$);
 if n = d then raise exception 'pr_context: expected text not found'; end if;
 execute n;
end $m$;

-- ---------- Invitation requests for people already on the team ----------
create or replace function public.invite_request_not_member()
returns trigger language plpgsql security definer set search_path to '' as $function$
begin
 if exists (select 1 from auth.users u join public.staff s on s.profile_id = u.id
             where lower(u.email) = lower(btrim(new.email)) and s.status = 'active') then
  raise exception 'This person is already on the team, so they do not need an invitation.' using errcode = 'P0001';
 end if;
 return new;
end $function$;
revoke all on function public.invite_request_not_member() from public, anon, authenticated;

drop trigger if exists invite_requests_not_member on public.invite_requests;
create trigger invite_requests_not_member before insert on public.invite_requests
 for each row execute function public.invite_request_not_member();
