# Import/link-existing SQL verification runbook

Static/manual verification only. Do not apply the migration to production as part of this runbook.
Use a disposable Supabase branch/database with existing fixture users, services and classes.
Replace every UUID in the fixture block before running. Execute the complete script as one
transaction in the Supabase SQL editor; the final statement is ROLLBACK.

## Fixture values

- `v_actor_id`: platform super-admin fixture used for cross-service linking.
- `v_unauthorized_actor_id`: authenticated user with no access to the other service.
- `v_class_servant_actor_id`: class-servant fixture with destination-service access but no access to the unassigned class.
- `v_destination_service_id`: service the new membership will belong to.
- `v_other_service_id`: a different service, used to test foreign-class rejection.
- `v_accessible_class_id`: class in destination service accessible to the actor.
- `v_unassigned_class_id`: class in destination service not accessible to actor.
- `v_foreign_class_id`: class in the other service.
- `v_existing_student_id`: global student with a matching name/DOB/phone and no membership in destination service.
- `v_name`, `v_birth_date`, `v_phone`: values that produce a candidate score >= 60 for that student.
- The actor must be a platform super-admin for the cross-service link tests below. The current
  `private.enforce_verified_student_membership_link` trigger still restricts cross-service
  membership inserts to super-admins; v3 does not silently bypass that existing restriction.

## Transactional assertions

```sql
BEGIN;

DO $runbook$
DECLARE
  v_actor_id uuid := '00000000-0000-0000-0000-000000000001';
  v_unauthorized_actor_id uuid := '00000000-0000-0000-0000-000000000008';
  v_class_servant_actor_id uuid := '00000000-0000-0000-0000-000000000009';
  v_destination_service_id uuid := '00000000-0000-0000-0000-000000000002';
  v_other_service_id uuid := '00000000-0000-0000-0000-000000000003';
  v_accessible_class_id uuid := '00000000-0000-0000-0000-000000000004';
  v_unassigned_class_id uuid := '00000000-0000-0000-0000-000000000005';
  v_foreign_class_id uuid := '00000000-0000-0000-0000-000000000006';
  v_existing_student_id uuid := '00000000-0000-0000-0000-000000000007';
  v_name text := 'REPLACE WITH MATCHING STUDENT NAME';
  v_birth_date date := DATE '2012-01-01';
  v_phone text := '01000000000';
  v_key uuid := gen_random_uuid();
  v_enrollment_date timestamptz := now();
  v_import_run_id uuid := gen_random_uuid();
  v_result jsonb;
  v_link_result jsonb;
  v_replay jsonb;
  v_before jsonb;
  v_after jsonb;
  v_membership_id uuid;
  v_events integer;
  v_failed boolean;
BEGIN
  IF v_actor_id::text LIKE '00000000-0000-0000-0000-00000000000%' THEN
    RAISE EXCEPTION 'Replace all fixture UUIDs and student values before running';
  END IF;

  PERFORM set_config('request.jwt.claim.sub',v_actor_id::text,true);
  PERFORM set_config('request.jwt.claim.role','authenticated',true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 1. Authorized lookup returns only privacy-safe candidate columns.
  IF NOT EXISTS (
    SELECT 1 FROM public.find_student_candidates_v2(
      v_destination_service_id,v_name,v_birth_date,v_phone
    ) c WHERE c.student_id=v_existing_student_id
  ) THEN RAISE EXCEPTION 'authorized lookup did not return expected candidate'; END IF;

  -- 2. Unauthorized service lookup is rejected under a separate non-admin actor.
  PERFORM set_config('request.jwt.claim.sub',v_unauthorized_actor_id::text,true);
  v_failed := false;
  BEGIN
    PERFORM * FROM public.find_student_candidates_v2(
      v_other_service_id,v_name,v_birth_date,v_phone
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'unauthorized service lookup was not rejected'; END IF;
  PERFORM set_config('request.jwt.claim.sub',v_actor_id::text,true);

  -- 3. Candidate v2 has no private fields in its declared result contract.
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc p,
      LATERAL pg_catalog.unnest(p.proargnames) a(n)
    WHERE p.oid='public.find_student_candidates_v2(uuid,text,date,text)'::regprocedure
      AND a.n IN ('service_names','phone','birth_date','school','grade','photo_path',
                  'guardian_name','guardian_phone','medical_notes','confidential_notes')
  ) THEN RAISE EXCEPTION 'candidate v2 exposes a private field'; END IF;

  -- 4/5. Linking creates one membership and does not update/create a students row.
  SELECT to_jsonb(s) INTO v_before FROM public.students s WHERE s.id=v_existing_student_id;
  v_link_result := public.register_service_student_v3(
    v_destination_service_id,'link_existing',v_existing_student_id,
    v_name,v_birth_date,v_phone,NULL,'Imported school','Grade 5',false,
    v_enrollment_date,'active',v_key,v_accessible_class_id,NULL,'Import test note',v_import_run_id
  );
  IF v_link_result->>'outcome' <> 'linked_existing' THEN
    RAISE EXCEPTION 'link outcome mismatch: %',v_link_result;
  END IF;
  v_membership_id := (v_link_result->>'membership_id')::uuid;
  IF NOT EXISTS (SELECT 1 FROM public.service_students ss
    WHERE ss.id=v_membership_id AND ss.student_id=v_existing_student_id
      AND ss.service_id=v_destination_service_id) THEN
    RAISE EXCEPTION 'link did not create destination membership';
  END IF;
  SELECT to_jsonb(s) INTO v_after FROM public.students s WHERE s.id=v_existing_student_id;
  IF v_before IS DISTINCT FROM v_after THEN
    RAISE EXCEPTION 'students identity row changed during link';
  END IF;

  -- 6. A class from another service is rejected before membership insertion.
  v_failed := false;
  BEGIN
    PERFORM public.register_service_student_v3(
      v_destination_service_id,'create_new',NULL,
      'Fixture Foreign Class Student',DATE '2013-01-01','01000000001',NULL,NULL,
      'Grade 5',false,v_enrollment_date,'active',gen_random_uuid(),
      v_foreign_class_id,NULL,NULL,NULL
    );
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'foreign-service class was not rejected'; END IF;

  -- 7. Class-servant with no access to a same-service class gets pending/proposed.
  PERFORM set_config('request.jwt.claim.sub',v_class_servant_actor_id::text,true);
  v_result := public.register_service_student_v3(
    v_destination_service_id,'create_new',NULL,
    'Fixture Pending Class Student',DATE '2013-01-02','01000000002',NULL,NULL,
    'Grade 5',false,v_enrollment_date,'active',gen_random_uuid(),
    v_unassigned_class_id,NULL,NULL,NULL
  );
  IF v_result->>'membership_status' <> 'pending'
     OR v_result->>'effective_class_id' IS NOT NULL THEN
    RAISE EXCEPTION 'unauthorized class assignment was not forced pending: %',v_result;
  END IF;
  PERFORM set_config('request.jwt.claim.sub',v_actor_id::text,true);

  -- 8. Already-in-destination membership is rejected.
  v_failed := false;
  BEGIN
    PERFORM public.register_service_student_v3(
      v_destination_service_id,'link_existing',v_existing_student_id,
      v_name,v_birth_date,v_phone,NULL,'Imported school','Grade 5',false,
      v_enrollment_date,'active',gen_random_uuid(),v_accessible_class_id,NULL,'Second link',NULL
    );
  EXCEPTION WHEN unique_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'already-in-service link was not rejected'; END IF;

  -- 9. Same idempotency key and identical payload replays the exact result.
  v_replay := public.register_service_student_v3(
    v_destination_service_id,'link_existing',v_existing_student_id,
    v_name,v_birth_date,v_phone,NULL,'Imported school','Grade 5',false,
    v_enrollment_date,'active',v_key,v_accessible_class_id,NULL,'Import test note',v_import_run_id
  );
  IF v_replay->>'membership_id' IS DISTINCT FROM v_link_result->>'membership_id'
     OR v_replay->>'outcome' IS DISTINCT FROM v_link_result->>'outcome' THEN
    RAISE EXCEPTION 'idempotent replay returned a different result';
  END IF;

  -- 10. Same key with a changed payload is rejected.
  v_failed := false;
  BEGIN
    PERFORM public.register_service_student_v3(
      v_destination_service_id,'link_existing',v_existing_student_id,
      v_name || ' changed',v_birth_date,v_phone,NULL,'Imported school','Grade 5',false,
      v_enrollment_date,'active',v_key,v_accessible_class_id,NULL,'Import test note',v_import_run_id
    );
  EXCEPTION WHEN invalid_parameter_value THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'idempotency key payload mismatch was not rejected'; END IF;

  -- 11. Exactly one audit event for this actor/key.
  SELECT count(*) INTO v_events FROM public.student_identity_link_events e
  WHERE e.decided_by=v_actor_id AND e.idempotency_key=v_key;
  IF v_events <> 1 THEN RAISE EXCEPTION 'expected one audit event, found %',v_events; END IF;
END;
$runbook$;

ROLLBACK;
```

## Notes

- This runbook requires a fixture actor with super-admin rights for cross-service linking because
  the existing trigger `private.enforce_verified_student_membership_link` has not been weakened.
- The unauthorized-class case requires a class-scoped servant who can access the destination
  service but cannot access the selected class. A service overall leader/helper will correctly
  receive an active membership instead.
- Do not use real student data. The transaction is rolled back, but fixture IDs and test values
  must still be from a disposable environment.
