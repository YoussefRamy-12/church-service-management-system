-- Phase 7: password-verified, actor-scoped points season reset.
-- The Edge Function verifies the password and invokes the service-role-only RPC.
-- Ledger rows remain immutable and are never deleted.

CREATE TABLE public.points_season_resets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
  closed_season_id uuid NOT NULL REFERENCES public.points_seasons(id) ON DELETE RESTRICT,
  new_season_id uuid NOT NULL REFERENCES public.points_seasons(id) ON DELETE RESTRICT,
  performed_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  performed_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  students_with_balance integer NOT NULL CHECK (students_with_balance >= 0),
  points_cleared bigint NOT NULL CHECK (points_cleared >= 0),
  source text NOT NULL DEFAULT 'edge_function'
    CHECK (source = 'edge_function'),
  CONSTRAINT points_season_resets_closed_unique UNIQUE (closed_season_id),
  CONSTRAINT points_season_resets_new_unique UNIQUE (new_season_id),
  CONSTRAINT points_season_resets_distinct_seasons CHECK (closed_season_id <> new_season_id)
);

CREATE INDEX points_season_resets_service_performed_idx
  ON public.points_season_resets(service_id, performed_at DESC);

ALTER TABLE public.points_season_resets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.points_season_resets FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.points_season_resets TO authenticated;
GRANT ALL ON TABLE public.points_season_resets TO service_role;

CREATE POLICY points_season_resets_admin_read
  ON public.points_season_resets FOR SELECT TO authenticated
  USING (
    (SELECT private.is_super_admin())
    OR (SELECT private.is_overall_admin_for_service(service_id))
  );

CREATE TABLE public.points_reset_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  service_id uuid NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
  attempted_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp(),
  succeeded boolean NOT NULL
);

CREATE INDEX points_reset_attempts_throttle_idx
  ON public.points_reset_attempts(user_id, service_id, attempted_at DESC)
  WHERE succeeded = false;

ALTER TABLE public.points_reset_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.points_reset_attempts FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.points_reset_attempts TO service_role;

-- Actor-ID variant: unlike the session helpers, this never depends on auth.uid().
CREATE OR REPLACE FUNCTION private.is_points_reset_actor_for_service(
  p_actor uuid,
  p_service_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT p_actor IS NOT NULL
    AND p_service_id IS NOT NULL
    AND (
      EXISTS (
        SELECT 1
        FROM public.system_administrators sa
        WHERE sa.auth_user_id = p_actor
          AND sa.status = 'active'
      )
      OR EXISTS (
        SELECT 1
        FROM public.servant_profiles sp
        WHERE sp.auth_user_id = p_actor
          AND sp.service_id = p_service_id
          AND sp.account_status = 'active'
          AND sp.role IN (
            'overall_leader'::public.servant_role,
            'overall_helper'::public.servant_role
          )
      )
    );
$function$;
REVOKE ALL ON FUNCTION private.is_points_reset_actor_for_service(uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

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

REVOKE ALL ON FUNCTION public.reset_points_season_for_actor(uuid, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_points_season_for_actor(uuid, uuid)
  TO service_role;

COMMENT ON TABLE public.points_season_resets IS
  'Audit trail for service points season resets. The points ledger is never deleted.';
COMMENT ON TABLE public.points_reset_attempts IS
  'Service-role-only password verification attempts used to throttle season resets.';
COMMENT ON FUNCTION public.reset_points_season_for_actor(uuid, uuid) IS
  'Atomically closes the current points season, opens a new season, and writes an audit row. Service-role only; actor UUID is independently authorized.';

COMMENT ON FUNCTION public.reset_points_season(uuid) IS
  'Legacy service_role-only reset RPC retained unchanged for compatibility. The password-verifying Edge Function uses reset_points_season_for_actor(uuid, uuid), which performs actor-ID authorization and writes the reset audit row.';
