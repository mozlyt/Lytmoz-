-- Joining details (25 Dec 2026). The owner chose this as the next company basic after the offer letter.
--  1. The new person fills in their joining details under "My first days": Ghana Card number (also their tax number,
--     TIN, since April 2021 per the Ghana Revenue Authority), SSNIT number, date of birth, home address, an emergency
--     contact and how they are paid (bank account or Mobile Money), and uploads a photo of their Ghana Card.
--  2. Saving ticks the checklist step "Joining details filled in". HR then checks the real card in person and ticks
--     "Ghana Card checked in person"; changing the card number afterwards asks for a new check.
--  3. Only the person, HR (Recruitment manage right) and the owner see the details. HR sees the last 4 digits of ID and
--     account numbers; opening a full number is recorded. The card photo sits in a private bucket.
--  4. Payslips show where the pay goes (masked), so Payroll does not ask again.

create table public.hq_joining_details(
 profile_id uuid primary key references public.profiles(id) on delete cascade,
 ghana_card text not null check (ghana_card ~ '^GHA-[0-9]{9}-[0-9]$'),
 ssnit text check (ssnit is null or ssnit ~ '^[A-Z][0-9]{12}$'),
 date_of_birth date not null check (date_of_birth between date '1930-01-01' and current_date - interval '15 years'),
 home_address text not null check (char_length(btrim(home_address)) between 5 and 300),
 emergency_name text not null check (char_length(btrim(emergency_name)) between 2 and 120),
 emergency_relation text not null check (char_length(btrim(emergency_relation)) between 2 and 60),
 emergency_phone text not null check (emergency_phone ~ '^\+?[0-9]{9,15}$'),
 pay_method text not null check (pay_method in ('bank','momo')),
 bank_name text check (bank_name is null or char_length(bank_name) between 2 and 80),
 bank_branch text check (bank_branch is null or char_length(bank_branch) <= 80),
 account_name text check (account_name is null or char_length(account_name) between 2 and 120),
 account_number text check (account_number is null or account_number ~ '^[0-9]{6,20}$'),
 momo_network text check (momo_network is null or momo_network in ('MTN','Telecel','AirtelTigo')),
 momo_number text check (momo_number is null or momo_number ~ '^0[0-9]{9}$'),
 card_path text check (card_path is null or char_length(card_path) <= 300),
 submitted_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 id_checked_at timestamptz,
 id_checked_by uuid references public.profiles(id) on delete set null,
 check ((pay_method='bank' and bank_name is not null and account_name is not null and account_number is not null)
     or (pay_method='momo' and momo_network is not null and momo_number is not null)));
alter table public.hq_joining_details enable row level security;
revoke all on public.hq_joining_details from public, anon, authenticated;

-- Every time someone opens a full number, it is kept here.
create table public.hq_joining_views(
 id bigint generated always as identity primary key,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 viewer uuid references public.profiles(id) on delete set null,
 field text not null check (field in ('ghana_card','ssnit','account_number','momo_number')),
 at timestamptz not null default now());
alter table public.hq_joining_views enable row level security;
revoke all on public.hq_joining_views from public, anon, authenticated;

-- Private bucket for the card photo: each person writes only in their own folder; HR and the owner can read.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values ('hq-staff-files','hq-staff-files',false,5242880,array['image/jpeg','image/png','image/webp','application/pdf'])
 on conflict (id) do nothing;
create or replace function public.jd_hr() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_admin() or public.rc_can('manage')
$$;
create policy "staff files upload own" on storage.objects for insert to authenticated
 with check (bucket_id='hq-staff-files' and (storage.foldername(name))[1] = auth.uid()::text and public.is_staff());
create policy "staff files read own or hr" on storage.objects for select to authenticated
 using (bucket_id='hq-staff-files' and ((storage.foldername(name))[1] = auth.uid()::text or public.jd_hr()));
create policy "staff files delete own" on storage.objects for delete to authenticated
 using (bucket_id='hq-staff-files' and (storage.foldername(name))[1] = auth.uid()::text);

create or replace function public.jd_mask(v text) returns text language sql immutable set search_path='' as $$
 select case when v is null or v = '' then null else '•••' || right(v, 4) end
$$;

-- The two checklist steps, for a person's open checklist.
create or replace function public.jd_onb_tick(person uuid, key_ text, by_ uuid, value_ text) returns void language plpgsql security definer set search_path='' as $$
declare o bigint;
begin
 select h.id into o from public.hq_onboarding h where h.status='open' and public.rc_onb_person(h)=person order by h.id desc limit 1;
 if o is null then return; end if;
 if not exists (select 1 from public.hq_onboarding_items where onboarding_id=o and key=key_) then
  insert into public.hq_onboarding_items(onboarding_id,key,label,sort,auto)
   values (o,key_,case key_ when 'joining' then 'Joining details filled in (ID, tax, pay, emergency contact)' else 'Ghana Card checked in person' end,case key_ when 'joining' then 45 else 50 end,key_='joining');
 end if;
 update public.hq_onboarding_items set done_at=case when by_ is null and key_='documents' then null else now() end,
   done_by=case when key_='documents' then by_ else person end, value=coalesce(value_,'') where onboarding_id=o and key=key_;
end $$;

-- The person's own details (full numbers: they are theirs).
create or replace function public.jd_mine() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); d public.hq_joining_details;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into d from public.hq_joining_details where profile_id=me;
 if not found then return jsonb_build_object('submitted',false); end if;
 return jsonb_build_object('submitted',true,'ghana_card',d.ghana_card,'ssnit',d.ssnit,'date_of_birth',d.date_of_birth,'home_address',d.home_address,
  'emergency_name',d.emergency_name,'emergency_relation',d.emergency_relation,'emergency_phone',d.emergency_phone,'pay_method',d.pay_method,
  'bank_name',d.bank_name,'bank_branch',d.bank_branch,'account_name',d.account_name,'account_number',d.account_number,'momo_network',d.momo_network,'momo_number',d.momo_number,
  'has_card',d.card_path is not null,'card_path',d.card_path,'submitted_at',d.submitted_at,'updated_at',d.updated_at,'id_checked',d.id_checked_at is not null);
end $$;

create or replace function public.jd_save(ghana_card_ text, ssnit_ text, date_of_birth_ date, home_address_ text, emergency_name_ text, emergency_relation_ text, emergency_phone_ text,
  pay_method_ text, bank_name_ text, bank_branch_ text, account_name_ text, account_number_ text, momo_network_ text, momo_number_ text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); old public.hq_joining_details; card text := upper(btrim(coalesce(ghana_card_,''))); ss text := nullif(upper(regexp_replace(coalesce(ssnit_,''),'\s','','g')),'');
 ph text := regexp_replace(coalesce(emergency_phone_,''),'[\s-]','','g'); acct text := nullif(regexp_replace(coalesce(account_number_,''),'[\s-]','','g'),'');
 mm text := nullif(regexp_replace(coalesce(momo_number_,''),'[\s-]','','g'),''); recheck boolean;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if card !~ '^GHA-[0-9]{9}-[0-9]$' then raise exception 'Enter the Ghana Card number as it is printed, like GHA-123456789-0.'; end if;
 if ss is not null and ss !~ '^[A-Z][0-9]{12}$' then raise exception 'The SSNIT number is one letter and 12 digits, like C123456789012. Leave it empty if you have none yet.'; end if;
 if date_of_birth_ is null or date_of_birth_ > current_date - interval '15 years' or date_of_birth_ < date '1930-01-01' then raise exception 'Check your date of birth.'; end if;
 if char_length(btrim(coalesce(home_address_,''))) < 5 then raise exception 'Enter your home address.'; end if;
 if char_length(btrim(coalesce(emergency_name_,''))) < 2 or char_length(btrim(coalesce(emergency_relation_,''))) < 2 then raise exception 'Enter your emergency contact and how they are related to you.'; end if;
 if ph !~ '^\+?[0-9]{9,15}$' then raise exception 'Enter your emergency contact''s phone number.'; end if;
 if pay_method_ = 'bank' then
  if char_length(btrim(coalesce(bank_name_,''))) < 2 or char_length(btrim(coalesce(account_name_,''))) < 2 or coalesce(acct,'') !~ '^[0-9]{6,20}$' then raise exception 'Enter the bank, the name on the account and the account number (digits only).'; end if;
  mm := null;
 elsif pay_method_ = 'momo' then
  if coalesce(momo_network_,'') not in ('MTN','Telecel','AirtelTigo') or coalesce(mm,'') !~ '^0[0-9]{9}$' then raise exception 'Choose the Mobile Money network and enter the 10-digit number, like 0241234567.'; end if;
  acct := null;
 else raise exception 'Choose how you are paid: bank account or Mobile Money.'; end if;
 select * into old from public.hq_joining_details where profile_id=me;
 recheck := found and old.id_checked_at is not null and old.ghana_card <> card;
 insert into public.hq_joining_details as d(profile_id,ghana_card,ssnit,date_of_birth,home_address,emergency_name,emergency_relation,emergency_phone,pay_method,bank_name,bank_branch,account_name,account_number,momo_network,momo_number)
  values (me,card,ss,date_of_birth_,btrim(home_address_),btrim(emergency_name_),btrim(emergency_relation_),ph,pay_method_,
   case when pay_method_='bank' then btrim(bank_name_) end, case when pay_method_='bank' then nullif(btrim(coalesce(bank_branch_,'')),'') end,
   case when pay_method_='bank' then btrim(account_name_) end, acct, case when pay_method_='momo' then momo_network_ end, mm)
 on conflict (profile_id) do update set ghana_card=excluded.ghana_card, ssnit=excluded.ssnit, date_of_birth=excluded.date_of_birth, home_address=excluded.home_address,
   emergency_name=excluded.emergency_name, emergency_relation=excluded.emergency_relation, emergency_phone=excluded.emergency_phone, pay_method=excluded.pay_method,
   bank_name=excluded.bank_name, bank_branch=excluded.bank_branch, account_name=excluded.account_name, account_number=excluded.account_number,
   momo_network=excluded.momo_network, momo_number=excluded.momo_number, updated_at=now(),
   id_checked_at=case when d.ghana_card <> excluded.ghana_card then null else d.id_checked_at end,
   id_checked_by=case when d.ghana_card <> excluded.ghana_card then null else d.id_checked_by end;
 perform public.jd_onb_tick(me,'joining',null,'');
 if recheck then perform public.jd_onb_tick(me,'documents',null,''); end if;
 if old.profile_id is not null then
  perform public.nc_notify(x.id, coalesce((select nullif(name,'') from public.profiles where id=me),'A staff member') || ' changed their joining details',
   case when recheck then 'Their Ghana Card number changed. Check the card again in person.' when old.pay_method is distinct from pay_method_ or old.account_number is distinct from acct or old.momo_number is distinct from mm then 'Where their pay goes has changed. Confirm it with them before the next payroll.' else 'Open their checklist in Recruitment to see what changed.' end,
   'Recruitment','recruitment', case when recheck or old.pay_method is distinct from pay_method_ or old.account_number is distinct from acct or old.momo_number is distinct from mm then 'high' else 'normal' end)
  from public.profiles x where x.id <> me and (x.role='admin' or (public.is_active_staff_profile(x.id) and public.gov_effective(x.id,'recruitment.manage')));
 end if;
 return jsonb_build_object('saved',true,'recheck',recheck);
end $$;

create or replace function public.jd_card_set(path_ text) returns boolean language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid();
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if path_ is null or split_part(path_,'/',1) <> me::text or path_ ~ '\.\.' or char_length(path_) > 300 then raise exception 'That file is not yours.'; end if;
 if not exists (select 1 from storage.objects where bucket_id='hq-staff-files' and name=path_) then raise exception 'Upload the photo first.'; end if;
 update public.hq_joining_details set card_path=path_, updated_at=now() where profile_id=me;
 if not found then raise exception 'Save your joining details first, then add the photo.'; end if;
 return true;
end $$;

-- What HR sees: last 4 digits only, plus the photo path to open it from the private bucket.
create or replace function public.jd_view(person uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d public.hq_joining_details;
begin
 if auth.uid() is null or not (public.jd_hr() or person = auth.uid()) then raise exception 'Only HR and the owner can see joining details.' using errcode='42501'; end if;
 select * into d from public.hq_joining_details where profile_id=person;
 if not found then return jsonb_build_object('submitted',false); end if;
 return jsonb_build_object('submitted',true,'name',(select coalesce(nullif(name,''),email) from public.profiles where id=person),
  'ghana_card',public.jd_mask(d.ghana_card),'ssnit',public.jd_mask(d.ssnit),'date_of_birth',d.date_of_birth,'home_address',d.home_address,
  'emergency_name',d.emergency_name,'emergency_relation',d.emergency_relation,'emergency_phone',d.emergency_phone,'pay_method',d.pay_method,
  'bank_name',d.bank_name,'bank_branch',d.bank_branch,'account_name',d.account_name,'account_number',public.jd_mask(d.account_number),
  'momo_network',d.momo_network,'momo_number',public.jd_mask(d.momo_number),'card_path',d.card_path,'submitted_at',d.submitted_at,'updated_at',d.updated_at,
  'id_checked_at',d.id_checked_at,'id_checked_by',(select coalesce(nullif(name,''),email) from public.profiles where id=d.id_checked_by));
end $$;

create or replace function public.jd_reveal(person uuid, field_ text) returns text language plpgsql security definer set search_path='' as $$
declare v text;
begin
 if auth.uid() is null or not public.jd_hr() then raise exception 'Only HR and the owner can open full numbers.' using errcode='42501'; end if;
 if field_ not in ('ghana_card','ssnit','account_number','momo_number') then raise exception 'Choose a number to open.'; end if;
 execute format('select %I from public.hq_joining_details where profile_id=$1', field_) into v using person;
 if v is null then return null; end if;
 insert into public.hq_joining_views(profile_id,viewer,field) values (person,auth.uid(),field_);
 return v;
end $$;

create or replace function public.jd_check(person uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.jd_hr() then raise exception 'Only HR and the owner check IDs.' using errcode='42501'; end if;
 if person = auth.uid() and not public.is_admin() then raise exception 'Someone else checks your own ID.'; end if;
 update public.hq_joining_details set id_checked_at=now(), id_checked_by=auth.uid() where profile_id=person;
 if not found then raise exception 'They have not filled in their joining details yet.'; end if;
 perform public.jd_onb_tick(person,'documents',auth.uid(),'');
 return true;
end $$;

-- New checklists get both steps.
create or replace function public.rc_onb_create(cand_ bigint, profile_ uuid, name_ text, title_ text, start_on_ date)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare oid_ bigint;
begin
 insert into public.hq_onboarding(candidate_id,profile_id,name,job_title,start_on,created_by)
  values (cand_,profile_,left(btrim(name_),120),left(coalesce(title_,''),120),start_on_,auth.uid()) returning id into oid_;
 insert into public.hq_onboarding_items(onboarding_id,key,label,sort,auto) values
  (oid_,'email','Company email created (enter the address)',40,false),
  (oid_,'joining','Joining details filled in (ID, tax, pay, emergency contact)',45,true),
  (oid_,'documents','Ghana Card checked in person',50,false),
  (oid_,'welcome','First-day welcome and HQ tour',60,false),
  (oid_,'training','Training assigned in Learning & Skills',70,false),
  (oid_,'equipment','Phone, laptop or tools handed over',80,false);
 insert into public.hq_recruit_events(candidate_id,event_type,detail,actor) values (cand_,'onboard_started',jsonb_build_object('onboarding',oid_,'profile',profile_),auth.uid());
 return oid_;
end $function$;

-- Open checklists made before today get the new step and the clearer wording.
update public.hq_onboarding_items set label='Ghana Card checked in person' where key='documents' and done_at is null
 and onboarding_id in (select id from public.hq_onboarding where status='open');
insert into public.hq_onboarding_items(onboarding_id,key,label,sort,auto)
 select o.id,'joining','Joining details filled in (ID, tax, pay, emergency contact)',45,true from public.hq_onboarding o
 where o.status='open' and not exists (select 1 from public.hq_onboarding_items i where i.onboarding_id=o.id and i.key='joining');

-- The checklist tells each person whether their details are in, and HR whether the card was checked.
create or replace function public.jd_status(person uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select case when person is null then null else (select jsonb_build_object('submitted',true,'id_checked',d.id_checked_at is not null,'has_card',d.card_path is not null,'pay_method',d.pay_method)
   from public.hq_joining_details d where d.profile_id=person) end
$$;

-- Payslips show where the pay goes, masked.
create or replace function public.pr_slip_json(s public.hq_payslips) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',s.id,'run_id',s.run_id,'profile_id',s.profile_id,'name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=s.profile_id),
  'job_title',s.job_title,'basic',s.basic,'basis',s.basis,'gross',s.gross,'deductions',s.deductions,'employer',s.employer,'net',s.net,
  'paid_at',s.paid_at,'pay_ref',s.pay_ref,
  'pay_to',(select case d.pay_method when 'bank' then d.bank_name || ' ' || public.jd_mask(d.account_number) else d.momo_network || ' Mobile Money ' || public.jd_mask(d.momo_number) end
     from public.hq_joining_details d where d.profile_id=s.profile_id),
  'items',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'kind',i.kind,'label',i.label,'amount',i.amount,'rule',i.rule_id is not null) order by i.kind, i.id),'[]'::jsonb) from public.hq_payslip_items i where i.payslip_id=s.id))
$$;

-- Each checklist says whether the person's joining details are in and their card checked.
create or replace function public.rc_onboard_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); m boolean := public.rc_can('manage');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',m,'can_invite',public.is_admin() or public.rc_can('invite'),'mail_domain',public.mail_domain(),
  'can_assets',m and (public.is_admin() or public.has_permission('fixedassets.manage')),
  'assets',case when m and (public.is_admin() or public.has_permission('fixedassets.manage')) then (select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'reference',a.reference,'name',a.name,'category',a.category) order by a.category, a.name),'[]'::jsonb)
     from public.hq_fixed_assets a where a.status='active' and (a.holder is null or not public.is_active_staff_profile(a.holder))) else '[]'::jsonb end,
  'onboarding',(select coalesce(jsonb_agg(x order by (x->>'status')='open' desc, x->>'start_on' nulls last, (x->>'id')::bigint desc),'[]'::jsonb) from (
    select jsonb_build_object('id',o.id,'name',o.name,'job_title',o.job_title,'start_on',o.start_on,'status',o.status,'note',o.note,'company_email',o.company_email,
      'candidate_id',o.candidate_id,'mine',who=me,'created_at',o.created_at,'closed_at',o.closed_at,'close_note',o.close_note,
      'invite',case when o.candidate_id is null then 'not_needed' else coalesce((select i.status from public.hq_candidates c join public.staff_invites i on i.id=c.invite_id where c.id=o.candidate_id),'not_sent') end,
      'can_invite_reason',case when m and o.candidate_id is not null then (select public.rc_invite_blocker(j.position_id, coalesce(j.department_id,(select department_id from public.positions where id=j.position_id)))
          from public.hq_candidates c join public.hq_jobs j on j.id=c.job_id where c.id=o.candidate_id and c.invite_id is null) end,
      'joined',who is not null and public.is_active_staff_profile(who),
      'profile_id',case when m or who=me then who end,
      'joining',public.jd_status(who),
      'contract',case when who is null then 'none' when exists (select 1 from public.employment_contracts k where k.profile_id=who and k.status='active') then 'active'
                      when exists (select 1 from public.employment_contracts k where k.profile_id=who and k.status='draft') then 'draft' else 'none' end,
      'open_steps',public.rc_onb_open_steps(o.id),
      'items',(select coalesce(jsonb_agg(jsonb_build_object('id',it.id,'key',it.key,'label',it.label,'done',it.done_at is not null,'done_at',it.done_at,'value',it.value,'auto',it.auto,'ref_kind',it.ref_kind,'ref_id',it.ref_id,
          'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=it.done_by)) order by it.sort, it.id),'[]'::jsonb) from public.hq_onboarding_items it where it.onboarding_id=o.id)) x
    from public.hq_onboarding o cross join lateral (select public.rc_onb_person(o) who) w
    where m or w.who = me) s),
  'staff',case when m then (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
     from public.profiles p where p.role <> 'admin' and public.is_active_staff_profile(p.id)
       and not exists (select 1 from public.hq_onboarding o where o.status='open' and public.rc_onb_person(o)=p.id)) else '[]'::jsonb end);
end $$;

revoke all on function public.jd_onb_tick(uuid,text,uuid,text), public.jd_status(uuid), public.jd_mask(text) from public, anon, authenticated;
revoke all on function public.jd_mine(), public.jd_save(text,text,date,text,text,text,text,text,text,text,text,text,text,text), public.jd_card_set(text),
  public.jd_view(uuid), public.jd_reveal(uuid,text), public.jd_check(uuid), public.jd_hr() from public, anon;
grant execute on function public.jd_mine(), public.jd_save(text,text,date,text,text,text,text,text,text,text,text,text,text,text), public.jd_card_set(text),
  public.jd_view(uuid), public.jd_reveal(uuid,text), public.jd_check(uuid), public.jd_hr() to authenticated;
