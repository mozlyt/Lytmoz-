-- Creative House, part of App 47 (AI Studio). It builds on Design Studio (migration 20261222160000) and uses the same
-- permissions (design.use, design.templates, design.approve), the same private hq-design bucket and the same upload
-- steps. HQ keeps its 79 apps.
--
-- What it adds
--   * Studio projects: house videos, dramas, whiteboard explainers, blog drafts, campaign plans, edited photos and
--     voice recordings. Each keeps its own data (scenes, script, pasted animation code…) and, for videos, the
--     finished video and its cover picture.
--   * Videos and voice in storage: hq-design may now also hold MP4/WebM videos and voice recordings, up to 50 MB.
--   * Approval: a finished video is sent for approval and an approver (design.approve, or the owner) approves it or
--     asks for changes. Nobody approves their own video except the owner. A new video sends it back to draft.
--   * Bin: a binned project can be restored. Files are never deleted from storage here.
-- Additive: one new table and checked functions. Two existing things widen: design_media accepts video and audio, and
-- design_media_start / design_media_done accept them (with the same checks as before for pictures).
-- Nothing here posts to a social network, publishes a blog article or spends money.
begin;

-- ---------------------------------------------------------------------------------------------------------------
-- Videos and voice in the hq-design bucket
-- ---------------------------------------------------------------------------------------------------------------
update storage.buckets set file_size_limit = 52428800,
  allowed_mime_types = array['image/png','image/jpeg','image/webp','application/pdf','video/mp4','video/webm','audio/webm','audio/mp4','audio/mpeg','audio/ogg']
 where id = 'hq-design';

alter table public.design_media drop constraint if exists design_media_path_check;
alter table public.design_media add constraint design_media_path_check check (path ~ '^m/[0-9a-f-]{36}\.(png|jpg|webp|pdf|mp4|webm|m4a|mp3|ogg)$');
alter table public.design_media drop constraint if exists design_media_kind_check;
alter table public.design_media add constraint design_media_kind_check check (kind in ('photo','logo','ai','cutout','thumb','export','video','audio'));
alter table public.design_media drop constraint if exists design_media_mime_check;
alter table public.design_media add constraint design_media_mime_check check (mime in ('image/png','image/jpeg','image/webp','application/pdf','video/mp4','video/webm','audio/webm','audio/mp4','audio/mpeg','audio/ogg'));
alter table public.design_media drop constraint if exists design_media_bytes_check;
alter table public.design_media add constraint design_media_bytes_check check (bytes between 1 and 52428800);

create or replace function public.design_media_start(kind_ text, mime_ text, bytes_ integer) returns text language plpgsql security definer set search_path='' as $$
declare p text; ext text; lim integer;
begin
 if not public.ds_can('use') then raise exception 'You cannot add files to Design Studio.' using errcode='42501'; end if;
 if kind_ not in ('photo','logo','cutout','thumb','export','video','audio') then raise exception 'Unknown kind of file.'; end if;
 if kind_='logo' and not public.ds_can('templates') then raise exception 'Only template managers can add brand logos.' using errcode='42501'; end if;
 if kind_='video' then
   ext := case mime_ when 'video/mp4' then 'mp4' when 'video/webm' then 'webm' end;
   if ext is null then raise exception 'Use an MP4 or WebM video.'; end if;
 elsif kind_='audio' then
   ext := case mime_ when 'audio/webm' then 'webm' when 'audio/mp4' then 'm4a' when 'audio/mpeg' then 'mp3' when 'audio/ogg' then 'ogg' end;
   if ext is null then raise exception 'Use a WebM, M4A, MP3 or OGG recording.'; end if;
 else
   ext := case mime_ when 'image/png' then 'png' when 'image/jpeg' then 'jpg' when 'image/webp' then 'webp' when 'application/pdf' then 'pdf' end;
   if ext is null or (mime_='application/pdf' and kind_<>'export') then raise exception 'Use a PNG, JPG or WebP picture.'; end if;
 end if;
 lim := case when kind_ in ('video','audio') then 52428800 else 15728640 end;
 if bytes_ is null or bytes_ < 1 or bytes_ > lim then
   raise exception 'The file must be smaller than % MB.', lim / 1048576; end if;
 if (select count(*) from public.design_media where uploaded_by=auth.uid() and created_at > now()-interval '1 hour') >= 120 then
   raise exception 'Too many uploads in an hour. Wait a little.'; end if;
 p := 'm/' || gen_random_uuid()::text || '.' || ext;
 insert into public.design_media(path,kind,mime,bytes) values (p,kind_,mime_,bytes_);
 return p;
end $$;

create or replace function public.design_media_done(path_ text) returns text language plpgsql security definer set search_path='' as $$
declare m public.design_media%rowtype; osize bigint;
begin
 select * into m from public.design_media where path=path_ for update;
 if not found or m.uploaded_by is distinct from auth.uid() then raise exception 'That upload is not yours.' using errcode='42501'; end if;
 if m.status='active' then return path_; end if;
 select (o.metadata->>'size')::bigint into osize from storage.objects o where o.bucket_id='hq-design' and o.name=path_;
 if osize is null then raise exception 'The file did not arrive. Try again.'; end if;
 if osize > (case when m.kind in ('video','audio') then 52428800 else 15728640 end) then raise exception 'The file is too large.'; end if;
 update public.design_media set status='active', bytes=osize::integer where id=m.id;
 return path_;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Studio projects
-- ---------------------------------------------------------------------------------------------------------------
create table public.studio_projects(
 id bigint generated always as identity primary key,
 kind text not null check (kind in ('house','drama','whiteboard','blog','campaign','photo','voice')),
 title text not null check (char_length(btrim(title)) between 1 and 120),
 brand text not null default 'lytmoz' check (brand in ('lytmoz','mozlyt','real_estate','client','other')),
 project_id bigint references public.projects(id) on delete set null,
 data jsonb not null default '{}'::jsonb check (jsonb_typeof(data)='object'),
 status text not null default 'draft' check (status in ('draft','submitted','approved','changes')),
 review_note text check (review_note is null or char_length(review_note) <= 600),
 reviewed_by uuid references public.profiles(id) on delete set null,
 reviewed_at timestamptz,
 video_path text references public.design_media(path) on delete set null,
 cover_path text references public.design_media(path) on delete set null,
 version integer not null default 1,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 binned_at timestamptz,
 binned_by uuid references public.profiles(id) on delete set null,
 check (kind in ('house','drama','whiteboard') or status = 'draft')
);
create index studio_projects_list_idx on public.studio_projects(updated_at desc) where binned_at is null;
create index studio_projects_status_idx on public.studio_projects(status) where binned_at is null;
alter table public.studio_projects enable row level security;
revoke all on public.studio_projects from public, anon, authenticated;

-- The data a project keeps: at most 1.5 MB, and every file it names must be an active file in Design Studio storage.
create or replace function public.st_check_data(kind_ text, data_ jsonb) returns void language plpgsql stable security definer set search_path='' as $$
declare p text;
begin
 if data_ is null or jsonb_typeof(data_)<>'object' then raise exception 'The project data is not valid.'; end if;
 if pg_column_size(data_) > 1500000 then raise exception 'This project is too large to save.'; end if;
 if kind_='house' and char_length(coalesce(data_->>'code','')) > 400000 then raise exception 'The animation code is too long (400,000 characters at most).'; end if;
 if jsonb_typeof(coalesce(data_->'scenes','[]'::jsonb))<>'array' or jsonb_array_length(coalesce(data_->'scenes','[]'::jsonb)) > 40 then
   raise exception 'A project has up to 40 scenes.'; end if;
 for p in
   select x from (
     select s->>'image' x from jsonb_array_elements(coalesce(data_->'scenes','[]'::jsonb)) s
     union all select s->>'audio' from jsonb_array_elements(coalesce(data_->'scenes','[]'::jsonb)) s
     union all select data_->>'music' union all select data_->>'photo' union all select data_->>'result'
     union all select c->>'path' from jsonb_array_elements(case when jsonb_typeof(data_->'clips')='array' then data_->'clips' else '[]'::jsonb end) c
   ) t where coalesce(x,'') <> ''
 loop
   if not exists (select 1 from public.design_media m where m.path=p and m.status='active') then
     raise exception 'A file in this project is not in Design Studio storage.'; end if;
 end loop;
end $$;

create or replace function public.st_row(s public.studio_projects, full_ boolean) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',s.id,'kind',s.kind,'title',s.title,'brand',s.brand,'project_id',s.project_id,'status',s.status,
   'review_note',s.review_note,'reviewed_by',public.ds_name(s.reviewed_by),'reviewed_at',s.reviewed_at,'video_path',s.video_path,
   'cover_path',s.cover_path,'version',s.version,'mine',s.created_by=auth.uid(),'by',public.ds_name(s.created_by),'updated_at',s.updated_at,
   'binned_at',s.binned_at,
   'can_edit', s.binned_at is null and (public.ds_can('templates') or (public.ds_can('use') and s.created_by=auth.uid())))
  || case when full_ then jsonb_build_object('data',s.data) else '{}'::jsonb end
$$;

create or replace function public.studio_list() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.ds_can('view') then raise exception 'You cannot open Creative House.' using errcode='42501'; end if;
 return jsonb_build_object(
   'projects', (select coalesce(jsonb_agg(public.st_row(s,false) order by s.updated_at desc),'[]'::jsonb)
      from (select * from public.studio_projects order by updated_at desc limit 400) s),
   'can_use', public.ds_can('use'), 'can_approve', public.ds_can('approve'), 'owner', public.is_admin(),
   'blog', public.blog_can('write'),
   'social', public.is_admin() or public.has_permission('content.manage'),
   'prototypes', public.is_admin());
end $$;

create or replace function public.studio_get(id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare s public.studio_projects%rowtype;
begin
 if not public.ds_can('view') then raise exception 'You cannot open Creative House.' using errcode='42501'; end if;
 select * into s from public.studio_projects where id=id_;
 if not found then raise exception 'That project does not exist.'; end if;
 return public.st_row(s,true);
end $$;

create or replace function public.studio_save(id_ bigint, kind_ text, title_ text, brand_ text, project_id_ bigint, data_ jsonb, base_version_ integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype; me uuid := auth.uid(); new_id bigint; v integer;
begin
 if not public.ds_can('use') then raise exception 'You cannot make Creative House projects.' using errcode='42501'; end if;
 if kind_ not in ('house','drama','whiteboard','blog','campaign','photo','voice') then raise exception 'Unknown kind of project.'; end if;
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

-- A new finished video (and its cover) for a house, drama or whiteboard project. A new video sends it back to draft.
create or replace function public.studio_set_video(id_ bigint, video_path_ text, cover_path_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot change Creative House projects.' using errcode='42501'; end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found or s.binned_at is not null then raise exception 'That project does not exist.'; end if;
 if s.kind not in ('house','drama','whiteboard') then raise exception 'Only video projects keep a video.'; end if;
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
 if s.kind not in ('house','drama','whiteboard') then raise exception 'Only videos are sent for approval here.'; end if;
 if s.created_by is distinct from auth.uid() and not public.ds_can('templates') then raise exception 'Only the person who made it can send it for approval.' using errcode='42501'; end if;
 if s.video_path is null then raise exception 'Make the video first.'; end if;
 if s.status not in ('draft','changes') then raise exception 'This video is already waiting for approval or approved.'; end if;
 update public.studio_projects set status='submitted', review_note=null, reviewed_by=null, reviewed_at=null, updated_at=now() where id=id_;
 return id_;
end $$;

create or replace function public.studio_review(id_ bigint, decision_ text, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype; n text := nullif(btrim(coalesce(note_,'')),'');
begin
 if not public.ds_can('approve') then raise exception 'You cannot approve videos.' using errcode='42501'; end if;
 if decision_ not in ('approved','changes') then raise exception 'Approve the video or ask for changes.'; end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found or s.binned_at is not null then raise exception 'That project does not exist.'; end if;
 if s.status<>'submitted' then raise exception 'This video is not waiting for approval.'; end if;
 if s.created_by=auth.uid() and not public.is_admin() then raise exception 'Someone else must approve your own video.' using errcode='42501'; end if;
 if decision_='changes' and (n is null or char_length(n) < 3) then raise exception 'Say what should change.'; end if;
 if n is not null and char_length(n) > 600 then raise exception 'Keep the note under 600 characters.'; end if;
 update public.studio_projects set status=decision_, review_note=n, reviewed_by=auth.uid(), reviewed_at=now(), updated_at=now() where id=id_;
 perform public.gov_log('studio.'||decision_,'allowed','info',s.created_by,jsonb_build_object('app_no',47,'studio_project_id',id_,'kind',s.kind),null,null,n);
 return id_;
end $$;

create or replace function public.studio_bin(id_ bigint, binned_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare s public.studio_projects%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot change Creative House projects.' using errcode='42501'; end if;
 select * into s from public.studio_projects where id=id_ for update;
 if not found then raise exception 'That project does not exist.'; end if;
 if not (public.ds_can('templates') or s.created_by=auth.uid()) then
   raise exception 'Only the person who made it or a template manager can bin it.' using errcode='42501'; end if;
 update public.studio_projects set binned_at=case when binned_ then now() end, binned_by=case when binned_ then auth.uid() end, updated_at=now() where id=id_;
 return id_;
end $$;

revoke all on function public.st_check_data(text,jsonb), public.st_row(public.studio_projects,boolean), public.studio_list(), public.studio_get(bigint),
 public.studio_save(bigint,text,text,text,bigint,jsonb,integer), public.studio_set_video(bigint,text,text), public.studio_submit(bigint),
 public.studio_review(bigint,text,text), public.studio_bin(bigint,boolean) from public, anon;
grant execute on function public.studio_list(), public.studio_get(bigint), public.studio_save(bigint,text,text,text,bigint,jsonb,integer),
 public.studio_set_video(bigint,text,text), public.studio_submit(bigint), public.studio_review(bigint,text,text), public.studio_bin(bigint,boolean)
 to authenticated;
revoke all on function public.st_check_data(text,jsonb), public.st_row(public.studio_projects,boolean) from authenticated;

commit;
