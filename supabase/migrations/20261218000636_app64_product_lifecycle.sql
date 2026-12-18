-- App 64 Product Lifecycle: revision control, version-scoped BOM and engineering changes.
-- Wave 4 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 64, anon revoked.
-- Separation of duties: whoever submits an engineering change cannot review it, the owner included.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('plm.view','View product lifecycle records',64,'normal'),
 ('plm.manage','Manage products, revisions and bills of materials',64,'normal'),
 ('plm.review','Review engineering changes',64,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_plm_products(
 id bigint generated always as identity primary key,
 product_code text not null unique check(product_code ~ '^[A-Za-z0-9][A-Za-z0-9._-]{1,39}$'),
 name text not null check(char_length(trim(name)) between 2 and 160),
 description text not null default '' check(char_length(description)<=2000),
 lifecycle_status text not null default 'development' check(lifecycle_status in ('development','active','retired')),
 current_version_id bigint,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table public.hq_plm_versions(
 id bigint generated always as identity primary key,
 product_id bigint not null references public.hq_plm_products(id) on delete restrict,
 revision text not null check(char_length(trim(revision)) between 1 and 32),
 summary text not null default '' check(char_length(summary)<=2000),
 specification jsonb not null default '{}'::jsonb check(jsonb_typeof(specification)='object'),
 status text not null default 'draft' check(status in ('draft','in_review','approved','superseded','rejected')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),approved_at timestamptz,
 unique(product_id,revision),unique(product_id,id)
);
alter table public.hq_plm_products add constraint hq_plm_current_version_fk foreign key(current_version_id) references public.hq_plm_versions(id) on delete restrict;
create table public.hq_plm_bom_lines(
 id bigint generated always as identity primary key,
 version_id bigint not null references public.hq_plm_versions(id) on delete restrict,
 line_no integer not null check(line_no between 1 and 10000),
 component_code text not null check(char_length(trim(component_code)) between 1 and 80),
 component_name text not null check(char_length(trim(component_name)) between 1 and 160),
 quantity numeric(16,4) not null check(quantity>0 and quantity<=1000000000),
 unit text not null check(char_length(trim(unit)) between 1 and 24),
 notes text not null default '' check(char_length(notes)<=500),created_at timestamptz not null default now(),
 unique(version_id,line_no),unique(version_id,component_code)
);
create table public.hq_plm_changes(
 id bigint generated always as identity primary key,
 change_ref text not null unique check(char_length(trim(change_ref)) between 2 and 40),
 product_id bigint not null references public.hq_plm_products(id) on delete restrict,
 from_version_id bigint,to_version_id bigint not null,
 title text not null check(char_length(trim(title)) between 3 and 180),
 reason text not null check(char_length(trim(reason)) between 5 and 2000),
 impact text not null default '' check(char_length(impact)<=2000),
 status text not null default 'draft' check(status in ('draft','submitted','approved','rejected','implemented','cancelled')),
 submitted_by uuid references public.profiles(id) on delete set null,reviewed_by uuid references public.profiles(id) on delete set null,
 review_note text not null default '' check(char_length(review_note)<=1000),
 submitted_at timestamptz,reviewed_at timestamptz,implemented_at timestamptz,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),created_at timestamptz not null default now(),
 foreign key(product_id,from_version_id) references public.hq_plm_versions(product_id,id) on delete restrict,
 foreign key(product_id,to_version_id) references public.hq_plm_versions(product_id,id) on delete restrict,
 check(from_version_id is null or from_version_id<>to_version_id)
);
create table public.hq_plm_events(
 id bigint generated always as identity primary key,
 entity_type text not null check(entity_type in ('product','version','bom','change')),
 entity_id bigint not null,event_type text not null,
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_plm_versions_product_idx on public.hq_plm_versions(product_id,created_at desc);
create index hq_plm_bom_version_idx on public.hq_plm_bom_lines(version_id,line_no);
create index hq_plm_changes_product_idx on public.hq_plm_changes(product_id,created_at desc);
create index hq_plm_events_entity_idx on public.hq_plm_events(entity_type,entity_id,created_at desc);

create or replace function public.hq_plm_event_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'PLM event history is append-only.'; end $$;
create trigger hq_plm_events_immutable before update or delete on public.hq_plm_events for each row execute function public.hq_plm_event_immutable();
create or replace function public.hq_plm_bom_guard() returns trigger language plpgsql set search_path='' as $$
declare v_status text; v_id bigint;
begin
 v_id:=case when tg_op='DELETE' then old.version_id else new.version_id end;
 select status into v_status from public.hq_plm_versions where id=v_id for update;
 if v_status is distinct from 'draft' then raise exception 'A BOM can only be edited while its product version is in draft.';end if;
 if tg_op='DELETE' then return old;end if;return new;
end $$;
create trigger hq_plm_bom_draft_only before insert or update or delete on public.hq_plm_bom_lines for each row execute function public.hq_plm_bom_guard();

alter table public.hq_plm_products enable row level security;
alter table public.hq_plm_versions enable row level security;
alter table public.hq_plm_bom_lines enable row level security;
alter table public.hq_plm_changes enable row level security;
alter table public.hq_plm_events enable row level security;
revoke all on public.hq_plm_products,public.hq_plm_versions,public.hq_plm_bom_lines,public.hq_plm_changes,public.hq_plm_events from public,anon,authenticated;
revoke all on sequence public.hq_plm_products_id_seq,public.hq_plm_versions_id_seq,public.hq_plm_bom_lines_id_seq,public.hq_plm_changes_id_seq,public.hq_plm_events_id_seq from public,anon,authenticated;

create or replace function public.plm_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('plm.manage'); can_review boolean:=public.is_admin() or public.has_permission('plm.review'); can_view boolean:=public.is_admin() or public.has_permission('plm.view');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not (can_manage or can_review or can_view) then raise exception 'You cannot access Product Lifecycle.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,'can_review',can_review,
 'products',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'code',p.product_code,'name',p.name,'description',p.description,'status',p.lifecycle_status,'current_version_id',p.current_version_id,'current_revision',(select v.revision from public.hq_plm_versions v where v.id=p.current_version_id)) order by p.updated_at desc),'[]'::jsonb) from public.hq_plm_products p),
 'versions',(select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'product_id',v.product_id,'revision',v.revision,'summary',v.summary,'status',v.status,'created_at',v.created_at,'approved_at',v.approved_at,'bom',(select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'line_no',b.line_no,'component_code',b.component_code,'component_name',b.component_name,'quantity',b.quantity,'unit',b.unit,'notes',b.notes) order by b.line_no),'[]'::jsonb) from public.hq_plm_bom_lines b where b.version_id=v.id)) order by v.created_at desc),'[]'::jsonb) from public.hq_plm_versions v),
 'changes',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'reference',c.change_ref,'product_id',c.product_id,'from_version_id',c.from_version_id,'to_version_id',c.to_version_id,'title',c.title,'reason',c.reason,'impact',c.impact,'status',c.status,'review_note',c.review_note,'created_at',c.created_at,'submitted_at',c.submitted_at,'reviewed_at',c.reviewed_at,'implemented_at',c.implemented_at,'submitted_by',c.submitted_by,'reviewed_by',c.reviewed_by) order by c.created_at desc),'[]'::jsonb) from public.hq_plm_changes c),
 'events',(select coalesce(jsonb_agg(jsonb_build_object('entity_type',e.entity_type,'entity_id',e.entity_id,'event_type',e.event_type,'detail',e.detail,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_plm_events order by created_at desc limit 100) e));
end $$;

create or replace function public.plm_product_save(code_ text,name_ text,description_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('plm.manage')) or not public.is_staff() then raise exception 'You cannot manage products.' using errcode='42501';end if;
 if code_ !~ '^[A-Za-z0-9][A-Za-z0-9._-]{1,39}$' or char_length(trim(coalesce(name_,''))) not between 2 and 160 or char_length(coalesce(description_,''))>2000 then raise exception 'Check the product details.';end if;
 insert into public.hq_plm_products(product_code,name,description) values(trim(code_),trim(name_),coalesce(description_,'')) returning id into out_id;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('product',out_id,'product_created',jsonb_build_object('code',code_,'name',name_));return out_id;
end $$;

create or replace function public.plm_version_save(product_id_ bigint,revision_ text,summary_ text,specification_ jsonb default '{}'::jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('plm.manage')) or not public.is_staff() then raise exception 'You cannot create product revisions.' using errcode='42501';end if;
 if char_length(trim(coalesce(revision_,''))) not between 1 and 32 or char_length(coalesce(summary_,''))>2000 or jsonb_typeof(coalesce(specification_,'{}'::jsonb))<>'object' then raise exception 'Check the revision details.';end if;
 perform 1 from public.hq_plm_products where id=product_id_ for update;if not found then raise exception 'Product not found.';end if;
 insert into public.hq_plm_versions(product_id,revision,summary,specification) values(product_id_,trim(revision_),coalesce(summary_,''),coalesce(specification_,'{}'::jsonb)) returning id into out_id;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('version',out_id,'revision_created',jsonb_build_object('product_id',product_id_,'revision',revision_));return out_id;
end $$;

create or replace function public.plm_bom_line_save(version_id_ bigint,line_no_ integer,component_code_ text,component_name_ text,quantity_ numeric,unit_ text,notes_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('plm.manage')) or not public.is_staff() then raise exception 'You cannot manage bills of materials.' using errcode='42501';end if;
 if line_no_ not between 1 and 10000 or char_length(trim(coalesce(component_code_,''))) not between 1 and 80 or char_length(trim(coalesce(component_name_,''))) not between 1 and 160 or quantity_<=0 or quantity_>1000000000 or char_length(trim(coalesce(unit_,''))) not between 1 and 24 or char_length(coalesce(notes_,''))>500 then raise exception 'Check the BOM line details.';end if;
 perform 1 from public.hq_plm_versions where id=version_id_ and status='draft' for update;if not found then raise exception 'Choose a draft product revision.';end if;
 insert into public.hq_plm_bom_lines(version_id,line_no,component_code,component_name,quantity,unit,notes) values(version_id_,line_no_,trim(component_code_),trim(component_name_),quantity_,trim(unit_),coalesce(notes_,''))
 on conflict(version_id,line_no) do update set component_code=excluded.component_code,component_name=excluded.component_name,quantity=excluded.quantity,unit=excluded.unit,notes=excluded.notes returning id into out_id;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('bom',out_id,'bom_line_saved',jsonb_build_object('version_id',version_id_,'line_no',line_no_,'component_code',component_code_));return out_id;
end $$;

create or replace function public.plm_change_submit(change_ref_ text,product_id_ bigint,from_version_id_ bigint,to_version_id_ bigint,title_ text,reason_ text,impact_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; current_id bigint;
begin
 if not (public.is_admin() or public.has_permission('plm.manage')) or not public.is_staff() then raise exception 'You cannot submit engineering changes.' using errcode='42501';end if;
 if char_length(trim(coalesce(change_ref_,''))) not between 2 and 40 or char_length(trim(coalesce(title_,''))) not between 3 and 180 or char_length(trim(coalesce(reason_,''))) not between 5 and 2000 or char_length(coalesce(impact_,''))>2000 then raise exception 'Check the engineering change details.';end if;
 perform 1 from public.hq_plm_products where id=product_id_ for update;if not found then raise exception 'Product not found.';end if;
 select current_version_id into current_id from public.hq_plm_products where id=product_id_;
 if from_version_id_ is distinct from current_id then raise exception 'The source revision must be the product current approved revision.';end if;
 perform 1 from public.hq_plm_versions where id=to_version_id_ and product_id=product_id_ and status='draft' for update;if not found then raise exception 'Target revision must be a draft revision for this product.';end if;
 insert into public.hq_plm_changes(change_ref,product_id,from_version_id,to_version_id,title,reason,impact,status,submitted_by,submitted_at)
 values(trim(change_ref_),product_id_,from_version_id_,to_version_id_,trim(title_),trim(reason_),coalesce(impact_,''),'submitted',auth.uid(),now()) returning id into out_id;
 update public.hq_plm_versions set status='in_review' where id=to_version_id_;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('change',out_id,'change_submitted',jsonb_build_object('reference',change_ref_,'from_version_id',from_version_id_,'to_version_id',to_version_id_));return out_id;
end $$;

create or replace function public.plm_change_review(change_id_ bigint,decision_ text,note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_plm_changes%rowtype;
begin
 if not (public.is_admin() or public.has_permission('plm.review')) or not public.is_staff() then raise exception 'You cannot review engineering changes.' using errcode='42501';end if;
 if decision_ not in ('approved','rejected') or char_length(coalesce(note_,''))>1000 then raise exception 'Choose approve or reject and provide a valid note.';end if;
 select * into c from public.hq_plm_changes where id=change_id_ for update;if not found or c.status<>'submitted' then raise exception 'This change is not awaiting review.';end if;
 if c.submitted_by=auth.uid() then raise exception 'The submitter cannot approve or reject their own change.' using errcode='42501';end if;
 update public.hq_plm_changes set status=decision_,reviewed_by=auth.uid(),review_note=coalesce(note_,''),reviewed_at=now() where id=change_id_;
 update public.hq_plm_versions set status=case when decision_='approved' then 'approved' else 'rejected' end,approved_at=case when decision_='approved' then now() else null end where id=c.to_version_id;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('change',change_id_,'change_'||decision_,jsonb_build_object('note',coalesce(note_,'')));return change_id_;
end $$;

create or replace function public.plm_change_implement(change_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare c public.hq_plm_changes%rowtype;
begin
 if not (public.is_admin() or public.has_permission('plm.manage')) or not public.is_staff() then raise exception 'You cannot implement engineering changes.' using errcode='42501';end if;
 select * into c from public.hq_plm_changes where id=change_id_ for update;if not found or c.status<>'approved' then raise exception 'Only an approved change can be implemented.';end if;
 perform 1 from public.hq_plm_products where id=c.product_id for update;
 if (select current_version_id from public.hq_plm_products where id=c.product_id) is distinct from c.from_version_id then raise exception 'The product current revision changed; review the change again.';end if;
 if c.from_version_id is not null then update public.hq_plm_versions set status='superseded' where id=c.from_version_id;end if;
 update public.hq_plm_products set current_version_id=c.to_version_id,lifecycle_status='active',updated_at=now() where id=c.product_id;
 update public.hq_plm_changes set status='implemented',implemented_at=now() where id=change_id_;
 insert into public.hq_plm_events(entity_type,entity_id,event_type,detail) values('change',change_id_,'change_implemented',jsonb_build_object('active_version_id',c.to_version_id));return change_id_;
end $$;

revoke all on function public.hq_plm_event_immutable(),public.hq_plm_bom_guard(),public.plm_context(),public.plm_product_save(text,text,text),public.plm_version_save(bigint,text,text,jsonb),public.plm_bom_line_save(bigint,integer,text,text,numeric,text,text),public.plm_change_submit(text,bigint,bigint,bigint,text,text,text),public.plm_change_review(bigint,text,text),public.plm_change_implement(bigint) from public,anon;
grant execute on function public.plm_context(),public.plm_product_save(text,text,text),public.plm_version_save(bigint,text,text,jsonb),public.plm_bom_line_save(bigint,integer,text,text,numeric,text,text),public.plm_change_submit(text,bigint,bigint,bigint,text,text,text),public.plm_change_review(bigint,text,text),public.plm_change_implement(bigint) to authenticated;
revoke all on function public.hq_plm_event_immutable(), public.hq_plm_bom_guard() from public, anon, authenticated;
commit;
