-- HQ architecture plan, step 6: the security routine. Additive; nothing changes for anyone until the owner acts.
--   gov_policy               one row of company-wide rules. require_admin_code starts OFF.
--   gov_admin_code_ok        when the rule is on, a delegated administrator's capabilities count only in a session
--                            confirmed with their authenticator code (aal2). The owner is never affected, so the owner
--                            can never be locked out, and ordinary staff access does not depend on it at all.
--   gov_has_capability, gov_can_administer   the two existing capability checks get that one condition. With the
--                            rule off (the default) they answer exactly as before.
--   gov_set_admin_code_rule  the owner's switch, with a reason, logged.
--   gov_admin_code_status    which administrators have set up a code, so the owner can see who is ready first.
--   gov_my_admin_code        the signed-in person's own state, for the "set up your code" card.
--   gov_access_reviews, gov_access_review_items, gov_review_start / gov_review_decide / gov_review_finish
--                            the monthly "who has access" review: a snapshot of live admin roles and sensitive personal
--                            grants, each kept or removed (removal uses the existing gov_revoke_admin / gov_end_grant).
--   gov_trail_check          checks that the security log cannot be changed and that every governed change has its
--                            entry in the security log.

-- ---------- 2-step sign-in for administrators ----------
create table if not exists public.gov_policy (
  id smallint primary key default 1 check (id = 1),
  require_admin_code boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table public.gov_policy is 'HQ plan step 6: company-wide security rules (one row). Changed only through gov_set_admin_code_rule.';
insert into public.gov_policy (id, require_admin_code) values (1, false) on conflict (id) do nothing;
alter table public.gov_policy enable row level security;
revoke all on public.gov_policy from anon, authenticated;
grant select on public.gov_policy to authenticated;
drop policy if exists gov_policy_read on public.gov_policy;
create policy gov_policy_read on public.gov_policy for select to authenticated using ((select public.is_staff()));

create or replace function public.gov_admin_code_ok()
 returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.is_admin()
      or not coalesce((select p.require_admin_code from public.gov_policy p where p.id = 1), false)
      or coalesce((select auth.jwt()) ->> 'aal', 'aal1') = 'aal2';
$function$;

create or replace function public.gov_has_capability(cap text, dept bigint default null::bigint, app smallint default null::smallint)
 returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.is_admin() or (
    exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
    and public.gov_admin_code_ok()
    and exists (select 1 from public.gov_admin_roles r
                 where r.profile_id = (select auth.uid()) and r.capability = cap and r.revoked_at is null
                   and r.starts_at <= now() and now() < r.ends_at
                   and (r.department_id is null or r.department_id = dept)
                   and (r.app_no is null or r.app_no = app)));
$function$;

create or replace function public.gov_can_administer(target uuid, cap text)
 returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.is_admin() or (
    public.gov_authority_tier((select auth.uid())) < public.gov_authority_tier(target)
    and public.gov_authority_tier(target) > 0
    and exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
    and public.gov_admin_code_ok()
    and exists (select 1 from public.gov_admin_roles r
                 where r.profile_id = (select auth.uid()) and r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at
                   and (r.capability = cap or (cap = 'people' and r.capability = 'department'))
                   and (r.department_id is null or public.gov_in_department(target, r.department_id))));
$function$;

create or replace function public.gov_set_admin_code_rule(on_ boolean, why text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare was boolean;
begin
  if not public.is_admin() or not public.owner_mfa_satisfied() then
    perform public.gov_log('policy.admin_code', 'denied', 'warning', null, jsonb_build_object('require', on_), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'Only the owner can change this rule, after confirming with the authenticator code.'); end if;
  if on_ is null then return jsonb_build_object('ok', false, 'error', 'Choose on or off.'); end if;
  if char_length(btrim(coalesce(why, ''))) < 3 then return jsonb_build_object('ok', false, 'error', 'Give a short reason (it is kept in the security log).'); end if;
  select require_admin_code into was from public.gov_policy where id = 1 for update;
  update public.gov_policy set require_admin_code = on_, updated_at = now(), updated_by = auth.uid() where id = 1;
  perform public.gov_log('policy.admin_code', 'allowed', 'warning', null, jsonb_build_object('policy', 'require_admin_code'),
    jsonb_build_object('require', was), jsonb_build_object('require', on_), why);
  return jsonb_build_object('ok', true, 'require', on_);
end $function$;

create or replace function public.gov_admin_code_status()
 returns jsonb language plpgsql stable security definer set search_path to ''
as $function$
begin
  if not (public.is_admin() or public.gov_has_capability('security')) then raise exception 'Not permitted.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'require', coalesce((select require_admin_code from public.gov_policy where id = 1), false),
    'admins', coalesce((select jsonb_agg(jsonb_build_object('profile_id', x.profile_id, 'name', p.name, 'roles', x.n,
        'has_code', exists (select 1 from auth.mfa_factors f where f.user_id = x.profile_id and f.status = 'verified')) order by p.name)
      from (select r.profile_id, count(*) n from public.gov_admin_roles r
             where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at group by r.profile_id) x
      join public.profiles p on p.id = x.profile_id), '[]'::jsonb));
end $function$;

create or replace function public.gov_my_admin_code()
 returns jsonb language sql stable security definer set search_path to ''
as $function$
  select jsonb_build_object(
    'holds_role', exists (select 1 from public.gov_admin_roles r where r.profile_id = (select auth.uid())
                           and r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at),
    'owner', public.is_admin(),
    'require', coalesce((select require_admin_code from public.gov_policy where id = 1), false),
    'has_code', exists (select 1 from auth.mfa_factors f where f.user_id = (select auth.uid()) and f.status = 'verified'),
    'session_has_code', coalesce((select auth.jwt()) ->> 'aal', 'aal1') = 'aal2');
$function$;

-- ---------- monthly access review ----------
create table if not exists public.gov_access_reviews (
  id bigint generated always as identity primary key,
  started_at timestamptz not null default now(),
  started_by uuid not null,
  reason text,
  finished_at timestamptz,
  finished_by uuid,
  note text
);
create unique index if not exists gov_access_reviews_one_open on public.gov_access_reviews ((finished_at is null)) where finished_at is null;
create table if not exists public.gov_access_review_items (
  id bigint generated always as identity primary key,
  review_id bigint not null references public.gov_access_reviews(id),
  kind text not null check (kind in ('admin_role', 'grant')),
  ref_id bigint not null,
  profile_id uuid not null,
  label text not null,
  decision text check (decision in ('keep', 'remove')),
  decided_at timestamptz,
  decided_by uuid,
  reason text
);
create index if not exists gov_access_review_items_review_idx on public.gov_access_review_items (review_id);
comment on table public.gov_access_reviews is 'HQ plan step 6: monthly access reviews. Written only through gov_review_* functions.';
alter table public.gov_access_reviews enable row level security;
alter table public.gov_access_review_items enable row level security;
revoke all on public.gov_access_reviews, public.gov_access_review_items from anon, authenticated;
grant select on public.gov_access_reviews, public.gov_access_review_items to authenticated;
drop policy if exists gov_reviews_read on public.gov_access_reviews;
create policy gov_reviews_read on public.gov_access_reviews for select to authenticated
  using (public.is_admin() or public.gov_has_capability('audit') or public.gov_has_capability('security'));
drop policy if exists gov_review_items_read on public.gov_access_review_items;
create policy gov_review_items_read on public.gov_access_review_items for select to authenticated
  using (public.is_admin() or public.gov_has_capability('audit') or public.gov_has_capability('security'));

create or replace function public.gov_review_start(why text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare rid bigint; n int;
begin
  if not public.is_admin() then
    perform public.gov_log('access_review.start', 'denied', 'warning', null, '{}'::jsonb, null, null, why);
    return jsonb_build_object('ok', false, 'error', 'Only the owner runs the access review.'); end if;
  if exists (select 1 from public.gov_access_reviews where finished_at is null) then
    return jsonb_build_object('ok', false, 'error', 'A review is already open. Finish it first.'); end if;
  insert into public.gov_access_reviews (started_by, reason) values (auth.uid(), left(nullif(btrim(coalesce(why, '')), ''), 300)) returning id into rid;
  insert into public.gov_access_review_items (review_id, kind, ref_id, profile_id, label)
  select rid, 'admin_role', r.id, r.profile_id,
         'Admin: ' || r.capability || coalesce(' · ' || d.name, '') || coalesce(' · app ' || r.app_no, '') || ' · until ' || to_char(r.ends_at, 'DD Mon YYYY')
    from public.gov_admin_roles r left join public.departments d on d.id = r.department_id
   where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at;
  insert into public.gov_access_review_items (review_id, kind, ref_id, profile_id, label)
  select rid, 'grant', g.id, g.profile_id,
         'Sensitive permission: ' || coalesce(p.description, g.permission) || coalesce(' · until ' || to_char(g.expires_at, 'DD Mon YYYY'), ' · no end date')
    from public.permission_grants g join public.org_permissions p on p.key = g.permission
   where p.sensitivity <> 'normal' and not g.deny and g.profile_id is not null and (g.expires_at is null or g.expires_at > now());
  select count(*) into n from public.gov_access_review_items where review_id = rid;
  perform public.gov_log('access_review.start', 'allowed', 'info', null, jsonb_build_object('review_id', rid), null, jsonb_build_object('items', n), why);
  return jsonb_build_object('ok', true, 'id', rid, 'items', n);
end $function$;

create or replace function public.gov_review_decide(item bigint, keep boolean, why text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare i public.gov_access_review_items; res jsonb;
begin
  if not public.is_admin() then
    perform public.gov_log('access_review.decide', 'denied', 'warning', null, jsonb_build_object('item', item), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'Only the owner runs the access review.'); end if;
  select * into i from public.gov_access_review_items where id = item for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Not found.'); end if;
  if i.decision is not null then return jsonb_build_object('ok', false, 'error', 'Already decided.'); end if;
  if exists (select 1 from public.gov_access_reviews where id = i.review_id and finished_at is not null) then
    return jsonb_build_object('ok', false, 'error', 'This review is finished.'); end if;
  if keep is null then return jsonb_build_object('ok', false, 'error', 'Choose keep or remove.'); end if;
  if not keep then
    if char_length(btrim(coalesce(why, ''))) < 3 then return jsonb_build_object('ok', false, 'error', 'Give a short reason for removing it.'); end if;
    res := case when i.kind = 'admin_role' then public.gov_revoke_admin(i.ref_id, why) else public.gov_end_grant(i.ref_id, why) end;
    if coalesce((res ->> 'ok')::boolean, false) = false and coalesce(res ->> 'error', '') not in ('Already removed.') then
      return jsonb_build_object('ok', false, 'error', coalesce(res ->> 'error', 'It could not be removed.')); end if;
  end if;
  update public.gov_access_review_items set decision = case when keep then 'keep' else 'remove' end, decided_at = now(),
    decided_by = auth.uid(), reason = left(nullif(btrim(coalesce(why, '')), ''), 300) where id = item;
  perform public.gov_log('access_review.decide', 'allowed', 'info', i.profile_id,
    jsonb_build_object('review_id', i.review_id, 'item', item, 'kind', i.kind, 'ref_id', i.ref_id), null,
    jsonb_build_object('decision', case when keep then 'keep' else 'remove' end), why);
  return jsonb_build_object('ok', true);
end $function$;

create or replace function public.gov_review_finish(note_ text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare rid bigint; left_ int;
begin
  if not public.is_admin() then return jsonb_build_object('ok', false, 'error', 'Only the owner runs the access review.'); end if;
  select id into rid from public.gov_access_reviews where finished_at is null for update;
  if rid is null then return jsonb_build_object('ok', false, 'error', 'No review is open.'); end if;
  select count(*) into left_ from public.gov_access_review_items where review_id = rid and decision is null;
  if left_ > 0 then return jsonb_build_object('ok', false, 'error', left_ || ' still to decide.'); end if;
  update public.gov_access_reviews set finished_at = now(), finished_by = auth.uid(), note = left(nullif(btrim(coalesce(note_, '')), ''), 500) where id = rid;
  perform public.gov_log('access_review.finish', 'allowed', 'info', null, jsonb_build_object('review_id', rid),
    null, (select jsonb_build_object('kept', count(*) filter (where decision = 'keep'), 'removed', count(*) filter (where decision = 'remove'))
             from public.gov_access_review_items where review_id = rid), note_);
  return jsonb_build_object('ok', true, 'id', rid);
end $function$;

-- ---------- does every governed change reach the security log? ----------
create or replace function public.gov_trail_check()
 returns jsonb language plpgsql stable security definer set search_path to ''
as $function$
declare checks jsonb := '[]'::jsonb; n bigint;
begin
  if not (public.is_admin() or public.gov_has_capability('audit') or public.gov_has_capability('security')) then
    raise exception 'Not permitted.' using errcode = '42501'; end if;
  -- the log itself refuses changes and deletions
  select count(*) into n from pg_catalog.pg_trigger t
   where t.tgrelid = 'public.gov_security_events'::regclass and t.tgname = 'gov_security_events_append_only' and t.tgenabled <> 'D';
  checks := checks || jsonb_build_object('key', 'append_only', 'label', 'The security log cannot be changed or deleted', 'missing', case when n = 1 then 0 else 1 end);
  select count(*) into n from public.gov_admin_roles r
   where not exists (select 1 from public.gov_security_events e where e.event = 'admin_role.grant' and e.outcome = 'allowed' and e.after ->> 'role_id' = r.id::text);
  checks := checks || jsonb_build_object('key', 'role_grant', 'label', 'Every admin role given is in the log', 'missing', n);
  select count(*) into n from public.gov_admin_roles r where r.revoked_at is not null
     and not exists (select 1 from public.gov_security_events e where e.event = 'admin_role.revoke' and e.outcome = 'allowed' and e.scope ->> 'role_id' = r.id::text);
  checks := checks || jsonb_build_object('key', 'role_revoke', 'label', 'Every admin role removed is in the log', 'missing', n);
  select count(*) into n from public.gov_applications a where a.updated_by is not null
     and not exists (select 1 from public.gov_security_events e where e.event = 'app.switch' and e.outcome = 'allowed' and e.scope ->> 'app_no' = a.app_no::text);
  checks := checks || jsonb_build_object('key', 'app_switch', 'label', 'Every app switched on or off is in the log', 'missing', n);
  select count(distinct u.app_no) into n from public.gov_application_units u
   where not exists (select 1 from public.gov_security_events e where e.event = 'app.units' and e.outcome = 'allowed' and e.scope ->> 'app_no' = u.app_no::text);
  checks := checks || jsonb_build_object('key', 'app_units', 'label', 'Every "Who can use it" change is in the log', 'missing', n);
  select count(*) into n from public.departments d where d.section_key is not null
     and not exists (select 1 from public.gov_security_events e where e.outcome = 'allowed' and (
           (e.event = 'structure.classify' and e.scope ->> 'kind' = 'department' and e.scope ->> 'id' = d.id::text)
        or (e.event = 'structure.mapping' and e.before ? ('department:' || d.id))));
  checks := checks || jsonb_build_object('key', 'placement', 'label', 'Every department placed in a section is in the log', 'missing', n);
  select count(*) into n from public.gov_policy p where p.updated_by is not null
     and not exists (select 1 from public.gov_security_events e where e.event = 'policy.admin_code' and e.outcome = 'allowed');
  checks := checks || jsonb_build_object('key', 'policy', 'label', 'Every 2-step rule change is in the log', 'missing', n);
  select count(*) into n from public.gov_access_reviews r where r.finished_at is not null
     and not exists (select 1 from public.gov_security_events e where e.event = 'access_review.finish' and e.scope ->> 'review_id' = r.id::text);
  checks := checks || jsonb_build_object('key', 'reviews', 'label', 'Every finished access review is in the log', 'missing', n);
  return jsonb_build_object('ok', not exists (select 1 from jsonb_array_elements(checks) c where (c ->> 'missing')::int > 0),
                            'checked_at', now(), 'checks', checks);
end $function$;

revoke execute on function public.gov_admin_code_ok() from public, anon, authenticated;
revoke execute on function public.gov_set_admin_code_rule(boolean, text), public.gov_admin_code_status(), public.gov_my_admin_code(),
  public.gov_review_start(text), public.gov_review_decide(bigint, boolean, text), public.gov_review_finish(text), public.gov_trail_check() from public, anon;
grant execute on function public.gov_set_admin_code_rule(boolean, text), public.gov_admin_code_status(), public.gov_my_admin_code(),
  public.gov_review_start(text), public.gov_review_decide(bigint, boolean, text), public.gov_review_finish(text), public.gov_trail_check() to authenticated;
