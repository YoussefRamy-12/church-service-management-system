-- Service branding configuration (additive; existing service rows are preserved).
-- This migration is intentionally written but must be applied only through the
-- project's reviewed migration workflow.

ALTER TABLE public.services
  ADD COLUMN IF NOT EXISTS name_en text,
  ADD COLUMN IF NOT EXISTS description text,
  ADD COLUMN IF NOT EXISTS logo_path text,
  ADD COLUMN IF NOT EXISTS primary_color text,
  ADD COLUMN IF NOT EXISTS secondary_color text,
  ADD COLUMN IF NOT EXISTS accent_color text,
  ADD COLUMN IF NOT EXISTS palette_source text NOT NULL DEFAULT 'auto';

DO $constraints$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_palette_source_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_palette_source_check
      CHECK (palette_source IN ('auto', 'manual'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_primary_color_hex_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_primary_color_hex_check
      CHECK (primary_color IS NULL OR primary_color ~ '^#[0-9A-Fa-f]{6}$');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_secondary_color_hex_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_secondary_color_hex_check
      CHECK (secondary_color IS NULL OR secondary_color ~ '^#[0-9A-Fa-f]{6}$');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_accent_color_hex_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_accent_color_hex_check
      CHECK (accent_color IS NULL OR accent_color ~ '^#[0-9A-Fa-f]{6}$');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_description_length_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_description_length_check
      CHECK (description IS NULL OR char_length(description) <= 1000);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public.services'::regclass
      AND conname = 'services_name_en_length_check'
  ) THEN
    ALTER TABLE public.services
      ADD CONSTRAINT services_name_en_length_check
      CHECK (name_en IS NULL OR char_length(name_en) <= 120);
  END IF;
END;
$constraints$;

-- Add updated_at only when it does not already exist. Existing rows keep NULL;
-- new inserts and updates receive a timestamp through this trigger.
DO $updated_at$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'services'
      AND column_name = 'updated_at'
  ) THEN
    ALTER TABLE public.services ADD COLUMN updated_at timestamptz;

    CREATE OR REPLACE FUNCTION private.set_service_updated_at()
    RETURNS trigger
    LANGUAGE plpgsql
    SET search_path = ''
    AS $function$
    BEGIN
      NEW.updated_at := now();
      RETURN NEW;
    END;
    $function$;

    DROP TRIGGER IF EXISTS services_set_updated_at ON public.services;
    CREATE TRIGGER services_set_updated_at
      BEFORE INSERT OR UPDATE ON public.services
      FOR EACH ROW EXECUTE FUNCTION private.set_service_updated_at();
    REVOKE ALL ON FUNCTION private.set_service_updated_at() FROM PUBLIC, anon, authenticated;
  END IF;
END;
$updated_at$;

-- The existing services UPDATE policy is intentionally unchanged:
-- services_admin_update_service_scope calls
-- private.is_overall_admin_for_service(services.id) in USING and WITH CHECK.
-- No additional table or column grants/policies are introduced here.

INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
VALUES (
  'service-logos',
  'service-logos',
  false,
  2097152,
  ARRAY['image/png', 'image/jpeg', 'image/webp']::text[]
)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    public = false,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- A service member may read that service's logo. private.can_access_service()
-- already includes active system admins and every active servant assignment.
DROP POLICY IF EXISTS service_logos_select_members ON storage.objects;
CREATE POLICY service_logos_select_members
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'service-logos'
    AND storage.objects.name ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)$'
    AND EXISTS (
      SELECT 1
      FROM public.services s
      WHERE s.id::text = split_part(storage.objects.name, '/', 1)
        AND (SELECT private.can_access_service(s.id))
    )
  );

DROP POLICY IF EXISTS service_logos_insert_admins ON storage.objects;
CREATE POLICY service_logos_insert_admins
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'service-logos'
    AND storage.objects.name ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)$'
    AND EXISTS (
      SELECT 1
      FROM public.services s
      WHERE s.id::text = split_part(storage.objects.name, '/', 1)
        AND (SELECT private.is_overall_admin_for_service(s.id))
    )
  );

DROP POLICY IF EXISTS service_logos_update_admins ON storage.objects;
CREATE POLICY service_logos_update_admins
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'service-logos'
    AND storage.objects.name ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)$'
    AND EXISTS (
      SELECT 1
      FROM public.services s
      WHERE s.id::text = split_part(storage.objects.name, '/', 1)
        AND (SELECT private.is_overall_admin_for_service(s.id))
    )
  )
  WITH CHECK (
    bucket_id = 'service-logos'
    AND storage.objects.name ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)$'
    AND EXISTS (
      SELECT 1
      FROM public.services s
      WHERE s.id::text = split_part(storage.objects.name, '/', 1)
        AND (SELECT private.is_overall_admin_for_service(s.id))
    )
  );

DROP POLICY IF EXISTS service_logos_delete_admins ON storage.objects;
CREATE POLICY service_logos_delete_admins
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'service-logos'
    AND storage.objects.name ~* '^[0-9a-f-]{36}/logo\\.(png|jpg|webp)$'
    AND EXISTS (
      SELECT 1
      FROM public.services s
      WHERE s.id::text = split_part(storage.objects.name, '/', 1)
        AND (SELECT private.is_overall_admin_for_service(s.id))
    )
  );

-- Do not make the bucket public or grant broad storage access.
