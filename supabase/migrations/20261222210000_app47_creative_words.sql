-- Creative House round 4, part of App 47 (AI Studio): the blog writer, the campaign planner and AI Create.
-- It builds on migrations 20261222170000 and 20261222200000 and changes only what round 4 needs:
--   * AI Create shows a feed of the team's AI pictures and AI voices (studio_ai_feed), with how much of today's free
--     allowance is left. A person can take their own item out of the feed (studio_ai_hide); the file itself stays,
--     because designs and videos may use it.
--   * Blog and campaign projects keep their words in studio_projects. A campaign keeps up to 40 posts, and a picture a
--     post names must be an active file in Design Studio storage, like every other file a project names.
-- The blog writer sends a draft to the Blog app with the Blog app's own blog_post_save, and the campaign planner sends
-- drafts to the Social Media calendar with social_media_post_save, so the rights of those apps still decide.
-- Additive: one column is added and no data changes. Nothing here posts, publishes or spends money.
begin;

alter table public.design_media add column if not exists feed_hidden_at timestamptz;

-- The data a project keeps: at most 1.5 MB, at most 40 clips, scenes, sounds or posts, and every file it names must be
-- an active file in Design Studio storage.
create or replace function public.st_check_data(kind_ text, data_ jsonb) returns void language plpgsql stable security definer set search_path='' as $$
declare p text; k text;
begin
 if data_ is null or jsonb_typeof(data_)<>'object' then raise exception 'The project data is not valid.'; end if;
 if pg_column_size(data_) > 1500000 then raise exception 'This project is too large to save.'; end if;
 if kind_='house' and char_length(coalesce(data_->>'code','')) > 400000 then raise exception 'The animation code is too long (400,000 characters at most).'; end if;
 if kind_='blog' and char_length(coalesce(data_->>'body','')) > 50000 then raise exception 'An article has up to 50,000 characters.'; end if;
 foreach k in array array['scenes','clips','tracks','texts','characters','posts'] loop
   if data_ ? k and jsonb_typeof(data_->k) <> 'array' then raise exception 'The project data is not valid.'; end if;
   if jsonb_array_length(case when jsonb_typeof(data_->k)='array' then data_->k else '[]'::jsonb end) > 40 then
     raise exception 'A project has up to 40 scenes, clips, sounds or posts.'; end if;
 end loop;
 if jsonb_array_length(case when jsonb_typeof(data_->'cues')='array' then data_->'cues' else '[]'::jsonb end) > 400 then
   raise exception 'A video has up to 400 captions.'; end if;
 for p in
   select x from (
     select s->>'image' x from jsonb_array_elements(case when jsonb_typeof(data_->'scenes')='array' then data_->'scenes' else '[]'::jsonb end) s
     union all select s->>'audio' from jsonb_array_elements(case when jsonb_typeof(data_->'scenes')='array' then data_->'scenes' else '[]'::jsonb end) s
     union all select data_->>'music' union all select data_->>'photo' union all select data_->>'result' union all select data_->>'cover'
     union all select c->>'path' from jsonb_array_elements(case when jsonb_typeof(data_->'clips')='array' then data_->'clips' else '[]'::jsonb end) c
     union all select t->>'path' from jsonb_array_elements(case when jsonb_typeof(data_->'tracks')='array' then data_->'tracks' else '[]'::jsonb end) t
     union all select q->>'image' from jsonb_array_elements(case when jsonb_typeof(data_->'posts')='array' then data_->'posts' else '[]'::jsonb end) q
   ) t where coalesce(x,'') <> ''
 loop
   if not exists (select 1 from public.design_media m where m.path=p and m.status='active') then
     raise exception 'A file in this project is not in Design Studio storage.'; end if;
 end loop;
end $$;

-- AI Create: the team's AI pictures and AI voices, newest first, and what is left of today's free allowance.
-- The daily limits are the ones design-ai enforces (it stays the only place that makes AI pictures and voices).
create or replace function public.studio_ai_feed() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare day timestamptz := date_trunc('day', now() at time zone 'utc') at time zone 'utc';
begin
 if not public.ds_can('view') then raise exception 'You cannot open Creative House.' using errcode='42501'; end if;
 return jsonb_build_object(
   'items', (select coalesce(jsonb_agg(jsonb_build_object('path',m.path,'kind',case when m.kind='ai' then 'picture' else 'voice' end,
        'note',m.note,'by',public.ds_name(m.uploaded_by),'mine',m.uploaded_by=auth.uid(),'created_at',m.created_at) order by m.created_at desc),'[]'::jsonb)
      from (select * from public.design_media m where m.status='active' and m.feed_hidden_at is null
              and (m.kind='ai' or (m.kind='audio' and coalesce(m.note,'') like 'AI voice (%'))
            order by m.created_at desc limit 120) m),
   'can_use', public.ds_can('use'), 'owner', public.is_admin(),
   'blog', public.blog_can('write'), 'social', public.is_admin() or public.has_permission('content.manage'),
   'engines', jsonb_build_object(
     'text', exists(select 1 from public.integrations i where i.provider in ('gemini','anthropic','openai') and i.secret_id is not null),
     'cloudflare', exists(select 1 from public.integrations i where i.provider='cloudflare_ai' and i.secret_id is not null and i.account_ref is not null),
     'image_cap', least(coalesce((select s.image_daily_cap from public.design_settings s where s.id=1),0),160),
     'images_today', (select count(*) from public.ai_usage u where u.kind='design_image' and u.created_at >= day),
     'voice_letters', 3000,
     'voice_used', (select coalesce(sum(u.input_tokens),0) from public.ai_usage u where u.kind='design_voice' and u.created_at >= day),
     'caption_seconds', 1800,
     'captions_used', (select coalesce(sum(u.input_tokens),0) from public.ai_usage u where u.kind='design_captions' and u.created_at >= day)));
end $$;

-- Take an AI picture or voice out of the feed, or put it back. The file stays, because designs and videos may use it.
create or replace function public.studio_ai_hide(path_ text, hidden_ boolean) returns text language plpgsql security definer set search_path='' as $$
declare m public.design_media%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot change the AI feed.' using errcode='42501'; end if;
 select * into m from public.design_media where path=path_ for update;
 if not found or not (m.kind='ai' or (m.kind='audio' and coalesce(m.note,'') like 'AI voice (%')) then raise exception 'That is not in the AI feed.'; end if;
 if m.uploaded_by is distinct from auth.uid() and not public.ds_can('templates') then
   raise exception 'Only the person who made it or a template manager can take it out of the feed.' using errcode='42501'; end if;
 update public.design_media set feed_hidden_at = case when hidden_ then now() else null end where path=path_;
 return path_;
end $$;

revoke all on function public.st_check_data(text,jsonb), public.studio_ai_feed(), public.studio_ai_hide(text,boolean) from public, anon;
revoke all on function public.st_check_data(text,jsonb) from authenticated;
grant execute on function public.studio_ai_feed(), public.studio_ai_hide(text,boolean) to authenticated;

commit;
