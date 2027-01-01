-- Extra stand-ins for quotes (1 Jan 2027), on top of tests/db/sales-clients/stubs.sql and its migration.
create table public.gov_approvals(id bigint generated always as identity primary key, kind text not null, title text not null, subject jsonb not null default '{}',
  requested_by uuid, status text not null default 'pending' check (status in ('pending','approved','rejected','cancelled')), created_at timestamptz default now(), closed_at timestamptz);
create table public.gov_approval_steps(approval_id bigint, step_no int, rule text, decision text);
