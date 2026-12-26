-- Live state before the franchise managers migration: MOZLYT connected with description version 1 (3 parts).
-- Run with: psql -v v1="$(cat <description v1 json>)" -f this file
insert into auth.users values ('00000000-0000-0000-0000-0000000000a1','owner@example.com') on conflict do nothing;
insert into public.profiles (id, name, email, role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin') on conflict do nothing;
insert into public.connected_businesses (key, name, enabled, door_url, door_public_key)
values ('mozlyt', 'MOZLYT', true, 'https://ziaoopnwhmmrtnmeotia.supabase.co', 'sb_publishable_test_key_0123456789');
update public.connected_businesses set pending_description = :'v1'::jsonb, pending_source = 'owner', pending_at = now() where key = 'mozlyt';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', false);
select public.bz_description_accept('mozlyt');
select set_config('request.jwt.claims', '', false);
