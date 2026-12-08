-- Prevent confirmed payments from exceeding an invoice's balance.
-- Apply only after reviewing in a controlled environment; this file is not auto-run.
-- Serializes confirmed-payment checks by locking the invoice row, so concurrent
-- payment confirmations cannot both spend the same remaining balance.

create or replace function public.guard_confirmed_invoice_payment()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  invoice_amount integer;
  invoice_currency text;
  confirmed_total bigint;
  refund_total bigint;
begin
  if new.status <> 'confirmed' then
    return new;
  end if;

  select i.amount_cents, i.currency
    into invoice_amount, invoice_currency
  from public.invoices i
  where i.id = new.invoice_id
  for update;

  if not found then
    raise exception 'Invoice not found.';
  end if;

  if new.currency <> invoice_currency then
    raise exception 'Payment currency does not match invoice.';
  end if;

  select coalesce(sum(p.amount_cents), 0)
    into confirmed_total
  from public.payments p
  where p.invoice_id = new.invoice_id
    and p.status = 'confirmed'
    and (tg_op = 'INSERT' or p.id <> new.id);

  select coalesce(sum(b.amount_cents), 0)
    into refund_total
  from public.billing_adjustments b
  where b.invoice_id = new.invoice_id
    and b.kind = 'refund';

  if confirmed_total + new.amount_cents - refund_total > invoice_amount then
    raise exception 'Invoice payment exceeds balance.';
  end if;

  return new;
end;
$$;

revoke all on function public.guard_confirmed_invoice_payment() from public, anon, authenticated;

drop trigger if exists guard_confirmed_invoice_payment on public.payments;
create trigger guard_confirmed_invoice_payment
before insert or update of invoice_id, amount_cents, currency, status
on public.payments
for each row
execute function public.guard_confirmed_invoice_payment();
