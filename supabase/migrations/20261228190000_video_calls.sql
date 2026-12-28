-- Video calls inside HQ (owner asked 27 Dec 2026: "Build it"). Meetings get "Join call in HQ": the call runs on the
-- owner's own Cloudflare Realtime app (SFU), so it opens inside the meeting page with nothing to install.
--  * The owner pastes the app's ID and secret into AI & Integrations (new provider 'cloudflare_calls'); the secret stays
--    in the Vault and is used only by the video-call edge function.
--  * Only people invited to the meeting (and its organiser and the owner) can join, from 15 minutes before it starts
--    until 2 hours after it ends. The edge function checks this before Cloudflare makes a session.
--  * Who is in the call and which tracks they send live in hq_call_presence (a heartbeat every few seconds).
--  * Staying free: Cloudflare gives 1,000 GB a month, then $0.05 per GB. HQ estimates the data each person receives
--    and adds it up per month. At the warning level (700 GB) the owner is told once; at the stop level (900 GB) new
--    calls are refused unless the owner switches calls back on for that month. Nothing else is charged.
begin;

-- ---------------------------------------------------------------- the key, next to the other services
alter table public.integrations drop constraint integrations_provider_check;
alter table public.integrations add constraint integrations_provider_check check (provider = any (array['anthropic','openai','gemini','github','supabase','cloudflare','cloudflare_ai','resend','resend_mozlyt','cloudflare_calls']));
create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare', 'cloudflare_ai', 'resend', 'resend_mozlyt', 'cloudflare_calls') then raise exception 'Unknown service'; end if;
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
end $function$;

-- ---------------------------------------------------------------- settings, presence, sessions, usage
create table public.hq_call_settings(
 id smallint primary key default 1 check (id = 1),
 warn_gb int not null default 700 check (warn_gb between 10 and 1000),
 stop_gb int not null default 900 check (stop_gb between 10 and 1000),
 kbps int not null default 600 check (kbps between 100 and 3000),          -- estimate for one received person (video + sound)
 resumed_month date,                                                       -- owner switched calls back on past the stop level for this month
 warned_month date,
 updated_by uuid references public.profiles(id), updated_at timestamptz not null default now(),
 check (warn_gb < stop_gb));
insert into public.hq_call_settings(id) values (1);

create table public.hq_call_sessions(                                       -- Cloudflare sessions HQ made, and for whom
 session_id text primary key check (char_length(session_id) between 8 and 200),
 meeting_id bigint not null references public.hq_meetings(id) on delete cascade,
 profile_id uuid not null references public.profiles(id),
 created_at timestamptz not null default now());

create table public.hq_call_presence(
 meeting_id bigint not null references public.hq_meetings(id) on delete cascade,
 profile_id uuid not null references public.profiles(id),
 session_id text not null references public.hq_call_sessions(session_id) on delete cascade,
 tracks jsonb not null default '[]'::jsonb,
 mic boolean not null default true, cam boolean not null default true,
 joined_at timestamptz not null default now(), last_seen timestamptz not null default now(),
 primary key (meeting_id, profile_id));

create table public.hq_call_months(
 month date primary key,
 est_mb numeric not null default 0,
 person_minutes numeric not null default 0,
 calls int not null default 0);

alter table public.hq_call_settings enable row level security;
alter table public.hq_call_sessions enable row level security;
alter table public.hq_call_presence enable row level security;
alter table public.hq_call_months enable row level security;
revoke all on public.hq_call_settings, public.hq_call_sessions, public.hq_call_presence, public.hq_call_months from public, anon, authenticated;

-- ---------------------------------------------------------------- who may join
create or replace function public.vc_month() returns date language sql stable set search_path='' as $$ select date_trunc('month', now() at time zone 'Africa/Accra')::date $$;

-- Invited (from the team), the organiser, or the owner; meeting still on and within the call window.
create or replace function public.vc_can_join(meeting_id_ bigint) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and exists (select 1 from public.hq_meetings m where m.id = meeting_id_ and m.status = 'scheduled'
   and now() between m.starts_at - interval '15 minutes' and m.ends_at + interval '2 hours'
   and (public.is_admin() or m.created_by = (select auth.uid())
        or exists (select 1 from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id = (select auth.uid()))))
$$;

-- Used: estimated GB this month, and whether a new call may start.
create or replace function public.vc_usage() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('month', public.vc_month(), 'gb', round(coalesce((select est_mb from public.hq_call_months where month = public.vc_month()), 0) / 1000, 1),
  'person_minutes', round(coalesce((select person_minutes from public.hq_call_months where month = public.vc_month()), 0)),
  'calls', coalesce((select calls from public.hq_call_months where month = public.vc_month()), 0),
  'warn_gb', s.warn_gb, 'stop_gb', s.stop_gb, 'resumed', coalesce(s.resumed_month = public.vc_month(), false),
  'stopped', coalesce((select est_mb from public.hq_call_months where month = public.vc_month()), 0) / 1000 >= s.stop_gb and s.resumed_month is distinct from public.vc_month(),
  'ready', exists (select 1 from public.integrations i where i.provider = 'cloudflare_calls' and i.secret_id is not null and coalesce(i.account_ref,'') <> ''))
 from public.hq_call_settings s where s.id = 1
$$;

-- The edge function asks this, as the signed-in person, before it makes a Cloudflare session or adds tracks.
create or replace function public.vc_ticket(meeting_id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u jsonb;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not public.vc_can_join(meeting_id_) then raise exception 'You can join this call from 15 minutes before the meeting, if you are invited.' using errcode='42501'; end if;
 u := public.vc_usage();
 if not (u->>'ready')::boolean then raise exception 'Video calls in HQ are not set up yet. The owner adds them in AI & Integrations.'; end if;
 if (u->>'stopped')::boolean then raise exception 'Calls in HQ are paused for this month to stay inside the free allowance. Use the Jitsi link, or ask the owner to switch them back on.'; end if;
 return jsonb_build_object('meeting_id', meeting_id_, 'me', auth.uid());
end $$;

-- ---------------------------------------------------------------- in the call
-- Heartbeat: says I am here, with my tracks and mic/camera, adds my estimated data, and returns who else is here.
create or replace function public.vc_beat(meeting_id_ bigint, session_id_ text, tracks_ jsonb, mic_ boolean, cam_ boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); p public.hq_call_presence; secs numeric; others int; s public.hq_call_settings; mb numeric; first_ boolean;
begin
 if me is null or not public.vc_can_join(meeting_id_) then raise exception 'This call has ended or you are not invited.' using errcode='42501'; end if;
 if not exists (select 1 from public.hq_call_sessions x where x.session_id = session_id_ and x.profile_id = me and x.meeting_id = meeting_id_) then raise exception 'Join the call again.'; end if;
 if jsonb_typeof(coalesce(tracks_,'[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(tracks_,'[]'::jsonb)) > 4 then raise exception 'Bad tracks.'; end if;
 select * into s from public.hq_call_settings where id = 1;
 select * into p from public.hq_call_presence where meeting_id = meeting_id_ and profile_id = me for update;
 first_ := not found;
 select count(*) into others from public.hq_call_presence x where x.meeting_id = meeting_id_ and x.profile_id <> me and x.last_seen > now() - interval '25 seconds';
 if not first_ then
  secs := least(extract(epoch from now() - p.last_seen), 30);
  mb := secs * others * s.kbps / 8.0 / 1000.0;                                -- megabytes Cloudflare sends to me
  insert into public.hq_call_months(month, est_mb, person_minutes) values (public.vc_month(), mb, secs / 60.0)
   on conflict (month) do update set est_mb = public.hq_call_months.est_mb + excluded.est_mb, person_minutes = public.hq_call_months.person_minutes + excluded.person_minutes;
  update public.hq_call_presence set session_id = session_id_, tracks = coalesce(tracks_,'[]'::jsonb), mic = coalesce(mic_, true), cam = coalesce(cam_, true), last_seen = now()
   where meeting_id = meeting_id_ and profile_id = me;
 else
  insert into public.hq_call_presence(meeting_id, profile_id, session_id, tracks, mic, cam) values (meeting_id_, me, session_id_, coalesce(tracks_,'[]'::jsonb), coalesce(mic_, true), coalesce(cam_, true))
   on conflict (meeting_id, profile_id) do update set session_id = excluded.session_id, tracks = excluded.tracks, mic = excluded.mic, cam = excluded.cam, joined_at = now(), last_seen = now();
  if others = 0 then
   insert into public.hq_call_months(month, calls) values (public.vc_month(), 1) on conflict (month) do update set calls = public.hq_call_months.calls + 1;
  end if;
  insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (meeting_id_, 'call_joined', '{}'::jsonb, me);
 end if;
 -- tell the owner once a month when the warning level is passed
 if (select coalesce(est_mb,0) from public.hq_call_months where month = public.vc_month()) / 1000 >= s.warn_gb and s.warned_month is distinct from public.vc_month() then
  update public.hq_call_settings set warned_month = public.vc_month() where id = 1;
  perform public.nc_notify(x.id, 'Video calls: ' || s.warn_gb || ' GB used this month', 'HQ calls stop at ' || s.stop_gb || ' GB to stay inside Cloudflare''s free 1,000 GB. You can see the use in Meetings & Video.', 'Meetings & Video', 'meetings', 'high')
   from public.profiles x where x.role = 'admin';
 end if;
 return jsonb_build_object('people', (select coalesce(jsonb_agg(jsonb_build_object('id', x.profile_id, 'name', coalesce(nullif(pr.name,''), pr.email), 'session_id', x.session_id,
     'tracks', x.tracks, 'mic', x.mic, 'cam', x.cam, 'me', x.profile_id = me) order by x.joined_at), '[]'::jsonb)
   from public.hq_call_presence x join public.profiles pr on pr.id = x.profile_id where x.meeting_id = meeting_id_ and (x.profile_id = me or x.last_seen > now() - interval '25 seconds')),
  'usage', public.vc_usage());
end $$;

create or replace function public.vc_leave(meeting_id_ bigint) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then return; end if;
 if exists (select 1 from public.hq_call_presence where meeting_id = meeting_id_ and profile_id = auth.uid()) then
  delete from public.hq_call_presence where meeting_id = meeting_id_ and profile_id = auth.uid();
  insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (meeting_id_, 'call_left', '{}'::jsonb, auth.uid());
 end if;
end $$;

-- Who is in each meeting's call now (for the "In the call now" line on the meeting).
create or replace function public.vc_now() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('usage', case when public.is_staff() then public.vc_usage() end,
  'calls', (select coalesce(jsonb_object_agg(meeting_id, n), '{}'::jsonb) from (select x.meeting_id, count(*) n from public.hq_call_presence x
     where x.last_seen > now() - interval '25 seconds' and public.vc_can_join(x.meeting_id) group by x.meeting_id) q))
$$;

-- ---------------------------------------------------------------- the owner's controls
create or replace function public.vc_settings_save(warn_gb_ int, stop_gb_ int) returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner can change this.' using errcode='42501'; end if;
 if warn_gb_ is null or stop_gb_ is null or warn_gb_ < 10 or stop_gb_ > 1000 or warn_gb_ >= stop_gb_ then raise exception 'Warn below the stop level, and stop at 1,000 GB or less (the free allowance).'; end if;
 update public.hq_call_settings set warn_gb = warn_gb_, stop_gb = stop_gb_, updated_by = auth.uid(), updated_at = now() where id = 1;
 return public.vc_usage();
end $$;

-- Past the stop level, the owner can switch calls back on for the rest of this month; Cloudflare then charges $0.05 per GB over 1,000 GB.
create or replace function public.vc_resume_month(on_ boolean) returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner can change this.' using errcode='42501'; end if;
 update public.hq_call_settings set resumed_month = case when on_ then public.vc_month() end, updated_by = auth.uid(), updated_at = now() where id = 1;
 return public.vc_usage();
end $$;

-- ---------------------------------------------------------------- for the edge function only (service role)
create or replace function public.vc_session_add(session_id_ text, meeting_id_ bigint, profile_id_ uuid) returns void language sql security definer set search_path='' as $$
 insert into public.hq_call_sessions(session_id, meeting_id, profile_id) values (session_id_, meeting_id_, profile_id_) on conflict (session_id) do nothing
$$;
create or replace function public.vc_session_owner(session_id_ text) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('meeting_id', meeting_id, 'profile_id', profile_id) from public.hq_call_sessions where session_id = session_id_
$$;
create or replace function public.vc_key_status(ok_ boolean, note_ text) returns void language sql security definer set search_path='' as $$
 update public.integrations set status = case when ok_ then 'ok' else 'failed' end, status_note = left(note_, 300), checked_at = now() where provider = 'cloudflare_calls'
$$;

-- old sessions and presence are cleared after a day
create or replace function public.vc_tidy() returns void language sql security definer set search_path='' as $$
 delete from public.hq_call_presence where last_seen < now() - interval '1 day';
 delete from public.hq_call_sessions s where s.created_at < now() - interval '1 day' and not exists (select 1 from public.hq_call_presence p where p.session_id = s.session_id);
$$;

revoke all on function public.vc_month(), public.vc_can_join(bigint), public.vc_usage(), public.vc_session_add(text, bigint, uuid), public.vc_session_owner(text),
  public.vc_key_status(boolean, text), public.vc_tidy() from public, anon, authenticated;
grant execute on function public.vc_session_add(text, bigint, uuid), public.vc_session_owner(text), public.vc_key_status(boolean, text), public.vc_tidy() to service_role;
revoke all on function public.vc_ticket(bigint), public.vc_beat(bigint, text, jsonb, boolean, boolean), public.vc_leave(bigint), public.vc_now(),
  public.vc_settings_save(int, int), public.vc_resume_month(boolean) from public, anon;
grant execute on function public.vc_ticket(bigint), public.vc_beat(bigint, text, jsonb, boolean, boolean), public.vc_leave(bigint), public.vc_now(),
  public.vc_settings_save(int, int), public.vc_resume_month(boolean) to authenticated;

commit;
