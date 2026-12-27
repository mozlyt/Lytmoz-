-- Checks for saved signatures. Each check runs as the stated person (role authenticated, auth.uid() set). Rolled back.
\set ON_ERROR_STOP 0
begin;
create temp table r(n serial, name text, ok boolean, info text); grant all on r to anon, authenticated; grant usage on sequence r_n_seq to anon, authenticated;
create function pg_temp.as_(u text) returns void language plpgsql as $$ begin perform set_config('t.uid', coalesce(u,''), true); end $$;
\set A '00000000-0000-0000-0000-0000000000a1'
\set B '00000000-0000-0000-0000-0000000000b1'
\set C '00000000-0000-0000-0000-0000000000c1'
\set SIG '''M10 20 L40 60 L80 30 L120 70 L160 40'''
\set PHOTO '''M120 40 l3 0 m9 0 l14 0 M118 42 l6 0 m5 0 l1 0 M116 44 l30 0'''

set local role authenticated;
select pg_temp.as_(:'A');
insert into r(name,ok) select 'owner starts with no saved signature', public.sg_my_signature() is null;
insert into r(name,ok) select 'owner saves a drawn signature', public.sg_my_signature_save(:SIG,'drawn') is not null;
insert into r(name,ok,info) select 'owner reads it back', (x->>'signature') = :SIG and x->>'source' = 'drawn', x::text from (select public.sg_my_signature() x) s;
insert into r(name,ok) select 'owner replaces it with one made from a photo (relative m/l moves)', public.sg_my_signature_save(:PHOTO,'photo') is not null;
insert into r(name,ok,info) select 'the replacement is kept, still one row', (x->>'source') = 'photo' and (x->>'signature') = :PHOTO, x::text from (select public.sg_my_signature() x) s;
insert into r(name,ok) select 'a photo signature passes the same shape check as sg_sign', :PHOTO ~ '^M[0-9 .,MLmlz-]+$';

select pg_temp.as_(:'B');
insert into r(name,ok) select 'a director sees only their own (none), never the owner''s', public.sg_my_signature() is null;
insert into r(name,ok) select 'the director saves their own', public.sg_my_signature_save(:SIG,'drawn') is not null;
insert into r(name,ok,info) select 'the director''s remove deletes only their own', public.sg_my_signature_remove(), '';
select pg_temp.as_(:'A');
insert into r(name,ok,info) select 'the owner''s saved signature is untouched by the director''s remove', (x->>'signature') = :PHOTO, x::text from (select public.sg_my_signature() x) s;

do $$ begin perform 1 from public.hq_my_signatures; insert into r(name,ok,info) values ('signed-in people cannot read the table directly', false, 'select worked');
exception when insufficient_privilege then insert into r(name,ok) values ('signed-in people cannot read the table directly', true); end $$;
do $$ begin update public.hq_my_signatures set signature = 'M1 1 L2 2 L3 3 L4 4 L5 5 L6 6'; insert into r(name,ok,info) values ('signed-in people cannot write the table directly', false, 'update worked');
exception when insufficient_privilege then insert into r(name,ok) values ('signed-in people cannot write the table directly', true); end $$;
do $$ begin perform public.sg_my_signature_save('<svg onload=alert(1)>', 'drawn'); insert into r(name,ok,info) values ('anything that is not a drawing is refused', false, 'saved');
exception when others then insert into r(name,ok,info) values ('anything that is not a drawing is refused', sqlerrm like 'Draw your signature%', sqlerrm); end $$;
do $$ begin perform public.sg_my_signature_save('M1 1', 'drawn'); insert into r(name,ok,info) values ('a tiny mark is refused', false, 'saved');
exception when others then insert into r(name,ok,info) values ('a tiny mark is refused', sqlerrm like 'Draw your signature%', sqlerrm); end $$;
do $$ begin perform public.sg_my_signature_save('M1 1 L' || repeat('2 2 L', 7000) || '3 3', 'photo'); insert into r(name,ok,info) values ('a drawing over 30000 characters is refused', false, 'saved');
exception when others then insert into r(name,ok,info) values ('a drawing over 30000 characters is refused', sqlerrm like '%too detailed%', sqlerrm); end $$;
do $$ begin perform public.sg_my_signature_save('M10 20 L40 60 L80 30 L120 70', 'upload'); insert into r(name,ok,info) values ('an unknown kind is refused', false, 'saved');
exception when others then insert into r(name,ok,info) values ('an unknown kind is refused', sqlerrm like 'Unknown kind%', sqlerrm); end $$;

select pg_temp.as_(null);
do $$ begin perform public.sg_my_signature_save('M10 20 L40 60 L80 30 L120 70', 'drawn'); insert into r(name,ok,info) values ('without a signed-in person nothing is saved', false, 'saved');
exception when others then insert into r(name,ok,info) values ('without a signed-in person nothing is saved', sqlerrm like 'Sign in first%', sqlerrm); end $$;
reset role;

set local role anon;
do $$ begin perform public.sg_my_signature(); insert into r(name,ok,info) values ('people who are not signed in cannot call the functions', false, 'called');
exception when insufficient_privilege then insert into r(name,ok) values ('people who are not signed in cannot call the functions', true); end $$;
reset role;

select pg_temp.as_(:'A'); set local role authenticated;
insert into r(name,ok) select 'the owner removes their saved signature', public.sg_my_signature_remove();
insert into r(name,ok) select 'after removing, there is none', public.sg_my_signature() is null;
insert into r(name,ok) select 'removing again reports nothing removed', not public.sg_my_signature_remove();
reset role;
insert into r(name,ok,info) select 'the table has row-level security on', relrowsecurity, '' from pg_class where oid = 'public.hq_my_signatures'::regclass;
select pg_temp.as_(:'C'); set local role authenticated; select public.sg_my_signature_save(:SIG,'drawn'); reset role;
delete from auth.users where id = :'C';
insert into r(name,ok,info) select 'deleting a user removes their saved signature', not exists (select 1 from public.hq_my_signatures where profile_id = :'C'), '';

select (case when ok then 'PASS ' else 'FAIL ' end) || name || coalesce(' :: ' || nullif(info,''), '') from r order by n;
select count(*) filter (where ok) || '/' || count(*) || ' passed' from r;
rollback;
