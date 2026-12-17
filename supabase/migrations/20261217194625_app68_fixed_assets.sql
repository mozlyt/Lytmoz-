-- App 68 Fixed Assets: asset register, straight-line estimate inputs and immutable asset history.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('fixedassets.view','View fixed asset records and depreciation estimates',68,'normal'),
 ('fixedassets.manage','Register fixed assets',68,'sensitive'),
 ('fixedassets.dispose','Retire or dispose of fixed assets',68,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_fixed_assets(
 id bigint generated always as identity primary key,
 reference text not null unique check(char_length(trim(reference)) between 2 and 40),
 name text not null check(char_length(trim(name)) between 2 and 160),
 category text not null check(char_length(trim(category)) between 2 and 80),
 asset_tag text not null default '' check(char_length(asset_tag)<=80),
 serial_number text not null default '' check(char_length(serial_number)<=120),
 currency text not null default 'GHS' check(currency in ('GHS','USD','NGN')),
 acquisition_date date not null,
 acquisition_cost numeric(16,2) not null check(acquisition_cost>0),
 salvage_value numeric(16,2) not null default 0 check(salvage_value>=0 and salvage_value<=acquisition_cost),
 useful_life_months integer not null check(useful_life_months between 1 and 1200),
 depreciation_method text not null default 'straight_line' check(depreciation_method='straight_line'),
 location text not null default '' check(char_length(location)<=160),
 custodian text not null default '' check(char_length(custodian)<=160),
 status text not null default 'active' check(status in ('active','disposed','retired')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index hq_fixed_assets_status_idx on public.hq_fixed_assets(status,category,acquisition_date desc);
create table public.hq_fixed_asset_events(
 id bigint generated always as identity primary key,
 asset_id bigint not null references public.hq_fixed_assets(id) on delete restrict,
 event_type text not null check(char_length(event_type) between 2 and 60),
 note text not null default '' check(char_length(note)<=500),
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_fixed_asset_events_asset_idx on public.hq_fixed_asset_events(asset_id,created_at desc);
alter table public.hq_fixed_assets enable row level security;
alter table public.hq_fixed_asset_events enable row level security;
revoke all on public.hq_fixed_assets,public.hq_fixed_asset_events from public,anon,authenticated;
revoke all on sequence public.hq_fixed_assets_id_seq,public.hq_fixed_asset_events_id_seq from public,anon,authenticated;

create or replace function public.hq_fixed_asset_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Fixed asset history is append-only.';end $$;
create trigger hq_fixed_asset_events_immutable before update or delete on public.hq_fixed_asset_events for each row execute function public.hq_fixed_asset_events_immutable();

create or replace function public.fa_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('fixedassets.manage');can_dispose boolean:=public.is_admin() or public.has_permission('fixedassets.dispose');can_view boolean:=public.is_admin() or public.has_permission('fixedassets.view');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not(can_manage or can_dispose or can_view) then raise exception 'You cannot access Fixed Assets.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,'can_dispose',can_dispose,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'reference',a.reference,'name',a.name,'category',a.category,'tag',a.asset_tag,'serial_number',a.serial_number,'currency',a.currency,'acquisition_date',a.acquisition_date,'acquisition_cost',a.acquisition_cost,'salvage_value',a.salvage_value,'useful_life_months',a.useful_life_months,'depreciation_method',a.depreciation_method,'location',a.location,'custodian',a.custodian,'status',a.status,'created_at',a.created_at,'updated_at',a.updated_at) order by a.status,a.name),'[]'::jsonb) from public.hq_fixed_assets a),
 'events',(select coalesce(jsonb_agg(jsonb_build_object('reference',a.reference,'event_type',e.event_type,'note',e.note,'detail',e.detail,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_fixed_asset_events order by created_at desc limit 300)e join public.hq_fixed_assets a on a.id=e.asset_id));
end $$;

create or replace function public.fa_asset_create(reference_ text,name_ text,category_ text,tag_ text,serial_number_ text,currency_ text,acquisition_date_ date,acquisition_cost_ numeric,salvage_value_ numeric,useful_life_months_ integer,location_ text,custodian_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not(public.is_admin() or public.has_permission('fixedassets.manage')) or not public.is_staff() then raise exception 'You cannot register fixed assets.' using errcode='42501';end if;
 if char_length(trim(coalesce(reference_,''))) not between 2 and 40 or char_length(trim(coalesce(name_,''))) not between 2 and 160 or char_length(trim(coalesce(category_,''))) not between 2 and 80 or char_length(coalesce(tag_,''))>80 or char_length(coalesce(serial_number_,''))>120 or currency_ not in ('GHS','USD','NGN') or acquisition_date_ is null or acquisition_date_>current_date or acquisition_cost_ is null or acquisition_cost_<=0 or acquisition_cost_>99999999999999.99 or salvage_value_ is null or salvage_value_<0 or salvage_value_>acquisition_cost_ or useful_life_months_ not between 1 and 1200 or char_length(coalesce(location_,''))>160 or char_length(coalesce(custodian_,''))>160 then raise exception 'Check the asset identity, date, currency, cost, salvage value and useful life.';end if;
 insert into public.hq_fixed_assets(reference,name,category,asset_tag,serial_number,currency,acquisition_date,acquisition_cost,salvage_value,useful_life_months,location,custodian)
 values(trim(reference_),trim(name_),trim(category_),coalesce(tag_,''),coalesce(serial_number_,''),currency_,acquisition_date_,acquisition_cost_,salvage_value_,useful_life_months_,coalesce(location_,''),coalesce(custodian_,'')) returning id into out_id;
 insert into public.hq_fixed_asset_events(asset_id,event_type,note,detail) values(out_id,'asset_registered','Asset added to the register.',jsonb_build_object('reference',reference_,'currency',currency_,'acquisition_cost',acquisition_cost_,'salvage_value',salvage_value_,'useful_life_months',useful_life_months_,'depreciation_method','straight_line'));
 return out_id;
end $$;

create or replace function public.fa_asset_status(asset_id_ bigint,next_status_ text,note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare a public.hq_fixed_assets%rowtype;
begin
 if not(public.is_admin() or public.has_permission('fixedassets.dispose')) or not public.is_staff() then raise exception 'You cannot dispose or retire fixed assets.' using errcode='42501';end if;
 if next_status_ not in ('disposed','retired') or char_length(trim(coalesce(note_,'')))<3 or char_length(note_)>500 then raise exception 'Choose a valid status and provide a reason.';end if;
 select * into a from public.hq_fixed_assets where id=asset_id_ for update;
 if not found or a.status<>'active' then raise exception 'Only active assets can be disposed or retired.';end if;
 update public.hq_fixed_assets set status=next_status_,updated_at=now() where id=asset_id_;
 insert into public.hq_fixed_asset_events(asset_id,event_type,note,detail) values(asset_id_,case when next_status_='disposed' then 'asset_disposed' else 'asset_retired' end,trim(note_),jsonb_build_object('from_status','active','to_status',next_status_));
 return asset_id_;
end $$;

revoke all on function public.hq_fixed_asset_events_immutable(),public.fa_context(),public.fa_asset_create(text,text,text,text,text,text,date,numeric,numeric,integer,text,text),public.fa_asset_status(bigint,text,text) from public,anon;
grant execute on function public.fa_context(),public.fa_asset_create(text,text,text,text,text,text,date,numeric,numeric,integer,text,text),public.fa_asset_status(bigint,text,text) to authenticated;
revoke all on function public.hq_fixed_asset_events_immutable() from public,anon,authenticated;
commit;
