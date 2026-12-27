-- Lytmoz service routing (27 Dec 2026): stand-ins on top of the earlier ones. Never point this at Supabase.
drop table public.leads; drop table public.crm_lead_details; drop table public.work_items;
create table public.leads(id bigint generated always as identity primary key, name text, website text, whatsapp text, message text, status text default 'new', created_at timestamptz default now());
grant insert (name, website, whatsapp, message) on public.leads to anon, authenticated;
create table public.crm_lead_details(lead_id bigint primary key references public.leads(id) on delete cascade, stage text default 'new_prospect', source text default 'website',
  assigned_to uuid, next_action text, next_action_at timestamptz, updated_at timestamptz default now(), updated_by uuid);
create or replace function public.crm_lead_seed_details() returns trigger language plpgsql security definer set search_path to '' as $$
begin insert into public.crm_lead_details(lead_id) values (new.id) on conflict do nothing; return new; end $$;
create trigger crm_lead_seed_details after insert on public.leads for each row execute function public.crm_lead_seed_details();
create table public.work_items(id bigint generated always as identity primary key, title text, instructions text, assignee uuid, assigned_by uuid, reviewer uuid,
  priority text default 'normal', due_on date, status text default 'assigned');
insert into public.positions values (2,'Head of Business Development','bizdev_head',3) on conflict do nothing;
