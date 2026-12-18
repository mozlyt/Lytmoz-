-- Wave C, release 4: App 33 Kitchen Display (owner approved the spec, 18 Dec 2026).
--  * The counter takes a kitchen order: Point of Sale products, how many, a name or table, a note.
--  * The kitchen screen shows New / Preparing / Ready; one tap moves an order on; it is then Collected.
--  * Paid (cash or MoMo) records one Point of Sale sale per line through the existing pos_sale_add, so stock,
--    sellers' holdings and Money follow the usual rules; all lines are recorded together or not at all.
--  * Kitchen staff (kitchen.work) see items and notes, never prices or money. Waiting-time colours and the beep are
--    settings for the owner and sales managers.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('kitchen.work','Work the kitchen screen: see orders and move them on',33,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_kd_settings(
 id smallint primary key default 1 check (id = 1),
 amber_min int not null default 10 check (amber_min between 1 and 240),
 red_min int not null default 20 check (red_min between 2 and 480),
 beep boolean not null default true,
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now(),
 check (red_min > amber_min));
insert into public.hq_kd_settings(id) values (1);

create sequence public.hq_kd_ref_seq;
create table public.hq_kd_orders(
 id bigint generated always as identity primary key,
 ref text not null unique default ('K-' || lpad(nextval('public.hq_kd_ref_seq')::text, 4, '0')),
 label text not null check (char_length(btrim(label)) between 1 and 60),
 note text not null default '' check (char_length(note) <= 300),
 status text not null default 'new' check (status in ('new','preparing','ready','collected','cancelled')),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 started_at timestamptz, ready_at timestamptz, collected_at timestamptz,
 paid_at timestamptz, paid_by uuid references public.profiles(id), method text check (method in ('cash','momo')),
 cancel_reason text not null default '' check (char_length(cancel_reason) <= 300),
 updated_at timestamptz not null default now());
create index hq_kd_orders_status_idx on public.hq_kd_orders(status, created_at);

create table public.hq_kd_lines(
 id bigint generated always as identity primary key,
 order_id bigint not null references public.hq_kd_orders(id) on delete cascade,
 product_id bigint not null references public.inv_products(id) on delete restrict,
 name text not null,
 qty int not null check (qty between 1 and 99),
 price numeric(12,2) not null check (price >= 0),
 sale_id bigint references public.pos_sales(id) on delete set null);

create table public.hq_kd_events(
 id bigint generated always as identity primary key,
 order_id bigint references public.hq_kd_orders(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_kd_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Kitchen history cannot be changed.'; end $$;
create trigger hq_kd_events_immutable before update or delete on public.hq_kd_events for each row execute function public.hq_kd_immutable();

-- A paid order cannot change except to move along the kitchen; cancelled orders are final; orders are kept.
create or replace function public.hq_kd_order_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Kitchen orders are kept; cancel instead.'; end if;
 if old.status = 'cancelled' then raise exception 'A cancelled order cannot be changed.'; end if;
 if old.paid_at is not null and (new.paid_at is distinct from old.paid_at or new.method is distinct from old.method or new.status = 'cancelled') then
  raise exception 'A paid order cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_kd_order_guard before update or delete on public.hq_kd_orders for each row execute function public.hq_kd_order_guard();

alter table public.hq_kd_settings enable row level security;
alter table public.hq_kd_orders enable row level security;
alter table public.hq_kd_lines enable row level security;
alter table public.hq_kd_events enable row level security;
revoke all on public.hq_kd_settings, public.hq_kd_orders, public.hq_kd_lines, public.hq_kd_events from public, anon, authenticated;
revoke all on sequence public.hq_kd_ref_seq, public.hq_kd_orders_id_seq, public.hq_kd_lines_id_seq, public.hq_kd_events_id_seq from public, anon, authenticated;

create or replace function public.kd_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'take' then public.sm_can('sell')
  when 'work' then public.has_permission('kitchen.work') or public.sm_can('sales')
  when 'all' then public.sm_can('sales') else false end)
$$;

-- Take an order at the counter: lines_ = [{product_id, qty}].
create or replace function public.kd_order_add(label_ text, note_ text, lines_ jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare oid bigint; l jsonb; p public.inv_products; me uuid := auth.uid(); n int := 0;
begin
 if not public.kd_can('take') then raise exception 'You cannot take kitchen orders.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(label_,''))) not between 1 and 60 then raise exception 'Give a name or table for the order.'; end if;
 if jsonb_typeof(lines_) <> 'array' or jsonb_array_length(lines_) not between 1 and 20 then raise exception 'Add between 1 and 20 items.'; end if;
 for l in select * from jsonb_array_elements(lines_) loop -- check every item first, so a refused order uses no number
  if not exists (select 1 from public.inv_products where id=(l->>'product_id')::bigint and active and kind='product') then raise exception 'Each item must be a product that is sold.'; end if;
  if coalesce((l->>'qty')::numeric,0) not between 1 and 99 or (l->>'qty')::numeric <> trunc((l->>'qty')::numeric) then raise exception 'Each item needs a whole number from 1 to 99.'; end if;
 end loop;
 insert into public.hq_kd_orders(label,note,created_by) values (btrim(label_),left(coalesce(btrim(note_),''),300),me) returning id into oid;
 for l in select * from jsonb_array_elements(lines_) loop
  select * into p from public.inv_products where id=(l->>'product_id')::bigint;
  insert into public.hq_kd_lines(order_id,product_id,name,qty,price) values (oid,p.id,p.name,(l->>'qty')::int,p.price); n := n + 1;
 end loop;
 insert into public.hq_kd_events(order_id,event_type,detail,actor) values (oid,'taken',jsonb_build_object('lines',n),me);
 return oid;
end $$;

-- The kitchen moves an order on: new → preparing → ready → collected (the counter can also mark it collected).
create or replace function public.kd_bump(order_ bigint, to_ text) returns text language plpgsql security definer set search_path='' as $$
declare o public.hq_kd_orders; me uuid := auth.uid();
begin
 select * into o from public.hq_kd_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 if not (public.kd_can('work') or (to_ = 'collected' and public.kd_can('take'))) then raise exception 'You cannot move kitchen orders.' using errcode='42501'; end if;
 if not ((o.status='new' and to_='preparing') or (o.status='preparing' and to_='ready') or (o.status in ('new','preparing') and to_='ready') or (o.status='ready' and to_='collected')
         or (o.status='ready' and to_='preparing') or (o.status='preparing' and to_='new')) then
  raise exception 'This order is % and cannot become %.', o.status, to_; end if;
 update public.hq_kd_orders set status=to_,
   started_at=case when to_='preparing' then coalesce(started_at,now()) when to_='new' then null else started_at end,
   ready_at=case when to_='ready' then now() when to_ in ('new','preparing') then null else ready_at end,
   collected_at=case when to_='collected' then now() else collected_at end, updated_at=now() where id=o.id;
 if to_ = 'ready' then perform public.nc_notify(o.created_by,'Ready: '||o.ref||' · '||o.label,'Collect it from the kitchen.','Kitchen Display','kitchen','normal'); end if;
 insert into public.hq_kd_events(order_id,event_type,detail,actor) values (o.id,to_,jsonb_build_object('from',o.status),me);
 return to_;
end $$;

-- Paid: one Point of Sale sale per line through pos_sale_add (its stock and seller rules apply). All or nothing.
create or replace function public.kd_pay(order_ bigint, method_ text) returns int language plpgsql security definer set search_path='' as $$
declare o public.hq_kd_orders; l record; sid bigint; n int := 0; me uuid := auth.uid();
begin
 if not public.kd_can('take') then raise exception 'You cannot take payments.' using errcode='42501'; end if;
 if method_ not in ('cash','momo') then raise exception 'Choose cash or MoMo.'; end if;
 select * into o from public.hq_kd_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 if o.status = 'cancelled' then raise exception 'This order was cancelled.'; end if;
 if o.paid_at is not null then raise exception 'This order is already paid.'; end if;
 for l in select * from public.hq_kd_lines where order_id=o.id order by id loop
  sid := public.pos_sale_add(l.product_id, l.qty, l.price, method_, null, null, null, left(o.ref||' · '||o.label,500), null);
  update public.hq_kd_lines set sale_id=sid where id=l.id; n := n + 1;
 end loop;
 update public.hq_kd_orders set paid_at=now(), paid_by=me, method=method_, updated_at=now() where id=o.id;
 insert into public.hq_kd_events(order_id,event_type,detail,actor) values (o.id,'paid',jsonb_build_object('method',method_,'sales',n,'total',(select sum(qty*price) from public.hq_kd_lines where order_id=o.id)),me);
 return n;
end $$;

create or replace function public.kd_cancel(order_ bigint, reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_kd_orders; me uuid := auth.uid();
begin
 select * into o from public.hq_kd_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 if not (public.kd_can('all') or (public.kd_can('take') and coalesce(o.created_by = me, false))) then raise exception 'Only the person who took the order or a sales manager can cancel it.' using errcode='42501'; end if;
 if o.paid_at is not null then raise exception 'A paid order cannot be cancelled.'; end if;
 if o.status in ('collected','cancelled') then raise exception 'This order is closed.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
 update public.hq_kd_orders set status='cancelled', cancel_reason=left(btrim(reason_),300), updated_at=now() where id=o.id;
 insert into public.hq_kd_events(order_id,event_type,detail,actor) values (o.id,'cancelled',jsonb_build_object('reason',left(btrim(reason_),300)),me);
 return o.id;
end $$;

create or replace function public.kd_settings_save(amber_ int, red_ int, beep_ boolean) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if not public.kd_can('all') then raise exception 'Only the owner or a sales manager can change kitchen settings.' using errcode='42501'; end if;
 if amber_ is null or red_ is null or amber_ < 1 or red_ <= amber_ or red_ > 480 then raise exception 'Red must come after amber (minutes).'; end if;
 update public.hq_kd_settings set amber_min=amber_, red_min=red_, beep=coalesce(beep_,true), updated_by=auth.uid(), updated_at=now() where id=1;
 insert into public.hq_kd_events(event_type,detail,actor) values ('settings',jsonb_build_object('amber',amber_,'red',red_,'beep',beep_),auth.uid());
 return true;
end $$;

-- Everything the screens need. Kitchen-only staff get no prices or money.
create or replace function public.kd_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); tk boolean := public.kd_can('take'); wk boolean := public.kd_can('work'); al boolean := public.kd_can('all'); money boolean;
begin
 if me is null or not (tk or wk) then raise exception 'Kitchen Display is for people who sell or work in the kitchen.' using errcode='42501'; end if;
 money := tk or al;
 return jsonb_build_object('me',me,'now',now(),'can_take',tk,'can_work',wk,'can_all',al,
  'settings',(select jsonb_build_object('amber_min',amber_min,'red_min',red_min,'beep',beep) from public.hq_kd_settings where id=1),
  'products',case when tk then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'price',p.price) order by p.name),'[]'::jsonb) from public.inv_products p where p.active and p.kind='product') else '[]'::jsonb end,
  'orders',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'ref',o.ref,'label',o.label,'note',o.note,'status',o.status,'created_at',o.created_at,'started_at',o.started_at,'ready_at',o.ready_at,'collected_at',o.collected_at,
      'paid',o.paid_at is not null,'method',case when money then o.method end,'mine',o.created_by=me,
      'taken_by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.created_by),
      'total',case when money then (select sum(qty*price) from public.hq_kd_lines where order_id=o.id) end,
      'lines',(select coalesce(jsonb_agg(jsonb_build_object('name',l.name,'qty',l.qty,'price',case when money then l.price end) order by l.id),'[]'::jsonb) from public.hq_kd_lines l where l.order_id=o.id))
      order by o.created_at),'[]'::jsonb)
     from public.hq_kd_orders o where o.status in ('new','preparing','ready') or (o.created_at >= current_date and (money or o.status='collected'))
       or (money and o.paid_at is null and o.status='collected')),
  'today',case when al then (select jsonb_build_object('orders',count(*) filter (where status<>'cancelled'),'cancelled',count(*) filter (where status='cancelled'),
      'avg_ready_min',round(avg(extract(epoch from (ready_at-created_at))/60) filter (where ready_at is not null))::int,
      'paid',coalesce(sum((select sum(qty*price) from public.hq_kd_lines where order_id=o.id)) filter (where paid_at is not null),0),
      'unpaid',count(*) filter (where paid_at is null and status not in ('cancelled'))) from public.hq_kd_orders o where o.created_at >= current_date) end);
end $$;

create or replace function public.ny_kitchen() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Kitchen Display','kind','do','title','Ready: '||o.ref||' · '||o.label,'meta','Collect it from the kitchen','since',o.ready_at,'link','kitchen'))
   from public.hq_kd_orders o where o.status='ready' and o.created_by=(select auth.uid())),'[]'::jsonb)
 || case when public.kd_can('all') then coalesce((select jsonb_agg(jsonb_build_object('app','Kitchen Display','kind','check','title','Collected but not paid: '||o.ref||' · '||o.label,
     'meta','Taken by '||coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=o.created_by),''),'since',o.collected_at,'link','kitchen'))
   from public.hq_kd_orders o where o.status='collected' and o.paid_at is null),'[]'::jsonb) else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_kitchen',33);

revoke all on function public.hq_kd_immutable(), public.hq_kd_order_guard(), public.kd_can(text), public.ny_kitchen() from public, anon, authenticated;
revoke all on function public.kd_order_add(text,text,jsonb), public.kd_bump(bigint,text), public.kd_pay(bigint,text), public.kd_cancel(bigint,text), public.kd_settings_save(int,int,boolean), public.kd_context() from public, anon;
grant execute on function public.kd_order_add(text,text,jsonb), public.kd_bump(bigint,text), public.kd_pay(bigint,text), public.kd_cancel(bigint,text), public.kd_settings_save(int,int,boolean), public.kd_context() to authenticated;
