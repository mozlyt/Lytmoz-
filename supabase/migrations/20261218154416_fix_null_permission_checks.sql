-- Security fix (owner approved, 18 Dec 2026): four permission checks compared a column that can be empty (NULL).
-- In SQL, "x = me" is unknown when x is empty, and "if not (unknown)" does not raise, so the check let anyone through:
--  * fl_log_add: any staff member could log fuel or repairs on a vehicle with no driver (costs still waited for approval).
--  * pos_debt_pay: a seller could record debt payments on a store sale (no seller) that someone else recorded.
--  * work_reassign / work_act cancel: reachable only for a task with no "assigned by" person (none on live).
-- Each function is the live definition with only that comparison wrapped in coalesce(…, false). Grants are unchanged
-- (create or replace keeps them).

CREATE OR REPLACE FUNCTION public.fl_log_add(vehicle_id_ bigint, kind_ text, day_ date, odometer_ integer, litres_ numeric, amount_ numeric, note_ text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.hq_vehicles; me uuid := auth.uid(); lid bigint; eid bigint;
begin
 select * into v from public.hq_vehicles where id=vehicle_id_ for update; if not found then raise exception 'Vehicle not found.'; end if;
 if not (public.fl_can('manage') or (public.is_staff() and coalesce(v.assigned_to = me, false))) then raise exception 'Only a fleet manager or this vehicle''s driver can log it.' using errcode='42501'; end if;
 if v.status = 'retired' then raise exception 'This vehicle is retired.'; end if;
 if kind_ not in ('fuel','mileage','service','repair','incident') then raise exception 'Choose what to log.'; end if;
 if day_ is null or day_ > current_date or day_ < current_date - 60 then raise exception 'Choose a date in the last 60 days.'; end if;
 if odometer_ is not null and odometer_ < v.odometer then raise exception 'The odometer cannot go back (it reads % km).', v.odometer; end if;
 if kind_ = 'mileage' and odometer_ is null then raise exception 'Enter the odometer reading.'; end if;
 if kind_ = 'fuel' and (amount_ is null or amount_ <= 0) then raise exception 'Enter what the fuel cost.'; end if;
 if kind_ in ('incident','repair') and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what happened.'; end if;
 if amount_ is not null and amount_ > 0 and kind_ in ('fuel','service','repair') then
  insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by)
   values (day_,case kind_ when 'fuel' then 'Fuel' else 'Vehicle repair' end,round(amount_,2),left(v.plate||' · '||kind_||coalesce(' · '||nullif(btrim(note_),''),''),500),'business','pending',me) returning id into eid;
 end if;
 insert into public.hq_vehicle_logs(vehicle_id,kind,day,odometer,litres,amount,note,expense_id,recorded_by)
  values (v.id,kind_,day_,odometer_,litres_,round(amount_,2),coalesce(btrim(note_),''),eid,me) returning id into lid;
 if odometer_ is not null then update public.hq_vehicles set odometer=odometer_, updated_at=now() where id=v.id; end if;
 if kind_ = 'incident' then
  perform public.nc_notify(x.id,'Vehicle incident: '||v.plate,left(btrim(note_),200),'Fleet Management','fleet','high')
   from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'fleet.manage')));
 end if;
 return lid;
end $function$;

CREATE OR REPLACE FUNCTION public.pos_debt_pay(sale_ bigint, amount_ numeric, method_ text, seller_holds_ boolean DEFAULT false, note_ text DEFAULT ''::text, day_ date DEFAULT NULL::date)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.pos_sales; rid bigint; holder uuid;
begin
 select * into s from public.pos_sales where id=sale_; if not found then raise exception 'Sale not found.'; end if;
 if not (public.sm_can('sales') or (public.sm_can('sell') and coalesce(s.seller=auth.uid() or s.recorded_by=auth.uid(), false))) then raise exception 'You cannot record payments on this sale.' using errcode='42501'; end if;
 if method_ not in ('cash','momo') then raise exception 'Choose cash or MoMo.'; end if;
 holder := case when seller_holds_ or not public.sm_can('sales') then coalesce(s.seller,auth.uid()) end;   -- a seller who collects holds the money until they hand it in
 insert into public.pos_debt_payments(sale_id,amount,method,day,held_by,note,recorded_by) values (s.id,amount_,method_,coalesce(day_,current_date),holder,coalesce(btrim(note_),''),auth.uid()) returning id into rid;
 if public.sm_debt_left(s.id) <= 0.004 then update public.pos_sales set paid_at=now() where id=s.id; end if;
 perform public.sm_log('Invoicing','debt_payment',s.id::text,jsonb_build_object('amount',amount_,'method',method_,'held_by',holder));
 return rid;
end $function$;

CREATE OR REPLACE FUNCTION public.work_reassign(item bigint, to_ uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w public.work_items;
begin
  select * into w from public.work_items where id = item for update;
  if not found then raise exception 'Task not found.'; end if;
  if not (public.is_admin() or coalesce(w.assigned_by = auth.uid(), false)) then raise exception 'Only the person who assigned this task can reassign it.'; end if;
  if w.status in ('approved', 'cancelled') then raise exception 'This task is closed.'; end if;
  if not public.supervises(to_, 'work.assign') then raise exception 'You cannot assign work to this person.'; end if;
  update public.work_items set assignee = to_, status = 'assigned', updated_at = now(),
    department_id = (select m.department_id from public.department_members m where m.profile_id = to_ order by m.added_at limit 1) where id = item;
  insert into public.work_events (item_id, actor, kind, text)
  values (item, auth.uid(), 'assigned', 'Reassigned to ' || coalesce((select name from public.profiles where id = to_), 'a colleague') || '.');
end $function$;

CREATE OR REPLACE FUNCTION public.work_act(item bigint, act text, note text DEFAULT NULL::text, link_ text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w public.work_items; me uuid := auth.uid(); n text := nullif(trim(note), ''); l text := nullif(trim(link_), '');
begin
  select * into w from public.work_items where id = item for update;
  if not found or not public.can_see_work(item) then raise exception 'Task not found.'; end if;
  if act = 'start' then
    if w.assignee <> me or w.status not in ('assigned', 'returned') then raise exception 'This task cannot be started now.'; end if;
    update public.work_items set status = 'in_progress', started_at = coalesce(started_at, now()), updated_at = now() where id = item;
  elsif act = 'submit' then
    if w.assignee <> me or w.status not in ('assigned', 'in_progress', 'returned') then raise exception 'This task cannot be submitted now.'; end if;
    if n is null and l is null then raise exception 'Describe what you did or add a link to the work.'; end if;
    if l is null and coalesce(public.org_setting('submit_link_required')::boolean, false) then raise exception 'Add a link to the finished work. Lytmoz requires one for every submission.'; end if;
    update public.work_items set status = 'submitted', submitted_at = now(), started_at = coalesce(started_at, now()), updated_at = now() where id = item;
  elsif act in ('approve', 'return') then
    if w.status <> 'submitted' then raise exception 'Only submitted work can be reviewed.'; end if;
    if not public.can_review_work(w) then raise exception 'You cannot review this work.'; end if;
    if act = 'return' and n is null then raise exception 'Say what needs correcting.'; end if;
    update public.work_items set status = case when act = 'approve' then 'approved' else 'returned' end,
      approved_at = case when act = 'approve' then now() end, updated_at = now() where id = item;
  elsif act = 'cancel' then
    if not (public.is_admin() or coalesce(w.assigned_by = me, false)) or w.status = 'approved' then raise exception 'You cannot cancel this task.'; end if;
    update public.work_items set status = 'cancelled', updated_at = now() where id = item;
  elsif act = 'comment' then
    if n is null then raise exception 'Write a comment.'; end if;
  else raise exception 'Unknown action.';
  end if;
  insert into public.work_events (item_id, actor, kind, text, link)
  values (item, me, case act when 'start' then 'started' when 'submit' then 'submitted' when 'approve' then 'approved' when 'return' then 'returned' when 'cancel' then 'cancelled' else 'comment' end, n, l);
  return (select status from public.work_items where id = item);
end $function$;
