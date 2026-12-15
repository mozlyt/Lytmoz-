-- App 65 Repairs & Returns: return authorization and repair case control.
begin;
insert into public.org_permissions(key,description) values
('repairs.view','View repairs and returns cases'),('repairs.manage','Register and progress repairs and returns'),('repairs.review','Review return authorization decisions')
on conflict(key) do update set description=excluded.description;

create table public.hq_repairs_cases(
 id bigint generated always as identity primary key,
 case_ref text not null unique check(char_length(trim(case_ref)) between 2 and 40),
 case_type text not null check(case_type in ('return','repair')),
 customer_name text not null check(char_length(trim(customer_name)) between 2 and 160),
 contact text not null default '' check(char_length(contact)<=80),
 product_code text not null check(char_length(trim(product_code)) between 1 and 80),
 serial_number text not null default '' check(char_length(serial_number)<=100),
 order_reference text not null default '' check(char_length(order_reference)<=80),
 warranty_status text not null default 'unknown' check(warranty_status in ('unknown','in_warranty','out_of_warranty')),
 reason text not null check(char_length(trim(reason)) between 5 and 2000),
 status text not null,
 resolution text not null default '' check(char_length(resolution)<=2000),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check((case_type='return' and status in ('requested','approved','rejected','received','inspected','refunded','exchanged','closed')) or
       (case_type='repair' and status in ('intake','diagnosing','awaiting_parts','in_repair','quality_check','ready','returned','cancelled')))
);
create index hq_repairs_cases_status_idx on public.hq_repairs_cases(case_type,status,updated_at desc);
create table public.hq_repairs_events(
 id bigint generated always as identity primary key,
 case_id bigint not null references public.hq_repairs_cases(id) on delete restrict,
 event_type text not null check(char_length(event_type) between 2 and 60),
 from_status text,to_status text,note text not null default '' check(char_length(note)<=1000),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_repairs_events_case_idx on public.hq_repairs_events(case_id,created_at desc);
alter table public.hq_repairs_cases enable row level security;
alter table public.hq_repairs_events enable row level security;
revoke all on public.hq_repairs_cases,public.hq_repairs_events from public,anon,authenticated;
revoke all on sequence public.hq_repairs_cases_id_seq,public.hq_repairs_events_id_seq from public,anon,authenticated;
create or replace function public.hq_repairs_event_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Repairs and returns history is append-only.';end $$;
create trigger hq_repairs_events_immutable before update or delete on public.hq_repairs_events for each row execute function public.hq_repairs_event_immutable();

create or replace function public.rr_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('repairs.manage'); can_review boolean:=public.is_admin() or public.has_permission('repairs.review'); can_view boolean:=public.is_admin() or public.has_permission('repairs.view');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not(can_manage or can_review or can_view) then raise exception 'You cannot access Repairs & Returns.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,'can_review',can_review,
 'cases',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'reference',c.case_ref,'case_type',c.case_type,'customer_name',c.customer_name,'contact',c.contact,'product_code',c.product_code,'serial_number',c.serial_number,'order_reference',c.order_reference,'warranty_status',c.warranty_status,'reason',c.reason,'status',c.status,'resolution',c.resolution,'created_at',c.created_at,'updated_at',c.updated_at) order by c.updated_at desc),'[]'::jsonb) from public.hq_repairs_cases c),
 'events',(select coalesce(jsonb_agg(jsonb_build_object('case_reference',c.case_ref,'event_type',e.event_type,'note',e.note,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_repairs_events order by created_at desc limit 200) e join public.hq_repairs_cases c on c.id=e.case_id));
end $$;

create or replace function public.rr_case_create(case_type_ text,case_ref_ text,customer_name_ text,contact_ text,product_code_ text,serial_number_ text,order_reference_ text,warranty_status_ text,reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; initial_status text;
begin
 if not(public.is_admin() or public.has_permission('repairs.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot register cases.' using errcode='42501';end if;
 if case_type_ not in ('return','repair') or char_length(trim(coalesce(case_ref_,''))) not between 2 and 40 or char_length(trim(coalesce(customer_name_,''))) not between 2 and 160 or char_length(coalesce(contact_,''))>80 or char_length(trim(coalesce(product_code_,''))) not between 1 and 80 or char_length(coalesce(serial_number_,''))>100 or char_length(coalesce(order_reference_,''))>80 or warranty_status_ not in ('unknown','in_warranty','out_of_warranty') or char_length(trim(coalesce(reason_,''))) not between 5 and 2000 then raise exception 'Check the case details.';end if;
 initial_status:=case when case_type_='return' then 'requested' else 'intake' end;
 insert into public.hq_repairs_cases(case_ref,case_type,customer_name,contact,product_code,serial_number,order_reference,warranty_status,reason,status)
 values(trim(case_ref_),case_type_,trim(customer_name_),coalesce(contact_,''),trim(product_code_),coalesce(serial_number_,''),coalesce(order_reference_,''),warranty_status_,trim(reason_),initial_status) returning id into out_id;
 insert into public.hq_repairs_events(case_id,event_type,to_status,note) values(out_id,'case_registered',initial_status,'Case registered.');return out_id;
end $$;

create or replace function public.rr_case_transition(case_id_ bigint,next_status_ text,note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_repairs_cases%rowtype; allowed boolean:=false;
begin
 if not(public.is_admin() or public.has_permission('repairs.manage') or public.has_permission('repairs.review')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot update cases.' using errcode='42501';end if;
 if char_length(coalesce(note_,''))>1000 then raise exception 'Update note is too long.';end if;
 select * into c from public.hq_repairs_cases where id=case_id_ for update;if not found then raise exception 'Case not found.';end if;
 if c.case_type='return' and c.status='requested' and next_status_ in ('approved','rejected') then
   if not(public.is_admin() or public.has_permission('repairs.review')) then raise exception 'Return authorization requires reviewer permission.' using errcode='42501';end if;allowed:=true;
 elsif public.is_admin() or public.has_permission('repairs.manage') then
   allowed:=case c.case_type
    when 'return' then (c.status='approved' and next_status_='received') or (c.status='received' and next_status_='inspected') or (c.status='inspected' and next_status_ in ('refunded','exchanged','closed'))
    when 'repair' then (c.status='intake' and next_status_ in ('diagnosing','cancelled')) or (c.status='diagnosing' and next_status_ in ('awaiting_parts','in_repair','cancelled')) or (c.status='awaiting_parts' and next_status_ in ('in_repair','cancelled')) or (c.status='in_repair' and next_status_ in ('quality_check','awaiting_parts','cancelled')) or (c.status='quality_check' and next_status_ in ('in_repair','ready')) or (c.status='ready' and next_status_='returned')
    else false end;
 end if;
 if not allowed then raise exception 'That status transition is not allowed for this case.';end if;
 update public.hq_repairs_cases set status=next_status_,updated_at=now(),resolution=case when next_status_ in ('refunded','exchanged','closed','returned','cancelled','rejected') and note_<>'' then note_ else resolution end where id=case_id_;
 insert into public.hq_repairs_events(case_id,event_type,from_status,to_status,note) values(case_id_, 'status_changed',c.status,next_status_,coalesce(note_,''));return case_id_;
end $$;

revoke all on function public.hq_repairs_event_immutable(),public.rr_context(),public.rr_case_create(text,text,text,text,text,text,text,text,text),public.rr_case_transition(bigint,text,text) from public,anon;
grant execute on function public.rr_context(),public.rr_case_create(text,text,text,text,text,text,text,text,text),public.rr_case_transition(bigint,text,text) to authenticated;
commit;
