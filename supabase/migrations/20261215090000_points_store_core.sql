-- Phase 1: service-scoped points ledger, seasons, and Spiritual Notebook crediting.
-- Backend only. Existing notebook submissions are preserved; historical credits are
-- appended to the first season for each service and are safe to reconcile repeatedly.

CREATE TABLE public.points_seasons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz,
  started_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ended_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  CONSTRAINT points_seasons_id_service_unique UNIQUE (id, service_id),
  CONSTRAINT points_seasons_end_after_start CHECK (ended_at IS NULL OR ended_at > started_at),
  CONSTRAINT points_seasons_end_actor_consistency CHECK (
    (ended_at IS NULL AND ended_by IS NULL) OR (ended_at IS NOT NULL)
  )
);

CREATE UNIQUE INDEX points_seasons_one_open_per_service_uidx
  ON public.points_seasons(service_id)
  WHERE ended_at IS NULL;
CREATE INDEX points_seasons_service_started_idx
  ON public.points_seasons(service_id, started_at DESC);

CREATE TABLE public.points_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
  service_student_id uuid NOT NULL,
  season_id uuid NOT NULL,
  transaction_type text NOT NULL
    CHECK (transaction_type IN ('earn', 'spend', 'refund', 'adjustment', 'reset_marker')),
  points integer NOT NULL,
  source_type text,
  source_id uuid,
  operation_id uuid NOT NULL,
  description text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb
    CHECK (jsonb_typeof(metadata) = 'object'),
  performed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT points_transactions_membership_service_fk
    FOREIGN KEY (service_student_id, service_id)
    REFERENCES public.service_students(id, service_id) ON DELETE RESTRICT,
  CONSTRAINT points_transactions_season_service_fk
    FOREIGN KEY (season_id, service_id)
    REFERENCES public.points_seasons(id, service_id) ON DELETE RESTRICT,
  CONSTRAINT points_transactions_amount_check CHECK (
    (transaction_type IN ('earn', 'spend', 'refund') AND points > 0)
    OR (transaction_type = 'adjustment' AND points <> 0)
    OR (transaction_type = 'reset_marker' AND points = 0)
  ),
  CONSTRAINT points_transactions_earn_source_check CHECK (
    transaction_type <> 'earn' OR (source_type IS NOT NULL AND source_id IS NOT NULL)
  ),
  CONSTRAINT points_transactions_operation_unique UNIQUE (service_id, operation_id),
  CONSTRAINT points_transactions_source_unique UNIQUE (source_type, source_id)
);

CREATE INDEX points_transactions_wallet_history_idx
  ON public.points_transactions(service_id, service_student_id, created_at DESC, id DESC);
CREATE INDEX points_transactions_season_wallet_idx
  ON public.points_transactions(season_id, service_student_id);
CREATE INDEX points_transactions_source_lookup_idx
  ON public.points_transactions(source_type, source_id)
  WHERE source_type IS NOT NULL AND source_id IS NOT NULL;

ALTER TABLE public.points_seasons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.points_transactions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.points_seasons, public.points_transactions
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.points_seasons, public.points_transactions TO authenticated;
GRANT ALL ON TABLE public.points_seasons, public.points_transactions TO service_role;

-- Permissive read policies are intentionally paired with restrictive guards.
CREATE POLICY points_seasons_read
  ON public.points_seasons FOR SELECT TO authenticated
  USING (
    (SELECT private.is_super_admin())
    OR (SELECT private.is_overall_admin_for_service(service_id))
  );
CREATE POLICY points_seasons_read_scope_guard
  ON public.points_seasons AS RESTRICTIVE FOR SELECT TO authenticated
  USING (
    (SELECT private.is_super_admin())
    OR (SELECT private.is_overall_admin_for_service(service_id))
  );

CREATE POLICY points_transactions_read
  ON public.points_transactions FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.service_students ss
      WHERE ss.id = points_transactions.service_student_id
        AND ss.service_id = points_transactions.service_id
        AND (
          (SELECT private.is_overall_admin_for_service(points_transactions.service_id))
          OR (SELECT private.can_access_class(COALESCE(ss.class_id, ss.proposed_class_id)))
        )
    )
  );
CREATE POLICY points_transactions_read_scope_guard
  ON public.points_transactions AS RESTRICTIVE FOR SELECT TO authenticated
  USING (
    (SELECT private.is_super_admin())
    OR (
      (SELECT private.can_access_service(service_id))
      AND EXISTS (
        SELECT 1
        FROM public.service_students ss
        WHERE ss.id = points_transactions.service_student_id
          AND ss.service_id = points_transactions.service_id
          AND (
            (SELECT private.is_overall_admin_for_service(points_transactions.service_id))
            OR (SELECT private.can_access_class(COALESCE(ss.class_id, ss.proposed_class_id)))
          )
      )
    )
  );

COMMENT ON TABLE public.points_seasons IS
  'Append-preserving service points seasons. At most one season is open per service.';
COMMENT ON TABLE public.points_transactions IS
  'Immutable service-membership points ledger. Positive earn/refund/spend amounts; adjustment may be signed.';

-- Ledger rows are append-only even for privileged application roles. Corrections
-- must be represented by a new adjustment transaction.
CREATE OR REPLACE FUNCTION private.reject_points_transaction_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'points_transactions_are_immutable'
    USING ERRCODE = '55000';
END;
$function$;
REVOKE ALL ON FUNCTION private.reject_points_transaction_mutation()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER points_transactions_immutable
  BEFORE UPDATE OR DELETE ON public.points_transactions
  FOR EACH ROW EXECUTE FUNCTION private.reject_points_transaction_mutation();
CREATE TRIGGER points_transactions_no_truncate
  BEFORE TRUNCATE ON public.points_transactions
  FOR EACH STATEMENT EXECUTE FUNCTION private.reject_points_transaction_mutation();
REVOKE TRUNCATE ON TABLE public.points_transactions
  FROM PUBLIC, anon, authenticated, service_role;

-- A service created after this migration starts with its own initial open season.
CREATE OR REPLACE FUNCTION private.create_initial_points_season()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.points_seasons(service_id, started_at, started_by)
  VALUES (NEW.id, pg_catalog.now(), (SELECT auth.uid()))
  ON CONFLICT DO NOTHING;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.create_initial_points_season()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER services_create_initial_points_season
  AFTER INSERT ON public.services
  FOR EACH ROW EXECUTE FUNCTION private.create_initial_points_season();

-- Existing services receive one initial season. The partial unique index makes
-- concurrent/repeated initialization safe.
INSERT INTO public.points_seasons(service_id, started_at)
SELECT s.id, pg_catalog.now()
FROM public.services s
WHERE NOT EXISTS (
  SELECT 1 FROM public.points_seasons ps
  WHERE ps.service_id = s.id AND ps.ended_at IS NULL
)
ON CONFLICT DO NOTHING;

-- Credit a newly inserted notebook submission in the same transaction as the
-- notebook write. Failure to credit aborts the notebook submission as well.
CREATE OR REPLACE FUNCTION private.credit_spiritual_notebook_submission()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_season_id uuid;
BEGIN
  -- Zero-point submissions are valid when allow_zero_submissions is enabled;
  -- they do not create a ledger earn row.
  IF NEW.total_points <= 0 THEN
    RETURN NEW;
  END IF;

  SELECT ps.id INTO v_season_id
  FROM public.points_seasons ps
  WHERE ps.service_id = NEW.service_id
    AND ps.ended_at IS NULL
  FOR SHARE;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'open_points_season_not_found'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata
  )
  VALUES (
    NEW.service_id, NEW.service_student_id, v_season_id, 'earn', NEW.total_points,
    'spiritual_notebook_submission', NEW.id, pg_catalog.gen_random_uuid(),
    'Spiritual Notebook submission',
    pg_catalog.jsonb_build_object(
      'submission_id', NEW.id,
      'period_start', NEW.period_start,
      'period_end', NEW.period_end
    )
  )
  ON CONFLICT (source_type, source_id) DO NOTHING;

  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.credit_spiritual_notebook_submission()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER spiritual_notebook_submission_points_credit
  AFTER INSERT ON public.spiritual_notebook_submissions
  FOR EACH ROW EXECUTE FUNCTION private.credit_spiritual_notebook_submission();

-- Existing submissions have no authenticated UPDATE/DELETE grant or RLS write
-- policy. Keep that contract explicit; privileged corrections are accounted for
-- by the adjustment trigger below.
REVOKE UPDATE, DELETE ON public.spiritual_notebook_submissions FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.adjust_points_for_notebook_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_old_total integer;
  v_new_total integer;
  v_delta integer;
  v_service_id uuid;
  v_membership_id uuid;
  v_season_id uuid;
  v_submission_id uuid;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.service_id IS DISTINCT FROM OLD.service_id
       OR NEW.student_id IS DISTINCT FROM OLD.student_id
       OR NEW.service_student_id IS DISTINCT FROM OLD.service_student_id THEN
      RAISE EXCEPTION 'notebook_submission_identity_is_immutable'
        USING ERRCODE = '55000';
    END IF;
    v_delta := NEW.total_points - OLD.total_points;
    v_old_total := OLD.total_points;
    v_new_total := NEW.total_points;
    v_service_id := OLD.service_id;
    v_membership_id := OLD.service_student_id;
    v_submission_id := OLD.id;
  ELSE
    v_delta := -OLD.total_points;
    v_old_total := OLD.total_points;
    v_new_total := 0;
    v_service_id := OLD.service_id;
    v_membership_id := OLD.service_student_id;
    v_submission_id := OLD.id;
  END IF;

  IF v_delta <> 0 THEN
    SELECT pt.season_id INTO v_season_id
    FROM public.points_transactions pt
    WHERE pt.source_type = 'spiritual_notebook_submission'
      AND pt.source_id = v_submission_id
      AND pt.transaction_type = 'earn'
    LIMIT 1;

    IF v_season_id IS NULL THEN
      SELECT ps.id INTO v_season_id
      FROM public.points_seasons ps
      WHERE ps.service_id = v_service_id AND ps.ended_at IS NULL
      LIMIT 1;
    END IF;

    IF v_season_id IS NULL THEN
      RAISE EXCEPTION 'points_season_for_notebook_adjustment_not_found'
        USING ERRCODE = '23514';
    END IF;

    INSERT INTO public.points_transactions (
      service_id, service_student_id, season_id, transaction_type, points,
      source_type, source_id, operation_id, description, metadata
    )
    VALUES (
      v_service_id, v_membership_id, v_season_id, 'adjustment', v_delta,
      'notebook_submission_adjustment', pg_catalog.gen_random_uuid(),
      pg_catalog.gen_random_uuid(),
      CASE WHEN TG_OP = 'UPDATE'
        THEN 'Correction for updated Spiritual Notebook submission'
        ELSE 'Reversal for deleted Spiritual Notebook submission'
      END,
      pg_catalog.jsonb_build_object(
        'submission_id', v_submission_id,
        'old_total_points', v_old_total,
        'new_total_points', v_new_total,
        'operation', TG_OP
      )
    );
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.adjust_points_for_notebook_mutation()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER spiritual_notebook_submission_points_adjustment
  AFTER UPDATE OR DELETE ON public.spiritual_notebook_submissions
  FOR EACH ROW EXECUTE FUNCTION private.adjust_points_for_notebook_mutation();

-- Idempotent reconciliation credits every existing submission into that
-- service's earliest (initial) season. It never edits or deletes notebook data.
CREATE OR REPLACE FUNCTION public.reconcile_spiritual_notebook_points(
  p_service_id uuid DEFAULT NULL
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_inserted bigint;
BEGIN
  IF (SELECT auth.uid()) IS NOT NULL
     AND NOT (SELECT private.is_super_admin()) THEN
    RAISE EXCEPTION 'service_role_or_database_owner_required'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.points_transactions (
    service_id, service_student_id, season_id, transaction_type, points,
    source_type, source_id, operation_id, description, metadata
  )
  SELECT
    s.service_id,
    s.service_student_id,
    initial_season.id,
    'earn',
    s.total_points,
    'spiritual_notebook_submission',
    s.id,
    pg_catalog.gen_random_uuid(),
    'Reconciled Spiritual Notebook submission',
    pg_catalog.jsonb_build_object(
      'submission_id', s.id,
      'period_start', s.period_start,
      'period_end', s.period_end,
      'reconciled', true
    )
  FROM public.spiritual_notebook_submissions s
  JOIN LATERAL (
    SELECT ps.id
    FROM public.points_seasons ps
    WHERE ps.service_id = s.service_id
    ORDER BY ps.started_at ASC, ps.id ASC
    LIMIT 1
  ) initial_season ON true
  WHERE s.total_points > 0
    AND (p_service_id IS NULL OR s.service_id = p_service_id)
  ON CONFLICT (source_type, source_id) DO NOTHING;

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  RETURN v_inserted;
END;
$function$;
REVOKE ALL ON FUNCTION public.reconcile_spiritual_notebook_points(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reconcile_spiritual_notebook_points(uuid)
  TO service_role;

-- Seed historical submissions once. Reconciliation remains callable by service_role
-- for safe repair and always targets the service's initial season.
SELECT public.reconcile_spiritual_notebook_points(NULL);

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
    AND ss.student_id = p_student_id
  ORDER BY CASE WHEN ss.status::text = 'active' THEN 0 ELSE 1 END, ss.id
  LIMIT 1;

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
REVOKE ALL ON FUNCTION public.get_student_points_balance(uuid, uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_student_points_balance(uuid, uuid)
  TO authenticated;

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
    AND ss.student_id = p_student_id
  ORDER BY CASE WHEN ss.status::text = 'active' THEN 0 ELSE 1 END, ss.id
  LIMIT 1;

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
REVOKE ALL ON FUNCTION public.get_points_transaction_history(uuid, uuid, integer, integer)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_points_transaction_history(uuid, uuid, integer, integer)
  TO authenticated;

-- Season reset is restricted to service_role. A later-phase Edge Function will
-- verify the caller's password before invoking this privileged operation; it is
-- intentionally not callable directly by authenticated clients.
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
  IF (SELECT auth.role()) IS DISTINCT FROM 'service_role'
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
REVOKE ALL ON FUNCTION public.reset_points_season(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_points_season(uuid)
  TO service_role;
COMMENT ON FUNCTION public.reset_points_season(uuid) IS
  'Service-role only. A later-phase password-verifying Edge Function is the sole intended caller.'

-- Reconciliation query (all seasons; compares total notebook awards to all ledger
-- earn rows and is unaffected by season resets):
-- SELECT s.service_id,
--        COALESCE(n.notebook_total, 0) AS notebook_total,
--        COALESCE(l.ledger_earned_total, 0) AS ledger_earned_total,
--        COALESCE(n.notebook_total, 0) - COALESCE(l.ledger_earned_total, 0) AS difference
-- FROM (SELECT id AS service_id FROM public.services) s
-- LEFT JOIN (
--   SELECT service_id, SUM(total_points)::bigint AS notebook_total
--   FROM public.spiritual_notebook_submissions GROUP BY service_id
-- ) n USING (service_id)
-- LEFT JOIN (
--   SELECT service_id, SUM(points)::bigint AS ledger_earned_total
--   FROM public.points_transactions
--   WHERE transaction_type = 'earn'
--     AND source_type = 'spiritual_notebook_submission'
--   GROUP BY service_id
-- ) l USING (service_id)
-- ORDER BY s.service_id;
