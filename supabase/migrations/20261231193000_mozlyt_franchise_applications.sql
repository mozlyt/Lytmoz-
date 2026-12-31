-- MOZLYT franchise applications in Lytmoz HQ (31 Dec 2026, owner's request: "kept where Lytmoz can manage them").
-- MOZLYT's door gains a part "Franchise applications (ID check)" (supabase/bridges/mozlyt/franchise-kyc.sql, run in the
-- MOZLYT database). A new application becomes work in Partners & Franchises (kind partners): staff see the AI check
-- (ID genuine, selfie matches the ID, name matches) and approve or decline with a note. The ID and selfie pictures
-- stay in MOZLYT; only the owner opens them there.
-- Additive: MOZLYT's description gains one part; nothing else changes.

begin;
do $$
declare np jsonb := $json${"key":"franchise_applications","label":"Franchise applications (ID check)","kind":"partners","target_minutes":2880,"list":{"fn":"lytmoz_franchise_applications","args":{"p_status":{"type":"choice","choices":["new","contacted","approved","rejected"],"optional":true,"label":"Status"}}},"item":{"id":"id","title":"title","status":"status","at":"created_at","open":{"field":"status","in":["new","contacted"]},"show":[["ai_report","AI check"],["face_match","Selfie matches the ID"],["name_match","Name matches the ID"],["documents","Sent"],["phone","WhatsApp"],["email","Email"],["country","Country"],["city","City or town"],["review_note","Note to the applicant"]]},"actions":[{"key":"review","label":"Approve or decline","fn":"lytmoz_franchise_application_review","changes":true,"args":{"p_id":{"type":"int","from":"id"},"p_decision":{"type":"choice","choices":["approve","decline"],"label":"Decision"},"p_note":{"type":"text","max":500,"optional":true,"label":"Note to the applicant (needed to decline)"}}}]}$json$; d jsonb; errs text[]; v int;
begin
  if not exists (select 1 from public.connected_businesses where key = 'mozlyt') then return; end if;
  select description into d from public.connected_businesses where key = 'mozlyt';
  d := jsonb_set(d, '{parts}', coalesce((select jsonb_agg(p) from jsonb_array_elements(d->'parts') p where p->>'key' <> 'franchise_applications'), '[]'::jsonb) || jsonb_build_array(np));
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'MOZLYT description problems: %', array_to_string(errs, ' '); end if;
  insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
  values ('mozlyt', np->>'key', btrim(np->>'label'), np->>'kind', null, np->'list', np->'item', coalesce(np->'actions', '[]'::jsonb), '{}', (np->>'target_minutes')::integer)
  on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
    item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  update public.connected_businesses set description = d, description_version = description_version + 1, updated_at = now() where key = 'mozlyt'
  returning description_version into v;
  insert into public.bridge_actions (business, part, action, ok, detail)
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'MOZLYT franchise applications with ID and selfie check in HQ (owner, 31 Dec 2026)'));
end $$;
commit;
