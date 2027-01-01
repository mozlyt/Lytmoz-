-- Stand-ins for the parts of Lytmoz HQ that the Finance & Accounting fixes (1 Jan 2027) lean on.
-- Only for a throw-away local database. The stock, sales and money tables and functions are copied from the migration that made them
-- (20261218030421), so the in-place patch of sm_context is tested against the same text as live.
create extension if not exists pgcrypto;
do $$ begin create role anon; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
do $$ begin create role service_role; exception when duplicate_object then null; end $$;
create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create schema if not exists storage;
create table storage.buckets(id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects(id bigserial primary key, bucket_id text, name text);
alter table storage.objects enable row level security;
create function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;

create table public.profiles(id uuid primary key, role text not null default 'staff', name text, email text);
create table public.staff(profile_id uuid primary key references public.profiles(id), status text not null default 'active');
create table public.test_perms(uid uuid, k text);
create table public.test_notes(recipient uuid, title text, app text);
create function public.is_admin() returns boolean language sql stable as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create function public.is_staff() returns boolean language sql stable as $$ select public.is_admin() or exists(select 1 from public.staff where profile_id=auth.uid() and status='active') $$;
create function public.has_permission_for(uid uuid, k text) returns boolean language sql stable as $$ select exists(select 1 from public.test_perms p where p.uid=$1 and p.k=$2) $$;
create function public.has_permission(k text) returns boolean language sql stable as $$ select public.has_permission_for(auth.uid(), k) $$;
create function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text, priority_ text) returns void language sql as $$ insert into public.test_notes values (recipient_, title_, source_app_) $$;
create or replace function public.hq_other_approver(key_ text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles x where x.id is distinct from (select auth.uid()) and x.role in ('admin', 'staff') and public.has_permission_for(x.id, key_)) $$;
create or replace function public.hq_owner_alone(key_ text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(public.is_admin(), false) and not public.hq_other_approver(key_) $$;
create table public.org_permissions(key text primary key, description text, app_no int, sensitivity text);

create table public.projects(id bigserial primary key, client_id uuid, name text not null, status text default 'active');
create table public.invoices(id bigserial primary key, project_id bigint, description text, amount_cents int not null, currency text not null default 'GHS',
  status text not null default 'due', created_at timestamptz default now(), due_on date, paid_cents int not null default 0, original_amount_cents int);
create table public.payments(id bigserial primary key, invoice_id bigint, client_id uuid, method text, amount_cents int, currency text default 'GHS', status text default 'pending',
  created_at timestamptz default now(), reviewed_at timestamptz);
create table public.billing_adjustments(id bigserial primary key, invoice_id bigint, kind text, amount_cents int, currency text, reason text, created_by uuid, created_at timestamptz default now());
create table public.hq_vehicles(id bigserial primary key, plate text not null, make_model text, status text not null default 'active');
create table public.hq_fixed_assets(id bigserial primary key, reference text not null, name text not null, category text not null, asset_tag text default '', serial_number text default '',
  currency text not null default 'GHS', acquisition_date date not null, acquisition_cost numeric not null, salvage_value numeric not null default 0, useful_life_months int not null,
  depreciation_method text default 'straight_line', location text default '', custodian text default '', status text not null default 'active', created_by uuid, created_at timestamptz default now(),
  updated_at timestamptz default now(), holder uuid);
create table public.hq_fixed_asset_events(id bigserial primary key, asset_id bigint, event_type text, note text, detail jsonb, actor uuid, created_at timestamptz default now());
create table public.hq_budget_plans(id bigserial primary key, title text, period_start date, target_profit numeric, currency text default 'GHS', status text default 'draft', assumptions jsonb default '{}',
  review_note text, created_by uuid, reviewed_by uuid, submitted_at timestamptz, reviewed_at timestamptz, created_at timestamptz default now(), updated_at timestamptz default now());
create table public.hq_budget_expense_lines(id bigserial primary key, plan_id bigint, line_no int, label text, amount numeric, source_note text, source_kind text, created_at timestamptz default now());
create table public.hq_budget_events(id bigserial primary key, plan_id bigint, event_type text, from_status text, to_status text, detail jsonb, actor uuid, created_at timestamptz default now());

-- ---------- tables ----------
create table public.hq_money_settings(
 id int primary key default 1 check (id=1),
 daily_target int not null default 5 check (daily_target between 0 and 10000),
 split jsonb not null default '[{"name":"Reinvestment","share":40},{"name":"Personal income","share":30},{"name":"Business reserve","share":20},{"name":"Unallocated profit","share":10}]'::jsonb,
 daily_expenses jsonb not null default '[{"cat":"Transport","label":"Transport","amount":10},{"cat":"Food","label":"Food when out","amount":50}]'::jsonb,
 approve_over numeric(12,2) not null default 200 check (approve_over >= 0),
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());
insert into public.hq_money_settings(id) values (1);

create table public.inv_products(
 id bigint generated always as identity primary key,
 code text not null unique check (code ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$'),
 name text not null check (char_length(btrim(name)) between 2 and 120),
 price numeric(12,2) not null check (price >= 0),
 cost numeric(12,2) not null default 0 check (cost >= 0),
 low_stock int not null default 5 check (low_stock >= 0),
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now());

create table public.inv_moves(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 product_id bigint not null references public.inv_products(id),
 kind text not null check (kind in ('in','out','return','adjust')),
 seller uuid references public.profiles(id) on delete restrict,
 qty int not null check (qty <> 0),
 unit_cost numeric(12,2) check (unit_cost is null or unit_cost >= 0),
 note text not null default '' check (char_length(note) <= 500),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check ((kind in ('out','return')) = (seller is not null)),
 check (kind = 'adjust' or qty > 0));
create index inv_moves_product_idx on public.inv_moves(product_id);
create index inv_moves_seller_idx on public.inv_moves(seller) where seller is not null;

create table public.inv_counts(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 product_id bigint not null references public.inv_products(id),
 counted int not null check (counted >= 0),
 system_qty int not null,
 difference int not null,
 reason text not null default '' check (char_length(reason) <= 300),
 adjust_move_id bigint references public.inv_moves(id),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check (difference = 0 or char_length(btrim(reason)) >= 3));

create table public.money_funds(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 kind text not null check (kind in ('open','add','general')),
 amount numeric(12,2) not null check (amount >= 0),
 note text not null default '' check (char_length(note) <= 300),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check (kind = 'open' or amount > 0));

create table public.pos_customers(
 id bigint generated always as identity primary key,
 full_name text not null check (char_length(btrim(full_name)) between 2 and 120),
 phone text not null check (length(regexp_replace(phone,'\D','','g')) >= 9),
 phone_norm text generated always as (case when length(regexp_replace(phone,'\D','','g')) = 12 and regexp_replace(phone,'\D','','g') like '233%'
   then '0'||substr(regexp_replace(phone,'\D','','g'),4) else regexp_replace(phone,'\D','','g') end) stored unique,
 location text not null default '' check (char_length(location) <= 160),
 notes text not null default '' check (char_length(notes) <= 500),
 created_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now());

create table public.pos_sales(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 seller uuid references public.profiles(id) on delete restrict,      -- null = the business's own sale (from the store)
 product_id bigint not null references public.inv_products(id),
 product_name text not null,
 qty int not null check (qty > 0),
 price numeric(12,2) not null check (price >= 0),
 cost numeric(12,2) not null default 0 check (cost >= 0),
 method text not null check (method in ('cash','momo','credit')),
 customer_id bigint references public.pos_customers(id),
 due_date date,
 paid_at timestamptz,
 note text not null default '' check (char_length(note) <= 500),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check (method <> 'credit' or customer_id is not null));
create index pos_sales_day_idx on public.pos_sales(day);
create index pos_sales_seller_idx on public.pos_sales(seller);

create table public.pos_debt_payments(
 id bigint generated always as identity primary key,
 sale_id bigint not null references public.pos_sales(id),
 amount numeric(12,2) not null check (amount > 0),
 method text not null check (method in ('cash','momo')),
 day date not null default current_date,
 held_by uuid references public.profiles(id) on delete restrict,     -- null = the business received it; else the seller holds it
 note text not null default '' check (char_length(note) <= 300),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 voided_at timestamptz, voided_by uuid references public.profiles(id), void_reason text,
 check ((voided_at is null) = (void_reason is null)));
create index pos_debt_payments_sale_idx on public.pos_debt_payments(sale_id);

create table public.pos_handins(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 seller uuid not null references public.profiles(id) on delete restrict,
 amount numeric(12,2) not null check (amount > 0),
 method text not null check (method in ('cash','momo')),
 note text not null default '' check (char_length(note) <= 300),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now());

create table public.pos_savings(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 seller uuid not null references public.profiles(id) on delete restrict,
 amount numeric(12,2) not null check (amount <> 0),                     -- negative = paid out to the seller
 note text not null default '' check (char_length(note) <= 300),
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now());

create table public.exp_expenses(
 id bigint generated always as identity primary key,
 day date not null default current_date,
 category text not null check (char_length(btrim(category)) between 2 and 60),
 amount numeric(12,2) not null check (amount > 0),
 note text not null default '' check (char_length(note) <= 500),
 ownership text not null default 'business' check (ownership in ('business','seller')),
 seller uuid references public.profiles(id) on delete restrict,
 status text not null default 'approved' check (status in ('pending','approved','rejected')),
 recorded_by uuid not null references public.profiles(id),
 decided_by uuid references public.profiles(id), decided_at timestamptz, decision_note text,
 created_at timestamptz not null default now(),
 check ((ownership = 'seller') = (seller is not null)));
create index exp_expenses_day_idx on public.exp_expenses(day);

create table public.hq_money_events(
 id bigint generated always as identity primary key,
 at timestamptz not null default now(),
 actor uuid references public.profiles(id) on delete set null,
 app text not null, kind text not null, ref text not null default '', details jsonb not null default '{}'::jsonb);
create index hq_money_events_at_idx on public.hq_money_events(at desc);

alter table public.hq_money_settings enable row level security;
alter table public.inv_products enable row level security;
alter table public.inv_moves enable row level security;
alter table public.inv_counts enable row level security;
alter table public.money_funds enable row level security;
alter table public.pos_customers enable row level security;
alter table public.pos_sales enable row level security;
alter table public.pos_debt_payments enable row level security;
alter table public.pos_handins enable row level security;
alter table public.pos_savings enable row level security;
alter table public.exp_expenses enable row level security;
alter table public.hq_money_events enable row level security;
revoke all on public.hq_money_settings, public.inv_products, public.inv_moves, public.inv_counts, public.money_funds,
  public.pos_customers, public.pos_sales, public.pos_debt_payments, public.pos_handins, public.pos_savings,
  public.exp_expenses, public.hq_money_events from public, anon, authenticated;
revoke all on sequence public.inv_products_id_seq, public.inv_moves_id_seq, public.inv_counts_id_seq, public.money_funds_id_seq,
  public.pos_customers_id_seq, public.pos_sales_id_seq, public.pos_debt_payments_id_seq, public.pos_handins_id_seq,
  public.pos_savings_id_seq, public.exp_expenses_id_seq, public.hq_money_events_id_seq from public, anon, authenticated;

-- ---------- guards (kept from the Inventory app) ----------
-- A debt payment can only be against a credit sale and never more than what is still owed.
-- A payment is never deleted or changed; it can only be cancelled (voided) with a reason.
create or replace function public.pos_debt_payment_guard() returns trigger language plpgsql set search_path='' as $$
declare tot numeric; m text; paid numeric;
begin
 if tg_op = 'DELETE' then raise exception 'A payment cannot be deleted; cancel it with a reason instead.'; end if;
 if tg_op = 'UPDATE' then
  if old.voided_at is not null then raise exception 'A cancelled payment cannot be changed.'; end if;
  if new.voided_at is null or (new.sale_id,new.amount,new.method,new.day,new.held_by,new.note,new.recorded_by,new.created_at)
     is distinct from (old.sale_id,old.amount,old.method,old.day,old.held_by,old.note,old.recorded_by,old.created_at)
  then raise exception 'A payment can only be cancelled, not changed.'; end if;
  return new;
 end if;
 select qty*price, method into tot, m from public.pos_sales where id = new.sale_id for update;
 if tot is null then raise exception 'Sale not found.'; end if;
 if m <> 'credit' then raise exception 'Payments can only be recorded against a pay-later sale.'; end if;
 select coalesce(sum(amount),0) into paid from public.pos_debt_payments where sale_id = new.sale_id and voided_at is null;
 if paid + new.amount > tot + 0.004 then raise exception 'That is more than the % still owed.', to_char(tot-paid,'FM999999990.00'); end if;
 return new;
end $$;
create trigger pos_debt_payments_guard before insert or update or delete on public.pos_debt_payments for each row execute function public.pos_debt_payment_guard();

create or replace function public.hq_money_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'The money record cannot be changed.'; end $$;
create trigger hq_money_events_immutable before update or delete on public.hq_money_events for each row execute function public.hq_money_events_immutable();

-- ---------- helpers ----------
create or replace function public.sm_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'stock' then public.has_permission('inventory.manage')
  when 'stock_view' then public.has_permission('inventory.manage') or public.has_permission('inventory.view') or public.has_permission('pos.manage')
  when 'sell' then public.has_permission('pos.sell') or public.has_permission('pos.manage')
  when 'sales' then public.has_permission('pos.manage')
  when 'exp' then public.has_permission('expenses.record') or public.has_permission('expenses.approve')
  when 'exp_approve' then public.has_permission('expenses.approve')
  when 'money' then public.has_permission('finance.view')
  else false end)
$$;

create or replace function public.sm_log(app_ text, kind_ text, ref_ text, details_ jsonb) returns void language sql security definer set search_path='' as $$
 insert into public.hq_money_events(actor,app,kind,ref,details) values ((select auth.uid()),app_,kind_,coalesce(ref_,''),coalesce(details_,'{}'::jsonb))
$$;

-- Stock per product: total = in + adjust - sold (stock with sellers is still the business's); with sellers = out - return - sold by sellers.
create or replace function public.sm_stock() returns table(product_id bigint, total int, with_sellers int, store int, tracked boolean)
language sql stable security definer set search_path='' as $$
 with m as (select product_id, sum(case when kind in ('in','adjust') then qty else 0 end) inadj,
                   sum(case when kind='out' then qty when kind='return' then -qty else 0 end) gave,
                   bool_or(kind in ('in','adjust','out')) tr
              from public.inv_moves group by product_id),
      s as (select product_id, sum(qty) sold, sum(case when seller is not null then qty else 0 end) sold_by_sellers from public.pos_sales group by product_id)
 select p.id, (coalesce(m.inadj,0)-coalesce(s.sold,0))::int,
        greatest(0,coalesce(m.gave,0)-coalesce(s.sold_by_sellers,0))::int,
        greatest(0,(coalesce(m.inadj,0)-coalesce(s.sold,0))-greatest(0,coalesce(m.gave,0)-coalesce(s.sold_by_sellers,0)))::int,
        coalesce(m.tr,false)
   from public.inv_products p left join m on m.product_id=p.id left join s on s.product_id=p.id
$$;

create or replace function public.sm_holding(seller_ uuid, product_ bigint) returns int language sql stable security definer set search_path='' as $$
 select (coalesce((select sum(case when kind='out' then qty else -qty end) from public.inv_moves where seller=seller_ and product_id=product_ and kind in ('out','return')),0)
       - coalesce((select sum(qty) from public.pos_sales where seller=seller_ and product_id=product_),0))::int
$$;

-- What each seller owes the business: cash/MoMo sales + debt money they collected - hand-ins - their own expenses.
create or replace function public.sm_seller_money(seller_ uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object(
  'sold', coalesce((select sum(qty*price) from public.pos_sales where seller=seller_ and method<>'credit'),0),
  'collected', coalesce((select sum(amount) from public.pos_debt_payments where held_by=seller_ and voided_at is null),0),
  'handed_in', coalesce((select sum(amount) from public.pos_handins where seller=seller_),0),
  'expenses', coalesce((select sum(amount) from public.exp_expenses where seller=seller_ and ownership='seller' and status='approved'),0),
  'saved', coalesce((select sum(amount) from public.pos_savings where seller=seller_),0),
  'owes', coalesce((select sum(qty*price) from public.pos_sales where seller=seller_ and method<>'credit'),0)
        + coalesce((select sum(amount) from public.pos_debt_payments where held_by=seller_ and voided_at is null),0)
        - coalesce((select sum(amount) from public.pos_handins where seller=seller_),0)
        - coalesce((select sum(amount) from public.exp_expenses where seller=seller_ and ownership='seller' and status='approved'),0))
$$;

create or replace function public.sm_debt_left(sale_ bigint) returns numeric language sql stable security definer set search_path='' as $$
 select greatest(0, s.qty*s.price - coalesce((select sum(amount) from public.pos_debt_payments where sale_id=s.id and voided_at is null),0))
   from public.pos_sales s where s.id = sale_
$$;

-- ---------- everything a screen needs, limited to what the caller may see ----------
create or replace function public.sm_context(month_ text default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin();
 c_stock boolean := public.sm_can('stock'); c_sview boolean := public.sm_can('stock_view'); c_sell boolean := public.sm_can('sell');
 c_sales boolean := public.sm_can('sales'); c_exp boolean := public.sm_can('exp'); c_appr boolean := public.sm_can('exp_approve'); c_money boolean := public.sm_can('money');
 m text := coalesce(nullif(month_,''), to_char(current_date,'YYYY-MM')); f date; t date; st public.hq_money_settings; r jsonb := '{}'::jsonb;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if m !~ '^\d{4}-\d{2}$' then raise exception 'Choose a month.'; end if;
 f := to_date(m||'-01','YYYY-MM-DD'); t := (f + interval '1 month' - interval '1 day')::date;
 select * into st from public.hq_money_settings where id=1;
 r := jsonb_build_object('me', me, 'month', m, 'from', f, 'to', t, 'today', current_date,
  'can', jsonb_build_object('stock',c_stock,'stock_view',c_sview,'sell',c_sell,'sales',c_sales,'exp',c_exp,'exp_approve',c_appr,'money',c_money,'owner',adm),
  'settings', jsonb_build_object('daily_target',st.daily_target,'split',st.split,'daily_expenses',st.daily_expenses,'approve_over',st.approve_over));
 if c_sview or c_sell then
  r := r || jsonb_build_object('products', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'code',p.code,'name',p.name,'price',p.price,
        'cost',case when c_sview then p.cost end,'low_stock',p.low_stock,'active',p.active,
        'total',k.total,'with_sellers',k.with_sellers,'store',k.store,'tracked',k.tracked,
        'mine',case when c_sell then public.sm_holding(me,p.id) end) order by p.name),'[]'::jsonb)
      from public.inv_products p join public.sm_stock() k on k.product_id=p.id));
 end if;
 if c_sview or c_sales or c_exp then
  r := r || jsonb_build_object('sellers', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),
        'holding',(select coalesce(jsonb_agg(jsonb_build_object('product_id',x.id,'qty',public.sm_holding(p.id,x.id))) filter (where public.sm_holding(p.id,x.id)>0),'[]'::jsonb) from public.inv_products x),
        'money',case when c_sales or c_money then public.sm_seller_money(p.id) end,
        'sold_today',(select coalesce(sum(qty),0) from public.pos_sales where seller=p.id and day=current_date)) order by p.name),'[]'::jsonb)
      from public.profiles p where p.role in ('admin','staff') and public.has_permission_for(p.id,'pos.sell')));
 end if;
 if c_sview then
  r := r || jsonb_build_object('moves', (select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'day',v.day,'product_id',v.product_id,'kind',v.kind,'seller',v.seller,
        'seller_name',(select coalesce(nullif(name,''),email) from public.profiles where id=v.seller),'qty',v.qty,'unit_cost',v.unit_cost,'note',v.note,
        'by',(select coalesce(nullif(name,''),email) from public.profiles where id=v.recorded_by),'at',v.created_at) order by v.created_at desc),'[]'::jsonb)
      from (select * from public.inv_moves where day between f and t or kind='in' and day >= f - 60 order by created_at desc limit 300) v),
   'counts', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'day',c.day,'product_id',c.product_id,'counted',c.counted,'system_qty',c.system_qty,
        'difference',c.difference,'reason',c.reason,'by',(select coalesce(nullif(name,''),email) from public.profiles where id=c.recorded_by)) order by c.created_at desc),'[]'::jsonb)
      from (select * from public.inv_counts order by created_at desc limit 100) c));
 end if;
 if c_sell then
  r := r || jsonb_build_object('sales', (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'day',s.day,'seller',s.seller,
        'seller_name',coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=s.seller),'Business'),
        'product_id',s.product_id,'product_name',s.product_name,'qty',s.qty,'price',s.price,'cost',case when c_sales or c_money then s.cost end,'method',s.method,
        'customer_id',s.customer_id,'customer',(select full_name from public.pos_customers where id=s.customer_id),
        'due_date',s.due_date,'left',case when s.method='credit' then public.sm_debt_left(s.id) end,'note',s.note,
        'by',(select coalesce(nullif(name,''),email) from public.profiles where id=s.recorded_by),'at',s.created_at) order by s.created_at desc),'[]'::jsonb)
      from public.pos_sales s where s.day between f and t and (c_sales or s.seller=me or s.recorded_by=me)),
   'debts', (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'day',s.day,'seller',s.seller,
        'seller_name',coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=s.seller),'Business'),
        'product_name',s.product_name,'qty',s.qty,'total',s.qty*s.price,'left',public.sm_debt_left(s.id),'due_date',s.due_date,
        'customer_id',s.customer_id,'customer',c.full_name,'phone',c.phone,
        'payments',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'amount',x.amount,'method',x.method,'day',x.day,'held_by',x.held_by,
            'held_by_name',coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=x.held_by),'Business'),
            'voided',x.voided_at is not null,'void_reason',x.void_reason) order by x.created_at),'[]'::jsonb) from public.pos_debt_payments x where x.sale_id=s.id))
        order by s.due_date nulls last, s.created_at),'[]'::jsonb)
      from public.pos_sales s left join public.pos_customers c on c.id=s.customer_id
     where s.method='credit' and public.sm_debt_left(s.id) > 0.004 and (c_sales or s.seller=me or s.recorded_by=me)),
   'customers', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'full_name',c.full_name,'phone',c.phone,'location',c.location) order by c.full_name),'[]'::jsonb)
      from public.pos_customers c),
   'my_money', public.sm_seller_money(me));
 end if;
 if c_sales then
  r := r || jsonb_build_object('handins', (select coalesce(jsonb_agg(jsonb_build_object('id',h.id,'day',h.day,'seller',h.seller,
        'seller_name',(select coalesce(nullif(name,''),email) from public.profiles where id=h.seller),'amount',h.amount,'method',h.method,'note',h.note) order by h.created_at desc),'[]'::jsonb)
      from public.pos_handins h where h.day between f and t),
   'savings', (select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'day',v.day,'seller',v.seller,
        'seller_name',(select coalesce(nullif(name,''),email) from public.profiles where id=v.seller),'amount',v.amount,'note',v.note) order by v.created_at desc),'[]'::jsonb)
      from public.pos_savings v where v.day between f and t));
 end if;
 if c_exp or c_money or c_sell then
  r := r || jsonb_build_object('expenses', (select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'day',e.day,'category',e.category,'amount',e.amount,'note',e.note,
        'ownership',e.ownership,'seller',e.seller,'seller_name',(select coalesce(nullif(name,''),email) from public.profiles where id=e.seller),
        'status',e.status,'recorded_by',e.recorded_by,'by',(select coalesce(nullif(name,''),email) from public.profiles where id=e.recorded_by),
        'decided_by_name',(select coalesce(nullif(name,''),email) from public.profiles where id=e.decided_by),'decision_note',e.decision_note,
        'can_decide', e.status='pending' and c_appr and e.recorded_by is distinct from me,'at',e.created_at) order by e.created_at desc),'[]'::jsonb)
      from public.exp_expenses e where (e.day between f and t or e.status='pending') and (c_exp or c_money or e.recorded_by=me or e.seller=me)));
 end if;
 if c_money then
  r := r || jsonb_build_object('money', public.sm_money(f,t),
   'funds', (select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'day',x.day,'kind',x.kind,'amount',x.amount,'note',x.note,
        'by',(select coalesce(nullif(name,''),email) from public.profiles where id=x.recorded_by)) order by x.created_at desc),'[]'::jsonb)
      from (select * from public.money_funds order by created_at desc limit 50) x),
   'events', (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'app',e.app,'kind',e.kind,'ref',e.ref,'details',e.details,
        'actor',(select coalesce(nullif(name,''),email) from public.profiles where id=e.actor)) order by e.at desc),'[]'::jsonb)
      from (select * from public.hq_money_events order by at desc limit 60) e));
 end if;
 return r;
end $$;
create or replace function public.sm_money(f date, t date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare o public.money_funds; base numeric := 0; after_ts timestamptz := '-infinity';
 stock_cap numeric; gen_cap numeric; hand numeric; own numeric; cust numeric; bought numeric; bizexp numeric; saved numeric;
 v_rev numeric; v_cost numeric; exps numeric; profit numeric; st public.hq_money_settings; owed numeric; with_sellers numeric; stock_val numeric;
begin
 if not public.sm_can('money') then raise exception 'You cannot see the money overview.' using errcode='42501'; end if;
 select * into o from public.money_funds where kind='open' order by created_at desc limit 1;
 if found then base := o.amount; after_ts := o.created_at; end if;
 select coalesce(sum(amount) filter (where kind='add'),0), coalesce(sum(amount) filter (where kind='general'),0) into stock_cap, gen_cap from public.money_funds where created_at > after_ts;
 select coalesce(sum(amount),0) into hand from public.pos_handins where created_at > after_ts;
 select coalesce(sum(qty*price),0) into own from public.pos_sales where seller is null and method<>'credit' and created_at > after_ts;
 select coalesce(sum(amount),0) into cust from public.pos_debt_payments where held_by is null and voided_at is null and created_at > after_ts;
 select coalesce(sum(qty*coalesce(unit_cost,0)),0) into bought from public.inv_moves where kind='in' and created_at > after_ts;
 select coalesce(sum(amount),0) into bizexp from public.exp_expenses where ownership='business' and status='approved' and created_at > after_ts;
 select coalesce(sum(amount),0) into saved from public.pos_savings;
 select coalesce(sum(qty*price),0), coalesce(sum(qty*cost),0) into v_rev, v_cost from public.pos_sales where day between f and t;
 select coalesce(sum(amount),0) into exps from public.exp_expenses where status='approved' and day between f and t;
 profit := v_rev - v_cost - exps;
 select * into st from public.hq_money_settings where id=1;
 select coalesce(sum(public.sm_debt_left(id)),0) into owed from public.pos_sales where method='credit';
 select coalesce(sum(greatest(0,(public.sm_seller_money(p.id)->>'owes')::numeric)),0) into with_sellers from public.profiles p
  where exists (select 1 from public.pos_sales s where s.seller=p.id) or exists (select 1 from public.pos_handins h where h.seller=p.id);
 select coalesce(sum(greatest(0,k.total)*p.cost),0) into stock_val from public.inv_products p join public.sm_stock() k on k.product_id=p.id;
 return jsonb_build_object('started', o.id is not null, 'started_at', o.created_at, 'start_amount', base,
  'stock_money', base+stock_cap+hand+own+cust-bought, 'general_money', gen_cap-bizexp+saved, 'cash_in_hand', base+stock_cap+hand+own+cust-bought+gen_cap-bizexp+saved,
  'parts', jsonb_build_object('stock_capital',stock_cap,'general_capital',gen_cap,'handed_in',hand,'own_sales',own,'debts_received',cust,'stock_bought',bought,'business_expenses',bizexp,'savings_held',saved),
  'revenue', v_rev, 'cost', v_cost, 'gross', v_rev-v_cost, 'expenses', exps, 'profit', profit,
  'split', (select coalesce(jsonb_agg(jsonb_build_object('name',x->>'name','share',(x->>'share')::numeric,'amount',round(profit*(x->>'share')::numeric/100,2))),'[]'::jsonb) from jsonb_array_elements(st.split) x),
  'customers_owe', owed, 'with_sellers', with_sellers, 'to_collect', owed+with_sellers, 'stock_value', stock_val);
end $$;
create or replace function public.exp_add(category_ text, amount_ numeric, note_ text default '', ownership_ text default 'business', seller_ uuid default null, day_ date default null)
returns bigint language plpgsql security definer set search_path='' as $$
declare rid bigint; lim numeric; st text; who text;
begin
 if not public.sm_can('exp') and not public.sm_can('sell') then raise exception 'You cannot record expenses.' using errcode='42501'; end if;
 if amount_ is null or amount_ <= 0 then raise exception 'Enter how much.'; end if;
 if coalesce(day_,current_date) > current_date then raise exception 'The date cannot be in the future.'; end if;
 if ownership_ not in ('business','seller') then raise exception 'Choose whose expense it is.'; end if;
 if not public.sm_can('exp') then ownership_ := 'seller'; seller_ := auth.uid(); end if;   -- a seller records only their own
 if ownership_ = 'seller' then
  if seller_ is null or not public.has_permission_for(seller_,'pos.sell') then raise exception 'Choose the seller.'; end if;
 else seller_ := null; end if;
 select approve_over into lim from public.hq_money_settings where id=1;
 st := case when amount_ > lim or not public.sm_can('exp') then 'pending' else 'approved' end;
 insert into public.exp_expenses(day,category,amount,note,ownership,seller,status,recorded_by)
  values (coalesce(day_,current_date),btrim(category_),amount_,coalesce(btrim(note_),''),ownership_,seller_,st,auth.uid()) returning id into rid;
 perform public.sm_log('Expenses','expense_'||st,rid::text,jsonb_build_object('category',category_,'amount',amount_,'ownership',ownership_));
 if st = 'pending' then
  who := coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=auth.uid()),'A team member');
  perform public.nc_notify(x.id,'Expense to approve: GH₵'||to_char(amount_,'FM999999990.00'),who||' · '||btrim(category_)||coalesce(' · '||nullif(btrim(note_),''),''),'Expenses','expenses','high')
   from public.profiles x where x.role in ('admin','staff') and x.id <> auth.uid() and (x.role='admin' or public.has_permission_for(x.id,'expenses.approve'));
 end if;
 return rid;
end $$;

create or replace function public.exp_decide(expense_ bigint, decision_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare e public.exp_expenses;
begin
 if not public.sm_can('exp_approve') then raise exception 'You cannot approve expenses.' using errcode='42501'; end if;
 if decision_ not in ('approved','rejected') then raise exception 'Approve or reject.'; end if;
 select * into e from public.exp_expenses where id=expense_ for update; if not found then raise exception 'Expense not found.'; end if;
 if e.status <> 'pending' then raise exception 'This expense is already decided.'; end if;
 if e.recorded_by = auth.uid() then raise exception 'Someone else must decide an expense you recorded.'; end if;
 if decision_='rejected' and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is rejected.'; end if;
 update public.exp_expenses set status=decision_, decided_by=auth.uid(), decided_at=now(), decision_note=nullif(btrim(coalesce(note_,'')),'') where id=e.id;
 perform public.sm_log('Expenses','expense_'||decision_,e.id::text,jsonb_build_object('amount',e.amount,'note',note_));
 perform public.nc_notify(e.recorded_by,'Expense '||decision_||': GH₵'||to_char(e.amount,'FM999999990.00'),e.category||coalesce(' · '||nullif(btrim(note_),''),''),'Expenses','expenses','normal');
 return e.id;
end $$;
alter table public.inv_moves add column if not exists source text;
