-- Phase 6: fresh, service-scoped points-card export data.
-- Only card fields are returned; contact and identity data are never exposed.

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

REVOKE ALL ON FUNCTION public.get_points_cards_data(uuid, uuid, uuid[])
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_points_cards_data(uuid, uuid, uuid[])
  TO authenticated;
