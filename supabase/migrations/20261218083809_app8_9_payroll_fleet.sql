-- Wave B, release 1: App 8 Payroll and App 9 Fleet Management (owner approved the Wave B spec, 18 Dec 2026, with
-- the recommended choices: deduction lines whose rates only the owner sets, off until switched on; therapists become
-- HQ staff with contracts).
--  * 8: a pay run per month and currency, built from each active contract (App 54). The preparer adds lines
--    (bonus, overtime, advance repaid, deduction). Someone other than the preparer approves; runs above the owner's
--    limit wait for the owner. HQ never sends money: each payslip is marked paid after paying by MoMo or bank, and a
--    GHS payment becomes an approved business expense in Money. Every staff member sees their own payslips.
--  * 9: vehicles, who drives them, fuel / mileage / service / repair logs, insurance, roadworthiness, licence and
--    service reminders in Needs you. Fuel and repair costs go to Expenses for approval. A delivery can name its vehicle.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('payroll.approve','Approve monthly pay runs',8,'sensitive'),
 ('fleet.view','See company vehicles and their logs',9,'normal'),
 ('fleet.manage','Manage company vehicles, drivers and reminders',9,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ======================================================================= App 8
create table public.hq_payroll_settings(
 id smallint primary key default 1 check (id = 1),
 owner_above numeric(14,2) not null default 10000 check (owner_above >= 0),
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());
insert into public.hq_payroll_settings(id) values (1);

create table public.hq_pay_rules(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 2 and 80),
 side text not null check (side in ('employee','employer')),
 rate_pct numeric(6,3) not null check (rate_pct >= 0 and rate_pct <= 100),
 cap numeric(14,2) check (cap is null or cap > 0),
 active boolean not null default false,
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());

create table public.hq_pay_runs(
 id bigint generated always as identity primary key,
 period date not null check (extract(day from period) = 1),
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 status text not null default 'draft' check (status in ('draft','submitted','approved','paid','cancelled')),
 note text not null default '' check (char_length(note) <= 500),
 prepared_by uuid not null references public.profiles(id),
 submitted_at timestamptz,
 approved_by uuid references public.profiles(id),
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now());
create unique index hq_pay_runs_one_idx on public.hq_pay_runs(period, currency) where status <> 'cancelled';

create table public.hq_payslips(
 id bigint generated always as identity primary key,
 run_id bigint not null references public.hq_pay_runs(id) on delete restrict,
 profile_id uuid not null references public.profiles(id),
 contract_id bigint references public.employment_contracts(id) on delete set null,
 job_title text not null default '',
 basic numeric(14,2) not null check (basic >= 0),
 basis text not null default '' check (char_length(basis) <= 200),
 gross numeric(14,2) not null default 0,
 deductions numeric(14,2) not null default 0,
 employer numeric(14,2) not null default 0,
 net numeric(14,2) not null default 0 check (net >= 0),
 paid_at timestamptz,
 paid_by uuid references public.profiles(id),
 pay_ref text not null default '' check (char_length(pay_ref) <= 120),
 expense_id bigint references public.exp_expenses(id) on delete set null,
 unique (run_id, profile_id));

create table public.hq_payslip_items(
 id bigint generated always as identity primary key,
 payslip_id bigint not null references public.hq_payslips(id) on delete cascade,
 kind text not null check (kind in ('addition','deduction','employer')),
 label text not null check (char_length(btrim(label)) between 2 and 80),
 amount numeric(14,2) not null check (amount > 0),
 rule_id bigint references public.hq_pay_rules(id) on delete set null,
 added_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now());

create table public.hq_payroll_events(
 id bigint generated always as identity primary key,
 run_id bigint references public.hq_pay_runs(id) on delete set null,
 payslip_id bigint,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_payroll_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Payroll history cannot be changed.'; end $$;
create trigger hq_payroll_events_immutable before update or delete on public.hq_payroll_events for each row execute function public.hq_payroll_events_immutable();

-- A paid payslip is final.
create or replace function public.hq_payslips_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then
  if old.paid_at is not null then raise exception 'A paid payslip cannot be removed.'; end if;
  return old;
 end if;
 if old.paid_at is not null then raise exception 'A paid payslip cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_payslips_guard before update or delete on public.hq_payslips for each row execute function public.hq_payslips_guard();

alter table public.hq_payroll_settings enable row level security;
alter table public.hq_pay_rules enable row level security;
alter table public.hq_pay_runs enable row level security;
alter table public.hq_payslips enable row level security;
alter table public.hq_payslip_items enable row level security;
alter table public.hq_payroll_events enable row level security;
revoke all on public.hq_payroll_settings, public.hq_pay_rules, public.hq_pay_runs, public.hq_payslips, public.hq_payslip_items, public.hq_payroll_events from public, anon, authenticated;
revoke all on sequence public.hq_pay_rules_id_seq, public.hq_pay_runs_id_seq, public.hq_payslips_id_seq, public.hq_payslip_items_id_seq, public.hq_payroll_events_id_seq from public, anon, authenticated;

create or replace function public.pr_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('employees.pay_view') or public.has_permission('employees.pay_manage') or public.has_permission('payroll.approve')
  when 'prepare' then public.has_permission('employees.pay_manage')
  when 'approve' then public.has_permission('payroll.approve') else false end)
$$;

-- A contract's pay for one month. Daily pay assumes 22 working days; hourly pay uses the contract's weekly hours (40 if none).
create or replace function public.pr_monthly(c public.employment_contracts) returns numeric language sql immutable set search_path='' as $$
 select round(case c.pay_frequency when 'monthly' then c.pay_amount when 'annual' then c.pay_amount/12 when 'weekly' then c.pay_amount*52/12
   when 'daily' then c.pay_amount*22 when 'hourly' then c.pay_amount*coalesce(c.hours_per_week,40)*52/12 else c.pay_amount end, 2)
$$;

-- Work out a payslip's totals again: rule lines follow the active rules; net = basic + additions - deductions.
create or replace function public.pr_recalc(slip_ bigint) returns void language plpgsql security definer set search_path='' as $$
declare s public.hq_payslips; g numeric; r public.hq_pay_rules; amt numeric;
begin
 select * into s from public.hq_payslips where id=slip_ for update;
 delete from public.hq_payslip_items where payslip_id=s.id and rule_id is not null;
 g := s.basic + coalesce((select sum(amount) from public.hq_payslip_items where payslip_id=s.id and kind='addition'),0);
 for r in select * from public.hq_pay_rules where active and rate_pct > 0 order by id loop
  amt := round(g * r.rate_pct / 100, 2);
  if r.cap is not null then amt := least(amt, r.cap); end if;
  if amt > 0 then
   insert into public.hq_payslip_items(payslip_id,kind,label,amount,rule_id) values (s.id, case r.side when 'employee' then 'deduction' else 'employer' end, r.name, amt, r.id);
  end if;
 end loop;
 update public.hq_payslips set gross=g,
   deductions=coalesce((select sum(amount) from public.hq_payslip_items where payslip_id=s.id and kind='deduction'),0),
   employer=coalesce((select sum(amount) from public.hq_payslip_items where payslip_id=s.id and kind='employer'),0),
   net=greatest(0, g - coalesce((select sum(amount) from public.hq_payslip_items where payslip_id=s.id and kind='deduction'),0))
  where id=s.id;
 if (select g - coalesce(sum(amount),0) from public.hq_payslip_items where payslip_id=s.id and kind='deduction') < 0 then
  raise exception 'Deductions cannot be more than the pay.'; end if;
end $$;

create or replace function public.pr_label(p date) returns text language sql immutable set search_path='' as $$ select to_char(p,'FMMonth YYYY') $$;

create or replace function public.pr_create(period_ date, currency_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); p date := date_trunc('month', period_)::date; e date; rid bigint; c public.employment_contracts; jt text; sid bigint; n int := 0;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot prepare pay runs.' using errcode='42501'; end if;
 if period_ is null or p > date_trunc('month', current_date + 31)::date or p < date_trunc('month', current_date - 400)::date then raise exception 'Choose a month within the last year or next month.'; end if;
 if coalesce(currency_,'') !~ '^[A-Z]{3}$' then raise exception 'Choose a currency.'; end if;
 if exists (select 1 from public.hq_pay_runs where period=p and currency=currency_ and status <> 'cancelled') then raise exception 'There is already a % pay run for %.', currency_, public.pr_label(p); end if;
 e := (p + interval '1 month - 1 day')::date;
 insert into public.hq_pay_runs(period,currency,prepared_by) values (p,currency_,me) returning id into rid;
 for c in select distinct on (k.profile_id) k.*
   from public.employment_contracts k
   where k.status='active' and k.pay_amount is not null and k.currency=currency_ and k.starts_on <= e and (k.ends_on is null or k.ends_on >= p)
     and public.is_active_staff_profile(k.profile_id)
   order by k.profile_id, k.starts_on desc loop
  select coalesce(nullif(r.job_title,''), c.title) into jt from public.employee_records r where r.profile_id=c.profile_id;
  insert into public.hq_payslips(run_id,profile_id,contract_id,job_title,basic,basis)
   values (rid,c.profile_id,c.id,left(coalesce(jt,c.title),160),public.pr_monthly(c),
     left(c.pay_frequency||' pay '||c.currency||' '||to_char(c.pay_amount,'FM999999990.00')||case c.pay_frequency when 'daily' then ' × 22 days' when 'hourly' then ' × '||coalesce(c.hours_per_week,40)||' h/week' else '' end,200))
   returning id into sid;
  perform public.pr_recalc(sid); n := n + 1;
 end loop;
 insert into public.hq_payroll_events(run_id,event_type,detail,actor) values (rid,'created',jsonb_build_object('period',p,'currency',currency_,'payslips',n),me);
 return rid;
end $$;

create or replace function public.pr_slip_edit(slip_ bigint, basic_ numeric, reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.hq_payslips; r public.hq_pay_runs;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot prepare pay runs.' using errcode='42501'; end if;
 select * into s from public.hq_payslips where id=slip_; if not found then raise exception 'Payslip not found.'; end if;
 select * into r from public.hq_pay_runs where id=s.run_id for update;
 if r.status <> 'draft' then raise exception 'Only a draft pay run can be changed.'; end if;
 if basic_ is null or basic_ < 0 then raise exception 'Enter the basic pay.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why the basic pay changes.'; end if;
 update public.hq_payslips set basic=round(basic_,2), basis=left('Changed: '||btrim(reason_),200) where id=s.id;
 perform public.pr_recalc(s.id);
 insert into public.hq_payroll_events(run_id,payslip_id,event_type,detail,actor) values (r.id,s.id,'basic_changed',jsonb_build_object('from',s.basic,'to',round(basic_,2),'reason',btrim(reason_)),auth.uid());
 return s.id;
end $$;

create or replace function public.pr_item_add(slip_ bigint, kind_ text, label_ text, amount_ numeric) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.hq_payslips; r public.hq_pay_runs; iid bigint;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot prepare pay runs.' using errcode='42501'; end if;
 select * into s from public.hq_payslips where id=slip_; if not found then raise exception 'Payslip not found.'; end if;
 select * into r from public.hq_pay_runs where id=s.run_id for update;
 if r.status <> 'draft' then raise exception 'Only a draft pay run can be changed.'; end if;
 if kind_ not in ('addition','deduction') then raise exception 'Choose an addition or a deduction.'; end if;
 if char_length(btrim(coalesce(label_,''))) not between 2 and 80 then raise exception 'Name the line (for example Bonus or Advance repaid).'; end if;
 if amount_ is null or amount_ <= 0 then raise exception 'Enter an amount above zero.'; end if;
 insert into public.hq_payslip_items(payslip_id,kind,label,amount,added_by) values (s.id,kind_,btrim(label_),round(amount_,2),auth.uid()) returning id into iid;
 perform public.pr_recalc(s.id);
 insert into public.hq_payroll_events(run_id,payslip_id,event_type,detail,actor) values (r.id,s.id,'line_added',jsonb_build_object('kind',kind_,'label',btrim(label_),'amount',round(amount_,2)),auth.uid());
 return iid;
end $$;

create or replace function public.pr_item_remove(item_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare i public.hq_payslip_items; s public.hq_payslips; r public.hq_pay_runs;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot prepare pay runs.' using errcode='42501'; end if;
 select * into i from public.hq_payslip_items where id=item_; if not found then raise exception 'Line not found.'; end if;
 if i.rule_id is not null then raise exception 'Lines from a deduction rule follow the rule; the owner changes the rule.'; end if;
 select * into s from public.hq_payslips where id=i.payslip_id;
 select * into r from public.hq_pay_runs where id=s.run_id for update;
 if r.status <> 'draft' then raise exception 'Only a draft pay run can be changed.'; end if;
 delete from public.hq_payslip_items where id=i.id;
 perform public.pr_recalc(s.id);
 insert into public.hq_payroll_events(run_id,payslip_id,event_type,detail,actor) values (r.id,s.id,'line_removed',jsonb_build_object('kind',i.kind,'label',i.label,'amount',i.amount),auth.uid());
 return i.id;
end $$;

create or replace function public.pr_slip_remove(slip_ bigint, reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.hq_payslips; r public.hq_pay_runs;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot prepare pay runs.' using errcode='42501'; end if;
 select * into s from public.hq_payslips where id=slip_; if not found then raise exception 'Payslip not found.'; end if;
 select * into r from public.hq_pay_runs where id=s.run_id for update;
 if r.status <> 'draft' then raise exception 'Only a draft pay run can be changed.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why this person is left out.'; end if;
 delete from public.hq_payslips where id=s.id;
 insert into public.hq_payroll_events(run_id,event_type,detail,actor) values (r.id,'payslip_removed',jsonb_build_object('profile_id',s.profile_id,'net',s.net,'reason',btrim(reason_)),auth.uid());
 return s.id;
end $$;

create or replace function public.pr_run_total(run_ bigint) returns numeric language sql stable security definer set search_path='' as $$
 select coalesce(sum(net),0) from public.hq_payslips where run_id=run_
$$;

create or replace function public.pr_set(run_ bigint, status_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_pay_runs; me uuid := auth.uid(); tot numeric; lim numeric; lbl text;
begin
 select * into r from public.hq_pay_runs where id=run_ for update; if not found then raise exception 'Pay run not found.'; end if;
 tot := public.pr_run_total(r.id); lbl := r.currency||' pay for '||public.pr_label(r.period);
 if status_ = 'submitted' then
  if not public.pr_can('prepare') or r.status <> 'draft' then raise exception 'Only a draft pay run can be sent for approval.'; end if;
  if not exists (select 1 from public.hq_payslips where run_id=r.id) then raise exception 'This pay run has no payslips.'; end if;
  -- rules may have changed since the run was drafted
  perform public.pr_recalc(s.id) from public.hq_payslips s where s.run_id=r.id;
  tot := public.pr_run_total(r.id);
  update public.hq_pay_runs set status='submitted', submitted_at=now(), updated_at=now(), prepared_by=me where id=r.id;
  perform public.nc_notify(x.id,'Pay run to approve: '||lbl,r.currency||' '||to_char(tot,'FM999G999G990.00')||' for '||(select count(*) from public.hq_payslips where run_id=r.id)||' people','Payroll','payroll','high')
   from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'payroll.approve')));
 elsif status_ = 'approved' then
  if not public.pr_can('approve') then raise exception 'You cannot approve pay runs.' using errcode='42501'; end if;
  if r.status <> 'submitted' then raise exception 'Only a pay run waiting for approval can be approved.'; end if;
  if r.prepared_by = me then raise exception 'Someone other than the preparer must approve this pay run.'; end if;
  select owner_above into lim from public.hq_payroll_settings where id=1;
  if not public.is_admin() and (r.currency <> 'GHS' or tot > lim) then
   raise exception 'This pay run is above the limit the owner set (GH₵%); only the owner can approve it.', to_char(lim,'FM999G999G990'); end if;
  update public.hq_pay_runs set status='approved', approved_by=me, approved_at=now(), updated_at=now() where id=r.id;
  perform public.nc_notify(r.prepared_by,'Pay run approved: '||lbl,'Pay each person, then mark their payslip paid.','Payroll','payroll','normal');
 elsif status_ = 'draft' then
  if not public.pr_can('approve') or r.status <> 'submitted' then raise exception 'Only a pay run waiting for approval can be sent back.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is sent back.'; end if;
  update public.hq_pay_runs set status='draft', updated_at=now() where id=r.id;
  perform public.nc_notify(r.prepared_by,'Pay run sent back: '||lbl,btrim(note_),'Payroll','payroll','normal');
 elsif status_ = 'cancelled' then
  if not public.pr_can('prepare') or r.status not in ('draft','submitted') then raise exception 'Only a pay run that is not approved can be cancelled.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
  update public.hq_pay_runs set status='cancelled', note=left(btrim(note_),500), updated_at=now() where id=r.id;
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_payroll_events(run_id,event_type,detail,actor) values (r.id,status_,jsonb_build_object('total',tot,'note',left(coalesce(note_,''),300)),me);
 return r.id;
end $$;

-- Mark one payslip paid (after paying by MoMo or bank outside HQ). A GHS payment becomes an approved business expense.
create or replace function public.pr_pay(slip_ bigint, ref_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.hq_payslips; r public.hq_pay_runs; me uuid := auth.uid(); eid bigint; nm text;
begin
 if not public.pr_can('prepare') then raise exception 'You cannot record pay.' using errcode='42501'; end if;
 select * into s from public.hq_payslips where id=slip_ for update; if not found then raise exception 'Payslip not found.'; end if;
 select * into r from public.hq_pay_runs where id=s.run_id for update;
 if r.status <> 'approved' then raise exception 'Only an approved pay run can be paid.'; end if;
 if s.paid_at is not null then raise exception 'This payslip is already paid.'; end if;
 if char_length(btrim(coalesce(ref_,''))) < 3 then raise exception 'Enter the payment reference (MoMo or bank).'; end if;
 select coalesce(nullif(name,''),email) into nm from public.profiles where id=s.profile_id;
 if r.currency = 'GHS' and s.net > 0 then
  insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by,decided_by,decided_at,decision_note)
   values (current_date,'Payroll',s.net,left('Pay for '||public.pr_label(r.period)||' · '||nm||' · '||btrim(ref_),500),'business','approved',me,r.approved_by,now(),'Approved with pay run '||r.id)
   returning id into eid;
 end if;
 update public.hq_payslips set paid_at=now(), paid_by=me, pay_ref=left(btrim(ref_),120), expense_id=eid where id=s.id;
 if not exists (select 1 from public.hq_payslips where run_id=r.id and paid_at is null) then
  update public.hq_pay_runs set status='paid', updated_at=now() where id=r.id;
 end if;
 perform public.sm_log('Payroll','pay_paid',s.id::text,jsonb_build_object('run',r.id,'net',s.net,'currency',r.currency));
 insert into public.hq_payroll_events(run_id,payslip_id,event_type,detail,actor) values (r.id,s.id,'paid',jsonb_build_object('net',s.net,'ref',left(btrim(ref_),120)),me);
 perform public.nc_notify(s.profile_id,'Your pay for '||public.pr_label(r.period)||' is paid',r.currency||' '||to_char(s.net,'FM999G999G990.00')||' · your payslip is in Payroll','Payroll','payroll','normal');
 return s.id;
end $$;

create or replace function public.pr_rules_save(rule_id_ bigint, name_ text, side_ text, rate_ numeric, cap_ numeric, active_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare rid bigint;
begin
 if not public.is_admin() then raise exception 'Only the owner sets deduction rules.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 80 then raise exception 'Name the rule.'; end if;
 if side_ not in ('employee','employer') then raise exception 'Choose who pays it.'; end if;
 if rate_ is null or rate_ < 0 or rate_ > 100 then raise exception 'Enter a rate between 0 and 100 percent.'; end if;
 if rule_id_ is null then
  insert into public.hq_pay_rules(name,side,rate_pct,cap,active,updated_by) values (btrim(name_),side_,rate_,cap_,coalesce(active_,false),auth.uid()) returning id into rid;
 else
  update public.hq_pay_rules set name=btrim(name_),side=side_,rate_pct=rate_,cap=cap_,active=coalesce(active_,false),updated_by=auth.uid(),updated_at=now() where id=rule_id_ returning id into rid;
  if rid is null then raise exception 'Rule not found.'; end if;
 end if;
 perform public.pr_recalc(s.id) from public.hq_payslips s join public.hq_pay_runs r on r.id=s.run_id where r.status='draft';
 insert into public.hq_payroll_events(event_type,detail,actor) values ('rule_saved',jsonb_build_object('rule',rid,'name',btrim(name_),'side',side_,'rate',rate_,'cap',cap_,'active',coalesce(active_,false)),auth.uid());
 return rid;
end $$;

create or replace function public.pr_settings_save(owner_above_ numeric) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner sets the approval limit.' using errcode='42501'; end if;
 if owner_above_ is null or owner_above_ < 0 then raise exception 'Enter a limit of zero or more.'; end if;
 update public.hq_payroll_settings set owner_above=round(owner_above_,2), updated_by=auth.uid(), updated_at=now() where id=1;
 insert into public.hq_payroll_events(event_type,detail,actor) values ('limit_saved',jsonb_build_object('owner_above',round(owner_above_,2)),auth.uid());
 return true;
end $$;

create or replace function public.pr_slip_json(s public.hq_payslips) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',s.id,'run_id',s.run_id,'profile_id',s.profile_id,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=s.profile_id),
  'job_title',s.job_title,'basic',s.basic,'basis',s.basis,'gross',s.gross,'deductions',s.deductions,'employer',s.employer,'net',s.net,
  'paid_at',s.paid_at,'pay_ref',s.pay_ref,
  'items',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'kind',i.kind,'label',i.label,'amount',i.amount,'rule',i.rule_id is not null) order by i.kind, i.id),'[]'::jsonb) from public.hq_payslip_items i where i.payslip_id=s.id))
$$;

create or replace function public.pr_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.pr_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_view',v,'can_prepare',public.pr_can('prepare'),'can_approve',public.pr_can('approve'),
  'mine',(select coalesce(jsonb_agg(public.pr_slip_json(s) || jsonb_build_object('period',r.period,'currency',r.currency,'status',r.status) order by r.period desc),'[]'::jsonb)
     from public.hq_payslips s join public.hq_pay_runs r on r.id=s.run_id where s.profile_id=me and r.status in ('approved','paid')),
  'runs',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'period',r.period,'label',public.pr_label(r.period),'currency',r.currency,'status',r.status,'note',r.note,
      'prepared_by',r.prepared_by,'preparer',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.prepared_by),
      'approver',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.approved_by),'submitted_at',r.submitted_at,'approved_at',r.approved_at,'created_at',r.created_at,
      'total',public.pr_run_total(r.id),'gross',(select coalesce(sum(gross),0) from public.hq_payslips where run_id=r.id),'employer',(select coalesce(sum(employer),0) from public.hq_payslips where run_id=r.id),
      'people',(select count(*) from public.hq_payslips where run_id=r.id),'unpaid',(select count(*) from public.hq_payslips where run_id=r.id and paid_at is null),
      'can_approve',r.status='submitted' and public.pr_can('approve') and r.prepared_by <> me,
      'slips',(select coalesce(jsonb_agg(public.pr_slip_json(s) order by s.job_title, s.id),'[]'::jsonb) from public.hq_payslips s where s.run_id=r.id)) order by r.period desc, r.id desc),'[]'::jsonb)
     from (select * from public.hq_pay_runs order by period desc, id desc limit 24) r) else '[]'::jsonb end,
  'no_pay',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb)
     from public.profiles p where p.role='staff' and public.is_active_staff_profile(p.id)
      and not exists (select 1 from public.employment_contracts k where k.profile_id=p.id and k.status='active' and k.pay_amount is not null)) else '[]'::jsonb end,
  'currencies',(select coalesce(jsonb_agg(distinct currency),'["GHS"]'::jsonb) from public.employment_contracts where status='active' and currency is not null),
  'rules',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'side',side,'rate_pct',rate_pct,'cap',cap,'active',active) order by id),'[]'::jsonb) from public.hq_pay_rules) else '[]'::jsonb end,
  'owner_above',(select owner_above from public.hq_payroll_settings where id=1),
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'run',e.run_id,'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_payroll_events order by created_at desc limit 40) e) else '[]'::jsonb end);
end $$;

create or replace function public.ny_payroll() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Payroll','kind','decide','title','Approve pay run: '||r.currency||' '||public.pr_label(r.period),
     'meta',r.currency||' '||to_char(public.pr_run_total(r.id),'FM999G999G990.00')||' · by '||coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.prepared_by),''),
     'since',r.submitted_at,'link','payroll'))
   from public.hq_pay_runs r where r.status='submitted' and public.pr_can('approve') and r.prepared_by <> (select auth.uid())),'[]'::jsonb)
 || coalesce((select jsonb_agg(jsonb_build_object('app','Payroll','kind','do','title','Pay and mark paid: '||r.currency||' '||public.pr_label(r.period),
     'meta',(select count(*) from public.hq_payslips where run_id=r.id and paid_at is null)||' payslip(s) not yet paid','since',r.approved_at,'link','payroll'))
   from public.hq_pay_runs r where r.status='approved' and public.pr_can('prepare')),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_payroll',8);

-- ======================================================================= App 9
create table public.hq_vehicles(
 id bigint generated always as identity primary key,
 plate text not null check (char_length(btrim(plate)) between 2 and 20),
 kind text not null default 'motorbike' check (kind in ('motorbike','car','van','truck','tricycle','other')),
 make_model text not null default '' check (char_length(make_model) <= 80),
 status text not null default 'active' check (status in ('active','repair','retired')),
 assigned_to uuid references public.profiles(id) on delete set null,
 odometer int not null default 0 check (odometer >= 0),
 insurance_until date, roadworthy_until date,
 next_service_on date, next_service_km int check (next_service_km is null or next_service_km > 0),
 notes text not null default '' check (char_length(notes) <= 500),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index hq_vehicles_plate_idx on public.hq_vehicles(upper(regexp_replace(plate,'\s','','g')));

create table public.hq_vehicle_logs(
 id bigint generated always as identity primary key,
 vehicle_id bigint not null references public.hq_vehicles(id) on delete restrict,
 kind text not null check (kind in ('fuel','mileage','service','repair','incident')),
 day date not null default current_date,
 odometer int check (odometer is null or odometer >= 0),
 litres numeric(8,2) check (litres is null or litres > 0),
 amount numeric(12,2) check (amount is null or amount > 0),
 note text not null default '' check (char_length(note) <= 300),
 expense_id bigint references public.exp_expenses(id) on delete set null,
 recorded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now());
create index hq_vehicle_logs_vehicle_idx on public.hq_vehicle_logs(vehicle_id, day desc);

create table public.hq_driver_licences(
 profile_id uuid primary key references public.profiles(id) on delete cascade,
 classes text not null default '' check (char_length(classes) <= 40),
 expires_on date not null,
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now());

create table public.hq_fleet_events(
 id bigint generated always as identity primary key,
 vehicle_id bigint references public.hq_vehicles(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_fleet_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Fleet history cannot be changed.'; end $$;
create trigger hq_fleet_events_immutable before update or delete on public.hq_fleet_events for each row execute function public.hq_fleet_immutable();
create trigger hq_vehicle_logs_immutable before update or delete on public.hq_vehicle_logs for each row execute function public.hq_fleet_immutable();

alter table public.hq_delivery_jobs add column vehicle_id bigint references public.hq_vehicles(id) on delete set null;

alter table public.hq_vehicles enable row level security;
alter table public.hq_vehicle_logs enable row level security;
alter table public.hq_driver_licences enable row level security;
alter table public.hq_fleet_events enable row level security;
revoke all on public.hq_vehicles, public.hq_vehicle_logs, public.hq_driver_licences, public.hq_fleet_events from public, anon, authenticated;
revoke all on sequence public.hq_vehicles_id_seq, public.hq_vehicle_logs_id_seq, public.hq_fleet_events_id_seq from public, anon, authenticated;

create or replace function public.fl_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('fleet.view') or public.has_permission('fleet.manage')
  when 'manage' then public.has_permission('fleet.manage') else false end)
$$;

create or replace function public.fl_vehicle_save(vehicle_id_ bigint, plate_ text, kind_ text, make_model_ text, status_ text, odometer_ int,
  insurance_until_ date, roadworthy_until_ date, next_service_on_ date, next_service_km_ int, notes_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare v public.hq_vehicles; vid bigint;
begin
 if not public.fl_can('manage') then raise exception 'You cannot manage vehicles.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(plate_,''))) not between 2 and 20 then raise exception 'Enter the number plate.'; end if;
 if kind_ not in ('motorbike','car','van','truck','tricycle','other') then raise exception 'Choose the kind of vehicle.'; end if;
 if status_ not in ('active','repair','retired') then raise exception 'Choose the status.'; end if;
 if exists (select 1 from public.hq_vehicles where upper(regexp_replace(plate,'\s','','g'))=upper(regexp_replace(plate_,'\s','','g')) and id is distinct from vehicle_id_) then raise exception 'A vehicle with this plate is already listed.'; end if;
 if vehicle_id_ is null then
  insert into public.hq_vehicles(plate,kind,make_model,status,odometer,insurance_until,roadworthy_until,next_service_on,next_service_km,notes,created_by)
   values (upper(btrim(plate_)),kind_,coalesce(btrim(make_model_),''),status_,greatest(coalesce(odometer_,0),0),insurance_until_,roadworthy_until_,next_service_on_,next_service_km_,coalesce(btrim(notes_),''),auth.uid()) returning id into vid;
  insert into public.hq_fleet_events(vehicle_id,event_type,detail,actor) values (vid,'added',jsonb_build_object('plate',upper(btrim(plate_)),'kind',kind_),auth.uid());
 else
  select * into v from public.hq_vehicles where id=vehicle_id_ for update; if not found then raise exception 'Vehicle not found.'; end if;
  if coalesce(odometer_,v.odometer) < v.odometer then raise exception 'The odometer cannot go back (it reads % km).', v.odometer; end if;
  update public.hq_vehicles set plate=upper(btrim(plate_)),kind=kind_,make_model=coalesce(btrim(make_model_),''),status=status_,odometer=coalesce(odometer_,v.odometer),
    insurance_until=insurance_until_,roadworthy_until=roadworthy_until_,next_service_on=next_service_on_,next_service_km=next_service_km_,notes=coalesce(btrim(notes_),''),
    assigned_to=case when status_='retired' then null else v.assigned_to end,updated_at=now() where id=v.id returning id into vid;
  insert into public.hq_fleet_events(vehicle_id,event_type,detail,actor) values (vid,'updated',jsonb_build_object('status',status_,'insurance_until',insurance_until_,'roadworthy_until',roadworthy_until_,'next_service_on',next_service_on_),auth.uid());
 end if;
 return vid;
end $$;

create or replace function public.fl_assign(vehicle_id_ bigint, driver_ uuid) returns bigint language plpgsql security definer set search_path='' as $$
declare v public.hq_vehicles;
begin
 if not public.fl_can('manage') then raise exception 'You cannot manage vehicles.' using errcode='42501'; end if;
 select * into v from public.hq_vehicles where id=vehicle_id_ for update; if not found then raise exception 'Vehicle not found.'; end if;
 if v.status = 'retired' then raise exception 'A retired vehicle cannot be assigned.'; end if;
 if driver_ is not null and not public.is_active_staff_profile(driver_) then raise exception 'Choose an active team member.'; end if;
 update public.hq_vehicles set assigned_to=driver_, updated_at=now() where id=v.id;
 insert into public.hq_fleet_events(vehicle_id,event_type,detail,actor) values (v.id,'assigned',jsonb_build_object('from',v.assigned_to,'to',driver_),auth.uid());
 if driver_ is not null then
  perform public.nc_notify(driver_,'Vehicle assigned to you: '||v.plate,'Log fuel and mileage for it in Fleet.','Fleet Management','fleet','normal');
 end if;
 return v.id;
end $$;

-- A log line by a fleet manager or the vehicle's own driver. Fuel and repair costs go to Expenses for approval.
create or replace function public.fl_log_add(vehicle_id_ bigint, kind_ text, day_ date, odometer_ int, litres_ numeric, amount_ numeric, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare v public.hq_vehicles; me uuid := auth.uid(); lid bigint; eid bigint;
begin
 select * into v from public.hq_vehicles where id=vehicle_id_ for update; if not found then raise exception 'Vehicle not found.'; end if;
 if not (public.fl_can('manage') or (public.is_staff() and v.assigned_to = me)) then raise exception 'Only a fleet manager or this vehicle''s driver can log it.' using errcode='42501'; end if;
 if v.status = 'retired' then raise exception 'This vehicle is retired.'; end if;
 if kind_ not in ('fuel','mileage','service','repair','incident') then raise exception 'Choose what to log.'; end if;
 if day_ is null or day_ > current_date or day_ < current_date - 60 then raise exception 'Choose a date in the last 60 days.'; end if;
 if odometer_ is not null and odometer_ < v.odometer then raise exception 'The odometer cannot go back (it reads % km).', v.odometer; end if;
 if kind_ = 'mileage' and odometer_ is null then raise exception 'Enter the odometer reading.'; end if;
 if kind_ = 'fuel' and (amount_ is null or amount_ <= 0) then raise exception 'Enter what the fuel cost.'; end if;
 if kind_ in ('incident','repair') and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what happened.'; end if;
 if amount_ is not null and amount_ > 0 and kind_ in ('fuel','service','repair') then
  insert into public.exp_expenses(day,category,amount,note,ownership,status,recorded_by)
   values (day_,case kind_ when 'fuel' then 'Fuel' else 'Vehicle repair' end,round(amount_,2),left(v.plate||' · '||kind_||coalesce(' · '||nullif(btrim(note_),''),''),500),'business','pending',me) returning id into eid;
 end if;
 insert into public.hq_vehicle_logs(vehicle_id,kind,day,odometer,litres,amount,note,expense_id,recorded_by)
  values (v.id,kind_,day_,odometer_,litres_,round(amount_,2),coalesce(btrim(note_),''),eid,me) returning id into lid;
 if odometer_ is not null then update public.hq_vehicles set odometer=odometer_, updated_at=now() where id=v.id; end if;
 if kind_ = 'incident' then
  perform public.nc_notify(x.id,'Vehicle incident: '||v.plate,left(btrim(note_),200),'Fleet Management','fleet','high')
   from public.profiles x where x.id <> me and (x.role='admin' or (x.role='staff' and public.has_permission_for(x.id,'fleet.manage')));
 end if;
 return lid;
end $$;

create or replace function public.fl_licence_save(profile_ uuid, classes_ text, expires_on_ date) returns uuid language plpgsql security definer set search_path='' as $$
begin
 if not public.fl_can('manage') then raise exception 'You cannot manage drivers.' using errcode='42501'; end if;
 if not public.is_active_staff_profile(profile_) then raise exception 'Choose an active team member.'; end if;
 if expires_on_ is null then raise exception 'Enter when the licence expires.'; end if;
 insert into public.hq_driver_licences(profile_id,classes,expires_on,updated_by) values (profile_,left(coalesce(btrim(classes_),''),40),expires_on_,auth.uid())
  on conflict (profile_id) do update set classes=excluded.classes, expires_on=excluded.expires_on, updated_by=excluded.updated_by, updated_at=now();
 insert into public.hq_fleet_events(event_type,detail,actor) values ('licence_saved',jsonb_build_object('profile_id',profile_,'expires_on',expires_on_),auth.uid());
 return profile_;
end $$;

create or replace function public.fl_link_delivery(job_ bigint, vehicle_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not (public.fl_can('manage') or public.has_permission('deliveries.manage') or public.is_admin()) then raise exception 'You cannot change deliveries.' using errcode='42501'; end if;
 if vehicle_id_ is not null and not exists (select 1 from public.hq_vehicles where id=vehicle_id_ and status <> 'retired') then raise exception 'Choose a vehicle in use.'; end if;
 update public.hq_delivery_jobs set vehicle_id=vehicle_id_, updated_at=now() where id=job_;
 if not found then raise exception 'Delivery not found.'; end if;
 insert into public.hq_fleet_events(vehicle_id,event_type,detail,actor) values (vehicle_id_,'delivery_linked',jsonb_build_object('delivery',job_),auth.uid());
 return job_;
end $$;

-- What a reminder needs: the things due within the window.
create or replace function public.fl_due(v public.hq_vehicles, days_ int) returns text[] language sql stable set search_path='' as $$
 select array_remove(array[
   case when v.insurance_until is not null and v.insurance_until <= current_date + days_ then 'insurance '||case when v.insurance_until < current_date then 'expired '||to_char(v.insurance_until,'DD Mon') else 'ends '||to_char(v.insurance_until,'DD Mon') end end,
   case when v.roadworthy_until is not null and v.roadworthy_until <= current_date + days_ then 'roadworthiness '||case when v.roadworthy_until < current_date then 'expired '||to_char(v.roadworthy_until,'DD Mon') else 'ends '||to_char(v.roadworthy_until,'DD Mon') end end,
   case when v.next_service_on is not null and v.next_service_on <= current_date + least(days_,7) then 'service due '||to_char(v.next_service_on,'DD Mon') end,
   case when v.next_service_km is not null and v.odometer >= v.next_service_km - 200 then 'service due at '||v.next_service_km||' km (now '||v.odometer||')' end], null)
$$;

create or replace function public.fl_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.fl_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'can_view',v,'can_manage',public.fl_can('manage'),'owner',public.is_admin(),
  'vehicles',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'plate',x.plate,'kind',x.kind,'make_model',x.make_model,'status',x.status,'assigned_to',x.assigned_to,
      'driver',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=x.assigned_to),'odometer',x.odometer,'insurance_until',x.insurance_until,
      'roadworthy_until',x.roadworthy_until,'next_service_on',x.next_service_on,'next_service_km',x.next_service_km,'notes',x.notes,'due',to_jsonb(public.fl_due(x,14)),
      'fuel_30d',(select coalesce(sum(amount),0) from public.hq_vehicle_logs l where l.vehicle_id=x.id and l.kind='fuel' and l.day > current_date - 30),
      'deliveries_30d',(select count(*) from public.hq_delivery_jobs d where d.vehicle_id=x.id and d.created_at > now() - interval '30 days'),
      'logs',(select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'kind',l.kind,'day',l.day,'odometer',l.odometer,'litres',l.litres,'amount',l.amount,'note',l.note,
          'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=l.recorded_by),
          'expense_status',(select e.status from public.exp_expenses e where e.id=l.expense_id)) order by l.day desc, l.id desc),'[]'::jsonb)
         from (select * from public.hq_vehicle_logs where vehicle_id=x.id order by day desc, id desc limit 30) l)) order by x.status, x.plate),'[]'::jsonb)
     from public.hq_vehicles x where v or x.assigned_to=me),
  'licences',case when v then (select coalesce(jsonb_agg(jsonb_build_object('profile_id',d.profile_id,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=d.profile_id),
      'classes',d.classes,'expires_on',d.expires_on) order by d.expires_on),'[]'::jsonb) from public.hq_driver_licences d)
     else (select coalesce(jsonb_agg(jsonb_build_object('profile_id',d.profile_id,'classes',d.classes,'expires_on',d.expires_on)),'[]'::jsonb) from public.hq_driver_licences d where d.profile_id=me) end,
  'staff',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb)
     from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'deliveries',case when public.fl_can('manage') then (select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'reference',d.reference,'recipient',d.recipient_name,'date',d.scheduled_date,'rider',d.rider_name,'vehicle_id',d.vehicle_id) order by d.created_at desc),'[]'::jsonb)
     from (select * from public.hq_delivery_jobs order by created_at desc limit 30) d) else '[]'::jsonb end,
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'vehicle',(select plate from public.hq_vehicles where id=e.vehicle_id),
      'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_fleet_events order by created_at desc limit 30) e) else '[]'::jsonb end);
end $$;

-- Whether this person drives a company vehicle (for their workspace button).
create or replace function public.fl_mine() returns int language sql stable security definer set search_path='' as $$
 select count(*)::int from public.hq_vehicles where assigned_to=(select auth.uid()) and status <> 'retired'
$$;

create or replace function public.ny_fleet() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Fleet Management','kind','check','title','Vehicle '||x.plate||': '||array_to_string(public.fl_due(x,14),', '),
     'meta',coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=x.assigned_to),'No driver'),'since',now(),'link','fleet'))
   from public.hq_vehicles x where x.status <> 'retired' and cardinality(public.fl_due(x,14)) > 0
     and (public.fl_can('manage') or x.assigned_to=(select auth.uid()))),'[]'::jsonb)
 || coalesce((select jsonb_agg(jsonb_build_object('app','Fleet Management','kind','check','title','Driving licence '||case when d.expires_on < current_date then 'expired' else 'ends' end||': '||coalesce(nullif(p.name,''),p.email),
     'meta','Expires '||to_char(d.expires_on,'DD Mon YYYY'),'since',now(),'link','fleet'))
   from public.hq_driver_licences d join public.profiles p on p.id=d.profile_id
   where d.expires_on <= current_date + 30 and (public.fl_can('manage') or d.profile_id=(select auth.uid()))),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_fleet',9);

-- ======================================================================= access
revoke all on function public.hq_payroll_events_immutable(), public.hq_payslips_guard(), public.pr_can(text), public.pr_monthly(public.employment_contracts),
  public.pr_recalc(bigint), public.pr_label(date), public.pr_run_total(bigint), public.pr_slip_json(public.hq_payslips), public.ny_payroll(),
  public.hq_fleet_immutable(), public.fl_can(text), public.fl_due(public.hq_vehicles,int), public.ny_fleet() from public, anon, authenticated;
revoke all on function public.pr_create(date,text), public.pr_slip_edit(bigint,numeric,text), public.pr_item_add(bigint,text,text,numeric), public.pr_item_remove(bigint),
  public.pr_slip_remove(bigint,text), public.pr_set(bigint,text,text), public.pr_pay(bigint,text), public.pr_rules_save(bigint,text,text,numeric,numeric,boolean),
  public.pr_settings_save(numeric), public.pr_context(),
  public.fl_vehicle_save(bigint,text,text,text,text,int,date,date,date,int,text), public.fl_assign(bigint,uuid), public.fl_log_add(bigint,text,date,int,numeric,numeric,text),
  public.fl_licence_save(uuid,text,date), public.fl_link_delivery(bigint,bigint), public.fl_context(), public.fl_mine() from public, anon;
grant execute on function public.pr_create(date,text), public.pr_slip_edit(bigint,numeric,text), public.pr_item_add(bigint,text,text,numeric), public.pr_item_remove(bigint),
  public.pr_slip_remove(bigint,text), public.pr_set(bigint,text,text), public.pr_pay(bigint,text), public.pr_rules_save(bigint,text,text,numeric,numeric,boolean),
  public.pr_settings_save(numeric), public.pr_context(),
  public.fl_vehicle_save(bigint,text,text,text,text,int,date,date,date,int,text), public.fl_assign(bigint,uuid), public.fl_log_add(bigint,text,date,int,numeric,numeric,text),
  public.fl_licence_save(uuid,text,date), public.fl_link_delivery(bigint,bigint), public.fl_context(), public.fl_mine() to authenticated;
