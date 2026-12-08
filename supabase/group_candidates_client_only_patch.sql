-- Security patch: only client accounts may discover other visible clients for group creation.
-- Review and apply manually in the Lytmoz Supabase SQL Editor after approval.
-- This changes the function only; it does not modify data or table policies.

create or replace function public.group_candidates(g bigint default null)
returns json
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when exists (
      select 1
      from public.profiles caller
      where caller.id = (select auth.uid())
        and caller.role = 'client'
    )
    then coalesce(
      json_agg(x order by x.online desc, x.today desc, x.name),
      '[]'::json
    )
    else '[]'::json
  end
  from (
    select
      p.id,
      p.name,
      coalesce(
        (
          select o.name
          from public.organization_members m
          join public.organizations o on o.id = m.organization_id
          where m.profile_id = p.id
            and m.role <> 'guest'
          limit 1
        ),
        p.company
      ) as business,
      coalesce(p.last_seen > now() - interval '2 minutes', false) as online,
      coalesce(p.last_seen > now() - interval '24 hours', false) as today
    from public.profiles p
    where p.role = 'client'
      and p.chat_visible
      and p.id <> (select auth.uid())
      and not exists (
        select 1 from public.staff s where s.profile_id = p.id
      )
      and not public.chat_blocked((select auth.uid()), p.id)
      and (
        g is null
        or not exists (
          select 1
          from public.chat_group_members m
          where m.group_id = g
            and m.profile_id = p.id
        )
      )
  ) x;
$$;

-- Existing authenticated EXECUTE permission is intentionally retained.
-- Non-client authenticated accounts receive an empty JSON array.
