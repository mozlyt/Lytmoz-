-- App 71 — Notifications Center: private in-app inbox, internal announcements and immutable activity.
begin;
insert into public.org_permissions(key,description) values
 ('notifications.view','View your in-app notification inbox'),
 ('notifications.manage','Publish organization-wide in-app announcements')
on conflict(key) do update set description=excluded.description;

create table public.hq_notifications (
 id bigint generated always as identity primary key,
 recipient_id uuid not null references public.profiles(id) on delete restrict,
 title text not null check(char_length(trim(title)) between 2 and 160),
 body text not null check(char_length(trim(body)) between 1 and 4000),
 category text not null default 'system' check(category in ('announcement','operations','system','security')),
 priority text not null default 'normal' check(priority in ('normal','high','urgent')),
 source_app text not null default 'HQ' check(char_length(source_app) between 1 and 80),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp(),
 read_at timestamptz,
 archived_at timestamptz,
 check(read_at is null or read_at>=created_at),
 check(archived_at is null or archived_at>=created_at)
);
create index hq_notifications_recipient_idx on public.hq_notifications(recipient_id,created_at desc);
create index hq_notifications_unread_idx on public.hq_notifications(recipient_id,created_at desc) where read_at is null and archived_at is null;

create table public.hq_notification_events (
 id bigint generated always as identity primary key,
 notification_id bigint references public.hq_notifications(id) on delete set null,
 recipient_id uuid references public.profiles(id) on delete set null,
 event_type text not null check(event_type in ('created','read','archived')),
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_notification_events_created_idx on public.hq_notification_events(created_at desc);
alter table public.hq_notifications enable row level security;
alter table public.hq_notification_events enable row level security;
revoke all on public.hq_notifications,public.hq_notification_events from public,anon,authenticated;
revoke all on sequence public.hq_notifications_id_seq,public.hq_notification_events_id_seq from public,anon,authenticated;

create or replace function public.nc_events_immutable() returns trigger
language plpgsql set search_path='' as $$ begin raise exception 'Notification activity is append-only.'; end $$;
create trigger hq_notification_events_immutable before update or delete on public.hq_notification_events
for each row execute function public.nc_events_immutable();

create or replace function public.nc_context() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('notifications.manage');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not(public.is_admin() or public.has_permission('notifications.view') or can_manage) then raise exception 'You cannot access Notifications Center.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',n.id,'title',n.title,'body',n.body,'category',n.category,'priority',n.priority,'source_app',n.source_app,'created_at',n.created_at,'read_at',n.read_at,'archived_at',n.archived_at) order by n.created_at desc),'[]'::jsonb) from (select * from public.hq_notifications where recipient_id=auth.uid() order by created_at desc limit 250)n),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('event_type',e.event_type,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_notification_events where recipient_id=auth.uid() order by created_at desc limit 50)e)
 );
end $$;

create or replace function public.nc_mark_read(notification_id_ bigint) returns void
language plpgsql security definer set search_path='' as $$
declare changed_id bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 update public.hq_notifications set read_at=clock_timestamp() where id=notification_id_ and recipient_id=auth.uid() and read_at is null and archived_at is null returning id into changed_id;
 if changed_id is not null then insert into public.hq_notification_events(notification_id,recipient_id,event_type) values(changed_id,auth.uid(),'read'); end if;
end $$;

create or replace function public.nc_archive(notification_id_ bigint) returns void
language plpgsql security definer set search_path='' as $$
declare changed_id bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 update public.hq_notifications set archived_at=clock_timestamp(),read_at=coalesce(read_at,clock_timestamp()) where id=notification_id_ and recipient_id=auth.uid() and archived_at is null returning id into changed_id;
 if changed_id is not null then insert into public.hq_notification_events(notification_id,recipient_id,event_type) values(changed_id,auth.uid(),'archived'); end if;
end $$;

create or replace function public.nc_publish(title_ text,body_ text,category_ text,priority_ text,source_app_ text default 'HQ') returns integer
language plpgsql security definer set search_path='' as $$
declare p record; new_id bigint; created_count integer:=0;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('notifications.manage')) then
  raise exception 'Notification management permission is required.' using errcode='42501';
 end if;
 if char_length(trim(coalesce(title_,''))) not between 2 and 160 or char_length(trim(coalesce(body_,''))) not between 1 and 4000 then raise exception 'Enter a title and message within the allowed limits.' using errcode='22023'; end if;
 if coalesce(category_,'') not in ('announcement','operations','system','security') or coalesce(priority_,'') not in ('normal','high','urgent') or char_length(coalesce(source_app_,'HQ')) not between 1 and 80 then raise exception 'Invalid notification category, priority or source.' using errcode='22023'; end if;
 for p in select pr.id from public.profiles pr where public.ap_active_staff(pr.id) loop
  insert into public.hq_notifications(recipient_id,title,body,category,priority,source_app,created_by)
  values(p.id,trim(title_),trim(body_),category_,priority_,coalesce(source_app_,'HQ'),auth.uid()) returning id into new_id;
  insert into public.hq_notification_events(notification_id,recipient_id,event_type,detail) values(new_id,p.id,'created',jsonb_build_object('source_app',coalesce(source_app_,'HQ')));
  created_count:=created_count+1;
 end loop;
 return created_count;
end $$;

revoke all on function public.nc_context() from public,anon;
revoke all on function public.nc_mark_read(bigint) from public,anon;
revoke all on function public.nc_archive(bigint) from public,anon;
revoke all on function public.nc_publish(text,text,text,text,text) from public,anon;
grant execute on function public.nc_context() to authenticated;
grant execute on function public.nc_mark_read(bigint) to authenticated;
grant execute on function public.nc_archive(bigint) to authenticated;
grant execute on function public.nc_publish(text,text,text,text,text) to authenticated;
commit;
