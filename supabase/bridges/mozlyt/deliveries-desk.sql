-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after door.sql, franchise-desk.sql,
-- orders-bookings-desk.sql and order-tracking.sql, and only after Lytmoz's 20270101080000_mozlyt_deliveries.sql is live.
-- Deliveries desk, 1 Jan 2027 (owner's choice: "Start with deliveries", step 1 of the Operations & Supply plan).
-- MOZLYT's deliveries and riders keep running in MOZLYT (franchise page and Rider app, unchanged). HQ's Shipping &
-- Delivery app now sees each delivery through the door, and a delivery is open work in HQ only while it needs a person:
--   problem     the rider reported a problem and nobody in HQ has handled it yet,
--   no_rider    nobody has been sent to it yet,
--   no_answer   it was offered to a rider more than 15 minutes ago and the rider has not answered,
--   late        it is still not delivered 4 hours after it was made.
-- What HQ staff may do: send it to a rider by phone number (as the franchise page does, same checks), or write what
-- was done about a rider's problem (the problem is then marked handled). Cancelling stays with the franchise.
-- MOZLYT tells HQ at once when a delivery is made, changes stage, or a rider reports a problem.
-- Additive: new lytmoz_delivery* functions and one trigger. The franchise page, the Rider app and the order-tracking
-- trigger (deliveries_to_hq) keep working as before. Every action from HQ is recorded in lytmoz_actions, and a short
-- line goes into the delivery's hq_note (a column nothing else uses).

begin;

-- ---------- what a delivery needs from a person (null: nothing) ----------
create or replace function public.lytmoz_delivery_needs(d public.deliveries)
 returns text language sql stable security definer set search_path to 'public' as $$
  select case
    when d.status in ('delivered', 'cancelled') then null
    when d.issue is not null then 'problem'
    when d.status = 'new' then 'no_rider'
    when d.status = 'offered' and d.offered_at < now() - interval '15 minutes' then 'no_answer'
    when d.created_at < now() - interval '4 hours' then 'late'
    else null end;
$$;

create or replace function public.lytmoz_delivery_row(d public.deliveries)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', d.id, 'created_at', d.created_at, 'status', d.status, 'fee', d.fee, 'vehicle', d.vehicle,
    'title', coalesce(nullif(btrim(d.customer_name), ''), 'Customer') || coalesce(' · order #' || d.order_id, ''),
    'customer_phone', d.customer_phone, 'address', d.address, 'items', d.items, 'note', d.note, 'order_id', d.order_id,
    'needs_person', public.lytmoz_delivery_needs(d) is not null,
    'needs', case public.lytmoz_delivery_needs(d)
      when 'problem' then 'Rider reported a problem: ' || d.issue
      when 'no_rider' then 'No rider yet' || case when coalesce(d.fee, 0) <= 0 then ' (the rider fee is not set)' else '' end
      when 'no_answer' then 'The rider has not answered for ' || greatest(15, (extract(epoch from now() - d.offered_at) / 60)::int) || ' minutes'
      when 'late' then 'Not delivered ' || (extract(epoch from now() - d.created_at) / 3600)::int || ' hours after it was made'
      end,
    'rider', (select r.name || coalesce(' · ' || r.phone, '') from public.riders r where r.user_id = d.rider_id limit 1),
    'free_riders', (select string_agg(r.name || ' · ' || r.phone || case when r.online then ' (online)' else '' end, ', ' order by r.online desc, r.name)
                      from public.riders r where r.franchise_id = d.franchise_id and r.status = 'approved'
                       and d.status in ('new', 'offered') and r.user_id is distinct from d.rider_id),
    'stage_times', concat_ws(' · ', 'accepted ' || to_char(d.accepted_at at time zone 'Africa/Accra', 'HH24:MI'),
      'picked up ' || to_char(d.picked_at at time zone 'Africa/Accra', 'HH24:MI'), 'out ' || to_char(d.out_at at time zone 'Africa/Accra', 'HH24:MI'),
      'delivered ' || to_char(d.delivered_at at time zone 'Africa/Accra', 'HH24:MI')),
    'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) || coalesce(' (' || p.franchise_country || ')', '') from public.profiles p where p.id = d.franchise_id),
    'hq_note', d.hq_note);
$$;

create or replace function public.lytmoz_deliveries(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'offered', 'accepted', 'to_pickup', 'picked_up', 'out', 'delivered', 'cancelled') then
    raise exception 'Unknown delivery status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_delivery_row(d) order by d.created_at desc, d.id desc)
    from (select * from public.deliveries where p_status is null or status = p_status order by created_at desc, id desc limit 300) d), '[]'::jsonb);
end $$;

-- a short line in the delivery's hq_note, so MOZLYT's admin can see what HQ did
create or replace function public.lytmoz_delivery_note(p_id bigint, p_actor jsonb, p_text text)
 returns void language sql volatile security definer set search_path to 'public' as $$
  update public.deliveries set hq_note = left(concat_ws(E'\n', nullif(hq_note, ''),
      to_char(now() at time zone 'Africa/Accra', 'DD Mon HH24:MI') || ' · ' || left(coalesce(nullif(btrim(p_actor->>'name'), ''), 'Lytmoz HQ'), 60) || ' (Lytmoz HQ): ' || p_text), 4000)
   where id = p_id;
$$;

-- send it to a rider: the same checks as the franchise page (franchise_assign_delivery), by the rider's phone number
create or replace function public.lytmoz_delivery_send(p_key text, p_actor jsonb, p_id bigint, p_phone text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare d public.deliveries; ph text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 9); who uuid; nm text; many int;
begin
  perform public.lytmoz_open(p_key);
  select * into d from public.deliveries where id = p_id for update;
  if not found then raise exception 'Delivery not found.'; end if;
  if d.status not in ('new', 'offered', 'accepted', 'to_pickup') then raise exception 'This delivery has already started, so it cannot go to another rider.'; end if;
  if coalesce(d.fee, 0) <= 0 then raise exception 'The rider fee is not set. The franchise sets it on its page first.'; end if;
  if char_length(ph) < 9 then raise exception 'Write the rider''s phone number.'; end if;
  select count(*) into many from public.riders r where r.franchise_id = d.franchise_id and r.status = 'approved'
     and right(regexp_replace(coalesce(r.phone, ''), '\D', '', 'g'), 9) = ph;
  if many = 0 then raise exception 'No approved rider of this franchise has that phone number.'; end if;
  if many > 1 then raise exception 'More than one rider has that number. Ask the franchise to send it.'; end if;
  select r.user_id, r.name into who, nm from public.riders r where r.franchise_id = d.franchise_id and r.status = 'approved'
     and right(regexp_replace(coalesce(r.phone, ''), '\D', '', 'g'), 9) = ph;
  if who is null then raise exception 'This rider has no MOZLYT sign-in yet.'; end if;
  update public.deliveries set status = 'offered', rider_id = who, offered_at = now() where id = p_id;
  perform public.lytmoz_log(p_actor, 'delivery.sent_to_rider', 'deliveries/' || p_id, jsonb_build_object('rider', nm));
  perform public.lytmoz_delivery_note(p_id, p_actor, 'sent it to ' || coalesce(nm, 'a rider'));
  select * into d from public.deliveries where id = p_id;
  return public.lytmoz_delivery_row(d);
end $$;

-- a rider's problem was handled: what was done is written down and the problem is marked handled
create or replace function public.lytmoz_delivery_handled(p_key text, p_actor jsonb, p_id bigint, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare d public.deliveries; t text := left(btrim(coalesce(p_note, '')), 500);
begin
  perform public.lytmoz_open(p_key);
  select * into d from public.deliveries where id = p_id for update;
  if not found then raise exception 'Delivery not found.'; end if;
  if d.issue is null then raise exception 'The rider has not reported a problem on this delivery.'; end if;
  if char_length(t) < 3 then raise exception 'Write what was done about the problem.'; end if;
  update public.deliveries set issue = null where id = p_id;
  perform public.lytmoz_log(p_actor, 'delivery.problem_handled', 'deliveries/' || p_id, jsonb_build_object('problem', d.issue, 'note', t));
  perform public.lytmoz_delivery_note(p_id, p_actor, 'problem "' || left(d.issue, 120) || '" handled: ' || t);
  select * into d from public.deliveries where id = p_id;
  return public.lytmoz_delivery_row(d);
end $$;

-- ---------- tell HQ at once: a new delivery, a new stage, a rider's problem ----------
create or replace function public.lytmoz_delivery_desk_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status and (new.issue is null) = (old.issue is null) then return null; end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', 'deliveries', 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- a delivery is never blocked by the notice
  end;
  return null;
end $function$;
drop trigger if exists deliveries_desk_to_hq on public.deliveries;
create trigger deliveries_desk_to_hq after insert or update of status, issue on public.deliveries for each row execute function public.lytmoz_delivery_desk_notify();

-- ---------- rights ----------
revoke all on function public.lytmoz_delivery_needs(public.deliveries), public.lytmoz_delivery_row(public.deliveries), public.lytmoz_delivery_note(bigint, jsonb, text),
  public.lytmoz_deliveries(text, text), public.lytmoz_delivery_send(text, jsonb, bigint, text), public.lytmoz_delivery_handled(text, jsonb, bigint, text),
  public.lytmoz_delivery_desk_notify() from public, anon, authenticated;
grant execute on function public.lytmoz_deliveries(text, text), public.lytmoz_delivery_send(text, jsonb, bigint, text), public.lytmoz_delivery_handled(text, jsonb, bigint, text)
  to anon, authenticated;

commit;
