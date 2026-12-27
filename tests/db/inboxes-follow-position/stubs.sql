-- Inboxes follow the position (27 Dec 2026): stand-ins on top of the routines stand-ins. Never point this at Supabase.
create table public.hq_mail_aliases(id bigint primary key, local_part text, domain text default 'lytmoz.com', display_name text);
alter table public.hq_mail_alias_members add primary key (alias_id, profile_id);
alter table public.positions add column pack_addresses bigint[] default '{}';
create table public.gov_events(event text, target uuid, after jsonb);
create or replace function public.gov_log(event_ text, outcome_ text, severity_ text, target_ uuid, scope_ jsonb, before_ jsonb, after_ jsonb, reason_ text)
 returns void language sql security definer set search_path to '' as $$ insert into public.gov_events values (event_, target_, after_) $$;
create schema cron; create table cron.job(jobid serial, jobname text, schedule text, command text);
create function cron.schedule(n text, s text, c text) returns int language sql as $$ insert into cron.job(jobname, schedule, command) values (n, s, c) returning jobid $$;
create function cron.unschedule(id int) returns boolean language sql as $$ delete from cron.job where jobid = id returning true $$;
-- the two live functions, cut down to the line this change edits
create or replace function public.pk_apply(person uuid, pos bigint, by_ uuid) returns jsonb language plpgsql security definer set search_path to '' as $$
declare p public.positions; begin select * into p from public.positions where id = pos;
 insert into public.hq_mail_alias_members(alias_id, profile_id) select a.id, person from public.hq_mail_aliases a where a.id = any(p.pack_addresses) on conflict do nothing;
 return '{}'::jsonb; end $$;
create or replace function public.pos_pack_inboxes(pos_ bigint, give_ boolean) returns jsonb language plpgsql security definer set search_path to '' as $$
declare p public.positions; begin select * into p from public.positions where id = pos_;
 insert into public.hq_mail_alias_members(alias_id, profile_id)
   select a.id, pa.profile_id from public.position_assignments pa join public.hq_mail_aliases a on a.id = any(p.pack_addresses) where pa.position_id = p.id on conflict do nothing;
 return '{}'::jsonb; end $$;
create or replace function public.pk_on_assign() returns trigger language plpgsql security definer set search_path to '' as $$
begin if new.ends_on is null or new.ends_on >= current_date then perform public.pk_apply(new.profile_id, new.position_id, null); end if; return new; end $$;
create trigger position_assignment_pack after insert on public.position_assignments for each row execute function public.pk_on_assign();
-- live chats
create table public.chat_ai_settings(id int primary key, enabled boolean, hand_to uuid, notes text); insert into public.chat_ai_settings values (1, true, null, '');
create table public.chat_ai_log(customer uuid, name text, asked text, answer text, handed boolean, reason text, model text);
drop table public.chat_ai_chats;
create table public.chat_ai_chats(customer uuid primary key, name text, person boolean default false, handed_at timestamptz, handed_to uuid, reason text, ai_replies int default 0, last_ai_at timestamptz);
create table public.alerts(to_ uuid, title text);
create or replace function public.nc_notify(to_ uuid, title_ text, body_ text, app_ text, go_ text, pri_ text) returns void language sql security definer set search_path to '' as $$ insert into public.alerts values (to_, title_) $$;
create or replace function public.chat_ai_context() returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare s public.chat_ai_settings; begin select * into s from public.chat_ai_settings where id = 1;
 return jsonb_build_object('enabled', s.enabled,
  'hand_to', s.hand_to, 'hand_to_name', (select coalesce(nullif(p.name,''), split_part(p.email,'@',1)) from public.profiles p where p.id = s.hand_to)); end $function$;
insert into public.org_permissions(key, sensitivity) values ('expenses.record','normal'),('expenses.approve','sensitive');
