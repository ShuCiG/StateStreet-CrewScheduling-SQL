-- Master deployment script (SQLCMD mode recommended)

:r ../schemas/raw/00_schema.sql
:r ../schemas/raw/10_partitioning.sql
:r ../schemas/raw/20_tables.sql

:r ../schemas/stage/00_schema.sql
:r ../schemas/stage/10_partitioning.sql
:r ../schemas/stage/20_tables.sql
:r ../schemas/stage/30_proc_refresh_compliance_windows.sql

:r ../schemas/prod/00_schema.sql
:r ../schemas/prod/10_partitioning.sql
:r ../schemas/prod/20_tables.sql
:r ../schemas/prod/30_trigger_trg_enforce_roster.sql
:r ../schemas/prod/40_proc_usp_schedule_crew.sql
:r ../schemas/prod/41_proc_usp_leg_set_in_air.sql

:r ../schemas/rpt/00_schema.sql
:r ../schemas/rpt/10_views.sql
-- Optional snapshots:
-- :r ../schemas/rpt/optional/20_snapshot_tables.sql
-- :r ../schemas/rpt/optional/30_proc_refresh_snapshots.sql

:r ../security/roles_and_grants.sql
:r ../security/rls.sql
:r ../security/masking.sql
