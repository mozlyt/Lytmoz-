-- Batch 3 of the 23 Dec 2026 HQ duplicates-and-gaps fixes: staff details have one source.
-- Members & Staff (staff.title, staff.reports_to) and Employees & Contracts (employee_records.job_title,
-- employee_records.manager_profile_id) each kept a job title and a manager, and they had drifted apart.
-- From now on a change in either place is copied to the other, so both always show the same.
-- One-time fill: an HR record with no job title or no manager takes it from the staff list. Only empty fields are
-- filled; no value anyone typed is replaced, and nothing is deleted.

create or replace function public.staff_details_to_hr()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if pg_trigger_depth() > 1 then return new; end if; -- the copy back from employee_records stops here
  update public.employee_records e
     set job_title = nullif(trim(new.title), ''), manager_profile_id = new.reports_to, updated_at = now()
   where e.profile_id = new.profile_id
     and (e.job_title is distinct from nullif(trim(new.title), '') or e.manager_profile_id is distinct from new.reports_to);
  return new;
end $$;
drop trigger if exists staff_details_to_hr on public.staff;
create trigger staff_details_to_hr after update of title, reports_to on public.staff
for each row execute function public.staff_details_to_hr();

create or replace function public.hr_details_to_staff()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if pg_trigger_depth() > 1 then return new; end if; -- the copy back from staff stops here
  update public.staff s
     set title = left(nullif(trim(new.job_title), ''), 80), reports_to = new.manager_profile_id
   where s.profile_id = new.profile_id
     and (s.title is distinct from left(nullif(trim(new.job_title), ''), 80) or s.reports_to is distinct from new.manager_profile_id);
  return new;
end $$;
drop trigger if exists hr_details_to_staff on public.employee_records;
create trigger hr_details_to_staff after update of job_title, manager_profile_id on public.employee_records
for each row execute function public.hr_details_to_staff();

-- one-time fill of empty HR fields from the staff list (no typed value is replaced)
update public.employee_records e
   set job_title = coalesce(e.job_title, nullif(trim(s.title), '')),
       manager_profile_id = coalesce(e.manager_profile_id, s.reports_to)
  from public.staff s
 where s.profile_id = e.profile_id
   and ((e.job_title is null and nullif(trim(s.title), '') is not null) or (e.manager_profile_id is null and s.reports_to is not null));
