-- Stand-in for the live tables and functions the Client HQ email migration touches (copied from live on 27 Dec 2026).
create schema auth; create schema extensions;
do $$ begin create role anon; exception when duplicate_object then null; end $$; do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('t.uid', true),'')::uuid $$;
create table auth.users (id uuid primary key, email text, email_confirmed_at timestamptz);
create table public.profiles (id uuid primary key, name text, email text, role text);
create table public.staff (profile_id uuid primary key references public.profiles(id), status text default 'active');
create function public.is_staff_member(pid uuid) returns boolean language sql as $$ select exists (select 1 from public.staff s where s.profile_id = pid) $$;
create function public.is_client(pid uuid) returns boolean language sql as $$ select exists (select 1 from public.profiles p where p.id = pid and p.role = 'client') and not public.is_staff_member(pid) $$;
create function public.contact_eligible(pid uuid) returns boolean language sql as $$ select exists (select 1 from public.profiles p where p.id = pid and p.role = 'admin') or exists (select 1 from public.staff s where s.profile_id = pid and s.status = 'active') $$;
create table public.client_account_managers (client_id uuid primary key, manager_id uuid);
create table public.notes_sent (recipient uuid, title text, body text);
create function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal') returns void language sql as $$ insert into public.notes_sent values (recipient_, title_, body_) $$;
create function public.mail_domain() returns text language sql as $$ select 'lytmoz.com' $$;
create table public.hq_mail_domains (domain text primary key, is_main boolean);
insert into public.hq_mail_domains values ('lytmoz.com', true), ('mozlyt.com', false);
create table public.hq_mail_aliases (id bigint primary key, local_part text, domain text, display_name text, is_default boolean default false);
create table public.hq_mail_alias_members (alias_id bigint, profile_id uuid);
create table public.hq_mail_convs (id bigint generated always as identity primary key, mailbox text not null, alias_id bigint, party text not null default '', party_name text,
  subject text not null default '', subject_key text not null default '', status text not null default 'open', assigned_to uuid, assigned_at timestamptz, msgs int not null default 0,
  unread int not null default 0, last_at timestamptz not null default now(), last_dir text, last_preview text not null default '', done_at timestamptz, created_at timestamptz not null default now());
create table public.hq_mail (id bigint generated always as identity primary key, direction text not null, mailbox text not null, from_addr text not null, from_name text,
  to_addrs text[] not null default '{}', cc_addrs text[] not null default '{}', subject text not null default '', body_text text not null default '', provider_id text unique,
  in_reply_to bigint, status text not null, is_read boolean not null default false, client_id uuid, sent_by uuid, alias_id bigint, conv_id bigint, created_at timestamptz not null default now());
create function public.mail_subject_key(s text) returns text language sql immutable set search_path to '' as $function$
 select left(btrim(regexp_replace(lower(regexp_replace(coalesce(s,''), '^(\s*(re|fw|fwd|aw|sv|vs|wg|tr|rif|antw)\s*(\[\d+\])?\s*:\s*)+', '', 'i')), '\s+', ' ', 'g')), 300);
$function$;
create function public.mail_alias_fill() returns trigger language plpgsql set search_path to '' as $function$
begin
 if new.alias_id is null and new.direction = 'in' then
  select a.id into new.alias_id from public.hq_mail_aliases a, unnest(array[new.mailbox] || new.to_addrs || new.cc_addrs) with ordinality u(t, o)
   where split_part(lower(t),'@',2) = a.domain and split_part(lower(t),'@',1) = a.local_part order by u.o limit 1;
  if new.alias_id is not null then select a.local_part || '@' || a.domain into new.mailbox from public.hq_mail_aliases a where a.id = new.alias_id; end if;
 end if;
 return new;
end $function$;
create function public.mail_conv_link() returns trigger language plpgsql set search_path to '' as $function$
declare cid bigint; pty text; k text := public.mail_subject_key(new.subject);
begin
 if new.conv_id is not null then return new; end if;
 if new.in_reply_to is not null then select conv_id into cid from public.hq_mail where id = new.in_reply_to; end if;
 pty := lower(coalesce(case when new.direction = 'in' then new.from_addr else new.to_addrs[1] end, ''));
 if cid is null then
  select c.id into cid from public.hq_mail_convs c where lower(c.mailbox) = lower(new.mailbox) and c.party = pty and c.subject_key = k and c.last_at > now() - interval '90 days' order by c.last_at desc limit 1;
 end if;
 if cid is null then
  insert into public.hq_mail_convs(mailbox, alias_id, party, party_name, subject, subject_key, status, last_at, created_at)
  values (left(new.mailbox,254), new.alias_id, left(pty,254), case when new.direction = 'in' then left(new.from_name,200) end, left(coalesce(new.subject,''),300), k,
    case when new.direction = 'in' then 'open' else 'waiting' end, new.created_at, new.created_at) returning id into cid;
 end if;
 new.conv_id := cid; return new;
end $function$;
create function public.mail_conv_after() returns trigger language plpgsql set search_path to '' as $function$
begin
 if new.conv_id is null then return new; end if;
 update public.hq_mail_convs c set msgs = c.msgs + 1, last_at = greatest(c.last_at, new.created_at), last_dir = new.direction,
   last_preview = left(btrim(regexp_replace(coalesce(nullif(new.body_text,''), new.subject, ''), '\s+', ' ', 'g')), 200),
   alias_id = coalesce(c.alias_id, new.alias_id), status = case when new.direction = 'in' then 'open' else 'waiting' end,
   assigned_to = case when new.direction = 'out' and c.assigned_to is null then new.sent_by else c.assigned_to end,
   assigned_at = case when new.direction = 'out' and c.assigned_to is null and new.sent_by is not null then now() else c.assigned_at end
  where c.id = new.conv_id;
 return new;
end $function$;
create trigger hq_mail_alias_fill before insert on public.hq_mail for each row execute function public.mail_alias_fill();
create trigger hq_mail_conv_link before insert on public.hq_mail for each row execute function public.mail_conv_link();
create trigger hq_mail_conv_after after insert on public.hq_mail for each row execute function public.mail_conv_after();
