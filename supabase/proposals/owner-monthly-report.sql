-- PROPOSAL ONLY — App 01 Phase 2: monthly owner report.
-- One read-only function. Builds on owner-governance-phase2-proposal.sql (+ additions).
-- Creates no tables and changes no data. Apply only with the owner's separate production approval.

create or replace function public.owner_monthly_report(month_ date default current_date)
returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  m_from date := date_trunc('month', coalesce(month_, current_date))::date;
  m_to   date := (date_trunc('month', coalesce(month_, current_date)) + interval '1 month')::date;  -- exclusive
  r jsonb;
begin
  if not (select public.is_admin()) then raise exception 'Only the owner can open the monthly report.'; end if;

  with
  -- Latest status of each objective comes only from recorded status events (never guessed from activity).
  obj as (
    select o.id, o.title, o.target_date, o.accountable_profile_id,
      coalesce((select e.status from public.owner_objective_events e
                 where e.objective_id = o.id and e.status is not null and e.created_at < m_to
                 order by e.event_seq desc limit 1), 'not_started') as status
    from public.owner_objectives o where o.created_at < m_to
  ),
  vis_active as (
    select v.id, v.title, e.created_at as activated_at
    from public.owner_vision_events e join public.owner_vision_versions v on v.id = e.vision_version_id
    where e.event_type = 'activated' and e.created_at < m_to
      and not exists (select 1 from public.owner_vision_events l where l.vision_version_id = e.vision_version_id
                        and l.event_seq > e.event_seq and l.event_type in ('superseded','withdrawn') and l.created_at < m_to)
    order by e.event_seq desc limit 1
  )
  select jsonb_build_object(
    'period', jsonb_build_object('from', m_from, 'to', m_to - 1),
    'vision', jsonb_build_object(
      'active', (select to_jsonb(a) from vis_active a),
      'changes_this_month', (select count(*) from public.owner_vision_events where created_at >= m_from and created_at < m_to)),
    'objectives', jsonb_build_object(
      'total', (select count(*) from obj),
      'by_status', coalesce((select jsonb_object_agg(status, n) from (select status, count(*) n from obj group by status) s), '{}'::jsonb),
      'overdue', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'target_date', target_date) order by target_date)
                   from obj where target_date < least(m_to, current_date + 1) and status not in ('completed','cancelled')), '[]'::jsonb),
      'without_accountable_person', (select count(*) from obj where accountable_profile_id is null),
      'updates_this_month', (select count(*) from public.owner_objective_events where created_at >= m_from and created_at < m_to)),
    'decisions', jsonb_build_object(
      'recorded_this_month', (select count(*) from public.owner_decisions where decided_at >= m_from and decided_at < m_to),
      'reversed_or_superseded_this_month', (select count(*) from public.owner_decision_events
                   where event_type in ('reversed','superseded') and created_at >= m_from and created_at < m_to),
      'reviews_due', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'review_on', review_on) order by review_on)
                   from public.owner_decisions where review_on < m_to and decided_at < m_to
                   and not exists (select 1 from public.owner_decision_events e where e.decision_id = owner_decisions.id
                                     and e.event_type in ('reviewed','reversed','superseded','completed') and e.created_at::date >= owner_decisions.review_on - 30)), '[]'::jsonb),
      'follow_ups_due_this_month', (select count(*) from public.owner_decision_events
                   where event_type = 'follow_up_added' and due_on >= m_from and due_on < m_to)),
    -- Live operations snapshot from Phase 1 (only meaningful for the current month).
    'operations_now', case when m_to > current_date and m_from <= current_date then public.owner_health() else null end,
    'generated_at', now()
  ) into r;
  return r;
end $$;

revoke all on function public.owner_monthly_report(date) from public, anon;
grant execute on function public.owner_monthly_report(date) to authenticated;
