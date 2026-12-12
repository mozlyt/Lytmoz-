-- Release fingerprint (Governance Code F4.1 step 5): compares a tested copy with live, schema only (no data).
-- Run the same query on both; every line must match before a release is merged.
select 'fnexec' k, count(*)::text n, left(md5(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||')'||p.prosecdef::text||coalesce(array_to_string(p.proconfig,','),'')||coalesce(p.proacl::text,''), '|' order by p.proname, pg_get_function_identity_arguments(p.oid))),8) h
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind in ('f','p')
union all select 'fnbody', count(*)::text, left(md5(string_agg(md5(p.prosrc), '|' order by p.proname, pg_get_function_identity_arguments(p.oid))),8)
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind in ('f','p')
union all select 'pol', count(*)::text, left(md5(string_agg(c.relname||'.'||pol.polname||pol.polcmd::text||coalesce(pg_get_expr(pol.polqual,pol.polrelid),'')||coalesce(pg_get_expr(pol.polwithcheck,pol.polrelid),''), '|' order by c.relname, pol.polname)),8)
  from pg_policy pol join pg_class c on c.oid=pol.polrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public'
union all select 'col', count(*)::text, left(md5(string_agg(table_name||'.'||column_name||data_type||is_nullable||coalesce(column_default,''), '|' order by table_name, column_name)),8)
  from information_schema.columns where table_schema='public'
union all select 'trg', count(*)::text, left(md5(string_agg(c.relname||'.'||pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)),8)
  from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal
union all select 'tblacl', count(*)::text, left(md5(string_agg(c.relname||c.relkind::text||coalesce(c.relacl::text,''), '|' order by c.relname)),8)
  from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','S','v','m')
union all select 'rls_off', count(*)::text, '' from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity
union all select 'anon_definer', count(*)::text, '' from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prosecdef and has_function_privilege('anon', p.oid, 'execute')
order by 1;
