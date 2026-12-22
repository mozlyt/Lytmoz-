-- Phone alerts: a "Send a test alert" button, so a person can check their phone right after switching alerts on.
-- Additive. Writes one bell alert to the person themselves (which push-send then delivers); at most one a minute.
create or replace function public.push_test() returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); nid bigint;
begin
  if me is null or not exists (select 1 from public.hq_push_subscriptions where profile_id = me) then
    return jsonb_build_object('ok', false, 'error', 'Switch on alerts on this phone first.'); end if;
  if exists (select 1 from public.hq_notifications where recipient_id = me and source_app = 'Phone alerts' and created_at > now() - interval '1 minute') then
    return jsonb_build_object('ok', false, 'error', 'A test alert was sent less than a minute ago.'); end if;
  insert into public.hq_notifications (recipient_id, title, body, category, priority, source_app, link, created_by)
  values (me, 'Test alert', 'Alerts reach this phone. You can close this.', 'system', 'normal', 'Phone alerts', 'notifications', me)
  returning id into nid;
  insert into public.hq_notification_events (notification_id, recipient_id, event_type, detail)
  values (nid, me, 'created', jsonb_build_object('source_app', 'Phone alerts', 'test', true));
  return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.push_test() from public, anon;
grant execute on function public.push_test() to authenticated;
