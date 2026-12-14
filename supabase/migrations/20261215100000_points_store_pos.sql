-- Phase 2: POS operator permission and atomic spend/refund RPCs.
-- Backend only. Requires 20261215090000_points_store_core.sql.

CREATE TABLE public.points_store_operators (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  granted_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  granted_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  revoked_at timestamptz,
  revoked_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  CONSTRAINT points_store_operators_revocation_consistency CHECK (
    (revoked_at IS NULL AND revoked_by IS NULL)
    OR (revoked_at IS NOT NULL AND revoked_by IS NOT NULL)
  )
);

CREATE UNIQUE INDEX points_store_operators_one_active_uidx
  ON public.points_store_operators(service_id, user_id)
  WHERE revoked_at IS NULL;
CREATE INDEX points_store_operators_user_service_idx
  ON public.points_store_operators(user_id, service_id, revoked_at);

ALTER TABLE public.points_store_operators ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.points_store_operators
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.points_store_operators TO authenticated;

CREATE POLICY points_store_operators_read
  ON public.points_store_operators FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT private.is_overall_admin_for_service(service_id))
  );
CREATE POLICY points_store_operators_read_scope_guard
  ON public.points_store_operators AS RESTRICTIVE FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT private.is_overall_admin_for_service(service_id))
  );

COMMENT ON TABLE public.points_store_operators IS
  'Additional per-service POS permission for existing active servant accounts; it is not a servant role.';

-- Named, centralized POS limits. Change these return values to tune policy.
CREATE OR REPLACE FUNCTION private.points_store_max_spend_amount()
RETURNS integer
LANGUAGE sql
IMMUTABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT 1000;
$function$;

CREATE OR REPLACE FUNCTION private.points_store_undo_window()
RETURNS interval
LANGUAGE sql
IMMUTABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT interval '10 minutes';
$function$;

CREATE OR REPLACE FUNCTION private.can_operate_points_store(p_service_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    (SELECT private.is_overall_admin_for_service(p_service_id))
    OR EXISTS (
      SELECT 1
      FROM public.points_store_operators pso
      WHERE pso.service_id = p_service_id
        AND pso.user_id = (SELECT auth.uid())
        AND pso.revoked_at IS NULL
        AND EXISTS (
          SELECT 1
          FROM public.servant_profiles sp
          WHERE sp.service_id = pso.service_id
            AND sp.auth_user_id = pso.user_id
            AND sp.account_status = 'active'
        )
    );
$function$;

REVOKE ALL ON FUNCTION private.points_store_max_spend_amount()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.points_store_undo_window()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION private.can_operate_points_store(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION private.can_operate_points_store(uuid) IS
  'POS-only capability check. Deliberately not wired into can_access_class, can_access_service, or data-table read policies.';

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

-- Keep every public RPC callable only by authenticated users.
REVOKE ALL ON FUNCTION public.grant_points_store_operator(uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.revoke_points_store_operator(uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.pos_lookup_student(uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.pos_spend_points(uuid, uuid, integer, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.pos_undo_spend(uuid, uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.get_my_pos_transactions(uuid, integer)
  FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.grant_points_store_operator(uuid, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_points_store_operator(uuid, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.pos_lookup_student(uuid, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.pos_spend_points(uuid, uuid, integer, uuid, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.pos_undo_spend(uuid, uuid, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_pos_transactions(uuid, integer)
  TO authenticated;

COMMENT ON FUNCTION public.pos_spend_points(uuid, uuid, integer, uuid, text) IS
  'Online-only atomic POS spend. Serializes wallet operations and uses service-scoped operation idempotency.';
COMMENT ON FUNCTION public.pos_undo_spend(uuid, uuid, uuid) IS
  'Refunds one POS spend in its still-open season; original cashier has 10 minutes, service admins may undo at any time.';
