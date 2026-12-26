-- Website Builder: ready-made templates (25 Dec 2026).
-- A page made from a ready-made template, or changed by hand in the template editor, is saved as a prototype of the
-- website (an ai_builds row with provider 'template' or 'manual'). It then goes through the same checks, client
-- approval and publishing as an AI prototype. No AI is used and nothing is charged.
-- Additive: two new provider values, two new functions, and pf_get also returns each prototype's provider.

alter table public.ai_builds drop constraint if exists ai_builds_provider_check;
alter table public.ai_builds add constraint ai_builds_provider_check
  check (provider = any (array['anthropic', 'openai', 'gemini', 'template', 'manual']));

-- Save a page made in the template editor as a prototype of this website.
create or replace function public.pf_template_build(pid bigint, title_ text, html_ text, kind_ text default 'template', parent_ bigint default null)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); nid bigint; t text := btrim(coalesce(title_, '')); k text := coalesce(kind_, 'template');
begin
  if p.kind <> 'website' or p.mode <> 'create' then raise exception 'Only new websites made in Website Builder use templates.'; end if;
  if p.status = 'archived' then raise exception 'This website is archived.'; end if;
  if k not in ('template', 'manual') then raise exception 'Unknown kind of page.'; end if;
  if char_length(t) not between 1 and 160 then raise exception 'Give the page a name (up to 160 characters).'; end if;
  if html_ is null or html_ !~* '^\s*<!doctype html' or html_ !~* '</html>\s*$' then raise exception 'The page is not complete.'; end if;
  if octet_length(html_) > 800000 then
    raise exception 'The page is too large (% KB, limit 780 KB). Use fewer or smaller pictures.', round(octet_length(html_) / 1024.0); end if;
  if html_ ~* '<script[^>]+src=["'']?(https?:)?//' then raise exception 'Pages cannot load outside scripts.'; end if;
  if parent_ is not null and not exists (select 1 from public.ai_builds where id = parent_ and platform_id = pid) then
    raise exception 'That prototype is not part of this website.'; end if;
  insert into public.ai_builds (title, brief, client_id, project_id, parent_id, revision_note, provider, model, status, html, created_by, platform_id, updated_at)
  values (t, case when k = 'template' then 'Made in Website Builder from a ready-made template, filled in by hand. No AI was used.'
                  else 'Changed by hand in Website Builder''s template editor. No AI was used.' end,
          p.client_id, p.project_id, parent_, case when parent_ is not null then 'Changed by hand' end, k,
          case when k = 'template' then 'ready-made template' else 'hand edit' end, 'ready', html_, auth.uid(), pid, now())
  returning id into nid;
  update public.platforms set status = case when status in ('planning', 'spec_ready') then 'building' else status end, updated_at = now() where id = pid;
  perform public.pf_event(pid, 'build_linked', jsonb_build_object('build', nid, 'parent', parent_, 'how', k), null);
  return nid;
end $$;

-- The page of one prototype of this website, for the template editor (people who manage websites only).
create or replace function public.pf_build_html(pid bigint, build_id_ bigint)
 returns text language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms; h text;
begin
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Platform not found.'; end if;
  if not public.pf_manager(p.kind) then raise exception 'You need Website Builder access to change websites.' using errcode = '42501'; end if;
  select b.html into h from public.ai_builds b where b.id = build_id_ and b.platform_id = pid;
  if not found then raise exception 'That prototype is not part of this website.'; end if;
  return h;
end $$;

revoke all on function public.pf_template_build(bigint, text, text, text, bigint), public.pf_build_html(bigint, bigint) from public, anon;
grant execute on function public.pf_template_build(bigint, text, text, text, bigint), public.pf_build_html(bigint, bigint) to authenticated;

-- pf_get as before, and each prototype now says how it was made (provider), so Website Builder can offer
-- "Change words and pictures" on pages made from a template.
create or replace function public.pf_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $function$
declare p public.platforms;
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Platform not found.'; end if;
  return json_build_object('platform', public.pf_row(p), 'answers', p.answers, 'settings', p.settings, 'can_manage', public.pf_manager(p.kind),
    'verify_token', case when public.pf_manager(p.kind) then p.verify_token end,
    'questions', (select coalesce(json_agg(json_build_object('key', q.key, 'label', q.label, 'help', q.help, 'type', q.qtype, 'options', q.options, 'required', q.required) order by q.position), '[]'::json)
                    from public.engine_questions q where q.kind = p.kind),
    'spec', (select json_build_object('id', s.id, 'version', s.version, 'spec', s.spec, 'brief', s.brief, 'notes', s.notes, 'created_at', s.created_at,
                    'by', (select name from public.profiles where id = s.created_by)) from public.platform_specs s where s.id = p.current_spec_id),
    'specs', (select count(*) from public.platform_specs s where s.platform_id = p.id),
    'builds', (select coalesce(json_agg(json_build_object('id', b.id, 'title', b.title, 'status', b.status, 'created_at', b.created_at, 'error', b.error, 'provider', b.provider,
                    'share', b.share_enabled and b.share_token is not null and (b.share_expires is null or b.share_expires > now()), 'share_token', b.share_token,
                    'client_response', b.client_response, 'response_note', b.response_note, 'responded_at', b.responded_at,
                    'approved', b.id = p.approved_build_id, 'live', b.id = p.live_build_id,
                    'check', (select json_build_object('failed', c.failed, 'warned', c.warned, 'results', c.results, 'at', c.at) from public.platform_checks c
                               where c.build_id = b.id and c.platform_id = p.id order by c.at desc limit 1)) order by b.id desc), '[]'::json)
                 from public.ai_builds b where b.platform_id = p.id),
    'last_connection_check', (select json_build_object('failed', c.failed, 'warned', c.warned, 'results', c.results, 'at', c.at) from public.platform_checks c
                                where c.platform_id = p.id and c.kind = 'connection' order by c.at desc limit 1),
    'page_list', (select coalesce(json_agg(json_build_object('url', g.url, 'title', g.title, 'last_seen_at', g.last_seen_at) order by g.url), '[]'::json)
                    from (select * from public.platform_pages where platform_id = p.id order by url limit 500) g),
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'note', e.note, 'at', e.at, 'who', pr.name) order by e.at desc, e.id desc), '[]'::json)
                  from public.platform_events e left join public.profiles pr on pr.id = e.actor where e.platform_id = p.id));
end $function$;
