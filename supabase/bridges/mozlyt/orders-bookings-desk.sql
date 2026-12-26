-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after door.sql, chat-ai.sql and
-- franchise-desk.sql, and only after Lytmoz's 20261227020000_mozlyt_orders_bookings.sql is live.
-- Orders and bookings desk, 26 Dec 2026 (owner's decision: MOZLYT keeps no staff of its own; its daily work is done
-- in Lytmoz HQ, and MOZLYT's own admin stays the owner's private back office).
--   1. Customer orders: when an order is placed, or its status changes, the database tells HQ at once (the same hook
--      as franchise requests), so HQ's Sales app has it straight away and the person who handles orders gets an alert.
--   2. Bookings, through the door: HQ's Appointments app sees each booking and whether it needs a person:
--        no_therapist   no therapist has accepted and no offer is waiting,
--        team_short     some therapists accepted but the team is not full and no offer is waiting,
--        confirm_payment the therapists finished and the payment has to be confirmed (booking marked done).
--      Therapists are still offered bookings automatically, exactly as before (dispatch_booking is unchanged).
--   3. What HQ staff may do with a booking: offer it again, add a therapist by phone number, confirm it with the
--      customer, mark it done with the amount paid (same sharing as MOZLYT's admin), or cancel it with a reason.
--   4. Bookings tell HQ when that "needs a person" state, or the booking's status, changes.
-- Additive: new lytmoz_* functions and two triggers; lytmoz_work_notify keeps its franchise behaviour. MOZLYT's own
-- admin page keeps working as before. Every action from HQ is recorded in lytmoz_actions.

begin;

-- ---------- what a booking needs from a person (null: nothing) ----------
create or replace function public.lytmoz_booking_needs(b public.bookings)
 returns text language sql stable security definer set search_path to 'public' as $$
  select case
    when b.status not in ('new', 'confirmed') or b.completed_at is not null then null
    when b.dispatch_status = 'finished' then 'confirm_payment'
    when b.dispatch_status = 'unassigned' then 'no_therapist'
    when b.dispatch_status = 'partial' then 'team_short'
    else null end;
$$;

-- ---------- 1 and 4. tell HQ at once ----------
create or replace function public.lytmoz_work_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text; part text;
begin
  part := case tg_table_name when 'marketing_requests' then 'marketing' when 'franchise_product_orders' then 'stock_orders'
    when 'orders' then 'orders' when 'bookings' then 'bookings' end;
  if part is null then return null; end if;
  if part = 'bookings' then
    -- only when the booking's status or what it needs from a person changes (the minute sweep is not news)
    if tg_op = 'UPDATE' and new.status is not distinct from old.status
       and public.lytmoz_booking_needs(new) is not distinct from public.lytmoz_booking_needs(old) then return null; end if;
    if tg_op = 'INSERT' and public.lytmoz_booking_needs(new) is null then return null; end if;
  else
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
    -- franchise work: only what HQ has to act on: a new request or stock order, and a quote the franchise accepted.
    -- customer orders: every new order and every change of status, so HQ's card follows the order.
    if not ((part = 'marketing' and new.status in ('new', 'accepted')) or (part = 'stock_orders' and new.status = 'pending') or part = 'orders') then return null; end if;
  end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', part, 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- an order or booking is never blocked by the notice
  end;
  return null;
end $function$;
drop trigger if exists orders_to_hq on public.orders;
create trigger orders_to_hq after insert or update of status on public.orders for each row execute function public.lytmoz_work_notify();
drop trigger if exists bookings_to_hq on public.bookings;
create trigger bookings_to_hq after insert or update of status, dispatch_status, completed_at on public.bookings for each row execute function public.lytmoz_work_notify();

-- ---------- 2. bookings through the door ----------
create or replace function public.lytmoz_booking_row(b public.bookings)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  with t as (select bt.*, coalesce(nullif(btrim(a.name), ''), 'Therapist') as nm, a.phone
               from public.booking_team bt left join public.provider_applications a on a.user_id = bt.provider_id where bt.booking_id = b.id)
  select jsonb_build_object('id', b.id, 'created_at', b.created_at, 'status', b.status, 'service', b.service,
    'title', coalesce(nullif(btrim(b.service), ''), 'Booking') || ' · ' || coalesce(nullif(btrim(b.customer_name), ''), 'customer'),
    'needs', case public.lytmoz_booking_needs(b) when 'no_therapist' then 'No therapist has accepted yet'
       when 'team_short' then 'The team is not full yet' when 'confirm_payment' then 'Therapists finished: confirm the payment' end,
    'needs_person', public.lytmoz_booking_needs(b) is not null,
    'when', coalesce(to_char(b.preferred_date, 'Dy DD Mon YYYY'), 'Date flexible') || ', ' || coalesce(nullif(b.time_slot, ''), 'any time'),
    'place', nullif(concat_ws(', ', nullif(btrim(b.area), ''), nullif(btrim(b.place), '')), ''),
    'customer_name', b.customer_name, 'customer_phone', b.customer_phone, 'notes', b.notes, 'guests', b.guests,
    'team', (select count(*) filter (where status = 'accepted') from t) || ' of ' || coalesce(b.providers_needed, 1) || ' confirmed'
      || coalesce(', ' || nullif((select count(*) from t where status = 'offered' and expires_at > now()), 0) || ' offered', ''),
    'therapists', (select string_agg(nm || ' (' || case when status = 'accepted' then case when finished_at is not null then 'finished' when started_at is not null then 'working'
        when arrived_at is not null then 'arrived' when travel_at is not null then 'on the way' else 'accepted' end
        when status = 'offered' and expires_at > now() then 'offered' when status in ('offered', 'expired') then 'did not answer' else status end || ')', ', ' order by offered_at) from t),
    'free_therapists', (select string_agg(x.nm, ', ') from (select coalesce(nullif(btrim(a.name), ''), 'Therapist') || coalesce(' ' || nullif(btrim(a.phone), ''), '') as nm
        from public.provider_applications a join public.provider_profiles pf on pf.user_id = a.user_id
       where a.status = 'approved' and pf.available and b.service = any(a.approved_services)
         and not exists (select 1 from public.booking_team bt where bt.booking_id = b.id and bt.provider_id = a.user_id and bt.status in ('offered', 'accepted'))
         and (b.country is null or a.country is null or upper(a.country) = upper(b.country))
       order by a.name limit 6) x),
    'price', coalesce(b.price, b.amount), 'amount', b.amount, 'dispatch', b.dispatch_status,
    'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) || coalesce(' (' || p.franchise_country || ')', '') from public.profiles p where p.id = b.franchise_id),
    'note', b.internal_note);
$$;

create or replace function public.lytmoz_bookings(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'confirmed', 'done', 'cancelled') then raise exception 'Unknown booking status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_booking_row(b) order by b.created_at desc, b.id desc)
    from (select * from public.bookings where p_status is null or status = p_status order by created_at desc, id desc limit 300) b), '[]'::jsonb);
end $$;

-- a short line in the booking's own note, so MOZLYT's admin also sees what HQ did
create or replace function public.lytmoz_booking_note(p_id bigint, p_actor jsonb, p_text text)
 returns void language sql volatile security definer set search_path to 'public' as $$
  update public.bookings set internal_note = left(concat_ws(E'\n', nullif(internal_note, ''),
      to_char(now() at time zone 'Africa/Accra', 'DD Mon HH24:MI') || ' · ' || left(coalesce(nullif(btrim(p_actor->>'name'), ''), 'Lytmoz HQ'), 60) || ' (Lytmoz HQ): ' || p_text), 4000)
   where id = p_id;
$$;

create or replace function public.lytmoz_booking_open(p_id bigint)
 returns public.bookings language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.bookings;
begin
  select * into b from public.bookings where id = p_id for update;
  if not found then raise exception 'Booking not found.'; end if;
  if b.status in ('done', 'cancelled') or b.completed_at is not null then raise exception 'This booking is already %.', b.status; end if;
  return b;
end $$;

-- offer it again: therapists who did not answer can be asked once more; anyone who said no is not asked again
create or replace function public.lytmoz_booking_retry(p_key text, p_actor jsonb, p_id bigint)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.bookings; n int;
begin
  perform public.lytmoz_open(p_key);
  b := public.lytmoz_booking_open(p_id);
  if b.dispatch_status = 'finished' then raise exception 'The therapists already finished. Mark it done instead.'; end if;
  update public.booking_team set status = 'expired' where booking_id = p_id and status = 'offered' and expires_at < now();
  delete from public.booking_team where booking_id = p_id and status = 'expired';
  get diagnostics n = row_count;
  update public.bookings set dispatch_status = 'pending' where id = p_id and dispatch_status in ('unassigned', 'partial');
  perform public.dispatch_booking(p_id);
  perform public.lytmoz_log(p_actor, 'booking.offered_again', 'bookings/' || p_id, jsonb_build_object('asked_again', n));
  perform public.lytmoz_booking_note(p_id, p_actor, 'offered it to therapists again');
  select * into b from public.bookings where id = p_id;
  return public.lytmoz_booking_row(b);
end $$;

-- add a therapist the staff member has reached (by the phone number they registered with)
create or replace function public.lytmoz_booking_add(p_key text, p_actor jsonb, p_id bigint, p_phone text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.bookings; d text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 9); who uuid; nm text; many int;
begin
  perform public.lytmoz_open(p_key);
  b := public.lytmoz_booking_open(p_id);
  if char_length(d) < 9 then raise exception 'Write the therapist''s phone number.'; end if;
  select count(*) into many from public.provider_applications a where a.status = 'approved' and right(regexp_replace(coalesce(a.phone, ''), '\D', '', 'g'), 9) = d;
  if many = 0 then raise exception 'No approved therapist has that phone number.'; end if;
  if many > 1 then raise exception 'More than one therapist has that number. Ask the owner to add them in MOZLYT.'; end if;
  select a.user_id, a.name into who, nm from public.provider_applications a
   where a.status = 'approved' and right(regexp_replace(coalesce(a.phone, ''), '\D', '', 'g'), 9) = d;
  if not exists (select 1 from public.provider_applications a where a.user_id = who and b.service = any(a.approved_services)) then
    raise exception '% is not approved for %.', coalesce(nm, 'This therapist'), b.service; end if;
  if exists (select 1 from public.booking_team where booking_id = p_id and provider_id = who and status = 'accepted') then
    raise exception '% is already on this booking.', coalesce(nm, 'This therapist'); end if;
  -- as MOZLYT's admin does it (admin_assign_booking), without the admin check: the door key is the check here
  insert into public.booking_team (booking_id, provider_id, status, accepted_at) values (p_id, who, 'accepted', now())
  on conflict (booking_id, provider_id) do update set status = 'accepted', accepted_at = now(), expires_at = null;
  update public.bookings set assigned_at = coalesce(assigned_at, now()), status = case when status = 'new' then 'confirmed' else status end where id = p_id;
  insert into public.provider_notifications (provider_id, booking_id, service, title, body)
  values (who, p_id, b.service, 'Booking assigned to you: ' || b.service,
    coalesce(to_char(b.preferred_date, 'Dy DD Mon'), 'Date flexible') || ', ' || coalesce(b.time_slot, 'any time') || ', ' || coalesce(nullif(b.area, ''), coalesce(b.place, '')));
  perform public.dispatch_booking(p_id);
  perform public.lytmoz_log(p_actor, 'booking.therapist_added', 'bookings/' || p_id, jsonb_build_object('therapist', nm));
  perform public.lytmoz_booking_note(p_id, p_actor, 'added ' || coalesce(nm, 'a therapist') || ' to the team');
  select * into b from public.bookings where id = p_id;
  return public.lytmoz_booking_row(b);
end $$;

-- confirm with the customer, or cancel (a reason is needed; offers and the team are released)
create or replace function public.lytmoz_booking_set(p_key text, p_actor jsonb, p_id bigint, p_status text, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.bookings; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  b := public.lytmoz_booking_open(p_id);
  if p_status is null or not ((b.status = 'new' and p_status in ('confirmed', 'cancelled')) or (b.status = 'confirmed' and p_status = 'cancelled')) then
    raise exception 'A booking that is % cannot be marked %.', b.status, coalesce(p_status, 'blank');
  end if;
  if p_status = 'cancelled' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the booking is cancelled.'; end if;
  if char_length(coalesce(why, '')) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  if p_status = 'cancelled' then
    update public.booking_team set status = 'removed' where booking_id = p_id and status in ('offered', 'accepted') and finished_at is null;
    update public.bookings set status = 'cancelled', dispatch_status = 'cancelled', offered_to = null, offer_expires_at = null where id = p_id;
  else
    update public.bookings set status = 'confirmed' where id = p_id;
  end if;
  perform public.lytmoz_log(p_actor, 'booking.' || p_status, 'bookings/' || p_id, jsonb_build_object('note', why));
  perform public.lytmoz_booking_note(p_id, p_actor, p_status || coalesce(': ' || why, ''));
  select * into b from public.bookings where id = p_id;
  return public.lytmoz_booking_row(b);
end $$;

-- done: the amount the customer paid, shared as MOZLYT's admin shares it (admin_complete_booking)
create or replace function public.lytmoz_booking_done(p_key text, p_actor jsonb, p_id bigint, p_amount bigint)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.bookings; pct numeric; amt numeric; ps numeric; n int; per numeric;
begin
  perform public.lytmoz_open(p_key);
  b := public.lytmoz_booking_open(p_id);
  amt := coalesce(p_amount::numeric, b.price);
  if amt is null or amt < 0 then raise exception 'Write the amount the customer paid.'; end if;
  if amt > 1000000 then raise exception 'Check the amount.'; end if;
  select count(*) into n from public.booking_team where booking_id = p_id and status = 'accepted';
  if n = 0 then raise exception 'No therapist is on this booking. Add one, or cancel it.'; end if;
  select provider_pct into pct from public.dispatch_settings where id = 1;
  ps := round(amt * coalesce(pct, 0) / 100, 2);
  per := round(ps / n, 2);
  update public.booking_team set share = per where booking_id = p_id and status = 'accepted';
  update public.bookings set status = 'done', dispatch_status = 'done', completed_at = now(), amount = amt, provider_share = ps, franchise_share = amt - ps where id = p_id;
  perform public.lytmoz_log(p_actor, 'booking.done', 'bookings/' || p_id, jsonb_build_object('amount', amt, 'therapists', n));
  perform public.lytmoz_booking_note(p_id, p_actor, 'marked done, paid ' || amt);
  select * into b from public.bookings where id = p_id;
  return public.lytmoz_booking_row(b);
end $$;

-- ---------- rights ----------
revoke all on function public.lytmoz_booking_needs(public.bookings), public.lytmoz_booking_row(public.bookings), public.lytmoz_booking_note(bigint, jsonb, text),
  public.lytmoz_booking_open(bigint), public.lytmoz_bookings(text, text), public.lytmoz_booking_retry(text, jsonb, bigint),
  public.lytmoz_booking_add(text, jsonb, bigint, text), public.lytmoz_booking_set(text, jsonb, bigint, text, text), public.lytmoz_booking_done(text, jsonb, bigint, bigint)
  from public, anon, authenticated;
grant execute on function public.lytmoz_bookings(text, text), public.lytmoz_booking_retry(text, jsonb, bigint), public.lytmoz_booking_add(text, jsonb, bigint, text),
  public.lytmoz_booking_set(text, jsonb, bigint, text, text), public.lytmoz_booking_done(text, jsonb, bigint, bigint) to anon, authenticated;

commit;
