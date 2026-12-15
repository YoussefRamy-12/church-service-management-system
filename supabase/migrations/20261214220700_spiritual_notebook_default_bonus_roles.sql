-- Set default bonus_roles to include class_leader for new spiritual_notebook_settings rows.
-- Note: Existing services that already have a row in spiritual_notebook_settings keep their
-- current bonus_roles value (e.g., '{}') unless updated by a service admin in settings.
alter table public.spiritual_notebook_settings
  alter column bonus_roles set default array['class_leader']::public.servant_role[];
