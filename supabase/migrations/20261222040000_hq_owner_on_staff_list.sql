-- Owner on the staff list (audit of 22 Dec 2026, fix 2).
-- Time Off (6), Timesheets (11), Appointments (13), Field Service (14) and Attendance & Shifts (55) only work for people
-- with an active row in public.staff. The owner had none, so the owner could not take time off, keep a timesheet,
-- organise an appointment, lead a site job or check in. Over 40 database functions use that same staff check, so the
-- cleanest fix is to put the owner on the staff list once, instead of changing each function.
-- Two of these apps then need a second person to approve the owner's own request. Where nobody else can, the owner may
-- approve it, and that self-approval is written to the security trail, the same rule as fix 1 (hq_owner_alone).
-- Additive: one staff row per admin who has none; the Time Off request rule, two permission checks and two decision
-- functions are replaced in place.

-- 1. Every admin (today: the owner) gets an active staff row, titled Owner. The existing trigger also creates their
--    employee record. Nothing is changed for an admin who already has a staff row.
insert into public.staff (profile_id, title, status, added_by)
select p.id, 'Owner', 'active', p.id
  from public.profiles p
 where p.role = 'admin'
   and not exists (select 1 from public.staff s where s.profile_id = p.id);

-- 2. Time Off (6): the owner may also request time off. The insert rule used to shut out the owner on purpose; with the
--    owner on the staff list, the owner's request goes to HR like anyone else's.
alter policy leave_requests_add on public.leave_requests
  with check ((profile_id = (select auth.uid())) and public.is_staff());

--    The owner may decide their own request only when nobody else holds people.records.
create or replace function public.leave_can_decide(rid bigint)
returns boolean language sql stable security definer set search_path to '' as $function$
  select exists (
    select 1 from public.leave_requests r
     where r.id = rid
       and (r.profile_id <> (select auth.uid()) or public.hq_owner_alone('people.records'))
       and (
       public.is_admin()
       or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
            public.has_permission('people.records')
            or exists (select 1 from public.reporting_lines l where l.profile_id = r.profile_id and l.manager_id = (select auth.uid())
                         and l.kind = 'direct' and l.ends_on is null)
            or exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id
                        where d.head = (select auth.uid()) and m.profile_id = r.profile_id)))));
$function$;

create or replace function public.leave_decide(rid bigint, approve boolean, note text default null::text)
returns void language plpgsql security definer set search_path to '' as $function$
declare r public.leave_requests;
begin
  select * into r from public.leave_requests where id = rid for update;
  if not found then raise exception 'Request not found.'; end if;
  if not public.leave_can_decide(rid) then raise exception 'You cannot decide this request.'; end if;
  if r.status <> 'requested' then raise exception 'This request has already been decided.'; end if;
  if not approve and coalesce(btrim(note), '') = '' then raise exception 'Say why the request is declined.'; end if;
  update public.leave_requests set status = case when approve then 'approved' else 'declined' end,
    decided_by = auth.uid(), decided_at = now(), decision_note = nullif(btrim(note), '') where id = rid;
  if r.profile_id = auth.uid() then
    perform public.gov_log('approval.owner_self','allowed','warning',null,
      jsonb_build_object('app',6,'item','leave_request','id',r.id),
      jsonb_build_object('status','requested'),
      jsonb_build_object('status',case when approve then 'approved' else 'declined' end,'starts_on',r.starts_on,'ends_on',r.ends_on,'days',r.days),
      'Nobody else can decide time off, so the owner decided their own request.'||coalesce(' Note: '||nullif(btrim(note),''),''));
  end if;
end $function$;

-- 3. Timesheets (11): the owner may approve their own week only when nobody else holds work.review.
create or replace function public.ts_can_decide(person uuid)
returns boolean language sql stable security definer set search_path to '' as $function$
  select (person is distinct from (select auth.uid()) or public.hq_owner_alone('work.review'))
     and (public.is_admin() or public.supervises(person, 'work.review'));
$function$;

create or replace function public.ts_decide(sid bigint, approve boolean, note_ text default null::text)
returns text language plpgsql security definer set search_path to '' as $function$
declare sh public.timesheets; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  select * into sh from public.timesheets where id = sid for update;
  if not found or not public.ts_can_see(sh.profile_id) then raise exception 'Timesheet not found.'; end if;
  if not public.ts_can_decide(sh.profile_id) then raise exception 'You cannot approve this timesheet.' using errcode = '42501'; end if;
  if sh.status <> 'submitted' then raise exception 'Only a submitted week can be approved or returned.'; end if;
  if not approve and n is null then raise exception 'Say what needs correcting.'; end if;
  update public.timesheets set status = case when approve then 'approved' else 'returned' end, decided_by = auth.uid(), decided_at = now(), decision_note = n where id = sid;
  insert into public.timesheet_events (sheet_id, actor, kind, note) values (sid, auth.uid(), case when approve then 'approved' else 'returned' end, n);
  if sh.profile_id = auth.uid() then
    perform public.gov_log('approval.owner_self','allowed','warning',null,
      jsonb_build_object('app',11,'item','timesheet','id',sh.id,'week_start',sh.week_start),
      jsonb_build_object('status','submitted'),
      jsonb_build_object('status',case when approve then 'approved' else 'returned' end),
      'Nobody else can approve timesheets, so the owner decided their own week.'||coalesce(' Note: '||n,''));
  end if;
  return case when approve then 'approved' else 'returned' end;
end $function$;
