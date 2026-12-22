-- AI Studio: Google Gemini as a third AI (migration 20261222070000). Rolled back at the end.
-- Run as the database admin after the migration (nothing is kept, the test key never leaves the transaction).
-- Areas: KEY saving the Gemini key; READY Gemini counts as a connected AI; SET the Gemini settings; BUILD build rows;
-- OLD the existing providers still work.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text, aal text default 'aal2') returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.anon_() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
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
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' order by s.added_at limit 1;
insert into v select 'had_gemini', count(*)::text from public.integrations where provider='gemini';
select pg_temp.eq('SETUP','an active staff member exists', 'select (pg_temp.g(''st'') is not null)::text', 'true');
select pg_temp.eq('SETUP','no Gemini key is saved before the test', 'select pg_temp.g(''had_gemini'')', '0');

-- ---------- KEY ----------
select pg_temp.as_(pg_temp.g('owner'), 'aal1');
select pg_temp.t('KEY','owner without the authenticator code cannot save a key', $q$select public.integration_set('gemini','test-gemini-key-0000000000wxyz',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEY','staff cannot save a Gemini key', $q$select public.integration_set('gemini','test-gemini-key-0000000000wxyz',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('KEY','an unknown service is still refused', $q$select public.integration_set('mistral','test-key-000000000000000',null)::text$q$, false);
select pg_temp.t('KEY','a key with spaces is refused', $q$select public.integration_set('gemini','test gemini key 000000',null)::text$q$, false);
select pg_temp.t('KEY','owner with the code saves a Gemini key', $q$select public.integration_set('gemini','test-gemini-key-0000000000wxyz',null)::text$q$, true);
select pg_temp.eq('KEY','HQ keeps only the last 4 characters', $q$select last4||'/'||status from public.integrations where provider='gemini'$q$, 'wxyz/not_tested');
select pg_temp.t('KEY','the owner cannot read the key back', $q$select public.integration_secret('gemini')$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEY','staff cannot read the key', $q$select public.integration_secret('gemini')$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEY','visitors cannot read the key', $q$select public.integration_secret('gemini')$q$, false);
select pg_temp.me();
select pg_temp.eq('KEY','the key itself is in the Vault, not in the table', $q$select (s.decrypted_secret = 'test-gemini-key-0000000000wxyz')::text from public.integrations i join vault.decrypted_secrets s on s.id=i.secret_id where i.provider='gemini'$q$, 'true');
select pg_temp.eq('KEY','the server can read it for a call', $q$select (public.integration_secret('gemini') = 'test-gemini-key-0000000000wxyz')::text$q$, 'true');

-- ---------- READY ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('READY','Gemini counts as a connected AI', $q$select case when (public.ai_access()->'ai_ready')::jsonb ? 'gemini' then 'true' else 'false' end$q$, 'true');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('READY','staff see Gemini as ready too', $q$select case when (public.ai_access()->'ai_ready')::jsonb ? 'gemini' then 'true' else 'false' end$q$, 'true');

-- ---------- SET ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('SET','the Gemini model starts as gemini-3.8-flash', $q$select gemini_model from public.ai_settings where id=1$q$, 'gemini-3.8-flash');
select pg_temp.eq('SET','Gemini prices start empty (free tier)', $q$select (gemini_in_cents is null and gemini_out_cents is null)::text from public.ai_settings where id=1$q$, 'true');
select pg_temp.t('SET','owner makes Gemini the default AI', $q$update public.ai_settings set default_provider='gemini', gemini_model='gemini-3.6-flash' where id=1 returning default_provider$q$, true);
select pg_temp.t('SET','an odd model name is refused', $q$update public.ai_settings set gemini_model='gemini flash; drop' where id=1 returning gemini_model$q$, false);
select pg_temp.t('SET','an unknown default AI is refused', $q$update public.ai_settings set default_provider='mistral' where id=1 returning default_provider$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('SET','staff cannot change the AI settings', $q$with u as (update public.ai_settings set default_provider='openai' where id=1 returning 1) select count(*)::text from u$q$, '0');

-- ---------- BUILD ----------
select pg_temp.me();
select pg_temp.t('BUILD','a Gemini prototype row can be stored', $q$insert into public.ai_builds(title, brief, provider, model, status, created_by) values ('Test bakery','A bakery in Accra that sells bread and cakes.','gemini','gemini-3.8-flash','running',pg_temp.g('owner')::uuid) returning provider$q$, true);
select pg_temp.t('BUILD','an unknown provider is still refused', $q$insert into public.ai_builds(title, brief, provider, model, status, created_by) values ('Test','A brief that is long enough to pass.','mistral','x','running',pg_temp.g('owner')::uuid) returning provider$q$, false);

-- ---------- OLD ----------
select pg_temp.t('OLD','Claude builds are still allowed', $q$insert into public.ai_builds(title, brief, provider, model, status, created_by) values ('Test two','A brief that is long enough to pass.','anthropic','claude-sonnet-5-5','running',pg_temp.g('owner')::uuid) returning provider$q$, true);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('OLD','GitHub keys can still be saved', $q$select public.integration_set('github','test-github-token-000000000abcd','lytmoz')::text$q$, true);

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
