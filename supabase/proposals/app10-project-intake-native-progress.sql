-- PROPOSED MIGRATION (review + disposable-DB test required; NOT applied to production).
-- App 10 / Project intake: native projects, request conversion, and client-safe progress publishing.
-- Designed against the live HQ schema inspected 2026-12-14.
begin;

-- Preserve origin explicitly. Existing rows are client projects and remain so.
alter table public.projects
  add column if not exists origin_kind text not null default 'client'
    check (origin_kind in ('client','native')),
  add column if not exists source_channel text not null default 'client_portal',
  add column if not exists source_domain text,
  add column if not exists source_request_id bigint;

alter table public.projects alter column client_id drop not null;

alter table public.projects
  add constraint projects_origin_client_consistency
  check ((origin_kind = 'client' and client_id is not null) or
         (origin_kind = 'native' and client_id is null));

alter table public.projects
  add constraint projects_source_request_fkey
  foreign key (source_request_id) references public.service_requests(id) on delete set null;

create unique index if not exists projects_source_request_unique
  on public.projects(source_request_id) where source_request_id is not null;

-- Capture intake provenance without conflating the public channels.
alter table public.service_requests
  add column if not exists source_channel text not null default 'client_portal',
  add column if not exists source_domain text;

-- HQ-only intake queue. Client accounts never receive this cross-client list.
create or replace function public.project_requests_list()
returns json
language plpgsql stable security definer set search_path to ''
as $requests$
begin
  if not (public.is_admin() or public.has_permission('projects.manage')) then
    raise exception 'You cannot review service requests.' using errcode = '42501';
  end if;
  return (
    select coalesce(json_agg(x order by x.created_at desc), '[]'::json)
    from (
      select r.id, r.client_id, coalesce(nullif(p.company,''),p.name) as client_name,
             r.service, r.details, r.budget, r.status, r.created_at,
             r.source_channel, r.source_domain, r.project_id
      from public.service_requests r
      left join public.profiles p on p.id = r.client_id
      where r.status in ('new','quoted','accepted')
      order by r.created_at desc
      limit 100
    ) x
  );
end $;

-- Native work is created only by authorised HQ managers. It cannot be created by a client.
create or replace function public.project_create_native(
  name_ text, description_ text, owner_ uuid, starts_ date default null, due_ date default null
) returns bigint
language plpgsql volatile security definer set search_path to ''
as $$
declare
  me uuid := auth.uid();
  nm text := btrim(coalesce(name_, ''));
  ds text := nullif(btrim(coalesce(description_, '')), '');
  nid bigint;
begin
  if not (public.is_admin() or public.has_permission('projects.manage')) then
    raise exception 'You cannot create native projects.' using errcode = '42501';
  end if;
  if char_length(nm) < 2 or char_length(nm) > 160 then
    raise exception 'Give the project a name (2 to 160 characters).';
  end if;
  if owner_ is null then raise exception 'Choose the accountable owner.'; end if;
  if due_ is not null and starts_ is not null and due_ < starts_ then
    raise exception 'The due date is before the start date.';
  end if;
  if due_ is not null and due_ < current_date then raise exception 'The due date is in the past.'; end if;
  if not exists (
    select 1 from public.profiles p where p.id = owner_
      and (p.role = 'admin' or exists (
        select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))
  ) then raise exception 'The accountable owner must be active staff or the owner.'; end if;

  insert into public.projects
    (client_id, name, plan, description, owner_id, status, starts_on, due_on,
     origin_kind, source_channel)
  values
    (null, nm, 'Network', ds, owner_, 'planned', starts_, due_, 'native', 'internal_hq')
  returning id into nid;

  insert into public.project_events(project_id, actor, kind, detail)
  values (nid, me, 'created',
    jsonb_build_object('name', nm, 'owner', owner_, 'origin_kind', 'native'));
  return nid;
end $$;

-- Convert only an accepted client request. Row lock + unique source_request_id make
-- retries safe and prevent two managers creating duplicate projects.
create or replace function public.project_convert_service_request(
  request_id_ bigint, owner_ uuid, starts_ date default null, due_ date default null
) returns bigint
language plpgsql volatile security definer set search_path to ''
as $$
declare
  me uuid := auth.uid();
  r public.service_requests;
  existing_id bigint;
  nid bigint;
begin
  if not (public.is_admin() or public.has_permission('projects.manage')) then
    raise exception 'You cannot convert service requests.' using errcode = '42501';
  end if;
  if owner_ is null or not exists (
    select 1 from public.profiles p where p.id = owner_
      and (p.role = 'admin' or exists (
        select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))
  ) then raise exception 'Choose an active staff owner.'; end if;
  if due_ is not null and starts_ is not null and due_ < starts_ then
    raise exception 'The due date is before the start date.';
  end if;

  select * into r from public.service_requests where id = request_id_ for update;
  if not found then raise exception 'Service request not found.'; end if;
  if r.status <> 'accepted' then
    raise exception 'The request must be accepted before it becomes a project.';
  end if;

  select id into existing_id from public.projects where source_request_id = r.id;
  if existing_id is not null then return existing_id; end if;

  if r.project_id is not null then
    -- A request already attached to a project may only reuse that same client's project.
    if not exists (
      select 1 from public.projects p
      where p.id = r.project_id and p.client_id = r.client_id
        and p.origin_kind = 'client'
    ) then raise exception 'The selected project does not match this client request.'; end if;
    update public.projects
       set source_request_id = r.id,
           source_channel = r.source_channel,
           source_domain = r.source_domain,
           updated_at = now()
     where id = r.project_id and source_request_id is null;
    select id into existing_id from public.projects where source_request_id = r.id;
    if existing_id is not null then return existing_id; end if;
    raise exception 'This request or project is already linked to another source request.';
  end if;

  insert into public.projects
    (client_id, organization_id, name, plan, description, owner_id, status,
     starts_on, due_on, origin_kind, source_channel, source_domain, source_request_id,
     service_name)
  values
    (r.client_id, r.organization_id, r.service, 'Network', r.details, owner_, 'planned',
     starts_, due_, 'client', coalesce(r.source_channel, 'client_portal'),
     r.source_domain, r.id, r.service)
  returning id into nid;

  update public.service_requests set project_id = nid where id = r.id;
  insert into public.project_events(project_id, actor, kind, detail)
  values (nid, me, 'created',
    jsonb_build_object('source_request_id', r.id, 'source_channel', r.source_channel,
                       'source_domain', r.source_domain, 'origin_kind', 'client'));
  return nid;
exception
  when unique_violation then
    select id into existing_id from public.projects where source_request_id = request_id_;
    if existing_id is not null then return existing_id; end if;
    raise;
end $$;

-- Client-safe updates are intentionally separate from private project_events and work_events.
-- Only project managers/admins or the accountable project owner may publish them.
create or replace function public.project_publish_update(pid bigint, text_ text)
returns bigint
language plpgsql volatile security definer set search_path to ''
as $$
declare
  me uuid := auth.uid();
  t text := btrim(coalesce(text_, ''));
  client_ uuid;
  update_id bigint;
begin
  if not (public.is_admin() or public.has_permission('projects.manage')
          or public.project_role(pid) = 'owner') then
    raise exception 'You cannot publish a client update.' using errcode = '42501';
  end if;
  select client_id into client_ from public.projects where id = pid;
  if not found or client_ is null then
    raise exception 'Client updates can only be published for client projects.';
  end if;
  if char_length(t) < 1 or char_length(t) > 1000 then
    raise exception 'Write a client update (up to 1000 characters).';
  end if;

  insert into public.updates(project_id, text) values (pid, t) returning id into update_id;
  insert into public.project_events(project_id, actor, kind, detail)
  values (pid, me, 'updated', jsonb_build_object('client_update_id', update_id));
  return update_id;
end $$;

revoke all on function public.project_create_native(text,text,uuid,date,date),
  public.project_convert_service_request(bigint,uuid,date,date),
  public.project_publish_update(bigint,text), public.project_requests_list() from public, anon;
grant execute on function public.project_create_native(text,text,uuid,date,date),
  public.project_convert_service_request(bigint,uuid,date,date),
  public.project_publish_update(bigint,text), public.project_requests_list() to authenticated;

commit;
