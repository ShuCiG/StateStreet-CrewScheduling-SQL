IF OBJECT_ID('rpt.usp_refresh_snapshots','P') IS NOT NULL
    DROP PROCEDURE rpt.usp_refresh_snapshots;
GO

CREATE PROCEDURE rpt.usp_refresh_snapshots
  @as_of_utc        DATETIME2(3) = NULL,
  @refresh_inflight BIT          = 1,
  @refresh_compliance BIT        = 1,
  @refresh_hr       BIT          = 0
AS
BEGIN
  SET NOCOUNT ON;

  IF @as_of_utc IS NULL SET @as_of_utc = SYSUTCDATETIME();

  /* ---------------- In-flight snapshot ---------------- */
  IF @refresh_inflight = 1
  BEGIN
    INSERT INTO rpt.current_in_flight_snap
      (snapshot_utc, flight_leg_id, airline, flight_no,
       dep_airport_id, arr_airport_id, crew_id, role, seniority)
    SELECT
      @as_of_utc,
      a.flight_leg_id,
      f.airline,
      f.flight_no,
      fl.dep_airport_id,
      fl.arr_airport_id,
      cm.crew_id,
      cm.role,
      cm.seniority
    FROM   prod.crew_assignment AS a
    JOIN   prod.flight_leg      AS fl ON fl.flight_leg_id = a.flight_leg_id
    JOIN   prod.flight          AS f  ON f.flight_id      = fl.flight_id
    JOIN   prod.crew_member     AS cm ON cm.crew_id       = a.crew_id
    WHERE  fl.leg_status = 'IN_AIR'
      AND  @as_of_utc BETWEEN fl.std_utc
                         AND COALESCE(fl.sta_utc, DATEADD(HOUR, 12, fl.std_utc));
  END

  /* ---------------- Compliance snapshot ---------------- */
  IF @refresh_compliance = 1
  BEGIN
    INSERT INTO rpt.compliance_status_snap
      (snapshot_utc, crew_id, role, seniority,
       hrs_168, hrs_672, hrs_365, pilot_status, fa_status)
    SELECT
      @as_of_utc,
      cm.crew_id,
      cm.role,
      cm.seniority,
      cw.hrs_168,
      cw.hrs_672,
      cw.hrs_365,
      CASE
        WHEN cm.role='PILOT' AND (cw.hrs_168>60 OR cw.hrs_672>190 OR cw.hrs_365>1000) THEN 'EXCEEDED'
        WHEN cm.role='PILOT' AND (cw.hrs_168 BETWEEN 55 AND 60 OR cw.hrs_672 BETWEEN 180 AND 190 OR cw.hrs_365 BETWEEN 980 AND 1000) THEN 'AT_RISK'
      END AS pilot_status,
      CASE
        WHEN cm.role='FA' AND (cw.fa_duty_span_domestic>14 OR cw.fa_duty_span_international>20 OR cw.fa_last_rest_hrs<9) THEN 'EXCEEDED'
        WHEN cm.role='FA' AND (cw.fa_duty_span_domestic BETWEEN 13 AND 14 OR cw.fa_duty_span_international BETWEEN 19 AND 20 OR cw.fa_last_rest_hrs BETWEEN 9 AND 10) THEN 'AT_RISK'
      END AS fa_status
    FROM stage.compliance_windows AS cw
    JOIN prod.crew_member        AS cm ON cm.crew_id = cw.crew_id;
  END

  /* ---------------- HR monthly snapshot ---------------- */
  IF @refresh_hr = 1
  BEGIN
    INSERT INTO rpt.hr_monthly_hours_snap
      (snapshot_utc, crew_id, month_utc, hours_worked, first_shift_utc, last_shift_utc)
    SELECT
      @as_of_utc,
      h.crew_id,
      h.month_utc,
      h.hours_worked,
      h.first_shift_utc,
      h.last_shift_utc
    FROM rpt.hr_monthly_hours AS h;
  END
END
GO
