-- App 79: internal partner/franchise register; commission evidence only, no payouts.
begin;
insert into public.org_permissions(key,description) values
('partners.view','View partner network'),('partners.manage','Manage partner records and agreements'),('partners.commission','Record partner commission entries')
on conflict(key) do update set description=excluded.description;
create table public.hq_partners(
 id bigint generated always as identity primary key,
 partner_code text not null unique check(char_length(trim(partner_code)) between 2 and 32),
 name text not null check(char_length(trim(name)) between 2 and 160),
 kind text not null check(kind in ('franchise','distributor','reseller','marketer','affiliate')),
 parent_partner_id bigint references public.hq_partners(id) on delete restrict,
 contact_name text not null default '' check(char_length(contact_name)<=140),
 email text check(email is null or (char_length(email)<=254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 phone text not null default '' check(char_length(phone)<=40),
 territory text not null default '' check(char_length(territory)<=160),
 agreement_status text not null default 'pending' check(agreement_status in ('pending','active','expired','terminated')),
 status text not null default 'prospect' check(status in ('prospect','active','paused','closed')),
 commission_rate numeric(6,3) not null default 0 check(commission_rate between 0 and 100),
 start_date date,end_date date,
 notes text not null default '' check(char_length(notes)<=2000),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(parent_partner_id is null or parent_partner_id<>id),
 check(end_date is null or start_date is null or end_date>=start_date)
);
create index hq_partners_parent_idx on public.hq_partners(parent_partner_id);
create index hq_partners_status_idx on public.hq_partners(status,kind);
create table public.hq_partner_commissions(
 id bigint generated always as identity primary key,
 partner_id bigint not null references public.hq_partners(id) on delete restrict,
 reference text not null check(char_length(trim(reference)) between 2 and 160),
 description text not null default '' check(char_length(description)<=500),
 amount numeric(12,2) not null check(amount>0),
 currency text not null check(currency ~ '^[A-Z]{3}$'),
 entry_type text not null check(entry_type in ('earned','adjustment','reversal')),
 state text not null default 'pending' check(state in ('pending','approved','paid','void')),
 period_start date,period_end date,
 recorded_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 check(period_end is null or period_start is null or period_end>=period_start)
);
create index hq_partner_commissions_partner_idx on public.hq_partner_commissions(partner_id,created_at desc);
create table public.hq_partner_events(
 id bigint generated always as identity primary key,
 partner_id bigint references public.hq_partners(id) on delete set null,
 commission_id bigint references public.hq_partner_commissions(id) on delete set null,
 event_type text not null,detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create or replace function public.hq_partner_immutable()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Partner commission and event history is append-only.'; end $$;
create trigger hq_partner_commissions_immutable before update or delete on public.hq_partner_commissions for each row execute function public.hq_partner_immutable();
create trigger hq_partner_events_immutable before update or delete on public.hq_partner_events for each row execute function public.hq_partner_immutable();
alter table public.hq_partners enable row level security;
alter table public.hq_partner_commissions enable row level security;
alter table public.hq_partner_events enable row level security;
revoke all on public.hq_partners,public.hq_partner_commissions,public.hq_partner_events from public,anon,authenticated;
revoke all on sequence public.hq_partners_id_seq,public.hq_partner_commissions_id_seq,public.hq_partner_events_id_seq from public,anon,authenticated;
create or replace function public.partners_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare cm boolean:=public.is_admin() or public.has_permission('partners.manage');
declare cv boolean:=public.is_admin() or public.has_permission('partners.view') or public.has_permission('partners.manage') or public.has_permission('partners.commission');
declare cc boolean:=public.is_admin() or public.has_permission('partners.commission') or public.has_permission('partners.manage');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not cv then raise exception 'You cannot access Partners & Franchises.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',cm,'can_commission',cc,
 'partners',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'partner_code',p.partner_code,'name',p.name,'kind',p.kind,'parent_partner_id',p.parent_partner_id,'parent_name',pa.name,'contact_name',p.contact_name,'email',p.email,'phone',p.phone,'territory',p.territory,'agreement_status',p.agreement_status,'status',p.status,'commission_rate',p.commission_rate,'start_date',p.start_date,'end_date',p.end_date,'notes',case when cm then p.notes else '' end,'commission_totals',coalesce((select jsonb_object_agg(x.currency,x.total) from (select c.currency,sum(c.amount) total from public.hq_partner_commissions c where c.partner_id=p.id and c.state<>'void' group by c.currency) x),'{}'::jsonb),'created_at',p.created_at) order by p.created_at desc),'[]'::jsonb) from public.hq_partners p left join public.hq_partners pa on pa.id=p.parent_partner_id),
 'commissions',case when cc then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'partner_id',c.partner_id,'partner_name',p.name,'reference',c.reference,'description',c.description,'amount',c.amount,'currency',c.currency,'entry_type',c.entry_type,'state',c.state,'period_start',c.period_start,'period_end',c.period_end,'created_at',c.created_at) order by c.created_at desc),'[]'::jsonb) from public.hq_partner_commissions c join public.hq_partners p on p.id=c.partner_id) else '[]'::jsonb end,
 'stats',jsonb_build_object('partners',(select count(*) from public.hq_partners),'active',(select count(*) from public.hq_partners where status='active'),'pending_agreements',(select count(*) from public.hq_partners where agreement_status='pending'),'commission_pending',case when cc then (select count(*) from public.hq_partner_commissions where state='pending') else 0 end));
end $$;
create or replace function public.partners_save(partner_id_ bigint,partner_code_ text,name_ text,kind_ text,parent_partner_id_ bigint,contact_name_ text,email_ text,phone_ text,territory_ text,agreement_status_ text,status_ text,commission_rate_ numeric,start_date_ date,end_date_ date,notes_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare oid bigint;
begin
 if not (public.is_admin() or public.has_permission('partners.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot manage partners.' using errcode='42501'; end if;
 if char_length(trim(coalesce(partner_code_,''))) not between 2 and 32 or char_length(trim(coalesce(name_,''))) not between 2 and 160 or kind_ not in ('franchise','distributor','reseller','marketer','affiliate') or agreement_status_ not in ('pending','active','expired','terminated') or status_ not in ('prospect','active','paused','closed') or commission_rate_ not between 0 and 100 or char_length(coalesce(contact_name_,''))>140 or char_length(coalesce(email_,''))>254 or char_length(coalesce(phone_,''))>40 or char_length(coalesce(territory_,''))>160 or char_length(coalesce(notes_,''))>2000 or (nullif(trim(coalesce(email_,'')),'') is not null and email_ !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') or (end_date_ is not null and start_date_ is not null and end_date_<start_date_) then raise exception 'Check the partner details.'; end if;
 if parent_partner_id_ is not null and (parent_partner_id_=partner_id_ or not exists(select 1 from public.hq_partners where id=parent_partner_id_ and status<>'closed')) then raise exception 'Choose a valid parent partner.'; end if;
 if partner_id_ is not null and parent_partner_id_ is not null and exists(with recursive descendants(id) as (select id from public.hq_partners where parent_partner_id_=partner_id_ union all select p.id from public.hq_partners p join descendants d on p.parent_partner_id=d.id) select 1 from descendants where id=parent_partner_id_) then raise exception 'A partner cannot be placed beneath one of its own descendants.'; end if;
 if partner_id_ is null then
  insert into public.hq_partners(partner_code,name,kind,parent_partner_id,contact_name,email,phone,territory,agreement_status,status,commission_rate,start_date,end_date,notes) values(upper(trim(partner_code_)),trim(name_),kind_,parent_partner_id_,trim(coalesce(contact_name_,'')),nullif(trim(email_),''),trim(coalesce(phone_,'')),trim(coalesce(territory_,'')),agreement_status_,status_,commission_rate_,start_date_,end_date_,coalesce(notes_,'')) returning id into oid;
  insert into public.hq_partner_events(partner_id,event_type,detail) values(oid,'partner_registered',jsonb_build_object('kind',kind_,'status',status_));
 else
  update public.hq_partners set partner_code=upper(trim(partner_code_)),name=trim(name_),kind=kind_,parent_partner_id=parent_partner_id_,contact_name=trim(coalesce(contact_name_,'')),email=nullif(trim(email_),''),phone=trim(coalesce(phone_,'')),territory=trim(coalesce(territory_,'')),agreement_status=agreement_status_,status=status_,commission_rate=commission_rate_,start_date=start_date_,end_date=end_date_,notes=coalesce(notes_,''),updated_by=auth.uid(),updated_at=now() where id=partner_id_ returning id into oid;
  if oid is null then raise exception 'Partner not found.'; end if;
  insert into public.hq_partner_events(partner_id,event_type,detail) values(oid,'partner_updated',jsonb_build_object('kind',kind_,'status',status_));
 end if; return oid;
end $$;
create or replace function public.partners_commission_add(partner_id_ bigint,reference_ text,description_ text,amount_ numeric,currency_ text,entry_type_ text,state_ text,period_start_ date,period_end_ date)
returns bigint language plpgsql security definer set search_path='' as $$
declare oid bigint;
begin
 if not (public.is_admin() or public.has_permission('partners.commission') or public.has_permission('partners.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot record partner commissions.' using errcode='42501'; end if;
 if not exists(select 1 from public.hq_partners where id=partner_id_ and status='active') or char_length(trim(coalesce(reference_,''))) not between 2 and 160 or char_length(coalesce(description_,''))>500 or amount_<=0 or currency_ !~ '^[A-Z]{3}$' or entry_type_ not in ('earned','adjustment','reversal') or state_ not in ('pending','approved','paid','void') or (period_end_ is not null and period_start_ is not null and period_end_<period_start_) then raise exception 'Check commission details and ensure the partner is active.'; end if;
 insert into public.hq_partner_commissions(partner_id,reference,description,amount,currency,entry_type,state,period_start,period_end) values(partner_id_,trim(reference_),coalesce(description_,''),amount_,currency_,entry_type_,state_,period_start_,period_end_) returning id into oid;
 insert into public.hq_partner_events(partner_id,commission_id,event_type,detail) values(partner_id_,oid,'commission_recorded',jsonb_build_object('amount',amount_,'currency',currency_,'state',state_,'entry_type',entry_type_));
 return oid;
end $$;
revoke all on function public.hq_partner_immutable(),public.partners_context(),public.partners_save(bigint,text,text,text,bigint,text,text,text,text,text,text,numeric,date,date,text),public.partners_commission_add(bigint,text,text,numeric,text,text,text,date,date) from public,anon;
grant execute on function public.partners_context(),public.partners_save(bigint,text,text,text,bigint,text,text,text,text,text,text,numeric,date,date,text),public.partners_commission_add(bigint,text,text,numeric,text,text,text,date,date) to authenticated;
commit;