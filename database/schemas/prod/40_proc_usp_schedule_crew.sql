CREATE OR ALTER PROCEDURE prod.usp_schedule_crew (@flight_leg_id BIGINT)
AS
BEGIN
  SET NOCOUNT ON;

  DECLARE @dep CHAR(3), @std DATETIME2(3), @is_int BIT;
  SELECT @dep = fl.dep_airport_id, @std = fl.std_utc, @is_int = fl.is_international
  FROM prod.flight_leg fl WHERE fl.flight_leg_id = @flight_leg_id;

  WITH pool AS (
    SELECT cm.crew_id, cm.role, cm.seniority
    FROM prod.crew_member cm
    WHERE cm.base_airport_id = @dep
      AND NOT EXISTS (
        SELECT 1 FROM prod.crew_assignment a JOIN prod.flight_leg x ON x.flight_leg_id = a.flight_leg_id
        WHERE a.crew_id = cm.crew_id
          AND @std BETWEEN DATEADD(HOUR,-6,x.std_utc) AND DATEADD(HOUR,6,COALESCE(x.sta_utc, DATEADD(HOUR,12,x.std_utc)))
      )
      AND NOT EXISTS (SELECT 1 FROM prod.crew_assignment a WHERE a.flight_leg_id=@flight_leg_id AND a.crew_id=cm.crew_id)
  ),
  limits AS (
    SELECT p.*, cw.hrs_168, cw.hrs_672, cw.hrs_365, cw.fa_duty_span_domestic, cw.fa_duty_span_international, cw.fa_last_rest_hrs, cw.hrs_40, cw.hrs_7, cw.hrs_28
    FROM pool p JOIN stage.compliance_windows cw ON cw.crew_id = p.crew_id
  ),
  ranked AS (
    SELECT l.*, (ISNULL(l.hrs_28,0)+ISNULL(l.hrs_7,0)+ISNULL(l.hrs_40,0)) AS fairness_score
    FROM limits l
  )
  SELECT TOP (2) crew_id, role, seniority
  FROM ranked
  WHERE role='PILOT' AND hrs_168<=60 AND hrs_672<=190 AND hrs_365<=1000
  ORDER BY CASE WHEN seniority=3 THEN 0 ELSE 1 END, fairness_score ASC;

  SELECT TOP (3) crew_id, role, seniority
  FROM ranked
  WHERE role='FA'
    AND ((@is_int=1 AND fa_duty_span_international<=20) OR (@is_int=0 AND fa_duty_span_domestic<=14))
    AND fa_last_rest_hrs>=9
  ORDER BY CASE WHEN seniority=3 THEN 0 ELSE 1 END, fairness_score ASC;
END
GO
