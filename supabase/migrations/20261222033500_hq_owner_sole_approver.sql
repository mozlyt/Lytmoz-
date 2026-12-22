-- Owner as the only approver (audit of 22 Dec 2026, fix 1).
-- Purchase (29), Budgets & Forecasting (67), Partners & Franchises commissions (79) and Workflow Automation (72) refuse
-- an approval by the person who created the item. That rule stays. But when nobody other than the owner holds the
-- approve right, nothing could ever finish. Now the owner may approve (or reject) their own item in that case only, and
-- every such self-approval is written to the security trail (gov_security_events, event 'approval.owner_self', warning).
-- As soon as someone else holds the right, the second-person rule applies to the owner again.
-- Additive: two new helper functions; four decision functions and three screen-data functions are replaced in place.

-- Is there anyone other than me who could approve with this permission key? (admins always count, staff only when active)
create or replace function public.hq_other_approver(key_ text)
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1 from public.profiles x
    where x.id is distinct from (select auth.uid()) and x.role in ('admin', 'staff')
      and public.has_permission_for(x.id, key_));
$$;

-- True when I am the owner and nobody else holds the approve right, so I may approve my own item.
create or replace function public.hq_owner_alone(key_ text)
returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce(public.is_admin(), false) and not public.hq_other_approver(key_);
$$;

revoke all on function public.hq_other_approver(text) from public, anon;
revoke all on function public.hq_owner_alone(text) from public, anon;
grant execute on function public.hq_other_approver(text) to authenticated;
grant execute on function public.hq_owner_alone(text) to authenticated;

-- ---------- App 29 Purchase ----------
create or replace function public.pu_set(po_ bigint, status_ text, note_ text default ''::text)
returns bigint language plpgsql security definer set search_path to '' as $function$
declare po public.hq_purchase_orders; me uuid := auth.uid(); tot numeric; lim numeric; lbl text; self_ boolean := false;
begin
 select * into po from public.hq_purchase_orders where id=po_ for update; if not found then raise exception 'Order not found.'; end if;
 tot := public.pu_total(po.id); lbl := po.ref||' · '||(select name from public.hq_suppliers where id=po.supplier_id);
 if status_ = 'submitted' then
  if not public.pu_can('manage') or po.status <> 'draft' then raise exception 'Only a draft order can be sent for approval.'; end if;
  update public.hq_purchase_orders set status='submitted', submitted_by=me, submitted_at=now(), updated_at=now() where id=po.id;
  perform public.nc_notify(x.id,'Purchase to approve: '||lbl,'GH₵'||to_char(tot,'FM999G999G990.00'),'Purchase','purchase','normal')
   from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'purchase.approve')));
 elsif status_ = 'approved' then
  if not public.pu_can('approve') then raise exception 'You cannot approve purchases.' using errcode='42501'; end if;
  if po.status <> 'submitted' then raise exception 'Only an order waiting for approval can be approved.'; end if;
  if po.submitted_by = me or po.created_by = me then
   if not public.hq_owner_alone('purchase.approve') then raise exception 'Someone other than the buyer must approve this order.'; end if;
   self_ := true;
  end if;
  select owner_above into lim from public.hq_purchase_settings where id=1;
  if not public.is_admin() and tot > lim then raise exception 'This order is above the limit the owner set (GH₵%); only the owner can approve it.', to_char(lim,'FM999G999G990'); end if;
  update public.hq_purchase_orders set status='approved', approved_by=me, approved_at=now(), updated_at=now() where id=po.id;
  if self_ then
   perform public.gov_log('approval.owner_self','allowed','warning',null,
     jsonb_build_object('app',29,'item','purchase_order','id',po.id,'ref',po.ref),
     jsonb_build_object('status','submitted'),jsonb_build_object('status','approved','total',tot),
     'Nobody else can approve purchases, so the owner approved their own order.'||coalesce(' Note: '||nullif(btrim(note_),''),''));
  else
   perform public.nc_notify(po.submitted_by,'Purchase approved: '||lbl,'Order from the supplier, then receive the goods in Purchase.','Purchase','purchase','normal');
  end if;
 elsif status_ = 'draft' then
  if not public.pu_can('approve') or po.status <> 'submitted' then raise exception 'Only an order waiting for approval can be sent back.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is sent back.'; end if;
  update public.hq_purchase_orders set status='draft', updated_at=now() where id=po.id;
  perform public.nc_notify(po.submitted_by,'Purchase sent back: '||lbl,btrim(note_),'Purchase','purchase','normal');
 elsif status_ = 'cancelled' then
  if not public.pu_can('manage') or po.status not in ('draft','submitted','approved') then raise exception 'Only an order not yet received can be cancelled.'; end if;
  if exists (select 1 from public.hq_po_lines where po_id=po.id and received_qty > 0) then raise exception 'Goods were already received on this order.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
  update public.hq_purchase_orders set status='cancelled', note=left(btrim(note||case when note='' then '' else E'\n' end||'Cancelled: '||btrim(note_)),1000), updated_at=now() where id=po.id;
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_purchase_events(po_id,supplier_id,event_type,detail,actor)
  values (po.id,po.supplier_id,status_,jsonb_build_object('total',tot,'note',left(coalesce(note_,''),300))||case when self_ then jsonb_build_object('owner_self_approval',true) else '{}'::jsonb end,me);
 return po.id;
end $function$;

-- ---------- App 67 Budgets & Forecasting ----------
create or replace function public.budget_plan_review(plan_id_ bigint, decision_ text, note_ text default ''::text)
returns bigint language plpgsql security definer set search_path to '' as $function$
declare p public.hq_budget_plans%rowtype; self_ boolean := false;
begin
 if not(public.is_admin() or public.has_permission('budget.approve')) or not public.is_staff() then raise exception 'You cannot review budgets.' using errcode='42501';end if;
 if decision_ not in ('approved','rejected') or char_length(coalesce(note_,''))>1000 then raise exception 'Choose a valid decision and note.';end if;
 select * into p from public.hq_budget_plans where id=plan_id_ for update;if not found or p.status<>'submitted' then raise exception 'This budget is not awaiting review.';end if;
 if p.created_by=auth.uid() then
  if not public.hq_owner_alone('budget.approve') then raise exception 'The budget creator cannot approve or reject their own budget.' using errcode='42501';end if;
  self_ := true;
 end if;
 update public.hq_budget_plans set status=decision_,reviewed_by=auth.uid(),reviewed_at=now(),review_note=coalesce(note_,''),updated_at=now() where id=plan_id_;
 insert into public.hq_budget_events(plan_id,event_type,from_status,to_status,detail)
  values(plan_id_,'budget_reviewed','submitted',decision_,jsonb_build_object('note',coalesce(note_,''),'owner_self_approval',self_));
 if self_ then
  perform public.gov_log('approval.owner_self','allowed','warning',null,
    jsonb_build_object('app',67,'item','budget_plan','id',p.id,'title',p.title),
    jsonb_build_object('status','submitted'),jsonb_build_object('status',decision_),
    'Nobody else can review budgets, so the owner decided their own budget.'||coalesce(' Note: '||nullif(btrim(note_),''),''));
 end if;
 return plan_id_;
end $function$;

-- ---------- App 79 Partners & Franchises: commissions ----------
create or replace function public.partners_commission_decide(commission_id_ bigint, decision_ text, note_ text default ''::text)
returns bigint language plpgsql security definer set search_path to '' as $function$
declare c public.hq_partner_commissions; self_ boolean := false; key_ text;
begin
 select * into c from public.hq_partner_commissions where id=commission_id_ for update; if not found then raise exception 'Commission entry not found.'; end if;
 if decision_ not in ('approved','void','paid') then raise exception 'Choose approve, void or paid.'; end if;
 if decision_ = 'paid' then
  if not public.pf_can('pay') then raise exception 'Only someone who approves payments can mark a commission paid.' using errcode='42501'; end if;
  key_ := 'finance.approve';
 elsif not public.pf_can('commission') then raise exception 'You cannot decide partner commissions.' using errcode='42501';
 else key_ := 'partners.commission'; end if;
 if c.recorded_by = auth.uid() then
  if not public.hq_owner_alone(key_) then raise exception 'Someone else must decide a commission you recorded.'; end if;
  self_ := true;
 end if;
 if decision_ = 'void' and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is voided.'; end if;
 if decision_ = 'paid' then
  update public.hq_partner_commissions set state='paid', paid_by=auth.uid(), paid_at=now() where id=c.id;
 else
  update public.hq_partner_commissions set state=decision_, decided_by=auth.uid(), decided_at=now(), decision_note=nullif(btrim(coalesce(note_,'')),'') where id=c.id;
 end if;
 insert into public.hq_partner_events(partner_id,commission_id,event_type,detail,actor)
  values (c.partner_id,c.id,'commission_'||decision_,jsonb_build_object('amount',c.amount,'currency',c.currency,'note',note_,'owner_self_approval',self_),auth.uid());
 if self_ then
  perform public.gov_log('approval.owner_self','allowed','warning',null,
    jsonb_build_object('app',79,'item','partner_commission','id',c.id,'reference',c.reference),
    jsonb_build_object('state',c.state),jsonb_build_object('state',case when decision_='paid' then 'paid' else decision_ end,'amount',c.amount,'currency',c.currency),
    'Nobody else can decide partner commissions, so the owner decided one they recorded.'||coalesce(' Note: '||nullif(btrim(note_),''),''));
 else
  perform public.nc_notify(c.recorded_by,'Commission '||decision_||': '||c.currency||' '||to_char(c.amount,'FM999999990.00'),c.reference||coalesce(' · '||nullif(btrim(note_),''),''),'Partners & Franchises','partners','normal');
 end if;
 return c.id;
end $function$;

-- ---------- App 72 Workflow Automation ----------
create or replace function public.wf_set(rule_id_ bigint, status_ text, note_ text default ''::text)
returns bigint language plpgsql security definer set search_path to '' as $function$
declare r public.hq_workflow_rules; me uuid := auth.uid(); who text; self_ boolean := false;
begin
 select * into r from public.hq_workflow_rules where id=rule_id_ for update; if not found then raise exception 'Rule not found.'; end if;
 if status_ = 'submitted' then
  if not public.wf_can('manage') or r.status <> 'draft' then raise exception 'Only a draft can be sent for approval.'; end if;
  update public.hq_workflow_rules set status='submitted', updated_at=now() where id=r.id;
  who := coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=me),'A team member');
  perform public.nc_notify(x.id,'Workflow rule to approve: '||r.name,who||' asks to switch it on.','Workflow Automation','workflow','normal')
   from public.profiles x where x.role in ('admin','staff') and x.id <> me and (x.role='admin' or public.has_permission_for(x.id,'workflow.approve'));
 elsif status_ = 'enabled' then
  if not public.wf_can('approve') then raise exception 'You cannot switch rules on.' using errcode='42501'; end if;
  if r.status = 'submitted' then
   if r.created_by = me then
    if not public.hq_owner_alone('workflow.approve') then raise exception 'Someone other than the author must approve this rule.'; end if;
    self_ := true;
   end if;
   update public.hq_workflow_rules set status='enabled', approved_by=me, approved_at=now(), updated_at=now() where id=r.id;
  elsif r.status = 'paused' and r.approved_by is not null then
   update public.hq_workflow_rules set status='enabled', updated_at=now() where id=r.id;
  else raise exception 'Only a rule waiting for approval, or a paused approved rule, can be switched on.'; end if;
  if self_ then
   perform public.gov_log('approval.owner_self','allowed','warning',null,
     jsonb_build_object('app',72,'item','workflow_rule','id',r.id,'name',r.name),
     jsonb_build_object('status',r.status),jsonb_build_object('status','enabled'),
     'Nobody else can approve workflow rules, so the owner switched on their own rule.'||coalesce(' Note: '||nullif(btrim(note_),''),''));
  else
   perform public.nc_notify(r.created_by,'Workflow rule switched on: '||r.name,'It now runs every 15 minutes.','Workflow Automation','workflow','normal');
  end if;
 elsif status_ = 'draft' then
  if not public.wf_can('approve') or r.status <> 'submitted' then raise exception 'Only a rule waiting for approval can be sent back.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is sent back.'; end if;
  update public.hq_workflow_rules set status='draft', updated_at=now() where id=r.id;
  perform public.nc_notify(r.created_by,'Workflow rule sent back: '||r.name,btrim(note_),'Workflow Automation','workflow','normal');
 elsif status_ = 'paused' then
  if not (public.wf_can('approve') or (public.wf_can('manage') and r.created_by = me)) or r.status <> 'enabled' then raise exception 'Only a running rule can be paused.'; end if;
  update public.hq_workflow_rules set status='paused', updated_at=now() where id=r.id;
 elsif status_ = 'archived' then
  if not public.wf_can('manage') or r.status = 'enabled' then raise exception 'Pause the rule before archiving it.'; end if;
  update public.hq_workflow_rules set status='archived', updated_at=now() where id=r.id;
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_workflow_events(rule_id,event_type,detail,actor)
  values (r.id,status_,jsonb_build_object('note',note_)||case when self_ then jsonb_build_object('owner_self_approval',true) else '{}'::jsonb end,me);
 return r.id;
end $function$;

-- ---------- Screen data: show the Approve button to the owner when they are the only approver ----------
-- These three functions are long, so only the one expression that decides the button is replaced. Each replace is
-- checked: if the expected text is not there, the migration stops instead of changing anything.
do $m$
declare d text; n text;
begin
 d := pg_get_functiondef('public.pu_context()'::regprocedure);
 n := replace(d,
  $o$'can_approve',o.status='submitted' and public.pu_can('approve') and coalesce(o.submitted_by,o.created_by) <> me and o.created_by <> me,$o$,
  $o$'can_approve',o.status='submitted' and public.pu_can('approve') and ((coalesce(o.submitted_by,o.created_by) <> me and o.created_by <> me) or public.hq_owner_alone('purchase.approve')),
      'self_approval',o.status='submitted' and (coalesce(o.submitted_by,o.created_by) = me or o.created_by = me) and public.hq_owner_alone('purchase.approve'),$o$);
 if n = d then raise exception 'pu_context: expected text not found'; end if;
 execute n;

 d := pg_get_functiondef('public.partners_context()'::regprocedure);
 n := replace(replace(d,
  $o$'can_decide', c.state='pending' and cc and c.recorded_by is distinct from me,$o$,
  $o$'can_decide', c.state='pending' and cc and (c.recorded_by is distinct from me or public.hq_owner_alone('partners.commission')),$o$),
  $o$'can_pay', c.state='approved' and cp and c.recorded_by is distinct from me,$o$,
  $o$'can_pay', c.state='approved' and cp and (c.recorded_by is distinct from me or public.hq_owner_alone('finance.approve')),
     'self_approval', c.recorded_by = me and public.is_admin(),$o$);
 if n = d or position('hq_owner_alone(''finance.approve'')' in n) = 0 or position('hq_owner_alone(''partners.commission'')' in n) = 0 then
  raise exception 'partners_context: expected text not found'; end if;
 execute n;

 d := pg_get_functiondef('public.wf_context()'::regprocedure);
 n := replace(d,
  $o$'can_approve', r.status='submitted' and public.wf_can('approve') and r.created_by is distinct from me,$o$,
  $o$'can_approve', r.status='submitted' and public.wf_can('approve') and (r.created_by is distinct from me or public.hq_owner_alone('workflow.approve')),
     'self_approval', r.status='submitted' and r.created_by = me and public.hq_owner_alone('workflow.approve'),$o$);
 if n = d then raise exception 'wf_context: expected text not found'; end if;
 execute n;

 d := pg_get_functiondef('public.budget_context()'::regprocedure);
 n := replace(d, $o$return jsonb_build_object('can_manage',can_manage,'can_review',can_review,$o$,
  $o$return jsonb_build_object('can_manage',can_manage,'can_review',can_review,'me',auth.uid(),'sole_reviewer',public.hq_owner_alone('budget.approve'),$o$);
 if n = d then raise exception 'budget_context: expected text not found'; end if;
 execute n;
end $m$;
