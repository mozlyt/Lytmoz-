-- Weekly safety check fix, 27 Dec 2026: count only changes made by another signed-in person. Changes with no person
-- (HQ's own setup, made when a new version goes live) are not someone else's, so they no longer show in red.
create or replace function public.owner_safety_check()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); week timestamptz := now() - interval '7 days'; sens jsonb;
begin
  if not public.is_admin() then raise exception 'Only the owner has the safety check.' using errcode = '42501'; end if;
  with holders as (
    select a.profile_id pid from public.permission_grants g
      join public.org_permissions k on k.key = g.permission and k.sensitivity = 'sensitive'
      join public.position_assignments a on a.position_id = g.position_id
       and (a.starts_on is null or a.starts_on <= d) and (a.ends_on is null or a.ends_on >= d)
     where not g.deny and (g.expires_at is null or g.expires_at > now())
    union
    select g.profile_id from public.permission_grants g join public.org_permissions k on k.key = g.permission and k.sensitivity = 'sensitive'
     where g.profile_id is not null and not g.deny and (g.expires_at is null or g.expires_at > now())
    union
    select r.profile_id from public.gov_admin_roles r where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at)
  select coalesce(jsonb_agg(coalesce(nullif(pr.name, ''), pr.email) order by pr.name), '[]'::jsonb) into sens
    from holders h join public.staff s on s.profile_id = h.pid and s.status = 'active' join public.profiles pr on pr.id = h.pid;
  return jsonb_build_object(
    'day', d, 'as_of', now(),
    'sensitive_people', sens,
    'admins', (select count(*) from public.gov_admin_roles r where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at),
    'joined', (select count(*) from public.staff s where s.added_at >= week),
    'left', (select count(*) from public.staff s where s.status <> 'active' and s.status_at >= week),
    'changes', (select count(*) from public.activity_logs l where l.created_at >= week and l.actor is not null and l.actor <> me
                  and l.table_name in ('permission_grants','position_assignments','staff','gov_admin_roles','positions','position_routine_steps',
                                       'org_settings','owner_security','gov_policy','staff_invites','department_members','teams')),
    'invites', (select count(*) from public.staff_invites i where i.status = 'pending' and (i.expires_at is null or i.expires_at > now())),
    'admin_code_rule', coalesce((select p.require_admin_code from public.gov_policy p where p.id = 1), false),
    'last_review', (select max(r.finished_at) from public.gov_access_reviews r),
    'last_done', (select max(o.day) from public.owner_desk_days o where o.owner = me and 'safety' = any (o.ticks)));
end $$;
revoke all on function public.owner_safety_check() from public, anon;
grant execute on function public.owner_safety_check() to authenticated;
