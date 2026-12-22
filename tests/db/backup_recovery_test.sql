-- App 76 Backup & Recovery (migration 20261222050200). Rolled back at the end; nothing is kept.
-- Run as the database admin after the migration. Areas: ACCESS only the owner; MAKE a backup copies every table,
-- leaves secret-looking columns out and is checked by its checksum; LIMIT five stored backups; RESTORE preview, typed
-- confirmation, add-back of a deleted row only, refusal for access-control tables; REMOVE; LOG history and trail.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table v (k text primary key, val text); grant all on v to authenticated;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create function pg_temp.t(area text, name text, q text, ok_ boolean, key_ text default null) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
  if key_ is not null then insert into v values (key_,res) on conflict (k) do update set val=excluded.val; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,120)); end; end $$;
create function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,120)); end; end $$;


insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'staff', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id where p.role='staff' and s.status='active' order by s.added_at limit 1;
insert into v select 'client', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
-- a row that will be deleted after the backup and then restored
with x as (insert into public.todo_lists(owner,name) values ((select val from v where k='owner')::uuid,'TEST backup list') returning id) insert into v select 'tl', id::text from x;
insert into v select 'profiles_n', count(*)::text from public.profiles;

-- ---------- ACCESS ----------
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('ACCESS','staff cannot open Backup & Recovery', $q$select public.bk_context()::text$q$, false);
select pg_temp.t('ACCESS','staff cannot make a backup', $q$select public.bk_create('x')::text$q$, false);
select pg_temp.t('ACCESS','staff cannot read the backups table', $q$select count(*)::text from public.hq_backups$q$, false);
select pg_temp.as_(pg_temp.g('client'));
select pg_temp.t('ACCESS','a client cannot make a backup', $q$select public.bk_create('x')::text$q$, false);

-- ---------- MAKE ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('MAKE','owner makes a backup', $q$select (public.bk_create('TEST first')->>'id')$q$, true, 'b1');
select pg_temp.me();
select pg_temp.eq('MAKE','every public table except the backup tables is in it', $q$select ((select count(*) from jsonb_object_keys(snapshot->'tables')) = (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relname not in ('hq_backups','hq_backup_events')))::text from public.hq_backups where id=pg_temp.g('b1')::bigint$q$, 'true');
select pg_temp.eq('MAKE','row counts match the live tables', $q$select (table_counts->>'profiles') from public.hq_backups where id=pg_temp.g('b1')::bigint$q$, (select val from v where k='profiles_n'));
select pg_temp.eq('MAKE','the test list is in the backup', $q$select count(*)::text from public.hq_backups b, jsonb_array_elements(b.snapshot->'tables'->'todo_lists') e where b.id=pg_temp.g('b1')::bigint and e->>'id'=pg_temp.g('tl')$q$, '1');
select pg_temp.eq('MAKE','no secret-looking column is in any table copy', $q$select count(*)::text from public.hq_backups b, jsonb_each(b.snapshot->'tables') t, jsonb_array_elements(t.value) e, jsonb_object_keys(e) k where b.id=pg_temp.g('b1')::bigint and public.bk_secret_column(k)$q$, '0');
select pg_temp.eq('MAKE','staff invite tokens are left out and listed as left out', $q$select (snapshot->'columns_left_out'->'staff_invites')::text from public.hq_backups where id=pg_temp.g('b1')::bigint$q$, '["token"]');
select pg_temp.eq('MAKE','checksum matches the stored backup', $q$select (checksum=encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'))::text from public.hq_backups where id=pg_temp.g('b1')::bigint$q$, 'true');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('MAKE','download hands back the same backup', $q$select (d->>'checksum'=encode(sha256(convert_to((d->'backup')::text,'UTF8')),'hex'))::text from (select public.bk_download(pg_temp.g('b1')::bigint) d) x$q$, 'true');
select pg_temp.eq('MAKE','context lists the backup without its contents', $q$select (b ? 'snapshot')::text||' '||(b->>'stored')||' '||(b->>'downloads') from jsonb_array_elements(public.bk_context()->'backups') b where (b->>'id')=pg_temp.g('b1')$q$, 'false true 1');

-- ---------- RESTORE ----------
select pg_temp.me();
delete from public.todo_lists where id=pg_temp.g('tl')::bigint;
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('RESTORE','preview finds exactly the deleted list missing', $q$select (p->>'missing')||' '||(p->>'confirm_text') from (select public.bk_restore_preview(pg_temp.g('b1')::bigint,'todo_lists') p) x$q$, '1 RESTORE todo_lists');
select pg_temp.t('RESTORE','restore without the typed confirmation is refused', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','yes')::text$q$, false);
select pg_temp.t('RESTORE','restore with the wrong table name typed is refused', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','RESTORE todos')::text$q$, false);
select pg_temp.eq('RESTORE','restore adds the one missing row', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','RESTORE todo_lists')->>'added'$q$, '1');
select pg_temp.me();
select pg_temp.eq('RESTORE','the list is back with its old id and name', $q$select name from public.todo_lists where id=pg_temp.g('tl')::bigint$q$, 'TEST backup list');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('RESTORE','a second restore adds nothing and changes nothing', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','RESTORE todo_lists')->>'added'$q$, '0');
select pg_temp.t('RESTORE','profiles can never be restored', $q$select public.bk_restore_preview(pg_temp.g('b1')::bigint,'profiles')::text$q$, false);
select pg_temp.t('RESTORE','permission grants can never be restored', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'permission_grants','RESTORE permission_grants')::text$q$, false);
select pg_temp.t('RESTORE','governance tables can never be restored', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'gov_policy','RESTORE gov_policy')::text$q$, false);
select pg_temp.t('RESTORE','tables with left-out columns cannot be restored', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'commerce_shops','RESTORE commerce_shops')::text$q$, false);
select pg_temp.t('RESTORE','a table that is not in the backup is refused', $q$select public.bk_restore_preview(pg_temp.g('b1')::bigint,'no_such_table')::text$q$, false);
select pg_temp.eq('RESTORE','context marks todo_lists restorable and profiles not', $q$select string_agg((t->>'name')||'='||(t->>'restorable'),',' order by t->>'name') from jsonb_array_elements(public.bk_context()->'backups') b, jsonb_array_elements(b->'tables') t where (b->>'id')=pg_temp.g('b1') and t->>'name' in ('todo_lists','profiles')$q$, 'profiles=false,todo_lists=true');
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('RESTORE','staff cannot restore', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','RESTORE todo_lists')::text$q$, false);

-- ---------- LIMIT ----------
select pg_temp.me();
insert into public.hq_backups(note,table_counts,row_total,size_bytes,checksum,snapshot) select 'TEST filler','{}'::jsonb,0,2,'x','{}'::jsonb from generate_series(1,4);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('LIMIT','a sixth stored backup is refused', $q$select public.bk_create('TEST sixth')::text$q$, false);

-- ---------- REMOVE ----------
select pg_temp.t('REMOVE','removing needs REMOVE typed', $q$select public.bk_remove(pg_temp.g('b1')::bigint,'remove')::text$q$, false);
select pg_temp.t('REMOVE','owner removes the stored copy', $q$select public.bk_remove(pg_temp.g('b1')::bigint,'REMOVE')::text$q$, true);
select pg_temp.t('REMOVE','a removed backup cannot be downloaded', $q$select public.bk_download(pg_temp.g('b1')::bigint)::text$q$, false);
select pg_temp.t('REMOVE','a removed backup cannot be restored from', $q$select public.bk_restore(pg_temp.g('b1')::bigint,'todo_lists','RESTORE todo_lists')::text$q$, false);
select pg_temp.t('LIMIT','with room again, a new backup can be made', $q$select (public.bk_create('TEST again')->>'id')$q$, true);

-- ---------- LOG ----------
select pg_temp.me();
select pg_temp.eq('LOG','history: created, downloaded, previewed, restored twice, removed', $q$select string_agg(event,',' order by id) from public.hq_backup_events where backup_id=pg_temp.g('b1')::bigint$q$, 'created,downloaded,restore_previewed,restored,restored,removed');
select pg_temp.t('LOG','history cannot be edited', $q$update public.hq_backup_events set event='created' where backup_id=pg_temp.g('b1')::bigint returning id::text$q$, false);
select pg_temp.eq('LOG','the security trail has create, download, restore and remove', $q$select string_agg(distinct event,',' order by event) from public.gov_security_events where scope->>'backup_id'=pg_temp.g('b1')$q$, 'backup.create,backup.download,backup.remove,backup.restore');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
