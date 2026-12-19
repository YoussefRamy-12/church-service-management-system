# Import/link-existing SQL verification runbook

Static/manual verification only. Do not apply the migration to production as part of this runbook.
Use a disposable Supabase branch/database with existing fixture users, services and classes.
Replace every UUID in the fixture block before running. Execute the complete script as one
transaction in the Supabase SQL editor; the final statement is ROLLBACK.

## Fixture values

- Phase 1 fixtures: the original transaction uses a super-admin actor.
- `v_unauthorized_actor_id`: authenticated user with no access to the other service.
- `v_class_servant_actor_id`: class-servant fixture with destination-service access but no access to the unassigned class.
- `v_destination_service_id`: service the new membership will belong to.
- `v_other_service_id`: a different service, used to test foreign-class rejection.
- `v_accessible_class_id`: class in destination service accessible to the actor.
- `v_unassigned_class_id`: class in destination service not accessible to actor.
- `v_foreign_class_id`: class in the other service.
- `v_existing_student_id`: global student with a matching name/DOB/phone and no membership in destination service.
- `v_name`, `v_birth_date`, `v_phone`: values that produce a candidate score >= 60 for that student.
- Phase 1.1 fixtures below separately exercise overall leaders, class servants, other-service servants, and super-admins.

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


## Phase 1.1 — trigger authorization tests

Run this second block in the same disposable environment. Use five authenticated actors:
an overall leader of the destination service, a class servant assigned to the target class,
a class servant assigned to a different class in the same service, a servant belonging only
to a different service, and a platform super-admin. The four linked students must be global
identities owned by another service and have no membership in the destination service.
Use unique matching names/DOB/phones that score at least 60.

```sql
BEGIN;

DO $phase_11$
DECLARE
  v_overall_leader uuid := '10000000-0000-0000-0000-000000000001';
  v_target_class_servant uuid := '10000000-0000-0000-0000-000000000002';
  v_other_class_servant uuid := '10000000-0000-0000-0000-000000000003';
  v_other_service_servant uuid := '10000000-0000-0000-0000-000000000004';
  v_super_admin uuid := '10000000-0000-0000-0000-000000000005';
  v_destination_service uuid := '20000000-0000-0000-0000-000000000001';
  v_other_service uuid := '20000000-0000-0000-0000-000000000002';
  v_target_class uuid := '30000000-0000-0000-0000-000000000001';
  v_other_class uuid := '30000000-0000-0000-0000-000000000002';
  v_student_overall uuid := '40000000-0000-0000-0000-000000000001';
  v_student_class uuid := '40000000-0000-0000-0000-000000000002';
  v_student_wrong_class uuid := '40000000-0000-0000-0000-000000000003';
  v_student_other_service uuid := '40000000-0000-0000-0000-000000000004';
  v_student_super uuid := '40000000-0000-0000-0000-000000000005';
  v_enrollment timestamptz := now();
  v_failed boolean;
  v_result jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.role','authenticated',true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- (a) Overall leader can link a cross-service identity.
  PERFORM set_config('request.jwt.claim.sub',v_overall_leader::text,true);
  v_result := public.register_service_student_v3(
    v_destination_service,'link_existing',v_student_overall,
    'Fixture Overall Link',DATE '2012-01-01','01011111111',NULL,NULL,'Grade 5',false,
    v_enrollment,'active',gen_random_uuid(),v_target_class,NULL,NULL,NULL
  );
  IF v_result->>'outcome' <> 'linked_existing' THEN
    RAISE EXCEPTION 'overall leader link failed: %',v_result;
  END IF;

  -- (b) Class servant assigned to the target class can link.
  PERFORM set_config('request.jwt.claim.sub',v_target_class_servant::text,true);
  v_result := public.register_service_student_v3(
    v_destination_service,'link_existing',v_student_class,
    'Fixture Target Class Link',DATE '2012-02-02','01022222222',NULL,NULL,'Grade 5',false,
    v_enrollment,'active',gen_random_uuid(),v_target_class,NULL,NULL,NULL
  );
  IF v_result->>'outcome' <> 'linked_existing' THEN
    RAISE EXCEPTION 'target class servant link failed: %',v_result;
  END IF;

  -- (c) Class servant of another class is rejected, not downgraded to pending.
  PERFORM set_config('request.jwt.claim.sub',v_other_class_servant::text,true);
  v_failed := false;
  BEGIN
    PERFORM public.register_service_student_v3(
      v_destination_service,'link_existing',v_student_wrong_class,
      'Fixture Wrong Class Link',DATE '2012-03-03','01033333333',NULL,NULL,'Grade 5',false,
      v_enrollment,'active',gen_random_uuid(),v_target_class,NULL,NULL,NULL
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'servant of another class was not rejected'; END IF;

  -- (d) Servant of another service cannot link into the destination service.
  PERFORM set_config('request.jwt.claim.sub',v_other_service_servant::text,true);
  v_failed := false;
  BEGIN
    PERFORM public.register_service_student_v3(
      v_destination_service,'link_existing',v_student_other_service,
      'Fixture Other Service Link',DATE '2012-04-04','01044444444',NULL,NULL,'Grade 5',false,
      v_enrollment,'active',gen_random_uuid(),v_target_class,NULL,NULL,NULL
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'different-service servant was not rejected'; END IF;

  -- (e) Direct INSERT by an overall leader remains rejected by the trigger.
  PERFORM set_config('request.jwt.claim.sub',v_overall_leader::text,true);
  v_failed := false;
  BEGIN
    INSERT INTO public.service_students(
      student_id,service_id,class_id,enrollment_date,status,school,grade,is_deacon
    ) VALUES (
      v_student_wrong_class,v_destination_service,v_target_class,
      v_enrollment,'active','Direct insert test','Grade 5',false
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'overall leader direct insert unexpectedly succeeded'; END IF;

  -- (g) A client-set custom GUC is not a trusted verification signal.
  -- Even a correctly shaped-looking value cannot create the real v3 call stack.
  PERFORM set_config(
    'app.__csm_internal_verified_cross_service_link_9d7c41a8f2b64e3a',
    jsonb_build_object(
      'actor_id',v_overall_leader,
      'student_id',v_student_wrong_class,
      'service_id',v_destination_service
    )::text,
    true
  );
  v_failed := false;
  BEGIN
    INSERT INTO public.service_students(
      student_id,service_id,class_id,enrollment_date,status,school,grade,is_deacon
    ) VALUES (
      v_student_wrong_class,v_destination_service,v_target_class,
      v_enrollment,'active','Forged setting test','Grade 5',false
    );
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'client-set signal bypassed trigger'; END IF;

  -- (f) Super-admin linking remains allowed.
  PERFORM set_config('request.jwt.claim.sub',v_super_admin::text,true);
  v_result := public.register_service_student_v3(
    v_destination_service,'link_existing',v_student_super,
    'Fixture Super Admin Link',DATE '2012-05-05','01055555555',NULL,NULL,'Grade 5',false,
    v_enrollment,'active',gen_random_uuid(),v_target_class,NULL,NULL,NULL
  );
  IF v_result->>'outcome' <> 'linked_existing' THEN
    RAISE EXCEPTION 'super-admin link behavior changed: %',v_result;
  END IF;
END;
$phase_11$;

ROLLBACK;
```

All placeholder UUIDs and names must be replaced with real fixture values and role assignments
in a disposable database. The direct-insert tests deliberately use the overall leader's
permitted target-service class so that RLS does not mask the trigger assertion.

## Notes

- Phase 1 uses a super-admin fixture; Phase 1.1 separately verifies overall-leader and target-class-servant links through the verified RPC.
- A class servant assigned to another class is rejected for `link_existing`; this differs from `create_new`, where an inaccessible requested class is converted to a pending proposal.
- The trigger checks the real PL/pgSQL call stack for `register_service_student_v3`; custom GUC values are ignored. Do not use real student data. The transaction is rolled back, but fixture IDs and test values must still be from a disposable environment.
