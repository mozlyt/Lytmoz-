-- HQ batch 4 (23 Dec 2026)
-- B3  Public blog: published Blog articles can be read on lytmoz.com/blog/.
-- B6  Public links: active surveys and published events get a share key; anyone with the link can answer or sign up.
-- B8  Owner alone: when nobody else holds the confirming right, the owner may confirm their own production
--     and record their own Point of Sale hand-ins and savings. Each such step is written to the governance log.
-- B9  Prototype facts: staff who make prototypes can fill in the [confirm: ...] gaps themselves.
-- B10 Calendar: site jobs and approved leave show in the Calendar (read only).

-- ---------- B8 owner alone ----------
create or replace function public.mf_confirm(order_ bigint, accept_ boolean, note_ text default '')
 returns text language plpgsql security definer set search_path to '' as $function$
declare o public.hq_mf_orders; me uuid := auth.uid(); l record; short text; total numeric := 0; uc numeric; pname text;
begin
 if not public.mf_can('confirm') then raise exception 'You cannot confirm production.' using errcode='42501'; end if;
 select * into o from public.hq_mf_orders where id=order_ for update; if not found then raise exception 'Order not found.'; end if;
 if o.status <> 'finished' then raise exception 'Only finished production can be confirmed.'; end if;
 if me = o.assigned_to or me = o.finished_by then
  if not public.hq_owner_alone('production.confirm') then raise exception 'Someone other than the person who made it must confirm it.'; end if;
  perform public.gov_log('approval.owner_self','allowed','warning',null,jsonb_build_object('app','Manufacturing','key','production.confirm','order',o.ref),jsonb_build_object('status',o.status),jsonb_build_object('accept',coalesce(accept_,false)),'Owner confirmed own production: nobody else holds production.confirm');
 end if;
 pname := (select name from public.inv_products where id=o.product_id);
 if not coalesce(accept_,false) then
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say what to check again.'; end if;
  update public.hq_mf_orders set status='in_progress', paused=true, finished_at=null, updated_at=now() where id=o.id;
  perform public.nc_notify(o.assigned_to,'Production sent back: '||o.ref,btrim(note_),'Shop Floor','shopfloor','normal');
  insert into public.hq_mf_events(order_id,event_type,detail,actor) values (o.id,'sent_back',jsonb_build_object('note',left(btrim(note_),300)),me);
  return 'in_progress';
 end if;
 select string_agg(m.name||' (need '||ol.qty||' '||m.unit||', have '||greatest(k.store,0)||')', '; ') into short
  from public.hq_mf_order_lines ol join public.inv_products m on m.id=ol.material_id join public.sm_stock() k on k.product_id=ol.material_id
  where ol.order_id=o.id and ol.qty > k.store;
 if short is not null then raise exception 'Not enough in the store: %. Record the stock in first.', short; end if;
 for l in select ol.id, ol.material_id, ol.qty, m.cost, m.code from public.hq_mf_order_lines ol join public.inv_products m on m.id=ol.material_id where ol.order_id=o.id loop
  insert into public.inv_moves(day,product_id,kind,qty,note,recorded_by,source) values (current_date,l.material_id,'adjust',-l.qty,left('Used in '||o.ref,500),me,'production');
  update public.hq_mf_order_lines set unit_cost=l.cost where id=l.id;
  total := total + l.qty*l.cost;
 end loop;
 if o.good_qty > 0 then
  uc := round(total / o.good_qty, 4);
  insert into public.inv_moves(day,product_id,kind,qty,unit_cost,note,recorded_by,source) values (current_date,o.product_id,'in',o.good_qty,round(uc,2),left('Made in '||o.ref,500),me,'production');
  update public.inv_products set cost=round(uc,2) where id=o.product_id;
 end if;
 update public.hq_mf_orders set status='done', confirmed_by=me, confirmed_at=now(), unit_cost=uc, material_cost=round(total,2), updated_at=now() where id=o.id;
 perform public.sm_log('Manufacturing','production_confirmed',o.ref,jsonb_build_object('good',o.good_qty,'waste',o.waste_qty,'material_cost',round(total,2),'unit_cost',round(uc,2)));
 perform public.nc_notify(o.created_by,'Production in stock: '||o.ref||' · '||o.good_qty||' × '||pname,'Cost GH₵'||to_char(coalesce(uc,0),'FM999G990.00')||' each','Manufacturing','manufacturing','normal');
 insert into public.hq_mf_events(order_id,event_type,detail,actor) values (o.id,'confirmed',jsonb_build_object('material_cost',round(total,2),'unit_cost',uc),me);
 return 'done';
end $function$;

create or replace function public.pos_handin_add(seller_ uuid, amount_ numeric, method_ text, note_ text default '', day_ date default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare rid bigint;
begin
 if not public.sm_can('sales') then raise exception 'Only a sales manager records money handed in.' using errcode='42501'; end if;
 if seller_ is null or not public.has_permission_for(seller_,'pos.sell') then raise exception 'Choose the seller.'; end if;
 if amount_ is null or amount_ <= 0 then raise exception 'Enter how much.'; end if;
 if method_ not in ('cash','momo') then raise exception 'Choose cash or MoMo.'; end if;
 if seller_ = auth.uid() then
  if not public.hq_owner_alone('pos.manage') then raise exception 'Someone else must record money you hand in.'; end if;
  perform public.gov_log('approval.owner_self','allowed','warning',null,jsonb_build_object('app','Point of Sale','key','pos.manage','step','hand_in'),null,jsonb_build_object('amount',amount_,'method',method_),'Owner recorded own hand-in: nobody else holds pos.manage');
 end if;
 insert into public.pos_handins(day,seller,amount,method,note,recorded_by) values (coalesce(day_,current_date),seller_,amount_,method_,coalesce(btrim(note_),''),auth.uid()) returning id into rid;
 perform public.sm_log('Point of Sale','hand_in',seller_::text,jsonb_build_object('amount',amount_,'method',method_));
 perform public.nc_notify(seller_,'Hand-in recorded: GH₵'||to_char(amount_,'FM999999990.00'),coalesce(nullif(btrim(note_),''),'Thank you'),'Point of Sale','pos','normal');
 return rid;
end $function$;

create or replace function public.pos_saving_add(seller_ uuid, amount_ numeric, note_ text default '', day_ date default null)
 returns bigint language plpgsql security definer set search_path to '' as $function$
declare rid bigint; bal numeric;
begin
 if not public.sm_can('sales') then raise exception 'Only a sales manager records savings.' using errcode='42501'; end if;
 if seller_ is null or not public.has_permission_for(seller_,'pos.sell') then raise exception 'Choose the seller.'; end if;
 if amount_ is null or amount_ = 0 then raise exception 'Enter how much.'; end if;
 select coalesce(sum(amount),0) into bal from public.pos_savings where seller=seller_;
 if amount_ < 0 and -amount_ > bal then raise exception 'The seller has only % saved.', to_char(bal,'FM999999990.00'); end if;
 if seller_ = auth.uid() then
  if not public.hq_owner_alone('pos.manage') then raise exception 'Someone else must record your savings.'; end if;
  perform public.gov_log('approval.owner_self','allowed','warning',null,jsonb_build_object('app','Point of Sale','key','pos.manage','step','saving'),jsonb_build_object('balance',bal),jsonb_build_object('amount',amount_),'Owner recorded own savings: nobody else holds pos.manage');
 end if;
 insert into public.pos_savings(day,seller,amount,note,recorded_by) values (coalesce(day_,current_date),seller_,amount_,coalesce(btrim(note_),''),auth.uid()) returning id into rid;
 perform public.sm_log('Point of Sale',case when amount_ > 0 then 'saving' else 'saving_paid_out' end,seller_::text,jsonb_build_object('amount',amount_));
 return rid;
end $function$;

-- ---------- B3 public blog ----------
create or replace function public.blog_public_list()
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select coalesce(jsonb_agg(jsonb_build_object('title',p.title,'slug',p.slug,'excerpt',p.excerpt,'category',c.name,'published_at',p.published_at) order by p.published_at desc, p.id desc),'[]'::jsonb)
 from (select * from public.hq_blog_posts where status='published' and slug is not null order by published_at desc nulls last, id desc limit 100) p
 left join public.hq_blog_categories c on c.id=p.category_id;
$function$;

create or replace function public.blog_public_get(slug_ text)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object('title',p.title,'slug',p.slug,'excerpt',p.excerpt,'body',p.body,'category',c.name,'published_at',p.published_at)
 from public.hq_blog_posts p left join public.hq_blog_categories c on c.id=p.category_id
 where p.status='published' and p.slug=left(coalesce(slug_,''),200) limit 1;
$function$;

-- ---------- B6 public survey and event links ----------
alter table public.hq_surveys add column if not exists share_key text;
alter table public.hq_events add column if not exists share_key text;
update public.hq_surveys set share_key=replace(gen_random_uuid()::text,'-','') where share_key is null;
update public.hq_events set share_key=replace(gen_random_uuid()::text,'-','') where share_key is null;
alter table public.hq_surveys alter column share_key set default replace(gen_random_uuid()::text,'-',''), alter column share_key set not null;
alter table public.hq_events alter column share_key set default replace(gen_random_uuid()::text,'-',''), alter column share_key set not null;
create unique index if not exists hq_surveys_share_key on public.hq_surveys(share_key);
create unique index if not exists hq_events_share_key on public.hq_events(share_key);

-- Share keys for the staff apps (managers only).
create or replace function public.share_links()
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select jsonb_build_object(
  'surveys', case when public.is_staff() and (public.is_admin() or public.has_permission('surveys.manage')) then (select coalesce(jsonb_object_agg(id::text,share_key),'{}'::jsonb) from public.hq_surveys) else '{}'::jsonb end,
  'events', case when public.is_staff() and (public.is_admin() or public.has_permission('events.manage')) then (select coalesce(jsonb_object_agg(id::text,share_key),'{}'::jsonb) from public.hq_events) else '{}'::jsonb end);
$function$;

create or replace function public.pub_form_get(kind_ text, key_ text)
 returns jsonb language sql stable security definer set search_path to '' as $function$
 select case kind_
  when 'survey' then (select jsonb_build_object('kind','survey','title',s.title,'description',s.description,'questions',s.questions) from public.hq_surveys s where s.share_key=key_ and s.status='active')
  when 'event' then (select jsonb_build_object('kind','event','title',e.name,'description',e.description,'starts_at',e.starts_at,'ends_at',e.ends_at,'location',e.location) from public.hq_events e where e.share_key=key_ and e.status='published' and e.ends_at>now())
 end;
$function$;

create or replace function public.pub_survey_answer(key_ text, name_ text, email_ text, answers_ jsonb, rating_ smallint, feedback_ text)
 returns boolean language plpgsql security definer set search_path to '' as $function$
declare s public.hq_surveys; rid bigint; clean jsonb := '{}'::jsonb; q jsonb;
begin
 select * into s from public.hq_surveys where share_key=key_ and status='active' for key share;
 if not found then raise exception 'This survey is closed.'; end if;
 if (select count(*) from public.hq_survey_responses where survey_id=s.id and recorded_by is null and created_at > now()-interval '1 hour') >= 200 then raise exception 'Too many answers right now. Please try again later.'; end if;
 if char_length(coalesce(name_,''))>140 or char_length(coalesce(email_,''))>254 or char_length(coalesce(feedback_,''))>3000 or (rating_ is not null and rating_ not between 1 and 5) then raise exception 'Check your answers.'; end if;
 if nullif(btrim(coalesce(email_,'')),'') is not null and btrim(email_) !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Enter a valid email address.'; end if;
 if answers_ is null or jsonb_typeof(answers_)<>'object' then raise exception 'Check your answers.'; end if;
 -- Keep only answers to this survey's own questions, each up to 3000 characters.
 for q in select value from jsonb_array_elements(s.questions) loop
  if answers_ ? (q->>'prompt') then clean := clean || jsonb_build_object(q->>'prompt', left(coalesce(answers_->>(q->>'prompt'),''),3000)); end if;
 end loop;
 insert into public.hq_survey_responses(survey_id,respondent_name,email,answers,questions_snapshot,rating,feedback)
  values (s.id,nullif(btrim(coalesce(name_,'')),''),nullif(btrim(coalesce(email_,'')),''),clean,s.questions,rating_,coalesce(btrim(feedback_),'')) returning id into rid;
 insert into public.hq_survey_events(survey_id,response_id,kind,detail) values (s.id,rid,'response_recorded',jsonb_build_object('has_rating',rating_ is not null,'public_link',true));
 return true;
end $function$;

create or replace function public.pub_event_signup(key_ text, name_ text, email_ text, phone_ text)
 returns boolean language plpgsql security definer set search_path to '' as $function$
declare e public.hq_events; rid bigint; em text := nullif(lower(btrim(coalesce(email_,''))),''); ph text := nullif(btrim(coalesce(phone_,'')),'');
begin
 select * into e from public.hq_events where share_key=key_ and status='published' and ends_at>now() for key share;
 if not found then raise exception 'Sign-up for this event is closed.'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 140 then raise exception 'Enter your name.'; end if;
 if em is null and ph is null then raise exception 'Enter your email or phone number.'; end if;
 if em is not null and (char_length(em)>254 or em !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then raise exception 'Enter a valid email address.'; end if;
 if ph is not null and (char_length(ph)>40 or ph !~ '^[0-9+() -]{6,40}$') then raise exception 'Enter a valid phone number.'; end if;
 -- Already signed up: say yes again without a second row.
 if exists(select 1 from public.hq_event_attendees where event_id=e.id and status<>'cancelled' and ((em is not null and lower(email)=em) or (ph is not null and phone=ph))) then return true; end if;
 if (select count(*) from public.hq_event_attendees where event_id=e.id and registered_by is null and created_at > now()-interval '1 hour') >= 200 then raise exception 'Too many sign-ups right now. Please try again later.'; end if;
 insert into public.hq_event_attendees(event_id,full_name,email,phone) values (e.id,btrim(name_),em,ph) returning id into rid;
 insert into public.hq_event_events(event_id,attendee_id,kind,detail) values (e.id,rid,'attendee_registered',jsonb_build_object('full_name',btrim(name_),'public_link',true));
 return true;
end $function$;

-- ---------- B9 prototype facts ----------
create or replace function public.ai_build_facts(build_ bigint, facts_ jsonb)
 returns integer language plpgsql security definer set search_path to '' as $function$
declare b public.ai_builds; k text; v text; h text; n int := 0;
begin
 if not (public.is_admin() or public.has_permission('ai.generate')) then raise exception 'You cannot change prototypes.' using errcode='42501'; end if;
 if facts_ is null or jsonb_typeof(facts_)<>'object' then raise exception 'Fill in at least one fact.'; end if;
 select * into b from public.ai_builds where id=build_ for update;
 if not found then raise exception 'Prototype not found.'; end if;
 if b.status <> 'ready' then raise exception 'Only a finished prototype that is not approved yet can be changed.'; end if;
 h := b.html;
 for k, v in select key, value from jsonb_each_text(facts_) loop
  if k !~ '^\[confirm:[^]]{1,160}\]$' then raise exception 'That gap is not in the prototype.'; end if;
  v := btrim(coalesce(v,''));
  if v = '' then continue; end if;
  if char_length(v) > 1000 then raise exception 'Each fact can be up to 1000 characters.'; end if;
  if position(k in h) = 0 then continue; end if;
  h := replace(h, k, replace(replace(replace(replace(replace(v,'&','&amp;'),'<','&lt;'),'>','&gt;'),'"','&quot;'),'''','&#39;'));
  n := n + 1;
 end loop;
 if n = 0 then raise exception 'Fill in at least one fact.'; end if;
 update public.ai_builds set html=h, revision_note=left(coalesce(nullif(revision_note,'')||chr(10),'')||'Facts filled in by hand: '||n,2000), updated_at=now() where id=build_;
 return n;
end $function$;

-- ---------- B10 calendar extras ----------
create or replace function public.cal_extra(from_ timestamptz, to_ timestamptz)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare me uuid := auth.uid(); adm boolean := coalesce(public.is_admin(),false); out jsonb;
begin
 if me is null or not public.is_staff() then return '[]'::jsonb; end if;
 if from_ is null or to_ is null or to_ <= from_ or to_ - from_ > interval '62 days' then raise exception 'Choose a shorter period.'; end if;
 select coalesce(jsonb_agg(x order by x->>'starts_at'),'[]'::jsonb) into out from (
  select jsonb_build_object('id','job-'||j.id,'kind','job','title',j.title,'starts_at',j.starts_at,'ends_at',coalesce(j.ends_at,j.starts_at+interval '1 hour'),'location',j.site_address,'status',j.status) x
   from public.field_jobs j
   where j.starts_at >= from_ and j.starts_at < to_ and j.status in ('scheduled','en_route','on_site','completed')
     and (adm or j.lead = me or exists(select 1 from public.field_job_crew c where c.job_id=j.id and c.profile_id=me))
  union all
  select jsonb_build_object('id','leave-'||l.id||'-'||d::date,'kind','leave','title',coalesce(nullif(p.name,''),'Someone')||' on leave'||case when l.half_day then ' (half day)' else '' end,
     'starts_at',(d::date::timestamp at time zone 'Africa/Accra'),'ends_at',((d::date+1)::timestamp at time zone 'Africa/Accra'),'location',null,'status','approved')
   from public.leave_requests l
   join public.profiles p on p.id=l.profile_id
   cross join lateral generate_series(greatest(l.starts_on,(from_ at time zone 'Africa/Accra')::date), least(l.ends_on,(to_ at time zone 'Africa/Accra')::date), interval '1 day') d
   where l.status='approved' and l.starts_on <= (to_ at time zone 'Africa/Accra')::date and l.ends_on >= (from_ at time zone 'Africa/Accra')::date
     and (adm or l.profile_id = me or exists(select 1 from public.employee_records r where r.profile_id=l.profile_id and r.manager_profile_id=me))
 ) s;
 return out;
end $function$;

revoke all on function public.blog_public_list() from public;
revoke all on function public.blog_public_get(text) from public;
revoke all on function public.pub_form_get(text,text) from public;
revoke all on function public.pub_survey_answer(text,text,text,jsonb,smallint,text) from public;
revoke all on function public.pub_event_signup(text,text,text,text) from public;
revoke all on function public.share_links() from public, anon;
revoke all on function public.ai_build_facts(bigint,jsonb) from public, anon;
revoke all on function public.cal_extra(timestamptz,timestamptz) from public, anon;
grant execute on function public.blog_public_list() to anon, authenticated;
grant execute on function public.blog_public_get(text) to anon, authenticated;
grant execute on function public.pub_form_get(text,text) to anon, authenticated;
grant execute on function public.pub_survey_answer(text,text,text,jsonb,smallint,text) to anon, authenticated;
grant execute on function public.pub_event_signup(text,text,text,text) to anon, authenticated;
grant execute on function public.share_links() to authenticated;
grant execute on function public.ai_build_facts(bigint,jsonb) to authenticated;
grant execute on function public.cal_extra(timestamptz,timestamptz) to authenticated;
