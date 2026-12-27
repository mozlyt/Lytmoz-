-- Saved signatures (App 37 Sign): each person keeps one signature, drawn once or made from a photo of their signature on
-- paper. The photo is turned into a clean drawing on the phone and never leaves it; only the drawing is kept here.
--  * One row per person. Only that person can read, set, replace or remove it: the table has no policies and is reached
--    only through the three functions below, which always use the signed-in person's own id.
--  * Signing is unchanged: sg_sign still needs the opened document, a typed full name and "I agree". When someone uses
--    their saved signature, a copy is written onto that signer's row, which stays final once given. Replacing or
--    removing a saved signature later never changes a signature already given.
--  * The drawing has the same shape and limits as a signature drawn in the pad (sg_sign checks the same pattern).

create table if not exists public.hq_my_signatures(
 profile_id uuid primary key references auth.users(id) on delete cascade,
 signature text not null check (char_length(signature) between 20 and 30000 and signature ~ '^M[0-9 .,MLmlz-]+$'),
 source text not null check (source in ('drawn','photo')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now());
alter table public.hq_my_signatures enable row level security;
revoke all on table public.hq_my_signatures from public, anon, authenticated;

-- The signed-in person's own saved signature, or null.
create or replace function public.sg_my_signature() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('signature', s.signature, 'source', s.source, 'updated_at', s.updated_at)
 from public.hq_my_signatures s where s.profile_id = auth.uid();
$$;

-- Set or replace the signed-in person's own saved signature.
create or replace function public.sg_my_signature_save(signature_ text, source_ text) returns timestamptz language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); t timestamptz := now();
begin
 if me is null then raise exception 'Sign in first.' using errcode='42501'; end if;
 if coalesce(source_,'') not in ('drawn','photo') then raise exception 'Unknown kind of signature.'; end if;
 if coalesce(signature_,'') !~ '^M[0-9 .,MLmlz-]+$' or char_length(signature_) < 20 then raise exception 'Draw your signature first.'; end if;
 if char_length(signature_) > 30000 then raise exception 'The signature is too detailed. Try again with a simpler photo or drawing.'; end if;
 insert into public.hq_my_signatures(profile_id, signature, source, created_at, updated_at) values (me, signature_, source_, t, t)
 on conflict (profile_id) do update set signature = excluded.signature, source = excluded.source, updated_at = t;
 return t;
end $$;

-- Remove the signed-in person's own saved signature. Signatures already given stay on their records.
create or replace function public.sg_my_signature_remove() returns boolean language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid();
begin
 if me is null then raise exception 'Sign in first.' using errcode='42501'; end if;
 delete from public.hq_my_signatures where profile_id = me;
 return found;
end $$;

revoke all on function public.sg_my_signature(), public.sg_my_signature_save(text,text), public.sg_my_signature_remove() from public, anon;
grant execute on function public.sg_my_signature(), public.sg_my_signature_save(text,text), public.sg_my_signature_remove() to authenticated;
