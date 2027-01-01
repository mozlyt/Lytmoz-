-- Finance & Accounting fixes (1 Jan 2027, owner's "Build all 6").
-- 1 Menus: Outstanding balances and Refunds & adjustments move from Accounting to Invoicing (admin.html only, no database change).
-- 2 One money book: acc_book(month) lists every amount that makes a month's profit and gives a profit and loss statement.
--   A refund to a client now comes off the month's profit (sm_money). Wear and tear of fixed assets shows under the profit, as an estimate.
-- 3 Invoicing: all invoices, overdue, how late, a new invoice and hours to bill (admin.html; reads and writes invoices as Projects does).
-- 4 Expenses: a receipt photo (private bucket hq-expense-receipts), a project label, "paid from my own pocket" and a To pay back list
--   (the owner marks it paid back; HQ moves no money). The owner can decide their own waiting expense when nobody else can approve.
-- 5 Budgets: budget_actuals(plan) compares a plan's lines with the approved expenses of its month; the planner suggests categories.
-- 6 Fixed Assets: an asset can be linked to a Fleet vehicle; fa_month_wear gives a month's straight-line wear and tear in cedis.
-- Nothing here pays, sends, files or posts anything. Who can see Accounting and Invoicing does not change.

-- ============================================================ 6 (first, because sm_money uses it) Fixed Assets
alter table public.hq_fixed_assets add column if not exists vehicle_id bigint references public.hq_vehicles(id) on delete set null;
create unique index if not exists hq_fixed_assets_one_vehicle on public.hq_fixed_assets(vehicle_id) where vehicle_id is not null and status = 'active';

-- Straight-line wear and tear for one month, cedi assets only (other currencies are never converted).
-- An active asset counts in a month when it was bought by the month's end and its useful life had not run out by the month's start.
create or replace function public.fa_month_wear(f date, t date) returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum((a.acquisition_cost - a.salvage_value) / a.useful_life_months), 0), 2)
    from public.hq_fixed_assets a
   where a.status = 'active' and a.currency = 'GHS' and a.acquisition_date <= t
     and ((extract(year from f)::int - extract(year from a.acquisition_date)::int) * 12
          + extract(month from f)::int - extract(month from a.acquisition_date)::int) < a.useful_life_months
$$;
revoke all on function public.fa_month_wear(date, date) from public, anon, authenticated;

create or replace function public.fa_link_vehicle(asset_id_ bigint, vehicle_id_ bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare a public.hq_fixed_assets%rowtype; v public.hq_vehicles%rowtype;
begin
 if not (public.is_admin() or public.has_permission('fixedassets.manage')) or not public.is_staff() then raise exception 'You cannot change fixed assets.' using errcode = '42501'; end if;
 select * into a from public.hq_fixed_assets where id = asset_id_ for update;
 if not found or a.status <> 'active' then raise exception 'Only an active asset can be linked.'; end if;
 if vehicle_id_ is not null then
  select * into v from public.hq_vehicles where id = vehicle_id_;
  if not found or v.status = 'retired' then raise exception 'Choose a vehicle from Fleet.'; end if;
  if exists (select 1 from public.hq_fixed_assets x where x.vehicle_id = vehicle_id_ and x.status = 'active' and x.id <> asset_id_) then
   raise exception 'That vehicle is already linked to another asset.'; end if;
 end if;
 if a.vehicle_id is not distinct from vehicle_id_ then return asset_id_; end if;
 update public.hq_fixed_assets set vehicle_id = vehicle_id_, updated_at = now() where id = asset_id_;
 insert into public.hq_fixed_asset_events(asset_id, event_type, note, detail)
  values (asset_id_, case when vehicle_id_ is null then 'vehicle_unlinked' else 'vehicle_linked' end,
          case when vehicle_id_ is null then 'Fleet vehicle link removed.' else 'Linked to Fleet vehicle ' || v.plate || '.' end,
          jsonb_build_object('vehicle_id', vehicle_id_, 'was', a.vehicle_id));
 return asset_id_;
end $$;
revoke all on function public.fa_link_vehicle(bigint, bigint) from public, anon;
grant execute on function public.fa_link_vehicle(bigint, bigint) to authenticated;

create or replace function public.fa_context() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare can_manage boolean := public.is_admin() or public.has_permission('fixedassets.manage'); can_dispose boolean := public.is_admin() or public.has_permission('fixedassets.dispose');
  can_view boolean := public.is_admin() or public.has_permission('fixedassets.view');
  f date := date_trunc('month', current_date)::date; t date := (date_trunc('month', current_date) + interval '1 month' - interval '1 day')::date;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
 if not (can_manage or can_dispose or can_view) then raise exception 'You cannot access Fixed Assets.' using errcode = '42501'; end if;
 return jsonb_build_object('can_manage', can_manage, 'can_dispose', can_dispose, 'wear_month', public.fa_month_wear(f, t),
  'assets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'reference', a.reference, 'name', a.name, 'category', a.category, 'tag', a.asset_tag, 'serial_number', a.serial_number,
      'currency', a.currency, 'acquisition_date', a.acquisition_date, 'acquisition_cost', a.acquisition_cost, 'salvage_value', a.salvage_value, 'useful_life_months', a.useful_life_months,
      'depreciation_method', a.depreciation_method, 'location', a.location, 'custodian', a.custodian, 'status', a.status, 'created_at', a.created_at, 'updated_at', a.updated_at,
      'vehicle_id', a.vehicle_id, 'vehicle', (select v.plate || coalesce(' · ' || nullif(v.make_model, ''), '') from public.hq_vehicles v where v.id = a.vehicle_id)) order by a.status, a.name), '[]'::jsonb)
    from public.hq_fixed_assets a),
  'vehicles', case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'plate', v.plate, 'make_model', v.make_model,
      'asset', (select x.reference from public.hq_fixed_assets x where x.vehicle_id = v.id and x.status = 'active')) order by v.plate), '[]'::jsonb)
    from public.hq_vehicles v where v.status <> 'retired') else '[]'::jsonb end,
  'events', (select coalesce(jsonb_agg(jsonb_build_object('reference', a.reference, 'event_type', e.event_type, 'note', e.note, 'detail', e.detail, 'created_at', e.created_at) order by e.created_at desc), '[]'::jsonb)
    from (select * from public.hq_fixed_asset_events order by created_at desc limit 300) e join public.hq_fixed_assets a on a.id = e.asset_id));
end $$;

-- ============================================================ 4 Expenses
alter table public.exp_expenses
  add column if not exists receipt_path text,
  add column if not exists project_id bigint references public.projects(id) on delete set null,
  add column if not exists out_of_pocket boolean not null default false,
  add column if not exists paid_back_at timestamptz,
  add column if not exists paid_back_by uuid references public.profiles(id);
do $$ begin
  alter table public.exp_expenses add constraint exp_pocket_is_business check (not out_of_pocket or ownership = 'business');
  alter table public.exp_expenses add constraint exp_paid_back_needs_pocket check (paid_back_at is null or out_of_pocket);
exception when duplicate_object then null; end $$;
create index if not exists exp_expenses_to_pay_back on public.exp_expenses(recorded_by) where out_of_pocket and paid_back_at is null;
create index if not exists exp_expenses_project on public.exp_expenses(project_id) where project_id is not null;

-- Private bucket for receipt photos: each person uploads into their own folder; the owner, approvers and finance can read them.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
 values ('hq-expense-receipts', 'hq-expense-receipts', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf'])
 on conflict (id) do nothing;
create or replace function public.exp_receipt_reader() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_staff() and (public.is_admin() or public.has_permission('expenses.approve') or public.has_permission('finance.view'))
$$;
drop policy if exists "expense receipts upload own" on storage.objects;
create policy "expense receipts upload own" on storage.objects for insert to authenticated
 with check (bucket_id = 'hq-expense-receipts' and (storage.foldername(name))[1] = auth.uid()::text and public.is_staff());
drop policy if exists "expense receipts read own or finance" on storage.objects;
create policy "expense receipts read own or finance" on storage.objects for select to authenticated
 using (bucket_id = 'hq-expense-receipts' and ((storage.foldername(name))[1] = auth.uid()::text or public.exp_receipt_reader()));

-- A receipt path is accepted only in the person's own folder and once the photo is really there.
create or replace function public.exp_receipt_ok(path_ text) returns boolean language sql stable security definer set search_path = '' as $$
  select path_ is not null and split_part(path_, '/', 1) = auth.uid()::text
     and exists (select 1 from storage.objects o where o.bucket_id = 'hq-expense-receipts' and o.name = path_)
$$;
revoke all on function public.exp_receipt_ok(text) from public, anon, authenticated;

drop function if exists public.exp_add(text, numeric, text, text, uuid, date);
create function public.exp_add(category_ text, amount_ numeric, note_ text default '', ownership_ text default 'business', seller_ uuid default null, day_ date default null,
  project_ bigint default null, receipt_ text default null, out_of_pocket_ boolean default false) returns bigint
language plpgsql security definer set search_path = '' as $$
declare rid bigint; lim numeric; st text; who text; pocket boolean := coalesce(out_of_pocket_, false); rc text := nullif(btrim(coalesce(receipt_, '')), '');
begin
 if not public.sm_can('exp') and not public.sm_can('sell') then raise exception 'You cannot record expenses.' using errcode = '42501'; end if;
 if amount_ is null or amount_ <= 0 then raise exception 'Enter how much.'; end if;
 if coalesce(day_, current_date) > current_date then raise exception 'The date cannot be in the future.'; end if;
 if ownership_ not in ('business', 'seller') then raise exception 'Choose whose expense it is.'; end if;
 if not public.sm_can('exp') then ownership_ := 'seller'; seller_ := auth.uid(); end if;   -- a seller records only their own
 if ownership_ = 'seller' then
  if seller_ is null or not public.has_permission_for(seller_, 'pos.sell') then raise exception 'Choose the seller.'; end if;
  if pocket then raise exception 'Only a business cost can be paid from your own pocket.'; end if;
 else seller_ := null; end if;
 if project_ is not null and not exists (select 1 from public.projects where id = project_) then raise exception 'Choose a project from the list.'; end if;
 if rc is not null and not public.exp_receipt_ok(rc) then raise exception 'The receipt photo did not arrive. Add it again.'; end if;
 select approve_over into lim from public.hq_money_settings where id = 1;
 st := case when amount_ > lim or not public.sm_can('exp') then 'pending' else 'approved' end;
 insert into public.exp_expenses(day, category, amount, note, ownership, seller, status, recorded_by, receipt_path, project_id, out_of_pocket)
  values (coalesce(day_, current_date), btrim(category_), amount_, coalesce(btrim(note_), ''), ownership_, seller_, st, auth.uid(), rc, project_, pocket) returning id into rid;
 perform public.sm_log('Expenses', 'expense_' || st, rid::text, jsonb_build_object('category', category_, 'amount', amount_, 'ownership', ownership_, 'out_of_pocket', pocket, 'receipt', rc is not null));
 if st = 'pending' then
  who := coalesce((select coalesce(nullif(name, ''), email) from public.profiles where id = auth.uid()), 'A team member');
  perform public.nc_notify(x.id, 'Expense to approve: GH₵' || to_char(amount_, 'FM999999990.00'), who || ' · ' || btrim(category_) || coalesce(' · ' || nullif(btrim(note_), ''), ''), 'Expenses', 'expenses', 'high')
   from public.profiles x where x.role in ('admin', 'staff') and x.id <> auth.uid() and (x.role = 'admin' or public.has_permission_for(x.id, 'expenses.approve'));
 end if;
 return rid;
end $$;
revoke all on function public.exp_add(text, numeric, text, text, uuid, date, bigint, text, boolean) from public, anon;
grant execute on function public.exp_add(text, numeric, text, text, uuid, date, bigint, text, boolean) to authenticated;

-- Someone else decides an expense, except the owner when nobody else holds "Approve expenses" (the same owner-alone rule as Purchase
-- and Budgets). Before this, fuel, repairs and maintenance the owner logged stayed waiting for ever.
create or replace function public.exp_decide(expense_ bigint, decision_ text, note_ text default '') returns bigint
language plpgsql security definer set search_path = '' as $$
declare e public.exp_expenses;
begin
 if not public.sm_can('exp_approve') then raise exception 'You cannot approve expenses.' using errcode = '42501'; end if;
 if decision_ not in ('approved', 'rejected') then raise exception 'Approve or reject.'; end if;
 select * into e from public.exp_expenses where id = expense_ for update; if not found then raise exception 'Expense not found.'; end if;
 if e.status <> 'pending' then raise exception 'This expense is already decided.'; end if;
 if e.recorded_by = auth.uid() and not public.hq_owner_alone('expenses.approve') then raise exception 'Someone else must decide an expense you recorded.'; end if;
 if decision_ = 'rejected' and char_length(btrim(coalesce(note_, ''))) < 3 then raise exception 'Say why it is rejected.'; end if;
 update public.exp_expenses set status = decision_, decided_by = auth.uid(), decided_at = now(), decision_note = nullif(btrim(coalesce(note_, '')), '') where id = e.id;
 perform public.sm_log('Expenses', 'expense_' || decision_, e.id::text, jsonb_build_object('amount', e.amount, 'note', note_, 'own', e.recorded_by = auth.uid()));
 if e.recorded_by is distinct from auth.uid() then
  perform public.nc_notify(e.recorded_by, 'Expense ' || decision_ || ': GH₵' || to_char(e.amount, 'FM999999990.00'), e.category || coalesce(' · ' || nullif(btrim(note_), ''), ''), 'Expenses', 'expenses', 'normal');
 end if;
 return e.id;
end $$;

-- Add a receipt photo later (the person who recorded it, or the owner), for example to fuel logged from Fleet.
create or replace function public.exp_attach_receipt(expense_ bigint, path_ text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare e public.exp_expenses;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
 select * into e from public.exp_expenses where id = expense_ for update; if not found then raise exception 'Expense not found.'; end if;
 if not (public.is_admin() or e.recorded_by = auth.uid()) then raise exception 'Only the person who recorded it, or the owner, can add its receipt.' using errcode = '42501'; end if;
 if e.status = 'rejected' then raise exception 'This expense was rejected.'; end if;
 if not public.exp_receipt_ok(path_) then raise exception 'The receipt photo did not arrive. Add it again.'; end if;
 update public.exp_expenses set receipt_path = path_ where id = e.id;
 perform public.sm_log('Expenses', 'expense_receipt', e.id::text, jsonb_build_object('amount', e.amount, 'category', e.category));
 return e.id;
end $$;
revoke all on function public.exp_attach_receipt(bigint, text) from public, anon;
grant execute on function public.exp_attach_receipt(bigint, text) to authenticated;

-- The owner records that a staff member was paid back for a cost they paid from their own pocket. It records only; HQ moves no money.
create or replace function public.exp_pay_back(expense_ bigint, note_ text default '') returns bigint
language plpgsql security definer set search_path = '' as $$
declare e public.exp_expenses;
begin
 if not public.is_admin() then raise exception 'Only the owner records a pay back.' using errcode = '42501'; end if;
 select * into e from public.exp_expenses where id = expense_ for update; if not found then raise exception 'Expense not found.'; end if;
 if not e.out_of_pocket then raise exception 'This expense was not paid from someone''s own pocket.'; end if;
 if e.status <> 'approved' then raise exception 'Approve the expense before paying it back.'; end if;
 if e.paid_back_at is not null then raise exception 'This was already paid back.'; end if;
 update public.exp_expenses set paid_back_at = now(), paid_back_by = auth.uid() where id = e.id;
 perform public.sm_log('Expenses', 'expense_paid_back', e.id::text, jsonb_build_object('amount', e.amount, 'category', e.category, 'note', nullif(btrim(coalesce(note_, '')), '')));
 if e.recorded_by is distinct from auth.uid() then
  perform public.nc_notify(e.recorded_by, 'Paid back: GH₵' || to_char(e.amount, 'FM999999990.00'), e.category || coalesce(' · ' || nullif(btrim(note_), ''), ''), 'Expenses', 'expenses', 'normal');
 end if;
 return e.id;
end $$;
revoke all on function public.exp_pay_back(bigint, text) from public, anon;
grant execute on function public.exp_pay_back(bigint, text) to authenticated;

-- sm_context: expenses carry the receipt, project and pay-back fields; a projects list for the label; the To pay back list;
-- and "can decide" follows the owner-alone rule. Patched in place so the Inventory change waiting in PR 259 still applies.
do $$
declare d text := pg_get_functiondef('public.sm_context(text)'::regprocedure);
  a1 text := $a$c_money boolean := public.sm_can('money');$a$;
  a2 text := $a$'can_decide', e.status='pending' and c_appr and e.recorded_by is distinct from me,$a$;
  a3 text := $a$'decision_note',e.decision_note,$a$;
  a4 text := $a$(c_exp or c_money or e.recorded_by=me or e.seller=me)));$a$;
begin
 if position(a1 in d) = 0 or position(a2 in d) = 0 or position(a3 in d) = 0 or position(a4 in d) = 0 then raise exception 'sm_context is not the expected version.'; end if;
 d := replace(d, a1, a1 || $a$ c_alone boolean := public.hq_owner_alone('expenses.approve');$a$);
 d := replace(d, a2, $a$'can_decide', e.status='pending' and c_appr and (e.recorded_by is distinct from me or c_alone),$a$);
 d := replace(d, a3, a3 || $a$'receipt_path',e.receipt_path,'project_id',e.project_id,'project_name',(select x.name from public.projects x where x.id=e.project_id),'out_of_pocket',e.out_of_pocket,'paid_back_at',e.paid_back_at,'can_attach',e.status<>'rejected' and (adm or e.recorded_by=me),$a$);
 d := replace(d, a4, $a$(c_exp or c_money or e.recorded_by=me or e.seller=me)),
   'exp_projects', (select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'name',x.name) order by x.name),'[]'::jsonb) from public.projects x where coalesce(x.status,'active') not in ('cancelled','archived')),
   'to_pay_back', (select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'day',e.day,'category',e.category,'amount',e.amount,'note',e.note,'recorded_by',e.recorded_by,
        'by',(select coalesce(nullif(name,''),email) from public.profiles where id=e.recorded_by),'receipt_path',e.receipt_path) order by e.day, e.id),'[]'::jsonb)
      from public.exp_expenses e where e.out_of_pocket and e.status='approved' and e.paid_back_at is null and (c_money or adm or e.recorded_by=me)));$a$);
 execute d;
end $$;

-- ============================================================ 2 Money: refunds come off the profit; wear and tear and To pay back are given
create or replace function public.sm_money(f date, t date) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare o public.money_funds; base numeric := 0; after_ts timestamptz := '-infinity';
 stock_cap numeric; gen_cap numeric; hand numeric; own numeric; cust numeric; bought numeric; bizexp numeric; saved numeric;
 v_rev numeric; v_cost numeric; exps numeric; profit numeric; st public.hq_money_settings; owed numeric; with_sellers numeric; stock_val numeric;
 cl_in numeric; cl_owed numeric; cl_other jsonb; cl_owed_other jsonb; refunds numeric; refunds_other jsonb; pay_back numeric; wear numeric;
begin
 if not public.sm_can('money') then raise exception 'You cannot see the money overview.' using errcode = '42501'; end if;
 select * into o from public.money_funds where kind = 'open' order by created_at desc limit 1;
 if found then base := o.amount; after_ts := o.created_at; end if;
 select coalesce(sum(amount) filter (where kind = 'add'), 0), coalesce(sum(amount) filter (where kind = 'general'), 0) into stock_cap, gen_cap from public.money_funds where created_at > after_ts;
 select coalesce(sum(amount), 0) into hand from public.pos_handins where created_at > after_ts;
 select coalesce(sum(qty * price), 0) into own from public.pos_sales where seller is null and method <> 'credit' and created_at > after_ts;
 select coalesce(sum(amount), 0) into cust from public.pos_debt_payments where held_by is null and voided_at is null and created_at > after_ts;
 select coalesce(sum(qty * coalesce(unit_cost, 0)), 0) into bought from public.inv_moves where kind = 'in' and source is null and created_at > after_ts;
 -- a cost paid from someone's own pocket leaves the business's cash only when the owner pays it back
 select coalesce(sum(amount), 0) into bizexp from public.exp_expenses
  where ownership = 'business' and status = 'approved' and (not out_of_pocket or paid_back_at is not null) and coalesce(paid_back_at, created_at) > after_ts;
 select coalesce(sum(amount), 0) into pay_back from public.exp_expenses where out_of_pocket and status = 'approved' and paid_back_at is null;
 select coalesce(sum(amount), 0) into saved from public.pos_savings;
 select coalesce(sum(qty * price), 0), coalesce(sum(qty * cost), 0) into v_rev, v_cost from public.pos_sales where day between f and t;
 select coalesce(sum(amount), 0) into exps from public.exp_expenses where status = 'approved' and day between f and t;
 -- client money: payments confirmed in the month, refunds given in the month, and what clients still owe on due invoices (GHS counted; others listed)
 select round(coalesce(sum(amount_cents), 0) / 100.0, 2) into cl_in from public.payments
  where status = 'confirmed' and currency = 'GHS' and (coalesce(reviewed_at, created_at) at time zone 'Africa/Accra')::date between f and t;
 select coalesce(jsonb_object_agg(currency, amt), '{}'::jsonb) into cl_other from (select currency, sum(amount_cents) / 100.0 amt from public.payments
  where status = 'confirmed' and currency <> 'GHS' and (coalesce(reviewed_at, created_at) at time zone 'Africa/Accra')::date between f and t group by 1) x;
 select round(coalesce(sum(amount_cents), 0) / 100.0, 2) into refunds from public.billing_adjustments
  where kind = 'refund' and currency = 'GHS' and (created_at at time zone 'Africa/Accra')::date between f and t;
 select coalesce(jsonb_object_agg(currency, amt), '{}'::jsonb) into refunds_other from (select currency, sum(amount_cents) / 100.0 amt from public.billing_adjustments
  where kind = 'refund' and currency <> 'GHS' and (created_at at time zone 'Africa/Accra')::date between f and t group by 1) x;
 select round(coalesce(sum(greatest(0, amount_cents - coalesce(paid_cents, 0))), 0) / 100.0, 2) into cl_owed from public.invoices where status = 'due' and currency = 'GHS';
 select coalesce(jsonb_object_agg(currency, amt), '{}'::jsonb) into cl_owed_other from (select currency, sum(greatest(0, amount_cents - coalesce(paid_cents, 0))) / 100.0 amt
  from public.invoices where status = 'due' and currency <> 'GHS' group by 1) x;
 profit := v_rev - v_cost + cl_in - refunds - exps;
 wear := public.fa_month_wear(f, t);
 select * into st from public.hq_money_settings where id = 1;
 select coalesce(sum(public.sm_debt_left(id)), 0) into owed from public.pos_sales where method = 'credit';
 select coalesce(sum(greatest(0, (public.sm_seller_money(p.id)->>'owes')::numeric)), 0) into with_sellers from public.profiles p
  where exists (select 1 from public.pos_sales s where s.seller = p.id) or exists (select 1 from public.pos_handins h where h.seller = p.id);
 select coalesce(sum(greatest(0, k.total) * p.cost), 0) into stock_val from public.inv_products p join public.sm_stock() k on k.product_id = p.id;
 return jsonb_build_object('started', o.id is not null, 'started_at', o.created_at, 'start_amount', base,
  'stock_money', base + stock_cap + hand + own + cust - bought, 'general_money', gen_cap - bizexp + saved, 'cash_in_hand', base + stock_cap + hand + own + cust - bought + gen_cap - bizexp + saved,
  'parts', jsonb_build_object('stock_capital', stock_cap, 'general_capital', gen_cap, 'handed_in', hand, 'own_sales', own, 'debts_received', cust, 'stock_bought', bought, 'business_expenses', bizexp, 'savings_held', saved),
  'revenue', v_rev, 'cost', v_cost, 'gross', v_rev - v_cost, 'expenses', exps, 'profit', profit,
  'client_income', cl_in, 'client_income_other', cl_other, 'client_owed', cl_owed, 'client_owed_other', cl_owed_other,
  'refunds', refunds, 'refunds_other', refunds_other, 'to_pay_back', pay_back, 'wear', wear, 'profit_after_wear', profit - wear,
  'split', (select coalesce(jsonb_agg(jsonb_build_object('name', x->>'name', 'share', (x->>'share')::numeric, 'amount', round(profit * (x->>'share')::numeric / 100, 2))), '[]'::jsonb) from jsonb_array_elements(st.split) x),
  'customers_owe', owed, 'with_sellers', with_sellers, 'to_collect', owed + with_sellers, 'stock_value', stock_val);
end $$;
revoke all on function public.sm_money(date, date) from public, anon, authenticated;

-- One money book: every amount that makes a month's profit, and the profit and loss statement built from the same amounts.
create or replace function public.acc_book(month_ text default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare m text := coalesce(nullif(month_, ''), to_char(current_date, 'YYYY-MM')); f date; t date; mo jsonb;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
 if not public.sm_can('money') then raise exception 'The money book is for the owner and people with the "See finances" permission.' using errcode = '42501'; end if;
 if m !~ '^\d{4}-\d{2}$' then raise exception 'Choose a month.'; end if;
 f := to_date(m || '-01', 'YYYY-MM-DD'); t := (f + interval '1 month' - interval '1 day')::date;
 mo := public.sm_money(f, t);
 return jsonb_build_object('month', m, 'from', f, 'to', t,
  'lines', (select coalesce(jsonb_agg(to_jsonb(x) order by x.day desc, x.dir, x.ref desc), '[]'::jsonb) from (
     select s.day, 'in' dir, 'Shop sale' what, 'Shop sales' category, round(s.qty * s.price, 2) amount, 'GHS' currency, 'Point of Sale' source,
            s.product_name || ' × ' || s.qty || case when s.method = 'credit' then ' · pay later' else '' end note, 's' || s.id ref
       from public.pos_sales s where s.day between f and t
     union all
     select (coalesce(p.reviewed_at, p.created_at) at time zone 'Africa/Accra')::date, 'in', 'Client payment', 'Client payments', round(p.amount_cents / 100.0, 2), p.currency, 'Invoicing',
            'LZ-' || lpad(coalesce(p.invoice_id, 0)::text, 4, '0') || coalesce(' · ' || i.description, ''), 'p' || p.id
       from public.payments p left join public.invoices i on i.id = p.invoice_id
      where p.status = 'confirmed' and (coalesce(p.reviewed_at, p.created_at) at time zone 'Africa/Accra')::date between f and t
     union all
     select (a.created_at at time zone 'Africa/Accra')::date, 'out', 'Refund to a client', 'Refunds', round(a.amount_cents / 100.0, 2), a.currency, 'Invoicing',
            'LZ-' || lpad(a.invoice_id::text, 4, '0') || ' · ' || a.reason, 'r' || a.id
       from public.billing_adjustments a where a.kind = 'refund' and (a.created_at at time zone 'Africa/Accra')::date between f and t
     union all
     select e.day, 'out', 'Expense', e.category, e.amount, 'GHS', 'Expenses',
            concat_ws(' · ', nullif(e.note, ''), (select x.name from public.projects x where x.id = e.project_id), case when e.out_of_pocket and e.paid_back_at is null then 'to pay back' end), 'e' || e.id
       from public.exp_expenses e where e.status = 'approved' and e.day between f and t
   ) x),
  'pnl', jsonb_build_object(
     'shop_sales', mo->'revenue', 'client_payments', mo->'client_income', 'refunds', mo->'refunds',
     'income', (mo->>'revenue')::numeric + (mo->>'client_income')::numeric - (mo->>'refunds')::numeric,
     'cost_of_goods', mo->'cost',
     'gross', (mo->>'revenue')::numeric + (mo->>'client_income')::numeric - (mo->>'refunds')::numeric - (mo->>'cost')::numeric,
     'expenses', mo->'expenses',
     'by_category', (select coalesce(jsonb_agg(jsonb_build_object('category', c, 'amount', amt) order by amt desc, c), '[]'::jsonb)
                       from (select btrim(category) c, sum(amount) amt from public.exp_expenses where status = 'approved' and day between f and t group by 1) y),
     'profit', mo->'profit', 'wear', mo->'wear', 'profit_after_wear', mo->'profit_after_wear',
     'other_currencies', jsonb_build_object('client_payments', mo->'client_income_other', 'refunds', mo->'refunds_other')));
end $$;
revoke all on function public.acc_book(text) from public, anon;
grant execute on function public.acc_book(text) to authenticated;

-- ============================================================ 5 Budgets: actual against budget
create or replace function public.budget_context() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare can_manage boolean := public.is_admin() or public.has_permission('budget.manage'); can_review boolean := public.is_admin() or public.has_permission('budget.approve');
  can_view boolean := public.is_admin() or public.has_permission('budget.view');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
 if not (can_manage or can_review or can_view) then raise exception 'You cannot access Budgets & Forecasting.' using errcode = '42501'; end if;
 return jsonb_build_object('can_manage', can_manage, 'can_review', can_review, 'me', auth.uid(), 'sole_reviewer', public.hq_owner_alone('budget.approve'),
  'can_actuals', public.budget_can_actuals(),
  -- expense categories used in the last year, so budget lines can match what Expenses records
  'categories', (select coalesce(jsonb_agg(c order by n desc, c), '[]'::jsonb) from (select btrim(category) c, count(*) n from public.exp_expenses
      where day >= current_date - 365 group by 1) y),
  'plans', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title, 'period_start', p.period_start, 'target_profit', p.target_profit, 'currency', p.currency, 'status', p.status,
      'assumptions', p.assumptions, 'review_note', p.review_note, 'created_by', p.created_by, 'reviewed_by', p.reviewed_by, 'submitted_at', p.submitted_at, 'reviewed_at', p.reviewed_at,
      'created_at', p.created_at, 'updated_at', p.updated_at,
      'expenses', (select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'amount', x.amount, 'source_note', x.source_note, 'source_kind', x.source_kind) order by x.line_no), '[]'::jsonb)
                     from public.hq_budget_expense_lines x where x.plan_id = p.id)) order by p.period_start desc, p.created_at desc), '[]'::jsonb) from public.hq_budget_plans p),
  'events', (select coalesce(jsonb_agg(jsonb_build_object('plan_id', e.plan_id, 'event_type', e.event_type, 'from_status', e.from_status, 'to_status', e.to_status, 'detail', e.detail,
      'created_at', e.created_at) order by e.created_at desc), '[]'::jsonb) from (select * from public.hq_budget_events order by created_at desc limit 250) e));
end $$;

-- Actual spending is finance information, so it needs the owner, "See finances" or "Approve budgets".
create or replace function public.budget_can_actuals() returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_staff() and (public.is_admin() or public.has_permission('finance.view') or public.has_permission('budget.approve'))
$$;
revoke all on function public.budget_can_actuals() from public, anon;
grant execute on function public.budget_can_actuals() to authenticated;

create or replace function public.budget_actuals(plan_id_ bigint) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.hq_budget_plans; f date; t date; days_in int; days_gone int; lines jsonb; plan_total numeric; actual_total numeric; prof numeric;
begin
 if auth.uid() is null or not public.budget_can_actuals() then raise exception 'Actual spending needs the "See finances" or "Approve budgets" permission.' using errcode = '42501'; end if;
 select * into p from public.hq_budget_plans where id = plan_id_; if not found then raise exception 'Budget not found.'; end if;
 f := p.period_start; t := (f + interval '1 month' - interval '1 day')::date;
 days_in := t - f + 1; days_gone := greatest(0, least(days_in, current_date - f + 1));
 with spent as (select lower(btrim(category)) k, btrim(category) c, sum(amount) amt from public.exp_expenses where status = 'approved' and day between f and t group by 1, 2),
      plan as (select lower(btrim(label)) k, min(line_no) n, min(label) label, sum(amount) amt from public.hq_budget_expense_lines where plan_id = p.id group by 1)
 select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'budget', x.amt, 'actual', x.actual,
          'used', case when x.amt > 0 then round(x.actual * 100 / x.amt) end,
          'state', case when x.actual > x.amt then 'over' when x.amt > 0 and x.actual >= x.amt * 0.8 then 'near' else 'ok' end) order by x.n), '[]'::jsonb)
   into lines
   from (select pl.n, pl.label, pl.amt, coalesce((select sum(s.amt) from spent s where s.k = pl.k), 0) actual from plan pl) x;
 select coalesce(sum(amount), 0) into plan_total from public.hq_budget_expense_lines where plan_id = p.id;
 select coalesce(sum(amount), 0) into actual_total from public.exp_expenses where status = 'approved' and day between f and t;
 prof := case when public.sm_can('money') then (public.sm_money(f, t)->>'profit')::numeric end;
 return jsonb_build_object('plan_id', p.id, 'title', p.title, 'status', p.status, 'from', f, 'to', t, 'days_in', days_in, 'days_gone', days_gone,
  'when', case when current_date < f then 'future' when current_date > t then 'past' else 'current' end,
  'lines', lines,
  'not_planned', (select coalesce(jsonb_agg(jsonb_build_object('category', s.c, 'actual', s.amt) order by s.amt desc), '[]'::jsonb)
                    from (select lower(btrim(category)) k, min(btrim(category)) c, sum(amount) amt from public.exp_expenses where status = 'approved' and day between f and t group by 1) s
                   where not exists (select 1 from public.hq_budget_expense_lines l where l.plan_id = p.id and lower(btrim(l.label)) = s.k)),
  'budget_total', plan_total, 'actual_total', actual_total, 'target_profit', p.target_profit, 'actual_profit', prof);
end $$;
revoke all on function public.budget_actuals(bigint) from public, anon;
grant execute on function public.budget_actuals(bigint) to authenticated;
