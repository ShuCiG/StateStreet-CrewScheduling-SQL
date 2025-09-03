/* ============================================================
   FORCE PURGE: wipe all data from seeded tables in FK-safe order
   - Temporarily disable ALL RLS security policies
   - NOCHECK constraints -> DELETE -> reCHECK constraints
   - Re-enable RLS again
   ============================================================ */
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
  /* -------- Turn OFF ALL security policies (RLS) -------- */
  DECLARE @pol SYSNAME, @sql NVARCHAR(MAX);

  IF EXISTS (SELECT 1 FROM sys.security_policies)
  BEGIN
    DECLARE cur_off CURSOR LOCAL FAST_FORWARD FOR
      SELECT QUOTENAME(SCHEMA_NAME(schema_id)) + N'.' + QUOTENAME(name)
      FROM sys.security_policies;
    OPEN cur_off;
    FETCH NEXT FROM cur_off INTO @pol;
    WHILE @@FETCH_STATUS = 0
    BEGIN
      SET @sql = N'ALTER SECURITY POLICY ' + @pol + N' WITH (STATE = OFF);';
      EXEC (@sql);
      FETCH NEXT FROM cur_off INTO @pol;
    END
    CLOSE cur_off; DEALLOCATE cur_off;
  END

  /* -------- Disable constraints on involved tables -------- */
  -- PROD
  IF OBJECT_ID('prod.crew_assignment','U') IS NOT NULL  ALTER TABLE prod.crew_assignment  NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.duty_log','U') IS NOT NULL         ALTER TABLE prod.duty_log         NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.flight_leg','U') IS NOT NULL       ALTER TABLE prod.flight_leg       NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.flight','U') IS NOT NULL           ALTER TABLE prod.flight           NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.crew_member','U') IS NOT NULL      ALTER TABLE prod.crew_member      NOCHECK CONSTRAINT ALL;
  -- STAGE
  IF OBJECT_ID('stage.duty_log','U') IS NOT NULL        ALTER TABLE stage.duty_log        NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.compliance_windows','U') IS NOT NULL ALTER TABLE stage.compliance_windows NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.crew_member_scd','U') IS NOT NULL ALTER TABLE stage.crew_member_scd NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.flight_leg','U') IS NOT NULL      ALTER TABLE stage.flight_leg      NOCHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.crew_member_master','U') IS NOT NULL ALTER TABLE stage.crew_member_master NOCHECK CONSTRAINT ALL;

  /* ----------------- Hard deletes (safe order) ----------------- */
  -- RPT first (if exist)
  IF OBJECT_ID('rpt.current_in_flight_snap','U') IS NOT NULL DELETE FROM rpt.current_in_flight_snap;
  IF OBJECT_ID('rpt.compliance_status_snap','U') IS NOT NULL DELETE FROM rpt.compliance_status_snap;
  IF OBJECT_ID('rpt.hr_monthly_hours_snap','U') IS NOT NULL DELETE FROM rpt.hr_monthly_hours_snap;

  -- PROD: children → parents
  IF OBJECT_ID('prod.crew_assignment','U') IS NOT NULL  DELETE FROM prod.crew_assignment;
  IF OBJECT_ID('prod.duty_log','U') IS NOT NULL         DELETE FROM prod.duty_log;
  IF OBJECT_ID('prod.flight_leg','U') IS NOT NULL       DELETE FROM prod.flight_leg;
  IF OBJECT_ID('prod.flight','U') IS NOT NULL           DELETE FROM prod.flight;
  IF OBJECT_ID('prod.crew_member','U') IS NOT NULL      DELETE FROM prod.crew_member;
  -- keep prod.airport

  -- STAGE: children → parents
  IF OBJECT_ID('stage.duty_log','U') IS NOT NULL        DELETE FROM stage.duty_log;
  IF OBJECT_ID('stage.compliance_windows','U') IS NOT NULL DELETE FROM stage.compliance_windows;
  IF OBJECT_ID('stage.crew_member_scd','U') IS NOT NULL DELETE FROM stage.crew_member_scd;
  IF OBJECT_ID('stage.flight_leg','U') IS NOT NULL      DELETE FROM stage.flight_leg;
  IF OBJECT_ID('stage.crew_member_master','U') IS NOT NULL DELETE FROM stage.crew_member_master;
  -- keep stage.airport

  /* -------- Re-enable constraints as TRUSTED -------- */
  -- PROD
  IF OBJECT_ID('prod.crew_member','U') IS NOT NULL      ALTER TABLE prod.crew_member      WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.flight','U') IS NOT NULL           ALTER TABLE prod.flight           WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.flight_leg','U') IS NOT NULL       ALTER TABLE prod.flight_leg       WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.duty_log','U') IS NOT NULL         ALTER TABLE prod.duty_log         WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('prod.crew_assignment','U') IS NOT NULL  ALTER TABLE prod.crew_assignment  WITH CHECK CHECK CONSTRAINT ALL;
  -- STAGE
  IF OBJECT_ID('stage.crew_member_master','U') IS NOT NULL ALTER TABLE stage.crew_member_master WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.crew_member_scd','U') IS NOT NULL ALTER TABLE stage.crew_member_scd WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.flight_leg','U') IS NOT NULL      ALTER TABLE stage.flight_leg      WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.duty_log','U') IS NOT NULL        ALTER TABLE stage.duty_log        WITH CHECK CHECK CONSTRAINT ALL;
  IF OBJECT_ID('stage.compliance_windows','U') IS NOT NULL ALTER TABLE stage.compliance_windows WITH CHECK CHECK CONSTRAINT ALL;

  /* -------- Turn ON ALL security policies (RLS) -------- */
  IF EXISTS (SELECT 1 FROM sys.security_policies)
  BEGIN
    DECLARE cur_on CURSOR LOCAL FAST_FORWARD FOR
      SELECT QUOTENAME(SCHEMA_NAME(schema_id)) + N'.' + QUOTENAME(name)
      FROM sys.security_policies;
    OPEN cur_on;
    FETCH NEXT FROM cur_on INTO @pol;
    WHILE @@FETCH_STATUS = 0
    BEGIN
      SET @sql = N'ALTER SECURITY POLICY ' + @pol + N' WITH (STATE = ON);';
      EXEC (@sql);
      FETCH NEXT FROM cur_on INTO @pol;
    END
    CLOSE cur_on; DEALLOCATE cur_on;
  END

  /* -------- OPTIONAL: reseed identities (uncomment as needed) -------- */
  /*
  DBCC CHECKIDENT ('prod.crew_member', RESEED, 0);
  DBCC CHECKIDENT ('prod.flight', RESEED, 0);
  DBCC CHECKIDENT ('prod.flight_leg', RESEED, 0);
  DBCC CHECKIDENT ('prod.crew_assignment', RESEED, 0);
  DBCC CHECKIDENT ('prod.duty_log', RESEED, 0);

  DBCC CHECKIDENT ('stage.crew_member_master', RESEED, 0);
  DBCC CHECKIDENT ('stage.crew_member_scd', RESEED, 0);
  DBCC CHECKIDENT ('stage.flight_leg', RESEED, 0);
  DBCC CHECKIDENT ('stage.duty_log', RESEED, 0);
  */

  PRINT 'Purge completed successfully.';
END TRY
BEGIN CATCH
  DECLARE @msg NVARCHAR(4000) = ERROR_MESSAGE();
  RAISERROR('Purge failed: %s', 16, 1, @msg);
END CATCH;
