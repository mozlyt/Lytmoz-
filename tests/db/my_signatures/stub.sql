-- Stand-in for the live pieces the saved-signatures migration uses: auth.users, auth.uid() and the Supabase roles.
create schema auth;
do $$ begin create role anon; exception when duplicate_object then null; end $$; do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('t.uid', true),'')::uuid $$;
grant usage on schema auth to anon, authenticated; grant execute on function auth.uid() to anon, authenticated;
create table auth.users (id uuid primary key, email text);
insert into auth.users values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','director@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com');
