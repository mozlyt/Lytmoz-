-- Rights for the apps that opened empty for staff, 31 Dec 2026 (the follow-up to Position apps, 29 Dec).
-- Of the 22 apps with no rights:
--   * 6 stay the owner's (Owner / Founder, Databases, Organization Settings, General Settings, Security & Access
--     Control, Backup & Recovery). Nothing here touches them.
--   * 6 already open without a right (Calendar, To-do, Approvals, Time Off for everyone; Board and CEO desks for whoever
--     holds those positions). The Position apps page now says so; nothing changes here.
--   * 3 had their rights but not linked to the app: Accounting and Invoicing ("See payments and invoices", "Confirm
--     client payments", both sensitive) and Reports & Analytics ("Company figures", which shows company income, now
--     sensitive too). Sensitive rights are never given by an app tick: the owner gives them by hand, as before.
--   * 5 get new rights and a staff screen: Contacts, Subscriptions, Quality, System Monitoring, Audit & Compliance.
--     Staff read them through the functions below, which return only what each screen shows. No table is opened
--     wider. Audit & Compliance's right is sensitive: the activity log shows everything everyone does in HQ.
--   * Shop Floor and Barcode stay as they are (stock work, no position ticks them; Barcode already opens with the
--     Inventory and Point of Sale rights).
-- Pausing, stopping or changing a subscription's price, and refunds, stay the owner's: staff can only add one.

begin;

update public.org_permissions set app_no = 34 where key = 'finance.view';
update public.org_permissions set app_no = 35 where key = 'finance.approve';
update public.org_permissions set app_no = 48, sensitivity = 'sensitive' where key = 'reports.view';

insert into public.org_permissions (key, description, app_no, sensitivity, tick) values
  ('contacts.view', 'See clients and the businesses they belong to.', 45, 'normal', 'use'),
  ('contacts.manage', 'Add a business and change its name.', 45, 'normal', 'manage'),
  ('subs.view', 'See clients'' subscriptions, gigs and renewal dates.', 21, 'normal', 'use'),
  ('subs.manage', 'Add a subscription for a client. Pausing, stopping and price changes stay with the owner.', 21, 'normal', 'manage'),
  ('quality.view', 'See delivery reviews and the ratings clients gave.', 32, 'normal', 'use'),
  ('quality.manage', 'Record a delivery review before work goes to a client.', 32, 'normal', 'manage'),
  ('monitor.view', 'See HQ and website health checks and run them again.', 77, 'normal', 'use'),
  ('audit.view', 'Search the activity log of everything done in HQ.', 75, 'sensitive', null)
on conflict (key) do nothing;

-- Audit & Compliance and System Monitoring already open with a governance role; the right opens them too.
create or replace function public.au_can()
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_staff() and (public.gov_has_capability('audit') or public.gov_has_capability('security') or public.has_permission('audit.view')) $$;
create or replace function public.mo_can()
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_staff() and (public.gov_has_capability('security') or public.has_permission('monitor.view')) $$;

create or replace function public.sx_need(a text, b text)
 returns void language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null or not public.is_staff() or not (public.has_permission(a) or public.has_permission(b)) then
    raise exception 'You do not have this app yet. The owner gives it in Position apps.' using errcode = '42501'; end if;
end $$;
revoke all on function public.sx_need(text, text) from public, anon, authenticated;

-- Contacts: clients and their businesses. Name, email, phone, business and how they like to be reached.
create or replace function public.sx_contacts()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  perform public.sx_need('contacts.view', 'contacts.manage');
  return jsonb_build_object('manage', public.has_permission('contacts.manage'),
    'clients', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'email', p.email, 'phone', p.phone, 'company', p.company,
                  'prefers', p.contact_pref, 'best_time', p.best_time, 'joined', p.created_at) order by lower(coalesce(nullif(p.name, ''), p.email))), '[]'::jsonb)
                from public.profiles p where p.role = 'client'),
    'businesses', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'since', o.created_at) order by lower(o.name)), '[]'::jsonb)
                from public.organizations o));
end $$;
revoke all on function public.sx_contacts() from public, anon;
grant execute on function public.sx_contacts() to authenticated;

create or replace function public.sx_save_business(id_ bigint, name_ text)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare n text := btrim(coalesce(name_, '')); r bigint;
begin
  perform public.sx_need('contacts.manage', 'contacts.manage');
  if char_length(n) < 2 or char_length(n) > 120 then raise exception 'Give the business a name of 2 to 120 letters.'; end if;
  if id_ is null then insert into public.organizations (name) values (n) returning id into r;
  else update public.organizations set name = n where id = id_ returning id into r;
       if r is null then raise exception 'That business is no longer there.'; end if; end if;
  return r;
end $$;
revoke all on function public.sx_save_business(bigint, text) from public, anon;
grant execute on function public.sx_save_business(bigint, text) to authenticated;

-- Subscriptions: each client's plans, gigs, status and renewal date.
create or replace function public.sx_subs()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  perform public.sx_need('subs.view', 'subs.manage');
  return jsonb_build_object('manage', public.has_permission('subs.manage'),
    'subs', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'plan', s.plan, 'status', s.status, 'amount_cents', s.amount_cents, 'currency', s.currency,
               'interval', s.billing_interval, 'started_on', s.started_on, 'renews_on', s.renews_on,
               'client', coalesce(nullif(p.name, ''), p.email, 'Client'), 'business', o.name, 'project', s.project_id) order by s.renews_on nulls last, s.id desc), '[]'::jsonb)
             from public.subscriptions s left join public.profiles p on p.id = s.client_id left join public.organizations o on o.id = s.organization_id),
    'clients', case when public.has_permission('subs.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name, ''), p.email))
               order by lower(coalesce(nullif(p.name, ''), p.email))), '[]'::jsonb) from public.profiles p where p.role = 'client') else '[]'::jsonb end);
end $$;
revoke all on function public.sx_subs() from public, anon;
grant execute on function public.sx_subs() to authenticated;

create or replace function public.sx_add_sub(client_ uuid, plan_ text, amount_cents_ integer, currency_ text, interval_ text, renews_on_ date)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare r bigint; pl text := btrim(coalesce(plan_, ''));
begin
  perform public.sx_need('subs.manage', 'subs.manage');
  if not exists (select 1 from public.profiles where id = client_ and role = 'client') then raise exception 'Pick a client.'; end if;
  if char_length(pl) < 2 or char_length(pl) > 120 then raise exception 'Write the plan or gig, 2 to 120 letters.'; end if;
  if amount_cents_ is null or amount_cents_ < 0 or amount_cents_ > 100000000 then raise exception 'Write the amount.'; end if;
  if coalesce(currency_, '') !~ '^[A-Z]{3}$' then raise exception 'Pick a currency.'; end if;
  if interval_ not in ('month', 'year') then raise exception 'Pick monthly or yearly.'; end if;
  insert into public.subscriptions (client_id, plan, amount_cents, currency, billing_interval, status, started_on, renews_on)
  values (client_, pl, amount_cents_, currency_, interval_, 'active', public.owner_desk_today(), renews_on_) returning id into r;
  return r;
end $$;
revoke all on function public.sx_add_sub(uuid, text, integer, text, text, date) from public, anon;
grant execute on function public.sx_add_sub(uuid, text, integer, text, text, date) to authenticated;

-- Quality: delivery reviews and client ratings, with each project's name.
create or replace function public.sx_quality()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  perform public.sx_need('quality.view', 'quality.manage');
  return jsonb_build_object('manage', public.has_permission('quality.manage'),
    'reviews', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'project', pj.name, 'passed', r.passed, 'note', r.note, 'at', r.created_at,
                  'by', coalesce(nullif(p.name, ''), p.email)) order by r.created_at desc), '[]'::jsonb)
                from (select * from public.delivery_reviews order by created_at desc limit 200) r left join public.projects pj on pj.id = r.project_id left join public.profiles p on p.id = r.reviewer),
    'ratings', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'project', pj.name, 'rating', f.rating, 'comment', f.comment, 'at', f.updated_at,
                  'client', coalesce(nullif(p.name, ''), p.email)) order by f.updated_at desc), '[]'::jsonb)
                from (select * from public.project_feedback order by updated_at desc limit 200) f left join public.projects pj on pj.id = f.project_id left join public.profiles p on p.id = f.client_id),
    'projects', case when public.has_permission('quality.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id', pj.id, 'name', pj.name) order by pj.id desc), '[]'::jsonb)
                from (select id, name from public.projects order by id desc limit 200) pj) else '[]'::jsonb end);
end $$;
revoke all on function public.sx_quality() from public, anon;
grant execute on function public.sx_quality() to authenticated;

create or replace function public.sx_add_review(project_ bigint, passed_ boolean, note_ text)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare r bigint;
begin
  perform public.sx_need('quality.manage', 'quality.manage');
  if not exists (select 1 from public.projects where id = project_) then raise exception 'Pick a project.'; end if;
  if passed_ is null then raise exception 'Say whether the work passed.'; end if;
  if char_length(coalesce(note_, '')) > 2000 then raise exception 'Keep the note under 2,000 letters.'; end if;
  insert into public.delivery_reviews (project_id, reviewer, checks, passed, note)
  values (project_, auth.uid(), '{}'::jsonb, passed_, nullif(btrim(coalesce(note_, '')), '')) returning id into r;
  return r;
end $$;
revoke all on function public.sx_add_review(bigint, boolean, text) from public, anon;
grant execute on function public.sx_add_review(bigint, boolean, text) to authenticated;

-- Positions that already tick these apps get the new ordinary rights now (sensitive ones are never given by a tick).
select public.position_apps_sync(x.position_id) from (select distinct position_id from public.position_apps where app_no in (21, 32, 34, 35, 45, 48, 75, 77)) x;

commit;
