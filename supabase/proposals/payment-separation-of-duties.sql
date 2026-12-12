-- Governance Code G2.1 / backlog B-20: the person who reported a payment never confirms or rejects it.
-- 1. payments.reviewed_by: who confirmed or rejected it, stamped by the database (nobody can type it in).
-- 2. Staff cannot review a payment they reported themselves (a staff member who is also a project's client
--    or a member of the client's organization could otherwise report and confirm the same payment).
-- 3. A new payment cannot arrive already marked as reviewed.
-- The owner (is_admin) keeps full authority, as before; the activity log records every change.

alter table public.payments add column if not exists reviewed_by uuid;
comment on column public.payments.reviewed_by is 'Who confirmed or rejected the payment; set by the database when the status changes.';

create or replace function public.on_payment_reviewed()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if new.status <> old.status then new.reviewed_at := now(); new.reviewed_by := (select auth.uid()); end if;
  if new.status = old.status then new.reviewed_by := old.reviewed_by; end if;
  return new;
end $function$;

create or replace function public.payment_staff_guard()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if public.is_admin() then return new; end if;
  if old.status <> 'pending' or new.status not in ('confirmed', 'rejected')
     or (to_jsonb(new) - array['status', 'reviewed_at', 'reviewed_by']) is distinct from (to_jsonb(old) - array['status', 'reviewed_at', 'reviewed_by']) then
    raise exception 'You can only confirm or reject a payment that is waiting.';
  end if;
  if old.client_id = (select auth.uid()) then
    raise exception 'You reported this payment, so someone else has to confirm or reject it.';
  end if;
  return new;
end $function$;

create or replace function public.payment_insert_clean()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if not public.is_admin() then new.reviewed_by := null; end if;
  return new;
end $function$;
drop trigger if exists payment_insert_clean on public.payments;
create trigger payment_insert_clean before insert on public.payments for each row execute function public.payment_insert_clean();
revoke execute on function public.payment_insert_clean() from public, anon, authenticated;
