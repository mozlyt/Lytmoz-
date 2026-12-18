-- App frame, database part (owner's layout standard, 18 Dec 2026).
-- 1. "Need help": a staff member flags a stuck task. The owner and the head of the person's department are told,
--    with a link back to the item; whoever resolves it answers, and the person is told.
-- 2. "Needs you": one list of everything waiting for the caller's decision or action, across the apps they may act on.
--    It only reads; each item opens its own app, where that app's own permission checks still apply.
-- Additive: one new table and four functions. No existing function or table changes.
begin;

create table public.hq_help_requests (
  id bigint generated always as identity primary key,
  app text not null check (char_length(btrim(app)) between 2 and 80),
  ref text not null default '' check (char_length(ref) <= 120),
  link text check (link is null or link ~ '^[a-z0-9_-]{1,40}(:[a-z0-9_-]{1,40})?$'),
  note text not null check (char_length(btrim(note)) between 3 and 500),
  requester uuid not null references public.profiles(id) on delete cascade default auth.uid(),
  status text not null default 'open' check (status in ('open', 'resolved')),
  response text check (response is null or char_length(response) <= 1000),
  resolved_by uuid references public.profiles(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index hq_help_requests_open_idx on public.hq_help_requests (status, created_at);
create index hq_help_requests_requester_idx on public.hq_help_requests (requester, created_at desc);
alter table public.hq_help_requests enable row level security;
revoke all on public.hq_help_requests from public, anon, authenticated;
revoke all on sequence public.hq_help_requests_id_seq from public, anon, authenticated;

-- People who look after a staff member's help requests: the owner, and the heads of their departments.
create or replace function public.help_can_answer(requester_ uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists (
    select 1 from public.departments d join public.department_members m on m.department_id = d.id
     where d.head = (select auth.uid()) and m.profile_id = requester_ and d.is_active and requester_ <> (select auth.uid()))
$$;

create or replace function public.help_request(app_ text, ref_ text, note_ text, link_ text default null)
returns bigint language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); hid bigint; nm text; lk text := nullif(btrim(coalesce(link_, '')), '');
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(app_, ''))) not between 2 and 80 or char_length(coalesce(ref_, '')) > 120 then raise exception 'Choose the item you need help with.'; end if;
  if char_length(btrim(coalesce(note_, ''))) not between 3 and 500 then raise exception 'Write a short note (3 to 500 characters).'; end if;
  if lk is not null and lk !~ '^[a-z0-9_-]{1,40}(:[a-z0-9_-]{1,40})?$' then lk := null; end if;
  if exists (select 1 from public.hq_help_requests where requester = me and status = 'open' and app = btrim(app_) and ref = coalesce(ref_, '')) then
    raise exception 'You already asked for help on this item. Your manager has been told.';
  end if;
  insert into public.hq_help_requests (app, ref, link, note, requester) values (btrim(app_), coalesce(ref_, ''), lk, btrim(note_), me) returning id into hid;
  nm := coalesce((select name from public.profiles where id = me), 'A team member');
  perform public.nc_notify(x.id, 'Help needed: ' || btrim(app_) || coalesce(' ' || nullif(ref_, ''), ''), nm || ': ' || btrim(note_), btrim(app_), lk, 'high')
    from (select p.id from public.profiles p where p.role = 'admin'
          union select d.head from public.departments d join public.department_members m on m.department_id = d.id
           where m.profile_id = me and d.is_active and d.head is not null) x;
  return hid;
end $$;

create or replace function public.help_resolve(help_id_ bigint, response_ text)
returns bigint language plpgsql security definer set search_path to '' as $$
declare h public.hq_help_requests;
begin
  select * into h from public.hq_help_requests where id = help_id_ for update;
  if not found then raise exception 'Help request not found.'; end if;
  if not public.help_can_answer(h.requester) then raise exception 'You cannot answer this help request.' using errcode = '42501'; end if;
  if h.status <> 'open' then raise exception 'This help request is already resolved.'; end if;
  if char_length(btrim(coalesce(response_, ''))) not between 2 and 1000 then raise exception 'Write a short answer.'; end if;
  update public.hq_help_requests set status = 'resolved', response = btrim(response_), resolved_by = auth.uid(), resolved_at = now() where id = h.id;
  perform public.nc_notify(h.requester, 'Help answered: ' || h.app || coalesce(' ' || nullif(h.ref, ''), ''), btrim(response_), h.app, h.link, 'normal');
  return h.id;
end $$;

-- Everything waiting for the caller. Each item: app, title, meta, since, link (the app to open), kind.
create or replace function public.needs_you()
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); items jsonb := '[]'::jsonb; g json;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  -- governance approvals whose next step is the caller's (Approvals app)
  begin g := public.gov_my_approvals(); exception when others then g := '[]'::json; end;
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Approvals', 'kind', 'decide', 'title', 'Decide: ' || (x->>'title'),
      'meta', coalesce(x->>'requester', ''), 'since', x->>'created_at', 'link', 'av')) from json_array_elements(g) x), '[]'::jsonb);
  -- time off requests this person may decide
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Time Off', 'kind', 'decide', 'title', 'Time off: ' || coalesce(p.name, 'staff member'),
      'meta', r.starts_on::text || ' to ' || r.ends_on::text, 'since', r.created_at, 'link', 'timeoff'))
      from public.leave_requests r left join public.profiles p on p.id = r.profile_id
     where r.status = 'requested' and public.leave_can_decide(r.id)), '[]'::jsonb);
  -- budgets waiting for review (never the preparer's own)
  if adm or public.has_permission('budget.approve') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Budgets', 'kind', 'decide', 'title', 'Review budget: ' || b.title,
        'meta', coalesce((select name from public.profiles where id = b.created_by), ''), 'since', coalesce(b.submitted_at, b.created_at), 'link', 'budget'))
        from public.hq_budget_plans b where b.status = 'submitted' and b.created_by is distinct from me), '[]'::jsonb);
  end if;
  -- returns waiting for authorisation
  if adm or public.has_permission('repairs.review') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Repairs & Returns', 'kind', 'decide', 'title', 'Approve return ' || c.case_ref,
        'meta', c.customer_name || ' · ' || c.product_code, 'since', c.created_at, 'link', 'repairsreturns'))
        from public.hq_repairs_cases c where c.case_type = 'return' and c.status = 'requested'), '[]'::jsonb);
  end if;
  -- engineering changes waiting for review (never the submitter's own)
  if adm or public.has_permission('plm.review') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Product Lifecycle', 'kind', 'decide', 'title', 'Review change ' || c.change_ref,
        'meta', c.title, 'since', coalesce(c.submitted_at, c.created_at), 'link', 'plm'))
        from public.hq_plm_changes c where c.status = 'submitted' and c.submitted_by is distinct from me), '[]'::jsonb);
  end if;
  -- work submitted to the caller for review
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Work', 'kind', 'review', 'title', 'Review: ' || w.title,
      'meta', coalesce((select name from public.profiles where id = w.assignee), ''), 'since', coalesce(w.submitted_at, w.updated_at), 'link', null))
      from public.work_items w where w.reviewer = me and w.status = 'submitted'), '[]'::jsonb);
  -- help requests from people the caller looks after
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', h.app, 'kind', 'help', 'title', 'Help needed: ' || coalesce((select name from public.profiles where id = h.requester), 'staff member'),
      'meta', h.note, 'since', h.created_at, 'link', h.link, 'help_id', h.id))
      from public.hq_help_requests h where h.status = 'open' and public.help_can_answer(h.requester)), '[]'::jsonb);
  -- open work nobody is handling (one line per app)
  if adm or public.has_permission('repairs.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Repairs & Returns', 'kind', 'assign', 'title', n || case when n = 1 then ' case has' else ' cases have' end || ' no one handling it',
        'meta', 'Assign a handler', 'since', oldest, 'link', 'repairsreturns'))
        from (select count(*) n, min(created_at) oldest from public.hq_repairs_cases where handler is null
               and status not in ('rejected','refunded','exchanged','closed','returned','cancelled')) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('deliveries.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Shipping & Delivery', 'kind', 'assign', 'title', n || case when n = 1 then ' delivery has' else ' deliveries have' end || ' no one handling it',
        'meta', 'Assign a handler', 'since', oldest, 'link', 'shippingdelivery'))
        from (select count(*) n, min(created_at) oldest from public.hq_delivery_jobs where handler is null
               and status in ('queued','assigned','picked_up','in_transit','failed')) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('consultations.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'CRM', 'kind', 'assign', 'title', n || case when n = 1 then ' new lead has' else ' new leads have' end || ' no owner',
        'meta', 'Give each lead an owner', 'since', oldest, 'link', 'leads'))
        from (select count(*) n, min(l.created_at) oldest from public.crm_lead_details d join public.leads l on l.id = d.lead_id
               where d.assigned_to is null and d.stage not in ('won','lost')) z where n > 0), '[]'::jsonb);
  end if;
  return jsonb_build_object('count', jsonb_array_length(items),
    'items', (select coalesce(jsonb_agg(x order by (x->>'since')::timestamptz nulls last), '[]'::jsonb) from jsonb_array_elements(items) x));
end $$;

revoke all on function public.help_can_answer(uuid) from public, anon, authenticated;
revoke all on function public.help_request(text, text, text, text), public.help_resolve(bigint, text), public.needs_you() from public, anon;
grant execute on function public.help_request(text, text, text, text), public.help_resolve(bigint, text), public.needs_you() to authenticated;
commit;
