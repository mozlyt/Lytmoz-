-- Lytmoz services to the right people (27 Dec 2026).
-- 1. lz_services: every service and gig sold on lytmoz.com, with the position that answers a new request first
--    (Sales Representative by default, with a reply time) and the position that does the work once the client says yes.
--    The owner edits it in Owner app > Services. A new line of business is a new group of rows here: nobody's routine changes.
-- 2. leads.service_key: the site now says which service or gig a request is for. An unknown key is dropped, so a request is
--    never lost because of it, and a gig order from an older page is matched by its name.
-- 3. A new request is given at once to a holder of the first-reply position (the one with the least open work), else to the
--    Head of Business Development, else it stays with the owner. It shows in their CRM and in the "follow-ups due" count of
--    their routine, with the reply time as its due time.
-- 4. When the request is marked won in the CRM, a task "Start <service> for <client>" goes to a holder of the position that
--    does the work (least open work first), with the salesperson as reviewer. Nobody in that position: the owner is told.

begin;

create table if not exists public.lz_services (
  key text primary key check (key ~ '^[a-z0-9][a-z0-9-]{1,40}$'),
  kind text not null check (kind in ('service', 'gig', 'starter')),
  line text not null default 'Lytmoz' check (char_length(btrim(line)) between 1 and 60),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  first_position text check (first_position is null or first_position ~ '^[a-z][a-z0-9_]{1,40}$'),
  doer_position text check (doer_position is null or doer_position ~ '^[a-z][a-z0-9_]{1,40}$'),
  reply_minutes int not null default 60 check (reply_minutes between 10 and 10080),
  active boolean not null default true,
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);
comment on table public.lz_services is 'Lytmoz services and gigs, with who answers a new request first and who does the work (27 Dec 2026).';
alter table public.lz_services enable row level security;
revoke all on public.lz_services from anon, authenticated;
grant select, insert, update, delete on public.lz_services to authenticated;
drop policy if exists "staff read services" on public.lz_services;
create policy "staff read services" on public.lz_services for select to authenticated using ((select public.is_staff()));
drop policy if exists "owner adds services" on public.lz_services;
create policy "owner adds services" on public.lz_services for insert to authenticated
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
drop policy if exists "owner changes services" on public.lz_services;
create policy "owner changes services" on public.lz_services for update to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')))
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
drop policy if exists "owner removes services" on public.lz_services;
create policy "owner removes services" on public.lz_services for delete to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')));
drop trigger if exists log_lz_services on public.lz_services;
create trigger log_lz_services after insert or update or delete on public.lz_services for each row execute function public.log_activity();

insert into public.lz_services (key, kind, line, name, first_position, doer_position, sort) values
 ('general', 'service', 'Lytmoz', 'Help choosing a service', 'sales_rep', null, 0),
 ('website-design', 'service', 'Lytmoz', 'Website design', 'sales_rep', 'developer', 1),
 ('app-development', 'service', 'Lytmoz', 'Mobile app development', 'sales_rep', 'developer', 2),
 ('business-systems', 'service', 'Lytmoz', 'Business systems and dashboards', 'sales_rep', 'developer', 3),
 ('distributor-platforms', 'service', 'Lytmoz', 'Distributor and subscription platforms', 'sales_rep', 'developer', 4),
 ('digital-marketing', 'service', 'Lytmoz', 'Digital marketing and ads', 'sales_rep', 'marketing_officer', 5),
 ('business-development', 'service', 'Lytmoz', 'Business development and sales', 'sales_rep', 'sales_rep', 6),
 ('branding', 'service', 'Lytmoz', 'Branding and strategy', 'sales_rep', 'marketing_officer', 7),
 ('seo', 'service', 'Lytmoz', 'SEO and Google visibility', 'sales_rep', 'marketing_officer', 8),
 ('move-stock', 'gig', 'Lytmoz gigs', 'Move my stock', 'sales_rep', 'sales_rep', 20),
 ('sell-fast', 'gig', 'Lytmoz gigs', 'Sell-fast gig', 'sales_rep', 'sales_rep', 21),
 ('find-buyers', 'gig', 'Lytmoz gigs', 'Find new buyers', 'sales_rep', 'sales_rep', 22),
 ('campaigns', 'gig', 'Lytmoz gigs', 'Email and SMS campaigns', 'sales_rep', 'marketing_officer', 23),
 ('whatsapp-desk', 'gig', 'Lytmoz gigs', 'WhatsApp sales desk', 'sales_rep', 'sales_rep', 24),
 ('ads', 'gig', 'Lytmoz gigs', 'Ads management', 'sales_rep', 'marketing_officer', 25),
 ('google', 'gig', 'Lytmoz gigs', 'Google listing care', 'sales_rep', 'marketing_officer', 26),
 ('whatsapp-shop', 'gig', 'Lytmoz gigs', 'WhatsApp Business shop', 'sales_rep', 'developer', 27),
 ('property', 'gig', 'Lytmoz gigs', 'Property listings', 'sales_rep', 'developer', 28),
 ('website', 'gig', 'Lytmoz gigs', 'Website on a plan', 'sales_rep', 'developer', 29),
 ('design', 'gig', 'Lytmoz gigs', 'Design on call', 'sales_rep', 'marketing_officer', 30),
 ('photos', 'gig', 'Lytmoz gigs', 'Product photos and videos', 'sales_rep', 'marketing_officer', 31),
 ('social', 'gig', 'Lytmoz gigs', 'Social media management', 'sales_rep', 'marketing_officer', 32),
 ('email-admin', 'gig', 'Lytmoz gigs', 'Business email and admin', 'sales_rep', 'developer', 33),
 ('shop', 'gig', 'Lytmoz gigs', 'Online shop and orders', 'sales_rep', 'developer', 34),
 ('fresh-1', 'starter', 'Lytmoz gigs', 'Starting fresh: Get started', 'sales_rep', 'marketing_officer', 40),
 ('fresh-2', 'starter', 'Lytmoz gigs', 'Starting fresh: Get seen', 'sales_rep', 'marketing_officer', 41),
 ('fresh-3', 'starter', 'Lytmoz gigs', 'Starting fresh: Start selling', 'sales_rep', 'developer', 42),
 ('fresh-4', 'starter', 'Lytmoz gigs', 'Starting fresh: Grow', 'sales_rep', 'marketing_officer', 43)
on conflict (key) do nothing;

-- ---------- requests say which service ----------
alter table public.leads add column if not exists service_key text check (service_key is null or service_key ~ '^[a-z0-9][a-z0-9-]{1,40}$');
grant insert (service_key) on public.leads to anon, authenticated;
grant select (service_key) on public.leads to authenticated;

create or replace function public.lz_lead_service()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare g text; line text;
begin
  if new.service_key is not null and not exists (select 1 from public.lz_services s where s.key = new.service_key and s.active) then
    new.service_key := null;
  end if;
  if new.service_key is null and new.message like 'GIG ORDER%' then
    line := btrim(substring(new.message from 'Gig: ([^\n]*)'));
    g := case when line like 'Starting fresh ·%' then 'Starting fresh: ' || btrim(regexp_replace(line, '^Starting fresh · Level [0-9]+: ', ''))
              else btrim(split_part(line, ' · ', 1)) end;
    select s.key into new.service_key from public.lz_services s where s.active and lower(s.name) = lower(g) limit 1;
  end if;
  return new;
end $$;
revoke all on function public.lz_lead_service() from public, anon, authenticated;
drop trigger if exists leads_service on public.leads;
create trigger leads_service before insert on public.leads for each row execute function public.lz_lead_service();

-- A holder of a position today, the one with the least open work. Null when nobody holds it.
create or replace function public.lz_pick(code_ text)
 returns uuid language sql stable security definer set search_path to '' as $$
  select a.profile_id
    from public.position_assignments a
    join public.positions p on p.id = a.position_id and p.code = code_
    join public.staff s on s.profile_id = a.profile_id and s.status = 'active'
   where (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)
   order by (select count(*) from public.crm_lead_details c where c.assigned_to = a.profile_id and c.stage not in ('won', 'lost'))
          + (select count(*) from public.work_items w where w.assignee = a.profile_id and w.status in ('assigned', 'in_progress', 'returned')),
            a.profile_id
   limit 1 $$;
revoke all on function public.lz_pick(text) from public, anon, authenticated;

-- After the CRM's own seed (crm_lead_seed_details fires first, by name): give the request to someone.
create or replace function public.lz_lead_route()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare s public.lz_services; who uuid; what text;
begin
  begin
    select * into s from public.lz_services where key = coalesce(new.service_key, 'general');
    who := coalesce(public.lz_pick(coalesce(s.first_position, 'sales_rep')), public.lz_pick('bizdev_head'));
    what := coalesce(s.name, 'a new request');
    update public.crm_lead_details
       set assigned_to = who, next_action = left('First reply: ' || what, 500),
           next_action_at = now() + make_interval(mins => coalesce(s.reply_minutes, 60)),
           source = case when s.kind in ('gig', 'starter') then 'gig' else source end, updated_at = now()
     where lead_id = new.id and assigned_to is null;
    if who is not null then
      perform public.nc_notify(who, left('New request: ' || what, 160),
        left(coalesce(new.name, 'Someone') || ' asked on lytmoz.com. Reply within ' || coalesce(s.reply_minutes, 60) || ' minutes, in CRM.', 300), 'CRM', 'leads', 'high');
    else
      perform public.nc_notify(p.id, left('New request: ' || what, 160),
        left(coalesce(new.name, 'Someone') || ' asked on lytmoz.com. Nobody holds Sales Representative or Head of Business Development, so it is yours.', 300), 'CRM', 'leads', 'high')
        from public.profiles p where p.role = 'admin';
    end if;
  exception when others then raise warning 'Request % not routed: %', new.id, sqlerrm;
  end;
  return new;
end $$;
revoke all on function public.lz_lead_route() from public, anon, authenticated;
drop trigger if exists lz_lead_route on public.leads;
create trigger lz_lead_route after insert on public.leads for each row execute function public.lz_lead_route();

-- ---------- won: the work goes to the position that does it ----------
create table if not exists public.lz_handovers (
  lead_id bigint primary key references public.leads(id) on delete cascade,
  work_item_id bigint, doer uuid, at timestamptz not null default now());
alter table public.lz_handovers enable row level security;
revoke all on public.lz_handovers from anon, authenticated;

create or replace function public.lz_lead_won()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare l public.leads; s public.lz_services; doer uuid; wid bigint; pos text;
begin
  begin
    if exists (select 1 from public.lz_handovers h where h.lead_id = new.lead_id) then return new; end if;
    select * into l from public.leads where id = new.lead_id;
    select * into s from public.lz_services where key = l.service_key;
    if s.doer_position is null then return new; end if;
    select title into pos from public.positions where code = s.doer_position;
    doer := public.lz_pick(s.doer_position);
    if doer is null then
      insert into public.lz_handovers(lead_id) values (new.lead_id);
      perform public.nc_notify(p.id, left('Won: ' || s.name || ' for ' || coalesce(l.name, 'a client'), 160),
        left('Nobody holds ' || coalesce(pos, 'the position that does this work') || ' yet, so the work waits for you.', 300), 'CRM', 'leads', 'high')
        from public.profiles p where p.role = 'admin';
      return new;
    end if;
    insert into public.work_items(title, instructions, assignee, assigned_by, reviewer, priority, due_on)
    values (left('Start ' || s.name || ' for ' || coalesce(nullif(btrim(l.name), ''), 'a client'), 160),
            left('Won on lytmoz.com. Client WhatsApp: ' || coalesce(l.whatsapp, '-') || coalesce(' · Website: ' || l.website, '') ||
                 E'\n\n' || coalesce(l.message, ''), 4000),
            doer, coalesce(auth.uid(), new.updated_by, new.assigned_to),
            case when new.assigned_to is distinct from doer then new.assigned_to end, 'high', current_date + 2)
    returning id into wid;
    insert into public.lz_handovers(lead_id, work_item_id, doer) values (new.lead_id, wid, doer);
  exception when others then raise warning 'Won request % not handed over: %', new.lead_id, sqlerrm;
  end;
  return new;
end $$;
revoke all on function public.lz_lead_won() from public, anon, authenticated;
drop trigger if exists lz_lead_won on public.crm_lead_details;
create trigger lz_lead_won after update of stage on public.crm_lead_details
  for each row when (new.stage = 'won' and old.stage is distinct from 'won') execute function public.lz_lead_won();

-- ---------- for Owner app > Services ----------
create or replace function public.lz_services_overview()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.has_permission('structure.manage')) then raise exception 'Only the owner manages services.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'services', (select coalesce(jsonb_agg(jsonb_build_object('key', s.key, 'kind', s.kind, 'line', s.line, 'name', s.name,
        'first_position', s.first_position, 'doer_position', s.doer_position, 'reply_minutes', s.reply_minutes, 'active', s.active, 'sort', s.sort,
        'open', (select count(*) from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.service_key = s.key and c.stage not in ('won', 'lost')),
        'month', (select count(*) from public.leads l where l.service_key = s.key and l.created_at > now() - interval '30 days'))
        order by s.line, s.sort, s.name), '[]'::jsonb) from public.lz_services s),
    'positions', (select coalesce(jsonb_agg(jsonb_build_object('code', p.code, 'title', p.title,
        'holders', (select coalesce(jsonb_agg(coalesce(nullif(pr.name, ''), pr.email) order by pr.name), '[]'::jsonb)
                      from public.position_assignments a join public.staff st on st.profile_id = a.profile_id and st.status = 'active'
                      join public.profiles pr on pr.id = a.profile_id
                     where a.position_id = p.id and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)))
        order by p.level, p.title), '[]'::jsonb) from public.positions p where p.code is not null and p.is_active),
    'unassigned', (select count(*) from public.crm_lead_details c where c.assigned_to is null and c.stage not in ('won', 'lost')));
end $$;
revoke all on function public.lz_services_overview() from public, anon;
grant execute on function public.lz_services_overview() to authenticated;

commit;
