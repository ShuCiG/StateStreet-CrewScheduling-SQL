CREATE OR ALTER PROCEDURE prod.usp_leg_set_in_air
  @flight_leg_id BIGINT,
  @as_of_utc     DATETIME2(3) = SYSUTCDATETIME()
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @is_int BIT, @std DATETIME2(3);
  SELECT @is_int = is_international, @std = std_utc
  FROM prod.flight_leg WHERE flight_leg_id = @flight_leg_id;

  ;WITH crew AS (
    SELECT a.crew_id, a.crew_role, cm.seniority
    FROM prod.crew_assignment a JOIN prod.crew_member cm ON cm.crew_id = a.crew_id
    WHERE a.flight_leg_id = @flight_leg_id
  ),
  roster AS (
    SELECT SUM(CASE WHEN crew_role='PILOT' THEN 1 ELSE 0 END) AS pilots,
           SUM(CASE WHEN crew_role='FA'    THEN 1 ELSE 0 END) AS fas,
           SUM(CASE WHEN crew_role='PILOT' AND seniority=3 THEN 1 ELSE 0 END) AS senior_pilots,
           SUM(CASE WHEN crew_role='FA'    AND seniority=3 THEN 1 ELSE 0 END) AS senior_fas
    FROM crew
  )
  SELECT * INTO #roster FROM roster;

  IF NOT EXISTS (SELECT 1 FROM #roster WHERE pilots=2 AND senior_pilots>=1 AND fas=3 AND senior_fas>=1)
  BEGIN RAISERROR('Roster composition not satisfied.', 16, 1); RETURN; END

  ;WITH cw AS (
    SELECT c.crew_id, c.crew_role, c.seniority, w.hrs_168, w.hrs_672, w.hrs_365, w.fa_duty_span_domestic, w.fa_duty_span_international, w.fa_last_rest_hrs
    FROM crew c JOIN stage.compliance_windows w ON w.crew_id = c.crew_id
  )
  IF EXISTS (SELECT 1 FROM cw WHERE crew_role='PILOT' AND (hrs_168>60 OR hrs_672>190 OR hrs_365>1000))
  BEGIN RAISERROR('Pilot hours exceeded (168h/672h/365d).', 16, 1); RETURN; END

  IF (@is_int=1 AND EXISTS (SELECT 1 FROM cw WHERE crew_role='FA' AND fa_duty_span_international>20))
     OR (@is_int=0 AND EXISTS (SELECT 1 FROM cw WHERE crew_role='FA' AND fa_duty_span_domestic>14))
  BEGIN RAISERROR('FA duty span exceeded for leg type.', 16, 1); RETURN; END

  IF EXISTS (SELECT 1 FROM cw WHERE crew_role='FA' AND (fa_duty_span_domestic=0 AND fa_duty_span_international=0) AND (fa_last_rest_hrs IS NULL OR fa_last_rest_hrs<9))
  BEGIN RAISERROR('FA rest < 9h between duties.', 16, 1); RETURN; END

  UPDATE prod.flight_leg SET leg_status='IN_AIR' WHERE flight_leg_id=@flight_leg_id;
END
GO
