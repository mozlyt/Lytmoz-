-- Run BEFORE schema.sql when restoring into a fresh Supabase project (the daily restore test does this too).
-- A fresh Supabase database grants every new table, sequence and function to anon, authenticated and service_role
-- automatically. The dump only re-creates grants that differ from plain Postgres defaults, so without this step a
-- restore would leave functions that live keeps closed open to anonymous visitors (found by the restore test,
-- 12 Dec 2026: 355 instead of 3). With the automatic grants off, the dump rebuilds live's exact permissions,
-- including live's own default privileges, which pg_dump records.
alter default privileges for role postgres in schema public revoke all on functions from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
