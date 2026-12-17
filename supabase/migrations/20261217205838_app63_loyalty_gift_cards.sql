-- App 63 — Loyalty & Gift Cards. Internal ledgers only; no payment capture or public redemption secrets.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 63, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('loyalty.view','View loyalty programme summaries',63,'normal'),
 ('loyalty.manage','Manage members, rewards and gift-card issues',63,'sensitive'),
 ('loyalty.redeem','Record gift-card redemptions',63,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_loyalty_members(
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 140),
 email text check(email is null or (char_length(email)<=254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 phone text check(phone is null or char_length(phone)<=40),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create table public.hq_loyalty_rewards(
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 140),
 description text not null default '' check(char_length(description)<=500),
 points_required integer not null check(points_required between 1 and 100000000),
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create table public.hq_loyalty_points_ledger(
 id bigint generated always as identity primary key,
 member_id bigint not null references public.hq_loyalty_members(id) on delete restrict,
 points integer not null check(points<>0 and points between -100000000 and 100000000),
 kind text not null check(kind in ('award','adjustment','reward_redemption','reversal')),
 reason text not null check(char_length(trim(reason)) between 2 and 500),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create index hq_loyalty_points_member_idx on public.hq_loyalty_points_ledger(member_id,created_at desc);
create table public.hq_gift_cards(
 id bigint generated always as identity primary key,
 reference text not null unique check(char_length(trim(reference)) between 2 and 40),
 currency text not null check(currency ~ '^[A-Z]{3}$'),
 recipient text check(recipient is null or char_length(recipient)<=140),
 issued_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create table public.hq_giftcard_ledger(
 id bigint generated always as identity primary key,
 card_id bigint not null references public.hq_gift_cards(id) on delete restrict,
 amount numeric(12,2) not null check(amount<>0),
 kind text not null check(kind in ('issue','redeem','adjustment')),
 check((kind='redeem' and amount<0) or (kind in ('issue','adjustment') and amount>0)),
 reference text not null check(char_length(trim(reference)) between 2 and 160),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create index hq_giftcard_ledger_card_idx on public.hq_giftcard_ledger(card_id,created_at desc);
create table public.hq_loyalty_events(
 id bigint generated always as identity primary key,
 entity_type text not null check(entity_type in ('member','reward','points','gift_card')),
 entity_id bigint,
 kind text not null,
 detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create or replace function public.hq_loyalty_immutable()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Loyalty and gift-card ledgers are append-only.'; end $$;
create trigger hq_loyalty_points_immutable before update or delete on public.hq_loyalty_points_ledger for each row execute function public.hq_loyalty_immutable();
create trigger hq_giftcard_immutable before update or delete on public.hq_giftcard_ledger for each row execute function public.hq_loyalty_immutable();
create trigger hq_loyalty_events_immutable before update or delete on public.hq_loyalty_events for each row execute function public.hq_loyalty_immutable();

alter table public.hq_loyalty_members enable row level security;
alter table public.hq_loyalty_rewards enable row level security;
alter table public.hq_loyalty_points_ledger enable row level security;
alter table public.hq_gift_cards enable row level security;
alter table public.hq_giftcard_ledger enable row level security;
alter table public.hq_loyalty_events enable row level security;
revoke all on public.hq_loyalty_members,public.hq_loyalty_rewards,public.hq_loyalty_points_ledger,public.hq_gift_cards,public.hq_giftcard_ledger,public.hq_loyalty_events from public,anon,authenticated;
revoke all on sequence public.hq_loyalty_members_id_seq,public.hq_loyalty_rewards_id_seq,public.hq_loyalty_points_ledger_id_seq,public.hq_gift_cards_id_seq,public.hq_giftcard_ledger_id_seq,public.hq_loyalty_events_id_seq from public,anon,authenticated;

create or replace function public.loyalty_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('loyalty.manage');
declare can_view boolean:=public.has_permission('loyalty.view');
declare can_redeem boolean:=public.is_admin() or public.has_permission('loyalty.redeem') or public.has_permission('loyalty.manage');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or can_view or can_redeem) then raise exception 'You cannot access Loyalty & Gift Cards.' using errcode='42501'; end if;
 return jsonb_build_object(
 'can_manage',can_manage,'can_redeem',can_redeem,
 'members',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'name',m.name,'email',m.email,'phone',m.phone,'created_at',m.created_at,'points',coalesce((select sum(l.points) from public.hq_loyalty_points_ledger l where l.member_id=m.id),0)) order by m.created_at desc),'[]'::jsonb) from public.hq_loyalty_members m) else '[]'::jsonb end,
 'rewards',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'description',r.description,'points_required',r.points_required,'active',r.active) order by r.created_at desc),'[]'::jsonb) from public.hq_loyalty_rewards r where can_manage or r.active),
 'cards',case when can_manage or can_redeem then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'reference',c.reference,'currency',c.currency,'recipient',c.recipient,'balance',coalesce((select sum(g.amount) from public.hq_giftcard_ledger g where g.card_id=c.id),0)) order by c.created_at desc),'[]'::jsonb) from public.hq_gift_cards c) else '[]'::jsonb end,
 'ledger',case when can_manage or can_redeem then (select coalesce(jsonb_agg(q.x order by q.created_at desc),'[]'::jsonb) from (select jsonb_build_object('kind',l.kind,'reference',l.reason,'amount_label',l.points||' points','created_at',l.created_at) x,l.created_at from public.hq_loyalty_points_ledger l union all select jsonb_build_object('kind',g.kind,'reference',g.reference,'amount_label',c.currency||' '||to_char(g.amount,'FM9999999990.00'),'created_at',g.created_at),g.created_at from public.hq_giftcard_ledger g join public.hq_gift_cards c on c.id=g.card_id) q) else '[]'::jsonb end,
 'stats',jsonb_build_object('members',(select count(*) from public.hq_loyalty_members),'points',case when can_manage then (select coalesce(sum(points),0) from public.hq_loyalty_points_ledger) else 0 end,'rewards',(select count(*) from public.hq_loyalty_rewards where active),'card_balance',case when can_manage or can_redeem then (select coalesce(sum(balance),0) from (select c.currency,sum(g.amount) balance from public.hq_gift_cards c join public.hq_giftcard_ledger g on g.card_id=c.id group by c.id,c.currency) z where z.currency='GHS') else 0 end)
 );
end $$;

create or replace function public.loyalty_member_save(name_ text,email_ text,phone_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('loyalty.manage')) or not public.is_staff() then raise exception 'You cannot manage loyalty members.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(email_,''))>254 or (nullif(trim(coalesce(email_,'')),'') is not null and email_ !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') or char_length(coalesce(phone_,''))>40 then raise exception 'Check the member details.'; end if;
 insert into public.hq_loyalty_members(name,email,phone) values(trim(name_),nullif(trim(email_),''),nullif(trim(phone_),'')) returning id into out_id;
 insert into public.hq_loyalty_events(entity_type,entity_id,kind) values('member',out_id,'member_registered');return out_id;
end $$;

create or replace function public.loyalty_reward_save(name_ text,description_ text,points_required_ integer)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('loyalty.manage')) or not public.is_staff() then raise exception 'You cannot manage rewards.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 140 or char_length(coalesce(description_,''))>500 or points_required_ not between 1 and 100000000 then raise exception 'Check the reward details.'; end if;
 insert into public.hq_loyalty_rewards(name,description,points_required) values(trim(name_),coalesce(description_,''),points_required_) returning id into out_id;
 insert into public.hq_loyalty_events(entity_type,entity_id,kind) values('reward',out_id,'reward_created');return out_id;
end $$;

create or replace function public.loyalty_points_adjust(member_id_ bigint,points_ integer,reason_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; current_points bigint;
begin
 if not (public.is_admin() or public.has_permission('loyalty.manage')) or not public.is_staff() then raise exception 'You cannot adjust points.' using errcode='42501'; end if;
 if points_ not between -100000000 and 100000000 or points_=0 or char_length(trim(coalesce(reason_,''))) not between 2 and 500 then raise exception 'Check the points adjustment.'; end if;
 perform 1 from public.hq_loyalty_members where id=member_id_ for update;if not found then raise exception 'Member not found.';end if;
 select coalesce(sum(points),0) into current_points from public.hq_loyalty_points_ledger where member_id=member_id_;
 if current_points+points_<0 then raise exception 'This adjustment would make the points balance negative.';end if;
 insert into public.hq_loyalty_points_ledger(member_id,points,kind,reason) values(member_id_,points_,'adjustment',trim(reason_)) returning id into out_id;
 insert into public.hq_loyalty_events(entity_type,entity_id,kind,detail) values('points',member_id_,'points_adjusted',jsonb_build_object('points',points_,'reason',trim(reason_)));return out_id;
end $$;

create or replace function public.loyalty_giftcard_issue(reference_ text,currency_ text,amount_ numeric,recipient_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('loyalty.manage')) or not public.is_staff() then raise exception 'You cannot issue gift cards.' using errcode='42501'; end if;
 if char_length(trim(coalesce(reference_,''))) not between 2 and 40 or currency_ !~ '^[A-Z]{3}$' or amount_<=0 or amount_>100000000 or char_length(coalesce(recipient_,''))>140 then raise exception 'Check the gift-card issue details.';end if;
 insert into public.hq_gift_cards(reference,currency,recipient) values(trim(reference_),currency_,nullif(trim(recipient_),'')) returning id into out_id;
 insert into public.hq_giftcard_ledger(card_id,amount,kind,reference) values(out_id,amount_,'issue','Initial issue');
 insert into public.hq_loyalty_events(entity_type,entity_id,kind,detail) values('gift_card',out_id,'gift_card_issued',jsonb_build_object('amount',amount_,'currency',currency_));return out_id;
end $$;

create or replace function public.loyalty_giftcard_redeem(card_id_ bigint,amount_ numeric,reference_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; bal numeric;
begin
 if not (public.is_admin() or public.has_permission('loyalty.redeem') or public.has_permission('loyalty.manage')) or not public.is_staff() then raise exception 'You cannot redeem gift cards.' using errcode='42501'; end if;
 if amount_<=0 or amount_>100000000 or char_length(trim(coalesce(reference_,''))) not between 2 and 160 then raise exception 'Check the redemption details.';end if;
 perform 1 from public.hq_gift_cards where id=card_id_ for update;if not found then raise exception 'Gift card not found.';end if;
 select coalesce(sum(amount),0) into bal from public.hq_giftcard_ledger where card_id=card_id_;
 if amount_>bal then raise exception 'Redemption exceeds the available balance.';end if;
 insert into public.hq_giftcard_ledger(card_id,amount,kind,reference) values(card_id_,-amount_,'redeem',trim(reference_)) returning id into out_id;
 insert into public.hq_loyalty_events(entity_type,entity_id,kind,detail) values('gift_card',card_id_,'gift_card_redeemed',jsonb_build_object('amount',amount_,'reference',trim(reference_)));return out_id;
end $$;

revoke all on function public.hq_loyalty_immutable(),public.loyalty_context(),public.loyalty_member_save(text,text,text),public.loyalty_reward_save(text,text,integer),public.loyalty_points_adjust(bigint,integer,text),public.loyalty_giftcard_issue(text,text,numeric,text),public.loyalty_giftcard_redeem(bigint,numeric,text) from public,anon;
grant execute on function public.loyalty_context(),public.loyalty_member_save(text,text,text),public.loyalty_reward_save(text,text,integer),public.loyalty_points_adjust(bigint,integer,text),public.loyalty_giftcard_issue(text,text,numeric,text),public.loyalty_giftcard_redeem(bigint,numeric,text) to authenticated;
revoke all on function public.hq_loyalty_immutable() from public, anon, authenticated;
commit;
