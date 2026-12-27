-- MOZLYT orders and bookings in Lytmoz HQ, 26 Dec 2026 (owner's decision: MOZLYT keeps no staff of its own; its daily
-- work is done in Lytmoz HQ, and MOZLYT's own admin stays the owner's private back office).
--  1. MOZLYT tells HQ at once about customer orders and bookings (supabase/bridges/mozlyt/orders-bookings-desk.sql),
--     through the biz-hook function, as it already does for franchise requests. bz_hook_part now answers for every
--     part of a connected business, not only franchise parts.
--  2. Work that belongs to no franchise (customer orders, bookings) goes to whoever has that job: with one person it
--     is theirs at once; with several, each gets an alert and one of them takes it; with nobody, the owner is alerted.
--     Franchise work keeps going to the franchise's manager (fm_route, unchanged), and live chats keep their own
--     hand-over alerts.
--  3. MOZLYT's description gains "MOZLYT bookings" (kind bookings: Appointments, App 13). A booking is open work only
--     while it needs a person: no therapist accepted, the team is not full, or the payment has to be confirmed.
--  4. Alerts about Appointments open the Appointments app.
-- Additive: two functions replaced (bz_hook_part, fm_app_link), one new function and trigger, the description updated.

begin;

-- ---------- 1. the hook answers for every part ----------
create or replace function public.bz_hook_part(business_ text, part_ text)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('door_url', b.door_url, 'door_public_key', b.door_public_key, 'fn', p.list_spec->>'fn', 'name', b.name)
    from public.connected_businesses b join public.business_parts p on p.business = b.key
   where b.key = business_ and p.part = part_ and b.enabled;
$$;

-- ---------- 4. where an alert opens ----------
create or replace function public.fm_app_link(app_no_ smallint)
 returns text language sql immutable set search_path to '' as $$
  select case app_no_ when 19 then 'sl' when 15 then 'hd' when 59 then 'socialmedia' when 79 then 'partners' when 13 then 'ap' else null end;
$$;

-- ---------- 2. work for no franchise goes to whoever has the job ----------
create or replace function public.jr_route()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare c public.wr_cards; k public.work_kinds; lab text; app text; biz text; holders uuid[]; n int; o record;
begin
  select * into c from public.wr_cards where id = new.card_id;
  if not found or not c.open or c.account_ref is not null then return null; end if;   -- franchise work: fm_route
  k := public.bz_part_kind(c.business, c.part);
  if k.app_no is null or k.kind = 'conversations' then return null; end if;   -- live chats keep their own hand-over alerts
  select label into lab from public.business_parts where business = c.business and part = c.part;
  select name into app from public.gov_applications where app_no = k.app_no;
  select name into biz from public.connected_businesses where key = c.business;
  if new.event = 'reopened' and c.assigned_to is not null then
    perform public.nc_notify(c.assigned_to, 'Back with you: ' || c.title, biz || ' ' || lower(lab) || ': this needs you again. Open ' || app || '.', app, public.fm_app_link(k.app_no), 'high');
    return null;
  end if;
  if c.assigned_to is not null then return null; end if;
  select array_agg(p.id order by p.id) into holders from public.profiles p
   where p.role <> 'admin' and public.ap_active_staff(p.id) and public.bz_can_for(p.id, c.business, c.part);
  n := coalesce(array_length(holders, 1), 0);
  if n = 1 then
    update public.wr_cards set assigned_to = holders[1], assigned_at = now() where id = c.id;
    insert into public.wr_events (card_id, business, part, event, detail)
    values (c.id, c.business, c.part, 'assigned', jsonb_build_object('to', holders[1], 'why', 'Only person with the job "' || k.label || '"', 'automatic', true));
    perform public.nc_notify(holders[1], 'New from ' || biz || ': ' || lab, c.title || '. You handle ' || lower(k.label) || ', so it is yours. Open ' || app || '.', app, public.fm_app_link(k.app_no), 'high');
  elsif n > 1 then
    for i in 1 .. n loop
      perform public.nc_notify(holders[i], 'New from ' || biz || ': ' || lab, c.title || '. Open ' || app || ' and tap Take it, unless someone already has.', app, public.fm_app_link(k.app_no), 'high');
    end loop;
  else
    for o in select id from public.profiles where role = 'admin' loop
      perform public.nc_notify(o.id, 'New from ' || biz || ': ' || lab, c.title || '. Nobody has the job "' || k.label || '" yet, so this comes to you. Open ' || app || '.', app, public.fm_app_link(k.app_no), 'high');
    end loop;
  end if;
  return null;
end $$;
drop trigger if exists wr_events_job_route on public.wr_events;
create trigger wr_events_job_route after insert on public.wr_events for each row when (new.event in ('arrived', 'reopened')) execute function public.jr_route();
revoke all on function public.jr_route() from public, anon, authenticated;

-- ---------- 3. MOZLYT's description, version 3 (supabase/bridges/mozlyt/description.json) ----------
do $$
declare d jsonb := $json${"name":"MOZLYT","about":"Written from the MOZLYT door (supabase/bridges/mozlyt/door.sql, franchise-desk.sql and orders-bookings-desk.sql) the way Studio will draft it: each part, the kind of work it is, how to list it and what may be done.","summary":{"fn":"lytmoz_summary"},"parts":[{"key":"orders","label":"Customer orders","kind":"orders","target_minutes":240,"list":{"fn":"lytmoz_orders","args":{"p_status":{"type":"choice","choices":["new","confirmed","paid","delivered","cancelled"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"customer_name","status":"status","at":"created_at","amount":"total","open":{"field":"status","in":["new","confirmed","paid"]},"show":[["customer_phone","Phone"],["address","Address"],["delivery_method","Delivery"],["seller","Seller"],["franchise","Franchise"],["payment_ref","Payment reference"],["notes","Notes"]]},"summary":["orders_new","orders_open"],"actions":[{"key":"set","label":"Update the order","fn":"lytmoz_order_set","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_status":{"type":"choice","choices":["confirmed","paid","delivered","cancelled"],"label":"Move to"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note (a reason is needed to cancel)"}}}]},{"key":"bookings","label":"MOZLYT bookings","kind":"bookings","target_minutes":60,"list":{"fn":"lytmoz_bookings","args":{"p_status":{"type":"choice","choices":["new","confirmed","done","cancelled"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"title","status":"status","at":"created_at","amount":"price","open":{"field":"needs_person","in":["true"]},"show":[["needs","Needs"],["when","When"],["place","Where"],["customer_phone","Phone"],["team","Team"],["therapists","Therapists"],["free_therapists","Free therapists to call"],["guests","Guests"],["franchise","Franchise"],["notes","Customer's notes"],["note","Notes so far"]]},"actions":[{"key":"retry","label":"Offer it to therapists again","fn":"lytmoz_booking_retry","changes":true,"args":{"p_id":{"type":"int","from":"id"}}},{"key":"add","label":"Add a therapist","fn":"lytmoz_booking_add","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_phone":{"type":"text","max":30,"label":"The therapist's phone number"}}},{"key":"set","label":"Confirm or cancel","fn":"lytmoz_booking_set","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_status":{"type":"choice","choices":["confirmed","cancelled"],"label":"Move to"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note (a reason is needed to cancel)"}}},{"key":"done","label":"Mark done","fn":"lytmoz_booking_done","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_amount":{"type":"int","optional":true,"label":"Amount the customer paid (leave empty to use the price)"}}}]},{"key":"stock_orders","label":"Franchise stock orders","kind":"business_orders","target_minutes":1440,"list":{"fn":"lytmoz_stock_orders","args":{"p_status":{"type":"choice","choices":["pending","confirmed","rejected"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"franchise","status":"status","at":"created_at","amount":"amount","open":{"field":"status","in":["pending"]},"show":[["reference","Reference"],["country","Country"],["lines","Lines"],["pieces","Pieces"],["note","Note"]],"account":"franchise_id"},"summary":["stock_orders_pending"],"actions":[{"key":"decide","label":"Confirm or reject","fn":"lytmoz_stock_order_decide","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_confirm":{"type":"bool","label":"Confirm (credits the franchise's capital)"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note (a reason is needed to reject)"}}}]},{"key":"support","label":"Customer chats","kind":"conversations","target_minutes":240,"list":{"fn":"lytmoz_support_threads"},"item":{"id":"user_id","title":"name","at":"last_at","open":{"field":"waiting","in":["true"]},"show":[["last","Last message"],["phone","Phone"],["email","Email"],["unread","Unread"]]},"summary":["chats_unread"],"actions":[{"key":"open","label":"Open the conversation","fn":"lytmoz_support_thread","changes":true,"args":{"p_user":{"type":"uuid","from":"user_id"}}},{"key":"reply","label":"Reply","fn":"lytmoz_support_reply","changes":true,"args":{"p_user":{"type":"uuid","from":"user_id"},"p_body":{"type":"text","max":1000,"label":"Reply"}}}]},{"key":"marketing","label":"Franchise marketing requests","kind":"content","target_minutes":1440,"list":{"fn":"lytmoz_marketing_requests","args":{"p_status":{"type":"choice","choices":["new","quoted","accepted","running","done","declined"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"title","status":"status","at":"created_at","account":"franchise_id","open":{"field":"status","in":["new","accepted","running"]},"show":[["franchise","Franchise"],["country","Country"],["service","What they need"],["what_to_promote","What to promote"],["budget_note","Budget or timing"],["quote","Quote sent"],["note","Note to the franchise"]]},"actions":[{"key":"quote","label":"Send the quote","fn":"lytmoz_marketing_quote","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_quote":{"type":"text","max":1000,"label":"Quote: price and what it covers"}}},{"key":"set","label":"Update the request","fn":"lytmoz_marketing_set","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_status":{"type":"choice","choices":["running","done","declined"],"label":"Move to"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note to the franchise (needed to decline)"}}}]},{"key":"franchises","label":"MOZLYT franchises","kind":"partners","list":{"fn":"lytmoz_franchises","directory":true},"item":{"id":"id","title":"name","status":"status","at":"joined","code":"code","country":"country","contact":"contact","phone":"phone","email":"email"},"actions":[{"key":"manager","label":"Tell the franchise who its manager is","fn":"lytmoz_franchise_manager_set","changes":true,"args":{"p_franchise":{"type":"uuid","from":"id"},"p_name":{"type":"text","max":120,"optional":true,"label":"Manager's name"}}}]}]}$json$::jsonb; errs text[]; p jsonb; keep jsonb; v int;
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
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'MOZLYT orders and bookings in HQ (owner, 26 Dec 2026)'));
end $$;

commit;
