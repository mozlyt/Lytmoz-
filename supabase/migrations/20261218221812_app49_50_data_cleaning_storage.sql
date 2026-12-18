-- Wave D, release 2: App 49 Data Cleaning and App 50 Data & storage (owner approved the plan, 18 Dec 2026).
--  * Data Cleaning finds likely duplicates and gaps: POS customers with the same name, suppliers sharing a phone or email,
--    suppliers with no phone or email, products with the same name, products for sale with no price or no cost, CRM leads
--    with the same WhatsApp number, and client accounts with the same phone. Nothing changes by itself.
--    Each finding can be set aside ("Not a problem", recorded). Two kinds can be merged after confirmation:
--      - customers: their sales move to the customer kept, then the duplicate is removed (a copy is kept in the history);
--      - suppliers: products and unpaid purchase orders move to the supplier kept; the duplicate is closed, not removed,
--        because paid purchase orders cannot change and stay with it.
--    Products, leads and client accounts are fixed in their own apps (Inventory, CRM, Clients); the screen opens them.
--    Key data.clean (sensitive). Needs you shows "Possible duplicates" to the people who can act on them.
--  * Data & storage is for the owner only and changes nothing: database size against the free plan's 500 MB, files per
--    storage area against 1 GB, records per app, and the largest tables.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('data.clean','Find and merge duplicate records; set data findings aside',49,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_dq_dismissed(
 id bigint generated always as identity primary key,
 finding text not null unique check (char_length(finding) between 3 and 300),
 reason text not null default '' check (char_length(reason) <= 300),
 dismissed_by uuid not null references public.profiles(id),
 dismissed_at timestamptz not null default now());

create table public.hq_dq_events(
 id bigint generated always as identity primary key,
 event_type text not null, finding text, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_dq_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Data cleaning history cannot be changed.'; end $$;
create trigger hq_dq_events_immutable before update or delete on public.hq_dq_events for each row execute function public.hq_dq_immutable();

alter table public.hq_dq_dismissed enable row level security;
alter table public.hq_dq_events enable row level security;
revoke all on public.hq_dq_dismissed, public.hq_dq_events from public, anon, authenticated;
revoke all on sequence public.hq_dq_dismissed_id_seq, public.hq_dq_events_id_seq from public, anon, authenticated;

create or replace function public.dq_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('data.clean'))
$$;
create or replace function public.dq_name(x text) returns text language sql immutable set search_path='' as $$
 select lower(regexp_replace(btrim(coalesce(x,'')),'\s+',' ','g'))
$$;
create or replace function public.dq_phone(x text) returns text language sql immutable set search_path='' as $$
 select case when length(regexp_replace(coalesce(x,''),'\D','','g')) = 12 and regexp_replace(coalesce(x,''),'\D','','g') like '233%'
   then '0'||substr(regexp_replace(coalesce(x,''),'\D','','g'),4) else regexp_replace(coalesce(x,''),'\D','','g') end
$$;

-- Every finding, worked out now from the records. A finding is named "<check>:<ids>" so setting it aside sticks to
-- exactly those records: if another duplicate joins later, it shows again.
create or replace function public.dq_findings() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare out jsonb := '[]'::jsonb;
begin
 if not public.dq_can() then raise exception 'You cannot open Data Cleaning.' using errcode='42501'; end if;
 -- customers with the same name
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','customer_name:'||ids,'check','customer_name','group','duplicates','app','pos','merge','customer',
   'title','Customers with the same name: '||shown,'records',recs) order by nm) from (
    select g.nm, (array_agg(btrim(c.full_name) order by c.id))[1] shown, string_agg(c.id::text,'-' order by c.id) ids,
      jsonb_agg(jsonb_build_object('id',c.id,'label',c.full_name,'detail',concat_ws(' · ',c.phone,nullif(c.location,''),
        (select count(*)||' sale(s)' from public.pos_sales s where s.customer_id=c.id)),'at',c.created_at) order by c.id) recs
    from (select public.dq_name(full_name) nm from public.pos_customers group by 1 having count(*) > 1) g
    join public.pos_customers c on public.dq_name(c.full_name)=g.nm group by g.nm limit 50) x),'[]'::jsonb);
 -- suppliers sharing a phone or an email
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','supplier_contact:'||ids,'check','supplier_contact','group','duplicates','app','purchase','merge','supplier',
   'title','Suppliers with the same '||what||': '||val,'records',recs) order by val) from (
    select g.what, g.val, string_agg(s.id::text,'-' order by s.id) ids,
      jsonb_agg(jsonb_build_object('id',s.id,'label',s.name,'detail',concat_ws(' · ',nullif(s.phone,''),nullif(s.email,''),case when s.active then null else 'closed' end,
        (select count(*)||' product(s)' from public.inv_products p where p.supplier_id=s.id),(select count(*)||' order(s)' from public.hq_purchase_orders o where o.supplier_id=s.id)),'at',s.created_at) order by s.id) recs
    from (select 'phone' what, public.dq_phone(phone) val from public.hq_suppliers where active and length(public.dq_phone(phone)) >= 6 group by 2 having count(*) > 1
          union all select 'email', lower(btrim(email)) from public.hq_suppliers where active and coalesce(btrim(email),'') <> '' group by 2 having count(*) > 1) g
    join public.hq_suppliers s on s.active and ((g.what='phone' and public.dq_phone(s.phone)=g.val) or (g.what='email' and lower(btrim(s.email))=g.val))
    group by g.what, g.val limit 50) x),'[]'::jsonb);
 -- products with the same name
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','product_name:'||ids,'check','product_name','group','duplicates','app','inventory','merge',null,
   'title','Products with the same name: '||shown,'records',recs) order by nm) from (
    select g.nm, (array_agg(btrim(p.name) order by p.id))[1] shown, string_agg(p.id::text,'-' order by p.id) ids,
      jsonb_agg(jsonb_build_object('id',p.id,'label',p.name,'detail',concat_ws(' · ',p.code,p.kind,'price '||coalesce(p.price::text,'—'),nullif(p.barcode,'')),'at',p.created_at) order by p.id) recs
    from (select public.dq_name(name) nm from public.inv_products where active group by 1 having count(*) > 1) g
    join public.inv_products p on p.active and public.dq_name(p.name)=g.nm group by g.nm limit 50) x),'[]'::jsonb);
 -- leads with the same WhatsApp number
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','lead_phone:'||ids,'check','lead_phone','group','duplicates','app','crm','merge',null,
   'title','Leads with the same WhatsApp number: '||val,'records',recs) order by val) from (
    select g.val, string_agg(l.id::text,'-' order by l.id) ids,
      jsonb_agg(jsonb_build_object('id',l.id,'label',l.name,'detail',concat_ws(' · ',l.whatsapp,l.status),'at',l.created_at) order by l.id) recs
    from (select public.dq_phone(whatsapp) val from public.leads group by 1 having count(*) > 1 and length(public.dq_phone(whatsapp)) >= 6) g
    join public.leads l on public.dq_phone(l.whatsapp)=g.val group by g.val limit 50) x),'[]'::jsonb);
 -- gaps: suppliers that cannot be reached
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','supplier_no_contact:'||s.id,'check','supplier_no_contact','group','gaps','app','purchase','merge',null,
   'title','Supplier with no phone or email: '||s.name,'records',jsonb_build_array(jsonb_build_object('id',s.id,'label',s.name,'detail',nullif(s.supplies,''),'at',s.created_at))) order by s.name)
   from public.hq_suppliers s where s.active and coalesce(btrim(s.phone),'')='' and coalesce(btrim(s.email),'')=''),'[]'::jsonb);
 -- gaps: products for sale with no price or no cost
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','product_'||k||':'||p.id,'check','product_'||k,'group','gaps','app','inventory','merge',null,
   'title',case when k='price' then 'Product for sale with no price: ' else 'Product with no cost price (profit cannot be worked out): ' end||p.name,
   'records',jsonb_build_array(jsonb_build_object('id',p.id,'label',p.name,'detail',concat_ws(' · ',p.code,'price '||coalesce(p.price::text,'—'),'cost '||coalesce(p.cost::text,'—')),'at',p.created_at))) order by k, p.name)
   from public.inv_products p cross join (values ('price'),('cost')) v(k)
   where p.active and p.kind='product' and ((k='price' and coalesce(p.price,0) <= 0) or (k='cost' and coalesce(p.cost,0) <= 0))),'[]'::jsonb);
 -- client accounts sharing a phone number (shown only: accounts are never merged here, as that would touch sign-in)
 out := out || coalesce((select jsonb_agg(jsonb_build_object('finding','client_phone:'||ids,'check','client_phone','group','duplicates','app','clients','merge',null,
   'title','Client accounts with the same phone: '||val,'records',recs) order by val) from (
    select g.val, string_agg(p.id::text,'-' order by p.created_at, p.id) ids,
      jsonb_agg(jsonb_build_object('id',p.id,'label',coalesce(nullif(p.name,''),p.email),'detail',concat_ws(' · ',p.email,p.phone),'at',p.created_at) order by p.created_at, p.id) recs
    from (select public.dq_phone(phone) val from public.profiles where role='client' and length(public.dq_phone(phone)) >= 6 group by 1 having count(*) > 1) g
    join public.profiles p on p.role='client' and public.dq_phone(p.phone)=g.val group by g.val limit 50) x),'[]'::jsonb);
 -- leave out what was set aside
 return coalesce((select jsonb_agg(f) from jsonb_array_elements(out) f where not exists (select 1 from public.hq_dq_dismissed d where d.finding=f->>'finding')),'[]'::jsonb);
end $$;

create or replace function public.dq_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare fs jsonb;
begin
 if not public.dq_can() then raise exception 'You cannot open Data Cleaning.' using errcode='42501'; end if;
 fs := public.dq_findings();
 return jsonb_build_object('owner',public.is_admin(),'findings',fs,
  'counts',jsonb_build_object('duplicates',(select count(*) from jsonb_array_elements(fs) f where f->>'group'='duplicates'),'gaps',(select count(*) from jsonb_array_elements(fs) f where f->>'group'='gaps')),
  'set_aside',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'finding',d.finding,'reason',d.reason,'at',d.dismissed_at,'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=d.dismissed_by)) order by d.dismissed_at desc),'[]'::jsonb) from public.hq_dq_dismissed d),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'finding',e.finding,'detail',e.detail,'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_dq_events order by created_at desc limit 40) e));
end $$;

-- Set a finding aside, or bring it back.
create or replace function public.dq_dismiss(finding_ text, reason_ text, undo_ boolean default false) returns text language plpgsql security definer set search_path='' as $$
begin
 if not public.dq_can() then raise exception 'You cannot change data findings.' using errcode='42501'; end if;
 if coalesce(undo_,false) then
  delete from public.hq_dq_dismissed where finding=finding_;
  if not found then raise exception 'That finding was not set aside.'; end if;
  insert into public.hq_dq_events(event_type,finding,actor) values ('brought_back',finding_,auth.uid());
  return 'back';
 end if;
 if not exists (select 1 from jsonb_array_elements(public.dq_findings()) f where f->>'finding'=finding_) then raise exception 'That finding is no longer there.'; end if;
 insert into public.hq_dq_dismissed(finding,reason,dismissed_by) values (finding_,left(coalesce(btrim(reason_),''),300),auth.uid());
 insert into public.hq_dq_events(event_type,finding,detail,actor) values ('set_aside',finding_,jsonb_build_object('reason',left(coalesce(btrim(reason_),''),300)),auth.uid());
 return 'set aside';
end $$;

-- Merge duplicates into the record kept. Only for a current duplicate finding that contains every record named.
create or replace function public.dq_merge(finding_ text, keep_ bigint, drop_ bigint[]) returns jsonb language plpgsql security definer set search_path='' as $$
declare f jsonb; ids bigint[]; d bigint; k jsonb; snap jsonb; moved int; moved2 int; kept_name text; total jsonb := '[]'::jsonb;
begin
 if not public.dq_can() then raise exception 'You cannot merge records.' using errcode='42501'; end if;
 select x into f from jsonb_array_elements(public.dq_findings()) x where x->>'finding'=finding_;
 if f is null then raise exception 'That finding is no longer there. Refresh and look again.'; end if;
 if f->>'merge' is null then raise exception 'These records are fixed in their own app, not merged here.'; end if;
 select array_agg((r->>'id')::bigint) into ids from jsonb_array_elements(f->'records') r;
 if keep_ is null or not keep_ = any(ids) then raise exception 'Choose which record to keep.'; end if;
 if coalesce(array_length(drop_,1),0) = 0 or keep_ = any(drop_) or exists (select 1 from unnest(drop_) x where not x = any(ids)) then raise exception 'Choose the duplicates to merge into the one kept.'; end if;
 if f->>'merge' = 'customer' then
  select full_name into kept_name from public.pos_customers where id=keep_ for update;
  foreach d in array drop_ loop
   select to_jsonb(c) into snap from public.pos_customers c where id=d for update;
   update public.pos_sales set customer_id=keep_ where customer_id=d; get diagnostics moved = row_count;
   update public.pos_customers k2 set notes=left(btrim(k2.notes||case when coalesce(snap->>'notes','')<>'' or coalesce(snap->>'location','')<>'' then ' | Merged from '||(snap->>'full_name')||' ('||(snap->>'phone')||')'||coalesce(': '||nullif(snap->>'notes',''),'') else '' end),2000),
     location=case when coalesce(k2.location,'')='' then coalesce(snap->>'location','') else k2.location end where id=keep_;
   delete from public.pos_customers where id=d;
   total := total || jsonb_build_object('removed',snap,'sales_moved',moved);
  end loop;
 else
  select name into kept_name from public.hq_suppliers where id=keep_ and active for update;
  if kept_name is null then raise exception 'The supplier kept must be open.'; end if;
  foreach d in array drop_ loop
   select to_jsonb(s) into snap from public.hq_suppliers s where id=d for update;
   update public.inv_products set supplier_id=keep_ where supplier_id=d; get diagnostics moved = row_count;
   update public.hq_purchase_orders set supplier_id=keep_ where supplier_id=d and status <> 'paid'; get diagnostics moved2 = row_count;
   update public.hq_suppliers k2 set phone=case when coalesce(btrim(k2.phone),'')='' then coalesce(snap->>'phone','') else k2.phone end,
     email=case when coalesce(btrim(k2.email),'')='' then coalesce(snap->>'email','') else k2.email end, updated_at=now() where id=keep_;
   update public.hq_suppliers set active=false, notes=left(btrim(coalesce(notes,'')||' | Merged into '||kept_name||' on '||to_char(current_date,'DD Mon YYYY')||'; paid orders stay here.'),2000), updated_at=now() where id=d;
   total := total || jsonb_build_object('closed',snap,'products_moved',moved,'orders_moved',moved2);
  end loop;
 end if;
 insert into public.hq_dq_events(event_type,finding,detail,actor) values ('merged',finding_,jsonb_build_object('kind',f->>'merge','kept',keep_,'kept_name',kept_name,'merged',total),auth.uid());
 return jsonb_build_object('kept',keep_,'merged',total);
end $$;

create or replace function public.ny_data_cleaning() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare n int;
begin
 if not public.dq_can() then return '[]'::jsonb; end if;
 select count(*) into n from jsonb_array_elements(public.dq_findings()) f where f->>'group'='duplicates';
 if n = 0 then return '[]'::jsonb; end if;
 return jsonb_build_array(jsonb_build_object('app','Data Cleaning','kind','do','title','Possible duplicates: '||n,'meta','Merge them, or set them aside','link','datacleaning'));
end $$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_data_cleaning',49);

-- ===================================================================== App 50 Data & storage (owner only, read-only)
create or replace function public.ds_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare apps jsonb := '[]'::jsonb; r record; n bigint;
begin
 if not public.is_admin() then raise exception 'Data & storage is for the owner.' using errcode='42501'; end if;
 for r in select * from (values
   ('Clients','profiles','role=''client'''),('Staff','staff',null),('CRM leads','leads',null),('Appointments','appointments',null),('Projects','projects',null),
   ('Support tickets','support_tickets',null),('Invoices','invoices',null),('Point of Sale sales','pos_sales',null),('POS customers','pos_customers',null),
   ('Products and materials','inv_products',null),('Stock moves','inv_moves',null),('Expenses','exp_expenses',null),('Purchase orders','hq_purchase_orders',null),
   ('Suppliers','hq_suppliers',null),('Payslips','hq_payslips',null),('Production orders','hq_mf_orders',null),('Kitchen orders','hq_kd_orders',null),
   ('Maintenance jobs','hq_mn_jobs',null),('Vehicles','hq_vehicles',null),('Documents','hq_dc_files',null),('Signature requests','hq_sg_requests',null),
   ('Meetings','hq_meetings',null),('Email contacts','email_marketing_contacts',null),('Chat messages','chat_messages',null),('Notifications','hq_notifications',null),
   ('Activity log','activity_logs',null)) v(label, tbl, cond) loop
  if to_regclass('public.'||r.tbl) is not null then
   execute format('select count(*) from public.%I%s', r.tbl, case when r.cond is null then '' else ' where '||r.cond end) into n;
   apps := apps || jsonb_build_object('label',r.label,'table',r.tbl,'rows',n);
  end if;
 end loop;
 return jsonb_build_object(
  'db_bytes',pg_database_size(current_database()),'db_limit',524288000,
  'files_limit',1073741824,
  'buckets',(select coalesce(jsonb_agg(jsonb_build_object('bucket',b.id,'public',b.public,'files',(select count(*) from storage.objects o where o.bucket_id=b.id),
      'bytes',(select coalesce(sum((o.metadata->>'size')::bigint),0) from storage.objects o where o.bucket_id=b.id),'file_limit',b.file_size_limit) order by b.id),'[]'::jsonb) from storage.buckets b),
  'apps',apps,
  'tables',(select coalesce(jsonb_agg(t order by (t->>'bytes')::bigint desc),'[]'::jsonb) from (select jsonb_build_object('table',c.relname,'bytes',pg_total_relation_size(c.oid),
      'rows',greatest(coalesce(s.n_live_tup,0),0)) t from pg_class c join pg_namespace ns on ns.oid=c.relnamespace left join pg_stat_user_tables s on s.relid=c.oid
      where ns.nspname='public' and c.relkind='r' order by pg_total_relation_size(c.oid) desc limit 15) x),
  'checked_at',now());
end $$;

revoke all on function public.hq_dq_immutable(), public.dq_can(), public.dq_findings(), public.ny_data_cleaning() from public, anon, authenticated;
revoke all on function public.dq_name(text), public.dq_phone(text) from public, anon, authenticated;
revoke all on function public.dq_context(), public.dq_dismiss(text,text,boolean), public.dq_merge(text,bigint,bigint[]), public.ds_context() from public, anon;
grant execute on function public.dq_context(), public.dq_dismiss(text,text,boolean), public.dq_merge(text,bigint,bigint[]), public.ds_context() to authenticated;
