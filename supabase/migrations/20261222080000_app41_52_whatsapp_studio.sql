-- Apps 41 WhatsApp and 52 Studio. Additive: new permissions, one table and checked functions; nothing existing changes.
-- WhatsApp (free version): HQ does not send or receive WhatsApp messages itself, because that needs Meta's paid
--   WhatsApp Business service. Instead, Open WhatsApp opens a chat with the client on the phone (a wa.me link), and each
--   conversation is logged against the client here, next to their chat and email log. An entry is never edited or
--   deleted; a wrong one is voided with a reason. Needs whatsapp.log or the owner.
-- Studio: one read-only place that shows HQ's own figures and, for each connected business (MOZLYT today), the figures
--   and lists that business's door lets this person read. Studio never changes anything: it calls only the door's read
--   actions (summary and list), never an action that changes something, and never MOZLYT's database directly. A business
--   connected later appears here by itself. Needs studio.view or the owner.

begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('whatsapp.log','Read and log WhatsApp conversations with clients',41,'sensitive'),
 ('studio.view','See HQ''s figures and the connected businesses in Studio',52,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- =====================================================================================================
-- App 41 WhatsApp: conversation log
-- =====================================================================================================
create table public.hq_whatsapp_log(
 id bigint generated always as identity primary key,
 client_id uuid not null references public.profiles(id) on delete restrict,
 direction text not null check(direction in ('sent','received')),
 phone text not null check(phone ~ '^[0-9]{9,15}$'),
 summary text not null check(char_length(btrim(summary)) between 1 and 5000),
 occurred_at timestamptz not null default now(),
 logged_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp(),
 voided_at timestamptz, voided_by uuid references public.profiles(id) on delete set null,
 void_reason text check(void_reason is null or char_length(void_reason) between 3 and 300)
);
create index hq_whatsapp_log_client_idx on public.hq_whatsapp_log(client_id,occurred_at desc);
alter table public.hq_whatsapp_log enable row level security;
revoke all on public.hq_whatsapp_log from public,anon,authenticated;
-- an entry is never deleted, and the only change allowed is voiding it once
create or replace function public.hq_whatsapp_log_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'The WhatsApp log is kept: void a wrong entry instead.'; end if;
 if old.voided_at is not null then raise exception 'This entry is already voided.'; end if;
 if (new.client_id,new.direction,new.phone,new.summary,new.occurred_at,new.logged_by,new.created_at)
    is distinct from (old.client_id,old.direction,old.phone,old.summary,old.occurred_at,old.logged_by,old.created_at)
    or new.voided_at is null then raise exception 'A logged conversation cannot be changed, only voided.'; end if;
 return new;
end $$;
create trigger hq_whatsapp_log_guard before update or delete on public.hq_whatsapp_log for each row execute function public.hq_whatsapp_log_guard();
create trigger log_hq_whatsapp_log after insert or update on public.hq_whatsapp_log for each row execute function public.log_activity();

create or replace function public.wa_can() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=41 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),41::smallint)
   and public.has_permission('whatsapp.log')))
$$;

-- a phone number as WhatsApp wants it: digits only, with the country code (a leading 0 becomes Ghana's 233)
create or replace function public.wa_digits(phone_ text) returns text language sql immutable set search_path='' as $$
 select case when d ~ '^0[0-9]{9}$' then '233'||substr(d,2) else d end
   from (select regexp_replace(coalesce(phone_,''),'[^0-9]','','g') d) x
$$;

-- every client, with their WhatsApp number, how many conversations are logged and the latest one; and one client's log
create or replace function public.whatsapp_context(client_ uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.wa_can() then raise exception 'You cannot open the WhatsApp log.' using errcode='42501'; end if;
 if client_ is not null and not exists(select 1 from public.profiles where id=client_ and role='client') then raise exception 'Choose a client.'; end if;
 return jsonb_build_object('me',auth.uid(),'owner',public.is_admin(),
  'clients',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),'email',p.email,
     'phone',nullif(public.wa_digits(p.phone),''),'prefers_whatsapp',coalesce(p.contact_pref,'whatsapp')='whatsapp',
     'logged',(select count(*) from public.hq_whatsapp_log l where l.client_id=p.id and l.voided_at is null),
     'last_at',(select max(l.occurred_at) from public.hq_whatsapp_log l where l.client_id=p.id and l.voided_at is null))
     order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role='client'),
  'log',case when client_ is null then '[]'::jsonb else (select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'direction',l.direction,'phone',l.phone,
     'summary',l.summary,'occurred_at',l.occurred_at,'mine',l.logged_by=auth.uid(),
     'logged_by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=l.logged_by),
     'voided_at',l.voided_at,'void_reason',l.void_reason,
     'voided_by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=l.voided_by)) order by l.occurred_at desc, l.id desc),'[]'::jsonb)
     from public.hq_whatsapp_log l where l.client_id=client_) end);
end $$;

create or replace function public.whatsapp_log_add(client_ uuid,direction_ text,phone_ text,summary_ text,occurred_at_ timestamptz default null) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; at_ timestamptz:=coalesce(occurred_at_,now()); ph text:=public.wa_digits(phone_);
begin
 if not public.wa_can() then raise exception 'You cannot log WhatsApp conversations.' using errcode='42501'; end if;
 if not exists(select 1 from public.profiles where id=client_ and role='client') then raise exception 'Choose a client.'; end if;
 if direction_ not in ('sent','received') then raise exception 'Say whether you wrote to the client or the client wrote to you.'; end if;
 if ph !~ '^[0-9]{9,15}$' then raise exception 'Give the WhatsApp number with the country code, for example 233538729743.'; end if;
 if char_length(btrim(coalesce(summary_,''))) not between 1 and 5000 then raise exception 'Write what was said (up to 5,000 characters).'; end if;
 if at_ > now()+interval '5 minutes' then raise exception 'That time is in the future.'; end if;
 if at_ < now()-interval '2 years' then raise exception 'That date is more than two years ago.'; end if;
 insert into public.hq_whatsapp_log(client_id,direction,phone,summary,occurred_at)
  values(client_,direction_,ph,btrim(summary_),at_) returning id into out_id;
 return out_id;
end $$;

create or replace function public.whatsapp_log_void(id_ bigint,reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare l public.hq_whatsapp_log%rowtype;
begin
 if not public.wa_can() then raise exception 'You cannot change the WhatsApp log.' using errcode='42501'; end if;
 select * into l from public.hq_whatsapp_log where id=id_ for update;
 if not found then raise exception 'That entry does not exist.'; end if;
 if l.voided_at is not null then raise exception 'This entry is already voided.'; end if;
 if l.logged_by is distinct from auth.uid() and not public.is_admin() then raise exception 'Only the person who logged it or the owner can void it.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(reason_,''))) not between 3 and 300 then raise exception 'Give a short reason (3 to 300 characters).'; end if;
 update public.hq_whatsapp_log set voided_at=now(),voided_by=auth.uid(),void_reason=btrim(reason_) where id=id_;
 perform public.gov_log('whatsapp_log.voided','allowed','info',null,jsonb_build_object('app_no',41,'entry_id',id_),null,null,left(btrim(reason_),500));
 return id_;
end $$;

-- =====================================================================================================
-- App 52 Studio: one read-only view of HQ and the connected businesses
-- =====================================================================================================
create or replace function public.st_can() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=52 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),52::smallint)
   and public.has_permission('studio.view')))
$$;

-- HQ's own figures, counted here (only counts and totals, never people's details), and the connected businesses this
-- person may read through the door. Reading the businesses themselves happens in the browser through biz-bridge,
-- with the read actions only.
create or replace function public.studio_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.st_can() then raise exception 'You cannot open Studio.' using errcode='42501'; end if;
 return jsonb_build_object('owner',public.is_admin(),'at',now(),
  'hq',jsonb_build_array(
   jsonb_build_object('key','clients','label','Clients','value',(select count(*) from public.profiles where role='client')),
   jsonb_build_object('key','staff','label','Active staff','value',(select count(*) from public.staff where status='active')),
   jsonb_build_object('key','leads_new','label','New consultations','value',(select count(*) from public.leads where status='new')),
   jsonb_build_object('key','requests_open','label','Open service requests','value',(select count(*) from public.service_requests where status in ('new','quoted','accepted'))),
   jsonb_build_object('key','projects_active','label','Active projects','value',(select count(*) from public.projects where status='active')),
   jsonb_build_object('key','changes_open','label','Open change requests','value',(select count(*) from public.change_requests where status='open')),
   jsonb_build_object('key','tickets_open','label','Open helpdesk tickets','value',(select count(*) from public.support_tickets where status in ('new','open','waiting_client'))),
   jsonb_build_object('key','payments_pending','label','Payments to check','value',(select count(*) from public.payments where status='pending')),
   jsonb_build_object('key','subscriptions_active','label','Active subscriptions','value',(select count(*) from public.subscriptions where status='active')),
   jsonb_build_object('key','work_open','label','Open connected work','value',(select count(*) from public.wr_cards where open))),
  'due',(select coalesce(jsonb_agg(jsonb_build_object('currency',x.currency,'invoices',x.n,'cents',x.cents) order by x.currency),'[]'::jsonb)
     from (select upper(coalesce(i.currency,'')) currency,count(*) n,sum(greatest(i.amount_cents-coalesce(i.paid_cents,0),0)) cents
             from public.invoices i where i.status='due' group by 1) x),
  'businesses',(select coalesce(jsonb_agg(jsonb_build_object('key',b.key,'name',b.name,'enabled',b.enabled,
     'ready',b.door_url is not null and b.door_public_key is not null and b.secret_id is not null,
     'summary',b.description->'summary'->>'fn' is not null,
     'parts',(select coalesce(jsonb_agg(jsonb_build_object('part',p.part,'label',p.label,'id_field',p.item_map->>'id',
        'title',p.item_map->>'title','status',p.item_map->>'status','amount',p.item_map->>'amount','at',p.item_map->>'at',
        'show',coalesce(p.item_map->'show','[]'::jsonb)) order by p.part),'[]'::jsonb)
        from public.business_parts p where p.business=b.key and public.bz_can(b.key,p.part))) order by b.name),'[]'::jsonb)
     from public.connected_businesses b));
end $$;

-- ---------- function access ----------
revoke all on function public.hq_whatsapp_log_guard() from public,anon,authenticated;
revoke all on function public.wa_can(),public.wa_digits(text),public.whatsapp_context(uuid),public.whatsapp_log_add(uuid,text,text,text,timestamptz),
 public.whatsapp_log_void(bigint,text),public.st_can(),public.studio_context() from public,anon;
grant execute on function public.wa_can(),public.wa_digits(text),public.whatsapp_context(uuid),public.whatsapp_log_add(uuid,text,text,text,timestamptz),
 public.whatsapp_log_void(bigint,text),public.st_can(),public.studio_context() to authenticated;

commit;
