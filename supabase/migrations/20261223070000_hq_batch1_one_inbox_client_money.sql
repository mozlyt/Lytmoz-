-- Batch 1 of the 23 Dec 2026 HQ duplicates-and-gaps fixes.
-- 1. One approvals list. App 17 Approvals (apv_inbox) now also lists what only the Owner page used to show
--    (Organization Room posts waiting and reported chats, owner only) and what neither showed (designs and
--    Creative House videos sent for approval, for anyone who may approve them). The Owner page now reads this same
--    list, so both always match. owner_inbox() is left in place, unused, so nothing that still calls it breaks.
-- 2. Accounting (app 34) counts client money. sm_money() adds client payments confirmed in the month (GHS) to the
--    profit, and returns what clients still owe on due invoices. Other currencies are listed, never converted.
-- Replaces two read-only functions in place. No table, row or permission changes; nothing is deleted.

-- ---------- 1. apv_inbox: the one list ----------
create or replace function public.apv_inbox()
 returns json language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); items jsonb := '[]'::jsonb; rev boolean := public.ds_can('approve');
begin
  if not (adm or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  -- governance approvals (including requests) whose next step this person may decide
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'approval', 'id', a.id, 'title', a.title, 'who', p.name, 'since', a.created_at,
      'kind', a.kind, 'step', s.step_no, 'steps', (select count(*) from public.gov_approval_steps z where z.approval_id = a.id), 'as', public.apv_rule_label(s.rule),
      'amount_cents', (a.subject ->> 'amount_cents')::bigint, 'currency', a.subject ->> 'currency'))
    from public.gov_approvals a
    join lateral (select * from public.gov_approval_steps x where x.approval_id = a.id and x.decision is null order by x.step_no limit 1) s on true
    left join public.profiles p on p.id = a.requested_by
   where a.status = 'pending' and public.apv_can_decide(a.id)), '[]'::jsonb);
  -- leave requests (App 06)
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'leave', 'id', r.id, 'title', coalesce(t.name, 'Leave') || ': ' || to_char(r.starts_on, 'DD Mon') ||
      case when r.ends_on <> r.starts_on then ' – ' || to_char(r.ends_on, 'DD Mon') else '' end || ' (' || trim(trailing '.' from trim(trailing '0' from r.days::text)) || ' day' || case when r.days = 1 then '' else 's' end || ')',
      'who', p.name, 'since', r.created_at))
    from public.leave_requests r left join public.leave_types t on t.id = r.type_id left join public.profiles p on p.id = r.profile_id
   where r.status = 'requested' and public.leave_can_decide(r.id)), '[]'::jsonb);
  -- timesheets (App 11)
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'timesheet', 'id', s.id, 'title', 'Timesheet, week of ' || to_char(s.week_start, 'DD Mon') ||
      ' (' || round((select coalesce(sum(minutes), 0) from public.time_entries e where e.sheet_id = s.id) / 60.0, 1) || ' h)', 'who', p.name, 'since', s.submitted_at))
    from public.timesheets s join public.profiles p on p.id = s.profile_id where s.status = 'submitted' and s.profile_id <> me and public.ts_can_decide(s.profile_id)), '[]'::jsonb);
  -- work submitted for review
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'work', 'id', w.id, 'title', w.title, 'who', p.name, 'since', coalesce(w.submitted_at, w.updated_at)))
    from public.work_items w left join public.profiles p on p.id = w.assignee
   where w.status = 'submitted' and w.assignee <> me and (w.reviewer = me or (adm and w.reviewer is null))), '[]'::jsonb);
  -- client payments to confirm
  if adm or public.has_permission('finance.approve') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'payment', 'id', y.id, 'title', 'Payment ' || coalesce(y.reference, '#' || y.id),
        'who', coalesce(nullif(c.company, ''), c.name), 'since', y.created_at, 'amount_cents', y.amount_cents, 'currency', y.currency))
      from public.payments y left join public.profiles c on c.id = y.client_id where y.status = 'pending'), '[]'::jsonb);
  end if;
  -- designs and Creative House videos sent for approval (App 47); the maker never sees their own, except the owner
  if rev then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'design', 'id', d.id, 'title', 'Design: ' || d.title, 'who', p.name, 'since', d.updated_at))
      from public.design_items d left join public.profiles p on p.id = d.created_by
     where d.kind = 'design' and d.status = 'submitted' and d.binned_at is null and (adm or d.created_by is distinct from me)), '[]'::jsonb);
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'creative', 'id', s.id, 'title', 'Video: ' || s.title, 'who', p.name, 'since', s.updated_at))
      from public.studio_projects s left join public.profiles p on p.id = s.created_by
     where s.status = 'submitted' and s.binned_at is null and (adm or s.created_by is distinct from me)), '[]'::jsonb);
  end if;
  if adm then
    -- staff invitation requests
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'invite', 'id', i.id, 'title', 'Invite ' || i.name || coalesce(' as ' || i.title, ''), 'who', p.name, 'since', i.created_at))
      from public.invite_requests i left join public.profiles p on p.id = i.requested_by where i.status = 'requested'), '[]'::jsonb);
    -- finished AI prototypes
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'prototype', 'id', b.id, 'title', 'Prototype: ' || b.title, 'who', p.name, 'since', b.updated_at))
      from public.ai_builds b left join public.profiles p on p.id = b.created_by where b.status = 'ready'), '[]'::jsonb);
    -- Organization Room posts waiting (was on the Owner page only)
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'post', 'id', o.id, 'title', coalesce(nullif(o.title, ''), left(o.text, 80)), 'who', p.name, 'since', o.created_at))
      from public.org_posts o left join public.profiles p on p.id = o.author where o.status = 'pending'), '[]'::jsonb);
    -- reported conversations (was on the Owner page only)
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'report', 'id', r.id, 'title', 'Reported conversation', 'detail', left(coalesce(r.reason, ''), 120), 'who', p.name, 'since', r.created_at))
      from public.chat_reports r left join public.profiles p on p.id = r.reported_by where r.status = 'open'), '[]'::jsonb);
  end if;
  return json_build_object('items', (select coalesce(jsonb_agg(x order by (x ->> 'since')::timestamptz nulls last), '[]'::jsonb) from jsonb_array_elements(items) x),
    'counts', (select coalesce(jsonb_object_agg(src, n), '{}'::jsonb) from (select x ->> 'source' src, count(*) n from jsonb_array_elements(items) x group by 1) c),
    'is_owner', adm, 'can_request', not adm and public.ap_active_staff(me));
end $function$;

-- ---------- 2. sm_money: client payments count in Accounting ----------
create or replace function public.sm_money(f date, t date)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare o public.money_funds; base numeric := 0; after_ts timestamptz := '-infinity';
 stock_cap numeric; gen_cap numeric; hand numeric; own numeric; cust numeric; bought numeric; bizexp numeric; saved numeric;
 v_rev numeric; v_cost numeric; exps numeric; profit numeric; st public.hq_money_settings; owed numeric; with_sellers numeric; stock_val numeric;
 cl_in numeric; cl_owed numeric; cl_other jsonb; cl_owed_other jsonb;
begin
 if not public.sm_can('money') then raise exception 'You cannot see the money overview.' using errcode='42501'; end if;
 select * into o from public.money_funds where kind='open' order by created_at desc limit 1;
 if found then base := o.amount; after_ts := o.created_at; end if;
 select coalesce(sum(amount) filter (where kind='add'),0), coalesce(sum(amount) filter (where kind='general'),0) into stock_cap, gen_cap from public.money_funds where created_at > after_ts;
 select coalesce(sum(amount),0) into hand from public.pos_handins where created_at > after_ts;
 select coalesce(sum(qty*price),0) into own from public.pos_sales where seller is null and method<>'credit' and created_at > after_ts;
 select coalesce(sum(amount),0) into cust from public.pos_debt_payments where held_by is null and voided_at is null and created_at > after_ts;
 select coalesce(sum(qty*coalesce(unit_cost,0)),0) into bought from public.inv_moves where kind='in' and source is null and created_at > after_ts;
 select coalesce(sum(amount),0) into bizexp from public.exp_expenses where ownership='business' and status='approved' and created_at > after_ts;
 select coalesce(sum(amount),0) into saved from public.pos_savings;
 select coalesce(sum(qty*price),0), coalesce(sum(qty*cost),0) into v_rev, v_cost from public.pos_sales where day between f and t;
 select coalesce(sum(amount),0) into exps from public.exp_expenses where status='approved' and day between f and t;
 -- client money: payments confirmed in the month, and what clients still owe on due invoices (GHS counted; others listed)
 select round(coalesce(sum(amount_cents),0)/100.0, 2) into cl_in from public.payments
  where status='confirmed' and currency='GHS' and (coalesce(reviewed_at, created_at) at time zone 'Africa/Accra')::date between f and t;
 select coalesce(jsonb_object_agg(currency, amt),'{}'::jsonb) into cl_other from (select currency, sum(amount_cents)/100.0 amt from public.payments
  where status='confirmed' and currency<>'GHS' and (coalesce(reviewed_at, created_at) at time zone 'Africa/Accra')::date between f and t group by 1) x;
 select round(coalesce(sum(greatest(0, amount_cents - coalesce(paid_cents,0))),0)/100.0, 2) into cl_owed from public.invoices where status='due' and currency='GHS';
 select coalesce(jsonb_object_agg(currency, amt),'{}'::jsonb) into cl_owed_other from (select currency, sum(greatest(0, amount_cents - coalesce(paid_cents,0)))/100.0 amt
  from public.invoices where status='due' and currency<>'GHS' group by 1) x;
 profit := v_rev - v_cost + cl_in - exps;
 select * into st from public.hq_money_settings where id=1;
 select coalesce(sum(public.sm_debt_left(id)),0) into owed from public.pos_sales where method='credit';
 select coalesce(sum(greatest(0,(public.sm_seller_money(p.id)->>'owes')::numeric)),0) into with_sellers from public.profiles p
  where exists (select 1 from public.pos_sales s where s.seller=p.id) or exists (select 1 from public.pos_handins h where h.seller=p.id);
 select coalesce(sum(greatest(0,k.total)*p.cost),0) into stock_val from public.inv_products p join public.sm_stock() k on k.product_id=p.id;
 return jsonb_build_object('started', o.id is not null, 'started_at', o.created_at, 'start_amount', base,
  'stock_money', base+stock_cap+hand+own+cust-bought, 'general_money', gen_cap-bizexp+saved, 'cash_in_hand', base+stock_cap+hand+own+cust-bought+gen_cap-bizexp+saved,
  'parts', jsonb_build_object('stock_capital',stock_cap,'general_capital',gen_cap,'handed_in',hand,'own_sales',own,'debts_received',cust,'stock_bought',bought,'business_expenses',bizexp,'savings_held',saved),
  'revenue', v_rev, 'cost', v_cost, 'gross', v_rev-v_cost, 'expenses', exps, 'profit', profit,
  'client_income', cl_in, 'client_income_other', cl_other, 'client_owed', cl_owed, 'client_owed_other', cl_owed_other,
  'split', (select coalesce(jsonb_agg(jsonb_build_object('name',x->>'name','share',(x->>'share')::numeric,'amount',round(profit*(x->>'share')::numeric/100,2))),'[]'::jsonb) from jsonb_array_elements(st.split) x),
  'customers_owe', owed, 'with_sellers', with_sellers, 'to_collect', owed+with_sellers, 'stock_value', stock_val);
end $function$;
