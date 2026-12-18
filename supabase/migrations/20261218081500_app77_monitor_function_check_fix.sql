-- App 77 fix (18 Dec 2026): the edge-function check treated the function's own "Not found" answer as the gateway's
-- NOT_FOUND, because "_" is a wildcard in LIKE. Match the gateway code literally instead.
create or replace function public.mo_collect() returns int language plpgsql security definer set search_path='' as $$
declare c public.hq_health_checks; r record; n int := 0; good boolean; why text;
begin
 if auth.uid() is not null and not public.mo_can() then raise exception 'You cannot run system checks.' using errcode='42501'; end if;
 for c in select * from public.hq_health_checks where ok is null and request_id is not null order by id for update skip locked loop
  r := null;
  if to_regclass('net._http_response') is not null then
   execute 'select status_code, coalesce(timed_out,false) timed_out, error_msg, left(coalesce(content,''''),300) content, created from net._http_response where id = $1' into r using c.request_id;
  end if;
  if r is null then
   if c.at < now() - interval '10 minutes' then
    update public.hq_health_checks set ok=false, detail='No answer within 10 minutes.' where id=c.id; n := n + 1;
   end if;
   continue;
  end if;
  if r.timed_out or r.status_code is null then good := false; why := coalesce('No answer: '||r.error_msg,'No answer in time.');
  elsif c.check_key = 'functions' then
   good := r.status_code < 500 and not (r.status_code = 404 and position('NOT_FOUND' in r.content) > 0);
   why := case when good then 'The edge functions answered (HTTP '||r.status_code||').' else 'Edge functions failed (HTTP '||r.status_code||').' end;
  else
   good := r.status_code between 200 and 399;
   why := case when good then 'Answered (HTTP '||r.status_code||').' else 'Failed (HTTP '||r.status_code||').' end;
  end if;
  update public.hq_health_checks set ok=good, detail=left(why,500), ms=greatest(0,(extract(epoch from r.created - c.at)*1000)::int) where id=c.id;
  n := n + 1;
 end loop;
 return n;
end $$;
