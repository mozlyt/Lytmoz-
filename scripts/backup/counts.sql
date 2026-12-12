-- Exact row count of every table in the schemas a backup must carry (public, auth, storage).
-- Used before the dump (on live) and after the restore (on the throwaway copy); compare.py checks nothing was lost.
select table_schema || '.' || table_name as t,
       (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name), false, true, '')))[1]::text::bigint as n
from information_schema.tables
where table_schema in ('public', 'auth', 'storage') and table_type = 'BASE TABLE'
order by 1;
