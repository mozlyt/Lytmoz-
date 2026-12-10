-- Suggested additions to PR #17 (tested on the private copy only)
do $$ declare t text; begin
  foreach t in array array['owner_vision_versions','owner_vision_events','owner_objectives','owner_objective_events','owner_decisions','owner_decision_events'] loop
    -- 1. Writes need the authenticator code when the owner has switched that on (Phase 1 rule).
    execute format('alter policy %I on public.%I with check ((select public.is_admin()) and (select public.owner_mfa_satisfied()) and %s = (select auth.uid()))',
      t || '_insert', t, case when t like '%events' then 'actor_id' else 'created_by' end);
    -- 2. Every write goes into the existing append-only activity log, like 34 other tables.
    execute format('create trigger %I after insert on public.%I for each row execute function public.log_activity()', 'log_' || t, t);
  end loop; end $$;
