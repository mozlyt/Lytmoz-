-- Stand-in HQ tables for the Inventory and MOZLYT checks (1 Jan 2027): only the columns and rules these functions touch.
-- Use a throwaway database, never the live project.

create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claims', true)::json ->> 'sub', '')::uuid $$;
create table public.profiles(id uuid primary key, role text, name text, email text, created_at timestamptz default now());
create table public.connected_businesses(key text primary key, name text, enabled boolean);
create table public.inv_products(id bigint generated always as identity primary key, code text not null unique, name text not null, price numeric(12,2) not null, cost numeric(12,2) not null default 0, low_stock int not null default 5, active boolean not null default true, created_by uuid, created_at timestamptz not null default now(), barcode text, supplier_id bigint, kind text, unit text);
create table public.inv_moves(id bigint generated always as identity primary key, day date not null default current_date, product_id bigint not null references public.inv_products(id), kind text not null check (kind in ('in','out','return','adjust')), seller uuid, qty int not null check (qty<>0), unit_cost numeric, note text not null default '' check (char_length(note)<=500), recorded_by uuid not null references public.profiles(id), created_at timestamptz not null default now(), source text, check ((kind in ('out','return')) = (seller is not null)), check (kind='adjust' or qty>0));
alter table public.inv_moves add constraint inv_moves_source_check check (source is null or source='production');
create table public.pos_sales(product_id bigint, qty int, seller uuid);
create table public.logs(x jsonb);
create or replace function public.sm_can(w text) returns boolean language sql as $$ select coalesce(current_setting('t.can',true)='yes',false) $$;
create or replace function public.sm_log(a text,b text,c text,d jsonb) returns void language sql as $$ insert into public.logs values (jsonb_build_object('a',a,'b',b,'c',c,'d',d)) $$;
create or replace function public.sm_stock() returns table(product_id bigint, total integer) language sql stable as $$
 with m as (select product_id, sum(case when kind in ('in','adjust') then qty else 0 end) inadj from public.inv_moves group by product_id),
      s as (select product_id, sum(qty) sold from public.pos_sales group by product_id)
 select p.id, (coalesce(m.inadj,0)-coalesce(s.sold,0))::int from public.inv_products p left join m on m.product_id=p.id left join s on s.product_id=p.id $$;
insert into public.profiles values ('00000000-0000-0000-0000-0000000000a1','admin','Owner','o@x.com',now()-interval '1 year'),('00000000-0000-0000-0000-0000000000b1','staff','Ama','a@x.com',now());
insert into public.connected_businesses values ('mozlyt','MOZLYT',true),('farm','Farm',false);
