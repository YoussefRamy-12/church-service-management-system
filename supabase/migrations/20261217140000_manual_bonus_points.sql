-- Independent manual bonus-points module.
-- Adds a separate settings surface and append-only ledger RPCs. It does not
-- alter notebook bonus behavior or depend on points_store being enabled.

-- 1) Register bonus_points in the service feature registry.
ALTER TABLE public.service_features
  DROP CONSTRAINT service_features_feature_key_check;
ALTER TABLE public.service_features
  ADD CONSTRAINT service_features_feature_key_check CHECK (
    feature_key IN (
      'attendance', 'follow_up', 'reports', 'weekly_prep',
      'spiritual_notebook', 'export', 'graduation', 'points_store',
      'pos', 'season_reset', 'bonus_points'
    )
  );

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
    (NEW.id, 'season_reset', true),
    (NEW.id, 'bonus_points', true)
  ON CONFLICT (service_id, feature_key) DO NOTHING;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.seed_service_features()
  FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO public.service_features(service_id, feature_key, enabled)
SELECT s.id, 'bonus_points', true
FROM public.services s
ON CONFLICT (service_id, feature_key) DO NOTHING;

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
    'pos', 'season_reset', 'bonus_points'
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

-- 2) Independent configuration, copied from the notebook only at migration
-- time. Future edits are independent and never write back to notebook settings.
CREATE TABLE public.bonus_points_settings (
  service_id uuid PRIMARY KEY REFERENCES public.services(id) ON DELETE CASCADE,
  bonus_roles public.servant_role[] NOT NULL,
  max_bonus_points integer NOT NULL DEFAULT 0 CHECK (max_bonus_points >= 0),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

INSERT INTO public.bonus_points_settings(
  service_id, bonus_roles, max_bonus_points
)
SELECT
  s.id,
  COALESCE(sns.bonus_roles, ARRAY[]::public.servant_role[]),
  COALESCE(sns.max_bonus_points, 0)
FROM public.services s
LEFT JOIN public.spiritual_notebook_settings sns
  ON sns.service_id = s.id
ON CONFLICT (service_id) DO NOTHING;

CREATE OR REPLACE FUNCTION private.seed_bonus_points_settings()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.bonus_points_settings(
    service_id, bonus_roles, max_bonus_points
  )
  VALUES (
    NEW.id, ARRAY['class_leader'::public.servant_role], 0
  )
  ON CONFLICT (service_id) DO NOTHING;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.seed_bonus_points_settings()
  FROM PUBLIC, anon, authenticated, service_role;

-- PostgreSQL fires same-event triggers alphabetically. This deliberately sorts
-- after the existing service feature and points-season seed triggers.
CREATE TRIGGER services_zzz_seed_bonus_points_settings
  AFTER INSERT ON public.services
  FOR EACH ROW EXECUTE FUNCTION private.seed_bonus_points_settings();

ALTER TABLE public.bonus_points_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.bonus_points_settings
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.bonus_points_settings TO authenticated;
GRANT ALL ON TABLE public.bonus_points_settings TO service_role;

CREATE POLICY bonus_points_settings_read
  ON public.bonus_points_settings FOR SELECT TO authenticated
  USING (
    (SELECT private.is_user_super_admin((SELECT auth.uid())))
    OR (SELECT private.can_access_service(service_id))
  );

CREATE POLICY bonus_points_settings_feature_gate
  ON public.bonus_points_settings AS RESTRICTIVE
  FOR ALL TO authenticated
  USING ((SELECT private.is_feature_enabled(service_id, 'bonus_points')))
  WITH CHECK ((SELECT private.is_feature_enabled(service_id, 'bonus_points')));

COMMENT ON TABLE public.bonus_points_settings IS
  'Independent manual-bonus permissions and per-entry limit; intentionally separate from Spiritual Notebook settings.';

-- 3) Centralized role decision. Phase 2 can replace this one helper without
-- changing the award RPC contract.
CREATE OR REPLACE FUNCTION private.can_award_manual_bonus(
  p_service_id uuid,
  p_class_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.servant_profiles sp
    JOIN public.bonus_points_settings bps
      ON bps.service_id = sp.service_id
    WHERE sp.service_id = p_service_id
      AND sp.auth_user_id = (SELECT auth.uid())
      AND sp.account_status = 'active'
      AND sp.role = ANY(bps.bonus_roles)
      AND CASE
        WHEN sp.role IN (
          'overall_leader'::public.servant_role,
          'overall_helper'::public.servant_role
        )
        THEN (SELECT private.is_overall_admin_for_service(p_service_id))
        ELSE p_class_id IS NOT NULL
          AND (SELECT private.can_access_class(p_class_id))
      END
  );
$function$;

REVOKE ALL ON FUNCTION private.can_award_manual_bonus(uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

-- 4) Award a manual bonus. Ledger id is generated before INSERT and is reused
-- as source_id, making the source link deterministic and independently unique.
CREATE OR REPLACE FUNCTION public.award_manual_bonus(
  p_service_id uuid,
  p_student_id uuid,
  p_points integer,
  p_reason text,
  p_operation_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_membership_id uuid;
  v_class_id uuid;
  v_status text;
  v_student_name text;
  v_max_points integer;
  v_season_id uuid;
  v_balance bigint;
  v_new_total bigint;
  v_transaction_id uuid;
  v_created_at timestamptz;
  v_existing public.points_transactions%ROWTYPE;
  v_reason text := pg_catalog.btrim(COALESCE(p_reason, ''));
BEGIN
  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (SELECT private.is_feature_enabled(p_service_id, 'bonus_points')) THEN
    RAISE EXCEPTION 'module_disabled:bonus_points' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_student_id IS NULL OR p_operation_id IS NULL THEN
    RAISE EXCEPTION 'manual_bonus_required_parameter_missing'
      USING ERRCODE = '22023';
  END IF;

  SELECT bps.max_bonus_points INTO v_max_points
  FROM public.bonus_points_settings bps
  WHERE bps.service_id = p_service_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'bonus_points_settings_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF p_points IS NULL OR p_points < 1 OR p_points > v_max_points THEN
    RAISE EXCEPTION 'invalid_bonus_points_amount'
      USING ERRCODE = '22023',
            DETAIL = pg_catalog.format('amount must be between 1 and %s', v_max_points);
  END IF;
  IF pg_catalog.length(v_reason) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'manual_bonus_reason_required'
      USING ERRCODE = '22023';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id),
         ss.status, s.name
  INTO v_membership_id, v_class_id, v_status, v_student_name
  FROM public.service_students ss
  JOIN public.students s ON s.id = ss.student_id
  WHERE ss.service_id = p_service_id
    AND ss.student_id = p_student_id
  FOR UPDATE OF ss;

  IF NOT (SELECT private.is_user_super_admin(v_user_id))
     AND NOT (SELECT private.can_award_manual_bonus(p_service_id, v_class_id)) THEN
    IF EXISTS (
      SELECT 1
      FROM public.servant_profiles sp
      JOIN public.bonus_points_settings bps
        ON bps.service_id = sp.service_id
      WHERE sp.service_id = p_service_id
        AND sp.auth_user_id = v_user_id
        AND sp.account_status = 'active'
        AND sp.role = ANY(bps.bonus_roles)
        AND sp.role NOT IN (
          'overall_leader'::public.servant_role,
          'overall_helper'::public.servant_role
        )
    ) THEN
      RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
    END IF;
    RAISE EXCEPTION 'manual_bonus_not_allowed' USING ERRCODE = '42501';
  END IF;

  -- Authorization is evaluated before membership-state errors so every
  -- unauthorized caller receives SQLSTATE 42501 without probing roster data.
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

  -- Match POS idempotency: same operation + same actor/parameters returns the
  -- original row; reusing the operation id for anything else is a conflict.
  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id AND pt.operation_id = p_operation_id;
  IF FOUND THEN
    IF v_existing.transaction_type = 'earn'
       AND v_existing.source_type = 'manual_bonus'
       AND v_existing.service_student_id = v_membership_id
       AND v_existing.points = p_points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id
       AND v_existing.metadata ->> 'student_id' = p_student_id::text
       AND v_existing.metadata ->> 'reason' = v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_total', (v_existing.metadata ->> 'balance_after')::bigint,
        'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
  END IF;

  SELECT COALESCE(pg_catalog.sum(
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

  v_new_total := v_balance + p_points;
  v_transaction_id := pg_catalog.gen_random_uuid();

  INSERT INTO public.points_transactions(
    id, service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata, performed_by
  )
  VALUES (
    v_transaction_id, p_service_id, v_membership_id, v_season_id, 'earn', p_points,
    'manual_bonus', v_transaction_id, p_operation_id,
    'مكافأة إضافية',
    pg_catalog.jsonb_build_object(
      'reason', v_reason,
      'service_student_id', v_membership_id,
      'student_id', p_student_id,
      'student_name', v_student_name,
      'balance_after', v_new_total
    ),
    v_user_id
  )
  ON CONFLICT (service_id, operation_id) DO NOTHING
  RETURNING created_at INTO v_created_at;

  IF v_created_at IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id AND pt.operation_id = p_operation_id;
    IF FOUND
       AND v_existing.transaction_type = 'earn'
       AND v_existing.source_type = 'manual_bonus'
       AND v_existing.service_student_id = v_membership_id
       AND v_existing.points = p_points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id
       AND v_existing.metadata ->> 'student_id' = p_student_id::text
       AND v_existing.metadata ->> 'reason' = v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_total', (v_existing.metadata ->> 'balance_after')::bigint,
        'student_display_name', COALESCE(v_existing.metadata ->> 'student_name', v_student_name),
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_transaction_id,
    'new_total', v_new_total,
    'student_display_name', v_student_name,
    'created_at', v_created_at
  );
END;
$function$;

-- 5) Reverse by appending an adjustment. A negative resulting balance is
-- deliberately permitted: reversals restore the exact original amount and are
-- never blocked by the student's later spending.
CREATE OR REPLACE FUNCTION public.reverse_manual_bonus(
  p_service_id uuid,
  p_transaction_id uuid,
  p_operation_id uuid,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_original public.points_transactions%ROWTYPE;
  v_existing public.points_transactions%ROWTYPE;
  v_season_id uuid;
  v_balance bigint;
  v_new_total bigint;
  v_reversal_id uuid;
  v_created_at timestamptz;
  v_reason text := pg_catalog.btrim(COALESCE(p_reason, ''));
BEGIN
  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (SELECT private.is_feature_enabled(p_service_id, 'bonus_points')) THEN
    RAISE EXCEPTION 'module_disabled:bonus_points' USING ERRCODE = '55000';
  END IF;
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_transaction_id IS NULL OR p_operation_id IS NULL THEN
    RAISE EXCEPTION 'manual_bonus_required_parameter_missing'
      USING ERRCODE = '22023';
  END IF;
  IF pg_catalog.length(v_reason) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'manual_bonus_reversal_reason_required'
      USING ERRCODE = '22023';
  END IF;
  IF NOT (
    (SELECT private.is_user_super_admin(v_user_id))
    OR (SELECT private.is_overall_admin_for_service(p_service_id))
  ) THEN
    RAISE EXCEPTION 'manual_bonus_reversal_not_allowed'
      USING ERRCODE = '42501';
  END IF;

  SELECT pt.* INTO v_original
  FROM public.points_transactions pt
  WHERE pt.id = p_transaction_id
    AND pt.service_id = p_service_id
    AND pt.source_type = 'manual_bonus'
    AND pt.transaction_type = 'earn';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'manual_bonus_transaction_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL
  FOR SHARE;
  IF v_season_id IS NULL OR v_season_id <> v_original.season_id THEN
    RAISE EXCEPTION 'manual_bonus_season_is_closed' USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.service_students ss
  WHERE ss.id = v_original.service_student_id
    AND ss.service_id = p_service_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_membership_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT pt.* INTO v_existing
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id AND pt.operation_id = p_operation_id;
  IF FOUND THEN
    IF v_existing.transaction_type = 'adjustment'
       AND v_existing.source_type = 'manual_bonus_reversal'
       AND v_existing.source_id = p_transaction_id
       AND v_existing.service_student_id = v_original.service_student_id
       AND v_existing.points = -v_original.points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id
       AND v_existing.metadata ->> 'reason' = v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_total', (v_existing.metadata ->> 'balance_after')::bigint,
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.points_transactions reversal
    WHERE reversal.source_type = 'manual_bonus_reversal'
      AND reversal.source_id = p_transaction_id
  ) THEN
    RAISE EXCEPTION 'bonus_already_reversed' USING ERRCODE = '23505';
  END IF;

  SELECT COALESCE(pg_catalog.sum(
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
    AND pt.service_student_id = v_original.service_student_id
    AND pt.season_id = v_season_id;

  v_new_total := v_balance - v_original.points;
  v_reversal_id := pg_catalog.gen_random_uuid();

  BEGIN
    INSERT INTO public.points_transactions(
      id, service_id, service_student_id, season_id, transaction_type, points,
      source_type, source_id, operation_id, description, metadata, performed_by
    )
    VALUES (
      v_reversal_id, p_service_id, v_original.service_student_id, v_season_id,
      'adjustment', -v_original.points,
      'manual_bonus_reversal', p_transaction_id, p_operation_id,
      'عكس مكافأة إضافية',
      pg_catalog.jsonb_build_object(
        'original_transaction_id', p_transaction_id,
        'reason', v_reason,
        'service_student_id', v_original.service_student_id,
        'balance_after', v_new_total
      ),
      v_user_id
    )
    ON CONFLICT (source_type, source_id) DO NOTHING
    RETURNING created_at INTO v_created_at;
  EXCEPTION WHEN unique_violation THEN
    IF EXISTS (
      SELECT 1 FROM public.points_transactions pt
      WHERE pt.service_id = p_service_id
        AND pt.operation_id = p_operation_id
    ) THEN
      RAISE EXCEPTION 'operation_id_conflict' USING ERRCODE = '23505';
    END IF;
    RAISE;
  END;

  IF v_created_at IS NULL THEN
    SELECT pt.* INTO v_existing
    FROM public.points_transactions pt
    WHERE pt.service_id = p_service_id AND pt.operation_id = p_operation_id;
    IF FOUND
       AND v_existing.transaction_type = 'adjustment'
       AND v_existing.source_type = 'manual_bonus_reversal'
       AND v_existing.source_id = p_transaction_id
       AND v_existing.service_student_id = v_original.service_student_id
       AND v_existing.points = -v_original.points
       AND v_existing.performed_by IS NOT DISTINCT FROM v_user_id
       AND v_existing.metadata ->> 'reason' = v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'transaction_id', v_existing.id,
        'new_total', (v_existing.metadata ->> 'balance_after')::bigint,
        'created_at', v_existing.created_at
      );
    END IF;
    RAISE EXCEPTION 'bonus_already_reversed' USING ERRCODE = '23505';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'transaction_id', v_reversal_id,
    'new_total', v_new_total,
    'created_at', v_created_at
  );
END;
$function$;

-- 6) History uses a JSONB wrapper so the list and current-season total travel
-- together. It intentionally reads the ledger directly and is bonus_points-only.
CREATE OR REPLACE FUNCTION public.get_manual_bonus_history(
  p_service_id uuid,
  p_student_id uuid,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_id uuid;
  v_class_id uuid;
  v_season_id uuid;
  v_current_total bigint;
  v_transactions jsonb;
BEGIN
  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (SELECT private.is_feature_enabled(p_service_id, 'bonus_points')) THEN
    RAISE EXCEPTION 'module_disabled:bonus_points' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR p_student_id IS NULL
     OR NOT (SELECT private.can_access_service(p_service_id)) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  SELECT ss.id, COALESCE(ss.class_id, ss.proposed_class_id)
  INTO v_membership_id, v_class_id
  FROM public.service_students ss
  WHERE ss.service_id = p_service_id AND ss.student_id = p_student_id;
  IF v_membership_id IS NULL THEN
    RAISE EXCEPTION 'student_not_member_of_service' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR (v_class_id IS NOT NULL AND (SELECT private.can_access_class(v_class_id)))
  ) THEN
    RAISE EXCEPTION 'student_out_of_scope' USING ERRCODE = '42501';
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = p_service_id AND ps.ended_at IS NULL;

  SELECT COALESCE(pg_catalog.sum(
    CASE pt.transaction_type
      WHEN 'earn' THEN pt.points::bigint
      WHEN 'refund' THEN pt.points::bigint
      WHEN 'spend' THEN -pt.points::bigint
      WHEN 'adjustment' THEN pt.points::bigint
      ELSE 0::bigint
    END
  ), 0)
  INTO v_current_total
  FROM public.points_transactions pt
  WHERE pt.service_id = p_service_id
    AND pt.service_student_id = v_membership_id
    AND pt.season_id = v_season_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'transaction_id', history.id,
      'points', history.points,
      'reason', history.reason,
      'awarder_name', history.awarder_name,
      'created_at', history.created_at,
      'is_reversed', history.is_reversed
    ) ORDER BY history.created_at DESC, history.id DESC
  ), '[]'::jsonb)
  INTO v_transactions
  FROM (
    SELECT
      pt.id,
      pt.points,
      pt.metadata ->> 'reason' AS reason,
      COALESCE(sp.name, 'مسؤول النظام') AS awarder_name,
      pt.created_at,
      EXISTS (
        SELECT 1 FROM public.points_transactions reversal
        WHERE reversal.source_type = 'manual_bonus_reversal'
          AND reversal.source_id = pt.id
      ) AS is_reversed
    FROM public.points_transactions pt
    LEFT JOIN public.servant_profiles sp
      ON sp.service_id = pt.service_id
     AND sp.auth_user_id = pt.performed_by
    WHERE pt.service_id = p_service_id
      AND pt.service_student_id = v_membership_id
      AND pt.source_type = 'manual_bonus'
      AND pt.transaction_type = 'earn'
    ORDER BY pt.created_at DESC, pt.id DESC
    LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100)
    OFFSET GREATEST(COALESCE(p_offset, 0), 0)
  ) history;

  RETURN pg_catalog.jsonb_build_object(
    'transactions', v_transactions,
    'current_total', v_current_total
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_bonus_points_settings(p_service_id uuid)
RETURNS TABLE (
  bonus_roles public.servant_role[],
  max_bonus_points integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (SELECT private.is_feature_enabled(p_service_id, 'bonus_points')) THEN
    RAISE EXCEPTION 'module_disabled:bonus_points' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       (SELECT private.is_user_super_admin((SELECT auth.uid())))
       OR (SELECT private.can_access_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'service_access_denied' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT bps.bonus_roles, bps.max_bonus_points
  FROM public.bonus_points_settings bps
  WHERE bps.service_id = p_service_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_bonus_points_settings(
  p_service_id uuid,
  p_bonus_roles public.servant_role[],
  p_max_bonus_points integer
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF p_service_id IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.id = p_service_id) THEN
    RAISE EXCEPTION 'service_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT (SELECT private.is_feature_enabled(p_service_id, 'bonus_points')) THEN
    RAISE EXCEPTION 'module_disabled:bonus_points' USING ERRCODE = '55000';
  END IF;
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       (SELECT private.is_user_super_admin((SELECT auth.uid())))
       OR (SELECT private.is_overall_admin_for_service(p_service_id))
     ) THEN
    RAISE EXCEPTION 'bonus_points_settings_manage_not_authorized'
      USING ERRCODE = '42501';
  END IF;
  IF p_bonus_roles IS NULL
     OR EXISTS (
       SELECT 1
       FROM pg_catalog.unnest(p_bonus_roles) role_item(role_value)
       WHERE role_value IS NULL
          OR role_value NOT IN (
            'overall_leader'::public.servant_role,
            'overall_helper'::public.servant_role,
            'stage_leader'::public.servant_role,
            'class_leader'::public.servant_role,
            'class_servant'::public.servant_role
          )
     ) THEN
    RAISE EXCEPTION 'bonus_points_invalid_roles' USING ERRCODE = '22023';
  END IF;
  IF p_max_bonus_points IS NULL OR p_max_bonus_points < 0
     OR p_max_bonus_points > 1000 THEN
    RAISE EXCEPTION 'bonus_points_invalid_maximum' USING ERRCODE = '22023';
  END IF;

  UPDATE public.bonus_points_settings
  SET bonus_roles = p_bonus_roles,
      max_bonus_points = p_max_bonus_points,
      updated_by = (SELECT auth.uid()),
      updated_at = pg_catalog.clock_timestamp()
  WHERE service_id = p_service_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'bonus_points_settings_not_found' USING ERRCODE = 'P0002';
  END IF;
END;
$function$;

-- Explicitly expose only the six authenticated RPCs; internal helper remains
-- private and the ledger/settings tables remain non-writable to authenticated.
REVOKE ALL ON FUNCTION public.award_manual_bonus(uuid, uuid, integer, text, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.reverse_manual_bonus(uuid, uuid, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_manual_bonus_history(uuid, uuid, integer, integer)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_bonus_points_settings(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.set_bonus_points_settings(uuid, public.servant_role[], integer)
  FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.award_manual_bonus(uuid, uuid, integer, text, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.reverse_manual_bonus(uuid, uuid, uuid, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_manual_bonus_history(uuid, uuid, integer, integer)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_bonus_points_settings(uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_bonus_points_settings(uuid, public.servant_role[], integer)
  TO authenticated;

COMMENT ON FUNCTION public.award_manual_bonus(uuid, uuid, integer, text, uuid) IS
  'Online-only manual bonus award. Independent of points_store and Spiritual Notebook; idempotent by service operation id.';
COMMENT ON FUNCTION public.reverse_manual_bonus(uuid, uuid, uuid, text) IS
  'Appends one compensating adjustment. A negative current balance is deliberately allowed when reversing an award.';
