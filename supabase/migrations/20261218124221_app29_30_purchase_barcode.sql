-- Wave C, release 1: App 29 Purchase and App 30 Barcode (owner approved the Wave C spec, 18 Dec 2026; big-purchase
-- limit GH₵5,000).
--  * 29: suppliers and purchase orders: draft → submitted → approved → received (in part or in full) → paid.
--    Someone other than the buyer approves; orders above the owner's limit wait for the owner. Received stock goes
--    straight into Inventory at the cost paid (Money already counts stock bought when it comes in). HQ never sends
--    money: the order is marked paid after paying the supplier; only lines that are not stock (transport, services)
--    become a business expense, so nothing is counted twice. Purchase lists low stock (Inventory already puts it in
--    Needs you) with "order from the usual supplier".
--  * 30: products get a barcode (the maker's code on the pack, or their own product code). Scanning with the phone
--    camera finds the product, its stock and price; the screen then opens the existing sale, stock-in and count forms.
--    Barcode has no permission of its own: what a person can do after a scan follows the app they open.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('purchase.manage','Buy from suppliers: suppliers, purchase orders, receiving and paying',29,'normal'),
 ('purchase.approve','Approve purchase orders',29,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ======================================================================= App 30 (product barcodes)
alter table public.inv_products add column barcode text check (barcode is null or barcode ~ '^[A-Za-z0-9._-]{3,64}$');
create unique index inv_products_barcode_idx on public.inv_products(barcode) where barcode is not null;

-- ======================================================================= App 29
create table public.hq_purchase_settings(
 id smallint primary key default 1 check (id = 1),
 owner_above numeric(14,2) not null default 5000 check (owner_above >= 0),
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());
insert into public.hq_purchase_settings(id) values (1);

create table public.hq_suppliers(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 2 and 120),
 phone text not null default '' check (char_length(phone) <= 40),
 email text not null default '' check (char_length(email) <= 200),
 pay_to text not null default '' check (char_length(pay_to) <= 120),
 supplies text not null default '' check (char_length(supplies) <= 300),
 notes text not null default '' check (char_length(notes) <= 1000),
 active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index hq_suppliers_name_idx on public.hq_suppliers(lower(btrim(name)));

alter table public.inv_products add column supplier_id bigint references public.hq_suppliers(id) on delete set null;

create sequence public.hq_po_ref_seq;
create table public.hq_purchase_orders(
 id bigint generated always as identity primary key,
 ref text not null unique default ('PO-' || lpad(nextval('public.hq_po_ref_seq')::text, 4, '0')),
 supplier_id bigint not null references public.hq_suppliers(id) on delete restrict,
 status text not null default 'draft' check (status in ('draft','submitted','approved','received','paid','cancelled')),
 expected_on date,
 note text not null default '' check (char_length(note) <= 1000),
 created_by uuid not null references public.profiles(id),
 submitted_by uuid references public.profiles(id), submitted_at timestamptz,
 approved_by uuid references public.profiles(id), approved_at timestamptz,
 received_at timestamptz,
 paid_by uuid references public.profiles(id), paid_at timestamptz,
 pay_ref text not null default '' check (char_length(pay_ref) <= 120),
 expense_id bigint references public.exp_expenses(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());

create table public.hq_po_lines(
 id bigint generated always as identity primary key,
 po_id bigint not null references public.hq_purchase_orders(id) on delete cascade,
 product_id bigint references public.inv_products(id) on delete restrict,
 description text not null check (char_length(btrim(description)) between 2 and 160),
 qty int not null check (qty > 0),
 unit_cost numeric(12,2) not null check (unit_cost >= 0),
 received_qty int not null default 0 check (received_qty >= 0),
 check (received_qty <= qty));

create table public.hq_purchase_events(
 id bigint generated always as identity primary key,
 po_id bigint references public.hq_purchase_orders(id) on delete set null,
 supplier_id bigint,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_purchase_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Purchase history cannot be changed.'; end $$;
create trigger hq_purchase_events_immutable before update or delete on public.hq_purchase_events for each row execute function public.hq_purchase_immutable();

-- A paid order is final.
create or replace function public.hq_po_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Purchase orders are kept; cancel instead.'; end if;
 if old.status = 'paid' then raise exception 'A paid purchase order cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_po_guard before update or delete on public.hq_purchase_orders for each row execute function public.hq_po_guard();

alter table public.hq_purchase_settings enable row level security;
alter table public.hq_suppliers enable row level security;
alter table public.hq_purchase_orders enable row level security;
alter table public.hq_po_lines enable row level security;
alter table public.hq_purchase_events enable row level security;
revoke all on public.hq_purchase_settings, public.hq_suppliers, public.hq_purchase_orders, public.hq_po_lines, public.hq_purchase_events from public, anon, authenticated;
revoke all on sequence public.hq_suppliers_id_seq, public.hq_po_ref_seq, public.hq_purchase_orders_id_seq, public.hq_po_lines_id_seq, public.hq_purchase_events_id_seq from public, anon, authenticated;

create or replace function public.pu_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('purchase.manage') or public.has_permission('purchase.approve') or public.has_permission('inventory.manage')
  when 'manage' then public.has_permission('purchase.manage')
  when 'approve' then public.has_permission('purchase.approve') else false end)
$$;

create or replace function public.pu_total(po_ bigint) returns numeric language sql stable security definer set search_path='' as $$
 select coalesce(sum(qty*unit_cost),0) from public.hq_po_lines where po_id=po_
$$;

create or replace function public.pu_supplier_save(supplier_id_ bigint, name_ text, phone_ text, email_ text, pay_to_ text, supplies_ text, notes_ text, active_ boolean)
returns bigint language plpgsql security definer set search_path='' as $$
declare sid bigint;
begin
 if not public.pu_can('manage') then raise exception 'You cannot manage suppliers.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 120 then raise exception 'Enter the supplier''s name.'; end if;
 if exists (select 1 from public.hq_suppliers where lower(btrim(name))=lower(btrim(name_)) and id is distinct from supplier_id_) then raise exception 'A supplier with this name is already listed.'; end if;
 if supplier_id_ is null then
  insert into public.hq_suppliers(name,phone,email,pay_to,supplies,notes,created_by)
   values (btrim(name_),coalesce(btrim(phone_),''),lower(coalesce(btrim(email_),'')),coalesce(btrim(pay_to_),''),coalesce(btrim(supplies_),''),coalesce(notes_,''),auth.uid()) returning id into sid;
 else
  update public.hq_suppliers set name=btrim(name_),phone=coalesce(btrim(phone_),''),email=lower(coalesce(btrim(email_),'')),pay_to=coalesce(btrim(pay_to_),''),
    supplies=coalesce(btrim(supplies_),''),notes=coalesce(notes_,''),active=coalesce(active_,true),updated_at=now() where id=supplier_id_ returning id into sid;
  if sid is null then raise exception 'Supplier not found.'; end if;
 end if;
 insert into public.hq_purchase_events(supplier_id,event_type,detail,actor) values (sid,'supplier_saved',jsonb_build_object('name',btrim(name_)),auth.uid());
 return sid;
end $$;

-- The usual supplier of a product (for "order from the usual supplier").
create or replace function public.pu_product_supplier(product_ bigint, supplier_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not (public.pu_can('manage') or public.sm_can('stock')) then raise exception 'You cannot change products.' using errcode='42501'; end if;
 if supplier_id_ is not null and not exists (select 1 from public.hq_suppliers where id=supplier_id_ and active) then raise exception 'Choose an active supplier.'; end if;
 update public.inv_products set supplier_id=supplier_id_ where id=product_;
 if not found then raise exception 'Product not found.'; end if;
 return product_;
end $$;

-- Create or replace a draft order with its lines: lines_ = [{product_id?, description?, qty, unit_cost}].
create or replace function public.pu_order_save(po_id_ bigint, supplier_id_ bigint, expected_on_ date, note_ text, lines_ jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare po public.hq_purchase_orders; pid bigint; l jsonb; p public.inv_products; n int := 0; d text;
begin
 if not public.pu_can('manage') then raise exception 'You cannot make purchase orders.' using errcode='42501'; end if;
 if not exists (select 1 from public.hq_suppliers where id=supplier_id_ and active) then raise exception 'Choose an active supplier.'; end if;
 if jsonb_typeof(lines_) <> 'array' or jsonb_array_length(lines_) not between 1 and 50 then raise exception 'Add between 1 and 50 lines.'; end if;
 for l in select * from jsonb_array_elements(lines_) loop
  if nullif(l->>'product_id','') is not null and not exists (select 1 from public.inv_products where id=(l->>'product_id')::bigint and active) then raise exception 'A product on the order is not in use.'; end if;
  if nullif(l->>'product_id','') is null and char_length(btrim(coalesce(l->>'description',''))) < 2 then raise exception 'Describe each line that is not a product (for example Transport).'; end if;
  if coalesce((l->>'qty')::numeric,0) <= 0 or (l->>'qty')::numeric <> trunc((l->>'qty')::numeric) then raise exception 'Each line needs a whole quantity above zero.'; end if;
  if (l->>'unit_cost') is null or (l->>'unit_cost')::numeric < 0 then raise exception 'Each line needs a cost.'; end if;
 end loop;
 if po_id_ is null then
  insert into public.hq_purchase_orders(supplier_id,expected_on,note,created_by) values (supplier_id_,expected_on_,coalesce(btrim(note_),''),auth.uid()) returning id into pid;
 else
  select * into po from public.hq_purchase_orders where id=po_id_ for update; if not found then raise exception 'Order not found.'; end if;
  if po.status <> 'draft' then raise exception 'Only a draft order can be changed.'; end if;
  update public.hq_purchase_orders set supplier_id=supplier_id_, expected_on=expected_on_, note=coalesce(btrim(note_),''), updated_at=now() where id=po.id;
  delete from public.hq_po_lines where po_id=po.id; pid := po.id;
 end if;
 for l in select * from jsonb_array_elements(lines_) loop
  p := null; d := btrim(coalesce(l->>'description',''));
  if nullif(l->>'product_id','') is not null then
   select * into p from public.inv_products where id=(l->>'product_id')::bigint and active;
   if not found then raise exception 'A product on the order is not in use.'; end if;
   if d = '' then d := p.name; end if;
  end if;
  if char_length(d) < 2 then raise exception 'Describe each line that is not a product (for example Transport).'; end if;
  if coalesce((l->>'qty')::numeric,0) <= 0 or (l->>'qty')::numeric <> trunc((l->>'qty')::numeric) then raise exception 'Each line needs a whole quantity above zero.'; end if;
  if (l->>'unit_cost') is null or (l->>'unit_cost')::numeric < 0 then raise exception 'Each line needs a cost.'; end if;
  insert into public.hq_po_lines(po_id,product_id,description,qty,unit_cost) values (pid,p.id,left(d,160),(l->>'qty')::int,round((l->>'unit_cost')::numeric,2));
  n := n + 1;
 end loop;
 insert into public.hq_purchase_events(po_id,supplier_id,event_type,detail,actor) values (pid,supplier_id_,case when po_id_ is null then 'drafted' else 'changed' end,jsonb_build_object('lines',n,'total',public.pu_total(pid)),auth.uid());
 return pid;
end $$;

create or replace function public.pu_set(po_ bigint, status_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare po public.hq_purchase_orders; me uuid := auth.uid(); tot numeric; lim numeric; lbl text;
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
  if po.submitted_by = me or po.created_by = me then raise exception 'Someone other than the buyer must approve this order.'; end if;
  select owner_above into lim from public.hq_purchase_settings where id=1;
  if not public.is_admin() and tot > lim then raise exception 'This order is above the limit the owner set (GH₵%); only the owner can approve it.', to_char(lim,'FM999G999G990'); end if;
  update public.hq_purchase_orders set status='approved', approved_by=me, approved_at=now(), updated_at=now() where id=po.id;
  perform public.nc_notify(po.submitted_by,'Purchase approved: '||lbl,'Order from the supplier, then receive the goods in Purchase.','Purchase','purchase','normal');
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
 insert into public.hq_purchase_events(po_id,supplier_id,event_type,detail,actor) values (po.id,po.supplier_id,status_,jsonb_build_object('total',tot,'note',left(coalesce(note_,''),300)),me);
 return po.id;
end $$;

-- Receive goods on an approved order: items_ = [{line_id, qty}]. Product lines go into Inventory as stock in at the order's cost.
create or replace function public.pu_receive(po_ bigint, items_ jsonb, day_ date default null) returns int language plpgsql security definer set search_path='' as $$
declare po public.hq_purchase_orders; it jsonb; l public.hq_po_lines; q int; n int := 0; d date := coalesce(day_, current_date);
begin
 if not public.pu_can('manage') then raise exception 'You cannot receive goods.' using errcode='42501'; end if;
 select * into po from public.hq_purchase_orders where id=po_ for update; if not found then raise exception 'Order not found.'; end if;
 if po.status <> 'approved' then raise exception 'Only an approved order can be received.'; end if;
 if d > current_date or d < current_date - 60 then raise exception 'Choose a date in the last 60 days.'; end if;
 for it in select * from jsonb_array_elements(coalesce(items_,'[]'::jsonb)) loop
  q := coalesce((it->>'qty')::int,0);
  if q <= 0 then continue; end if;
  select * into l from public.hq_po_lines where id=(it->>'line_id')::bigint and po_id=po.id for update;
  if not found then raise exception 'A line is not on this order.'; end if;
  if l.received_qty + q > l.qty then raise exception '% : only % still to receive.', l.description, l.qty - l.received_qty; end if;
  update public.hq_po_lines set received_qty=received_qty+q where id=l.id;
  if l.product_id is not null then
   insert into public.inv_moves(day,product_id,kind,qty,unit_cost,note,recorded_by) values (d,l.product_id,'in',q,l.unit_cost,left('Received on '||po.ref,500),auth.uid());
   update public.inv_products set cost=l.unit_cost where id=l.product_id and cost <> l.unit_cost;
   perform public.sm_log('Inventory','stock_in',(select code from public.inv_products where id=l.product_id),jsonb_build_object('qty',q,'unit_cost',l.unit_cost,'po',po.ref));
  end if;
  n := n + 1;
 end loop;
 if n = 0 then raise exception 'Enter how many arrived for at least one line.'; end if;
 if not exists (select 1 from public.hq_po_lines where po_id=po.id and received_qty < qty) then
  update public.hq_purchase_orders set status='received', received_at=now(), updated_at=now() where id=po.id;
 end if;
 insert into public.hq_purchase_events(po_id,supplier_id,event_type,detail,actor) values (po.id,po.supplier_id,'received',jsonb_build_object('lines',n,'items',items_),auth.uid());
 return n;
end $$;

-- Mark a received order paid (after paying the supplier outside HQ). Stock lines are already counted in Money when they
-- came in; only the other lines (transport, services) become a business expense, approved by the order's approver.
create or replace function public.pu_pay(po_ bigint, ref_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare po public.hq_purchase_orders; other numeric; eid bigint;
begin
 if not public.pu_can('manage') then raise exception 'You cannot record supplier payments.' using errcode='42501'; end if;
 select * into po from public.hq_purchase_orders where id=po_ for update; if not found then raise exception 'Order not found.'; end if;
 if po.status <> 'received' then raise exception 'Receive all the goods before marking the order paid.'; end if;
 if char_length(btrim(coalesce(ref_,''))) < 3 then raise exception 'Enter the payment reference (MoMo or bank).'; end if;
 select coalesce(sum(qty*unit_cost),0) into other from public.hq_po_lines where po_id=po.id and product_id is null;
 if other > 0 then
  insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by,decided_by,decided_at,decision_note)
   values (current_date,'Purchases',other,left(po.ref||' · '||(select name from public.hq_suppliers where id=po.supplier_id)||' · '||btrim(ref_),500),'business','approved',auth.uid(),po.approved_by,now(),'Approved with '||po.ref)
   returning id into eid;
 end if;
 update public.hq_purchase_orders set status='paid', paid_by=auth.uid(), paid_at=now(), pay_ref=left(btrim(ref_),120), expense_id=eid, updated_at=now() where id=po.id;
 perform public.sm_log('Purchase','supplier_paid',po.ref,jsonb_build_object('total',public.pu_total(po.id),'other',other));
 insert into public.hq_purchase_events(po_id,supplier_id,event_type,detail,actor) values (po.id,po.supplier_id,'paid',jsonb_build_object('total',public.pu_total(po.id),'ref',left(btrim(ref_),120)),auth.uid());
 return po.id;
end $$;

create or replace function public.pu_settings_save(owner_above_ numeric) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner sets the approval limit.' using errcode='42501'; end if;
 if owner_above_ is null or owner_above_ < 0 then raise exception 'Enter a limit of zero or more.'; end if;
 update public.hq_purchase_settings set owner_above=round(owner_above_,2), updated_by=auth.uid(), updated_at=now() where id=1;
 insert into public.hq_purchase_events(event_type,detail,actor) values ('limit_saved',jsonb_build_object('owner_above',round(owner_above_,2)),auth.uid());
 return true;
end $$;

create or replace function public.pu_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid();
begin
 if me is null or not public.pu_can('view') then raise exception 'You cannot open Purchase.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_manage',public.pu_can('manage'),'can_approve',public.pu_can('approve'),
  'owner_above',(select owner_above from public.hq_purchase_settings where id=1),
  'suppliers',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'phone',s.phone,'email',s.email,'pay_to',s.pay_to,'supplies',s.supplies,'notes',s.notes,'active',s.active,
      'orders',(select count(*) from public.hq_purchase_orders o where o.supplier_id=s.id and o.status <> 'cancelled'),
      'spent',(select coalesce(sum(public.pu_total(o.id)),0) from public.hq_purchase_orders o where o.supplier_id=s.id and o.status='paid')) order by s.active desc, s.name),'[]'::jsonb) from public.hq_suppliers s),
  'orders',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'ref',o.ref,'supplier_id',o.supplier_id,'supplier',(select name from public.hq_suppliers where id=o.supplier_id),'status',o.status,
      'expected_on',o.expected_on,'note',o.note,'total',public.pu_total(o.id),'created_at',o.created_at,'submitted_at',o.submitted_at,'approved_at',o.approved_at,'received_at',o.received_at,'paid_at',o.paid_at,'pay_ref',o.pay_ref,
      'buyer',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=coalesce(o.submitted_by,o.created_by)),
      'approver',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.approved_by),
      'can_approve',o.status='submitted' and public.pu_can('approve') and coalesce(o.submitted_by,o.created_by) <> me and o.created_by <> me,
      'late',o.status='approved' and o.expected_on < current_date,
      'lines',(select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'product_id',l.product_id,'description',l.description,'qty',l.qty,'unit_cost',l.unit_cost,'received_qty',l.received_qty) order by l.id),'[]'::jsonb) from public.hq_po_lines l where l.po_id=o.id))
      order by o.created_at desc),'[]'::jsonb) from (select * from public.hq_purchase_orders order by created_at desc limit 200) o),
  'products',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'code',p.code,'name',p.name,'cost',p.cost,'low_stock',p.low_stock,'supplier_id',p.supplier_id,'barcode',p.barcode,
      'stock',(select k.total from public.sm_stock() k where k.product_id=p.id),
      'on_order',(select coalesce(sum(l.qty-l.received_qty),0) from public.hq_po_lines l join public.hq_purchase_orders o on o.id=l.po_id where l.product_id=p.id and o.status in ('draft','submitted','approved'))) order by p.name),'[]'::jsonb) from public.inv_products p where p.active),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'po',(select ref from public.hq_purchase_orders where id=e.po_id),
      'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_purchase_events order by created_at desc limit 30) e));
end $$;

create or replace function public.ny_purchase() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Purchase','kind','decide','title','Approve purchase: '||o.ref||' · '||(select name from public.hq_suppliers where id=o.supplier_id),
     'meta','GH₵'||to_char(public.pu_total(o.id),'FM999G999G990.00'),'since',o.submitted_at,'link','purchase'))
   from public.hq_purchase_orders o where o.status='submitted' and public.pu_can('approve') and coalesce(o.submitted_by,o.created_by) <> (select auth.uid()) and o.created_by <> (select auth.uid())),'[]'::jsonb)
 || case when public.pu_can('manage') then
   coalesce((select jsonb_agg(jsonb_build_object('app','Purchase','kind','check','title','Delivery late: '||o.ref||' · '||(select name from public.hq_suppliers where id=o.supplier_id),
     'meta','Expected '||to_char(o.expected_on,'DD Mon'),'since',o.expected_on,'link','purchase'))
   from public.hq_purchase_orders o where o.status='approved' and o.expected_on < current_date),'[]'::jsonb)
 else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_purchase',29);

-- ======================================================================= App 30
create or replace function public.bc_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.sm_can('stock_view') or public.sm_can('sell') or public.pu_can('view'))
$$;

-- Find a product by barcode or product code. Sellers without stock access see price and their own stock only.
create or replace function public.bc_find(code_ text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare p public.inv_products; c text := btrim(coalesce(code_,'')); k record; full_ boolean;
begin
 if auth.uid() is null or not public.bc_can() then raise exception 'You cannot scan products.' using errcode='42501'; end if;
 if c = '' then raise exception 'Scan or type a code.'; end if;
 select * into p from public.inv_products where barcode=c or lower(code)=lower(c) order by (barcode=c) desc limit 1;
 if not found then return jsonb_build_object('found',false,'code',c); end if;
 full_ := public.sm_can('stock_view') or public.pu_can('view');
 select * into k from public.sm_stock() s where s.product_id=p.id;
 return jsonb_build_object('found',true,'code',c,'id',p.id,'product_code',p.code,'name',p.name,'price',p.price,'barcode',p.barcode,'active',p.active,
  'cost',case when full_ then p.cost end,'stock',case when full_ then k.total end,'store',case when full_ then k.store end,'low_stock',case when full_ then p.low_stock end,
  'mine',case when public.sm_can('sell') then public.sm_holding(auth.uid(),p.id) end,
  'can_sell',public.sm_can('sell'),'can_stock',public.sm_can('stock'),'can_count',public.sm_can('stock'),'can_label',public.sm_can('stock') or public.pu_can('manage'));
end $$;

create or replace function public.bc_set(product_ bigint, barcode_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare b text := nullif(btrim(coalesce(barcode_,'')),'');
begin
 if not (public.sm_can('stock') or public.pu_can('manage')) then raise exception 'You cannot change product barcodes.' using errcode='42501'; end if;
 if b is not null and b !~ '^[A-Za-z0-9._-]{3,64}$' then raise exception 'A barcode is 3 to 64 letters, digits, dots, dashes or underscores.'; end if;
 if b is not null and exists (select 1 from public.inv_products where barcode=b and id <> product_) then raise exception 'Another product already has this barcode.'; end if;
 update public.inv_products set barcode=b where id=product_;
 if not found then raise exception 'Product not found.'; end if;
 perform public.sm_log('Inventory','barcode_set',(select code from public.inv_products where id=product_),jsonb_build_object('barcode',b));
 return product_;
end $$;

create or replace function public.bc_products() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.bc_can() then raise exception 'You cannot scan products.' using errcode='42501'; end if;
 return jsonb_build_object('can_label',public.sm_can('stock') or public.pu_can('manage'),
  'products',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'price',price,'barcode',barcode) order by name),'[]'::jsonb) from public.inv_products where active));
end $$;

-- ======================================================================= access
revoke all on function public.hq_purchase_immutable(), public.hq_po_guard(), public.pu_can(text), public.pu_total(bigint), public.ny_purchase(), public.bc_can() from public, anon, authenticated;
revoke all on function public.pu_supplier_save(bigint,text,text,text,text,text,text,boolean), public.pu_product_supplier(bigint,bigint), public.pu_order_save(bigint,bigint,date,text,jsonb),
  public.pu_set(bigint,text,text), public.pu_receive(bigint,jsonb,date), public.pu_pay(bigint,text), public.pu_settings_save(numeric), public.pu_context(),
  public.bc_find(text), public.bc_set(bigint,text), public.bc_products() from public, anon;
grant execute on function public.pu_supplier_save(bigint,text,text,text,text,text,text,boolean), public.pu_product_supplier(bigint,bigint), public.pu_order_save(bigint,bigint,date,text,jsonb),
  public.pu_set(bigint,text,text), public.pu_receive(bigint,jsonb,date), public.pu_pay(bigint,text), public.pu_settings_save(numeric), public.pu_context(),
  public.bc_find(text), public.bc_set(bigint,text), public.bc_products() to authenticated;
