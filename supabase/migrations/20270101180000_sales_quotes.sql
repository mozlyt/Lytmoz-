-- Sales quotes with a client link (1 Jan 2027, the owner chose "Client link").
-- Staff make a quote in Sales (or from a CRM lead): lines from the gig menu or typed, a discount, a valid-until date.
-- Sending gives a private link (lytmoz.com/quote/?t=...). HQ sends nothing itself: staff share the link, for example on
-- WhatsApp. The client opens it and taps Accept (with their name) or Decline.
-- A discount above 10% waits for the owner's OK in Approvals before the link works.
-- Accepting starts a subscription for each monthly or yearly line and marks the lead won. One-off lines (a setup fee, a
-- custom build) wait for an invoice, made by the owner as today once a project is linked. No money moves here.

create table if not exists public.hq_quotes (
  id bigint generated always as identity primary key,
  number text unique,
  lead_id bigint references public.leads(id) on delete set null,
  contact_id bigint references public.hq_contacts(id) on delete set null,
  business_id bigint references public.organizations(id) on delete set null,
  business_name text not null check (char_length(btrim(business_name)) between 2 and 160),
  person text check (person is null or char_length(person) <= 120),
  phone text check (phone is null or char_length(phone) <= 40),
  email text check (email is null or char_length(email) <= 254),
  title text not null check (char_length(btrim(title)) between 2 and 160),
  currency text not null default 'GHS' check (currency in ('GHS', 'USD', 'NGN')),
  lines jsonb not null default '[]'::jsonb,
  discount_pct numeric(5,2) not null default 0 check (discount_pct >= 0 and discount_pct <= 100),
  subtotal_cents bigint not null default 0,
  total_cents bigint not null default 0,
  valid_until date not null,
  note text check (note is null or char_length(note) <= 1500),
  status text not null default 'draft' check (status in ('draft', 'awaiting_ok', 'sent', 'accepted', 'declined', 'withdrawn')),
  token text unique,
  approval_id bigint,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sent_at timestamptz,
  answered_at timestamptz,
  answered_name text check (answered_name is null or char_length(answered_name) <= 120),
  answered_by uuid references public.profiles(id) on delete set null,
  decline_reason text check (decline_reason is null or char_length(decline_reason) <= 500),
  subscription_ids bigint[] not null default '{}'
);
create index if not exists hq_quotes_lead on public.hq_quotes (lead_id);
create table if not exists public.hq_quote_events (
  id bigint generated always as identity primary key,
  quote_id bigint not null references public.hq_quotes(id) on delete cascade,
  kind text not null,
  body text not null,
  by_profile uuid,
  at timestamptz not null default now()
);
create index if not exists hq_quote_events_q on public.hq_quote_events (quote_id);
alter table public.hq_quotes enable row level security;
alter table public.hq_quote_events enable row level security;
revoke all on public.hq_quotes, public.hq_quote_events from anon, authenticated;

-- The discount above which the owner's OK is needed (the owner can ask to change it).
create or replace function public.hq_quote_ok_limit() returns numeric language sql immutable set search_path to '' as $$ select 10::numeric $$;

create or replace function public.sq_can() returns boolean language sql stable security definer set search_path to '' as $$
  select auth.uid() is not null and (public.is_admin() or (public.is_staff() and (public.has_permission('consultations.manage') or public.has_permission('subs.manage'))));
$$;

-- 'sent' past its date reads as 'expired'.
create or replace function public.hq_quote_state(q public.hq_quotes) returns text language sql stable set search_path to '' as $$
  select case when q.status = 'sent' and q.valid_until < public.owner_desk_today() then 'expired' else q.status end;
$$;

create or replace function public.hq_quote_event(q_ bigint, kind_ text, body_ text) returns void
language sql security definer set search_path to '' as $$
  insert into public.hq_quote_events (quote_id, kind, body, by_profile) values (q_, kind_, left(body_, 500), auth.uid());
$$;

create or replace function public.hq_quote_json(q public.hq_quotes, full_ boolean) returns jsonb
language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('id', q.id, 'number', q.number, 'business', q.business_name, 'person', q.person, 'title', q.title,
    'currency', q.currency, 'lines', q.lines, 'discount_pct', q.discount_pct, 'subtotal_cents', q.subtotal_cents, 'total_cents', q.total_cents,
    'valid_until', q.valid_until, 'note', q.note, 'state', public.hq_quote_state(q), 'answered_at', q.answered_at, 'answered_name', q.answered_name,
    'decline_reason', q.decline_reason)
  || case when full_ then jsonb_build_object('lead_id', q.lead_id, 'phone', q.phone, 'email', q.email, 'token', q.token, 'sent_at', q.sent_at,
    'created_at', q.created_at, 'created_by', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = q.created_by),
    'plans', cardinality(q.subscription_ids),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('kind', e.kind, 'body', e.body, 'at', e.at,
        'by', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = e.by_profile)) order by e.id desc), '[]'::jsonb)
      from public.hq_quote_events e where e.quote_id = q.id)) else '{}'::jsonb end;
$$;

create or replace function public.sq_list() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.sq_can() then raise exception 'Quotes need CRM or Subscriptions. The owner gives them in Position apps.' using errcode = '42501'; end if;
  return jsonb_build_object('owner', public.is_admin(), 'limit', public.hq_quote_ok_limit(),
    'can_accept', public.is_admin() or public.has_permission('subs.manage'),
    'quotes', (select coalesce(jsonb_agg(public.hq_quote_json(q, true) order by q.id desc), '[]'::jsonb) from (select * from public.hq_quotes order by id desc limit 500) q));
end $$;

-- Save a draft (new or changed). Totals are worked out here, never taken from the screen.
create or replace function public.sq_save(id_ bigint, lead_id_ bigint, business_ text, person_ text, phone_ text, email_ text, title_ text,
  currency_ text, lines_ jsonb, discount_pct_ numeric, valid_until_ date, note_ text) returns bigint
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes; l jsonb; sub bigint := 0; n int; clean jsonb := '[]'::jsonb; nm text; k text; qty int; pr bigint; rid bigint;
  em text := lower(nullif(btrim(coalesce(email_, '')), '')); today date := public.owner_desk_today();
begin
  if not public.sq_can() then raise exception 'Quotes need CRM or Subscriptions. The owner gives them in Position apps.' using errcode = '42501'; end if;
  if id_ is not null then
    select * into q from public.hq_quotes where id = id_ for update;
    if not found then raise exception 'Quote not found.'; end if;
    if q.status <> 'draft' then raise exception 'Only a draft can be changed. Make a copy to change a sent quote.'; end if;
  end if;
  if lead_id_ is not null and not exists (select 1 from public.leads where id = lead_id_) then raise exception 'Lead not found.'; end if;
  if char_length(btrim(coalesce(business_, ''))) not between 2 and 160 then raise exception 'Write the business or client name.'; end if;
  if char_length(btrim(coalesce(title_, ''))) not between 2 and 160 then raise exception 'Give the quote a title.'; end if;
  if currency_ not in ('GHS', 'USD', 'NGN') then raise exception 'Pick a currency.'; end if;
  if em is not null and em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Check the email address.'; end if;
  if char_length(coalesce(person_, '')) > 120 or char_length(coalesce(phone_, '')) > 40 then raise exception 'Check the name and phone.'; end if;
  if discount_pct_ is null or discount_pct_ < 0 or discount_pct_ > 100 then raise exception 'The discount is 0 to 100 percent.'; end if;
  if valid_until_ is null or valid_until_ < today or valid_until_ > today + 90 then raise exception 'The quote can be valid from today up to 90 days.'; end if;
  if char_length(coalesce(note_, '')) > 1500 then raise exception 'The note is too long.'; end if;
  if jsonb_typeof(lines_) is distinct from 'array' then raise exception 'Add at least one line.'; end if;
  n := jsonb_array_length(lines_);
  if n < 1 or n > 30 then raise exception 'A quote has 1 to 30 lines.'; end if;
  for l in select * from jsonb_array_elements(lines_) loop
    nm := btrim(coalesce(l->>'name', '')); k := l->>'kind';
    begin qty := (l->>'qty')::int; pr := (l->>'price_cents')::bigint; exception when others then raise exception 'Check the amounts on each line.'; end;
    if char_length(nm) not between 2 and 120 then raise exception 'Each line needs a name (2 to 120 letters).'; end if;
    if k is null or k not in ('once', 'month', 'year') then raise exception 'Each line is one-off, monthly or yearly.'; end if;
    if qty is null or qty < 1 or qty > 1000 then raise exception 'Quantity is 1 to 1000.'; end if;
    if pr is null or pr < 0 or pr > 100000000 then raise exception 'Check the price on each line.'; end if;
    clean := clean || jsonb_build_object('name', nm, 'kind', k, 'qty', qty, 'price_cents', pr, 'gig', nullif(left(coalesce(l->>'gig', ''), 60), ''));
    sub := sub + qty * pr;
  end loop;
  if id_ is null then
    insert into public.hq_quotes (lead_id, business_name, person, phone, email, title, currency, lines, discount_pct, subtotal_cents, total_cents, valid_until, note, created_by)
    values (lead_id_, btrim(business_), nullif(btrim(coalesce(person_, '')), ''), nullif(btrim(coalesce(phone_, '')), ''), em, btrim(title_), currency_, clean,
            round(discount_pct_, 2), sub, round(sub * (1 - round(discount_pct_, 2) / 100)), valid_until_, nullif(btrim(coalesce(note_, '')), ''), auth.uid())
    returning id into rid;
    update public.hq_quotes set number = 'Q-' || to_char(today, 'YYYY') || '-' || lpad(rid::text, 4, '0') where id = rid;
    perform public.hq_quote_event(rid, 'created', 'Draft made.');
  else
    update public.hq_quotes set lead_id = lead_id_, business_name = btrim(business_), person = nullif(btrim(coalesce(person_, '')), ''),
      phone = nullif(btrim(coalesce(phone_, '')), ''), email = em, title = btrim(title_), currency = currency_, lines = clean,
      discount_pct = round(discount_pct_, 2), subtotal_cents = sub, total_cents = round(sub * (1 - round(discount_pct_, 2) / 100)),
      valid_until = valid_until_, note = nullif(btrim(coalesce(note_, '')), ''), updated_at = now()
    where id = id_ returning id into rid;
    perform public.hq_quote_event(rid, 'changed', 'Draft changed.');
  end if;
  return rid;
end $$;

-- The quote link starts working. A lead moves to Proposal sent.
create or replace function public.hq_quote_open(q_ bigint) returns void
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes;
begin
  update public.hq_quotes set status = 'sent', sent_at = now(), updated_at = now(),
    token = coalesce(token, replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  where id = q_ returning * into q;
  if q.lead_id is not null then
    update public.crm_lead_details set stage = 'proposal_sent', updated_at = now()
    where lead_id = q.lead_id and stage in ('new_prospect', 'contacted', 'engaged', 'qualified', 'proposal_requested', 'nurture');
    if found then insert into public.crm_lead_activities (lead_id, activity_type, body) values (q.lead_id, 'stage_changed', 'Quote ' || q.number || ' sent, so the stage is now proposal_sent'); end if;
  end if;
end $$;

create or replace function public.sq_send(id_ bigint) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes; aid bigint;
begin
  if not public.sq_can() then raise exception 'Quotes need CRM or Subscriptions. The owner gives them in Position apps.' using errcode = '42501'; end if;
  select * into q from public.hq_quotes where id = id_ for update;
  if not found then raise exception 'Quote not found.'; end if;
  if q.status <> 'draft' then raise exception 'This quote was already sent.'; end if;
  if q.valid_until < public.owner_desk_today() then raise exception 'The valid-until date has passed. Change it first.'; end if;
  if q.discount_pct > public.hq_quote_ok_limit() and not public.is_admin() then
    insert into public.gov_approvals (kind, title, subject, requested_by)
    values ('quote_discount', left('Quote ' || q.number || ' for ' || q.business_name || ': ' || trim(trailing '.' from trim(trailing '0' from q.discount_pct::text)) || '% off', 200),
      jsonb_build_object('quote_id', q.id, 'amount_cents', q.total_cents, 'currency', q.currency,
        'details', 'A discount of ' || trim(trailing '.' from trim(trailing '0' from q.discount_pct::text)) || '% is above the ' || public.hq_quote_ok_limit() || '% limit. The link works once you approve.'), auth.uid())
    returning id into aid;
    insert into public.gov_approval_steps (approval_id, step_no, rule) values (aid, 1, 'owner');
    update public.hq_quotes set status = 'awaiting_ok', approval_id = aid, updated_at = now() where id = q.id;
    perform public.hq_quote_event(q.id, 'asked_ok', 'Discount above ' || public.hq_quote_ok_limit() || '%: waiting for the owner''s OK in Approvals.');
    perform public.nc_notify(p.id, 'Quote discount to approve', q.number || ' for ' || q.business_name || ' has ' || trim(trailing '.' from trim(trailing '0' from q.discount_pct::text)) || '% off.', 'Sales', 'av', 'normal')
      from public.profiles p where p.role = 'admin';
    return jsonb_build_object('state', 'awaiting_ok');
  end if;
  perform public.hq_quote_open(q.id);
  perform public.hq_quote_event(q.id, 'sent', 'Link made. Share it with the client.');
  return jsonb_build_object('state', 'sent', 'token', (select token from public.hq_quotes where id = q.id));
end $$;

-- The owner's decision in Approvals opens the link, or puts the quote back to draft.
create or replace function public.hq_quote_approval_sync() returns trigger
language plpgsql security definer set search_path to '' as $$
declare qid bigint := (new.subject->>'quote_id')::bigint; q public.hq_quotes;
begin
  if new.kind <> 'quote_discount' or new.status is not distinct from old.status or qid is null then return new; end if;
  select * into q from public.hq_quotes where id = qid and status = 'awaiting_ok' and approval_id = new.id;
  if not found then return new; end if;
  if new.status = 'approved' then
    perform public.hq_quote_open(q.id);
    perform public.hq_quote_event(q.id, 'approved', 'The owner approved the discount. The link works now.');
    perform public.nc_notify(q.created_by, 'Quote approved: ' || q.number, 'The link for ' || q.business_name || ' works now. Share it from Sales > Quotes.', 'Sales', 'sl:quotes', 'normal');
  elsif new.status in ('rejected', 'cancelled') then
    update public.hq_quotes set status = 'draft', updated_at = now() where id = q.id;
    perform public.hq_quote_event(q.id, 'not_approved', 'The discount was not approved. The quote is a draft again.');
    perform public.nc_notify(q.created_by, 'Quote discount not approved: ' || q.number, 'Change the discount and send it again.', 'Sales', 'sl:quotes', 'normal');
  end if;
  return new;
end $$;
drop trigger if exists hq_quote_approval_sync on public.gov_approvals;
create trigger hq_quote_approval_sync after update of status on public.gov_approvals for each row execute function public.hq_quote_approval_sync();

-- Accepting: a subscription for each monthly or yearly line, the business and contact, and the lead marked won.
create or replace function public.hq_quote_accept(q_ bigint, name_ text, staff_ uuid) returns void
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes; org bigint; cid bigint; l jsonb; sid bigint; subs bigint[] := '{}'; today date := public.owner_desk_today(); amt bigint; once_ bigint := 0;
begin
  select * into q from public.hq_quotes where id = q_ for update;
  select id into org from public.organizations where lower(btrim(name)) = lower(btrim(q.business_name)) order by id limit 1;
  if org is null then insert into public.organizations (name) values (btrim(q.business_name)) returning id into org; end if;
  if q.lead_id is not null then
    cid := public.hq_contact_link('lead', q.lead_id::text, coalesce(q.person, q.business_name), q.phone, q.email, null, org);
  elsif q.phone is not null or q.email is not null then
    select id into cid from public.hq_contacts where (public.hq_phone_norm(q.phone) is not null and phone_norm = public.hq_phone_norm(q.phone)) or (q.email is not null and lower(email) = q.email) limit 1;
    if cid is null then
      insert into public.hq_contacts (name, phone, phone_norm, email, business_id) values (coalesce(q.person, q.business_name), q.phone, public.hq_phone_norm(q.phone), q.email, org) returning id into cid;
    end if;
  end if;
  if cid is not null then update public.hq_contacts set business_id = coalesce(business_id, org), updated_at = now() where id = cid; end if;
  for l in select * from jsonb_array_elements(q.lines) loop
    amt := round((l->>'qty')::bigint * (l->>'price_cents')::bigint * (1 - q.discount_pct / 100));
    if l->>'kind' in ('month', 'year') then
      insert into public.subscriptions (client_id, organization_id, plan, amount_cents, currency, billing_interval, status, started_on, renews_on)
      values (null, org, left(l->>'name' || case when (l->>'qty')::int > 1 then ' x' || (l->>'qty') else '' end, 120), amt, q.currency, l->>'kind', 'active', today,
              (today + case when l->>'kind' = 'year' then interval '1 year' else interval '1 month' end)::date)
      returning id into sid;
      subs := subs || sid;
    else once_ := once_ + amt; end if;
  end loop;
  update public.hq_quotes set status = 'accepted', answered_at = now(), answered_name = left(btrim(name_), 120), answered_by = staff_,
    business_id = org, contact_id = cid, subscription_ids = subs, updated_at = now() where id = q.id;
  perform public.hq_quote_event(q.id, 'accepted', case when staff_ is null then 'Accepted by ' || btrim(name_) || ' on the quote link.' else 'Marked accepted: ' || btrim(name_) || '.' end
    || case when cardinality(subs) > 0 then ' ' || cardinality(subs) || ' subscription' || case when cardinality(subs) = 1 then '' else 's' end || ' started.' else '' end
    || case when once_ > 0 then ' One-off lines to invoice: ' || q.currency || ' ' || to_char(once_ / 100.0, 'FM999,999,990.00') || '.' else '' end);
  if q.lead_id is not null then
    update public.crm_lead_details set stage = 'won', contact_id = coalesce(contact_id, cid), business_id = coalesce(business_id, org),
      subscription_id = coalesce(subscription_id, subs[1]), won_at = coalesce(won_at, now()), next_action = null, next_action_at = null, updated_at = now()
    where lead_id = q.lead_id;
    insert into public.crm_lead_activities (lead_id, activity_type, body) values (q.lead_id, 'won', 'Won: quote ' || q.number || ' accepted by ' || btrim(name_) || '.');
  end if;
  perform public.nc_notify(r, 'Quote accepted: ' || q.number, q.business_name || ' accepted ' || q.title || ' (' || q.currency || ' ' || to_char(q.total_cents / 100.0, 'FM999,999,990.00') || ').'
      || case when once_ > 0 then ' One-off lines wait for an invoice.' else '' end, 'Sales', 'sl:quotes', 'high')
    from (select q.created_by r union select p.id from public.profiles p where p.role = 'admin') x where r is not null and r is distinct from staff_;
end $$;
revoke all on function public.hq_quote_accept(bigint, text, uuid), public.hq_quote_open(bigint), public.hq_quote_event(bigint, text, text),
  public.hq_quote_json(public.hq_quotes, boolean), public.hq_quote_approval_sync() from public, anon, authenticated;

-- Staff answers: the client said yes or no another way, or the link is taken back.
create or replace function public.sq_mark(id_ bigint, what_ text, note_ text) returns void
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes; st text; t text := btrim(coalesce(note_, ''));
begin
  if not public.sq_can() then raise exception 'Quotes need CRM or Subscriptions. The owner gives them in Position apps.' using errcode = '42501'; end if;
  select * into q from public.hq_quotes where id = id_ for update;
  if not found then raise exception 'Quote not found.'; end if;
  st := public.hq_quote_state(q);
  if what_ = 'accepted' then
    if not (public.is_admin() or public.has_permission('subs.manage')) then raise exception 'Marking a quote accepted starts subscriptions, so it needs Subscriptions Manage.' using errcode = '42501'; end if;
    if st <> 'sent' then raise exception 'Only a sent quote that has not expired can be accepted.'; end if;
    if char_length(t) < 3 then raise exception 'Write who accepted and how, for example "Yaw, on WhatsApp".'; end if;
    perform public.hq_quote_accept(q.id, t, auth.uid());
  elsif what_ = 'declined' then
    if st not in ('sent', 'expired') then raise exception 'Only a sent quote can be marked declined.'; end if;
    update public.hq_quotes set status = 'declined', answered_at = now(), answered_by = auth.uid(), decline_reason = nullif(left(t, 500), ''), updated_at = now() where id = q.id;
    perform public.hq_quote_event(q.id, 'declined', 'Marked declined' || coalesce(': ' || nullif(t, ''), '') || '.');
  elsif what_ = 'withdrawn' then
    if st not in ('sent', 'expired', 'awaiting_ok') then raise exception 'Only a sent quote can be taken back.'; end if;
    update public.hq_quotes set status = 'withdrawn', updated_at = now() where id = q.id;
    update public.gov_approvals set status = 'cancelled', closed_at = now() where id = q.approval_id and status = 'pending';
    perform public.hq_quote_event(q.id, 'withdrawn', 'Taken back. The link no longer works.');
  else raise exception 'Unknown action.'; end if;
end $$;

create or replace function public.sq_copy(id_ bigint) returns bigint
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes;
begin
  if not public.sq_can() then raise exception 'Quotes need CRM or Subscriptions. The owner gives them in Position apps.' using errcode = '42501'; end if;
  select * into q from public.hq_quotes where id = id_;
  if not found then raise exception 'Quote not found.'; end if;
  return public.sq_save(null, q.lead_id, q.business_name, q.person, q.phone, q.email, q.title, q.currency, q.lines, q.discount_pct,
    greatest(q.valid_until, public.owner_desk_today() + 14), q.note);
end $$;

-- ---------- the client's link (no sign-in) ----------
create or replace function public.sq_public(token_ text) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare q public.hq_quotes;
begin
  if token_ is null or token_ !~ '^[0-9a-f]{64}$' then return null; end if;
  select * into q from public.hq_quotes where token = token_ and status in ('sent', 'accepted', 'declined', 'withdrawn');
  if not found then return null; end if;
  return public.hq_quote_json(q, false);
end $$;

create or replace function public.sq_public_answer(token_ text, accept_ boolean, name_ text, reason_ text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare q public.hq_quotes; nm text := btrim(coalesce(name_, ''));
begin
  if token_ is null or token_ !~ '^[0-9a-f]{64}$' then raise exception 'This link is not complete.'; end if;
  select * into q from public.hq_quotes where token = token_ for update;
  if not found or q.status not in ('sent', 'accepted', 'declined', 'withdrawn') then raise exception 'This link is not valid.'; end if;
  if public.hq_quote_state(q) <> 'sent' then return public.hq_quote_json(q, false); end if;
  if accept_ then
    if char_length(nm) not between 2 and 120 then raise exception 'Write your full name to accept.'; end if;
    perform public.hq_quote_accept(q.id, nm, null);
  else
    update public.hq_quotes set status = 'declined', answered_at = now(), answered_name = nullif(left(nm, 120), ''),
      decline_reason = nullif(left(btrim(coalesce(reason_, '')), 500), ''), updated_at = now() where id = q.id;
    perform public.hq_quote_event(q.id, 'declined', 'Declined on the quote link' || coalesce(': ' || nullif(left(btrim(coalesce(reason_, '')), 200), ''), '') || '.');
    perform public.nc_notify(r, 'Quote declined: ' || q.number, q.business_name || ' declined ' || q.title || '.', 'Sales', 'sl:quotes', 'normal')
      from (select q.created_by r union select p.id from public.profiles p where p.role = 'admin') x where r is not null;
  end if;
  return public.hq_quote_json((select x from public.hq_quotes x where x.id = q.id), false);
end $$;

revoke all on function public.sq_can(), public.sq_list(), public.sq_save(bigint, bigint, text, text, text, text, text, text, jsonb, numeric, date, text),
  public.sq_send(bigint), public.sq_mark(bigint, text, text), public.sq_copy(bigint), public.sq_public(text), public.sq_public_answer(text, boolean, text, text),
  public.hq_quote_state(public.hq_quotes), public.hq_quote_ok_limit() from public;
grant execute on function public.sq_list(), public.sq_save(bigint, bigint, text, text, text, text, text, text, jsonb, numeric, date, text),
  public.sq_send(bigint), public.sq_mark(bigint, text, text), public.sq_copy(bigint) to authenticated;
grant execute on function public.sq_public(text), public.sq_public_answer(text, boolean, text, text) to anon, authenticated;
