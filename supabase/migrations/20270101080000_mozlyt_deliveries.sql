-- MOZLYT deliveries in Lytmoz HQ's Shipping & Delivery (1 Jan 2027, owner's choice: "Start with deliveries", step 1 of the
-- Operations & Supply plan). MOZLYT's door gains a part "MOZLYT deliveries" (supabase/bridges/mozlyt/deliveries-desk.sql,
-- run in the MOZLYT database). A delivery is open work in Shipping & Delivery (App 66, kind deliveries, right
-- deliveries.manage) only while it needs a person: no rider yet, the rider has not answered for 15 minutes, a rider
-- reported a problem, or it is not delivered 4 hours after it was made. Staff can send it to a rider by phone number or
-- write what was done about a rider's problem. With nobody holding deliveries.manage, the alerts come to the owner.
-- Riders and the Rider app stay in MOZLYT; cancelling stays with the franchise.
-- Additive: MOZLYT's description gains one part, and alerts about Shipping & Delivery open that app.
begin;

-- ---------- where an alert opens: Shipping & Delivery added ----------
create or replace function public.fm_app_link(app_no_ smallint)
 returns text language sql immutable set search_path to '' as $$
  select case app_no_ when 19 then 'sl' when 15 then 'hd' when 59 then 'socialmedia' when 79 then 'partners' when 13 then 'ap'
    when 66 then 'shippingdelivery' else null end;
$$;

-- ---------- MOZLYT's description gains "MOZLYT deliveries" ----------
do $$
declare np jsonb := $json${"key":"deliveries","label":"MOZLYT deliveries","kind":"deliveries","target_minutes":60,"list":{"fn":"lytmoz_deliveries","args":{"p_status":{"type":"choice","choices":["new","offered","accepted","to_pickup","picked_up","out","delivered","cancelled"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"title","status":"status","at":"created_at","amount":"fee","open":{"field":"needs_person","in":["true"]},"show":[["needs","Needs"],["items","Items"],["address","Deliver to"],["customer_phone","Customer's phone"],["rider","Rider"],["free_riders","Riders you can send it to"],["vehicle","Vehicle"],["stage_times","Times"],["franchise","Franchise"],["note","Customer's note"],["hq_note","Notes so far"]]},"actions":[{"key":"send","label":"Send to a rider","fn":"lytmoz_delivery_send","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_phone":{"type":"text","max":30,"label":"The rider's phone number"}}},{"key":"handled","label":"Problem handled","fn":"lytmoz_delivery_handled","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_note":{"type":"text","max":500,"label":"What was done about it"}}}]}$json$; d jsonb; errs text[]; v integer;
begin
  if not exists (select 1 from public.connected_businesses where key = 'mozlyt') then return; end if;
  select description into d from public.connected_businesses where key = 'mozlyt';
  d := jsonb_set(d, '{parts}', coalesce((select jsonb_agg(p) from jsonb_array_elements(d->'parts') p where p->>'key' <> 'deliveries'), '[]'::jsonb) || jsonb_build_array(np));
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'MOZLYT description problems: %', array_to_string(errs, ' '); end if;
  insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
  values ('mozlyt', np->>'key', btrim(np->>'label'), np->>'kind', null, np->'list', np->'item', coalesce(np->'actions', '[]'::jsonb), '{}', (np->>'target_minutes')::integer)
  on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
    item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  update public.connected_businesses set description = d, description_version = description_version + 1, updated_at = now() where key = 'mozlyt'
  returning description_version into v;
  insert into public.bridge_actions (business, part, action, ok, detail)
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'MOZLYT deliveries in Shipping & Delivery (owner, 1 Jan 2027)'));
end $$;

commit;
