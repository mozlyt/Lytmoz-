-- Offer letters (24 Dec 2026). The owner chose this as the next company basic: a written offer the hire accepts before the
-- staff invitation goes out, as established companies do.
--  1. HR (Recruitment manage right) makes the offer on a candidate at the Offer stage: pay, start date, probation, leave and
--     the date the offer ends. HQ writes the letter from the job, position and department, signed by the person making it.
--  2. HR sends the private link (offer.html?t=...) by email or WhatsApp. The hire reads it on their phone and accepts by
--     typing their full name as it appears on the letter, or declines.
--  3. Accepting marks the candidate hired (their onboarding checklist starts, with the start date). HR can also record an
--     acceptance given on paper. The staff invitation can only be sent once an offer is accepted.
--  4. When they join, a draft employment contract is created from the offer (pay, start date, probation in the notes) and
--     their HR record gets the hire date and the date probation ends.

create table public.hq_offers(
 id bigint generated always as identity primary key,
 candidate_id bigint not null references public.hq_candidates(id) on delete cascade,
 token text not null unique default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
 title text not null check (char_length(title) between 2 and 120),
 currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
 pay_amount numeric(12,2) not null check (pay_amount > 0 and pay_amount < 100000000),
 pay_frequency text not null default 'monthly' check (pay_frequency in ('monthly','weekly','daily','hourly')),
 start_on date not null,
 probation_months int not null default 3 check (probation_months between 0 and 6),
 leave_days int not null default 15 check (leave_days between 15 and 60),
 expires_on date not null,
 status text not null default 'sent' check (status in ('sent','accepted','declined','withdrawn')),
 letter text not null check (char_length(letter) <= 6000),
 accepted_name text check (accepted_name is null or char_length(accepted_name) <= 160),
 decline_reason text check (decline_reason is null or char_length(decline_reason) <= 500),
 recorded_by uuid references public.profiles(id) on delete set null,
 responded_at timestamptz,
 created_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(),
 check (expires_on >= created_at::date));
create unique index hq_offers_one_open on public.hq_offers(candidate_id) where status in ('sent','accepted');
alter table public.hq_offers enable row level security;
revoke all on public.hq_offers from public, anon, authenticated;
create trigger log_hq_offers after insert or update or delete on public.hq_offers for each row execute function public.log_activity();

-- Words used in the letter.
create or replace function public.rc_offer_money(cur text, amt numeric, freq text) returns text language sql immutable set search_path='' as $$
 select cur || ' ' || to_char(amt, 'FM999,999,999,990.00') || ' ' ||
  case freq when 'monthly' then 'per month' when 'weekly' then 'per week' when 'daily' then 'per day' else 'per hour' end
$$;

-- Makes the offer letter and its private link.
create or replace function public.rc_offer_make(cand_ bigint, pay_ numeric, currency_ text, frequency_ text, start_on_ date, probation_ int, leave_days_ int, expires_on_ date)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; j public.hq_jobs; p public.positions; dep text; boss text; me uuid := auth.uid(); signer text; signer_pos text; o public.hq_offers; letter text; cur text := upper(btrim(coalesce(currency_,'GHS')));
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage <> 'offer' then raise exception 'Move the candidate to the Offer stage first.'; end if;
 if exists (select 1 from public.hq_offers x where x.candidate_id=c.id and x.status='accepted') then raise exception 'This candidate has already accepted an offer.'; end if;
 if exists (select 1 from public.hq_offers x where x.candidate_id=c.id and x.status='sent' and x.expires_on >= current_date) then raise exception 'An offer is already waiting for their answer. Withdraw it first to change it.'; end if;
 update public.hq_offers set status='withdrawn', decline_reason='Expired', responded_at=now() where candidate_id=c.id and status='sent';
 if pay_ is null or pay_ <= 0 then raise exception 'Enter the pay.'; end if;
 if cur !~ '^[A-Z]{3}$' then raise exception 'Use a 3-letter currency, like GHS.'; end if;
 if coalesce(frequency_,'') not in ('monthly','weekly','daily','hourly') then raise exception 'Choose how often they are paid.'; end if;
 if start_on_ is null or start_on_ < current_date then raise exception 'Choose a start date from today on.'; end if;
 if coalesce(probation_,-1) not between 0 and 6 then raise exception 'Probation can be 0 to 6 months.'; end if;
 if coalesce(leave_days_,0) not between 15 and 60 then raise exception 'Annual leave is at least 15 working days.'; end if;
 if expires_on_ is null or expires_on_ < current_date then raise exception 'Choose the last day they can accept.'; end if;
 if c.email = '' and c.phone = '' then raise exception 'Add their email or phone first, so you can send the link.'; end if;
 select * into j from public.hq_jobs where id=c.job_id;
 select * into p from public.positions where id=j.position_id;
 dep := coalesce((select name from public.departments where id=j.department_id), (select d.name from public.departments d where d.id=p.department_id));
 boss := (select title from public.positions where id=p.reports_to_position_id);
 select coalesce(nullif(name,''), email) into signer from public.profiles where id=me;
 signer_pos := coalesce((select x.title from public.position_assignments a join public.positions x on x.id=a.position_id
   where a.profile_id=me and (a.ends_on is null or a.ends_on >= current_date) order by x.level, x.id limit 1), case when public.is_admin() then 'Owner' else 'HR' end);
 letter := concat_ws(E'\n',
  'Lytmoz', to_char(current_date, 'FMDD FMMonth YYYY'), '',
  'Dear ' || c.name || ',', '',
  '## Offer of employment: ' || j.title, '',
  'We are pleased to offer you the position of ' || j.title || coalesce(' in ' || dep, '') || ' at Lytmoz. This letter sets out the main terms of the offer.', '',
  '- Start date: ' || to_char(start_on_, 'FMDD FMMonth YYYY'),
  '- Place of work: ' || coalesce(nullif(btrim(j.location),''), 'As agreed with your supervisor'),
  '- Type of employment: ' || initcap(replace(j.employment_type,'_','-')),
  '- Pay: ' || public.rc_offer_money(cur, pay_, frequency_) || ', paid through Payroll. PAYE tax and SSNIT contributions are deducted as the law requires.',
  '- Working hours: Monday to Friday, 8:00 AM to 5:00 PM, as set out in the staff handbook.',
  '- Probation: ' || case when probation_ = 0 then 'none.' else probation_ || ' month' || case when probation_ > 1 then 's' else '' end || '. Your supervisor reviews your work at the end, and you are confirmed in writing.' end,
  '- Annual leave: ' || leave_days_ || ' working days a year.',
  case when boss is not null then '- Reporting to: ' || boss end, '',
  'This offer depends on:',
  '- a valid Ghana Card and your SSNIT number',
  '- satisfactory references, where we ask for them',
  '- your acceptance of the Lytmoz staff handbook, code of conduct, confidentiality agreement and IT and data rules in your first days', '',
  'Your full employment contract will follow in HQ once you accept.', '',
  'This offer is open until ' || to_char(expires_on_, 'FMDD FMMonth YYYY') || '. To accept, tap Accept below and type your full name.', '',
  'We look forward to welcoming you to Lytmoz.', '',
  'Yours sincerely,', signer, signer_pos || ', for Lytmoz');
 insert into public.hq_offers(candidate_id,title,currency,pay_amount,pay_frequency,start_on,probation_months,leave_days,expires_on,letter,created_by)
  values (c.id,left(j.title,120),cur,round(pay_,2),frequency_,start_on_,probation_,leave_days_,expires_on_,letter,me) returning * into o;
 update public.hq_candidates set updated_at=now() where id=c.id;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'offer_sent',jsonb_build_object('offer',o.id,'start_on',start_on_,'expires_on',expires_on_),me);
 return jsonb_build_object('offer_id',o.id,'token',o.token);
end $$;

-- Accepting (by the hire, or recorded by HR): the candidate is hired and the checklist gets the start date.
create or replace function public.rc_offer_accept_do(o public.hq_offers, name_ text, by_ uuid) returns void language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates;
begin
 update public.hq_offers set status='accepted', accepted_name=left(btrim(name_),160), responded_at=now(), recorded_by=by_ where id=o.id;
 select * into c from public.hq_candidates where id=o.candidate_id for update;
 if c.stage = 'offer' then
  update public.hq_candidates set stage='hired', closed_at=now(), updated_at=now() where id=c.id;
  insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'stage_hired',jsonb_build_object('from','offer','offer',o.id),by_);
 end if;
 update public.hq_onboarding set start_on=coalesce(start_on,o.start_on), created_by=coalesce(created_by,o.created_by), updated_at=now() where candidate_id=c.id and status='open';
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'offer_accepted',jsonb_build_object('offer',o.id,'recorded',by_ is not null),by_);
 perform public.nc_notify(x.id, c.name || ' accepted the offer', 'Starts ' || to_char(o.start_on,'FMDD Mon YYYY') || '. Send the staff invitation from Recruitment.', 'Recruitment', 'recruitment', 'high')
  from public.profiles x where x.id is distinct from by_ and (x.id = o.created_by or x.role = 'admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'recruitment.invite')));
end $$;

-- What the hire sees on the offer page (link holders only).
create or replace function public.offer_info(tok text) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('status', case when o.status='sent' and o.expires_on < current_date then 'expired' else o.status end,
   'name', c.name, 'title', o.title, 'letter', o.letter, 'expires_on', o.expires_on, 'start_on', o.start_on, 'responded_at', o.responded_at)
 from public.hq_offers o join public.hq_candidates c on c.id=o.candidate_id
 where o.token = tok and char_length(tok) >= 40 and c.purged_at is null
$$;

-- The hire accepts (typing their full name) or declines.
create or replace function public.offer_respond(tok text, accept_ boolean, name_ text, reason_ text default '') returns text language plpgsql security definer set search_path='' as $$
declare o public.hq_offers; c public.hq_candidates; norm text; want text;
begin
 if char_length(coalesce(tok,'')) < 40 then raise exception 'This offer link is not valid.'; end if;
 select * into o from public.hq_offers where token=tok for update;
 if not found then raise exception 'This offer link is not valid.'; end if;
 select * into c from public.hq_candidates where id=o.candidate_id;
 if c.purged_at is not null then raise exception 'This offer link is not valid.'; end if;
 if o.status <> 'sent' then raise exception 'This offer was already answered or withdrawn.'; end if;
 if o.expires_on < current_date then raise exception 'This offer has ended. Ask Lytmoz if it can be sent again.'; end if;
 if accept_ is null then raise exception 'Choose Accept or Decline.'; end if;
 if accept_ then
  norm := lower(regexp_replace(btrim(coalesce(name_,'')), '\s+', ' ', 'g')); want := lower(regexp_replace(btrim(c.name), '\s+', ' ', 'g'));
  if norm <> want then raise exception 'Type your full name exactly as it appears on the letter: %', c.name; end if;
  perform public.rc_offer_accept_do(o, c.name, null);
  return 'accepted';
 end if;
 update public.hq_offers set status='declined', decline_reason=nullif(left(btrim(coalesce(reason_,'')),500),''), responded_at=now() where id=o.id;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'offer_declined',jsonb_build_object('offer',o.id),null);
 perform public.nc_notify(x.id, c.name || ' declined the offer', coalesce(nullif(left(btrim(coalesce(reason_,'')),200),''), 'No reason given.'), 'Recruitment', 'recruitment', 'normal')
  from public.profiles x where x.id = o.created_by or x.role = 'admin';
 return 'declined';
end $$;

-- HR records an acceptance given on paper, or withdraws an offer.
create or replace function public.rc_offer_record(offer_ bigint, name_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_offers;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into o from public.hq_offers where id=offer_ for update; if not found then raise exception 'Offer not found.'; end if;
 if o.status <> 'sent' then raise exception 'This offer was already answered or withdrawn.'; end if;
 if char_length(btrim(coalesce(name_,''))) < 2 then raise exception 'Type the name they signed with.'; end if;
 perform public.rc_offer_accept_do(o, name_ || ' (recorded by HR)', auth.uid());
 return o.id;
end $$;

create or replace function public.rc_offer_withdraw(offer_ bigint, why_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare o public.hq_offers;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into o from public.hq_offers where id=offer_ for update; if not found then raise exception 'Offer not found.'; end if;
 if o.status <> 'sent' then raise exception 'Only an offer waiting for an answer can be withdrawn.'; end if;
 if char_length(btrim(coalesce(why_,''))) < 3 then raise exception 'Say why (kept with the record).'; end if;
 update public.hq_offers set status='withdrawn', decline_reason=left(btrim(why_),500), responded_at=now() where id=o.id;
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,'offer_withdrawn',jsonb_build_object('offer',o.id),auth.uid());
 return o.id;
end $$;

-- Marking someone hired by hand now needs an accepted offer (accepting does it by itself).
create or replace function public.rc_stage(cand_ bigint, stage_ text, note_ text DEFAULT ''::text)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare c public.hq_candidates;
begin
 if not public.rc_can('manage') then raise exception 'You cannot manage hiring.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage in ('hired','rejected','withdrawn') then raise exception 'This candidate''s application is closed.'; end if;
 if stage_ not in ('screening','interview','offer','hired','rejected','withdrawn') then raise exception 'Choose the next stage.'; end if;
 if stage_ = 'hired' and c.stage <> 'offer' then raise exception 'Make an offer before marking someone hired.'; end if;
 if stage_ = 'hired' and not exists (select 1 from public.hq_offers o where o.candidate_id=c.id and o.status='accepted') then raise exception 'They are marked hired when they accept the offer letter.'; end if;
 if stage_ in ('rejected','withdrawn') and char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why (kept with the record).'; end if;
 if stage_ in ('rejected','withdrawn') then
  update public.hq_offers set status='withdrawn', decline_reason=left('Application closed: '||btrim(note_),500), responded_at=now() where candidate_id=c.id and status='sent';
 end if;
 update public.hq_candidates set stage=stage_, updated_at=now(), closed_at=case when stage_ in ('hired','rejected','withdrawn') then now() end,
   notes=case when coalesce(btrim(note_),'') <> '' then left(notes||case when notes='' then '' else E'\n' end||'['||stage_||'] '||btrim(note_),2000) else notes end where id=c.id;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (c.job_id,c.id,'stage_'||stage_,jsonb_build_object('from',c.stage,'note',left(coalesce(note_,''),300)),auth.uid());
 if stage_ = 'hired' and not public.rc_can('invite') then
  perform public.nc_notify(x.id,'Send the staff invitation: '||c.name,'Hired for '||(select title from public.hq_jobs where id=c.job_id)||'. Send it from Recruitment.','Recruitment','recruitment','high')
   from public.profiles x where x.id <> auth.uid() and (x.role='admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'recruitment.invite')));
 end if;
 return c.id;
end $function$;

-- Joining: the accepted offer fills a draft contract and the HR record (hire date, end of probation).
create or replace function public.rc_onb_on_join() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare o public.hq_onboarding; f public.hq_offers; jt text;
begin
 if new.status = 'accepted' and old.status is distinct from 'accepted' and new.accepted_by is not null then
  for o in select h.* from public.hq_onboarding h join public.hq_candidates c on c.id=h.candidate_id where c.invite_id=new.id and h.status='open' and h.profile_id is null loop
   if not exists (select 1 from public.hq_onboarding x where x.profile_id=new.accepted_by and x.status='open') then
    update public.hq_onboarding set profile_id=new.accepted_by, updated_at=now() where id=o.id;
   end if;
   insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (o.candidate_id,'onboard_joined',jsonb_build_object('onboarding',o.id),new.accepted_by);
   if o.created_by is not null then perform public.nc_notify(o.created_by,o.name||' joined HQ','Carry on with their onboarding checklist in Recruitment.','Recruitment','recruitment','normal'); end if;
  end loop;
  begin
   select f2.* into f from public.hq_offers f2 join public.hq_candidates c on c.id=f2.candidate_id where c.invite_id=new.id and f2.status='accepted' order by f2.id desc limit 1;
   if found and exists (select 1 from public.employee_records r where r.profile_id=new.accepted_by) then
    jt := (select j.employment_type from public.hq_jobs j join public.hq_candidates c on c.job_id=j.id where c.id=f.candidate_id);
    if not exists (select 1 from public.employment_contracts k where k.profile_id=new.accepted_by and k.status in ('draft','active')) then
     insert into public.employment_contracts(profile_id,title,contract_type,starts_on,status,currency,pay_amount,pay_frequency,notes,created_by,updated_by)
      values (new.accepted_by, f.title, coalesce(jt,'permanent'), f.start_on, 'draft', f.currency, f.pay_amount, f.pay_frequency,
       left('From the accepted offer of ' || to_char(f.created_at,'FMDD Mon YYYY') || '. Probation: ' || f.probation_months || ' months. Annual leave: ' || f.leave_days || ' working days.', 2000), f.created_by, f.created_by);
    end if;
    update public.employee_records set hire_date=coalesce(hire_date, f.start_on),
      confirmation_date=coalesce(confirmation_date, case when f.probation_months > 0 then (f.start_on + make_interval(months => f.probation_months))::date end),
      job_title=coalesce(nullif(job_title,''), f.title), updated_at=now()
     where profile_id=new.accepted_by;
   end if;
  exception when others then raise warning 'Offer details not carried to the contract: %', sqlerrm;
  end;
 end if;
 return new;
end $function$;

create or replace function public.rc_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); v boolean := public.rc_can('view'); m boolean := public.rc_can('manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'owner',public.is_admin(),'can_view',v,'can_manage',public.rc_can('manage'),
  'jobs',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',j.id,'title',j.title,'department_id',j.department_id,'department',(select name from public.departments where id=j.department_id),
      'position_id',j.position_id,'position',(select title from public.positions where id=j.position_id),'employment_type',j.employment_type,'location',j.location,'description',j.description,
      'openings',j.openings,'requirements',to_jsonb(public.pk_lines((select x.requirements from public.positions x where x.id=j.position_id),20)),'status',j.status,'closes_on',j.closes_on,'created_at',j.created_at,
      'counts',(select jsonb_object_agg(stage,n) from (select stage,count(*) n from public.hq_candidates where job_id=j.id group by stage) s)) order by (j.status='open') desc, j.created_at desc),'[]'::jsonb) from public.hq_jobs j) else '[]'::jsonb end,
  'candidates',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'job_id',c.job_id,'job',(select title from public.hq_jobs where id=c.job_id),'name',c.name,'email',c.email,'phone',c.phone,
      'requirements',to_jsonb(public.pk_lines((select x.requirements from public.positions x join public.hq_jobs jj on jj.position_id=x.id where jj.id=c.job_id),20)),'source',c.source,'cv_link',c.cv_link,'notes',c.notes,'stage',c.stage,'invited',c.invite_id is not null,
      'offer',case when v then (select jsonb_build_object('id',o.id,'status',case when o.status='sent' and o.expires_on < current_date then 'expired' else o.status end,
          'currency',o.currency,'pay',o.pay_amount,'frequency',o.pay_frequency,'start_on',o.start_on,'probation',o.probation_months,'leave_days',o.leave_days,
          'expires_on',o.expires_on,'token',case when m then o.token end,'accepted_name',o.accepted_name,'responded_at',o.responded_at,'reason',o.decline_reason,'recorded',o.recorded_by is not null,'created_at',o.created_at)
        from public.hq_offers o where o.candidate_id=c.id order by o.id desc limit 1) end,'created_at',c.created_at,'updated_at',c.updated_at,'purged',c.purged_at is not null,
      'interviews',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'starts_at',i.starts_at,'ends_at',i.ends_at,'video',i.video,'meeting_url',i.meeting_url,'location',i.location,'status',i.status,
          'panel',(select coalesce(jsonb_agg(jsonb_build_object('id',p.profile_id,'name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.profile_id),
              'scored',exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=p.profile_id))),'[]'::jsonb) from public.hq_interview_panel p where p.interview_id=i.id),
          'scores',case when v then (select coalesce(jsonb_agg(jsonb_build_object('by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=s.interviewer),
              'skills',s.skills,'experience',s.experience,'attitude',s.attitude,'communication',s.communication,'recommendation',s.recommendation,'comment',s.comment,'req_scores',s.req_scores)),'[]'::jsonb) from public.hq_scorecards s where s.interview_id=i.id)
            else (select coalesce(jsonb_agg(jsonb_build_object('by','You','recommendation',s.recommendation)),'[]'::jsonb) from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=me) end,
          'mine',exists (select 1 from public.hq_interview_panel p where p.interview_id=i.id and p.profile_id=me),
          'scored_by_me',exists (select 1 from public.hq_scorecards s where s.interview_id=i.id and s.interviewer=me)) order by i.starts_at),'[]'::jsonb) from public.hq_interviews i where i.candidate_id=c.id),
      'avg',(select round(avg((s.skills+s.experience+s.attitude+s.communication)/4.0),1) from public.hq_scorecards s join public.hq_interviews i on i.id=s.interview_id where i.candidate_id=c.id))
      order by c.updated_at desc),'[]'::jsonb)
     from public.hq_candidates c where v or public.rc_on_panel(c.id)),
  'departments',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name) order by name),'[]'::jsonb) from public.departments where coalesce(is_active,true)) else '[]'::jsonb end,
  'positions',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'department_id',p.department_id,'empty',not exists (select 1 from public.position_assignments a where a.position_id=p.id and (a.ends_on is null or a.ends_on >= current_date))) order by p.title),'[]'::jsonb) from public.positions p where p.is_active) else '[]'::jsonb end,
  'staff',case when v then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb) from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)) else '[]'::jsonb end,
  'events',case when v then (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'candidate',(select name from public.hq_candidates where id=e.candidate_id),
      'actor',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_recruit_events order by created_at desc limit 30) e) else '[]'::jsonb end);
end $$;

create or replace function public.rc_invite(cand_ bigint, work_local_ text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.hq_candidates; j public.hq_jobs; inv public.staff_invites; dep bigint; why text; hired int;
begin
 if not (public.is_admin() or public.rc_can('invite')) then raise exception 'Only the owner, or HR with the invitation right, sends staff invitations.' using errcode='42501'; end if;
 select * into c from public.hq_candidates where id=cand_ for update; if not found or c.purged_at is not null then raise exception 'Candidate not found.'; end if;
 if c.stage <> 'hired' then raise exception 'Mark the candidate hired first.'; end if;
 if not exists (select 1 from public.hq_offers o where o.candidate_id=c.id and o.status='accepted') then raise exception 'They need to accept the offer letter first.'; end if;
 if c.invite_id is not null then raise exception 'An invitation was already sent. Use Send again under Invitations.'; end if;
 if c.email = '' then raise exception 'Add the candidate''s email first.'; end if;
 select * into j from public.hq_jobs where id=c.job_id;
 if j.department_id is null and j.position_id is null then raise exception 'Set the job''s department or position first.'; end if;
 dep := coalesce(j.department_id, (select department_id from public.positions where id=j.position_id));
 why := public.rc_invite_blocker(j.position_id, dep);
 if why is not null then
  raise exception '%', why using errcode='42501';
 end if;
 insert into public.staff_invites(name,email,phone,department_id,position_id,title,invited_by,work_local)
  values (left(c.name,120),c.email,nullif(left(c.phone,40),''),j.department_id,j.position_id,left(j.title,80),auth.uid(),nullif(lower(btrim(coalesce(work_local_,''))),'')) returning * into inv;
 update public.hq_candidates set invite_id=inv.id, updated_at=now() where id=c.id;
 select count(*) into hired from public.hq_candidates where job_id=j.id and stage='hired';
 if hired >= j.openings then update public.hq_jobs set status='closed', updated_at=now() where id=j.id; end if;
 insert into public.hq_recruit_events(job_id,candidate_id,event_type,detail,actor) values (j.id,c.id,'invited',jsonb_build_object('invite',inv.id),auth.uid());
 if not public.is_admin() then
  perform public.gov_log('recruitment.invite','allowed','warning',null,jsonb_build_object('candidate',c.id,'job',j.id,'position',j.position_id,'department',dep,'invite',inv.id),null,null,'Staff invitation for a hired candidate');
  perform public.nc_notify(x.id,'Staff invitation sent: '||c.name,'Sent by '||coalesce((select nullif(name,'') from public.profiles where id=auth.uid()),'HR')||' for '||j.title||'.','Recruitment','recruitment','normal')
   from public.profiles x where x.role='admin';
 end if;
 return jsonb_build_object('invite_id',inv.id,'token',inv.token,'email',inv.email,'work_email',public.invite_work_email(inv));
end $$;

revoke all on function public.rc_offer_money(text,numeric,text), public.rc_offer_accept_do(public.hq_offers,text,uuid) from public, anon, authenticated;
revoke all on function public.rc_offer_make(bigint,numeric,text,text,date,int,int,date), public.rc_offer_record(bigint,text), public.rc_offer_withdraw(bigint,text),
  public.offer_info(text), public.offer_respond(text,boolean,text,text) from public;
grant execute on function public.rc_offer_make(bigint,numeric,text,text,date,int,int,date), public.rc_offer_record(bigint,text), public.rc_offer_withdraw(bigint,text) to authenticated;
grant execute on function public.offer_info(text), public.offer_respond(text,boolean,text,text) to anon, authenticated;
