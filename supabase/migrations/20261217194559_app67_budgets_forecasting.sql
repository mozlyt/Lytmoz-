-- App 67 Budgets & Forecasting: saved assumptions, budget review and immutable decision history.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('budget.view','View budgets and forecasts',67,'normal'),
 ('budget.manage','Create and edit draft budgets',67,'sensitive'),
 ('budget.approve','Review and approve submitted budgets',67,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_budget_plans(
 id bigint generated always as identity primary key,
 title text not null check(char_length(trim(title)) between 3 and 120),
 period_start date not null check(extract(day from period_start)=1),
 target_profit numeric(14,2) not null default 0 check(target_profit>=0),
 currency text not null default 'GHS' check(currency='GHS'),
 status text not null default 'draft' check(status in ('draft','submitted','approved','rejected','archived')),
 assumptions jsonb not null default '{}'::jsonb check(jsonb_typeof(assumptions)='object'),
 review_note text not null default '' check(char_length(review_note)<=1000),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 reviewed_by uuid references public.profiles(id) on delete set null,
 submitted_at timestamptz,reviewed_at timestamptz,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index hq_budget_plans_period_idx on public.hq_budget_plans(period_start desc,status,updated_at desc);
create table public.hq_budget_expense_lines(
 id bigint generated always as identity primary key,
 plan_id bigint not null references public.hq_budget_plans(id) on delete restrict,
 line_no integer not null check(line_no between 1 and 100),
 label text not null check(char_length(trim(label)) between 2 and 100),
 amount numeric(14,2) not null check(amount>=0),
 source_note text not null default '' check(char_length(source_note)<=240),
 source_kind text not null default 'manual_assumption' check(source_kind in ('manual_assumption','verified_source')),
 created_at timestamptz not null default now(),
 unique(plan_id,line_no)
);
create index hq_budget_expense_plan_idx on public.hq_budget_expense_lines(plan_id,line_no);
create table public.hq_budget_events(
 id bigint generated always as identity primary key,
 plan_id bigint not null references public.hq_budget_plans(id) on delete restrict,
 event_type text not null check(char_length(event_type) between 2 and 60),
 from_status text,to_status text,
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_budget_events_plan_idx on public.hq_budget_events(plan_id,created_at desc);
alter table public.hq_budget_plans enable row level security;
alter table public.hq_budget_expense_lines enable row level security;
alter table public.hq_budget_events enable row level security;
revoke all on public.hq_budget_plans,public.hq_budget_expense_lines,public.hq_budget_events from public,anon,authenticated;
revoke all on sequence public.hq_budget_plans_id_seq,public.hq_budget_expense_lines_id_seq,public.hq_budget_events_id_seq from public,anon,authenticated;
create or replace function public.hq_budget_events_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Budget decision history is append-only.';end $$;
create trigger hq_budget_events_immutable before update or delete on public.hq_budget_events for each row execute function public.hq_budget_events_immutable();

create or replace function public.budget_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('budget.manage');can_review boolean:=public.is_admin() or public.has_permission('budget.approve');can_view boolean:=public.is_admin() or public.has_permission('budget.view');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501';end if;
 if not(can_manage or can_review or can_view) then raise exception 'You cannot access Budgets & Forecasting.' using errcode='42501';end if;
 return jsonb_build_object('can_manage',can_manage,'can_review',can_review,
 'plans',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'period_start',p.period_start,'target_profit',p.target_profit,'currency',p.currency,'status',p.status,'assumptions',p.assumptions,'review_note',p.review_note,'created_by',p.created_by,'reviewed_by',p.reviewed_by,'submitted_at',p.submitted_at,'reviewed_at',p.reviewed_at,'created_at',p.created_at,'updated_at',p.updated_at,'expenses',(select coalesce(jsonb_agg(jsonb_build_object('label',x.label,'amount',x.amount,'source_note',x.source_note,'source_kind',x.source_kind) order by x.line_no),'[]'::jsonb) from public.hq_budget_expense_lines x where x.plan_id=p.id)) order by p.period_start desc,p.created_at desc),'[]'::jsonb) from public.hq_budget_plans p),
 'events',(select coalesce(jsonb_agg(jsonb_build_object('plan_id',e.plan_id,'event_type',e.event_type,'from_status',e.from_status,'to_status',e.to_status,'detail',e.detail,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_budget_events order by created_at desc limit 250)e));
end $$;

create or replace function public.budget_plan_save(plan_id_ bigint,title_ text,period_start_ date,target_profit_ numeric,expense_lines_ jsonb,assumptions_ jsonb default '{}'::jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;item jsonb;idx integer:=0;line_label text;line_amount numeric;line_note text;old_status text;
begin
 if not(public.is_admin() or public.has_permission('budget.manage')) or not public.is_staff() then raise exception 'You cannot manage budgets.' using errcode='42501';end if;
 if char_length(trim(coalesce(title_,''))) not between 3 and 120 or period_start_ is null or extract(day from period_start_)<>1 or target_profit_ is null or target_profit_<0 or target_profit_>999999999999.99 or jsonb_typeof(coalesce(expense_lines_,'[]'::jsonb))<>'array' or jsonb_array_length(coalesce(expense_lines_,'[]'::jsonb)) not between 1 and 100 or jsonb_typeof(coalesce(assumptions_,'{}'::jsonb))<>'object' then raise exception 'Check the budget title, month, target and expense lines.';end if;
 if plan_id_ is null then
  insert into public.hq_budget_plans(title,period_start,target_profit,assumptions) values(trim(title_),period_start_,target_profit_,coalesce(assumptions_,'{}'::jsonb)) returning id into out_id;
 else
  select status into old_status from public.hq_budget_plans where id=plan_id_ and created_by=auth.uid() for update;
  if not found or old_status<>'draft' then raise exception 'Only your own draft budget can be edited.' using errcode='42501';end if;
  update public.hq_budget_plans set title=trim(title_),period_start=period_start_,target_profit=target_profit_,assumptions=coalesce(assumptions_,'{}'::jsonb),updated_at=now() where id=plan_id_;
  out_id:=plan_id_;delete from public.hq_budget_expense_lines where plan_id=out_id;
 end if;
 for item in select value from jsonb_array_elements(expense_lines_) loop
  idx:=idx+1;line_label:=trim(coalesce(item->>'label',''));line_note:=coalesce(item->>'source_note','');
  if char_length(line_label) not between 2 and 100 or char_length(line_note)>240 or coalesce(item->>'amount','') !~ '^[0-9]+(\.[0-9]{1,2})?$' then raise exception 'Expense line % has invalid label, amount or source note.',idx;end if;
  line_amount:=(item->>'amount')::numeric;if line_amount<0 or line_amount>999999999999.99 then raise exception 'Expense amount is outside the supported range.';end if;
  insert into public.hq_budget_expense_lines(plan_id,line_no,label,amount,source_note,source_kind) values(out_id,idx,line_label,line_amount,line_note,'manual_assumption');
 end loop;
 insert into public.hq_budget_events(plan_id,event_type,detail) values(out_id,case when plan_id_ is null then 'budget_created' else 'budget_draft_updated' end,jsonb_build_object('title',title_,'period_start',period_start_,'target_profit',target_profit_,'expense_lines',expense_lines_,'assumptions',assumptions_));
 return out_id;
end $$;

create or replace function public.budget_plan_submit(plan_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare p public.hq_budget_plans%rowtype;
begin
 if not(public.is_admin() or public.has_permission('budget.manage')) or not public.is_staff() then raise exception 'You cannot submit budgets.' using errcode='42501';end if;
 select * into p from public.hq_budget_plans where id=plan_id_ for update;if not found or p.status<>'draft' or (p.created_by is distinct from auth.uid() and not public.is_admin()) then raise exception 'Only the budget creator can submit this draft.' using errcode='42501';end if;
 if not exists(select 1 from public.hq_budget_expense_lines where plan_id=plan_id_) then raise exception 'Add expense assumptions before submitting.';end if;
 update public.hq_budget_plans set status='submitted',submitted_at=now(),updated_at=now() where id=plan_id_;
 insert into public.hq_budget_events(plan_id,event_type,from_status,to_status,detail) values(plan_id_,'budget_submitted','draft','submitted','{}'::jsonb);return plan_id_;
end $$;

create or replace function public.budget_plan_review(plan_id_ bigint,decision_ text,note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare p public.hq_budget_plans%rowtype;
begin
 if not(public.is_admin() or public.has_permission('budget.approve')) or not public.is_staff() then raise exception 'You cannot review budgets.' using errcode='42501';end if;
 if decision_ not in ('approved','rejected') or char_length(coalesce(note_,''))>1000 then raise exception 'Choose a valid decision and note.';end if;
 select * into p from public.hq_budget_plans where id=plan_id_ for update;if not found or p.status<>'submitted' then raise exception 'This budget is not awaiting review.';end if;
 if p.created_by=auth.uid() then raise exception 'The budget creator cannot approve or reject their own budget.' using errcode='42501';end if;
 update public.hq_budget_plans set status=decision_,reviewed_by=auth.uid(),reviewed_at=now(),review_note=coalesce(note_,''),updated_at=now() where id=plan_id_;
 insert into public.hq_budget_events(plan_id,event_type,from_status,to_status,detail) values(plan_id_,'budget_reviewed','submitted',decision_,jsonb_build_object('note',coalesce(note_,'')));
 return plan_id_;
end $$;

revoke all on function public.hq_budget_events_immutable(),public.budget_context(),public.budget_plan_save(bigint,text,date,numeric,jsonb,jsonb),public.budget_plan_submit(bigint),public.budget_plan_review(bigint,text,text) from public,anon;
grant execute on function public.budget_context(),public.budget_plan_save(bigint,text,date,numeric,jsonb,jsonb),public.budget_plan_submit(bigint),public.budget_plan_review(bigint,text,text) to authenticated;
revoke all on function public.hq_budget_events_immutable() from public,anon,authenticated;
commit;
