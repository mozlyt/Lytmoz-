-- Sales & Clients, first three fixes (1 Jan 2027, the owner's "Build steps 1 to 3").
--   1. Won lead: one step in CRM makes the business, the contact and the subscription (crm_lead_win).
--   2. One customer list: hq_contacts, fed by CRM leads, client accounts, Point of Sale customers, loyalty members and
--      partners. Each is matched by phone number, then by email, so the same person is one contact (sx_contacts).
--      The source tables are not changed: links live in hq_contact_links, kept by triggers that never block the source.
--   3. Subscriptions: a state for each plan (Active, Due soon, Overdue, Paused, Stopped), owner pause/resume/stop,
--      a business instead of a portal account, and a daily reminder to the team (subs_remind_run, 07:15).
-- Nothing here sends anything to clients, moves money or creates invoices.
-- A portal account is linked to a contact only for display. It never gains a business, a project or a subscription by
-- this migration, because a phone number typed at sign-up is not checked.

-- ---------- 2. one customer list ----------
create or replace function public.hq_phone_norm(p text) returns text
language sql immutable set search_path to '' as $$
  select case
    when d is null or length(d) < 7 then null
    when length(d) = 12 and d like '233%' then '0' || substr(d, 4)
    when length(d) = 13 and d like '234%' then '0' || substr(d, 4)
    else d end
  from (select nullif(regexp_replace(coalesce(p, ''), '\D', '', 'g'), '') as d) x;
$$;

create table if not exists public.hq_contacts (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 160),
  phone text check (phone is null or char_length(phone) <= 40),
  phone_norm text,
  email text check (email is null or char_length(email) <= 254),
  business_id bigint references public.organizations(id) on delete set null,
  profile_id uuid references public.profiles(id) on delete set null,
  note text check (note is null or char_length(note) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists hq_contacts_phone_u on public.hq_contacts (phone_norm) where phone_norm is not null;
create unique index if not exists hq_contacts_email_u on public.hq_contacts (lower(email)) where email is not null;
create unique index if not exists hq_contacts_profile_u on public.hq_contacts (profile_id) where profile_id is not null;

create table if not exists public.hq_contact_links (
  contact_id bigint not null references public.hq_contacts(id) on delete cascade,
  source text not null check (source in ('lead', 'client', 'shop_customer', 'loyalty', 'partner')),
  source_id text not null,
  linked_at timestamptz not null default now(),
  primary key (source, source_id)
);
create index if not exists hq_contact_links_contact on public.hq_contact_links (contact_id);

alter table public.hq_contacts enable row level security;
alter table public.hq_contact_links enable row level security;
revoke all on public.hq_contacts, public.hq_contact_links from anon, authenticated;

-- Finds or makes the one contact for a person and records where they came from. Blank details are filled in; a name
-- or a number already on the contact is never overwritten.
create or replace function public.hq_contact_link(source_ text, source_id_ text, name_ text, phone_ text, email_ text,
  profile_ uuid default null, business_ bigint default null) returns bigint
language plpgsql security definer set search_path to '' as $$
declare pn text := public.hq_phone_norm(phone_); em text := lower(nullif(btrim(coalesce(email_, '')), '')); cid bigint;
begin
  if em is not null and (char_length(em) > 254 or em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then em := null; end if;
  select contact_id into cid from public.hq_contact_links where source = source_ and source_id = source_id_;
  if cid is null and profile_ is not null then select id into cid from public.hq_contacts where profile_id = profile_; end if;
  if cid is null and pn is not null then select id into cid from public.hq_contacts where phone_norm = pn; end if;
  if cid is null and em is not null then select id into cid from public.hq_contacts where lower(email) = em; end if;
  if cid is null then
    insert into public.hq_contacts (name, phone, phone_norm, email, business_id, profile_id)
    values (left(coalesce(nullif(btrim(name_), ''), em, nullif(btrim(phone_), ''), 'Contact'), 160),
            case when pn is null then null else left(btrim(phone_), 40) end, pn, em, business_, profile_)
    returning id into cid;
  else
    update public.hq_contacts c set
      phone = case when c.phone_norm is null and pn is not null and not exists (select 1 from public.hq_contacts x where x.phone_norm = pn and x.id <> c.id) then left(btrim(phone_), 40) else c.phone end,
      phone_norm = case when c.phone_norm is null and pn is not null and not exists (select 1 from public.hq_contacts x where x.phone_norm = pn and x.id <> c.id) then pn else c.phone_norm end,
      email = case when c.email is null and em is not null and not exists (select 1 from public.hq_contacts x where lower(x.email) = em and x.id <> c.id) then em else c.email end,
      profile_id = case when c.profile_id is null and profile_ is not null and not exists (select 1 from public.hq_contacts x where x.profile_id = profile_ and x.id <> c.id) then profile_ else c.profile_id end,
      business_id = coalesce(c.business_id, business_),
      updated_at = now()
    where c.id = cid;
  end if;
  insert into public.hq_contact_links (contact_id, source, source_id) values (cid, source_, source_id_)
  on conflict (source, source_id) do update set contact_id = excluded.contact_id;
  return cid;
end $$;
revoke all on function public.hq_contact_link(text, text, text, text, text, uuid, bigint) from public, anon, authenticated;

-- One trigger function for the five sources. It can never stop a lead, a sign-up or a sale from being saved.
create or replace function public.hq_contact_sync() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  begin
    if tg_op = 'DELETE' then
      delete from public.hq_contact_links where source = tg_argv[0] and source_id = old.id::text;
      return old;
    end if;
    if tg_argv[0] = 'lead' then
      perform public.hq_contact_link('lead', new.id::text, new.name, new.whatsapp,
        substring(coalesce(new.message, '') from '(?m)^Email:\s*(\S+)'));
    elsif tg_argv[0] = 'client' then
      if new.role = 'client' then perform public.hq_contact_link('client', new.id::text, new.name, new.phone, new.email, new.id);
      else delete from public.hq_contact_links where source = 'client' and source_id = new.id::text; end if;
    elsif tg_argv[0] = 'shop_customer' then
      perform public.hq_contact_link('shop_customer', new.id::text, new.full_name, new.phone, null);
    elsif tg_argv[0] = 'loyalty' then
      perform public.hq_contact_link('loyalty', new.id::text, new.name, new.phone, new.email);
    elsif tg_argv[0] = 'partner' then
      perform public.hq_contact_link('partner', new.id::text, coalesce(nullif(btrim(new.contact_name), ''), new.name), new.phone, new.email);
    end if;
  exception when others then
    raise warning 'contact link skipped (%): %', tg_argv[0], sqlerrm;
  end;
  return coalesce(new, old);
end $$;
revoke all on function public.hq_contact_sync() from public, anon, authenticated;

drop trigger if exists hq_contact_sync on public.leads;
create trigger hq_contact_sync after insert or update of name, whatsapp, message or delete on public.leads
  for each row execute function public.hq_contact_sync('lead');
drop trigger if exists hq_contact_sync on public.profiles;
create trigger hq_contact_sync after insert or update of name, phone, email, role or delete on public.profiles
  for each row execute function public.hq_contact_sync('client');
drop trigger if exists hq_contact_sync on public.pos_customers;
create trigger hq_contact_sync after insert or update of full_name, phone or delete on public.pos_customers
  for each row execute function public.hq_contact_sync('shop_customer');
drop trigger if exists hq_contact_sync on public.hq_loyalty_members;
create trigger hq_contact_sync after insert or update of name, phone, email or delete on public.hq_loyalty_members
  for each row execute function public.hq_contact_sync('loyalty');
drop trigger if exists hq_contact_sync on public.hq_partners;
create trigger hq_contact_sync after insert or update of name, contact_name, phone, email or delete on public.hq_partners
  for each row execute function public.hq_contact_sync('partner');

-- Fill the list from what is already there: client accounts first, so a lead with the same number joins them.
do $$ declare r record; begin
  for r in select id, name, phone, email from public.profiles where role = 'client' order by created_at loop
    perform public.hq_contact_link('client', r.id::text, r.name, r.phone, r.email, r.id); end loop;
  for r in select id, name, whatsapp, message from public.leads order by created_at loop
    perform public.hq_contact_link('lead', r.id::text, r.name, r.whatsapp, substring(coalesce(r.message, '') from '(?m)^Email:\s*(\S+)')); end loop;
  for r in select id, full_name, phone from public.pos_customers order by id loop
    perform public.hq_contact_link('shop_customer', r.id::text, r.full_name, r.phone, null); end loop;
  for r in select id, name, phone, email from public.hq_loyalty_members order by id loop
    perform public.hq_contact_link('loyalty', r.id::text, r.name, r.phone, r.email); end loop;
  for r in select id, name, contact_name, phone, email from public.hq_partners order by id loop
    perform public.hq_contact_link('partner', r.id::text, coalesce(nullif(btrim(r.contact_name), ''), r.name), r.phone, r.email); end loop;
end $$;

-- Contacts screen: one list, where each person appears, and the businesses.
create or replace function public.sx_contacts() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
begin
  perform public.sx_need('contacts.view', 'contacts.manage');
  return jsonb_build_object('manage', public.has_permission('contacts.manage'),
    'contacts', (select coalesce(jsonb_agg(x order by lower(x->>'name')), '[]'::jsonb) from (
      select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'email', c.email,
        'business', o.name, 'business_id', c.business_id, 'portal', c.profile_id is not null, 'added', c.created_at,
        'where', coalesce((select jsonb_agg(distinct l.source) from public.hq_contact_links l where l.contact_id = c.id), '[]'::jsonb),
        'stage', (select d.stage from public.hq_contact_links l join public.crm_lead_details d on d.lead_id::text = l.source_id
                   where l.contact_id = c.id and l.source = 'lead' order by d.updated_at desc limit 1),
        'plans', (select count(*) from public.subscriptions s where s.status <> 'cancelled'
                   and ((c.profile_id is not null and s.client_id = c.profile_id) or (c.business_id is not null and s.organization_id = c.business_id)))) as x
      from public.hq_contacts c left join public.organizations o on o.id = c.business_id
      order by c.id desc limit 3000) q),
    'businesses', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'since', o.created_at) order by lower(o.name)), '[]'::jsonb)
      from public.organizations o));
end $$;

-- Add or correct a contact by hand (Contacts Manage). A number or email that belongs to someone else is refused.
create or replace function public.sx_contact_save(id_ bigint, name_ text, phone_ text, email_ text, business_ bigint default null, note_ text default null)
returns bigint language plpgsql security definer set search_path to '' as $$
declare pn text := public.hq_phone_norm(phone_); em text := lower(nullif(btrim(coalesce(email_, '')), '')); rid bigint;
begin
  perform public.sx_need('contacts.manage', 'contacts.manage');
  if char_length(btrim(coalesce(name_, ''))) not between 2 and 160 then raise exception 'Write the name, 2 to 160 letters.'; end if;
  if nullif(btrim(coalesce(phone_, '')), '') is not null and pn is null then raise exception 'Check the phone number.'; end if;
  if em is not null and (char_length(em) > 254 or em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then raise exception 'Check the email address.'; end if;
  if pn is null and em is null then raise exception 'Add a phone number or an email, so this person is not added twice.'; end if;
  if business_ is not null and not exists (select 1 from public.organizations where id = business_) then raise exception 'Pick a business from the list.'; end if;
  if char_length(coalesce(note_, '')) > 1000 then raise exception 'The note is too long.'; end if;
  if exists (select 1 from public.hq_contacts where phone_norm = pn and id is distinct from id_) then raise exception 'Someone in Contacts already has this phone number.'; end if;
  if exists (select 1 from public.hq_contacts where lower(email) = em and id is distinct from id_) then raise exception 'Someone in Contacts already has this email.'; end if;
  if id_ is null then
    insert into public.hq_contacts (name, phone, phone_norm, email, business_id, note)
    values (btrim(name_), case when pn is null then null else btrim(phone_) end, pn, em, business_, nullif(btrim(coalesce(note_, '')), ''))
    returning id into rid;
  else
    update public.hq_contacts set name = btrim(name_), phone = case when pn is null then null else btrim(phone_) end, phone_norm = pn,
      email = em, business_id = business_, note = nullif(btrim(coalesce(note_, '')), ''), updated_at = now()
    where id = id_ returning id into rid;
    if rid is null then raise exception 'Contact not found.'; end if;
  end if;
  return rid;
end $$;

-- ---------- 1. won lead ----------
alter table public.crm_lead_details
  add column if not exists contact_id bigint references public.hq_contacts(id) on delete set null,
  add column if not exists business_id bigint references public.organizations(id) on delete set null,
  add column if not exists subscription_id bigint references public.subscriptions(id) on delete set null,
  add column if not exists won_at timestamptz;

create or replace function public.crm_lead_win(lead_id_ bigint, business_ text, plan_ text, amount_cents_ integer, currency_ text,
  interval_ text, renews_on_ date, email_ text default null) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare l public.leads; d public.crm_lead_details; org bigint; cid bigint; sid bigint; bz text := btrim(coalesce(business_, '')); pl text := btrim(coalesce(plan_, ''));
  em text := nullif(btrim(coalesce(email_, '')), '');
begin
  if auth.uid() is null or not (public.is_admin() or (public.has_permission('consultations.manage') and public.has_permission('subs.manage'))) then
    raise exception 'Marking a lead won needs CRM and Subscriptions Manage. The owner gives them in Position apps.' using errcode = '42501';
  end if;
  select * into l from public.leads where id = lead_id_;
  if not found then raise exception 'Lead not found.'; end if;
  select * into d from public.crm_lead_details where lead_id = lead_id_ for update;
  if not found then raise exception 'Lead not found.'; end if;
  if d.subscription_id is not null then raise exception 'This lead is already won. Its plan is in Subscriptions.'; end if;
  if char_length(bz) not between 2 and 160 then raise exception 'Write the business name, 2 to 160 letters.'; end if;
  if char_length(pl) not between 2 and 120 then raise exception 'Write the plan or gig, 2 to 120 letters.'; end if;
  if amount_cents_ is null or amount_cents_ < 0 or amount_cents_ > 100000000 then raise exception 'Write the amount.'; end if;
  if currency_ not in ('GHS', 'USD', 'NGN') then raise exception 'Pick a currency.'; end if;
  if interval_ not in ('month', 'year') then raise exception 'Pick monthly or yearly.'; end if;
  if renews_on_ is null then raise exception 'Pick the next renewal date.'; end if;
  if renews_on_ < public.owner_desk_today() then raise exception 'The next renewal cannot be in the past.'; end if;
  if em is not null and em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Check the email address.'; end if;

  select id into org from public.organizations where lower(btrim(name)) = lower(bz) order by id limit 1;
  if org is null then insert into public.organizations (name) values (bz) returning id into org; end if;
  cid := public.hq_contact_link('lead', l.id::text, l.name, l.whatsapp,
           coalesce(em, substring(coalesce(l.message, '') from '(?m)^Email:\s*(\S+)')), null, org);
  update public.hq_contacts set business_id = coalesce(business_id, org), updated_at = now() where id = cid;

  insert into public.subscriptions (client_id, organization_id, plan, amount_cents, currency, billing_interval, status, started_on, renews_on)
  values (null, org, pl, amount_cents_, currency_, interval_, 'active', public.owner_desk_today(), renews_on_)
  returning id into sid;

  update public.crm_lead_details set stage = 'won', contact_id = cid, business_id = org, subscription_id = sid, won_at = now(),
    next_action = null, next_action_at = null, updated_at = now(), updated_by = auth.uid()
  where lead_id = lead_id_;
  if d.stage is distinct from 'won' then
    insert into public.crm_lead_activities (lead_id, activity_type, body) values (lead_id_, 'stage_changed', 'Stage changed from ' || d.stage || ' to won');
  end if;
  insert into public.crm_lead_activities (lead_id, activity_type, body)
  values (lead_id_, 'won', 'Won: ' || pl || ' for ' || bz || '. The subscription started and renews on ' || to_char(renews_on_, 'FMDD Mon YYYY') || '.');
  return jsonb_build_object('subscription_id', sid, 'business_id', org, 'contact_id', cid);
end $$;

-- What each won lead became, for the CRM screen.
create or replace function public.crm_lead_wins() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null or not (public.is_admin() or public.has_permission('consultations.manage')) then
    raise exception 'You do not have permission to manage CRM leads.' using errcode = '42501';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('lead_id', d.lead_id, 'subscription_id', s.id, 'plan', s.plan, 'status', s.status,
      'amount_cents', s.amount_cents, 'currency', s.currency, 'interval', s.billing_interval, 'renews_on', s.renews_on,
      'business', o.name, 'won_at', d.won_at)), '[]'::jsonb)
    from public.crm_lead_details d join public.subscriptions s on s.id = d.subscription_id
    left join public.organizations o on o.id = d.business_id);
end $$;

-- ---------- 3. subscriptions ----------
-- Overdue: an invoice of this plan is unpaid past its date, or the renewal date passed and no invoice was made.
create or replace function public.hq_sub_state(s public.subscriptions) returns text
language sql stable security definer set search_path to '' as $$
  select case
    when s.status = 'paused' then 'paused'
    when s.status = 'cancelled' then 'stopped'
    when exists (select 1 from public.invoices i where i.subscription_id = s.id and i.status = 'due' and i.due_on < public.owner_desk_today()) then 'overdue'
    when s.renews_on is not null and s.renews_on < public.owner_desk_today() then 'overdue'
    when s.renews_on is not null and s.renews_on <= public.owner_desk_today() + 7 then 'due'
    else 'active' end;
$$;

create or replace function public.sx_subs() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
begin
  perform public.sx_need('subs.view', 'subs.manage');
  return jsonb_build_object('manage', public.has_permission('subs.manage'), 'owner', public.is_admin(),
    'subs', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'plan', s.plan, 'status', s.status, 'state', public.hq_sub_state(s),
               'amount_cents', s.amount_cents, 'currency', s.currency, 'interval', s.billing_interval, 'started_on', s.started_on, 'renews_on', s.renews_on,
               'client', coalesce(nullif(p.name, ''), p.email), 'business', o.name, 'project', s.project_id,
               'owed', (select coalesce(sum(i.amount_cents - i.paid_cents), 0) from public.invoices i where i.subscription_id = s.id and i.status = 'due'))
             order by s.renews_on nulls last, s.id desc), '[]'::jsonb)
             from public.subscriptions s left join public.profiles p on p.id = s.client_id left join public.organizations o on o.id = s.organization_id),
    'clients', case when public.has_permission('subs.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name, ''), p.email))
               order by lower(coalesce(nullif(p.name, ''), p.email))), '[]'::jsonb) from public.profiles p where p.role = 'client') else '[]'::jsonb end,
    'businesses', case when public.has_permission('subs.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name) order by lower(o.name)), '[]'::jsonb)
               from public.organizations o) else '[]'::jsonb end);
end $$;

-- A subscription now belongs to a portal account, a business, or both.
drop function if exists public.sx_add_sub(uuid, text, integer, text, text, date);
create or replace function public.sx_add_sub(client_ uuid, plan_ text, amount_cents_ integer, currency_ text, interval_ text, renews_on_ date,
  business_ bigint default null) returns bigint
language plpgsql security definer set search_path to '' as $$
declare r bigint; pl text := btrim(coalesce(plan_, ''));
begin
  perform public.sx_need('subs.manage', 'subs.manage');
  if client_ is null and business_ is null then raise exception 'Pick a client or a business.'; end if;
  if client_ is not null and not exists (select 1 from public.profiles where id = client_ and role = 'client') then raise exception 'Pick a client.'; end if;
  if business_ is not null and not exists (select 1 from public.organizations where id = business_) then raise exception 'Pick a business.'; end if;
  if char_length(pl) < 2 or char_length(pl) > 120 then raise exception 'Write the plan or gig, 2 to 120 letters.'; end if;
  if amount_cents_ is null or amount_cents_ < 0 or amount_cents_ > 100000000 then raise exception 'Write the amount.'; end if;
  if coalesce(currency_, '') !~ '^[A-Z]{3}$' then raise exception 'Pick a currency.'; end if;
  if interval_ not in ('month', 'year') then raise exception 'Pick monthly or yearly.'; end if;
  insert into public.subscriptions (client_id, organization_id, plan, amount_cents, currency, billing_interval, status, started_on, renews_on)
  values (client_, business_, pl, amount_cents_, currency_, interval_, 'active', public.owner_desk_today(), renews_on_) returning id into r;
  return r;
end $$;

-- Pause, resume or stop a plan: the owner only, as before.
create or replace function public.sx_sub_set_status(sub_ bigint, status_ text) returns void
language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner pauses, resumes or stops a subscription.' using errcode = '42501'; end if;
  if status_ not in ('active', 'paused', 'cancelled') then raise exception 'Pick active, paused or stopped.'; end if;
  update public.subscriptions set status = status_ where id = sub_;
  if not found then raise exception 'Subscription not found.'; end if;
end $$;

-- Daily reminders to the team, once per plan and date: three days before renewal, and once when it becomes overdue.
-- They go to the client's account manager, or to the owner when there is none. Clients get nothing from this.
create table if not exists public.hq_sub_reminders (
  subscription_id bigint not null references public.subscriptions(id) on delete cascade,
  kind text not null check (kind in ('renews_soon', 'overdue')),
  for_date date not null,
  sent_at timestamptz not null default now(),
  primary key (subscription_id, kind, for_date)
);
alter table public.hq_sub_reminders enable row level security;
revoke all on public.hq_sub_reminders from anon, authenticated;

create or replace function public.subs_remind_run() returns integer
language plpgsql security definer set search_path to '' as $$
declare s public.subscriptions; st text; k text; fd date; who text; n integer := 0; today date := public.owner_desk_today(); m uuid;
begin
  for s in select * from public.subscriptions where status = 'active' loop
    st := public.hq_sub_state(s); k := null;
    if s.renews_on = today + 3 then k := 'renews_soon'; fd := s.renews_on;
    elsif st = 'overdue' then
      k := 'overdue';
      fd := coalesce((select min(i.due_on) from public.invoices i where i.subscription_id = s.id and i.status = 'due' and i.due_on < today), s.renews_on);
    end if;
    continue when k is null;
    insert into public.hq_sub_reminders (subscription_id, kind, for_date) values (s.id, k, fd) on conflict do nothing;
    continue when not found;
    who := coalesce((select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = s.client_id),
                    (select o.name from public.organizations o where o.id = s.organization_id), 'A client');
    for m in
      select manager_id from public.client_account_managers where client_id = s.client_id and s.client_id is not null
      union
      select p.id from public.profiles p where p.role = 'admin'
        and not exists (select 1 from public.client_account_managers c where c.client_id = s.client_id and s.client_id is not null)
    loop
      perform public.nc_notify(m,
        case when k = 'renews_soon' then 'Renews in 3 days: ' || s.plan else 'Overdue: ' || s.plan end,
        who || ' · ' || s.currency || ' ' || to_char(s.amount_cents / 100.0, 'FM999,999,990.00') ||
          case when k = 'renews_soon' then ' · renews ' || to_char(s.renews_on, 'FMDD Mon') || '. Bill it or follow up from Subscriptions.'
               else ' · due since ' || to_char(fd, 'FMDD Mon') || '. Follow up with the client from Subscriptions.' end,
        'Subscriptions', 'sx:subs', case when k = 'overdue' then 'high' else 'normal' end);
    end loop;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.subs_remind_run() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'subs-remind';
    perform cron.schedule('subs-remind', '15 7 * * *', 'select public.subs_remind_run()');
  end if;
end $$;

-- ---------- who may call what ----------
revoke all on function public.sx_contacts(), public.sx_contact_save(bigint, text, text, text, bigint, text),
  public.crm_lead_win(bigint, text, text, integer, text, text, date, text), public.crm_lead_wins(),
  public.sx_subs(), public.sx_add_sub(uuid, text, integer, text, text, date, bigint), public.sx_sub_set_status(bigint, text),
  public.hq_sub_state(public.subscriptions) from public, anon;
grant execute on function public.sx_contacts(), public.sx_contact_save(bigint, text, text, text, bigint, text),
  public.crm_lead_win(bigint, text, text, integer, text, text, date, text), public.crm_lead_wins(),
  public.sx_subs(), public.sx_add_sub(uuid, text, integer, text, text, date, bigint), public.sx_sub_set_status(bigint, text) to authenticated;
