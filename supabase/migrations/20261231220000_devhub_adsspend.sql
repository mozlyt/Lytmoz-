-- Two new HQ apps, 31 Dec 2026 (the owner's "Two apps" from the plan for the next four Lytmoz additions).
-- App 80, Developer Hub (System & Security): every client site in one list, read only. For each website made in Website
-- Builder: its status, its Cloudflare address and last deploy, its domain and padlock, form entries, open change
-- requests and the client's own database card; connected sites with their last check; and which of HQ's own services
-- are connected and passed their test. It shows no keys and changes nothing. Right: devhub.view (use).
-- App 81, Ads Spend (Marketing & Creative): ad campaigns run for clients (Meta, Google, TikTok, other) with weekly
-- results (reach, clicks, leads, sales). Money is the client's: budgets, money spent and receipt notes are seen and
-- recorded only with ads.money, which is sensitive, so an app tick never gives it and the owner gives it by hand.
-- Rights: ads.view (use), ads.record (use: add campaigns and weekly results), ads.money (sensitive, no tick).
-- Starter Position apps: Developer Hub for Software Developer and Head of Technology; Ads Spend for Marketing Officer.
-- Additive: the app number limit goes from 79 to 81, two new apps, four new rights, two new tables, new functions.

begin;

alter table public.gov_applications drop constraint gov_applications_app_no_check;
alter table public.gov_applications add constraint gov_applications_app_no_check check (app_no between 1 and 81);
insert into public.gov_applications (app_no, app_key, name, department) values
  (80, 'developer_hub', 'Developer Hub', 'Intelligence & System Control'),
  (81, 'ads_spend', 'Ads Spend', 'Sales, Marketing & Web')
on conflict (app_no) do nothing;

insert into public.org_permissions (key, description, app_no, sensitivity, tick) values
  ('devhub.view', 'See every client site''s deploys, domain, forms, change requests, database card and HQ''s connection tests. No keys.', 80, 'normal', 'use'),
  ('ads.view', 'See ad campaigns run for clients and their weekly results.', 81, 'normal', 'use'),
  ('ads.record', 'Add ad campaigns and record weekly results such as reach, clicks and leads.', 81, 'normal', 'use'),
  ('ads.money', 'See and record clients'' ad budgets, money spent and receipts.', 81, 'sensitive', null)
on conflict (key) do nothing;

-- ---------- App 80: Developer Hub ----------
create or replace function public.dh_can()
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_admin() or (public.is_staff() and public.has_permission('devhub.view')) $$;

create or replace function public.dh_overview()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.dh_can() then raise exception 'You do not have Developer Hub yet. The owner gives it in Position apps.' using errcode = '42501'; end if;
  return jsonb_build_object('as_of', now(),
    'sites', (select coalesce(jsonb_agg(s order by s ->> 'attention' desc, s ->> 'name'), '[]'::jsonb) from (
      select jsonb_build_object('id', p.id, 'name', p.name, 'mode', p.mode, 'status', p.status,
        'client', (select coalesce(nullif(c.name, ''), c.email) from public.profiles c where c.id = p.client_id),
        'address', case when p.mode = 'connect' then p.connected_url else nullif(p.settings ->> 'pages_host', '') end,
        'check_state', p.check_state, 'last_check_at', p.last_check_at,
        'deploy', (select jsonb_build_object('status', d.status, 'at', coalesce(d.done_at, d.at), 'error', d.error, 'kind', d.kind)
                     from public.platform_deploys d where d.platform_id = p.id order by d.at desc limit 1),
        'domain', (select jsonb_build_object('host', m.host, 'status', m.status, 'ssl_ok', m.ssl_ok, 'error', m.last_error, 'checked', m.last_check_at)
                     from public.platform_domains m where m.platform_id = p.id and m.status <> 'removed' limit 1),
        'forms', jsonb_build_object('month', (select count(*) from public.platform_form_entries f where f.platform_id = p.id and f.created_at > now() - interval '30 days'),
                                    'unread', (select count(*) from public.platform_form_entries f where f.platform_id = p.id and not coalesce(f.is_read, false))),
        'changes', (select count(*) from public.change_requests r where p.project_id is not null and r.project_id = p.project_id and r.status = 'open'),
        'database', (select jsonb_build_object('project', substring(c.project_url from '^https://([a-z0-9]{20})\.'), 'state', c.check_state, 'checked', c.last_check_at,
                       'plan', c.plan, 'developer', c.lytmoz_developer, 'repo', c.repo_url)
                     from public.platform_client_db c where c.platform_id = p.id),
        'attention', (exists (select 1 from public.platform_deploys d where d.platform_id = p.id and d.status = 'failed'
                               and d.at = (select max(d2.at) from public.platform_deploys d2 where d2.platform_id = p.id))
                      or exists (select 1 from public.platform_domains m where m.platform_id = p.id and m.status = 'problem')
                      or exists (select 1 from public.platform_client_db c where c.platform_id = p.id and c.check_state in ('asleep', 'key_refused', 'not_reached'))
                      or p.check_state = 'fail' or p.status = 'needs_attention')) s
      from public.platforms p where p.kind = 'website' and p.status <> 'archived') x),
    'services', (select coalesce(jsonb_agg(jsonb_build_object('provider', i.provider, 'connected', i.secret_id is not null, 'status', i.status,
                    'checked', i.checked_at) order by i.provider), '[]'::jsonb) from public.integrations i));
end $$;

-- ---------- App 81: Ads Spend ----------
create table public.ads_campaigns (
  id bigint generated always as identity primary key,
  client_id uuid references public.profiles(id) on delete set null,
  client_name text check (client_name is null or char_length(btrim(client_name)) between 2 and 120),
  name text not null check (char_length(btrim(name)) between 2 and 120),
  platform text not null check (platform in ('meta', 'google', 'tiktok', 'other')),
  status text not null default 'planned' check (status in ('planned', 'running', 'paused', 'ended')),
  goal text check (goal is null or char_length(goal) <= 300),
  start_on date,
  end_on date check (end_on is null or start_on is null or end_on >= start_on),
  currency text not null default 'GHS' check (currency in ('GHS', 'NGN', 'USD')),
  budget numeric(12, 2) check (budget is null or budget >= 0),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (client_id is not null or client_name is not null)
);
alter table public.ads_campaigns enable row level security;
revoke all on public.ads_campaigns from public, anon, authenticated;
create trigger log_ads_campaigns after insert or update or delete on public.ads_campaigns for each row execute function public.log_activity();

create table public.ads_weeks (
  id bigint generated always as identity primary key,
  campaign_id bigint not null references public.ads_campaigns(id) on delete cascade,
  week_of date not null check (extract(isodow from week_of) = 1),
  reach integer check (reach is null or reach >= 0),
  clicks integer check (clicks is null or clicks >= 0),
  leads integer check (leads is null or leads >= 0),
  sales integer check (sales is null or sales >= 0),
  spent numeric(12, 2) check (spent is null or spent >= 0),
  receipt text check (receipt is null or char_length(receipt) <= 200),
  note text check (note is null or char_length(note) <= 500),
  by_user uuid references public.profiles(id) on delete set null default auth.uid(),
  updated_at timestamptz not null default now(),
  unique (campaign_id, week_of)
);
alter table public.ads_weeks enable row level security;
revoke all on public.ads_weeks from public, anon, authenticated;
create trigger log_ads_weeks after insert or update or delete on public.ads_weeks for each row execute function public.log_activity();

create or replace function public.ads_can(k text)
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_admin() or (public.is_staff() and (public.has_permission(k)
   or (k = 'ads.view' and (public.has_permission('ads.record') or public.has_permission('ads.money'))))) $$;

-- Everything the app shows. Money fields are left out unless the person has ads.money.
create or replace function public.ads_overview()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare m boolean := public.ads_can('ads.money');
begin
  if not public.ads_can('ads.view') then raise exception 'You do not have Ads Spend yet. The owner gives it in Position apps.' using errcode = '42501'; end if;
  return jsonb_build_object('money', m, 'record', public.ads_can('ads.record'), 'owner', public.is_admin(),
    'this_week', (date_trunc('week', now() at time zone 'Africa/Accra'))::date,
    'clients', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.name, ''), c.email)) order by lower(coalesce(nullif(c.name, ''), c.email))), '[]'::jsonb)
                from public.profiles c where c.role = 'client'),
    'campaigns', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'platform', a.platform, 'status', a.status, 'goal', a.goal,
        'client_id', a.client_id, 'client', coalesce((select coalesce(nullif(c.name, ''), c.email) from public.profiles c where c.id = a.client_id), a.client_name),
        'start_on', a.start_on, 'end_on', a.end_on, 'currency', a.currency,
        'budget', case when m then a.budget end,
        'spent', case when m then (select sum(w.spent) from public.ads_weeks w where w.campaign_id = a.id) end,
        'totals', (select jsonb_build_object('reach', sum(w.reach), 'clicks', sum(w.clicks), 'leads', sum(w.leads), 'sales', sum(w.sales), 'weeks', count(*))
                   from public.ads_weeks w where w.campaign_id = a.id),
        'weeks', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'week_of', w.week_of, 'reach', w.reach, 'clicks', w.clicks, 'leads', w.leads, 'sales', w.sales,
                     'spent', case when m then w.spent end, 'receipt', case when m then w.receipt end, 'note', w.note,
                     'by', (select name from public.profiles where id = w.by_user)) order by w.week_of desc), '[]'::jsonb)
                  from public.ads_weeks w where w.campaign_id = a.id))
      order by case a.status when 'running' then 0 when 'planned' then 1 when 'paused' then 2 else 3 end, a.updated_at desc), '[]'::jsonb)
      from public.ads_campaigns a));
end $$;

-- Add or change a campaign. A budget needs ads.money; without it the budget is kept as it was.
create or replace function public.ads_campaign_save(id_ bigint, client_id_ uuid, client_name_ text, name_ text, platform_ text, status_ text,
  goal_ text, start_on_ date, end_on_ date, currency_ text, budget_ numeric)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare m boolean := public.ads_can('ads.money'); a public.ads_campaigns; cid bigint;
begin
  if not public.ads_can('ads.record') then raise exception 'Adding or changing campaigns needs "Record ad results" in Ads Spend.' using errcode = '42501'; end if;
  if client_id_ is not null and not exists (select 1 from public.profiles where id = client_id_ and role = 'client') then raise exception 'Pick a client from the list.'; end if;
  if client_id_ is null and char_length(btrim(coalesce(client_name_, ''))) < 2 then raise exception 'Pick the client or type their business name.'; end if;
  if char_length(btrim(coalesce(name_, ''))) < 2 then raise exception 'Give the campaign a name.'; end if;
  if budget_ is not null and not m then raise exception 'Only someone with the money right in Ads Spend can set a budget.' using errcode = '42501'; end if;
  if id_ is null then
    insert into public.ads_campaigns (client_id, client_name, name, platform, status, goal, start_on, end_on, currency, budget)
    values (client_id_, case when client_id_ is null then btrim(client_name_) end, btrim(name_), platform_, coalesce(status_, 'planned'), nullif(btrim(coalesce(goal_, '')), ''),
            start_on_, end_on_, coalesce(currency_, 'GHS'), case when m then budget_ end)
    returning id into cid;
    return cid;
  end if;
  select * into a from public.ads_campaigns where id = id_ for update;
  if not found then raise exception 'Campaign not found.'; end if;
  update public.ads_campaigns set client_id = client_id_, client_name = case when client_id_ is null then btrim(client_name_) end, name = btrim(name_),
    platform = platform_, status = coalesce(status_, a.status), goal = nullif(btrim(coalesce(goal_, '')), ''), start_on = start_on_, end_on = end_on_,
    currency = case when m then coalesce(currency_, a.currency) else a.currency end,
    budget = case when m then budget_ else a.budget end, updated_at = now()
   where id = id_;
  return id_;
end $$;

-- A week's results. Money spent and the receipt note need ads.money; without it they are kept as they were.
create or replace function public.ads_week_save(campaign_ bigint, week_of_ date, reach_ integer, clicks_ integer, leads_ integer, sales_ integer,
  spent_ numeric, receipt_ text, note_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare m boolean := public.ads_can('ads.money'); wk date := (date_trunc('week', week_of_))::date; wid bigint;
begin
  if not public.ads_can('ads.record') then raise exception 'Recording results needs "Record ad results" in Ads Spend.' using errcode = '42501'; end if;
  if not exists (select 1 from public.ads_campaigns where id = campaign_) then raise exception 'Campaign not found.'; end if;
  if week_of_ is null then raise exception 'Pick the week.'; end if;
  if wk > (date_trunc('week', now() at time zone 'Africa/Accra'))::date then raise exception 'That week has not started yet.'; end if;
  if (spent_ is not null or nullif(btrim(coalesce(receipt_, '')), '') is not null) and not m then
    raise exception 'Only someone with the money right in Ads Spend can record money spent.' using errcode = '42501'; end if;
  insert into public.ads_weeks as w (campaign_id, week_of, reach, clicks, leads, sales, spent, receipt, note, by_user, updated_at)
  values (campaign_, wk, reach_, clicks_, leads_, sales_, case when m then spent_ end, case when m then nullif(btrim(coalesce(receipt_, '')), '') end,
          nullif(btrim(coalesce(note_, '')), ''), auth.uid(), now())
  on conflict (campaign_id, week_of) do update set reach = excluded.reach, clicks = excluded.clicks, leads = excluded.leads, sales = excluded.sales,
    spent = case when m then excluded.spent else w.spent end, receipt = case when m then excluded.receipt else w.receipt end,
    note = excluded.note, by_user = excluded.by_user, updated_at = now()
  returning id into wid;
  update public.ads_campaigns set updated_at = now() where id = campaign_;
  return wid;
end $$;

-- Removing a week's results: someone who can record, but a week with money in it needs ads.money.
create or replace function public.ads_week_remove(id_ bigint)
 returns void language plpgsql volatile security definer set search_path to '' as $$
declare w public.ads_weeks;
begin
  if not public.ads_can('ads.record') then raise exception 'Removing results needs "Record ad results" in Ads Spend.' using errcode = '42501'; end if;
  select * into w from public.ads_weeks where id = id_ for update;
  if not found then raise exception 'That week is not recorded.'; end if;
  if (w.spent is not null or w.receipt is not null) and not public.ads_can('ads.money') then
    raise exception 'That week has money recorded. Only someone with the money right can remove it.' using errcode = '42501'; end if;
  delete from public.ads_weeks where id = id_;
end $$;

revoke all on function public.dh_can() from public, anon;
revoke all on function public.dh_overview() from public, anon;
revoke all on function public.ads_can(text) from public, anon;
revoke all on function public.ads_overview() from public, anon;
revoke all on function public.ads_campaign_save(bigint, uuid, text, text, text, text, text, date, date, text, numeric) from public, anon;
revoke all on function public.ads_week_save(bigint, date, integer, integer, integer, integer, numeric, text, text) from public, anon;
revoke all on function public.ads_week_remove(bigint) from public, anon;
grant execute on function public.dh_can() to authenticated;
grant execute on function public.dh_overview() to authenticated;
grant execute on function public.ads_can(text) to authenticated;
grant execute on function public.ads_overview() to authenticated;
grant execute on function public.ads_campaign_save(bigint, uuid, text, text, text, text, text, date, date, text, numeric) to authenticated;
grant execute on function public.ads_week_save(bigint, date, integer, integer, integer, integer, numeric, text, text) to authenticated;
grant execute on function public.ads_week_remove(bigint) to authenticated;

-- ---------- starter Position apps (the tick trigger adds their everyday rights) ----------
insert into public.position_apps (position_id, app_no, level)
select p.id, v.app, 'use' from (values ('developer', 80::smallint), ('tech_manager', 80::smallint), ('marketing_officer', 81::smallint)) v(code, app)
  join public.positions p on p.code = v.code
on conflict (position_id, app_no) do nothing;

commit;
