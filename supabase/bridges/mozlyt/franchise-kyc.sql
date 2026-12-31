-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Franchise sign-up with KYC (31 Dec 2026, owner's request).
-- A franchise partner creates an account in three steps on franchise.html (location, details, verify). Verification is
-- the ID card (front, back optional) and a selfie holding the ID, taken with the phone camera; a business certificate
-- is optional. The AI checker (review-franchise) compares the ID with the selfie and writes a report; a person at
-- MOZLYT or Lytmoz HQ approves every application by hand.
--   1. franchise_applications: id_back_path and selfie_path.
--   2. submit_franchise_application_v4: needs the ID and the selfie. Older versions now ask people to use the new page,
--      so nobody can apply without a selfie.
--   3. Lytmoz HQ door: list applications with the AI report, and approve or decline them (lytmoz_franchise_applications,
--      lytmoz_franchise_application_review). The ID and selfie pictures stay in MOZLYT; HQ sees the report.
--   4. lytmoz_work_notify: a new or re-sent application alerts HQ at once.

begin;

alter table public.franchise_applications add column if not exists id_back_path text, add column if not exists selfie_path text;

-- ---------- 2. apply with ID and selfie ----------
create or replace function public.submit_franchise_application_v4(p_name text, p_phone text, p_location text, p_message text,
  p_id_path text, p_id_back_path text, p_selfie_path text, p_cert_path text, p_cert_type text, p_terms boolean, p_country text)
 returns bigint language plpgsql security definer set search_path to 'public' as $function$
declare me uuid := auth.uid(); em text; rid bigint; ex public.franchise_applications; cc text := upper(trim(coalesce(p_country, '')));
  ct text := lower(trim(coalesce(p_cert_type, ''))); cp text := nullif(trim(coalesce(p_cert_path, '')), ''); bp text := nullif(trim(coalesce(p_id_back_path, '')), '');
begin
  if me is null then raise exception 'Please log in first'; end if;
  if cc !~ '^[A-Z]{2}$' then raise exception 'Please choose your country'; end if;
  if char_length(trim(coalesce(p_location, ''))) < 2 then raise exception 'Please write your city or town'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 3 then raise exception 'Please write your full name'; end if;
  if not coalesce(p_terms, false) then raise exception 'You must agree to the franchise terms'; end if;
  if coalesce(p_id_path, '') not like me::text || '/%' then raise exception 'Please add your ID card'; end if;
  if coalesce(p_selfie_path, '') not like me::text || '/%' then raise exception 'Please take your selfie holding your ID'; end if;
  if bp is not null and bp not like me::text || '/%' then raise exception 'Invalid ID file'; end if;
  if cp is not null and cp not like me::text || '/%' then raise exception 'Invalid certificate file'; end if;
  if cp is null then ct := 'none'; elsif ct not in ('management', 'marketing', 'other') then ct := 'other'; end if;
  if exists (select 1 from public.profiles where id = me and franchise) then raise exception 'You are already a franchise'; end if;
  select email into em from public.profiles where id = me;
  select * into ex from public.franchise_applications where user_id = me;
  if ex.id is not null and ex.status in ('new', 'approved') then raise exception 'We already have your application'; end if;
  if ex.id is not null then
    update public.franchise_applications set name = left(trim(p_name), 80), phone = left(trim(p_phone), 30), location = left(trim(p_location), 120),
      country = cc, message = left(trim(coalesce(p_message, '')), 800), id_path = p_id_path, id_back_path = bp, selfie_path = p_selfie_path,
      cert_path = cp, cert_type = ct, auto_approved = false, ocr_note = null, ai_result = null, ai_checked_at = null, terms_accepted_at = now(),
      status = 'new', reviewed_at = null, review_note = null
    where id = ex.id returning id into rid;
  else
    insert into public.franchise_applications (name, phone, email, location, country, message, user_id, terms_accepted_at, id_path, id_back_path, selfie_path, cert_path, cert_type, status)
    values (left(trim(p_name), 80), left(trim(p_phone), 30), coalesce(em, ''), left(trim(p_location), 120), cc, left(trim(coalesce(p_message, '')), 800), me, now(),
      p_id_path, bp, p_selfie_path, cp, ct, 'new') returning id into rid;
  end if;
  return rid;
end $function$;
revoke all on function public.submit_franchise_application_v4(text, text, text, text, text, text, text, text, text, boolean, text) from public, anon;
grant execute on function public.submit_franchise_application_v4(text, text, text, text, text, text, text, text, text, boolean, text) to authenticated;

-- older versions: no application without a selfie
create or replace function public.submit_franchise_application_v3(p_name text, p_phone text, p_location text, p_message text, p_id_path text, p_cert_path text, p_terms boolean, p_country text, p_cert_type text)
 returns bigint language plpgsql security definer set search_path to 'public' as $$
begin raise exception 'Please refresh the page: franchise applications now need a selfie with your ID, at mozlyt.com/franchise.html'; end $$;
create or replace function public.submit_franchise_application_v2(p_name text, p_phone text, p_location text, p_message text, p_id_path text, p_cert_path text, p_terms boolean, p_country text, p_cert_type text, p_ocr_ok boolean, p_ocr_note text)
 returns bigint language plpgsql security definer set search_path to 'public' as $$
begin raise exception 'Please refresh the page: franchise applications now need a selfie with your ID, at mozlyt.com/franchise.html'; end $$;
create or replace function public.submit_franchise_application(p_name text, p_phone text, p_location text, p_message text, p_id_path text, p_cert_path text, p_terms boolean, p_country text)
 returns bigint language plpgsql security definer set search_path to 'public' as $$
begin raise exception 'Please refresh the page: franchise applications now need a selfie with your ID, at mozlyt.com/franchise.html'; end $$;
create or replace function public.submit_franchise_application(p_name text, p_phone text, p_location text, p_message text, p_id_path text, p_cert_path text, p_terms boolean)
 returns bigint language plpgsql security definer set search_path to 'public' as $$
begin raise exception 'Please refresh the page: franchise applications now need a selfie with your ID, at mozlyt.com/franchise.html'; end $$;

-- ---------- 3. Lytmoz HQ door ----------
create or replace function public.lytmoz_fapp_row(a public.franchise_applications)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', a.id, 'created_at', a.created_at, 'status', a.status, 'name', a.name, 'phone', a.phone, 'email', a.email,
    'country', a.country, 'city', a.location, 'message', a.message,
    'documents', concat_ws(', ', case when a.id_path is not null then 'ID card' end, case when a.id_back_path is not null then 'ID back' end,
      case when a.selfie_path is not null then 'selfie with ID' end, case when a.cert_path is not null then 'certificate (' || coalesce(a.cert_type, 'other') || ')' end),
    'ai_report', coalesce(a.ocr_note, case when a.ai_checked_at is null then 'The AI check has not run yet.' end),
    'face_match', case when a.ai_result ? 'selfie' then case when (a.ai_result->'selfie'->>'same_person_as_id') = 'true' then 'yes' else 'no or unclear' end else 'no selfie checked' end,
    'name_match', case when a.ai_result ? 'names_match' then case when (a.ai_result->>'names_match') = 'true' then 'yes' else 'no' end end,
    'terms_agreed', a.terms_accepted_at, 'reviewed_at', a.reviewed_at, 'review_note', a.review_note,
    'title', coalesce(nullif(btrim(a.name), ''), 'Applicant') || ' · ' || coalesce(nullif(btrim(a.location), ''), a.country, ''));
$$;

create or replace function public.lytmoz_franchise_applications(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'contacted', 'approved', 'rejected') then raise exception 'Unknown status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_fapp_row(a) order by a.created_at desc, a.id desc)
    from (select * from public.franchise_applications where user_id is not null and (p_status is null or status = p_status)
          order by created_at desc, id desc limit 300) a), '[]'::jsonb);
end $$;

create or replace function public.lytmoz_franchise_application_review(p_key text, p_actor jsonb, p_id bigint, p_decision text, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare a public.franchise_applications; n text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  if p_decision not in ('approve', 'decline') then raise exception 'Choose approve or decline.'; end if;
  select * into a from public.franchise_applications where id = p_id for update;
  if not found or a.user_id is null then raise exception 'Application not found.'; end if;
  if a.status not in ('new', 'contacted') then raise exception 'This application is already %.', a.status; end if;
  if p_decision = 'decline' and char_length(coalesce(n, '')) < 5 then raise exception 'Tell the applicant why, so they can fix it and send again.'; end if;
  if n is not null and char_length(n) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  update public.franchise_applications set status = case when p_decision = 'approve' then 'approved' else 'rejected' end,
    reviewed_at = now(), review_note = n where id = p_id returning * into a;
  perform public.lytmoz_log(p_actor, 'franchise_application.' || p_decision, 'franchise_applications/' || p_id, jsonb_build_object('note', n));
  return public.lytmoz_fapp_row(a);
end $$;

revoke all on function public.lytmoz_fapp_row(public.franchise_applications), public.lytmoz_franchise_applications(text, text),
  public.lytmoz_franchise_application_review(text, jsonb, bigint, text, text) from public, anon, authenticated;
grant execute on function public.lytmoz_franchise_applications(text, text), public.lytmoz_franchise_application_review(text, jsonb, bigint, text, text) to anon, authenticated;

-- ---------- 4. alert HQ ----------
create or replace function public.lytmoz_work_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text; part text;
begin
  part := case tg_table_name when 'marketing_requests' then 'marketing' when 'franchise_product_orders' then 'stock_orders'
    when 'orders' then 'orders' when 'bookings' then 'bookings' when 'franchise_applications' then 'franchise_applications' end;
  if part is null then return null; end if;
  if part = 'bookings' then
    if tg_op = 'UPDATE' and new.status is not distinct from old.status
       and public.lytmoz_booking_needs(new) is not distinct from public.lytmoz_booking_needs(old) then return null; end if;
    if tg_op = 'INSERT' and public.lytmoz_booking_needs(new) is null then return null; end if;
  else
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
    if not ((part = 'marketing' and new.status in ('new', 'accepted')) or (part = 'stock_orders' and new.status = 'pending') or part = 'orders'
            or (part = 'franchise_applications' and new.status = 'new')) then return null; end if;
  end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', part, 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;
  end;
  return null;
end $function$;
drop trigger if exists franchise_applications_to_hq on public.franchise_applications;
create trigger franchise_applications_to_hq after insert or update of status on public.franchise_applications for each row execute function public.lytmoz_work_notify();

commit;
