-- App 76 Backup & Recovery. Additive: two new tables and checked functions; nothing existing changes.
-- For the owner only, because a backup holds the whole company's records.
--   bk_create        copies every table in the public schema into one stored backup. Columns that look like secrets
--                    (tokens, secret references, push keys, passwords) are left out. At most five backups are stored;
--                    the owner removes an old one to make room. Files (Documents, Sign) and sign-in accounts are not
--                    part of the database tables and are not in a backup.
--   bk_download      hands the backup to the owner's phone as a file.
--   bk_restore_*     a restore never runs by itself: the owner picks one table, sees a preview, and types
--                    "RESTORE <table>" on screen. It only adds back rows that are missing now; it never changes or deletes
--                    an existing row. Tables that control access (people, staff, permissions, positions, governance,
--                    owner settings, logs) are never restored, so a restore cannot bring back old access.
-- Every step is written to the backup history and the security log.
begin;

create table public.hq_backups(
 id bigint generated always as identity primary key,
 created_at timestamptz not null default now(),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 note text not null default '' check(char_length(note)<=200),
 format smallint not null default 1,
 table_counts jsonb not null check(jsonb_typeof(table_counts)='object'),
 row_total bigint not null check(row_total>=0),
 size_bytes bigint not null check(size_bytes>=0),
 checksum text not null,
 snapshot jsonb,
 removed_at timestamptz,
 removed_by uuid references public.profiles(id) on delete set null,
 downloads integer not null default 0,
 last_download_at timestamptz,
 check((snapshot is null)=(removed_at is not null))
);
create table public.hq_backup_events(
 id bigint generated always as identity primary key,
 backup_id bigint not null references public.hq_backups(id) on delete restrict,
 event text not null check(event in ('created','downloaded','removed','restore_previewed','restored','restore_failed')),
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_backup_events_backup_idx on public.hq_backup_events(backup_id,created_at desc);
alter table public.hq_backups enable row level security;
alter table public.hq_backup_events enable row level security;
revoke all on public.hq_backups,public.hq_backup_events from public,anon,authenticated;
create or replace function public.hq_backup_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Backup history is append-only.'; end $$;
create trigger hq_backup_events_immutable before update or delete on public.hq_backup_events for each row execute function public.hq_backup_events_immutable();

-- columns that are never copied into a backup
create or replace function public.bk_secret_column(col text) returns boolean language sql immutable set search_path='' as $$
 select col ~ '(token|secret|secret_id|password|passcode|p256dh|auth_key|endpoint|private_key|api_key)$'
$$;
-- tables a restore may add rows to: business records only, never access, governance, owner settings or logs
create or replace function public.bk_restorable(t text) returns boolean language sql stable security definer set search_path='' as $$
 select t not in ('profiles','staff','staff_invites','permission_grants','positions','position_assignments','reporting_lines',
                  'department_members','team_members','org_permissions','organization_members','member_changes','activity_logs',
                  'integrations','connected_businesses','hq_backups','hq_backup_events')
    and t !~ '^(gov_|owner_|hq_push_)'
    and exists(select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=t and c.relkind='r')
    and exists(select 1 from pg_catalog.pg_attribute a where a.attrelid=to_regclass('public.'||quote_ident(t)) and a.attname='id' and a.attnum>0 and not a.attisdropped)
    and not exists(select 1 from pg_catalog.pg_attribute a where a.attrelid=to_regclass('public.'||quote_ident(t)) and a.attnum>0 and not a.attisdropped and public.bk_secret_column(a.attname))
$$;

create or replace function public.bk_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 return jsonb_build_object('max_stored',5,
  'backups',(select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'created_at',b.created_at,'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=b.created_by),
     'note',b.note,'row_total',b.row_total,'size_bytes',b.size_bytes,'checksum',b.checksum,'stored',b.snapshot is not null,'removed_at',b.removed_at,'downloads',b.downloads,'last_download_at',b.last_download_at,
     'tables',(select coalesce(jsonb_agg(jsonb_build_object('name',k,'rows',(b.table_counts->>k)::bigint,'restorable',public.bk_restorable(k)) order by k),'[]'::jsonb) from jsonb_object_keys(b.table_counts) k)) order by b.created_at desc),'[]'::jsonb) from public.hq_backups b),
  'history',(select coalesce(jsonb_agg(jsonb_build_object('backup_id',e.backup_id,'event',e.event,'detail',e.detail,'at',e.created_at,'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.id desc),'[]'::jsonb)
     from (select * from public.hq_backup_events order by id desc limit 100) e));
end $$;

create or replace function public.bk_create(note_ text) returns jsonb language plpgsql security definer set search_path='' as $$
declare r record; snap jsonb:='{}'::jsonb; counts jsonb:='{}'::jsonb; stripped jsonb:='{}'::jsonb; rows_ jsonb; n bigint; total bigint:=0; cut text[]; out_id bigint; body jsonb; sz bigint; sum text;
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 if char_length(coalesce(note_,''))>200 then raise exception 'The note has at most 200 characters.'; end if;
 perform pg_catalog.pg_advisory_xact_lock(hashtext('hq_backup_create'));
 if (select count(*) from public.hq_backups where snapshot is not null)>=5 then raise exception 'Five backups are stored already. Download and remove an older one first.'; end if;
 for r in select c.relname::text as t from pg_catalog.pg_class c join pg_catalog.pg_namespace s on s.oid=c.relnamespace
          where s.nspname='public' and c.relkind='r' and c.relname not in ('hq_backups','hq_backup_events') order by c.relname loop
  select coalesce(array_agg(a.attname::text),'{}') into cut from pg_catalog.pg_attribute a
   where a.attrelid=('public.'||quote_ident(r.t))::regclass and a.attnum>0 and not a.attisdropped and public.bk_secret_column(a.attname);
  execute format('select coalesce(jsonb_agg(to_jsonb(x) - $1),''[]''::jsonb), count(*) from public.%I x', r.t) using cut into rows_, n;
  snap:=snap||jsonb_build_object(r.t,rows_); counts:=counts||jsonb_build_object(r.t,n); total:=total+n;
  if array_length(cut,1)>0 then stripped:=stripped||jsonb_build_object(r.t,to_jsonb(cut)); end if;
 end loop;
 body:=jsonb_build_object('format',1,'source','Lytmoz HQ','made_at',now(),'tables',snap,'columns_left_out',stripped);
 sz:=octet_length(body::text); sum:=encode(sha256(convert_to(body::text,'UTF8')),'hex');
 insert into public.hq_backups(note,table_counts,row_total,size_bytes,checksum,snapshot) values(btrim(coalesce(note_,'')),counts,total,sz,sum,body) returning id into out_id;
 insert into public.hq_backup_events(backup_id,event,detail) values(out_id,'created',jsonb_build_object('tables',(select count(*) from jsonb_object_keys(counts)),'rows',total,'bytes',sz));
 perform public.gov_log('backup.create','allowed','info',null,jsonb_build_object('app_no',76,'backup_id',out_id),null,jsonb_build_object('rows',total,'bytes',sz),left(coalesce(nullif(btrim(note_),''),'Backup made'),500));
 return jsonb_build_object('id',out_id,'rows',total,'bytes',sz,'tables',(select count(*) from jsonb_object_keys(counts)),'checksum',sum);
end $$;

create or replace function public.bk_download(id_ bigint) returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.hq_backups%rowtype;
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 select * into b from public.hq_backups where id=id_ for update;
 if not found or b.snapshot is null then raise exception 'That backup is no longer stored.'; end if;
 update public.hq_backups set downloads=downloads+1,last_download_at=now() where id=id_;
 insert into public.hq_backup_events(backup_id,event) values(id_,'downloaded');
 perform public.gov_log('backup.download','allowed','warning',null,jsonb_build_object('app_no',76,'backup_id',id_),null,null,'Backup downloaded');
 return jsonb_build_object('id',b.id,'created_at',b.created_at,'checksum',b.checksum,'backup',b.snapshot);
end $$;

create or replace function public.bk_remove(id_ bigint,confirm_ text) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 if coalesce(confirm_,'')<>'REMOVE' then raise exception 'Type REMOVE to remove the stored copy.'; end if;
 update public.hq_backups set snapshot=null,removed_at=now(),removed_by=auth.uid() where id=id_ and snapshot is not null;
 if not found then raise exception 'That backup is not stored.'; end if;
 insert into public.hq_backup_events(backup_id,event) values(id_,'removed');
 perform public.gov_log('backup.remove','allowed','warning',null,jsonb_build_object('app_no',76,'backup_id',id_),null,null,'Stored backup removed');
 return id_;
end $$;

create or replace function public.bk_restore_preview(id_ bigint,table_ text) returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.hq_backups%rowtype; arr jsonb; present bigint;
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 select * into b from public.hq_backups where id=id_;
 if not found or b.snapshot is null then raise exception 'That backup is no longer stored.'; end if;
 if not (b.snapshot->'tables' ? table_) then raise exception 'That table is not in this backup.'; end if;
 if not public.bk_restorable(table_) then raise exception 'This table cannot be restored from a backup.'; end if;
 arr:=b.snapshot->'tables'->table_;
 execute format('select count(*) from jsonb_array_elements($1) e where exists(select 1 from public.%I t where t.id::text=e->>''id'')', table_) using arr into present;
 insert into public.hq_backup_events(backup_id,event,detail) values(id_,'restore_previewed',jsonb_build_object('table',table_));
 return jsonb_build_object('table',table_,'in_backup',jsonb_array_length(arr),'still_here',present,'missing',jsonb_array_length(arr)-present,'confirm_text','RESTORE '||table_);
end $$;

create or replace function public.bk_restore(id_ bigint,table_ text,confirm_ text) returns jsonb language plpgsql security definer set search_path='' as $$
declare b public.hq_backups%rowtype; arr jsonb; cols text; n bigint; msg text;
begin
 if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.' using errcode='42501'; end if;
 if coalesce(confirm_,'') is distinct from 'RESTORE '||coalesce(table_,'') then raise exception 'Type RESTORE % to confirm.', table_; end if;
 select * into b from public.hq_backups where id=id_;
 if not found or b.snapshot is null then raise exception 'That backup is no longer stored.'; end if;
 if not (b.snapshot->'tables' ? table_) then raise exception 'That table is not in this backup.'; end if;
 if not public.bk_restorable(table_) then raise exception 'This table cannot be restored from a backup.'; end if;
 arr:=b.snapshot->'tables'->table_;
 if jsonb_array_length(arr)=0 then return jsonb_build_object('ok',true,'added',0); end if;
 -- the columns that exist now, are not generated, and are present in the backup
 select string_agg(quote_ident(a.attname),',' order by a.attnum) into cols from pg_catalog.pg_attribute a
  where a.attrelid=('public.'||quote_ident(table_))::regclass and a.attnum>0 and not a.attisdropped and a.attgenerated=''
    and exists(select 1 from jsonb_array_elements(arr) e where e ? a.attname);
 begin
  execute format('insert into public.%1$I (%2$s) overriding system value select %2$s from jsonb_populate_recordset(null::public.%1$I, $1) r where not exists (select 1 from public.%1$I t where t.id=r.id) on conflict do nothing', table_, cols) using arr;
  get diagnostics n = row_count;
 exception when others then
  msg:=sqlerrm;
  insert into public.hq_backup_events(backup_id,event,detail) values(id_,'restore_failed',jsonb_build_object('table',table_,'error',left(msg,300)));
  perform public.gov_log('backup.restore','failed','warning',null,jsonb_build_object('app_no',76,'backup_id',id_,'table',table_),null,null,left(msg,500));
  return jsonb_build_object('ok',false,'error','Nothing was restored. The database refused the rows: '||left(msg,200));
 end;
 insert into public.hq_backup_events(backup_id,event,detail) values(id_,'restored',jsonb_build_object('table',table_,'added',n));
 perform public.gov_log('backup.restore','allowed','warning',null,jsonb_build_object('app_no',76,'backup_id',id_,'table',table_),null,jsonb_build_object('added',n),'Missing rows restored');
 return jsonb_build_object('ok',true,'added',n);
end $$;

revoke all on function public.hq_backup_events_immutable() from public,anon,authenticated;
revoke all on function public.bk_secret_column(text),public.bk_restorable(text),public.bk_context(),public.bk_create(text),public.bk_download(bigint),
 public.bk_remove(bigint,text),public.bk_restore_preview(bigint,text),public.bk_restore(bigint,text,text) from public,anon;
revoke all on function public.bk_secret_column(text),public.bk_restorable(text) from authenticated;
grant execute on function public.bk_context(),public.bk_create(text),public.bk_download(bigint),public.bk_remove(bigint,text),
 public.bk_restore_preview(bigint,text),public.bk_restore(bigint,text,text) to authenticated;
commit;
