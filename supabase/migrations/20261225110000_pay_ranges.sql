-- Pay ranges (25 Dec 2026). Each position can have a monthly pay range (lowest and highest), set by the owner in
-- Payroll > Pay ranges. Nothing is filled in for them: HQ holds no amounts until the owner enters them.
--  * Offers: an offer outside the range, in another currency, can only be made by the owner. HR sees the range in the
--    offer form. Pay per week, day or hour is turned into a month the same way Payroll does (52/12 weeks, 22 days,
--    the contract's weekly hours or 40).
--  * Contracts: Pay ranges lists people whose active contract pays below or above their position's range, to look at.
--    Contracts are never changed or blocked by this.
-- Only the owner and people who can see pay (Payroll viewers, HR who make offers) see the ranges.

create table public.hq_pay_ranges(
 position_id bigint primary key references public.positions(id) on delete cascade,
 currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
 pay_min numeric(12,2) not null check (pay_min > 0),
 pay_max numeric(12,2) not null check (pay_max >= pay_min and pay_max < 100000000),
 note text not null default '' check (char_length(note) <= 300),
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());
alter table public.hq_pay_ranges enable row level security;
revoke all on public.hq_pay_ranges from public, anon, authenticated;
create trigger log_hq_pay_ranges after insert or update or delete on public.hq_pay_ranges for each row execute function public.log_activity();

create or replace function public.prg_can_view() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or public.pr_can('view') or public.rc_can('manage'))
$$;

-- Pay for one month, as Payroll counts it.
create or replace function public.prg_monthly(amount numeric, freq text, hours numeric) returns numeric language sql immutable set search_path='' as $$
 select round(case freq when 'monthly' then amount when 'annual' then amount/12 when 'weekly' then amount*52/12
   when 'daily' then amount*22 when 'hourly' then amount*coalesce(hours,40)*52/12 else amount end, 2)
$$;

create or replace function public.prg_range_json(position_ bigint) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('currency',r.currency,'min',r.pay_min,'max',r.pay_max,'note',r.note,'updated_at',r.updated_at,
   'updated_by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.updated_by))
 from public.hq_pay_ranges r where r.position_id=position_
$$;

create or replace function public.prg_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.prg_can_view() then raise exception 'Only the owner and people who see pay can see pay ranges.' using errcode='42501'; end if;
 return jsonb_build_object('can_set',public.is_admin(),
  'positions',(select coalesce(jsonb_agg(x order by x->>'department' nulls last, (x->>'level')::int, x->>'title'),'[]'::jsonb) from (
    select jsonb_build_object('id',p.id,'title',p.title,'level',p.level,'department',(select d.name from public.departments d where d.id=p.department_id),
      'range',public.prg_range_json(p.id),
      'people',(select count(distinct a.profile_id) from public.position_assignments a where a.position_id=p.id and (a.ends_on is null or a.ends_on >= current_date) and a.starts_on <= current_date)) x
    from public.positions p where p.is_active) q),
  'outside',(select coalesce(jsonb_agg(jsonb_build_object('name',coalesce(nullif(pr.name,''),pr.email),'position',p.title,'position_id',p.id,'currency',c.currency,
      'monthly',public.pr_monthly(c),'min',r.pay_min,'max',r.pay_max,'below',public.pr_monthly(c) < r.pay_min) order by p.title),'[]'::jsonb)
    from public.position_assignments a join public.positions p on p.id=a.position_id join public.hq_pay_ranges r on r.position_id=p.id
    join public.employment_contracts c on c.profile_id=a.profile_id and c.status='active' and c.pay_amount is not null and c.currency=r.currency
    join public.profiles pr on pr.id=a.profile_id
    where (a.ends_on is null or a.ends_on >= current_date) and a.starts_on <= current_date
      and (public.pr_monthly(c) < r.pay_min or public.pr_monthly(c) > r.pay_max)));
end $$;

create or replace function public.prg_save(position_ bigint, currency_ text, min_ numeric, max_ numeric, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare cur text := upper(btrim(coalesce(currency_,'GHS')));
begin
 if not public.is_admin() then raise exception 'Only the owner sets pay ranges.' using errcode='42501'; end if;
 if not exists (select 1 from public.positions where id=position_) then raise exception 'Position not found.'; end if;
 if cur !~ '^[A-Z]{3}$' then raise exception 'Use a 3-letter currency, like GHS.'; end if;
 if min_ is null or max_ is null or min_ <= 0 then raise exception 'Enter the lowest and highest monthly pay.'; end if;
 if max_ < min_ then raise exception 'The highest pay must be at least the lowest.'; end if;
 insert into public.hq_pay_ranges(position_id,currency,pay_min,pay_max,note,updated_by,updated_at)
  values (position_, cur, round(min_,2), round(max_,2), left(btrim(coalesce(note_,'')),300), auth.uid(), now())
  on conflict (position_id) do update set currency=excluded.currency, pay_min=excluded.pay_min, pay_max=excluded.pay_max, note=excluded.note, updated_by=excluded.updated_by, updated_at=now();
 return position_;
end $$;

create or replace function public.prg_clear(position_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner sets pay ranges.' using errcode='42501'; end if;
 delete from public.hq_pay_ranges where position_id=position_;
 return position_;
end $$;

-- The range for a candidate's job, for the offer form.
create or replace function public.prg_for_candidate(cand_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare pos bigint;
begin
 if not public.prg_can_view() then raise exception 'Only the owner and people who see pay can see pay ranges.' using errcode='42501'; end if;
 select j.position_id into pos from public.hq_candidates c join public.hq_jobs j on j.id=c.job_id where c.id=cand_;
 return jsonb_build_object('position_id',pos,'position',(select title from public.positions where id=pos),'range',case when pos is null then null else public.prg_range_json(pos) end,'owner',public.is_admin());
end $$;

-- Every new offer is checked against the job's position range; only the owner can offer outside it.
create or replace function public.prg_offer_check() returns trigger language plpgsql security definer set search_path='' as $$
declare r public.hq_pay_ranges; pos bigint; m numeric; ttl text;
begin
 select j.position_id into pos from public.hq_candidates c join public.hq_jobs j on j.id=c.job_id where c.id=new.candidate_id;
 if pos is null then return new; end if;
 select * into r from public.hq_pay_ranges where position_id=pos; if not found then return new; end if;
 if public.is_admin() then return new; end if;
 ttl := (select title from public.positions where id=pos);
 if new.currency <> r.currency then raise exception 'The pay range for % is in %. Make the offer in %, or ask the owner.', ttl, r.currency, r.currency; end if;
 m := public.prg_monthly(new.pay_amount, new.pay_frequency, null);
 if m < r.pay_min or m > r.pay_max then
  raise exception 'This offer comes to % % a month, outside the range for % (% to %). Only the owner can offer outside the range.',
    r.currency, to_char(m,'FM999,999,990.00'), ttl, to_char(r.pay_min,'FM999,999,990.00'), to_char(r.pay_max,'FM999,999,990.00');
 end if;
 return new;
end $$;
create trigger hq_offers_pay_range before insert on public.hq_offers for each row execute function public.prg_offer_check();

revoke all on function public.prg_monthly(numeric,text,numeric), public.prg_range_json(bigint), public.prg_offer_check() from public, anon, authenticated;
revoke all on function public.prg_can_view(), public.prg_context(), public.prg_save(bigint,text,numeric,numeric,text), public.prg_clear(bigint), public.prg_for_candidate(bigint) from public, anon;
grant execute on function public.prg_can_view(), public.prg_context(), public.prg_save(bigint,text,numeric,numeric,text), public.prg_clear(bigint), public.prg_for_candidate(bigint) to authenticated;
