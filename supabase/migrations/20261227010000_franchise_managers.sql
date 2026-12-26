-- Franchise managers, 26 Dec 2026 (owner's request): what a franchise asks for lands in the right HQ app, with the
-- franchise's own manager.
--  1. Partners & Franchises (App 79) lists every MOZLYT franchise, read from MOZLYT through its door (part "franchises",
--     a directory: it fills hq_partners, it makes no work cards). Each franchise gets a manager (manager_id), picked by
--     the owner or someone with connections.assign. One manager can look after several franchises.
--  2. Work Router cards remember which franchise they belong to (account_ref, from the part's "account" field).
--  3. When a franchise's request or stock order arrives (or comes back, e.g. the franchise accepted a quote), it goes
--     straight to that franchise's manager with a phone alert (hq_notifications, which sends the push). With no manager,
--     or a manager who does not have that job yet, it stays "to take" and the owner is alerted.
--  4. MOZLYT tells HQ at once through the new biz-hook function (bz_hook_ok / bz_hook_part, service role only), with
--     the key MOZLYT already holds for HQ (the live chat key, fingerprint copied from chat_ai_settings).
--  5. MOZLYT's description gains "Franchise marketing requests" (kind content: Social Media, App 59) and
--     "MOZLYT franchises" (kind partners: App 79); stock orders now say which franchise sent them.
-- Additive except wr_sync, which keeps its behaviour and also records account_ref and hands directory parts over.

begin;

-- ---------- columns ----------
alter table public.hq_partners
  add column if not exists connected_business text references public.connected_businesses(key) on delete set null,
  add column if not exists connected_ref text check (connected_ref is null or char_length(connected_ref) between 1 and 200),
  add column if not exists country text check (country is null or country ~ '^[A-Z]{2}$'),
  add column if not exists manager_id uuid references public.profiles(id) on delete set null,
  add column if not exists connected_seen_at timestamptz;
create unique index if not exists hq_partners_connected_idx on public.hq_partners (connected_business, connected_ref) where connected_ref is not null;
create index if not exists hq_partners_manager_idx on public.hq_partners (manager_id) where manager_id is not null;

alter table public.wr_cards add column if not exists account_ref text check (account_ref is null or char_length(account_ref) between 1 and 200);
create index if not exists wr_cards_account_idx on public.wr_cards (business, account_ref) where account_ref is not null;

alter table public.connected_businesses add column if not exists hook_hash text check (hook_hash is null or hook_hash ~ '^[0-9a-f]{64}$');
update public.connected_businesses set hook_hash = (select hook_hash from public.chat_ai_settings where id = 1) where key = 'mozlyt' and hook_hash is null;

-- ---------- directory parts fill Partners & Franchises ----------
create or replace function public.fm_directory_sync(business_ text, part_ text, items_ jsonb)
 returns integer language plpgsql volatile security definer set search_path to '' as $$
declare p public.business_parts; m jsonb; it jsonb; ref text; nm text; st text; cc text; code text; n int := 0; pid bigint; fresh boolean;
begin
  select * into p from public.business_parts where business = business_ and part = part_;
  if not found or jsonb_typeof(items_) <> 'array' then return 0; end if;
  m := p.item_map;
  for it in select * from jsonb_array_elements(items_) limit 1000 loop
    ref := left(it->>(m->>'id'), 200);
    if ref is null or ref = '' then continue; end if;
    nm := left(coalesce(nullif(btrim(it->>(m->>'title')), ''), 'Franchise ' || left(ref, 8)), 160);
    if char_length(nm) < 2 then nm := 'Franchise ' || left(ref, 8); end if;
    st := coalesce(it->>(m->>'status'), 'active'); if st not in ('prospect', 'active', 'paused', 'closed') then st := 'active'; end if;
    cc := upper(nullif(btrim(it->>(m->>'country')), '')); if cc !~ '^[A-Z]{2}$' then cc := null; end if;
    select id into pid from public.hq_partners where connected_business = business_ and connected_ref = ref;
    fresh := not found;
    if fresh then
      code := upper(regexp_replace(left(business_, 6) || '-' || coalesce(nullif(it->>(m->>'code'), ''), left(ref, 8)), '[^A-Za-z0-9._-]', '', 'g'));
      code := left(code, 32);
      if exists (select 1 from public.hq_partners where partner_code = code) then code := left(code, 26) || '-' || upper(left(md5(ref), 5)); end if;
      insert into public.hq_partners (partner_code, name, kind, contact_name, email, phone, territory, agreement_status, status, notes,
        connected_business, connected_ref, country, connected_seen_at)
      values (code, nm, 'franchise', left(coalesce(it->>(m->>'contact'), ''), 140),
        case when (it->>(m->>'email')) ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then left(it->>(m->>'email'), 254) end,
        left(coalesce(it->>(m->>'phone'), ''), 40), coalesce(cc, ''), 'active', st,
        'Connected from ' || (select name from public.connected_businesses where key = business_) || '. Name, country and status update from there.',
        business_, ref, cc, now())
      returning id into pid;
      insert into public.hq_partner_events (partner_id, event_type, detail) values (pid, 'partner_connected', jsonb_build_object('business', business_, 'status', st));
    else
      update public.hq_partners set name = nm, status = st, country = coalesce(cc, country), connected_seen_at = now(), updated_at = now(),
        contact_name = left(coalesce(nullif(it->>(m->>'contact'), ''), contact_name), 140), phone = left(coalesce(nullif(it->>(m->>'phone'), ''), phone), 40)
       where id = pid;
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- wr_sync: unchanged, plus account_ref and directory parts ----------
create or replace function public.wr_sync(business_ text, part_ text, items_ jsonb, complete_ boolean)
 returns integer language plpgsql volatile security definer set search_path to '' as $$
declare p public.business_parts; m jsonb; it jsonb; sid text; is_open boolean; rule jsonb; v text; c public.wr_cards; n int := 0;
  mins integer; seen text[] := '{}'; at_ timestamptz; acc text;
begin
  select * into p from public.business_parts where business = business_ and part = part_;
  if not found or jsonb_typeof(items_) <> 'array' then return 0; end if;
  if coalesce((p.list_spec->>'directory')::boolean, false) then return public.fm_directory_sync(business_, part_, items_); end if;
  m := p.item_map; rule := m->'open';
  mins := coalesce(p.target_minutes, (public.bz_part_kind(business_, part_)).target_minutes);
  for it in select * from jsonb_array_elements(items_) limit 1000 loop
    sid := left(it->>(m->>'id'), 200);
    if sid is null or sid = '' then continue; end if;
    seen := seen || sid;
    v := it->>(rule->>'field');
    is_open := case when rule is null then true
      when rule ? 'in' then v in (select jsonb_array_elements_text(rule->'in'))
      when rule ? 'not_in' then v is null or v not in (select jsonb_array_elements_text(rule->'not_in'))
      when rule ? 'gt' then coalesce(v ~ '^-?[0-9.]+$' and v::numeric > (rule->>'gt')::numeric, false) else true end;
    at_ := case when (it->>(m->>'at')) ~ '^\d{4}-\d{2}-\d{2}' then (it->>(m->>'at'))::timestamptz end;
    acc := case when m ? 'account' then nullif(left(it->>(m->>'account'), 200), '') end;
    select * into c from public.wr_cards where business = business_ and part = part_ and source_id = sid for update;
    if not found then
      insert into public.wr_cards (business, part, source_id, title, status, amount, source_at, open, opened_at, due_at, closed_at, account_ref)
      values (business_, part_, sid, left(coalesce(nullif(btrim(it->>(m->>'title')), ''), 'Item ' || sid), 200), left(it->>(m->>'status'), 60),
        case when (it->>(m->>'amount')) ~ '^-?[0-9]+(\.[0-9]+)?$' then (it->>(m->>'amount'))::numeric end, at_, is_open,
        coalesce(at_, now()), coalesce(at_, now()) + make_interval(mins => mins), case when not is_open then now() end, acc)
      returning * into c;
      insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, case when is_open then 'arrived' else 'seen_closed' end, '{}'::jsonb);
    else
      update public.wr_cards set title = left(coalesce(nullif(btrim(it->>(m->>'title')), ''), title), 200), status = left(it->>(m->>'status'), 60),
        last_seen = now(), open = is_open, account_ref = coalesce(acc, account_ref),
        opened_at = case when is_open and not c.open then now() else opened_at end,
        due_at = case when is_open and not c.open then now() + make_interval(mins => mins) else due_at end,
        escalation = case when is_open and not c.open then 0 else escalation end,
        closed_at = case when not is_open and c.open then now() when is_open then null else closed_at end
       where id = c.id;
      if c.open and not is_open then insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, 'closed', jsonb_build_object('status', it->>(m->>'status')));
      elsif is_open and not c.open then insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, 'reopened', '{}'::jsonb); end if;
    end if;
    n := n + 1;
  end loop;
  if complete_ then -- an unfiltered list: open cards no longer listed are finished in the business
    with gone as (update public.wr_cards set open = false, closed_at = now() where business = business_ and part = part_ and open and not (source_id = any(seen)) returning id)
    insert into public.wr_events (card_id, business, part, event) select id, business_, part_, 'gone' from gone;
  end if;
  return n;
end $$;

-- ---------- route a franchise's work to its manager ----------
create or replace function public.fm_app_link(app_no_ smallint)
 returns text language sql immutable set search_path to '' as $$
  select case app_no_ when 19 then 'sl' when 15 then 'hd' when 59 then 'socialmedia' when 79 then 'partners' else null end;
$$;

create or replace function public.fm_route()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare c public.wr_cards; f public.hq_partners; k public.work_kinds; lab text; app text; who text; o record;
begin
  select * into c from public.wr_cards where id = new.card_id;
  if not found or not c.open or c.account_ref is null then return null; end if;
  select * into f from public.hq_partners where connected_business = c.business and connected_ref = c.account_ref;
  if not found then return null; end if;   -- not a known franchise yet: the card waits "to take" as before
  k := public.bz_part_kind(c.business, c.part);
  select label into lab from public.business_parts where business = c.business and part = c.part;
  select name into app from public.gov_applications where app_no = k.app_no;
  if new.event = 'reopened' and c.assigned_to is not null then
    perform public.nc_notify(c.assigned_to, 'Back with you: ' || c.title, f.name || ' answered. Open ' || app || ' to carry on.', app, public.fm_app_link(k.app_no), 'high');
    return null;
  end if;
  if c.assigned_to is not null then return null; end if;
  if f.manager_id is not null and public.bz_can_for(f.manager_id, c.business, c.part) then
    update public.wr_cards set assigned_to = f.manager_id, assigned_at = now() where id = c.id;
    insert into public.wr_events (card_id, business, part, event, detail)
    values (c.id, c.business, c.part, 'assigned', jsonb_build_object('to', f.manager_id, 'why', 'Franchise manager of ' || f.name, 'automatic', true));
    perform public.nc_notify(f.manager_id, 'New from ' || f.name || ': ' || lab, c.title || '. You manage this franchise, so it is yours. Open ' || app || '.', app, public.fm_app_link(k.app_no), 'high');
  else
    who := case when f.manager_id is null then f.name || ' has no manager yet, so this comes to you.'
      else coalesce((select nullif(name, '') from public.profiles where id = f.manager_id), 'Its manager') || ' manages ' || f.name || ' but does not have the job "' || k.label || '" yet, so this comes to you.' end;
    for o in select id from public.profiles where role = 'admin' loop
      perform public.nc_notify(o.id, 'New from ' || f.name || ': ' || lab, c.title || '. ' || who || ' Open ' || app || '.', app, public.fm_app_link(k.app_no), 'high');
    end loop;
  end if;
  return null;
end $$;
drop trigger if exists wr_events_franchise_route on public.wr_events;
create trigger wr_events_franchise_route after insert on public.wr_events for each row when (new.event in ('arrived', 'reopened')) execute function public.fm_route();

-- ---------- Partners & Franchises: the franchise list and its managers ----------
create or replace function public.fm_can_pick()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid())) and public.has_permission('connections.assign'));
$$;

create or replace function public.fm_franchises()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare pick boolean := public.fm_can_pick();
begin
  if not public.pf_can('view') then raise exception 'You cannot open Partners & Franchises.' using errcode = '42501'; end if;
  return jsonb_build_object('can_pick', pick, 'owner', public.is_admin(),
    'businesses', (select coalesce(jsonb_agg(jsonb_build_object('business', b.key, 'name', b.name, 'part', p.part, 'can_refresh', public.bz_can(b.key, p.part))), '[]'::jsonb)
       from public.connected_businesses b join public.business_parts p on p.business = b.key where b.enabled and coalesce((p.list_spec->>'directory')::boolean, false)),
    'franchises', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'code', x.partner_code, 'country', x.country, 'status', x.status,
        'business', x.connected_business, 'business_name', (select name from public.connected_businesses where key = x.connected_business), 'ref', x.connected_ref,
        'contact', x.contact_name, 'phone', x.phone, 'email', x.email, 'seen_at', x.connected_seen_at, 'created_at', x.created_at,
        'manager_id', x.manager_id, 'manager', (select coalesce(nullif(pr.name, ''), pr.email) from public.profiles pr where pr.id = x.manager_id),
        'work', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'status', c.status, 'label', bp.label, 'app_no', k.app_no, 'app', a.name,
                   'link', public.fm_app_link(k.app_no), 'assignee', (select name from public.profiles where id = c.assigned_to), 'opened_at', c.opened_at,
                   'overdue', c.due_at < now()) order by c.opened_at desc), '[]'::jsonb)
                 from public.wr_cards c join public.business_parts bp on bp.business = c.business and bp.part = c.part
                 join public.work_kinds k on k.kind = coalesce(bp.kind_override, bp.described_kind) join public.gov_applications a on a.app_no = k.app_no
                where c.business = x.connected_business and c.account_ref = x.connected_ref and c.open),
        'jobs_missing', case when x.manager_id is null then '[]'::jsonb else (select coalesce(jsonb_agg(distinct k.label), '[]'::jsonb)
                 from public.business_parts bp join public.work_kinds k on k.kind = coalesce(bp.kind_override, bp.described_kind)
                where bp.business = x.connected_business and bp.item_map ? 'account' and not public.bz_can_for(x.manager_id, bp.business, bp.part)) end)
        order by x.country nulls last, x.name), '[]'::jsonb)
       from public.hq_partners x where x.connected_ref is not null),
    'people', case when pick then (select coalesce(jsonb_agg(jsonb_build_object('id', pr.id, 'name', coalesce(nullif(pr.name, ''), pr.email), 'owner', pr.role = 'admin')
        order by pr.role = 'admin' desc, pr.name), '[]'::jsonb)
       from public.profiles pr where pr.role = 'admin' or public.ap_active_staff(pr.id)) else '[]'::jsonb end);
end $$;

-- pick (or clear) a franchise's manager; their open, unowned work moves to them, and so does work the old manager held
create or replace function public.fm_set_manager(partner_id_ bigint, person_ uuid)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare f public.hq_partners; old uuid; moved int := 0; c record; nm text;
begin
  if not public.fm_can_pick() then raise exception 'Only the owner or a work manager picks franchise managers.' using errcode = '42501'; end if;
  select * into f from public.hq_partners where id = partner_id_ for update;
  if not found or f.connected_ref is null then raise exception 'That franchise is not connected.'; end if;
  if person_ is not null and not exists (select 1 from public.profiles pr where pr.id = person_ and (pr.role = 'admin' or public.ap_active_staff(pr.id))) then
    raise exception 'Pick someone who works at Lytmoz.'; end if;
  old := f.manager_id;
  if old is not distinct from person_ then return jsonb_build_object('ok', true, 'moved', 0, 'ref', f.connected_ref, 'business', f.connected_business, 'manager', (select name from public.profiles where id = person_)); end if;
  update public.hq_partners set manager_id = person_, updated_by = auth.uid(), updated_at = now() where id = f.id;
  insert into public.hq_partner_events (partner_id, event_type, detail, actor) values (f.id, 'manager_set', jsonb_build_object('from', old, 'to', person_), auth.uid());
  if person_ is not null then
    for c in select * from public.wr_cards w where w.business = f.connected_business and w.account_ref = f.connected_ref and w.open
               and (w.assigned_to is null or w.assigned_to = old) and public.bz_can_for(person_, w.business, w.part) loop
      update public.wr_cards set assigned_to = person_, assigned_at = now() where id = c.id;
      insert into public.wr_events (card_id, business, part, event, actor, detail)
      values (c.id, c.business, c.part, 'assigned', auth.uid(), jsonb_build_object('to', person_, 'why', 'New manager of ' || f.name));
      moved := moved + 1;
    end loop;
    perform public.nc_notify(person_, 'You now manage ' || f.name, 'Its requests and stock orders come straight to you' || case when moved > 0 then ', starting with ' || moved || ' open now.' else '.' end,
      'Partners & Franchises', 'partners', 'normal');
  end if;
  select coalesce(nullif(name, ''), email) into nm from public.profiles where id = person_;
  return jsonb_build_object('ok', true, 'moved', moved, 'ref', f.connected_ref, 'business', f.connected_business, 'manager', nm);
end $$;

-- ---------- for the biz-hook function (service role) ----------
create or replace function public.bz_hook_ok(business_ text, key_ text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce(char_length(key_) between 40 and 200 and exists (select 1 from public.connected_businesses b where b.key = business_ and b.enabled
    and b.hook_hash = encode(extensions.digest(convert_to(key_, 'UTF8'), 'sha256'), 'hex')), false);
$$;

create or replace function public.bz_hook_part(business_ text, part_ text)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('door_url', b.door_url, 'door_public_key', b.door_public_key, 'fn', p.list_spec->>'fn', 'name', b.name)
    from public.connected_businesses b join public.business_parts p on p.business = b.key
   where b.key = business_ and p.part = part_ and b.enabled and p.item_map ? 'account';
$$;

revoke all on function public.fm_directory_sync(text, text, jsonb), public.fm_route(), public.bz_hook_ok(text, text), public.bz_hook_part(text, text) from public, anon, authenticated;
grant execute on function public.bz_hook_ok(text, text), public.bz_hook_part(text, text) to service_role;
revoke all on function public.fm_franchises(), public.fm_set_manager(bigint, uuid), public.fm_can_pick() from public, anon;
grant execute on function public.fm_franchises(), public.fm_set_manager(bigint, uuid), public.fm_can_pick() to authenticated;

-- ---------- MOZLYT's description, version 2 (supabase/bridges/mozlyt/description.json) ----------
do $$
declare d jsonb := $json${"name":"MOZLYT","about":"Written from the MOZLYT door (supabase/bridges/mozlyt/door.sql and franchise-desk.sql) the way Studio will draft it: each part, the kind of work it is, how to list it and what may be done.","summary":{"fn":"lytmoz_summary"},"parts":[{"key":"orders","label":"Customer orders","kind":"orders","target_minutes":240,"list":{"fn":"lytmoz_orders","args":{"p_status":{"type":"choice","choices":["new","confirmed","paid","delivered","cancelled"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"customer_name","status":"status","at":"created_at","amount":"total","open":{"field":"status","in":["new","confirmed","paid"]},"show":[["customer_phone","Phone"],["address","Address"],["delivery_method","Delivery"],["seller","Seller"],["franchise","Franchise"],["payment_ref","Payment reference"],["notes","Notes"]]},"summary":["orders_new","orders_open"],"actions":[{"key":"set","label":"Update the order","fn":"lytmoz_order_set","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_status":{"type":"choice","choices":["confirmed","paid","delivered","cancelled"],"label":"Move to"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note (a reason is needed to cancel)"}}}]},{"key":"stock_orders","label":"Franchise stock orders","kind":"business_orders","target_minutes":1440,"list":{"fn":"lytmoz_stock_orders","args":{"p_status":{"type":"choice","choices":["pending","confirmed","rejected"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"franchise","status":"status","at":"created_at","amount":"amount","open":{"field":"status","in":["pending"]},"show":[["reference","Reference"],["country","Country"],["lines","Lines"],["pieces","Pieces"],["note","Note"]],"account":"franchise_id"},"summary":["stock_orders_pending"],"actions":[{"key":"decide","label":"Confirm or reject","fn":"lytmoz_stock_order_decide","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_confirm":{"type":"bool","label":"Confirm (credits the franchise's capital)"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note (a reason is needed to reject)"}}}]},{"key":"support","label":"Customer chats","kind":"conversations","target_minutes":240,"list":{"fn":"lytmoz_support_threads"},"item":{"id":"user_id","title":"name","at":"last_at","open":{"field":"waiting","in":["true"]},"show":[["last","Last message"],["phone","Phone"],["email","Email"],["unread","Unread"]]},"summary":["chats_unread"],"actions":[{"key":"open","label":"Open the conversation","fn":"lytmoz_support_thread","changes":true,"args":{"p_user":{"type":"uuid","from":"user_id"}}},{"key":"reply","label":"Reply","fn":"lytmoz_support_reply","changes":true,"args":{"p_user":{"type":"uuid","from":"user_id"},"p_body":{"type":"text","max":1000,"label":"Reply"}}}]},{"key":"marketing","label":"Franchise marketing requests","kind":"content","target_minutes":1440,"list":{"fn":"lytmoz_marketing_requests","args":{"p_status":{"type":"choice","choices":["new","quoted","accepted","running","done","declined"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"title","status":"status","at":"created_at","account":"franchise_id","open":{"field":"status","in":["new","accepted","running"]},"show":[["franchise","Franchise"],["country","Country"],["service","What they need"],["what_to_promote","What to promote"],["budget_note","Budget or timing"],["quote","Quote sent"],["note","Note to the franchise"]]},"actions":[{"key":"quote","label":"Send the quote","fn":"lytmoz_marketing_quote","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_quote":{"type":"text","max":1000,"label":"Quote: price and what it covers"}}},{"key":"set","label":"Update the request","fn":"lytmoz_marketing_set","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_status":{"type":"choice","choices":["running","done","declined"],"label":"Move to"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note to the franchise (needed to decline)"}}}]},{"key":"franchises","label":"MOZLYT franchises","kind":"partners","list":{"fn":"lytmoz_franchises","directory":true},"item":{"id":"id","title":"name","status":"status","at":"joined","code":"code","country":"country","contact":"contact","phone":"phone","email":"email"},"actions":[{"key":"manager","label":"Tell the franchise who its manager is","fn":"lytmoz_franchise_manager_set","changes":true,"args":{"p_franchise":{"type":"uuid","from":"id"},"p_name":{"type":"text","max":120,"optional":true,"label":"Manager's name"}}}]}]}$json$::jsonb; errs text[]; p jsonb; keep jsonb; v int;
begin
  if not exists (select 1 from public.connected_businesses where key = 'mozlyt') then return; end if;
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'MOZLYT description problems: %', array_to_string(errs, ' '); end if;
  select coalesce(jsonb_object_agg(part, kind_override), '{}'::jsonb) into keep from public.business_parts where business = 'mozlyt' and kind_override is not null;
  for p in select * from jsonb_array_elements(d->'parts') loop
    insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
    values ('mozlyt', p->>'key', btrim(p->>'label'), p->>'kind', keep->>(p->>'key'), p->'list', p->'item', coalesce(p->'actions', '[]'::jsonb),
      coalesce((select array_agg(x) from jsonb_array_elements_text(coalesce(p->'summary', '[]'::jsonb)) x), '{}'), (p->>'target_minutes')::integer)
    on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
      item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  end loop;
  update public.connected_businesses set description = d, description_version = description_version + 1, updated_at = now() where key = 'mozlyt'
  returning description_version into v;
  insert into public.bridge_actions (business, part, action, ok, detail)
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'Franchise managers (owner, 26 Dec 2026)'));
end $$;

commit;
