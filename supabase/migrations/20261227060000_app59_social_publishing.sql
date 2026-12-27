-- App 59 Social Media: post to a Facebook Page and to Instagram from HQ (26 Dec 2026).
-- A post goes public only when the owner presses Post or Schedule for that one post. Nothing posts by itself:
-- a post waits in the queue only because the owner put it there, and the owner can take it back out until it goes.
-- The connection key (a Facebook Page access token) is kept in the Vault. It never goes back to the browser;
-- only the social-publish function reads it, with the service role.
-- What goes out is what the owner saw: the words and the picture are copied at the moment Post or Schedule is pressed,
-- and the post cannot be edited while it waits. A post that may have gone out is never tried again by itself.
begin;

-- ---------- history kinds ----------
alter table public.social_media_events drop constraint social_media_events_kind_check;
alter table public.social_media_events add constraint social_media_events_kind_check check (kind in
 ('channel_created','channel_updated','post_created','post_updated','status_changed',
  'channel_connected','channel_disconnected','publish_requested','publish_cancelled','published','publish_failed'));

-- ---------- connections ----------
create table public.social_media_connections (
 channel_id bigint primary key references public.social_media_channels(id) on delete cascade,
 platform text not null check (platform in ('Facebook','Instagram')),
 account_id text not null check (account_id ~ '^[0-9]{5,30}$'),
 account_name text not null default '' check (char_length(account_name) <= 200),
 page_id text check (page_id is null or page_id ~ '^[0-9]{5,30}$'),
 token_secret_id uuid not null,
 token_last4 text,
 token_expires_at timestamptz,
 connected_by uuid references public.profiles(id) on delete set null,
 connected_at timestamptz not null default now(),
 checked_at timestamptz,
 last_error text check (last_error is null or char_length(last_error) <= 400)
);
alter table public.social_media_connections enable row level security;
revoke all on public.social_media_connections from public, anon, authenticated;

-- ---------- posting state on each post ----------
alter table public.social_media_posts
 add column publish_status text not null default 'none' check (publish_status in ('none','queued','posting','posted','failed')),
 add column publish_at timestamptz,
 add column publish_text text,
 add column publish_picture text,
 add column publish_requested_by uuid references public.profiles(id) on delete set null,
 add column publish_requested_at timestamptz,
 add column publish_attempts int not null default 0,
 add column publish_error text check (publish_error is null or char_length(publish_error) <= 400),
 add column external_id text,
 add column external_url text check (external_url is null or external_url ~ '^https://'),
 add column published_at timestamptz;
create index social_media_posts_queue_idx on public.social_media_posts(publish_status, publish_at) where publish_status in ('queued','posting');

-- ---------- settings for the posting job ----------
create table public.social_media_settings (
 id int primary key default 1 check (id = 1),
 function_url text not null,
 hook_secret_id uuid not null,
 daily_limit int not null default 25 check (daily_limit between 1 and 50),
 last_run_at timestamptz, last_run_note text
);
insert into public.social_media_settings(id, function_url, hook_secret_id)
values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/social-publish',
        vault.create_secret(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 'lytmoz_social_hook_' || replace(gen_random_uuid()::text, '-', ''), 'Shared secret: database job to social-publish'));
alter table public.social_media_settings enable row level security;
revoke all on public.social_media_settings from public, anon, authenticated;

-- ---------- helpers ----------
-- The picture a post would use: the full-size export of the first approved Design Studio design linked to it.
create or replace function public.social_post_picture(post_id_ bigint)
returns text language sql stable security definer set search_path = '' as $$
 select d.export_path from public.design_post_links l join public.design_items d on d.id = l.design_id
 where l.post_id = post_id_ and d.status = 'approved' and d.binned_at is null and d.export_path is not null
 order by l.linked_at limit 1;
$$;

-- asks the social-publish function to work now
create or replace function public.social_kick()
returns void language plpgsql security definer set search_path = '' as $$
declare s public.social_media_settings; hook text;
begin
 begin
  select * into s from public.social_media_settings where id = 1;
  select decrypted_secret into hook from vault.decrypted_secrets where id = s.hook_secret_id;
  perform net.http_post(url := s.function_url, body := jsonb_build_object('action', 'run'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-social-hook', hook), timeout_milliseconds := 120000);
 exception when others then raise warning 'social run not started: %', sqlerrm;
 end;
end $$;

-- ---------- what HQ shows (no keys, ever) ----------
create or replace function public.social_media_context()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := auth.uid(); can_manage boolean := public.is_admin() or public.has_permission('content.manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
 if not (can_manage or public.has_permission('content.view')) then raise exception 'You cannot view Social Media.' using errcode = '42501'; end if;
 return jsonb_build_object(
  'can_manage', can_manage,
  'can_publish', public.is_admin(),
  'channels', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'platform', c.platform, 'channel_name', c.channel_name, 'handle', c.handle,
      'profile_url', c.profile_url, 'status', c.status,
      'connection', (select jsonb_build_object('account_name', k.account_name, 'account_id', k.account_id, 'expires_at', k.token_expires_at,
          'connected_at', k.connected_at, 'checked_at', k.checked_at, 'error', k.last_error)
        from public.social_media_connections k where k.channel_id = c.id)) order by c.platform, c.channel_name), '[]'::jsonb) from public.social_media_channels c),
  'posts', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title, 'channel_id', p.channel_id, 'body', p.body, 'format', p.format,
      'scheduled_for', p.scheduled_for, 'status', p.status, 'notes', p.notes, 'updated_at', p.updated_at,
      'publish_status', p.publish_status, 'publish_at', p.publish_at, 'publish_error', p.publish_error,
      'external_url', p.external_url, 'published_at', p.published_at) order by p.scheduled_for nulls last, p.updated_at desc), '[]'::jsonb) from public.social_media_posts p),
  'stats', jsonb_build_object('channels', (select count(*) from public.social_media_channels), 'posts', (select count(*) from public.social_media_posts),
      'review', (select count(*) from public.social_media_posts where status = 'review'), 'scheduled', (select count(*) from public.social_media_posts where status = 'scheduled'),
      'queued', (select count(*) from public.social_media_posts where publish_status in ('queued','posting')),
      'posted', (select count(*) from public.social_media_posts where publish_status = 'posted'))
 );
end $$;

-- Saving a post: unchanged, except a post that is waiting to go out, going out or already out can't be changed here.
create or replace function public.social_media_post_save(post_id_ bigint, title_ text, channel_id_ bigint, body_ text, format_ text, scheduled_for_ timestamptz, status_ text, notes_ text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare out_id bigint; old_status text; old_pub text;
begin
 if not (public.is_admin() or public.has_permission('content.manage')) or not public.is_staff() then raise exception 'You cannot manage social posts.' using errcode = '42501'; end if;
 if char_length(coalesce(title_, '')) > 180 or char_length(trim(coalesce(body_, ''))) not between 1 and 10000 or char_length(coalesce(notes_, '')) > 2000
   or format_ not in ('text','image','video','carousel','story','link') or status_ not in ('draft','review','approved','scheduled','published','archived') then raise exception 'Check the post details.'; end if;
 if status_ = 'scheduled' and scheduled_for_ is null then raise exception 'A planned post requires a date and time.'; end if;
 if not exists (select 1 from public.social_media_channels where id = channel_id_) then raise exception 'Choose a registered channel.'; end if;
 if post_id_ is null then
  if status_ = 'published' then raise exception 'Check the post details.'; end if;
  insert into public.social_media_posts(title, channel_id, body, format, scheduled_for, status, notes) values (coalesce(title_, ''), channel_id_, body_, format_, scheduled_for_, status_, nullif(notes_, '')) returning id into out_id;
  insert into public.social_media_events(post_id, channel_id, kind, detail) values (out_id, channel_id_, 'post_created', jsonb_build_object('status', status_, 'format', format_));
 else
  select status, publish_status into old_status, old_pub from public.social_media_posts where id = post_id_ for update;
  if not found then raise exception 'Post not found.'; end if;
  if old_pub in ('queued','posting') then raise exception 'This post is waiting to go out. Take it out of the queue first, then change it.'; end if;
  if old_pub = 'posted' then raise exception 'This post is already on the page. Change it there, or write a new post.'; end if;
  if status_ = 'published' and old_status is distinct from 'published' then raise exception 'A post is marked posted only when HQ posts it.'; end if;
  update public.social_media_posts set title = coalesce(title_, ''), channel_id = channel_id_, body = body_, format = format_, scheduled_for = scheduled_for_, status = status_,
   notes = nullif(notes_, ''), updated_by = auth.uid(), updated_at = now() where id = post_id_ returning id into out_id;
  insert into public.social_media_events(post_id, channel_id, kind, detail) values (out_id, channel_id_, case when old_status is distinct from status_ then 'status_changed' else 'post_updated' end, jsonb_build_object('from_status', old_status, 'to_status', status_));
 end if;
 return out_id;
end $$;

-- ---------- owner: Post now, Schedule, take back, disconnect ----------
create or replace function public.social_publish(post_id_ bigint, at_ timestamptz default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.social_media_posts; c public.social_media_channels; k public.social_media_connections; pic text; when_ timestamptz; lim int; done24 int; tags int; w numeric; h numeric;
begin
 if not public.is_admin() then raise exception 'Only the owner can post to social media.' using errcode = '42501'; end if;
 select * into p from public.social_media_posts where id = post_id_ for update;
 if not found then raise exception 'Post not found.'; end if;
 if p.publish_status in ('queued','posting') then raise exception 'This post is already waiting to go out.'; end if;
 if p.publish_status = 'posted' then raise exception 'This post is already on the page.'; end if;
 if p.status = 'archived' then raise exception 'This post is archived. Bring it back first.'; end if;
 select * into c from public.social_media_channels where id = p.channel_id;
 if c.platform not in ('Facebook','Instagram') then raise exception 'HQ can post to Facebook and Instagram only. Post this one yourself on %.', c.platform; end if;
 if c.status <> 'active' then raise exception 'This channel is paused. Make it active first.'; end if;
 select * into k from public.social_media_connections where channel_id = c.id;
 if not found then raise exception 'Connect % first (Channels, then Connect for posting).', c.platform; end if;
 if k.token_expires_at is not null and k.token_expires_at < now() + interval '10 minutes' then raise exception 'The connection for % has run out. Connect it again.', c.platform; end if;
 pic := public.social_post_picture(p.id);
 if c.platform = 'Instagram' then
  if pic is null then raise exception 'Instagram needs a picture. Link an approved design to this post in Design Studio first.'; end if;
  select d.width, d.height into w, h from public.design_items d where d.export_path = pic limit 1;
  if coalesce(h, 0) > 0 and (w / h < 0.795 or w / h > 1.915) then
   raise exception 'Instagram takes pictures from 4:5 (tall) to 1.91:1 (wide). This design is % by %. Make it in a post size in Design Studio.', w, h; end if;
  if char_length(p.body) > 2200 then raise exception 'Instagram allows 2,200 characters. This post has %.', char_length(p.body); end if;
  select count(*) into tags from regexp_matches(p.body, '#[[:alnum:]_]+', 'g');
  if tags > 30 then raise exception 'Instagram allows 30 hashtags. This post has %.', tags; end if;
 elsif char_length(p.body) > 5000 then raise exception 'Keep a Facebook post under 5,000 characters. This post has %.', char_length(p.body);
 end if;
 when_ := coalesce(at_, now());
 if when_ < now() + interval '2 minutes' then when_ := now(); end if;
 if when_ > now() + interval '60 days' then raise exception 'Schedule up to 60 days ahead.'; end if;
 select daily_limit into lim from public.social_media_settings where id = 1;
 select count(*) into done24 from public.social_media_posts where channel_id = c.id and (publish_status in ('queued','posting') or (publish_status = 'posted' and published_at > now() - interval '24 hours'));
 if done24 >= lim then raise exception 'That is % posts for this channel in a day. Try again tomorrow.', lim; end if;
 update public.social_media_posts set publish_status = 'queued', publish_at = when_, publish_text = p.body, publish_picture = pic, publish_requested_by = auth.uid(),
  publish_requested_at = now(), publish_attempts = 0, publish_error = null, updated_at = now() where id = p.id;
 insert into public.social_media_events(post_id, channel_id, kind, detail)
  values (p.id, c.id, 'publish_requested', jsonb_build_object('at', when_, 'picture', pic is not null));
 if when_ <= now() then perform public.social_kick(); end if;
 return jsonb_build_object('status', 'queued', 'publish_at', when_);
end $$;

create or replace function public.social_cancel(post_id_ bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.social_media_posts;
begin
 if not public.is_admin() then raise exception 'Only the owner can do that.' using errcode = '42501'; end if;
 select * into p from public.social_media_posts where id = post_id_ for update;
 if not found then raise exception 'Post not found.'; end if;
 if p.publish_status = 'posting' then raise exception 'It is going out right now, so it can no longer be stopped.'; end if;
 if p.publish_status not in ('queued','failed') then raise exception 'This post is not waiting to go out.'; end if;
 update public.social_media_posts set publish_status = 'none', publish_at = null, publish_text = null, publish_picture = null, publish_error = null, updated_at = now() where id = p.id;
 insert into public.social_media_events(post_id, channel_id, kind, detail) values (p.id, p.channel_id, 'publish_cancelled', '{}'::jsonb);
 return jsonb_build_object('status', 'none');
end $$;

create or replace function public.social_disconnect(channel_id_ bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid;
begin
 if not public.is_admin() then raise exception 'Only the owner can do that.' using errcode = '42501'; end if;
 perform public.owner_step_up();
 if exists (select 1 from public.social_media_posts where channel_id = channel_id_ and publish_status in ('queued','posting')) then
  raise exception 'Posts are waiting to go out on this channel. Take them out of the queue first.'; end if;
 delete from public.social_media_connections where channel_id = channel_id_ returning token_secret_id into sid;
 if sid is null then raise exception 'This channel is not connected.'; end if;
 begin delete from vault.secrets where id = sid; exception when others then perform vault.update_secret(sid, 'removed-' || gen_random_uuid()::text); end;
 insert into public.social_media_events(channel_id, kind, detail) values (channel_id_, 'channel_disconnected', '{}'::jsonb);
end $$;

-- ---------- the social-publish function (service role only) ----------
-- Called by the function with the owner's own sign-in, before it reads the key they pasted.
create or replace function public.social_connect_ticket(channel_id_ bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.social_media_channels;
begin
 if not public.is_admin() then raise exception 'Only the owner can connect social accounts.' using errcode = '42501'; end if;
 perform public.owner_step_up();
 select * into c from public.social_media_channels where id = channel_id_;
 if not found then raise exception 'Channel not found.'; end if;
 if c.platform not in ('Facebook','Instagram') then raise exception 'HQ can post to Facebook and Instagram only.'; end if;
 return jsonb_build_object('channel_id', c.id, 'platform', c.platform, 'channel_name', c.channel_name, 'by', auth.uid());
end $$;

create or replace function public.social_connect_save(channel_id_ bigint, account_id_ text, account_name_ text, page_id_ text, token_ text, expires_at_ timestamptz, by_ uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.social_media_channels; sid uuid; t text := btrim(coalesce(token_, ''));
begin
 select * into c from public.social_media_channels where id = channel_id_;
 if not found or c.platform not in ('Facebook','Instagram') then raise exception 'Channel not found.'; end if;
 if length(t) < 30 or t ~ '\s' then raise exception 'That key does not look right.'; end if;
 select token_secret_id into sid from public.social_media_connections where channel_id = c.id;
 if sid is null then
  sid := vault.create_secret(t, 'lytmoz_social_' || c.id || '_' || replace(gen_random_uuid()::text, '-', ''), 'Lytmoz HQ ' || c.platform || ' page key');
 else
  perform vault.update_secret(sid, t);
 end if;
 insert into public.social_media_connections(channel_id, platform, account_id, account_name, page_id, token_secret_id, token_last4, token_expires_at, connected_by, connected_at, checked_at, last_error)
 values (c.id, c.platform, account_id_, left(coalesce(account_name_, ''), 200), page_id_, sid, right(t, 4), expires_at_, by_, now(), now(), null)
 on conflict (channel_id) do update set account_id = excluded.account_id, account_name = excluded.account_name, page_id = excluded.page_id, token_secret_id = excluded.token_secret_id,
  token_last4 = excluded.token_last4, token_expires_at = excluded.token_expires_at, connected_by = excluded.connected_by, connected_at = now(), checked_at = now(), last_error = null;
 insert into public.social_media_events(channel_id, actor, kind, detail) values (c.id, by_, 'channel_connected', jsonb_build_object('account', left(coalesce(account_name_, ''), 200)));
end $$;

-- The connection for a check, with its key.
create or replace function public.social_connection(channel_id_ bigint)
returns jsonb language sql stable security definer set search_path = '' as $$
 select jsonb_build_object('channel_id', k.channel_id, 'platform', k.platform, 'account_id', k.account_id, 'page_id', k.page_id,
   'token', (select decrypted_secret from vault.decrypted_secrets where id = k.token_secret_id))
 from public.social_media_connections k where k.channel_id = channel_id_;
$$;

create or replace function public.social_connection_note(channel_id_ bigint, error_ text)
returns void language sql security definer set search_path = '' as $$
 update public.social_media_connections set checked_at = now(), last_error = nullif(left(coalesce(error_, ''), 400), '') where channel_id = channel_id_;
$$;

create or replace function public.social_hook()
returns text language sql stable security definer set search_path = '' as $$
 select decrypted_secret from vault.decrypted_secrets where id = (select hook_secret_id from public.social_media_settings where id = 1);
$$;

-- Hands out posts that are due. A post left in 'posting' for 15 minutes may or may not have gone out,
-- so it is marked failed for the owner to check, never tried again by itself.
create or replace function public.social_claim(max_ int default 5)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r record; out_ jsonb := '[]'::jsonb;
begin
 update public.social_media_posts set publish_status = 'failed',
  publish_error = 'HQ could not tell whether this went out. Look at the page before you try again.'
 where publish_status = 'posting' and publish_requested_at is not null and updated_at < now() - interval '15 minutes';
 for r in
  select p.id, p.publish_text, p.publish_picture, k.platform, k.account_id, k.page_id, k.channel_id,
         (select decrypted_secret from vault.decrypted_secrets where id = k.token_secret_id) as token
  from public.social_media_posts p join public.social_media_connections k on k.channel_id = p.channel_id
  join public.social_media_channels c on c.id = p.channel_id
  where p.publish_status = 'queued' and p.publish_at <= now() and c.status = 'active'
  order by p.publish_at, p.id limit greatest(1, least(coalesce(max_, 5), 10))
  for update of p skip locked
 loop
  update public.social_media_posts set publish_status = 'posting', publish_attempts = publish_attempts + 1, updated_at = now() where id = r.id;
  out_ := out_ || jsonb_build_object('post_id', r.id, 'channel_id', r.channel_id, 'platform', r.platform, 'account_id', r.account_id, 'page_id', r.page_id,
   'token', r.token, 'text', r.publish_text, 'picture', r.publish_picture);
 end loop;
 return out_;
end $$;

-- Results: {post_id, ok, external_id, external_url, error, retry, bad_key}
create or replace function public.social_done(results jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare x jsonb; p public.social_media_posts; url text;
begin
 for x in select * from jsonb_array_elements(coalesce(results, '[]'::jsonb)) loop
  select * into p from public.social_media_posts where id = (x->>'post_id')::bigint and publish_status = 'posting' for update;
  if not found then continue; end if;
  if coalesce((x->>'ok')::boolean, false) then
   url := nullif(x->>'external_url', '');
   if url is not null and url !~ '^https://([a-z0-9-]+\.)*(facebook\.com|instagram\.com)/' then url := null; end if;
   update public.social_media_posts set publish_status = 'posted', status = 'published', published_at = now(), external_id = left(x->>'external_id', 100),
    external_url = url, publish_error = null, updated_at = now() where id = p.id;
   insert into public.social_media_events(post_id, channel_id, actor, kind, detail) values (p.id, p.channel_id, p.publish_requested_by, 'published', jsonb_build_object('url', url));
  elsif coalesce((x->>'retry')::boolean, false) and p.publish_attempts < 3 then
   update public.social_media_posts set publish_status = 'queued', publish_at = now() + interval '10 minutes',
    publish_error = left(coalesce(x->>'error', 'Will try again.'), 400), updated_at = now() where id = p.id;
  else
   update public.social_media_posts set publish_status = 'failed', publish_error = left(coalesce(x->>'error', 'It did not go out.'), 400), updated_at = now() where id = p.id;
   insert into public.social_media_events(post_id, channel_id, actor, kind, detail) values (p.id, p.channel_id, p.publish_requested_by, 'publish_failed', jsonb_build_object('error', left(coalesce(x->>'error', ''), 400)));
   if coalesce((x->>'bad_key')::boolean, false) then perform public.social_connection_note(p.channel_id, x->>'error'); end if;
  end if;
 end loop;
end $$;

create or replace function public.social_run_note(note_ text)
returns void language sql security definer set search_path = '' as $$
 update public.social_media_settings set last_run_at = now(), last_run_note = left(note_, 300) where id = 1;
$$;

-- every 5 minutes: work only when something is due
create or replace function public.social_tick()
returns void language plpgsql security definer set search_path = '' as $$
begin
 if exists (select 1 from public.social_media_posts where (publish_status = 'queued' and publish_at <= now()) or (publish_status = 'posting' and updated_at < now() - interval '15 minutes')) then
  perform public.social_kick();
 end if;
end $$;
select cron.schedule('social-posts', '*/5 * * * *', 'select public.social_tick()');

-- ---------- grants ----------
revoke all on function public.social_post_picture(bigint), public.social_kick(), public.social_media_context(), public.social_media_post_save(bigint,text,bigint,text,text,timestamptz,text,text),
 public.social_publish(bigint,timestamptz), public.social_cancel(bigint), public.social_disconnect(bigint), public.social_connect_ticket(bigint),
 public.social_connect_save(bigint,text,text,text,text,timestamptz,uuid), public.social_connection(bigint), public.social_connection_note(bigint,text),
 public.social_hook(), public.social_claim(int), public.social_done(jsonb), public.social_run_note(text), public.social_tick() from public, anon, authenticated;
grant execute on function public.social_media_context(), public.social_media_post_save(bigint,text,bigint,text,text,timestamptz,text,text),
 public.social_publish(bigint,timestamptz), public.social_cancel(bigint), public.social_disconnect(bigint), public.social_connect_ticket(bigint) to authenticated;
grant execute on function public.social_connect_save(bigint,text,text,text,text,timestamptz,uuid), public.social_connection(bigint), public.social_connection_note(bigint,text),
 public.social_hook(), public.social_claim(int), public.social_done(jsonb), public.social_run_note(text) to service_role;
commit;
