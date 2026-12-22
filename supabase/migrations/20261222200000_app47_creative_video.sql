-- Creative House round 3, part of App 47 (AI Studio): the video editor, the drama studio and the whiteboard.
-- It builds on migration 20261222170000 (studio projects) and changes only what round 3 needs:
--   * A new kind of project, "video" (the CapCut-style editor). Like house, drama and whiteboard videos, a finished
--     video is sent for approval before it goes to clients.
--   * The files a project names are checked in more places: the sound tracks of a video (music, voice-over, AI voice).
--   * AI voice and automatic captions are counted in ai_usage, so design-ai can keep them inside Cloudflare's free
--     daily allowance (team limits: 3,000 letters of AI voice and 30 minutes of captions a day).
-- Additive: no table is dropped and no data changes. Nothing here posts, publishes or spends money.
begin;

alter table public.ai_usage drop constraint if exists ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check check (kind in ('build','chat','design_text','design_image','design_voice','design_captions'));

alter table public.studio_projects drop constraint if exists studio_projects_kind_check;
alter table public.studio_projects add constraint studio_projects_kind_check check (kind in ('house','drama','whiteboard','blog','campaign','photo','voice','video'));
alter table public.studio_projects drop constraint if exists studio_projects_check;
alter table public.studio_projects add constraint studio_projects_check check (kind in ('house','drama','whiteboard','video') or status = 'draft');

-- The data a project keeps: at most 1.5 MB, at most 40 clips, scenes or sounds, and every file it names must be an
-- active file in Design Studio storage.
create or replace function public.st_check_data(kind_ text, data_ jsonb) returns void language plpgsql stable security definer set search_path='' as $$
declare p text; k text;
begin
 if data_ is null or jsonb_typeof(data_)<>'object' then raise exception 'The project data is not valid.'; end if;
 if pg_column_size(data_) > 1500000 then raise exception 'This project is too large to save.'; end if;
 if kind_='house' and char_length(coalesce(data_->>'code','')) > 400000 then raise exception 'The animation code is too long (400,000 characters at most).'; end if;
 foreach k in array array['scenes','clips','tracks','texts','characters'] loop
   if data_ ? k and jsonb_typeof(data_->k) <> 'array' then raise exception 'The project data is not valid.'; end if;
   if jsonb_array_length(case when jsonb_typeof(data_->k)='array' then data_->k else '[]'::jsonb end) > 40 then
     raise exception 'A project has up to 40 scenes, clips or sounds.'; end if;
 end loop;
 if jsonb_array_length(case when jsonb_typeof(data_->'cues')='array' then data_->'cues' else '[]'::jsonb end) > 400 then
   raise exception 'A video has up to 400 captions.'; end if;
 for p in
   select x from (
     select s->>'image' x from jsonb_array_elements(case when jsonb_typeof(data_->'scenes')='array' then data_->'scenes' else '[]'::jsonb end) s
     union all select s->>'audio' from jsonb_array_elements(case when jsonb_typeof(data_->'scenes')='array' then data_->'scenes' else '[]'::jsonb end) s
     union all select data_->>'music' union all select data_->>'photo' union all select data_->>'result'
     union all select c->>'path' from jsonb_array_elements(case when jsonb_typeof(data_->'clips')='array' then data_->'clips' else '[]'::jsonb end) c
     union all select t->>'path' from jsonb_array_elements(case when jsonb_typeof(data_->'tracks')='array' then data_->'tracks' else '[]'::jsonb end) t
   ) t where coalesce(x,'') <> ''
 loop
   if not exists (select 1 from public.design_media m where m.path=p and m.status='active') then
     raise exception 'A file in this project is not in Design Studio storage.'; end if;
 end loop;
end $$;

create or replace function public.studio_save(id_ bigint, kind_ text, title_ text, brand_ text, project_id_ bigint, data_ jsonb, base_version_ integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype; me uuid := auth.uid(); new_id bigint; v integer;
begin
 if not public.ds_can('use') then raise exception 'You cannot make Creative House projects.' using errcode='42501'; end if;
 if kind_ not in ('house','drama','whiteboard','blog','campaign','photo','voice','video') then raise exception 'Unknown kind of project.'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 1 and 120 then raise exception 'Give the project a name (up to 120 characters).'; end if;
 if coalesce(brand_,'lytmoz') not in ('lytmoz','mozlyt','real_estate','client','other') then raise exception 'Choose who the project is for.'; end if;
 if project_id_ is not null and not exists (select 1 from public.projects where id=project_id_) then raise exception 'That client project does not exist.'; end if;
 perform public.st_check_data(kind_, data_);
 if id_ is null then
   insert into public.studio_projects(kind,title,brand,project_id,data) values (kind_,btrim(title_),coalesce(brand_,'lytmoz'),project_id_,data_)
   returning id into new_id;
   return jsonb_build_object('id',new_id,'version',1);
 end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found then raise exception 'That project does not exist.'; end if;
 if s.binned_at is not null then raise exception 'This project is in the bin. Restore it first.'; end if;
 if not (public.ds_can('templates') or s.created_by=me) then
   raise exception 'Only the person who made this project or a template manager can change it.' using errcode='42501'; end if;
 if s.kind <> kind_ then raise exception 'A project keeps its kind.'; end if;
 if base_version_ is distinct from s.version then raise exception 'Someone saved a newer version of this project. Open it again to see their changes.'; end if;
 v := s.version + 1;
 update public.studio_projects set title=btrim(title_), brand=coalesce(brand_,'lytmoz'), project_id=project_id_, data=data_, version=v,
   updated_by=me, updated_at=now() where id=id_;
 return jsonb_build_object('id',id_,'version',v);
end $$;

-- A new finished video (and its cover) for a video project. A new video sends it back to draft.
create or replace function public.studio_set_video(id_ bigint, video_path_ text, cover_path_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot change Creative House projects.' using errcode='42501'; end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found or s.binned_at is not null then raise exception 'That project does not exist.'; end if;
 if s.kind not in ('house','drama','whiteboard','video') then raise exception 'Only video projects keep a video.'; end if;
 if not (public.ds_can('templates') or s.created_by=auth.uid()) then raise exception 'Only the person who made this project can change its video.' using errcode='42501'; end if;
 perform public.ds_check_media(video_path_, 'video');
 perform public.ds_check_media(cover_path_, 'thumb');
 if video_path_ is null then raise exception 'The video is missing. Try again.'; end if;
 update public.studio_projects set video_path=video_path_, cover_path=coalesce(cover_path_,cover_path),
   status=case when status in ('submitted','approved','changes') then 'draft' else status end,
   review_note=null, reviewed_by=null, reviewed_at=null, updated_by=auth.uid(), updated_at=now() where id=id_;
 return id_;
end $$;

create or replace function public.studio_submit(id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot send videos for approval.' using errcode='42501'; end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found or s.binned_at is not null then raise exception 'That project does not exist.'; end if;
 if s.kind not in ('house','drama','whiteboard','video') then raise exception 'Only videos are sent for approval here.'; end if;
 if s.created_by is distinct from auth.uid() and not public.ds_can('templates') then raise exception 'Only the person who made it can send it for approval.' using errcode='42501'; end if;
 if s.video_path is null then raise exception 'Make the video first.'; end if;
 if s.status not in ('draft','changes') then raise exception 'This video is already waiting for approval or approved.'; end if;
 update public.studio_projects set status='submitted', review_note=null, reviewed_by=null, reviewed_at=null, updated_at=now() where id=id_;
 return id_;
end $$;

revoke all on function public.st_check_data(text,jsonb), public.studio_save(bigint,text,text,text,bigint,jsonb,integer),
 public.studio_set_video(bigint,text,text), public.studio_submit(bigint) from public, anon;
grant execute on function public.studio_save(bigint,text,text,text,bigint,jsonb,integer), public.studio_set_video(bigint,text,text), public.studio_submit(bigint) to authenticated;
revoke all on function public.st_check_data(text,jsonb) from authenticated;

commit;
