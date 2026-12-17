-- App 62 — Surveys & Feedback. Internal survey builder and staff-recorded responses only.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 62, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('surveys.view','View survey definitions',62,'normal'),
 ('surveys.respond','Record responses to active surveys',62,'normal'),
 ('surveys.manage','Manage surveys and view response details',62,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_surveys (
 id bigint generated always as identity primary key,
 title text not null check(char_length(trim(title)) between 2 and 160),
 description text not null default '' check(char_length(description)<=1200),
 questions jsonb not null check(jsonb_typeof(questions)='array' and jsonb_array_length(questions) between 1 and 20),
 status text not null default 'draft' check(status in ('draft','active','closed','archived')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index hq_surveys_status_idx on public.hq_surveys(status,created_at desc);
create table public.hq_survey_responses (
 id bigint generated always as identity primary key,
 survey_id bigint not null references public.hq_surveys(id) on delete restrict,
 respondent_name text check(respondent_name is null or char_length(respondent_name)<=140),
 email text check(email is null or (char_length(email)<=254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 answers jsonb not null default '{}'::jsonb check(jsonb_typeof(answers)='object'),
 questions_snapshot jsonb not null default '[]'::jsonb check(jsonb_typeof(questions_snapshot)='array'),
 rating smallint check(rating is null or rating between 1 and 5),
 feedback text not null default '' check(char_length(feedback)<=3000),
 recorded_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create index hq_survey_responses_survey_idx on public.hq_survey_responses(survey_id,created_at desc);
create table public.hq_survey_events (
 id bigint generated always as identity primary key,
 survey_id bigint references public.hq_surveys(id) on delete set null,
 response_id bigint references public.hq_survey_responses(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('survey_created','survey_updated','survey_status_changed','response_recorded')),
 detail jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index hq_survey_events_survey_idx on public.hq_survey_events(survey_id,at desc);
create or replace function public.hq_survey_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Survey history is append-only.'; end $$;
create trigger hq_survey_events_no_edit before update or delete on public.hq_survey_events for each row execute function public.hq_survey_events_no_edit();

alter table public.hq_surveys enable row level security;
alter table public.hq_survey_responses enable row level security;
alter table public.hq_survey_events enable row level security;
revoke all on public.hq_surveys,public.hq_survey_responses,public.hq_survey_events from public,anon,authenticated;
revoke all on sequence public.hq_surveys_id_seq,public.hq_survey_responses_id_seq,public.hq_survey_events_id_seq from public,anon,authenticated;

create or replace function public.surveys_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('surveys.manage');
declare can_view boolean:=public.has_permission('surveys.view');
declare can_respond boolean:=public.has_permission('surveys.respond') or public.is_admin() or public.has_permission('surveys.manage');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or can_view or can_respond) then raise exception 'You cannot access Surveys & Feedback.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,'can_respond',can_respond,
  'surveys',(select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'title',s.title,'description',s.description,'questions',s.questions,'question_count',jsonb_array_length(s.questions),'status',s.status,'response_count',(select count(*) from public.hq_survey_responses r where r.survey_id=s.id)) order by s.created_at desc),'[]'::jsonb) from public.hq_surveys s where can_manage or can_view or s.status='active'),
  'responses',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'survey_id',r.survey_id,'survey_title',s.title,'respondent_name',r.respondent_name,'email',r.email,'answers',(select coalesce(jsonb_agg(jsonb_build_object('question',q.value->>'prompt','answer',r.answers->>(q.value->>'prompt')) order by q.ordinality),'[]'::jsonb) from jsonb_array_elements(r.questions_snapshot) with ordinality q(value,ordinality)),'rating',r.rating,'feedback',r.feedback,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb) from public.hq_survey_responses r join public.hq_surveys s on s.id=r.survey_id) else '[]'::jsonb end,
  'stats',case when can_manage then jsonb_build_object('surveys',(select count(*) from public.hq_surveys),'active',(select count(*) from public.hq_surveys where status='active'),'responses',(select count(*) from public.hq_survey_responses)) else jsonb_build_object('surveys',(select count(*) from public.hq_surveys where status='active'),'active',(select count(*) from public.hq_surveys where status='active'),'responses',0) end
 );
end $$;

create or replace function public.surveys_survey_save(survey_id_ bigint,title_ text,description_ text,questions_ jsonb,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text;
begin
 if not (public.is_admin() or public.has_permission('surveys.manage')) or not public.is_staff() then raise exception 'You cannot manage surveys.' using errcode='42501'; end if;
 if char_length(trim(coalesce(title_,''))) not between 2 and 160 or char_length(coalesce(description_,''))>1200 or jsonb_typeof(questions_)<>'array' or jsonb_array_length(questions_) not between 1 and 20 or status_ not in ('draft','active','closed','archived') then raise exception 'Check the survey details.'; end if;
 if exists(select 1 from jsonb_array_elements(questions_) q where jsonb_typeof(q)<>'object' or char_length(trim(coalesce(q->>'prompt',''))) not between 2 and 300) then raise exception 'Every question needs a prompt between 2 and 300 characters.'; end if;
 if survey_id_ is null then
  insert into public.hq_surveys(title,description,questions,status) values(trim(title_),coalesce(description_,''),questions_,status_) returning id into out_id;
  insert into public.hq_survey_events(survey_id,kind,detail) values(out_id,'survey_created',jsonb_build_object('status',status_));
 else
  select status into old_status from public.hq_surveys where id=survey_id_ for update;
  if not found then raise exception 'Survey not found.'; end if;
  update public.hq_surveys set title=trim(title_),description=coalesce(description_,''),questions=questions_,status=status_,updated_by=auth.uid(),updated_at=now() where id=survey_id_ returning id into out_id;
  insert into public.hq_survey_events(survey_id,kind,detail) values(out_id,case when old_status is distinct from status_ then 'survey_status_changed' else 'survey_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

create or replace function public.surveys_response_save(survey_id_ bigint,respondent_name_ text,email_ text,answers_ jsonb,rating_ smallint,feedback_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; questions_snapshot_ jsonb;
begin
 if not (public.is_admin() or public.has_permission('surveys.respond') or public.has_permission('surveys.manage')) or not public.is_staff() then raise exception 'You cannot record survey responses.' using errcode='42501'; end if;
 if char_length(coalesce(respondent_name_,''))>140 or char_length(coalesce(email_,''))>254 or (nullif(trim(coalesce(email_,'')),'') is not null and email_ !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') or jsonb_typeof(answers_)<>'object' or rating_ is not null and rating_ not between 1 and 5 or char_length(coalesce(feedback_,''))>3000 then raise exception 'Check the response details.'; end if;
 select questions into questions_snapshot_ from public.hq_surveys where id=survey_id_ and status='active' for key share;
 if not found then raise exception 'Only active surveys can receive responses.'; end if;
 insert into public.hq_survey_responses(survey_id,respondent_name,email,answers,questions_snapshot,rating,feedback) values(survey_id_,nullif(trim(respondent_name_),''),nullif(trim(email_),''),coalesce(answers_,'{}'::jsonb),questions_snapshot_,rating_,coalesce(feedback_,'')) returning id into out_id;
 insert into public.hq_survey_events(survey_id,response_id,kind,detail) values(survey_id_,out_id,'response_recorded',jsonb_build_object('has_rating',rating_ is not null));
 return out_id;
end $$;

revoke all on function public.hq_survey_events_no_edit(),public.surveys_context(),public.surveys_survey_save(bigint,text,text,jsonb,text),public.surveys_response_save(bigint,text,text,jsonb,smallint,text) from public,anon;
grant execute on function public.surveys_context(),public.surveys_survey_save(bigint,text,text,jsonb,text),public.surveys_response_save(bigint,text,text,jsonb,smallint,text) to authenticated;
revoke all on function public.hq_survey_events_no_edit() from public, anon, authenticated;
commit;
