-- App 59 — Social Media. Channel registry and editorial planning only; no OAuth or publishing.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 59, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('content.view','View social channels and content plans',59,'normal'),
 ('content.manage','Manage social channels and content plans',59,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.social_media_channels (
 id bigint generated always as identity primary key,
 platform text not null check(platform in ('Facebook','Instagram','LinkedIn','TikTok','YouTube','X','Pinterest','Other')),
 channel_name text not null check(char_length(trim(channel_name)) between 2 and 120),
 handle text check(handle is null or char_length(handle)<=120),
 profile_url text check(profile_url is null or (char_length(profile_url)<=500 and profile_url ~* '^https?://')),
 status text not null default 'active' check(status in ('active','paused')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index social_media_channels_status_idx on public.social_media_channels(status,platform);
create table public.social_media_posts (
 id bigint generated always as identity primary key,
 title text not null default '' check(char_length(title)<=180),
 channel_id bigint not null references public.social_media_channels(id) on delete restrict,
 body text not null check(char_length(trim(body)) between 1 and 10000),
 format text not null default 'text' check(format in ('text','image','video','carousel','story','link')),
 scheduled_for timestamptz,
 status text not null default 'draft' check(status in ('draft','review','approved','scheduled','published','archived')),
 notes text check(notes is null or char_length(notes)<=2000),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(status<>'scheduled' or scheduled_for is not null)
);
create index social_media_posts_calendar_idx on public.social_media_posts(scheduled_for,status);
create table public.social_media_events (
 id bigint generated always as identity primary key,
 channel_id bigint references public.social_media_channels(id) on delete set null,
 post_id bigint references public.social_media_posts(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('channel_created','channel_updated','post_created','post_updated','status_changed')),
 detail jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index social_media_events_post_idx on public.social_media_events(post_id,at desc);
create or replace function public.social_media_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Social media history is append-only.'; end $$;
create trigger social_media_events_no_edit before update or delete on public.social_media_events for each row execute function public.social_media_events_no_edit();

alter table public.social_media_channels enable row level security;
alter table public.social_media_posts enable row level security;
alter table public.social_media_events enable row level security;
revoke all on public.social_media_channels,public.social_media_posts,public.social_media_events from public,anon,authenticated;
revoke all on sequence public.social_media_channels_id_seq,public.social_media_posts_id_seq,public.social_media_events_id_seq from public,anon,authenticated;

create or replace function public.social_media_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); can_manage boolean:=public.is_admin() or public.has_permission('content.manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or public.has_permission('content.view')) then raise exception 'You cannot view Social Media.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'channels',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'platform',c.platform,'channel_name',c.channel_name,'handle',c.handle,'profile_url',c.profile_url,'status',c.status) order by c.platform,c.channel_name),'[]'::jsonb) from public.social_media_channels c),
  'posts',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'channel_id',p.channel_id,'body',p.body,'format',p.format,'scheduled_for',p.scheduled_for,'status',p.status,'notes',p.notes,'updated_at',p.updated_at) order by p.scheduled_for nulls last,p.updated_at desc),'[]'::jsonb) from public.social_media_posts p),
  'stats',jsonb_build_object('channels',(select count(*) from public.social_media_channels),'posts',(select count(*) from public.social_media_posts),'review',(select count(*) from public.social_media_posts where status='review'),'scheduled',(select count(*) from public.social_media_posts where status='scheduled'))
 );
end $$;

create or replace function public.social_media_channel_save(channel_id_ bigint,platform_ text,channel_name_ text,handle_ text,profile_url_ text,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('content.manage')) or not public.is_staff() then raise exception 'You cannot manage social channels.' using errcode='42501'; end if;
 if platform_ not in ('Facebook','Instagram','LinkedIn','TikTok','YouTube','X','Pinterest','Other') or char_length(trim(coalesce(channel_name_,''))) not between 2 and 120 or char_length(coalesce(handle_,''))>120 or char_length(coalesce(profile_url_,''))>500 or status_ not in ('active','paused') then raise exception 'Check the channel details.'; end if;
 if nullif(trim(coalesce(profile_url_,'')),'') is not null and profile_url_ !~* '^https?://' then raise exception 'Profile URL must start with http:// or https://'; end if;
 if channel_id_ is null then
  insert into public.social_media_channels(platform,channel_name,handle,profile_url,status) values(platform_,trim(channel_name_),nullif(trim(handle_),''),nullif(trim(profile_url_),''),status_) returning id into out_id;
  insert into public.social_media_events(channel_id,kind,detail) values(out_id,'channel_created',jsonb_build_object('platform',platform_,'channel_name',trim(channel_name_)));
 else
  update public.social_media_channels set platform=platform_,channel_name=trim(channel_name_),handle=nullif(trim(handle_),''),profile_url=nullif(trim(profile_url_),''),status=status_,updated_by=auth.uid(),updated_at=now() where id=channel_id_ returning id into out_id;
  if out_id is null then raise exception 'Channel not found.'; end if;
  insert into public.social_media_events(channel_id,kind,detail) values(out_id,'channel_updated',jsonb_build_object('platform',platform_,'status',status_));
 end if;
 return out_id;
end $$;

create or replace function public.social_media_post_save(post_id_ bigint,title_ text,channel_id_ bigint,body_ text,format_ text,scheduled_for_ timestamptz,status_ text,notes_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text;
begin
 if not (public.is_admin() or public.has_permission('content.manage')) or not public.is_staff() then raise exception 'You cannot manage social posts.' using errcode='42501'; end if;
 if char_length(coalesce(title_,''))>180 or char_length(trim(coalesce(body_,''))) not between 1 and 10000 or char_length(coalesce(notes_,''))>2000 or format_ not in ('text','image','video','carousel','story','link') or status_ not in ('draft','review','approved','scheduled','published','archived') then raise exception 'Check the post details.'; end if;
 if status_='scheduled' and scheduled_for_ is null then raise exception 'A planned post requires a date and time.'; end if;
 if not exists(select 1 from public.social_media_channels where id=channel_id_) then raise exception 'Choose a registered channel.'; end if;
 if post_id_ is null then
  insert into public.social_media_posts(title,channel_id,body,format,scheduled_for,status,notes) values(coalesce(title_,''),channel_id_,body_,format_,scheduled_for_,status_,nullif(notes_,'')) returning id into out_id;
  insert into public.social_media_events(post_id,channel_id,kind,detail) values(out_id,channel_id_,'post_created',jsonb_build_object('status',status_,'format',format_));
 else
  select status into old_status from public.social_media_posts where id=post_id_ for update;
  if not found then raise exception 'Post not found.'; end if;
  update public.social_media_posts set title=coalesce(title_,''),channel_id=channel_id_,body=body_,format=format_,scheduled_for=scheduled_for_,status=status_,notes=nullif(notes_,''),updated_by=auth.uid(),updated_at=now() where id=post_id_ returning id into out_id;
  insert into public.social_media_events(post_id,channel_id,kind,detail) values(out_id,channel_id_,case when old_status is distinct from status_ then 'status_changed' else 'post_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

revoke all on function public.social_media_events_no_edit(),public.social_media_context(),public.social_media_channel_save(bigint,text,text,text,text,text),public.social_media_post_save(bigint,text,bigint,text,text,timestamptz,text,text) from public,anon;
grant execute on function public.social_media_context(),public.social_media_channel_save(bigint,text,text,text,text,text),public.social_media_post_save(bigint,text,bigint,text,text,timestamptz,text,text) to authenticated;
revoke all on function public.social_media_events_no_edit() from public, anon, authenticated;
commit;
