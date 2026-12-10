-- App 01 Owner / Founder, Phase 1 (specification approved 10 Dec 2026).
-- NOT YET APPLIED to the live database: needs the owner's separate approval.
-- Items: (1) owner_inbox, (2) owner_health, (3) owner_mfa_ok, (5) append-only activity log,
-- (7) authenticator code required for sensitive actions, switched off until the owner turns it on.
-- Everything here only adds; the four existing functions changed in (7) keep their exact behaviour
-- and gain one line, owner_step_up(), which does nothing while the requirement is off.

-- (3) Two-step state ---------------------------------------------------------------------------
create table if not exists public.owner_security (
  id smallint primary key default 1 check (id = 1),
  require_code boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id)
);
insert into public.owner_security (id) values (1) on conflict do nothing;
alter table public.owner_security enable row level security;
drop policy if exists owner_security_read on public.owner_security;
create policy owner_security_read on public.owner_security for select to authenticated using ((select public.is_admin()));
revoke insert, update, delete, truncate on public.owner_security from anon, authenticated;

-- True when this session was signed in with an authenticator code (Supabase sets aal2).
create or replace function public.owner_mfa_ok()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select auth.jwt()) ->> 'aal', 'aal1') = 'aal2';
$$;

-- True when the owner may do a sensitive action now: the requirement is off, or the code was used.
create or replace function public.owner_mfa_satisfied()
returns boolean language sql stable security definer set search_path = '' as $$
  select not coalesce((select require_code from public.owner_security where id = 1), false) or public.owner_mfa_ok();
$$;

-- Stops a sensitive action when the code is required and was not used.
create or replace function public.owner_step_up()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.owner_mfa_satisfied() then
    raise exception 'Enter your authenticator code first (Owner app, Continuity).';
  end if;
end $$;

-- Turning the requirement on or off always needs a session signed in with the code, and at least one
-- verified authenticator, so the owner cannot lock themselves out by accident.
create or replace function public.owner_security_set(require_ boolean)
returns json language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'Only the owner can change this.'; end if;
  if not public.owner_mfa_ok() then raise exception 'Sign in with your authenticator code first.'; end if;
  select count(*) into n from auth.mfa_factors where user_id = (select auth.uid()) and status = 'verified';
  if require_ and n < 2 then raise exception 'Add a second authenticator (backup device) before requiring the code.'; end if;
  update public.owner_security set require_code = require_, updated_at = now(), updated_by = (select auth.uid()) where id = 1;
  insert into public.activity_logs (actor, action, table_name, record_id, details)
  values ((select auth.uid()), 'update', 'owner_security', '1', jsonb_build_object('require_code', require_));
  return json_build_object('require_code', require_, 'authenticators', n);
end $$;

create or replace function public.owner_security_status()
returns json language sql stable security definer set search_path = '' as $$
  select case when public.is_admin() then json_build_object(
    'require_code', (select require_code from public.owner_security where id = 1),
    'session_has_code', public.owner_mfa_ok(),
    'authenticators', (select count(*) from auth.mfa_factors where user_id = (select auth.uid()) and status = 'verified'))
  end;
$$;

-- (1) Owner inbox: everything waiting for the owner, read-only. Acting uses the existing functions.
create or replace function public.owner_inbox()
returns json language plpgsql stable security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if not public.is_admin() then raise exception 'Only the owner can open the approval inbox.'; end if;
  return coalesce((select json_agg(x order by x.created_at) from (
    select 'payment' kind, p.id, coalesce(c.name, c.email, 'A client') || ' reported ' || p.currency || ' ' || to_char(p.amount_cents / 100.0, 'FM999,999,990.00') title,
           coalesce(i.description, 'Invoice') detail, p.created_at, 'payments' go
      from public.payments p left join public.profiles c on c.id = p.client_id left join public.invoices i on i.id = p.invoice_id
     where p.status = 'pending'
    union all
    select 'work', w.id, w.title, 'Submitted by ' || coalesce(a.name, 'a staff member'), coalesce(w.submitted_at, w.updated_at, w.created_at), 'co:tasks'
      from public.work_items w left join public.profiles a on a.id = w.assignee
     where w.status = 'submitted' and w.assignee is distinct from me and (w.reviewer = me or (w.reviewer is null and w.assigned_by = me))
    union all
    select 'invitation', r.id, coalesce(r.name, r.email) || ' as ' || coalesce(r.title, 'staff'), 'Requested by ' || coalesce(q.name, 'a manager'), r.created_at, 'co:people'
      from public.invite_requests r left join public.profiles q on q.id = r.requested_by
     where r.status = 'requested'
    union all
    select 'post', o.id, coalesce(o.title, left(o.text, 80)), 'Posted by ' || coalesce(a.name, 'a staff member'), o.created_at, 'co:orgroom'
      from public.org_posts o left join public.profiles a on a.id = o.author
     where o.status = 'pending'
    union all
    select 'report', r.id, 'Reported conversation', left(coalesce(r.reason, ''), 120), r.created_at, 'co:reports'
      from public.chat_reports r where r.status = 'open'
    union all
    select 'prototype', b.id, b.title, 'AI prototype ready to approve', b.updated_at, 'studio:' || b.id
      from public.ai_builds b where b.status = 'ready'
  ) x), '[]'::json);
end $$;

-- (2) Owner dashboard figures, read-only, from live records.
create or replace function public.owner_health()
returns json language plpgsql stable security definer set search_path = '' as $$
declare m timestamptz := date_trunc('month', now());
begin
  if not public.is_admin() then raise exception 'Only the owner can open the owner dashboard.'; end if;
  return json_build_object(
    'people', json_build_object(
      'staff', (select count(*) from public.staff where status = 'active'),
      'suspended', (select count(*) from public.staff where status = 'suspended'),
      'departments', (select count(*) from public.departments),
      'vacant_positions', (select count(*) from public.positions p where p.is_active and not exists (
        select 1 from public.position_assignments a where a.position_id = p.id and (a.ends_on is null or a.ends_on >= current_date)))),
    'work', json_build_object(
      'active', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned')),
      'overdue', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned') and due_on < current_date),
      'waiting_review', (select count(*) from public.work_items where status = 'submitted')),
    'money', json_build_object(
      'paid_this_month', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents) cents from public.payments
                          where status = 'confirmed' and coalesce(reviewed_at, created_at) >= m group by currency) s), '{}'::json),
      'unpaid', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents - paid_cents) cents from public.invoices
                          where status = 'due' group by currency) s), '{}'::json),
      'overdue_invoices', (select count(*) from public.invoices where status = 'due' and due_on < current_date),
      'ai_spend_usd_cents', (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= m)),
    'clients', json_build_object(
      'new_requests', (select count(*) from public.service_requests where status = 'new'),
      'open_changes', (select count(*) from public.change_requests where status = 'open'),
      'payments_to_confirm', (select count(*) from public.payments where status = 'pending')),
    'risk', json_build_object(
      'escalated_tasks', (select count(*) from public.work_items w where public.work_escalated(w)),
      'reported_chats', (select count(*) from public.chat_reports where status = 'open'),
      'failed_services', (select count(*) from public.integrations where status = 'failed'),
      'code_required', (select require_code from public.owner_security where id = 1)),
    'as_of', now());
end $$;

-- (5) Append-only activity log: nobody can change, delete or empty it through HQ or the API.
-- Entries are still written by the existing log_activity() triggers, which run as the table owner.
revoke insert, update, delete, truncate on public.activity_logs from anon, authenticated, service_role;
create or replace function public.activity_logs_append_only()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'The activity log is append-only.';
end $$;
drop trigger if exists activity_logs_no_change on public.activity_logs;
create trigger activity_logs_no_change before update or delete on public.activity_logs
  for each row execute function public.activity_logs_append_only();
drop trigger if exists activity_logs_no_truncate on public.activity_logs;
create trigger activity_logs_no_truncate before truncate on public.activity_logs
  for each statement execute function public.activity_logs_append_only();

-- (7) Code required for sensitive actions (no effect while owner_security.require_code is false).
create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'github', 'supabase', 'cloudflare') then raise exception 'Unknown service'; end if;
  if length(k) < 12 or k ~ '\s' then raise exception 'That key does not look right. Copy it again without spaces.'; end if;
  select secret_id into sid from public.integrations where provider = provider_;
  if sid is null then
    sid := vault.create_secret(k, 'lytmoz_' || provider_ || '_' || replace(gen_random_uuid()::text, '-', ''), 'Lytmoz HQ ' || provider_ || ' key');
  else
    perform vault.update_secret(sid, k);
  end if;
  insert into public.integrations (provider, secret_id, last4, account_ref, status, status_note, checked_at, updated_by, updated_at)
  values (provider_, sid, right(k, 4), nullif(btrim(coalesce(account_ref_, '')), ''), 'not_tested', null, null, (select auth.uid()), now())
  on conflict (provider) do update set secret_id = excluded.secret_id, last4 = excluded.last4,
    account_ref = coalesce(excluded.account_ref, public.integrations.account_ref), status = 'not_tested', status_note = null,
    checked_at = null, updated_by = excluded.updated_by, updated_at = now();
end $$;

create or replace function public.integration_set_ref(provider_ text, account_ref_ text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner can change connections'; end if;
  perform public.owner_step_up();
  update public.integrations set account_ref = nullif(btrim(coalesce(account_ref_, '')), ''), updated_at = now() where provider = provider_;
  if not found then raise exception 'Connect the service first'; end if;
end $$;

create or replace function public.integration_remove(provider_ text)
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid;
begin
  if not public.is_admin() then raise exception 'Only the owner can remove connections'; end if;
  perform public.owner_step_up();
  select secret_id into sid from public.integrations where provider = provider_;
  delete from public.integrations where provider = provider_;
  if sid is not null then delete from vault.secrets where id = sid; end if;
end $$;

create or replace function public.ai_build_delete(build_ bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner deletes a prototype'; end if;
  perform public.owner_step_up();
  delete from public.ai_builds where id = build_;
end $$;

drop policy if exists "owner sets authority" on public.authority_settings;
create policy "owner sets authority" on public.authority_settings for update to authenticated
  using ((select public.is_admin()) and (select public.owner_mfa_satisfied()))
  with check ((select public.is_admin()) and (select public.owner_mfa_satisfied()));

-- Permissions -----------------------------------------------------------------------------------
revoke all on function public.owner_mfa_ok() from public, anon;
revoke all on function public.owner_mfa_satisfied() from public, anon;
revoke all on function public.owner_step_up() from public, anon, authenticated;
revoke all on function public.owner_security_set(boolean) from public, anon;
revoke all on function public.owner_security_status() from public, anon;
revoke all on function public.owner_inbox() from public, anon;
revoke all on function public.owner_health() from public, anon;
revoke all on function public.activity_logs_append_only() from public, anon, authenticated;
grant execute on function public.owner_mfa_ok() to authenticated;
grant execute on function public.owner_mfa_satisfied() to authenticated;
grant execute on function public.owner_security_set(boolean) to authenticated;
grant execute on function public.owner_security_status() to authenticated;
grant execute on function public.owner_inbox() to authenticated;
grant execute on function public.owner_health() to authenticated;
