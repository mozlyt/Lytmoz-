-- App 57 — Service Contracts & SLAs.
-- Additive release candidate. Tracks contractual commitments and renewal dates;
-- does not alter Helpdesk ticket timers or Field Service scheduling in this phase.
begin;

insert into public.org_permissions(key,description) values
 ('servicecontracts.view','View client service agreements and SLA commitments'),
 ('servicecontracts.manage','Create, amend and administer service agreements')
on conflict(key) do update set description=excluded.description;

create table public.service_contracts (
 id bigint generated always as identity primary key,
 contract_number text not null check(char_length(trim(contract_number)) between 2 and 48),
 client_id uuid not null references public.profiles(id) on delete restrict,
 project_id bigint references public.projects(id) on delete set null,
 title text not null check(char_length(trim(title)) between 2 and 160),
 scope text check(scope is null or char_length(scope)<=4000),
 starts_on date not null,
 ends_on date,
 renewal_date date,
 status text not null default 'draft' check(status in ('draft','active','expired','terminated')),
 auto_renew boolean not null default false,
 notice_days smallint not null default 30 check(notice_days between 0 and 365),
 currency_code text not null default 'GHS' check(currency_code ~ '^[A-Z]{3}$'),
 contract_value numeric(14,2) check(contract_value is null or contract_value>=0),
 billing_cycle text not null default 'monthly' check(billing_cycle in ('one_off','monthly','quarterly','annual')),
 response_hours integer not null default 24 check(response_hours between 1 and 720),
 resolution_hours integer not null default 72 check(resolution_hours between 1 and 2880),
 service_window text check(service_window is null or char_length(service_window)<=160),
 owner_profile_id uuid references public.profiles(id) on delete set null,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(ends_on is null or ends_on>=starts_on),
 check(renewal_date is null or renewal_date>=starts_on),
 check(resolution_hours>=response_hours)
);
create unique index service_contracts_number_key on public.service_contracts(lower(contract_number));
create index service_contracts_client_idx on public.service_contracts(client_id,status);
create index service_contracts_renewal_idx on public.service_contracts(renewal_date) where status='active';
create index service_contracts_status_idx on public.service_contracts(status,ends_on);

create table public.service_contract_events (
 id bigint generated always as identity primary key,
 contract_id bigint references public.service_contracts(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('created','amended','activated','renewed','terminated','expired','note')),
 detail jsonb not null default '{}'::jsonb,
 note text check(note is null or char_length(note)<=2000),
 at timestamptz not null default clock_timestamp()
);
create index service_contract_events_contract_idx on public.service_contract_events(contract_id,at desc);
create or replace function public.service_contract_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Service contract history is append-only.'; end $$;
create trigger service_contract_events_no_edit before update or delete on public.service_contract_events for each row execute function public.service_contract_events_no_edit();

alter table public.service_contracts enable row level security;
alter table public.service_contract_events enable row level security;
revoke all on public.service_contracts,public.service_contract_events from public,anon,authenticated;
revoke all on sequence public.service_contracts_id_seq,public.service_contract_events_id_seq from public,anon,authenticated;

create or replace function public.service_contracts_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); can_manage boolean:=public.is_admin() or public.has_permission('servicecontracts.manage');
begin
 if me is null or not public.ap_active_staff(me) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or public.has_permission('servicecontracts.view')) then raise exception 'You cannot view service contracts.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'contracts',(select coalesce(jsonb_agg(jsonb_build_object(
   'id',c.id,'contract_number',c.contract_number,'client_id',c.client_id,
   'client_name',coalesce(nullif(p.name,''),p.email),'project_id',c.project_id,'title',c.title,
   'scope',c.scope,'starts_on',c.starts_on,'ends_on',c.ends_on,'renewal_date',c.renewal_date,
   'status',c.status,'auto_renew',c.auto_renew,'notice_days',c.notice_days,
   'currency_code',c.currency_code,'contract_value',c.contract_value,'billing_cycle',c.billing_cycle,
   'response_hours',c.response_hours,'resolution_hours',c.resolution_hours,'service_window',c.service_window,
   'owner_profile_id',c.owner_profile_id,'owner_name',coalesce(nullif(o.name,''),o.email)
  ) order by c.renewal_date nulls last,c.updated_at desc),'[]'::jsonb)
  from public.service_contracts c join public.profiles p on p.id=c.client_id left join public.profiles o on o.id=c.owner_profile_id),
  'clients',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role='client') else '[]'::jsonb end,
  'people',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.staff s join public.profiles p on p.id=s.profile_id where s.status='active') else '[]'::jsonb end,
  'projects',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',pr.id,'client_id',pr.client_id,'name',pr.name) order by pr.name),'[]'::jsonb) from public.projects pr) else '[]'::jsonb end
 );
end $$;

create or replace function public.service_contract_save(
 contract_id_ bigint,contract_number_ text,client_ uuid,project_ bigint,title_ text,scope_ text,
 starts_on_ date,ends_on_ date,renewal_date_ date,auto_renew_ boolean,notice_days_ smallint,
 currency_code_ text,contract_value_ numeric,billing_cycle_ text,response_hours_ integer,
 resolution_hours_ integer,service_window_ text,owner_ uuid,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text; me uuid:=auth.uid();
begin
 if not (public.is_admin() or public.has_permission('servicecontracts.manage')) or not public.ap_active_staff(me) then raise exception 'You cannot manage service contracts.' using errcode='42501'; end if;
 if char_length(trim(coalesce(contract_number_,''))) not between 2 and 48 or char_length(trim(coalesce(title_,''))) not between 2 and 160 then raise exception 'Enter a contract number and title.'; end if;
 if client_ is null or not exists(select 1 from public.profiles where id=client_ and role='client') then raise exception 'Choose an existing client.'; end if;
 if project_ is not null and not exists(select 1 from public.projects where id=project_ and client_id=client_) then raise exception 'The selected project does not belong to this client.'; end if;
 if ends_on_ is not null and ends_on_<starts_on_ then raise exception 'The end date cannot be before the start date.'; end if;
 if renewal_date_ is not null and renewal_date_<starts_on_ then raise exception 'The renewal date cannot be before the start date.'; end if;
 if notice_days_ not between 0 and 365 or coalesce(currency_code_,'') !~ '^[A-Z]{3} (contract_value_ is not null and contract_value_<0) then raise exception 'Check notice period, currency and contract value.'; end if;
 if billing_cycle_ not in ('one_off','monthly','quarterly','annual') or response_hours_ not between 1 and 720 or resolution_hours_ not between response_hours_ and 2880 then raise exception 'Check billing cycle and SLA response/resolution hours.'; end if;
 if status_ not in ('draft','active','expired','terminated') or char_length(coalesce(scope_,''))>4000 or char_length(coalesce(service_window_,''))>160 then raise exception 'Check contract status, scope and service window.'; end if;
 if owner_ is not null and not public.ap_active_staff(owner_) then raise exception 'The contract owner must be active staff.'; end if;
 if contract_id_ is null then
  insert into public.service_contracts(contract_number,client_id,project_id,title,scope,starts_on,ends_on,renewal_date,status,auto_renew,notice_days,currency_code,contract_value,billing_cycle,response_hours,resolution_hours,service_window,owner_profile_id)
  values(trim(contract_number_),client_,project_,trim(title_),nullif(trim(scope_),''),starts_on_,ends_on_,renewal_date_,status_,coalesce(auto_renew_,false),notice_days_,currency_code_,contract_value_,billing_cycle_,response_hours_,resolution_hours_,nullif(trim(service_window_),''),owner_)
  returning id into out_id;
  insert into public.service_contract_events(contract_id,kind,detail) values(out_id,'created',jsonb_build_object('contract_number',trim(contract_number_),'status',status_));
 else
  select status into old_status from public.service_contracts where id=contract_id_ for update;
  if not found then raise exception 'Service contract not found.'; end if;
  update public.service_contracts set contract_number=trim(contract_number_),client_id=client_,project_id=project_,title=trim(title_),scope=nullif(trim(scope_),''),starts_on=starts_on_,ends_on=ends_on_,renewal_date=renewal_date_,status=status_,auto_renew=coalesce(auto_renew_,false),notice_days=notice_days_,currency_code=currency_code_,contract_value=contract_value_,billing_cycle=billing_cycle_,response_hours=response_hours_,resolution_hours=resolution_hours_,service_window=nullif(trim(service_window_),''),owner_profile_id=owner_,updated_by=me,updated_at=now() where id=contract_id_ returning id into out_id;
  insert into public.service_contract_events(contract_id,kind,detail) values(out_id,case when old_status is distinct from status_ and status_='active' then 'activated' when old_status is distinct from status_ and status_='terminated' then 'terminated' when old_status is distinct from status_ and status_='expired' then 'expired' else 'amended' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

create or replace function public.service_contract_note(contract_id_ bigint,note_ text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not (public.is_admin() or public.has_permission('servicecontracts.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot add contract notes.' using errcode='42501'; end if;
 if char_length(trim(coalesce(note_,''))) not between 2 and 2000 then raise exception 'Enter a note between 2 and 2,000 characters.'; end if;
 if not exists(select 1 from public.service_contracts where id=contract_id_) then raise exception 'Service contract not found.'; end if;
 insert into public.service_contract_events(contract_id,kind,note) values(contract_id_,'note',trim(note_));
end $$;

create or replace function public.service_contract_events_list(contract_id_ bigint)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not (public.is_admin() or public.has_permission('servicecontracts.view') or public.has_permission('servicecontracts.manage')) then raise exception 'You cannot view contract history.' using errcode='42501'; end if;
 if not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'kind',e.kind,'note',e.note,'detail',e.detail,'at',e.at,'actor_name',coalesce(nullif(p.name,''),p.email)) order by e.at desc),'[]'::jsonb) from public.service_contract_events e left join public.profiles p on p.id=e.actor where e.contract_id=contract_id_);
end $$;

revoke all on function public.service_contract_events_no_edit(),public.service_contracts_context(),public.service_contract_save(bigint,text,uuid,bigint,text,text,date,date,date,boolean,smallint,text,numeric,text,integer,integer,text,uuid,text),public.service_contract_note(bigint,text),public.service_contract_events_list(bigint) from public,anon;
grant execute on function public.service_contracts_context(),public.service_contract_save(bigint,text,uuid,bigint,text,text,date,date,date,boolean,smallint,text,numeric,text,integer,integer,text,uuid,text),public.service_contract_note(bigint,text),public.service_contract_events_list(bigint) to authenticated;
commit;
 or (contract_value_ is not null and contract_value_<0) then raise exception 'Check notice period, currency and contract value.'; end if;
 if billing_cycle_ not in ('one_off','monthly','quarterly','annual') or response_hours_ not between 1 and 720 or resolution_hours_ not between response_hours_ and 2880 then raise exception 'Check billing cycle and SLA response/resolution hours.'; end if;
 if status_ not in ('draft','active','expired','terminated') or char_length(coalesce(scope_,''))>4000 or char_length(coalesce(service_window_,''))>160 then raise exception 'Check contract status, scope and service window.'; end if;
 if owner_ is not null and not public.ap_active_staff(owner_) then raise exception 'The contract owner must be active staff.'; end if;
 if contract_id_ is null then
  insert into public.service_contracts(contract_number,client_id,project_id,title,scope,starts_on,ends_on,renewal_date,status,auto_renew,notice_days,currency_code,contract_value,billing_cycle,response_hours,resolution_hours,service_window,owner_profile_id)
  values(trim(contract_number_),client_,project_,trim(title_),nullif(trim(scope_),''),starts_on_,ends_on_,renewal_date_,status_,coalesce(auto_renew_,false),notice_days_,currency_code_,contract_value_,billing_cycle_,response_hours_,resolution_hours_,nullif(trim(service_window_),''),owner_)
  returning id into out_id;
  insert into public.service_contract_events(contract_id,kind,detail) values(out_id,'created',jsonb_build_object('contract_number',trim(contract_number_),'status',status_));
 else
  select status into old_status from public.service_contracts where id=contract_id_ for update;
  if not found then raise exception 'Service contract not found.'; end if;
  update public.service_contracts set contract_number=trim(contract_number_),client_id=client_,project_id=project_,title=trim(title_),scope=nullif(trim(scope_),''),starts_on=starts_on_,ends_on=ends_on_,renewal_date=renewal_date_,status=status_,auto_renew=coalesce(auto_renew_,false),notice_days=notice_days_,currency_code=currency_code_,contract_value=contract_value_,billing_cycle=billing_cycle_,response_hours=response_hours_,resolution_hours=resolution_hours_,service_window=nullif(trim(service_window_),''),owner_profile_id=owner_,updated_by=me,updated_at=now() where id=contract_id_ returning id into out_id;
  insert into public.service_contract_events(contract_id,kind,detail) values(out_id,case when old_status is distinct from status_ and status_='active' then 'activated' when old_status is distinct from status_ and status_='terminated' then 'terminated' when old_status is distinct from status_ and status_='expired' then 'expired' else 'amended' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

create or replace function public.service_contract_note(contract_id_ bigint,note_ text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not (public.is_admin() or public.has_permission('servicecontracts.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot add contract notes.' using errcode='42501'; end if;
 if char_length(trim(coalesce(note_,''))) not between 2 and 2000 then raise exception 'Enter a note between 2 and 2,000 characters.'; end if;
 if not exists(select 1 from public.service_contracts where id=contract_id_) then raise exception 'Service contract not found.'; end if;
 insert into public.service_contract_events(contract_id,kind,note) values(contract_id_,'note',trim(note_));
end $$;

create or replace function public.service_contract_events_list(contract_id_ bigint)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not (public.is_admin() or public.has_permission('servicecontracts.view') or public.has_permission('servicecontracts.manage')) then raise exception 'You cannot view contract history.' using errcode='42501'; end if;
 if not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'kind',e.kind,'note',e.note,'detail',e.detail,'at',e.at,'actor_name',coalesce(nullif(p.name,''),p.email)) order by e.at desc),'[]'::jsonb) from public.service_contract_events e left join public.profiles p on p.id=e.actor where e.contract_id=contract_id_);
end $$;

revoke all on function public.service_contract_events_no_edit(),public.service_contracts_context(),public.service_contract_save(bigint,text,uuid,bigint,text,text,date,date,date,boolean,smallint,text,numeric,text,integer,integer,text,uuid,text),public.service_contract_note(bigint,text),public.service_contract_events_list(bigint) from public,anon;
grant execute on function public.service_contracts_context(),public.service_contract_save(bigint,text,uuid,bigint,text,text,date,date,date,boolean,smallint,text,numeric,text,integer,integer,text,uuid,text),public.service_contract_note(bigint,text),public.service_contract_events_list(bigint) to authenticated;
commit;
