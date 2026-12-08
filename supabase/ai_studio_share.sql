-- AI Studio stage 2: send a prototype to a client before they pay.
-- The owner (or anyone with ai.generate) creates a private link with a price. The client opens
-- lytmoz.com/preview.html?t=..., sees the live draft and presses "I want this" or "Change something".
-- "I want this" on a prototype linked to a client project creates the 50% deposit invoice, which the client
-- pays in the client portal through the existing Paystack flow. Prospects without an account are shown in HQ
-- so the owner can create their account, link the project and send the deposit.

alter table public.ai_builds
  add column if not exists share_token text unique,
  add column if not exists share_enabled boolean not null default false,
  add column if not exists share_expires timestamptz,
  add column if not exists price_cents integer check (price_cents is null or price_cents > 0),
  add column if not exists currency text not null default 'GHS' check (currency in ('GHS', 'USD', 'NGN')),
  add column if not exists deposit_pct integer not null default 50 check (deposit_pct between 1 and 100),
  add column if not exists client_response text check (client_response in ('accepted', 'changes')),
  add column if not exists response_name text,
  add column if not exists response_contact text,
  add column if not exists response_note text,
  add column if not exists responded_at timestamptz,
  add column if not exists response_count integer not null default 0,
  add column if not exists deposit_invoice_id bigint references public.invoices(id) on delete set null;

-- Turn a link on (new token each time it is re-enabled after being switched off) ---------
create or replace function public.ai_build_share(build_ bigint, price_cents_ integer, currency_ text default 'GHS', days_ integer default 14)
returns text language plpgsql security definer set search_path = '' as $$
declare b public.ai_builds; tok text;
begin
  if not (public.is_admin() or public.has_permission('ai.generate')) then raise exception 'You cannot share prototypes'; end if;
  select * into b from public.ai_builds where id = build_ for update;
  if not found then raise exception 'Prototype not found'; end if;
  if b.status not in ('ready', 'approved') then raise exception 'Only a finished prototype can be sent'; end if;
  if price_cents_ is null or price_cents_ <= 0 then raise exception 'Enter the full price'; end if;
  if days_ is null or days_ < 1 or days_ > 90 then raise exception 'A link can last 1 to 90 days'; end if;
  tok := coalesce(case when b.share_enabled then b.share_token end, encode(extensions.gen_random_bytes(24), 'hex'));
  update public.ai_builds set share_token = tok, share_enabled = true, share_expires = now() + make_interval(days => days_),
    price_cents = price_cents_, currency = coalesce(currency_, 'GHS'), updated_at = now() where id = build_;
  return tok;
end $$;

create or replace function public.ai_build_unshare(build_ bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_admin() or public.has_permission('ai.generate')) then raise exception 'You cannot change sharing'; end if;
  update public.ai_builds set share_enabled = false, updated_at = now() where id = build_;
end $$;

-- What a visitor with the link sees (signed-out allowed) ----------------------------------
create or replace function public.preview_get(token_ text)
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object('title', b.title, 'html', b.html, 'price_cents', b.price_cents, 'currency', b.currency,
    'deposit_pct', b.deposit_pct, 'response', b.client_response, 'expires', b.share_expires,
    'has_account', b.project_id is not null)
  from public.ai_builds b
  where length(coalesce(token_, '')) = 48 and b.share_token = token_ and b.share_enabled
    and b.share_expires > now() and b.status in ('ready', 'approved');
$$;

-- The client's answer (signed-out allowed) ------------------------------------------------
create or replace function public.preview_respond(token_ text, kind_ text, name_ text, contact_ text, note_ text default null)
returns json language plpgsql security definer set search_path = '' as $$
declare b public.ai_builds; inv bigint; n text := left(btrim(coalesce(name_, '')), 120); c text := left(btrim(coalesce(contact_, '')), 40);
  note text := left(btrim(coalesce(note_, '')), 3000);
begin
  if kind_ not in ('accepted', 'changes') then raise exception 'Choose an answer'; end if;
  if length(n) < 2 then raise exception 'Please give your name'; end if;
  if c !~ '^[+0-9][0-9 ()./-]{5,39}$' then raise exception 'Please give a WhatsApp number we can reach you on'; end if;
  if kind_ = 'changes' and length(note) < 3 then raise exception 'Tell us what to change'; end if;
  select * into b from public.ai_builds
  where length(coalesce(token_, '')) = 48 and share_token = token_ and share_enabled and share_expires > now() and status in ('ready', 'approved')
  for update;
  if not found then raise exception 'This link has expired. Please ask Lytmoz for a new one.'; end if;
  if b.client_response = 'accepted' then return json_build_object('ok', true, 'invoice', b.deposit_invoice_id is not null); end if;
  if b.response_count >= 20 or (b.responded_at is not null and b.responded_at > now() - interval '1 minute') then
    raise exception 'Thank you, we already have your message. Lytmoz will contact you.'; end if;

  if kind_ = 'accepted' and b.project_id is not null and b.price_cents is not null and b.deposit_invoice_id is null then
    insert into public.invoices (project_id, description, amount_cents, currency, status, due_on)
    values (b.project_id, left('Deposit (' || b.deposit_pct || '%) to start: ' || b.title, 200),
            ceil(b.price_cents * b.deposit_pct / 100.0)::int, b.currency, 'due', (now() + interval '7 days')::date)
    returning id into inv;
  end if;
  update public.ai_builds set client_response = kind_, response_name = n, response_contact = c,
    response_note = nullif(note, ''), responded_at = now(), response_count = response_count + 1,
    deposit_invoice_id = coalesce(inv, deposit_invoice_id), updated_at = now() where id = b.id;
  -- Shows up in HQ under Consultations so nobody misses it.
  insert into public.leads (name, whatsapp, message, status)
  values (n, c, left(case when kind_ = 'accepted' then 'ACCEPTED the prototype "' || b.title || '". Ready to pay the deposit.'
                  else 'Wants changes to the prototype "' || b.title || '": ' || note end, 2000), 'new');
  return json_build_object('ok', true, 'invoice', inv is not null);
end $$;

-- Link a prospect's prototype to their new client project and send the deposit ----------
create or replace function public.ai_build_invoice(build_ bigint, project_ bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare b public.ai_builds; p public.projects; inv bigint;
begin
  if not public.is_admin() then raise exception 'Only the owner sends invoices'; end if;
  select * into b from public.ai_builds where id = build_ for update;
  if not found then raise exception 'Prototype not found'; end if;
  if b.deposit_invoice_id is not null then raise exception 'The deposit invoice already exists'; end if;
  if b.price_cents is null then raise exception 'Set the price first (Send to the client)'; end if;
  select * into p from public.projects where id = project_;
  if not found then raise exception 'Choose the client project'; end if;
  insert into public.invoices (project_id, description, amount_cents, currency, status, due_on)
  values (p.id, left('Deposit (' || b.deposit_pct || '%) to start: ' || b.title, 200), ceil(b.price_cents * b.deposit_pct / 100.0)::int, b.currency, 'due', (now() + interval '7 days')::date)
  returning id into inv;
  update public.ai_builds set project_id = p.id, client_id = p.client_id, deposit_invoice_id = inv, updated_at = now() where id = build_;
  return inv;
end $$;

revoke all on function public.ai_build_share(bigint, integer, text, integer) from public, anon;
revoke all on function public.ai_build_unshare(bigint) from public, anon;
revoke all on function public.ai_build_invoice(bigint, bigint) from public, anon;
revoke all on function public.preview_get(text) from public;
revoke all on function public.preview_respond(text, text, text, text, text) from public;
grant execute on function public.ai_build_share(bigint, integer, text, integer) to authenticated;
grant execute on function public.ai_build_unshare(bigint) to authenticated;
grant execute on function public.ai_build_invoice(bigint, bigint) to authenticated;
grant execute on function public.preview_get(text) to anon, authenticated;
grant execute on function public.preview_respond(text, text, text, text, text) to anon, authenticated;
