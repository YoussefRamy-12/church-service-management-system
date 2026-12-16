-- Service module feature flags. This migration is additive: it does not alter
-- shared authorization helpers or remove any module data.
--
-- FUTURE MODULE-KEY MIGRATION CHECKLIST (update all four locations):
-- 1. Add the key to service_features_feature_key_check above.
-- 2. Add the key to private.seed_service_features() so newly inserted services
--    receive it before later AFTER INSERT triggers run.
-- 3. Add the key to the existing-services backfill below.
-- 4. Add the key to public.set_service_features() v_registered and update its
--    dependency rules whenever the new key has prerequisites or dependants.

CREATE TABLE public.service_features (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
  feature_key text NOT NULL,
  enabled boolean NOT NULL DEFAULT true,
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  CONSTRAINT service_features_service_key_unique UNIQUE (service_id, feature_key),
  CONSTRAINT service_features_feature_key_check CHECK (
    feature_key IN (
      'attendance', 'follow_up', 'reports', 'weekly_prep',
      'spiritual_notebook', 'export', 'graduation', 'points_store',
      'pos', 'season_reset'
    )
  )
);

CREATE INDEX service_features_service_enabled_idx
  ON public.service_features(service_id, enabled);

ALTER TABLE public.service_features ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.service_features FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.service_features TO authenticated;
GRANT ALL ON TABLE public.service_features TO service_role;

CREATE POLICY service_features_read
  ON public.service_features
  FOR SELECT TO authenticated
  USING (
    (SELECT public.is_active_system_admin())
    OR (SELECT private.can_access_service(service_id))
  );

CREATE OR REPLACE FUNCTION private.is_feature_enabled(
  p_service_id uuid,
  p_key text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT sf.enabled
    FROM public.service_features sf
    WHERE sf.service_id = p_service_id
      AND sf.feature_key = p_key
  ), false);
$function$;

REVOKE ALL ON FUNCTION private.is_feature_enabled(uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_feature_enabled(uuid, text)
  TO authenticated, service_role;

CREATE OR REPLACE FUNCTION private.seed_service_features()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.service_features(service_id, feature_key, enabled)
  VALUES
    (NEW.id, 'attendance', true),
    (NEW.id, 'follow_up', true),
    (NEW.id, 'reports', true),
    (NEW.id, 'weekly_prep', true),
    (NEW.id, 'spiritual_notebook', true),
    (NEW.id, 'export', true),
    (NEW.id, 'graduation', true),
    (NEW.id, 'points_store', true),
    (NEW.id, 'pos', true),
    (NEW.id, 'season_reset', true)
  ON CONFLICT (service_id, feature_key) DO NOTHING;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.seed_service_features()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER services_000_seed_service_features
  AFTER INSERT ON public.services
  FOR EACH ROW EXECUTE FUNCTION private.seed_service_features();

-- Existing services are explicitly initialized to enabled; a missing row is
-- fail-closed. Any future module-key migration must backfill that key here too.
INSERT INTO public.service_features(service_id, feature_key, enabled)
SELECT s.id, f.feature_key, true
FROM public.services s
CROSS JOIN (VALUES
  ('attendance'), ('follow_up'), ('reports'), ('weekly_prep'),
  ('spiritual_notebook'), ('export'), ('graduation'), ('points_store'),
  ('pos'), ('season_reset')
) AS f(feature_key)
ON CONFLICT (service_id, feature_key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.get_service_features(p_service_id uuid)
RETURNS TABLE(feature_key text, enabled boolean, updated_at timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (
       (SELECT private.is_user_super_admin((SELECT auth.uid())))
       OR (SELECT private.can_access_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'service_features_read_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT sf.feature_key, sf.enabled, sf.updated_at
  FROM public.service_features sf
  WHERE sf.service_id = p_service_id
  ORDER BY sf.feature_key;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_service_features(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_service_features(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_service_features(
  p_service_id uuid,
  p_features jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_registered text[] := ARRAY[
    'attendance', 'follow_up', 'reports', 'weekly_prep',
    'spiritual_notebook', 'export', 'graduation', 'points_store',
    'pos', 'season_reset'
  ];
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       (SELECT private.is_user_super_admin((SELECT auth.uid())))
       OR (SELECT public.is_active_system_admin())
     ) THEN
    RAISE EXCEPTION 'service_features_manage_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_features_service_not_found'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_features IS NULL OR pg_catalog.jsonb_typeof(p_features) <> 'object' THEN
    RAISE EXCEPTION 'service_features_invalid_payload'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_each(p_features) item
    WHERE NOT (item.key = ANY(v_registered))
  ) THEN
    RAISE EXCEPTION 'service_features_unknown_key'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.unnest(v_registered) k(feature_key)
    WHERE NOT (p_features ? k.feature_key)
  ) THEN
    RAISE EXCEPTION 'service_features_missing_key'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_each(p_features) item
    WHERE pg_catalog.jsonb_typeof(item.value) <> 'boolean'
  ) THEN
    RAISE EXCEPTION 'service_features_value_must_be_boolean'
      USING ERRCODE = '22023';
  END IF;

  -- Dependency groups are OR-groups: points_store needs at least one
  -- supported point source (currently Spiritual Notebook; bonus_points may
  -- be registered by a future migration).
  IF (p_features ->> 'pos')::boolean
     AND NOT (p_features ->> 'points_store')::boolean THEN
    RAISE EXCEPTION 'service_features_dependency_pos_requires_points_store'
      USING ERRCODE = '23514';
  END IF;

  IF (p_features ->> 'season_reset')::boolean
     AND NOT (p_features ->> 'points_store')::boolean THEN
    RAISE EXCEPTION 'service_features_dependency_season_reset_requires_points_store'
      USING ERRCODE = '23514';
  END IF;

  IF (p_features ->> 'points_store')::boolean
     AND NOT (
       COALESCE((p_features ->> 'spiritual_notebook')::boolean, false)
       OR COALESCE((p_features ->> 'bonus_points')::boolean, false)
     ) THEN
    RAISE EXCEPTION 'service_features_dependency_points_store_requires_point_source'
      USING ERRCODE = '23514';
  END IF;

  IF (p_features ->> 'reports')::boolean
     AND NOT (p_features ->> 'attendance')::boolean THEN
    RAISE EXCEPTION 'service_features_dependency_reports_requires_attendance'
      USING ERRCODE = '23514';
  END IF;

  -- Serialize edits per service and replace the complete registry atomically.
  PERFORM 1 FROM public.services s WHERE s.id = p_service_id FOR UPDATE;

  INSERT INTO public.service_features(
    service_id, feature_key, enabled, updated_by, updated_at
  )
  SELECT p_service_id, item.key, (item.value #>> '{}')::boolean,
         (SELECT auth.uid()), pg_catalog.clock_timestamp()
  FROM pg_catalog.jsonb_each(p_features) item
  ON CONFLICT (service_id, feature_key)
  DO UPDATE SET
    enabled = EXCLUDED.enabled,
    updated_by = EXCLUDED.updated_by,
    updated_at = EXCLUDED.updated_at;
END;
$function$;

REVOKE ALL ON FUNCTION public.set_service_features(uuid, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_service_features(uuid, jsonb)
  TO authenticated;

-- Restrictive module gates deliberately do not bypass for Super Admin.
CREATE POLICY spiritual_notebook_settings_feature_gate
  ON public.spiritual_notebook_settings AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')));

CREATE POLICY spiritual_notebook_categories_feature_gate
  ON public.spiritual_notebook_categories AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')));

CREATE POLICY spiritual_notebook_activities_feature_gate
  ON public.spiritual_notebook_activities AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')));

CREATE POLICY spiritual_notebook_submissions_feature_gate
  ON public.spiritual_notebook_submissions AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'spiritual_notebook')));

CREATE POLICY spiritual_notebook_submission_items_feature_gate
  ON public.spiritual_notebook_submission_items AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.spiritual_notebook_submissions sns
      WHERE sns.id = spiritual_notebook_submission_items.submission_id
        AND (SELECT private.is_feature_enabled(sns.service_id, 'spiritual_notebook'))
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.spiritual_notebook_submissions sns
      WHERE sns.id = spiritual_notebook_submission_items.submission_id
        AND (SELECT private.is_feature_enabled(sns.service_id, 'spiritual_notebook'))
    )
  );

CREATE OR REPLACE FUNCTION private.is_weekly_prep_enabled_for_lesson(
  p_weekly_lesson_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT private.is_feature_enabled(wl.service_id, 'weekly_prep')
    FROM public.weekly_lessons wl
    WHERE wl.id = p_weekly_lesson_id
  ), false);
$function$;

REVOKE ALL ON FUNCTION private.is_weekly_prep_enabled_for_lesson(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_weekly_prep_enabled_for_lesson(uuid)
  TO authenticated, service_role;

CREATE OR REPLACE FUNCTION private.is_weekly_prep_enabled_for_stage(
  p_stage_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT private.is_feature_enabled(st.service_id, 'weekly_prep')
    FROM public.stages st
    WHERE st.id = p_stage_id
  ), false);
$function$;

REVOKE ALL ON FUNCTION private.is_weekly_prep_enabled_for_stage(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_weekly_prep_enabled_for_stage(uuid)
  TO authenticated, service_role;

CREATE POLICY weekly_lessons_storage_feature_gate
  ON storage.objects AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    CASE
      WHEN bucket_id <> 'weekly-lessons' THEN true
      WHEN pg_catalog.array_length(storage.foldername(name), 1) >= 2
       AND (storage.foldername(name))[2] ~*
         '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}

CREATE POLICY weekly_lessons_feature_gate
  ON public.weekly_lessons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')));

CREATE POLICY weekly_lesson_preparations_feature_gate
  ON public.weekly_lesson_preparations AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  );

CREATE POLICY weekly_lesson_preparation_reviews_feature_gate
  ON public.weekly_lesson_preparation_reviews AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  );

ALTER TABLE public.follow_up_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY follow_up_records_feature_gate
  ON public.follow_up_records AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_cases_feature_gate
  ON public.follow_up_cases AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_case_assignments_feature_gate
  ON public.follow_up_case_assignments AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

CREATE POLICY follow_up_activities_feature_gate
  ON public.follow_up_activities AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

-- Preserve the legacy service_role-only reset RPC, but honor the same module gates.
CREATE OR REPLACE FUNCTION public.reset_points_season(p_service_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_open_season_id uuid;
  v_new_season_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;

  IF (SELECT auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role'
     AND (
       (SELECT auth.uid()) IS NULL
       OR NOT (SELECT private.is_overall_admin_for_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'service_admin_required' USING ERRCODE = '42501';
  END IF;

  SELECT ps.id INTO v_open_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_open_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(), ended_by = (SELECT auth.uid())
  WHERE id = v_open_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), (SELECT auth.uid()))
  RETURNING id INTO v_new_season_id;

  RETURN v_new_season_id;
END;
$function$;

-- Preserve the legacy RPC's original service_role-only ACL explicitly.
REVOKE ALL ON FUNCTION public.reset_points_season(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_points_season(uuid)
  TO service_role;

CREATE POLICY points_seasons_feature_gate
  ON public.points_seasons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_transactions_feature_gate
  ON public.points_transactions AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_store_operators_feature_gate
  ON public.points_store_operators AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_season_resets_feature_gate
  ON public.points_season_resets AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

CREATE POLICY points_reset_attempts_feature_gate
  ON public.points_reset_attempts AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

-- Reports use shared student records, but this report-specific directory RPC is gated.
CREATE OR REPLACE FUNCTION public.get_service_student_report_directory(
  p_service_id uuid
)
RETURNS TABLE (
  membership_id uuid,
  student_id uuid,
  service_id uuid,
  class_id uuid,
  enrollment_date timestamptz,
  membership_status text,
  student_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'attendance') THEN
    RAISE EXCEPTION 'module_disabled:attendance' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'reports') THEN
    RAISE EXCEPTION 'module_disabled:reports' USING ERRCODE = '55000';
  END IF;

  IF NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    ss.id,
    ss.student_id,
    ss.service_id,
    ss.class_id,
    ss.enrollment_date,
    ss.status,
    s.name
  FROM public.service_students AS ss
  JOIN public.students AS s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.status NOT IN ('pending', 'rejected')
    AND ss.class_id IS NOT NULL
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (SELECT private.can_access_class(ss.class_id))
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_spiritual_notebook(
  p_service_student_id uuid,
  p_period_start date,
  p_activity_ids uuid[],
  p_bonus_points integer DEFAULT 0,
  p_bonus_reason text DEFAULT NULL,
  p_operation_id uuid DEFAULT gen_random_uuid()
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership public.service_students%rowtype;
  v_actor public.servant_profiles%rowtype;
  v_settings public.spiritual_notebook_settings%rowtype;
  v_submission_id uuid;
  v_activity_points integer;
  v_activity_ids uuid[] := coalesce(p_activity_ids, '{}'::uuid[]);
  v_bonus_points integer := coalesce(p_bonus_points, 0);
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  IF p_service_student_id IS NULL OR p_period_start IS NULL OR p_operation_id IS NULL THEN
    RAISE EXCEPTION 'required_submission_fields_missing' USING ERRCODE = '22023';
  END IF;

  SELECT ss.* INTO v_membership
  FROM public.service_students ss
  WHERE ss.id = p_service_student_id
    AND ss.status = 'active'
  FOR SHARE;

  IF v_membership.id IS NULL THEN
    RAISE EXCEPTION 'active_service_membership_not_found' USING ERRCODE = '42501';
  END IF;
  IF NOT private.is_feature_enabled(v_membership.service_id, 'spiritual_notebook') THEN
    RAISE EXCEPTION 'module_disabled:spiritual_notebook' USING ERRCODE = '55000';
  END IF;


  SELECT sp.* INTO v_actor
  FROM public.servant_profiles sp
  WHERE sp.auth_user_id = (SELECT auth.uid())
    AND sp.service_id = v_membership.service_id
    AND sp.account_status = 'active'
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  IF v_actor.role NOT IN (
    'overall_leader', 'overall_helper', 'stage_leader', 'class_leader', 'class_servant'
  ) THEN
    RAISE EXCEPTION 'role_not_allowed' USING ERRCODE = '42501';
  END IF;

  IF v_membership.class_id IS NULL
     OR NOT (SELECT private.can_access_class(v_membership.class_id)) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  IF extract(isodow FROM p_period_start) <> 5 THEN
    RAISE EXCEPTION 'invalid_period' USING ERRCODE = '22023';
  END IF;

  IF p_period_start < ((now() AT TIME ZONE 'Africa/Cairo')::date - 7)
     OR p_period_start > (now() AT TIME ZONE 'Africa/Cairo')::date THEN
    RAISE EXCEPTION 'period_out_of_range' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_settings
  FROM public.spiritual_notebook_settings
  WHERE service_id = v_membership.service_id;

  IF v_settings.service_id IS NULL THEN
    RAISE EXCEPTION 'notebook_not_configured';
  END IF;

  IF v_bonus_points < 0 OR v_bonus_points > v_settings.max_bonus_points THEN
    RAISE EXCEPTION 'invalid_bonus' USING ERRCODE = '22023';
  END IF;

  IF v_bonus_points > 0
     AND (
       NOT (v_actor.role = ANY(v_settings.bonus_roles))
       OR nullif(btrim(p_bonus_reason), '') IS NULL
     ) THEN
    RAISE EXCEPTION 'bonus_not_authorized' USING ERRCODE = '42501';
  END IF;

  IF cardinality(v_activity_ids) = 0 AND NOT v_settings.allow_zero_submissions THEN
    RAISE EXCEPTION 'activity_required' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(sum(a.points), 0) INTO v_activity_points
  FROM public.spiritual_notebook_activities a
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  IF cardinality(v_activity_ids) <> (
    SELECT count(*)
    FROM public.spiritual_notebook_activities a
    WHERE a.service_id = v_membership.service_id
      AND a.is_active
      AND a.id = ANY(v_activity_ids)
  ) THEN
    RAISE EXCEPTION 'invalid_activity_selection' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.spiritual_notebook_submissions (
    id, service_id, student_id, service_student_id, class_id_at_submission,
    period_start, period_end, period_id, submitted_by,
    activity_points, bonus_points, bonus_reason, total_points
  )
  VALUES (
    p_operation_id, v_membership.service_id, v_membership.student_id,
    v_membership.id, v_membership.class_id,
    p_period_start, p_period_start + 6,
    to_char(p_period_start, 'YYYY-MM-DD') || '_' || to_char(p_period_start + 6, 'YYYY-MM-DD'),
    v_actor.id, v_activity_points, v_bonus_points,
    nullif(btrim(p_bonus_reason), ''), v_activity_points + v_bonus_points
  )
  ON CONFLICT (service_student_id, period_start) DO NOTHING
  RETURNING id INTO v_submission_id;

  IF v_submission_id IS NULL THEN
    SELECT s.id INTO v_submission_id
    FROM public.spiritual_notebook_submissions s
    WHERE s.service_student_id = v_membership.id
      AND s.period_start = p_period_start;

    IF v_submission_id <> p_operation_id THEN
      RAISE EXCEPTION 'already_submitted' USING ERRCODE = '23505';
    END IF;
    RETURN v_submission_id;
  END IF;

  INSERT INTO public.spiritual_notebook_submission_items (
    submission_id, activity_id, activity_name_snapshot,
    points_snapshot, category_name_snapshot
  )
  SELECT v_submission_id, a.id, a.name, a.points, c.name
  FROM public.spiritual_notebook_activities a
  LEFT JOIN public.spiritual_notebook_categories c
    ON c.id = a.category_id
   AND c.service_id = a.service_id
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  RETURN v_submission_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.review_weekly_preparation(
  p_lesson_id uuid, p_servant_profile_id uuid, p_action text, p_note text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_stage_id uuid;
  v_service_id uuid;
  v_preparer_service_id uuid;
  v_reviewer_id uuid;
  v_current_status text;
  v_trimmed_note text;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('approved', 'needs_revision') THEN RAISE EXCEPTION 'invalid_action'; END IF;
  v_trimmed_note := btrim(coalesce(p_note, ''));
  IF p_action = 'needs_revision' AND v_trimmed_note = '' THEN RAISE EXCEPTION 'feedback_required'; END IF;
  SELECT wl.stage_id INTO v_stage_id FROM public.weekly_lessons wl WHERE wl.id = p_lesson_id;
  IF v_stage_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_not_found'; END IF;
  SELECT st.service_id INTO v_service_id FROM public.stages st WHERE st.id = v_stage_id;
  IF v_service_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_service_not_found'; END IF;
  IF NOT private.is_feature_enabled(v_service_id, 'weekly_prep') THEN
    RAISE EXCEPTION 'module_disabled:weekly_prep' USING ERRCODE = '55000';
  END IF;

  SELECT sp.service_id INTO v_preparer_service_id FROM public.servant_profiles sp WHERE sp.id = p_servant_profile_id;
  IF v_preparer_service_id IS NULL OR v_preparer_service_id <> v_service_id THEN RAISE EXCEPTION 'preparation_service_mismatch'; END IF;
  SELECT sp.id INTO v_reviewer_id FROM public.servant_profiles sp
    WHERE sp.auth_user_id = (SELECT auth.uid()) AND sp.service_id = v_service_id AND sp.account_status = 'active' LIMIT 1;
  IF v_reviewer_id IS NULL THEN RAISE EXCEPTION 'reviewer_not_found'; END IF;
  IF v_reviewer_id = p_servant_profile_id THEN RAISE EXCEPTION 'self_review_forbidden'; END IF;
  IF NOT coalesce((SELECT public.is_active_system_admin()), false)
     AND NOT (SELECT private.can_manage_weekly_stage(v_stage_id)) THEN RAISE EXCEPTION 'unauthorized_scope'; END IF;
  SELECT p.status INTO v_current_status FROM public.weekly_lesson_preparations p
    WHERE p.weekly_lesson_id = p_lesson_id AND p.servant_profile_id = p_servant_profile_id FOR UPDATE;
  IF v_current_status IS NULL THEN RAISE EXCEPTION 'preparation_not_found'; END IF;
  IF v_current_status <> 'submitted' THEN RAISE EXCEPTION 'invalid_state_transition: current status is %', v_current_status; END IF;
  INSERT INTO public.weekly_lesson_preparation_reviews
    (id, weekly_lesson_id, servant_profile_id, reviewer_id, action, note, reviewed_at)
  VALUES (gen_random_uuid(), p_lesson_id, p_servant_profile_id, v_reviewer_id, p_action, nullif(v_trimmed_note, ''), now());
  UPDATE public.weekly_lesson_preparations
  SET status = p_action, prepared = (p_action = 'approved'), reviewed_at = now(),
      reviewed_by = v_reviewer_id, review_note = nullif(v_trimmed_note, ''), updated_at = now()
  WHERE weekly_lesson_id = p_lesson_id AND servant_profile_id = p_servant_profile_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_student_points_balance(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN v_balance;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_transaction_history(
  p_service_id uuid,
  p_student_id uuid,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS TABLE (
  id uuid,
  season_id uuid,
  transaction_type text,
  points integer,
  source_type text,
  source_id uuid,
  operation_id uuid,
  description text,
  metadata jsonb,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.season_id, pt.transaction_type, pt.points,
         pt.source_type, pt.source_id, pt.operation_id,
         pt.description, pt.metadata, pt.created_at
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100)
  OFFSET GREATEST(COALESCE(p_offset, 0), 0);
END;
$function$;

CREATE OR REPLACE FUNCTION public.grant_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_operator_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_grant_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.servant_profiles sp
    WHERE sp.service_id = p_service_id
      AND sp.auth_user_id = p_user_id
      AND sp.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'target_must_be_active_servant_in_service'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.points_store_operators(service_id, user_id, granted_by)
  VALUES (p_service_id, p_user_id, (SELECT auth.uid()))
  ON CONFLICT (service_id, user_id) WHERE revoked_at IS NULL
  DO NOTHING
  RETURNING id INTO v_operator_id;

  IF v_operator_id IS NULL THEN
    SELECT pso.id INTO v_operator_id
    FROM public.points_store_operators pso
    WHERE pso.service_id = p_service_id
      AND pso.user_id = p_user_id
      AND pso.revoked_at IS NULL;
  END IF;

  RETURN v_operator_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.revoke_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_revoke_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.points_store_operators pso
  SET revoked_at = pg_catalog.clock_timestamp(),
      revoked_by = (SELECT auth.uid())
  WHERE pso.service_id = p_service_id
    AND pso.user_id = p_user_id
    AND pso.revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'active_points_store_operator_not_found'
      USING ERRCODE = 'P0002';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_lookup_student(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_status text;
  v_name text;
  v_class_name text;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, ss.status, s.name, c.name
  INTO v_membership_id, v_status, v_name, v_class_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  LEFT JOIN public.classes c ON c.id = ss.class_id AND c.service_id = ss.service_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'display_name', v_name,
    'class_name', v_class_name,
    'membership_status', v_status,
    'balance', v_balance
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_spend_points(
  p_service_id uuid,
  p_student_id uuid,
  p_amount integer,
  p_operation_id uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_membership_id uuid;
  v_status text;
  v_student_name text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_transaction_id uuid;
  v_created_at timestamptz;
  v_existing public.points_transactions%ROWTYPE;
  v_note text := NULLIF(pg_catalog.btrim(p_note), '');
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0
     OR p_amount > (SELECT private.points_store_max_spend_amount()) THEN
    RAISE EXCEPTION 'invalid_points_amount'
      USING ERRCODE = '22023',
            DETAIL = pg_catalog.format('amount must be between 1 and %s',
              (SELECT private.points_store_max_spend_amount()));
  END IF;
  IF p_operation_id IS NULL THEN
    RAISE EXCEPTION 'operation_id_required' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.length(COALESCE(v_note, '')) > 200 THEN
    RAISE EXCEPTION 'points_store_note_too_long' USING ERRCODE = '22023';
  END IF;

  -- Serialize all spends for this wallet, then coordinate with season reset.
  SELECT ss.id, ss.status, s.name
  INTO v_membership_id, v_status, v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id
  FOR UPDATE OF ss;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  -- Return the exact original response for a byte-for-byte equivalent retry.
  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND pt.season_id = v_season_id;

  IF v_balance < p_amount THEN
    RAISE EXCEPTION 'insufficient_points'
      USING ERRCODE = 'P0001',
            DETAIL = pg_catalog.format('available=%s requested=%s', v_balance, p_amount);
  END IF;

  v_new_balance := v_balance - p_amount;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_membership_id, v_season_id, 'spend', p_amount,
    p_operation_id, COALESCE(v_note, 'POS sale'),
    pg_catalog.jsonb_build_object(
      'note', v_note,
      'student_id', p_student_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (service_id, operation_id) DO NOTHING
  RETURNING id, created_at INTO v_transaction_id, v_created_at;

  IF v_transaction_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF NOT FOUND
       OR v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_transaction_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_undo_spend(
  p_service_id uuid,
  p_spend_transaction_id uuid,
  p_operation_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_spend public.points_transactions%ROWTYPE;
  v_existing public.points_transactions%ROWTYPE;
  v_membership_status text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_refund_id uuid;
  v_created_at timestamptz;
  v_student_name text;
  v_existing_refund_id uuid;
  v_is_service_admin boolean;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL
     OR p_spend_transaction_id IS NULL
     OR p_operation_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT pt.* INTO v_spend
  FROM public.points_transactions pt
  WHERE pt.id = p_spend_transaction_id
    AND pt.service_id = p_service_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'spend_transaction_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_spend.transaction_type <> 'spend' THEN
    RAISE EXCEPTION 'transaction_is_not_a_spend' USING ERRCODE = '22023';
  END IF;

  -- Lock the wallet row first, then share-lock the season so a reset cannot
  -- close the spend's season while this refund is being committed.
  SELECT ss.status INTO v_membership_status
  FROM public.service_students ss
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_membership_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL OR v_season_id <> v_spend.season_id THEN
    RAISE EXCEPTION 'spend_season_is_closed' USING ERRCODE = '55000';
  END IF;

  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'refund'
       OR v_existing.source_type <> 'points_spend_refund'
       OR v_existing.source_id <> p_spend_transaction_id
       OR v_existing.service_student_id <> v_spend.service_student_id
       OR v_existing.points <> v_spend.points
       OR v_existing.performed_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', v_existing.metadata ->> 'student_name',
      'created_at', v_existing.created_at
    );
  END IF;

  v_is_service_admin := (SELECT private.is_overall_admin_for_service(p_service_id));
  IF NOT v_is_service_admin THEN
    IF v_user_id IS DISTINCT FROM v_spend.performed_by THEN
      RAISE EXCEPTION 'only_original_cashier_or_service_admin_can_undo'
        USING ERRCODE = '42501';
    END IF;
    IF v_spend.created_at < pg_catalog.clock_timestamp()
         - (SELECT private.points_store_undo_window()) THEN
      RAISE EXCEPTION 'pos_undo_window_expired' USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT pt.id INTO v_existing_refund_id
  FROM public.points_transactions pt
  WHERE pt.source_type = 'points_spend_refund'
    AND pt.source_id = p_spend_transaction_id;

  IF v_existing_refund_id IS NOT NULL THEN
    RAISE EXCEPTION 'spend_already_refunded' USING ERRCODE = '23505';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_spend.service_student_id
    AND pt.season_id = v_season_id;

  v_new_balance := v_balance + v_spend.points;

  SELECT s.name INTO v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_spend.service_student_id, v_season_id, 'refund', v_spend.points,
    'points_spend_refund', p_spend_transaction_id, p_operation_id,
    'POS spend refund',
    pg_catalog.jsonb_build_object(
      'spend_transaction_id', p_spend_transaction_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (source_type, source_id) DO NOTHING
  RETURNING id, created_at INTO v_refund_id, v_created_at;

  IF v_refund_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF FOUND
       AND v_existing.transaction_type = 'refund'
       AND v_existing.source_type = 'points_spend_refund'
       AND v_existing.source_id = p_spend_transaction_id
       AND v_existing.service_student_id = v_spend.service_student_id
       AND v_existing.points = v_spend.points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
        'student_display_name', v_existing.metadata ->> 'student_name',
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'spend_already_refunded_or_operation_id_conflict'
      USING ERRCODE = '23505';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_refund_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_my_pos_transactions(
  p_service_id uuid,
  p_limit integer DEFAULT 50
)
RETURNS TABLE (
  transaction_id uuid,
  transaction_type text,
  points integer,
  student_display_name text,
  note text,
  created_at timestamptz,
  source_id uuid,
  is_refunded boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.transaction_type, pt.points,
         s.name,
         NULLIF(pt.metadata ->> 'note', ''),
         pt.created_at,
         pt.source_id,
         CASE
           WHEN pt.transaction_type = 'spend' THEN EXISTS (
             SELECT 1
             FROM public.points_transactions refund
             WHERE refund.service_id = pt.service_id
               AND refund.transaction_type = 'refund'
               AND refund.source_type = 'points_spend_refund'
               AND refund.source_id = pt.id
           )
           ELSE false
         END
  FROM public.points_transactions pt
  JOIN public.service_students ss
    ON ss.id = pt.service_student_id AND ss.service_id = pt.service_id
  JOIN public.students s ON s.id = ss.student_id
  WHERE pt.service_id = p_service_id
    AND pt.performed_by = (SELECT auth.uid())
    AND pt.transaction_type IN ('spend', 'refund')
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 50);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_seasons(
  p_service_id uuid
)
RETURNS TABLE (
  id uuid,
  started_at timestamptz,
  ended_at timestamptz,
  is_current boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT ps.id, ps.started_at, ps.ended_at, ps.ended_at IS NULL
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
  ORDER BY ps.started_at DESC, ps.id DESC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_analytics(
  p_service_id uuid,
  p_metric text,
  p_season_id uuid DEFAULT NULL,
  p_all_seasons boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_season_id uuid;
  v_started_at timestamptz;
  v_ended_at timestamptz;
  v_result jsonb;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  IF p_metric IS NULL OR p_metric NOT IN ('earned', 'spent', 'balance') THEN
    RAISE EXCEPTION 'points_analytics_invalid_metric'
      USING ERRCODE = '22023';
  END IF;

  IF p_metric = 'balance' AND COALESCE(p_all_seasons, false) THEN
    RAISE EXCEPTION 'points_analytics_balance_all_seasons_not_allowed'
      USING ERRCODE = '22023';
  END IF;

  IF COALESCE(p_all_seasons, false) THEN
    SELECT
      pg_catalog.min(ps.started_at),
      CASE
        WHEN pg_catalog.bool_or(ps.ended_at IS NULL) THEN NULL
        ELSE pg_catalog.max(ps.ended_at)
      END
    INTO v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id;
  ELSE
    SELECT ps.id, ps.started_at, ps.ended_at
    INTO v_season_id, v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id
      AND (
        (p_season_id IS NOT NULL AND ps.id = p_season_id)
        OR (p_season_id IS NULL AND ps.ended_at IS NULL)
      )
    ORDER BY ps.started_at DESC, ps.id DESC
    LIMIT 1;

    IF p_season_id IS NOT NULL AND v_season_id IS NULL THEN
      RAISE EXCEPTION 'points_analytics_season_not_found'
        USING ERRCODE = 'P0002';
    END IF;
  END IF;

  /*
   * Population assumption: every active service_students membership is one
   * observation, including memberships with no ledger rows (value zero).
   * This makes mean, median, quartiles, and the histogram describe the active
   * roster rather than only students who have earned or spent points.
   */
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
  ),
  ledger_totals AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::numeric
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::numeric AS earned,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'spend'
      ), 0)::numeric
      - COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'refund'
      ), 0)::numeric AS spent
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND (
        COALESCE(p_all_seasons, false)
        OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
      )
      AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
    GROUP BY pt.service_student_id
  ),
  student_metrics AS (
    SELECT
      am.membership_id,
      am.display_name,
      am.class_name,
      COALESCE(lt.earned, 0)::numeric AS earned,
      COALESCE(lt.spent, 0)::numeric AS spent,
      CASE p_metric
        WHEN 'earned' THEN COALESCE(lt.earned, 0)::numeric
        WHEN 'spent' THEN COALESCE(lt.spent, 0)::numeric
        ELSE COALESCE(lt.earned, 0)::numeric
             - COALESCE(lt.spent, 0)::numeric
      END AS metric_value
    FROM active_members am
    LEFT JOIN ledger_totals lt ON lt.membership_id = am.membership_id
  ),
  summary AS (
    SELECT
      pg_catalog.count(*)::integer AS members_count,
      CASE WHEN p_metric = 'balance'
        THEN pg_catalog.count(*) FILTER (WHERE sm.metric_value > 0)::integer
        ELSE 0 END AS positive_balance_members_count,
      COALESCE(pg_catalog.sum(sm.metric_value), 0)::numeric AS total,
      COALESCE(pg_catalog.round(pg_catalog.avg(sm.metric_value), 1), 0)::numeric AS mean,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.5)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS median,
      COALESCE(pg_catalog.min(sm.metric_value), 0)::numeric AS min_value,
      COALESCE(pg_catalog.max(sm.metric_value), 0)::numeric AS max_value,
      COALESCE(pg_catalog.max(sm.metric_value) - pg_catalog.min(sm.metric_value), 0)::numeric AS range_value,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.25)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q1,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.75)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q3,
      COALESCE(pg_catalog.round(pg_catalog.stddev_pop(sm.metric_value), 1), 0)::numeric AS stddev
    FROM student_metrics sm
  ),
  bucket_config AS (
    SELECT
      CASE
        WHEN s.members_count = 0 THEN 0
        WHEN s.min_value = s.max_value THEN 1
        ELSE 10
      END AS bucket_count,
      s.min_value,
      s.max_value
    FROM summary s
  ),
  bucket_ranges AS (
    SELECT
      gs.bucket_index,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.min_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * gs.bucket_index
      END AS bucket_from,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.max_value
        WHEN gs.bucket_index = 9 THEN bc.max_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * (gs.bucket_index + 1)
      END AS bucket_to
    FROM bucket_config bc
    CROSS JOIN LATERAL pg_catalog.generate_series(
      0, bc.bucket_count - 1
    ) AS gs(bucket_index)
  ),
  histogram AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'from', br.bucket_from,
          'to', br.bucket_to,
          'count', (
            SELECT pg_catalog.count(*)::integer
            FROM student_metrics sm
            WHERE
              CASE
                WHEN bc.bucket_count = 1 THEN
                  sm.metric_value = br.bucket_from
                WHEN br.bucket_index = 9 THEN
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value <= br.bucket_to
                ELSE
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value < br.bucket_to
              END
          )
        )
        ORDER BY br.bucket_index
      ),
      '[]'::jsonb
    ) AS buckets
    FROM bucket_ranges br
    CROSS JOIN bucket_config bc
  ),
  weekly AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'week_start', w.week_start,
          'earned', w.earned,
          'spent', w.spent
        )
        ORDER BY w.week_start
      ),
      '[]'::jsonb
    ) AS series
    FROM (
      SELECT
        pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date AS week_start,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'earn'
          ), 0)
          + COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'adjustment'
          ), 0)
        )::numeric AS earned,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'spend'
          ), 0)
          - COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'refund'
          ), 0)
        )::numeric AS spent
      FROM public.points_transactions pt
      WHERE pt.service_id = p_service_id
        AND (
          COALESCE(p_all_seasons, false)
          OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
        )
        AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
      GROUP BY pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date
    ) w
  ),
  top_students AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'display_name', ranked.display_name,
          'class_name', ranked.class_name,
          'value', ranked.metric_value
        )
        ORDER BY ranked.metric_value DESC, ranked.display_name, ranked.class_name
      ),
      '[]'::jsonb
    ) AS students
    FROM (
      SELECT sm.display_name, sm.class_name, sm.metric_value
      FROM student_metrics sm
      WHERE sm.metric_value > 0
      ORDER BY sm.metric_value DESC, sm.display_name, sm.class_name
      LIMIT 10
    ) ranked
  )
  SELECT pg_catalog.jsonb_build_object(
    'scope', pg_catalog.jsonb_build_object(
      'season_id', CASE WHEN COALESCE(p_all_seasons, false) THEN NULL ELSE v_season_id END,
      'started_at', v_started_at,
      'ended_at', v_ended_at,
      'metric', p_metric,
      'all_seasons', COALESCE(p_all_seasons, false)
    ),
    'summary', pg_catalog.jsonb_build_object(
      'members_count', summary.members_count,
      'positive_balance_members_count', summary.positive_balance_members_count,
      'total', summary.total,
      'mean', summary.mean,
      'median', summary.median,
      'min', summary.min_value,
      'max', summary.max_value,
      'range', summary.range_value,
      'q1', summary.q1,
      'q3', summary.q3,
      'stddev', summary.stddev
    ),
    'histogram', pg_catalog.jsonb_build_object('buckets', histogram.buckets),
    'weekly_series', weekly.series,
    'top_students', top_students.students
  )
  INTO v_result
  FROM summary
  CROSS JOIN histogram
  CROSS JOIN weekly
  CROSS JOIN top_students;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_cards_data(
  p_service_id uuid,
  p_class_id uuid DEFAULT NULL,
  p_student_ids uuid[] DEFAULT NULL
)
RETURNS TABLE (
  student_id uuid,
  display_name text,
  class_name text,
  balance bigint,
  earned_total bigint,
  as_of timestamptz,
  as_of_date_cairo text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_max_students CONSTANT integer := 300;
  v_row_count bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_student_ids IS NOT NULL
     AND pg_catalog.cardinality(p_student_ids) > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 student IDs may be requested per call.';
  END IF;

  -- Match get_student_points_balance: service-wide overall administrators,
  -- or servants allowed to access each student's assigned/proposed class.
  -- Unauthorized rows are filtered out rather than failing the whole request.
  SELECT pg_catalog.count(*) INTO v_row_count
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.status = 'active'
    AND (p_class_id IS NULL
         OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
    AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (
        COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
        AND (SELECT private.can_access_class(
          COALESCE(ss.class_id, ss.proposed_class_id)
        ))
      )
    );

  IF v_row_count > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 visible active students may be exported per call.';
  END IF;

  RETURN QUERY
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      ss.student_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
      AND (p_class_id IS NULL
           OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
      AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
      AND (
        (SELECT private.is_overall_admin_for_service(p_service_id))
        OR (
          COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
          AND (SELECT private.can_access_class(
            COALESCE(ss.class_id, ss.proposed_class_id)
          ))
        )
      )
  ),
  current_ledger AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::bigint
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::bigint AS earned_total,
      COALESCE(pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ), 0)::bigint AS balance
    FROM public.points_transactions pt
    JOIN public.points_seasons ps
      ON ps.id = pt.season_id
     AND ps.service_id = pt.service_id
     AND ps.ended_at IS NULL
    WHERE pt.service_id = p_service_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  )
  SELECT
    am.student_id,
    am.display_name,
    am.class_name,
    COALESCE(cl.balance, 0)::bigint,
    COALESCE(cl.earned_total, 0)::bigint,
    pg_catalog.now(),
    pg_catalog.to_char(pg_catalog.now() AT TIME ZONE 'Africa/Cairo', 'DD/MM/YYYY')
  FROM active_members am
  LEFT JOIN current_ledger cl ON cl.membership_id = am.membership_id
  ORDER BY am.class_name NULLS LAST, am.display_name, am.student_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reset_points_season_for_actor(
  p_service_id uuid,
  p_actor uuid
)
RETURNS TABLE (
  new_season_id uuid,
  students_with_balance integer,
  points_cleared bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_closed_season_id uuid;
  v_new_season_id uuid;
  v_students_with_balance integer := 0;
  v_points_cleared bigint := 0;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;
  IF p_service_id IS NULL OR p_actor IS NULL
     OR NOT private.is_points_reset_actor_for_service(p_actor, p_service_id) THEN
    RAISE EXCEPTION 'points_season_reset_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  SELECT ps.id
  INTO v_closed_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
    AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_closed_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found'
      USING ERRCODE = 'P0002';
  END IF;

  -- Capture only positive outstanding wallet balances. Spent points are already
  -- reflected in the ledger and are not restored or otherwise modified.
  SELECT
    pg_catalog.count(*) FILTER (WHERE wallet.balance > 0)::integer,
    COALESCE(pg_catalog.sum(GREATEST(wallet.balance, 0)), 0)::bigint
  INTO v_students_with_balance, v_points_cleared
  FROM (
    SELECT
      pt.service_student_id,
      pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ) AS balance
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.season_id = v_closed_season_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  ) wallet;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(),
      ended_by = p_actor
  WHERE id = v_closed_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), p_actor)
  RETURNING id INTO v_new_season_id;

  INSERT INTO public.points_season_resets (
    service_id, closed_season_id, new_season_id, performed_by,
    students_with_balance, points_cleared, source
  )
  VALUES (
    p_service_id, v_closed_season_id, v_new_season_id, p_actor,
    v_students_with_balance, v_points_cleared, 'edge_function'
  );

  RETURN QUERY SELECT
    v_new_season_id,
    v_students_with_balance,
    v_points_cleared;
END;
$function$;

      THEN private.is_weekly_prep_enabled_for_stage(
        (storage.foldername(name))[2]::uuid
      )
      ELSE false
    END
  )
  WITH CHECK (
    CASE
      WHEN bucket_id <> 'weekly-lessons' THEN true
      WHEN pg_catalog.array_length(storage.foldername(name), 1) >= 2
       AND (storage.foldername(name))[2] ~*
         '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}

CREATE POLICY weekly_lessons_feature_gate
  ON public.weekly_lessons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')));

CREATE POLICY weekly_lesson_preparations_feature_gate
  ON public.weekly_lesson_preparations AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  );

CREATE POLICY weekly_lesson_preparation_reviews_feature_gate
  ON public.weekly_lesson_preparation_reviews AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  );

ALTER TABLE public.follow_up_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY follow_up_records_feature_gate
  ON public.follow_up_records AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_cases_feature_gate
  ON public.follow_up_cases AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_case_assignments_feature_gate
  ON public.follow_up_case_assignments AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

CREATE POLICY follow_up_activities_feature_gate
  ON public.follow_up_activities AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

-- Preserve the legacy service_role-only reset RPC, but honor the same module gates.
CREATE OR REPLACE FUNCTION public.reset_points_season(p_service_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_open_season_id uuid;
  v_new_season_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;

  IF (SELECT auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role'
     AND (
       (SELECT auth.uid()) IS NULL
       OR NOT (SELECT private.is_overall_admin_for_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'service_admin_required' USING ERRCODE = '42501';
  END IF;

  SELECT ps.id INTO v_open_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_open_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(), ended_by = (SELECT auth.uid())
  WHERE id = v_open_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), (SELECT auth.uid()))
  RETURNING id INTO v_new_season_id;

  RETURN v_new_season_id;
END;
$function$;

CREATE POLICY points_seasons_feature_gate
  ON public.points_seasons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_transactions_feature_gate
  ON public.points_transactions AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_store_operators_feature_gate
  ON public.points_store_operators AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_season_resets_feature_gate
  ON public.points_season_resets AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

CREATE POLICY points_reset_attempts_feature_gate
  ON public.points_reset_attempts AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

-- Reports use shared student records, but this report-specific directory RPC is gated.
CREATE OR REPLACE FUNCTION public.get_service_student_report_directory(
  p_service_id uuid
)
RETURNS TABLE (
  membership_id uuid,
  student_id uuid,
  service_id uuid,
  class_id uuid,
  enrollment_date timestamptz,
  membership_status text,
  student_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'attendance') THEN
    RAISE EXCEPTION 'module_disabled:attendance' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'reports') THEN
    RAISE EXCEPTION 'module_disabled:reports' USING ERRCODE = '55000';
  END IF;

  IF NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    ss.id,
    ss.student_id,
    ss.service_id,
    ss.class_id,
    ss.enrollment_date,
    ss.status,
    s.name
  FROM public.service_students AS ss
  JOIN public.students AS s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.status NOT IN ('pending', 'rejected')
    AND ss.class_id IS NOT NULL
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (SELECT private.can_access_class(ss.class_id))
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_spiritual_notebook(
  p_service_student_id uuid,
  p_period_start date,
  p_activity_ids uuid[],
  p_bonus_points integer DEFAULT 0,
  p_bonus_reason text DEFAULT NULL,
  p_operation_id uuid DEFAULT gen_random_uuid()
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership public.service_students%rowtype;
  v_actor public.servant_profiles%rowtype;
  v_settings public.spiritual_notebook_settings%rowtype;
  v_submission_id uuid;
  v_activity_points integer;
  v_activity_ids uuid[] := coalesce(p_activity_ids, '{}'::uuid[]);
  v_bonus_points integer := coalesce(p_bonus_points, 0);
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  IF p_service_student_id IS NULL OR p_period_start IS NULL OR p_operation_id IS NULL THEN
    RAISE EXCEPTION 'required_submission_fields_missing' USING ERRCODE = '22023';
  END IF;

  SELECT ss.* INTO v_membership
  FROM public.service_students ss
  WHERE ss.id = p_service_student_id
    AND ss.status = 'active'
  FOR SHARE;

  IF v_membership.id IS NULL THEN
    RAISE EXCEPTION 'active_service_membership_not_found' USING ERRCODE = '42501';
  END IF;
  IF NOT private.is_feature_enabled(v_membership.service_id, 'spiritual_notebook') THEN
    RAISE EXCEPTION 'module_disabled:spiritual_notebook' USING ERRCODE = '55000';
  END IF;


  SELECT sp.* INTO v_actor
  FROM public.servant_profiles sp
  WHERE sp.auth_user_id = (SELECT auth.uid())
    AND sp.service_id = v_membership.service_id
    AND sp.account_status = 'active'
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  IF v_actor.role NOT IN (
    'overall_leader', 'overall_helper', 'stage_leader', 'class_leader', 'class_servant'
  ) THEN
    RAISE EXCEPTION 'role_not_allowed' USING ERRCODE = '42501';
  END IF;

  IF v_membership.class_id IS NULL
     OR NOT (SELECT private.can_access_class(v_membership.class_id)) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  IF extract(isodow FROM p_period_start) <> 5 THEN
    RAISE EXCEPTION 'invalid_period' USING ERRCODE = '22023';
  END IF;

  IF p_period_start < ((now() AT TIME ZONE 'Africa/Cairo')::date - 7)
     OR p_period_start > (now() AT TIME ZONE 'Africa/Cairo')::date THEN
    RAISE EXCEPTION 'period_out_of_range' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_settings
  FROM public.spiritual_notebook_settings
  WHERE service_id = v_membership.service_id;

  IF v_settings.service_id IS NULL THEN
    RAISE EXCEPTION 'notebook_not_configured';
  END IF;

  IF v_bonus_points < 0 OR v_bonus_points > v_settings.max_bonus_points THEN
    RAISE EXCEPTION 'invalid_bonus' USING ERRCODE = '22023';
  END IF;

  IF v_bonus_points > 0
     AND (
       NOT (v_actor.role = ANY(v_settings.bonus_roles))
       OR nullif(btrim(p_bonus_reason), '') IS NULL
     ) THEN
    RAISE EXCEPTION 'bonus_not_authorized' USING ERRCODE = '42501';
  END IF;

  IF cardinality(v_activity_ids) = 0 AND NOT v_settings.allow_zero_submissions THEN
    RAISE EXCEPTION 'activity_required' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(sum(a.points), 0) INTO v_activity_points
  FROM public.spiritual_notebook_activities a
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  IF cardinality(v_activity_ids) <> (
    SELECT count(*)
    FROM public.spiritual_notebook_activities a
    WHERE a.service_id = v_membership.service_id
      AND a.is_active
      AND a.id = ANY(v_activity_ids)
  ) THEN
    RAISE EXCEPTION 'invalid_activity_selection' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.spiritual_notebook_submissions (
    id, service_id, student_id, service_student_id, class_id_at_submission,
    period_start, period_end, period_id, submitted_by,
    activity_points, bonus_points, bonus_reason, total_points
  )
  VALUES (
    p_operation_id, v_membership.service_id, v_membership.student_id,
    v_membership.id, v_membership.class_id,
    p_period_start, p_period_start + 6,
    to_char(p_period_start, 'YYYY-MM-DD') || '_' || to_char(p_period_start + 6, 'YYYY-MM-DD'),
    v_actor.id, v_activity_points, v_bonus_points,
    nullif(btrim(p_bonus_reason), ''), v_activity_points + v_bonus_points
  )
  ON CONFLICT (service_student_id, period_start) DO NOTHING
  RETURNING id INTO v_submission_id;

  IF v_submission_id IS NULL THEN
    SELECT s.id INTO v_submission_id
    FROM public.spiritual_notebook_submissions s
    WHERE s.service_student_id = v_membership.id
      AND s.period_start = p_period_start;

    IF v_submission_id <> p_operation_id THEN
      RAISE EXCEPTION 'already_submitted' USING ERRCODE = '23505';
    END IF;
    RETURN v_submission_id;
  END IF;

  INSERT INTO public.spiritual_notebook_submission_items (
    submission_id, activity_id, activity_name_snapshot,
    points_snapshot, category_name_snapshot
  )
  SELECT v_submission_id, a.id, a.name, a.points, c.name
  FROM public.spiritual_notebook_activities a
  LEFT JOIN public.spiritual_notebook_categories c
    ON c.id = a.category_id
   AND c.service_id = a.service_id
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  RETURN v_submission_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.review_weekly_preparation(
  p_lesson_id uuid, p_servant_profile_id uuid, p_action text, p_note text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_stage_id uuid;
  v_service_id uuid;
  v_preparer_service_id uuid;
  v_reviewer_id uuid;
  v_current_status text;
  v_trimmed_note text;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('approved', 'needs_revision') THEN RAISE EXCEPTION 'invalid_action'; END IF;
  v_trimmed_note := btrim(coalesce(p_note, ''));
  IF p_action = 'needs_revision' AND v_trimmed_note = '' THEN RAISE EXCEPTION 'feedback_required'; END IF;
  SELECT wl.stage_id INTO v_stage_id FROM public.weekly_lessons wl WHERE wl.id = p_lesson_id;
  IF v_stage_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_not_found'; END IF;
  SELECT st.service_id INTO v_service_id FROM public.stages st WHERE st.id = v_stage_id;
  IF v_service_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_service_not_found'; END IF;
  IF NOT private.is_feature_enabled(v_service_id, 'weekly_prep') THEN
    RAISE EXCEPTION 'module_disabled:weekly_prep' USING ERRCODE = '55000';
  END IF;

  SELECT sp.service_id INTO v_preparer_service_id FROM public.servant_profiles sp WHERE sp.id = p_servant_profile_id;
  IF v_preparer_service_id IS NULL OR v_preparer_service_id <> v_service_id THEN RAISE EXCEPTION 'preparation_service_mismatch'; END IF;
  SELECT sp.id INTO v_reviewer_id FROM public.servant_profiles sp
    WHERE sp.auth_user_id = (SELECT auth.uid()) AND sp.service_id = v_service_id AND sp.account_status = 'active' LIMIT 1;
  IF v_reviewer_id IS NULL THEN RAISE EXCEPTION 'reviewer_not_found'; END IF;
  IF v_reviewer_id = p_servant_profile_id THEN RAISE EXCEPTION 'self_review_forbidden'; END IF;
  IF NOT coalesce((SELECT public.is_active_system_admin()), false)
     AND NOT (SELECT private.can_manage_weekly_stage(v_stage_id)) THEN RAISE EXCEPTION 'unauthorized_scope'; END IF;
  SELECT p.status INTO v_current_status FROM public.weekly_lesson_preparations p
    WHERE p.weekly_lesson_id = p_lesson_id AND p.servant_profile_id = p_servant_profile_id FOR UPDATE;
  IF v_current_status IS NULL THEN RAISE EXCEPTION 'preparation_not_found'; END IF;
  IF v_current_status <> 'submitted' THEN RAISE EXCEPTION 'invalid_state_transition: current status is %', v_current_status; END IF;
  INSERT INTO public.weekly_lesson_preparation_reviews
    (id, weekly_lesson_id, servant_profile_id, reviewer_id, action, note, reviewed_at)
  VALUES (gen_random_uuid(), p_lesson_id, p_servant_profile_id, v_reviewer_id, p_action, nullif(v_trimmed_note, ''), now());
  UPDATE public.weekly_lesson_preparations
  SET status = p_action, prepared = (p_action = 'approved'), reviewed_at = now(),
      reviewed_by = v_reviewer_id, review_note = nullif(v_trimmed_note, ''), updated_at = now()
  WHERE weekly_lesson_id = p_lesson_id AND servant_profile_id = p_servant_profile_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_student_points_balance(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN v_balance;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_transaction_history(
  p_service_id uuid,
  p_student_id uuid,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS TABLE (
  id uuid,
  season_id uuid,
  transaction_type text,
  points integer,
  source_type text,
  source_id uuid,
  operation_id uuid,
  description text,
  metadata jsonb,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.season_id, pt.transaction_type, pt.points,
         pt.source_type, pt.source_id, pt.operation_id,
         pt.description, pt.metadata, pt.created_at
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100)
  OFFSET GREATEST(COALESCE(p_offset, 0), 0);
END;
$function$;

CREATE OR REPLACE FUNCTION public.grant_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_operator_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_grant_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.servant_profiles sp
    WHERE sp.service_id = p_service_id
      AND sp.auth_user_id = p_user_id
      AND sp.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'target_must_be_active_servant_in_service'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.points_store_operators(service_id, user_id, granted_by)
  VALUES (p_service_id, p_user_id, (SELECT auth.uid()))
  ON CONFLICT (service_id, user_id) WHERE revoked_at IS NULL
  DO NOTHING
  RETURNING id INTO v_operator_id;

  IF v_operator_id IS NULL THEN
    SELECT pso.id INTO v_operator_id
    FROM public.points_store_operators pso
    WHERE pso.service_id = p_service_id
      AND pso.user_id = p_user_id
      AND pso.revoked_at IS NULL;
  END IF;

  RETURN v_operator_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.revoke_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_revoke_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.points_store_operators pso
  SET revoked_at = pg_catalog.clock_timestamp(),
      revoked_by = (SELECT auth.uid())
  WHERE pso.service_id = p_service_id
    AND pso.user_id = p_user_id
    AND pso.revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'active_points_store_operator_not_found'
      USING ERRCODE = 'P0002';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_lookup_student(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_status text;
  v_name text;
  v_class_name text;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, ss.status, s.name, c.name
  INTO v_membership_id, v_status, v_name, v_class_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  LEFT JOIN public.classes c ON c.id = ss.class_id AND c.service_id = ss.service_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'display_name', v_name,
    'class_name', v_class_name,
    'membership_status', v_status,
    'balance', v_balance
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_spend_points(
  p_service_id uuid,
  p_student_id uuid,
  p_amount integer,
  p_operation_id uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_membership_id uuid;
  v_status text;
  v_student_name text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_transaction_id uuid;
  v_created_at timestamptz;
  v_existing public.points_transactions%ROWTYPE;
  v_note text := NULLIF(pg_catalog.btrim(p_note), '');
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0
     OR p_amount > (SELECT private.points_store_max_spend_amount()) THEN
    RAISE EXCEPTION 'invalid_points_amount'
      USING ERRCODE = '22023',
            DETAIL = pg_catalog.format('amount must be between 1 and %s',
              (SELECT private.points_store_max_spend_amount()));
  END IF;
  IF p_operation_id IS NULL THEN
    RAISE EXCEPTION 'operation_id_required' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.length(COALESCE(v_note, '')) > 200 THEN
    RAISE EXCEPTION 'points_store_note_too_long' USING ERRCODE = '22023';
  END IF;

  -- Serialize all spends for this wallet, then coordinate with season reset.
  SELECT ss.id, ss.status, s.name
  INTO v_membership_id, v_status, v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id
  FOR UPDATE OF ss;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  -- Return the exact original response for a byte-for-byte equivalent retry.
  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND pt.season_id = v_season_id;

  IF v_balance < p_amount THEN
    RAISE EXCEPTION 'insufficient_points'
      USING ERRCODE = 'P0001',
            DETAIL = pg_catalog.format('available=%s requested=%s', v_balance, p_amount);
  END IF;

  v_new_balance := v_balance - p_amount;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_membership_id, v_season_id, 'spend', p_amount,
    p_operation_id, COALESCE(v_note, 'POS sale'),
    pg_catalog.jsonb_build_object(
      'note', v_note,
      'student_id', p_student_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (service_id, operation_id) DO NOTHING
  RETURNING id, created_at INTO v_transaction_id, v_created_at;

  IF v_transaction_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF NOT FOUND
       OR v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_transaction_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_undo_spend(
  p_service_id uuid,
  p_spend_transaction_id uuid,
  p_operation_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_spend public.points_transactions%ROWTYPE;
  v_existing public.points_transactions%ROWTYPE;
  v_membership_status text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_refund_id uuid;
  v_created_at timestamptz;
  v_student_name text;
  v_existing_refund_id uuid;
  v_is_service_admin boolean;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL
     OR p_spend_transaction_id IS NULL
     OR p_operation_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT pt.* INTO v_spend
  FROM public.points_transactions pt
  WHERE pt.id = p_spend_transaction_id
    AND pt.service_id = p_service_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'spend_transaction_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_spend.transaction_type <> 'spend' THEN
    RAISE EXCEPTION 'transaction_is_not_a_spend' USING ERRCODE = '22023';
  END IF;

  -- Lock the wallet row first, then share-lock the season so a reset cannot
  -- close the spend's season while this refund is being committed.
  SELECT ss.status INTO v_membership_status
  FROM public.service_students ss
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_membership_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL OR v_season_id <> v_spend.season_id THEN
    RAISE EXCEPTION 'spend_season_is_closed' USING ERRCODE = '55000';
  END IF;

  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'refund'
       OR v_existing.source_type <> 'points_spend_refund'
       OR v_existing.source_id <> p_spend_transaction_id
       OR v_existing.service_student_id <> v_spend.service_student_id
       OR v_existing.points <> v_spend.points
       OR v_existing.performed_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', v_existing.metadata ->> 'student_name',
      'created_at', v_existing.created_at
    );
  END IF;

  v_is_service_admin := (SELECT private.is_overall_admin_for_service(p_service_id));
  IF NOT v_is_service_admin THEN
    IF v_user_id IS DISTINCT FROM v_spend.performed_by THEN
      RAISE EXCEPTION 'only_original_cashier_or_service_admin_can_undo'
        USING ERRCODE = '42501';
    END IF;
    IF v_spend.created_at < pg_catalog.clock_timestamp()
         - (SELECT private.points_store_undo_window()) THEN
      RAISE EXCEPTION 'pos_undo_window_expired' USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT pt.id INTO v_existing_refund_id
  FROM public.points_transactions pt
  WHERE pt.source_type = 'points_spend_refund'
    AND pt.source_id = p_spend_transaction_id;

  IF v_existing_refund_id IS NOT NULL THEN
    RAISE EXCEPTION 'spend_already_refunded' USING ERRCODE = '23505';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_spend.service_student_id
    AND pt.season_id = v_season_id;

  v_new_balance := v_balance + v_spend.points;

  SELECT s.name INTO v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_spend.service_student_id, v_season_id, 'refund', v_spend.points,
    'points_spend_refund', p_spend_transaction_id, p_operation_id,
    'POS spend refund',
    pg_catalog.jsonb_build_object(
      'spend_transaction_id', p_spend_transaction_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (source_type, source_id) DO NOTHING
  RETURNING id, created_at INTO v_refund_id, v_created_at;

  IF v_refund_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF FOUND
       AND v_existing.transaction_type = 'refund'
       AND v_existing.source_type = 'points_spend_refund'
       AND v_existing.source_id = p_spend_transaction_id
       AND v_existing.service_student_id = v_spend.service_student_id
       AND v_existing.points = v_spend.points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
        'student_display_name', v_existing.metadata ->> 'student_name',
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'spend_already_refunded_or_operation_id_conflict'
      USING ERRCODE = '23505';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_refund_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_my_pos_transactions(
  p_service_id uuid,
  p_limit integer DEFAULT 50
)
RETURNS TABLE (
  transaction_id uuid,
  transaction_type text,
  points integer,
  student_display_name text,
  note text,
  created_at timestamptz,
  source_id uuid,
  is_refunded boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.transaction_type, pt.points,
         s.name,
         NULLIF(pt.metadata ->> 'note', ''),
         pt.created_at,
         pt.source_id,
         CASE
           WHEN pt.transaction_type = 'spend' THEN EXISTS (
             SELECT 1
             FROM public.points_transactions refund
             WHERE refund.service_id = pt.service_id
               AND refund.transaction_type = 'refund'
               AND refund.source_type = 'points_spend_refund'
               AND refund.source_id = pt.id
           )
           ELSE false
         END
  FROM public.points_transactions pt
  JOIN public.service_students ss
    ON ss.id = pt.service_student_id AND ss.service_id = pt.service_id
  JOIN public.students s ON s.id = ss.student_id
  WHERE pt.service_id = p_service_id
    AND pt.performed_by = (SELECT auth.uid())
    AND pt.transaction_type IN ('spend', 'refund')
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 50);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_seasons(
  p_service_id uuid
)
RETURNS TABLE (
  id uuid,
  started_at timestamptz,
  ended_at timestamptz,
  is_current boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT ps.id, ps.started_at, ps.ended_at, ps.ended_at IS NULL
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
  ORDER BY ps.started_at DESC, ps.id DESC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_analytics(
  p_service_id uuid,
  p_metric text,
  p_season_id uuid DEFAULT NULL,
  p_all_seasons boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_season_id uuid;
  v_started_at timestamptz;
  v_ended_at timestamptz;
  v_result jsonb;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  IF p_metric IS NULL OR p_metric NOT IN ('earned', 'spent', 'balance') THEN
    RAISE EXCEPTION 'points_analytics_invalid_metric'
      USING ERRCODE = '22023';
  END IF;

  IF p_metric = 'balance' AND COALESCE(p_all_seasons, false) THEN
    RAISE EXCEPTION 'points_analytics_balance_all_seasons_not_allowed'
      USING ERRCODE = '22023';
  END IF;

  IF COALESCE(p_all_seasons, false) THEN
    SELECT
      pg_catalog.min(ps.started_at),
      CASE
        WHEN pg_catalog.bool_or(ps.ended_at IS NULL) THEN NULL
        ELSE pg_catalog.max(ps.ended_at)
      END
    INTO v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id;
  ELSE
    SELECT ps.id, ps.started_at, ps.ended_at
    INTO v_season_id, v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id
      AND (
        (p_season_id IS NOT NULL AND ps.id = p_season_id)
        OR (p_season_id IS NULL AND ps.ended_at IS NULL)
      )
    ORDER BY ps.started_at DESC, ps.id DESC
    LIMIT 1;

    IF p_season_id IS NOT NULL AND v_season_id IS NULL THEN
      RAISE EXCEPTION 'points_analytics_season_not_found'
        USING ERRCODE = 'P0002';
    END IF;
  END IF;

  /*
   * Population assumption: every active service_students membership is one
   * observation, including memberships with no ledger rows (value zero).
   * This makes mean, median, quartiles, and the histogram describe the active
   * roster rather than only students who have earned or spent points.
   */
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
  ),
  ledger_totals AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::numeric
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::numeric AS earned,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'spend'
      ), 0)::numeric
      - COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'refund'
      ), 0)::numeric AS spent
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND (
        COALESCE(p_all_seasons, false)
        OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
      )
      AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
    GROUP BY pt.service_student_id
  ),
  student_metrics AS (
    SELECT
      am.membership_id,
      am.display_name,
      am.class_name,
      COALESCE(lt.earned, 0)::numeric AS earned,
      COALESCE(lt.spent, 0)::numeric AS spent,
      CASE p_metric
        WHEN 'earned' THEN COALESCE(lt.earned, 0)::numeric
        WHEN 'spent' THEN COALESCE(lt.spent, 0)::numeric
        ELSE COALESCE(lt.earned, 0)::numeric
             - COALESCE(lt.spent, 0)::numeric
      END AS metric_value
    FROM active_members am
    LEFT JOIN ledger_totals lt ON lt.membership_id = am.membership_id
  ),
  summary AS (
    SELECT
      pg_catalog.count(*)::integer AS members_count,
      CASE WHEN p_metric = 'balance'
        THEN pg_catalog.count(*) FILTER (WHERE sm.metric_value > 0)::integer
        ELSE 0 END AS positive_balance_members_count,
      COALESCE(pg_catalog.sum(sm.metric_value), 0)::numeric AS total,
      COALESCE(pg_catalog.round(pg_catalog.avg(sm.metric_value), 1), 0)::numeric AS mean,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.5)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS median,
      COALESCE(pg_catalog.min(sm.metric_value), 0)::numeric AS min_value,
      COALESCE(pg_catalog.max(sm.metric_value), 0)::numeric AS max_value,
      COALESCE(pg_catalog.max(sm.metric_value) - pg_catalog.min(sm.metric_value), 0)::numeric AS range_value,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.25)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q1,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.75)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q3,
      COALESCE(pg_catalog.round(pg_catalog.stddev_pop(sm.metric_value), 1), 0)::numeric AS stddev
    FROM student_metrics sm
  ),
  bucket_config AS (
    SELECT
      CASE
        WHEN s.members_count = 0 THEN 0
        WHEN s.min_value = s.max_value THEN 1
        ELSE 10
      END AS bucket_count,
      s.min_value,
      s.max_value
    FROM summary s
  ),
  bucket_ranges AS (
    SELECT
      gs.bucket_index,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.min_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * gs.bucket_index
      END AS bucket_from,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.max_value
        WHEN gs.bucket_index = 9 THEN bc.max_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * (gs.bucket_index + 1)
      END AS bucket_to
    FROM bucket_config bc
    CROSS JOIN LATERAL pg_catalog.generate_series(
      0, bc.bucket_count - 1
    ) AS gs(bucket_index)
  ),
  histogram AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'from', br.bucket_from,
          'to', br.bucket_to,
          'count', (
            SELECT pg_catalog.count(*)::integer
            FROM student_metrics sm
            WHERE
              CASE
                WHEN bc.bucket_count = 1 THEN
                  sm.metric_value = br.bucket_from
                WHEN br.bucket_index = 9 THEN
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value <= br.bucket_to
                ELSE
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value < br.bucket_to
              END
          )
        )
        ORDER BY br.bucket_index
      ),
      '[]'::jsonb
    ) AS buckets
    FROM bucket_ranges br
    CROSS JOIN bucket_config bc
  ),
  weekly AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'week_start', w.week_start,
          'earned', w.earned,
          'spent', w.spent
        )
        ORDER BY w.week_start
      ),
      '[]'::jsonb
    ) AS series
    FROM (
      SELECT
        pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date AS week_start,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'earn'
          ), 0)
          + COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'adjustment'
          ), 0)
        )::numeric AS earned,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'spend'
          ), 0)
          - COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'refund'
          ), 0)
        )::numeric AS spent
      FROM public.points_transactions pt
      WHERE pt.service_id = p_service_id
        AND (
          COALESCE(p_all_seasons, false)
          OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
        )
        AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
      GROUP BY pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date
    ) w
  ),
  top_students AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'display_name', ranked.display_name,
          'class_name', ranked.class_name,
          'value', ranked.metric_value
        )
        ORDER BY ranked.metric_value DESC, ranked.display_name, ranked.class_name
      ),
      '[]'::jsonb
    ) AS students
    FROM (
      SELECT sm.display_name, sm.class_name, sm.metric_value
      FROM student_metrics sm
      WHERE sm.metric_value > 0
      ORDER BY sm.metric_value DESC, sm.display_name, sm.class_name
      LIMIT 10
    ) ranked
  )
  SELECT pg_catalog.jsonb_build_object(
    'scope', pg_catalog.jsonb_build_object(
      'season_id', CASE WHEN COALESCE(p_all_seasons, false) THEN NULL ELSE v_season_id END,
      'started_at', v_started_at,
      'ended_at', v_ended_at,
      'metric', p_metric,
      'all_seasons', COALESCE(p_all_seasons, false)
    ),
    'summary', pg_catalog.jsonb_build_object(
      'members_count', summary.members_count,
      'positive_balance_members_count', summary.positive_balance_members_count,
      'total', summary.total,
      'mean', summary.mean,
      'median', summary.median,
      'min', summary.min_value,
      'max', summary.max_value,
      'range', summary.range_value,
      'q1', summary.q1,
      'q3', summary.q3,
      'stddev', summary.stddev
    ),
    'histogram', pg_catalog.jsonb_build_object('buckets', histogram.buckets),
    'weekly_series', weekly.series,
    'top_students', top_students.students
  )
  INTO v_result
  FROM summary
  CROSS JOIN histogram
  CROSS JOIN weekly
  CROSS JOIN top_students;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_cards_data(
  p_service_id uuid,
  p_class_id uuid DEFAULT NULL,
  p_student_ids uuid[] DEFAULT NULL
)
RETURNS TABLE (
  student_id uuid,
  display_name text,
  class_name text,
  balance bigint,
  earned_total bigint,
  as_of timestamptz,
  as_of_date_cairo text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_max_students CONSTANT integer := 300;
  v_row_count bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_student_ids IS NOT NULL
     AND pg_catalog.cardinality(p_student_ids) > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 student IDs may be requested per call.';
  END IF;

  -- Match get_student_points_balance: service-wide overall administrators,
  -- or servants allowed to access each student's assigned/proposed class.
  -- Unauthorized rows are filtered out rather than failing the whole request.
  SELECT pg_catalog.count(*) INTO v_row_count
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.status = 'active'
    AND (p_class_id IS NULL
         OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
    AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (
        COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
        AND (SELECT private.can_access_class(
          COALESCE(ss.class_id, ss.proposed_class_id)
        ))
      )
    );

  IF v_row_count > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 visible active students may be exported per call.';
  END IF;

  RETURN QUERY
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      ss.student_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
      AND (p_class_id IS NULL
           OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
      AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
      AND (
        (SELECT private.is_overall_admin_for_service(p_service_id))
        OR (
          COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
          AND (SELECT private.can_access_class(
            COALESCE(ss.class_id, ss.proposed_class_id)
          ))
        )
      )
  ),
  current_ledger AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::bigint
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::bigint AS earned_total,
      COALESCE(pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ), 0)::bigint AS balance
    FROM public.points_transactions pt
    JOIN public.points_seasons ps
      ON ps.id = pt.season_id
     AND ps.service_id = pt.service_id
     AND ps.ended_at IS NULL
    WHERE pt.service_id = p_service_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  )
  SELECT
    am.student_id,
    am.display_name,
    am.class_name,
    COALESCE(cl.balance, 0)::bigint,
    COALESCE(cl.earned_total, 0)::bigint,
    pg_catalog.now(),
    pg_catalog.to_char(pg_catalog.now() AT TIME ZONE 'Africa/Cairo', 'DD/MM/YYYY')
  FROM active_members am
  LEFT JOIN current_ledger cl ON cl.membership_id = am.membership_id
  ORDER BY am.class_name NULLS LAST, am.display_name, am.student_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reset_points_season_for_actor(
  p_service_id uuid,
  p_actor uuid
)
RETURNS TABLE (
  new_season_id uuid,
  students_with_balance integer,
  points_cleared bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_closed_season_id uuid;
  v_new_season_id uuid;
  v_students_with_balance integer := 0;
  v_points_cleared bigint := 0;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;
  IF p_service_id IS NULL OR p_actor IS NULL
     OR NOT private.is_points_reset_actor_for_service(p_actor, p_service_id) THEN
    RAISE EXCEPTION 'points_season_reset_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  SELECT ps.id
  INTO v_closed_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
    AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_closed_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found'
      USING ERRCODE = 'P0002';
  END IF;

  -- Capture only positive outstanding wallet balances. Spent points are already
  -- reflected in the ledger and are not restored or otherwise modified.
  SELECT
    pg_catalog.count(*) FILTER (WHERE wallet.balance > 0)::integer,
    COALESCE(pg_catalog.sum(GREATEST(wallet.balance, 0)), 0)::bigint
  INTO v_students_with_balance, v_points_cleared
  FROM (
    SELECT
      pt.service_student_id,
      pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ) AS balance
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.season_id = v_closed_season_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  ) wallet;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(),
      ended_by = p_actor
  WHERE id = v_closed_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), p_actor)
  RETURNING id INTO v_new_season_id;

  INSERT INTO public.points_season_resets (
    service_id, closed_season_id, new_season_id, performed_by,
    students_with_balance, points_cleared, source
  )
  VALUES (
    p_service_id, v_closed_season_id, v_new_season_id, p_actor,
    v_students_with_balance, v_points_cleared, 'edge_function'
  );

  RETURN QUERY SELECT
    v_new_season_id,
    v_students_with_balance,
    v_points_cleared;
END;
$function$;

      THEN private.is_weekly_prep_enabled_for_stage(
        (storage.foldername(name))[2]::uuid
      )
      ELSE false
    END
  );

CREATE POLICY weekly_lessons_feature_gate
  ON public.weekly_lessons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'weekly_prep')));

CREATE POLICY weekly_lesson_preparations_feature_gate
  ON public.weekly_lesson_preparations AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparations.weekly_lesson_id
    ))
  );

CREATE POLICY weekly_lesson_preparation_reviews_feature_gate
  ON public.weekly_lesson_preparation_reviews AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  )
  WITH CHECK (
    (SELECT private.is_weekly_prep_enabled_for_lesson(
      weekly_lesson_preparation_reviews.weekly_lesson_id
    ))
  );

ALTER TABLE public.follow_up_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY follow_up_records_feature_gate
  ON public.follow_up_records AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_cases_feature_gate
  ON public.follow_up_cases AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'follow_up')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'follow_up')));

CREATE POLICY follow_up_case_assignments_feature_gate
  ON public.follow_up_case_assignments AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_case_assignments.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

CREATE POLICY follow_up_activities_feature_gate
  ON public.follow_up_activities AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  )
  WITH CHECK (
    EXISTS (SELECT 1 FROM public.follow_up_cases fc
            WHERE fc.id = follow_up_activities.case_id
              AND (SELECT private.is_feature_enabled(fc.service_id, 'follow_up')))
  );

-- Preserve the legacy service_role-only reset RPC, but honor the same module gates.
CREATE OR REPLACE FUNCTION public.reset_points_season(p_service_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_open_season_id uuid;
  v_new_season_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;

  IF (SELECT auth.jwt() ->> 'role') IS DISTINCT FROM 'service_role'
     AND (
       (SELECT auth.uid()) IS NULL
       OR NOT (SELECT private.is_overall_admin_for_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'service_admin_required' USING ERRCODE = '42501';
  END IF;

  SELECT ps.id INTO v_open_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_open_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(), ended_by = (SELECT auth.uid())
  WHERE id = v_open_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), (SELECT auth.uid()))
  RETURNING id INTO v_new_season_id;

  RETURN v_new_season_id;
END;
$function$;

CREATE POLICY points_seasons_feature_gate
  ON public.points_seasons AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_transactions_feature_gate
  ON public.points_transactions AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_store_operators_feature_gate
  ON public.points_store_operators AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'points_store')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'points_store')));

CREATE POLICY points_season_resets_feature_gate
  ON public.points_season_resets AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

CREATE POLICY points_reset_attempts_feature_gate
  ON public.points_reset_attempts AS RESTRICTIVE FOR ALL TO authenticated
  USING (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  )
  WITH CHECK (
    (SELECT private.is_feature_enabled(service_id, 'season_reset'))
    AND (SELECT private.is_feature_enabled(service_id, 'points_store'))
  );

-- Reports use shared student records, but this report-specific directory RPC is gated.
CREATE OR REPLACE FUNCTION public.get_service_student_report_directory(
  p_service_id uuid
)
RETURNS TABLE (
  membership_id uuid,
  student_id uuid,
  service_id uuid,
  class_id uuid,
  enrollment_date timestamptz,
  membership_status text,
  student_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'attendance') THEN
    RAISE EXCEPTION 'module_disabled:attendance' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'reports') THEN
    RAISE EXCEPTION 'module_disabled:reports' USING ERRCODE = '55000';
  END IF;

  IF NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    ss.id,
    ss.student_id,
    ss.service_id,
    ss.class_id,
    ss.enrollment_date,
    ss.status,
    s.name
  FROM public.service_students AS ss
  JOIN public.students AS s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.status NOT IN ('pending', 'rejected')
    AND ss.class_id IS NOT NULL
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (SELECT private.can_access_class(ss.class_id))
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_spiritual_notebook(
  p_service_student_id uuid,
  p_period_start date,
  p_activity_ids uuid[],
  p_bonus_points integer DEFAULT 0,
  p_bonus_reason text DEFAULT NULL,
  p_operation_id uuid DEFAULT gen_random_uuid()
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership public.service_students%rowtype;
  v_actor public.servant_profiles%rowtype;
  v_settings public.spiritual_notebook_settings%rowtype;
  v_submission_id uuid;
  v_activity_points integer;
  v_activity_ids uuid[] := coalesce(p_activity_ids, '{}'::uuid[]);
  v_bonus_points integer := coalesce(p_bonus_points, 0);
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  IF p_service_student_id IS NULL OR p_period_start IS NULL OR p_operation_id IS NULL THEN
    RAISE EXCEPTION 'required_submission_fields_missing' USING ERRCODE = '22023';
  END IF;

  SELECT ss.* INTO v_membership
  FROM public.service_students ss
  WHERE ss.id = p_service_student_id
    AND ss.status = 'active'
  FOR SHARE;

  IF v_membership.id IS NULL THEN
    RAISE EXCEPTION 'active_service_membership_not_found' USING ERRCODE = '42501';
  END IF;
  IF NOT private.is_feature_enabled(v_membership.service_id, 'spiritual_notebook') THEN
    RAISE EXCEPTION 'module_disabled:spiritual_notebook' USING ERRCODE = '55000';
  END IF;


  SELECT sp.* INTO v_actor
  FROM public.servant_profiles sp
  WHERE sp.auth_user_id = (SELECT auth.uid())
    AND sp.service_id = v_membership.service_id
    AND sp.account_status = 'active'
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  IF v_actor.role NOT IN (
    'overall_leader', 'overall_helper', 'stage_leader', 'class_leader', 'class_servant'
  ) THEN
    RAISE EXCEPTION 'role_not_allowed' USING ERRCODE = '42501';
  END IF;

  IF v_membership.class_id IS NULL
     OR NOT (SELECT private.can_access_class(v_membership.class_id)) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  IF extract(isodow FROM p_period_start) <> 5 THEN
    RAISE EXCEPTION 'invalid_period' USING ERRCODE = '22023';
  END IF;

  IF p_period_start < ((now() AT TIME ZONE 'Africa/Cairo')::date - 7)
     OR p_period_start > (now() AT TIME ZONE 'Africa/Cairo')::date THEN
    RAISE EXCEPTION 'period_out_of_range' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_settings
  FROM public.spiritual_notebook_settings
  WHERE service_id = v_membership.service_id;

  IF v_settings.service_id IS NULL THEN
    RAISE EXCEPTION 'notebook_not_configured';
  END IF;

  IF v_bonus_points < 0 OR v_bonus_points > v_settings.max_bonus_points THEN
    RAISE EXCEPTION 'invalid_bonus' USING ERRCODE = '22023';
  END IF;

  IF v_bonus_points > 0
     AND (
       NOT (v_actor.role = ANY(v_settings.bonus_roles))
       OR nullif(btrim(p_bonus_reason), '') IS NULL
     ) THEN
    RAISE EXCEPTION 'bonus_not_authorized' USING ERRCODE = '42501';
  END IF;

  IF cardinality(v_activity_ids) = 0 AND NOT v_settings.allow_zero_submissions THEN
    RAISE EXCEPTION 'activity_required' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(sum(a.points), 0) INTO v_activity_points
  FROM public.spiritual_notebook_activities a
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  IF cardinality(v_activity_ids) <> (
    SELECT count(*)
    FROM public.spiritual_notebook_activities a
    WHERE a.service_id = v_membership.service_id
      AND a.is_active
      AND a.id = ANY(v_activity_ids)
  ) THEN
    RAISE EXCEPTION 'invalid_activity_selection' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.spiritual_notebook_submissions (
    id, service_id, student_id, service_student_id, class_id_at_submission,
    period_start, period_end, period_id, submitted_by,
    activity_points, bonus_points, bonus_reason, total_points
  )
  VALUES (
    p_operation_id, v_membership.service_id, v_membership.student_id,
    v_membership.id, v_membership.class_id,
    p_period_start, p_period_start + 6,
    to_char(p_period_start, 'YYYY-MM-DD') || '_' || to_char(p_period_start + 6, 'YYYY-MM-DD'),
    v_actor.id, v_activity_points, v_bonus_points,
    nullif(btrim(p_bonus_reason), ''), v_activity_points + v_bonus_points
  )
  ON CONFLICT (service_student_id, period_start) DO NOTHING
  RETURNING id INTO v_submission_id;

  IF v_submission_id IS NULL THEN
    SELECT s.id INTO v_submission_id
    FROM public.spiritual_notebook_submissions s
    WHERE s.service_student_id = v_membership.id
      AND s.period_start = p_period_start;

    IF v_submission_id <> p_operation_id THEN
      RAISE EXCEPTION 'already_submitted' USING ERRCODE = '23505';
    END IF;
    RETURN v_submission_id;
  END IF;

  INSERT INTO public.spiritual_notebook_submission_items (
    submission_id, activity_id, activity_name_snapshot,
    points_snapshot, category_name_snapshot
  )
  SELECT v_submission_id, a.id, a.name, a.points, c.name
  FROM public.spiritual_notebook_activities a
  LEFT JOIN public.spiritual_notebook_categories c
    ON c.id = a.category_id
   AND c.service_id = a.service_id
  WHERE a.service_id = v_membership.service_id
    AND a.is_active
    AND a.id = ANY(v_activity_ids);

  RETURN v_submission_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.review_weekly_preparation(
  p_lesson_id uuid, p_servant_profile_id uuid, p_action text, p_note text DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_stage_id uuid;
  v_service_id uuid;
  v_preparer_service_id uuid;
  v_reviewer_id uuid;
  v_current_status text;
  v_trimmed_note text;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('approved', 'needs_revision') THEN RAISE EXCEPTION 'invalid_action'; END IF;
  v_trimmed_note := btrim(coalesce(p_note, ''));
  IF p_action = 'needs_revision' AND v_trimmed_note = '' THEN RAISE EXCEPTION 'feedback_required'; END IF;
  SELECT wl.stage_id INTO v_stage_id FROM public.weekly_lessons wl WHERE wl.id = p_lesson_id;
  IF v_stage_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_not_found'; END IF;
  SELECT st.service_id INTO v_service_id FROM public.stages st WHERE st.id = v_stage_id;
  IF v_service_id IS NULL THEN RAISE EXCEPTION 'weekly_lesson_service_not_found'; END IF;
  IF NOT private.is_feature_enabled(v_service_id, 'weekly_prep') THEN
    RAISE EXCEPTION 'module_disabled:weekly_prep' USING ERRCODE = '55000';
  END IF;

  SELECT sp.service_id INTO v_preparer_service_id FROM public.servant_profiles sp WHERE sp.id = p_servant_profile_id;
  IF v_preparer_service_id IS NULL OR v_preparer_service_id <> v_service_id THEN RAISE EXCEPTION 'preparation_service_mismatch'; END IF;
  SELECT sp.id INTO v_reviewer_id FROM public.servant_profiles sp
    WHERE sp.auth_user_id = (SELECT auth.uid()) AND sp.service_id = v_service_id AND sp.account_status = 'active' LIMIT 1;
  IF v_reviewer_id IS NULL THEN RAISE EXCEPTION 'reviewer_not_found'; END IF;
  IF v_reviewer_id = p_servant_profile_id THEN RAISE EXCEPTION 'self_review_forbidden'; END IF;
  IF NOT coalesce((SELECT public.is_active_system_admin()), false)
     AND NOT (SELECT private.can_manage_weekly_stage(v_stage_id)) THEN RAISE EXCEPTION 'unauthorized_scope'; END IF;
  SELECT p.status INTO v_current_status FROM public.weekly_lesson_preparations p
    WHERE p.weekly_lesson_id = p_lesson_id AND p.servant_profile_id = p_servant_profile_id FOR UPDATE;
  IF v_current_status IS NULL THEN RAISE EXCEPTION 'preparation_not_found'; END IF;
  IF v_current_status <> 'submitted' THEN RAISE EXCEPTION 'invalid_state_transition: current status is %', v_current_status; END IF;
  INSERT INTO public.weekly_lesson_preparation_reviews
    (id, weekly_lesson_id, servant_profile_id, reviewer_id, action, note, reviewed_at)
  VALUES (gen_random_uuid(), p_lesson_id, p_servant_profile_id, v_reviewer_id, p_action, nullif(v_trimmed_note, ''), now());
  UPDATE public.weekly_lesson_preparations
  SET status = p_action, prepared = (p_action = 'approved'), reviewed_at = now(),
      reviewed_by = v_reviewer_id, review_note = nullif(v_trimmed_note, ''), updated_at = now()
  WHERE weekly_lesson_id = p_lesson_id AND servant_profile_id = p_servant_profile_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_student_points_balance(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN v_balance;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_transaction_history(
  p_service_id uuid,
  p_student_id uuid,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS TABLE (
  id uuid,
  season_id uuid,
  transaction_type text,
  points integer,
  source_type text,
  source_id uuid,
  operation_id uuid,
  description text,
  metadata jsonb,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.season_id, pt.transaction_type, pt.points,
         pt.source_type, pt.source_id, pt.operation_id,
         pt.description, pt.metadata, pt.created_at
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100)
  OFFSET GREATEST(COALESCE(p_offset, 0), 0);
END;
$function$;

CREATE OR REPLACE FUNCTION public.grant_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_operator_id uuid;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_grant_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.servant_profiles sp
    WHERE sp.service_id = p_service_id
      AND sp.auth_user_id = p_user_id
      AND sp.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'target_must_be_active_servant_in_service'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.points_store_operators(service_id, user_id, granted_by)
  VALUES (p_service_id, p_user_id, (SELECT auth.uid()))
  ON CONFLICT (service_id, user_id) WHERE revoked_at IS NULL
  DO NOTHING
  RETURNING id INTO v_operator_id;

  IF v_operator_id IS NULL THEN
    SELECT pso.id INTO v_operator_id
    FROM public.points_store_operators pso
    WHERE pso.service_id = p_service_id
      AND pso.user_id = p_user_id
      AND pso.revoked_at IS NULL;
  END IF;

  RETURN v_operator_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.revoke_points_store_operator(
  p_service_id uuid,
  p_user_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_user_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_operator_revoke_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.points_store_operators pso
  SET revoked_at = pg_catalog.clock_timestamp(),
      revoked_by = (SELECT auth.uid())
  WHERE pso.service_id = p_service_id
    AND pso.user_id = p_user_id
    AND pso.revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'active_points_store_operator_not_found'
      USING ERRCODE = 'P0002';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_lookup_student(
  p_service_id uuid,
  p_student_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_status text;
  v_name text;
  v_class_name text;
  v_balance bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, ss.status, s.name, c.name
  INTO v_membership_id, v_status, v_name, v_class_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  LEFT JOIN public.classes c ON c.id = ss.class_id AND c.service_id = ss.service_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  JOIN public.points_seasons ps
    ON ps.id = pt.season_id AND ps.service_id = pt.service_id
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND ps.ended_at IS NULL;

  RETURN pg_catalog.jsonb_build_object(
    'display_name', v_name,
    'class_name', v_class_name,
    'membership_status', v_status,
    'balance', v_balance
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_spend_points(
  p_service_id uuid,
  p_student_id uuid,
  p_amount integer,
  p_operation_id uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_membership_id uuid;
  v_status text;
  v_student_name text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_transaction_id uuid;
  v_created_at timestamptz;
  v_existing public.points_transactions%ROWTYPE;
  v_note text := NULLIF(pg_catalog.btrim(p_note), '');
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL OR p_student_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0
     OR p_amount > (SELECT private.points_store_max_spend_amount()) THEN
    RAISE EXCEPTION 'invalid_points_amount'
      USING ERRCODE = '22023',
            DETAIL = pg_catalog.format('amount must be between 1 and %s',
              (SELECT private.points_store_max_spend_amount()));
  END IF;
  IF p_operation_id IS NULL THEN
    RAISE EXCEPTION 'operation_id_required' USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.length(COALESCE(v_note, '')) > 200 THEN
    RAISE EXCEPTION 'points_store_note_too_long' USING ERRCODE = '22023';
  END IF;

  -- Serialize all spends for this wallet, then coordinate with season reset.
  SELECT ss.id, ss.status, s.name
  INTO v_membership_id, v_status, v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id
  FOR UPDATE OF ss;

  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'student_not_active_member' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found' USING ERRCODE = 'P0002';
  END IF;

  -- Return the exact original response for a byte-for-byte equivalent retry.
  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND pt.season_id = v_season_id;

  IF v_balance < p_amount THEN
    RAISE EXCEPTION 'insufficient_points'
      USING ERRCODE = 'P0001',
            DETAIL = pg_catalog.format('available=%s requested=%s', v_balance, p_amount);
  END IF;

  v_new_balance := v_balance - p_amount;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_membership_id, v_season_id, 'spend', p_amount,
    p_operation_id, COALESCE(v_note, 'POS sale'),
    pg_catalog.jsonb_build_object(
      'note', v_note,
      'student_id', p_student_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (service_id, operation_id) DO NOTHING
  RETURNING id, created_at INTO v_transaction_id, v_created_at;

  IF v_transaction_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF NOT FOUND
       OR v_existing.transaction_type <> 'spend'
       OR v_existing.service_student_id <> v_membership_id
       OR v_existing.points <> p_amount
       OR v_existing.performed_by IS DISTINCT FROM v_user_id
       OR v_existing.metadata ->> 'student_id' IS DISTINCT FROM p_student_id::text
       THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
      'created_at', v_existing.created_at
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_transaction_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.pos_undo_spend(
  p_service_id uuid,
  p_spend_transaction_id uuid,
  p_operation_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_spend public.points_transactions%ROWTYPE;
  v_existing public.points_transactions%ROWTYPE;
  v_membership_status text;
  v_season_id uuid;
  v_balance bigint;
  v_new_balance bigint;
  v_refund_id uuid;
  v_created_at timestamptz;
  v_student_name text;
  v_existing_refund_id uuid;
  v_is_service_admin boolean;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL
     OR p_service_id IS NULL
     OR p_spend_transaction_id IS NULL
     OR p_operation_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT pt.* INTO v_spend
  FROM public.points_transactions pt
  WHERE pt.id = p_spend_transaction_id
    AND pt.service_id = p_service_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'spend_transaction_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_spend.transaction_type <> 'spend' THEN
    RAISE EXCEPTION 'transaction_is_not_a_spend' USING ERRCODE = '22023';
  END IF;

  -- Lock the wallet row first, then share-lock the season so a reset cannot
  -- close the spend's season while this refund is being committed.
  SELECT ss.status INTO v_membership_status
  FROM public.service_students ss
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_membership_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL OR v_season_id <> v_spend.season_id THEN
    RAISE EXCEPTION 'spend_season_is_closed' USING ERRCODE = '55000';
  END IF;

  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.operation_id = p_operation_id;

  IF FOUND THEN
    IF v_existing.transaction_type <> 'refund'
       OR v_existing.source_type <> 'points_spend_refund'
       OR v_existing.source_id <> p_spend_transaction_id
       OR v_existing.service_student_id <> v_spend.service_student_id
       OR v_existing.points <> v_spend.points
       OR v_existing.performed_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'transaction_id', v_existing.id,
      'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
      'student_display_name', v_existing.metadata ->> 'student_name',
      'created_at', v_existing.created_at
    );
  END IF;

  v_is_service_admin := (SELECT private.is_overall_admin_for_service(p_service_id));
  IF NOT v_is_service_admin THEN
    IF v_user_id IS DISTINCT FROM v_spend.performed_by THEN
      RAISE EXCEPTION 'only_original_cashier_or_service_admin_can_undo'
        USING ERRCODE = '42501';
    END IF;
    IF v_spend.created_at < pg_catalog.clock_timestamp()
         - (SELECT private.points_store_undo_window()) THEN
      RAISE EXCEPTION 'pos_undo_window_expired' USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT pt.id INTO v_existing_refund_id
  FROM public.points_transactions pt
  WHERE pt.source_type = 'points_spend_refund'
    AND pt.source_id = p_spend_transaction_id;

  IF v_existing_refund_id IS NOT NULL THEN
    RAISE EXCEPTION 'spend_already_refunded' USING ERRCODE = '23505';
  END IF;

  SELECT COALESCE(SUM(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_balance
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_spend.service_student_id
    AND pt.season_id = v_season_id;

  v_new_balance := v_balance + v_spend.points;

  SELECT s.name INTO v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.id = v_spend.service_student_id
    AND ss.service_id = p_service_id;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata, performed_by
  )
  VALUES (
    p_service_id, v_spend.service_student_id, v_season_id, 'refund', v_spend.points,
    'points_spend_refund', p_spend_transaction_id, p_operation_id,
    'POS spend refund',
    pg_catalog.jsonb_build_object(
      'spend_transaction_id', p_spend_transaction_id,
      'student_name', v_student_name,
      'balance_after', v_new_balance
    ),
    v_user_id
  )
  ON CONFLICT (source_type, source_id) DO NOTHING
  RETURNING id, created_at INTO v_refund_id, v_created_at;

  IF v_refund_id IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.operation_id = p_operation_id;

    IF FOUND
       AND v_existing.transaction_type = 'refund'
       AND v_existing.source_type = 'points_spend_refund'
       AND v_existing.source_id = p_spend_transaction_id
       AND v_existing.service_student_id = v_spend.service_student_id
       AND v_existing.points = v_spend.points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_balance', (v_existing.metadata ->> 'balance_after')::bigint,
        'student_display_name', v_existing.metadata ->> 'student_name',
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'spend_already_refunded_or_operation_id_conflict'
      USING ERRCODE = '23505';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_refund_id,
    'new_balance', v_new_balance,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_my_pos_transactions(
  p_service_id uuid,
  p_limit integer DEFAULT 50
)
RETURNS TABLE (
  transaction_id uuid,
  transaction_type text,
  points integer,
  student_display_name text,
  note text,
  created_at timestamptz,
  source_id uuid,
  is_refunded boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'pos') THEN
    RAISE EXCEPTION 'module_disabled:pos' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.can_operate_points_store(p_service_id)) THEN
    RAISE EXCEPTION 'points_store_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT pt.id, pt.transaction_type, pt.points,
         s.name,
         NULLIF(pt.metadata ->> 'note', ''),
         pt.created_at,
         pt.source_id,
         CASE
           WHEN pt.transaction_type = 'spend' THEN EXISTS (
             SELECT 1
             FROM public.points_transactions refund
             WHERE refund.service_id = pt.service_id
               AND refund.transaction_type = 'refund'
               AND refund.source_type = 'points_spend_refund'
               AND refund.source_id = pt.id
           )
           ELSE false
         END
  FROM public.points_transactions pt
  JOIN public.service_students ss
    ON ss.id = pt.service_student_id AND ss.service_id = pt.service_id
  JOIN public.students s ON s.id = ss.student_id
  WHERE pt.service_id = p_service_id
    AND pt.performed_by = (SELECT auth.uid())
    AND pt.transaction_type IN ('spend', 'refund')
  ORDER BY pt.created_at DESC, pt.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 50);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_seasons(
  p_service_id uuid
)
RETURNS TABLE (
  id uuid,
  started_at timestamptz,
  ended_at timestamptz,
  is_current boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT ps.id, ps.started_at, ps.ended_at, ps.ended_at IS NULL
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
  ORDER BY ps.started_at DESC, ps.id DESC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_analytics(
  p_service_id uuid,
  p_metric text,
  p_season_id uuid DEFAULT NULL,
  p_all_seasons boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_season_id uuid;
  v_started_at timestamptz;
  v_ended_at timestamptz;
  v_result jsonb;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_service_id IS NULL
     OR NOT (SELECT private.is_overall_admin_for_service(p_service_id)) THEN
    RAISE EXCEPTION 'points_analytics_access_denied'
      USING ERRCODE = '42501';
  END IF;

  IF p_metric IS NULL OR p_metric NOT IN ('earned', 'spent', 'balance') THEN
    RAISE EXCEPTION 'points_analytics_invalid_metric'
      USING ERRCODE = '22023';
  END IF;

  IF p_metric = 'balance' AND COALESCE(p_all_seasons, false) THEN
    RAISE EXCEPTION 'points_analytics_balance_all_seasons_not_allowed'
      USING ERRCODE = '22023';
  END IF;

  IF COALESCE(p_all_seasons, false) THEN
    SELECT
      pg_catalog.min(ps.started_at),
      CASE
        WHEN pg_catalog.bool_or(ps.ended_at IS NULL) THEN NULL
        ELSE pg_catalog.max(ps.ended_at)
      END
    INTO v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id;
  ELSE
    SELECT ps.id, ps.started_at, ps.ended_at
    INTO v_season_id, v_started_at, v_ended_at
    FROM public.points_seasons ps
    WHERE ps.service_id = p_service_id
      AND (
        (p_season_id IS NOT NULL AND ps.id = p_season_id)
        OR (p_season_id IS NULL AND ps.ended_at IS NULL)
      )
    ORDER BY ps.started_at DESC, ps.id DESC
    LIMIT 1;

    IF p_season_id IS NOT NULL AND v_season_id IS NULL THEN
      RAISE EXCEPTION 'points_analytics_season_not_found'
        USING ERRCODE = 'P0002';
    END IF;
  END IF;

  /*
   * Population assumption: every active service_students membership is one
   * observation, including memberships with no ledger rows (value zero).
   * This makes mean, median, quartiles, and the histogram describe the active
   * roster rather than only students who have earned or spent points.
   */
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
  ),
  ledger_totals AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::numeric
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::numeric AS earned,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'spend'
      ), 0)::numeric
      - COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'refund'
      ), 0)::numeric AS spent
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND (
        COALESCE(p_all_seasons, false)
        OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
      )
      AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
    GROUP BY pt.service_student_id
  ),
  student_metrics AS (
    SELECT
      am.membership_id,
      am.display_name,
      am.class_name,
      COALESCE(lt.earned, 0)::numeric AS earned,
      COALESCE(lt.spent, 0)::numeric AS spent,
      CASE p_metric
        WHEN 'earned' THEN COALESCE(lt.earned, 0)::numeric
        WHEN 'spent' THEN COALESCE(lt.spent, 0)::numeric
        ELSE COALESCE(lt.earned, 0)::numeric
             - COALESCE(lt.spent, 0)::numeric
      END AS metric_value
    FROM active_members am
    LEFT JOIN ledger_totals lt ON lt.membership_id = am.membership_id
  ),
  summary AS (
    SELECT
      pg_catalog.count(*)::integer AS members_count,
      CASE WHEN p_metric = 'balance'
        THEN pg_catalog.count(*) FILTER (WHERE sm.metric_value > 0)::integer
        ELSE 0 END AS positive_balance_members_count,
      COALESCE(pg_catalog.sum(sm.metric_value), 0)::numeric AS total,
      COALESCE(pg_catalog.round(pg_catalog.avg(sm.metric_value), 1), 0)::numeric AS mean,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.5)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS median,
      COALESCE(pg_catalog.min(sm.metric_value), 0)::numeric AS min_value,
      COALESCE(pg_catalog.max(sm.metric_value), 0)::numeric AS max_value,
      COALESCE(pg_catalog.max(sm.metric_value) - pg_catalog.min(sm.metric_value), 0)::numeric AS range_value,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.25)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q1,
      COALESCE(pg_catalog.round((
        pg_catalog.percentile_cont(0.75)
          WITHIN GROUP (ORDER BY sm.metric_value::double precision)
      )::numeric, 1), 0)::numeric AS q3,
      COALESCE(pg_catalog.round(pg_catalog.stddev_pop(sm.metric_value), 1), 0)::numeric AS stddev
    FROM student_metrics sm
  ),
  bucket_config AS (
    SELECT
      CASE
        WHEN s.members_count = 0 THEN 0
        WHEN s.min_value = s.max_value THEN 1
        ELSE 10
      END AS bucket_count,
      s.min_value,
      s.max_value
    FROM summary s
  ),
  bucket_ranges AS (
    SELECT
      gs.bucket_index,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.min_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * gs.bucket_index
      END AS bucket_from,
      CASE
        WHEN bc.bucket_count = 1 THEN bc.max_value
        WHEN gs.bucket_index = 9 THEN bc.max_value
        ELSE bc.min_value
             + ((bc.max_value - bc.min_value) / 10) * (gs.bucket_index + 1)
      END AS bucket_to
    FROM bucket_config bc
    CROSS JOIN LATERAL pg_catalog.generate_series(
      0, bc.bucket_count - 1
    ) AS gs(bucket_index)
  ),
  histogram AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'from', br.bucket_from,
          'to', br.bucket_to,
          'count', (
            SELECT pg_catalog.count(*)::integer
            FROM student_metrics sm
            WHERE
              CASE
                WHEN bc.bucket_count = 1 THEN
                  sm.metric_value = br.bucket_from
                WHEN br.bucket_index = 9 THEN
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value <= br.bucket_to
                ELSE
                  sm.metric_value >= br.bucket_from
                  AND sm.metric_value < br.bucket_to
              END
          )
        )
        ORDER BY br.bucket_index
      ),
      '[]'::jsonb
    ) AS buckets
    FROM bucket_ranges br
    CROSS JOIN bucket_config bc
  ),
  weekly AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'week_start', w.week_start,
          'earned', w.earned,
          'spent', w.spent
        )
        ORDER BY w.week_start
      ),
      '[]'::jsonb
    ) AS series
    FROM (
      SELECT
        pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date AS week_start,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'earn'
          ), 0)
          + COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'adjustment'
          ), 0)
        )::numeric AS earned,
        (
          COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'spend'
          ), 0)
          - COALESCE(pg_catalog.sum(pt.points) FILTER (
            WHERE pt.transaction_type = 'refund'
          ), 0)
        )::numeric AS spent
      FROM public.points_transactions pt
      WHERE pt.service_id = p_service_id
        AND (
          COALESCE(p_all_seasons, false)
          OR (v_season_id IS NOT NULL AND pt.season_id = v_season_id)
        )
        AND pt.transaction_type IN ('earn', 'adjustment', 'spend', 'refund')
      GROUP BY pg_catalog.date_trunc('week', pt.created_at AT TIME ZONE 'Africa/Cairo')::date
    ) w
  ),
  top_students AS (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'display_name', ranked.display_name,
          'class_name', ranked.class_name,
          'value', ranked.metric_value
        )
        ORDER BY ranked.metric_value DESC, ranked.display_name, ranked.class_name
      ),
      '[]'::jsonb
    ) AS students
    FROM (
      SELECT sm.display_name, sm.class_name, sm.metric_value
      FROM student_metrics sm
      WHERE sm.metric_value > 0
      ORDER BY sm.metric_value DESC, sm.display_name, sm.class_name
      LIMIT 10
    ) ranked
  )
  SELECT pg_catalog.jsonb_build_object(
    'scope', pg_catalog.jsonb_build_object(
      'season_id', CASE WHEN COALESCE(p_all_seasons, false) THEN NULL ELSE v_season_id END,
      'started_at', v_started_at,
      'ended_at', v_ended_at,
      'metric', p_metric,
      'all_seasons', COALESCE(p_all_seasons, false)
    ),
    'summary', pg_catalog.jsonb_build_object(
      'members_count', summary.members_count,
      'positive_balance_members_count', summary.positive_balance_members_count,
      'total', summary.total,
      'mean', summary.mean,
      'median', summary.median,
      'min', summary.min_value,
      'max', summary.max_value,
      'range', summary.range_value,
      'q1', summary.q1,
      'q3', summary.q3,
      'stddev', summary.stddev
    ),
    'histogram', pg_catalog.jsonb_build_object('buckets', histogram.buckets),
    'weekly_series', weekly.series,
    'top_students', top_students.students
  )
  INTO v_result
  FROM summary
  CROSS JOIN histogram
  CROSS JOIN weekly
  CROSS JOIN top_students;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_points_cards_data(
  p_service_id uuid,
  p_class_id uuid DEFAULT NULL,
  p_student_ids uuid[] DEFAULT NULL
)
RETURNS TABLE (
  student_id uuid,
  display_name text,
  class_name text,
  balance bigint,
  earned_total bigint,
  as_of timestamptz,
  as_of_date_cairo text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_max_students CONSTANT integer := 300;
  v_row_count bigint;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_service_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;
  IF p_student_ids IS NOT NULL
     AND pg_catalog.cardinality(p_student_ids) > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 student IDs may be requested per call.';
  END IF;

  -- Match get_student_points_balance: service-wide overall administrators,
  -- or servants allowed to access each student's assigned/proposed class.
  -- Unauthorized rows are filtered out rather than failing the whole request.
  SELECT pg_catalog.count(*) INTO v_row_count
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id
    AND ss.status = 'active'
    AND (p_class_id IS NULL
         OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
    AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
    AND (
      (SELECT private.is_overall_admin_for_service(p_service_id))
      OR (
        COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
        AND (SELECT private.can_access_class(
          COALESCE(ss.class_id, ss.proposed_class_id)
        ))
      )
    );

  IF v_row_count > v_max_students THEN
    RAISE EXCEPTION 'points_cards_student_limit_exceeded'
      USING ERRCODE = '22023',
            DETAIL = 'A maximum of 300 visible active students may be exported per call.';
  END IF;

  RETURN QUERY
  WITH active_members AS (
    SELECT
      ss.id AS membership_id,
      ss.student_id,
      s.name AS display_name,
      c.name AS class_name
    FROM public.service_students ss
    JOIN public.students s ON s.id = ss.student_id
    LEFT JOIN public.classes c
      ON c.id = COALESCE(ss.class_id, ss.proposed_class_id)
     AND c.service_id = ss.service_id
    WHERE ss.service_id = p_service_id
      AND ss.status = 'active'
      AND (p_class_id IS NULL
           OR COALESCE(ss.class_id, ss.proposed_class_id) = p_class_id)
      AND (p_student_ids IS NULL OR ss.student_id = ANY (p_student_ids))
      AND (
        (SELECT private.is_overall_admin_for_service(p_service_id))
        OR (
          COALESCE(ss.class_id, ss.proposed_class_id) IS NOT NULL
          AND (SELECT private.can_access_class(
            COALESCE(ss.class_id, ss.proposed_class_id)
          ))
        )
      )
  ),
  current_ledger AS (
    SELECT
      pt.service_student_id AS membership_id,
      COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'earn'
      ), 0)::bigint
      + COALESCE(pg_catalog.sum(pt.points) FILTER (
        WHERE pt.transaction_type = 'adjustment'
      ), 0)::bigint AS earned_total,
      COALESCE(pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ), 0)::bigint AS balance
    FROM public.points_transactions pt
    JOIN public.points_seasons ps
      ON ps.id = pt.season_id
     AND ps.service_id = pt.service_id
     AND ps.ended_at IS NULL
    WHERE pt.service_id = p_service_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  )
  SELECT
    am.student_id,
    am.display_name,
    am.class_name,
    COALESCE(cl.balance, 0)::bigint,
    COALESCE(cl.earned_total, 0)::bigint,
    pg_catalog.now(),
    pg_catalog.to_char(pg_catalog.now() AT TIME ZONE 'Africa/Cairo', 'DD/MM/YYYY')
  FROM active_members am
  LEFT JOIN current_ledger cl ON cl.membership_id = am.membership_id
  ORDER BY am.class_name NULLS LAST, am.display_name, am.student_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reset_points_season_for_actor(
  p_service_id uuid,
  p_actor uuid
)
RETURNS TABLE (
  new_season_id uuid,
  students_with_balance integer,
  points_cleared bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_closed_season_id uuid;
  v_new_season_id uuid;
  v_students_with_balance integer := 0;
  v_points_cleared bigint := 0;
BEGIN
  IF NOT private.is_feature_enabled(p_service_id, 'points_store') THEN
    RAISE EXCEPTION 'module_disabled:points_store' USING ERRCODE = '55000';
  END IF;
  IF NOT private.is_feature_enabled(p_service_id, 'season_reset') THEN
    RAISE EXCEPTION 'module_disabled:season_reset' USING ERRCODE = '55000';
  END IF;
  IF p_service_id IS NULL OR p_actor IS NULL
     OR NOT private.is_points_reset_actor_for_service(p_actor, p_service_id) THEN
    RAISE EXCEPTION 'points_season_reset_not_authorized'
      USING ERRCODE = '42501';
  END IF;

  SELECT ps.id
  INTO v_closed_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id
    AND ps.ended_at IS NULL
  FOR UPDATE;

  IF v_closed_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found'
      USING ERRCODE = 'P0002';
  END IF;

  -- Capture only positive outstanding wallet balances. Spent points are already
  -- reflected in the ledger and are not restored or otherwise modified.
  SELECT
    pg_catalog.count(*) FILTER (WHERE wallet.balance > 0)::integer,
    COALESCE(pg_catalog.sum(GREATEST(wallet.balance, 0)), 0)::bigint
  INTO v_students_with_balance, v_points_cleared
  FROM (
    SELECT
      pt.service_student_id,
      pg_catalog.sum(
        CASE pt.transaction_type
          WHEN 'earn' THEN pt.points::bigint
          WHEN 'refund' THEN pt.points::bigint
          WHEN 'spend' THEN -pt.points::bigint
          WHEN 'adjustment' THEN pt.points::bigint
          ELSE 0::bigint
        END
      ) AS balance
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id
      AND pt.season_id = v_closed_season_id
      AND pt.transaction_type IN ('earn', 'spend', 'refund', 'adjustment')
    GROUP BY pt.service_student_id
  ) wallet;

  UPDATE public.points_seasons
  SET ended_at = pg_catalog.clock_timestamp(),
      ended_by = p_actor
  WHERE id = v_closed_season_id;

  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (p_service_id, pg_catalog.clock_timestamp(), p_actor)
  RETURNING id INTO v_new_season_id;

  INSERT INTO public.points_season_resets (
    service_id, closed_season_id, new_season_id, performed_by,
    students_with_balance, points_cleared, source
  )
  VALUES (
    p_service_id, v_closed_season_id, v_new_season_id, p_actor,
    v_students_with_balance, v_points_cleared, 'edge_function'
  );

  RETURN QUERY SELECT
    v_new_season_id,
    v_students_with_balance,
    v_points_cleared;
END;
$function$;
