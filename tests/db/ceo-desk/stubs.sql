-- CEO desk (29 Dec 2026): stand-ins on top of the acting-owner and board-room stubs and migrations. Never point this at Supabase.
alter table public.owner_objective_events add column event_type text, add column measured_value numeric, add column note text, add column actor_id uuid;
alter table public.departments add column is_active boolean default true;
insert into public.position_routine_steps(position_id,part,days,sort,title,app) values (1,'evening','{5}',7,'Weekly summary to the owner','ws:chat');
