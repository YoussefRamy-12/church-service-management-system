
-- Add a monotonic application-managed revision for logo object cache invalidation.
-- The app updates this value on every upload and clears it when removing a logo.
ALTER TABLE public.services
  ADD COLUMN IF NOT EXISTS logo_version bigint;

COMMENT ON COLUMN public.services.logo_version IS
  'Application-managed logo revision (microseconds since Unix epoch); changes whenever logo_path is replaced or cleared.';
