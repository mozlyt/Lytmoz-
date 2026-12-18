-- Wave A, release 1: App 79 Partners & Franchises and App 78 Data Import & Export, plus an extensible "Needs you".
-- Rebuilt from drafts #111 and #110 on current main (owner approved the Wave A spec, 18 Dec 2026):
--  * the owner is admitted (is_staff, B1), keys are registered to their apps, partners.manage is reused (B4);
--  * commissions are recorded "pending" and decided by someone other than the recorder (separation of duties);
--  * a partner can be linked to an HQ seller, so their Point of Sale figures show on the partner record;
--  * Data Import & Export: permission-checked exports per dataset, and owner-only imports into checked destinations
--    (products, customers, stock, sales, debt payments, hand-ins, savings, expenses, starting cash) with a dry run first,
--    duplicates caught, and all rows saved together or none.
--  * needs_you() now also reads a registry of extra sources, so later apps add their own items without rewriting it.
begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('partners.view','View the partner network',79,'normal'),
 ('partners.manage','Manage franchises, marketers, distributors and farmers who sell',79,'normal'),
 ('partners.commission','Record and decide partner commission entries',79,'sensitive'),
 ('data.export','Download records of the apps you can see',78,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ---------- App 79 ----------
create table public.hq_partners(
 id bigint generated always as identity primary key,
 partner_code text not null unique check (partner_code ~ '^[A-Z0-9][A-Z0-9._-]{1,31}$'),
 name text not null check (char_length(btrim(name)) between 2 and 160),
 kind text not null check (kind in ('franchise','distributor','reseller','marketer','affiliate')),
 parent_partner_id bigint references public.hq_partners(id) on delete restrict,
 profile_id uuid unique references public.profiles(id) on delete set null,
 contact_name text not null default '' check (char_length(contact_name) <= 140),
 email text check (email is null or (char_length(email) <= 254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 phone text not null default '' check (char_length(phone) <= 40),
 territory text not null default '' check (char_length(territory) <= 160),
 agreement_status text not null default 'pending' check (agreement_status in ('pending','active','expired','terminated')),
 status text not null default 'prospect' check (status in ('prospect','active','paused','closed')),
 commission_rate numeric(6,3) not null default 0 check (commission_rate between 0 and 100),
 start_date date, end_date date,
 notes text not null default '' check (char_length(notes) <= 2000),
 created_by uuid references public.profiles(id) on delete set null,
 updated_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (parent_partner_id is null or parent_partner_id <> id),
 check (end_date is null or start_date is null or end_date >= start_date));
create index hq_partners_parent_idx on public.hq_partners(parent_partner_id);

create table public.hq_partner_commissions(
 id bigint generated always as identity primary key,
 partner_id bigint not null references public.hq_partners(id) on delete restrict,
 reference text not null check (char_length(btrim(reference)) between 2 and 160),
 description text not null default '' check (char_length(description) <= 500),
 amount numeric(12,2) not null check (amount > 0),
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 entry_type text not null check (entry_type in ('earned','adjustment','reversal')),
 state text not null default 'pending' check (state in ('pending','approved','paid','void')),
 period_start date, period_end date,
 recorded_by uuid not null references public.profiles(id),
 decided_by uuid references public.profiles(id), decided_at timestamptz, decision_note text,
 paid_by uuid references public.profiles(id), paid_at timestamptz,
 created_at timestamptz not null default now(),
 check (period_end is null or period_start is null or period_end >= period_start));
create index hq_partner_commissions_partner_idx on public.hq_partner_commissions(partner_id, created_at desc);

create table public.hq_partner_events(
 id bigint generated always as identity primary key,
 partner_id bigint references public.hq_partners(id) on delete set null,
 commission_id bigint references public.hq_partner_commissions(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());

-- A commission is never deleted and its amount never changes; only its state moves forward (pending -> approved/void, approved -> paid/void).
create or replace function public.hq_partner_commission_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'A commission entry cannot be deleted; void it instead.'; end if;
 if (new.partner_id,new.reference,new.description,new.amount,new.currency,new.entry_type,new.period_start,new.period_end,new.recorded_by,new.created_at)
    is distinct from (old.partner_id,old.reference,old.description,old.amount,old.currency,old.entry_type,old.period_start,old.period_end,old.recorded_by,old.created_at)
 then raise exception 'A commission entry cannot be changed, only decided.'; end if;
 if not ((old.state='pending' and new.state in ('approved','void')) or (old.state='approved' and new.state in ('paid','void'))) then
  raise exception 'A commission cannot move from % to %.', old.state, new.state; end if;
 return new;
end $$;
create trigger hq_partner_commissions_guard before update or delete on public.hq_partner_commissions for each row execute function public.hq_partner_commission_guard();
create or replace function public.hq_partner_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Partner history cannot be changed.'; end $$;
create trigger hq_partner_events_immutable before update or delete on public.hq_partner_events for each row execute function public.hq_partner_events_immutable();

alter table public.hq_partners enable row level security;
alter table public.hq_partner_commissions enable row level security;
alter table public.hq_partner_events enable row level security;
revoke all on public.hq_partners, public.hq_partner_commissions, public.hq_partner_events from public, anon, authenticated;
revoke all on sequence public.hq_partners_id_seq, public.hq_partner_commissions_id_seq, public.hq_partner_events_id_seq from public, anon, authenticated;

create or replace function public.pf_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('partners.view') or public.has_permission('partners.manage') or public.has_permission('partners.commission')
  when 'manage' then public.has_permission('partners.manage')
  when 'commission' then public.has_permission('partners.commission')
  when 'pay' then public.has_permission('finance.approve')
  else false end)
$$;

create or replace function public.partners_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); cm boolean := public.pf_can('manage'); cc boolean := public.pf_can('commission'); cp boolean := public.pf_can('pay');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not public.pf_can('view') then raise exception 'You cannot open Partners & Franchises.' using errcode='42501'; end if;
 return jsonb_build_object('me', me, 'can_manage', cm, 'can_commission', cc, 'can_pay', cp, 'owner', public.is_admin(),
  'partners', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'partner_code',p.partner_code,'name',p.name,'kind',p.kind,
     'parent_partner_id',p.parent_partner_id,'parent_name',pa.name,'profile_id',p.profile_id,
     'profile_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.profile_id),
     'contact_name',p.contact_name,'email',p.email,'phone',p.phone,'territory',p.territory,'agreement_status',p.agreement_status,'status',p.status,
     'commission_rate',p.commission_rate,'start_date',p.start_date,'end_date',p.end_date,'notes',case when cm then p.notes else '' end,
     'children',(select count(*) from public.hq_partners c where c.parent_partner_id=p.id),
     'sales_month',case when p.profile_id is not null then (select coalesce(sum(qty*price),0) from public.pos_sales s where s.seller=p.profile_id and s.day >= date_trunc('month',current_date)::date) end,
     'money',case when p.profile_id is not null and (cm or cc) then public.sm_seller_money(p.profile_id) end,
     'commission_totals',coalesce((select jsonb_object_agg(x.currency,x.total) from (select c.currency,sum(case when c.entry_type='reversal' then -c.amount else c.amount end) total
        from public.hq_partner_commissions c where c.partner_id=p.id and c.state in ('approved','paid') group by c.currency) x),'{}'::jsonb),
     'created_at',p.created_at,'updated_at',p.updated_at) order by p.name),'[]'::jsonb)
     from public.hq_partners p left join public.hq_partners pa on pa.id=p.parent_partner_id),
  'commissions', case when cc or cm or cp then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'partner_id',c.partner_id,'partner_name',p.name,'reference',c.reference,
     'description',c.description,'amount',c.amount,'currency',c.currency,'entry_type',c.entry_type,'state',c.state,'period_start',c.period_start,'period_end',c.period_end,
     'by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=c.recorded_by),
     'decided_by_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=c.decided_by),'decision_note',c.decision_note,
     'can_decide', c.state='pending' and cc and c.recorded_by is distinct from me,
     'can_pay', c.state='approved' and cp and c.recorded_by is distinct from me,
     'created_at',c.created_at) order by c.created_at desc),'[]'::jsonb) from public.hq_partner_commissions c join public.hq_partners p on p.id=c.partner_id) else '[]'::jsonb end,
  'events', (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'partner',p.name,'event',e.event_type,'detail',e.detail,
     'actor',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_partner_events order by created_at desc limit 80) e left join public.hq_partners p on p.id=e.partner_id),
  'sellers', case when cm then (select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'name',coalesce(nullif(x.name,''),x.email)) order by x.name),'[]'::jsonb)
     from public.profiles x where x.role in ('admin','staff') and public.has_permission_for(x.id,'pos.sell')) else '[]'::jsonb end);
end $$;

create or replace function public.partners_save(partner_id_ bigint, partner_code_ text, name_ text, kind_ text, parent_partner_id_ bigint, contact_name_ text, email_ text,
  phone_ text, territory_ text, agreement_status_ text, status_ text, commission_rate_ numeric, start_date_ date, end_date_ date, notes_ text, profile_id_ uuid default null)
returns bigint language plpgsql security definer set search_path='' as $$
declare oid bigint; code text := upper(btrim(coalesce(partner_code_,'')));
begin
 if not public.pf_can('manage') then raise exception 'You cannot manage partners.' using errcode='42501'; end if;
 if code !~ '^[A-Z0-9][A-Z0-9._-]{1,31}$' then raise exception 'Use a partner code of 2 to 32 letters, numbers, dots or dashes.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 160 then raise exception 'Enter the partner name.'; end if;
 if kind_ not in ('franchise','distributor','reseller','marketer','affiliate') then raise exception 'Choose the kind of partner.'; end if;
 if agreement_status_ not in ('pending','active','expired','terminated') or status_ not in ('prospect','active','paused','closed') then raise exception 'Choose the status.'; end if;
 if commission_rate_ is null or commission_rate_ not between 0 and 100 then raise exception 'The commission rate must be between 0 and 100.'; end if;
 if nullif(btrim(coalesce(email_,'')),'') is not null and btrim(email_) !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Check the email address.'; end if;
 if end_date_ is not null and start_date_ is not null and end_date_ < start_date_ then raise exception 'The end date is before the start date.'; end if;
 if parent_partner_id_ is not null and (parent_partner_id_ = partner_id_ or not exists (select 1 from public.hq_partners where id=parent_partner_id_ and status<>'closed')) then raise exception 'Choose a valid parent partner.'; end if;
 if partner_id_ is not null and parent_partner_id_ is not null and exists (with recursive d(id) as (select id from public.hq_partners where parent_partner_id=partner_id_
    union all select p.id from public.hq_partners p join d on p.parent_partner_id=d.id) select 1 from d where id=parent_partner_id_) then
  raise exception 'A partner cannot be placed under one of its own partners.'; end if;
 if profile_id_ is not null and not public.has_permission_for(profile_id_,'pos.sell') then raise exception 'Link only a team member who sells in Point of Sale.'; end if;
 if partner_id_ is null then
  insert into public.hq_partners(partner_code,name,kind,parent_partner_id,profile_id,contact_name,email,phone,territory,agreement_status,status,commission_rate,start_date,end_date,notes,created_by,updated_by)
   values (code,btrim(name_),kind_,parent_partner_id_,profile_id_,btrim(coalesce(contact_name_,'')),nullif(btrim(email_),''),btrim(coalesce(phone_,'')),btrim(coalesce(territory_,'')),
           agreement_status_,status_,commission_rate_,start_date_,end_date_,coalesce(notes_,''),auth.uid(),auth.uid()) returning id into oid;
  insert into public.hq_partner_events(partner_id,event_type,detail,actor) values (oid,'partner_registered',jsonb_build_object('kind',kind_,'status',status_),auth.uid());
 else
  update public.hq_partners set partner_code=code,name=btrim(name_),kind=kind_,parent_partner_id=parent_partner_id_,profile_id=profile_id_,contact_name=btrim(coalesce(contact_name_,'')),
   email=nullif(btrim(email_),''),phone=btrim(coalesce(phone_,'')),territory=btrim(coalesce(territory_,'')),agreement_status=agreement_status_,status=status_,
   commission_rate=commission_rate_,start_date=start_date_,end_date=end_date_,notes=coalesce(notes_,''),updated_by=auth.uid(),updated_at=now() where id=partner_id_ returning id into oid;
  if oid is null then raise exception 'Partner not found.'; end if;
  insert into public.hq_partner_events(partner_id,event_type,detail,actor) values (oid,'partner_updated',jsonb_build_object('kind',kind_,'status',status_,'agreement',agreement_status_),auth.uid());
 end if;
 return oid;
end $$;

create or replace function public.partners_commission_add(partner_id_ bigint, reference_ text, description_ text, amount_ numeric, currency_ text, entry_type_ text, period_start_ date, period_end_ date)
returns bigint language plpgsql security definer set search_path='' as $$
declare oid bigint; p public.hq_partners; who text;
begin
 if not (public.pf_can('commission') or public.pf_can('manage')) then raise exception 'You cannot record partner commissions.' using errcode='42501'; end if;
 select * into p from public.hq_partners where id=partner_id_; if not found or p.status <> 'active' then raise exception 'Choose an active partner.'; end if;
 if char_length(btrim(coalesce(reference_,''))) not between 2 and 160 then raise exception 'Enter a reference.'; end if;
 if amount_ is null or amount_ <= 0 then raise exception 'Enter the amount.'; end if;
 if upper(coalesce(currency_,'')) !~ '^[A-Z]{3}$' then raise exception 'Use a 3-letter currency such as GHS.'; end if;
 if entry_type_ not in ('earned','adjustment','reversal') then raise exception 'Choose the kind of entry.'; end if;
 if period_end_ is not null and period_start_ is not null and period_end_ < period_start_ then raise exception 'The period ends before it starts.'; end if;
 insert into public.hq_partner_commissions(partner_id,reference,description,amount,currency,entry_type,period_start,period_end,recorded_by)
  values (partner_id_,btrim(reference_),coalesce(description_,''),amount_,upper(currency_),entry_type_,period_start_,period_end_,auth.uid()) returning id into oid;
 insert into public.hq_partner_events(partner_id,commission_id,event_type,detail,actor) values (partner_id_,oid,'commission_recorded',jsonb_build_object('amount',amount_,'currency',upper(currency_),'entry_type',entry_type_),auth.uid());
 who := coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=auth.uid()),'A team member');
 perform public.nc_notify(x.id,'Commission to decide: '||p.name,who||' · '||upper(currency_)||' '||to_char(amount_,'FM999999990.00')||' · '||btrim(reference_),'Partners & Franchises','partners','normal')
  from public.profiles x where x.role in ('admin','staff') and x.id <> auth.uid() and (x.role='admin' or public.has_permission_for(x.id,'partners.commission'));
 return oid;
end $$;

create or replace function public.partners_commission_decide(commission_id_ bigint, decision_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_partner_commissions;
begin
 select * into c from public.hq_partner_commissions where id=commission_id_ for update; if not found then raise exception 'Commission entry not found.'; end if;
 if decision_ not in ('approved','void','paid') then raise exception 'Choose approve, void or paid.'; end if;
 if decision_ = 'paid' then
  if not public.pf_can('pay') then raise exception 'Only someone who approves payments can mark a commission paid.' using errcode='42501'; end if;
 elsif not public.pf_can('commission') then raise exception 'You cannot decide partner commissions.' using errcode='42501'; end if;
 if c.recorded_by = auth.uid() then raise exception 'Someone else must decide a commission you recorded.'; end if;
 if decision_ = 'void' and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is voided.'; end if;
 if decision_ = 'paid' then
  update public.hq_partner_commissions set state='paid', paid_by=auth.uid(), paid_at=now() where id=c.id;
 else
  update public.hq_partner_commissions set state=decision_, decided_by=auth.uid(), decided_at=now(), decision_note=nullif(btrim(coalesce(note_,'')),'') where id=c.id;
 end if;
 insert into public.hq_partner_events(partner_id,commission_id,event_type,detail,actor) values (c.partner_id,c.id,'commission_'||decision_,jsonb_build_object('amount',c.amount,'currency',c.currency,'note',note_),auth.uid());
 perform public.nc_notify(c.recorded_by,'Commission '||decision_||': '||c.currency||' '||to_char(c.amount,'FM999999990.00'),c.reference||coalesce(' · '||nullif(btrim(note_),''),''),'Partners & Franchises','partners','normal');
 return c.id;
end $$;

-- ---------- extensible "Needs you" ----------
-- Each source is a function returning a jsonb array of items ({app,kind,title,meta,since,link}). Only migrations add sources.
create table public.hq_needs_sources(fn text primary key check (fn ~ '^public\.[a-z_]+$'), app_no int, added_at timestamptz not null default now());
alter table public.hq_needs_sources enable row level security;
revoke all on public.hq_needs_sources from public, anon, authenticated;

create or replace function public.ny_partners() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.pf_can('commission') or public.pf_can('pay') then coalesce((select jsonb_agg(jsonb_build_object('app','Partners & Franchises','kind','decide',
   'title',case when c.state='pending' then 'Commission: ' else 'Pay commission: ' end||c.currency||' '||to_char(c.amount,'FM999999990.00')||' · '||p.name,
   'meta',c.reference,'since',c.created_at,'link','partners'))
   from public.hq_partner_commissions c join public.hq_partners p on p.id=c.partner_id
  where c.recorded_by is distinct from auth.uid() and ((c.state='pending' and public.pf_can('commission')) or (c.state='approved' and public.pf_can('pay')))),'[]'::jsonb) else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_partners',79);

create or replace function public.needs_you()
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); items jsonb := '[]'::jsonb; g json; src text; extra jsonb;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  begin g := public.gov_my_approvals(); exception when others then g := '[]'::json; end;
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Approvals', 'kind', 'decide', 'title', 'Decide: ' || (x->>'title'),
      'meta', coalesce(x->>'requester', ''), 'since', x->>'created_at', 'link', 'av')) from json_array_elements(g) x), '[]'::jsonb);
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Time Off', 'kind', 'decide', 'title', 'Time off: ' || coalesce(p.name, 'staff member'),
      'meta', r.starts_on::text || ' to ' || r.ends_on::text, 'since', r.created_at, 'link', 'timeoff'))
      from public.leave_requests r left join public.profiles p on p.id = r.profile_id
     where r.status = 'requested' and public.leave_can_decide(r.id)), '[]'::jsonb);
  if adm or public.has_permission('budget.approve') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Budgets', 'kind', 'decide', 'title', 'Review budget: ' || b.title,
        'meta', coalesce((select name from public.profiles where id = b.created_by), ''), 'since', coalesce(b.submitted_at, b.created_at), 'link', 'budget'))
        from public.hq_budget_plans b where b.status = 'submitted' and b.created_by is distinct from me), '[]'::jsonb);
  end if;
  if adm or public.has_permission('repairs.review') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Repairs & Returns', 'kind', 'decide', 'title', 'Approve return ' || c.case_ref,
        'meta', c.customer_name || ' · ' || c.product_code, 'since', c.created_at, 'link', 'repairsreturns'))
        from public.hq_repairs_cases c where c.case_type = 'return' and c.status = 'requested'), '[]'::jsonb);
  end if;
  if adm or public.has_permission('plm.review') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Product Lifecycle', 'kind', 'decide', 'title', 'Review change ' || c.change_ref,
        'meta', c.title, 'since', coalesce(c.submitted_at, c.created_at), 'link', 'plm'))
        from public.hq_plm_changes c where c.status = 'submitted' and c.submitted_by is distinct from me), '[]'::jsonb);
  end if;
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Work', 'kind', 'review', 'title', 'Review: ' || w.title,
      'meta', coalesce((select name from public.profiles where id = w.assignee), ''), 'since', coalesce(w.submitted_at, w.updated_at), 'link', null))
      from public.work_items w where w.reviewer = me and w.status = 'submitted'), '[]'::jsonb);
  items := items || coalesce((select jsonb_agg(jsonb_build_object('app', h.app, 'kind', 'help', 'title', 'Help needed: ' || coalesce((select name from public.profiles where id = h.requester), 'staff member'),
      'meta', h.note, 'since', h.created_at, 'link', h.link, 'help_id', h.id))
      from public.hq_help_requests h where h.status = 'open' and public.help_can_answer(h.requester)), '[]'::jsonb);
  if adm or public.has_permission('repairs.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Repairs & Returns', 'kind', 'assign', 'title', n || case when n = 1 then ' case has' else ' cases have' end || ' no one handling it',
        'meta', 'Assign a handler', 'since', oldest, 'link', 'repairsreturns'))
        from (select count(*) n, min(created_at) oldest from public.hq_repairs_cases where handler is null
               and status not in ('rejected','refunded','exchanged','closed','returned','cancelled')) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('deliveries.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Shipping & Delivery', 'kind', 'assign', 'title', n || case when n = 1 then ' delivery has' else ' deliveries have' end || ' no one handling it',
        'meta', 'Assign a handler', 'since', oldest, 'link', 'shippingdelivery'))
        from (select count(*) n, min(created_at) oldest from public.hq_delivery_jobs where handler is null
               and status in ('queued','assigned','picked_up','in_transit','failed')) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('consultations.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'CRM', 'kind', 'assign', 'title', n || case when n = 1 then ' new lead has' else ' new leads have' end || ' no owner',
        'meta', 'Give each lead an owner', 'since', oldest, 'link', 'leads'))
        from (select count(*) n, min(l.created_at) oldest from public.crm_lead_details d join public.leads l on l.id = d.lead_id
               where d.assigned_to is null and d.stage not in ('won','lost')) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('expenses.approve') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Expenses', 'kind', 'decide', 'title', 'Expense: GH₵' || to_char(e.amount,'FM999999990.00') || ' · ' || e.category,
        'meta', coalesce((select name from public.profiles where id = e.recorded_by), ''), 'since', e.created_at, 'link', 'expenses'))
        from public.exp_expenses e where e.status = 'pending' and e.recorded_by is distinct from me), '[]'::jsonb);
  end if;
  if adm or public.has_permission('pos.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Point of Sale', 'kind', 'collect', 'title', n || case when n = 1 then ' customer debt is' else ' customer debts are' end || ' overdue',
        'meta', 'GH₵' || to_char(amt,'FM999999990.00') || ' still to collect', 'since', oldest, 'link', 'pos:debts'))
        from (select count(*) n, sum(public.sm_debt_left(id)) amt, min(due_date)::timestamptz oldest from public.pos_sales
               where method = 'credit' and due_date < current_date and public.sm_debt_left(id) > 0.004) z where n > 0), '[]'::jsonb);
  end if;
  if adm or public.has_permission('inventory.manage') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('app', 'Inventory', 'kind', 'restock', 'title', 'Low stock: ' || p.name,
        'meta', k.total || ' left (alert at ' || p.low_stock || ')', 'since', now(), 'link', 'inventory'))
        from public.inv_products p join public.sm_stock() k on k.product_id = p.id where p.active and k.tracked and k.total <= p.low_stock), '[]'::jsonb);
  end if;
  -- sources added by later apps (a failing source never hides the rest)
  for src in select fn from public.hq_needs_sources order by app_no, fn loop
    begin
      execute 'select ' || src || '()' into extra;
      if jsonb_typeof(extra) = 'array' then items := items || extra; end if;
    exception when others then null;
    end;
  end loop;
  return jsonb_build_object('count', jsonb_array_length(items),
    'items', (select coalesce(jsonb_agg(x order by (x->>'since')::timestamptz nulls last), '[]'::jsonb) from jsonb_array_elements(items) x));
end $$;

-- ---------- App 78: exports ----------
-- Which datasets the caller may download. Each is checked against the permission of the app it belongs to.
create or replace function public.dx_catalog() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare a boolean := public.is_admin(); r jsonb := '[]'::jsonb;
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (a or public.has_permission('data.export')) then return jsonb_build_object('exports','[]'::jsonb,'can_import',false); end if;
 if a or public.sm_can('stock_view') then r := r || '[{"key":"products","label":"Products and stock","app":"Inventory"},{"key":"stock_moves","label":"Stock movements","app":"Inventory"}]'::jsonb; end if;
 if a or public.sm_can('sales') then r := r || '[{"key":"sales","label":"Sales","app":"Point of Sale"},{"key":"debts","label":"Customers who owe","app":"Invoicing"},{"key":"customers","label":"Customers","app":"Point of Sale"},{"key":"handins","label":"Hand-ins","app":"Point of Sale"}]'::jsonb; end if;
 if a or public.sm_can('exp') or public.sm_can('money') then r := r || '[{"key":"expenses","label":"Expenses","app":"Expenses"}]'::jsonb; end if;
 if a or public.sm_can('money') then r := r || '[{"key":"money_record","label":"Money record","app":"Accounting"}]'::jsonb; end if;
 if a or public.pf_can('view') then r := r || '[{"key":"partners","label":"Partners","app":"Partners & Franchises"}]'::jsonb; end if;
 if a or public.pf_can('commission') then r := r || '[{"key":"commissions","label":"Partner commissions","app":"Partners & Franchises"}]'::jsonb; end if;
 if a then r := r || '[{"key":"audit","label":"Governance audit events","app":"Audit & Compliance"},{"key":"activity","label":"HQ activity log","app":"Audit & Compliance"}]'::jsonb; end if;
 return jsonb_build_object('exports', r, 'can_import', a);
end $$;

create or replace function public.dx_export(dataset_ text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare ok boolean; rows jsonb;
begin
 select exists (select 1 from jsonb_array_elements(public.dx_catalog()->'exports') x where x->>'key' = dataset_) into ok;
 if not ok then raise exception 'You cannot download this dataset.' using errcode='42501'; end if;
 rows := case dataset_
  when 'products' then (select coalesce(jsonb_agg(jsonb_build_object('code',p.code,'name',p.name,'price',p.price,'cost',p.cost,'low_stock',p.low_stock,'active',p.active,'total',k.total,'with_sellers',k.with_sellers,'store',k.store) order by p.code),'[]'::jsonb) from public.inv_products p join public.sm_stock() k on k.product_id=p.id)
  when 'stock_moves' then (select coalesce(jsonb_agg(jsonb_build_object('day',m.day,'code',p.code,'kind',m.kind,'qty',m.qty,'unit_cost',m.unit_cost,'seller_email',(select email from public.profiles where id=m.seller),'note',m.note,'recorded_at',m.created_at) order by m.id),'[]'::jsonb) from (select * from public.inv_moves order by id limit 20000) m join public.inv_products p on p.id=m.product_id)
  when 'sales' then (select coalesce(jsonb_agg(jsonb_build_object('day',s.day,'code',p.code,'product',s.product_name,'qty',s.qty,'price',s.price,'cost',s.cost,'method',s.method,'seller_email',(select email from public.profiles where id=s.seller),'customer_phone',(select phone from public.pos_customers where id=s.customer_id),'due_date',s.due_date,'note',s.note,'ref',s.ext_ref,'recorded_at',s.created_at) order by s.id),'[]'::jsonb) from (select * from public.pos_sales order by id limit 20000) s join public.inv_products p on p.id=s.product_id)
  when 'debts' then (select coalesce(jsonb_agg(jsonb_build_object('day',s.day,'customer',c.full_name,'phone',c.phone,'product',s.product_name,'qty',s.qty,'total',s.qty*s.price,'still_owed',public.sm_debt_left(s.id),'due_date',s.due_date) order by s.due_date),'[]'::jsonb) from public.pos_sales s left join public.pos_customers c on c.id=s.customer_id where s.method='credit' and public.sm_debt_left(s.id) > 0.004)
  when 'customers' then (select coalesce(jsonb_agg(jsonb_build_object('full_name',c.full_name,'phone',c.phone,'location',c.location,'notes',c.notes) order by c.full_name),'[]'::jsonb) from public.pos_customers c)
  when 'handins' then (select coalesce(jsonb_agg(jsonb_build_object('day',h.day,'seller_email',(select email from public.profiles where id=h.seller),'amount',h.amount,'method',h.method,'note',h.note) order by h.id),'[]'::jsonb) from public.pos_handins h)
  when 'expenses' then (select coalesce(jsonb_agg(jsonb_build_object('day',e.day,'category',e.category,'amount',e.amount,'note',e.note,'ownership',e.ownership,'seller_email',(select email from public.profiles where id=e.seller),'status',e.status) order by e.id),'[]'::jsonb) from public.exp_expenses e)
  when 'money_record' then (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'app',e.app,'kind',e.kind,'ref',e.ref,'details',e.details,'by',(select coalesce(nullif(name,''),email) from public.profiles where id=e.actor)) order by e.id),'[]'::jsonb) from (select * from public.hq_money_events order by id limit 20000) e)
  when 'partners' then (select coalesce(jsonb_agg(jsonb_build_object('code',p.partner_code,'name',p.name,'kind',p.kind,'parent',(select partner_code from public.hq_partners where id=p.parent_partner_id),'territory',p.territory,'status',p.status,'agreement',p.agreement_status,'commission_rate',p.commission_rate,'phone',p.phone,'email',p.email) order by p.partner_code),'[]'::jsonb) from public.hq_partners p)
  when 'commissions' then (select coalesce(jsonb_agg(jsonb_build_object('partner',p.partner_code,'reference',c.reference,'amount',c.amount,'currency',c.currency,'type',c.entry_type,'state',c.state,'period_start',c.period_start,'period_end',c.period_end,'recorded_at',c.created_at) order by c.id),'[]'::jsonb) from public.hq_partner_commissions c join public.hq_partners p on p.id=c.partner_id)
  when 'audit' then (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'event',e.event,'outcome',e.outcome,'severity',e.severity,'actor_tier',e.actor_tier,'scope',e.scope,'reason',e.reason) order by e.id),'[]'::jsonb) from (select * from public.gov_security_events order by id desc limit 5000) e)
  when 'activity' then (select coalesce(jsonb_agg(jsonb_build_object('at',a.created_at,'action',a.action,'table',a.table_name,'record',a.record_id) order by a.id),'[]'::jsonb) from (select * from public.activity_logs order by id desc limit 5000) a)
 end;
 return jsonb_build_object('dataset', dataset_, 'rows', rows, 'count', jsonb_array_length(rows));
end $$;

-- ---------- App 78: imports (owner only) ----------
alter table public.pos_sales add column ext_ref text;
create unique index pos_sales_ext_ref_key on public.pos_sales(ext_ref) where ext_ref is not null;
create table public.hq_import_batches(
 id bigint generated always as identity primary key,
 dataset text not null, rows_count int not null, summary jsonb not null default '{}'::jsonb,
 imported_by uuid not null references public.profiles(id), created_at timestamptz not null default now());
alter table public.hq_import_batches enable row level security;
revoke all on public.hq_import_batches from public, anon, authenticated;
revoke all on sequence public.hq_import_batches_id_seq from public, anon, authenticated;

-- Checks every row; with dry_run_ it only reports. Without it, all rows are saved together, or none are (any problem cancels all).
create or replace function public.dx_import(dataset_ text, rows_ jsonb, dry_run_ boolean default true) returns jsonb language plpgsql security definer set search_path='' as $$
declare x jsonb; i int := 0; errs jsonb := '[]'::jsonb; dup int := 0; n int := 0; me uuid := auth.uid();
 pid bigint; sid uuid; cid bigint; sale_id bigint; bid bigint; v_day date; v_num numeric; seen text[] := '{}';
begin
 if me is null or not public.is_admin() or not public.is_staff() then raise exception 'Only the owner imports records.' using errcode='42501'; end if;
 if dataset_ not in ('products','customers','stock_moves','sales','debt_payments','handins','savings','expenses','funds') then raise exception 'Choose what you are importing.'; end if;
 if jsonb_typeof(rows_) <> 'array' or jsonb_array_length(rows_) = 0 then raise exception 'The file has no rows.'; end if;
 if jsonb_array_length(rows_) > 5000 then raise exception 'Import at most 5,000 rows at a time.'; end if;
 for x in select * from jsonb_array_elements(rows_) loop
  i := i + 1;
  begin
   v_day := coalesce(nullif(btrim(x->>'day'),'')::date, current_date);
   if v_day > current_date then raise exception 'date in the future'; end if;
   sid := null;
   if nullif(btrim(coalesce(x->>'seller_email','')),'') is not null then
    select id into sid from public.profiles where lower(email) = lower(btrim(x->>'seller_email'));
    if sid is null then raise exception 'no HQ team member with email %', x->>'seller_email'; end if;
   end if;
   if dataset_ = 'products' then
    if exists (select 1 from public.inv_products where code = btrim(x->>'code')) or btrim(x->>'code') = any(seen) then dup := dup + 1; continue; end if;
    seen := seen || btrim(x->>'code');
    if not dry_run_ then insert into public.inv_products(code,name,price,cost,low_stock,created_by) values (btrim(x->>'code'),btrim(x->>'name'),(x->>'price')::numeric,coalesce(nullif(x->>'cost','')::numeric,0),coalesce(nullif(x->>'low_stock','')::int,5),me); end if;
   elsif dataset_ = 'customers' then
    if exists (select 1 from public.pos_customers where phone_norm = regexp_replace(case when length(regexp_replace(x->>'phone','\D','','g'))=12 and regexp_replace(x->>'phone','\D','','g') like '233%' then '0'||substr(regexp_replace(x->>'phone','\D','','g'),4) else x->>'phone' end,'\D','','g'))
       or regexp_replace(x->>'phone','\D','','g') = any(seen) then dup := dup + 1; continue; end if;
    seen := seen || regexp_replace(x->>'phone','\D','','g');
    if length(regexp_replace(x->>'phone','\D','','g')) < 9 then raise exception 'phone number too short'; end if;
    if char_length(btrim(coalesce(x->>'full_name',''))) < 2 then raise exception 'name missing'; end if;
    if not dry_run_ then insert into public.pos_customers(full_name,phone,location,notes,created_by) values (btrim(x->>'full_name'),btrim(x->>'phone'),coalesce(btrim(x->>'location'),''),coalesce(btrim(x->>'notes'),''),me); end if;
   elsif dataset_ = 'stock_moves' then
    select id into pid from public.inv_products where code = btrim(x->>'code'); if pid is null then raise exception 'unknown product code %', x->>'code'; end if;
    if x->>'kind' not in ('in','out','return','adjust') then raise exception 'kind must be in, out, return or adjust'; end if;
    if (x->>'kind') in ('out','return') and sid is null then raise exception 'seller_email needed for out and return'; end if;
    if not dry_run_ then insert into public.inv_moves(day,product_id,kind,seller,qty,unit_cost,note,recorded_by) values (v_day,pid,x->>'kind',case when x->>'kind' in ('out','return') then sid end,(x->>'qty')::int,nullif(x->>'unit_cost','')::numeric,coalesce(x->>'note','')||' [imported]',me); end if;
   elsif dataset_ = 'sales' then
    if nullif(btrim(coalesce(x->>'ref','')),'') is not null and (exists (select 1 from public.pos_sales where ext_ref = btrim(x->>'ref')) or btrim(x->>'ref') = any(seen)) then dup := dup + 1; continue; end if;
    if nullif(btrim(coalesce(x->>'ref','')),'') is not null then seen := seen || btrim(x->>'ref'); end if;
    select id into pid from public.inv_products where code = btrim(x->>'code'); if pid is null then raise exception 'unknown product code %', x->>'code'; end if;
    if x->>'method' not in ('cash','momo','credit') then raise exception 'method must be cash, momo or credit'; end if;
    cid := null;
    if nullif(btrim(coalesce(x->>'customer_phone','')),'') is not null then
     select id into cid from public.pos_customers where phone_norm = (case when length(regexp_replace(x->>'customer_phone','\D','','g'))=12 and regexp_replace(x->>'customer_phone','\D','','g') like '233%' then '0'||substr(regexp_replace(x->>'customer_phone','\D','','g'),4) else regexp_replace(x->>'customer_phone','\D','','g') end);
     if cid is null then raise exception 'no customer with phone % (import customers first)', x->>'customer_phone'; end if;
    end if;
    if x->>'method' = 'credit' and cid is null then raise exception 'a credit sale needs customer_phone'; end if;
    if not dry_run_ then insert into public.pos_sales(day,seller,product_id,product_name,qty,price,cost,method,customer_id,due_date,note,recorded_by,ext_ref)
      values (v_day,sid,pid,(select name from public.inv_products where id=pid),(x->>'qty')::int,(x->>'price')::numeric,coalesce(nullif(x->>'cost','')::numeric,(select cost from public.inv_products where id=pid)),x->>'method',cid,
              case when x->>'method'='credit' then coalesce(nullif(x->>'due_date','')::date, v_day + 7) end,coalesce(x->>'note','')||' [imported]',me,nullif(btrim(coalesce(x->>'ref','')),'')); end if;
   elsif dataset_ = 'debt_payments' then
    select id into sale_id from public.pos_sales where ext_ref = btrim(x->>'sale_ref');
    if sale_id is null and not dry_run_ then raise exception 'no imported sale with ref %', x->>'sale_ref'; end if;
    if x->>'method' not in ('cash','momo') then raise exception 'method must be cash or momo'; end if;
    if not dry_run_ then insert into public.pos_debt_payments(sale_id,amount,method,day,held_by,note,recorded_by) values (sale_id,(x->>'amount')::numeric,x->>'method',v_day,sid,coalesce(x->>'note','')||' [imported]',me); end if;
   elsif dataset_ = 'handins' then
    if sid is null then raise exception 'seller_email needed'; end if;
    if x->>'method' not in ('cash','momo') then raise exception 'method must be cash or momo'; end if;
    if not dry_run_ then insert into public.pos_handins(day,seller,amount,method,note,recorded_by) values (v_day,sid,(x->>'amount')::numeric,x->>'method',coalesce(x->>'note','')||' [imported]',me); end if;
   elsif dataset_ = 'savings' then
    if sid is null then raise exception 'seller_email needed'; end if;
    if not dry_run_ then insert into public.pos_savings(day,seller,amount,note,recorded_by) values (v_day,sid,(x->>'amount')::numeric,coalesce(x->>'note','')||' [imported]',me); end if;
   elsif dataset_ = 'expenses' then
    v_num := (x->>'amount')::numeric; if v_num is null or v_num <= 0 then raise exception 'amount must be above 0'; end if;
    if not dry_run_ then insert into public.exp_expenses(day,category,amount,note,ownership,seller,status,recorded_by,decided_by,decided_at,decision_note)
      values (v_day,btrim(x->>'category'),v_num,coalesce(x->>'note','')||' [imported]',case when sid is null then 'business' else 'seller' end,sid,'approved',me,me,now(),'Imported from earlier records'); end if;
   elsif dataset_ = 'funds' then
    if x->>'kind' not in ('open','add','general') then raise exception 'kind must be open, add or general'; end if;
    if not dry_run_ then insert into public.money_funds(day,kind,amount,note,recorded_by) values (v_day,x->>'kind',(x->>'amount')::numeric,coalesce(x->>'note','')||' [imported]',me); end if;
   end if;
   n := n + 1;
  exception when others then
   errs := errs || jsonb_build_object('row', i, 'problem', sqlerrm);
   if not dry_run_ then raise exception 'Row %: %. Nothing was imported.', i, sqlerrm; end if;
  end;
 end loop;
 if not dry_run_ then
  insert into public.hq_import_batches(dataset,rows_count,summary,imported_by) values (dataset_,n,jsonb_build_object('duplicates_skipped',dup),me) returning id into bid;
  perform public.sm_log('Data Import & Export','import_'||dataset_,bid::text,jsonb_build_object('rows',n,'duplicates_skipped',dup));
 end if;
 return jsonb_build_object('dataset',dataset_,'rows',i,'ready',n,'duplicates',dup,'problems',errs,'saved',not dry_run_,'batch',bid);
end $$;

-- ---------- access ----------
revoke all on function public.hq_partner_commission_guard(), public.hq_partner_events_immutable(), public.pf_can(text), public.ny_partners() from public, anon, authenticated;
revoke all on function public.partners_context(), public.partners_save(bigint,text,text,text,bigint,text,text,text,text,text,text,numeric,date,date,text,uuid),
  public.partners_commission_add(bigint,text,text,numeric,text,text,date,date), public.partners_commission_decide(bigint,text,text),
  public.dx_catalog(), public.dx_export(text), public.dx_import(text,jsonb,boolean), public.needs_you() from public, anon;
grant execute on function public.partners_context(), public.partners_save(bigint,text,text,text,bigint,text,text,text,text,text,text,numeric,date,date,text,uuid),
  public.partners_commission_add(bigint,text,text,numeric,text,text,date,date), public.partners_commission_decide(bigint,text,text),
  public.dx_catalog(), public.dx_export(text), public.dx_import(text,jsonb,boolean), public.needs_you() to authenticated;
commit;
