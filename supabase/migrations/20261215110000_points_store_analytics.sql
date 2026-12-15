-- Phase 5: leadership-only points analytics.
-- Analytics are derived exclusively from the immutable points ledger. No notebook
-- submission tables are read by these RPCs.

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

REVOKE ALL ON FUNCTION public.get_points_seasons(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_points_seasons(uuid)
  TO authenticated;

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

REVOKE ALL ON FUNCTION public.get_points_analytics(uuid, text, uuid, boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_points_analytics(uuid, text, uuid, boolean)
  TO authenticated;
