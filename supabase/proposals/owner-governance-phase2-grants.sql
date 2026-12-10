-- App 01 Phase 2: tighten table rights on the six governance tables.
-- Supabase gives every new public table ALL rights (including TRUNCATE) to anon and authenticated by default.
-- TRUNCATE skips row-level security and the append-only triggers, so remove everything and grant back only what is used.
revoke all on public.owner_vision_versions, public.owner_vision_events, public.owner_objectives,
  public.owner_objective_events, public.owner_decisions, public.owner_decision_events from anon, authenticated;
grant select, insert on public.owner_vision_versions, public.owner_vision_events, public.owner_objectives,
  public.owner_objective_events, public.owner_decisions, public.owner_decision_events to authenticated;
revoke all on function public.owner_vision_activation_guard(), public.owner_governance_reject_mutation() from public, anon, authenticated;
