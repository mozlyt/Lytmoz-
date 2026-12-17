-- App 56 — Learning & Skills. Additive release candidate; no production writes.
begin;
insert into public.org_permissions(key,description,app_no) values
 ('learning.view','View team learning records and programmes', 56),
 ('learning.manage','Publish programmes, assign training and verify completions', 56)
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no;

create table public.learning_courses (
 id bigint generated always as identity primary key,
 title text not null check(char_length(trim(title)) between 2 and 160),
 category text check(category is null or char_length(category)<=80),
 description text check(description is null or char_length(description)<=3000),
 delivery text not null default 'self_paced' check(delivery in ('self_paced','in_person','live_online','blended')),
 duration_hours numeric(8,2) check(duration_hours is null or duration_hours between 0.25 and 10000),
 validity_months smallint check(validity_months is null or validity_months between 1 and 120),
 mandatory boolean not null default false,
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index learning_courses_active_idx on public.learning_courses(active,title);

create table public.learning_enrollments (
 id bigint generated always as identity primary key,
 course_id bigint not null references public.learning_courses(id) on delete restrict,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 assigned_by uuid references public.profiles(id) on delete set null default auth.uid(),
 assigned_at timestamptz not null default now(),
 due_on date,
 status text not null default 'assigned' check(status in ('assigned','in_progress','completed','waived')),
 progress_percent smallint not null default 0 check(progress_percent between 0 and 100),
 learner_note text check(learner_note is null or char_length(learner_note)<=1000),
 review_note text check(review_note is null or char_length(review_note)<=1000),
 completed_at timestamptz,
 verified_by uuid references public.profiles(id) on delete set null,
 certificate_reference text check(certificate_reference is null or char_length(certificate_reference)<=160),
 certificate_issued_at timestamptz,
 updated_at timestamptz not null default now(),
 unique(course_id,profile_id),
 constraint learning_certificate_requires_completion check(certificate_reference is null or status='completed')
);
create index learning_enrollments_person_idx on public.learning_enrollments(profile_id,status,due_on);
create index learning_enrollments_course_idx on public.learning_enrollments(course_id,status);

create table public.learning_events (
 id bigint generated always as identity primary key,
 enrollment_id bigint references public.learning_enrollments(id) on delete set null,
 course_id bigint references public.learning_courses(id) on delete set null,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('course_created','course_updated','assigned','progress_updated','completion_verified','completion_waived','certificate_updated')),
 details jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index learning_events_person_idx on public.learning_events(profile_id,at desc);
create or replace function public.learning_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Learning history is append-only.'; end $$;
create trigger learning_events_no_edit before update or delete on public.learning_events for each row execute function public.learning_events_no_edit();

alter table public.learning_courses enable row level security;
alter table public.learning_enrollments enable row level security;
alter table public.learning_events enable row level security;
revoke all on public.learning_courses,public.learning_enrollments,public.learning_events from public,anon,authenticated;
revoke all on sequence public.learning_courses_id_seq,public.learning_enrollments_id_seq,public.learning_events_id_seq from public,anon,authenticated;

create or replace function public.learning_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); team_view boolean:=public.is_admin() or public.has_permission('learning.view') or public.has_permission('learning.manage');
begin
 if me is null or not public.is_staff() then -- owner and active staff (release audit B1)
  raise exception 'Active staff access is required.' using errcode='42501';
 end if;
 return jsonb_build_object(
  'me',me,'can_manage',public.is_admin() or public.has_permission('learning.manage'),'can_view_team',team_view,
  'courses',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title',c.title,'category',c.category,'description',c.description,'delivery',c.delivery,'duration_hours',c.duration_hours,'validity_months',c.validity_months,'mandatory',c.mandatory,'active',c.active) order by c.title),'[]'::jsonb) from public.learning_courses c where c.active or public.is_admin() or public.has_permission('learning.manage')),
  'people',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.staff s join public.profiles p on p.id=s.profile_id where s.status='active' and (public.is_admin() or public.has_permission('learning.manage') or s.profile_id=me)),
  'enrollments',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'course_id',e.course_id,'course_title',c.title,'profile_id',e.profile_id,'person_name',coalesce(nullif(p.name,''),p.email),'due_on',e.due_on,'status',e.status,'progress_percent',e.progress_percent,'learner_note',case when e.profile_id=me then e.learner_note else null end,'review_note',case when public.is_admin() or public.has_permission('learning.manage') then e.review_note else null end,'completed_at',e.completed_at,'certificate_reference',e.certificate_reference,'certificate_issued_at',e.certificate_issued_at) order by e.due_on nulls last,e.assigned_at desc),'[]'::jsonb) from public.learning_enrollments e join public.learning_courses c on c.id=e.course_id join public.profiles p on p.id=e.profile_id where e.profile_id=me or team_view)
 );
end $$;

create or replace function public.learning_course_save(course_id_ bigint,title_ text,category_ text,description_ text,delivery_ text,duration_hours_ numeric,validity_months_ smallint,mandatory_ boolean,active_ boolean)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_title text;
begin
 if not (public.is_admin() or public.has_permission('learning.manage')) then raise exception 'You cannot manage learning programmes.' using errcode='42501'; end if;
 if char_length(trim(coalesce(title_,''))) not between 2 and 160 or char_length(coalesce(category_,''))>80 or char_length(coalesce(description_,''))>3000 then raise exception 'Check the programme title, category and description.'; end if;
 if delivery_ not in ('self_paced','in_person','live_online','blended') or (duration_hours_ is not null and duration_hours_ not between 0.25 and 10000) or (validity_months_ is not null and validity_months_ not between 1 and 120) then raise exception 'Check delivery, duration and certificate validity.'; end if;
 if course_id_ is null then
  insert into public.learning_courses(title,category,description,delivery,duration_hours,validity_months,mandatory,active) values(trim(title_),nullif(trim(category_),''),nullif(trim(description_),''),delivery_,duration_hours_,validity_months_,mandatory_,active_) returning id into out_id;
  insert into public.learning_events(course_id,profile_id,kind,details) values(out_id,auth.uid(),'course_created',jsonb_build_object('title',trim(title_)));
 else
  update public.learning_courses set title=trim(title_),category=nullif(trim(category_),''),description=nullif(trim(description_),''),delivery=delivery_,duration_hours=duration_hours_,validity_months=validity_months_,mandatory=mandatory_,active=active_,updated_by=auth.uid(),updated_at=now() where id=course_id_ returning id into out_id;
  if out_id is null then raise exception 'Learning programme not found.'; end if;
  insert into public.learning_events(course_id,profile_id,kind,details) values(out_id,auth.uid(),'course_updated',jsonb_build_object('title',trim(title_)));
 end if;
 return out_id;
end $$;

create or replace function public.learning_enrollment_assign(course_id_ bigint,person_ uuid,due_on_ date,note_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('learning.manage')) then raise exception 'You cannot assign learning.' using errcode='42501'; end if;
 if not exists(select 1 from public.learning_courses where id=course_id_ and active) then raise exception 'Choose an active programme.'; end if;
 if not exists(select 1 from public.staff where profile_id=person_ and status='active') then raise exception 'Choose an active staff member.'; end if;
 if char_length(coalesce(note_,''))>1000 then raise exception 'Keep the assignment note under 1,000 characters.'; end if;
 insert into public.learning_enrollments(course_id,profile_id,assigned_by,due_on,learner_note) values(course_id_,person_,auth.uid(),due_on_,nullif(trim(note_),'')) on conflict(course_id,profile_id) do update set due_on=excluded.due_on,assigned_by=auth.uid(),assigned_at=now(),updated_at=now() returning id into out_id;
 insert into public.learning_events(enrollment_id,course_id,profile_id,kind,details) values(out_id,course_id_,person_,'assigned',jsonb_build_object('due_on',due_on_));
 return out_id;
end $$;

create or replace function public.learning_progress_update(enrollment_id_ bigint,progress_percent_ smallint,note_ text)
returns void language plpgsql security definer set search_path='' as $$
declare rec public.learning_enrollments;
begin
 if progress_percent_ not between 0 and 100 or char_length(coalesce(note_,''))>1000 then raise exception 'Progress must be 0–100 and notes under 1,000 characters.'; end if;
 select * into rec from public.learning_enrollments where id=enrollment_id_ for update;
 if not found or rec.profile_id<>auth.uid() then raise exception 'This learning record is not yours.' using errcode='42501'; end if;
 if rec.status in ('completed','waived') then raise exception 'A verified or waived record cannot be changed by the learner.'; end if;
 update public.learning_enrollments set progress_percent=progress_percent_,status=case when progress_percent_>0 then 'in_progress' else 'assigned' end,learner_note=nullif(trim(note_),''),updated_at=now() where id=enrollment_id_;
 insert into public.learning_events(enrollment_id,course_id,profile_id,kind,details) values(rec.id,rec.course_id,rec.profile_id,'progress_updated',jsonb_build_object('progress_percent',progress_percent_));
end $$;

create or replace function public.learning_record_review(enrollment_id_ bigint,status_ text,certificate_reference_ text,note_ text)
returns void language plpgsql security definer set search_path='' as $$
declare rec public.learning_enrollments; cert text:=nullif(trim(certificate_reference_), '');
begin
 if not (public.is_admin() or public.has_permission('learning.manage')) then raise exception 'You cannot verify learning records.' using errcode='42501'; end if;
 if status_ not in ('completed','waived','assigned','in_progress') or char_length(coalesce(certificate_reference_,''))>160 or char_length(coalesce(note_,''))>1000 then raise exception 'Check the status, certificate reference and review note.'; end if;
 if cert is not null and status_<>'completed' then raise exception 'A certificate can only be issued for a completed programme.'; end if;
 select * into rec from public.learning_enrollments where id=enrollment_id_ for update;
 if not found then raise exception 'Learning record not found.'; end if;
 update public.learning_enrollments set status=status_,progress_percent=case when status_='completed' then 100 else progress_percent end,completed_at=case when status_='completed' then coalesce(completed_at,now()) else null end,verified_by=case when status_ in ('completed','waived') then auth.uid() else null end,certificate_reference=case when status_='completed' then cert else null end,certificate_issued_at=case when status_='completed' and cert is not null then now() else null end,review_note=nullif(trim(note_),''),updated_at=now() where id=enrollment_id_;
 insert into public.learning_events(enrollment_id,course_id,profile_id,kind,details) values(rec.id,rec.course_id,rec.profile_id,case when status_='completed' then case when cert is null then 'completion_verified' else 'certificate_updated' end when status_='waived' then 'completion_waived' else 'progress_updated' end,jsonb_build_object('status',status_,'certificate_issued',cert is not null));
end $$;

revoke all on function public.learning_events_no_edit(),public.learning_context(),public.learning_course_save(bigint,text,text,text,text,numeric,smallint,boolean,boolean),public.learning_enrollment_assign(bigint,uuid,date,text),public.learning_progress_update(bigint,smallint,text),public.learning_record_review(bigint,text,text,text) from public,anon;
grant execute on function public.learning_context(),public.learning_course_save(bigint,text,text,text,text,numeric,smallint,boolean,boolean),public.learning_enrollment_assign(bigint,uuid,date,text),public.learning_progress_update(bigint,smallint,text),public.learning_record_review(bigint,text,text,text) to authenticated;
revoke all on function public.learning_events_no_edit() from public,anon,authenticated;
commit;
