-- App 67: expose the read-only MOZLYT sales aggregate through the existing HQ business bridge.
-- Draft integration SQL for the Lytmoz HQ project (rfcyjjtujrgzneokjfmd).
-- Apply only after the MOZLYT source function has been reviewed and deployed.
begin;

do $$
declare
  current_actions jsonb;
begin
  select actions into current_actions
  from public.business_parts
  where business = 'mozlyt' and part = 'orders'
  for update;

  if current_actions is null then
    raise exception 'The MOZLYT orders business part is not configured.';
  end if;

  if exists (
    select 1 from jsonb_array_elements(current_actions) action
    where action->>'key' = 'aggregate'
  ) then
    raise exception 'The MOZLYT orders aggregate action already exists; inspect it before applying this change.';
  end if;

  update public.business_parts
  set actions = actions || jsonb_build_array(jsonb_build_object(
    'key', 'aggregate',
    'fn', 'lytmoz_sales_quantities',
    'label', 'Read sales quantities for forecasting',
    'changes', false,
    'args', jsonb_build_object(
      'p_from', jsonb_build_object('type', 'text', 'max', 10, 'label', 'Period start (YYYY-MM-DD)'),
      'p_to', jsonb_build_object('type', 'text', 'max', 10, 'label', 'Period end (YYYY-MM-DD)')
    )
  ))
  where business = 'mozlyt' and part = 'orders';
end $$;

commit;
