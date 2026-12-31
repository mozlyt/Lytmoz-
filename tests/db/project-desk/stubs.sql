-- Project Manager desk stand-ins (31 Dec 2026): project columns, feedback, invoices per project, the Project Manager position.
alter table public.work_items add column if not exists project_id bigint;
alter table public.projects add column if not exists client_id uuid, add column if not exists owner_id uuid, add column if not exists status text default 'active',
  add column if not exists stage smallint default 1, add column if not exists due_on date;
alter table public.invoices add column if not exists project_id bigint;
create table public.project_feedback(id bigint generated always as identity, project_id bigint, client_id uuid, rating int, comment text);
insert into public.positions(id, title, level, code) values (27, 'Project Manager', 4, 'project_manager');
insert into public.position_routine_steps(position_id, part, days, sort, title, app) values (27, 'morning', '{1,2,3,4,5,6}', 1, 'Check project deadlines', 'pt'),
  (27, 'evening', '{5}', 6, 'Weekly project update to the owner', 'ws:chat');
insert into public.kpi_library(key, default_target) values ('team_tasks_on_time', 90), ('team_routine_done', 80), ('reviews_fast', 24) on conflict do nothing;
-- P Pat is the Project Manager and accountable for the Osu Spa site; Q Quaye holds another position
insert into public.profiles(id, name, email, role) values ('00000000-0000-0000-0000-00000000002a','Pat Manager','p@x','staff');
insert into public.staff(profile_id, status) values ('00000000-0000-0000-0000-00000000002a','active');
insert into public.position_assignments(position_id, profile_id) values (27,'00000000-0000-0000-0000-00000000002a');
update public.profiles set company = 'Osu Spa' where id = '00000000-0000-0000-0000-00000000000c';
insert into public.projects(id, name, client_id, owner_id, status, stage, due_on) values
  (31, 'Osu Spa website', '00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-00000000002a', 'active', 5, current_date - 1),
  (32, 'Bakery shop', null, null, 'active', 3, current_date + 20), (33, 'Old site', null, null, 'done', 8, null)
on conflict (id) do update set name = excluded.name, client_id = excluded.client_id, owner_id = excluded.owner_id, status = excluded.status, stage = excluded.stage, due_on = excluded.due_on;
insert into public.project_feedback(project_id, rating) values (31, 4), (31, 5);
insert into public.change_requests(text, project_id, status) values ('Add a booking button', 31, 'open'), ('Old fix', 31, 'done');
insert into public.invoices(id, currency, amount_cents, paid_cents, status, due_on, project_id) values (931, 'GHS', 50000, 0, 'due', current_date - 5, 31);
