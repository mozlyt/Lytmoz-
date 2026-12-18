-- Test-only stand-in for Supabase's storage schema (the private test copies are plain Postgres). Same shape as the
-- parts HQ uses: storage.buckets, storage.objects (RLS on, authenticated may try every action), storage.foldername().
-- Never applied to live.
create schema if not exists storage;
create table if not exists storage.buckets(id text primary key, name text not null, owner uuid, public boolean default false,
 file_size_limit bigint, allowed_mime_types text[], created_at timestamptz default now(), updated_at timestamptz default now());
create table if not exists storage.objects(id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id),
 name text not null, owner uuid default nullif(current_setting('request.jwt.claims', true)::jsonb->>'sub','')::uuid, metadata jsonb,
 created_at timestamptz default now(), updated_at timestamptz default now(), unique (bucket_id, name));
create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name,'/'))[1:array_length(string_to_array(name,'/'),1)-1] $$;
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated, anon;
grant select, insert, update, delete on storage.objects to authenticated;
grant select on storage.buckets to authenticated;
