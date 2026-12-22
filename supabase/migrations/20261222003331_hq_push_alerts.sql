-- Phone push alerts and health-check alerts. Additive; nothing changes for anyone until they switch alerts on.
--   hq_push_subscriptions   one row per phone or browser that said yes to alerts; each person sees only their own.
--   hq_push_settings        the alert keys. The public key is handed to the app; the private key and the hook secret
--                            live in the Vault and are read only by the push-send server function (service role).
--   push_subscribe / push_unsubscribe / push_my_status / push_public_key   what the app calls.
--   hq_notifications trigger  every new bell alert asks push-send to deliver it to the recipient's phones.
--   hq_health_checks trigger  a failed daily health check writes one bell alert per run to the owner (and so a push).
create table if not exists public.hq_push_subscriptions (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  endpoint text not null unique check (endpoint ~ '^https://' and char_length(endpoint) <= 1000),
  p256dh text not null check (char_length(p256dh) between 20 and 200),
  auth_key text not null check (char_length(auth_key) between 8 and 100),
  device text not null default '' check (char_length(device) <= 120),
  created_at timestamptz not null default now(),
  last_ok_at timestamptz,
  failures int not null default 0);
create index if not exists hq_push_subscriptions_profile_idx on public.hq_push_subscriptions(profile_id);
alter table public.hq_push_subscriptions enable row level security;
drop policy if exists hq_push_own_read on public.hq_push_subscriptions;
create policy hq_push_own_read on public.hq_push_subscriptions for select to authenticated using (profile_id = (select auth.uid()));
revoke all on public.hq_push_subscriptions from anon, authenticated;
grant select on public.hq_push_subscriptions to authenticated;

create table if not exists public.hq_push_settings (
  id smallint primary key default 1 check (id = 1),
  public_key text,
  private_secret_id uuid,
  hook_secret_id uuid,
  function_url text not null check (function_url ~ '^https://'),
  updated_at timestamptz not null default now());
alter table public.hq_push_settings enable row level security;
revoke all on public.hq_push_settings from anon, authenticated;
insert into public.hq_push_settings (id, function_url)
  values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/push-send') on conflict (id) do nothing;
-- the hook secret is made here, inside the Vault, and is never shown to anyone
do $$ begin
  if (select hook_secret_id from public.hq_push_settings where id = 1) is null then
    update public.hq_push_settings set hook_secret_id = vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'lytmoz_push_hook',
      'Shared secret between the database and the push-send function') where id = 1;
  end if;
end $$;

create table if not exists public.hq_health_alerts (
  run_id uuid primary key,
  at timestamptz not null default now());
alter table public.hq_health_alerts enable row level security;
revoke all on public.hq_health_alerts from anon, authenticated;

-- ---------- what the app calls ----------
create or replace function public.push_public_key() returns text language sql stable security definer set search_path to '' as $$
  select public_key from public.hq_push_settings where id = 1;
$$;
create or replace function public.push_subscribe(endpoint_ text, p256dh_ text, auth_ text, device_ text default '')
 returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from public.profiles p where p.id = me
      and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then
    return jsonb_build_object('ok', false, 'error', 'Only HQ staff can get alerts.'); end if;
  if endpoint_ is null or endpoint_ !~ '^https://' or char_length(endpoint_) > 1000 then return jsonb_build_object('ok', false, 'error', 'This phone gave an address HQ cannot use.'); end if;
  insert into public.hq_push_subscriptions (profile_id, endpoint, p256dh, auth_key, device)
  values (me, endpoint_, p256dh_, auth_, left(coalesce(device_, ''), 120))
  on conflict (endpoint) do update set profile_id = me, p256dh = excluded.p256dh, auth_key = excluded.auth_key, device = excluded.device, failures = 0;
  return jsonb_build_object('ok', true);
end $$;
create or replace function public.push_unsubscribe(endpoint_ text) returns jsonb language sql security definer set search_path to '' as $$
  with d as (delete from public.hq_push_subscriptions where endpoint = endpoint_ and profile_id = auth.uid() returning 1)
  select jsonb_build_object('ok', true, 'removed', (select count(*) from d));
$$;
create or replace function public.push_my_status() returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('devices', (select count(*) from public.hq_push_subscriptions where profile_id = auth.uid()),
                            'ready', (select public_key is not null from public.hq_push_settings where id = 1));
$$;

-- ---------- for the push-send function only (service role) ----------
create or replace function public.push_secrets() returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('public', s.public_key,
    'private', (select decrypted_secret from vault.decrypted_secrets where id = s.private_secret_id),
    'hook', (select decrypted_secret from vault.decrypted_secrets where id = s.hook_secret_id))
  from public.hq_push_settings s where s.id = 1;
$$;
create or replace function public.push_set_keys(public_ text, private_ text) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if (select public_key from public.hq_push_settings where id = 1) is not null then return jsonb_build_object('ok', false, 'error', 'Keys already made.'); end if;
  update public.hq_push_settings set public_key = public_, private_secret_id = vault.create_secret(private_, 'lytmoz_push_vapid_private', 'Private key for phone alerts'),
    updated_at = now() where id = 1;
  return jsonb_build_object('ok', true);
end $$;
create or replace function public.push_targets(nid bigint) returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('title', n.title, 'body', n.body, 'link', n.link, 'priority', n.priority,
    'subs', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth_key))
                        from public.hq_push_subscriptions s where s.profile_id = n.recipient_id), '[]'::jsonb))
  from public.hq_notifications n where n.id = nid and n.archived_at is null;
$$;
create or replace function public.push_result(sub_id bigint, ok boolean, gone boolean) returns void language plpgsql security definer set search_path to '' as $$
begin
  if gone then delete from public.hq_push_subscriptions where id = sub_id;
  elsif ok then update public.hq_push_subscriptions set last_ok_at = now(), failures = 0 where id = sub_id;
  else update public.hq_push_subscriptions set failures = failures + 1 where id = sub_id; end if;
end $$;

-- ---------- every new bell alert asks for a push ----------
create or replace function public.push_on_notification() returns trigger language plpgsql security definer set search_path to '' as $$
declare s public.hq_push_settings; hook text;
begin
  begin
    if not exists (select 1 from public.hq_push_subscriptions where profile_id = new.recipient_id) then return new; end if;
    select * into s from public.hq_push_settings where id = 1;
    if s.public_key is null then return new; end if;
    select decrypted_secret into hook from vault.decrypted_secrets where id = s.hook_secret_id;
    perform net.http_post(url := s.function_url, body := jsonb_build_object('id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-hook', hook), timeout_milliseconds := 10000);
  exception when others then raise warning 'push not sent for notification %: %', new.id, sqlerrm; -- an alert never blocks the work
  end;
  return new;
end $$;
drop trigger if exists push_on_notification on public.hq_notifications;
create trigger push_on_notification after insert on public.hq_notifications for each row execute function public.push_on_notification();

-- ---------- a failed daily health check reaches the owner ----------
create or replace function public.mo_alert_on_failure() returns trigger language plpgsql security definer set search_path to '' as $$
declare inserted int; o uuid;
begin
  begin
    if new.ok is distinct from false or new.source <> 'daily' then return new; end if;
    insert into public.hq_health_alerts (run_id) values (new.run_id) on conflict (run_id) do nothing;
    get diagnostics inserted = row_count;
    if inserted = 0 then return new; end if; -- one alert per daily run
    for o in select id from public.profiles where role = 'admin' loop
      perform public.nc_notify(o, 'Health check found a problem: ' || new.label,
        coalesce(nullif(new.detail, ''), 'A daily check failed.') || ' Open System Monitoring to see every check.', 'System Monitoring', 'monitor', 'high');
    end loop;
  exception when others then raise warning 'health alert not written for run %: %', new.run_id, sqlerrm;
  end;
  return new;
end $$;
drop trigger if exists mo_alert_on_failure on public.hq_health_checks;
create trigger mo_alert_on_failure after insert or update of ok on public.hq_health_checks for each row execute function public.mo_alert_on_failure();

revoke execute on function public.push_secrets(), public.push_set_keys(text, text), public.push_targets(bigint), public.push_result(bigint, boolean, boolean),
  public.push_on_notification(), public.mo_alert_on_failure() from public, anon, authenticated;
grant execute on function public.push_secrets(), public.push_set_keys(text, text), public.push_targets(bigint), public.push_result(bigint, boolean, boolean) to service_role;
revoke execute on function public.push_public_key(), public.push_subscribe(text, text, text, text), public.push_unsubscribe(text), public.push_my_status() from public, anon;
grant execute on function public.push_public_key(), public.push_subscribe(text, text, text, text), public.push_unsubscribe(text), public.push_my_status() to authenticated;
