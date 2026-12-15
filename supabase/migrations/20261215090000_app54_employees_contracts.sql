-- App 54 — Employees & Contracts.
-- Additive release-candidate migration. Review and test on a disposable database before approval.
-- Employee identity remains owned by the existing staff / profiles / organization workflows.
-- This app adds HR records and contract terms; it does not create accounts or issue invitations.

begin;

insert into public.org_permissions (key, description) values
  ('employees.view', 'View employee records and contract administration'),
  ('employees.manage', 'Create and update employee records and employment contracts'),
  ('employees.compensation.view', 'View confidential employee compensation terms'),
  ('employees.compensation.manage', 'Create and update confidential employee compensation terms')
on conflict (key) do update set description = excluded.description;

create table public.employee_records (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  employee_number text check (employee_number is null or char_length(trim(employee_number)) between 2 and 40),
  employment_type text not null default 'permanent'
    check (employment_type in ('permanent','fixed_term','part_time','temporary','contractor','intern')),
  job_title text check (job_title is null or char_length(job_title) <= 120),
  hire_date date,
  confirmation_date date,
  manager_profile_id uuid references public.profiles(id) on delete set null,
  work_location text check (work_location is null or char_length(work_location) <= 120),
  notes text check (notes is null or char_length(notes) <= 2000),
  created_by uuid references public.profiles(id) on delete set null,
  updated_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint employee_confirmation_after_hire check (confirmation_date is null or hire_date is null or confirmation_date >= hire_date)
);
create unique index employee_records_number_key on public.employee_records (lower(employee_number)) where employee_number is not null;
create index employee_records_manager_idx on public.employee_records (manager_profile_id);

-- Seed existing staff without changing their account, role, invitation or department membership.
insert into public.employee_records (profile_id, job_title)
select s.profile_id, nullif(trim(s.title), '')
from public.staff s
on conflict (profile_id) do nothing;

-- New staff receive an empty HR record automatically after the existing invitation flow adds them.
create or replace function public.employee_seed_record()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  insert into public.employee_records (profile_id, job_title)
  values (new.profile_id, nullif(trim(new.title), ''))
  on conflict (profile_id) do nothing;
  return new;
end $$;
drop trigger if exists employee_seed_record on public.staff;
create trigger employee_seed_record after insert on public.staff
for each row execute function public.employee_seed_record();

create table public.employment_contracts (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.employee_records(profile_id) on delete cascade,
  title text not null check (char_length(trim(title)) between 2 and 160),
  contract_type text not null check (contract_type in ('permanent','fixed_term','part_time','temporary','consultancy','internship')),
  starts_on date not null,
  ends_on date,
  status text not null default 'draft' check (status in ('draft','active','expired','terminated','superseded')),
  hours_per_week numeric(5,2) check (hours_per_week is null or hours_per_week between 0.25 and 168),
  currency char(3) check (currency is null or currency ~ '^[A-Z]{3}$'),
  pay_amount numeric(14,2) check (pay_amount is null or pay_amount >= 0),
  pay_frequency text check (pay_frequency is null or pay_frequency in ('hourly','daily','weekly','monthly','annual','fixed')),
  signed_on date,
  document_reference text check (document_reference is null or char_length(document_reference) <= 500),
  notes text check (notes is null or char_length(notes) <= 2000),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint employment_contract_dates check (ends_on is null or ends_on >= starts_on),
  constraint employment_contract_pay_complete check (
    (pay_amount is null and currency is null and pay_frequency is null)
    or (pay_amount is not null and currency is not null and pay_frequency is not null)
  )
);
create index employment_contracts_person_idx on public.employment_contracts (profile_id, starts_on desc);
create index employment_contracts_renewal_idx on public.employment_contracts (ends_on) where status = 'active';

create table public.employee_events (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.employee_records(profile_id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('record_created','record_updated','contract_created','contract_updated','contract_status')),
  details jsonb not null default '{}'::jsonb,
  at timestamptz not null default clock_timestamp()
);
create index employee_events_person_idx on public.employee_events (profile_id, at desc);

create or replace function public.employee_events_no_edit()
returns trigger language plpgsql set search_path to '' as $$
begin
  raise exception 'Employee history is append-only.';
end $$;
create trigger employee_events_no_edit before update or delete on public.employee_events
for each row execute function public.employee_events_no_edit();

alter table public.employee_records enable row level security;
alter table public.employment_contracts enable row level security;
alter table public.employee_events enable row level security;
-- All writes and reads are mediated by the permission-checked functions below.
revoke all on public.employee_records, public.employment_contracts, public.employee_events from public, anon, authenticated;

create or replace function public.employee_context()
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  me uuid := auth.uid();
  can_all boolean := public.is_admin() or public.has_permission('employees.view') or public.has_permission('employees.manage');
  can_pay boolean := public.is_admin() or public.has_permission('employees.compensation.view') or public.has_permission('employees.compensation.manage');
begin
  if me is null or not (can_all or exists (select 1 from public.staff s where s.profile_id = me)) then
    raise exception 'You do not have access to employee records.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'can_manage', public.is_admin() or public.has_permission('employees.manage'),
    'can_compensation_view', can_pay,
    'can_compensation_manage', public.is_admin() or public.has_permission('employees.compensation.manage'),
    'people', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', coalesce(nullif(p.name,''), p.email), 'email', p.email,
        'staff_status', coalesce(s.status, 'former'),
        'employee_number', er.employee_number, 'employment_type', er.employment_type,
        'job_title', coalesce(er.job_title, s.title), 'hire_date', er.hire_date,
        'confirmation_date', er.confirmation_date, 'manager_profile_id', er.manager_profile_id,
        'manager_name', mp.name, 'work_location', er.work_location, 'notes', er.notes,
        'updated_at', er.updated_at
      ) order by coalesce(nullif(p.name,''), p.email)), '[]'::jsonb)
      from public.employee_records er
      join public.profiles p on p.id = er.profile_id
      left join public.staff s on s.profile_id = er.profile_id
      left join public.profiles mp on mp.id = er.manager_profile_id
      where can_all or er.profile_id = me
    ),
    'contracts', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'profile_id', c.profile_id, 'title', c.title, 'contract_type', c.contract_type,
        'starts_on', c.starts_on, 'ends_on', c.ends_on, 'status', c.status,
        'hours_per_week', c.hours_per_week,
        'currency', case when can_pay then c.currency else null end,
        'pay_amount', case when can_pay then c.pay_amount else null end,
        'pay_frequency', case when can_pay then c.pay_frequency else null end,
        'signed_on', c.signed_on, 'document_reference', c.document_reference,
        'notes', c.notes, 'created_at', c.created_at, 'updated_at', c.updated_at
      ) order by c.starts_on desc, c.id desc), '[]'::jsonb)
      from public.employment_contracts c
      where can_all or c.profile_id = me
    ),
    'events', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', e.id, 'profile_id', e.profile_id, 'actor_name', ap.name,
        'kind', e.kind, 'details', e.details, 'at', e.at
      ) order by e.at desc), '[]'::jsonb)
      from (
        select * from public.employee_events
        where can_all or profile_id = me
        order by at desc limit 200
      ) e left join public.profiles ap on ap.id = e.actor
    )
  );
end $$;

create or replace function public.employee_record_save(
  person uuid, employee_number_ text, employment_type_ text, job_title_ text,
  hire_date_ date, confirmation_date_ date, manager_profile_id_ uuid,
  work_location_ text, notes_ text
)
returns void language plpgsql security definer set search_path to '' as $$
declare existed boolean;
begin
  if not (public.is_admin() or public.has_permission('employees.manage')) then
    raise exception 'You cannot manage employee records.' using errcode = '42501';
  end if;
  if person is null or not exists (select 1 from public.staff s where s.profile_id = person) then
    raise exception 'Choose a current Lytmoz staff member.';
  end if;
  if employment_type_ not in ('permanent','fixed_term','part_time','temporary','contractor','intern') then
    raise exception 'Choose a valid employment type.';
  end if;
  if hire_date_ is not null and hire_date_ > current_date then raise exception 'Hire date cannot be in the future.'; end if;
  if confirmation_date_ is not null and hire_date_ is not null and confirmation_date_ < hire_date_ then
    raise exception 'Confirmation date cannot be before the hire date.';
  end if;
  if manager_profile_id_ is not null and not exists (select 1 from public.staff s where s.profile_id = manager_profile_id_ and s.status = 'active') then
    raise exception 'Choose an active staff member as manager.';
  end if;
  if char_length(coalesce(notes_,'')) > 2000 then raise exception 'Keep notes under 2,000 characters.'; end if;
  select exists(select 1 from public.employee_records where profile_id = person) into existed;
  insert into public.employee_records (profile_id, employee_number, employment_type, job_title, hire_date,
    confirmation_date, manager_profile_id, work_location, notes, created_by, updated_by)
  values (person, nullif(trim(employee_number_),''), employment_type_, nullif(trim(job_title_),''), hire_date_,
    confirmation_date_, manager_profile_id_, nullif(trim(work_location_),''), nullif(trim(notes_),''), auth.uid(), auth.uid())
  on conflict (profile_id) do update set employee_number = excluded.employee_number,
    employment_type = excluded.employment_type, job_title = excluded.job_title, hire_date = excluded.hire_date,
    confirmation_date = excluded.confirmation_date, manager_profile_id = excluded.manager_profile_id,
    work_location = excluded.work_location, notes = excluded.notes, updated_by = auth.uid(), updated_at = now();
  insert into public.employee_events(profile_id, actor, kind, details)
  values (person, auth.uid(), case when existed then 'record_updated' else 'record_created' end,
    jsonb_build_object('employment_type', employment_type_, 'job_title', nullif(trim(job_title_),''), 'hire_date', hire_date_));
end $$;

create or replace function public.employee_contract_save(
  contract_id bigint, person uuid, title_ text, contract_type_ text, starts_on_ date,
  ends_on_ date default null, status_ text default 'draft', hours_per_week_ numeric default null,
  currency_ text default null, pay_amount_ numeric default null, pay_frequency_ text default null,
  signed_on_ date default null, document_reference_ text default null, notes_ text default null
)
returns bigint language plpgsql security definer set search_path to '' as $$
declare
  old public.employment_contracts;
  new_id bigint;
  comp_manage boolean := public.is_admin() or public.has_permission('employees.compensation.manage');
begin
  if not (public.is_admin() or public.has_permission('employees.manage')) then
    raise exception 'You cannot manage employment contracts.' using errcode = '42501';
  end if;
  if person is null or not exists (select 1 from public.employee_records where profile_id = person) then
    raise exception 'Choose an employee with an HR record.';
  end if;
  if char_length(trim(coalesce(title_,''))) < 2 or char_length(title_) > 160 then raise exception 'Contract title must be 2 to 160 characters.'; end if;
  if contract_type_ not in ('permanent','fixed_term','part_time','temporary','consultancy','internship') then raise exception 'Choose a valid contract type.'; end if;
  if starts_on_ is null or (ends_on_ is not null and ends_on_ < starts_on_) then raise exception 'Choose a valid contract date range.'; end if;
  if status_ not in ('draft','active','expired','terminated','superseded') then raise exception 'Choose a valid contract status.'; end if;
  if hours_per_week_ is not null and (hours_per_week_ < 0.25 or hours_per_week_ > 168) then raise exception 'Hours per week must be between 0.25 and 168.'; end if;
  if char_length(coalesce(document_reference_,'')) > 500 or char_length(coalesce(notes_,'')) > 2000 then raise exception 'Contract reference or notes are too long.'; end if;
  if not comp_manage and (currency_ is not null or pay_amount_ is not null or pay_frequency_ is not null) then
    raise exception 'You do not have permission to change compensation.' using errcode = '42501';
  end if;
  if comp_manage and (
    (pay_amount_ is null and (currency_ is not null or pay_frequency_ is not null))
    or (pay_amount_ is not null and (currency_ is null or currency_ !~ '^[A-Z]{3}
  if contract_id is not null then
    select * into old from public.employment_contracts where id = contract_id for update;
    if not found or old.profile_id <> person then raise exception 'Contract not found.'; end if;
  end if;
  if status_ = 'active' and exists (
    select 1 from public.employment_contracts c
    where c.profile_id = person and c.status = 'active' and c.id is distinct from contract_id
      and daterange(c.starts_on, c.ends_on, '[]')
          && daterange(starts_on_, ends_on_, '[]')
  ) then raise exception 'This employee already has an active contract covering those dates.'; end if;

  if contract_id is null then
    insert into public.employment_contracts (profile_id, title, contract_type, starts_on, ends_on, status,
      hours_per_week, currency, pay_amount, pay_frequency, signed_on, document_reference, notes, created_by, updated_by)
    values (person, trim(title_), contract_type_, starts_on_, ends_on_, status_, hours_per_week_,
      case when comp_manage then currency_ end, case when comp_manage then pay_amount_ end,
      case when comp_manage then pay_frequency_ end, signed_on_, nullif(trim(document_reference_), ''),
      nullif(trim(notes_), ''), auth.uid(), auth.uid()) returning id into new_id;
    insert into public.employee_events(profile_id, actor, kind, details)
    values (person, auth.uid(), 'contract_created', jsonb_build_object('contract_id', new_id, 'title', trim(title_), 'status', status_));
    return new_id;
  end if;

  update public.employment_contracts set title = trim(title_), contract_type = contract_type_, starts_on = starts_on_,
    ends_on = ends_on_, status = status_, hours_per_week = hours_per_week_,
    currency = case when comp_manage then currency_ else currency end,
    pay_amount = case when comp_manage then pay_amount_ else pay_amount end,
    pay_frequency = case when comp_manage then pay_frequency_ else pay_frequency end,
    signed_on = signed_on_, document_reference = nullif(trim(document_reference_), ''),
    notes = nullif(trim(notes_), ''), updated_by = auth.uid(), updated_at = now()
  where id = contract_id;
  insert into public.employee_events(profile_id, actor, kind, details)
  values (person, auth.uid(), case when old.status is distinct from status_ then 'contract_status' else 'contract_updated' end,
    jsonb_build_object('contract_id', contract_id, 'title', trim(title_), 'from_status', old.status, 'to_status', status_));
  return contract_id;
end $$;

revoke all on function public.employee_seed_record(), public.employee_events_no_edit(),
  public.employee_context(), public.employee_record_save(uuid,text,text,text,date,date,uuid,text,text),
  public.employee_contract_save(bigint,uuid,text,text,date,date,text,numeric,text,numeric,text,date,text,text) from public, anon;
grant execute on function public.employee_context(),
  public.employee_record_save(uuid,text,text,text,date,date,uuid,text,text),
  public.employee_contract_save(bigint,uuid,text,text,date,date,text,numeric,text,numeric,text,date,text,text) to authenticated;
revoke all on function public.employee_seed_record(), public.employee_events_no_edit() from authenticated;

commit;

      or pay_frequency_ is null or pay_frequency_ not in ('hourly','daily','weekly','monthly','annual','fixed')))
  ) then raise exception 'Compensation needs a valid amount, currency and pay frequency.'; end if;
  if contract_id is not null then
    select * into old from public.employment_contracts where id = contract_id for update;
    if not found or old.profile_id <> person then raise exception 'Contract not found.'; end if;
  end if;
  if status_ = 'active' and exists (
    select 1 from public.employment_contracts c
    where c.profile_id = person and c.status = 'active' and c.id is distinct from contract_id
      and daterange(c.starts_on, c.ends_on, '[]')
          && daterange(starts_on_, ends_on_, '[]')
  ) then raise exception 'This employee already has an active contract covering those dates.'; end if;

  if contract_id is null then
    insert into public.employment_contracts (profile_id, title, contract_type, starts_on, ends_on, status,
      hours_per_week, currency, pay_amount, pay_frequency, signed_on, document_reference, notes, created_by, updated_by)
    values (person, trim(title_), contract_type_, starts_on_, ends_on_, status_, hours_per_week_,
      case when comp_manage then currency_ end, case when comp_manage then pay_amount_ end,
      case when comp_manage then pay_frequency_ end, signed_on_, nullif(trim(document_reference_), ''),
      nullif(trim(notes_), ''), auth.uid(), auth.uid()) returning id into new_id;
    insert into public.employee_events(profile_id, actor, kind, details)
    values (person, auth.uid(), 'contract_created', jsonb_build_object('contract_id', new_id, 'title', trim(title_), 'status', status_));
    return new_id;
  end if;

  update public.employment_contracts set title = trim(title_), contract_type = contract_type_, starts_on = starts_on_,
    ends_on = ends_on_, status = status_, hours_per_week = hours_per_week_,
    currency = case when comp_manage then currency_ else currency end,
    pay_amount = case when comp_manage then pay_amount_ else pay_amount end,
    pay_frequency = case when comp_manage then pay_frequency_ else pay_frequency end,
    signed_on = signed_on_, document_reference = nullif(trim(document_reference_), ''),
    notes = nullif(trim(notes_), ''), updated_by = auth.uid(), updated_at = now()
  where id = contract_id;
  insert into public.employee_events(profile_id, actor, kind, details)
  values (person, auth.uid(), case when old.status is distinct from status_ then 'contract_status' else 'contract_updated' end,
    jsonb_build_object('contract_id', contract_id, 'title', trim(title_), 'from_status', old.status, 'to_status', status_));
  return contract_id;
end $$;

revoke all on function public.employee_seed_record(), public.employee_events_no_edit(),
  public.employee_context(), public.employee_record_save(uuid,text,text,text,date,date,uuid,text,text),
  public.employee_contract_save(bigint,uuid,text,text,date,date,text,numeric,text,numeric,text,date,text,text) from public, anon;
grant execute on function public.employee_context(),
  public.employee_record_save(uuid,text,text,text,date,date,uuid,text,text),
  public.employee_contract_save(bigint,uuid,text,text,date,date,text,numeric,text,numeric,text,date,text,text) to authenticated;
revoke all on function public.employee_seed_record(), public.employee_events_no_edit() from authenticated;

commit;
