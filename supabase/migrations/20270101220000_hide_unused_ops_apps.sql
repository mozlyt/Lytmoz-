-- Operations & Supply step 3 (1 Jan 2027, owner's choice "Start step 3"): Kitchen Display (33), Manufacturing (27),
-- Shop Floor (28) and Product Lifecycle (64) are switched off, the same way the owner's own "Switch off" in
-- Security & Access Control > Applications does it: their permissions are refused to everyone but the owner, and
-- admin.html now takes switched-off apps out of every menu, home block and workspace button (the owner's too).
-- Nothing is deleted: their tables, records and position rights stay, and "Switch on" brings each one back.
begin;
do $$
declare a record;
begin
  for a in select * from public.gov_applications where app_no in (27, 28, 33, 64) and is_enabled for update loop
    update public.gov_applications set is_enabled = false, disabled_reason = 'Not used by MOZLYT or Lytmoz yet (owner''s choice, 1 Jan 2027)',
      updated_at = now() where app_no = a.app_no;
    perform public.gov_log('app.switch', 'allowed', 'warning', null, jsonb_build_object('app_no', a.app_no, 'app', a.name),
      jsonb_build_object('enabled', true), jsonb_build_object('enabled', false), 'Operations & Supply step 3: not used yet (owner''s choice, 1 Jan 2027)');
  end loop;
end $$;
commit;
