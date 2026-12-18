-- Wave C, release 3: App 27 Manufacturing and App 28 Shop Floor (owner approved the spec with the recommended choices,
-- 18 Dec 2026): materials are Inventory items marked "material" (not in Point of Sale), counted in small whole units
-- (ml, g, pieces); someone other than the worker confirms the output before it goes into stock.
--  * Recipes: what one batch uses and how many it makes. Production orders (MO-0001…) for N batches, given to a worker.
--  * Shop Floor: the worker starts, pauses and finishes, entering how many came out good and how many were wasted.
--  * Confirm: a confirmer (not the worker) checks the count; then the materials leave the store and the good items
--    enter it at their true cost (materials used ÷ good items). Nothing moves before that.
--  * Money: production stock-ins are marked source='production' and the Money summary skips them, because the
--    materials were already counted when bought. Three live functions change by one line each (sm_money, sm_context,
--    pos_sale_add); each is the exact live definition with only that line changed.
--  * Keys production.manage (existing; recipes, orders) and production.confirm (new, sensitive: puts goods into stock).
--    A worker needs no key to work on an order given to them.

-- production.manage already exists for App 27 (no grants yet) and is reused; only the confirm key is new.
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('production.confirm','Confirm production output into stock',27,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

alter table public.inv_products add column kind text not null default 'product' check (kind in ('product','material'));
alter table public.inv_products add column unit text not null default 'pcs' check (unit in ('pcs','ml','g','cm'));
alter table public.inv_moves add column source text check (source is null or source = 'production');

create table public.hq_mf_recipes(
 id bigint generated always as identity primary key,
 product_id bigint not null references public.inv_products(id) on delete restrict,
 output_qty int not null check (output_qty between 1 and 100000),
 note text not null default '' check (char_length(note) <= 1000),
 active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index hq_mf_recipes_one_active on public.hq_mf_recipes(product_id) where active;

create table public.hq_mf_recipe_lines(
 id bigint generated always as identity primary key,
 recipe_id bigint not null references public.hq_mf_recipes(id) on delete cascade,
 material_id bigint not null references public.inv_products(id) on delete restrict,
 qty int not null check (qty between 1 and 10000000),
 unique (recipe_id, material_id));

create sequence public.hq_mf_ref_seq;
create table public.hq_mf_orders(
 id bigint generated always as identity primary key,
 ref text not null unique default ('MO-' || lpad(nextval('public.hq_mf_ref_seq')::text, 4, '0')),
 recipe_id bigint not null references public.hq_mf_recipes(id) on delete restrict,
 product_id bigint not null references public.inv_products(id) on delete restrict,
 batches int not null check (batches between 1 and 1000),
 planned_qty int not null check (planned_qty > 0),
 due_on date,
 assigned_to uuid not null references public.profiles(id),
 status text not null default 'planned' check (status in ('planned','in_progress','finished','done','cancelled')),
 paused boolean not null default false,
 note text not null default '' check (char_length(note) <= 1000),
 good_qty int check (good_qty >= 0), waste_qty int check (waste_qty >= 0),
 finish_note text not null default '' check (char_length(finish_note) <= 1000),
 started_at timestamptz, finished_by uuid references public.profiles(id), finished_at timestamptz,
 confirmed_by uuid references public.profiles(id), confirmed_at timestamptz,
 unit_cost numeric(12,4), material_cost numeric(14,2),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index hq_mf_orders_status_idx on public.hq_mf_orders(status, due_on);
create index hq_mf_orders_assigned_idx on public.hq_mf_orders(assigned_to, status);

create table public.hq_mf_order_lines(
 id bigint generated always as identity primary key,
 order_id bigint not null references public.hq_mf_orders(id) on delete cascade,
 material_id bigint not null references public.inv_products(id) on delete restrict,
 qty int not null check (qty > 0),
 unit_cost numeric(12,2));

create table public.hq_mf_sessions(
 id bigint generated always as identity primary key,
 order_id bigint not null references public.hq_mf_orders(id) on delete cascade,
 worker uuid not null references public.profiles(id),
 started_at timestamptz not null default now(), ended_at timestamptz);

create table public.hq_mf_events(
 id bigint generated always as identity primary key,
 order_id bigint references public.hq_mf_orders(id) on delete set null,
 recipe_id bigint references public.hq_mf_recipes(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_mf_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Production history cannot be changed.'; end $$;
create trigger hq_mf_events_immutable before update or delete on public.hq_mf_events for each row execute function public.hq_mf_immutable();

create or replace function public.hq_mf_order_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Production orders are kept; cancel instead.'; end if;
 if old.status in ('done','cancelled') then raise exception 'A finished production order cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_mf_order_guard before update or delete on public.hq_mf_orders for each row execute function public.hq_mf_order_guard();

alter table public.hq_mf_recipes enable row level security;
alter table public.hq_mf_recipe_lines enable row level security;
alter table public.hq_mf_orders enable row level security;
alter table public.hq_mf_order_lines enable row level security;
alter table public.hq_mf_sessions enable row level security;
alter table public.hq_mf_events enable row level security;
revoke all on public.hq_mf_recipes, public.hq_mf_recipe_lines, public.hq_mf_orders, public.hq_mf_order_lines, public.hq_mf_sessions, public.hq_mf_events from public, anon, authenticated;
revoke all on sequence public.hq_mf_ref_seq, public.hq_mf_recipes_id_seq, public.hq_mf_recipe_lines_id_seq, public.hq_mf_orders_id_seq, public.hq_mf_order_lines_id_seq, public.hq_mf_sessions_id_seq, public.hq_mf_events_id_seq from public, anon, authenticated;

create or replace function public.mf_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('production.manage') or public.has_permission('production.confirm') or public.has_permission('inventory.manage')
  when 'manage' then public.has_permission('production.manage')
  when 'confirm' then public.has_permission('production.confirm') else false end)
$$;

create or replace function public.mf_minutes(order_ bigint) returns int language sql stable security definer set search_path='' as $$
 select coalesce(round(sum(extract(epoch from (coalesce(ended_at, now()) - started_at)))/60)::int,0) from public.hq_mf_sessions where order_id=order_
$$;

-- Add a new material, or change one: materials are Inventory items that are not sold.
create or replace function public.mf_material_save(id_ bigint, code_ text, name_ text, unit_ text, cost_ numeric, low_stock_ int, active_ boolean)
returns bigint language plpgsql security definer set search_path='' as $$
declare pid bigint; me uuid := auth.uid();
begin
 if not (public.mf_can('manage') or public.sm_can('stock')) then raise exception 'You cannot manage materials.' using errcode='42501'; end if;
 if coalesce(unit_,'') not in ('pcs','ml','g','cm') then raise exception 'Choose the unit: pieces, ml, g or cm.'; end if;
 if cost_ is null or cost_ < 0 then raise exception 'Enter the cost per unit (0 if not known yet).'; end if;
 if low_stock_ is null or low_stock_ < 0 then raise exception 'Enter when to warn about low stock.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 120 then raise exception 'Enter the material''s name.'; end if;
 if id_ is null then
  if coalesce(code_,'') !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$' then raise exception 'The code can use letters, digits, dots, dashes and underscores.'; end if;
  if exists (select 1 from public.inv_products where lower(code)=lower(code_)) then raise exception 'Another item already has this code.'; end if;
  insert into public.inv_products(code,name,price,cost,low_stock,active,created_by,kind,unit)
   values (upper(code_),btrim(name_),0,round(cost_,2),low_stock_,true,me,'material',unit_) returning id into pid;
 else
  update public.inv_products set name=btrim(name_), unit=unit_, cost=round(cost_,2), low_stock=low_stock_, active=coalesce(active_,true) where id=id_ and kind='material' returning id into pid;
  if pid is null then raise exception 'Material not found.'; end if;
 end if;
 perform public.sm_log('Inventory','material_saved',upper(coalesce(code_,(select code from public.inv_products where id=pid))),jsonb_build_object('unit',unit_,'cost',cost_));
 return pid;
end $$;

-- Mark an existing Inventory item as a material (only if it was never sold).
create or replace function public.mf_mark_material(product_ bigint, unit_ text) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not (public.mf_can('manage') or public.sm_can('stock')) then raise exception 'You cannot manage materials.' using errcode='42501'; end if;
 if coalesce(unit_,'') not in ('pcs','ml','g','cm') then raise exception 'Choose the unit: pieces, ml, g or cm.'; end if;
 if exists (select 1 from public.pos_sales where product_id=product_) then raise exception 'This item has been sold, so it stays a product. Add the material as a new item.'; end if;
 if exists (select 1 from public.hq_mf_recipes where product_id=product_ and active) then raise exception 'This item has a recipe, so it is a product.'; end if;
 update public.inv_products set kind='material', unit=unit_ where id=product_;
 if not found then raise exception 'Item not found.'; end if;
 return product_;
end $$;

-- Create or replace the recipe for a product: lines_ = [{material_id, qty}] for one batch.
create or replace function public.mf_recipe_save(product_ bigint, output_qty_ int, note_ text, lines_ jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare rid bigint; l jsonb; n int := 0; me uuid := auth.uid();
begin
 if not public.mf_can('manage') then raise exception 'You cannot change recipes.' using errcode='42501'; end if;
 if not exists (select 1 from public.inv_products where id=product_ and kind='product' and active) then raise exception 'Choose a product that is sold.'; end if;
 if output_qty_ is null or output_qty_ not between 1 and 100000 then raise exception 'Say how many one batch makes.'; end if;
 if jsonb_typeof(lines_) <> 'array' or jsonb_array_length(lines_) not between 1 and 30 then raise exception 'Add between 1 and 30 materials.'; end if;
 for l in select * from jsonb_array_elements(lines_) loop
  if not exists (select 1 from public.inv_products where id=(l->>'material_id')::bigint and kind='material' and active) then raise exception 'Each line needs a material in use.'; end if;
  if coalesce((l->>'qty')::numeric,0) <= 0 or (l->>'qty')::numeric <> trunc((l->>'qty')::numeric) then raise exception 'Each material needs a whole quantity above zero.'; end if;
 end loop;
 if (select count(distinct x->>'material_id') from jsonb_array_elements(lines_) x) <> jsonb_array_length(lines_) then raise exception 'Each material once per recipe.'; end if;
 update public.hq_mf_recipes set active=false, updated_at=now() where product_id=product_ and active;
 insert into public.hq_mf_recipes(product_id,output_qty,note,created_by) values (product_,output_qty_,coalesce(btrim(note_),''),me) returning id into rid;
 for l in select * from jsonb_array_elements(lines_) loop
  insert into public.hq_mf_recipe_lines(recipe_id,material_id,qty) values (rid,(l->>'material_id')::bigint,(l->>'qty')::int); n := n + 1;
 end loop;
 insert into public.hq_mf_events(recipe_id,event_type,detail,actor) values (rid,'recipe_saved',jsonb_build_object('product_id',product_,'output',output_qty_,'lines',n),me);
 return rid;
end $$;

-- Plan a production order (or change a planned one). Material needs are fixed from the recipe at this point.
create or replace function public.mf_order_save(order_ bigint, recipe_ bigint, batches_ int, due_on_ date, assigned_to_ uuid, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_mf_recipes; o public.hq_mf_orders; oid bigint; me uuid := auth.uid();
begin
 if not public.mf_can('manage') then raise exception 'You cannot plan production.' using errcode='42501'; end if;
 select * into r from public.hq_mf_recipes where id=recipe_ and active; if not found then raise exception 'Choose a current recipe.'; end if;
 if batches_ is null or batches_ not between 1 and 1000 then raise exception 'Make 1 to 1000 batches.'; end if;
 if assigned_to_ is null or not (public.is_active_staff_profile(assigned_to_) or exists (select 1 from public.profiles where id=assigned_to_ and role='admin')) then raise exception 'Choose an active staff member to make it.'; end if;
 if order_ is null then
  insert into public.hq_mf_orders(recipe_id,product_id,batches,planned_qty,due_on,assigned_to,note,created_by)
   values (r.id,r.product_id,batches_,r.output_qty*batches_,due_on_,assigned_to_,coalesce(btrim(note_),''),me) returning id into oid;
 else
  select * into o from public.hq_mf_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
  if o.status <> 'planned' then raise exception 'Only a planned order can be changed.'; end if;
  update public.hq_mf_orders set recipe_id=r.id, product_id=r.product_id, batches=batches_, planned_qty=r.output_qty*batches_, due_on=due_on_, assigned_to=assigned_to_, note=coalesce(btrim(note_),''), updated_at=now() where id=o.id;
  delete from public.hq_mf_order_lines where order_id=o.id; oid := o.id;
 end if;
 insert into public.hq_mf_order_lines(order_id,material_id,qty) select oid, material_id, qty*batches_ from public.hq_mf_recipe_lines where recipe_id=r.id;
 perform public.nc_notify(assigned_to_,'Production: make '||(r.output_qty*batches_)||' × '||(select name from public.inv_products where id=r.product_id),
   coalesce('Due '||to_char(due_on_,'DD Mon'),'No due date'),'Shop Floor','shopfloor','normal');
 insert into public.hq_mf_events(order_id,event_type,detail,actor) values (oid,case when order_ is null then 'planned' else 'changed' end,jsonb_build_object('batches',batches_,'to',assigned_to_),me);
 return oid;
end $$;

-- Shop floor: start, pause, resume, finish (with the count); a manager can also cancel.
create or replace function public.mf_act(order_ bigint, act_ text, good_ int default null, waste_ int default null, note_ text default '') returns text language plpgsql security definer set search_path='' as $$
declare o public.hq_mf_orders; me uuid := auth.uid(); mine boolean; pname text;
begin
 select * into o from public.hq_mf_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 mine := public.is_staff() and coalesce(o.assigned_to = me, false);
 if not (mine or public.mf_can('manage')) then raise exception 'Only the person making this or a production manager can change it.' using errcode='42501'; end if;
 pname := (select name from public.inv_products where id=o.product_id);
 if act_ = 'start' then
  if o.status <> 'planned' then raise exception 'This order has already started.'; end if;
  update public.hq_mf_orders set status='in_progress', paused=false, started_at=now(), updated_at=now() where id=o.id;
  insert into public.hq_mf_sessions(order_id,worker) values (o.id,me);
 elsif act_ = 'pause' then
  if o.status <> 'in_progress' or o.paused then raise exception 'Only work in progress can be paused.'; end if;
  update public.hq_mf_sessions set ended_at=now() where order_id=o.id and ended_at is null;
  update public.hq_mf_orders set paused=true, updated_at=now() where id=o.id;
 elsif act_ = 'resume' then
  if o.status <> 'in_progress' or not o.paused then raise exception 'Only paused work can be resumed.'; end if;
  update public.hq_mf_orders set paused=false, updated_at=now() where id=o.id;
  insert into public.hq_mf_sessions(order_id,worker) values (o.id,me);
 elsif act_ = 'finish' then
  if o.status <> 'in_progress' then raise exception 'Start the order before finishing it.'; end if;
  if good_ is null or good_ < 0 or waste_ is null or waste_ < 0 then raise exception 'Enter how many came out good and how many were wasted (0 if none).'; end if;
  if good_ + waste_ = 0 then raise exception 'Enter what came out.'; end if;
  if good_ + waste_ > o.planned_qty * 2 then raise exception 'That is more than twice the planned %. Check the count.', o.planned_qty; end if;
  update public.hq_mf_sessions set ended_at=now() where order_id=o.id and ended_at is null;
  update public.hq_mf_orders set status='finished', paused=false, good_qty=good_, waste_qty=waste_, finish_note=left(coalesce(btrim(note_),''),1000), finished_by=me, finished_at=now(), updated_at=now() where id=o.id;
  perform public.nc_notify(x.id,'Confirm production: '||o.ref||' · '||good_||' × '||pname,'Check the count, then put it into stock.','Manufacturing','manufacturing','normal')
   from public.profiles x where x.id <> me and x.id <> o.assigned_to and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'production.confirm')));
 elsif act_ = 'cancel' then
  if not public.mf_can('manage') then raise exception 'Only a production manager can cancel an order.' using errcode='42501'; end if;
  if o.status not in ('planned','in_progress','finished') then raise exception 'This order is closed.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
  update public.hq_mf_sessions set ended_at=now() where order_id=o.id and ended_at is null;
  update public.hq_mf_orders set status='cancelled', finish_note=left('Cancelled: '||btrim(note_),1000), updated_at=now() where id=o.id;
  perform public.nc_notify(o.assigned_to,'Production cancelled: '||o.ref,btrim(note_),'Shop Floor','shopfloor','normal');
 else raise exception 'Unknown action.'; end if;
 insert into public.hq_mf_events(order_id,event_type,detail,actor) values (o.id,act_,jsonb_build_object('good',good_,'waste',waste_,'note',left(coalesce(note_,''),300)),me);
 return (select status from public.hq_mf_orders where id=o.id);
end $$;

-- Confirm the output (someone other than the worker): materials leave the store, good items enter it at true cost.
-- Or send it back to the worker with a reason.
create or replace function public.mf_confirm(order_ bigint, accept_ boolean, note_ text default '') returns text language plpgsql security definer set search_path='' as $$
declare o public.hq_mf_orders; me uuid := auth.uid(); l record; short text; total numeric := 0; uc numeric; pname text;
begin
 if not public.mf_can('confirm') then raise exception 'You cannot confirm production.' using errcode='42501'; end if;
 select * into o from public.hq_mf_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 if o.status <> 'finished' then raise exception 'Only finished production can be confirmed.'; end if;
 if me = o.assigned_to or me = o.finished_by then raise exception 'Someone other than the person who made it must confirm it.'; end if;
 pname := (select name from public.inv_products where id=o.product_id);
 if not coalesce(accept_,false) then
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what to check again.'; end if;
  update public.hq_mf_orders set status='in_progress', paused=true, finished_at=null, updated_at=now() where id=o.id;
  perform public.nc_notify(o.assigned_to,'Production sent back: '||o.ref,btrim(note_),'Shop Floor','shopfloor','normal');
  insert into public.hq_mf_events(order_id,event_type,detail,actor) values (o.id,'sent_back',jsonb_build_object('note',left(btrim(note_),300)),me);
  return 'in_progress';
 end if;
 select string_agg(m.name||' (need '||ol.qty||' '||m.unit||', have '||greatest(k.store,0)||')', '; ') into short
  from public.hq_mf_order_lines ol join public.inv_products m on m.id=ol.material_id join public.sm_stock() k on k.product_id=ol.material_id
  where ol.order_id=o.id and ol.qty > k.store;
 if short is not null then raise exception 'Not enough in the store: %. Record the stock in first.', short; end if;
 for l in select ol.id, ol.material_id, ol.qty, m.cost, m.code from public.hq_mf_order_lines ol join public.inv_products m on m.id=ol.material_id where ol.order_id=o.id loop
  insert into public.inv_moves(day,product_id,kind,qty,note,recorded_by,source) values (current_date,l.material_id,'adjust',-l.qty,left('Used in '||o.ref,500),me,'production');
  update public.hq_mf_order_lines set unit_cost=l.cost where id=l.id;
  total := total + l.qty*l.cost;
 end loop;
 if o.good_qty > 0 then
  uc := round(total / o.good_qty, 4);
  insert into public.inv_moves(day,product_id,kind,qty,unit_cost,note,recorded_by,source) values (current_date,o.product_id,'in',o.good_qty,round(uc,2),left('Made in '||o.ref,500),me,'production');
  update public.inv_products set cost=round(uc,2) where id=o.product_id;
 end if;
 update public.hq_mf_orders set status='done', confirmed_by=me, confirmed_at=now(), unit_cost=uc, material_cost=round(total,2), updated_at=now() where id=o.id;
 perform public.sm_log('Manufacturing','production_confirmed',o.ref,jsonb_build_object('good',o.good_qty,'waste',o.waste_qty,'material_cost',round(total,2),'unit_cost',round(uc,2)));
 perform public.nc_notify(o.created_by,'Production in stock: '||o.ref||' · '||o.good_qty||' × '||pname,'Cost GH₵'||to_char(coalesce(uc,0),'FM999G990.00')||' each','Manufacturing','manufacturing','normal');
 insert into public.hq_mf_events(order_id,event_type,detail,actor) values (o.id,'confirmed',jsonb_build_object('material_cost',round(total,2),'unit_cost',uc),me);
 return 'done';
end $$;

create or replace function public.mf_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.mf_can('view'); m boolean := public.mf_can('manage'); c boolean := public.mf_can('confirm');
begin
 if me is null or not public.is_staff() then raise exception 'Only staff can open production.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'can_view',v,'can_manage',m,'can_confirm',c,'can_buy',public.pu_can('manage'),
  'materials',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'code',p.code,'name',p.name,'unit',p.unit,'cost',p.cost,'low_stock',p.low_stock,'active',p.active,'supplier_id',p.supplier_id,
      'store',k.store) order by p.name),'[]'::jsonb) from public.inv_products p join public.sm_stock() k on k.product_id=p.id where p.kind='material') else '[]'::jsonb end,
  'products',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'code',p.code,'name',p.name,'cost',p.cost,'price',p.price,
      'sold',exists(select 1 from public.pos_sales s where s.product_id=p.id)) order by p.name),'[]'::jsonb) from public.inv_products p where p.kind='product' and p.active) else '[]'::jsonb end,
  'recipes',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'product_id',r.product_id,'product',(select name from public.inv_products where id=r.product_id),'output_qty',r.output_qty,'note',r.note,
      'lines',(select coalesce(jsonb_agg(jsonb_build_object('material_id',l.material_id,'material',p.name,'unit',p.unit,'qty',l.qty,'cost',p.cost) order by p.name),'[]'::jsonb) from public.hq_mf_recipe_lines l join public.inv_products p on p.id=l.material_id where l.recipe_id=r.id),
      'batch_cost',(select coalesce(sum(l.qty*p.cost),0) from public.hq_mf_recipe_lines l join public.inv_products p on p.id=l.material_id where l.recipe_id=r.id)) order by 2),'[]'::jsonb) from public.hq_mf_recipes r where r.active) else '[]'::jsonb end,
  'orders',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'ref',o.ref,'recipe_id',o.recipe_id,'product_id',o.product_id,'product',(select name from public.inv_products where id=o.product_id),
      'batches',o.batches,'planned_qty',o.planned_qty,'due_on',o.due_on,'status',o.status,'paused',o.paused,'note',o.note,'good_qty',o.good_qty,'waste_qty',o.waste_qty,'finish_note',o.finish_note,
      'assigned_to',o.assigned_to,'worker',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.assigned_to),'mine',o.assigned_to=me,
      'finished_at',o.finished_at,'confirmed_at',o.confirmed_at,'confirmer',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.confirmed_by),
      'unit_cost',o.unit_cost,'material_cost',o.material_cost,'minutes',public.mf_minutes(o.id),'created_at',o.created_at,
      'can_confirm',o.status='finished' and c and me <> o.assigned_to and me is distinct from o.finished_by,
      'late',o.status in ('planned','in_progress') and o.due_on < current_date,
      'lines',(select coalesce(jsonb_agg(jsonb_build_object('material_id',ol.material_id,'material',p.name,'unit',p.unit,'qty',ol.qty,'store',k.store,'short',greatest(ol.qty-k.store,0)) order by p.name),'[]'::jsonb)
         from public.hq_mf_order_lines ol join public.inv_products p on p.id=ol.material_id join public.sm_stock() k on k.product_id=ol.material_id where ol.order_id=o.id))
      order by o.created_at desc),'[]'::jsonb)
     from (select * from public.hq_mf_orders x where v or x.assigned_to=me order by x.created_at desc limit 200) o),
  'staff',case when m then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.profiles p where p.role='admin' or public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'suppliers',case when public.pu_can('manage') then (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name) order by s.name),'[]'::jsonb) from public.hq_suppliers s where s.active) else '[]'::jsonb end,
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'order',(select ref from public.hq_mf_orders where id=e.order_id),
      'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_mf_events order by created_at desc limit 30) e) else '[]'::jsonb end);
end $$;

create or replace function public.ny_manufacturing() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.mf_can('confirm') then
   coalesce((select jsonb_agg(jsonb_build_object('app','Manufacturing','kind','decide','title','Confirm production: '||o.ref||' · '||o.good_qty||' × '||(select name from public.inv_products where id=o.product_id),
     'meta',o.waste_qty||' wasted · by '||coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.finished_by),''),'since',o.finished_at,'link','manufacturing'))
   from public.hq_mf_orders o where o.status='finished' and o.assigned_to <> (select auth.uid()) and o.finished_by is distinct from (select auth.uid())),'[]'::jsonb) else '[]'::jsonb end
 || case when public.mf_can('manage') then
   coalesce((select jsonb_agg(jsonb_build_object('app','Manufacturing','kind','check','title','Production late: '||o.ref||' · '||(select name from public.inv_products where id=o.product_id),
     'meta','Due '||to_char(o.due_on,'DD Mon'),'since',o.due_on,'link','manufacturing'))
   from public.hq_mf_orders o where o.status in ('planned','in_progress') and o.due_on < current_date),'[]'::jsonb) else '[]'::jsonb end
 || coalesce((select jsonb_agg(jsonb_build_object('app','Shop Floor','kind','do','title',case when o.status='planned' then 'Make: ' else 'Finish: ' end||o.planned_qty||' × '||(select name from public.inv_products where id=o.product_id),
     'meta',o.ref||coalesce(' · due '||to_char(o.due_on,'DD Mon'),''),'since',coalesce(o.started_at,o.created_at),'link','shopfloor'))
   from public.hq_mf_orders o where o.status in ('planned','in_progress') and o.assigned_to=(select auth.uid())),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_manufacturing',27);

-- ===================================================================== live functions changed by one line each
CREATE OR REPLACE FUNCTION public.sm_money(f date, t date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 select coalesce(sum(qty*coalesce(unit_cost,0)),0) into bought from public.inv_moves where kind='in' and source is null and created_at > after_ts;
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
end $function$;

CREATE OR REPLACE FUNCTION public.sm_context(month_ text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
        'cost',case when c_sview then p.cost end,'low_stock',p.low_stock,'active',p.active,'kind',p.kind,'unit',p.unit,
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
end $function$;

CREATE OR REPLACE FUNCTION public.pos_sale_add(product_ bigint, qty_ integer, price_ numeric, method_ text, seller_ uuid DEFAULT NULL::uuid, customer_ bigint DEFAULT NULL::bigint, due_date_ date DEFAULT NULL::date, note_ text DEFAULT ''::text, day_ date DEFAULT NULL::date)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare rid bigint; p public.inv_products; k record; held int; mgr boolean := public.sm_can('sales');
begin
 if not public.sm_can('sell') then raise exception 'You cannot record sales.' using errcode='42501'; end if;
 select * into p from public.inv_products where id=product_ and active; if not found then raise exception 'Choose a product.'; end if;
 if p.kind = 'material' then raise exception 'This is a production material; it is not sold.'; end if;
 if coalesce(qty_,0) <= 0 then raise exception 'Enter how many were sold.'; end if;
 if price_ is null or price_ < 0 then raise exception 'Enter the price.'; end if;
 if method_ not in ('cash','momo','credit') then raise exception 'Choose cash, MoMo or pay later.'; end if;
 if coalesce(day_,current_date) > current_date then raise exception 'The date cannot be in the future.'; end if;
 if not mgr then seller_ := auth.uid(); end if;                                -- a seller records only their own sales
 if seller_ is not null and not public.has_permission_for(seller_,'pos.sell') then raise exception 'Choose a seller who has Point of Sale access.'; end if;
 if seller_ is not null then
  held := public.sm_holding(seller_,product_);
  if qty_ > held then raise exception 'Only % of this product is with this seller. Ask for stock to be given first.', held; end if;
 else
  select * into k from public.sm_stock() s where s.product_id=product_;
  if k.tracked and qty_ > k.store then raise exception 'Only % in the store.', k.store; end if;
 end if;
 if method_='credit' then
  if customer_ is null then raise exception 'A pay-later sale needs the customer.'; end if;
  if due_date_ is null then due_date_ := current_date + 7; end if;
 end if;
 if customer_ is not null and not exists (select 1 from public.pos_customers where id=customer_) then raise exception 'Customer not found.'; end if;
 insert into public.pos_sales(day,seller,product_id,product_name,qty,price,cost,method,customer_id,due_date,note,recorded_by)
  values (coalesce(day_,current_date),seller_,product_,p.name,qty_,price_,p.cost,method_,customer_,case when method_='credit' then due_date_ end,coalesce(btrim(note_),''),auth.uid()) returning id into rid;
 perform public.sm_log('Point of Sale','sale',rid::text,jsonb_build_object('product',p.code,'qty',qty_,'price',price_,'method',method_,'seller',seller_));
 return rid;
end $function$;

revoke all on function public.hq_mf_immutable(), public.hq_mf_order_guard(), public.mf_can(text), public.mf_minutes(bigint), public.ny_manufacturing() from public, anon, authenticated;
revoke all on function public.mf_material_save(bigint,text,text,text,numeric,int,boolean), public.mf_mark_material(bigint,text), public.mf_recipe_save(bigint,int,text,jsonb),
  public.mf_order_save(bigint,bigint,int,date,uuid,text), public.mf_act(bigint,text,int,int,text), public.mf_confirm(bigint,boolean,text), public.mf_context() from public, anon;
grant execute on function public.mf_material_save(bigint,text,text,text,numeric,int,boolean), public.mf_mark_material(bigint,text), public.mf_recipe_save(bigint,int,text,jsonb),
  public.mf_order_save(bigint,bigint,int,date,uuid,text), public.mf_act(bigint,text,int,int,text), public.mf_confirm(bigint,boolean,text), public.mf_context() to authenticated;
