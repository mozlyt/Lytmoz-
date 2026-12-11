-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz.
-- The Lytmoz HQ door: lets staff the owner assigns in Lytmoz HQ do three MOZLYT jobs from HQ:
--   1. customer orders: list them and move them new -> confirmed -> paid -> delivered (or cancelled, with a reason);
--   2. franchise stock orders: confirm (through MOZLYT's own system_confirm_product_order, unchanged) or reject;
--   3. customer support chats: list, read, reply.
-- Additive only: two new tables and new lytmoz_* functions. No existing table, function, policy or page changes.
-- The door opens only with a long secret key. Only its SHA-256 fingerprint is stored here; the key itself lives in
-- the Lytmoz HQ Vault and is never shown to anyone. The owner can switch the door off in MOZLYT at any time:
--   update public.lytmoz_link set enabled = false;
-- Every action is recorded in public.lytmoz_actions with the HQ worker's name and role (readable by MOZLYT admins).

begin;

create table public.lytmoz_link (
  id smallint primary key default 1 check (id = 1),
  key_hash text check (key_hash is null or key_hash ~ '^[0-9a-f]{64}$'),
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into public.lytmoz_link (id) values (1);

create table public.lytmoz_actions (
  id bigint generated always as identity primary key,
  at timestamptz not null default clock_timestamp(),
  actor_name text not null check (char_length(actor_name) between 1 and 120),
  actor_role text check (actor_role is null or char_length(actor_role) <= 120),
  actor_ref text check (actor_ref is null or char_length(actor_ref) <= 80),
  action text not null,
  target text,
  detail jsonb not null default '{}'::jsonb
);
create index lytmoz_actions_at_idx on public.lytmoz_actions (at desc);

create or replace function public.lytmoz_actions_no_edit()
 returns trigger language plpgsql set search_path to 'public' as $$
begin raise exception 'The Lytmoz HQ action record cannot be changed.'; end $$;
create trigger lytmoz_actions_no_edit before update or delete on public.lytmoz_actions for each row execute function public.lytmoz_actions_no_edit();

alter table public.lytmoz_link enable row level security;
alter table public.lytmoz_actions enable row level security;
create policy "admins see the HQ link" on public.lytmoz_link for select to authenticated using (public.is_admin());
create policy "admins switch the HQ link" on public.lytmoz_link for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins see HQ actions" on public.lytmoz_actions for select to authenticated using (public.is_admin());
revoke all on public.lytmoz_link, public.lytmoz_actions from public, anon, authenticated;
grant select, update (enabled) on public.lytmoz_link to authenticated;
grant select on public.lytmoz_actions to authenticated;

-- ---------- the lock ----------
create or replace function public.lytmoz_open(p_key text)
 returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_key is null or char_length(p_key) < 40 or char_length(p_key) > 200
     or not exists (select 1 from public.lytmoz_link l where l.id = 1 and l.enabled and l.key_hash = encode(sha256(convert_to(p_key, 'UTF8')), 'hex')) then
    raise exception 'The Lytmoz HQ connection is switched off or the key is wrong.' using errcode = '42501';
  end if;
end $$;

-- who did it, as Lytmoz HQ sends it: {"name": "...", "role": "...", "ref": "<HQ person id>"}
create or replace function public.lytmoz_log(p_actor jsonb, p_action text, p_target text, p_detail jsonb)
 returns void language plpgsql volatile security definer set search_path to 'public' as $$
declare n text := btrim(coalesce(p_actor ->> 'name', ''));
begin
  if char_length(n) not between 1 and 120 then raise exception 'Say who is acting.'; end if;
  insert into public.lytmoz_actions (actor_name, actor_role, actor_ref, action, target, detail)
  values (n, left(nullif(btrim(coalesce(p_actor ->> 'role', '')), ''), 120), left(p_actor ->> 'ref', 80), p_action, p_target, coalesce(p_detail, '{}'::jsonb));
end $$;

-- ---------- 1. customer orders ----------
create or replace function public.lytmoz_order_row(o public.orders)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', o.id, 'created_at', o.created_at, 'source', o.source, 'status', o.status, 'paid', o.paid,
    'customer_name', o.customer_name, 'customer_phone', o.customer_phone, 'customer_email', o.customer_email, 'address', o.address,
    'notes', o.notes, 'items', o.items, 'total', o.total, 'payment_ref', o.payment_ref,
    'delivery_method', o.delivery_method, 'delivery_fee', o.delivery_fee,
    'seller', (select coalesce(nullif(p.store_name, ''), p.full_name) from public.profiles p where p.id = o.seller_id),
    'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) || coalesce(' (' || p.franchise_country || ')', '') from public.profiles p where p.id = o.franchise_id));
$$;

create or replace function public.lytmoz_orders(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'confirmed', 'paid', 'delivered', 'cancelled') then raise exception 'Unknown order status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_order_row(o) order by o.created_at desc, o.id desc)
    from (select * from public.orders where p_status is null or status = p_status order by created_at desc, id desc limit 300) o), '[]'::jsonb);
end $$;

-- the steps an order can take from HQ
create or replace function public.lytmoz_order_set(p_key text, p_actor jsonb, p_id bigint, p_status text, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare o public.orders; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into o from public.orders where id = p_id for update;
  if not found then raise exception 'Order not found.'; end if;
  if p_status is null or not ((o.status = 'new' and p_status in ('confirmed', 'paid', 'cancelled'))
       or (o.status = 'confirmed' and p_status in ('paid', 'delivered', 'cancelled'))
       or (o.status = 'paid' and p_status = 'delivered')) then
    raise exception 'An order that is % cannot be marked %.', o.status, coalesce(p_status, 'blank');
  end if;
  if p_status = 'cancelled' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the order is cancelled.'; end if;
  if char_length(coalesce(why, '')) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  update public.orders set status = p_status, paid = case when p_status = 'paid' then true else paid end where id = p_id returning * into o;
  perform public.lytmoz_log(p_actor, 'order.' || p_status, 'orders/' || p_id, jsonb_build_object('note', why));
  return public.lytmoz_order_row(o);
end $$;

-- ---------- 2. franchise stock orders ----------
create or replace function public.lytmoz_stock_orders(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('pending', 'confirmed', 'rejected') then raise exception 'Unknown status.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'reference', f.reference, 'amount', f.amount, 'status', f.status, 'note', f.note,
      'created_at', f.created_at, 'confirmed_at', f.confirmed_at,
      'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) from public.profiles p where p.id = f.franchise_id),
      'country', (select p.franchise_country from public.profiles p where p.id = f.franchise_id),
      'lines', (select count(*) from public.franchise_product_order_items i where i.order_id = f.id),
      'pieces', (select coalesce(sum(i.qty), 0) from public.franchise_product_order_items i where i.order_id = f.id)) order by f.created_at desc, f.id desc)
    from (select * from public.franchise_product_orders where p_status is null or status = p_status order by created_at desc, id desc limit 200) f), '[]'::jsonb);
end $$;

create or replace function public.lytmoz_stock_order_decide(p_key text, p_actor jsonb, p_id bigint, p_confirm boolean, p_note text)
 returns text language plpgsql volatile security definer set search_path to 'public' as $$
declare f public.franchise_product_orders; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into f from public.franchise_product_orders where id = p_id for update;
  if not found then raise exception 'Unknown order.'; end if;
  if f.status <> 'pending' then raise exception 'This order is already %.', f.status; end if;
  if not coalesce(p_confirm, false) and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the order is rejected.'; end if;
  if coalesce(p_confirm, false) then
    perform public.system_confirm_product_order(f.reference);   -- MOZLYT's own confirm, unchanged
  else
    update public.franchise_product_orders set status = 'rejected' where id = p_id and status = 'pending';
  end if;
  perform public.lytmoz_log(p_actor, case when p_confirm then 'stock_order.confirmed' else 'stock_order.rejected' end, 'franchise_product_orders/' || p_id,
    jsonb_build_object('reference', f.reference, 'amount', f.amount, 'note', why));
  return case when p_confirm then 'confirmed' else 'rejected' end;
end $$;

-- ---------- 3. customer support chats ----------
create or replace function public.lytmoz_support_threads(p_key text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return coalesce((select jsonb_agg(t order by (t->>'last_at') desc) from (
    select jsonb_build_object('user_id', m.user_id,
      'name', coalesce((select c.name from public.shop_customers c where c.user_id = m.user_id order by c.updated_at desc nulls last limit 1), (select u.email from auth.users u where u.id = m.user_id)),
      'phone', (select c.phone from public.shop_customers c where c.user_id = m.user_id order by c.updated_at desc nulls last limit 1),
      'email', (select u.email from auth.users u where u.id = m.user_id),
      'last', (select body from public.support_messages x where x.user_id = m.user_id order by created_at desc limit 1),
      'last_at', max(m.created_at),
      'unread', count(*) filter (where not m.from_admin and not m.seen),
      'waiting', (select not x.from_admin from public.support_messages x where x.user_id = m.user_id order by x.created_at desc, x.id desc limit 1)) t
    from public.support_messages m group by m.user_id) q), '[]'::jsonb);
end $$;

create or replace function public.lytmoz_support_thread(p_key text, p_actor jsonb, p_user uuid)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare r jsonb;
begin
  perform public.lytmoz_open(p_key);
  if exists (select 1 from public.support_messages where user_id = p_user and not from_admin and not seen) then
    update public.support_messages set seen = true where user_id = p_user and not from_admin and not seen;
    perform public.lytmoz_log(p_actor, 'support.read', 'support/' || p_user, '{}'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'body', body, 'ref', ref, 'created_at', created_at) order by created_at), '[]'::jsonb)
    into r from public.support_messages where user_id = p_user;
  return r;
end $$;

create or replace function public.lytmoz_support_reply(p_key text, p_actor jsonb, p_user uuid, p_body text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write a reply first.'; end if;
  if not exists (select 1 from public.support_messages where user_id = p_user) then raise exception 'That conversation was not found.'; end if;
  insert into public.support_messages (user_id, from_admin, body) values (p_user, true, left(trim(p_body), 1000));
  perform public.lytmoz_log(p_actor, 'support.reply', 'support/' || p_user, jsonb_build_object('chars', char_length(trim(p_body))));
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'body', body, 'ref', ref, 'created_at', created_at) order by created_at)
    from public.support_messages where user_id = p_user), '[]'::jsonb);
end $$;

-- ---------- counts for HQ badges ----------
create or replace function public.lytmoz_summary(p_key text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return jsonb_build_object('orders_new', (select count(*) from public.orders where status = 'new'),
    'orders_open', (select count(*) from public.orders where status in ('new', 'confirmed', 'paid')),
    'stock_orders_pending', (select count(*) from public.franchise_product_orders where status = 'pending'),
    'chats_unread', (select count(distinct user_id) from public.support_messages where not from_admin and not seen));
end $$;

-- ---------- rights ----------
-- The lytmoz_* doors can be called with MOZLYT's public key, but each one refuses unless the secret key is right and the door is on.
revoke all on function public.lytmoz_actions_no_edit(), public.lytmoz_open(text), public.lytmoz_log(jsonb, text, text, jsonb), public.lytmoz_order_row(public.orders),
  public.lytmoz_orders(text, text), public.lytmoz_order_set(text, jsonb, bigint, text, text), public.lytmoz_stock_orders(text, text),
  public.lytmoz_stock_order_decide(text, jsonb, bigint, boolean, text), public.lytmoz_support_threads(text), public.lytmoz_support_thread(text, jsonb, uuid),
  public.lytmoz_support_reply(text, jsonb, uuid, text), public.lytmoz_summary(text) from public, anon, authenticated;
grant execute on function public.lytmoz_orders(text, text), public.lytmoz_order_set(text, jsonb, bigint, text, text), public.lytmoz_stock_orders(text, text),
  public.lytmoz_stock_order_decide(text, jsonb, bigint, boolean, text), public.lytmoz_support_threads(text), public.lytmoz_support_thread(text, jsonb, uuid),
  public.lytmoz_support_reply(text, jsonb, uuid, text), public.lytmoz_summary(text) to anon, authenticated;

commit;
