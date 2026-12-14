-- App 67: privacy-safe, read-only MOZLYT sales-quantity projection.
-- Draft integration SQL for the MOZLYT source project (ziaoopnwhmmrtnmeotia).
-- Do not apply until the owner reviews the paid-order policy and migration is generated.
-- This function intentionally returns quantities only: orders currently have no currency,
-- discount or refund columns, and no paid orders were present at audit time.
begin;

create or replace function public.lytmoz_sales_quantities(
  p_key text,
  p_from date,
  p_to date
) returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_generated_at timestamptz := statement_timestamp();
  v_rows jsonb;
begin
  perform public.lytmoz_open(p_key);

  if p_from is null or p_to is null or p_from > p_to then
    raise exception 'Choose a valid sales reporting period.';
  end if;
  if p_to - p_from > 365 then
    raise exception 'Sales reporting period cannot exceed 366 days.';
  end if;

  -- Fail closed if an included paid order contains malformed line items.
  if exists (
    select 1
    from public.orders o
    where o.paid is true
      and o.status in ('paid', 'delivered')
      and o.created_at >= p_from::timestamptz
      and o.created_at < (p_to + 1)::timestamptz
      and (
        jsonb_typeof(o.items) <> 'array'
        or exists (
          select 1
          from jsonb_array_elements(
            case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end
          ) item
          where coalesce(item->>'product_id', '') !~ '^[1-9][0-9]{0,17}$'
             or coalesce(item->>'qty', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$'
             or case when (item->>'qty') ~ '^[0-9]{1,12}(\\.[0-9]{1,6})?
        )
      )
  ) then
    raise exception 'A paid order contains a line that cannot be safely reported. Resolve the source record first.';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'product_id', product_id,
        'units_sold', units_sold,
        'as_of', to_char(v_generated_at at time zone 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS.MS\"Z\"')
      ) order by product_id
    ),
    '[]'::jsonb
  )
  into v_rows
  from (
    select item->>'product_id' as product_id,
           sum((item->>'qty')::numeric) as units_sold
    from public.orders o
    cross join lateral jsonb_array_elements(
      case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end
    ) item
    where o.paid is true
      and o.status in ('paid', 'delivered')
      and o.created_at >= p_from::timestamptz
      and o.created_at < (p_to + 1)::timestamptz
    group by item->>'product_id'
  ) aggregate_rows;

  return jsonb_build_object(
    'schema_version', '1',
    'business_id', 'mozlyt',
    'period_start', p_from,
    'period_end', p_to,
    'generated_at', to_char(v_generated_at at time zone 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS.MS\"Z\"'),
    'policy', jsonb_build_object(
      'id', 'paid-delivered-quantities-v1',
      'version', '1',
      'included_order_states', jsonb_build_array('paid', 'delivered'),
      'excludes_customer_data', true
    ),
    'rows', v_rows
  );
end
$function$;

revoke all on function public.lytmoz_sales_quantities(text, date, date) from public, anon, authenticated;
grant execute on function public.lytmoz_sales_quantities(text, date, date) to anon, authenticated;

commit;
 then (item->>'qty')::numeric <= 0 else true end
        )
      )
  ) then
    raise exception 'A paid order contains a line that cannot be safely reported. Resolve the source record first.';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'product_id', product_id,
        'units_sold', units_sold,
        'as_of', v_generated_at
      ) order by product_id
    ),
    '[]'::jsonb
  )
  into v_rows
  from (
    select item->>'product_id' as product_id,
           sum((item->>'qty')::numeric) as units_sold
    from public.orders o
    cross join lateral jsonb_array_elements(
      case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end
    ) item
    where o.paid is true
      and o.status in ('paid', 'delivered')
      and o.created_at >= p_from::timestamptz
      and o.created_at < (p_to + 1)::timestamptz
    group by item->>'product_id'
  ) aggregate_rows;

  return jsonb_build_object(
    'schema_version', '1',
    'business_id', 'mozlyt',
    'period_start', p_from,
    'period_end', p_to,
    'generated_at', v_generated_at,
    'policy', jsonb_build_object(
      'id', 'paid-delivered-quantities-v1',
      'version', '1',
      'included_order_states', jsonb_build_array('paid', 'delivered'),
      'excludes_customer_data', true
    ),
    'rows', v_rows
  );
end
$function$;

revoke all on function public.lytmoz_sales_quantities(text, date, date) from public, anon, authenticated;
grant execute on function public.lytmoz_sales_quantities(text, date, date) to anon, authenticated;

commit;
