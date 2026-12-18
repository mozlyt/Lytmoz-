-- Wave D, release 1: App 43 Documents and App 37 Sign (owner approved the Wave D spec, 18 Dec 2026).
--  * Documents: folders open to all staff, to chosen departments, or to the owner only. Files are kept in a private
--    storage bucket (hq-documents, 25 MB each), with versions, a link to a staff member, client, supplier or project,
--    and every upload, download, move, bin and restore recorded. The bin keeps files 30 days; after that the owner or a
--    documents manager empties it (a reminder in Needs you).
--  * Sign: a document is sent to 1–10 people (staff or clients) to sign in order. Each types their full name, draws a
--    signature and agrees; HQ records who, when, from which account and the file's SHA-256 fingerprint, which must match
--    the file they opened. The file is locked while it is being signed and after. A request can be linked to an
--    employment contract or a service contract, whose "signed on" date is then filled in. This is a record of agreement
--    made in HQ, not a certificate from an outside signing provider.
--  * Keys documents.manage (all folders except owner-only; folders, bin) and sign.send (send documents for signature).

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('documents.manage','Manage company documents: folders, all files, the bin',43,'normal'),
 ('sign.send','Send documents for signature',37,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

insert into storage.buckets(id,name,public,file_size_limit) values ('hq-documents','hq-documents',false,26214400)
on conflict (id) do nothing;

alter table public.service_contracts add column signed_on date;

-- ===================================================================== Documents
create table public.hq_dc_folders(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 2 and 80),
 access text not null default 'staff' check (access in ('staff','departments','owner')),
 note text not null default '' check (char_length(note) <= 300),
 active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index hq_dc_folders_name_idx on public.hq_dc_folders(lower(btrim(name)));

create table public.hq_dc_folder_departments(
 folder_id bigint not null references public.hq_dc_folders(id) on delete cascade,
 department_id bigint not null references public.departments(id) on delete cascade,
 primary key (folder_id, department_id));

create table public.hq_dc_files(
 id bigint generated always as identity primary key,
 folder_id bigint not null references public.hq_dc_folders(id) on delete restrict,
 title text not null check (char_length(btrim(title)) between 2 and 160),
 note text not null default '' check (char_length(note) <= 1000),
 link_type text check (link_type in ('staff','client','supplier','project')),
 link_id text check (char_length(link_id) <= 64),
 status text not null default 'pending' check (status in ('pending','active','bin','purging','purged')),
 current_version_id bigint,
 locked boolean not null default false,
 binned_at timestamptz, binned_by uuid references public.profiles(id),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check ((link_type is null) = (link_id is null)));
create index hq_dc_files_folder_idx on public.hq_dc_files(folder_id, status);

create table public.hq_dc_versions(
 id bigint generated always as identity primary key,
 file_id bigint not null references public.hq_dc_files(id) on delete cascade,
 version int not null check (version >= 1),
 path text not null unique,
 filename text not null check (char_length(filename) between 1 and 200),
 size_bytes bigint not null check (size_bytes between 1 and 26214400),
 mime text not null default 'application/octet-stream' check (char_length(mime) <= 120),
 sha256 text check (sha256 ~ '^[0-9a-f]{64}$'),
 status text not null default 'pending' check (status in ('pending','active','purging','purged')),
 uploaded_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique (file_id, version));
alter table public.hq_dc_files add constraint hq_dc_files_current_fk foreign key (current_version_id) references public.hq_dc_versions(id) on delete set null;

create table public.hq_dc_events(
 id bigint generated always as identity primary key,
 file_id bigint references public.hq_dc_files(id) on delete set null,
 folder_id bigint references public.hq_dc_folders(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_dc_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Document history cannot be changed.'; end $$;
create trigger hq_dc_events_immutable before update or delete on public.hq_dc_events for each row execute function public.hq_dc_immutable();

-- A version's file and fingerprint never change once it is uploaded; files and versions are never deleted (they are purged).
create or replace function public.hq_dc_version_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Document versions are kept.'; end if;
 if old.status <> 'pending' and (new.path is distinct from old.path or new.sha256 is distinct from old.sha256 or new.size_bytes is distinct from old.size_bytes) then
  raise exception 'An uploaded file cannot be changed; add a new version.'; end if;
 return new;
end $$;
create trigger hq_dc_version_guard before update or delete on public.hq_dc_versions for each row execute function public.hq_dc_version_guard();
create or replace function public.hq_dc_file_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Documents are kept; move them to the bin instead.'; end if;
 if old.locked and new.current_version_id is distinct from old.current_version_id then raise exception 'This document is being signed or was signed; it cannot get a new version.'; end if;
 if old.locked and new.status in ('bin','purging','purged') then raise exception 'A document sent for signature cannot be put in the bin.'; end if;
 return new;
end $$;
create trigger hq_dc_file_guard before update or delete on public.hq_dc_files for each row execute function public.hq_dc_file_guard();

alter table public.hq_dc_folders enable row level security;
alter table public.hq_dc_folder_departments enable row level security;
alter table public.hq_dc_files enable row level security;
alter table public.hq_dc_versions enable row level security;
alter table public.hq_dc_events enable row level security;
revoke all on public.hq_dc_folders, public.hq_dc_folder_departments, public.hq_dc_files, public.hq_dc_versions, public.hq_dc_events from public, anon, authenticated;
revoke all on sequence public.hq_dc_folders_id_seq, public.hq_dc_files_id_seq, public.hq_dc_versions_id_seq, public.hq_dc_events_id_seq from public, anon, authenticated;

create or replace function public.dc_manager() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('documents.manage'))
$$;

-- Can the signed-in person see a folder?
create or replace function public.dc_can_folder(folder_ bigint) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_dc_folders f where f.id=folder_ and public.is_staff() and (
   public.is_admin()
   or (f.access='staff' and f.active)
   or (f.access='departments' and f.active and (public.has_permission('documents.manage')
       or exists (select 1 from public.hq_dc_folder_departments fd join public.department_members m on m.department_id=fd.department_id where fd.folder_id=f.id and m.profile_id=(select auth.uid()))))
   or (f.access<>'owner' and public.has_permission('documents.manage'))))
$$;

-- ===================================================================== Sign (tables first: Documents reads them for signers)
create sequence public.hq_sg_ref_seq;
create table public.hq_sg_requests(
 id bigint generated always as identity primary key,
 ref text not null unique default ('SG-' || lpad(nextval('public.hq_sg_ref_seq')::text, 4, '0')),
 file_id bigint not null references public.hq_dc_files(id) on delete restrict,
 version_id bigint not null references public.hq_dc_versions(id) on delete restrict,
 title text not null check (char_length(btrim(title)) between 2 and 160),
 message text not null default '' check (char_length(message) <= 1000),
 status text not null default 'sent' check (status in ('sent','completed','declined','cancelled')),
 link_type text check (link_type in ('employment_contract','service_contract')),
 link_id bigint,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), completed_at timestamptz,
 cancel_reason text not null default '' check (char_length(cancel_reason) <= 300),
 check ((link_type is null) = (link_id is null)));

create table public.hq_sg_signers(
 id bigint generated always as identity primary key,
 request_id bigint not null references public.hq_sg_requests(id) on delete cascade,
 position int not null check (position between 1 and 10),
 profile_id uuid not null references public.profiles(id),
 status text not null default 'waiting' check (status in ('waiting','current','signed','declined')),
 typed_name text check (char_length(typed_name) <= 120),
 signature text check (char_length(signature) <= 30000),
 hash_seen text,
 user_agent text check (char_length(user_agent) <= 300),
 signed_at timestamptz,
 decline_reason text not null default '' check (char_length(decline_reason) <= 300),
 unique (request_id, position), unique (request_id, profile_id));

create table public.hq_sg_events(
 id bigint generated always as identity primary key,
 request_id bigint references public.hq_sg_requests(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_sg_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Signature records cannot be changed.'; end $$;
create trigger hq_sg_events_immutable before update or delete on public.hq_sg_events for each row execute function public.hq_sg_immutable();
-- A signature, once given, is final; requests are kept.
create or replace function public.hq_sg_signer_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Signature records are kept.'; end if;
 if old.status in ('signed','declined') then raise exception 'A signature that was given or declined cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_sg_signer_guard before update or delete on public.hq_sg_signers for each row execute function public.hq_sg_signer_guard();
create or replace function public.hq_sg_request_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op = 'DELETE' then raise exception 'Signature requests are kept.'; end if;
 if old.status <> 'sent' then raise exception 'A finished signature request cannot be changed.'; end if;
 return new;
end $$;
create trigger hq_sg_request_guard before update or delete on public.hq_sg_requests for each row execute function public.hq_sg_request_guard();

alter table public.hq_sg_requests enable row level security;
alter table public.hq_sg_signers enable row level security;
alter table public.hq_sg_events enable row level security;
revoke all on public.hq_sg_requests, public.hq_sg_signers, public.hq_sg_events from public, anon, authenticated;
revoke all on sequence public.hq_sg_ref_seq, public.hq_sg_requests_id_seq, public.hq_sg_signers_id_seq, public.hq_sg_events_id_seq from public, anon, authenticated;

-- Can the signed-in person read a file? Folder access, or being a signer (or the sender) of a request for it.
create or replace function public.dc_can_file(file_ bigint) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_dc_files f where f.id=file_ and f.status in ('active','bin') and (
   (public.dc_can_folder(f.folder_id) and (f.status='active' or public.dc_manager()))
   or exists (select 1 from public.hq_sg_requests r join public.hq_sg_signers s on s.request_id=r.id where r.file_id=f.id and s.profile_id=(select auth.uid()))
   or exists (select 1 from public.hq_sg_requests r where r.file_id=f.id and r.created_by=(select auth.uid()))))
$$;

-- Storage rules for hq-documents (called by the storage policies below, so signed-in users may run them).
create or replace function public.dc_object_upload_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_dc_versions v where v.path=name_ and v.status='pending' and v.uploaded_by=(select auth.uid()) and v.created_at > now() - interval '1 hour')
$$;
-- Reading is also what lets storage remove a file: a file being emptied from the bin is visible to managers, and an
-- unfinished upload to the person who started it.
create or replace function public.dc_object_read_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_dc_versions v where v.path=name_ and (
   (v.status='active' and public.dc_can_file(v.file_id))
   or (v.status='purging' and public.dc_manager())
   or (v.status='pending' and v.uploaded_by=(select auth.uid()))))
$$;
create or replace function public.dc_object_delete_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.hq_dc_versions v where v.path=name_ and (
   (v.status='purging' and public.dc_manager()) or (v.status='pending' and v.uploaded_by=(select auth.uid()))))
$$;
create policy "hq documents upload" on storage.objects for insert to authenticated with check (bucket_id='hq-documents' and public.dc_object_upload_ok(name));
create policy "hq documents read" on storage.objects for select to authenticated using (bucket_id='hq-documents' and public.dc_object_read_ok(name));
create policy "hq documents delete" on storage.objects for delete to authenticated using (bucket_id='hq-documents' and public.dc_object_delete_ok(name));

create or replace function public.dc_folder_save(folder_ bigint, name_ text, access_ text, departments_ bigint[], note_ text, active_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare fid bigint; me uuid := auth.uid();
begin
 if not public.dc_manager() then raise exception 'You cannot manage folders.' using errcode='42501'; end if;
 if coalesce(access_,'') not in ('staff','departments','owner') then raise exception 'Choose who can see the folder.'; end if;
 if access_='owner' and not public.is_admin() then raise exception 'Only the owner can make an owner-only folder.' using errcode='42501'; end if;
 if access_='departments' and coalesce(array_length(departments_,1),0)=0 then raise exception 'Choose at least one department.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 80 then raise exception 'Give the folder a name.'; end if;
 if exists (select 1 from public.hq_dc_folders where lower(btrim(name))=lower(btrim(name_)) and id is distinct from folder_) then raise exception 'A folder with this name already exists.'; end if;
 if folder_ is null then
  insert into public.hq_dc_folders(name,access,note,created_by) values (btrim(name_),access_,coalesce(btrim(note_),''),me) returning id into fid;
 else
  if exists (select 1 from public.hq_dc_folders where id=folder_ and access='owner') and not public.is_admin() then raise exception 'Only the owner can change an owner-only folder.' using errcode='42501'; end if;
  update public.hq_dc_folders set name=btrim(name_), access=access_, note=coalesce(btrim(note_),''), active=coalesce(active_,true), updated_at=now() where id=folder_ returning id into fid;
  if fid is null then raise exception 'Folder not found.'; end if;
  delete from public.hq_dc_folder_departments where folder_id=fid;
 end if;
 if access_='departments' then
  insert into public.hq_dc_folder_departments(folder_id,department_id) select fid, d.id from public.departments d where d.id = any(departments_);
 end if;
 insert into public.hq_dc_events(folder_id,event_type,detail,actor) values (fid,'folder_saved',jsonb_build_object('name',btrim(name_),'access',access_),me);
 return fid;
end $$;

-- A link must name something that exists: a staff member, a client, a supplier or a project.
create or replace function public.dc_link_ok(type_ text, id_ text) returns boolean language sql stable security definer set search_path='' as $$
 select case when type_ is null then nullif(btrim(coalesce(id_,'')),'') is null
  when id_ !~ '^[0-9A-Za-z-]{1,64}$' then false
  when type_='staff' then exists (select 1 from public.profiles p where p.id::text=id_ and (p.role='admin' or public.is_active_staff_profile(p.id)))
  when type_='client' then exists (select 1 from public.profiles p where p.id::text=id_ and p.role='client')
  when type_='supplier' then exists (select 1 from public.hq_suppliers s where s.id::text=id_)
  when type_='project' then exists (select 1 from public.projects x where x.id::text=id_)
  else false end
$$;

-- Start an upload (a new document, or a new version of one): returns where to put the file in storage.
create or replace function public.dc_upload_start(folder_ bigint, file_ bigint, title_ text, filename_ text, size_ bigint, mime_ text, link_type_ text, link_id_ text) returns jsonb language plpgsql security definer set search_path='' as $$
declare f public.hq_dc_files; fid bigint; vid bigint; ver int; safe text; me uuid := auth.uid();
begin
 if me is null or not public.is_staff() then raise exception 'Only staff can upload documents.' using errcode='42501'; end if;
 if size_ is null or size_ < 1 or size_ > 26214400 then raise exception 'A file can be at most 25 MB.'; end if;
 safe := left(regexp_replace(btrim(coalesce(filename_,'')),'[^A-Za-z0-9._-]+','_','g'),120);
 if char_length(safe) < 1 or safe ~ '^[._]+$' then raise exception 'The file needs a name.'; end if;
 if file_ is null then
  if not public.dc_can_folder(folder_) or not exists (select 1 from public.hq_dc_folders where id=folder_ and active) then raise exception 'You cannot add files to this folder.' using errcode='42501'; end if;
  if char_length(btrim(coalesce(title_,''))) < 2 then raise exception 'Give the document a title.'; end if;
  if not public.dc_link_ok(link_type_, nullif(btrim(coalesce(link_id_,'')),'')) then raise exception 'Choose what the document is linked to, or nothing.'; end if;
  insert into public.hq_dc_files(folder_id,title,link_type,link_id,created_by) values (folder_,left(btrim(title_),160),link_type_,nullif(btrim(coalesce(link_id_,'')),''),me) returning id into fid;
  ver := 1;
 else
  select * into f from public.hq_dc_files where id=file_ for update; if not found or f.status <> 'active' then raise exception 'Document not found.'; end if;
  if not public.dc_can_folder(f.folder_id) or not (public.dc_manager() or f.created_by=me) then raise exception 'Only the person who added this document or a documents manager can add a new version.' using errcode='42501'; end if;
  if f.locked then raise exception 'This document is being signed or was signed; it cannot get a new version.'; end if;
  fid := f.id; ver := coalesce((select max(version) from public.hq_dc_versions where file_id=fid),0) + 1;
 end if;
 insert into public.hq_dc_versions(file_id,version,path,filename,size_bytes,mime,uploaded_by)
  values (fid,ver,'f/'||fid||'/'||ver||'/'||safe,left(btrim(filename_),200),size_,left(coalesce(nullif(btrim(mime_),''),'application/octet-stream'),120),me) returning id into vid;
 return jsonb_build_object('file_id',fid,'version_id',vid,'path','f/'||fid||'/'||ver||'/'||safe,'bucket','hq-documents');
end $$;

-- Finish an upload once the file is in storage: records its fingerprint and makes it the current version.
create or replace function public.dc_upload_done(version_ bigint, sha256_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare v public.hq_dc_versions; me uuid := auth.uid(); osize bigint;
begin
 select * into v from public.hq_dc_versions where id=version_ for update; if not found then raise exception 'Upload not found.'; end if;
 if v.uploaded_by is distinct from me or v.status <> 'pending' then raise exception 'This upload cannot be finished.'; end if;
 if coalesce(sha256_,'') !~ '^[0-9a-f]{64}$' then raise exception 'The file fingerprint is missing.'; end if;
 select coalesce((o.metadata->>'size')::bigint, -1) into osize from storage.objects o where o.bucket_id='hq-documents' and o.name=v.path;
 if osize is null then raise exception 'The file did not reach storage. Try again.'; end if;
 if osize <> -1 and osize <> v.size_bytes then raise exception 'The stored file is not the size expected. Try again.'; end if;
 update public.hq_dc_versions set status='active', sha256=sha256_ where id=v.id;
 update public.hq_dc_files set status='active', current_version_id=v.id, updated_at=now() where id=v.file_id;
 insert into public.hq_dc_events(file_id,event_type,detail,actor) values (v.file_id,case when v.version=1 then 'uploaded' else 'new_version' end,jsonb_build_object('version',v.version,'name',v.filename,'size',v.size_bytes,'sha256',sha256_),me);
 return v.file_id;
end $$;

-- Opening a file: checks access, records the download, returns where it is.
create or replace function public.dc_open(file_ bigint, version_ bigint default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare f public.hq_dc_files; v public.hq_dc_versions;
begin
 select * into f from public.hq_dc_files where id=file_; if not found or not public.dc_can_file(f.id) then raise exception 'Document not found.'; end if;
 select * into v from public.hq_dc_versions where id=coalesce(version_, f.current_version_id) and file_id=f.id and status='active'; if not found then raise exception 'That version is not available.'; end if;
 insert into public.hq_dc_events(file_id,event_type,detail,actor) values (f.id,'opened',jsonb_build_object('version',v.version),auth.uid());
 return jsonb_build_object('bucket','hq-documents','path',v.path,'filename',v.filename,'mime',v.mime,'sha256',v.sha256,'version',v.version);
end $$;

create or replace function public.dc_file_update(file_ bigint, title_ text, note_ text, folder_ bigint, link_type_ text, link_id_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare f public.hq_dc_files; me uuid := auth.uid();
begin
 select * into f from public.hq_dc_files where id=file_ for update; if not found or f.status <> 'active' then raise exception 'Document not found.'; end if;
 if not public.dc_can_folder(f.folder_id) or not (public.dc_manager() or f.created_by=me) then raise exception 'Only the person who added this document or a documents manager can change it.' using errcode='42501'; end if;
 if not public.dc_can_folder(folder_) or not exists (select 1 from public.hq_dc_folders where id=folder_ and active) then raise exception 'You cannot move it to that folder.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) < 2 then raise exception 'Give the document a title.'; end if;
 if not public.dc_link_ok(link_type_, nullif(btrim(coalesce(link_id_,'')),'')) then raise exception 'Choose what the document is linked to, or nothing.'; end if;
 update public.hq_dc_files set title=left(btrim(title_),160), note=left(coalesce(btrim(note_),''),1000), folder_id=folder_, link_type=link_type_, link_id=nullif(btrim(coalesce(link_id_,'')),''), updated_at=now() where id=f.id;
 insert into public.hq_dc_events(file_id,folder_id,event_type,detail,actor) values (f.id,folder_,case when folder_<>f.folder_id then 'moved' else 'changed' end,jsonb_build_object('title',btrim(title_)),me);
 return f.id;
end $$;

-- Bin and restore. The person who added a file can bin it; managers can bin and restore any.
create or replace function public.dc_bin(file_ bigint, restore_ boolean default false) returns bigint language plpgsql security definer set search_path='' as $$
declare f public.hq_dc_files; me uuid := auth.uid();
begin
 select * into f from public.hq_dc_files where id=file_ for update; if not found then raise exception 'Document not found.'; end if;
 if not public.dc_can_folder(f.folder_id) then raise exception 'Document not found.'; end if;
 if coalesce(restore_,false) then
  if not public.dc_manager() then raise exception 'Only a documents manager can restore from the bin.' using errcode='42501'; end if;
  if f.status <> 'bin' then raise exception 'This document is not in the bin.'; end if;
  update public.hq_dc_files set status='active', binned_at=null, binned_by=null, updated_at=now() where id=f.id;
 else
  if not (public.dc_manager() or f.created_by=me) then raise exception 'Only the person who added this document or a documents manager can put it in the bin.' using errcode='42501'; end if;
  if f.status <> 'active' then raise exception 'This document is not in use.'; end if;
  update public.hq_dc_files set status='bin', binned_at=now(), binned_by=me, updated_at=now() where id=f.id;
 end if;
 insert into public.hq_dc_events(file_id,event_type,actor) values (f.id,case when coalesce(restore_,false) then 'restored' else 'binned' end,me);
 return f.id;
end $$;

-- Emptying the bin (files there 30 days or more): step 1 marks them and returns the storage paths to remove;
-- step 2 confirms they are gone from storage and records it. The record of the document stays.
create or replace function public.dc_purge_start() returns jsonb language plpgsql security definer set search_path='' as $$
declare paths jsonb;
begin
 if not public.dc_manager() then raise exception 'Only a documents manager can empty the bin.' using errcode='42501'; end if;
 update public.hq_dc_files set status='purging', updated_at=now() where status='bin' and binned_at <= now() - interval '30 days' and public.dc_can_folder(folder_id);
 update public.hq_dc_versions v set status='purging' from public.hq_dc_files f where f.id=v.file_id and f.status='purging' and v.status='active';
 select coalesce(jsonb_agg(v.path),'[]'::jsonb) into paths from public.hq_dc_versions v where v.status='purging';
 return jsonb_build_object('bucket','hq-documents','paths',paths);
end $$;
create or replace function public.dc_purge_done() returns int language plpgsql security definer set search_path='' as $$
declare n int := 0; f record;
begin
 if not public.dc_manager() then raise exception 'Only a documents manager can empty the bin.' using errcode='42501'; end if;
 update public.hq_dc_versions v set status='purged' where v.status='purging' and not exists (select 1 from storage.objects o where o.bucket_id='hq-documents' and o.name=v.path);
 for f in select id from public.hq_dc_files where status='purging' and not exists (select 1 from public.hq_dc_versions v where v.file_id=hq_dc_files.id and v.status='purging') loop
  update public.hq_dc_files set status='purged', updated_at=now() where id=f.id;
  insert into public.hq_dc_events(file_id,event_type,actor) values (f.id,'purged',auth.uid()); n := n + 1;
 end loop;
 return n;
end $$;

create or replace function public.dc_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); mg boolean := public.dc_manager();
begin
 if me is null or not public.is_staff() then raise exception 'Only staff can open Documents.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'manager',mg,'can_sign',public.is_admin() or public.has_permission('sign.send'),
  'folders',(select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'name',f.name,'access',f.access,'note',f.note,'active',f.active,
      'departments',(select coalesce(jsonb_agg(fd.department_id),'[]'::jsonb) from public.hq_dc_folder_departments fd where fd.folder_id=f.id),
      'files',(select count(*) from public.hq_dc_files x where x.folder_id=f.id and x.status='active')) order by f.name),'[]'::jsonb)
     from public.hq_dc_folders f where public.dc_can_folder(f.id)),
  'files',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'folder_id',x.folder_id,'title',x.title,'note',x.note,'link_type',x.link_type,'link_id',x.link_id,'status',x.status,'locked',x.locked,
      'mine',x.created_by=me,'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=x.created_by),'created_at',x.created_at,'updated_at',x.updated_at,'binned_at',x.binned_at,
      'version',(select jsonb_build_object('id',v.id,'version',v.version,'filename',v.filename,'size',v.size_bytes,'mime',v.mime,'sha256',v.sha256,'at',v.created_at) from public.hq_dc_versions v where v.id=x.current_version_id),
      'versions',(select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'version',v.version,'filename',v.filename,'size',v.size_bytes,'at',v.created_at,
          'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=v.uploaded_by)) order by v.version desc),'[]'::jsonb) from public.hq_dc_versions v where v.file_id=x.id and v.status='active'),
      'signing',(select r.status from public.hq_sg_requests r where r.file_id=x.id order by r.created_at desc limit 1)) order by x.updated_at desc),'[]'::jsonb)
     from public.hq_dc_files x where (x.status='active' or (x.status='bin' and mg)) and public.dc_can_folder(x.folder_id)),
  'departments',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'name',d.name) order by d.name),'[]'::jsonb) from public.departments d),
  'links',jsonb_build_object(
     'staff',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role='admin' or public.is_active_staff_profile(p.id)),
     'client',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role='client'),
     'supplier',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id::text,'name',s.name) order by s.name),'[]'::jsonb) from public.hq_suppliers s where s.active),
     'project',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id::text,'name',x.name) order by x.name),'[]'::jsonb) from public.projects x)),
  'bin_due',case when mg then (select count(*) from public.hq_dc_files x where x.status='bin' and x.binned_at <= now() - interval '30 days' and public.dc_can_folder(x.folder_id)) else 0 end,
  'used_bytes',case when mg then (select coalesce(sum(v.size_bytes),0) from public.hq_dc_versions v where v.status in ('active','purging')) else null end,
  'events',case when mg then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'file',(select title from public.hq_dc_files where id=e.file_id),
      'folder',(select name from public.hq_dc_folders where id=e.folder_id),'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_dc_events e2 where e2.file_id is null or public.dc_can_folder((select folder_id from public.hq_dc_files where id=e2.file_id)) order by created_at desc limit 40) e) else '[]'::jsonb end);
end $$;

create or replace function public.ny_documents() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.dc_manager() and exists (select 1 from public.hq_dc_files x where x.status='bin' and x.binned_at <= now() - interval '30 days' and public.dc_can_folder(x.folder_id)) then
  jsonb_build_array(jsonb_build_object('app','Documents','kind','do','title','Empty the bin: '||(select count(*) from public.hq_dc_files x where x.status='bin' and x.binned_at <= now() - interval '30 days' and public.dc_can_folder(x.folder_id))||' file(s) kept 30 days',
   'meta','They are removed from storage; their record stays','since',(select min(binned_at) from public.hq_dc_files where status='bin'),'link','documents'))
 else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_documents',43);

-- ===================================================================== Sign functions
create or replace function public.sg_can_send() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('sign.send'))
$$;

-- Send a document for signature: signers_ in signing order (staff or clients), optionally linked to a contract.
create or replace function public.sg_send(file_ bigint, title_ text, message_ text, signers_ uuid[], link_type_ text, link_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare f public.hq_dc_files; rid bigint; i int; me uuid := auth.uid(); p uuid;
begin
 if not public.sg_can_send() then raise exception 'You cannot send documents for signature.' using errcode='42501'; end if;
 select * into f from public.hq_dc_files where id=file_ for update; if not found or f.status <> 'active' or not public.dc_can_folder(f.folder_id) then raise exception 'Document not found.'; end if;
 if f.current_version_id is null or not exists (select 1 from public.hq_dc_versions where id=f.current_version_id and status='active' and sha256 is not null) then raise exception 'The document has no finished upload.'; end if;
 if exists (select 1 from public.hq_sg_requests where file_id=f.id and status='sent') then raise exception 'This document is already out for signature.'; end if;
 if char_length(btrim(coalesce(title_,''))) < 2 then raise exception 'Give the request a title.'; end if;
 if coalesce(array_length(signers_,1),0) not between 1 and 10 then raise exception 'Choose 1 to 10 people to sign.'; end if;
 if (select count(distinct x) from unnest(signers_) x) <> array_length(signers_,1) then raise exception 'Each person signs once.'; end if;
 foreach p in array signers_ loop
  if not exists (select 1 from public.profiles x where x.id=p and (x.role in ('admin','client') or public.is_active_staff_profile(x.id))) then raise exception 'Each signer must be an active staff member or a client.'; end if;
 end loop;
 if link_type_ is not null then
  if link_type_='employment_contract' then
   if not (public.is_admin() or public.has_permission('employees.manage')) then raise exception 'Linking an employment contract needs Employees access.' using errcode='42501'; end if;
   if not exists (select 1 from public.employment_contracts c where c.id=link_id_ and c.profile_id = any(signers_)) then raise exception 'Choose an employment contract of one of the signers.'; end if;
  elsif link_type_='service_contract' then
   if not (public.is_admin() or public.has_permission('servicecontracts.manage')) then raise exception 'Linking a service contract needs Service Contracts access.' using errcode='42501'; end if;
   if not exists (select 1 from public.service_contracts c where c.id=link_id_ and c.client_id = any(signers_)) then raise exception 'Choose a service contract of one of the signers.'; end if;
  else raise exception 'Choose what to link.'; end if;
 end if;
 insert into public.hq_sg_requests(file_id,version_id,title,message,link_type,link_id,created_by) values (f.id,f.current_version_id,left(btrim(title_),160),left(coalesce(btrim(message_),''),1000),link_type_,link_id_,me) returning id into rid;
 for i in 1..array_length(signers_,1) loop
  insert into public.hq_sg_signers(request_id,position,profile_id,status) values (rid,i,signers_[i],case when i=1 then 'current' else 'waiting' end);
 end loop;
 update public.hq_dc_files set locked=true, updated_at=now() where id=f.id;
 perform public.nc_notify(signers_[1],'Please sign: '||btrim(title_),coalesce(nullif(btrim(message_),''),'Open it, read it, then sign.'),'Sign','sign','normal');
 insert into public.hq_sg_events(request_id,event_type,detail,actor) values (rid,'sent',jsonb_build_object('signers',array_length(signers_,1),'sha256',(select sha256 from public.hq_dc_versions where id=f.current_version_id)),me);
 insert into public.hq_dc_events(file_id,event_type,detail,actor) values (f.id,'sent_for_signature',jsonb_build_object('request',rid),me);
 return rid;
end $$;

-- Sign: only the current signer; the fingerprint of the file they opened must match the file that was sent.
create or replace function public.sg_sign(request_ bigint, typed_name_ text, signature_ text, hash_seen_ text, user_agent_ text) returns text language plpgsql security definer set search_path='' as $$
declare r public.hq_sg_requests; s public.hq_sg_signers; me uuid := auth.uid(); nxt uuid; sha text;
begin
 select * into r from public.hq_sg_requests where id=request_ for update; if not found then raise exception 'Request not found.'; end if;
 select * into s from public.hq_sg_signers where request_id=r.id and profile_id=me for update;
 if not found then raise exception 'You are not asked to sign this.' using errcode='42501'; end if;
 if r.status <> 'sent' then raise exception 'This request is closed.'; end if;
 if s.status <> 'current' then raise exception 'It is not your turn to sign yet.'; end if;
 if char_length(btrim(coalesce(typed_name_,''))) < 3 then raise exception 'Type your full name.'; end if;
 if coalesce(signature_,'') !~ '^M[0-9 .,MLmlz-]+$' or char_length(signature_) < 20 then raise exception 'Draw your signature.'; end if;
 select sha256 into sha from public.hq_dc_versions where id=r.version_id;
 if coalesce(hash_seen_,'') <> sha then raise exception 'The file you opened is not the one that was sent. Open it again.'; end if;
 update public.hq_sg_signers set status='signed', typed_name=left(btrim(typed_name_),120), signature=signature_, hash_seen=hash_seen_, user_agent=left(coalesce(user_agent_,''),300), signed_at=now() where id=s.id;
 select profile_id into nxt from public.hq_sg_signers where request_id=r.id and status='waiting' order by position limit 1;
 if nxt is not null then
  update public.hq_sg_signers set status='current' where request_id=r.id and profile_id=nxt;
  perform public.nc_notify(nxt,'Please sign: '||r.title,coalesce(nullif(r.message,''),'Open it, read it, then sign.'),'Sign','sign','normal');
 else
  update public.hq_sg_requests set status='completed', completed_at=now() where id=r.id;
  if r.link_type='employment_contract' then update public.employment_contracts set signed_on=current_date, updated_at=now() where id=r.link_id and signed_on is null; end if;
  if r.link_type='service_contract' then update public.service_contracts set signed_on=current_date, updated_at=now() where id=r.link_id and signed_on is null; end if;
  perform public.nc_notify(r.created_by,'Signed by everyone: '||r.title,r.ref,'Sign','sign','normal');
 end if;
 insert into public.hq_sg_events(request_id,event_type,detail,actor) values (r.id,'signed',jsonb_build_object('position',s.position,'sha256',sha),me);
 return case when nxt is null then 'completed' else 'signed' end;
end $$;

create or replace function public.sg_decline(request_ bigint, reason_ text) returns text language plpgsql security definer set search_path='' as $$
declare r public.hq_sg_requests; s public.hq_sg_signers; me uuid := auth.uid();
begin
 select * into r from public.hq_sg_requests where id=request_ for update; if not found then raise exception 'Request not found.'; end if;
 select * into s from public.hq_sg_signers where request_id=r.id and profile_id=me for update;
 if not found then raise exception 'You are not asked to sign this.' using errcode='42501'; end if;
 if r.status <> 'sent' or s.status <> 'current' then raise exception 'You cannot decline this now.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why you are not signing.'; end if;
 update public.hq_sg_signers set status='declined', decline_reason=left(btrim(reason_),300), signed_at=now() where id=s.id;
 update public.hq_sg_requests set status='declined', completed_at=now() where id=r.id;
 update public.hq_dc_files set locked=exists (select 1 from public.hq_sg_requests x where x.file_id=r.file_id and x.status in ('sent','completed')), updated_at=now() where id=r.file_id;
 perform public.nc_notify(r.created_by,'Not signed: '||r.title,btrim(reason_),'Sign','sign','normal');
 insert into public.hq_sg_events(request_id,event_type,detail,actor) values (r.id,'declined',jsonb_build_object('reason',left(btrim(reason_),300)),me);
 return 'declined';
end $$;

create or replace function public.sg_cancel(request_ bigint, reason_ text) returns text language plpgsql security definer set search_path='' as $$
declare r public.hq_sg_requests; me uuid := auth.uid();
begin
 select * into r from public.hq_sg_requests where id=request_ for update; if not found then raise exception 'Request not found.'; end if;
 if not (public.is_admin() or (public.sg_can_send() and coalesce(r.created_by = me, false))) then raise exception 'Only the person who sent it or the owner can cancel it.' using errcode='42501'; end if;
 if r.status <> 'sent' then raise exception 'This request is closed.'; end if;
 if char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why it is cancelled.'; end if;
 update public.hq_sg_requests set status='cancelled', cancel_reason=left(btrim(reason_),300), completed_at=now() where id=r.id;
 update public.hq_dc_files set locked=exists (select 1 from public.hq_sg_requests x where x.file_id=r.file_id and x.status in ('sent','completed')), updated_at=now() where id=r.file_id;
 insert into public.hq_sg_events(request_id,event_type,detail,actor) values (r.id,'cancelled',jsonb_build_object('reason',left(btrim(reason_),300)),me);
 return 'cancelled';
end $$;

-- What the signed-in person can see: requests they sign, requests they sent, and (owner) all. Works for staff and clients.
create or replace function public.sg_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); staff boolean := public.is_staff();
begin
 if me is null or not exists (select 1 from public.profiles where id=me and (role in ('admin','client') or public.is_active_staff_profile(id))) then raise exception 'Please sign in.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',adm,'can_send',public.sg_can_send(),
  'requests',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'ref',r.ref,'title',r.title,'message',r.message,'status',r.status,'file_id',r.file_id,'created_at',r.created_at,'completed_at',r.completed_at,'cancel_reason',r.cancel_reason,
      'link_type',r.link_type,'link_id',r.link_id,'sent_by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.created_by),'mine',r.created_by=me,
      'file',(select jsonb_build_object('filename',v.filename,'size',v.size_bytes,'sha256',v.sha256,'version',v.version) from public.hq_dc_versions v where v.id=r.version_id),
      'my_turn',exists (select 1 from public.hq_sg_signers s where s.request_id=r.id and s.profile_id=me and s.status='current' and r.status='sent'),
      'signers',(select coalesce(jsonb_agg(jsonb_build_object('position',s.position,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=s.profile_id),'me',s.profile_id=me,
          'status',s.status,'signed_at',s.signed_at,'typed_name',s.typed_name,'signature',case when s.status='signed' then s.signature end,'decline_reason',s.decline_reason) order by s.position),'[]'::jsonb)
         from public.hq_sg_signers s where s.request_id=r.id)) order by r.created_at desc),'[]'::jsonb)
     from public.hq_sg_requests r where adm or r.created_by=me or exists (select 1 from public.hq_sg_signers s where s.request_id=r.id and s.profile_id=me)),
  'people',case when public.sg_can_send() then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),'kind',case when p.role='client' then 'client' else 'staff' end)
      order by p.role='client', coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role in ('admin','client') or public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'contracts',case when staff and (adm or public.has_permission('employees.manage') or public.has_permission('servicecontracts.manage')) then jsonb_build_object(
     'employment',case when adm or public.has_permission('employees.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'profile_id',c.profile_id,'title',c.title,'signed_on',c.signed_on) order by c.id desc),'[]'::jsonb) from public.employment_contracts c where c.status in ('draft','active')) else '[]'::jsonb end,
     'service',case when adm or public.has_permission('servicecontracts.manage') then (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'client_id',c.client_id,'title',c.contract_number||' · '||c.title,'signed_on',c.signed_on) order by c.id desc),'[]'::jsonb) from public.service_contracts c where c.status in ('draft','active')) else '[]'::jsonb end)
   else null end);
end $$;

create or replace function public.ny_sign() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Sign','kind','do','title','Please sign: '||r.title,'meta',r.ref||' · from '||coalesce((select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.created_by),''),'since',r.created_at,'link','sign'))
   from public.hq_sg_requests r join public.hq_sg_signers s on s.request_id=r.id where r.status='sent' and s.status='current' and s.profile_id=(select auth.uid())),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_sign',37);

revoke all on function public.hq_dc_immutable(), public.hq_dc_version_guard(), public.hq_dc_file_guard(), public.hq_sg_immutable(), public.hq_sg_signer_guard(), public.hq_sg_request_guard(),
  public.dc_manager(), public.dc_can_folder(bigint), public.dc_can_file(bigint), public.dc_link_ok(text,text), public.ny_documents(), public.sg_can_send(), public.ny_sign() from public, anon, authenticated;
revoke all on function public.dc_object_upload_ok(text), public.dc_object_read_ok(text), public.dc_object_delete_ok(text) from public, anon;
grant execute on function public.dc_object_upload_ok(text), public.dc_object_read_ok(text), public.dc_object_delete_ok(text) to authenticated;
revoke all on function public.dc_folder_save(bigint,text,text,bigint[],text,boolean), public.dc_upload_start(bigint,bigint,text,text,bigint,text,text,text), public.dc_upload_done(bigint,text),
  public.dc_open(bigint,bigint), public.dc_file_update(bigint,text,text,bigint,text,text), public.dc_bin(bigint,boolean), public.dc_purge_start(), public.dc_purge_done(), public.dc_context(),
  public.sg_send(bigint,text,text,uuid[],text,bigint), public.sg_sign(bigint,text,text,text,text), public.sg_decline(bigint,text), public.sg_cancel(bigint,text), public.sg_context() from public, anon;
grant execute on function public.dc_folder_save(bigint,text,text,bigint[],text,boolean), public.dc_upload_start(bigint,bigint,text,text,bigint,text,text,text), public.dc_upload_done(bigint,text),
  public.dc_open(bigint,bigint), public.dc_file_update(bigint,text,text,bigint,text,text), public.dc_bin(bigint,boolean), public.dc_purge_start(), public.dc_purge_done(), public.dc_context(),
  public.sg_send(bigint,text,text,uuid[],text,bigint), public.sg_sign(bigint,text,text,text,text), public.sg_decline(bigint,text), public.sg_cancel(bigint,text), public.sg_context() to authenticated;
