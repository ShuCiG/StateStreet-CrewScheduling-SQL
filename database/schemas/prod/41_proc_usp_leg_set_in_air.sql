IF OBJECT_ID('prod.usp_leg_set_in_air','P') IS NOT NULL
    DROP PROCEDURE prod.usp_leg_set_in_air;
GO

CREATE PROCEDURE prod.usp_leg_set_in_air
  @flight_leg_id BIGINT,
  @as_of_utc     DATETIME2(3) = NULL
AS
BEGIN
  SET NOCOUNT ON;

  IF @as_of_utc IS NULL SET @as_of_utc = SYSUTCDATETIME();

  DECLARE @is_int BIT, @std DATETIME2(3);
  SELECT @is_int = is_international, @std = std_utc
  FROM prod.flight_leg
  WHERE flight_leg_id = @flight_leg_id;

  IF @std IS NULL
  BEGIN
    RAISERROR('Flight leg not found.', 16, 1);
    RETURN;
  END

  /* ---- Roster composition check ------------------------------------- */
  DECLARE @pilots INT = 0, @fas INT = 0, @senior_pilots INT = 0, @senior_fas INT = 0;

  SELECT
    @pilots        = ISNULL(SUM(CASE WHEN a.crew_role='PILOT' THEN 1 ELSE 0 END),0),
    @fas           = ISNULL(SUM(CASE WHEN a.crew_role='FA'    THEN 1 ELSE 0 END),0),
    @senior_pilots = ISNULL(SUM(CASE WHEN a.crew_role='PILOT' AND cm.seniority=3 THEN 1 ELSE 0 END),0),
    @senior_fas    = ISNULL(SUM(CASE WHEN a.crew_role='FA'    AND cm.seniority=3 THEN 1 ELSE 0 END),0)
  FROM prod.crew_assignment a
  JOIN prod.crew_member   cm ON cm.crew_id = a.crew_id
  WHERE a.flight_leg_id = @flight_leg_id;

  IF NOT (@pilots = 2 AND @senior_pilots >= 1 AND @fas = 3 AND @senior_fas >= 1)
  BEGIN
    RAISERROR('Roster composition not satisfied.', 16, 1);
    RETURN;
  END

  /* ---- Compliance snapshot for assigned crew ------------------------- */
  IF OBJECT_ID('tempdb..#cw') IS NOT NULL DROP TABLE #cw;

  SELECT
    a.crew_id,
    a.crew_role,
    cm.seniority,
    w.hrs_168,
    w.hrs_672,
    w.hrs_365,
    w.fa_duty_span_domestic,
    w.fa_duty_span_international,
    w.fa_last_rest_hrs
  INTO #cw
  FROM prod.crew_assignment a
  JOIN prod.crew_member   cm ON cm.crew_id = a.crew_id
  LEFT JOIN stage.compliance_windows w ON w.crew_id = a.crew_id
  WHERE a.flight_leg_id = @flight_leg_id;

  -- Ensure we have compliance rows for everyone
  IF EXISTS (SELECT 1 FROM #cw WHERE hrs_168 IS NULL AND hrs_672 IS NULL AND hrs_365 IS NULL
                               AND fa_duty_span_domestic IS NULL AND fa_duty_span_international IS NULL
                               AND fa_last_rest_hrs IS NULL)
  BEGIN
    RAISERROR('Compliance windows not available for all assigned crew.', 16, 1);
    RETURN;
  END

  /* ---- Pilot limits --------------------------------------------------- */
  IF EXISTS (
      SELECT 1 FROM #cw
      WHERE crew_role = 'PILOT'
        AND (hrs_168 > 60 OR hrs_672 > 190 OR hrs_365 > 1000)
  )
  BEGIN
    RAISERROR('Pilot hours exceeded (168h/672h/365d).', 16, 1);
    RETURN;
  END

  /* ---- FA duty span by leg type -------------------------------------- */
  IF (@is_int = 1 AND EXISTS (SELECT 1 FROM #cw WHERE crew_role='FA' AND fa_duty_span_international > 20))
     OR
     (@is_int = 0 AND EXISTS (SELECT 1 FROM #cw WHERE crew_role='FA' AND fa_duty_span_domestic      > 14))
  BEGIN
    RAISERROR('FA duty span exceeded for leg type.', 16, 1);
    RETURN;
  END

  /* ---- FA rest requirement (if currently off-duty) ------------------- */
  IF EXISTS (
      SELECT 1 FROM #cw
      WHERE crew_role = 'FA'
        AND (ISNULL(fa_duty_span_domestic,0) = 0 AND ISNULL(fa_duty_span_international,0) = 0)
        AND (fa_last_rest_hrs IS NULL OR fa_last_rest_hrs < 9)
  )
  BEGIN
    RAISERROR('FA rest < 9h between duties.', 16, 1);
    RETURN;
  END

  /* ---- Flip leg status ----------------------------------------------- */
  UPDATE prod.flight_leg
  SET    leg_status = 'IN_AIR'
  WHERE  flight_leg_id = @flight_leg_id;

END
GO
