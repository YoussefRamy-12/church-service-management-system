-- Discovery-based, rollback-only integration runner for the import/link workflow.
-- Run as a database owner on a disposable environment with the two migrations
-- already applied. No persistent fixtures are created; existing rows are selected.
-- Every behavioral check is isolated by a PL/pgSQL exception subtransaction.
BEGIN;

CREATE TEMP TABLE _import_link_runner_results (
  check_name text NOT NULL,
  result text NOT NULL
) ON COMMIT DROP;

DO $runner$
DECLARE
  v_service_a uuid;
  v_service_b uuid;
  v_class_id uuid;
  v_other_class_id uuid;
  v_overall_actor uuid;
  v_target_servant uuid;
  v_wrong_class_servant uuid;
  v_service_b_servant uuid;
  v_super_admin uuid;
  v_student_1 uuid;
  v_student_2 uuid;
  v_student_3 uuid;
  v_student_4 uuid;
  v_name_1 text;
  v_name_2 text;
  v_name_3 text;
  v_name_4 text;
  v_dob_1 date;
  v_dob_2 date;
  v_dob_3 date;
  v_dob_4 date;
  v_phone_1 text;
  v_phone_2 text;
  v_phone_3 text;
  v_phone_4 text;
  v_key uuid := pg_catalog.gen_random_uuid();
  v_result jsonb;
  v_replay jsonb;
  v_msg text;
  v_detail text;
  v_candidate jsonb;
  v_candidate_keys text[];
  v_candidate_ok boolean;
  v_no_other_service_names boolean;
  v_service_a_name text;
  v_service_b_name text;
  v_membership_id uuid;
  v_status text;
  v_class uuid;
  v_idem_different_rejected boolean := false;
BEGIN
  -- Pick service A and a target class that has an active class-level servant.
  SELECT sp.service_id, sp.auth_user_id, sp.class_id
    INTO v_service_a, v_target_servant, v_class_id
  FROM public.servant_profiles sp
  WHERE sp.role::text IN ('class_servant','class_leader')
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
  ORDER BY sp.service_id, sp.class_id, sp.auth_user_id
  LIMIT 1;

  IF v_service_a IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: no active class_servant/class_leader with auth_user_id and class_id');
    RETURN;
  END IF;

  SELECT sp.auth_user_id INTO v_overall_actor
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'overall_leader'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
  ORDER BY sp.auth_user_id
  LIMIT 1;

  IF v_overall_actor IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: selected service has no active overall_leader with auth_user_id');
    RETURN;
  END IF;

  SELECT c.id INTO v_class_id
  FROM public.classes c
  WHERE c.id = v_class_id AND c.service_id = v_service_a;
  IF v_class_id IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('discovery', 'SKIPPED: target servant class is missing or belongs to another service');
    RETURN;
  END IF;

  SELECT sp.auth_user_id INTO v_wrong_class_servant
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'class_servant'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
    AND sp.class_id <> v_class_id
  ORDER BY sp.auth_user_id
  LIMIT 1;

  SELECT sp.class_id INTO v_other_class_id
  FROM public.servant_profiles sp
  WHERE sp.service_id = v_service_a
    AND sp.role::text = 'class_servant'
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND sp.class_id IS NOT NULL
    AND sp.class_id <> v_class_id
  ORDER BY sp.class_id
  LIMIT 1;

  SELECT sp.service_id, sp.auth_user_id
    INTO v_service_b, v_service_b_servant
  FROM public.servant_profiles sp
  WHERE sp.service_id <> v_service_a
    AND sp.role::text IN ('overall_leader','overall_helper','stage_leader','class_leader','class_servant')
    AND sp.account_status::text = 'active'
    AND sp.auth_user_id IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.servant_profiles in_a
      WHERE in_a.service_id = v_service_a
        AND in_a.auth_user_id = sp.auth_user_id
    )
  ORDER BY sp.service_id, sp.auth_user_id
  LIMIT 1;

  SELECT sa.auth_user_id INTO v_super_admin
  FROM public.system_administrators sa
  WHERE sa.status::text = 'active'
    AND sa.auth_user_id IS NOT NULL
  ORDER BY sa.auth_user_id
  LIMIT 1;

  SELECT to_jsonb(s)->>'name' INTO v_service_a_name
  FROM public.services s WHERE s.id = v_service_a;
  SELECT to_jsonb(s)->>'name' INTO v_service_b_name
  FROM public.services s WHERE s.id = v_service_b;

  -- Seed discovery runs as the SQL runner owner so RLS on students does not
  -- hide identities owned by service B. The candidate RPC itself still receives
  -- the overall leader's JWT claims and enforces access to service A.
  CREATE TEMP TABLE _import_link_runner_seed (
    student_id uuid PRIMARY KEY,
    student_name text NOT NULL,
    birth_date date NOT NULL,
    phone text
  ) ON COMMIT DROP;

  INSERT INTO _import_link_runner_seed(student_id,student_name,birth_date,phone)
  SELECT s.id, s.name, s.birth_date, s.phone
  FROM public.students s
  WHERE s.service_id <> v_service_a
    AND s.birth_date IS NOT NULL
    AND s.normalized_name IS NOT NULL
    AND pg_catalog.char_length(s.normalized_name) >= 3
    AND NOT EXISTS (
      SELECT 1 FROM public.service_students ss
      WHERE ss.student_id = s.id AND ss.service_id = v_service_a
    )
  ORDER BY s.id
  LIMIT 100;

  CREATE TEMP TABLE _import_link_runner_candidates (
    student_id uuid PRIMARY KEY,
    student_name text NOT NULL,
    birth_date date NOT NULL,
    phone text
  ) ON COMMIT DROP;

  PERFORM pg_catalog.set_config(
    'request.jwt.claims',
    pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
    true
  );

  INSERT INTO _import_link_runner_candidates(student_id,student_name,birth_date,phone)
  SELECT DISTINCT ON (s.student_id)
    s.student_id,s.student_name,s.birth_date,s.phone
  FROM _import_link_runner_seed s
  CROSS JOIN LATERAL public.find_student_candidates_v2(
    v_service_a,s.student_name,s.birth_date,s.phone
  ) c
  WHERE c.student_id = s.student_id
    AND c.match_score >= 60
    AND c.exists_in_other_service IS TRUE
    AND c.already_in_service IS FALSE
  ORDER BY s.student_id
  LIMIT 4;

  SELECT student_id,student_name,birth_date,phone
    INTO v_student_1,v_name_1,v_dob_1,v_phone_1
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 0 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_2,v_name_2,v_dob_2,v_phone_2
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 1 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_3,v_name_3,v_dob_3,v_phone_3
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 2 LIMIT 1;
  SELECT student_id,student_name,birth_date,phone
    INTO v_student_4,v_name_4,v_dob_4,v_phone_4
  FROM _import_link_runner_candidates ORDER BY student_id OFFSET 3 LIMIT 1;

  INSERT INTO _import_link_runner_results VALUES
    ('discovery', CASE
      WHEN v_student_1 IS NULL THEN 'SKIPPED: no qualifying cross-service candidate student'
      WHEN v_student_2 IS NULL THEN 'SKIPPED: only one qualifying candidate; second-student check unavailable'
      WHEN v_student_3 IS NULL THEN 'SKIPPED: fewer than three qualifying candidates; direct-insert checks may be unavailable'
      WHEN v_student_4 IS NULL THEN 'SKIPPED: fewer than four qualifying candidates; super-admin direct-insert check unavailable'
      ELSE 'PASS: selected service, actors, class, and four distinct cross-service candidates'
    END);

  -- 1. Overall leader links the first candidate. The exception block is a
  -- savepoint: a failure is recorded and does not abort subsequent checks.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
        v_class_id,NULL,'runner overall leader',NULL
      );
      EXECUTE 'RESET ROLE';

      SELECT ss.id,ss.status,ss.class_id
        INTO v_membership_id,v_status,v_class
      FROM public.service_students ss
      WHERE ss.student_id = v_student_1 AND ss.service_id = v_service_a;

      IF v_result->>'outcome' = 'linked_existing'
         AND v_membership_id IS NOT NULL
         AND v_status = 'active' AND v_class = v_class_id THEN
        INSERT INTO _import_link_runner_results VALUES ('overall leader link','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('overall leader link','FAIL: RPC result or active class membership did not match expectation');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('overall leader link','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('overall leader link','SKIPPED: no candidate student');
  END IF;

  -- 2. Same idempotency key and exact payload must replay the identical JSON.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_replay := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
        v_class_id,NULL,'runner overall leader',NULL
      );
      EXECUTE 'RESET ROLE';
      IF v_replay = v_result THEN
        INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('idempotency exact replay','FAIL: replay JSON differs from first result');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('idempotency exact replay','SKIPPED: no candidate student');
  END IF;

  -- 3. Reusing the same key with a changed payload must be rejected.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_1,v_name_1,v_dob_1,v_phone_1,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',v_key,
          v_class_id,NULL,'changed payload',NULL
        );
        v_idem_different_rejected := false;
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
        v_idem_different_rejected := v_msg = 'idempotency_key_reused_with_different_payload';
      END;
      EXECUTE 'RESET ROLE';
      IF v_idem_different_rejected THEN
        INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('idempotency changed payload','FAIL: changed payload was not rejected with the expected idempotency error');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES ('idempotency changed payload','SKIPPED: no candidate student');
  END IF;

  -- 4. A class servant/leader assigned to the target class links candidate 2.
  IF v_target_servant IS NOT NULL AND v_student_2 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_target_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      v_result := public.register_service_student_v3(
        v_service_a,'link_existing',v_student_2,v_name_2,v_dob_2,v_phone_2,
        NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
        v_class_id,NULL,'runner target class servant',NULL
      );
      EXECUTE 'RESET ROLE';

      IF v_result->>'outcome' = 'linked_existing'
         AND EXISTS (
           SELECT 1 FROM public.service_students ss
           WHERE ss.student_id=v_student_2 AND ss.service_id=v_service_a
             AND ss.status='active' AND ss.class_id=v_class_id
         ) THEN
        INSERT INTO _import_link_runner_results VALUES ('target-class servant link','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('target-class servant link','FAIL: RPC result or active class membership did not match expectation');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('target-class servant link','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('target-class servant link','SKIPPED: no target-class servant or second candidate student');
  END IF;

  -- 5. An active class servant assigned to another class must be rejected.
  IF v_wrong_class_servant IS NOT NULL AND v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_wrong_class_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_3,v_name_3,v_dob_3,v_phone_3,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
          v_class_id,NULL,'runner wrong class',NULL
        );
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'verified_link_requires_overall_or_target_class_access' THEN
        INSERT INTO _import_link_runner_results VALUES ('wrong-class servant rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('wrong-class servant rejected','FAIL: expected verified_link_requires_overall_or_target_class_access; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('wrong-class servant rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('wrong-class servant rejected','SKIPPED: no other-class servant or third candidate student');
  END IF;

  -- 6. A servant belonging only to service B cannot access service A.
  IF v_service_b_servant IS NOT NULL AND v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_service_b_servant,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        PERFORM public.register_service_student_v3(
          v_service_a,'link_existing',v_student_3,v_name_3,v_dob_3,v_phone_3,
          NULL,NULL,'Runner',false,pg_catalog.now(),'active',pg_catalog.gen_random_uuid(),
          v_class_id,NULL,'runner other service',NULL
        );
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'service_access_required' THEN
        INSERT INTO _import_link_runner_results VALUES ('other-service servant rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('other-service servant rejected','FAIL: expected service_access_required; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('other-service servant rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('other-service servant rejected','SKIPPED: no eligible service-B servant or third candidate student');
  END IF;

  -- 7. Direct INSERT by overall leader must fail at the trigger, not via a
  -- forged custom setting. Student 3 is reserved for these direct-insert checks.
  IF v_student_3 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        INSERT INTO public.service_students(
          student_id,service_id,class_id,enrollment_date,status,grade
        ) VALUES (v_student_3,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'cross_service_identity_link_requires_verified_workflow' THEN
        INSERT INTO _import_link_runner_results VALUES ('direct insert rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('direct insert rejected','FAIL: expected cross_service_identity_link_requires_verified_workflow; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('direct insert rejected','FAIL: '||v_msg);
    END;

    -- 8. A client-controlled GUC must not impersonate the trusted RPC stack.
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      PERFORM pg_catalog.set_config('app.verified_student_link', 'true', true);
      EXECUTE 'SET LOCAL ROLE authenticated';
      BEGIN
        INSERT INTO public.service_students(
          student_id,service_id,class_id,enrollment_date,status,grade
        ) VALUES (v_student_3,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
        v_msg := 'unexpected_success';
      EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      END;
      EXECUTE 'RESET ROLE';
      IF v_msg = 'cross_service_identity_link_requires_verified_workflow' THEN
        INSERT INTO _import_link_runner_results VALUES ('forged setting direct insert rejected','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('forged setting direct insert rejected','FAIL: expected cross_service_identity_link_requires_verified_workflow; got '||v_msg);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('forged setting direct insert rejected','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('direct insert rejected','SKIPPED: fewer than three candidate students');
    INSERT INTO _import_link_runner_results VALUES
      ('forged setting direct insert rejected','SKIPPED: fewer than three candidate students');
  END IF;

  -- 9. Super-admin direct insert remains allowed. This is a separate unused
  -- candidate, so the unique (student_id,service_id) constraint is not hit.
  IF v_super_admin IS NOT NULL AND v_student_4 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_super_admin,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      INSERT INTO public.service_students(
        student_id,service_id,class_id,enrollment_date,status,grade
      ) VALUES (v_student_4,v_service_a,v_class_id,pg_catalog.now(),'active','Runner');
      EXECUTE 'RESET ROLE';
      IF EXISTS (
        SELECT 1 FROM public.service_students ss
        WHERE ss.student_id=v_student_4 AND ss.service_id=v_service_a
          AND ss.status='active' AND ss.class_id=v_class_id
      ) THEN
        INSERT INTO _import_link_runner_results VALUES ('super-admin direct insert','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('super-admin direct insert','FAIL: membership row not found after insert');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('super-admin direct insert','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('super-admin direct insert','SKIPPED: no active super-admin or fourth candidate student');
  END IF;

  -- 10. Candidate output contract and cross-service indicator. The returned
  -- table contract is exactly the eleven declared columns in the v2 function.
  IF v_student_1 IS NOT NULL THEN
    BEGIN
      PERFORM pg_catalog.set_config(
        'request.jwt.claims',
        pg_catalog.jsonb_build_object('sub',v_overall_actor,'role','authenticated')::text,
        true
      );
      EXECUTE 'SET LOCAL ROLE authenticated';
      SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(c))
        INTO v_candidate
      FROM public.find_student_candidates_v2(
        v_service_a,v_name_1,v_dob_1,v_phone_1
      ) c;
      EXECUTE 'RESET ROLE';

      SELECT array_agg(keys.key ORDER BY keys.key) INTO v_candidate_keys
      FROM pg_catalog.jsonb_object_keys(v_candidate->0) AS keys(key);
      v_candidate_ok :=
        v_candidate IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM pg_catalog.jsonb_array_elements(v_candidate) AS rows(candidate_row)
          WHERE rows.candidate_row->>'student_id' = v_student_1::text
            AND rows.candidate_row->>'exists_in_other_service' = 'true'
        )
        AND v_candidate_keys = ARRAY[
          'age','already_in_service','birth_date_matches','display_name',
          'exists_in_other_service','match_score','match_strength',
          'name_similarity','phone_last3','phone_matches','student_id'
        ]::text[]
        AND NOT EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_candidate) AS rows(candidate_row)
          WHERE (SELECT array_agg(keys.key ORDER BY keys.key)
                 FROM pg_catalog.jsonb_object_keys(rows.candidate_row) AS keys(key))
                <> ARRAY[
                  'age','already_in_service','birth_date_matches','display_name',
                  'exists_in_other_service','match_score','match_strength',
                  'name_similarity','phone_last3','phone_matches','student_id'
                ]::text[]
        );

      SELECT NOT EXISTS (
        SELECT 1
        FROM public.services svc
        WHERE svc.id <> v_service_a
          AND NULLIF(COALESCE(
                pg_catalog.to_jsonb(svc)->>'name',
                pg_catalog.to_jsonb(svc)->>'service_name',
                pg_catalog.to_jsonb(svc)->>'title'
              ),'') IS NOT NULL
          AND v_candidate::text ILIKE '%' || COALESCE(
                pg_catalog.to_jsonb(svc)->>'name',
                pg_catalog.to_jsonb(svc)->>'service_name',
                pg_catalog.to_jsonb(svc)->>'title'
              ) || '%'
      ) INTO v_no_other_service_names;

      IF v_candidate_ok THEN
        INSERT INTO _import_link_runner_results VALUES ('candidate output contract and other-service flag','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('candidate output contract and other-service flag','FAIL: candidate rows differ from the eleven-column contract or selected row lacks exists_in_other_service=true');
      END IF;
      IF v_no_other_service_names THEN
        INSERT INTO _import_link_runner_results VALUES ('candidate rows hide other service names','PASS');
      ELSE
        INSERT INTO _import_link_runner_results VALUES
          ('candidate rows hide other service names','FAIL: a candidate row contains an other-service name');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
      EXECUTE 'RESET ROLE';
      INSERT INTO _import_link_runner_results VALUES ('candidate output contract and other-service flag','FAIL: '||v_msg);
      INSERT INTO _import_link_runner_results VALUES ('candidate rows hide other service names','FAIL: '||v_msg);
    END;
  ELSE
    INSERT INTO _import_link_runner_results VALUES
      ('candidate output contract and other-service flag','SKIPPED: no candidate student');
    INSERT INTO _import_link_runner_results VALUES
      ('candidate rows hide other service names','SKIPPED: no candidate student');
  END IF;

  IF v_wrong_class_servant IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('wrong-class servant discovery','SKIPPED: no active class_servant assigned to a different class in service A');
  END IF;
  IF v_service_b_servant IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('other-service servant discovery','SKIPPED: no active servant in another service without a profile in service A');
  END IF;
  IF v_super_admin IS NULL THEN
    INSERT INTO _import_link_runner_results VALUES
      ('super-admin discovery','SKIPPED: no active system administrator');
  END IF;
END;
$runner$;

SELECT check_name, result
FROM _import_link_runner_results
ORDER BY check_name;

ROLLBACK;
