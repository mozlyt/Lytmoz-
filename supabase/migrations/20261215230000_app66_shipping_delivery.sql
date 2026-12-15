-- App 66 Shipping & Delivery: dispatch jobs and immutable tracking history.
begin;
insert into public.org_permissions(key,description) values
('delivery.view','View shipping and delivery dispatch jobs'),('delivery.manage','Create and manage shipping and delivery jobs')
on conflict(key) do update set description=excluded.description;

create table public.hq_delivery_jobs(
 id bigint generated always as identity primary key,
 reference text not null unique check(char_length(trim(reference)) between 2 and 40),
 order_reference text not null default '' check(char_length(order_reference)<=80),
 recipient_name text not null check(char_length(trim(recipient_name)) between 2 and 160),
 recipient_contact text not null check(char_length(trim(recipient_contact)) between 3 and 80),
 pickup_address text not null check(char_length(trim(pickup_address)) between 3 and 500),
 delivery_address text not null check(char_length(trim(delivery_address)) between 3 and 500),
 scheduled_date date,
 rider_name text not null default '' check(char_length(rider_name)<=120),
 rider_contact text not null default '' check(char_length(rider_contact)<=80),
 instructions text not null default '' check(char_length(instructions)<=1000),
 status text not null default 'queued' check(status in ('queued','assigned','picked_up','in_transit','delivered','failed','returned','cancelled')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index hq_delivery_jobs_status_idx on public.hq_delivery_jobs(status,scheduled_date,updated_at desc);
create table public.hq_delivery_events(
 id bigint generated always as identity primary key,
 job_id bigint not null references public.hq_delivery_jobs(id) on delete restrict,
 event_type text not null check(char_length(event_type) between 2 and 60),
 from_status text,to_status text,note text not null default '' check(char_length(note)<=1000),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_delivery_events_job_idx on public.hq_delivery_events(job_id,created_at desc);
alter table public.hq_delivery_jobs enable row level security;
alter table public.hq_delivery_events enable row level security;
revoke all on public.hq_delivery_jobs,public.hq_delivery_events from public,anon,authenticated;
revoke all on sequence public.hq_delivery_jobs_id_seq,public.hq_delivery_events_id_seq from public,anon,authenticated;
create or replace function public.hq_delivery_events_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Delivery tracking history is append-only.';end $$;
create trigger hq_delivery_events_immutable before update or delete on public.hq_delivery_events for each row execute function public.hq_delivery_events_immutable();

create or replace function public.sd_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('delivery.manage');can_view boolean:=public.is_admin() or public.has_permission('delivery.view');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not(can_manage or can_view) then raise exception 'You cannot access Shipping & Delivery.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,
 'jobs',(select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'reference',j.reference,'order_reference',j.order_reference,'recipient_name',j.recipient_name,'recipient_contact',j.recipient_contact,'pickup_address',j.pickup_address,'delivery_address',j.delivery_address,'scheduled_date',j.scheduled_date,'rider_name',j.rider_name,'rider_contact',j.rider_contact,'instructions',j.instructions,'status',j.status,'created_at',j.created_at,'updated_at',j.updated_at) order by j.scheduled_date nulls last,j.created_at desc),'[]'::jsonb) from public.hq_delivery_jobs j),
 'events',(select coalesce(jsonb_agg(jsonb_build_object('reference',j.reference,'event_type',e.event_type,'from_status',e.from_status,'to_status',e.to_status,'note',e.note,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_delivery_events order by created_at desc limit 250)e join public.hq_delivery_jobs j on j.id=e.job_id));
end $$;

create or replace function public.sd_job_create(reference_ text,order_reference_ text,recipient_name_ text,recipient_contact_ text,pickup_address_ text,delivery_address_ text,scheduled_date_ date,rider_name_ text,rider_contact_ text,instructions_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not(public.is_admin() or public.has_permission('delivery.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot create delivery jobs.' using errcode='42501';end if;
 if char_length(trim(coalesce(reference_,''))) not between 2 and 40 or char_length(trim(coalesce(recipient_name_,''))) not between 2 and 160 or char_length(trim(coalesce(recipient_contact_,''))) not between 3 and 80 or char_length(trim(coalesce(pickup_address_,''))) not between 3 and 500 or char_length(trim(coalesce(delivery_address_,''))) not between 3 and 500 or char_length(coalesce(order_reference_,''))>80 or char_length(coalesce(rider_name_,''))>120 or char_length(coalesce(rider_contact_,''))>80 or char_length(coalesce(instructions_,''))>1000 then raise exception 'Check the delivery details.';end if;
 insert into public.hq_delivery_jobs(reference,order_reference,recipient_name,recipient_contact,pickup_address,delivery_address,scheduled_date,rider_name,rider_contact,instructions,status)
 values(trim(reference_),coalesce(order_reference_,''),trim(recipient_name_),trim(recipient_contact_),trim(pickup_address_),trim(delivery_address_),scheduled_date_,coalesce(rider_name_,''),coalesce(rider_contact_,''),coalesce(instructions_,''),case when coalesce(trim(rider_name_),'')<>'' then 'assigned' else 'queued' end) returning id into out_id;
 insert into public.hq_delivery_events(job_id,event_type,to_status,note) values(out_id,'dispatch_created',(select status from public.hq_delivery_jobs where id=out_id),'Dispatch job created.');return out_id;
end $$;

create or replace function public.sd_job_transition(job_id_ bigint,next_status_ text,note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare j public.hq_delivery_jobs%rowtype;allowed boolean:=false;
begin
 if not(public.is_admin() or public.has_permission('delivery.manage')) or not public.ap_active_staff(auth.uid()) then raise exception 'You cannot update delivery jobs.' using errcode='42501';end if;
 if char_length(coalesce(note_,''))>1000 then raise exception 'Update note is too long.';end if;
 select * into j from public.hq_delivery_jobs where id=job_id_ for update;if not found then raise exception 'Delivery job not found.';end if;
 allowed:=case j.status when 'queued' then next_status_ in ('assigned','cancelled') when 'assigned' then next_status_ in ('picked_up','cancelled') when 'picked_up' then next_status_ in ('in_transit','failed') when 'in_transit' then next_status_ in ('delivered','failed') when 'failed' then next_status_ in ('queued','returned') else false end;
 if not allowed then raise exception 'That delivery status transition is not allowed.';end if;
 update public.hq_delivery_jobs set status=next_status_,updated_at=now() where id=job_id_;
 insert into public.hq_delivery_events(job_id,event_type,from_status,to_status,note) values(job_id_,'status_changed',j.status,next_status_,coalesce(note_,''));return job_id_;
end $$;

revoke all on function public.hq_delivery_events_immutable(),public.sd_context(),public.sd_job_create(text,text,text,text,text,text,date,text,text,text),public.sd_job_transition(bigint,text,text) from public,anon;
grant execute on function public.sd_context(),public.sd_job_create(text,text,text,text,text,text,date,text,text,text),public.sd_job_transition(bigint,text,text) to authenticated;
commit;
