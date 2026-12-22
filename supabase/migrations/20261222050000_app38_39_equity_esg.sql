-- Apps 38 Equity and 39 ESG. Additive: new permissions, tables and checked functions only; nothing existing changes.
-- Equity: share classes, shareholders and an append-only share ledger (issue, transfer, cancel). The cap table is
--         always worked out from the ledger, so it can never drift from the history. A wrong entry is corrected with
--         a new entry (a transfer back or a cancellation), never by editing or deleting the old one.
-- ESG:    sustainability metrics in three pillars (Environmental, Social, Governance), goals for them and periodic
--         entries. Entries are append-only; a correction is a new entry that names the one it replaces.
-- Access: the owner always; staff need equity.view / equity.manage or esg.view / esg.manage. Switching an app off or
--         limiting it to some units in Governance works through has_permission as for every other app.
begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('equity.view','See the cap table, shareholders and share history',38,'sensitive'),
 ('equity.manage','Add shareholders and share classes and record share issues, transfers and cancellations',38,'sensitive'),
 ('esg.view','See sustainability metrics, goals and entries',39,'normal'),
 ('esg.manage','Add sustainability metrics and goals and record entries',39,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- =====================================================================================================
-- App 38 Equity
-- =====================================================================================================
create table public.hq_eq_classes(
 id bigint generated always as identity primary key,
 code text not null unique check(code ~ '^[A-Z0-9-]{1,12}$'),
 name text not null check(char_length(btrim(name)) between 2 and 80),
 votes_per_share numeric(10,4) not null default 1 check(votes_per_share between 0 and 1000),
 par_value numeric(16,4) not null default 0 check(par_value>=0),
 currency text not null default 'GHS' check(currency in ('GHS','USD','NGN')),
 authorized_shares numeric(20,0) check(authorized_shares is null or authorized_shares>0),
 note text not null default '' check(char_length(note)<=500),
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.hq_eq_holders(
 id bigint generated always as identity primary key,
 name text not null check(char_length(btrim(name)) between 2 and 160),
 kind text not null default 'person' check(kind in ('person','company','trust','other')),
 email text not null default '' check(char_length(email)<=254),
 phone text not null default '' check(char_length(phone)<=40),
 profile_id uuid references public.profiles(id) on delete set null,
 note text not null default '' check(char_length(note)<=500),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.hq_eq_ledger(
 id bigint generated always as identity primary key,
 kind text not null check(kind in ('issue','transfer','cancel')),
 class_id bigint not null references public.hq_eq_classes(id) on delete restrict,
 from_holder bigint references public.hq_eq_holders(id) on delete restrict,
 to_holder bigint references public.hq_eq_holders(id) on delete restrict,
 shares numeric(20,0) not null check(shares>0),
 price_per_share numeric(16,4) check(price_per_share is null or price_per_share>=0),
 effective_date date not null,
 reference text not null default '' check(char_length(reference)<=80),
 note text not null default '' check(char_length(note)<=500),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp(),
 check((kind='issue' and from_holder is null and to_holder is not null)
    or (kind='transfer' and from_holder is not null and to_holder is not null and from_holder<>to_holder)
    or (kind='cancel' and from_holder is not null and to_holder is null))
);
create index hq_eq_ledger_class_idx on public.hq_eq_ledger(class_id,effective_date,id);
create index hq_eq_ledger_from_idx on public.hq_eq_ledger(from_holder) where from_holder is not null;
create index hq_eq_ledger_to_idx on public.hq_eq_ledger(to_holder) where to_holder is not null;
alter table public.hq_eq_classes enable row level security;
alter table public.hq_eq_holders enable row level security;
alter table public.hq_eq_ledger enable row level security;
revoke all on public.hq_eq_classes,public.hq_eq_holders,public.hq_eq_ledger from public,anon,authenticated;

create or replace function public.hq_eq_ledger_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'The share ledger is append-only. Record a transfer or a cancellation to correct it.'; end $$;
create trigger hq_eq_ledger_immutable before update or delete on public.hq_eq_ledger for each row execute function public.hq_eq_ledger_immutable();
create trigger log_hq_eq_classes after insert or update on public.hq_eq_classes for each row execute function public.log_activity();
create trigger log_hq_eq_holders after insert or update on public.hq_eq_holders for each row execute function public.log_activity();
create trigger log_hq_eq_ledger after insert on public.hq_eq_ledger for each row execute function public.log_activity();

create or replace function public.eq_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('equity.view') or public.has_permission('equity.manage')
  when 'manage' then public.has_permission('equity.manage')
  else false end)
$$;

-- shares a holder holds in a class right now, worked out from the ledger
create or replace function public.eq_balance(holder_ bigint, class_ bigint) returns numeric language sql stable security definer set search_path='' as $$
 select coalesce(sum(case when l.to_holder=holder_ then l.shares else 0 end),0)-coalesce(sum(case when l.from_holder=holder_ then l.shares else 0 end),0)
   from public.hq_eq_ledger l where l.class_id=class_ and (l.to_holder=holder_ or l.from_holder=holder_)
$$;
create or replace function public.eq_issued(class_ bigint) returns numeric language sql stable security definer set search_path='' as $$
 select coalesce(sum(case when l.kind='issue' then l.shares when l.kind='cancel' then -l.shares else 0 end),0) from public.hq_eq_ledger l where l.class_id=class_
$$;

create or replace function public.eq_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.eq_can('view') then raise exception 'You cannot see the Equity records.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',public.eq_can('manage'),
  'classes',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'code',c.code,'name',c.name,'votes_per_share',c.votes_per_share,'par_value',c.par_value,'currency',c.currency,'authorized_shares',c.authorized_shares,'note',c.note,'active',c.active,'issued',public.eq_issued(c.id)) order by c.code),'[]'::jsonb) from public.hq_eq_classes c),
  'holders',(select coalesce(jsonb_agg(jsonb_build_object('id',h.id,'name',h.name,'kind',h.kind,'email',h.email,'phone',h.phone,'note',h.note,
     'holdings',(select coalesce(jsonb_agg(jsonb_build_object('class_id',c.id,'shares',b.n)),'[]'::jsonb) from public.hq_eq_classes c cross join lateral (select public.eq_balance(h.id,c.id) n) b where b.n<>0)) order by h.name),'[]'::jsonb) from public.hq_eq_holders h),
  'ledger',(select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'kind',l.kind,'class_code',c.code,'from',f.name,'to',t.name,'shares',l.shares,'price_per_share',l.price_per_share,'currency',c.currency,'effective_date',l.effective_date,'reference',l.reference,'note',l.note,'created_at',l.created_at,
     'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=l.actor)) order by l.effective_date desc,l.id desc),'[]'::jsonb)
     from (select * from public.hq_eq_ledger order by effective_date desc,id desc limit 500) l join public.hq_eq_classes c on c.id=l.class_id
     left join public.hq_eq_holders f on f.id=l.from_holder left join public.hq_eq_holders t on t.id=l.to_holder));
end $$;

create or replace function public.eq_class_save(id_ bigint,code_ text,name_ text,votes_per_share_ numeric,par_value_ numeric,currency_ text,authorized_shares_ numeric,note_ text,active_ boolean default true) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; c public.hq_eq_classes%rowtype;
begin
 if not public.eq_can('manage') then raise exception 'You cannot change share classes.' using errcode='42501'; end if;
 if coalesce(upper(btrim(code_)),'') !~ '^[A-Z0-9-]{1,12}$' or char_length(btrim(coalesce(name_,''))) not between 2 and 80
    or votes_per_share_ is null or votes_per_share_ not between 0 and 1000 or par_value_ is null or par_value_<0
    or currency_ not in ('GHS','USD','NGN') or (authorized_shares_ is not null and (authorized_shares_<=0 or authorized_shares_<>trunc(authorized_shares_)))
    or char_length(coalesce(note_,''))>500 then
  raise exception 'Check the class code (capital letters, numbers or -), name, votes per share, par value, currency and authorized shares.'; end if;
 if id_ is null then
  insert into public.hq_eq_classes(code,name,votes_per_share,par_value,currency,authorized_shares,note)
  values(upper(btrim(code_)),btrim(name_),votes_per_share_,par_value_,currency_,authorized_shares_,coalesce(note_,'')) returning id into out_id;
  perform public.gov_log('equity.class','allowed','info',null,jsonb_build_object('app_no',38,'class_id',out_id),null,jsonb_build_object('code',upper(btrim(code_)),'authorized',authorized_shares_),'Share class added');
  return out_id;
 end if;
 select * into c from public.hq_eq_classes where id=id_ for update;
 if not found then raise exception 'That share class does not exist.'; end if;
 if authorized_shares_ is not null and authorized_shares_<public.eq_issued(id_) then raise exception 'Authorized shares cannot be lower than the shares already issued (%).', public.eq_issued(id_); end if;
 if c.currency<>currency_ and exists(select 1 from public.hq_eq_ledger l where l.class_id=id_ and l.price_per_share is not null) then raise exception 'The currency cannot change after shares were recorded with a price.'; end if;
 update public.hq_eq_classes set code=upper(btrim(code_)),name=btrim(name_),votes_per_share=votes_per_share_,par_value=par_value_,currency=currency_,authorized_shares=authorized_shares_,note=coalesce(note_,''),active=coalesce(active_,true),updated_at=now() where id=id_;
 perform public.gov_log('equity.class','allowed','info',null,jsonb_build_object('app_no',38,'class_id',id_),
  jsonb_build_object('code',c.code,'votes_per_share',c.votes_per_share,'authorized',c.authorized_shares,'active',c.active),
  jsonb_build_object('code',upper(btrim(code_)),'votes_per_share',votes_per_share_,'authorized',authorized_shares_,'active',coalesce(active_,true)),'Share class changed');
 return id_;
end $$;

create or replace function public.eq_holder_save(id_ bigint,name_ text,kind_ text,email_ text,phone_ text,note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.eq_can('manage') then raise exception 'You cannot change shareholders.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 160 or kind_ not in ('person','company','trust','other')
    or char_length(coalesce(email_,''))>254 or (coalesce(email_,'')<>'' and email_ !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')
    or char_length(coalesce(phone_,''))>40 or char_length(coalesce(note_,''))>500 then
  raise exception 'Check the shareholder name, type, email and phone.'; end if;
 if id_ is null then
  insert into public.hq_eq_holders(name,kind,email,phone,profile_id,note)
  values(btrim(name_),kind_,lower(btrim(coalesce(email_,''))),btrim(coalesce(phone_,'')),
         (select p.id from public.profiles p where coalesce(email_,'')<>'' and lower(p.email)=lower(btrim(email_)) limit 1),coalesce(note_,'')) returning id into out_id;
  return out_id;
 end if;
 update public.hq_eq_holders set name=btrim(name_),kind=kind_,email=lower(btrim(coalesce(email_,''))),phone=btrim(coalesce(phone_,'')),note=coalesce(note_,''),updated_at=now() where id=id_;
 if not found then raise exception 'That shareholder does not exist.'; end if;
 return id_;
end $$;

-- the one door for changing who owns what
create or replace function public.eq_record(kind_ text,class_id_ bigint,from_holder_ bigint,to_holder_ bigint,shares_ numeric,price_per_share_ numeric,effective_date_ date,reference_ text,note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_eq_classes%rowtype; out_id bigint; held numeric;
begin
 if not public.eq_can('manage') then raise exception 'You cannot record share changes.' using errcode='42501'; end if;
 if kind_ not in ('issue','transfer','cancel') then raise exception 'Choose issue, transfer or cancel.'; end if;
 if shares_ is null or shares_<=0 or shares_<>trunc(shares_) or shares_>99999999999999999999 then raise exception 'Shares must be a whole number above zero.'; end if;
 if price_per_share_ is not null and price_per_share_<0 then raise exception 'The price per share cannot be negative.'; end if;
 if effective_date_ is null or effective_date_>current_date then raise exception 'Choose an effective date that is today or earlier.'; end if;
 if char_length(coalesce(reference_,''))>80 or char_length(coalesce(note_,''))>500 then raise exception 'The reference or note is too long.'; end if;
 if kind_='cancel' and char_length(btrim(coalesce(note_,'')))<3 then raise exception 'Give a short reason for the cancellation.'; end if;
 select * into c from public.hq_eq_classes where id=class_id_ for update;  -- one change per class at a time
 if not found then raise exception 'That share class does not exist.'; end if;
 if kind_='issue' then
  if not c.active then raise exception 'Shares cannot be issued in a closed class.'; end if;
  if from_holder_ is not null or to_holder_ is null then raise exception 'An issue goes to one shareholder.'; end if;
  if c.authorized_shares is not null and public.eq_issued(class_id_)+shares_>c.authorized_shares then
   raise exception 'This would go over the % authorized shares of class % (% already issued).', c.authorized_shares, c.code, public.eq_issued(class_id_); end if;
 elsif kind_='transfer' then
  if from_holder_ is null or to_holder_ is null or from_holder_=to_holder_ then raise exception 'A transfer goes from one shareholder to a different one.'; end if;
 else
  if from_holder_ is null or to_holder_ is not null then raise exception 'A cancellation takes shares from one shareholder.'; end if;
 end if;
 if to_holder_ is not null and not exists(select 1 from public.hq_eq_holders where id=to_holder_) then raise exception 'That shareholder does not exist.'; end if;
 if from_holder_ is not null then
  if not exists(select 1 from public.hq_eq_holders where id=from_holder_) then raise exception 'That shareholder does not exist.'; end if;
  held:=public.eq_balance(from_holder_,class_id_);
  if held<shares_ then raise exception 'They hold only % shares of class %.', held, c.code; end if;
 end if;
 insert into public.hq_eq_ledger(kind,class_id,from_holder,to_holder,shares,price_per_share,effective_date,reference,note)
 values(kind_,class_id_,from_holder_,to_holder_,shares_,price_per_share_,effective_date_,btrim(coalesce(reference_,'')),btrim(coalesce(note_,''))) returning id into out_id;
 perform public.gov_log('equity.'||kind_,'allowed','warning',null,jsonb_build_object('app_no',38,'ledger_id',out_id,'class',c.code),null,
  jsonb_build_object('from',from_holder_,'to',to_holder_,'shares',shares_,'price_per_share',price_per_share_,'effective_date',effective_date_),left(coalesce(nullif(btrim(note_),''),'Share '||kind_),500));
 return out_id;
end $$;

-- =====================================================================================================
-- App 39 ESG
-- =====================================================================================================
create table public.hq_esg_metrics(
 id bigint generated always as identity primary key,
 pillar text not null check(pillar in ('E','S','G')),
 name text not null check(char_length(btrim(name)) between 2 and 120),
 unit text not null default '' check(char_length(unit)<=30),
 direction text not null default 'higher' check(direction in ('higher','lower','none')),
 description text not null default '' check(char_length(description)<=500),
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create unique index hq_esg_metrics_name_uq on public.hq_esg_metrics(lower(btrim(name)));
create table public.hq_esg_goals(
 id bigint generated always as identity primary key,
 metric_id bigint not null references public.hq_esg_metrics(id) on delete restrict,
 title text not null check(char_length(btrim(title)) between 2 and 160),
 baseline numeric(20,4),
 target numeric(20,4) not null,
 due_date date not null,
 status text not null default 'active' check(status in ('active','achieved','missed','dropped')),
 status_note text not null default '' check(char_length(status_note)<=500),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index hq_esg_goals_metric_idx on public.hq_esg_goals(metric_id,status);
create table public.hq_esg_entries(
 id bigint generated always as identity primary key,
 metric_id bigint not null references public.hq_esg_metrics(id) on delete restrict,
 period_start date not null,
 period_end date not null check(period_end>=period_start),
 value numeric(20,4) not null,
 note text not null default '' check(char_length(note)<=500),
 evidence text not null default '' check(char_length(evidence)<=300),
 supersedes bigint unique references public.hq_esg_entries(id) on delete restrict,
 recorded_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_esg_entries_metric_idx on public.hq_esg_entries(metric_id,period_end desc);
alter table public.hq_esg_metrics enable row level security;
alter table public.hq_esg_goals enable row level security;
alter table public.hq_esg_entries enable row level security;
revoke all on public.hq_esg_metrics,public.hq_esg_goals,public.hq_esg_entries from public,anon,authenticated;

create or replace function public.hq_esg_entries_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'ESG entries are append-only. Add a correction that replaces the entry.'; end $$;
create trigger hq_esg_entries_immutable before update or delete on public.hq_esg_entries for each row execute function public.hq_esg_entries_immutable();
create trigger log_hq_esg_metrics after insert or update on public.hq_esg_metrics for each row execute function public.log_activity();
create trigger log_hq_esg_goals after insert or update on public.hq_esg_goals for each row execute function public.log_activity();
create trigger log_hq_esg_entries after insert on public.hq_esg_entries for each row execute function public.log_activity();

create or replace function public.esg_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('esg.view') or public.has_permission('esg.manage')
  when 'manage' then public.has_permission('esg.manage')
  else false end)
$$;

create or replace function public.esg_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.esg_can('view') then raise exception 'You cannot see the ESG records.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',public.esg_can('manage'),
  'metrics',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'pillar',m.pillar,'name',m.name,'unit',m.unit,'direction',m.direction,'description',m.description,'active',m.active) order by m.pillar,m.name),'[]'::jsonb) from public.hq_esg_metrics m),
  'goals',(select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'metric_id',g.metric_id,'title',g.title,'baseline',g.baseline,'target',g.target,'due_date',g.due_date,'status',g.status,'status_note',g.status_note) order by g.due_date),'[]'::jsonb) from public.hq_esg_goals g),
  'entries',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'metric_id',e.metric_id,'period_start',e.period_start,'period_end',e.period_end,'value',e.value,'note',e.note,'evidence',e.evidence,'supersedes',e.supersedes,
     'replaced',exists(select 1 from public.hq_esg_entries x where x.supersedes=e.id),'created_at',e.created_at,
     'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.recorded_by)) order by e.period_end desc,e.id desc),'[]'::jsonb)
     from (select * from public.hq_esg_entries order by period_end desc,id desc limit 1000) e));
end $$;

create or replace function public.esg_metric_save(id_ bigint,pillar_ text,name_ text,unit_ text,direction_ text,description_ text,active_ boolean default true) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.esg_can('manage') then raise exception 'You cannot change ESG metrics.' using errcode='42501'; end if;
 if pillar_ not in ('E','S','G') or char_length(btrim(coalesce(name_,''))) not between 2 and 120 or char_length(coalesce(unit_,''))>30
    or direction_ not in ('higher','lower','none') or char_length(coalesce(description_,''))>500 then
  raise exception 'Check the pillar, metric name, unit and which direction is better.'; end if;
 if exists(select 1 from public.hq_esg_metrics m where lower(btrim(m.name))=lower(btrim(name_)) and m.id is distinct from id_) then raise exception 'A metric with this name already exists.'; end if;
 if id_ is null then
  insert into public.hq_esg_metrics(pillar,name,unit,direction,description) values(pillar_,btrim(name_),btrim(coalesce(unit_,'')),direction_,coalesce(description_,'')) returning id into out_id;
  return out_id;
 end if;
 update public.hq_esg_metrics set pillar=pillar_,name=btrim(name_),unit=btrim(coalesce(unit_,'')),direction=direction_,description=coalesce(description_,''),active=coalesce(active_,true),updated_at=now() where id=id_;
 if not found then raise exception 'That metric does not exist.'; end if;
 return id_;
end $$;

create or replace function public.esg_goal_save(id_ bigint,metric_id_ bigint,title_ text,baseline_ numeric,target_ numeric,due_date_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.esg_can('manage') then raise exception 'You cannot change ESG goals.' using errcode='42501'; end if;
 if not exists(select 1 from public.hq_esg_metrics where id=metric_id_ and active) then raise exception 'Choose an active metric.'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 2 and 160 or target_ is null or due_date_ is null then raise exception 'Give the goal a title, a target and a due date.'; end if;
 if id_ is null then
  insert into public.hq_esg_goals(metric_id,title,baseline,target,due_date) values(metric_id_,btrim(title_),baseline_,target_,due_date_) returning id into out_id;
  return out_id;
 end if;
 update public.hq_esg_goals set metric_id=metric_id_,title=btrim(title_),baseline=baseline_,target=target_,due_date=due_date_,updated_at=now() where id=id_ and status='active';
 if not found then raise exception 'Only an active goal can be changed.'; end if;
 return id_;
end $$;

create or replace function public.esg_goal_status(id_ bigint,status_ text,note_ text) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.esg_can('manage') then raise exception 'You cannot change ESG goals.' using errcode='42501'; end if;
 if status_ not in ('active','achieved','missed','dropped') then raise exception 'Choose active, achieved, missed or dropped.'; end if;
 if status_ in ('missed','dropped') and char_length(btrim(coalesce(note_,'')))<3 then raise exception 'Give a short reason.'; end if;
 if char_length(coalesce(note_,''))>500 then raise exception 'The note is too long.'; end if;
 update public.hq_esg_goals set status=status_,status_note=btrim(coalesce(note_,'')),updated_at=now() where id=id_ and status<>status_;
 if not found then raise exception 'That goal does not exist or already has this status.'; end if;
 return id_;
end $$;

create or replace function public.esg_entry_add(metric_id_ bigint,period_start_ date,period_end_ date,value_ numeric,note_ text,evidence_ text,supersedes_ bigint default null) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old public.hq_esg_entries%rowtype;
begin
 if not public.esg_can('manage') then raise exception 'You cannot record ESG entries.' using errcode='42501'; end if;
 if not exists(select 1 from public.hq_esg_metrics where id=metric_id_) then raise exception 'Choose a metric.'; end if;
 if period_start_ is null or period_end_ is null or period_end_<period_start_ then raise exception 'The period must end on or after its start.'; end if;
 if period_start_>current_date then raise exception 'The period cannot start in the future.'; end if;
 if value_ is null or abs(value_)>9999999999999999 then raise exception 'Enter the value as a number.'; end if;
 if char_length(coalesce(note_,''))>500 or char_length(coalesce(evidence_,''))>300 then raise exception 'The note or evidence is too long.'; end if;
 if supersedes_ is not null then
  select * into old from public.hq_esg_entries where id=supersedes_ for update;
  if not found or old.metric_id<>metric_id_ then raise exception 'A correction must replace an entry of the same metric.'; end if;
  if exists(select 1 from public.hq_esg_entries where supersedes=supersedes_) then raise exception 'That entry was already corrected. Correct the newest one.'; end if;
  if char_length(btrim(coalesce(note_,'')))<3 then raise exception 'Say why the entry is corrected.'; end if;
 end if;
 insert into public.hq_esg_entries(metric_id,period_start,period_end,value,note,evidence,supersedes)
 values(metric_id_,period_start_,period_end_,value_,btrim(coalesce(note_,'')),btrim(coalesce(evidence_,'')),supersedes_) returning id into out_id;
 return out_id;
end $$;

-- ---------- function access ----------
revoke all on function public.hq_eq_ledger_immutable(),public.hq_esg_entries_immutable() from public,anon,authenticated;
revoke all on function public.eq_can(text),public.eq_balance(bigint,bigint),public.eq_issued(bigint),public.eq_context(),
 public.eq_class_save(bigint,text,text,numeric,numeric,text,numeric,text,boolean),public.eq_holder_save(bigint,text,text,text,text,text),
 public.eq_record(text,bigint,bigint,bigint,numeric,numeric,date,text,text),
 public.esg_can(text),public.esg_context(),public.esg_metric_save(bigint,text,text,text,text,text,boolean),
 public.esg_goal_save(bigint,bigint,text,numeric,numeric,date),public.esg_goal_status(bigint,text,text),
 public.esg_entry_add(bigint,date,date,numeric,text,text,bigint) from public,anon;
revoke all on function public.eq_balance(bigint,bigint),public.eq_issued(bigint) from authenticated;
grant execute on function public.eq_can(text),public.eq_context(),
 public.eq_class_save(bigint,text,text,numeric,numeric,text,numeric,text,boolean),public.eq_holder_save(bigint,text,text,text,text,text),
 public.eq_record(text,bigint,bigint,bigint,numeric,numeric,date,text,text),
 public.esg_can(text),public.esg_context(),public.esg_metric_save(bigint,text,text,text,text,text,boolean),
 public.esg_goal_save(bigint,bigint,text,numeric,numeric,date),public.esg_goal_status(bigint,text,text),
 public.esg_entry_add(bigint,date,date,numeric,text,text,bigint) to authenticated;
commit;
