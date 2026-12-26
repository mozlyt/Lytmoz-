-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after door.sql and chat-ai.sql.
-- Franchise desk, 26 Dec 2026: what a franchise asks for from its dashboard reaches Lytmoz HQ, where each franchise
-- has its own manager.
--   1. lytmoz_franchises: HQ's list of MOZLYT franchises (Partners & Franchises shows one page per franchise).
--   2. Marketing requests ("Ask for marketing" on the franchise dashboard) through the door: list, send a quote,
--      start, finish or decline. The franchise still sees the quote and accepts it on its own dashboard, as today.
--   3. lytmoz_stock_orders now also says which franchise an order is from (franchise_id), so HQ gives it to that
--      franchise's manager.
--   4. lytmoz_franchise_managers: the name of the franchise's manager at MOZLYT HQ, shown on the franchise dashboard.
--   5. lytmoz_work_hook: when a franchise sends or accepts a request, or sends a stock order, the database tells HQ at
--      once (pg_net), so the manager gets a phone alert. It uses the key MOZLYT already holds in its Vault for HQ
--      (the live chat key, lytmoz_chat_hook.key_secret). Off until the owner puts it live.
--   6. A franchise can only send a request as "new": it cannot write a quote, a status or a note itself.
-- Additive: new functions, one new column-free table pair and triggers. MOZLYT's own admin page keeps working as before.

begin;

-- ---------- 6. a new request is always new ----------
create or replace function public.mr_new_request_only()
 returns trigger language plpgsql set search_path to 'public' as $$
begin
  if public.is_admin() then return new; end if;
  new.status := 'new'; new.quote_text := null; new.admin_note := null;
  new.created_at := now(); new.updated_at := now();
  return new;
end $$;
drop trigger if exists marketing_requests_new_only on public.marketing_requests;
create trigger marketing_requests_new_only before insert on public.marketing_requests for each row execute function public.mr_new_request_only();

-- ---------- 1. franchises ----------
create or replace function public.lytmoz_franchises(p_key text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id,
      'name', coalesce(nullif(btrim(p.store_name), ''), nullif(btrim(p.full_name), ''), 'MOZLYT franchise'),
      'code', p.franchise_code, 'country', p.franchise_country, 'contact', p.full_name, 'phone', p.phone, 'email', p.email,
      'status', case when p.franchise_closed_at is not null then 'closed' when p.franchise_paused or p.status <> 'active' then 'paused' else 'active' end,
      'joined', p.created_at,
      'recruits', (select count(*) from public.profiles r where r.franchise_id = p.id),
      'marketing_open', (select count(*) from public.marketing_requests m where m.franchise_id = p.id and m.status in ('new', 'quoted', 'accepted', 'running')),
      'stock_pending', (select count(*) from public.franchise_product_orders f where f.franchise_id = p.id and f.status = 'pending'),
      'manager', (select m.manager_name from public.lytmoz_franchise_managers m where m.franchise_id = p.id)) order by p.created_at)
    from public.profiles p where p.franchise), '[]'::jsonb);
end $$;

-- ---------- 2. marketing requests ----------
create or replace function public.lytmoz_marketing_row(m public.marketing_requests)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', m.id, 'created_at', m.created_at, 'updated_at', m.updated_at, 'status', m.status,
    'service', m.service_title, 'what_to_promote', m.what_to_promote, 'budget_note', m.budget_note, 'quote', m.quote_text, 'note', m.admin_note,
    'franchise_id', m.franchise_id,
    'franchise', (select coalesce(nullif(btrim(p.store_name), ''), p.full_name) from public.profiles p where p.id = m.franchise_id),
    'country', (select p.franchise_country from public.profiles p where p.id = m.franchise_id),
    'title', coalesce(m.service_title, 'Marketing') || ' · ' || coalesce((select coalesce(nullif(btrim(p.store_name), ''), p.full_name) from public.profiles p where p.id = m.franchise_id), 'franchise'));
$$;

create or replace function public.lytmoz_marketing_requests(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'quoted', 'accepted', 'running', 'done', 'declined') then raise exception 'Unknown status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_marketing_row(m) order by m.created_at desc, m.id desc)
    from (select * from public.marketing_requests where p_status is null or status = p_status order by created_at desc, id desc limit 300) m), '[]'::jsonb);
end $$;

-- the quote the franchise sees under "Your requests"; it can be changed until the franchise accepts it
create or replace function public.lytmoz_marketing_quote(p_key text, p_actor jsonb, p_id bigint, p_quote text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare m public.marketing_requests; q text := nullif(btrim(coalesce(p_quote, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into m from public.marketing_requests where id = p_id for update;
  if not found then raise exception 'Request not found.'; end if;
  if m.status not in ('new', 'quoted') then raise exception 'This request is already %, so its quote cannot change.', m.status; end if;
  if char_length(coalesce(q, '')) < 5 then raise exception 'Write the quote: the price and what it covers.'; end if;
  if char_length(q) > 1000 then raise exception 'Keep the quote under 1,000 characters.'; end if;
  update public.marketing_requests set status = 'quoted', quote_text = q, updated_at = now() where id = p_id returning * into m;
  perform public.lytmoz_log(p_actor, 'marketing.quoted', 'marketing_requests/' || p_id, jsonb_build_object('chars', char_length(q)));
  return public.lytmoz_marketing_row(m);
end $$;

-- accepted -> running -> done; new, quoted or accepted -> declined (with a reason the franchise sees)
create or replace function public.lytmoz_marketing_set(p_key text, p_actor jsonb, p_id bigint, p_status text, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare m public.marketing_requests; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into m from public.marketing_requests where id = p_id for update;
  if not found then raise exception 'Request not found.'; end if;
  if p_status is null or not ((m.status = 'accepted' and p_status in ('running', 'declined')) or (m.status = 'running' and p_status = 'done')
       or (m.status in ('new', 'quoted') and p_status = 'declined')) then
    raise exception 'A request that is % cannot be marked %.', m.status, coalesce(p_status, 'blank');
  end if;
  if p_status = 'declined' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why, so the franchise knows.'; end if;
  if char_length(coalesce(why, '')) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  update public.marketing_requests set status = p_status, admin_note = coalesce(why, admin_note), updated_at = now() where id = p_id returning * into m;
  perform public.lytmoz_log(p_actor, 'marketing.' || p_status, 'marketing_requests/' || p_id, jsonb_build_object('note', why));
  return public.lytmoz_marketing_row(m);
end $$;

-- ---------- 3. stock orders say which franchise sent them ----------
create or replace function public.lytmoz_stock_orders(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('pending', 'confirmed', 'rejected') then raise exception 'Unknown status.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'reference', f.reference, 'amount', f.amount, 'status', f.status, 'note', f.note,
      'created_at', f.created_at, 'confirmed_at', f.confirmed_at, 'franchise_id', f.franchise_id,
      'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) from public.profiles p where p.id = f.franchise_id),
      'country', (select p.franchise_country from public.profiles p where p.id = f.franchise_id),
      'lines', (select count(*) from public.franchise_product_order_items i where i.order_id = f.id),
      'pieces', (select coalesce(sum(i.qty), 0) from public.franchise_product_order_items i where i.order_id = f.id)) order by f.created_at desc, f.id desc)
    from (select * from public.franchise_product_orders where p_status is null or status = p_status order by created_at desc, id desc limit 200) f), '[]'::jsonb);
end $$;

-- ---------- 4. the franchise's manager at HQ ----------
create table if not exists public.lytmoz_franchise_managers (
  franchise_id uuid primary key references public.profiles(id) on delete cascade,
  manager_name text not null check (char_length(btrim(manager_name)) between 2 and 120),
  updated_at timestamptz not null default now()
);
alter table public.lytmoz_franchise_managers enable row level security;
revoke all on public.lytmoz_franchise_managers from public, anon, authenticated;
grant select on public.lytmoz_franchise_managers to authenticated;
drop policy if exists "a franchise sees its manager" on public.lytmoz_franchise_managers;
create policy "a franchise sees its manager" on public.lytmoz_franchise_managers for select to authenticated using (franchise_id = auth.uid() or public.is_admin());

-- p_name empty: no manager (requests then go to the owner)
create or replace function public.lytmoz_franchise_manager_set(p_key text, p_actor jsonb, p_franchise uuid, p_name text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare n text := nullif(btrim(coalesce(p_name, '')), '');
begin
  perform public.lytmoz_open(p_key);
  if not exists (select 1 from public.profiles where id = p_franchise and franchise) then raise exception 'Franchise not found.'; end if;
  if n is null then delete from public.lytmoz_franchise_managers where franchise_id = p_franchise;
  else
    if char_length(n) not between 2 and 120 then raise exception 'Check the manager''s name.'; end if;
    insert into public.lytmoz_franchise_managers (franchise_id, manager_name) values (p_franchise, n)
    on conflict (franchise_id) do update set manager_name = excluded.manager_name, updated_at = now();
  end if;
  perform public.lytmoz_log(p_actor, 'franchise.manager', 'profiles/' || p_franchise, jsonb_build_object('manager', n));
  return jsonb_build_object('franchise_id', p_franchise, 'manager', n);
end $$;

-- ---------- 5. tell HQ at once ----------
create table if not exists public.lytmoz_work_hook (
  id smallint primary key default 1 check (id = 1),
  url text not null check (url ~ '^https://[a-z0-9]{20}\.supabase\.co/functions/v1/biz-hook$'),
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.lytmoz_work_hook enable row level security;
revoke all on public.lytmoz_work_hook from public, anon, authenticated;
insert into public.lytmoz_work_hook (id, url) values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook') on conflict (id) do nothing;

create or replace function public.lytmoz_work_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text; part text;
begin
  part := case tg_table_name when 'marketing_requests' then 'marketing' when 'franchise_product_orders' then 'stock_orders' end;
  if part is null then return null; end if;
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
  -- only what HQ has to act on: a new request or stock order, and a quote the franchise accepted
  if not ((part = 'marketing' and new.status in ('new', 'accepted')) or (part = 'stock_orders' and new.status = 'pending')) then return null; end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', part, 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- a request is never blocked by the notice
  end;
  return null;
end $function$;
drop trigger if exists marketing_requests_to_hq on public.marketing_requests;
create trigger marketing_requests_to_hq after insert or update of status on public.marketing_requests for each row execute function public.lytmoz_work_notify();
drop trigger if exists franchise_product_orders_to_hq on public.franchise_product_orders;
create trigger franchise_product_orders_to_hq after insert or update of status on public.franchise_product_orders for each row execute function public.lytmoz_work_notify();

-- ---------- rights ----------
revoke all on function public.mr_new_request_only(), public.lytmoz_work_notify(), public.lytmoz_marketing_row(public.marketing_requests),
  public.lytmoz_franchises(text), public.lytmoz_marketing_requests(text, text), public.lytmoz_marketing_quote(text, jsonb, bigint, text),
  public.lytmoz_marketing_set(text, jsonb, bigint, text, text), public.lytmoz_franchise_manager_set(text, jsonb, uuid, text) from public, anon, authenticated;
grant execute on function public.lytmoz_franchises(text), public.lytmoz_marketing_requests(text, text), public.lytmoz_marketing_quote(text, jsonb, bigint, text),
  public.lytmoz_marketing_set(text, jsonb, bigint, text, text), public.lytmoz_franchise_manager_set(text, jsonb, uuid, text) to anon, authenticated;

commit;
